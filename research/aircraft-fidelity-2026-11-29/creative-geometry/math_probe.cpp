// AS-VF-00-R2: reproducible mathematical examples, not GPU benchmarks.
// C++17 standard library only. All shapes, costs and masks below are synthetic.
#include <algorithm>
#include <array>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <limits>
#include <stdexcept>
#include <vector>

constexpr double PI = 3.141592653589793238462643383279502884;

static void require(bool condition, const char* message) {
    if (!condition) throw std::runtime_error(message);
}

static double focal_pixels(double height, double vertical_fov_degrees) {
    require(height > 0 && vertical_fov_degrees > 0 && vertical_fov_degrees < 180, "invalid projection");
    return height / (2 * std::tan(vertical_fov_degrees * PI / 360));
}

// Corresponding-point displacement bound. z is positive forward, not Godot's
// signed view Z. For a whole part supply conservative z_min and r_max separately.
static double projected_bound(double fx, double fy, double x, double y,
                              double z, double delta, double near_clip) {
    require(std::isfinite(fx) && std::isfinite(fy) && fx > 0 && fy > 0, "invalid focal scale");
    require(std::isfinite(x) && std::isfinite(y) && std::isfinite(z)
            && std::isfinite(delta) && delta >= 0 && near_clip > 0
            && z - delta > near_clip, "uncertainty reaches near clip");
    return std::max(fx, fy) * delta * std::hypot(z, std::hypot(x, y)) / (z * (z - delta));
}

static double projected_displacement(double fx, double fy, double x, double y, double z,
                                     double dx, double dy, double dz) {
    return std::hypot(fx * ((x + dx) / (z + dz) - x / z),
                      fy * ((y + dy) / (z + dz) - y / z));
}

static double sagitta(double radius, unsigned sides) {
    const double s = std::sin(PI / (2 * sides));
    return 2 * radius * s * s; // Stable form of radius * (1-cos(pi/sides)).
}

struct Segments { unsigned count; double error_pixels; bool met; };

static Segments circle_segments(double radius, double z, double f, double tolerance,
                                unsigned cap = 65536) {
    require(std::isfinite(radius) && std::isfinite(z) && std::isfinite(f)
            && std::isfinite(tolerance) && radius > 0 && z > 0 && f > 0
            && tolerance > 0 && cap >= 3, "no finite valid circle budget");
    // Exact for a front-parallel circular profile at constant depth, not a bent tube.
    const double q = tolerance * z / (f * radius);
    const double wanted = q >= 0.5 ? 3 : std::ceil(PI / (2 * std::asin(std::sqrt(q / 2))));
    unsigned n = wanted > cap ? cap : std::max(3u, static_cast<unsigned>(wanted));
    double error = f * sagitta(radius, n) / z;
    while (error > tolerance && n < cap) error = f * sagitta(radius, ++n) / z;
    return {n, error, error <= tolerance};
}

struct Upgrade { unsigned cost, benefit; };
constexpr std::array<Upgrade, 3> UPGRADES = {{{6, 12}, {5, 9}, {5, 9}}};

static std::array<unsigned, 2> totals(unsigned mask) {
    std::array<unsigned, 2> result{};
    for (unsigned i = 0; i < UPGRADES.size(); ++i) if (mask & (1u << i)) {
        result[0] += UPGRADES[i].cost;
        result[1] += UPGRADES[i].benefit;
    }
    return result;
}

struct AngularMask {
    std::array<double, 240> values{};
    std::array<double, 241> prefix{};
    AngularMask() {
        for (unsigned i = 0; i < values.size(); ++i) {
            values[i] = (i % 80 < 8) ? 1.0 : 0.0; // Three equal synthetic blade sectors.
            prefix[i + 1] = prefix[i] + values[i];
        }
    }
    double integral(double x) const {
        require(std::isfinite(x), "nonfinite antiderivative input");
        const double integer = std::floor(x);
        const double turns = std::floor(integer / values.size());
        const double index = integer - turns * values.size();
        require(index >= 0 && index < values.size(), "angular range reduction failed");
        const auto i = static_cast<unsigned>(index);
        return turns * prefix.back() + prefix[i] + (x - integer) * values[i];
    }
    double sample(double x) const {
        require(std::isfinite(x), "nonfinite sample input");
        const int count = static_cast<int>(values.size());
        const int bin = static_cast<int>(std::floor(std::fmod(x, count)));
        return values[static_cast<unsigned>((bin + count) % count)];
    }
    double coverage(double current_local_angle_bins, double signed_sweep_bins) const {
        require(std::isfinite(current_local_angle_bins) && std::isfinite(signed_sweep_bins), "nonfinite shutter input");
        if (signed_sweep_bins == 0) return sample(current_local_angle_bins);
        // Keep the signed remainder: adding 240 to -1e-16 would round to 240
        // and lose both the seam distance and the valid bin index.
        const double phase = std::fmod(current_local_angle_bins, values.size());
        const double length = std::abs(signed_sweep_bins);
        if (length < 1) {
            // Integrate at most two bins locally. Subtracting almost equal prefix
            // values would lose the limit at tiny nonzero sweeps (e.g. 1e-16).
            const unsigned count = static_cast<unsigned>(values.size());
            const double integer = std::floor(phase);
            unsigned i = static_cast<unsigned>((static_cast<int>(integer) + static_cast<int>(count)) % static_cast<int>(count));
            const bool on_boundary = phase == integer;
            double boundary = on_boundary ? 1 : std::ceil(phase) - phase;
            if (signed_sweep_bins < 0) {
                boundary = phase - integer;
                if (on_boundary) { i = (i + count - 1) % count; boundary = 1; }
            }
            if (length <= boundary) return values[i];
            const unsigned next = (i + (signed_sweep_bins > 0 ? 1 : count - 1)) % count;
            const double first_weight = boundary / length;
            return first_weight * values[i] + (1 - first_weight) * values[next];
        }
        // Trailing shutter ending now, shader coordinate already rotates with rotor.
        return (integral(phase + signed_sweep_bins) - integral(phase)) / signed_sweep_bins;
    }
};

