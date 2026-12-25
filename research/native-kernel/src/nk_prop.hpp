// NK-3: fixed-pitch propeller geometry and loads, mirroring app/physics/propulsion.gd and
// dynamics.gd. The Ct/Cp functions apply to the legacy, gasoline and electric propellers; a glow
// blade-element source may instead supply its own thrust and torque to prop_loads_from_thrust_torque.
// Admission of any source or stage remains the caller's responsibility.
#pragma once

#include <array>
#include <vector>

#include "nk_math.hpp"

namespace nk {

constexpr double kStoppedRpm = 1.0;
constexpr double kCtFloor = -0.1;
constexpr double kLockedJMultiple = 2.0; // Propulsion.LOCKED_J_MULTIPLE
constexpr double kCpFloor = 0.0;
constexpr double kTauConstant = 6.2831853071795864769252867666; // GDScript TAU (Math::TAU)

struct PropModel {
	R diameter = 0.0;
	R offset[3] = {0.0, 0.0, 0.0};
	std::vector<double> ct;
	std::vector<double> cp;
	R cp_min = 0.0;
	R rotor_inertia = 0.0;
	bool has_axis = false;
	R axis[3] = {1.0, 0.0, 0.0};
	R hover_h_force = 0.0;
	R stopped_drag = 0.0; // 0 = absent
	std::vector<double> normal_force;
	std::vector<double> pfactor_moment;
};

// propulsion.gd coefficient: piecewise-linear table and table-aware extrapolation floor.
inline R prop_coefficient(const std::vector<double> &table, R J, R floor_value) {
	const int n = static_cast<int>(table.size()) / 2;
	if (J.v <= table[0]) {
		return table[1];
	}
	for (int i = 1; i < n; ++i) {
		if (J.v <= table[2 * i]) {
			const R j0 = table[2 * i - 2];
			const R j1 = table[2 * i];
			return lerpf(table[2 * i - 1], table[2 * i + 1], (J - j0) / (j1 - j0));
		}
	}
	const R ja = table[2 * n - 4];
	const R jb = table[2 * n - 2];
	const R slope = (R(table[2 * n - 1]) - table[2 * n - 3]) / (jb - ja);
	return maxf(minf(floor_value, table[2 * n - 1]), table[2 * n - 1] + slope * (J - jb));
}

struct PropAir {
	bool ok = false;
	std::array<R, 3> velocity{};
};

// Propulsion.stage_air_velocity for a propeller. The caller validates array shapes: body is the
// 13-entry RB state and both air pointers, when present, contain three values. An explicit stage
// velocity is already local and takes precedence even over invalid datum air. Otherwise only
// Electric/glow set local_hub. A shaft with a hover H-force law also samples the hub.
inline PropAir prop_stage_air_velocity(const R *body, const R *datum_air, const PropModel &prop,
		bool local_hub, const R *explicit_air = nullptr) {
	PropAir out;
	if (explicit_air != nullptr) {
		for (int i = 0; i < 3; ++i) {
			if (!is_finite(explicit_air[i])) {
				return out;
			}
			out.velocity[i] = explicit_air[i];
		}
		out.ok = true;
		return out;
	}
	if (datum_air == nullptr) {
		return out;
	}
	for (int i = 0; i < 3; ++i) {
		if (!is_finite(datum_air[i])) {
			return out;
		}
	}
	if (local_hub || prop.hover_h_force > 0.0) {
		if (body == nullptr) {
			return out;
		}
		const R x = -prop.offset[0];
		const R y = prop.offset[1];
		const R z = -prop.offset[2];
		const R p = body[10];
		const R q = body[11];
		const R r = body[12];
		out.velocity = {datum_air[0] + q * z - r * y,
			datum_air[1] + r * x - p * z, datum_air[2] + p * y - q * x};
	} else {
		out.velocity = {datum_air[0], datum_air[1], datum_air[2]};
	}
	for (const R &value : out.velocity) {
		if (!is_finite(value)) {
			return PropAir{};
		}
	}
	out.ok = true;
	return out;
}

// Propulsion.thrust_torque for a Ct/Cp propeller. The glowing blade-element law is separate.
inline std::array<R, 3> prop_thrust_torque(const R *v_air, R rpm, const PropModel &prop, R rho) {
	if (rpm.v < kStoppedRpm) {
		return {0.0, 0.0, 0.0};
	}
	const R D = prop.diameter;
	const R n = rpm / 60.0;
	const R u = prop.has_axis ? v_air[0] * prop.axis[0] + v_air[1] * prop.axis[1] + v_air[2] * prop.axis[2]
			: v_air[0];
	const R J = maxf(u, 0.0) / (n * D);
	const R thrust = prop_coefficient(prop.ct, J, kCtFloor) * rho * n * n * pow_(D, 4.0);
	const R power = prop_coefficient(prop.cp, J, minf(kCpFloor, prop.cp_min)) * rho * n * n * n * pow_(D, 5.0);
	return {thrust, power / (kTauConstant * n), J};
}

// Propulsion.prop_torque has a different operation order from thrust_torque. Do not derive it
// by taking the latter's torque: the shaft derivative needs the reference's exact arithmetic.
inline R prop_torque(R rpm, R axial_speed, const PropModel &prop, R rho) {
	if (rpm.v < kStoppedRpm) {
		return 0.0;
	}
	const R D = prop.diameter;
	const R n = rpm / 60.0;
	const R J = maxf(axial_speed, 0.0) / (n * D);
	return prop_coefficient(prop.cp, J, minf(kCpFloor, prop.cp_min)) * rho * n * n * pow_(D, 5.0) / kTauConstant;
}

// BG-03. Mirror Propulsion._hub_force_scale. Both scales multiply the
// transverse velocity at the hub. Use one force and one moment arm.
inline R hub_force_scale(R table, R axial, R speed, R n, R diameter, R rho, R k4) {
	const R tip = kPi*n*diameter;
	const R radius = .3*tip;
	const R t2 = (speed*speed + 8.0*axial*axial)/(radius*radius);
	if (t2 >= 1.0) return table;
	const R t = sqrt_(t2);
	const R hover = -.125*rho*kPi*diameter*diameter*tip*k4;
	return hover + (table - hover)*t*t*(3.0 - 2.0*t);
}

// Propulsion._crossflow as used by its public normal_force/pfactor_moment helpers. This has a
// STOPPED_RPM cutoff distinct from the tilted-loads path's rpm != 0 test.
inline std::array<R, 3> prop_crossflow(const R *v_air, R rpm, const PropModel &prop, R rho,
		const std::vector<double> &table, R power) {
	const R speed = sqrt_(v_air[0] * v_air[0] + v_air[1] * v_air[1] + v_air[2] * v_air[2]);
	if (table.empty() || rpm.v < kStoppedRpm || speed.v < 1e-6) {
		return {0.0, 0.0, 0.0};
	}
	const R a0 = prop.has_axis ? prop.axis[0] : R(1.0);
	const R a1 = prop.has_axis ? prop.axis[1] : R(0.0);
	const R a2 = prop.has_axis ? prop.axis[2] : R(0.0);
	const R along = v_air[0] * a0 + v_air[1] * a1 + v_air[2] * a2;
	const R cross0 = v_air[0] - a0 * along;
	const R cross1 = v_air[1] - a1 * along;
	const R cross2 = v_air[2] - a2 * along;
	const R D = prop.diameter;
	const R n = rpm / 60.0;
	const R J = maxf(along, 0.0) / (n * D);
	R scale = -prop_coefficient(table, J, 0.0) * rho * n * n * pow_(D, power) / speed;
	if (power == 4.0 && prop.hover_h_force > 0.0)
		scale = hub_force_scale(scale, along, speed, n, D, rho, prop.hover_h_force);
	return {cross0 * scale, cross1 * scale, cross2 * scale};
}

inline std::array<R, 3> prop_normal_force(const R *v_air, R rpm, const PropModel &prop, R rho) {
	return prop_crossflow(v_air, rpm, prop, rho, prop.normal_force, 4.0);
}

inline std::array<R, 3> prop_pfactor_moment(const R *v_air, R rpm, const PropModel &prop, R rho) {
	return prop_crossflow(v_air, rpm, prop, rho, prop.pfactor_moment, 5.0);
}

// Propulsion.loads_from_thrust_torque. The supplied values must be from the same RK stage; in
// particular this permits a stopped glow propeller to produce its passive blade-element loads.
inline std::array<R, 6> prop_loads_from_thrust_torque(const R *v_air, R rpm, const PropModel &prop, R rho,
		R thrust, R torque) {
	const R at0 = -prop.offset[0];
	const R at1 = prop.offset[1];
	const R at2 = -prop.offset[2];
	if (!prop.has_axis) {
		const R arm0 = at1 * 0.0 - at2 * 0.0;
		const R arm1 = at2 * thrust - at0 * 0.0;
		const R arm2 = at0 * 0.0 - at1 * thrust;
		return {thrust, 0.0, 0.0, -torque + arm0, arm1, arm2};
	}
	const R a0 = prop.axis[0];
	const R a1 = prop.axis[1];
	const R a2 = prop.axis[2];
	const R v0 = v_air[0];
	const R v1 = v_air[1];
	const R v2 = v_air[2];
	R nf0 = 0.0, nf1 = 0.0, nf2 = 0.0;
	R pf0 = 0.0, pf1 = 0.0, pf2 = 0.0;
	const R speed = sqrt_(v0 * v0 + v1 * v1 + v2 * v2);
	if (!(speed.v < 1e-6) && rpm.v != 0.0) {
		const R along = v0 * a0 + v1 * a1 + v2 * a2;
		const R c0 = v0 - a0 * along;
		const R c1 = v1 - a1 * along;
		const R c2 = v2 - a2 * along;
		const R D = prop.diameter;
		const R n = rpm / 60.0;
		const R J = maxf(along, 0.0) / (n * D);
		if (!prop.normal_force.empty()) {
			R k = -prop_coefficient(prop.normal_force, J, 0.0) * rho * n * n * pow_(D, 4.0) / speed;
			if (prop.hover_h_force > 0.0) k = hub_force_scale(k, along, speed, n, D, rho, prop.hover_h_force);
			nf0 = c0 * k;
			nf1 = c1 * k;
			nf2 = c2 * k;
		}
		if (!prop.pfactor_moment.empty()) {
			const R k = -prop_coefficient(prop.pfactor_moment, J, 0.0) * rho * n * n * pow_(D, 5.0) / speed;
			pf0 = c0 * k;
			pf1 = c1 * k;
			pf2 = c2 * k;
		}
	}
	const R f0 = a0 * thrust + nf0;
	const R f1 = a1 * thrust + nf1;
	const R f2 = a2 * thrust + nf2;
	return {f0, f1, f2,
		((at1 * f2 - at2 * f1) - a0 * torque) + pf0,
		((at2 * f0 - at0 * f2) - a1 * torque) + pf1,
		((at0 * f1 - at1 * f0) - a2 * torque) + pf2};
}

// propulsion.gd loads(v_air, rpm, prop, rho) for an untilted legacy propeller.
inline std::array<R, 6> prop_loads(const R *v_air, R rpm, const PropModel &prop, R rho) {
	if (rpm.v < kStoppedRpm) {
		return {0.0, 0.0, 0.0, 0.0, 0.0, 0.0};
	}
	if (prop.has_axis) {
		const std::array<R, 3> tq = prop_thrust_torque(v_air, rpm, prop, rho);
		return prop_loads_from_thrust_torque(v_air, rpm, prop, rho, tq[0], tq[1]);
	}
	// thrust_torque
	const R D = prop.diameter;
	const R n = rpm / 60.0;
	const R u = v_air[0];
	const R J = maxf(u, 0.0) / (n * D);
#ifdef NK_MUTATION
	const R thrust = prop_coefficient(prop.ct, J, kCtFloor) * (rho * n * n) * pow_(D, 4.0); // negative control
#else
	const R thrust = prop_coefficient(prop.ct, J, kCtFloor) * rho * n * n * pow_(D, 4.0);
#endif
	const R power = prop_coefficient(prop.cp, J, minf(kCpFloor, prop.cp_min)) * rho * n * n * n * pow_(D, 5.0);
	const R torque = power / (kTauConstant * n);
	// loads_from_thrust_torque without an axis: arm = cross(at, [thrust, 0, 0]).
	const R at0 = -prop.offset[0];
	const R at1 = prop.offset[1];
	const R at2 = -prop.offset[2];
	const R arm0 = at1 * 0.0 - at2 * 0.0;
	const R arm1 = at2 * thrust - at0 * 0.0;
	const R arm2 = at0 * 0.0 - at1 * thrust;
	return {thrust, 0.0, 0.0, -torque + arm0, arm1, arm2};
}

// FWU-44a. Mirror Propulsion.stopped_drag and add_stopped_drag: the locked drag of NACA TR 464 replaces the
// vanishing Ct floor of a stopped or barely turning propeller in forward flow.
inline R prop_stopped_drag(const R *v_air, R rpm, const PropModel &prop, R rho) {
	const R c = prop.stopped_drag;
	const R a0 = prop.has_axis ? prop.axis[0] : R(1.0);
	const R a1 = prop.has_axis ? prop.axis[1] : R(0.0);
	const R a2 = prop.has_axis ? prop.axis[2] : R(0.0);
	const R u = v_air[0] * a0 + v_air[1] * a1 + v_air[2] * a2;
	if (u <= 0.0) return 0.0;
	const R D = prop.diameter;
	if (rpm.v < kStoppedRpm) return -c * rho * u * u * D * D;
	const R n = rpm / 60.0;
	const R J = u / (n * D);
	const double last = prop.ct[prop.ct.size() - 2];
	if (J.v <= last) return 0.0;
	const R limit = minf(R(kCtFloor), -c * J * J); // Propulsion.locked_coefficient
	const R ct = J.v >= (R(kLockedJMultiple) * last).v ? minf(limit, prop.ct.back()) : prop_coefficient(prop.ct, J, limit);
	return (ct - prop_coefficient(prop.ct, J, kCtFloor)) * rho * n * n * pow_(D, 4.0);
}

inline void prop_add_stopped_drag(R *loads, const R *v_air, R rpm, const PropModel &prop, R rho) {
	const R force = prop_stopped_drag(v_air, rpm, prop, rho);
	if (force == 0.0) return;
	const R a0 = prop.has_axis ? prop.axis[0] : R(1.0);
	const R a1 = prop.has_axis ? prop.axis[1] : R(0.0);
	const R a2 = prop.has_axis ? prop.axis[2] : R(0.0);
	const R at0 = -prop.offset[0];
	const R at1 = prop.offset[1];
	const R at2 = -prop.offset[2];
	const R f0 = a0 * force;
	const R f1 = a1 * force;
	const R f2 = a2 * force;
	loads[0] = loads[0] + f0;
	loads[1] = loads[1] + f1;
	loads[2] = loads[2] + f2;
	loads[3] = loads[3] + (at1 * f2 - at2 * f1);
	loads[4] = loads[4] + (at2 * f0 - at0 * f2);
	loads[5] = loads[5] + (at0 * f1 - at1 * f0);
}

// dynamics.gd rotor_momentum for a non-turbine propeller.
inline std::array<R, 3> prop_rotor_momentum(const PropModel &prop, R rpm) {
	const R h = prop.rotor_inertia * rpm * kTauConstant / 60.0;
	if (prop.has_axis) {
		return {prop.axis[0] * h, prop.axis[1] * h, prop.axis[2] * h};
	}
	return {h, 0.0, 0.0};
}

} // namespace nk
