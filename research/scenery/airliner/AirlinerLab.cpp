// SC-JET-00. Offline arithmetic tests for one ambient twinjet. No game hooks.
// Run commands from docs/research/scenery-investigations/SC-JET-00/README.md.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <type_traits>

namespace jet {
using U = std::uint64_t;
constexpr double pi = 3.14159265358979323846;
constexpr double rad = pi/180., speed = 231.5, length = 37.57, span = 34.1;
constexpr double height = 10668., eye = 1.7, nearGap = span/speed;
constexpr int tickHz = 240, bucket = 600, half = 180, maxLife = 90;
constexpr double proxyLimit = 18000.;
constexpr int intervals = 48;
static_assert(bucket-120 > 2*half+maxLife);
static_assert(240+half+maxLife < bucket);
static_assert(120+bucket-half > 0);

void check(bool ok, const char* name) {
    if (!ok) { std::fprintf(stderr, "FAIL %s\n", name); std::exit(1); }
}
// Local north, east, up in metres. Production converts at the NED boundary.
struct V { double n=0., e=0., h=0.; };
V operator+(V a,V b) { return {a.n+b.n,a.e+b.e,a.h+b.h}; }
V operator-(V a,V b) { return {a.n-b.n,a.e-b.e,a.h-b.h}; }
V operator*(V a,double k) { return {a.n*k,a.e*k,a.h*k}; }
double dot(V a,V b) { return a.n*b.n+a.e*b.e+a.h*b.h; }
double norm(V a) { return std::sqrt(dot(a,a)); }

U mix(U x) {  // SplitMix64 finalizer. Unsigned wrap is intentional.
    x=(x^(x>>30))*UINT64_C(0xbf58476d1ce4e5b9);
    x=(x^(x>>27))*UINT64_C(0x94d049bb133111eb);
    return x^(x>>31);
}
double choice(U seed,U slot,U purpose) {
    const U key=mix(seed+UINT64_C(0x53434a4554000001)) ^ mix(slot+0x46c1U);
    return static_cast<double>(mix(key+purpose*UINT64_C(0x9e3779b97f4a7c15))>>11)*0x1.0p-53;
}
U center(U seed,U slot) {
    return slot*bucket+120+static_cast<U>(121*choice(seed,slot,1));
}
struct Window { bool live=false; U slot=0; double t=0; };
Window window(U seed,U tick) {
    const U k=tick/(bucket*tickHz);
    for (U j=k;j<=k+1;++j) {
        // Subtract within the bucket, before any floating conversion.
        const auto local=static_cast<int>(tick%(bucket*tickHz));
        const auto anchor=static_cast<int>(center(seed,j)-k*bucket);
        const int delta=local-anchor*tickHz;
        if (delta>=-half*tickHz && delta<(half+maxLife)*tickHz)
            return {true,j,delta/double(tickHz)};
    }
    return {};
}
enum class Kind { bare, shortWake, broken, longWake };
struct Pass {
    V p, ground, wind;
    Kind kind;
    double life, gapCenter;
    V at(double t) const { return p+ground*t; }
    V parcel(double t,double age) const { return at(t)-(ground-wind)*age; }
};
static_assert(std::is_trivially_copyable<Pass>::value);
bool validWind(V w) {
    return w.h==0. && std::isfinite(w.n) && std::isfinite(w.e) && norm(w)<=50.+1e-10;
}
Pass build(double heading,double b,V w,Kind kind,double gap) {
    check(validWind(w),"invalid test wind");
    const V u{std::cos(heading),std::sin(heading),0}, q{u.e,-u.n,0};
    const double cross=dot(q,w);
    const double vg=dot(w,u)+std::sqrt(speed*speed-cross*cross);
    return {q*b+V{0,0,height},u*vg,w,kind,
            kind==Kind::bare ? 0. : (kind==Kind::shortWake ? 12. : maxLife),gap};
}
Pass makePass(U seed,U slot,V w) {
    const double k=choice(seed,slot,2), a=choice(seed,slot,3);
    const double offset=choice(seed,slot,4)<.70 ? 22000.+7000.*a : 5000.+8000.*a;
    const Kind kind=k<.40 ? Kind::bare : k<.60 ? Kind::shortWake :
                         k<.85 ? Kind::broken : Kind::longWake;
    const double side=choice(seed,slot,7)<.5 ? -1. : 1.;
    return build(2*pi*choice(seed,slot,5),side*offset,w,kind,60.*choice(seed,slot,6)-30.);
}
double ramp(double a,double b,double x) {
    const double f=std::clamp((x-a)/(b-a),0.,1.);
    return f*f*(3.-2.*f);
}
double plane(double t) { return 1.-ramp(150.,half,std::abs(t)); }
double emission(const Pass& p,double sourceTime) {
    if (p.kind==Kind::bare) return 0.;
    const double wet=p.kind==Kind::broken ? ramp(6.,10.,std::abs(sourceTime-p.gapCenter)) : 1.;
    return plane(sourceTime)*wet;
}
double alpha(const Pass& p,double t,double age) {
    if (age<=nearGap || age>=p.life) return 0.;
    return emission(p,t-age)*ramp(nearGap,.85,age)*(1.-ramp(.55*p.life,p.life,age));
}
V proxy(V r) {  // Camera-relative. Depth is deliberately compressed only at distance.
    const double d=norm(r);
    return d<=proxyLimit ? r : r*(proxyLimit/d);
}
struct Pixel { double x,y,z; };
Pixel project(V r,double pitch, double vfov=50.,double h=1080.) {
    const double c=std::cos(pitch),s=std::sin(pitch),z=c*r.n+s*r.h;
    if (z<=.1) return {0,0,z};
    const double f=.5*h/std::tan(vfov*rad*.5);
    return {h*8./9.+r.e*f/z,h*.5-(r.h*c-r.n*s)*f/z,z};
}
bool inside(Pixel p) {
    return p.z>.1 && p.x>=0 && p.x<1920 && p.y>=0 && p.y<1080;
}
constexpr V camera{0.,0.,eye};
const double pilotPitch=std::atan2(6.3,300.);
void opticalTests() {
    for(double north:{0.,9000.,24000.}) {
        const double pitch=std::atan2(height-eye,north);
        for(double fov:{50.,6.}) {
            const V r{north,0,height-eye};
            const double px=project(r+V{0,length/2,0},pitch,fov).x-
                            project(r-V{0,length/2,0},pitch,fov).x;
            const double wing=project(r+V{span/2,0,0},pitch,fov).y-
                              project(r-V{span/2,0,0},pitch,fov).y;
            std::printf("Aim N %.0f m, elevation %.3f deg, slant %.1f m, FOV %.0f, length %.3f px, span %.3f px\n",
                        north,pitch/rad,norm(r),fov,px,wing);
        }
    }
    const Pass example=build(pi/2,24000,{},Kind::broken,0.);
    const V r=example.at(0)-camera;
    const auto p=project(r,pilotPitch),s=project(proxy(r),pilotPitch);
    check(inside(p) && p.z>21000 && inside(s) && s.z<21000,"far clip fixture");
    const double minimumDepth=(height-eye)/(std::sin(pilotPitch)+std::cos(pilotPitch)*std::tan(25*rad));
    check(minimumDepth>21000.,"pilot frame depth bound");
    std::printf("pilot_north minimum depth at cruise height %.3f m\n",minimumDepth);
    const double leg=std::tan(25*rad)*16./9.*p.z;
    std::printf("pilot_north center %.3f %.3f, depth %.3f -> %.3f m, in-frame center %.3f s\n",
                p.x,p.y,p.z,s.z,2*leg/speed);
    check(!inside(project({-800,0,0},pilotPitch)),"behind camera");
    // Varying radial compression needs homogeneous attribute compensation.
    const double w0=12000.,w1=36000.,k0=1.,k1=.5;
    const auto blend=[&](double a,double b){return (a/(k0*w0)+b/(k1*w1))/(1/(k0*w0)+1/(k1*w1));};
    const double exact=(90./w1)/(1./w0+1./w1);
    check(std::abs(blend(0.,90.*k1)/blend(k0,k1)-exact)<1e-12,"parcel age correction");
    std::printf("Stress case midpoint age naive %.3f s, corrected %.3f s\n",blend(0.,90.),exact);
    // Two consecutive stations on the high, eastbound reference pass.
    const auto high=build(pi/2,9000.,{},Kind::longWake,0.);
    const V middle{9000.,std::sqrt(proxyLimit*proxyLimit-9000.*9000.-(height-eye)*(height-eye)),height-eye};
    const double da=(maxLife-nearGap)/intervals;
    const double a0=nearGap+24.*da, a1=a0+da;
    const double t=middle.e/speed+.5*(a0+a1);
    const V r0=high.parcel(t,a0)-camera, r1=high.parcel(t,a1)-camera;
    const V axis=middle*(1./proxyLimit);
    const double z0=dot(axis,r0), z1=dot(axis,r1);
    const double s0=norm(proxy(r0))/norm(r0), s1=norm(proxy(r1))/norm(r1);
    check(s0<1. && s1==1.,"adjacent stations straddle proxy boundary");
    const auto lerp=[&](double x,double y){
        return (x/(s0*z0)+y/(s1*z1))/(1./(s0*z0)+1./(s1*z1));
    };
    const double expected=(a0/z0+a1/z1)/(1./z0+1./z1);
    const double bias=std::abs(lerp(a0,a1)-expected);
    check(bias>0. && bias<.012 && std::abs(lerp(a0*s0,a1*s1)/lerp(s0,s1)-expected)<1e-11,
          "adjacent station interpolation");
    std::printf("Adjacent station age bias at 18 km %.6f s\n",bias);
}
void parcelTests() {
    const Pass p=build(pi/2,24000,{-12.,0.,0.},Kind::broken,0.);
    check(alpha(p,0.,1.)==0. && alpha(p,0.,20.)>0.,"old wake survives a gap");
    check(alpha(p,192.,60.)>0. && plane(192.)==0.,"old wake after exit");
    check(alpha(p,222.,90.)==0. && plane(222.)==0.,"tracked parcel expiry");
    check(alpha(p,60.,nearGap)==0. && alpha(p,60.,90.)==0.,"wake endpoints");
    check(std::abs(norm(p.at(0)-p.parcel(0,nearGap))-span)<1e-9,"onset distance");
    check(norm(p.parcel(60,60)-p.at(0)-p.wind*60.)<1e-8,"advection");
    check(alpha(p,18.,18.)==0. && alpha(p,38.,38.)==0. &&
          alpha(p,38.,18.)>0.,"gap follows emission time");
    const Pass shortPass=build(0.,9000,{},Kind::shortWake,0.);
    check(alpha(shortPass,4.,4.)>0. && alpha(shortPass,12.,12.)==0.,"short lifetime");
    check(plane(-180)==0 && plane(180)==0 && plane(0)==1,"gate edges");
    check(!validWind({0.,51.,0.}) && !validWind({NAN,0,0}) && !validWind({0,0,1}),"bad wind");
    const auto bare=build(0.,9000,{},Kind::bare,0.);
    check(alpha(bare,0,20)==0. && plane(0)>0.,"dry pass");
    for (int i=-180;i<=270;++i) for(int j=0;j<=intervals;++j) {
        const double a=nearGap+(p.life-nearGap)*j/intervals;
        const V slow=p.at(i-a)+p.wind*a;
        check(norm(slow-p.parcel(i,a))<1e-8,"parcel identity");
        const double opacity=alpha(p,i,a);
        check(opacity>=0. && opacity<=1.,"opacity");
    }
}
// Stationary pilot at the origin looking north. Each frustum inequality
// A + B*t >= 0 cuts a time interval. The design intentionally omits the far
// inequality here to count where the center would project with a virtual sky.
bool intersects(const Pass& p,double halfTime) {
    double lo=-halfTime, hi=halfTime;
    const auto cut=[&](double a,double b) {
        if (b>0.) lo=std::max(lo,-a/b);
        else if(b<0.) hi=std::min(hi,-a/b);
        else if(a<0.) return false;
        return hi>lo;
    };
    const double c=std::cos(pilotPitch), s=std::sin(pilotPitch), tanY=std::tan(25*rad);
    const double tanX=tanY*16./9.;
    const V r=p.p-camera;
    const double z=r.n*c+r.h*s, y=r.h*c-r.n*s;
    const double dz=p.ground.n*c, dy=-p.ground.n*s;
    return cut(z-.1,dz) && cut(tanX*z-r.e,tanX*dz-p.ground.e) &&
           cut(tanX*z+r.e,tanX*dz+p.ground.e) && cut(tanY*z-y,tanY*dz-dy) &&
           cut(tanY*z+y,tanY*dz+dy);
}
void scheduleTests() {
    std::array<int,4> counts{};
    int minGap=1000,maxGap=0,visible=0,clipped=0,farCount=0;
    double maxError=0.;
    int clockwise=0,clockwiseSeen=0,exactHits=0,halfOpacity=0;
    for(U seed=0;seed<128;++seed) for(U j=1;j<=144;++j) {
        const U c=center(seed,j);
        const int delta=int(center(seed,j+1)-c);
        minGap=std::min(minGap,delta);
        maxGap=std::max(maxGap,delta);
        const auto start=(c>=half ? c-half : 0)*tickHz;
        const auto end=(c+half+maxLife)*tickHz;
        for(U t:{start,c*tickHz,end-1}) {
            const Window a=window(seed,t);
            check(a.live && a.slot==j && std::abs(a.t-(double(t)/tickHz-c))<1e-9,"window seek");
        }
        check(!window(seed,end).live,"expired window");
        if(start>0) check(!window(seed,start-1).live,"overlap");
        const Pass p=makePass(seed,j,{-12.,0.,0.});
        ++counts[unsigned(p.kind)];
        const bool cw=p.p.n*p.ground.e-p.p.e*p.ground.n>0;
        clockwise+=cw;
        farCount+=norm(V{p.p.n,p.p.e,0.})>=22000.;
        check(std::abs(norm(p.ground-p.wind)-speed)<1e-8,"true airspeed");
        check(std::abs(dot(p.p,p.ground))<1e-7,"closest approach");
        const bool exact=intersects(p,180.);
        exactHits+=exact;
        halfOpacity+=intersects(p,165.);
        bool any=false,real=false;
        for(int i=-179;i<=179;++i) {
            const V d=p.at(i)-camera;
            const Pixel actual=project(d,pilotPitch);
            if(!inside(actual)) continue;
            any=true; real|=actual.z<=21000.;
            const Pixel reduced=project(proxy(d),pilotPitch);
            maxError=std::max(maxError,std::hypot(reduced.x-actual.x,reduced.y-actual.y));
            check(reduced.z>0. && reduced.z<=proxyLimit+1e-7,"proxy depth");
        }
        check(!any || exact,"sample without frustum interval");
        visible+=any; clipped+=any && !real; clockwiseSeen+=any && cw;
    }
    check(minGap>=480 && maxGap<=720 && maxError<1e-8,"distribution or ray mismatch");
    std::printf("18432 passes: bare %d, short %d, broken %d, long %d, distant %d, spacing %d..%d s\n",
                counts[0],counts[1],counts[2],counts[3],farCount,minGap,maxGap);
    std::printf("pilot_north sampled passes %d, entirely past native far clip %d, max double ray error %.3g px\n",
                visible,clipped,maxError);
    check(halfOpacity<=exactHits && visible<=exactHits,"exact interval count");
    std::printf("positive-duration intervals %d, above half envelope %d, missed by 1 Hz %d\n",
                exactHits,halfOpacity,exactHits-visible);
    check(clockwise>0 && clockwise<18432 && clockwiseSeen>0 && clockwiseSeen<visible,"one-sided passes");
    check(visible>0 && clipped==visible,"expected all north centers past far plane");
    std::printf("clockwise/reverse %d/%d; pilot_north %d/%d\n",clockwise,18432-clockwise,clockwiseSeen,visible-clockwiseSeen);
    // Compare against a brute-force history around wrap, pause, bucket and random seek times.
    for(U i=0;i<10000;++i) {
        const U t=i<3 ? 1024*tickHz+i-1 : mix(i)%(86400*tickHz);
        const Window a=window(7,t);
        int n=0;
        for(U j=0;j<=144;++j) {
            const double age=double(t)/tickHz-center(7,j);
            if(age>=-half && age<half+maxLife) {
                ++n; check(a.live && j==a.slot && std::abs(age-a.t)<1e-9,"history");
            }
        }
        check(n==int(a.live) && window(7,t).t==a.t,"idempotence");
    }
    int preRoll=0;
    for(U seed=0;seed<128;++seed) preRoll+=window(seed,0).live;
    std::printf("startup slots in progress %d of 128\n",preRoll);
    const V a=makePass(29,5,{}).p;
    (void)choice(29,5,999);
    check(norm(a-makePass(29,5,{}).p)==0,"stream isolation");
}
} // namespace jet

int main() {
    jet::opticalTests();
    jet::parcelTests();
    jet::scheduleTests();
    std::puts("PASS offline geometry, scheduling and trail arithmetic only");
}