int main() {
    try {
        std::cout << std::setprecision(12);
        const double f = focal_pixels(1080, 60);
        const double delta = 0.01, direction = delta / std::sqrt(2.0);
        const double actual = projected_displacement(f, f, 10, 0, 10, direction, 0, -direction);
        const double conservative = projected_bound(f, f, 10, 0, 10, delta, 0.05);
        require(actual > f * delta / 10 && actual <= conservative, "off-axis counterexample failed");
        unsigned samples = 0;
        double max_ratio = 0;
        for (double h : {1080., 1600.}) for (double z : {0.5, 2., 10., 50.})
            for (double rx : {-1., 0., 1.}) for (double ry : {-0.3, 0., 0.3})
                for (double d : {0.0001, 0.0005, 0.005}) {
                    const double fp = focal_pixels(h, 60), x = rx * z, y = ry * z;
                    const double bound = projected_bound(fp, fp, x, y, z, d, 0.05);
                    for (unsigned a = 0; a <= 16; ++a) for (unsigned b = 0; b < 32; ++b) {
                        const double theta = PI * a / 16, phi = 2 * PI * b / 32;
                        const double displacement = projected_displacement(fp, fp, x, y, z,
                            d * std::sin(theta) * std::cos(phi), d * std::sin(theta) * std::sin(phi), d * std::cos(theta));
                        require(displacement <= bound * (1 + 1e-11) + 1e-11, "projection bound violated");
                        max_ratio = std::max(max_ratio, displacement / bound);
                        ++samples;
                    }
                }
        bool near_rejected = false, zero_tolerance_rejected = false;
        try { (void)projected_bound(f, f, 0, 0, 0.06, 0.02, 0.05); }
        catch (const std::runtime_error&) { near_rejected = true; }
        try { (void)circle_segments(0.1, 2, f, 0); }
        catch (const std::runtime_error&) { zero_tolerance_rejected = true; }
        require(near_rejected && zero_tolerance_rejected, "invalid domain accepted");
        const auto capped = circle_segments(0.1, 2, f, 1e-20, 64);
        require(capped.count == 64 && !capped.met, "segment cap silently met impossible tolerance");

        std::cout << "{\"schema\":\"openrc-creative-geometry-math-v1\",\"scope\":\"Synthetic analytical examples; no aircraft or GPU benchmark\","
                  << "\"projection\":{\"fov_y_degrees\":60,\"near_clip_m\":0.05,\"sampled_direction_evaluations\":" << samples
                  << ",\"max_observed_displacement_to_bound_ratio\":" << max_ratio
                  << ",\"off_axis_example\":{\"x_m\":10,\"y_m\":0,\"z_m\":10,\"delta_m\":0.01,\"height_px\":1080,"
                  << "\"naive_pixels\":" << f * delta / 10 << ",\"actual_pixels\":" << actual
                  << ",\"bound_pixels\":" << conservative << "},\"center_examples\":[";
        bool first = true;
        for (double h : {1080., 1600.}) for (double z : {0.5, 2., 10., 50.}) {
            if (!first) std::cout << ',';
            first = false;
            std::cout << "{\"height_px\":" << h << ",\"z_m\":" << z << ",\"delta_m\":0.0005,\"bound_pixels\":"
                      << projected_bound(focal_pixels(h, 60), focal_pixels(h, 60), 0, 0, z, 0.0005, 0.05) << '}';
        }
        std::cout << "]},\"circle_profiles\":[";
        first = true;
        for (double h : {1080., 1600.}) for (double z : {0.5, 2., 10., 50.}) {
            auto result = circle_segments(0.1, z, focal_pixels(h, 60), 0.25);
            require(result.met && (result.count == 3 || focal_pixels(h, 60) * sagitta(0.1, result.count - 1) / z > 0.25), "circle count not minimal");
            if (!first) std::cout << ',';
            first = false;
            std::cout << "{\"radius_m\":0.1,\"height_px\":" << h << ",\"z_m\":" << z
                      << ",\"tolerance_pixels\":0.25,\"sides\":" << result.count
                      << ",\"achieved_pixels\":" << result.error_pixels << '}';
        }
        unsigned best = 0, greedy = 0;
        for (unsigned mask = 0; mask < 8; ++mask) if (totals(mask)[0] <= 10 && totals(mask)[1] > totals(best)[1]) best = mask;
        std::array<unsigned, 3> order{{0, 1, 2}};
        std::stable_sort(order.begin(), order.end(), [](unsigned a, unsigned b) {
            return UPGRADES[a].benefit * UPGRADES[b].cost > UPGRADES[b].benefit * UPGRADES[a].cost;
        });
        for (unsigned i : order) if (totals(greedy)[0] + UPGRADES[i].cost <= 10) greedy |= 1u << i;
        require(best == 6 && greedy == 1 && totals(best)[1] == 18 && totals(greedy)[1] == 12, "allocation counterexample failed");
        std::cout << "],\"toy_allocation\":{\"budget_units\":10,\"upgrade_costs\":[6,5,5],\"upgrade_benefits\":[12,9,9],"
                  << "\"greedy_mask\":" << greedy << ",\"greedy_cost\":" << totals(greedy)[0] << ",\"greedy_benefit\":" << totals(greedy)[1]
                  << ",\"optimal_mask\":" << best << ",\"optimal_cost\":" << totals(best)[0] << ",\"optimal_benefit\":" << totals(best)[1] << "},";

        const AngularMask mask;
        double max_quadrature_error = 0;
        unsigned cases = 0;
        for (double phase : {-17.25, 0., 40.5}) for (double sweep : {-487.5, -31.7, 0.75, 29.3, 240., 733.2}) {
            const double exact = mask.coverage(phase, sweep);
            double sampled = 0;
            constexpr unsigned intervals = 200000;
            for (unsigned j = 0; j < intervals; ++j) sampled += mask.sample(phase + sweep * (j + 0.5) / intervals);
            sampled /= intervals;
            const double error = std::abs(sampled - exact);
            require(exact >= -1e-12 && exact <= 1 + 1e-12 && error < 0.0002, "angular coverage sanity check failed");
            max_quadrature_error = std::max(max_quadrature_error, error);
            ++cases;
        }
        for (double phase : {-41.5, 0., 19.2, 239.9}) for (double sweep : {-720., -240., 240., 960.})
            require(std::abs(mask.coverage(phase, sweep) - 0.1) < 1e-12, "full revolution coverage changed");
        require(mask.coverage(4, 0) == 1 && mask.coverage(40, 0) == 0, "zero sweep limit wrong");
        for (double sweep : {-1e-16, 1e-16, -0.25, 0.25}) {
            require(mask.coverage(4.5, sweep) == 1 && mask.coverage(40.5, sweep) == 0, "small sweep interior failed");
        }
        require(mask.coverage(8, 1e-16) == 0 && mask.coverage(8, -1e-16) == 1
                && mask.coverage(0, 1e-16) == 1 && mask.coverage(0, -1e-16) == 0,
                "small sweep boundary direction failed");
        require(mask.coverage(7.75, 0.5) == 0.5 && mask.coverage(8.25, -0.5) == 0.5,
                "small sweep crossing failed");
        require(mask.sample(-1e-16) == 0 && mask.sample(1e-16) == 1
                && mask.coverage(-1e-16, 2e-16) == 0.5
                && mask.coverage(1e-16, -2e-16) == 0.5,
                "tiny periodic seam crossing failed");
        std::cout << "\"finite_shutter\":{\"angular_bins\":240,\"synthetic_blades\":3,\"occupied_bins_per_blade\":8,\"full_revolution_mean\":0.1,"
                  << "\"quadrature_cases\":" << cases << ",\"midpoint_samples_per_case\":200000,\"max_quadrature_difference\":" << max_quadrature_error
                  << ",\"trailing_shutter_examples\":[";
        first = true;
        // Existing OpenRC thresholds use blade passages/s, not revolutions/s.
        for (double passing_hz : {12., 24., 48.}) for (double phase : {0., 40.}) {
            if (!first) std::cout << ',';
            first = false;
            const double hz = passing_hz / 3;
            const double sweep = hz / 120 * 240;
            std::cout << "{\"blade_passages_per_second\":" << passing_hz << ",\"revolutions_per_second\":" << hz << ",\"shutter_seconds\":" << 1. / 120
                      << ",\"current_local_angle_bins\":" << phase << ",\"sweep_bins\":" << sweep
                      << ",\"coverage\":" << mask.coverage(phase, sweep) << '}';
        }
        std::cout << "]},\"checks\":{\"near_clip_rejected\":true,\"zero_tolerance_rejected\":true,"
                     "\"segment_cap_reports_unmet_tolerance\":true,\"sampled_projection_bound\":true,\"circle_minimality\":true,"
                     "\"greedy_counterexample\":true,\"periodic_coverage_and_zero_sweep\":true,\"small_signed_sweep_and_boundary\":true,"
                     "\"tiny_periodic_seam_crossing\":true}}\n";
        return 0;
    } catch (const std::exception& e) {
        std::cerr << "math probe failed: " << e.what() << '\n';
        return 1;
    }
}
