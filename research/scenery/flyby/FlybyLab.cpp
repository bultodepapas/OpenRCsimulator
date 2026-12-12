// SC-FLYBY. Standalone reference calculations and original listening study.
// Compile with the shared runner. No application hooks or scene ownership.
#include "../AmbientPolicy.hpp"
#include <array>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <string_view>

namespace study {
constexpr double pi=3.14159265358979323846, deg=pi/180., hz=240.;
constexpr double length=32.73, span=16.94, eye=1.7;
constexpr int rate=24000, frames=rate*3/2;
constexpr int halfWindow=12;
using U=std::uint64_t;

void test(bool ok,const char* msg) {
    if(!ok) { std::fprintf(stderr,"Flyby: %s\n",msg); std::exit(1); }
}
struct Path {
    double north, height, mach, sound;
    double speed() const {return sound*mach;}
    double offset() const {return std::hypot(north,height-eye);}
};
struct Cone {
    double emit=0.,arrival=0.;
    bool valid=false;
};
Cone crossing(Path p) {
    if(!(p.mach>1. && p.sound>0. && p.height>eye && p.north>0.) ||
       !std::isfinite(p.speed()) || !std::isfinite(p.offset())) return {};
    const double k=std::sqrt((p.mach-1.)*(p.mach+1.));
    const double tangent=-p.offset()/(p.speed()*k);
    const double arrive=p.offset()*k/p.speed();
    if(!(tangent>=-halfWindow && tangent<0. && arrive>0. && arrive<halfWindow)) return {};
    return {tangent,arrive,true};
}
struct View { double x,y,pixels,spanY,seconds,tail,step; };
View project(Path p,int w,int h,double vfov,double pitch,double time,int direction) {
    const double f=.5*h/std::tan(.5*vfov*deg);
    const double s=std::sin(pitch), c=std::cos(pitch), dh=p.height-eye;
    const double z=p.north*c+dh*s;
    const auto row=[&](double n){return .5*h-f*(dh*c-n*s)/(n*c+dh*s);};
    return {.5*w+direction*time*p.speed()*f/z,row(p.north),f*length/z,
            row(p.north+span*.5)-row(p.north-span*.5),w*z/(f*p.speed()),
            (.5*w*z/f+.5*length)/p.speed(),p.speed()*f/(60.*z)};
}
// Presentation witness, in signed ticks relative to closest approach.
// Count only intervals with two positive endpoints and confirmed continuity.
// Gaps between sightings earn nothing. Normal exit preserves earned ticks.
struct Witness {
    int last=-halfWindow*240,credit=0;
    bool clear=false;
    void observe(int now,bool visible,bool intervalClear) {
        if(now<last || now>halfWindow*240) return; // filter stale packets
        const int dt=now-last;
        if(dt<=12 && clear && visible && intervalClear)
            credit=std::min(60,credit+dt);
        last=now;
        clear=visible;
    }
    bool armed() const {return credit==60;}
};
// One current ticket. Filter stale callbacks by generation and ID before this call.
// Tick arguments are relative to the integral closest-approach tick.
struct Receipt {
    int last;
    bool terminal=false;
    explicit Receipt(int armedTick):last(armedTick) {}
    bool advance(int tick,int due,bool continuous,bool allowed) {
        if(terminal || tick==last) return false;
        if(!continuous || tick<last || tick-last>12 || due<=last) {
            terminal=true;
            return false;
        }
        last=tick;
        if(tick<due) return false;
        terminal=true; // A muted or unobserved passage is still consumed.
        return allowed;
    }
};
// Gap endpoints and center are whole seconds. Inputs are relative to bucket j.
struct Gap { int lo,hi; };
Gap freeCenters(int previous,int following) {
    return {previous+270+halfWindow+2,600+following-180-halfWindow-2};
}
U mix(U x) {
    x=(x^(x>>30))*UINT64_C(0xbf58476d1ce4e5b9);
    x=(x^(x>>27))*UINT64_C(0x94d049bb133111eb);
    return x^(x>>31);
}
double hours(U key,U ordinal) {
    const auto bits=mix(mix(key^UINT64_C(0x5343464c59425901))+ordinal);
    return std::min(std::nextafter(8.,4.),4.+4.*double(bits>>11)*0x1.0p-53);
}
double initialHours(U key) {
    const double u=double(mix(key^UINT64_C(0x8fd2a03c409fd361))>>11)*0x1.0p-53;
    const double v=double(mix(key^UINT64_C(0xbeb7187167d1fc21))>>11)*0x1.0p-53;
    return std::sqrt(16.+48.*u)*v;
}
void checks(Path p,double pitch) {
    const auto cone=crossing(p);
    const auto v=project(p,1920,1080,50,pitch,0.,1);
    test(cone.valid && std::abs(cone.arrival-2.42169753338)<1e-9,"arrival");
    test(std::abs(v.pixels-37.64337)<1e-5 && std::abs(v.spanY-6.546511)<1e-6 &&
         std::abs(v.y-175.147914)<1e-6 && std::abs(v.seconds-3.066102)<1e-6,"projection");
    test(!crossing({1000,340,1.,340}).valid && !crossing({1000,340,1.00001,340}).valid &&
         !crossing({1000,340,1.6,NAN}).valid && !crossing({1000,340,1.6,0.}).valid,"domain");
    int paths=0;
    for(double c:{325.,p.sound,353.}) for(double n:{900.,1000.,1100.})
    for(double h:{300.,340.,380.}) for(double m:{1.45,1.6,1.75}) {
        Path q{n,h,m,c};
        const auto z=crossing(q);
        test(z.valid,"finite passage");
        // Independent numerical minimum of emission time plus propagation.
        const auto received=[&](double t){return t+std::hypot(q.offset(),q.speed()*t)/q.sound;};
        double a=-halfWindow,b=0.;
        for(int i=0;i<90;++i) {
            const double l=(2*a+b)/3.,r=(a+2*b)/3.;
            if(received(l)<received(r)) b=r; else a=l;
        }
        test(std::abs(received(.5*(a+b))-z.arrival)<1e-10 &&
             std::abs(received(z.emit)-z.arrival)<1e-10,"independent tangent");
        ++paths;
    }
    const int due=int(std::ceil(cone.arrival*hz));
    test(due==582,"first accepted tick");
    int clocks=0;
    for(int rateHz:{24,30,50,60,90,120,144,165,240,360}) for(int phase=0;phase<rateHz;++phase) {
        Receipt r{0};
        int count=0;
        for(int frame=1;frame<=4*rateHz;++frame) {
            const int now=(frame*240+phase)/rateHz;
            if(r.advance(now,due,true,true)) {
                test(now>=due && now<due+12,"late receipt");
                ++count;
            }
        }
        test(count==1 && r.terminal,"single arrival");
        ++clocks;
    }
    for(int mode=0;mode<4;++mode) {
        Receipt r{due-1};
        test(!r.advance(due-1,due,true,true),"hold");
        const int now=mode==0?due-3:mode==1?due+12:due;
        test(!r.advance(now,due,mode!=2,mode!=3) && r.terminal &&
             !r.advance(due+1,due,true,true),"rewind, gap, cut or mute");
    }
    Witness witness;
    witness.observe(-100,true,false);
    for(int t=-99;t<=-41;++t) witness.observe(t,true,true);
    witness.observe(-41,true,true);
    witness.observe(-42,true,true);
    test(!witness.armed() && witness.credit==59,"held or stale evidence");
    witness.observe(-30,false,false);
    witness.observe(-24,true,true);
    witness.observe(-3,true,true);
    test(!witness.armed(),"occlusion or gap contributed");
    witness.observe(-2,true,true);
    witness.observe(0,false,false);
    test(witness.armed(),"normal exit lost receipt");
    Witness early;
    for(int t=-200;t<=-140;t+=10) early.observe(t,true,true);
    test(early.armed(),"approach witness");
    Receipt approach{-140};
    int delivered=0;
    for(int t=-139;t<=due+1;++t) {
        early.observe(t,t<360,true);
        if(approach.advance(t,due,true,early.armed())) {
            test(t==due && !early.clear,"offscreen arrival");
            ++delivered;
        }
    }
    test(delivered==1,"negative arming tick or duplicate delivery");
    int gaps=0;
    for(int a=120;a<=240;++a) for(int b=120;b<=240;++b) {
        const auto g=freeCenters(a,b);
        test(g.hi>=g.lo && g.lo-halfWindow>=a+272 &&
             g.hi+halfWindow<=600+b-182,"reservation");
        ++gaps;
    }
    double mean=0.,residual=0.;
    for(U i=0;i<100000;++i) {
        const double h=hours(913,i);
        test(h>=4. && h<8.,"cooldown bounds");
        mean+=h/100000.;
        const double first=initialHours(i);
        test(first>=0. && first<8.,"first duration");
        residual+=first/100000.;
    }
    test(std::abs(mean-6.)<.025 && std::abs(residual-28./9.)<.035,"pacing");
    // The new pass replaces traffic for the duration of its reservation.
    for(unsigned cap=0;cap<=10;++cap) {
        scenery::ambient::Wants w{4,1,true,true,false,false,false,true,true,true,false};
        const auto g=scenery::ambient::allocate(w,cap);
        const bool expected=cap==1 || cap==3 || cap==4 || cap>=6;
        test(g.body==expected && !g.ice && g.total()<=std::min(8U,cap),"traffic slot");
        const auto solo=scenery::ambient::allocate({0,0,false,true,false,false,false,false,false,false,false},cap);
        test(solo.body==(cap>0) && solo.total()==unsigned(cap>0),"body alone");
    }
    std::printf("Flyby: %d cone minima, %d presentation clock phases, %d traffic gaps\n",paths,clocks,gaps);
    std::printf("100000 synthetic cooldowns, mean %.6f eligible h, initial residual %.6f h\n",mean,residual);
    std::printf("Pilot height %.2f m, closest slant %.3f m, elevation %.3f deg, speed %.3f m/s\n",
                eye,p.offset(),std::atan2(p.height-eye,p.north)/deg,p.speed());
    for(int h:{720,1080,2160}) {
        const int w=h*16/9;
        const auto d=project(p,w,h,50.,pitch,0.,1);
        const auto e=project(p,w,h,50.,pitch,.5*d.seconds,1);
        const auto f=project(p,w,h,50.,pitch,.5*d.seconds,-1);
        test(std::abs(e.x-w)<1e-8 && std::abs(f.x)<1e-8,"two screen directions");
        std::printf("%d x %d: y %.2f, length %.2f, projected span %.2f, step %.2f px at 60 Hz\n",
                    w,h,d.y,d.pixels,d.spanY,d.step);
    }
    std::printf("Center crossing %.6f s, centerline tail exit +%.6f s, tangent %.6f s, arrival +%.6f s, tick %d, gap %.6f s\n",
                v.seconds,v.tail,cone.emit,cone.arrival,due,cone.arrival-v.tail);
}

using Clip=std::array<std::int16_t,frames>;
// Original, intentionally quiet mono sketch. Two edges in a single sound.
// The levels are digital study settings, not measured aircraft pressure.
Clip render() {
    Clip out{};
    double low=0.,mid=0.,last=0.,hp=0.;
    for(int i=0;i<frames;++i) {
        const double t=double(i)/rate;
        const double n=double(mix(17+U(i))>>11)*0x1.0p-52-1.;
        low+=.027*(n-low);
        mid+=.19*(n-mid);
        const auto edge=[&](double delay,double k) {
            const double u=t-delay;
            if(u<=0.) return 0.;
            return (1.-std::exp(-u*1600.))*
                (.7*std::sin(2*pi*(87.-25.*u)*u*k)*std::exp(-23.*u)
                +.44*std::sin(2*pi*136.*u*k)*std::exp(-44.*u)
                +mid*1.5*std::exp(-66.*u)+low*2.4*std::exp(-8.*u));
        };
        double x=edge(0.,1.)+.56*edge(.078,.89)+.17*edge(.174,.83)
                 +low*.9*(1.-std::exp(-t*23.))*std::exp(-3.9*t);
        hp=.994*(hp+x-last); last=x;
        const double fade=std::clamp((frames-1-i)/1200.,0.,1.);
        out[i]=std::int16_t(std::lround(32767.*.20*fade*std::tanh(hp)));
    }
    return out;
}
void audioCheck(const Clip& clip) {
    double peak=0.,sum=0.,early=0.,second=0.,tail=0.;
    for(int i=0;i<frames;++i) {
        const double x=clip[i]/32768.;
        peak=std::max(peak,std::abs(x));
        sum+=x;
        if(i<rate*.04) early+=x*x;
        if(i>=rate*.078 && i<rate*.118) second+=x*x;
        if(i>frames-rate*.04) tail+=x*x;
    }
    test(peak>.10 && peak<=.201 && std::abs(sum/frames)<.0001 && clip.front()==0 && clip.back()==0 &&
         early>second && second>0.05*early && tail<.001*early,"dry audio envelope");
    std::printf("Mono %d Hz, %d samples, peak %.3f dBFS, second/first 40 ms energy %.4f\n",
                rate,frames,20.*std::log10(peak),second/early);
}
void exportStudy(Path p,double pitch,const Clip& clip) {
    const auto v=project(p,1920,1080,50.,pitch,0.,1);
    const auto b=crossing(p);
    std::printf("{\"north\":%.12g,\"height\":%.12g,\"eye\":%.12g,\"mach\":%.12g,"
                "\"speed\":%.12g,\"length\":%.12g,\"span\":%.12g,\"pitch\":%.12g,"
                "\"arrival\":%.12g,\"exit\":%.12g,\"enter\":%.12g,\"rate\":%d,\"pcm\":\"",
                p.north,p.height,eye,p.mach,p.speed(),length,span,pitch,
                b.arrival,v.tail,-v.tail,rate);
    constexpr char alphabet[]="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    const auto byte=[&](int i){return (unsigned(std::uint16_t(clip[i/2]))>>(8*(i%2)))&255U;};
    static_assert((2*frames)%3==0);
    for(int i=0;i<frames*2;i+=3) {
        unsigned v=(byte(i)<<16)|(byte(i+1)<<8)|byte(i+2);
        for(int shift:{18,12,6,0}) std::putchar(alphabet[(v>>shift)&63]);
    }
    std::puts("\"}");
}
}
int main(int argc,char** argv) {
    using namespace study;
    const Path reference{1000.,340.,1.60,std::sqrt(1.4*287.05*288.15)};
    const double pitch=std::atan2(8.-eye,300.);
    const auto clip=render();
    if(argc==2 && std::string_view(argv[1])=="--json") {
        exportStudy(reference,pitch,clip);
        return 0;
    }
    if(argc!=1) return 2;
    checks(reference,pitch);
    audioCheck(clip);
    std::puts("PASS offline flyby arithmetic and dry cue");
}
