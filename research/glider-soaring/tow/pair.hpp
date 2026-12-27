// SG-07/08 M2a. Contact-free analytical fixtures. One 26-scalar RK trial per stage.
#pragma once

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>

#include "../../native-kernel/src/nk_hull.hpp" // q_rotate3
#include "../../native-kernel/src/nk_tick.hpp"

namespace tow {
using nk::R;
using Vec = std::array<R, 3>;
using State = std::array<R, 26>;
using Loads = std::array<R, 6>;
constexpr int tug = 0, glider = 1;
constexpr int64_t max_id = (int64_t{1} << 53) - 1;
constexpr char layout[] = "sg-tow-tg-13x2-v1";

struct Actor {
	double mass = 1.0;
	Vec inertia{1, 1, 1}; // Principal axes at the CG, kg m².
	Vec hook{}; // Body metres from the CG.
};

struct Fixture {
	Actor actors[2];
	double length = 10, stiffness = 100, damping = 0;
	int refinement = 1;
	double dt() const { return 1.0 / (240.0 * refinement); }
};

inline Vec add(const Vec &x, const Vec &y) { return {x[0]+y[0], x[1]+y[1], x[2]+y[2]}; }
inline Vec sub(const Vec &x, const Vec &y) { return {x[0]-y[0], x[1]-y[1], x[2]-y[2]}; }
inline Vec scale(const Vec &x, R a) { return {x[0]*a, x[1]*a, x[2]*a}; }
inline R dot(const Vec &x, const Vec &y) { return x[0]*y[0] + x[1]*y[1] + x[2]*y[2]; }
inline Vec cross(const Vec &x, const Vec &y) {
	return {x[1]*y[2]-x[2]*y[1], x[2]*y[0]-x[0]*y[2], x[0]*y[1]-x[1]*y[0]};
}
inline Vec xyz(const R *p) { return {p[0], p[1], p[2]}; }

// Conservative screening for these synthetic fixtures only. Offset hooks also
// excite rotation, bounded by |r|² / min(J) per body for any line direction.
inline bool admissible(const Fixture &f) {
	if (f.refinement != 1 && f.refinement != 2 && f.refinement != 4 && f.refinement != 8) return false;
	if (!(f.length > 0 && std::isfinite(f.length) && f.stiffness >= 0 && f.damping >= 0)) return false;
	double inverse_mass = 0;
	for (const auto &a : f.actors) {
		if (!(a.mass > 0 && std::isfinite(a.mass)) || !nk::tick_finite(a.inertia.data(), 3)) return false;
		const double minimum = *std::min_element(a.inertia.begin(), a.inertia.end());
		if (!(minimum > 0 && std::isfinite(1.0 / minimum))) return false;
		inverse_mass += 1.0 / a.mass + dot(a.hook, a.hook) / minimum;
	}
	return f.dt() * std::sqrt(f.stiffness * inverse_mass) <= 0.125 &&
		f.dt() * f.damping * inverse_mass <= 0.125;
}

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
	R extension = 0, rate = 0, tension = 0, stored = 0;
};

// Use a unit rotation and its transpose for both hook kinematics and wrenches.
// Keep the original joint RK stage intact for the native rigid-body derivatives.
inline bool evaluate(const Fixture &f, const R *trial, bool attached, Line &line, R *derivative) {
	line = Line{};
	for (int i : {tug, glider}) {
		const R *s = trial + 13*i;
		if (!nk::tick_body_valid(s)) return false;
		Hook &h = line.hooks[i];
		const R norm = q_norm(s + 6);
		for (int j = 0; j < 4; ++j) h.q[j] = s[6+j] / norm;
		const Vec &arm = f.actors[i].hook;
		const Vec velocity = add(xyz(s+3), cross(xyz(s+10), arm));
		h.position = add(xyz(s), nk::q_rotate3(h.q.data(), arm.data()));
		h.velocity = nk::q_rotate3(h.q.data(), velocity.data());
		if (!nk::tick_finite(h.position.data(), 3) || !nk::tick_finite(h.velocity.data(), 3)) return false;
	}
	const Vec delta = sub(line.hooks[tug].position, line.hooks[glider].position);
	const R distance = nk::sqrt_(dot(delta, delta));
	if (!nk::is_finite(distance)) return false;
	line.extension = distance - f.length;
	const Vec axis = distance > 0.0 ? scale(delta, 1.0 / distance) : Vec{};
	line.rate = dot(axis, sub(line.hooks[tug].velocity, line.hooks[glider].velocity));
	if (!nk::is_finite(line.rate)) return false;
	if (attached && line.extension > 0.0) {
		const R raw = f.stiffness * line.extension + f.damping * line.rate;
		line.stored = 0.5 * f.stiffness * line.extension * line.extension;
		if (!nk::is_finite(raw) || !nk::is_finite(line.stored)) return false;
		line.tension = std::max(R(0), raw);
	}
	for (int i : {tug, glider}) {
		const auto &a = f.actors[i];
		const auto &q = line.hooks[i].q;
		const R inverse[] = {q[0], -q[1], -q[2], -q[3]};
		const Vec world = scale(axis, i == tug ? -line.tension : line.tension);
		const Vec force = nk::q_rotate3(inverse, world.data());
		const Vec moment = cross(a.hook, force);
		line.loads[i] = {force[0], force[1], force[2], moment[0], moment[1], moment[2]};
		const auto &j = a.inertia;
		const Loads inertia{j[0], j[1], j[2]}, inv{1.0 / j[0], 1.0 / j[1], 1.0 / j[2]};
		nk::tick_rb_derivative(trial + i*13, a.mass, inertia.data(), inv.data(), line.loads[i].data(),
			0.0, nullptr, derivative + i*13);
	}
	return nk::tick_finite(derivative, 26);
}

