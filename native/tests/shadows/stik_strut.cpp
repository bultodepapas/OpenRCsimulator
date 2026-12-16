// VQ-04b-S05 / 3.2a. Distinguish a hidden nose strut from a missed light tap.
#include "oracle.hpp"
#include "stik_stream.hpp"
#include "../../render/device/phase_grid.hpp"
#include <iostream>
#include <iterator>
#include <map>
#include <sstream>

namespace {
using namespace shadows;
using namespace shadows::stik;
using phases::require;

// Reproduce the original 2 m / 1024 flight tile. FlightInput rotates the
// geometry into the selected horizontal basis before either query.
constexpr double diagonal=.70710678f, pitch=2./1024;
constexpr int tile=4;
double u(Point p) { return 512+(p.x-p.y)*diagonal/pitch; }
double v(Point p) { return 512+p.z/pitch; }

struct Witnesses {
    unsigned isolated{}, first{}, wire{}, lostDepth{};
    std::map<unsigned,unsigned> blockers;
};

struct Strut {
    const Fixture& model;
    unsigned begin, end, wireBegin, wireEnd;
    int x0=1024, x1=0, y0=1024, y1=0;
    std::vector<Frame> bins;
    std::vector<Point> centers;

    Point point(unsigned index) const {
        const auto p=model.frames.front()[model.indices[index]];
        return {p.x,p.y,p.z};
    }
    bool strut(unsigned i) const { return i>=begin && i<end; }
    bool wire(unsigned i) const { return i>=wireBegin && i<wireEnd; }
    size_t bin(int x,int y) const {
        return size_t(y/tile-y0/tile)*(x1/tile-x0/tile+1)+(x/tile-x0/tile);
    }

    explicit Strut(const Fixture& f) : model(f) {
        using namespace shadows::oracle;
        constexpr auto feature=phases::features[0];
        const auto stem=f.surfaces.at(feature.surface);
        const auto sleeve=f.surfaces.at(feature.surface+1);
        require(stem.count==feature.size && sleeve.count==360 &&
                stem.first+stem.count==sleeve.first,"unexpected nose strut binding");
        begin=stem.first;
        end=sleeve.first+sleeve.count;
        wireBegin=begin+feature.offset;
        wireEnd=wireBegin+feature.count;
        for (unsigned k=begin;k<end;++k) {
            auto p=point(k);
            require(model.frames.front()[model.indices[k]].role==5,"strut role changed");
            require(u(p)>0 && u(p)<1024 && v(p)>0 && v(p)<1024,"strut outside flight tile");
            x0=std::min(x0,int(u(p))); x1=std::max(x1,int(u(p)));
            y0=std::min(y0,int(v(p))); y1=std::max(y1,int(v(p)));
        }
        bins.resize(bin(x1,y1)+1);
        // Projected bounds only select candidates. Intersect their actual
        // posed triangles in 3D, retaining all hits behind the first one.
        for (auto s:f.surfaces) for (unsigned k=s.first;k<s.first+s.count;k+=3) {
            const auto a=point(k),b=point(k+1),c=point(k+2);
            const int left=std::max(x0,int(std::min({u(a),u(b),u(c)})));
            const int right=std::min(x1,int(std::max({u(a),u(b),u(c)})));
            const int top=std::max(y0,int(std::min({v(a),v(b),v(c)})));
            const int bottom=std::min(y1,int(std::max({v(a),v(b),v(c)})));
            if (left>right || top>bottom) continue;
            // Clockwise front faces project to positive area in (u,v).
            const auto normal=cross(b-a,c-a);
            if ((!s.twoSided && normal.x+normal.y>=0) || std::abs(normal.x+normal.y)<1e-14) continue;
            if (strut(k)) centers.push_back({(a.x+b.x+c.x)/3,(a.y+b.y+c.y)/3,(a.z+b.z+c.z)/3});
            for (int y=top/tile;y<=bottom/tile;++y) for (int x=left/tile;x<=right/tile;++x)
                bins[bin(x*tile,y*tile)].triangles.push_back({k,!wire(k),a,b,c});
        }
        require(!centers.empty(),"no strut faces");
    }

    void trace(Point target,int x,int y,Witnesses& out) const {
        const auto& frame=bins.at(bin(x,y));
        const Point from{target.x+2,target.y+2,target.z};
        constexpr Point direction{-1,-1,0};
        const auto hits=oracle::intersections(frame,from,direction,false);
        if (std::none_of(hits.begin(),hits.end(),[&](auto h){return strut(h.second);})) return;
        ++out.isolated;
        const auto [distance,k]=hits.front();
        if (!strut(k)) {
            for (auto s:model.surfaces) if (k>=s.first && k<s.first+s.count) {
                ++out.blockers[s.slot];
                return;
            }
            throw std::runtime_error("missing blocker surface");
        }
        ++out.first;
        if (wire(k)) {
            ++out.wire;
            // Only the straight wire loses casting. Preserve all concurrent
            // blockers, including the rest of the strut and the sleeve.
            const auto omitted=oracle::intersections(frame,from,direction,true);
            if (omitted.empty() || (omitted.front().first-distance)*std::numbers::sqrt2>.001)
                ++out.lostDepth;
        }
    }

    Witnesses grid(double dx,double dy) const {
        Witnesses result;
        for (int y=y0;y<=y1;++y) for (int x=x0;x<=x1;++x) {
            const double a=(x+dx-512)*pitch/(2*diagonal);
            trace({a,-a,(y+dy-512)*pitch},x,y,result);
        }
        return result;
    }

    void inspect() const {
        const auto taps=grid(.5,.5);
        require(taps.isolated>0,"no isolated strut at map centers");
        Witnesses rays;
        for (auto p:centers) trace(p,int(u(p)),int(v(p)),rays);
        require(rays.isolated==centers.size(),"ray missed its own strut face");
        // The 8x8 phases include the original centres. Keep their results
        // separate from the off-grid triangle interior probes.
        unsigned phasesHit=0;
        for (int x=0;x<8;++x) for (int y=0;y<8;++y)
            phasesHit+=grid(x/8.,y/8.).first>0;
        std::cout<<" isolated="<<taps.isolated<<" first="<<taps.first
                 <<" wire="<<taps.wire<<" lost_over_1mm="<<taps.lostDepth
                 <<" face_hits="<<rays.first<<"/"<<rays.isolated
                 <<" phases="<<phasesHit;
        for (auto [slot,n]:taps.blockers) std::cout<<" slot_"<<slot<<"="<<n;
        std::cout<<'\n';
    }
};
} // namespace

int main(int argc,char** argv) try {
    require(argc==2,"expected Stik asset");
    const std::string wire{std::istreambuf_iterator<char>(std::cin),{}};
    for (bool north:{false,true}) {
        FlightInput input(argv[1],north);
        Fixture model;
        std::istringstream rows(wire);
        unsigned count=0;
        while (input.next(rows,model,std::cerr)) {
            std::cout<<"beam="<<(north?"north":"east")<<" pose="<<count++;
            Strut(model).inspect();
        }
        require(count==7,"incomplete strut inputs");
    }
} catch (const std::exception& e) {
    std::cerr<<"FAIL "<<e.what()<<'\n';
    return 1;
}
