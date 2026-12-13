// Offline SC-RAINBOW fixture. All constants, assumptions and references are
// recorded in docs/research/scenery-investigations/SC-RAINBOW-00/README.md.
// The table is a relative, single-scatter response for spheres, not photometry.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdlib>
#include <iomanip>
#include <iostream>
#include <limits>
#include <string_view>

namespace {
constexpr double pi=3.14159265358979323846, deg=pi/180., solar=.265;
constexpr int bins=2048;
constexpr double step=90./bins;
struct C {
    double x=0,y=0,z=0;
    C operator*(double s) const { return {x*s,y*s,z*s}; }
    C& operator+=(C v) { x+=v.x; y+=v.y; z+=v.z; return *this; }
};
using Row=std::array<C,bins>;
void check(bool ok,const char* label) {
    if (!ok) { std::cerr<<"FAILED "<<label<<'\n'; std::exit(1); }
}
double sq(double a) {return a*a;}
double clamp(double a) {return std::clamp(a,0.,1.);}
// Constant-density test volume. Distances along ONE unit ray, in metres.
double support(double entry,double exit,double blocker,double sun,double sigma) {
    if(!std::isfinite(entry) || !std::isfinite(exit) || !std::isfinite(blocker) ||
       !std::isfinite(sun) || !std::isfinite(sigma) || !(sigma>0.)) return 0.;
    const double length=std::max(0.,std::min(exit,blocker)-std::max(0.,entry));
    return -std::expm1(-length*sigma)*clamp(sun);
}
double angle(C a,C b) {
    return std::acos(std::clamp((a.x*b.x+a.y*b.y+a.z*b.z)/
        (std::hypot(a.x,a.y,a.z)*std::hypot(b.x,b.y,b.z)),-1.,1.))/deg;
}
// Dispersion of water at 20 C, Daimon and Masumura, wavelength in micrometres.
double indexOfWater(double nm) {
    const double u=sq(nm*.001);
    return std::sqrt(1.+u*(.5684027565/(u-.005101829712)+.1726177391/(u-.01821153936)
                       +.02086189578/(u-.02620722293)+.1130748688/(u-10.69792721)));
}
// Wyman, Sloan and Shirley, Table 1. Integrate XYZ before conversion.
C observer(double l) {
    auto g=[l](double m,double left,double right) {
        return std::exp(-.5*sq((l-m)*(l<m?left:right)));
    };
    return {.362*g(442,.0624,.0374)+1.056*g(599.8,.0264,.0323)-.065*g(501.1,.049,.0382),
            .821*g(568.8,.0213,.0247)+.286*g(530.9,.0613,.0322),
            1.217*g(437,.0845,.0278)+.681*g(459,.0385,.0725)};
}
C linear(C v) {
    return {3.2406*v.x-1.5372*v.y-.4986*v.z,
           -.9689*v.x+1.8758*v.y+.0415*v.z,
            .0557*v.x-.2040*v.y+1.0570*v.z};
}
double extremum(double n,int p) {
    const double b=std::sqrt((p*p-n*n)/(p*p-1.));
    return std::abs((p-2)*pi+2*std::asin(b)-2*p*std::asin(b/n))/deg;
}
void deposit(Row& row,double theta,C value) {
    const double t=theta/(step*deg)-.5;
    const int j=int(std::floor(t));
    for (int i=j;i<=j+1;++i) {
        if(i<bins) row[std::max(i,0)]+=value*(1.-std::abs(t-i));
    }
}
Row bake(int samples) {
    Row raw{},out{};
    C white{};
    // Equal energy incident light. The common path-independent scale cancels.
    for(int nm=380;nm<=780;nm+=5) {
        const auto n=indexOfWater(nm);
        const C xyz=observer(nm)*((nm==380 || nm==780)?.5:1.);
        white+=xyz;
        for(int j=0;j<samples;++j) {
            const double b=(j+.5)/samples, i=std::asin(b), r=std::asin(b/n);
            const double ci=std::cos(i),cr=std::cos(r);
            const double s=sq((ci-n*cr)/(ci+n*cr)),p=sq((n*ci-cr)/(n*ci+cr));
            const double ws=sq(1.-s)*s,wp=sq(1.-p)*p;
            deposit(raw,std::abs(2*i-4*r),xyz*(b*(ws+wp)));
            deposit(raw,std::abs(pi+2*i-6*r),xyz*(b*(s*ws+p*wp)));
        }
    }
    // Divide by the exact solid angle of each annulus, up to a common 2 pi.
    for(int j=0;j<bins;++j)
        raw[j]=raw[j]*(1./(std::cos(j*step*deg)-std::cos((j+1)*step*deg)));
    const auto w=linear(white);
    double scale=0.;
    for(int j=0;j<bins;++j) {
        C sum{};
        double mass=0.;
        // 1D marginal of a uniform solar disc, local straight-edge approximation.
        for(int k=-int(solar/step);k<=int(solar/step);++k) {
            const double q=std::sqrt(std::max(0.,1.-sq(k*step/solar)));
            sum+=raw[std::clamp(j+k,0,bins-1)]*q;
            mass+=q;
        }
        const auto rgb=linear(sum*(1./mass));
        // Diagonal neutral balance, then remove negative display contributions.
        C c{std::max(0.,rgb.x/w.x),std::max(0.,rgb.y/w.y),std::max(0.,rgb.z/w.z)};
        // Fade only the distant tail of this truncated angular model.
        const auto u=clamp(((j+.5)*step-62.)/16.);
        out[j]=c*(1.-u*u*(3.-2.*u));
        scale=std::max({scale,c.x,c.y,c.z});
    }
    check(scale>0.,"normalization");
    for(auto& c:out)c=c*(1./scale);
    return out;
}
double luminance(C a) {return .2126*a.x+.7152*a.y+.0722*a.z;}
int peak(const Row& a,double lo,double hi) {
    int j=int(lo/step);
    for(int k=j+1;k<int(hi/step);++k)
        if(luminance(a[k])>luminance(a[j]))j=k;
    return j;
}
void exportTable(const Row& a) {
    // Rounded table for the self-contained HTML study. No image import.
    std::cout<<"[";
    for (int j=0;j<bins;++j) {
        if(j)std::cout<<',';
        std::cout<<std::lround(10000*a[j].x)<<','<<std::lround(10000*a[j].y)
                 <<','<<std::lround(10000*a[j].z);
    }
    std::cout<<"]\n";
}
} // namespace

