// Portable contract probes for ambient passes. No app hooks.
#include "TransientPass.hpp"
#include <cstdio>
#include <cstdlib>
#include <type_traits>

namespace {
using namespace scenery::transient;
void check(bool yes,const char* name) {
    if(!yes) { std::fprintf(stderr,"FAIL %s\n",name); std::exit(1); }
}
struct Stamp {
    U session,transition,scene,settings,serial;
};
struct View {
    Stamp stamp;
    double weight;
    unsigned draws;
};
bool accept(Stamp s,View v) {
    const Stamp a=v.stamp;
    return s.session==a.session && s.transition==a.transition && s.scene==a.scene &&
           s.settings==a.settings && a.serial==s.serial && std::isfinite(v.weight) &&
           v.weight>=0 && v.weight<=1 && v.draws<=5;
}
void publication() {
    const Stamp target{9,4,2,5,11};
    const View v{target,1.,1};
    check(accept(target,v),"fresh");
    for(Stamp bad:{Stamp{8,4,2,5,11},Stamp{9,3,2,5,11},Stamp{9,4,1,5,11},
                   Stamp{9,4,2,4,11},Stamp{9,4,2,5,10}})
        check(!accept(bad,v),"stale");
    check(!accept(target,{target,NAN,1}) && !accept(target,{target,.5,6}),"bad packet");
    // A refresh can consume the engine change flag before the frame is presented.
    U desired=1,uploaded=1;
    const auto needsUpload=[&](bool moved,bool visible) {
        if(moved) ++desired;
        if(!visible || desired==uploaded) return false;
        uploaded=desired;
        return true;
    };
    ++desired;
    check(needsUpload(false,true) && !needsUpload(false,true),"held appearance");
    check(!needsUpload(true,false) && needsUpload(false,true),"hidden changes");
    check(!needsUpload(false,true),"duplicate upload");
}

void timing() {
    static_assert(std::is_trivially_copyable<Record>::value);
    constexpr U count=1000000, key=614219;
    U total=0, pairs=0, shortest=std::numeric_limits<U>::max();
    for(U i=0;i<count;++i) {
        const U gap=interval(key,i);
        shortest=std::min(shortest,gap);
        total+=gap;
        pairs+=paired(key,i);
    }
    const double mean=double(total)/count/hz;
    check(shortest>=lockout && std::abs(mean-14400.)<144.,"interval distribution");
    check(pairs>=9500 && pairs<=10500,"multiplicity");
    std::printf("Clock samples %llu, mean %.4f s, minimum %llu ticks, paired %llu\n",
        static_cast<unsigned long long>(count),mean,
        static_cast<unsigned long long>(shortest),static_cast<unsigned long long>(pairs));
    Record r=initial(key);
    Due event{};
    bool sawPair=false;
    for(U i=0;i<1000;++i) {
        check(valid(r) && r.ordinal==i,"saved record");
        const U old=r.deadline, want=old+interval(key,i+1);
        while(r.elapsed+1<old) {
            Record loaded=r;
            const U step=std::min<U>(old-loaded.elapsed-1,1+mix(loaded.elapsed)%48000);
            check(propose(loaded,step,event)==Result::idle,"restart credit");
            r=loaded;
        }
        check(propose(r,0,event)==Result::idle && r.deadline==old,"pause");
        Record next=r;
        const U catchup=1+i%12;
        check(propose(next,catchup,event)==Result::due && r.elapsed==old-1,"transaction");
        check(event.at==old && event.ordinal==i && event.age==catchup-1,"due identity");
        const auto p=route(key,i,true);
        const auto pass=atDeadline(event,true);
        for(bool second:{false,true}) {
            const Pose x=sampleAt(pass,next.elapsed,second);
            const Pose y=evaluate(p,double(catchup-1)/hz,second);
            check(x.pos.n==y.pos.n && x.pos.e==y.pos.e && x.pos.h==y.pos.h &&
                  x.coverage==y.coverage,"batch changed pose");
        }
        sawPair|=p.pair && catchup>1;
        check(next.deadline==want && next.elapsed-old==catchup-1,"lost ticks");
        r=next;
        check(propose(r,0,event)==Result::idle,"repeat reveal");
    }
    Record delayed=initial(key);
    delayed.elapsed=delayed.deadline-1;
    check(sawPair && propose(delayed,lockout-1,event)==Result::due &&
          sampleAt(atDeadline(event,true),delayed.elapsed).coverage==0,"expired batch");
    Record broken=r;
    broken.version=0;
    check(propose(broken,1,event)==Result::invalid && propose(r,lockout,event)==Result::invalid,"invalid clock");
    const U max=std::numeric_limits<U>::max();
    Record limit{key,2,max-8,max-2};
    check(propose(limit,7,event)==Result::invalid && limit.elapsed==max-8,"overflow");
}
double distance(V a,V b) { return std::hypot(a.n-b.n,a.e-b.e,a.h-b.h); }
void paths() {
    unsigned seen[2]{};
    for(int night:{0,1}) for(unsigned j=0;j<8192;++j) {
        const Path p=route(8172,j,night);
        check(p.times.back()>=2 && p.times.back()<=18 && p.style<=5,"timing");
        seen[night]|=1U<<p.style;
        if(p.style!=1) {
            const double t=p.times[3],dt=1.e-5;
            const V middle=evaluate(p,t).pos;
            check(distance(middle,evaluate(p,t-dt).pos)/dt<1 &&
                  distance(middle,evaluate(p,t+dt).pos)/dt>500,"departure speed");
        }
        if(p.pair) {
            double last=-1;
            for(int i=0;i<=64;++i) {
                const auto x=evaluate(p,p.times[2]*i/64.,true);
                check(x.phase>=last,"phase reversal");
                last=x.phase;
            }
        }
        for(unsigned k=1;k<5;++k) {
            check(p.times[k]>p.times[k-1],"unordered knots");
            if(k<4) {
                const auto left=evaluate(p,p.times[k]-1.e-8);
                const auto right=evaluate(p,p.times[k]+1.e-8);
                check(distance(left.pos,right.pos)<1.e-4,"discontinuity");
            }
        }
        for(double a:{0.,.25,.5,.75,1.}) {
            const double t=a*p.times[4];
            const Pose x=evaluate(p,t);
            check(x.coverage>=0 && x.coverage<=1 && std::isfinite(x.pos.h),"coverage");
            if(a==0 || a==1) check(x.coverage==0,"edge");
            if(a==.5) {
                const Pose y=evaluate(p,t,true);
                check(p.pair ? distance(x.pos,y.pos)>12 : y.coverage==0,"instance");
            }
        }
    }
    check(seen[0]==55 && seen[1]==63,"light selection");
    for(Point p:profile) check(std::hypot(p.r,p.h)<=6,"swept radius");
    for(int j=0;j<64;++j) check(sectorGain(j/64.,.4,4.6)==.5,"undersampled rim");
    std::puts("PASS stamps, refresh, split sessions and 16384 route fixtures");
}
}
int main() {
    publication();
    timing();
    paths();
}
