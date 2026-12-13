// VQ-04b-S04/S05/S11. I03 and I12. Standalone CPU fixtures for f30afb0. No flight or rendering code.
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <iomanip>
#include <iostream>
#include <numbers>
#include <stdexcept>
#include <vector>

namespace {
void require(bool ok, const char* reason) {
    if (!ok) throw std::runtime_error(reason);
}

struct Point {
    double x, y, z;
    Point operator+(Point b) const { return {x+b.x, y+b.y, z+b.z}; }
    Point operator*(double k) const { return {x*k, y*k, z*k}; }
};
double dot(Point a, Point b) { return a.x*b.x + a.y*b.y + a.z*b.z; }
Point cross(Point a, Point b) {
    return {a.y*b.z-a.z*b.y, a.z*b.x-a.x*b.z, a.x*b.y-a.y*b.x};
}
double smooth(double a, double b, double e) {
    const double t = std::clamp((e-a)/(b-a), 0., 1.);
    return t*t*(3.-2.*t);
}

// app/aircraft/p51d_geometry.gd:1355–1362,1404–1423 and p51d_model.gd:1256–1271,1372–1400.
// Right main wheel. Model axes are right, up, aft. Distances are metres.
constexpr Point axle{.902/2, -.4248, .025};
constexpr double rad = std::numbers::pi/180;
Point pose(Point p, double extension) {
    constexpr Point pivot{.4229, -.1439, .0641}, axis{-.203428, .197039, -.959058};
    const Point u = axis*(1./std::sqrt(dot(axis, axis)));
    const Point r = p + pivot*(-1.);
    const double a = 97.6*rad*(1.-smooth(.2, .8, extension));
    return pivot + r*std::cos(a) + cross(u,r)*std::sin(a) + u*(dot(u,r)*(1.-std::cos(a)));
}
double inner_door_degrees(double e) {
    return -85.*(e <= .5 ? smooth(0., .2, e) : 1.-smooth(.8, 1., e));
}
// Synthetic level pose, plane y=-0.6, descending ray toward +Z at 5 degrees.
// Project a center marker only. Its displacement is not a visible silhouette error.
Point marker(Point center, double compression) {
    return {center.x, -.6, center.z + (center.y+compression+.6)/std::tan(5*rad)};
}
double distance(Point a, Point b) { return std::hypot(a.x-b.x, a.y-b.y, a.z-b.z); }

void gear_case() {
    // app/data/aircraft/p51d_mustang_120.json:2937–3329, right contact path
    // at indices 0, 32, 64, 128 reordered from (aft,right,up). Rotate the bottom too.
    struct Sample { double extension; Point bottom; };
    constexpr Sample samples[] = {
        {0., {.072362,-.139036,.181631}}, {.25, {.071631,-.151111,.179305}},
        {.5, {.173879,-.414358,.103533}}, {1., {.451,-.5105,.025}}
    };
    for (auto s : samples)
        require(distance(pose(axle + Point{0.,-.1714/2,0.}, s.extension), s.bottom) < 1e-5,
                "right wheel bottom disagrees with the authored path");
    require(inner_door_degrees(0.) == 0. && inner_door_degrees(.5) == -85. &&
            inner_door_degrees(1.) == 0., "inner door sequencing");
    for (double e : {.05,.1,.15,.2,.25,.75,.8,.85,.9,.95}) {
        const double d=std::min(e,1.-e);
        const double wanted=d<.075 ? -13.28125 : d<.125 ? -42.5 : d<.175 ? -71.71875 : -85.;
        require(std::abs(inner_door_degrees(e)-wanted)<1e-10,"door intermediate");
    }
    const auto down = marker(pose(axle, 1.), 0.);
    const auto frozen = marker(axle, 0.); // negative control keeps the down pose as doors move
    const double mid = distance(frozen, marker(pose(axle, .5), 0.));
    const double stowed = distance(frozen, marker(pose(axle, 0.), 0.));
    // app/render/ground_gear.gd:175–181. Two illustrative world-up offsets at extension 1.
    const double sag = distance(down, marker(pose(axle, 1.), .021));
    // Independent half-angle quaternion rotation, projected in the same test frame.
    require(distance(down, frozen) < 1e-12 && std::abs(mid-.864965067) < 1e-8 &&
            std::abs(stowed-3.314514495) < 1e-8, "frozen pivot missed");
    require(std::abs(sag - .021/std::tan(5*rad)) < 1e-12, "extension-only cache missed");
    std::cout << "P-51 marker displacement (m) frozen mid=" << mid << " stowed=" << stowed
              << " down with 21 mm compression=" << sag << '\n';
}

// app/render/ray_tracing/scene_geometry.gd:19–41,51–78. Small signed counts
// model topology only. Finite positions and bounded, decoded buffers are assumed.
using Index = std::int64_t;
struct Surface {
    Index vertices;
    std::vector<Index> indices;
    bool indexed=!indices.empty(); // retain the original draw kind even for zero indices
};
bool triangle_list(const Surface& s) {
    if (s.indexed == s.indices.empty()) return false;
    const auto elements = s.indexed ? static_cast<Index>(s.indices.size()) : s.vertices;
    return s.vertices > 0 && elements%3 == 0 &&
           std::all_of(s.indices.begin(), s.indices.end(),
                       [&](Index i) { return i >= 0 && i < s.vertices; });
}
using Mesh = std::vector<Surface>;
Surface flatten(const Mesh& mesh) {
    Surface out{0, {}};
    bool indexed = false;
    for (const auto& s : mesh) {
        if (s.indices.empty()) {
            for (Index i = 0; i < s.vertices; ++i) out.indices.push_back(out.vertices+i);
        } else {
            indexed = true;
            for (Index i : s.indices) out.indices.push_back(out.vertices+i);
        }
        out.vertices += s.vertices;
    }
    out.indexed=indexed;
    if (!indexed) out.indices.clear();
    return out;
}
enum class Result { reject, replace, remove };
Result intake(const Mesh& mesh, bool removed) {
    if (removed) return mesh.empty() ? Result::remove : Result::reject;
    if (mesh.empty() || !std::all_of(mesh.begin(), mesh.end(), triangle_list))
        return Result::reject;
    return triangle_list(flatten(mesh)) ? Result::replace : Result::reject;
}
void surface_case() {
    const Mesh quad{{4,{0,1,2,0,2,3}}};
    require(flatten(quad).indices==std::vector<Index>{0,1,2,0,2,3},"single index order");
    require(intake(quad,false)==Result::replace && intake({{3,{}}},false)==Result::replace,
            "single surface admission");
    const Mesh bad[] = {
        {{3,{0,1,3}}, {3,{0,1,2}}},  // 3 borrows the next surface's first vertex
        {{3,{0,1,2}}, {3,{-1,1,2}}}, // 3 + (-1) borrows the previous surface's last
        {{2,{}}, {4,{}}}             // the first triple straddles the surface boundary
    };
    for (const auto& m : bad) {
        require(triangle_list(flatten(m)), "aggregate control failed to reproduce the alias");
        require(intake(m, false) == Result::reject, "invalid local triangle list admitted");
    }
    require(intake({{3,{},true}},false)==Result::reject &&
            intake({{3,{0,1,2},false}},false)==Result::reject,"contradictory draw type");
    const Mesh mixed{{4,{0,1,2,0,2,3}}, {3,{}}};
    require(intake(mixed, false) == Result::replace &&
            flatten(mixed).indices == std::vector<Index>{0,1,2,0,2,3,4,5,6}, "mixed stream");
    require(intake({}, true) == Result::remove && intake({}, false) == Result::reject &&
            intake(mixed, true) == Result::reject, "ambiguous removal");
    std::cout << "Surface aliases accepted aggregate=3 local=0 mixed triangles=3 explicit removal=ok\n";
}
}

int main() {
    std::cout << std::fixed << std::setprecision(6);
    try {
        gear_case();
        surface_case();
        std::cout << "PASS intake and gear cases\n";
    } catch (const std::exception& error) {
        std::cerr << "FAIL " << error.what() << '\n';
        return 1;
    }
}