struct Frame {
	State bodies;
	int64_t generation = 0, tick = 0;
	int64_t sequence = 0, released_at = -1; // Left boundary. No request has sequence zero.
	double departed_energy = 0;
	bool attached() const { return released_at < 0; }
};

// One fixed source and action, glider release. Inputs come from an external timed tape.
struct Input { double generation, release_sequence; };
enum class Result { Rejected, Committed, AcceptedFault, Held };
enum class Phase { Sample, K1, K2, K3, K4, Endpoint };
struct Checks {
	bool valid(Phase, int, const R *) const { return true; }
	bool publish(Frame) const { return true; }
};

class Pair {
	const Fixture fixture;
	Frame current{};
	nk::TickRk4Scratch scratch;
	bool busy = false, held = true;

	bool valid_endpoint(const Frame &frame) const {
		for (int offset : {0, 13}) {
			const R *s = frame.bodies.data() + offset;
			if (!nk::tick_body_valid(s) || std::abs(q_norm(s+6) - 1.0) > 1e-12) return false;
		}
		Line line;
		State derivative;
		return evaluate(fixture, frame.bodies.data(), frame.attached(), line, derivative.data());
	}

public:
	// Opaque checkpoint. Restores are restricted to this immutable fixture and generation.
	class Checkpoint {
		friend class Pair;
		const Pair *owner;
		Frame frame;
		explicit Checkpoint(const Pair *p) : owner(p), frame(p->current) {}
	};
	explicit Pair(const Fixture &f) : fixture(f) { scratch.size(26); }
	Pair(const Pair &) = delete;
	Frame frame() const { return current; }
	Checkpoint checkpoint() const { return Checkpoint(this); }
	bool reset(State initial, int64_t generation) {
		if (busy || generation <= current.generation || generation > max_id || !admissible(fixture)) return false;
		for (int offset : {0, 13}) {
			R *s = initial.data() + offset;
			if (!nk::tick_body_valid(s)) return false;
			const R norm = q_norm(s+6);
			for (int j = 6; j < 10; ++j) s[j] = s[j] / norm;
		}
		Frame next{initial, generation};
		if (!valid_endpoint(next)) return false;
		current = next;
		held = false;
		return true;
	}
	// The enclosing tape validates the immutable fixture identity separately.
	// Installing into an unused owner cannot rewind a running session.
	bool start_from(const Frame &saved) {
		if (busy || current.generation || !admissible(fixture) ||
				saved.generation < 1 || saved.generation > max_id || saved.tick < 0 || saved.tick > max_id ||
				saved.sequence < 0 || saved.sequence > max_id || saved.released_at < -1 ||
				saved.released_at >= saved.tick || (saved.sequence == 0) != saved.attached() ||
				!(saved.departed_energy >= 0 && std::isfinite(saved.departed_energy)) ||
				(saved.attached() && saved.departed_energy != 0) || !valid_endpoint(saved)) return false;
		current = saved;
		held = false;
		return true;
	}
	bool restore(const Checkpoint &saved) {
		if (busy || saved.owner != this || saved.frame.generation == 0 ||
				saved.frame.generation != current.generation || !valid_endpoint(saved.frame)) return false;
		current = saved.frame;
		held = false;
		return true;
	}

	template<class Observer = Checks>
	Result step(Input input, const Observer &observer = {}) {
		if (busy || held) return Result::Held;
		busy = held = true;
		struct Exit { bool &flag; ~Exit() { flag = false; } } guard{busy};
		Frame next = current;
		const double seq = input.release_sequence;
		if (input.generation != current.generation || current.tick == max_id ||
				!(seq >= 0 && seq <= max_id && std::floor(seq) == seq) ||
				(seq != 0 && seq < current.sequence)) return Result::Rejected;

		auto valid = [&](Phase phase, const R *s) {
			return observer.valid(phase, tug, s) && observer.valid(phase, glider, s+13);
		};
		if (!valid(Phase::Sample, current.bodies.data())) return Result::Rejected;
		if (seq > current.sequence) {
			next.sequence = static_cast<int64_t>(seq);
			if (current.attached()) {
				Line line;
				State derivative;
				if (!evaluate(fixture, current.bodies.data(), true, line, derivative.data())) return Result::Rejected;
				next.departed_energy = line.stored;
				next.released_at = current.tick;
			}
		}
		int stage = 0;
		auto rhs = [&](const R *trial, R, R *rate) {
			constexpr Phase phases[] = {Phase::K1, Phase::K2, Phase::K3, Phase::K4};
			Line line;
			return valid(phases[stage++], trial) && evaluate(fixture, trial, next.attached(), line, rate);
		};
		R *out = next.bodies.data();
		if (nk::tick_rk4_step_at(current.bodies.data(), 26, current.tick * fixture.dt(), fixture.dt(),
				rhs, nullptr, out, scratch) != nk::TickStatus::Ok) return Result::Rejected;
		// nk_tick projects the primary at the accepted RK endpoint.
		if (!nk::tick_body_valid(out+13)) return Result::Rejected;
		const R norm = q_norm(out+19);
		for (int j = 19; j < 23; ++j) out[j] = out[j] / norm;
		++next.tick;
		if (!valid_endpoint(next) || !valid(Phase::Endpoint, out)) return Result::Rejected;
		current = next;
		held = !observer.publish(Frame(next));
		return held ? Result::AcceptedFault : Result::Committed;
	}
};
} // namespace tow
