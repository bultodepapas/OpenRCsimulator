#include "cascades.hpp"

#include <cmath>
#include <iostream>
#include <limits>
#include <stdexcept>

using namespace shadows;
using namespace shadows::core;

namespace {
void check(bool ok, const char* error) {
    if (!ok) throw std::runtime_error(error);
}
template<class F> void reject(F f) {
    try { f(); } catch (const std::invalid_argument&) { return; }
    throw std::runtime_error("unsafe fit accepted");
}
constexpr Lens perspective{-1,1,-.5625,.5625,1,200,false};
constexpr Camera camera{{0,0,0},{1,0,0},{0,1,0},{0,0,-1}};
constexpr Point overhead{0,1,0};
constexpr Request request{4,.5,150,81,{1024,.2,3,.125}};
constexpr std::array bounds{Point{-2,500,6},Point{2,-8,10}};

void splits() {
    for (double lambda : {0.,.5,.75,1.}) {
        auto params=request;
        params.lambda=lambda;
        const auto result=fit(perspective,camera,overhead,params,bounds);
        check(result.count==4 && result.slices[0].begin==1 && result.slices[3].end==81,"range caps");
        const double expected[]{3,9,27,81};
        for (unsigned i=0; i<4; ++i) {
            const auto& s=result.slices[i];
            const double end=(1-lambda)*(1+20*(i+1))+lambda*expected[i];
            check(std::abs(end-s.end)<1e-12 && s.z0 < -500 && s.z1 > 8,"split or offscreen caster");
            pack(result,i,camera.position,bounds);
            if (!i) continue;
            const auto& left=result.slices[i-1];
            const double start=s.expandedBegin, stop=left.expandedEnd;
            auto middle=select(result,s.begin);
            check(select(result,start).weight==0 && select(result,stop).weight==1 &&
                  middle.first==i-1 && middle.second==i && std::abs(middle.weight-.5)<1e-12,
                  "overlap selection");
            check(left.expandedEnd>s.begin && s.expandedBegin<left.end,
                  "unexpanded overlap");
        }
        reject([&]{ select(result,.9); });
        reject([&]{ select(result,82); });
    }
    auto orthographic=perspective;
    orthographic.orthographic=true;
    const auto linear=fit(orthographic,camera,overhead,request,{});
    check(linear.slices[0].end==21 && linear.slices[2].end==61,"orthographic partition");
    auto tiny=perspective;
    tiny.farPlane=std::nextafter(1.f,2.f);
    check(fit(tiny,camera,overhead,request,{}).count==1,"float overlap collapse");
    tiny.farPlane=std::nextafter(1.,2.);
    reject([&]{ fit(tiny,camera,overhead,request,{}); });
}

void motion() {
    const auto baseline=fit(perspective,camera,overhead,request,bounds);
    check(baseline.light.u.x==1 && baseline.light.v.z==1 && baseline.light.w.y==-1,"zenith");
    const double pitch=baseline.slices[0].pitch;
    for (int i=-128; i<=128; ++i) {
        auto moving=camera;
        const double angle=i*.025;
        moving.position.x=i*pitch/32;
        moving.right={std::cos(angle),std::sin(angle),0};
        moving.up={-moving.right.y,moving.right.x,0};
        const auto result=fit(perspective,moving,overhead,request,bounds);
        for (unsigned j=0; j<4; ++j) {
            const auto& s=result.slices[j];
            check(s.pitch==baseline.slices[j].pitch && s.centreV==baseline.slices[j].centreV,
                  "roll changed size or orthogonal centre");
            check(s.centreU==std::round(moving.position.x/s.pitch)*s.pitch,"subtexel drift");
            pack(result,j,moving.position,bounds);
        }
    }
    auto asymmetric=perspective;
    asymmetric.left=-.45;
    auto reflected=camera;
    reflected.right.x=-1;
    for (int angle=0; angle<360; ++angle) {
        const auto result=fit(asymmetric,reflected,{std::sin(angle*.01745),.08,std::cos(angle*.01745)},
                              request,bounds);
        for (unsigned i=0; i<4; ++i) pack(result,i,reflected.position,bounds);
    }
    auto shifted=camera;
    shifted.position={1e10,1e10,-1e10};
    const auto large=fit(perspective,shifted,overhead,request,{});
    pack(large,0,shifted.position,{});
    reject([&]{ pack(large,0,{},{}); });
    // Keeping only X far away can lose texel precision without overflowing depth.
    shifted.position={1e7,0,0};
    const auto drift=fit(perspective,shifted,overhead,request,{});
    pack(drift,0,shifted.position,{});
    reject([&]{ pack(drift,0,{},{}); });
    auto zoom=perspective;
    zoom.left=-.25;
    zoom.right=.25;
    zoom.top=.125;
    zoom.bottom=-.125;
    const auto narrow=fit(zoom,camera,overhead,request,{});
    const auto& s=narrow.slices[0];
    const double z=.5*(s.begin+s.expandedEnd)*(1+.25*.25+.125*.125);
    const double radius=std::hypot(.25,.125,z-1);
    check(std::abs(s.radius-radius)<1e-12 && s.pitch<pitch,"symmetric minimum sphere");
}

void failures() {
    reject([]{ celestial({}); });
    reject([]{ celestial({0,-1,0}); });
    reject([]{ celestial({0,std::numeric_limits<double>::quiet_NaN(),0}); });
    auto bad=request;
    bad.support.pixels=7;
    reject([&]{ fit(perspective,camera,overhead,bad,{}); });
    auto skew=camera;
    skew.right=skew.up;
    reject([&]{ fit(perspective,skew,overhead,request,{}); });
    auto damaged=fit(perspective,camera,overhead,request,bounds);
    damaged.slices[0].centreU+=100;
    reject([&]{ pack(damaged,0,camera.position,bounds); });
    auto missing=fit(perspective,camera,overhead,request,{});
    reject([&]{ pack(missing,0,camera.position,bounds); });
}
} // namespace

int main() {
    try {
        splits();
        motion();
        failures();
        std::cout << "PASS cascade fit, overlap, packed borders and depth\n";
    } catch (const std::exception& e) {
        std::cerr << e.what() << '\n';
        return 1;
    }
}
