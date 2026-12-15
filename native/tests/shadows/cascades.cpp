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

void zoomHistory() {
    constexpr FitEpoch initial{1,1,1};
    constexpr Lens narrow{-.26,.27,-.15,.15,1,200,false};
    const auto wide=fit(perspective,camera,overhead,request,bounds);
    const auto tight=fit(narrow,camera,overhead,request,bounds);
    CascadeTracker tracker;
    std::uint64_t sequence=0;
    auto frame=[&](Lens lens, double time, FitEpoch key=FitEpoch{1,1,1}, Point origin=Point{}) {
        const FitFrame stamp{key,++sequence,time};
        auto result=tracker.prepare(lens,camera,overhead,request,bounds,origin,stamp,.25);
        check(result.frame==stamp,"wrong fit identity");
        return result;
    };
    auto sameSize=[](const PreparedCascades& frame, const Cascades& reference) {
        check(frame.layers.count==reference.count,"changed count");
        for (unsigned j=0; j<reference.count; ++j)
            check(frame.layers.slices[j].pitch==reference.slices[j].pitch,"wrong zoom scale");
    };
    sameSize(frame(perspective,0),wide);
    sameSize(frame(narrow,.125),wide);
    // The held frame cannot accumulate a frame-count-based delay.
    for (int i=0; i<20; ++i) sameSize(frame(narrow,.125),wide);
    reject([&]{ frame(narrow,.0625); });
    reject([&]{ frame(narrow,.25,{2,1,1},{1e20,0,0}); });
    sameSize(frame(narrow,.25),wide);
    sameSize(frame(narrow,.375),tight);
    sameSize(frame(perspective,.375),wide);
    // Returning to the enclosing size cancels an earlier shrink request.
    sameSize(frame(narrow,.5),wide);
    sameSize(frame(perspective,.625),wide);
    sameSize(frame(narrow,.75),wide);
    for (FitEpoch key : {FitEpoch{2,1,1},FitEpoch{1,2,1},FitEpoch{1,1,2}}) {
        sameSize(frame(narrow,0,key),tight);
        sameSize(frame(perspective,1),wide);
    }
    sameSize(frame(narrow,1,initial,{1,0,0}),tight);
    sameSize(frame(perspective,1),wide);
    auto ortho=narrow;
    ortho.orthographic=true;
    sameSize(frame(ortho,1),fit(ortho,camera,overhead,request,bounds));
    reject([&]{ frame(narrow,1,{1,1,0}); });
    reject([&]{ frame(narrow,std::numeric_limits<double>::infinity()); });
    reject([&]{ tracker.prepare(narrow,camera,overhead,request,bounds,{},{initial,++sequence,1},-1); });

    // Same time, different camera edits. Late work cannot undo the current fit
    // or restart the shrink delay, even when it carries an older cut.
    const auto before=frame(perspective,2);
    const auto after=frame(narrow,2);
    for (auto stale : {before.frame,after.frame,FitFrame{{9,9,9},before.frame.sequence,3}})
        reject([&]{ tracker.prepare(perspective,camera,overhead,request,bounds,{},stale,.25); });
    sameSize(frame(narrow,2.25),tight);

    // Vary camera pitch, position and source continuously while zoomed in.
    // Both slices must cover all overlap corners with the current addresses.
    for (unsigned hz : {30u,60u,120u,144u}) {
        CascadeTracker moving;
        moving.prepare(perspective,camera,overhead,request,bounds,{},{initial,1,0},.25);
        for (unsigned i=0; i<=hz; ++i) {
            const double t=double(i)/hz;
            const double s=std::sin(t), c=std::cos(t);
            const Camera eye{{t*8,t*3,-t},{1,0,0},{0,c,s},{0,s,-c}};
            const Point source{s,1,c};
            const auto current=moving.prepare(narrow,eye,source,request,bounds,{},{initial,i+2,t},.25);
            sameSize(current,t<.25 ? wide : tight);
            const auto fresh=fit(narrow,eye,source,request,bounds);
            for (unsigned k=0; k<fresh.count; ++k) {
                const auto& slice=current.layers.slices[k];
                const auto& exact=fresh.slices[k];
                const auto& rows=current.upload[k];
                check(slice.z0==exact.z0 && slice.z1==exact.z1 && rows.z==pack(fresh,k,{},bounds).z,
                      "stale depth after source or eye motion");
                for (const auto p : exact.receivers) {
                    for (const auto& axis : {rows.u,rows.v}) {
                        const auto address=(float(p.x)*axis[0]+float(p.y)*axis[1]+float(p.z)*axis[2]+axis[3])*1024;
                        const double reach=3+.2/slice.pitch;
                        check(std::floor(address-reach)>=0 && std::floor(address+reach)<1024,
                              "moving filter outside layer");
                    }
                }
            }
        }
    }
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
        zoomHistory();
        failures();
        std::cout << "PASS cascade fit, overlap, packed borders and depth\n";
    } catch (const std::exception& e) {
        std::cerr << e.what() << '\n';
        return 1;
    }
}
