// VQ-04b-S06/S07/S11. Analytic receiver probes, independent of the runtime.
#include <array>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <numbers>
#include <stdexcept>

namespace {
constexpr double pi = std::numbers::pi;
constexpr double tau = 2.0 * pi;
constexpr double amplitude = 0.05, wavelength = 8.0, period = 2.4;
constexpr double shore_fade = 5.5; // current shader default, synthetic fixture

void check(bool pass, const char* reason) {
    if (!pass) throw std::runtime_error(reason);
}

double down_sun(double height_error, double elevation_degrees) {
    if (!(elevation_degrees > 0 && elevation_degrees <= 90)) {
        throw std::domain_error("no positive beam");
    }
    return height_error / std::tan(elevation_degrees * pi / 180);
}

// Take a synthetic line along the wave direction with a crest at x = t = 0.
// This is an elevation relative to the mean surface, positive up.
double vertex(double x, double distance, double time) {
    double fade = 1;
    if (distance <= 0) fade = 0;
    else if (distance < shore_fade) {
        const double u = distance / shore_fade;
        fade = u * u * (3 - 2 * u);
    }
    return amplitude * fade * std::sin(tau * (x / wavelength - time / period) + pi / 2);
}

void check_water() {
    // A world-space edge midpoint has equal barycentric weights.
    // Define a reference for future light and color comparisons on the linear triangle.
    for (double width : {0.5, 1.0, 2.0}) {
        const double half = width / 2;
        const auto middle = [half](double t) {
            return (vertex(-half, 6, t) + vertex(half, 6, t)) / 2;
        };
        const double expected = amplitude * std::cos(pi * width / wavelength);
        check(std::abs(middle(0) - expected) < 1e-14, "edge interpolation");
        check(middle(0) > 0.03, "mean plane admitted");
        check(vertex(0, 6, 0) - middle(0) > 0.0009, "analytic point admitted");
        check(std::abs(middle(0.4) - middle(2.8)) < 1e-14, "period");
        check(std::abs(middle(period / 2) + expected) < 1e-14, "stale crest");
        // Place a synthetic geometric classifier halfway between the two
        // candidate heights. Both sides of the test must be distinguishable.
        const double threshold = (expected + amplitude) / 2;
        check(middle(0) < threshold && vertex(0, 6, 0) > threshold, "wrong side of edge");
        std::cout << "edge_m=" << width << " mesh_up_mm=" << 1000 * middle(0)
                  << " analytic_minus_mesh_mm=" << 1000 * (amplitude - middle(0))
                  << " shift_at_5deg_mm=" << 1000 * down_sun(amplitude - middle(0), 5) << '\n';
    }
    check(vertex(0, 0, 0) == 0, "shore must meet mean");
    check(std::abs(vertex(0, shore_fade / 2, 0) - amplitude / 2) < 1e-14, "shore fade");
    // An edge runs orthogonal to propagation, from shore to 1 m toward open water.
    const double interpolated = (vertex(0, 0, 0) + vertex(0, 1, 0)) / 2;
    check(interpolated - vertex(0, 0.5, 0) > 0.0009, "shore fade evaluated after interpolation");
}

// I12 follow-up at 54cab7a. A transformed positive diagonal does not bound
// a box under shear. The three half-extents are 1 m. A(x,y,z) = (x-y,y,z).
void check_bounds() {
    const double one_diagonal = std::hypot(1.0 - 1.0, 1.0, 1.0) + 0.25;
    const double conservative = std::hypot(2.0, 1.0, 1.0); // norm(abs(A) * half_extents)
    bool missed = false;
    for (double x : {-1., 1.})
        for (double y : {-1., 1.})
            for (double z : {-1., 1.}) {
                const double radius = std::hypot(x - y, y, z);
                missed |= radius > one_diagonal;
                check(radius <= conservative + 1e-12, "affine corner excluded");
            }
    check(missed, "missing diagonal counterexample");
    std::cout << "single_diagonal_m=" << one_diagonal << " safe_radius_m=" << conservative << '\n';
}

void check_offset() {
    // Overhead source, upward normal, camera looking obliquely so the receiver
    // is visible beside a very small thin blocker directly 20 mm above it.
    constexpr double gap = 0.020;
    const auto probe_offset = [](double camera_m) { return 0.004 + 0.002 * camera_m + 0.002; };
    check(probe_offset(5) < gap && probe_offset(20) > gap, "missing origin counterexample");
    check(std::abs(probe_offset(5)-.016)<1e-12 && std::abs(probe_offset(20)-.046)<1e-12 &&
          std::abs(probe_offset(100)-.206)<1e-12,"probe offset value");
    // Synthetic reference tolerance only. Actual precision depends on the renderer.
    for (double distance_m : {5., 20., 100.}) {
        const double reference_offset = 1e-6;
        check(reference_offset > 0 && reference_offset < gap, "thin blocker skipped");
        std::cout << "eye_m=" << distance_m << " probe_origin_mm="
                  << probe_offset(distance_m) * 1000 << '\n';
    }
}

void check_ground() {
    const std::array<double, 3> heights{0.007, 0.015, 0.030};
    // Independent rounded distances in metres for the 5 degree section.
    constexpr std::array<double, 3> expected{0.08001, 0.17145, 0.34290};
    for (std::size_t i = 0; i < heights.size(); ++i) {
        const double shift = down_sun(heights[i], 5);
        check(std::abs(shift - expected[i]) < 5e-6, "wrong low sun section");
        check(std::abs(down_sun(heights[i], 45) - heights[i]) < 1e-14, "degree conversion");
        check(down_sun(-heights[i], 5) == -shift, "lost signed error");
    }
    bool refused = false;
    try { (void)down_sun(0.03, 0); }
    catch (const std::domain_error&) { refused = true; }
    check(refused, "horizon division");
}
} // namespace

int main() {
    try {
        std::cout << std::fixed << std::setprecision(5);
        check_ground();
        check_water();
        check_bounds();
        check_offset();
        std::cout << "PASS receiver sections\n";
    } catch (const std::exception& error) {
        std::cerr << "FAIL " << error.what() << '\n';
        return 1;
    }
}
