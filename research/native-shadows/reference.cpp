// VQ-04b-S03/S05/S07. Standalone CPU reference for the proposed renderer.
// Units are metres, degrees at the public angle helpers, and increasing depth.
// No engine, assets, external headers, wall clock, file writes or GPU required.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdlib>
#include <iomanip>
#include <iostream>
#include <numbers>
#include <stdexcept>
#include <string>
#include <string_view>

namespace {
constexpr double pi = std::numbers::pi_v<double>;
constexpr double rad(double degrees) { return degrees * pi / 180.; }
int checks = 0;
void check(bool ok, std::string_view label) {
    ++checks;
    if (!ok) throw std::runtime_error(std::string(label));
}
bool near(double x, double y, double eps = 1e-10) { return std::abs(x-y) <= eps; }

double split(double n, double f, int i, int count, double lambda) {
    if (!(n>0 && f>n && std::isfinite(f) && i>=0 && i<=count && count>0 &&
          lambda>=0 && lambda<=1)) throw std::invalid_argument("split domain");
    const double t = double(i) / count;
    if (i==0) return n;
    if (i==count) return f;
    const double logarithmic=std::exp(std::lerp(std::log(n),std::log(f),t));
    const double result=std::lerp(std::lerp(n,f,t),logarithmic,lambda);
    if (!(n<result && result<f)) throw std::range_error("unrepresentable split");
    return result;
}

double snap(double center,double pitch) {
    return pitch*std::round(center/pitch);
}

void check_fit() {
    // 1,3,9,27,81 are exact log splits. The linear quarter is 21.
    check(near(split(1.,81.,1,4,.75),7.5),"interior split");
    check(near(split(1.,81.,3,4,1.),27.),"log split");
    check(near(split(1e-200,1e200,1,2,1.),1.),"finite log interpolation");
    for (double sign : {-1.,1.}) {
        check(snap(sign*.5,1.)==sign && snap(sign*2.5,1.)==sign*3.,"ties away from zero");
        check(snap(sign*std::nextafter(.5,0.),1.)==0.0,"just inside tie");
    }
    bool noRoom=false;
    try { (void)split(1.,std::nextafter(1.,2.),1,2,.5); }
    catch (const std::range_error&) { noRoom=true; }
    check(noRoom,"collapsed split");
    for (int count : {1,2,3,4}) for (double far : {100.,300.,600.})
        for (double lambda : {0.,.5,.75,1.}) {
            double prev = split(.1,far,0,count,lambda);
            check(near(prev,.1),"near endpoint");
            for (int i=1; i<=count; ++i) {
                const double next = split(.1,far,i,count,lambda);
                check(next>prev,"ascending splits");
                prev=next;
            }
            check(near(prev,far),"far endpoint");
        }
    bool rejected=false;
    try { (void)split(0,300,1,3,.5); } catch (const std::invalid_argument&) { rejected=true; }
    check(rejected,"invalid near");
    // Repeat one-dimensional bound on both axes. Counterexample at half a texel
    // when the width covers the ideal sphere and filter but forgets snapping.
    for (double r : {1.5,25.,375.}) for (int side : {256,512,1024,2048})
        for (int guard : {1,3,12}) {
            const double pitch=2*r/(side-2*guard-1);
            const double naive=2*r/(side-2*guard);
            check(r+.5*naive > (side*.5-guard)*naive,"unguarded fit escaped");
            double last=0;
            for (int i=-192; i<=192; ++i) {
                const double center=(i/64.)*pitch;
                const double snapped=snap(center,pitch);
                const double margin=(side*.5-guard)*pitch-r-std::abs(center-snapped);
                check(margin >= -1e-10,"filter support");
                const double step=(snapped-last)/pitch;
                check(near(step,std::round(step)),"integer texel motion");
                last=snapped;
            }
        }
}

constexpr std::array<double,5> kernel{1.,3.,4.,3.,1.};
using Row = std::array<double,6>;
// Reference evaluates five linearly interpolated binary comparisons.
double wide(const Row& b,double t) {
    double sum=0;
    for (int i=0;i<5;++i) sum+=kernel[i]*std::lerp(b[i],b[i+1],t);
    return sum/12.;
}
// Three linearly filtered probes. In 2-D, cross the two sets of three.
double paired(const Row& b,double t) {
    auto coeff = [](int i) { return i<0 || i>=5 ? 0. : kernel[i]; };
    auto q = [&](int i) { return std::lerp(coeff(i),coeff(i-1),t); };
    double sum=0;
    for (int i=0;i<6;i+=2) {
        const double w=q(i)+q(i+1);
        sum+=w*std::lerp(b[i],b[i+1],q(i+1)/w);
    }
    return sum/12.;
}
void check_filters() {
    // The fast and slow paths share kernel[] and cannot detect its corruption
    // by agreement alone. Use the analytical response of two impulses.
    const Row left{1,0,0,0,0,0}, middle{0,0,1,0,0,0};
    check(near(wide(left,.25),1./16.) && near(paired(middle,.25),5./16.),
          "kernel impulse");
    double maxError=0;
    for (int mask=0;mask<64;++mask) {
        Row b{};
        for (int i=0;i<6;++i) b[i]=(mask>>i)&1;
        for (int j=0;j<=256;++j) {
            double t=j/256.;
            const double error=std::abs(wide(b,t)-paired(b,t));
            check(std::isfinite(error),"finite PCF");
            maxError=std::max(maxError,error);
        }
    }
    check(maxError<1e-14,"paired PCF");
    std::cout<<"paired PCF max error "<<std::scientific<<maxError<<std::fixed<<'\n';
    // A view from the source. The world hides one half and the aircraft
    // the other. Per-map means throw away precisely the correlation we need.
    const Row world{0,0,0,1,1,1}, aircraft{1,1,1,0,0,0};
    Row joint{};
    for (int i=0;i<6;++i) joint[i]=world[i]*aircraft[i];
    const double a=wide(world,.5), b=wide(aircraft,.5);
    check(near(wide(joint,.5),0) && near(a*b,.25) && near(std::min(a,b),.5),
          "union must precede filtering");
    check(near(a,.5) && near(a*a,.25),"duplicate mask darkens");
    std::cout<<"complementary masks joint/product/min "<<wide(joint,.5)<<' '<<a*b<<' '<<std::min(a,b)<<'\n';
    // Depth samples at 1 and 9 m. At 10 m both are blockers. Cantelli's
    // upper bound is useful for speed but leaks light on this distribution.
    constexpr double mean=5, variance=16;
    const double bound=variance/(variance+(10-mean)*(10-mean));
    check(near(bound,16./41.),"two-moment ambiguity");
    std::cout<<"two-moment upper bound (true visibility 0) "<<bound<<'\n';
}

// A 2-D section through an off-camera wing and a horizontal receiver.
// Ground truth intersects a ray from the receiver with a thin wing segment.
// The independent tile stores forward depth at orthographic texel centres.
// No projection of the visible surface onto a fake ground plane is needed.
struct Section {
    double c,s,h,halfSpan,side;
    int pixels;
    bool ray(double x,double y) const {
        return y<h && std::abs(x+(h-y)*c/s)<=halfSpan;
    }
    bool tile(double x,double y,bool correct=false) const {
        // Origin at the wing centre. +u=(s,-c), +z=(-c,-s).
        const double u=s*x-c*(y-h);
        if (std::abs(u)>=side/2) return false;
        const double pitch=side/pixels;
        const double sample=(std::floor(u/pitch)+.5)*pitch;
        const double wingX=sample/s;
        if (std::abs(wingX)>halfSpan) return false; // explicit empty tag
        const double depth=-c*x-s*(y-h), blocker=-c*wingX;
        // Horizontal receiver only. A real slope needs its own gradient.
        const double reference=correct ? depth-(c/s)*(sample-u)-1e-10 : depth;
        return reference>blocker; // receiver may be beyond caster depth range
    }
    double center(double y) const { return -(h-y)*c/s; }
};
void check_coverage() {
    const double raw=20/std::tan(rad(5)), bounded=20/std::tan(rad(12));
    check(near(raw,228.601046,1e-6) && near(bounded,94.092602,1e-6),"low sun");
    std::cout<<"20 m AGL, horizontal 5/12 deg and difference (m) "<<raw<<' '<<bounded<<' '<<raw-bounded<<'\n';
    for (double a : {2.,5.,12.,30.,60.,89.}) for (int n : {256,512}) {
        Section scene{std::cos(rad(a)),std::sin(rad(a)),20.,1.,3.,n};
        for (double y : {0.,4.,16.,24.}) {
            const double x0=scene.center(y);
            // One texel spans pitch/sin(elevation) along a horizontal surface.
            const double eps=.5*scene.side/(n*scene.s)+1e-10;
            for (int j=-160;j<=160;++j) {
                const double offset=j*.01;
                if (std::abs(std::abs(offset)-scene.halfSpan)<eps) continue;
                check(scene.ray(x0+offset,y)==scene.tile(x0+offset,y),"tile vs ray outside quantization band");
            }
        }
    }
    Section scene{std::cos(rad(5)),std::sin(rad(5)),20.,1.,3.,512};
    check(scene.tile(scene.center(4),4) && !scene.tile(scene.center(0),4),"roof reads actual position");
    check(!scene.tile(-bounded,0),"clamped aid is not a physical shadow");
    // Controls demonstrate why the separated planes above cannot certify contact.
    check(scene.tile(0,20) && !scene.ray(0,20),"uncorrected self-shadow");
    const double y=19.9999, x=scene.center(y)-.00005;
    check(!scene.tile(x,y) && scene.ray(x,y),"uncorrected missing blocker");
    check(!scene.tile(0,20,true) && scene.tile(x,y,true),"horizontal plane correction");
    // The baseline's 0.1 mm vertical gap at 5 degrees spans 1.15 mm
    // along the ray. A 1 mm offset can pass it despite erasing smaller gaps.
    for (double a : {5.,45.,89.}) {
        Section contact{std::cos(rad(a)),std::sin(rad(a)),20.,1.,3.,512};
        const double below=contact.h-2e-5;
        check(contact.tile(contact.center(below),below,true)
              && !contact.tile(0.,contact.h,true),"bias lost close contact");
    }
    check(!scene.tile(scene.center(0)+1.4,0,true),"inside tile but no blocker");
    std::cout<<"3 m inset, 5 deg, 256/512 horizontal pitch (m) "<<3/(256*scene.s)<<' '<<3/(512*scene.s)<<'\n';
}

// Uniform disc in ray-slope coordinates and an infinite straight occluder
// parallel to the receiver. Integral of 2*sqrt(1-x*x)/pi from -1 to t.
double edge(double t) {
    t=std::clamp(t,-1.,1.);
    return .5+(std::asin(t)+t*std::sqrt(std::max(0.,1.-t*t)))/pi;
}
void check_sun() {
    const double k=std::tan(rad(.53)*.5);
    check(near(k*10,.04625155,1e-7),"angular diameter");
    double maxError=0;
    constexpr int count=256;
    for (int j=-20;j<=20;++j) {
        const double t=j*.05;
        int lit=0;
        for (int i=0;i<count;++i) {
            const double radius=std::sqrt((i+.5)/count);
            for (int m=0;m<count;++m)
                lit+=radius*std::cos(2*pi*(m+.5)/count)<t;
        }
        const double measured=double(lit)/(count*count);
        const double error=std::abs(measured-edge(t));
        check(std::isfinite(error),"finite disc");
        maxError=std::max(maxError,error);
        check(near(edge(t)+edge(-t),1.),"disc symmetry");
    }
    check(maxError<.002,"disc quadrature");
    std::cout<<"10 m along light, radius (m) "<<10*k<<", disc integral max error "<<maxError<<'\n';
    const auto beam=[](double energy,double transmission,double weight,double visible) {
        return energy*transmission*std::lerp(1.,visible,weight);
    };
    check(near(beam(1,.7,1,1),.7) && near(beam(1,.7,1,0),0),"lit and occluded");
    check(near(beam(0,.7,.5,.2),0) && near(beam(1,1,0,.2),1),"light off or shadow off");
    check(near(beam(.5,.7,.8,.3),.5*beam(1,.7,.8,.3)),"no squared energy");
    // Half weight, one quarter visible => 1 - (1/2)(3/4) = 5/8.
    check(near(beam(1.,1.,.5,.25),.625),"fractional visibility");
    check(near(beam(2.,.5,1.,.375),.375),"soft shadow energy");
}
} // namespace

int main() {
    try {
        std::cout<<std::setprecision(8)<<std::fixed;
        check_fit();
        check_filters();
        check_coverage();
        check_sun();
        std::cout<<"PASS "<<checks<<" CPU checks\n";
    } catch (const std::exception& e) {
        std::cerr<<"FAIL "<<e.what()<<'\n';
        return EXIT_FAILURE;
    }
}
