// FW-RGB-19 companion lab. Synthetic C++17 cases only, no engine or GPU.
// Build with g++ -std=c++17 -O3 -ffp-contract=off -Wall -Wextra -pedantic cpp-lab.cpp -o /tmp/spark-lab
#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <iostream>
#include <initializer_list>
#include <vector>

using U = std::uint64_t;
static void require(bool x) { if (!x) { std::cerr << "Failed check\n"; std::exit(1); } }

// Reproduce the probe's fixed key fixture. This test does not prescribe a production hash.
static U sample(U side, U packet, U lane, U channel) {
    U h = 14695981039346656037ULL;
    for (U w : std::array<U,9>{1,731,side,0,2,0,packet,lane,channel}) {
        for (int b=0; b<8; ++b, w>>=8) h = (h ^ (w & 255)) * 1099511628211ULL;
    }
    return h;
}
static void key_test() {
    require(sample(1,0,0,0)==0x43d8f0234e9e29d6ULL);
    int twin=0, alias=0;
    for (U p=0;p<40;++p) for (U lane=0;lane<4;++lane) {
        const U x=sample(0,p,lane,0);
        twin += ((x^sample(1,p,lane,0))&7)==1;
        alias += ((x^sample(1,p,lane,1))&7)==0;
    }
    std::cout<<"Low three bits, paired side XOR 1 "<<twin<<"/160, side+channel alias "<<alias<<"/160\n";
    require(twin==160 && alias==160);
}

// An admissible lifetime of 112 ticks from a 120-tick cap. One full burst at 0 and another at 108.
struct Ledger { int dropped=0; std::vector<int> deaths; };
static Ledger replay(std::initializer_list<int> frames,bool frame_first) {
    Ledger s;
    auto expire=[&](int t) { s.deaths.erase(std::remove_if(s.deaths.begin(),s.deaths.end(),
        [=](int d){return d<=t;}),s.deaths.end()); };
    int last=-1;
    for (int now : frames) {
        require(now>last && now-last<=24);
        if (frame_first) expire(now);
        for (int birth : {0,108}) if (last<birth && birth<=now) {
            expire(birth);
            for (int lane=0;lane<32;++lane)
                if (s.deaths.size()<32) s.deaths.push_back(birth+112);
                else ++s.dropped;
        }
        expire(now);
        last=now;
    }
    return s;
}
static void schedule_test() {
    const auto a=replay({0,24,48,72,96,104,108,120},true);
    const auto b=replay({0,24,48,72,96,104,120},true);
    const auto c=replay({0,24,48,72,96,104,108,120},false);
    const auto d=replay({0,24,48,72,96,104,120},false);
    require(a.deaths.empty() && b.deaths.size()==32 && c.deaths.empty() && d.deaths.empty());
    require(c.dropped==32 && d.dropped==32);
    std::cout<<"Live at 120, fine vs coarse. Display-first "<<a.deaths.size()<<" vs "<<b.deaths.size()
             <<", packet-first "<<c.deaths.size()<<" vs "<<d.deaths.size()<<", rejected "<<d.dropped<<"\n";
    // Cold grant with no competing owner. Ages span each of the eight possible 30 fps integer alignments.
    int lost=0, fixed_lost=0;
    for (int age=0;age<8;++age) {
        bool capacity=false, drawn=false, submitted=false;
        for (int t=age;t<=24;t+=8) {
            const bool live=t<12;
            drawn |= live && capacity;
            capacity=live; // Model the result of an uncontested grant.
            submitted |= live && capacity; // The proposed owner writes after resolve.
        }
        lost += !drawn;
        fixed_lost += !submitted;
    }
    require(lost==4 && fixed_lost==0);
    std::cout<<"Cold grant, 12-tick uniform lifetime at 30 fps. Lost phases "<<lost<<"/8, same-advance "<<fixed_lost<<"/8\n";
}

