// FW-RGB-19. Standalone numerical examples for presentation. No game or GPU dependencies.
// The vectors below use render-space metres and seconds, with +Y up.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <iostream>
#include <vector>

using U = std::uint64_t;
void check(bool pass, const char* label) {
    if (!pass) {
        std::cerr << "FAIL " << label << '\n';
        std::exit(1);
    }
}
struct Vec {
    double x, y, z;
    Vec operator+(Vec b) const { return {x+b.x, y+b.y, z+b.z}; }
    Vec operator-(Vec b) const { return {x-b.x, y-b.y, z-b.z}; }
    Vec operator*(double s) const { return {x*s, y*s, z*s}; }
    double norm() const { return std::hypot(x,y,z); }
};

Vec position(Vec p, Vec v, Vec wind, Vec g, double k, double t) {
    // v' = k*(wind-v) + g. Expand both coefficients near zero to avoid cancellation.
    const double q = k*t;
    const bool small = std::abs(q) < 1e-4;
    const double a = small ? t*(1-q/2+q*q/6-q*q*q/24) : -std::expm1(-q)/k;
    const double b = small ? t*t*(0.5-q/6+q*q/24-q*q*q/120) : (t-a)/k;
    return p + wind*t + (v-wind)*a + g*b;
}

// A small reproducible key fixture. Hash quality is a separate production decision.
// Fold each uint64 word least-significant byte first. No platform string hashes.
U sample(U side, U packet, U lane, U channel) {
    const std::array<U, 9> words{1, 731, side, 0, 2, 0, packet, lane, channel};
    U h = 14695981039346656037ULL;
    for (auto word : words)
        for (int b = 0; b != 8; ++b) {
            h = (h ^ (word & 255U)) * 1099511628211ULL;
            word >>= 8;
        }
    return h;
}

// One scheduled spray on the right tip over [1920,2040). Four candidates per packet.
// Model the displayed pose as a known linear pass. Frame time uses rational tick units.
struct Birth { int tick; U lane, id; double z; };
std::vector<Birth> pass(int fps, U lanes, bool skip_window) {
    std::vector<Birth> out;
    int last = 7*240*fps;
    for (int frame = 7*fps+1; frame <= 9*fps; ++frame) {
        const int now = frame*240;
        for (int packet=0; packet<10; ++packet) {
            const int tick = 1920+12*packet;
            if (tick*fps <= last || tick*fps > now) continue;
            if (skip_window && tick >= 1944 && tick < 1992) continue;
            const double f = double(tick*fps-last)/(now-last);
            const double z0 = -25.0*(double(last)/fps-1920)/240;
            const double z1 = -25.0*(double(now)/fps-1920)/240;
            for (U lane=0; lane<lanes; ++lane)
                out.push_back({tick,lane,sample(1,U(packet),lane,0),z0+(z1-z0)*f});
        }
        last=now;
    }
    return out;
}
int main() {
    const auto reference=pass(240,4,false);
    check(reference.size()==40,"packet count");
    check(reference.front().id==0x43d8f0234e9e29d6ULL,"known right tip key");
    for (int fps : {30,60,120,144,240}) {
        for (U lanes : {2U,4U}) for (bool skip : {false,true}) {
            const auto actual=pass(fps,lanes,skip);
            check(actual.size()==(skip ? 6U : 10U)*lanes,"missed or duplicate packet");
            std::size_t i=0;
            for (const auto& expected : reference) {
                if (expected.lane>=lanes || (skip && expected.tick>=1944 && expected.tick<1992)) continue;
                const auto& b=actual.at(i++);
                check(b.tick==expected.tick && b.id==expected.id && b.lane==expected.lane,"identity");
                check(std::abs(b.z+25.0*(b.tick-1920)/240)<1e-12,"interpolated birth");
            }
            check(i==actual.size(),"extra record");
        }
    }
    check(sample(1,0,0,0)!=sample(0,0,0,0),"tip separation");
    check(sample(1,0,0,0)!=sample(1,0,0,1),"channel separation");
    std::cout<<"first right key "<<std::hex<<reference.front().id<<std::dec<<'\n';
    // Synthetic constant roll, radius 1 m, 2 turns/s about the render Z axis.
    // Compare a chord between socket positions with angle interpolation on its short arc.
    const double omega=4*std::acos(-1.0);
    const auto tip=[](double a) { return Vec{std::cos(a),std::sin(a),0}; };
    for (int fps : {30,60,120,144,240}) {
        const double arc=omega/fps;
        double chord_error=0;
        for (int step=0; step<=100; ++step) {
            const double f=step/100.0;
            const double start=3.10;
            const Vec a=tip(start), b=tip(start+arc);
            const Vec truth=tip(start+omega*(f/fps));
            chord_error=std::max(chord_error, (a*(1-f)+b*f-truth).norm());
            const double delta=std::atan2(a.x*b.y-a.y*b.x,a.x*b.x+a.y*b.y);
            check((tip(start+delta*f)-truth).norm()<1e-12,"roll across angle wrap");
        }
        check(std::abs(chord_error-(1-std::cos(arc/2)))<1e-12,"sagitta");
        std::cout<<"roll fps "<<fps<<", max chord error mm "<<1000*chord_error<<'\n';
    }
    int peak=0;
    for (int life=12; life<=480; ++life) {
        const int step=std::max(12,(life+7)/8);
        for (int tick=0; tick<960; ++tick) {
            int alive=0;
            for (int start=0; start<480; start+=step)
                if (start<=tick && tick<start+life) alive+=4;
            peak=std::max(peak,alive);
            check(alive<=32,"single run capacity");
        }
    }
    check(peak==32,"capacity boundary");
    const Vec p{1,2,3}, v{0,1,-25}, w{3,0,0}, g{0,-9.81,0};
    double error=0;
    for (double k : {0.,1e-12,0.0002,0.002,1.,8.,20.}) {
        for (double t : {0.,0.01,0.1,0.4,2.}) {
            const Vec exact=position(p,v,w,g,k,t);
            // Independent numerical midpoint integration of position and velocity.
            Vec x=p,u=v;
            const double h=t/20000;
            for (int i=0; i<20000; ++i) {
                const Vec mid=u+((w-u)*k+g)*(0.5*h);
                x=x+mid*h;
                u=u+((w-mid)*k+g)*h;
            }
            error=std::max(error,(x-exact).norm());
            check((x-exact).norm()<1e-6,"motion residual");
            check((position(p,v+w,w,g,k,t)-position(p,v,{},g,k,t)-w*t).norm()<1e-11,"frame shift");
        }
    }
    std::cout<<"cadences 5, schedule cases 20, max live "<<peak
             <<", motion cases 35, max error m "<<error<<'\n';
    std::cout<<"birth lag at 25 m/s over 5 ticks m "<<25.0*5/240<<'\n';
    std::cout<<"PASS (synthetic inputs only)\n";
}
