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
    bool operator==(const Support&) const = default;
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
    Point centre; // Current absolute receiver centre, before snapping.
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

// One tracker per view and source. Change view on a cut, source on a
// replacement and basis on a discontinuity. Continuous rotation still refits.
struct FitEpoch {
    std::uint64_t view, source, basis;
    bool operator==(const FitEpoch&) const = default;
};
struct FitFrame {
    FitEpoch epoch;
    std::uint64_t sequence; // Increases across holds and cuts for this tracker.
    double seconds;
    bool operator==(const FitFrame&) const = default;
};
struct PreparedCascades {
    FitFrame frame;
    Cascades layers;
    std::array<PackedLayer,Cascades::capacity> upload;
};
class CascadeTracker {
    struct Scale { double pitch{}, smallerSince = -1; };
    std::array<Scale,Cascades::capacity> scales{};
    FitFrame last{};
    Support support{};
    Point origin{};
    unsigned count{};
    bool orthographic{};
public:
    // Only pitch can survive a frame. Never reuse centres, depth or contents.
    // The owner serializes calls and verifies the returned frame at submission.
    // Times are accepted presentation seconds, independent of render cadence.
    PreparedCascades prepare(const Lens&, const Camera&, Point toSource, const Request&,
                             std::span<const Point> casterBounds, Point renderOrigin,
                             FitFrame frame, double shrinkDelay);
};
} // namespace shadows::core