// Compare two endpoint evaluations per lane with reuse over equal birth, drag and shutter.
// The chosen coefficients follow the numerical model in research/wingtip-sparks/probe.cpp.
struct Terms { double t,a,b; };
static Terms coefficients(double k,double t) {
    double q=k*t;
    bool small=std::abs(q)<1e-4;
    double a=small ? t*(1-q/2+q*q/6-q*q*q/24) : -std::expm1(-q)/k;
    double b=small ? t*t*(0.5-q/6+q*q/24-q*q*q/120) : (t-a)/k;
    return {t,a,b};
}
struct Lane { double p[3],w[3],v[3],k,t; };
struct Pair { double xyz[6]; };
using Input=std::array<Lane,32>;
using Output=std::array<Pair,32>;
static void emit(const Lane& x, Terms h, Terms r,Pair& out) {
    for (int j=0;j<3;++j) {
        const double g=j==1 ? -9.81 : 0.;
        out.xyz[j]   = x.p[j]+x.w[j]*h.t+(x.v[j]-x.w[j])*h.a+g*h.b;
        out.xyz[j+3] = x.p[j]+x.w[j]*r.t+(x.v[j]-x.w[j])*r.a+g*r.b;
    }
}
template<bool shared>
static void eval(const Input& in, Output& out, int n, int width,double dt) {
    for (int i=0;i<n;i+=width) {
        if constexpr (shared) {
            const double t=in[i].t+dt, k=in[i].k;
            const auto h=coefficients(k,t), r=coefficients(k,std::max(0.,t-.008));
            for (int l=i;l<i+width;++l) emit(in[l],h,r,out[l]);
        } else for (int l=i;l<i+width;++l) {
            const double t=in[l].t+dt, k=in[l].k;
            emit(in[l],coefficients(k,t),coefficients(k,std::max(0.,t-.008)),out[l]);
        }
    }
}
using Kernel=void(*)(const Input&,Output&,int,int,double);
static volatile double observed=0;
static double bench(Kernel f,const Input& x,int n,int width) {
    Output y{};
    double sum=0;
    constexpr int trials=24000;
    const auto start=std::chrono::steady_clock::now();
    for (int i=0;i<trials;++i) {
        f(x,y,n,width,(i%1000)*.00001);
        sum+=y[i%n].xyz[i%6];
    }
    const auto stop=std::chrono::steady_clock::now();
    observed=sum;
    return std::chrono::duration<double,std::nano>(stop-start).count()/trials;
}
static void measure(int n,int width) {
    Input a{};
    for (int i=0;i<n;++i)
        a[i]={{1.,2.,3.},{3.,0.,0.},{.12*i,2.-.01*i,-25.},8.,(i/width)*.05};
    Output x{}, y{};
    for (double k:{0.,1e-12,.002,1.,8.,20.}) {
        for (auto& z:a) z.k=k;
        for (int t=0;t<=200;++t) {
            eval<false>(a,x,n,width,t*.001);
            eval<true>(a,y,n,width,t*.001);
            for (int i=0;i<n;++i) for(int j=0;j<6;++j) require(x[i].xyz[j]==y[i].xyz[j]);
        }
    }
    for (auto& z:a) z.k=8.;
    Kernel jobs[2]={eval<false>,eval<true>};
    double times[2][11]{};
    for (auto job:jobs) bench(job,a,n,width);
    for (int r=0;r<11;++r) for(int j=0;j<2;++j) {
        int which=(j+r)%2;
        times[which][r]=bench(jobs[which],a,n,width);
    }
    std::cout<<n/width<<" x "<<width<<" lanes, ns/batch median [min,max]";
    for(auto& row:times) {
        std::sort(row,row+11);
        std::cout<<" "<<row[5]<<" ["<<row[0]<<","<<row[10]<<"]";
    }
    std::cout<<"\n";
}
// Recover the affine endpoint coordinate of a capped screen-space segment.
static void cap_test() {
    for (double h:{.05,.35,1.}) for (double r:{.05,.35,1.})
        for (double f:{0.,.1,.5,.9,1.}) {
            double t=f*h/((1-f)*r+f*h);
            double projected=t*r/((1-t)*h+t*r);
            require(std::abs(projected-f)<1e-12);
        }
    double h=.05,r=.35,f=.1;
    std::cout<<"180 px capped to 18 px. Naive length "<<180*f*r/((1-f)*h+f*r)
             <<" px, corrected affine fraction "<<f*h/((1-f)*r+f*h)<<"\n";
}
int main() {
    key_test(); schedule_test(); cap_test();
    std::cout<<"Analytic endpoints only. Per-lane then packet-shared\n";
    measure(4,4); measure(32,4); measure(32,32); measure(32,1);
    std::cout<<"Equal endpoint values. Synthetic inputs only.\n";
}
