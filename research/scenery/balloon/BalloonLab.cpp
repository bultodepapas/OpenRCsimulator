// OpenRC ambient balloon design study. Standalone C++17, SI units.
// g++ -std=c++17 -O2 -Wall -Wextra -pedantic BalloonLab.cpp -o /tmp/balloon-lab
// /tmp/balloon-lab                 # run checks and report measurements
// /tmp/balloon-lab --csv > /tmp/balloon.csv
//
// Original numerical fixture for scenery design. It does not link OpenRC.
// North, east and positive UP here. Convert vertical signs at a NED boundary.
// Local air density and temperature are fixed per test. The envelope stays
// inflated, the fuel mass is nominal and the relative drag axes are split.
// No actual ground, obstacle map, weather policy, game camera or rendering.
// References for the physical relationships and visual response timing:
// https://www.polyu.edu.hk/aae/AAEVirtualLab/modules/hot-air-balloon/
// https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/Balloon_Flying_Handbook_FAA-H-8083-11B/bfh_chapter_7.pdf

// Optional check against OpenRC e6e15d3726db167c92e6148bd1af7262a11efedd.
// Native-only: --box (1 h), --sweep (20 Hz), --slow (5 s decisions), --fine (40 Hz).
// Add -DWITH_OPENRC -I/path/to/OpenRCsimulator/research/native-kernel/src
// and -ffp-contract=off to the build line above. Use a supported toolchain.
#ifdef WITH_OPENRC
#include "nk_spatial_weather.hpp"
#endif

#include <algorithm>
#include <array>
#include <cstdint>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <limits>
#include <stdexcept>
#include <string_view>

