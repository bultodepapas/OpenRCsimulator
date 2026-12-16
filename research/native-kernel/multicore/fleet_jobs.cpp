// Research only: synthetic independent RK4 jobs, not OpenRC aircraft physics.
// Compile: c++ -std=c++17 -O3 -fno-fast-math -ffp-contract=off -pthread fleet_jobs.cpp -o fleet_jobs
#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <cstdint>
#include <cstring>
#include <iomanip>
#include <iostream>
#include <mutex>
#include <stdexcept>
#include <thread>
#include <vector>

using Clock = std::chrono::steady_clock;
using Y = std::array<double, 4>;
struct alignas(64) State { Y y; };
static Y derivative(const Y &y, unsigned work) {
    double a = y[0], b = y[1];
    for (unsigned i = 0; i < work; ++i) {
        a = std::sin(a + 0.0001 * b) + 0.01 * b;
        b = std::cos(b + 0.0002 * a) - 0.01 * a;
    }
    return {y[2], y[3], -0.3 * y[0] - 0.1 * y[2] + a, -0.2 * y[1] - 0.1 * y[3] + b};
}
static Y shifted(const Y &y, const Y &k, double h) {
    Y out{}; for (size_t i = 0; i < y.size(); ++i) out[i] = y[i] + h * k[i]; return out;
}
static void step(State &s, unsigned work) {
    constexpr double h = 1.0 / 240.0;
    const Y k1 = derivative(s.y, work), k2 = derivative(shifted(s.y, k1, h * 0.5), work),
        k3 = derivative(shifted(s.y, k2, h * 0.5), work), k4 = derivative(shifted(s.y, k3, h), work);
    for (size_t i = 0; i < s.y.size(); ++i) s.y[i] += (h / 6.0) * (k1[i] + 2.0 * k2[i] + 2.0 * k3[i] + k4[i]);
}
static std::vector<State> initial(size_t n) {
    std::vector<State> s(n); for (size_t i = 0; i < n; ++i) s[i].y = {0.01 * double(i+1), 0.2, 0.3, -0.4}; return s;
}
static bool identical(const std::vector<State>& a, const std::vector<State>& b) {
    if (a.size() != b.size()) return false;
    for (size_t i = 0; i < a.size(); ++i) if (std::memcmp(a[i].y.data(), b[i].y.data(), sizeof(Y))) return false;
    return true;
}
// A bounded persistent pool. Caller participates. Each job owns a disjoint state range.
// All arguments and completion are published under the mutex; no active Godot object is accessed.
class Pool {
    const size_t participants;
    std::vector<std::thread> workers;
    std::mutex m;
    std::condition_variable ready, done;
    uint64_t epoch = 0;
    size_t remaining = 0;
    bool stopping = false;
    std::vector<State>* states = nullptr;
    unsigned work = 0;
    void range(std::vector<State>& s, unsigned w, size_t lane) const {
        for (size_t i = s.size()*lane/participants; i < s.size()*(lane+1)/participants; ++i) step(s[i], w);
    }
    void run(size_t lane) {
        uint64_t seen = 0;
        std::unique_lock<std::mutex> l(m);
        for (;;) {
            ready.wait(l, [&]{ return stopping || epoch != seen; });
            if (stopping) return;
            seen = epoch; auto *s = states; const auto w = work;
            l.unlock(); range(*s, w, lane); l.lock();
            if (--remaining == 0) done.notify_one();
        }
    }
public:
    explicit Pool(size_t p) : participants(p) {
        if (!p) throw std::invalid_argument("participants");
        try { for (size_t i = 1; i < p; ++i) workers.emplace_back([this,i]{run(i);}); }
        catch (...) { stop(); throw; }
    }
    ~Pool() { stop(); }
    void stop() {
        { std::lock_guard<std::mutex> l(m); stopping = true; }
        ready.notify_all(); for (auto &t: workers) if (t.joinable()) t.join();
    }
    void advance(std::vector<State>& s, unsigned w) {
        if (participants == 1) { range(s,w,0); return; }
        { std::lock_guard<std::mutex> l(m); states = &s; work = w; remaining = participants-1; ++epoch; }
        ready.notify_all(); range(s,w,0);
        std::unique_lock<std::mutex> l(m); done.wait(l, [&]{return remaining == 0;});
    }
};
static double quantile(std::vector<double> v, double q) {
    std::sort(v.begin(),v.end()); return v[static_cast<size_t>(std::ceil(q*v.size()))-1];
}
struct Trial { std::vector<State> final_state; double p50, p95; };
static Trial measure(Pool &p, size_t n, unsigned work) {
    auto s = initial(n); std::vector<double> times; times.reserve(120);
    for (int tick = 0; tick < 144; ++tick) {
        auto t = Clock::now(); p.advance(s,work); auto end = Clock::now();
        if (tick >= 24) times.push_back(std::chrono::duration<double,std::micro>(end-t).count());
    }
    return {std::move(s),quantile(times,0.5),quantile(times,0.95)};
}
int main() {
    std::cout << "aircraft,work,participants,serial_p50_us,parallel_p50_us,serial_p95_us,parallel_p95_us,paired_median_speedup,bit_identical\n";
    Pool serial(1);
    for (size_t participants: {2u,4u}) {
        Pool parallel(participants);
        for (size_t n: {1u,4u,16u,32u}) for (unsigned work: {1u,16u,64u}) {
            std::vector<double> s50,p50,s95,p95,speed;
            for (int pair=0; pair<5; ++pair) {
                Trial a,b;
                if (pair%2==0) { a=measure(serial,n,work); b=measure(parallel,n,work); }
                else { b=measure(parallel,n,work); a=measure(serial,n,work); }
                if (!identical(a.final_state,b.final_state)) { std::cerr<<"parity failure\n"; return 1; }
                s50.push_back(a.p50); p50.push_back(b.p50); s95.push_back(a.p95); p95.push_back(b.p95); speed.push_back(a.p50/b.p50);
            }
            std::cout<<n<<','<<work<<','<<participants<<','<<std::fixed<<std::setprecision(3)<<quantile(s50,0.5)<<','<<quantile(p50,0.5)<<','<<quantile(s95,0.5)<<','<<quantile(p95,0.5)<<','<<quantile(speed,0.5)<<",true\n";
        }
    }
}
