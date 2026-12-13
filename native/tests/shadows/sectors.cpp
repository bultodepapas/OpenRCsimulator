#include "sectors.hpp"

#include <cmath>
#include <iostream>
#include <limits>
#include <stdexcept>

using namespace shadows;
using namespace shadows::core;

namespace {
void check(bool ok, const char* reason) {
    if (!ok) throw std::runtime_error(reason);
}

void controls() {
    const Axes axes{{1,0,0},{0,0,1},{0,-1,0}};
    const Crop hard{axes,{{-.01,-.01,0},{.01,.01,0}},{32,0,.5,0},1,.125};
    for (double x : {-.5,.5}) {
        const Bounds strip{{x-.1,2,-.2},{x+.1,2,.2}};
        check(submit(hard,2,strip),"missed outer hard fetch");
        check(!submit(hard,0,strip),"resurrected empty sector");
    }
    const Bounds outside{{.52,2,0},{.9,2,0}};
    check(!submit(hard,2,outside),"missed separation");
    auto pair = hard;
    pair.support.reachTexels = 1;
    check(submit(pair,2,outside),"missed linear neighbour");
    check(!submit(hard,2,Bounds{{0,-2,0},{0,-.126,0}}),"downstream");
    check(submit(hard,2,Bounds{{0,-2,0},{0,-.125,0}}),"lost touching plane");
    pair.depthMargin.reset();
    check(submit(pair,2,Bounds{{0,-2,0},{0,-.126,0}}),"unknown slope");
    check(submit(hard,2,{}) && !submit(hard,0,{}),"unknown bounds");
    check(submit(hard,2,Bounds{outside.high,outside.low}),"inverted bounds");
    auto invalid = hard;
    invalid.axes.u = axes.w;
    check(submit(invalid,2,outside),"invalid basis");
    invalid = hard;
    invalid.axes.w = {5e-7,-std::sqrt(1-25e-14),0};
    const Point distant{-1,2e6,0};
    check(submit(invalid,2,Bounds{distant,distant}),"skew ray");
    invalid.axes.w = {1e-15,-1,0};
    const Point remote{-1,1e15,0};
    check(submit(invalid,2,Bounds{remote,remote}),"unbounded lateral drift");
    invalid = hard;
    invalid.support.extraMetres = std::numeric_limits<double>::quiet_NaN();
    check(submit(invalid,2,outside),"unknown support");
    invalid = hard;
    invalid.support.reachTexels = .49;
    check(submit(invalid,2,outside),"undersized support");
}

// Independently construct upstream world points at the furthest possible
// hard tap from every corner of each overlap-expanded receiver frustum.
void sweep() {
    const Lens lens{-.7,1,-.6,.6,1,120,false};
    const Request request{4,.5,120,120,{1024,.002,.5,.125}};
    const std::array scene{Point{-800,-800,-800},Point{800,800,800}};
    for (unsigned i=0; i<360; ++i) {
        const double a=i*.017453292519943295;
        const Point light{std::cos(a),.087488663525924,std::sin(a)};
        Camera camera{{50,18,-3},{i%2 ? -1. : 1.,0,0},{0,1,0},{0,0,-1}};
        const auto result=fit(lens,camera,light,request,scene);
        for (unsigned j=0; j<result.count; ++j) {
            const auto crop=receiverCrop(result,j,.2);
            auto [u,v,w]=result.light;
            for (Point p : result.slices[j].receivers)
                for (double x : {-.5,.5}) for (double y : {-.5,.5}) {
                    const Point q{p.x+crop.pitch*(x*u.x+y*v.x)-400*w.x,
                                  p.y+crop.pitch*(x*u.y+y*v.y)-400*w.y,
                                  p.z+crop.pitch*(x*u.z+y*v.z)-400*w.z};
                    check(submit(crop,1,Bounds{q,q}),"lost low sun caster");
                }
        }
    }
}
} // namespace

int main() try {
    controls();
    sweep();
    std::cout << "PASS hard and paired support, 46080 swept corner cases\n";
    return 0;
} catch (const std::exception& e) {
    std::cerr << e.what() << '\n';
    return 1;
}
