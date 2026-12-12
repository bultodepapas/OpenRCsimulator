// Portable contract probes for ambient passes. No app hooks.
#include "TransientPass.hpp"
#include "AmbientPolicy.hpp"
#include <cstdio>
#include <cstdlib>
#include <type_traits>

namespace {
using namespace scenery::transient;
void check(bool yes,const char* name) {
    if(!yes) { std::fprintf(stderr,"FAIL %s\n",name); std::exit(1); }
}
void publication() {
    using namespace scenery::ambient;
    const Stamp target{9,4,2,5,45,1,11,3};
    const Header h{target,1,2};
    const Packet p{h,h,{17,20},{.25,.75}};
    check(validate(target,target,p)==Action::apply,"fresh pair");
    for(unsigned i=0;i<8;++i) {
        Stamp old=target;
        std::uint64_t* fields[]={&old.session,&old.transition,&old.field,&old.settings,
                     &old.tick,&old.view,&old.serial,&old.revision};
        --*fields[i];
        Packet mixed=p;
        mixed.poses.stamp=old;
        check(validate(target,old,mixed)==Action::ignore &&
              validate(target,target,mixed)==Action::hide,"mixed or late");
    }
    Packet bad=p;
    bad.ids.count=3;
    check(validate(target,target,bad)==Action::hide,"bad length");
    bad=p;
    bad.weight[1]=NAN;
    check(validate(target,target,bad)==Action::hide,"nonfinite");
    bad=p;
    bad.id[1]=bad.id[0];
    check(validate(target,target,bad)==Action::hide,"duplicate identity");
    Upload u;
    check(!u.needed(target,false) && u.needed(target,true) &&
          u.needed(target,true),"query acknowledged upload");
    u.finish(target,target,false);
    check(u.needed(target,true),"retry");
    auto edit=target;
    ++edit.serial;
    ++edit.revision;
    u.finish(edit,target,true);
    check(u.needed(edit,true),"stale success");
    u.finish(edit,edit,true);
    u.finish(edit,target,true);
    check(!u.needed(edit,true),"old completion changed new image");
    ++edit.revision;
    ++edit.serial;
    check(!u.needed(edit,false) && u.needed(edit,true),"hidden change");
    u.finish(edit,edit,true);
    u.detach();
    check(u.needed(edit,true),"reattach");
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
    Record corrupt=r;
    corrupt.deadline=lockout;
    check(r.deadline==2769099 && loadable(r,key,8,8,0,true) &&
          !loadable(corrupt,key,8,8,0,true) && !loadable(r,key,7,8,0,true) &&
          !loadable(r,key,8,8,0,false) && !loadable(r,key+1,8,8,0,true),"load gate");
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
        check(loadable(next,key,i+1,i+1,old,true),"committed deadline");
        Record early=next;
        --early.deadline;
        check(!loadable(early,key,i+1,i+1,old,true),"short deadline");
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
