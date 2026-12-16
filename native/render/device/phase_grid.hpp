#pragma once
// VQ-04b-S05 Q03. Offline hard-fetch coverage of isolated authored parts.
// One lattice unit is 1/64 texel. Use integer sites for all candidate taps
// and half-integer sites for the independent area quadrature.
#include "stik_asset.hpp"
#include <algorithm>
#include <array>
#include <cmath>
#include <numbers>
#include <span>
#include <stdexcept>
#include <vector>

namespace shadows::stik::phases {
constexpr int n = 64;
inline void require(bool ok, const char* why) {
    if (!ok) throw std::runtime_error(why);
}
struct Point { double u,v; };
struct Face { Point a,b,c; };
struct Score { int hits=0, recovered=0; };
struct Sweep {
    std::array<Score,n*n> scores{};
    int reference=0;
    int excess(int k) const { return scores[k].hits*n*n-scores[k].recovered; }
    // Iterate in lexicographic order. Keep the first occurrence of a tie.
    std::array<int,2> worst() const {
        int loss=0, extra=0;
        for (int k=1;k<n*n;++k) {
            if (scores[k].recovered<scores[loss].recovered) loss=k;
            if (excess(k)>excess(extra)) extra=k;
        }
        return {loss,extra};
    }
};

// A rectangle sum gives the exact number of covered quadrature sites in
// each nearest-neighbour cell. Avoid drawing a full map 4096 times.
inline Sweep sweep(const std::vector<Face>& triangles) {
    double u0=1e9,v0=1e9,u1=-1e9,v1=-1e9;
    for (auto& t:triangles) for (auto p:{t.a,t.b,t.c}) {
        require(std::abs(p.u)<100000 && std::abs(p.v)<100000,"bad phase extent");
        u0=std::min(u0,p.u); u1=std::max(u1,p.u);
        v0=std::min(v0,p.v); v1=std::max(v1,p.v);
    }
    require(u1>u0 && v1>v0,"empty phase mesh");
    const int left=int(std::floor(u0))-n, top=int(std::floor(v0))-n;
    const int width=int(std::ceil(u1))-left+n+1, height=int(std::ceil(v1))-top+n+1;
    require(int64_t(width)*height<=20000000,"phase crop too large");
    std::vector<unsigned char> mask(width*height);
    auto edge = [](Point a,Point b,Point p) {
        const double d=(b.u-a.u)*(p.v-a.v)-(b.v-a.v)*(p.u-a.u);
        return d>0 || (d==0 && (a.v>b.v || (a.v==b.v && a.u<b.u)));
    };
    for (auto [a,b,c]:triangles) {
        if ((b.u-a.u)*(c.v-a.v)<=(b.v-a.v)*(c.u-a.u)) continue;
        const int x0=int(std::floor(std::min({a.u,b.u,c.u})));
        const int y0=int(std::floor(std::min({a.v,b.v,c.v})));
        const int x1=int(std::floor(std::max({a.u,b.u,c.u})));
        const int y1=int(std::floor(std::max({a.v,b.v,c.v})));
        for (int y=y0; y<=y1; ++y) for (int x=x0; x<=x1; ++x) {
            auto inside = [&](Point p){return edge(a,b,p) && edge(b,c,p) && edge(c,a,p);};
            auto& bits=mask[(y-top)*width+x-left];
            if (inside({x+.5,y+.5})) bits|=1;
            if (inside({double(x),double(y)})) bits|=2;
        }
    }
    Sweep result;
    std::vector<int> integral(width*height);
    for (int y=1; y<height; ++y) {
        int row=0;
        for (int x=1; x<width; ++x) {
            const auto k=y*width+x;
            row+=mask[k-width-1]&1;
            integral[k]=integral[k-width]+row;
        }
    }
    result.reference=integral.back();
    auto phase=[](int x){return ((x-n/2)%n+n)%n;};
    for (int y=n/2; y<height-n/2; ++y) for (int x=n/2; x<width-n/2; ++x) {
        if (!(mask[y*width+x]&2)) continue;
        auto& score=result.scores[phase(x+left)*n+phase(y+top)];
        const int a=(y-n/2)*width+x-n/2, b=a+n*width;
        ++score.hits;
        score.recovered+=integral[b+n]-integral[b]-integral[a+n]+integral[a];
    }
    for (const auto& s:result.scores)
        require(s.recovered>=0 && s.recovered<=std::min(s.hits*n*n,result.reference),"invalid union area");
    return result;
}

// Stable asset slots survive removal of either the blade or stub surfaces.
// Never use the index of a compacted draw as a part identity.
inline Surface installed(std::span<const Surface> roster,unsigned slot) {
    const auto same=[slot](Surface s){ return s.slot==slot; };
    auto it=std::find_if(roster.begin(),roster.end(),same);
    require(it!=roster.end() && std::none_of(it+1,roster.end(),same),"missing or split gear surface");
    return *it;
}
inline bool gearSurface(Surface s) { return s.slot>=79 && s.slot<=96; }

struct Feature {
    const char* name;
    unsigned slot, size, offset, count, role;
    Surface bind(std::span<const Surface> roster) const {
        const auto s=installed(roster,slot);
        require(!s.twoSided && s.count==size && offset<=size && count<=size-offset &&
                count && !(offset%3) && !(count%3),"wrong gear surface binding");
        return s;
    }
};
// The first four entries retain the contact fixture's four mask bits.
// Wire selects the straight eight-segment interval between coil and bend.
inline constexpr Feature features[] = {
    {"wire",95,3552,2760,480,5}, {"sleeve_left",88,1884,1296,144,4},
    {"hub_nose",91,960,0,960,3}, {"tire_nose",89,2400,0,2400,3},
    {"tire_left",79,2400,0,2400,1}, {"tire_right",83,2400,0,2400,2}
};

inline std::vector<Face> project(const Asset& asset, const std::vector<Vertex>& vertices, Feature f,
                          double pitch, int degrees, bool rotated) {
    const auto range=f.bind(asset.surfaces());
    const double a=degrees*std::numbers::pi/180, ly=std::sin(a), lx=degrees==90 ? 0 : std::cos(a);
    auto point=[&](unsigned k) {
        const auto p=vertices[asset.indices()[range.first+f.offset+k]];
        require(p.role==f.role,"wrong critical part");
        const double u=(p.x*ly-p.y*lx)*n/pitch,v=p.z*n/pitch;
        constexpr double q=std::numbers::sqrt2/2;
        return rotated ? Point{q*(u-v),q*(u+v)} : Point{u,v};
    };
    std::vector<Face> faces;
    for (unsigned k=0;k<f.count;k+=3) faces.push_back({point(k),point(k+1),point(k+2)});
    return faces;
}
} // namespace shadows::stik::phases
