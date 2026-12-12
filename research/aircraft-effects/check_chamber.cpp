// UI-FS-07 E2.3. Offline reference for convex bays in local meters.
#include "effect_reference.hpp"
#include <iostream>
#include <map>
#include <random>
#include <utility>
#include <vector>

namespace {
using Point = std::array<double, 3>;
using Face = std::vector<Point>;
using Hull = std::vector<Face>; // Planar faces wound outward, shared corners identical.
using Triangle = std::array<Point, 3>;

void require(bool ok, const char *message) {
    if (!ok) throw std::runtime_error(message);
}

Point operator+(Point a, Point b) { return {a[0]+b[0], a[1]+b[1], a[2]+b[2]}; }
Point operator-(Point a, Point b) { return {a[0]-b[0], a[1]-b[1], a[2]-b[2]}; }
Point operator*(Point a, double k) { return {a[0]*k, a[1]*k, a[2]*k}; }
double dot(Point a, Point b) { return a[0]*b[0] + a[1]*b[1] + a[2]*b[2]; }
Point cross(Point a, Point b) {
    return {a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]};
}
Point unit(Point a) {
    const double length = std::hypot(a[0], a[1], a[2]);
    require(length > 0 && std::isfinite(length), "invalid normal");
    return a * (1 / length);
}

struct Cut {
    std::vector<Triangle> mesh;
    Face rim;

    void fan(const Face &face) {
        for (std::size_t i = 2; i < face.size(); ++i)
            mesh.push_back({face[0], face[i-1], face[i]});
    }

    // Each triangle bounds a tetrahedron with a common interior point.
    double volume() const {
        if (mesh.empty()) return 0;
        Point center{};
        for (const auto &t : mesh) for (Point p : t) center = center + p;
        center = center * (1.0 / (3 * mesh.size()));
        double sum = 0;
        for (const auto &t : mesh)
            sum += dot(t[0] - center, cross(t[1] - t[0], t[2] - t[0]));
        return sum / 6;
    }
};

// Keep dot(n,p) <= h. Use a unit normal and a snap tolerance in meters.
Cut clip(const Hull &bay, Point n, double h) {
    auto distance = [&](Point p) {
        const double d = dot(n, p) - h;
        return std::abs(d) < 1e-14 ? 0.0 : d;
    };
    Cut cut;
    bool wet = false, dry = false;
    for (const auto &wall : bay) {
        Face side;
        Point a = wall.back();
        double da = distance(a);
        for (Point b : wall) {
            const double db = distance(b);
            if ((da < 0 && db > 0) || (da > 0 && db < 0)) {
                // Always interpolate wet to dry, giving adjacent faces identical bits.
                const Point p = da < 0 ? a + (b-a) * (da/(da-db))
                                       : b + (a-b) * (db/(db-da));
                side.push_back(p);
                cut.rim.push_back(p);
            }
            if (db <= 0) side.push_back(b);
            if (db == 0) cut.rim.push_back(b);
            wet |= db < 0;
            dry |= db > 0;
            a = b;
            da = db;
        }
        cut.fan(side);
    }
    if (!wet) return {}; // A tangent face alone holds no liquid.
    Face &rim = cut.rim;
    if (!dry) { rim.clear(); return cut; }
    std::sort(rim.begin(), rim.end());
    rim.erase(std::unique(rim.begin(), rim.end()), rim.end());
    require(rim.size() >= 3, "missing cap");
    Point center{};
    for (Point p : rim) center = center + p;
    center = center * (1.0 / rim.size());
    const Point u = unit(cross(n, std::abs(n[0]) < 0.8 ? Point{1,0,0} : Point{0,1,0}));
    const Point v = cross(n, u);
    auto angle = [&](Point p) { return std::atan2(dot(p-center, v), dot(p-center, u)); };
    std::sort(rim.begin(), rim.end(), [&](Point a, Point b) { return angle(a) < angle(b); });
    cut.fan(rim); // u cross v points into the air.
    return cut;
}

