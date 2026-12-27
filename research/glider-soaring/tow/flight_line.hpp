// SG-08/10. One instantaneous massless line between two same-stage flight states.
// Both aircraft retain their own mass, inertia, propulsion and integration laws.
#pragma once

#include <algorithm>
#include <array>

#include "../../native-kernel/src/nk_hull.hpp" // q_rotate3
#include "../../native-kernel/src/nk_tick.hpp"

namespace tow {
using nk::R;
using Vec = std::array<R, 3>;
using Loads = std::array<R, 6>;
constexpr int tug = 0, glider = 1;

inline Vec add(const Vec &x, const Vec &y) { return {x[0]+y[0], x[1]+y[1], x[2]+y[2]}; }
inline Vec sub(const Vec &x, const Vec &y) { return {x[0]-y[0], x[1]-y[1], x[2]-y[2]}; }
inline Vec scale(const Vec &x, R a) { return {x[0]*a, x[1]*a, x[2]*a}; }
inline R dot(const Vec &x, const Vec &y) { return x[0]*y[0] + x[1]*y[1] + x[2]*y[2]; }
inline Vec cross(const Vec &x, const Vec &y) {
	return {x[1]*y[2]-x[2]*y[1], x[2]*y[0]-x[0]*y[2], x[0]*y[1]-x[1]*y[0]};
}
inline Vec xyz(const R *p) { return {p[0], p[1], p[2]}; }

inline R q_norm(const R *q) {
	return nk::sqrt_(q[0]*q[0] + q[1]*q[1] + q[2]*q[2] + q[3]*q[3]);
}

struct Hook {
	std::array<R, 4> q;
	Vec position, velocity;
};

struct Line {
	Hook hooks[2];
	Loads loads[2]{};
	R distance = 0, extension = 0, rate = 0, tension = 0, stored = 0;
};

// Inputs use the kernel's 13-value body layout, FRD hook arms in metres from
// each CG, and SI spring/damper coefficients. Hooks are in NED, loads in FRD.
// An invalid trial rejects the entire stage. Use output only on success.
inline bool evaluate_line(const R *tug_body, const R *glider_body, const Vec &tug_arm,
		const Vec &glider_arm, R length, R stiffness, R damping, bool attached, Line &line) {
	if (!nk::is_finite(length) || !nk::is_finite(stiffness) || !nk::is_finite(damping) ||
			length <= 0 || stiffness < 0 || damping < 0) return false;
	line = Line{};
	for (int i : {tug, glider}) {
		const R *s = i == tug ? tug_body : glider_body;
		if (!nk::tick_body_valid(s)) return false;
		Hook &h = line.hooks[i];
		const R norm = q_norm(s + 6);
		for (int j = 0; j < 4; ++j) h.q[j] = s[6+j] / norm;
		const Vec &arm = i == tug ? tug_arm : glider_arm;
		const Vec velocity = add(xyz(s+3), cross(xyz(s+10), arm));
		h.position = add(xyz(s), nk::q_rotate3(h.q.data(), arm.data()));
		h.velocity = nk::q_rotate3(h.q.data(), velocity.data());
		if (!nk::tick_finite(h.position.data(), 3) || !nk::tick_finite(h.velocity.data(), 3)) return false;
	}
	const Vec delta = sub(line.hooks[tug].position, line.hooks[glider].position);
	line.distance = nk::sqrt_(dot(delta, delta));
	if (!nk::is_finite(line.distance)) return false;
	line.extension = line.distance - length;
	const Vec axis = line.distance > 0.0 ? scale(delta, 1.0 / line.distance) : Vec{};
	line.rate = dot(axis, sub(line.hooks[tug].velocity, line.hooks[glider].velocity));
	if (!nk::is_finite(line.rate)) return false;
	if (attached && line.extension > 0.0) {
		const R raw = stiffness * line.extension + damping * line.rate;
		line.stored = 0.5 * stiffness * line.extension * line.extension;
		if (!nk::is_finite(raw) || !nk::is_finite(line.stored)) return false;
		line.tension = std::max(R(0), raw);
	}
	for (int i : {tug, glider}) {
		const Vec &arm = i == tug ? tug_arm : glider_arm;
		const auto &q = line.hooks[i].q;
		const R inverse[] = {q[0], -q[1], -q[2], -q[3]};
		const Vec world = scale(axis, i == tug ? -line.tension : line.tension);
		const Vec force = nk::q_rotate3(inverse, world.data());
		const Vec moment = cross(arm, force);
		line.loads[i] = {force[0], force[1], force[2], moment[0], moment[1], moment[2]};
		if (!nk::tick_finite(line.loads[i].data(), 6)) return false;
	}
	return true;
}

} // namespace tow