int main(int argc,char** argv) {
    const auto a=bake(32768);
    if(argc==2 && std::string_view(argv[1])=="--json") { exportTable(a); return 0; }
    if(argc!=1)return 2;
    std::cout<<std::fixed<<std::setprecision(5);
    for(int nm : {400,550,700}) {
        const double n=indexOfWater(nm),one=extremum(n,2),two=extremum(n,3);
        std::cout<<nm<<" nm, n="<<n<<", primary="<<one<<", secondary="<<two<<" deg\n";
        check(one>40. && one<42.6 && two>50. && two<54.5,"extrema");
    }
    const auto violet=indexOfWater(400),red=indexOfWater(700);
    check(extremum(red,2)>extremum(violet,2) && extremum(red,3)<extremum(violet,3),"color order");
    const auto b=bake(131072);
    const int p=peak(a,39,44),s=peak(a,49,56);
    const double primary=luminance(a[p]),ratio=luminance(a[s])/primary;
    double err=0.;
    for(int j=0;j<bins;++j) {
        const auto v=a[j],q=b[j];
        for (double e:{v.x,v.y,v.z}) check(std::isfinite(e) && e>=0 && e<=1.,"range");
        if(j*step>32. && j*step<60.)
            err=std::max({err,std::abs(v.x-q.x),std::abs(v.y-q.y),std::abs(v.z-q.z)});
    }
    std::cout<<"Y peak angles "<<(p+.5)*step<<" / "<<(s+.5)*step
             <<" deg, secondary / primary "<<ratio<<", max RGB delta "
             <<std::scientific<<err<<std::fixed<<'\n';
    check(p*step>40. && p*step<42.5 && s*step>50. && s*step<54. && ratio>.05 && ratio<.35,"peaks");
    check(std::abs(p-peak(b,39,44))<=1 && std::abs(s-peak(b,49,56))<=1 && err<.01,"convergence");
    check(luminance(a[int(35/step)])>luminance(a[int(46/step)]) &&
          luminance(a[int(46/step)])<.01*primary,"relative gap");
    // Real field data from distant_storm, zero offset, Y up, negative Z north.
    const double range=std::hypot(6800.,8500.);
    const C d{-6800.,1295.-1.7,-8500.};
    const double e=34.2*deg;
    const C anti{-6800.*std::cos(e)/range,-std::sin(e),-8500.*std::cos(e)/range};
    std::cout<<"bank bearing "<<360.-std::atan2(6800.,8500.)/deg
             <<" deg, radius at middle of rain "<<angle(d,anti)<<" deg\n";
    check(std::abs(angle(d,anti)-41.)<.1 && angle(d,anti*(-1.))>135.,"antisolar sign");
    const C air{0,-std::sin(14.*deg),-std::cos(14.*deg)};
    check(std::abs(angle(air,{0,-std::sin(55.*deg),-std::cos(55.*deg)})-41.)<1e-8,"high sun below horizon");
    const double low=41.68*deg, high=58.*deg, depression=high-low;
    const C highRay{0,-25.*std::sin(depression),-25.*std::cos(depression)};
    check(std::abs(angle({0,0,-25},{0,-std::sin(low),-std::cos(low)})-41.68)<1e-8 &&
          std::abs(angle(highRay,{0,-std::sin(high),-std::cos(high)})-41.68)<1e-8,"spray poses");
    const auto front=support(4,9,3,1,.2),part=support(4,9,6,1,.2),full=support(4,9,12,1,.2);
    check(front==0 && part>0 && full>part && support(4,9,12,0,.2)==0 &&
          support(-2,5,12,1,.2)==full && support(9,4,12,1,.2)==0 &&
          support(4,9,12,1,0)==0,"finite droplet volume");
    // The renderer must decode a valid clear-depth sentinel as the finite
    // volume exit before calling this helper. Unknown depth stays invalid.
    check(support(4,9,9,1,.2)==full &&
          support(4,9,std::numeric_limits<double>::quiet_NaN(),1,.2)==0,"depth contract");
    // Source-over composition with a constant local source term. Three
    // coincident proxies with the same opacity exaggerate the apparent mass.
    const double overlap=1.-std::pow(1.-.58,3);
    const double split=-std::expm1(std::log1p(-.58)/3.);
    check(std::abs(1.-std::pow(1.-split,3)-.58)<1e-12,"split opacity");
    // Three equal optical samples at the midpoints of thirds in a unit
    // column. A moving opaque blocker exposes the steps even after splitting.
    double worst=0.;
    for(int j=0;j<=6000;++j) {
        const double z=j/6000.;
        const int count=int(z*3.+.5);
        const double discrete=1.-std::pow(1.-split,count);
        const double continuous=support(0,1,z,1,-std::log1p(-.58));
        worst=std::max(worst,std::abs(continuous-discrete));
    }
    check(worst>.13 && worst<.14,"sheet discontinuity");
    std::cout<<"idealized blocker sweep max absolute coverage error "<<worst<<'\n';
    std::cout<<"source-over at 0.58 x3 "<<overlap<<", partition "<<split
             <<", visible weight front/partial/behind "<<front<<" / "<<part<<" / "<<full<<'\n';
    std::cout<<"8 m spray diameter at 480 m "<<2*std::atan(4./480.)/deg
             <<" deg, at 25 m "<<2*std::atan(4./25.)/deg<<" deg\n";
    std::cout<<"PASS rainbow math only\n";
}
