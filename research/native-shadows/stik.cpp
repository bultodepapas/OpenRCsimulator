// VQ-04b-S04/S05/S11. Ugly Stik gear at e6e15d37. Binary64, mm, axes right/up/aft.
// Synthetic markers along the blend axes. No mesh sampling, Godot, GPU or silhouette claims.
#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <numbers>
#include <stdexcept>

namespace {
using std::numbers::pi;
void check(double got, double wanted, const char* reason) {
    if (!(std::abs(got-wanted) < 1e-9)) throw std::runtime_error(reason);
}

// app/aircraft/ugly_stik_gear_flex.gd: shape, make_flexible and update.
// Blend delta (100 mm unit) times weight (offset / 100 mm) reduces to profile times offset.
double shape(double t) {
    const double u = std::clamp(t, 0., 1.);
    return .5*u*u*(3.-u);
}
double main_up(int side, double t, double left, double right) {
    // ugly_stik_equipment.gd:625–673. Axle, not the strap end, defines the blend axis.
    const double length = std::hypot(180.-25., 220.-52.752-2.286/2, 100.-(21.906+80.834)/2);
    const double offset = side > 0 ? right : left;
    return offset * (std::abs(1.-t)*length <= 20. ? 1. : shape(t));
}
void mains() {
    const auto up = [](double t) { return main_up(1, t, 0., 20.); };
    check(main_up(-1, .5, 0., 20.), 0., "opposite leg moved");
    const double root = up(0.), mid = up(.5), tip = up(1.);
    check(root, 0., "main clamp moved");
    check(mid, 6.25, "main midpoint");
    check(main_up(-1, .5, 20., 0.), 6.25, "left midpoint");
    check(tip, 20., "main axle");
    check(up(.95), 20., "main rigid hardware");
    // Every affine transform preserves midpoints. A rigid translation by the axle
    // offset also moves the clamp. Omitted flex leaves all three markers at rest.
    const double affine_error = (root+tip)/2-mid;
    check(affine_error, 3.75, "affine residual");
    const double pitch = std::tan(5.*pi/180); // level plane, descending ray toward +Z
    check(mid/pitch, 71.4378268922584, "frozen midpoint projection");
    check(tip/pitch, 228.601046055227, "frozen axle projection");
    check(affine_error/pitch, 42.862696135355, "affine projection");
    std::cout << "Main projected errors (mm) frozen mid=" << mid/pitch << " axle=" << tip/pitch
              << " affine mid=" << affine_error/pitch << '\n';
}

// assets/aircraft/ugly-stik-60/geometry.json and ugly_stik_geometry.gd: first two
// fuselage stations, wheel_y and nose_axle_z. ugly_stik_equipment.gd:681–778.
constexpr double bottom = std::lerp(-49.958, -51.482, (-251.276+291.276)/(-153.862+291.276));
constexpr double spring = 55., travel = spring-(9+1)*2*.6, coil_radius = 7.;
constexpr double collar = bottom+220.-6.-spring;
constexpr double coil_y = collar-6.-coil_radius-4.;
constexpr double length = coil_y-coil_radius-2.; // below coil to axle, minus wire radius

struct Delta { double x, y, z; };
struct Nose { double slide, excess, scale; Delta marker; };
Nose nose(Delta d, double t) {
    const double slide = std::clamp(d.y, 0., travel);
    const double shortening = std::clamp(d.y-slide, 0., pi*pi*15.*15./(4.*length));
    const double excess = std::max(0., d.y-slide-shortening);
    const double lift = slide+excess;
    const double bow = 2.*std::sqrt(length*shortening)/pi;
    const bool rigid = std::abs(1.-t)*length <= 8.;
    const double lateral = rigid ? 1. : shape(t);
    const double axial = rigid ? 1. : std::clamp(t, 0., 1.);
    return {slide, excess, (spring-slide)/spring,
            {d.x*lateral, lift+(d.y-lift)*axial, d.z*lateral+(rigid ? 0. : bow*std::sin(pi*axial))}};
}
void strut() {
    // Frozen targets evaluated separately in high precision, including capped shortening.
    check(length, 82.5983770794824, "nose length");
    for (double y : {0., 42., 43., 44., 60., 0.}) {
        const auto n = nose({0., y, 0.}, .5);
        check(n.slide, y <= 43. ? y : 43., "spring travel");
        check(n.scale, (y == 0. ? 55. : y == 42. ? 13. : 12.)/55., "spring scale");
        check(n.excess, y == 60. ? 10.2787390359128 : 0., "spring mount excess");
        check(n.marker.y, y == 60. ? 56.6393695179564 : y == 44. ? 43.5 : y, "slider lift");
        check(n.marker.z, y == 60. ? 15. : y == 44. ? 5.7858328121816 : 0., "aft bow");
        check(nose({0., y, 0.}, .95).marker.y, y, "nose hardware");
    }
    // app/render/ground_gear.gd: steering first, then inverse parent basis times world up.
    // 55 mm world-up offset, root rolled with sin=3/5, cos=4/5. Parent yaw +30 degrees.
    const double yaw = pi/6, roll = std::atan2(3., 4.), compression = 55.;
    const double x = compression*std::sin(roll);
    const Delta local{x*std::cos(yaw), compression*std::cos(roll), x*std::sin(yaw)};
    const auto m = nose(local, .5).marker;
    check(m.x, 8.930886976527, "steering lateral");
    check(m.z, 10.942082812182, "steering frame");
    check(nose(local, .95).marker.z, 16.5, "bow reached nose hardware");
    std::cout << "Nose (mm) L=" << length << " bow at 44=" << nose({0.,44.,0.}, .5).marker.z
              << " excess at 60=" << nose({0.,60.,0.}, .5).excess << '\n';
}
}

int main() {
    try {
        std::cout << std::fixed << std::setprecision(6);
        mains();
        strut();
        std::cout << "PASS Stik gear markers\n";
    } catch (const std::exception& error) {
        std::cerr << "FAIL " << error.what() << '\n';
        return 1;
    }
}