double solve(const Hull &bay, Point n, double fill) {
    require(fill >= 0 && fill <= 1, "invalid fill");
    double lo = dot(n, bay.front().front()), hi = lo;
    for (const auto &face : bay) for (Point p : face) {
        lo = std::min(lo, dot(n, p));
        hi = std::max(hi, dot(n, p));
    }
    if (fill == 0 || fill == 1) return fill == 0 ? lo : hi;
    const double target = fill * clip(bay, n, hi).volume();
    for (int i = 0; i < 40; ++i) {
        const double mid = (lo + hi) / 2;
        if (clip(bay, n, mid).volume() < target) lo = mid;
        else hi = mid;
    }
    return (lo + hi) / 2;
}

// Forward box and a synthetic frustum whose aft width and height are halved.
Hull chamber(double aft_scale) {
    const double x = 0.084, y = 0.060, z = 0.180;
    const double a = aft_scale * x, b = aft_scale * y;
    const Point p{-x,-y,-z}, q{x,-y,-z}, r{x,y,-z}, s{-x,y,-z};
    const Point t{-a,-b,z}, u{a,-b,z}, v{a,b,z}, w{-a,b,z};
    return {{p,s,r,q}, {t,u,v,w}, {p,q,u,t}, {q,r,v,u}, {r,s,w,v}, {s,p,t,w}};
}

// Independent frustum oracle. Split along Z wherever the plane crosses a
// longitudinal edge. Between crossings each section vertex moves linearly,
// so section area is quadratic and two-point Gauss integration is exact.
double tapered_fraction(Point n, double h) {
    std::vector<double> stops{0, 1};
    for (double x : {-0.084, 0.084}) for (double y : {-0.060, 0.060}) {
        const double xy = n[0]*x + n[1]*y;
        const double a = xy - n[2]*0.180, b = xy/2 + n[2]*0.180;
        if (a == b) continue;
        const double s = (h-a)/(b-a);
        if (s > 0 && s < 1) stops.push_back(s);
    }
    std::sort(stops.begin(), stops.end());
    double volume = 0;
    for (std::size_t i = 1; i < stops.size(); ++i) {
        const double span = stops[i] - stops[i-1];
        for (double sign : {-1.0, 1.0}) {
            const double s = stops[i-1] + span/2 * (1 + sign/std::sqrt(3.0));
            const double scale = 1 - s/2, height = h - n[2]*0.360*(s-0.5);
            const double f = n[0] == 0 && n[1] == 0 ? double(height >= 0)
                : effects::BoxCut({0.168*std::abs(n[0]), 0.120*std::abs(n[1]), 0})
                    .fraction(height / scale);
            volume += span/2 * scale * scale * f;
        }
    }
    return volume / (7.0/12); // Integral of (1-s/2)^2 on [0,1].
}

void verify(const Cut &cut, Point n, double h) {
    std::map<std::pair<Point,Point>, int> edges;
    for (const auto &t : cut.mesh) {
        const Point normal = cross(t[1]-t[0], t[2]-t[0]);
        require(dot(normal, normal) > 0, "degenerate triangle");
        for (int i = 0; i < 3; ++i) {
            require(dot(n, t[i]) <= h + 1e-13, "vertex above surface");
            ++edges[{t[i], t[(i+1)%3]}];
        }
    }
    for (const auto &[edge, count] : edges)
        require(count == 1 && edges.count({edge.second, edge.first}), "open or doubled seam");
    const Face &rim = cut.rim;
    for (Point p : rim) require(std::abs(dot(n, p)-h) < 1e-13, "off-plane rim");
    for (std::size_t i = 2; i < rim.size(); ++i)
        require(dot(n, cross(rim[i-1]-rim[0], rim[i]-rim[0])) > 0, "inverted cap");
}
} // namespace

