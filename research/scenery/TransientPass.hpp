#pragma once
// Offline design fixture. No engine, file I/O, player controls or vehicle state.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <limits>

namespace scenery::transient {
using U = std::uint64_t;
constexpr U hz=240, lockout=45*60*hz;
constexpr double tau=6.2831853071795864769;

inline U mix(U x) noexcept {
    x=(x^(x>>30))*UINT64_C(0xbf58476d1ce4e5b9);
    x=(x^(x>>27))*UINT64_C(0x94d049bb133111eb);
    return x^(x>>31);
}
inline double draw(U key,U ordinal,U purpose) noexcept {
    const U x=mix(key+UINT64_C(0x5452414e530001))^mix(ordinal+0x715U);
    return static_cast<double>(mix(x+purpose*UINT64_C(0x9e3779b97f4a7c15))>>11)*0x1.0p-53;
}
inline U interval(U key,U ordinal) noexcept {
    constexpr double p=1./(4*3600*hz-lockout+1);
    return lockout+static_cast<U>(std::floor(std::log1p(-draw(key,ordinal,1))/std::log1p(-p)));
}

// Persist individual fields, never struct padding. Validate the enclosing
// profile's integrity on load. Only eligible, newly committed live ticks count.
struct Record {
    U key, ordinal, elapsed, deadline;
    unsigned version=1;
};
inline Record initial(U key) noexcept { return {key,0,0,interval(key,0)}; }
inline bool valid(Record c) noexcept {
    return c.version==1 && c.deadline>=lockout && c.elapsed<c.deadline &&
        c.deadline-c.elapsed<=104000000 && c.ordinal!=std::numeric_limits<U>::max();
}
// Cold path only. The enclosing profile must authenticate the record and
// supply the trusted revision and predecessor, independently of the payload.
inline bool loadable(Record c,U key,U revision,U trustedRevision,
                     U predecessor,bool intact) noexcept {
    if(!intact || !valid(c) || c.key!=key || revision!=trustedRevision ||
       (c.ordinal==0 && predecessor!=0) || predecessor>c.elapsed ||
       (c.ordinal>0 && predecessor/c.ordinal<lockout)) return false;
    const U delta=interval(key,c.ordinal);
    return c.deadline-predecessor==delta;
}
enum class Result { invalid, idle, due };
struct Due { U key,ordinal,at,age; };
// Call on a copy. Persist the proposed next record before showing a due
// event, even if route validation will later suppress that event.
inline Result propose(Record& c,U delta,Due& due) noexcept {
    due={};
    if(!valid(c) || delta>=lockout || delta>std::numeric_limits<U>::max()-c.elapsed)
        return Result::invalid;
    const U next=c.elapsed+delta;
    if(next<c.deadline){ c.elapsed=next; return Result::idle; }
    const U gap=interval(c.key,c.ordinal+1);
    if(gap>std::numeric_limits<U>::max()-c.deadline ||
       c.ordinal==std::numeric_limits<U>::max()-1) return Result::invalid;
    due={c.key,c.ordinal,c.deadline,next-c.deadline};
    c={c.key,c.ordinal+1,next,c.deadline+gap};
    return Result::due;
}

struct V { double n,e,h; };
inline V operator+(V a,V b) noexcept { return {a.n+b.n,a.e+b.e,a.h+b.h}; }
inline V operator*(V a,double s) noexcept { return {a.n*s,a.e*s,a.h*s}; }
inline double ramp(double s) noexcept {
    s=std::clamp(s,0.,1.);
    return s*s*(3.-2.*s);
}
struct Path {
    std::array<V,5> knots;
    std::array<double,5> times;
    V separation;
    unsigned style;
    bool pair;
};
inline bool paired(U key,U ordinal) noexcept { return draw(key,ordinal,2)<.01; }
inline Path route(U key,U ordinal,bool night) noexcept {
    const auto pick=[&](U tag){return draw(key,ordinal,tag);};
    // Keep independent keys for timing, route family and placement.
    double d=pick(3)*(night?100.:90.);
    if(!night && d>=80) d+=10;
    const unsigned style=d<40?0:d<65?1:d<80?2:d<90?3:d<97?4:5;
    const double angle=tau*pick(4), elevation=(12+10*pick(5))*tau/360.;
    const V radial{std::cos(angle)*std::cos(elevation),std::sin(angle)*std::cos(elevation),
                   std::sin(elevation)};
    const V side=V{-std::sin(angle),std::cos(angle),0}*(pick(6)<.5?-1.:1.);
    const V up{0,0,1};
    const double r=pick(7);
    const double range=style==5?100+100*r:style==2?250+350*r:
                       style==0?2000+3000*r:800+1400*r;
    const double duration=style==1?2+3*pick(8):7+11*pick(8);
    const V center=radial*range;
    const V arrival=(style==2 || style==5)?radial*(range+600):center+side*(-.32*range);
    const V leave=style==5?up*1600:side*1650+up*640;
    const bool fast=style==1;
    const V start=fast?center+side*(-1100):arrival;
    const V a=fast?center+side*(-490):center;
    const V b=fast?center+side*260:center+side*1.8+up*.6;
    const V c=fast?center+side*635:style==4?b+side*(-340)+up*75:b+leave*.09;
    const V end=fast?center+side*1100:b+leave;
    const double exit=fast?.83*duration:duration-1.5;
    return {{start,a,b,c,end},{0.,.27*duration,fast?.60*duration:exit-.7,exit,duration},
            side*30+up*7,style,paired(key,ordinal)};
}

struct Pose { V pos; double tilt, coverage, rim, phase; };
// Validate swept segments (including both offsets) with the field before
// presentation. Sample absolute age. No interpolation across IDs or cuts.
inline Pose evaluate(const Path& r,double age,bool second=false) noexcept {
    if(!(age>=0 && age<r.times[4]) || (second&&!r.pair)) return {};
    unsigned i=0;
    while(i<3 && age>=r.times[i+1]) ++i;
    double u=(age-r.times[i])/(r.times[i+1]-r.times[i]);
    if(r.style!=1 && i!=3) u=ramp(u);
    V p=r.knots[i]*(1.-u)+r.knots[i+1]*u;
    if(second) p=p+r.separation;
    const double remaining=r.times[4]-age;
    const double push=ramp((age-r.times[2])/(r.times[3]-r.times[2]));
    const double fade=ramp(age/.32)*ramp(remaining/.28);
    const double sync=ramp(age/r.times[2]);
    // Smoothstep's maximum slope is 1.5. Keep the correction below 0.32 turns/s.
    const double offset=second ? std::min(.5,.20*r.times[2]) : 0.;
    return {p,.21*push,fade,.35+.55*push,.32*age+offset*(1.-sync)};
}
// Select once from the sky at the deadline. Later sky edits change only shading.
struct Passage { U origin; Path path; };
inline Passage atDeadline(const Due& event,bool nightAtDeadline) noexcept {
    return {event.at,route(event.key,event.ordinal,nightAtDeadline)};
}
inline Pose sampleAt(const Passage& pass,U tick,bool second=false) noexcept {
    if(tick<pass.origin || tick-pass.origin>=18*hz) return {};
    return evaluate(pass.path,double(tick-pass.origin)/hz,second);
}
// Radius and signed height in metres, shared by the view levels.
// Revolve once at load time, collapse pole rings, reuse the seam.
struct Point { double r,h; };
constexpr std::array<Point,13> profile{{
    {0,-1.08},{1.65,-1.08},{2.2,-.76},{4.0,-.54},{5.52,-.29},{5.94,-.12},
    {6,0},{5.94,.16},{5.20,.38},{3.4,.70},{2.35,.85},{1.82,1.72},{0,2.03}
}};
// Continuous grating reference only. Sampling it at fixed window centres aliases.
inline double sectorGain(double azimuthTurns,double phase,double minorPixels) noexcept {
    const double resolution=ramp((minorPixels*tau/32.-1.)/2.);
    const double wave=.5+.5*std::cos(tau*(16*azimuthTurns-phase));
    return .5+resolution*(wave-.5);
}
} // namespace scenery::transient