namespace lab {
constexpr double volume = 2200.0, diameter = 16.3, fixedKg = 300.0;
constexpr double area = 3.141592653589793 * diameter * diameter / 4.0;
constexpr double g = 9.80665, cp = 1005.0;
// Tuning assumptions for an empty gondola with equipment. No type-specific
// coefficients or real burner rating are implied by these test values.
constexpr double cd = 0.50, addedMassFactor = 0.50, heatW = 2.0e6, leakWPerK = 7000.0;
constexpr int pulseSec = 4, restSec = 4, controlHz = 10, demoSec = 480;
constexpr double slewMps = 0.20, initialHeight = 105.0;
struct Air { double rho = 1.225, kelvin = 288.15; };
struct Wind { double n = 0, e = 0, up = 0; };
struct State {
    double n = 0, e = 0, h = initialHeight, vn = 0, ve = 0, w = 0;
    double temp = 0, goal = initialHeight;
    int hotTicks = 0, restTicks = 0, burns = 0;
};

void require(bool ok, const char* why) {
    if (!ok) throw std::runtime_error(why);
}

bool bounded(double x, double lim) {
    return std::isfinite(x) && std::abs(x) <= lim;
}

// Guards describe only the lab domain. A caller should skip an invalid pass.
double equilibrium(Air a) {
    require(a.rho >= 0.5 && a.rho <= 1.6 && a.kelvin >= 220 && a.kelvin <= 330,
            "air outside fixture domain");
    const double ratio = 1.0 - fixedKg / (a.rho * volume);
    require(ratio > 0, "insufficient displaced mass");
    const double t = a.kelvin / ratio;
    const double duty = leakWPerK * (t - a.kelvin) / heatW;
    require(t < 390 && duty < double(pulseSec) / (pulseSec + restSec),
            "equilibrium outside fixture heat budget");
    return t;
}

struct Model {
    const int hz;
    const Air air;
    const double eq;
    State s;
    double power=heatW, loss=leakWPerK, sinkCd=cd;
    explicit Model(int rate = 20, Air a = {}) : hz(rate), air(a), eq(equilibrium(a)) {
        require(hz == 10 || hz == 20 || hz == 40, "unsupported integration rate");
        s.temp = eq;
    }
    // Use the same 10 Hz decision clock for all three integrator resolutions.
    // Only the temperature drives lift. The goal never sets position or speed.
    void command(int tick, double requested) {
        require(bounded(requested, 1000), "invalid altitude request");
        if (tick % (hz / controlHz) != 0) return;
        constexpr double slew = slewMps / controlHz;
        s.goal += std::clamp(requested - s.goal, -slew, slew);
        const double target = eq + std::clamp(0.10 * (s.goal - s.h) - 3.0 * s.w, -3.0, 3.0);
        const double capacity = air.rho * volume * air.kelvin / s.temp * cp;
        const double halfPulseK = 0.5 * pulseSec * power / capacity;
        if (!s.hotTicks && !s.restTicks && s.temp <= target - halfPulseK) {
            s.hotTicks = pulseSec * hz;
            ++s.burns;
        }
    }
    // Exact local solution of C(T) T' = b P - H (T-Ta) for constant air.
    // C(T) = cp * rho_air * V * Ta / T since the mouth is open.
    double heated(double seconds) const {
        const double limit = air.kelvin + (s.hotTicks ? power / loss : 0.0);
        const double k = loss * limit / (cp * air.rho * volume * air.kelvin);
        return limit / (1.0 + (limit / s.temp - 1.0) * std::exp(-k * seconds));
    }
    void advance(Wind wind) {
        require(bounded(wind.n, 100) && bounded(wind.e, 100) && bounded(wind.up, 50),
                "bad wind sample");
        const double dt = 1.0 / hz, displaced = air.rho * volume;
        const double hot = displaced * air.kelvin / heated(0.5 * dt);
        const double inertia = fixedKg + hot + addedMassFactor * displaced;
        const double k = 0.5 * air.rho * cd * area / inertia;
        // The added air mass resists acceleration but has no weight here.
        const double halfKick = 0.5 * dt * g * (displaced - hot - fixedKg) / inertia;
        const double dn = s.vn - wind.n, de = s.ve - wind.e;
        const double attenuation = 1.0 / (1.0 + k * std::hypot(dn, de) * dt);
        const double vn = wind.n + dn * attenuation, ve = wind.e + de * attenuation;
        const double slip = s.w + halfKick - wind.up;
        const double kv = slip < 0 ? k * (sinkCd/cd) : k;
        const double w = wind.up + slip / (1.0 + kv * std::abs(slip) * dt) + halfKick;
        s.n += 0.5 * (s.vn + vn) * dt;
        s.e += 0.5 * (s.ve + ve) * dt;
        s.h += 0.5 * (s.w + w) * dt;
        s.vn = vn;
        s.ve = ve;
        s.w = w;
        s.temp = heated(dt);
        if (s.hotTicks) {
            if (--s.hotTicks == 0) s.restTicks = restSec * hz;
        } else if (s.restTicks) {
            --s.restTicks;
        }
        require(bounded(s.h, 10000) && bounded(s.w, 100) && bounded(s.n, 1e7) &&
                bounded(s.e, 1e7) && bounded(s.temp, 600), "unstable model state");
    }
};

double smooth(double x) {
    x = std::clamp(x, 0.0, 1.0);
    return x * x * (3.0 - 2.0 * x);
}

// An authored test field, never an extra wind source in the game. The
// direction changes only with the layer. The short updraft is an air speed.
Wind sample(double t, double h) {
    const double layer = smooth((h - 107.0) / 18.0);
    const double thermal = 1.1 * smooth((t - 185.0) / 5.0) * smooth((215.0 - t) / 5.0);
    return {0.45 + 2.8 * layer, 3.2 - 2.6 * layer, thermal};
}

void row(double t, const State& s, Wind u) {
    std::cout << t << ',' << s.n << ',' << s.e << ',' << s.h << ',' << (s.hotTicks > 0)
              << ',' << s.temp << ',' << s.goal << ',' << u.n << ',' << u.e << ','
              << u.up << ',' << s.vn << ',' << s.ve << ',' << s.w << '\n';
}

struct Demo {
    Model m;
    explicit Demo(int hz) : m(hz) {
        const auto u = sample(0, m.s.h);
        m.s.vn = u.n;
        m.s.ve = u.e;
    }
    void step(int tick, bool csv = false, bool thermal = true) {
        const double t = double(tick) / m.hz;
        m.command(tick, t >= 45 && t < 265 ? 130.0 : initialHeight);
        auto u = sample(t, m.s.h);
        if (!thermal) u.up = 0;
        if (csv) row(t, m.s, u);  // burner flag applies to the following interval
        if (tick < demoSec * m.hz) m.advance(u);
    }
};

void csvFlight() {
    std::cout << std::fixed << std::setprecision(7)
              << "t_s,north_m,east_m,altitude_m,burner_on,temp_K,goal_m,wind_n_mps,"
                 "wind_e_mps,wind_up_mps,vn_mps,ve_mps,vup_mps\n";
    Demo d(20);
    for (int i = 0; i <= demoSec * d.m.hz; ++i) d.step(i, true);
}

double distance(const State& a, const State& b) {
    return std::hypot(a.n - b.n, a.e - b.e, a.h - b.h);
}

void hold(Air air) {
    Model m(20, air);
    double low = 0, high = 0;
    for (int i = 0; i < 1800 * m.hz; ++i) {
        m.command(i, initialHeight);
        m.advance({});
        low = std::min(low, m.s.h - initialHeight);
        high = std::max(high, m.s.h - initialHeight);
        require(m.s.n == 0 && m.s.e == 0, "drift in still air");
    }
    require(low > -4 && high < 4 && m.s.burns > 0, "altitude hold failed");
    std::cout << "PASS calm 1800 s, rho=" << air.rho << ", ambient K=" << air.kelvin
              << ", equilibrium K=" << m.eq << ", height error m=[" << low << ", "
              << high << "], burns=" << m.s.burns << '\n';
}

void downwind() {
    Model m;
    // Isolate drift by holding a steady thermal state at each step midpoint.
    // Check the asymptotic speed and analytical solution for flow toward the east.
    const double k = 0.5 * m.air.rho * cd * area / ((1.0 + addedMassFactor) * m.air.rho * volume);
    for (int i = 0; i < 300 * m.hz; ++i) {
        const double old = m.s.ve;
        m.s.temp = m.heated(-0.5 / m.hz);
        m.advance({0, 4, 0});
        m.s.temp = m.eq;
        require(m.s.ve > old && m.s.ve <= 4 && m.s.vn == 0, "wrong downwind response");
    }
    const double expected = 4.0 - 4.0 / (1.0 + k * 4.0 * 300);
    require(std::abs(m.s.ve - expected) < 1e-10, "drag reference mismatch");
    std::cout << "PASS 4 m/s wind from rest, east speed at 300 s=" << m.s.ve << " m/s\n";
}

void pulse() {
    Model m;
    m.s.hotTicks = pulseSec * m.hz;
    for (int i = 0; i < pulseSec * m.hz; ++i) m.advance({});
    const double h4 = m.s.h, t4 = m.s.temp;
    for (int i = 0; i < 6 * m.hz; ++i) m.advance({});
    require(m.s.hotTicks == 0 && t4 > m.s.temp && h4 > initialHeight &&
            m.s.h > h4 + 1 && m.s.w > 0, "missing post-burn climb");
    std::cout << "PASS single pulse, rise at 4 s=" << h4 - initialHeight
              << " m, at 10 s=" << m.s.h - initialHeight << " m\n";
}

void invalid() {
    const double nan = std::numeric_limits<double>::quiet_NaN();
    const double inf = std::numeric_limits<double>::infinity();
    int rejected = 0;
    Model m;
    for (const Air a : {Air{0, 290}, Air{1.2, nan}, Air{0.5, 330}}) {
        try { Model bad(20, a); } catch (const std::runtime_error&) { ++rejected; }
    }
    try { m.advance({0, nan, 0}); } catch (const std::runtime_error&) { ++rejected; }
    try { m.command(0, inf); } catch (const std::runtime_error&) { ++rejected; }
    try { Model bad(0); } catch (const std::runtime_error&) { ++rejected; }
    require(rejected == 6 && m.s.h == initialHeight && m.s.temp == m.eq && m.s.goal == initialHeight,
            "invalid-input check failed");
    std::cout << "PASS rejected " << rejected << " bad inputs\n";
}

void crosscheck() {
    Demo coarse(10), base(20), fine(40), replay(20), noThermal(20);
    double e10 = 0, e20 = 0, peak = 0, minUp = 0, maxUp = 0;
    double thermalRise = 0;
    bool changedCourse = false;
    for (int i = 0; i < demoSec * 10; ++i) {
        coarse.step(i);
        for (int j = 0; j < 2; ++j) {
            base.step(2*i+j);
            replay.step(2*i+j);
            noThermal.step(2*i+j, false, false);
        }
        for (int j = 0; j < 4; ++j) fine.step(4*i+j);
        const State& s = base.m.s;
        const State& r = replay.m.s;
        if (i < 1850) require(distance(s,noThermal.m.s) == 0, "early thermal");
        if (i == 2149) thermalRise = s.h - noThermal.m.s.h;
        require(distance(s,r) == 0 && s.temp == r.temp && s.w == r.w && s.vn == r.vn &&
                s.ve == r.ve && s.goal == r.goal && s.burns == r.burns &&
                s.hotTicks == r.hotTicks && s.restTicks == r.restTicks, "replay mismatch");
        e10 = std::max(e10, distance(coarse.m.s, fine.m.s));
        e20 = std::max(e20, distance(s, fine.m.s));
        peak = std::max(peak, s.h);
        minUp = std::min(minUp, s.w);
        maxUp = std::max(maxUp, s.w);
        changedCourse |= s.vn > s.ve;
    }
    const auto& s = base.m.s;
    std::cout << "Demo 480 s, north/east/height m=" << s.n << '/' << s.e << '/' << s.h
              << ", peak m=" << peak << ", vertical m/s=[" << minUp << ", " << maxUp
              << "], burns=" << s.burns << '\n'
              << "Extra height vs no updraft at 215 s=" << thermalRise << " m\n"
              << "Peak position differences vs 40 Hz, 10 Hz=" << e10 << " m, 20 Hz=" << e20 << " m\n";
    require(thermalRise > 1 && thermalRise < 10 && sample(215.0, s.h).up == 0,
            "finite thermal response failed");
    require(changedCourse && s.ve > s.vn && peak > 130 && std::abs(s.h-initialHeight) < 4,
            "layer traversal failed");
    require(e10 < 2.0 && e20 < 1.0 && e20 <= e10, "integration comparison failed");
    std::cout << "PASS shear, finite thermal, same-build replay, 10/20/40 Hz comparison\n";
}
// Geometry plausibility. The local section is a similar polygon at each
// ring. A virtual mouth cap closes the volume for this calculation only.
struct Section { double h, r; };
Section curve(Section a, Section b, Section c, Section d, double t) {
    const double q = 1 - t, u = q*q*q, v = 3*q*q*t, w = 3*q*t*t, x = t*t*t;
    return {u*a.h+v*b.h+w*c.h+x*d.h, u*a.r+v*b.r+w*c.r+x*d.r};
}
void geometry(int segments, int lower, int upper) {
    const double da = 2 * 3.141592653589793 / segments;
    const auto radius = [=](int j) {
        return segments == 24 ? 1.0 : 1.0 - .003*(1+std::cos(24*j*da));
    };
    double factor = 0, total = 0, moment = 0;
    for (int i = 0; i < segments; ++i)
        factor += .5 * radius(i) * radius(i+1) * std::sin(da);
    Section old{0,2};
    for (int i = 1; i <= lower+upper; ++i) {
        Section cur = i <= lower ?
            curve({0,2},{2.5,4.5},{4.5,8.15},{8.8,8.15},double(i)/lower) :
            curve({8.8,8.15},{13.5,8.15},{16.4,5},{16.4,0},double(i-lower)/upper);
        const double h = cur.h-old.h, a = old.r, b = cur.r;
        const double dv = factor*h*(a*a + a*b + b*b)/3;
        require(h>0 && a>0 && b>=0 && b<=8.15, "bad surface");
        total += dv;
        moment += old.h*dv + factor*h*h*(a*a+2*a*b+3*b*b)/12;
        old = cur;
    }
    require(std::abs(total/volume - 1) < (segments==96 ? .001 : .03), "bad mesh volume");
    std::cout << "PASS rings " << segments << " segments, triangles=" << segments*(2*(lower+upper)-1)
              << ", capped volume m3=" << total << ", centroid above mouth m=" << moment/total << '\n';
}

// Analytic design check, no frustum culling or scenery loaded. Camera at
// (0,0,1.7 up) looking at (300,0,8 up), no roll, 50 deg vertical.
void passGeometry() {
    const double a = std::atan2(6.3,300.0);
    const double depth = 520*std::cos(a) + (105-1.7)*std::sin(a);
    const double scale = 540/(depth*std::tan(25*3.141592653589793/180));
    const double y = 540 - scale*((105-1.7)*std::cos(a)-520*std::sin(a));
    // Sample the detailed profile in perspective. Off-axis width exceeds
    // the first-order centered estimate. Column 0 sits on +north here.
    const auto width = [&](double east){
        double lo=1e9, hi=-1e9;
        for (int i=0;i<=30;++i) {
            Section ring = i <= 16 ?
                curve({0,2},{2.5,4.5},{4.5,8.15},{8.8,8.15},i/16.) :
                curve({8.8,8.15},{13.5,8.15},{16.4,5},{16.4,0},(i-16)/14.);
            for (int j=0;j<96;++j) {
                const double theta=2*3.141592653589793*j/96;
                const double r=ring.r*(1-.003*(1+std::cos(24*theta)));
                const double z=depth+r*std::cos(theta)*std::cos(a)+(ring.h-8.75582)*std::sin(a);
                const double x=scale*depth*(east+r*std::sin(theta))/z;
                lo=std::min(lo,x);
                hi=std::max(hi,x);
            }
        }
        return hi-lo;
    };
    require(std::abs(width(245)-40)<.5 && std::abs(width(0)-36)<.5, "perspective size");
    std::cout << "PASS starting width px=" << width(245) << ", centered width px=" << width(0) << '\n';
    for (const bool compact : {false,true}) {
        const double radius=compact ? 495.0 : 900.0;
        const double fade=compact ? 48.0 : 120.0;
        const double period=(radius*2-fade)/1.5;
        for (double aspect : {16./9, 21./9, 32./9}) {
            const double limit = 540*aspect/scale;
            const double gap = period - 2*std::min(radius,limit)/1.5;
            std::cout << "PASS half-length m=" << radius << ", aspect=" << aspect << ", center x,y=" << 540*aspect+245*scale
                      << ',' << y
                      << ", off-camera seconds (negative = overlap)=" << gap << '\n';
            if (aspect>2 && aspect<3) {
                if (compact) require(std::abs(gap+32)<1e-6, "wide camera overlap");
                continue;
            }
            const double expected=compact ? (aspect<2 ? 50.96208 : -32.) :
                                          (aspect<2 ? 542.96208 : -34.07583);
            require(std::abs(gap-expected)<.001, "view projection");
            // Cylinder radius plus the maximum positive camera-depth
            // correction from the full vertical extent, at the side plane.
            const double tanHalfX=limit/depth;
            const double margin=diameter/2*std::hypot(1.,tanHalfX)+14*std::abs(std::sin(a))*tanHalfX;
            if (aspect < 2) require(radius-fade > limit + margin, "handoff in reference view");
        }
    }
}

// Diagnostic only. The thermal reference is a published CFD case for a
// different envelope. Compare average slopes over finite windows.
// https://escholarship.org/uc/item/68j7s6j5
void auditModel() {
    for(bool alternative : {false,true}){
        Model v;
        if (alternative) { v.loss=6862.; v.power=2673000.; }
        v.s.temp=373.1;
        const double cooling=(v.heated(42.5)-373.1)/42.5;
        v.s.temp=370;
        v.s.hotTicks=3*v.hz;
        const double heating=(v.heated(3)-370.)/3;
        require(cooling<0 && heating>0,"invalid thermal slope");
        std::cout << "Thermal diagnostic H=" << v.loss << ", P=" << v.power
                  << ", mean slopes off/on K/s=" << cooling << '/' << heating << '\n';
    }
    // Constant inertia reference. Quadratic slip leaves 1/11 of the
    // starting difference at ten half-times (Daidzic 2022).
    const double k=.5*cd*area/((1+addedMassFactor)*volume);
    const double t_half=1/(4*k);
    require(std::abs(1-1/(1+4*k*10*t_half)-10./11)<1e-12,"slip half-time");
    std::cout << "Slip half-time at 4 m/s=" << t_half << " s, 90% at 2 m/s="
              << 9/(2*k) << " s\n";
    // Check the sign branch using upward world motion slower than the air.
    Model a,b;
    a.s.w=b.s.w=.3;
    b.sinkCd=.90;
    a.advance({0,0,1.4});
    b.advance({0,0,1.4});
    require(b.s.w>a.s.w && b.s.w<1.4,"wrong vertical slip sign");
    Model c,d;
    c.s.w=d.s.w=-.3;
    d.sinkCd=.90;
    c.advance({0,0,-1.4});
    d.advance({0,0,-1.4});
    require(c.s.w==d.s.w,"world sign used instead of air-relative sign");
}

// Display the two most recent complete motion samples. A zero-weight slot
// can retire only when the presentation cursor reaches the transfer end.
void delayedTransfer() {
    constexpr int step=12, first=110720, length=32*240, end=first+length;
    constexpr auto lastStart=[](int deadline,int error) {
        return deadline-error-length-step;
    };
    static_assert(lastStart(end,0)==110708 && lastStart(end+step,0)==first);
    const auto east=[](int t) { return 245.-1.5*t/240.; };
    int cases=0;
    for(int origin=0; origin<step; ++origin) {
        int terminal=-1;
        for(int n=end-step; n<=end+step; ++n) {
            const int upper=n-(n-origin)%step;
            for(double f : {0., .25, .5, .999, 1.}) {
                const double shown=n+f-step;
                const bool retained=n<end+step;
                const bool draw=shown<end;
                require(!draw || retained,"early release");
                if(retained && !draw)
                    require(n==end+step-1 && f==1.,"bad pause endpoint");
                if(!retained) continue;
                const double weight=(shown-(upper-step))/step;
                require(weight>=0 && weight<=1,"missing interpolation bracket");
                const double x=(1-weight)*east(upper-step)+weight*east(upper);
                require(std::abs(x-(245.-1.5*shown/240.))<1e-10,"delayed pose");
                // Use the integer cursor for retirement. The interpolated
                // coordinate at the exact endpoint can round below -495.
                require(upper<=end+step-1 && (draw ? x>-495. : std::abs(x+495.)<1e-10),
                        "late terminal sample");
                terminal=upper;
                ++cases;
            }
        }
        if(origin==0) require(terminal==118404,"original phase upper bracket");
    }
    // With just 80 s remaining a successful rolling check cannot admit a pass.
    const auto admits=[](int remaining) { return remaining>=90*240+step; };
    require(!admits(80*240) && !admits(90*240+step-1) && admits(90*240+step),
            "admission horizon");
    std::cout<<"PASS delayed transfer "<<cases<<" brackets, marker "<<end
             <<", upper 118404, release "<<end+step<<'\n';
}

// Analytic path membership only. The separate delayedTransfer checks retention.
// Two hours of the ideal steady pass at the host's accepted-tick cadence.
void handoffClock() {
    constexpr int hz=240, first=110720, span=32*hz, cycle=628*hz;
    constexpr double drift=1.5/hz;
    const double a=std::atan2(6.3,300.);
    const double depth=520*std::cos(a)+103.3*std::sin(a);
    const double tanX=(16./9.)*std::tan(25*3.141592653589793/180.);
    const double hiddenAt=depth*tanX+diameter/2*std::hypot(1.,tanX)+14*std::abs(std::sin(a))*tanX;
    int transfers=0, launch=first, retire=-1;
    int origin=0;
    for(int tick=0; tick<=7200*hz; ++tick) {
        if(tick==retire) {
            origin=retire-span;
            retire=-1;
        }
        const double e=(origin==0 ? 245.0 : 495.0)-drift*(tick-origin);
        if(tick==launch) {
            require(retire==-1 && std::abs(e+447)<1e-8,"late or duplicate transfer");
            ++transfers;
            retire=tick+span;
            launch+=cycle;
        }
        require(std::abs(e)<=495,"analytic center escaped");
        if(retire>=0) {
            const int age=tick-(retire-span);
            const double incoming=495.-age*drift;
            const double blend=smooth(double(age)/span);
            require(age>=0 && age<span && blend>=0 && blend<=1,"coverage range");
            require(-e>hiddenAt && incoming>hiddenAt,"transfer reached 16:9 frustum");
            require(std::abs(incoming-e-942)<1e-8,"broken spacing");
        }
    }
    const int late=((first+5*hz-1)/(5*hz))*(5*hz);
    const int early=late-5*hz;
    require(transfers==11 && late+span>first+span && 245.-early*drift < -hiddenAt,
            "clock alias counterexample changed");
    std::cout<<"PASS 2 h fixed track, transfers="<<transfers<<", first tick="<<first
             <<", hull hidden threshold m="<<hiddenAt<<", 5 s polling overshoot m="
             <<(late-first)*drift<<", earlier poll slack m="<<(early*drift-245.-hiddenAt)<<'\n';
}

#ifdef WITH_OPENRC
// Fixture index 4. A real observer uses the layout bound by FlightSession.
bool freshWindow(const std::vector<nk::R>& aux, int sourceTick, int tick) {
    if(tick<0 || sourceTick!=tick || aux.size()!=11 || aux[10].v!=std::max(0,tick-1)*(1./240.))
        return false;
    for(int j=4;j<10;++j)
        if(!std::isfinite(aux[j].v) || (tick==0 && j<7 && aux[j].v!=aux[j+3].v))
            return false;
    return true;
}

void windowClock() {
    constexpr double dt=1./240.;
    auto weather=nk::weather_uniform(0,0,0,0,4,14,3,true,false,0,1.225,1);
    nk::R p[]{520,245,-105};
    std::vector<nk::R> aux(11);
    require(freshWindow(aux,0,0) && !freshWindow(aux,0,1),"restart sample");
    aux[4]=1; aux[7]=2;
    require(!freshWindow(aux,0,0),"invalid restart pair");
    aux[10]=10*dt;
    // At tick 12 the stale [10,11] window can still return a plausible value.
    const auto stale=nk::weather_wind(weather,p,12*dt,aux,4,dt);
    require(stale[0].v==2 && !freshWindow(aux,12,12),"stale noise passed");
    aux[10]=12*dt;
    require(!freshWindow(aux,12,12),"future noise passed");
    aux[4]=2; aux[7]=3; aux[10]=11*dt;
    const auto good=nk::weather_wind(weather,p,12*dt,aux,4,dt);
    require(freshWindow(aux,12,12) && std::abs(good[0].v-3)<1e-12,"current window");
    aux[5]=std::numeric_limits<double>::quiet_NaN();
    require(!freshWindow(aux,12,12),"nonfinite window");
    aux.pop_back();
    require(!freshWindow(aux,12,12),"truncated window");
    std::cout<<"PASS clamped stale N="<<stale[0].v<<" rejected, current="<<good[0].v<<'\n';
}

// Spatial v3 profile above the free-air join. The moving band changes
// horizontal wind at fixed altitude. Positions in this check are held.
void travelingBand() {
    nk::SpatialWeather f;
    f.half_extent_north_m=f.half_extent_east_m=10000;
    f.max_height_agl_m=200; f.time_horizon_s=86400;
    f.surface_top=80; f.free_air_join_height=20; f.gust_transition_height=3;
    f.free_air_ned={-2.1,0,0};
    f.has_band=true; f.band={0,1,-100,200,1,2};
    const auto sample=[&](double east,double t,double want) {
        nk::R p[]{520,east,-105};
        const auto v=nk::spatial_weather_sample(f,p,t);
        require(v.ok && std::abs(v.wind_ned[0].v-want)<1e-11 &&
                v.wind_ned[1].v==0 && v.wind_ned[2].v==0,"traveling band");
    };
    sample(245,145,-2.1); sample(245,195,-2.94375);
    sample(245,245,-4.1); sample(245,345,-2.1);
    sample(0,245,-2.1);
    f.epoch_offset_s=100;
    sample(245,145,-4.1);
    f.has_band=false;
    sample(245,145,-2.1);
    std::cout<<"PASS spatial v3 band N m/s at east 245 and 0: -4.1 / -2.1, epoch checked\n";
}

// Offline weather challenge with the Gentle Practice constants in wind_config.gd.
// Independent small PCG32 / Box-Muller replay using local libm, with the pinned
// test_wind_turbulence.gd seed check. This random stream must never run in a
// production observer. Consume the host's accepted window there instead.
struct PracticeNoise {
    std::uint64_t state=0;
    explicit PracticeNoise(std::uint64_t seed) {
        draw(); state+=seed; draw();
    }
    std::uint32_t draw() {
        const auto prev=state;
        state=prev*6364136223846793005ULL+2885390081777926815ULL;
        const unsigned rot=unsigned(prev>>59);
        const auto x=std::uint32_t((prev^(prev>>18))>>27);
        return (x>>rot)|(x<<((32-rot)&31));
    }
    double unit() {
        const auto a=draw()>>5;
        const auto b=draw()>>6;
        return (double(a)*67108864.+b+.5)/9007199254740992.;
    }
    std::array<double,2> pair() {
        const double radius=std::sqrt(-2*std::log(unit()));
        const double theta=6.2831853071795864769*unit();
        return {radius*std::cos(theta),radius*std::sin(theta)};
    }
};
bool practice(int hz, unsigned seed=20261011, bool adaptive=false, double reserve=0.) {
    PracticeNoise check(12345);
    const auto ans=check.pair();
    require(std::abs(ans[0]-.28473044520054)<1e-12 &&
            std::abs(2*ans[1]+3.01749330630478)<1e-12 &&
            check.state==4665899913361710971ULL,"PCG reference");
    const double alpha=std::exp(-.1/.5), beta=std::sqrt(1.-alpha*alpha);
    require(std::abs(1.25*alpha+.8*beta*ans[0]-1.15420212374793)<1e-12 &&
            std::abs(.5*alpha+1.2*beta*ans[1]+.63018092155486)<1e-12,"OU reference");
    PracticeNoise rng(seed);
    constexpr double dt=1./240;
    const double decay=std::exp(-dt/3.), gain=std::sqrt(1-decay*decay);
    const double sigma[]{.15,.15,.08};
    const auto weather=nk::weather_uniform(1.5,90,.6,.15,4,14,3,true,false,0,1.225,1);
    std::vector<nk::R> aux(11);
    Model m(hz), next(hz);
    const int duration=adaptive ? 16 : 24;
    int start=-1, checked=0;
    double slack=1e9;
    m.s.n=520; m.s.e=245;
    double t447=-1, t495=-1, lastInside=-1, firstHidden=-1;
    const double a=std::atan2(6.3,300.), tanX=(16./9.)*std::tan(25*3.141592653589793/180.);
    for(int tick=0;tick<=600*240;++tick) {
        const auto xy=rng.pair(), z=rng.pair();
        const double u[]{xy[0],xy[1],z[0]};
        for(int j=0;j<3;++j) {
            const double old=aux[7+j].v;
            const double next=tick ? decay*old+sigma[j]*gain*u[j] : sigma[j]*u[j];
            aux[4+j]=tick ? old : next;
            aux[7+j]=next;
        }
        aux[10]=std::max(0,tick-1)*dt;
        if(tick%(240/hz)) continue;
        require(freshWindow(aux,tick,tick),"practice window");
        const double t=tick*dt;
        nk::R p[]{m.s.n,m.s.e,-m.s.h};
        const auto w=nk::weather_wind(weather,p,t,aux,4,dt);
        if(!tick){m.s.vn=w[0].v; m.s.ve=w[1].v;}
        const auto gap=[&](const State& s) {
            const double z=s.n*std::cos(a)+(s.h-1.7)*std::sin(a);
            return std::abs(s.e)-tanX*z-diameter/2*std::hypot(1.,tanX)
                -14*std::abs(std::sin(a))*tanX;
        };
        if(t447<0 && m.s.e<=-447) t447=t;
        const bool trigger=adaptive ? m.s.e<0 && gap(m.s)>=3 : m.s.e<=-447;
        if(start<0 && trigger) {
            start=tick;
            next.s.n=520; next.s.e=495; next.s.vn=w[0].v; next.s.ve=w[1].v;
        }
        // Both slots observe the same uniform temporal weather. Keep the
        // evaluation of future margin out of the trigger.
        if(start>=0 && tick-start<=duration*240) {
            slack=std::min({slack,gap(m.s),gap(next.s)});
            ++checked;
            next.command((tick-start)/(240/hz),105.);
            next.advance({w[0].v,w[1].v,-w[2].v});
        }
        // A real vertex on the 24-segment Far shoulder at azimuth 45 degrees.
        const double q=diameter/(2*std::sqrt(2.));
        const double side=m.s.e+q+tanX*((m.s.n+q)*std::cos(a)
                                +(m.s.h-1.7+8.8-8.75582)*std::sin(a));
        if(side>=0) lastInside=t;
        if(side<0 && firstHidden<0) firstHidden=t;
        if(m.s.e<=-495){t495=t;break;}
        m.command(tick/(240/hz),105.);
        m.advance({w[0].v,w[1].v,-w[2].v});
    }
    require(t447>0 && t495>t447,"missing endpoints");
    const bool fitted=start>=0 && checked==duration*hz+1 && slack>0 &&
        t495-start*dt>duration+reserve;
    if(seed!=20261011) return fitted;
    require(t495-t447<32 && firstHidden>t495-32 &&
            lastInside>=t495-32,"expected a short Gentle Practice handoff");
    require(fitted,"two-slot candidate enters fixed frustum");
    std::cout<<"PASS Gentle Practice stress "<<hz<<" Hz, last visible vertex s="<<lastInside
             <<", first outside s="<<firstHidden<<", E -447/-495 s="<<t447<<"/"<<t495
             <<", remaining s="<<t495-t447<<", 24 s min plane slack m="<<slack<<'\n';
    return fitted;
}
void challengePractice(unsigned begin, bool adaptive, double reserve) {
    int fit20=0, fit40=0, disagree=0;
    for(unsigned seed=begin; seed<begin+64; ++seed) {
        const bool a=practice(20,seed,adaptive,reserve), b=practice(40,seed,adaptive,reserve);
        fit20+=a; fit40+=b; disagree+=a!=b;
    }
    std::cout<<"64 seeds starting "<<begin<<(adaptive ? ", adaptive 16 s" : ", fixed 24 s")<<", reserve s="<<reserve<<", 20 Hz="<<fit20
             <<", 40 Hz="<<fit40<<", disagreements="<<disagree<<'\n';
}

// Synthetic sensitivity study. Same 1 h, start, layer and 20 Hz cadence as
// box(). This low-level sampler fixture bypasses production admission.
// A failing run continues after leaving the test rectangle so the first exit
// is visible in the CSV. An actual director must intervene BEFORE that exit.
struct Outcome {
    int turns=0;
    double lowE=245, highE=245, north=520, highH=105, lowH=105, firstExit=-1;
    // Upright cylinder only. Margins for obstacles, uncertainty and swing remain external.
    double minGap=1e9, firstContact=-1;
    bool contained() const {return firstExit < 0;}
    bool qualifies() const {return contained() && turns >= 4;}
};
Outcome probe(double cross, double amplitude, Air a, int variant, double trigger, int hz, bool slow, int offsetTick=0){
    nk::SpatialWeather f;
    f.half_extent_north_m=f.half_extent_east_m=10000;
    f.max_height_agl_m=200; f.time_horizon_s=86400;
    f.surface_top=70; f.free_air_join_height=20; // end join at 90 m, below every probe
    f.ground_extension_m=.25;
    f.free_air_ned={cross,-1.5,0};
    f.layers={{140,26,0,amplitude}};
    Model m(hz,a);
    if(variant==2) m.sinkCd=.90; // descending slip probe only
    if(variant==3){m.loss=6862.;m.power=2673000.;}
    m.s.n=520; m.s.e=245; m.s.vn=cross; m.s.ve=-1.5;
    double desired=105;
    int direction=-1;
    Outcome result;
    for (int i=0; i<3600*m.hz; ++i) {
        if (!slow || i % (5*m.hz) == offsetTick) {
            if (m.s.e < -trigger) desired=140;
            if (m.s.e >  trigger) desired=105;
        }
        auto at=[&](double offset){
            nk::R p[]{m.s.n,m.s.e,-m.s.h-offset};
            auto q=nk::spatial_weather_sample(f,p,double(i)/m.hz);
            require(q.ok,"bad stress sample");
            return Wind{q.wind_ned[0].v,q.wind_ned[1].v,-q.wind_ned[2].v};
        };
        Wind u=at(0);
        if (variant==1){
            // Width of the envelope matters in shear. This rule is a
            // sensitivity probe, not a calibrated aerodynamic quadrature.
            Wind b=at(-5), c=at(5);
            u={(b.n+2*u.n+c.n)/4,(b.e+2*u.e+c.e)/4,(b.up+2*u.up+c.up)/4};
        }
        m.command(i,desired);
        m.advance(u);
        if(direction*m.s.ve < -.05) {
            require(direction*u.e<0,"unforced reversal");
            ++result.turns; direction=-direction;
        }
        result.lowE=std::min(result.lowE,m.s.e);
        result.highE=std::max(result.highE,m.s.e);
        result.lowH=std::min(result.lowH,m.s.h);
        result.highH=std::max(result.highH,m.s.h);
        result.north=m.s.n;
        // Inflated boundary is a collision at equality. The horizontal domain is
        // convex, so a linear segment between two passing centers also passes.
        const double gap=std::min({120.-std::abs(m.s.n-520)-diameter/2,
                420.-std::abs(m.s.e)-diameter/2,m.s.h-70.-13.696,165.-m.s.h-7.645});
        result.minGap=std::min(result.minGap,gap);
        if (result.firstContact<0 && gap<=1e-7) result.firstContact=double(i+1)/m.hz;
        // Roundoff guard is far smaller than a tick of motion.
        if(result.firstExit<0 && (std::abs(m.s.n-520)>120+1e-7 ||
             std::abs(m.s.e)>420+1e-7 || m.s.h<70 || m.s.h>165))
            result.firstExit=double(i+1)/m.hz;
    }
    require(result.lowH>95,"probe entered transition");
    require(std::abs(result.north-(520+3600*cross))<1e-5,"cross-track consistency");
    return result;
}
void phaseStress(){
    for (int v : {0,3}) {
        int centers=0, hulls=0;
        double lo=1e9,hi=-1e9;
        for (int offset=0;offset<100;++offset) {
            const auto r=probe(0.,v==0 ? 3. : 3.75,Air{},v,145.,20,true,offset);
            centers+=r.contained();
            hulls+=r.firstContact<0;
            lo=std::min(lo,r.highE);
            hi=std::max(hi,r.highE);
        }
        std::cout<<"5 s poll phase x100, variant="<<v<<", max east range="
                 <<lo<<".."<<hi<<", centers="<<centers<<", hulls="<<hulls<<'\n';
    }
}

void sweep(int hz, bool slow){
    std::cout << "variant,trigger_m,cross_mps,layer_delta_e_mps,rho,ambient_K,turns,west_min_m,"
                 "east_max_m,north_end_m,height_min_m,height_max_m,first_exit_s,contained,center_four_turns,min_gap_m,first_contact_s,cylinder_clear\n";
    const char* names[]{"base","three_heights","sink_drag","heat_fit"};
    for(int v=0;v<4;v++)
        for(double trigger:{145.,55.})
            for(Air a:{Air{},Air{.93,300.},Air{1.30,275.}})
                for(double cross:{-.10,-.03,0.,.03,.10})
                    for(double amplitude:{1.5,1.8,2.25,3.,3.75}){
                        auto r=probe(cross,amplitude,a,v,trigger,hz,slow);
                        if(amplitude==1.5) require(!r.turns,"returned without an eastward wind");
                        if(std::abs(cross)>.09) require(!r.contained(),"unbounded lateral drift");
                        if(hz==20 && !slow && !v && trigger==145 && a.rho==1.225 && cross==0 && amplitude==3)
                            require(r.qualifies() && r.turns==6 && std::abs(r.lowE+374.31770)<.001,
                                    "first design case changed");
                        std::cout << names[v] << ',' << trigger << ',' << cross << ',' << amplitude
                                  << ',' << a.rho << ',' << a.kelvin << ',' << r.turns << ','
                                  << r.lowE << ',' << r.highE << ',' << r.north << ',' << r.lowH
                                  << ',' << r.highH << ',' << r.firstExit << ',' << r.contained()
                                  << ',' << r.qualifies() << ','
                                  << r.minGap << ',' << r.firstContact << ','
                                  << (r.firstContact<0) << '\n';
                    }
}

// A second synthetic profile, using the OpenRC spatial sampler. Opposing
// layers only. Horizontal velocity is never commanded after initialization.
// This is a test of the director concept, not a stock weather preset.
void box(bool dump) {
    nk::SpatialWeather field;
    field.half_extent_north_m=field.half_extent_east_m=10000;
    field.max_height_agl_m=200;
    field.time_horizon_s=86400;
    field.surface_top=80;
    field.free_air_join_height=20;
    field.ground_extension_m=.25;
    field.free_air_ned={0,-1.5,0};
    field.layers={{140,26,0,3}};
    Model m;
    m.s.n=520; m.s.e=245; m.s.ve=-1.5;
    double desired=105, lo=m.s.e, hi=m.s.e, bottom=m.s.h, top=m.s.h;
    int turns=0, direction=-1;
    if (dump) std::cout << "t_s,east_m,height_m,wind_e_mps,speed_e_mps,goal_m,burner_on\n";
    for(int i=0;i<=3600*m.hz;++i) {
        if (m.s.e < -145) desired=140;
        if (m.s.e > 145) desired=105;
        const double t=double(i)/m.hz;
        nk::R p[]{m.s.n,m.s.e,-m.s.h};
        const auto u=nk::spatial_weather_sample(field,p,t);
        require(u.ok,"opposed layer sample refused");
        m.command(i,desired);
        if (dump && i%m.hz==0)
            std::cout << t << ',' << m.s.e << ',' << m.s.h << ',' << u.wind_ned[1].v
                      << ',' << m.s.ve << ',' << m.s.goal << ',' << (m.s.hotTicks>0) << '\n';
        if (i==3600*m.hz) break;
        m.advance({u.wind_ned[0].v,u.wind_ned[1].v,-u.wind_ned[2].v});
        if (direction*m.s.ve < -.05) {
            require(direction*u.wind_ned[1].v<0, "turn unsupported by wind");
            ++turns;
            direction=-direction;
        }
        lo=std::min(lo,m.s.e); hi=std::max(hi,m.s.e);
        bottom=std::min(bottom,m.s.h); top=std::max(top,m.s.h);
    }
    if (!dump) std::cout << "Opposed layers 3600 s, turns=" << turns
                         << ", east range m=[" << lo << ", " << hi
                         << "], height m=[" << bottom << ", " << top << "]\n";
    require(turns>=4 && m.s.n==520 && lo>-420 && hi<420, "opposed layers excursion");
    if (!dump) std::cout << "PASS direction follows available layers\n";
}

// Use actual header-level samplers with hand-prepared coefficients. This
// bypasses the Godot loader, snapshot admission, OU generator and session.
void openrc() {
    const auto uniform = nk::weather_uniform(1.5,90,0,0,4,14,3,false,false,0,1.225,1);
    Model west;
    west.s.n=520; west.s.e=245; west.s.ve=-1.5;
    for (int i=0; i<600*west.hz; ++i) {
        nk::R p[]{west.s.n, west.s.e, -west.s.h};
        auto u=nk::weather_wind(uniform,p,double(i)/west.hz,{},-1,1./240);
        west.command(i,initialHeight);
        west.advance({u[0].v,u[1].v,-u[2].v});
    }
    require(std::abs(west.s.e+655)<1e-7 && west.s.n==520, "uniform sign");
    // Mirror the salient wind parameters of spatial-thermal-soaring-v2.
    nk::SpatialWeather w;
    w.half_extent_north_m=w.half_extent_east_m=10000;
    w.max_height_agl_m=200; w.time_horizon_s=86400; w.ground_extension_m=.25;
    w.wall_height=.3; w.roughness_length=.03; w.reference_speed=1.5;
    w.log_denominator=std::log(10/.03);
    w.wall_scale=std::log(.3/.03)/w.log_denominator.v;
    w.wall_scale_slope=1/(.3*w.log_denominator.v);
    w.surface_top=80; w.free_air_join_height=20;
    w.direction_cosine=0; w.direction_sine=1;
    const double ue=-1.5*std::log(100/.03)/std::log(10/.03);
    w.free_air_ned={0,ue,0};
    w.has_thermal=true;
    w.thermal={10000,10000,200,86400,0,{{15,360,220,-120,0,ue,35,200,1.2}}};
    nk::R core[]{220,-120+180*ue,-100}, lane[]{520,-120+180*ue,-100};
    auto center=nk::spatial_weather_sample(w,core,195);
    auto outside=nk::spatial_weather_sample(w,lane,195);
    require(center.ok && outside.ok && std::abs(center.wind_ned[2].v+1.2)<1e-9 &&
            outside.wind_ned[2].v==0,"thermal position");
    Model lifted, control;
    for (auto* m : {&lifted,&control}) {
        m->s.n=220; m->s.e=-120-15*ue; m->s.ve=ue;
    }
    double peak=0;
    for(int i=0; i<400*lifted.hz; ++i){
        for(auto* m : {&lifted,&control}){
            w.has_thermal=(m==&lifted);
            nk::R p[]{m->s.n,m->s.e,-m->s.h};
            auto q=nk::spatial_weather_sample(w,p,double(i)/m->hz);
            require(q.ok,"refused lab trajectory");
            m->command(i,initialHeight);
            m->advance({q.wind_ned[0].v,q.wind_ned[1].v,-q.wind_ned[2].v});
        }
        peak=std::max(peak,lifted.s.h-control.s.h);
    }
    require(peak>1,"native field did not affect altitude");
    w.has_thermal=true;
    nk::R tooHigh[]{220,0,-201};
    require(!nk::spatial_weather_sample(w,tooHigh,195).ok,"height refusal");
    w.epoch_offset_s=100;
    require(!nk::spatial_weather_sample(w,lane,86301).ok,"epoch refusal");
    std::cout << "PASS OpenRC weather headers. E at 600 s=" << west.s.e
              << ", free-air E m/s=" << ue << ", core/lane up m/s=" << -center.wind_ned[2].v
              << '/' << -outside.wind_ned[2].v << ", max paired height delta m=" << peak
              << ". Rejected out-of-bounds height and epoch.\n";
}
#endif
} // namespace lab

