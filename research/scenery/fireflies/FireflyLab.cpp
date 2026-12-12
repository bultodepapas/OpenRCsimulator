// SC-FIREFLY-00. Standalone timing, motion and footprint study.
// The demonstration camera and sampling choices are documented alongside the plan.
// No Godot types, flight state or external random stream.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <iomanip>
#include <iostream>
#include <limits>
#include <string_view>
#include "../AmbientPolicy.hpp"

namespace {
using Tick = std::int64_t;
constexpr int hz=240, flyers=24, frames=1080, fps=60;
constexpr double pi=3.14159265358979323846;
void require(bool ok,const char* message) {
    if (!ok) { std::cerr<<"FAIL "<<message<<'\n'; std::exit(1); }
}
std::uint32_t mix(std::uint32_t a) {
    a ^= a>>16; a *= 0x7feb352du; a ^= a>>15; a *= 0x846ca68bu;
    return a^(a>>16);
}
std::uint32_t key(int id, Tick event, unsigned channel) {
    const auto e=std::uint64_t(event);
    // Roll each labeled field into the previous result in order. Swapping
    // the track and event numbers must not just swap operands of an XOR.
    auto h=mix(0x918259bdu+std::uint32_t(id));
    h=mix(h+channel);
    h=mix(h+std::uint32_t(e));
    return mix(h+std::uint32_t(e>>32));
}
double unit(int id,unsigned channel) { return key(id,0,channel)/4294967296.; }
Tick floor_div(Tick n,Tick d) { return n/d - Tick(n%d < 0); }
double sat(double u) { return std::clamp(u,0.,1.); }
double smooth(double u) { u=sat(u); return u*u*(3.-2.*u); }
// Integral of a cubic smoothstep from zero to clamped position.
double rampArea(double u) { u=sat(u); return u*u*u*(1.-u*.5); }
// C1 flash with ascending 35% and descending 65%. Unit height, area 1/2.
double area(double u) {
    constexpr double rise=.35;
    return u<rise ? rise*rampArea(u/rise) :
           .5-(1.-rise)*rampArea((1.-u)/(1.-rise));
}
double duty(double start,double end,double t,double width) {
    if (!(end>start) || !(width>0) || end<=t || start>=t+width) return 0;
    return sat(width*(area((end-t)/width)-area((start-t)/width))/(end-start));
}
struct Track { Tick phase,period,width; };
Track track(int id) {
    const Tick period=1320+key(id,0,0)%289; // 5.50..6.70 s
    return {Tick(key(id,0,1)%period),period,105+Tick(key(id,0,2)%33)};
}
Tick onset(int id,Track a,Tick k) {
    return a.phase+a.period*k+Tick(key(id,k,3)%61)-30;
}
constexpr Tick delay=2*hz, replyWidth=84;
bool answers(int id,Tick k) { return id%8==0 && key(id,k,4)%3==0; }
struct Point { double x,y,z; }; // right, up from soil, forward in metres
// Synthetic lens study. Each track has a fixed center and a bounded excursion.
Point anchor(int id) {
    // Spread the actors across a 68-degree lens. No adaptation to current view.
    const double z=3.55+5.0*unit(id,5);
    return {z*1.349*(.106+.788*(id+.5)/flyers-.5),0,z};
}
Point pose(int id,double t,double since,double width,double wind) {
    const auto c=anchor(id);
    const double a=.86*t+2*pi*unit(id,6), b=1.27*t+2*pi*unit(id,7);
    const double x=.42*std::sin(a)+.11*std::sin(b)+.12*std::tanh(.5*wind);
    const double z=.40*std::cos(a)+.12*std::cos(b);
    const double dip=smooth((since+.32)/.32);
    const double up=smooth(since/width);
    const double settle=smooth((since-width)/1.18);
    const double y=.56+.055*std::sin(b)-.09*dip+.37*up-.28*settle;
    return {c.x+x,y,c.z+z};
}
double activity(double sun,double wind,double rain,bool reduced) {
    if (reduced || !std::isfinite(sun) || !std::isfinite(wind) ||
        !std::isfinite(rain) || rain<0.) return 0;
    return smooth((1.-sun)/4.)*smooth((sun+12.)/5.)*
           (1.-smooth((std::abs(wind)-1.)/3.))*(1.-smooth(rain/1.5));
}
struct Hit { int id; Point p; double strength; };
struct Frame {
    std::array<Hit,flyers+3> hits{};
    int count=0;
    void push(int id,Point p,double intensity) {
        if (intensity<=0) return;
        require(count<int(hits.size()),"capacity");
        hits[count++]={id,p,intensity};
    }
};
Frame sample(double end,double span,double wind=.55,double visibility=1.) {
    Frame out;
    // Bounded fixture domain. Longer gaps need a fresh short presentation sample.
    if (!std::isfinite(end) || !(span>0.) || span>12 || end<0 || end>hz*86400LL*14 || !std::isfinite(wind)
        || !std::isfinite(visibility) || visibility<=0) return out;
    const double start=end-span;
    for(int id=0;id<flyers;++id) {
        const auto a=track(id);
        const Tick k0=floor_div(Tick(std::floor(start))-a.phase,a.period);
        for (Tick k=k0-1;k<=k0+1;++k) {
            const Tick t=onset(id,a,k);
            const double v=duty(start,end,t,a.width)*sat(visibility);
            if(v>0) {
                const double mid=.5*(std::max(start,double(t))+std::min(end,double(t+a.width)));
                const auto p=pose(id,mid/hz,(mid-t)/hz,double(a.width)/hz,wind);
                out.push(id,p,v*(.76+.24*unit(id,8)));
            }
            if(answers(id,k)) {
                const double r=duty(start,end,t+delay,replyWidth)*sat(visibility);
                if(r>0) {
                    const auto c=anchor(id);
                    out.push(flyers+id/8,{c.x+.22,.32,c.z+.08},.65*r);
                }
            }
        }
    }
    return out;
}
Frame present(scenery::ambient::Instant from,scenery::ambient::Instant to,
              const Frame& held,bool suppress=false,bool cut=false) {
    using namespace scenery::ambient;
    const auto w=interval(from,to,12);
    if(suppress || w.kind==Span::invalid) return {};
    if(!cut && w.kind==Span::held) return held;
    const double end=double(to.tick)+to.fraction;
    return sample(end,cut || w.kind==Span::cut?1.:w.width);
}
void exportStudy() {
    std::cout<<"[";
    for(int j=0;j<frames;++j) {
        auto a=sample((j+1)*(hz/fps),hz/fps);
        if(j)std::cout<<',';
        std::cout<<'[';
        for(int i=0;i<a.count;++i) {
            const auto& e=a.hits[i];
            if(i)std::cout<<',';
            std::cout<<e.id<<','<<std::lround(1000*e.p.x)<<','<<std::lround(1000*e.p.y)
                     <<','<<std::lround(1000*e.p.z)<<','<<std::lround(10000*e.strength);
        }
        std::cout<<']';
    }
    std::cout<<"]\n";
}
// Full-interval integration at arbitrary display cadence, separate from motion.
double energy(int rate) {
    double total=0;
    for(int j=0;j<rate*60;++j) {
        const double a=double(j)*hz/rate,b=double(j+1)*hz/rate;
        for(int id=0;id<flyers;++id) {
            const auto s=track(id);
            for(int k=-1;k<=12;++k)
                total+=(b-a)*duty(a,b,onset(id,s,k),s.width)/hz;
        }
    }
    return total;
}
// Compare the real fractional sampler, including delayed replies,
// amplitudes and uneven intervals. Sum each identity independently.
auto integrated(int rate) {
    std::array<double,flyers+3> total{};
    scenery::ambient::Instant prev{0,0.};
    for(int j=1;j<=rate*60;++j) {
        const Tick numerator=Tick(j)*hz;
        const scenery::ambient::Instant end{std::uint64_t(numerator/rate),double(numerator%rate)/rate};
        const auto interval=scenery::ambient::interval(prev,end,12);
        require(interval.kind==scenery::ambient::Span::continuous,"fractional cadence");
        const auto visible=present(prev,end,{});
        for(int k=0;k<visible.count;++k) {
            const auto& f=visible.hits[k];
            total[f.id]+=f.strength*interval.width/hz;
        }
        prev=end;
    }
    return total;
}
void check() {
    require(key(0,9,3)!=key(8,1,3) && key(0,1,4)!=key(8,9,4),"field separation");
    require(activity(-5,1,0,false)==1 && activity(-5,1,0,true)==0 &&
            activity(6,1,0,false)==0 && activity(-16,1,0,false)==0 &&
            activity(-5,4,0,false)==0 && activity(-5,1,2,false)==0 &&
            activity(-5,std::numeric_limits<double>::quiet_NaN(),0,false)==0,"gates");
    const auto positive=sample(108,12);
    const auto fresh=present({0,0.},{108,.25},{},false,true);
    require(positive.count>0 && !sample(108,13).count && !sample(108,12,.5,0).count &&
            present({108,0.},{108,0.},positive).count==positive.count &&
            !present({108,0.},{108,0.},positive,true).count &&
            fresh.count>0 && fresh.count==sample(108.25,1.).count &&
            fresh.hits[0].strength==sample(108.25,1.).hits[0].strength,"stale, hold and cut");
    require(std::abs(duty(0,120,0,120)-.5)<1e-15 && duty(0,5,5,120)==0 &&
            duty(125,130,5,120)==0,"energy and endpoints");
    Tick shortest=9999,longest=0;
    int pairs=0;
    double rmax=0,hmin=100,hmax=0;
    for(int id=0;id<flyers;++id) {
        auto a=track(id);
        for(int k=-1;k<900;++k) {
            const auto t=onset(id,a,k), gap=onset(id,a,k+1)-t;
            shortest=std::min(shortest,gap); longest=std::max(longest,gap);
            require(gap>=1260 && gap<=1668 && gap>delay+replyWidth,"period");
            for(int j=-6;j<=40;++j) {
                const auto p=pose(id,double(t)/hz+j*.05,j*.05,double(a.width)/hz,3.9);
                const auto c=anchor(id);
                rmax=std::max(rmax,std::hypot(p.x-c.x,p.z-c.z));
                hmin=std::min(hmin,p.y); hmax=std::max(hmax,p.y);
            }
            if(t<0 || t>3600*hz || id%8)continue;
            const auto answer=sample(t+delay+30,8);
            bool found=false;
            for(int j=0;j<answer.count;++j)found|=answer.hits[j].id==flyers+id/8;
            require(found==answers(id,k),"reply identity and delay");
            pairs+=found;
        }
    }
    require(hmin>.40 && hmax<.91 && rmax<.84 && pairs>0,"motion envelope");
    const auto ref=energy(60);
    const auto perTick=integrated(hz);
    double err=0,tickErr=0;
    for(int rate:{24,30,50,60,90,120,144,165}) {
        err=std::max(err,std::abs(energy(rate)-ref));
        const auto ids=integrated(rate);
        for(int j=0;j<flyers+3;++j)
            tickErr=std::max(tickErr,std::abs(ids[j]-perTick[j]));
    }
    require(err<1e-9 && tickErr<1e-9,"display integration");
    long sum=0,idle=0;
    int peak=0;
    constexpr int count=3600*30;
    for(int j=1;j<=count;++j) {
        const auto f=sample(j*8,8);
        idle+=!f.count;
        sum+=f.count;
        peak=std::max(peak,f.count);
        // Check event lookup against a direct independent window search at
        // arbitrary times, including around the shader's 1024 s wrap.
        if(j%173 && std::abs(j-1024*30)>20)continue;
        for(int id=0;id<flyers;++id) {
            const auto a=track(id);
            int expected=0;
            for(int k=-1;k<660;++k) {
                const Tick t=onset(id,a,k);
                expected+=(j*8>t && j*8-8<t+a.width);
            }
            int got=0;
            for(int i=0;i<f.count;++i)got+=f.hits[i].id==id;
            require(got==expected,"seek or event indexing");
        }
    }
    const double ppm=1080/(2*std::tan(25*pi/180));
    std::cout<<std::fixed<<std::setprecision(5)
             <<"onset separation s "<<double(shortest)/hz<<" .. "<<double(longest)/hz
             <<", height m "<<hmin<<" .. "<<hmax<<", excursion max m "<<rmax<<'\n'
             <<"3600 s / 30 fps, mean active "<<double(sum)/count<<", peak "<<peak
             <<", empty % "<<100.*idle/count<<", replies "<<pairs<<'\n'
             <<"60 s unscaled flyer energy "<<ref<<" s, max error "<<std::scientific<<err<<'\n'
             <<"max per-ID error vs 240 Hz, including replies "<<tickErr<<'\n'
             <<std::fixed<<"3 mm projected px at 5/20/160 m: "<<.003*ppm/5<<" / "<<.003*ppm/20<<" / "<<.003*ppm/160<<'\n'
             <<"PASS firefly offline fixture\n";
}
} // namespace
int main(int argc,char** argv) {
    if(argc==2 && std::string_view(argv[1])=="--json") { exportStudy(); return 0; }
    if(argc!=1)return 2;
    check();
    return 0;
}
