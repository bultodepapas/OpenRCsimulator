// Offline SC-SKY-N study. No scene access or sampling of flight state.
#include "TransientPass.hpp"
#include "AmbientPolicy.hpp"
#include <cstdlib>
#include <iomanip>
#include <iostream>

namespace {
using scenery::transient::ramp;
using scenery::transient::tau;
constexpr double rad=tau/360., R=6371000.;
void expect(bool ok, const char* what) {
    if (!ok) { std::cerr << what << '\n'; std::exit(1); }
}
bool near(double a,double b) { return std::abs(a-b)<1e-9; }
double night(double elevation) { return ramp((3.-elevation)/7.); }
double dip(double h) { return std::acos(R/(R+h))/rad; }
double sun(double elevation,double h,double toward) {
    // Directional art approximation using distance toward the solar azimuth.
    return ramp((elevation+dip(h)+std::atan2(toward,R)/rad+.5)/1.);
}
double heat(double ticks) {
    return ramp(ticks/12.)*(1.-ramp((ticks-960.)/72.));
}
double emit(double value,double exposure,double cap,double transmission,double duty) {
    if(!std::isfinite(value) || value<0. || !std::isfinite(cap) || cap<0. ||
       !(duty>=0. && duty<=1.)) return 0.;
    if (!std::isfinite(exposure) || !(exposure>0.) || !(transmission>.025 && transmission<=1.)) return 0.;
    const auto visibility=transmission*ramp((transmission-.025)/.055);
    return std::min(value,cap/exposure)*visibility*duty;
}
// Integrated area of two rectangular white flashes per second.
// Use local time relative to a pass, including negative phases.
double area(double t,bool red) {
    const auto cycle=std::floor(t), u=t-cycle;
    if (red) return .08*cycle+std::clamp(u-.50,0.,.08);
    return .12*cycle+std::min(u,.06)+std::clamp(u-.16,0.,.06);
}
// Production-shaped split input. Reduce to one second before integration.
double exposure(scenery::ambient::Instant a,scenery::ambient::Instant b,
                double held,bool reduced,bool red=false) {
    using namespace scenery::ambient;
    if(reduced) return 0.;
    const auto w=interval(a,b,24);
    if(w.kind==Span::held) return held>=0. && held<=1.?held:0.;
    if(w.kind!=Span::continuous) return 0.;
    const double start=double(a.tick%240)+a.fraction;
    const auto overlap=[&](double edge,double length) {
        return std::max(0.,std::min(w.width,edge+length-start)-std::max(0.,edge-start));
    };
    double lit=0.;
    for(double offset:{0.,240.})
        lit+=red?overlap(offset+120.,19.2):
                 overlap(offset,14.4)+overlap(offset+38.4,14.4);
    return std::clamp(lit/w.width,0.,1.);
}
// Independent area oracle for compact, signed fixture times.
// Local tick endpoints, with fractional ticks for interpolated views.
double duty(double a,double b,double held,bool reduced,bool red=false) {
    if (reduced || !std::isfinite(a) || !std::isfinite(b)) return 0.;
    if (a==b) return held;
    if (b<a || b-a>24.) return 0.;
    return std::clamp((area(b/240.,red)-area(a/240.,red))*240./(b-a),0.,1.);
}
struct Lens { double length,span,step; };
Lens project(double range,double fov) {
    const double h=10668.-1.7, d=std::hypot(h,range);
    const double s=540./(d*std::tan(fov*rad*.5));
    return {s*37.57,s*34.1*h/d,s*231.5/60.};
}
double rightSide(double n,double e,double eyeN,double eyeE) {
    return -e*eyeN+n*eyeE;
}
// One slow travelling maximum sampled at 16 physical windows. A separate
// mask sets window area. Spatial filtering must preserve that duty as well.
double windowGain(double j,double phase,double minor,double pitch,bool reduced) {
    const double support=std::min(minor*tau/32.,pitch);
    return .5+(reduced?0.:.35*ramp((support-1.)/2.)*std::cos(tau*(j+.5-phase)/16.));
}
void checkRim() {
    using namespace scenery::transient;
    double legacyMin=1.,legacyMax=0.;
    for (int j=0;j<16;++j) {
        const double v=sectorGain(j/16.,.5,64.);
        legacyMin=std::min(v,legacyMin);
        legacyMax=std::max(v,legacyMax);
    }
    expect(near(legacyMax,legacyMin) && near(legacyMax,0.),"grating alias fixture");
    for (int i=0;i<1024;++i) {
        double low=1.,high=0.,sum=0.;
        const double phase=i/64.;
        for (int j=0;j<16;++j) {
            auto v=windowGain(j,phase,64.,5.,false);
            low=std::min(v,low); high=std::max(v,high); sum+=v;
            expect(near(windowGain(j,phase,64.,.6,false),.5) &&
                   near(windowGain(j,phase,4.,8.,false),.5) &&
                   near(windowGain(j,phase,64.,8.,true),.5),"rim alias");
            expect(near(v,windowGain((j+1)%16,phase+1.,64.,5.,false)),"phase direction");
        }
        expect(near(sum,8.) && high-low>.68,"resolved windows");
    }
    // For a front half at oblique incidence, local pitch and area vary.
    for(int i=0;i<256;++i) {
        double far=0.,weight=0.,resolved=0.;
        for(int j=0;j<8;++j) {
            const double c=j+.5, w=std::sin(c*tau/16.);
            weight+=w;
            far+=w*windowGain(j,i/16.,2.78,8.*w,false);
            resolved+=w*windowGain(j,i/16.,64.,8.*w,false);
        }
        expect(near(far/weight,.5) && resolved/weight>=.15 && resolved/weight<=.85,
               "visible arc, projected weights");
    }
    std::cout<<"rim legacy half-period centre gain "<<legacyMax
             <<", proposed mean 0.500 at 1024 phases\n";
}
// One 12 degree meteor in local sky coordinates. Times are accepted ticks
// relative to the event. "station" is the tick the head passed this point.
double meteorGain(double age,double station,double elevation,bool reduced=false) {
    if (reduced || !std::isfinite(age) || !std::isfinite(station) ||
        !std::isfinite(elevation) || station<0. || station>144. || age<station ||
        age-station>=30.) return 0.;
    const double dark=ramp((-6.-elevation)/6.);
    const double pulse=ramp(station/72.)*(1.-ramp((station-96.)/48.));
    const double remaining=1.-(age-station)/30.;
    return dark*pulse*remaining*remaining;
}
void checkMeteor() {
    const auto x=[](double tick) {
        return 540.*std::tan((tick/12.-6.)*rad)/std::tan(25.*rad);
    };
    const double travel=x(144.)-x(0.), wake=x(87.)-x(57.);
    expect(travel>243. && travel<244. && wake>50. && wake<51.,"meteor scale");
    expect(near(meteorGain(84.,84.,-12.),1.) &&
           near(meteorGain(84.,84.,-9.),.5) &&
           near(meteorGain(99.,84.,-12.),.25) &&
           meteorGain(114.,84.,-12.)==0. &&
           meteorGain(84.,85.,-12.)==0. &&
           meteorGain(84.,84.,-6.)==0. &&
           meteorGain(84.,84.,-12.,true)==0. &&
           meteorGain(150.,132.,-12.)>0. &&
           meteorGain(174.,144.,-12.)==0.,"meteor lifetime");
    // Same accepted instant at four rates, spanning the shader clock wrap.
    constexpr std::uint64_t origin=1024*240-36;
    for (int hz : {30,60,144,240}) {
        const auto ageAt=[=](int frame) {
            const auto numerator=frame*240;
            const auto tick=origin+numerator/hz;
            return double(tick-origin)+double(numerator%hz)/hz;
        };
        if(hz==144) expect(near(ageAt(49),81.+2./3.) &&
            near(meteorGain(ageAt(49),80.,-15.),(17./18.)*(17./18.)),"fractional meteor");
        expect(near(ageAt(hz/2),120.) &&
               near(meteorGain(ageAt(hz/2),114.,-15.),meteorGain(120.,114.,-15.)) &&
               meteorGain(ageAt(hz),120.,-15.)==0.,"meteor clock");
    }
    std::cout<<"meteor: full path "<<travel<<" px, central wake "<<wake<<" px\n";
}
} // namespace
int main() {
    {
        using namespace scenery::transient;
        const Due event{8172,4,50000,5*hz};
        const auto pass=atDeadline(event,false);
        const auto current=event.at+event.age;
        expect(pass.path.style==0 && sampleAt(pass,current).coverage==1. &&
               sampleAt(atDeadline(event,true),current).coverage==0.,"dusk route hazard");
        expect(sampleAt(pass,event.at-1).coverage==0. &&
               sampleAt(pass,event.at+18*hz).coverage==0.,"pass lifetime");
    }
    std::cout<<std::fixed<<std::setprecision(3);
    expect(near(night(3.),0.) && near(night(-4.),1.) && near(night(-.5),.5),"sky ramp");
    expect(sun(-2.,105.,0.)==0. && sun(-2.,10668.,0.)==1. &&
           sun(-4.,10668.,0.)==0. && sun(-3.3,10668.,24000.)>sun(-3.3,10668.,-24000.),"twilight");
    std::cout<<"dip degrees at 105 / 10668 m "<<dip(105.)<<" / "<<dip(10668.)<<"\n";
    expect(near(heat(-1.),0.) && near(heat(0.),0.) && near(heat(6.),.5) &&
           near(heat(12.),1.) && near(heat(960.),1.) && near(heat(996.),.5) &&
           near(heat(1032.),0.),"burner cursor");
    for (double e : {.01,.5,1.,8.,128.}) {
        expect(emit(2.,e,.8,1.,1.)*e<=.800001 &&
               near(emit(2.,e,.8,.5,.25),.125*emit(2.,e,.8,1.,1.)) &&
               emit(2.,e,.8,.025,1.)==0.,"exposure and transmission");
    }
    expect(emit(2.,0.,.8,1.,1.)==0. &&
           emit(2.,std::numeric_limits<double>::quiet_NaN(),.8,1.,1.)==0.,"invalid exposure");
    expect(near(emit(1.,1.,1.,.026,1.),.00002547257700977) &&
           near(emit(1.,1.,1.,.05,1.),.05*575./1331.) &&
           near(emit(1.,1.,1.,.08,1.),.08) && emit(1.,1.,1.,1.01,1.)==0.,"cloud fade");
    expect(near(exposure({8,.02},{32,.02},0.,false),6.38/24.) &&
           exposure({8,.02},{32,.02001},0.,false)==0. &&
           near(exposure({8,.02},{8,.020001},0.,false),1.) &&
           exposure({8,.02},{8,.02},.7,false)==.7 &&
           exposure({8,.02},{8,.02},.7,true)==0. &&
           emit(NAN,1.,1.,1.,1.)==0. && emit(1.,1.,1.,1.,NAN)==0.,"split clock and gain");
    for (int hz : {30,60,144,240}) {
        for (double start : {-.311,0.,.019,1.975}) {
            double integral=0.,red=0.;
            for (int i=0;i<hz;++i) {
                const auto a=240.*start+240.*i/hz,b=240.*start+240.*(i+1)/hz;
                const auto split=[](double t) {
                    return scenery::ambient::Instant{std::uint64_t(std::floor(t)+480.),t-std::floor(t)};
                };
                for(bool r:{false,true}) expect(near(exposure(split(a),split(b),0.,false,r),
                    duty(a,b,0.,false,r)),"split versus area");
                integral+=duty(a,b,0.,false)/hz;
                red+=duty(a,b,0.,false,true)/hz;
            }
            expect(near(integral,.12) && near(red,.08),"flash area");
        }
        std::cout<<"white / red at "<<hz<<" Hz: 120 / 80 ms per second, four offsets\n";
    }
    for(int origin : {0,240,480,24000}) {
        double on=0.;
        for (int t=origin;t<origin+240;t+=24) on+=duty(t,t+24,0.,false)*.1;
        expect(near(on,.12),"24 tick boundary");
    }
    expect(duty(.01,.01,.7,false)==.7 && duty(0.,.03,0.,true)==0. &&
           duty(1.,0.,1.,false)==0. && duty(240.,265.,1.,false)==0. && near(duty(240.,264.,0.,false),.6),"clock cuts");
    expect(rightSide(0.,1.,-1.,0.)>0. && rightSide(0.,-1.,-1.,0.)<0.,"port and starboard");
    for (double range : {9000.,24000.}) for (double fov : {1.,6.,50.,120.}) {
        const auto p=project(range,fov);
        std::cout<<range<<" m, "<<fov<<" deg, pixels "<<p.length<<" x "<<p.span
                 <<", per frame "<<p.step<<'\n';
    }
    expect(std::abs(project(24000.,1.).length-88.52)<.01 &&
           std::abs(project(24000.,50.).span-.61)<.01 &&
           project(24000.,120.).length<.5,"image scale");
    checkRim();
    checkMeteor();
    std::cout<<"PASS night math only\n";
}
