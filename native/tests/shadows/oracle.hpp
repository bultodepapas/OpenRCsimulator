#pragma once
#include "scene_v1.hpp"
#include <algorithm>
#include <cmath>
#include <utility>

namespace shadows::oracle {
inline Point operator-(Point a, Point b) { return {a.x-b.x, a.y-b.y, a.z-b.z}; }
inline double dot(Point a, Point b) { return a.x*b.x + a.y*b.y + a.z*b.z; }
inline Point cross(Point a, Point b) {
    return {a.y*b.z - a.z*b.y, a.z*b.x - a.x*b.z, a.x*b.y - a.y*b.x};
}

// Two-sided ray tests in metres, independent of the light-space fit or rasterizer.
// Ties at a quad diagonal are the same logical surface. Exclude only the ray origin.
inline std::vector<std::pair<double, unsigned>> intersections(const Frame& frame, Point p,
                                                               Point direction, bool castersOnly) {
    std::vector<std::pair<double, unsigned>> hits;
    for (const Triangle& t : frame.triangles) {
        if (castersOnly && !t.casts) continue;
        const auto u = t.b-t.a, v = t.c-t.a, offset = p-t.a;
        const auto h = cross(direction, v);
        const double det = dot(u, h);
        if (std::abs(det) < 1e-14) continue;
        const double a = dot(offset, h) / det;
        const auto q = cross(offset, u);
        const double b = dot(direction, q) / det;
        const double distance = dot(v, q) / det;
        if (a >= 0 && b >= 0 && a+b <= 1 && distance > 1e-10)
            hits.emplace_back(distance, t.id);
    }
    std::sort(hits.begin(), hits.end());
    return hits;
}

inline std::vector<unsigned> blockers(const Frame& frame, Point p) {
    auto hits = intersections(frame,p,frame.light,true);
    std::vector<unsigned> ids;
    for (auto [distance, id] : hits)
        if (ids.empty() || ids.back() != id) ids.push_back(id);
    return ids;
}
} // namespace shadows::oracle
