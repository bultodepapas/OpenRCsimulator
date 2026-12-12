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
// Box-filter oracle for a hard rectangular mark. Clip a unit pixel in local
// coordinates to the four true edges. The padded hull only selects candidates.
double overlap(double x,double y,double c,double s,double a,double b) {
    std::array<V,12> p{},q{};
    int n=0;
    for(double i:{-1.,1.}) for(double j:{-1.,1.})
        p[n++]={x+.5*(i*c+i*j*s),y+.5*(i*j*c-i*s),0.};
    for(V v:{V{1,0},V{-1,0},V{0,1},V{0,-1}}) {
        int m=0;
        for(int i=0;i<n;++i) {
            const V u=p[i],w=p[(i+1)%n];
            const double d=dot(u,v)-(v.n?a:b),e=dot(w,v)-(v.n?a:b);
            if(d<=0.) q[m++]=u;
            if((d<=0.)!=(e<=0.)) q[m++]=u+(w-u)*(d/(d-e));
        }
        p=q; n=m;
    }
    double area=0.;
    for(int i=1;i+1<n;++i) {
        const V u=p[i]-p[0],v=p[i+1]-p[0];
        area+=u.n*v.e-v.n*u.e;
    }
    return .5*std::abs(area);
}
void coverageTests() {
    for(bool jet:{true,false}) {
        const double a=.5*(jet?1.657:8.),b=.5*(jet?.611:.31);
        int lost=0,axisLost=0,smallPad=0;
        double worst=0.;
        for(int deg:{0,15,45,75,90,135}) for(int i=0;i<64;++i) {
            const double c=std::cos(deg*rad),s=std::sin(deg*rad);
            const double pad=.5*(std::abs(c)+std::abs(s));
            bool hit=false;
            double sum=0.;
            for(int u=-6;u<=6;++u) for(int v=-6;v<=6;++v) {
                const double x=u-i/64.,y=v-(i*17%64)/64.;
                const double l=x*c+y*s,w=y*c-x*s;
                const double d=std::max(std::abs(l)-a,std::abs(w)-b);
                hit|=d<=0.;
                if(d>pad) continue;
                const double f=overlap(l,w,c,s,a,b);
                smallPad+=d>.5 && f>1e-10;
                sum+=f;
            }
            lost+=!hit;
            axisLost+=!hit && deg==0;
            worst=std::max(worst,std::abs(sum-4*a*b));
        }
        check(axisLost>0 && smallPad>0 && worst<1e-10,"box filter coverage");
        std::printf("%s no center %d/384 (horizontal %d/64), half-pixel pad misses %d pixel overlaps, padded area error %.3g px^2\n",
                    jet?"Body":"Trail",lost,axisLost,smallPad,worst);
    }
}

V cross(V a,V b) {
    return {a.e*b.h-a.h*b.e,a.h*b.n-a.n*b.h,a.n*b.e-a.e*b.n};
}
double width(double age) { return 7.+.58*age; }
// Clip the original convex strip against the near plane first. Split at
// constant *forward* depth. Each resulting polygon has either true depth
// or one constant depth. Test the projective identity on independent edges.
constexpr double cap=20500.;
void depthSplitTests() {
    double worst=0.,unsplit=0.,ageError=0.;
    int samples=0,splits=0;
    for(double start:{.1,5000.,12000.,20499.,20500.,24000.,48000.})
    for(double finish:{32000.,20501.,20500.,18000.,1000.}) {
        const bool crosses=(start<cap && finish>cap) || (finish<cap && start>cap);
        const double cut=crosses?(cap-start)/(finish-start):1.;
        splits+=crosses;
        const auto z=[&](double f){return start+(finish-start)*f;};
        const auto capped=[&](double f){return std::min(cap,z(f));};
        for(int i=1;i<2048;++i) {
            ++samples;
            const double u=i/2048.;
            const double a=u<cut?0.:cut, b=u<cut?cut:1.;
            // Screen interpolation weights for a true point at fraction u.
            const double left=(b-u)*z(a)/((b-a)*z(u)),right=(u-a)*z(b)/((b-a)*z(u));
            const double d=1./(left/capped(a)+right/capped(b));
            const double raw=z(u)/((1.-u)*start/capped(0.)+u*finish/capped(1.));
            worst=std::max(worst,std::abs(d-capped(u)));
            unsplit=std::max(unsplit,std::abs(raw-capped(u)));
            const double x=left/z(a),y=right/z(b);
            ageError=std::max(ageError,90.*std::abs((x*a+y*b)/(x+y)-u));
        }
    }
    check(splits>0 && worst<1e-7 && unsplit>1000. && ageError<1e-9,"forward cap split");
    std::printf("Forward cap %d edge samples, %d crossings, split error %.3g m, unsplit %.3f m, age %.3g s\n",
                samples,splits,worst,unsplit,ageError);
}

