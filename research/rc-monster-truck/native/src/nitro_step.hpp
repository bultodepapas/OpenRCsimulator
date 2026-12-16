// SPDX-License-Identifier: MIT
// Copyright (c) 2026 OpenRCsimulator contributors
#pragma once

#include "ground_vehicle_kernel.hpp"

namespace openrc::ground_vehicle {

// NitroDynamics._engine_rates, specialized to the finite-step midpoint policy.
// Engine fuel and speed never enter the 31-value body solver.
struct NitroEngine {
	double engine_idle_speed_rad_s, engine_max_speed_rad_s, engine_rotor_inertia_kg_m2;
	double engine_drag_torque_nm, engine_viscous_drag_nm_s_per_rad;
	double idle_governor_gain_nm_s_per_rad, idle_torque_nm;
	double clutch_engage_start_speed_rad_s, clutch_engage_full_speed_rad_s;
	double clutch_capacity_nm, clutch_slip_stiffness_nm_s_per_rad;
	double gear_ratio, gear_efficiency, fuel_specific_consumption_kg_per_j, initial_fuel_mass_kg;
	std::array<double, 11> speeds, torques;

	double torque_at(double speed) const {
		if (speed <= speeds.front()) return torques.front();
		for (std::size_t i = 1; i < speeds.size(); ++i) {
			if (speed <= speeds[i]) {
				const double fraction = (speed - speeds[i-1]) / (speeds[i] - speeds[i-1]);
				return torques[i-1] + (torques[i] - torques[i-1]) * fraction;
			}
		}
		return torques.back();
	}

	struct Rates {
		double acceleration, flow, wheel_torque;
	};

	Rates rates(double speed, double fuel, double throttle, bool reverse, double wheels,
			double flow_limit, double dt, double wheel_inertia) const {
		const double drag = engine_drag_torque_nm + engine_viscous_drag_nm_s_per_rad * speed;
		double combustion = 0.0;
		if (fuel > 0.0 && speed > 1.0) {
			const double idle_drag = engine_drag_torque_nm + engine_viscous_drag_nm_s_per_rad * engine_idle_speed_rad_s;
			const double idle = speed <= engine_idle_speed_rad_s ? std::min(idle_torque_nm,
					drag + (engine_idle_speed_rad_s - speed) * idle_governor_gain_nm_s_per_rad)
					: idle_drag * engine_idle_speed_rad_s / speed;
			const double opening = reverse ? 0.0 : throttle;
			const double full = speed < engine_idle_speed_rad_s ? std::max(torque_at(speed), idle) : torque_at(speed);
			combustion = full * opening + idle * (1.0 - opening);
		}
		const double consumption = fuel_specific_consumption_kg_per_j;
		double flow = combustion * speed * consumption;
		if (flow > flow_limit && speed > 1.0e-12) {
			combustion = std::max(0.0, flow_limit / (speed * consumption));
			flow = combustion * speed * consumption;
		}
		const double start = clutch_engage_start_speed_rad_s;
		const double f = clampf((speed - start) / (clutch_engage_full_speed_rad_s - start), 0.0, 1.0);
		const double engagement = f * f * (3.0 - 2.0 * f);
		const double capacity = clutch_capacity_nm * engagement;
		const double slip = speed - wheels * gear_ratio;
		double clutch = reverse ? 0.0 : clampf(clutch_slip_stiffness_nm_s_per_rad * slip * engagement,
				-capacity, capacity);
		const double ratio = gear_ratio * (clutch >= 0.0 ? gear_efficiency : 1.0 / gear_efficiency);
		const double inertia = engine_rotor_inertia_kg_m2;
		if (clutch != 0.0) {
			// Limit the impulse before the uncoupled rotors would reverse slip.
			const double free_slip = slip + dt * (combustion - drag) / inertia;
			const double budget = slip * free_slip > 0.0 ? std::min(std::abs(slip), std::abs(free_slip)) : 0.0;
			const double inverse = 1.0 / inertia + gear_ratio * ratio / (4.0 * wheel_inertia);
			clutch = !std::isfinite(inverse) || inverse <= 0.0 || budget <= 0.0 ? 0.0 :
					signf(clutch) * std::min(std::abs(clutch), budget / (dt * inverse));
		}
		double acceleration = (combustion - drag - clutch) / inertia;
		if (speed <= 0.0 && acceleration < 0.0) acceleration = 0.0;
		return {acceleration, flow, clutch * ratio};
	}

	Vec3 midpoint(double speed, double fuel, double throttle, bool reverse,
			double wheels, double dt, double wheel_inertia) const {
		const auto initial = rates(speed, fuel, throttle, reverse, wheels, fuel / dt, dt, wheel_inertia);
		const auto middle = rates(clampf(speed + 0.5 * dt * initial.acceleration, 0.0, engine_max_speed_rad_s),
				std::max(0.0, fuel - 0.5 * dt * initial.flow), throttle, reverse, wheels, fuel / dt, dt, wheel_inertia);
		return {clampf(speed + dt * middle.acceleration, 0.0, engine_max_speed_rad_s),
				std::max(0.0, fuel - std::min(middle.flow, fuel / dt) * dt), middle.wheel_torque};
	}
};

} // namespace openrc::ground_vehicle
