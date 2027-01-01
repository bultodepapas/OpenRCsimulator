// SPDX-License-Identifier: MIT
// RCV-33. Read-only presentation observer. No inputs to the chassis solver.
#pragma once
#include <algorithm>
#include <cmath>

namespace openrc::surface {
constexpr int wheels = 4, stride = 11, inputs = 9;
enum Stock { Tread, Pocket, Panel, Film, Wiped, Thrown, Rinsed, Pickup, Shed, ReversePanel, FineDust };
enum Sample { Radius, Spin, Travel, Slip, LoadRatio, Soil, Dust, Immersion, Compression };

// Mud solids in units of one full tread per station. Water and fine dust are coverage fractions.
// Rate and capacity estimates for visualization, not calibrated soil coefficients.
// Each step spends the available mass in a fixed order. Overflow escapes as spray.
inline bool advance(double *s, const double *x) {
    constexpr double dt = 1.0 / 240.0;
    constexpr double g = 9.81;
    for (int i = 0; i < inputs; ++i)
        if (!std::isfinite(x[i])) return false;
    for (int i = 0; i <= Film; ++i)
        if (!std::isfinite(s[i]) || s[i] < 0 || s[i] > 1) return false;
    // ReversePanel is the subset of the panel deposit thrown in reverse.
    if (!std::isfinite(s[ReversePanel]) || s[ReversePanel] < 0 || s[ReversePanel] > s[Panel]) return false;
    if (!std::isfinite(s[FineDust]) || s[FineDust] < 0 || s[FineDust] > 1) return false;
    if (x[Radius] < 0.001 || x[Radius] > 1 || std::abs(x[Spin]) > 1e5 ||
        std::abs(x[Travel]) > 1000 || x[Slip] < 0 || x[Slip] > 1000 ||
        x[LoadRatio] < 0 || x[LoadRatio] > 1e6) return false;
    for (int i = Soil; i <= Compression; ++i)
        if (x[i] < 0 || x[i] > 1) return false;
    const auto unit = [](double v) { return std::clamp(v, 0.0, 1.0); };
    const double r = x[Radius], speed = std::abs(x[Travel]), rim = std::abs(x[Spin]) * r;
    const double water = x[Immersion], soil = x[Soil], slip = x[Slip];
    const double sweep = std::min(1.0, (speed + 0.65 * slip) * dt / r) * unit(x[LoadRatio]);
    // Sticky near the bank, increasingly dilute in deep water.
    const double stick = soil * (1 - water) * (1 - water);
    const double dry = x[Dust] * (1 - soil) * (1 - water);
    s[Pickup] = (1 - s[Tread]) * unit(sweep * (0.22 * stick));
    s[Tread] += s[Pickup];
    s[Wiped] = s[Tread] * sweep * (0.045 - 0.035 * stick);
    s[Tread] -= s[Wiped];
    const double fling = s[Tread] * unit(dt * 3 * unit((rim * rim / (g * r) - 0.6) / 12));
    s[Tread] -= fling;
    // Two rays from the inside shoulder at 50 and 65 degrees from bottom.
    // In the hub frame both travel 0.4 r inboard at 0.38 rim speed. Intersect
    // the near suspension shield first, then the exposed sill above it.
    const double flight = 0.4 * r / std::max(0.001, 0.38 * rim);
    const double fall = 0.5 * g * flight * flight / r;
    const double lift = 0.50 * x[Compression];
    const double low = -0.643 + 0.766 * (0.4 / 0.38) - fall + lift;
    const double high = -0.423 + 0.906 * (0.4 / 0.38) - fall + lift;
    const double shield = unit((low + 0.3) * 4) * unit((0.85 - low) * 4);
    const double sill = unit((high - 0.12) * 4) * unit((1.2 - high) * 4);
    const double capacity = 0.85 - 0.50 * x[Compression];
    s[Shed] = std::max(0.0, s[Pocket] - capacity);
    s[Pocket] -= s[Shed];
    const double caught = std::min(capacity - s[Pocket], fling * shield * 0.46);
    const double splash = std::min(1 - s[Panel], (fling - caught) * sill * 0.36);
    s[Pocket] += caught;
    s[Panel] += splash;
    if (x[Spin] < 0) s[ReversePanel] += splash;
    s[Thrown] = fling - caught - splash + s[Shed];
    const double rinse = water * (0.18 + std::min(9.0, speed + rim * 0.5)) * dt;
    const double exposed = std::exp(-1.35 * rinse);
    const double sheltered = std::exp(-0.32 * water * rinse);
    const double tread = std::exp(-3.0 * rinse);
    s[Rinsed] = s[Tread] * (1 - tread) + s[Panel] * (1 - exposed) + s[Pocket] * (1 - sheltered);
    s[Tread] *= tread;
    s[Panel] *= exposed;
    s[ReversePanel] *= exposed;
    s[Pocket] *= sheltered;
    // Fine dust tints the tire and sill. It cannot pack a wheel well or leave wet clods.
    s[FineDust] = (s[FineDust] + (1 - s[FineDust]) * sweep * 0.003 * dry) * tread;
    s[Film] = unit(s[Film] + (1 - s[Film]) * dt * (8 * water + stick * 0.8) - dt * 0.045);
    return true;
}
} // namespace openrc::surface
