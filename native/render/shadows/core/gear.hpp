#pragma once
// VQ-04b-S05 B3a. Bounded opaque, hard-light experiment on a flat receiver.
// Coordinates are in the receiver sample grid. Height increases toward light.
// A caller publishes this term only if the entire view fits the limits.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <span>
#include <vector>

namespace shadows::core {
struct GearPoint { double x,y,height; };
struct GearTriangle { GearPoint a,b,c; std::uint8_t tag; bool twoSided; };
struct GearLimit {
    std::size_t triangles=9000, tiles=32768, links=524288, tests=250000000, bytes=24*1024*1024;
};
struct GearWork {
    std::size_t tiles=0, links=0, tests=0, bytes=0;
    bool complete=false;
};

// Ground footprint is the inverse light projection at the receiver height.
// Bin triangle bounds, never the sparse set of depth taps. Each linked
// triangle is tested on its clipped sample rectangle in every touched tile.
inline GearWork refineGear(std::span<const GearTriangle> triangles, int w, int h,
                           std::span<std::uint8_t> output, GearLimit cap={}) {
    constexpr int step=32;
    struct Rect { int left,top,right,bottom; };
    struct Link { unsigned triangle,next; };
    struct Hit { double height=0; std::uint8_t blockers=0; };
    GearWork work;
    if (w<=0 || h<=0 || w>32768 || h>32768 || std::size_t(w)*h!=output.size() ||
        triangles.empty() || triangles.size()>cap.triangles || triangles.size()>9000)
        return work;
    const int nx=(w+step-1)/step,ny=(h+step-1)/step;
    if (std::size_t(nx*ny)>cap.tiles) return work;
    work.bytes=output.size()+triangles.size_bytes()+sizeof(Hit)*step*step+
        sizeof(Rect)*triangles.size()+sizeof(unsigned)*nx*ny;
    if (work.bytes>cap.bytes) return work;
    const auto valid=[](GearPoint p) {
        return std::abs(p.x)<1e7 && std::abs(p.y)<1e7 && p.height>=0 && p.height<=1000;
    };
    auto area=[](GearPoint a,GearPoint b,GearPoint c) {
        return (b.x-a.x)*(c.y-a.y)-(b.y-a.y)*(c.x-a.x);
    };
    std::vector<Rect> bounds(triangles.size());
    for (std::size_t i=0;i<triangles.size();++i) {
        const auto [a,b,c,tag,twoSided]=triangles[i];
        if (!valid(a) || !valid(b) || !valid(c) || !tag) return work;
        const auto det=area(a,b,c);
        if (det==0 || (det<0 && !twoSided)) continue;
        // One sample of outward guard on every edge, including bin crossings.
        Rect r{std::max(0,int(std::floor(std::min({a.x,b.x,c.x})))-1),
               std::max(0,int(std::floor(std::min({a.y,b.y,c.y})))-1),
               std::min(w,int(std::ceil(std::max({a.x,b.x,c.x})))+1),
               std::min(h,int(std::ceil(std::max({a.y,b.y,c.y})))+1)};
        if (r.left>=r.right || r.top>=r.bottom) continue;
        bounds[i]=r;
        work.tests+=std::size_t(r.right-r.left)*(r.bottom-r.top);
        work.links+=std::size_t((r.right-1)/step-r.left/step+1)*((r.bottom-1)/step-r.top/step+1);
        if (work.tests>cap.tests || work.links>cap.links || work.links>524288) return work;
    }
    work.bytes+=sizeof(Link)*work.links;
    if (work.bytes>cap.bytes) return work;
    std::vector<unsigned> heads(nx*ny);
    std::vector<Link> links(work.links);
    unsigned count=0;
    for (unsigned i=0;i<bounds.size();++i) {
        const auto r=bounds[i];
        if (!r.right) continue;
        for (int y=r.top/step;y<=(r.bottom-1)/step;++y)
            for (int x=r.left/step;x<=(r.right-1)/step;++x) {
                auto& head=heads[y*nx+x];
                work.tiles+=head==0;
                links[count]={i,head};
                head=++count;
            }
    }
    if (count!=work.links) return work;
    // All refusals precede the first output write. The caller retains
    // complete, unmodified raster coverage for that view on refusal.
    std::fill(output.begin(),output.end(),0);
    for (int tile=0;tile<nx*ny;++tile) {
        if (!heads[tile]) continue;
        const int x0=tile%nx*step,y0=tile/nx*step;
        std::array<Hit,step*step> hits{};
        for (auto k=heads[tile];k;k=links[k-1].next) {
            const auto i=links[k-1].triangle;
            auto [a,b,c,tag,twoSided]=triangles[i];
            if (area(a,b,c)<0) std::swap(b,c);
            const auto det=area(a,b,c);
            const auto r=bounds[i];
            auto accept=[](GearPoint u,GearPoint v,double e) {
                return e>0 || (e==0 && (u.y>v.y || (u.y==v.y && u.x<v.x)));
            };
            for (int y=std::max(y0,r.top);y<std::min(y0+step,r.bottom);++y)
                for (int x=std::max(x0,r.left);x<std::min(x0+step,r.right);++x) {
                    const GearPoint p{x+.5,y+.5,0};
                    const auto s=area(b,c,p),t=area(c,a,p),u=area(a,b,p);
                    if (!accept(b,c,s) || !accept(c,a,t) || !accept(a,b,u)) continue;
                    const double height=(s*a.height+t*b.height+u*c.height)/det;
                    if (!(height>0)) continue;
                    auto& hit=hits[(y-y0)*step+x-x0];
                    // The highest intersection is nearest the source. Keep
                    // underlying owners too for the individual part toggles.
                    hit.height=std::max(hit.height,height);
                    hit.blockers|=tag;
                }
        }
        for (int y=y0;y<std::min(h,y0+step);++y) for (int x=x0;x<std::min(w,x0+step);++x) {
            const auto& hit=hits[(y-y0)*step+x-x0];
            output[y*w+x]=hit.height>0 ? hit.blockers : 0;
        }
    }
    work.complete=true;
    return work;
}
} // namespace shadows::core
