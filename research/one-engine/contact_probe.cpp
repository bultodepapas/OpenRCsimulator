// SPDX-License-Identifier: MIT
// Matched flat contacts. Synthetic free chassis, never an installed model qualification.
#include <algorithm>
#include <array>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <stdexcept>
#include <vector>

#include "../native-kernel/src/nk_wheels.hpp"
#include "../rc-monster-truck/native/src/ground_vehicle_kernel.hpp"

namespace {
namespace truck = openrc::ground_vehicle;
using State = std::array<double, truck::kStateSize>;

void check(bool ok, const char *message) {
    if (!ok) throw std::runtime_error(message);
}
void near(double value, double expected, const char *message) {
    check(std::isfinite(value) && std::abs(value - expected) < 1e-10, message);
}

truck::Model fixture() {
    truck::Model m;
    m.sprung_mass_kg = 4.8;
    m.unsprung_mass_kg = 0.18;
    m.sprung_inertia_kg_m2 = {.067, .16, .115, 0, 0, 0};
    m.corner_x_m = {.21, .21, -.21, -.21};
    m.corner_y_m = {-.215, .215, -.215, .215};
    m.cg_height_above_chassis_datum_m = .065;
    m.wheel_center_rest_below_chassis_datum_m = .025;
    m.arm_length_m = .155;
    m.arm_inner_offset_m = .06;
    m.travel_bump_m = .05;
    m.travel_droop_m = .07;
    m.suspension_stiffness_n_per_m = 900;
    m.bump_stop_stiffness_n_per_m = m.droop_stop_stiffness_n_per_m = 8000;
    m.hull_contact_stiffness_n_per_m = 15000;
    m.hull_probe_centers_frd_m = {{0, 0, 0}};
    m.hull_probe_radii_m = {.02};
    m.max_steer_angle_rad = .5;
    m.steer_servo_natural_frequency_rad_s = 18;
    m.steer_servo_damping_ratio = .9;
    m.tire_stiffness_n_per_m = 1000;
    m.tire_radius_m = .05;
    m.wheel_spin_inertia_kg_m2 = .00003;
    m.tire_slip_relaxation_s = .03;
    m.tire_friction_scale = 1;
    return m;
}

truck::EvalResult solve(const State &s, const truck::Model &m, bool adaptive) {
    const std::vector<truck::Surface> road(5, truck::Surface{0, {0, 0, -1}, 1, 0});
    truck::EvalResult r;
    if (!truck::evaluate(s, m, {}, road, true, adaptive, nullptr, r)) throw std::runtime_error(r.error);
    check(r.ok && !r.airborne && !r.hull_in_contact[0], "truck contact set");
    return r;
}

void trial(double spin, double lateral) {
    const auto m = fixture();
    State s{};
    s[6] = 1;
    s[2] = -.13;
    s[3] = 3;
    s[4] = lateral;
    nk::GroundContext ctx;
    ctx.gear.empty = false;
    ctx.gear.side_friction = 1;
    ctx.gear.reach = 1;
    std::array<double, 4> rim{};
    for (int i = 0; i < 4; ++i) {
        s[21 + i] = spin;
        rim[i] = .05 * spin;
        auto &wheel = ctx.gear.contacts.emplace_back();
        wheel.position[0] = m.corner_x_m[i];
        wheel.position[1] = m.corner_y_m[i];
        wheel.position[2] = .14;
        wheel.wheel_radius = .05;
        wheel.wheel_inertia = .00003;
        wheel.spin_relaxation = .03;
        wheel.stiffness = 1000;
    }
    std::array<nk::R, 13> body{};
    for (int i = 0; i < 13; ++i) body[i] = s[i];
    std::vector<nk::R> loads, rates, rows;
    check(nk::wheels_evaluate(body.data(), ctx, 0, nullptr, 0, rim.data(), 4, 0, loads, rates, &rows)
          && rows.size() == 4 * nk::kWheelRowSize, "airplane rows");
    const auto r = solve(s, m, false);
    const auto a = solve(s, m, true);
    double plane_power = 0, truck_power = 0, max_delta = 0;
    for (int i = 0; i < 4; ++i) {
        const auto row = i * nk::kWheelRowSize;
        const double slip = 3 - rim[i];
        near(rows[row], 10, "airplane load");
        near(r.wheel_load_n[i], 10, "truck load");
        near(rows[row + 17] - rows[row + 3], slip, "airplane slip");
        near(r.wheel_slip_speed_m_per_s[i], std::hypot(slip, lateral), "truck slip");
        const double fx = rows[row + 1], fy = rows[row + 2];
        const double tx = r.wheel_longitudinal_force_n[i], ty = r.wheel_lateral_force_n[i];
        check(std::hypot(fx, fy) <= 10 + 1e-10 && std::hypot(tx, ty) <= 10 + 1e-10, "friction disk");
        const double p = fx * slip + fy * lateral, q = tx * slip + ty * lateral;
        check(p <= 1e-10 && q <= 1e-10, "passivity");
        plane_power += p;
        truck_power += q;
        const double delta = std::hypot(tx - a.wheel_longitudinal_force_n[i], ty - a.wheel_lateral_force_n[i]);
        check(std::isfinite(delta), "adaptive residual");
        max_delta = std::max(max_delta, delta);
        if (lateral == 0 && spin == 60) {
            near(std::hypot(fx, fy), 0, "airplane free rolling");
            near(std::hypot(tx, ty), 0, "truck free rolling");
        }
        if (lateral == 0 && spin == 20) near(fx, -.8, "airplane linear slip");
    }
    check(max_delta <= 1e-6 && a.friction_sweeps_used < truck::kFrictionSweeps, "adaptive comparison");
    if (spin != 60) check(plane_power < -1 && truck_power < -1, "missing slip dissipation");
    if (lateral == .2 && spin == 20) {
        near(plane_power, -6.4 - 4 * .2 * (10 * .2 / 3), "combined airplane slip");
        check(truck_power < plane_power - 2, "lost combined-slip difference");
    }
    std::cout << "spin=" << spin << " lateral=" << lateral << " W(plane,truck)=" << plane_power
              << "," << truck_power << " sweeps=" << a.friction_sweeps_used
              << " max_adaptive_delta_N=" << max_delta << '\n';
}

void steering() {
    auto m = fixture();
    State s{};
    s[6] = 1;
    s[2] = -.13;
    s[30] = 1;
    const auto actual = solve(s, m, false);
    m.steer_servo_damping_ratio = 1;
    const auto critical = solve(s, m, false);
    near(actual.steering_acceleration_rad_per_s2, -32.4, "steering damping");
    near(critical.steering_acceleration_rad_per_s2, -36, "critical damping");
    std::cout << "steering rad/s^2=" << actual.steering_acceleration_rad_per_s2 << ","
              << critical.steering_acceleration_rad_per_s2 << '\n';
}
} // namespace

int main() {
    std::cout << std::setprecision(10);
    for (double spin : {60., 20., 100.}) trial(spin, 0);
    trial(20., .2);
    trial(20., 3.);
    steering();
}
