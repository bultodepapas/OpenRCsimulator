// SPDX-License-Identifier: MIT
// Copyright (c) 2026 OpenRCsimulator contributors
#pragma once

#include "ground_vehicle_kernel.hpp"
#include <cstdint>

namespace openrc::ground_vehicle {

using BodyState = std::array<double, kStateSize>;

inline bool valid_attitude(const BodyState &s) {
	const auto q = quaternion(s);
	const double length = std::sqrt(q[0]*q[0] + q[1]*q[1] + q[2]*q[2] + q[3]*q[3]);
	return std::isfinite(length) && length > 1.0e-10;
}

// VehicleDynamics._derivative_core. Spatial maps normalize the stage quaternion.
// Its differential equation uses the raw value, including the scalar zero of omega.
inline BodyState body_rate(const BodyState &s, const EvalResult &loads) {
	const auto &a = loads.generalized_acceleration;
	const Vec3 velocity{s[3], s[4], s[5]};
	const Vec3 omega{s[10], s[11], s[12]};
	const auto q = quaternion(s);
	const auto position_rate = rotate(normalized(q), velocity);
	const auto velocity_rate = sub({a[0], a[1], a[2]}, cross(omega, velocity));
	BodyState rate{};
	for (std::size_t i = 0; i < 3; ++i) {
		rate[i] = position_rate[i];
		rate[3+i] = velocity_rate[i];
		rate[10+i] = a[3+i];
	}
	rate[6] = 0.5 * (q[0]*0.0 - q[1]*omega[0] - q[2]*omega[1] - q[3]*omega[2]);
	rate[7] = 0.5 * (q[0]*omega[0] + q[1]*0.0 + q[2]*omega[2] - q[3]*omega[1]);
	rate[8] = 0.5 * (q[0]*omega[1] - q[1]*omega[2] + q[2]*0.0 + q[3]*omega[0]);
	rate[9] = 0.5 * (q[0]*omega[2] + q[1]*omega[1] - q[2]*omega[0] + q[3]*0.0);
	for (std::size_t i = 0; i < kCornerCount; ++i) {
		rate[13+i] = s[17+i];
		rate[17+i] = a[6+i];
		rate[21+i] = a[10+i];
		rate[25+i] = s[21+i];
	}
	rate[29] = s[30];
	rate[30] = loads.steering_acceleration_rad_per_s2;
	return rate;
}

// Match integrator.gd operation order. The caller owns substep selection and
// publication. A failed stage must never expose a partially advanced state.
template <typename Derivative>
bool integrate_body(BodyState &state, double dt, std::int64_t substeps, const BodyState *first, Derivative derivative) {
	// Largest allowed tick (1/30 s) divided by the wet limit (1/480 s).
	if (!(dt > 0.0 && dt <= 1.0 / 30.0) || substeps < 1 || substeps > 16) return false;
	const double h = dt / substeps;
	for (int step = 0; step < substeps; ++step) {
		BodyState k1, k2, k3, k4;
		if (step == 0 && first) k1 = *first;
		else if (!derivative(state, k1)) return false;
		if (std::all_of(k1.begin(), k1.end(), [](double v) { return v == 0.0; })) return true;
		auto stage = [&](double scale, const BodyState &k, BodyState &out) {
			BodyState point;
			for (std::size_t i = 0; i < point.size(); ++i) point[i] = state[i] + scale * k[i];
			return finite(point) && valid_attitude(point) && derivative(point, out);
		};
		if (!stage(h / 2.0, k1, k2) || !stage(h / 2.0, k2, k3) || !stage(h, k3, k4)) return false;
		for (std::size_t i = 0; i < state.size(); ++i)
			state[i] += h / 6.0 * (k1[i] + 2.0 * k2[i] + 2.0 * k3[i] + k4[i]);
		if (!finite(state) || !valid_attitude(state)) return false;
		const auto q = normalized(quaternion(state));
		std::copy(q.begin(), q.end(), state.begin() + 6);
	}
	return true;
}

} // namespace openrc::ground_vehicle