void ribbonTests() {
    int samples=0;
    double position=0.,breadth=0.,ageError=0.,depthError=0.;
    for(double b:{9000.,12000.,24000.}) for(double sign:{-1.,1.})
    for(V wind:{V{},V{50,0},V{-50,0},V{0,50},V{0,-50}}) for(double fov:{6.,50.,95.}) {
        const Pass p=build(sign*pi/2,sign*b,wind,Kind::longWake,0.);
        const double t=45.,pitch=std::atan2(height-eye,b);
        const V normal=cross(p.at(t)-camera,p.ground-p.wind);
        const V axis=normal*(1./norm(normal)); // Constant along this entire line.
        struct Corner { Pixel screen; double z,k,age; };
        const auto corner=[&](double a,double side) {
            const V r=p.parcel(t,a)-camera+axis*(side*width(a));
            const double z=project(r,pitch,fov).z;
            check(z>1.,"front-facing fixture");
            return Corner{project(proxy(r),pitch,fov),z,norm(proxy(r))/norm(r),a};
        };
        const Corner l=corner(nearGap,-.5),r=corner(nearGap,.5);
        const Corner L=corner(p.life,-.5),R=corner(p.life,.5);
        for(int i=1;i<2048;++i) {
            const double u=i/2048.,age=nearGap+u*(p.life-nearGap);
            const V ref=p.at(t-age)+p.wind*age-camera;
            if(!inside(project(ref,pitch,fov))) continue;
            ++samples;
            // True clip w maps age fraction to screen fraction on either edge.
            const auto edge=[&](Corner a,Corner b) {
                const double v=u*b.z/((1.-u)*a.z+u*b.z);
                return V{a.screen.x*(1.-v)+b.screen.x*v,a.screen.y*(1.-v)+b.screen.y*v};
            };
            const auto exact=[&](double side) {
                const Pixel q=project(ref+axis*(side*(7.+.58*age)),pitch,fov);
                return V{q.x,q.y};
            };
            const V left=edge(l,L),right=edge(r,R),x=exact(-.5),y=exact(.5);
            position=std::max({position,norm(left-x),norm(right-y)});
            breadth=std::max(breadth,std::abs(norm(right-left)-norm(y-x)));
            for(double side:{-.4,0.,.4}) {
                const V q=exact(side);
                const auto area=[&](Corner a,Corner b) {
                    return (a.screen.x-q.n)*(b.screen.y-q.e)-(a.screen.y-q.e)*(b.screen.x-q.n);
                };
                // Both triangles share the r-L diagonal. Use screen barycentrics
                // at the independently projected point to recover smooth varyings.
                const Corner h=area(r,L)*area(L,l)>=0. && area(r,L)*area(l,r)>=0. ? l : R;
                const double a=area(r,L),d=area(L,h),e=area(h,r);
                check(a*d>=0. && a*e>=0. && d*e>=0.,"inside ribbon triangle");
                const double s=a/h.screen.z,v=d/r.screen.z,w=e/L.screen.z;
                const double recovered=(s*h.k*h.age+v*r.k*r.age+w*L.k*L.age)/(s*h.k+v*r.k+w*L.k);
                const double depth=(a+d+e)/(s+v+w);
                const double target=project(proxy(ref+axis*(side*width(age))),pitch,fov).z;
                ageError=std::max(ageError,std::abs(recovered-age));
                depthError=std::max(depthError,std::abs(depth-target));
            }
        }
    }
    check(samples>50000 && position<1e-8 && breadth<1e-8 && ageError<1e-8 &&
          depthError>100.,"two-triangle ribbon");
    std::printf("Two triangles %d visible stations, max edge %.3g px, width %.3g px, age %.3g s, proxy depth error %.3f m\n",
                samples,position,breadth,ageError,depthError);
}