int main() try {
    const Hull box = chamber(1), taper = chamber(0.5);
    constexpr double capacity = 0.168 * 0.120 * 0.360;
    const Point axis{0,0,1};
    const Point corner = unit({1/0.168, 1/0.120, 1/0.360});
    const Point edge = unit({1/0.168, 1/0.120, 0});
    const double h_corner = dot(corner, {0.084,-0.060,-0.180});
    const Cut triangle = clip(box, corner, h_corner), prism = clip(box, edge, 0);
    verify(triangle, corner, h_corner);
    verify(prism, edge, 0);
    require(triangle.rim.size() == 3 && std::abs(triangle.volume()/capacity - 1.0/6) < 1e-12,
            "corner cut");
    require(prism.rim.size() == 4 && std::abs(prism.volume()/capacity - 0.5) < 1e-12,
            "coplanar edges");
    // Contains the +X,+Y longitudinal edge. Each section leaves a dry triangle
    // of area 120*120/2 out of 168*120 mm², both scaled by the same factor.
    const Point oblique = unit({1,-1,0.012/0.360});
    const double height = dot(oblique, {0.084,0.060,-0.180});
    const Cut wedge = clip(taper, oblique, height);
    verify(wedge, oblique, height);
    require(wedge.rim.size() == 4 && std::abs(wedge.volume()/capacity - (7.0/12)*(9.0/14)) < 1e-12,
            "coplanar tapered edge");
    const double h60 = solve(taper, axis, 0.6);
    require(std::abs(h60 - (0.720*(1-std::cbrt(1-0.6*7/8))-0.180)) < 1e-12,
            "axial frustum height");
    std::vector<Point> normals{axis, {0,0,-1}, {0,1,0}, {0,-1,0}, {1,0,0}, {-1,0,0},
                               edge, corner, unit({1e-12,1,0}), unit({1e-12,0,-1})};
    std::mt19937 rng(240);
    auto draw = [&] { return 2.0 * rng() / rng.max() - 1; };
    for (int i = 0; i < 256; ++i) normals.push_back(unit({draw(), draw(), draw()}));
    for (bool tapered : {false, true}) {
        const Hull &bay = tapered ? taper : box;
        const double full = capacity * (tapered ? 7.0/12 : 1);
        int cases = 0;
        std::size_t max_rim = 0, max_triangles = 0;
        double worst = 0;
        for (Point n : normals) {
            const effects::BoxCut oracle({0.168*std::abs(n[0]), 0.120*std::abs(n[1]),
                                          0.360*std::abs(n[2])});
            double previous = -1;
            for (double f : {0.0, 1e-6, 0.01, 0.1, 0.5, 0.6, 0.9, 0.99, 1-1e-6, 1.0}) {
                const double h = solve(bay, n, f);
                const Cut cut = clip(bay, n, h);
                verify(cut, n, h);
                require(h > previous && cut.rim.empty() == (f == 0 || f == 1), "bad section");
                max_rim = std::max(max_rim, cut.rim.size());
                max_triangles = std::max(max_triangles, cut.mesh.size());
                previous = h;
                const double check = tapered ? tapered_fraction(n, h) : oracle.fraction(h);
                const double error = std::max(std::abs(check-f), std::abs(cut.volume()/full-f));
                require(error < 1e-10, "fill error");
                worst = std::max(worst, error);
                ++cases;
            }
        }
        // Six planar walls plus a cap give at most ten vertices (Euler).
        require(max_rim <= 6 && max_triangles <= 16, "exceeded fixture mesh bounds");
        std::cout << (tapered ? "Frustum" : "Box") << " closed cuts " << cases
                  << ", max rim vertices " << max_rim << ", max triangles " << max_triangles
                  << ", max absolute fill error " << worst << '\n';
    }
    std::cout << "Frustum +Z 60% height (mm) " << h60*1000 << '\n';
} catch (const std::exception &e) {
    std::cerr << "E2 failure: " << e.what() << '\n';
    return 1;
}
