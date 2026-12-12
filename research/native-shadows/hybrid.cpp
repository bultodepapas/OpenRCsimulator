// VQ-04b-S11 / VQ-RT-F3,F4,S2. Proposed contracts only. No device or engine.
#include <algorithm>
#include <array>
#include <bit>
#include <iomanip>
#include <cmath>
#include <cstdint>
#include <iostream>
#include <numbers>
#include <stdexcept>

namespace {
void require(bool ok, const char* message) {
    if (!ok) throw std::runtime_error(message);
}

using Bytes = std::uint64_t;
constexpr Bytes MiB = 1024 * 1024;
struct Budget {
    Bytes headroom; // incremental, after the current live scene, on one heap
    Bytes reserve, pending, scratch, persistent;
};

bool fits(Budget b) {
    for (auto charge : {b.reserve, b.pending, b.scratch, b.persistent}) {
        if (charge > b.headroom) return false;
        b.headroom -= charge;
    }
    return true;
}

enum class Base { Off, Projected, Geometry };
enum class Request { Off, Aircraft, UnionLab };
enum class Route { KeepBase, HardPair, AircraftDisc, UnionDisc };
struct Gates {
    bool delivered, backend, traversal, correctWorld, activeSource, knownAnswer;
    bool latchSafe, budget, matchingPose, validViews, ready, frameCost;
};
struct Domain {
    bool actorPossible, fieldProvenClear, completeUnion, completeActor, splitWorld;
    // splitWorld certifies a complete current split raster backup for this region.
    // fieldProvenClear also includes a fully faded world. UnionLab requires explicit consent.
};

Route choose(Base base, Request request, const Gates& g, Domain d, bool hard) {
    if (request == Request::Off || base != Base::Geometry) return Route::KeepBase;
    if (!g.delivered || !g.backend || !g.traversal || !g.correctWorld ||
        !g.activeSource || !g.knownAnswer || !g.latchSafe || !g.budget ||
        !g.matchingPose || !g.validViews || !g.ready || !g.frameCost)
        return Route::KeepBase;
    if (!d.actorPossible || !d.completeActor) return Route::KeepBase;
    // HardPair assumes a validated, actor-free world map at the centre direction.
    if (!d.splitWorld) return Route::KeepBase;
    if (hard) return Route::HardPair;
    if (d.fieldProvenClear) return Route::AircraftDisc;
    if (request == Request::UnionLab && d.completeUnion) return Route::UnionDisc;
    return Route::KeepBase;
}

void routes() {
    int cases = 0, selected = 0;
    for (unsigned bits = 0; bits < 4096; ++bits) {
        auto flag = [bits](int i) { return (bits & (1u << i)) != 0; };
        Gates g{flag(0), flag(1), flag(2), flag(3), flag(4), flag(5),
                flag(6), flag(7), flag(8), flag(9), flag(10), flag(11)};
        for (auto base : {Base::Off, Base::Projected, Base::Geometry})
            for (auto request : {Request::Off, Request::Aircraft, Request::UnionLab})
                for (bool hard : {false, true})
                    for (unsigned k = 0; k < 32; ++k) {
                        Domain d{bool(k & 1), bool(k & 2), bool(k & 4), bool(k & 8), bool(k & 16)};
                        // Enumerate allowed patterns independently of the resolver.
                        // Bits: actor possible, field clear, union ready, actor ready, world split.
                        Route expected = Route::KeepBase;
                        if (bits == 4095 && request != Request::Off && base == Base::Geometry) {
                            switch (k) {
                            case 25: case 27: case 29: case 31:
                                if (hard) expected = Route::HardPair;
                                break;
                            }
                            if (!hard) {
                                switch (k) {
                                case 27: case 31:
                                    expected = Route::AircraftDisc;
                                    break;
                                case 29:
                                    if (request == Request::UnionLab) expected = Route::UnionDisc;
                                    break;
                                }
                            }
                        }
                        const Route actual = choose(base, request, g, d, hard);
                        require(actual == expected, "wrong shadow route");
                        ++cases;
                        selected += actual != Route::KeepBase;
                    }
    }
    require(selected == 13 && cases == 2359296, "route census");
    const Budget equal{1056*MiB, 1024*MiB, 2*MiB, 5*MiB, 25*MiB};
    require(fits(equal), "equal budget");
    Budget shortByOne = equal;
    --shortByOne.headroom;
    require(!fits(shortByOne), "one byte over");
    require(!fits({64*MiB, 0, UINT64_MAX, 1, 1}), "wrapped charges");
    std::cout << cases << " routing tuples, " << selected << " selected, budget boundaries OK\n";
}

// P at zero, light along +Z. Thin strips extend in Y. The central orthographic
// map stores the largest Z at each X. A is a half-plane at Z=3, x<0.
double central_depth(double x, bool second) {
    if (std::abs(x) <= 0.010) return std::max(10., second ? 2. : 0.);
    return 0;
}
double disc_visibility(bool second) {
    int lit = 0;
    for (double sx : {-0.002, 0.002})
        for (double sy : {-0.002, 0.002}) {
            require(std::hypot(sx, sy) < std::tan(0.265*std::numbers::pi/180), "disc direction");
            const bool actor = sx*3 < 0;
            const bool farStrip = std::abs(sx*10) <= 0.010;
            const bool nearStrip = second && std::abs(sx*2) <= 0.010;
            lit += !(actor || farStrip || nearStrip);
        }
    return lit / 4.;
}
void hidden_strip() {
    for (int i = -200; i <= 200; ++i) {
        const double x = i*0.0001;
        require(central_depth(x, true) == central_depth(x, false), "central maps differ");
    }
    for (bool second : {false,true}) {
        for (double x : {-.010,0.,.010})
            require(central_depth(x,second)==10., "central depth value");
        for (double x : {-.011,.011})
            require(central_depth(x,second)==0., "central depth exterior");
    }
    const double exposed = disc_visibility(false), occluded = disc_visibility(true);
    require(exposed == 0.5 && occluded == 0, "hidden angular blocker");
    std::cout << "same central world depth, same actor, joint visibility "
              << exposed << " vs " << occluded << '\n';
}

// Bit set = a visible sample. Distance fade f applies to the field only.
double visibility(unsigned actor, unsigned world, double f) {
    double sum = 0;
    for (unsigned bit = 1; bit < 256; bit <<= 1) {
        if (!(actor & bit)) continue;
        sum += (world & bit) ? 1.0 : f;
    }
    return sum / 8.;
}
// Model a split standby when fit fails or RT is cancelled. Smaller depth is closer to light.
void fade_fallback() {
    constexpr double clear=10.;
    for (double fade : {0.,.5,1.}) for (double field : {1.,clear})
        for (double actor : {.5,2.,clear}) {
            const double inclusive=std::min(field,actor);
            const double expected=actor<clear ? 0. : (field<clear ? fade : 1.);
            const double standby=visibility(actor==clear ? 255u : 0u,field==clear ? 255u : 0u,fade);
            const double reduced=inclusive<clear ? fade : 1.;
            require(standby==expected,"standby lost actor");
            require((reduced!=expected)==(actor<clear && fade>0.),"inclusive fade ambiguity");
        }
    // Even the nearest owner is identical when the field hides a second blocker.
    require(std::min(1.,clear)==std::min(1.,2.) &&
            visibility(255,0,.5)==.5 && visibility(0,0,.5)==0.,"hidden actor");
}

void masks() {
    int cases = 0;
    for (unsigned a = 0; a < 256; ++a)
        for (unsigned w = 0; w < 256; ++w)
            for (double f : {0., 0.25, 0.5, 0.75, 1.}) {
                const double expected = ((1-f)*std::popcount(a & w) + f*std::popcount(a))/8.;
                require(visibility(a, w, f) == expected, "incorrect owner fade");
                ++cases;
            }
    require(visibility(15, 240, 0.5) == 0.25 && visibility(15, 15, 0.5) == 0.5,
            "matched means with unequal intersections");
    std::cout << cases << " joint mask and distance fade cases\n";
}

// Uniform slope disc. A 20 mm wide strip spans the vertical diameter.
double cdf(double t) {
    t = std::clamp(t, -1., 1.);
    return 0.5 + (std::asin(t) + t*std::sqrt(1-t*t))/std::numbers::pi;
}
void thin_strip() {
    const double alpha = 0.265*std::numbers::pi/180;
    const double radius = 100*std::tan(alpha);
    const auto blocked = [radius](double x) {
        return cdf((x+0.010)/radius) - cdf((x-0.010)/radius);
    };
    // The symmetric chord length decreases with |x|. Endpoints bound the crop.
    const double jacobianMin = std::pow(std::cos(alpha), 3);
    const double lower = jacobianMin*blocked(0.1);
    const double upper = blocked(0)/jacobianMin;
    require(lower > 0.0268 && upper < 0.0276, "thin strip probability");
    double best = 1.;
    for (int hits = 0; hits <= 16; ++hits) {
        const double q = hits/16.;
        best = std::min(best, std::max({0., lower-q, q-upper}));
    }
    require(best > 0.02, "expected 16-ray quantization limit");
    std::cout << "solid-angle strip fraction in [" << lower << ", " << upper
              << "], raw 16-ray error at least " << best << '\n';
}
// M17. Invert only the positive half. The odd central quantile is exactly zero.
// One offset unit is 0.1 mm. Compare ties in these units without accumulating steps.
void strip_oracle() {
    constexpr double pi=std::numbers::pi;
    const double alpha=.265*pi/180., k=std::tan(alpha);
    const double delta=2*std::pow(std::sin(alpha/2),2), e=delta/std::cos(alpha);
    const auto H=[&](double x) {
        const double s=std::clamp(x/k,-1.,1.);
        const double v=std::sqrt(std::max(0.,1.-s*s));
        return .5+(std::atan2(e*s*v,1+e*s*s)+delta*std::asin(s))/(pi*delta);
    };
    const auto exact=[&](int i) { return H((i+100)/1e6)-H((i-100)/1e6); };
    require(std::abs(exact(0)-.027526580330163)<1e-12 &&
            std::abs(exact(1000)-.026875259977916)<1e-12,"solid angle reference");
    for (int n : {16,32,36,37,64}) {
        std::array<double,64> x{};
        for (int j=0;j<n/2;++j) {
            double lo=0, hi=k;
            for (int step=0;step<64;++step) {
                const double mid=(lo+hi)/2;
                if (H(mid)<1-(j+.5)/n) lo=mid;
                else hi=mid;
            }
            x[n-1-j]=(lo+hi)*.5*1e6;
            x[j]=-x[n-1-j];
        }
        if (n%2) x[n/2]=0.;
        auto hits=[&](int u) {
            return std::count_if(x.begin(),x.begin()+n,[&](double a){return std::abs(a-u)<=100.;});
        };
        if (n==37) require(hits(-100)==2 && hits(100)==2,"closed strip ties");
        int missed=0;
        double sum=0, maximum=0;
        for(int i=-1000;i<=1000;++i) {
            const auto count=hits(i);
            require(count==hits(-i),"asymmetric strip");
            missed+=count==0;
            const double error=std::abs(double(count)/n-exact(i));
            sum+=error;
            maximum=std::max(maximum,error);
        }
        if(n==37) require(std::abs(sum/2001-.000589755422969001)<1e-12,"37 ray error");
        std::cout << std::setprecision(17) << "M17 " << n << ' ' << sum/2001 << ' '
                  << maximum << ' ' << missed << '\n';
    }
}
} // namespace

int main() {
    try {
        routes();
        hidden_strip();
        masks();
        thin_strip();
        fade_fallback();
        strip_oracle();
        std::cout << "PASS hybrid contracts\n";
    } catch (const std::exception& e) {
        std::cerr << "FAIL " << e.what() << '\n';
        return 1;
    }
}
