#include "gear.hpp"
#include <iostream>
#include <limits>
#include <stdexcept>
using namespace shadows::core;

int main() try {
    auto check=[](bool value,const char* reason){ if (!value) throw std::runtime_error(reason); };
    // Cross four tiles and the image edge. Two owners overlap on the right.
    // A reversed triangle only participates after enabling its second face.
    constexpr int w=47,h=41;
    std::array<GearTriangle,4> triangles{{
        {{30,29,1},{48,29,1},{48,34,1},1,false},
        {{30,29,1},{48,34,1},{30,34,1},1,false},
        {{32,30,2},{32,37,2},{39,30,2},2,false},
        {{0,0,0},{48,0,0},{0,42,0},4,true}
    }};
    std::vector<std::uint8_t> out(w*h,255);
    auto work=refineGear(triangles,w,h,out);
    check(work.complete && work.tiles==4 && work.links>4,"missing tile");
    for (int y=0;y<h;++y) for (int x=0;x<w;++x)
        check(out[w*y+x]==(y>=29 && y<34 && x>=30),"clipped rectangle");
    triangles[2].twoSided=true;
    work=refineGear(triangles,w,h,out);
    check(work.complete && out[w*31+33]==3 && out[w*35+32]==2,"lost owner behind another part");
    std::reverse(triangles.begin(),triangles.end());
    auto forward=out;
    check(refineGear(triangles,w,h,out).complete && out==forward,"draw order changed coverage");

    GearLimit exact{triangles.size(),4,work.links,work.tests,work.bytes};
    check(refineGear(triangles,w,h,out,exact).complete,"rejected exact capacity");
    auto refuse=[&](GearLimit limits) {
        std::fill(out.begin(),out.end(),173);
        check(!refineGear(triangles,w,h,out,limits).complete &&
              std::ranges::all_of(out,[](auto x){return x==173;}),"partial fallback");
    };
    for (auto field:{&GearLimit::triangles,&GearLimit::tiles,&GearLimit::links,&GearLimit::tests,&GearLimit::bytes}) {
        auto smaller=exact;
        --(smaller.*field);
        refuse(smaller);
    }
    triangles.back().a.x=std::numeric_limits<double>::quiet_NaN();
    refuse({});
    std::cout<<"PASS bounded gear coverage\n";
} catch (const std::exception& e) {
    std::cerr<<"FAIL "<<e.what()<<'\n';
    return 1;
}
