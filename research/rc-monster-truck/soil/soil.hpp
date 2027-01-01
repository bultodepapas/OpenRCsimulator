#pragma once

// RCV-33.6. Axis-aligned patches on a closed tray. SI units throughout.
// All parameters are synthetic bench inputs. See README.md for their domains.
#include <algorithm>
#include <array>
#include <cmath>

namespace soil {
constexpr int rows = 64, cols = 32, length = 2, width = 4;
constexpr double dx = 0.02, area = dx * dx, layer = 0.04, ridge = 0.016;
constexpr double density = 1200, yield_modulus = 80000, elastic_modulus = 300000;
constexpr double max_strain = 0.25, cutting_j_m3 = 24000;
constexpr double tire_pa_m = 6500.0 / (length * width * area);
constexpr double mu = 0.75, cohesion = 400, tan_phi = 0.45, mobilized_mps = 0.05;

struct Cell {
    // Dry solids expressed as equivalent loose depth. Packing removes volume only.
    double loose = layer, packed = 0;
    double height() const { return loose - packed - layer; }
    bool valid() const {
        return std::isfinite(loose) && std::isfinite(packed) && loose >= 0 &&
               packed >= 0 && packed <= max_strain * loose && height() <= ridge + 1e-14;
    }
};
using Tray = std::array<Cell, rows * cols>;

struct Sample {
    int north, east; // lower indices of the patch, with a one-cell border
    double intrusion, slip_n, slip_e, dt; // tread velocity relative to soil
};

struct Result {
    double support_n = 0, force_north = 0, force_east = 0, shear_work_j = 0;
    double compacted_work_j = 0, displaced_kg = 0;
};

// One pressure through tire and column in series. Solve the yielding branch,
// project its plastic depth onto the history and density bounds, then unload
// elastically from there. A bare bed leaves only the tire compliance.
inline double load(Cell &cell, double intrusion, Result &out) {
    const double closure = intrusion + (cell.loose - layer);
    if (closure <= cell.packed) return 0;
    const double compliance = 1 / tire_pa_m + cell.loose / elastic_modulus;
    if (cell.loose > 0) {
        const double p = closure / (compliance + cell.loose / yield_modulus);
        const double old = cell.packed;
        cell.packed = std::clamp(cell.loose * (p / yield_modulus), old, max_strain * cell.loose);
        out.compacted_work_j += 0.5 * area * yield_modulus *
            (cell.packed * cell.packed - old * old) / cell.loose;
    }
    return (closure - cell.packed) / compliance;
}

// Loose material is placed in an adjacent lip. If a lip fills up, the
// unplaced share remains in the cut. No compaction volume enters the berm.
inline double transfer(Cell &from, Cell &to, double depth) {
    const double moved = std::min(depth, from.loose);
    if (moved > 0) {
        const double strain = from.packed / from.loose;
        from.loose -= moved;
        from.packed = strain * from.loose;
        to.loose += moved;
    }
    return moved;
}

inline double share(const Cell &to, double demand) {
    if (demand == 0) return 0;
    return std::clamp((ridge - to.height()) / demand, 0.0, 1.0);
}

inline bool valid(const Sample &s) {
    return s.north >= 1 && s.north < rows - length && s.east >= 1 && s.east < cols - width &&
           s.intrusion >= -0.1 && s.intrusion <= 0.06 &&
           std::abs(s.slip_n) <= 40 && std::abs(s.slip_e) <= 40 &&
           s.dt > 0 && s.dt <= 1.0 / 240;
}

namespace detail {
inline Result apply_patch(const Tray &tray, Tray &next, const Sample &s) {
    Result r;
    const double speed = std::sqrt(s.slip_n * s.slip_n + s.slip_e * s.slip_e);
    std::array<double, width * length> cuts{};
    std::array<double, width> north_demand{};
    std::array<double, length> east_demand{};
    const double weight = speed > 0 ? std::abs(s.slip_n) / (std::abs(s.slip_n) + std::abs(s.slip_e)) : 0;
    for (int n = s.north; n < s.north + length; ++n) {
        for (int e = s.east; e < s.east + width; ++e) {
            Cell &cell = next[n * cols + e];
            const double p = load(cell, s.intrusion, r);
            r.support_n += p * area;
            if (speed == 0 || p <= 0) continue;

            const double limit = cell.loose > 0 ? std::min(mu * p, cohesion + p * tan_phi) : mu * p;
            const double stress = limit * std::min(1.0, speed / mobilized_mps);
            const double force = area * stress;
            r.force_north -= force * (s.slip_n / speed);
            r.force_east -= force * (s.slip_e / speed);
            r.shear_work_j += force * speed * s.dt;
            const double cut = std::min(cell.loose, stress * speed * s.dt / cutting_j_m3);
            cuts[(n - s.north) * width + e - s.east] = cut;
            north_demand[e - s.east] += cut * weight;
            east_demand[n - s.north] += cut * (1 - weight);
        }
    }

    // Share a receiver's capacity pro rata, independent of traversal direction.
    const int lip_n = s.north + (s.slip_n > 0 ? length : -1);
    const int lip_e = s.east + (s.slip_e > 0 ? width : -1);
    for (int j = 0; j < length; ++j) {
        const int n = s.north + j;
        for (int k = 0; k < width; ++k) {
            const int e = s.east + k;
            const double cut = cuts[j * width + k];
            if (cut == 0) continue;
            Cell &cell = next[n * cols + e];
            const int dest_n = lip_n * cols + e, dest_e = n * cols + lip_e;
            const double moved_n = transfer(cell, next[dest_n], cut * weight * share(tray[dest_n], north_demand[k]));
            const double moved_e = transfer(cell, next[dest_e], cut * (1 - weight) * share(tray[dest_e], east_demand[j]));
            r.displaced_kg += (moved_n + moved_e) * area * density;
        }
    }
    return r;
}
} // namespace detail

// All contacts read one committed surface. Disjoint one-cell margins ensure
// no source or lip can be updated twice, even with opposite slip directions.
template <std::size_t N>
inline bool step_patches(Tray &tray, const std::array<Sample, N> &samples, std::array<Result, N> &out) {
    static_assert(N >= 1 && N <= 4);
    for (std::size_t i = 0; i < N; ++i) {
        const auto &s = samples[i];
        if (!valid(s) || s.dt != samples[0].dt) return false;
        for (std::size_t j = 0; j < i; ++j)
            if (std::abs(s.north - samples[j].north) < length + 2 &&
                std::abs(s.east - samples[j].east) < width + 2) return false;
    }
    for (const auto &cell : tray) if (!cell.valid()) return false;
    Tray next = tray;
    std::array<Result, N> results;
    for (std::size_t i = 0; i < N; ++i)
        results[i] = detail::apply_patch(tray, next, samples[i]);
    for (const auto &cell : next) if (!cell.valid()) return false;
    tray = next;
    out = results;
    return true;
}

inline bool step(Tray &tray, const Sample &s, Result &out) {
    std::array<Result, 1> results;
    if (!step_patches(tray, std::array<Sample, 1>{s}, results)) return false;
    out = results[0];
    return true;
}
} // namespace soil
