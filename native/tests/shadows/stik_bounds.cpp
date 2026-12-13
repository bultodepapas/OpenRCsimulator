#include "stik_asset.hpp"
#include <iostream>
#include <stdexcept>

using namespace shadows::stik;
namespace {
void require(bool ok, const char* message) {
    if (!ok) throw std::runtime_error(message);
}

bool encloses(const PoseBounds& boxes, const std::vector<Vertex>& vertices) {
    size_t base = 0;
    for (const auto& s : boxes) {
        if (!s.count) {
            if (!s.box.empty()) return false;
            continue;
        }
        if (s.first!=base || s.count>vertices.size()-base) return false;
        for (size_t i=0; i<s.count; ++i) {
            auto p = vertices[base+i];
            if (!s.box.contains({p.x,p.y,p.z})) return false;
        }
        base += s.count;
    }
    return base==vertices.size();
}

void signedWeights() {
    Box initial{{1,-2,3},{2,0,4}};
    const Box channel{{-1,3,-4},{2,5,-2}};
    auto changed = initial;
    changed.add(channel,-1.25f);
    require(changed.contains({-1.5f,-8.25f,5.5f}) && changed.contains({3.25f,-3.75f,9}),
            "negative channel lost an extremum");
    auto mirror = changed.transformed([](Coord p) { return Coord{-p[1],p[0]-2*p[2],p[2]}; });
    require(mirror.contains({8.25f,-19.5f,9}) && mirror.contains({3.75f,-7.75f,5.5f}),
            "mirrored basis lost an extremum");
    auto dirty = endpoints({initial,0,1},{changed,0,1});
    require(dirty.contains(initial.low) && dirty.contains(initial.high) &&
            dirty.contains(changed.low) && dirty.contains(changed.high) &&
            !changed.contains(initial.high), "old-only coverage lost");
}

void tile() {
    PoseBounds bounds{};
    bounds[2]={{{-1,-1,-.9f},{1,1,.9f}},0,2};
    Vertex vertices[]{{-.5f,-.5f,-.9f,0},{.5f,.5f,.9f,0}};
    require(fitsFlightMap(bounds,vertices,.707,.707),"coarse box vetoed valid geometry");
    vertices[0]={-1,1,0,0};
    require(!fitsFlightMap(bounds,vertices,.707,.707),"missed out-of-map point");
    vertices[0]={0,0,0,0};
    bounds[2].count=1;
    require(!fitsFlightMap(bounds,vertices,.707,.707),"incomplete roster");
}
} // namespace

int main(int argc, char** argv) try {
    require(argc==2,"expected installed Stik");
    signedWeights();
    tile();
    Asset asset(argv[1]);
    std::vector<Vertex> vertices;
    const auto rest = asset.positions({},vertices);
    require(encloses(rest,vertices),"rest bounds");
    size_t samples=0, checked=0;
    // Both signs on every translation channel, inside and past the bow cap.
    for (float x : {-.6f,0.f,.6f}) for (float z : {-.4f,0.f,.4f})
        for (float mm : {0.f,20.f,42.f,43.f,44.f,60.f,119.f}) {
            Pose p;
            p.steering = x*.5f;
            p.up = {x,std::sqrt(1-x*x-z*z),z};
            p.propeller = mm*.13f;
            p.degrees = {20*x,-20*x,-12*z,22*z};
            p.compression = {mm*.001f,mm*.0002f,mm*.001f};
            p.wheelAngle = {x*4,z*3,-mm*.1f};
            p.broken = samples%2;
            const auto now = asset.positions(p,vertices);
            require(encloses(now,vertices),"deformed vertex escaped");
            if (mm==60 && !p.broken) require(!encloses(rest,vertices),"stale bounds accepted");
            ++samples;
            checked += vertices.size();
        }
    require(asset.positions({},vertices)==rest,"reset bounds differ");
    std::cout << "PASS " << samples << " signed poses, " << checked << " vertices\n";
    return 0;
} catch (const std::exception& e) {
    std::cerr << e.what() << '\n';
    return 1;
}
