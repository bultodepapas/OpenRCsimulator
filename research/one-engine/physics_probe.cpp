// SPDX-License-Identifier: MIT
// Cross-family measurements against the application headers. Build with physics_probe.py.
#include <array>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <stdexcept>
#include <vector>

#include "../native-kernel/src/nk_aero.hpp"
#include "../native-kernel/src/nk_helicopter_aero.hpp"
#include "../native-kernel/src/nk_helicopter_stage.hpp"
#include "../native-kernel/src/nk_retractable.hpp"
#include "../native-kernel/src/nk_rotor_coupling.hpp"
#include "../native-kernel/src/nk_spatial_weather.hpp"
#include "../native-kernel/src/nk_tick.hpp"
#include "../rc-monster-truck/native/src/ground_vehicle_kernel.hpp"

namespace {
namespace truck = openrc::ground_vehicle;
using State = std::array<nk::R, 13>;

void require(bool ok, const char *name) {
    if (!ok) throw std::runtime_error(name);
}

void close(double actual, double expected, const char *name) {
    require(std::isfinite(actual) && std::isfinite(expected) &&
            std::abs(actual - expected) <= 2e-12 * (1 + std::abs(expected)), name);
}

void wheel() {
    // One presently supported special case: flat, no steering, moving forward.
    // Match positions and orientation, then transport a prescribed force.
    State s{};
    s[6] = 1;
    s[3] = 3;
    s[4] = 0.2;
    s[2] = -0.49;
    nk::GroundContext ctx;
    auto &gear = ctx.gear;
    gear.empty = false;
    gear.side_friction = 1;
    gear.reach = 1;
    auto &wheel = gear.contacts.emplace_back();
    wheel.position[2] = 0.5;
    wheel.wheel_radius = 0.05;
    wheel.stiffness = 1000;
    const auto frame = nk::wheel_frame(s.data(), wheel, 0, ctx, nk::wheel_rotation(s.data()));
    require(frame.valid_heading, "flat heading");
    close(frame.normal_load, 10, "normal force");
    close(frame.side_speed, 0.2, "right positive");

    const truck::Quat identity{1, 0, 0, 0};
    const truck::Vec3 hub{0, 0, 0.45}, radial{0, 0, 0.05}, axis{0, -1, 0};
    const auto patch = truck::add(hub, radial);
    const auto x = truck::contact_row(identity, {1, 0, 0}, patch, {}, axis, radial, 0);
    const auto y = truck::contact_row(identity, {0, 1, 0}, patch, {}, axis, radial, 0);
    truck::Vec14 rates{};
    rates[0] = 3;
    rates[1] = 0.2;
    for (double spin : {-20., 0., 20., 60., 100.}) {
        rates[10] = spin;
        const double rim = wheel.wheel_radius * spin;
        std::vector<nk::R> loads, drim, rows;
        require(nk::wheels_evaluate(s.data(), ctx, 0, nullptr, 0, &rim, 1, 0, loads, drim, &rows)
                && rows.size() == nk::kWheelRowSize && loads.size() == 6 && drim.size() == 1,
                "wheel output shape");
        const double slip = rows[17] - rows[3];
        close(slip, 3 - 0.05 * spin, "rim convention");
        // I/R^2 = 0.012 kg. The relaxation slope 0.4 is below the load cap.
        close(rows[1], -0.4 * slip, "airplane tire force");
        close(drim[0], slip / 0.03, "airplane rim acceleration");
        close(rows[2], -10.0 * 0.2 / 3, "airplane side force");
        close(truck::dot14(x, rates), slip, "truck longitudinal row");
        close(truck::dot14(y, rates), frame.side_speed, "truck lateral row");
        // Zero rolling resistance and brake in this fixture. Transfer only the tire force.
        truck::Vec14 rhs{};
        truck::add_contact_force(rhs, hub, {rows[1], rows[2], -rows[0]}, {}, 0, axis, radial);
        close(rhs[10], wheel.wheel_inertia * drim[0] / wheel.wheel_radius, "torque to rim rate");
        close(loads[4], rhs[4] + rhs[10], "stock spin reaction is separate");
        close(truck::dot14(rhs, rates), rows[1] * slip + rows[2] * frame.side_speed, "patch work");
        if (spin == 60) close(rows[1], 0, "rolling longitudinal force");
    }
    rates[10] = 20;
    truck::Vec14 prescribed{};
    truck::add_contact_force(prescribed, hub, {-4, 0, 0}, {}, 0, axis, radial);
    close(prescribed[10], 0.2, "prescribed torque");
    close(truck::dot14(prescribed, rates), -8, "prescribed work");
    const auto f = truck::project_passive_tire(4, 1, 1, 2, 1, 2, 10, 3, 4);
    close(f[0], 18.0 / 29, "mobility Fx");
    close(f[1], -27.0 / 58, "mobility Fy");
    close(3 * f[0] + 4 * f[1], 0, "combined slip passivity");
    std::cout << "wheel: 5 matched slips, prescribed +0.2 Nm / -8 W, passive Fx=" << f[0] << '\n';

    // A one-ULP witness. The existing NK_MUTATION intentionally reassociates vx.
    s[3] = 1;
    s[11] = s[12] = 1e-16;
    wheel.position[1] = wheel.position[2] = 1;
    const auto edge = nk::wheel_frame(s.data(), wheel, 0, ctx, nk::wheel_rotation(s.data()));
    require(nk::bits(edge.long_speed) == nk::bits(std::nextafter(1., 0.)), "wheel arithmetic order");
}

void pitch_energy() {
    // Reproduce the one-wheel GP-09 fixture in test_wheel_coupling.gd.
    State s{}, rate{};
    s[2] = -0.04;
    s[3] = 2.95;
    s[6] = 1;
    s[11] = 1;
    nk::GroundContext ctx;
    auto &gear = ctx.gear;
    gear.empty = false;
    gear.side_friction = 0.5;
    gear.reach = 0.1;
    auto &c = gear.contacts.emplace_back();
    c.position[2] = 0.05;
    c.wheel_radius = 0.2;
    c.wheel_inertia = 0.1;
    c.stiffness = 100;
    c.damping = 1;
    const double rim = 3;
    std::vector<nk::R> loads, drim, rows;
    require(nk::wheels_evaluate(s.data(), ctx, 0, nullptr, 0, &rim, 1, 0, loads, drim, &rows)
            && rows.size() == nk::kWheelRowSize && loads.size() == 6 && drim.size() == 1,
            "pitch wheel result");
    close(rows[17] - rows[3], 0, "pitch zero slip");
    close(drim[0], 0, "stock wheel acceleration");
    loads[4] -= 1.; // prescribed external pitch moment
    const nk::R identity[6] = {1, 1, 1, 0, 0, 0};
    nk::tick_rb_derivative(s.data(), 1, identity, identity, loads.data(), 0, nullptr, rate.data());

    // Locked pitch inertia 1, wheel axial inertia 0.1 about -Y. Relative spin is +15.
    // Test the truck factorizer on this subproblem, padding inactive coordinates with identity.
    truck::Mat14 m{};
    for (int i = 0; i < 14; ++i) m[14 * i + i] = 1;
    m[14 * 4 + 10] = m[14 * 10 + 4] = -0.1;
    m[14 * 10 + 10] = 0.1;
    truck::Vec14 rhs{}, a{};
    rhs[4] = -1;
    truck::Factor factor{};
    std::string error;
    require(truck::factor_generalized_mass(m, factor, error) && truck::solve_generalized(factor, rhs, a),
            "pitch mass solve");
    close(a[4], -1 / 0.9, "coupled pitch");
    close(a[10], a[4], "free wheel absolute spin");
    // dT/dt = [pitch rate, spin]^T M [pitch acceleration, spin acceleration].
    const double stock = -0.5 * rate[11] + 1.4 * drim[0] / c.wheel_radius;
    const double coupled = -0.5 * a[4] + 1.4 * a[10];
    close(stock - (-1), 1.5, "known stock power residual");
    close(coupled, -1, "coupled power");
    std::cout << "pitch: stock residual=" << stock + 1 << " W, coupled power=" << coupled << " W\n";
}

void rotating_body() {
    // One free spin: the airplane shaft, a unit-ratio helicopter gear and one
    // rotational DOF of the truck coincide. Exercise both gyro and drive terms.
    const std::array<nk::R, 6> unit{1, 1, 1, 0, 0, 0};
    const nk::Vec3 w{0.3, -0.7, 1.1}, moment{0.25, -1, 0.625};
    const nk::Vec3 axes[] = {{1, 0, 0}, {-1, 0, 0}, {0, 1, 0}, {0, -1, 0},
                            {0, 0, 1}, {0, 0, -1}, {0.6, -0.8, 0}, {-0.6, 0.8, 0}};
    int count = 0;
    for (const auto &axis : axes) for (double inertia : {0.015, 0.1}) {
        const nk::Vec3 b{inertia * axis[0], inertia * axis[1], inertia * axis[2]};
        truck::Mat14 m{};
        for (int i = 0; i < 14; ++i) m[i * 14 + i] = 1;
        m[10 * 14 + 10] = inertia;
        for (int i = 0; i < 3; ++i) m[14 * (3 + i) + 10] = m[14 * 10 + 3 + i] = b[i];
        truck::Factor factor{};
        std::string error;
        require(truck::factor_generalized_mass(m, factor, error), "spin factor");
        for (double spin_rad_s : {0.5, 15., 80.}) for (double torque : {-0.4, 0., 0.25}) {
            const auto p = nk::rotor_coupling_response(w.data(), moment.data(), unit.data(), unit.data(),
                                                       axis.data(), inertia, spin_rad_s, torque);
            const auto h = nk::heli_geared_coupling(w, moment, unit, unit, b, inertia, spin_rad_s, torque, 0);
            require(p.ok && h.ok, "rotating body");
            truck::Vec14 rhs{}, a{};
            const auto gyro = nk::cross3(w, b);
            for (int i = 0; i < 3; ++i) rhs[i + 3] = moment[i] - gyro[i] * spin_rad_s;
            rhs[10] = torque;
            require(truck::solve_generalized(factor, rhs, a), "spin solve");
            // With unit locked inertia and one rotor, gyro has zero axial component.
            const double alpha = (torque / inertia - nk::dot3(axis, moment)) / (1 - inertia);
            close(p.spin_acceleration, alpha, "airplane spin");
            close(h.spin_acceleration, alpha, "helicopter spin");
            close(a[10], alpha, "truck spin");
            for (int i = 0; i < 3; ++i) {
                close(p.reaction[i], -b[i] * alpha, "reaction");
                close(h.body_acceleration[i], a[i + 3], "body acceleration");
                close(a[i + 3], rhs[i + 3] + p.reaction[i], "reaction counted once");
            }
            ++count;
        }
    }
    // A stop belongs to an explicit policy above the free solve.
    const auto free = nk::rotor_coupling_response(w.data(), moment.data(), unit.data(), unit.data(),
                                                  axes[0].data(), 0.1, 0, -0.4);
    const auto held = nk::heli_geared_coupling(w, moment, unit, unit, {0.1, 0, 0}, 0.1, 0, -0.4, 0);
    require(free.ok && held.ok, "standstill results");
    close(free.spin_acceleration, -4.25 / 0.9, "unconstrained deceleration");
    close(held.spin_acceleration, 0, "unilateral stop");
    std::cout << "rotation: " << count << " matched free solves, standstill free="
              << free.spin_acceleration << " vs held=0 rad/s^2\n";
}

void moving_patch() {
    // Quaternion (1,1,1,1)/2 permutes body (x,y,z) to world (z,x,y).
    // Compute patch velocity independently, without using a row or its transpose.
    const truck::Quat inverse{0.5, -0.5, -0.5, -0.5};
    const truck::Vec3 hub{0.4, 0.2, 0.25}, rho{0, 0, 0.05}, axis{0, -1, 0};
    const truck::Vec3 travel{0.1, 0, -1}, direction{0, 0.6, 0.8};
    const truck::Vec3 force_body{-2.4, -3.2, 0};
    for (int i = 0; i < 4; ++i) {
        const auto row = truck::contact_row(inverse, direction, truck::add(hub, rho), travel, axis, rho, i);
        truck::Vec14 rhs{}, v{3, 0.2, 0, 1, 2, -3};
        v[6 + i] = 0.5;
        v[10 + i] = 20;
        truck::add_contact_force(rhs, hub, force_body, travel, i, axis, rho);
        for (int j = 0; j < 14; ++j) close(rhs[j], -4 * row[j], "row transpose");
        const double vx = 3 + (2 * 0.3 + 3 * 0.2) + 0.1 * 0.5 - 0.05 * 20;
        const double vy = 0.2 - 3 * 0.4 - 1 * 0.3;
        const double speed = 0.6 * vx + 0.8 * vy;
        close(truck::dot14(row, v), speed, "moving hub velocity");
        close(truck::dot14(rhs, v), -4 * speed, "moving hub power");
    }
    std::cout << "moving hub: 4 corner slots, rotated row and transpose agree\n";
}

// Original load bytes at 17f6ee2ec. The two callers round X differently and
// retain different signs of zero in Z. The arm also exercises the moment.
void drag_load_bytes() {
    State state{};
    const nk::Vec3 flow{3, 4, 0};
    nk::RetractableModel gear;
    gear.enabled = true;
    gear.drag_area = 0.1;
    gear.drag_center = {0, 0, 0.5};
    nk::HeliAirframeModel heli;
    heli.rho_kg_m3 = 1.225;
    heli.fuselage_area = {0.1, 0.22, 0.15};
    heli.fuselage_arm = gear.drag_center;
    const auto g = nk::retractable_drag(state.data(), flow.data(), gear, 1, 1.225);
    const auto h = nk::heli_airframe(heli, flow, {}, {}, {}, {});
    require(g.size() == 6 && h.ok, "active drag stations");
    const std::array<double, 6> gear_expected{
        -0x1.d666666666667p-1, -0x1.399999999999ap+0, -0.0,
         0x1.399999999999ap-1, -0x1.d666666666667p-2, 0.0};
    const std::array<double, 6> heli_expected{
        -0x1.d666666666668p-1, -0x1.58f5c28f5c29p+1, 0.0,
         0x1.58f5c28f5c29p+0, -0x1.d666666666668p-2, 0.0};
    bool gear_exact = true, heli_exact = true;
    for (int i = 0; i < 6; ++i) {
        gear_exact &= nk::bits(g[i]) == nk::bits(gear_expected[i]);
        heli_exact &= nk::bits(h.loads[i]) == nk::bits(heli_expected[i]);
    }
    if (!gear_exact) std::cerr << "gear load bytes differ\n";
    if (!heli_exact) std::cerr << "fuselage load bytes differ\n";
    require(gear_exact && heli_exact, "drag load bytes");
    // Each small square rounds away separately. Adding the small squares first raises the result by one ULP.
    require(nk::bits(nk::squared_speed(1, 0x1.4p-27, 0x1.4p-27)) == nk::bits(1.0), "squared speed order");
    const auto wake = nk::heli_airframe(heli, flow, {1, -2, 3}, {0.25, -0.5, 0.125}, {}, {});
    require(wake.ok
            && nk::bits(wake.relative_power) == nk::bits(-0x1.47c3f6044b724p+3)
            && nk::bits(wake.body_power) == nk::bits(-0x1.25a4540a68a3ap+3)
            && nk::bits(wake.wake_power) == nk::bits(0x1.10fd0fcf1675p+0), "rotating station power bytes");
}

void aero() {
    State s{};
    s[6] = s[7] = s[8] = s[9] = 0.5;
    s[3] = 5;
    s[4] = 7;
    s[5] = 1;
    const nk::Vec3 wind{1, 2, 3};
    const auto air = nk::air_compute(s.data(), wind.data(), 1);
    close(air.qbar, 12.5, "qbar");
    const nk::Vec3 shifted_wind{3, -1, 2}; // world (2,-3,-1) added to both wind and vehicle
    s[3] -= 3;
    s[4] -= 1;
    s[5] += 2;
    const auto shifted = nk::air_compute(s.data(), shifted_wind.data(), 1);
    for (int i = 0; i < 3; ++i) {
        close(air.v[i], nk::Vec3{3, 4, 0}[i], "body air velocity");
        close(shifted.v[i], air.v[i], "common velocity offset");
    }

    nk::RetractableModel gear;
    gear.enabled = true;
    gear.drag_area = 1;
    gear.drag_center = {0.5, -0.25, 0.75};
    nk::HeliAirframeModel heli;
    heli.fuselage_arm = gear.drag_center;
    heli.fuselage_area = {1, 1, 1};
    const nk::Vec3 wake{0.25, -0.5, 0.125}, delta{-0.25, 0.5, -0.125};
    const nk::Vec3 rates{1, -2, 3};
    for (int i = 0; i < 3; ++i) s[10 + i] = rates[i];
    double worst = 0;
    int cases = 0;
    for (double density : {0.8, 1.225}) {
        heli.rho_kg_m3 = density;
        for (int x = -2; x <= 2; ++x) for (int y = -2; y <= 2; ++y) for (int z = -2; z <= 2; ++z) {
            const nk::Vec3 v{1.1 * x, 1.3 * y, 1.7 * z};
            const auto h = nk::heli_airframe(heli, v, rates, wake, {}, {});
            const auto g = nk::retractable_drag(s.data(), v.data(), gear, 1, density, delta.data(), 3);
            require(h.ok && g.size() == 6, "drag result");
            // omega x arm = (-0.75, 0.75, 0.75). Both perturbations produce the same local air.
            const truck::Vec3 u{v[0] - 1., v[1] + 1.25, v[2] + 0.625};
            const double speed = std::hypot(u[0], u[1], u[2]);
            const auto force = truck::scale(u, -0.5 * density * speed);
            truck::Vec14 body{};
            truck::add_body_force(body, {0.5, -0.25, 0.75}, force);
            for (int i = 0; i < 6; ++i) {
                close(g[i], body[i], "airplane drag wrench");
                close(h.loads[i], body[i], "helicopter drag wrench");
                worst = std::max(worst, std::abs(g[i].v - h.loads[i].v));
            }
            close(h.relative_power, -0.5 * density * speed * speed * speed, "relative drag power");
            close(h.body_power - h.wake_power, h.relative_power, "wake accounting");
            ++cases;
        }
    }
    const nk::Vec3 span{0, 4, 0};
    const auto strip = nk::surface_with_flow(span.data(), gear.drag_center.data(), 1, 1, 1, false, 1);
    for (auto component : strip) close(component, 0, "horizontal spanwise flow");
    heli.rho_kg_m3 = 1;
    const auto hull = nk::heli_airframe(heli, span, {}, {}, {}, {});
    require(hull.ok, "hull result");
    close(hull.loads[1], -8, "spanwise bluff drag");
    require(nk::retractable_drag(s.data(), span.data(), gear, 0, 1).empty(), "stowed gear");
    std::cout << "air: " << cases << " matched wrenches, max component delta=" << worst
              << ", spanwise Fy=0 vs -8 N\n";
}

void lake() {
    // Numeric input from the repository's lake file, prepared by the Python runner.
    std::cin.exceptions(std::ios::failbit | std::ios::badbit);
    double north, east, mean, water;
    std::cin >> north >> east >> mean >> water;
    nk::LakeTerrain field;
    field.present = true;
    field.water_level_down = mean;
    for (auto *polygon : {&field.shoreline, &field.bank}) {
        int count;
        std::cin >> count;
        require(count >= 3 && count <= 4096, "polygon length");
        polygon->resize(2 * count);
        for (double &coordinate : *polygon) std::cin >> coordinate;
    }
    for (size_t j = 0; j < field.bank.size(); j += 2) {
        for (int i = 0; i < 2; ++i) {
            auto *bounds = &field.bank_aabb[2 * i];
            bounds[0] = std::min(bounds[0], field.bank[j + i]);
            bounds[1] = std::max(bounds[1], field.bank[j + i]);
        }
    }
    int count;
    std::cin >> count;
    require(count > 0 && count <= 4096, "bed profile length");
    for (int i = 0; i < count; ++i) {
        double inset, depth;
        std::cin >> inset >> depth;
        field.profile_inset.emplace_back(inset);
        field.profile_depth.emplace_back(depth);
    }
    const double bed = -nk::terrain_sample_validated(north, east, {}, field)[0];
    close(bed, 5.45, "authored lake bed");
    close(water, 0.4342012299791612, "water at time zero");
    nk::SpatialWeather weather;
    weather.half_extent_north_m = weather.half_extent_east_m = 10000;
    weather.max_height_agl_m = 200;
    weather.ground_extension_m = 0.25;
    weather.time_horizon_s = 86400;
    weather.free_air_ned = {4, 0, 0};
    auto sample = [&](double down) {
        const nk::Vec3 point{north, east, down};
        return nk::spatial_weather_sample(weather, point.data(), 0.);
    };
    const auto above = sample(-10.);
    require(above.ok && above.wind_ned[0] == 4., "nonzero wind control");
    const auto zero = sample(0.10);
    require(zero.ok && water > 0.30, "lake clearance");
    for (auto v : zero.wind_ned) close(v, 0, "flat extension");
    require(sample(0.25).ok && !sample(std::nextafter(0.25, 1.)).ok && !sample(0.30).ok,
            "flat domain refusal");
    std::cout << "lake: water D=" << water << ", bed D=" << bed
              << ", D=0.10 zero wind, D=0.30 refused\n";
}
} // namespace

int main() {
    std::cout << std::setprecision(12);
    try {
        wheel();
        pitch_energy();
        rotating_body();
        moving_patch();
        drag_load_bytes();
        aero();
        lake();
    } catch (const std::exception &error) {
        std::cerr << "FAIL " << error.what() << '\n';
        return 1;
    }
    return 0;
}
