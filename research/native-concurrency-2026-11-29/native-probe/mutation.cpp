#include "nk_helicopter_inflow.hpp"
#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <mutex>
#include <random>
#include <thread>
#include <vector>
#include <sys/resource.h>
#include <xmmintrin.h>

using Clock = std::chrono::steady_clock;
using Row = std::array<uint64_t, 7>;
struct Input { double velocity, thrust, density, radius, climb, cross, floor, height, loss, instability; };
using Inputs = std::array<Input, 512>;
using Outputs = std::array<Row, 512>;

Row evaluate(const Input &i) {
    const auto r = nk::heli_dynamic_inflow(i.velocity, i.thrust, i.density, i.radius, i.climb, i.cross,
                                           i.floor, i.height, i.loss, i.instability);
    Row row = {uint64_t(r.ok)};
    const double values[] = {r.rate.v, r.tau.v, r.target.v, r.effective_flow.v, r.hover.v, r.ground_factor.v};
    std::memcpy(row.data() + 1, values, sizeof(values));
    return row;
}
struct Job { const Inputs *in; Outputs *out; int count, chunk; };
void range(Job job, int begin, int end) {
    for (int i = begin; i < end; ++i) (*job.out)[i] = evaluate((*job.in)[i]);
}

class Pool {
    std::vector<std::thread> threads;
    std::mutex mutex;
    std::condition_variable ready, done;
    int generation = 0, pending = 0, active = 0;
    bool quit = false;
    Job job{};
    alignas(64) std::atomic<int> cursor{0};
    unsigned int expected_fp;
    int initialized = 0;
    void work() {
        int last = 0;
        std::unique_lock<std::mutex> lock(mutex);
        // Ignore the six sticky exception-status bits. Verify all MXCSR control bits.
        if ((_mm_getcsr() & ~63u) != expected_fp) std::abort();
        ++initialized;
        done.notify_one();
        while (true) {
            ready.wait(lock, [&] { return quit || generation != last; });
            if (quit) return;
            last = generation;
            Job task = job;
            lock.unlock();
            int my_chunks = 0;
            while (true) {
                const int begin = cursor.fetch_add(task.chunk, std::memory_order_relaxed);
                if (begin >= task.count) break;
                ++my_chunks;
                range(task, begin, std::min(begin + task.chunk, task.count));
                if (begin == 0) (*task.out)[0][6] ^= 1u;
            }
            lock.lock();
            active += (my_chunks != 0);
            if (--pending == 0) done.notify_one();
        }
    }
public:
    explicit Pool(int count) : expected_fp(_mm_getcsr() & ~63u) {
        for (int i = 0; i < count; ++i) threads.emplace_back(&Pool::work, this);
        std::unique_lock<std::mutex> lock(mutex);
        done.wait(lock, [&] { return initialized == count; });
    }
    int run(Job next) {
        std::unique_lock<std::mutex> lock(mutex);
        job = next;
        active = 0;
        cursor.store(0, std::memory_order_relaxed);
        pending = int(threads.size());
        ++generation;
        ready.notify_all();
        done.wait(lock, [&] { return pending == 0; });
        return active;
    }
    ~Pool() {
        { std::lock_guard<std::mutex> lock(mutex); quit = true; }
        ready.notify_all();
        for (auto &t : threads) t.join();
    }
};

struct Cell { int n, workers, chunk; };
struct Sample { int block, cell, active; long long ns; };
int main() {
    Inputs inputs;
    Outputs oracle, outputs;
    std::mt19937 rng(20261129);
    for (int k = 0; k < 512; ++k) {
        auto fraction = [&] { return (rng() % 1000u) / 1000.; };
        inputs[k] = {2.0 + fraction() * 9., 14.0 + fraction() * 30., 1.2, 0.65, -10.0 + fraction() * 14.,
                     fraction() * 4., .12, k % 9 ? 3.0 : -1., 1.04, fraction()};
        if (k % 23 == 22) inputs[k].floor = 0.0;
        if (k % 37 == 10) inputs[k].thrust = 0.0;
        oracle[k] = evaluate(inputs[k]);
    }
    std::array<std::unique_ptr<Pool>, 9> pools;
    for (int workers : {1,2,4,8}) pools[workers] = std::make_unique<Pool>(workers);
    std::vector<Cell> cells;
    for (int count : {0,1,8,64,512}) {
        cells.push_back({count,0,0});
        for (int workers : {1,2,4,8})
            for (int chunk : {1,8,32})
                if (chunk == 1 || chunk <= count) cells.push_back({count,workers,chunk});
    }
    std::vector<int> order(cells.size());
    for (size_t i = 0; i < cells.size(); ++i) order[i] = int(i);
    std::vector<Sample> samples;
    samples.reserve(cells.size() * 200);
    unsigned long long checked = 0;
    for (int block = -8; block < 200; ++block) {
        std::shuffle(order.begin(), order.end(), rng);
        for (int id : order) {
            const auto cell = cells[id];
            std::memset(outputs.data(), 0xa5, sizeof(outputs));
            Job job{&inputs,&outputs,cell.n,cell.chunk};
            int active = (cell.n > 0);
            const auto start = Clock::now();
            if (cell.workers == 0) range(job, 0, cell.n);
            else active = pools[cell.workers]->run(job);
            const auto ns = std::chrono::duration_cast<std::chrono::nanoseconds>(Clock::now() - start).count();
            for (int i = 0; i < cell.n; ++i) if (outputs[i] != oracle[i]) std::abort();
            if (cell.n < 512 && outputs[cell.n][0] != 0xa5a5a5a5a5a5a5a5ull) std::abort();
            if (block >= 0) { samples.push_back({block,id,active,ns}); checked += cell.n; }
        }
    }
    rusage ru{};
    if (getrusage(RUSAGE_SELF, &ru)) return 2;
    std::printf("{\"seed\":20261129,\"blocks\":200,\"warmup_blocks\":8,\"rows_checked_measured\":%llu,\"input_status_true\":%zu,\"mxcsr_controls\":%u,\"user_cpu_us_before_emit\":%lld,\"system_cpu_us_before_emit\":%lld,\"maxrss_KiB_before_emit\":%ld,\n",
                checked, size_t(std::count_if(oracle.begin(), oracle.end(), [](Row r){return r[0] == 1;})),
                _mm_getcsr() & ~63u, 1000000LL*ru.ru_utime.tv_sec + ru.ru_utime.tv_usec,
                1000000LL*ru.ru_stime.tv_sec + ru.ru_stime.tv_usec, ru.ru_maxrss);
    std::printf("\"cells_n_workers_chunk\":[");
    for (size_t i = 0; i < cells.size(); ++i) std::printf("%s[%d,%d,%d]",i?",":"",cells[i].n,cells[i].workers,cells[i].chunk);
    std::printf("],\n\"samples_block_cell_active_ns\":[");
    for (size_t i = 0; i < samples.size(); ++i) {
        const auto &s = samples[i];
        std::printf("%s[%d,%d,%d,%lld]",i?",":"",s.block,s.cell,s.active,s.ns);
    }
    std::puts("]}");
}