int main(int argc, char** argv) {
    try {
        if (argc == 2 && std::string_view(argv[1]) == "--csv") {
            lab::csvFlight();
            return std::cout ? 0 : 1;
        }
#ifdef WITH_OPENRC
        const std::string_view mode=argc==2 ? argv[1] : "";
        if (mode=="--sweep" || mode=="--slow" || mode=="--fine") {
            std::cout << std::fixed << std::setprecision(5);
            lab::sweep(mode=="--fine" ? 40 : 20,mode=="--slow");
            return std::cout ? 0 : 1;
        }
        if (argc == 2 && std::string_view(argv[1]) == "--box") {
            std::cout << std::fixed << std::setprecision(5);
            lab::box(true);
            return std::cout ? 0 : 1;
        }
#endif
        lab::require(argc == 1, "usage: balloon-lab [--csv] (WITH_OPENRC also accepts --box, --sweep, --slow, --fine)");
        std::cout << std::fixed << std::setprecision(5);
        lab::hold({});
        lab::hold({0.93, 300.0});
        lab::downwind();
        lab::pulse();
        lab::invalid();
        lab::crosscheck();
        lab::auditModel();
        lab::geometry(96,16,14);
        lab::geometry(48,8,7);
        lab::geometry(24,5,5);
        lab::passGeometry();
        lab::handoffClock();
        lab::delayedTransfer();
#ifdef WITH_OPENRC
        lab::openrc();
        lab::windowClock();
        lab::travelingBand();
        lab::practice(20);
        lab::practice(40);
        lab::challengePractice(20261012,false,0.);
        lab::challengePractice(20261076,false,5.);
        lab::challengePractice(20261076,true,5.);
        lab::phaseStress();
        lab::box(false);
#endif
        return 0;
    } catch (const std::exception& ex) {
        std::cerr << "FAIL " << ex.what() << '\n';
        return 1;
    }
}