// Symmetric north-facing case. The body is behind the eye. Both strip
// edges cross near and cap. Coordinates below are in the rotated image
// plane with one axis along the width. No padding or GPU rasterization.
void clippedRibbon() {
    const auto p=build(pi,5000.,{},Kind::longWake,0.);
    constexpr double t=.75;
    const V origin=p.at(t)-camera,air=p.ground-p.wind;
    const V side=cross(origin,air)*(1./norm(cross(origin,air)));
    const V up{0.,-side.h,side.e};
    const V normal=cross(air,side);
    check(origin.n<0. && p.parcel(t,nearGap).n<1. &&
          p.parcel(t,p.life).n>cap && std::abs(side.n)<1e-12,"two clip crossings");
    const double gain=alpha(p,t,35.)*std::sqrt(7./width(35.));
    check(std::abs(gain-std::sqrt(7./27.3))<1e-12,"width attenuation");
    const auto course=build(pi/2,24000.,{12.,0.,0.},Kind::longWake,0.);
    check(std::abs(course.ground.n)<1e-9 &&
          std::abs((course.ground-course.wind).n+12.)<1e-9,"fixed course");
    struct Vertex { double x,y,z,age; };
    const auto corner=[&](double age,double sign) {
        const V q=p.parcel(t,age)-camera+side*(sign*.5*width(age));
        return Vertex{dot(q,side)/q.n,dot(q,up)/q.n,q.n,age};
    };
    const auto section=[&](double z) {
        const double age=(origin.n-z)/air.n;
        return std::array<Vertex,2>{corner(age,-1.),corner(age,1.)};
    };
    const auto a=section(1.), b=section(cap), c=section(p.parcel(t,p.life).n);
    check(std::abs(b[0].z-cap)<1e-8 && std::abs(b[1].z-cap)<1e-8,"cap seam");
    const auto area=[](Vertex i,Vertex j,Vertex k) {
        return .5*((j.x-i.x)*(k.y-i.y)-(k.x-i.x)*(j.y-i.y));
    };
    int samples=0;
    const auto triangle=[&](Vertex i,Vertex j,Vertex k) {
        const double signedArea=area(i,j,k);
        check(signedArea>0.,"winding");
        for(int u=0;u<=16;++u) for(int v=0;v<=16-u;++v) {
            const double f=u/16.,g=v/16.,h=1.-f-g;
            const V ray=V{1.,0.,0.}+side*(f*i.x+g*j.x+h*k.x)+up*(f*i.y+g*j.y+h*k.y);
            const double z=dot(normal,origin)/dot(normal,ray);
            const double age=dot(origin-ray*z,air)/dot(air,air);
            const double proxyZ=1./(f/std::min(i.z,cap)+g/std::min(j.z,cap)+h/std::min(k.z,cap));
            const double decoded=(f*i.age/i.z+g*j.age/j.z+h*k.age/k.z)/(f/i.z+g/j.z+h/k.z);
            check(std::abs(proxyZ-std::min(z,cap))<1e-6 &&
                  std::abs(decoded-age)<1e-8,"depth and age versus ray");
            ++samples;
        }
        return signedArea;
    };
    // Reuse both seam endpoints. Check against the unsplit projected outline.
    double sum=triangle(a[0],a[1],b[1]);
    sum+=triangle(a[0],b[1],b[0]);
    sum+=triangle(b[0],b[1],c[1]);
    sum+=triangle(b[0],c[1],c[0]);
    const double whole=area(a[0],a[1],c[1])+area(a[0],c[1],c[0]);
    check(std::abs(sum-whole)<1e-9*whole && samples==612,"projected area");
    std::printf("Clipped trail: %d ray samples across four triangles\n",samples);
}

// Nonempty intersection of lifetime, emission window and wet source times.
bool hasIce(const Pass& p,double t) {
    const double lo=std::max(nearGap,t-half),hi=std::min(p.life,t+half);
    return lo<hi && (p.kind!=Kind::broken || t-hi<p.gapCenter-6 || t-lo>p.gapCenter+6);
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
    const Pass head=build(pi/2,24000,{0,-50,0},Kind::longWake,0.);
    check(!hasIce(bare,0.) && !hasIce(shortPass,192.) && !hasIce(head,270.) &&
          !hasIce(head,-180.) && hasIce(head,269.),"trail early out");
    for(double t:{132.,192.}) {
        const auto body=project(proxy(head.at(t)-camera),pilotPitch);
        const auto ice=project(proxy(head.parcel(t,75.)-camera),pilotPitch);
        check(!inside(body) && inside(ice) && hasIce(head,t) && alpha(head,t,75.)>0.,
              "ice visible independently of body");
        std::printf("pilot_north t %.0f s, body opacity %.2f x %.2f, ice at 75 s x %.2f y %.2f\n",
                    t,plane(t),body.x,ice.x,ice.y);
    }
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
    jet::coverageTests();
    jet::ribbonTests();
    jet::depthSplitTests();
    jet::clippedRibbon();
    jet::parcelTests();
    jet::scheduleTests();
    std::puts("PASS offline geometry, scheduling and trail arithmetic only");
}
