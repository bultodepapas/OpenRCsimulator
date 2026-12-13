#pragma once
#include "scene_v1.hpp"
#include <array>
#include <span>

namespace shadows::core {
struct Lens {
    // Unjittered slopes per unit of positive axis depth, or metres for orthographic views.
    double left, right, bottom, top, nearPlane, farPlane;
    bool orthographic;
};
struct Camera {
    Point position, right, up, forward;
};
struct Support {
    unsigned pixels;
    double extraMetres, reachTexels, reserveTexels;
};
struct Request {
    unsigned layers;
    double lambda, distance, activityLimit;
    Support support;
};
struct Axes { Point u, v, w; };
struct Slice {
    double begin, end, expandedBegin, expandedEnd;
    double radius, pitch, centreU, centreV, z0, z1;
    std::array<Point,8> receivers;
};
struct Cascades {
    static constexpr unsigned capacity=4;
    unsigned count;
    Axes light;
    Support support;
    std::array<Slice,capacity> slices;
};
struct PackedLayer {
    // Light-space rows applied to positions relative to the render origin.
    std::array<float,4> u, v, z;
};
PackedLayer pack(const Cascades& fit, unsigned layer, Point origin,
                 std::span<const Point> casterBounds);
struct Choice { unsigned first, second; double weight; };

// All points are absolute render metres. Supply the complete swept caster
// bounds, including off-camera geometry. No caster culling in this fitter.
Axes celestial(Point toSource);
Cascades fit(const Lens& lens, const Camera& camera, Point toSource,
             const Request& request, std::span<const Point> casterBounds);
Choice select(const Cascades& fit, double positiveCameraDepth);
} // namespace shadows::core
