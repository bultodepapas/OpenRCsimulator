// ONE-4d feasibility binding for the stock Stik. One owner, no engine or renderer.
#pragma once

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <numbers>
#include <optional>
#include <stdexcept>
#include <string_view>

#include "nk_tick.hpp"
#include "nk_stage.hpp"
#include "nk_pre_step.hpp"
#include "nk_substeps.hpp"
#include "soft.hpp"

namespace stik {

using Inputs = std::array<double, 4>; // Roll, pitch, yaw, absolute throttle.
enum class Launch { north, east, west, club };
enum class Step { accepted, invalid_input, held, low_altitude, hull_contact, gear_limit, fault };
using Body = std::array<double, 13>;
using Aux = std::array<double, 14>;
using Angles = std::array<double, 4>;

// Match Commands.step_commands and FlightSession.flown_commands for
// the stock sport profile. Keep virtual sticks separate from the servos.
struct Keyboard {
	double rate{}, throttle_rate{}, elevator{}, rudder{}, aileron_expo{}, elevator_expo{}, rudder_expo{};

	Inputs sample(unsigned keys, Inputs &sticks) const {
		constexpr double dt = 1.0 / 240.0;
		auto axis = [keys](int shift) {
			return double((keys >> (shift+1)) & 1) - double((keys >> shift) & 1);
		};
		for (int i = 0; i < 3; ++i)
			sticks[i] += std::clamp(axis(2*i)-sticks[i], -rate*dt, rate*dt);
		sticks[3] = std::clamp(sticks[3] + axis(6)*throttle_rate*dt, 0., 1.);
		auto expo = [](double x, double e) { return (1.-e)*x + e*x*x*x; };
		return {expo(sticks[0], aileron_expo), expo(sticks[1], elevator_expo)*elevator,
			expo(sticks[2], rudder_expo)*rudder, sticks[3]};
	}
};

struct State {
	uint64_t tick = 0;
	Body previous{}, body{};
	Aux aux{};
	Inputs inputs{};
	std::array<double, 3> wheels{};
	std::array<double, 3> travel{};
	Step guard = Step::accepted;
	size_t point = 0;
	uint64_t strike_tick = 0;
	bool pending_strike = false;
	std::array<double, 6> loads{};
};

struct Installation {
	Keyboard keyboard;
	nk::StageModel stage;
	nk::PreStepModel pre;
	nk::SubstepPlan plan;
	double mass_kg{}, aileron{}, elevator{}, rudder{};
	std::array<double,3> model_cg{};
	std::array<nk::R,78> hull{};
	SoftRules rules;
	State initial;
	std::string_view weather_digest;
	nk::Vec3 mast_ned{};

	bool covers_tick(uint64_t tick) const {
		return !stage.spatial_weather || double(tick)*stage.dt <= stage.spatial.time_horizon_s;
	}

	Installation(Launch launch, bool soft, bool band = false) {
		auto &a = stage.aero;
		auto &gear = stage.ground.gear;
		gear.contacts.resize(3);
#include "stock.inc"
		if (launch == Launch::club) {
			if (!soft || band) throw std::invalid_argument("expected calm soft Club start");
#include "ground.inc"
		} else if (band) {
			if (!soft || launch == Launch::north)
				throw std::invalid_argument("expected soft east or west final");
			auto &w = stage.spatial;
#include "final.inc"
			stage.has_weather = stage.spatial_weather = w.has_band = true;
		}
		if (band || launch == Launch::club) {
			auto &table = stage.ground.surfaces;
			table.valid = nk::surface_table_is_valid(table.values);
			if (!table.valid || table.values.empty() || stage.hull.surfaces.empty() ||
					stage.hull.surfaces.size()%nk::kAirframeStride)
				throw std::runtime_error("invalid Club ground tables");
		}
		if (soft) {
			auto &h = stage.hull;
			if (h.stiffness.size() != hull.size()/3 || h.damping.size() != h.stiffness.size() ||
					!nk::tick_finite(h.stiffness.data(), 26) || !nk::tick_finite(h.damping.data(), 26) ||
					!nk::tick_finite(hull.data(), 78) || !(h.reach > 0.))
				throw std::runtime_error("invalid soft Stik hull");
			h.points.assign(hull.begin(), hull.end());
			h.present = stage.soft_hull = true;
		}
		initial.previous = initial.body;
		a.has_strip_alpha_zero = a.ground_effect = true;
		a.ge_downwash = true; // Conventional horizontal tail on this installation.
		a.horizontal.present = a.horizontal.free = a.vertical.present = true;
		gear.empty = false;
		stage.dt = 1.0 / 240.0;
		stage.layout.aux_size = initial.aux.size();
		stage.layout.anchor_count = stage.layout.wheel_count = initial.wheels.size();
		stage.layout.downwash = stage.layout.aux_size - 1;
		stage.layout.input_count = pre.input_count = initial.inputs.size();
		pre.ready = pre.rpm_lag_ready = true;
		plan.gear_mode = 1;
		plan.ready = true;
	}

	Angles surface_angles(const Aux &aux) const {
		return {aux[1] * aileron, -aux[1] * aileron, aux[2] * elevator, aux[3] * rudder};
	}

	nk::Deflections deflections(const Aux &aux) const {
		// ControlSurfaces conventional symmetric throws. Preserve degrees before conversion.
		constexpr auto radians = std::numbers::pi / 180.0;
		const auto d = surface_angles(aux);
		return {-(d[2] * radians), -(d[0] * radians), -(d[1] * radians), -(d[3] * radians)};
	}
};

class Airborne {
	static constexpr int size = 16; // Rigid body and three wheel rates.
	const Installation installation;
	const bool runway;
	nk::PreStepScratch pre_scratch;
	nk::StageScratch scratch;
	nk::TickRk4Scratch rk;
	nk::TickContext context;
	nk::StageResult joint;
	std::vector<double> aux;
	std::vector<nk::R> next;
	std::vector<nk::R> compression;
	State initial, current;
	std::optional<State> saved;
	bool paused = false;
	bool faulted = false;
	bool outside = false;

	bool clear_air(const nk::R *s) {
		outside = !runway && -s[2].v <= installation.stage.ground_effect_reach.v;
		return !outside;
	}

	// FlightSession's flat profile accepts the endpoint and guards it
	// before the next input. A hull strike takes priority over collapsed gear.
	bool contact(State &candidate, const nk::R *previous) {
		const auto &ground = installation.stage.ground;
		const auto *s = next.data();
		if (-s[2] <= ground.gear.reach + nk::max_height_validated(ground.surfaces)) {
			if (!nk::wheels_compressions(s, ground, compression) || compression.size() != 3 ||
					!nk::tick_finite(compression.data(), 3)) return false;
			for (size_t i = 0; i < 3; ++i) {
				candidate.travel[i] = std::max(0., compression[i].v);
				if (candidate.guard == Step::accepted && compression[i] > ground.gear.contacts[i].max_compression) {
					candidate.guard = Step::gear_limit;
					candidate.point = i;
				}
			}
		} else candidate.travel.fill(0);
		if (installation.stage.soft_hull) {
			const auto &rules = installation.rules;
			const int hit = rules.terminal(previous, s, installation.stage, installation.mass_kg);
			if (hit >= 0) {
				candidate.guard = Step::hull_contact;
				candidate.point = size_t(hit);
			}
			candidate.pending_strike = candidate.guard == Step::accepted && !candidate.strike_tick &&
				rules.strike(s, candidate.aux[0]);
			return true;
		}
		const auto r = nk::wheel_rotation(s);
		const auto &h = installation.hull;
		for (size_t i = 0; i < h.size(); i += 3) {
			const auto down = r[6]*h[i] + r[7]*h[i+1] + r[8]*h[i+2];
			if (s[2]+down >= 0.) {
				candidate.guard = Step::hull_contact;
				candidate.point = i/3;
				break;
			}
		}
		return true;
	}

	bool evaluate(const nk::R *s, nk::R time, nk::R *rate) {
		const auto &stage = installation.stage;
		if (!nk::tick_body_valid(s) || !nk::tick_finite(s, size) || !clear_air(s)) return false;
		nk::stage_evaluate(s, s + 13, 3, time, stage, context, joint, scratch);
		if (!joint.shaped || joint.has_body_derivative || joint.derivative.size() != 3 ||
				!nk::tick_finite(joint.loads.data(), 6) || !nk::tick_finite(joint.rotor.data(), 3)) return false;
		nk::tick_rb_derivative(s, installation.mass_kg, stage.inertia.data(), stage.inverse.data(),
			joint.loads.data(), stage.gravity, joint.rotor.data(), rate);
		std::copy(joint.derivative.begin(), joint.derivative.end(), rate + 13);
		return nk::tick_finite(rate, size);
	}

	bool advance(State &candidate) {
		const auto &stage = installation.stage;
		nk::PreStepInput incoming;
		incoming.aux = current.aux.data();
		incoming.aux_size = current.aux.size();
		incoming.inputs = candidate.inputs.data();
		incoming.input_size = candidate.inputs.size();
		incoming.state = current.body.data();
		incoming.state_size = current.body.size();
		incoming.continuous = current.wheels.data();
		incoming.continuous_size = current.wheels.size();
		incoming.dt = stage.dt;
		incoming.time_now = double(current.tick) * stage.dt;
		incoming.engine_running = !candidate.strike_tick;
		incoming.has_deflections = true;
		incoming.deflections = installation.deflections(current.aux);
		int64_t rng = 0;
		if (!nk::pre_step(stage, installation.pre, incoming, {std::exp, std::log, std::sin, std::cos},
				pre_scratch, aux, rng) || aux.size() != candidate.aux.size()) return false;
		std::copy(aux.begin(), aux.end(), candidate.aux.begin());
		context.aux.assign(aux.begin(), aux.end());
		if (!nk::tick_finite(context.aux.data(), stage.layout.aux_size)) return false;
		context.ready = true;
		context.time_now = incoming.time_now;
		context.deflections = installation.deflections(candidate.aux);
		std::array<nk::R, size> start{}, first{};
		std::copy(current.body.begin(), current.body.end(), start.begin());
		std::copy(current.wheels.begin(), current.wheels.end(), start.begin() + 13);
		const auto pieces = nk::substep_count(installation.plan, start.data(), size, aux.data(),
			stage.layout.aux_size, stage.dt, false, {});
		if (pieces != 1 || !evaluate(start.data(), context.time_now, first.data())) return false;
		std::copy(joint.loads.begin(), joint.loads.end(), candidate.loads.begin());
		auto derivative = [this](const nk::R *s, nk::R t, nk::R *out) { return evaluate(s, t, out); };
		if (nk::tick_rk4_step_at(start.data(), size, context.time_now, stage.dt, derivative, first.data(),
				next.data(), rk) != nk::TickStatus::Ok || !nk::tick_body_valid(next.data()) ||
				!nk::tick_finite(next.data(), size) || !clear_air(next.data())) return false;
		candidate.previous = current.body;
		std::copy_n(next.begin(), 13, candidate.body.begin());
		std::copy_n(next.begin() + 13, 3, candidate.wheels.begin());
		if (runway && !contact(candidate, start.data())) return false;
		candidate.tick++;
		return true;
	}

public:
	explicit Airborne(bool flat = false, Launch launch = Launch::north, bool soft = false, bool band = false)
		: installation(launch, soft, band), runway(flat || soft), next(size), initial(installation.initial) {
		rk.size(size);
		context.ground_anchors.resize(9);
		context.wheel_speeds.resize(3);
		context.ready = true;
		context.aux.assign(initial.aux.begin(), initial.aux.end());
		context.deflections = installation.deflections(initial.aux);
		std::array<nk::R, size> start{}, rate{};
		std::copy(initial.body.begin(), initial.body.end(), start.begin());
		if (!evaluate(start.data(), 0.0, rate.data()))
			throw std::runtime_error("invalid stock Stik launch");
		std::copy(joint.loads.begin(), joint.loads.end(), initial.loads.begin());
		if (launch == Launch::club) {
			// The first drawable precedes any step. Reuse the endpoint contact
			// owner at the solved pose without advancing the session clock.
			std::copy(start.begin(), start.end(), next.begin());
			if (!contact(initial, start.data()) || initial.guard != Step::accepted || initial.pending_strike ||
					*std::min_element(initial.travel.begin(), initial.travel.end()) <= 0.)
				throw std::runtime_error("invalid Club threshold contact");
		}
		current = initial;
	}
	Airborne(const Airborne &) = delete;
	State snapshot() const { return current; }
	const Installation& installed() const { return installation; }
	const Keyboard &keyboard() const { return installation.keyboard; }
	std::string_view weather_digest() const { return installation.weather_digest; }
	// The admitted v3 field is purely northward. Sample the accepted CG and
	// a fixed reference site, never a transient RK stage or the render clock.
	std::array<double,2> north_wind() const {
		auto at = [&](const nk::Vec3 &site) {
			const auto &stage = installation.stage;
			return nk::spatial_weather_wind(stage.spatial, site.data(), double(current.tick)*stage.dt)[0].v;
		};
		return {at({current.body[0],current.body[1],current.body[2]}), at(installation.mast_ned)};
	}
	Angles angles() const { return installation.surface_angles(current.aux); }
	auto model_cg() const { return installation.model_cg; }
	double radius(size_t index) const { return installation.stage.ground.gear.contacts[index].wheel_radius.v; }
	double steering() const {
		return -current.aux[3] * installation.stage.ground.gear.contacts[2].max_steering.v;
	}
	void save() { saved = current; }
	void pause(bool hold) { paused = hold; }
	bool is_paused() const { return paused; }
	bool can_redraw(bool impact) const { return paused && !faulted && (current.guard == Step::accepted || impact); }
	bool restore() {
		if (!saved) return false;
		current = *saved;
		faulted = false;
		paused = true;
		return true;
	}
	void reset() {
		faulted = paused = false;
		current = initial;
	}
	template<class PublishStrike>
	Step step(const Inputs &pilot, PublishStrike publish) {
		for (double v : pilot) if (!std::isfinite(v) || std::abs(v) > 1) return Step::invalid_input;
		if (pilot[3] < 0) return Step::invalid_input;
		if (faulted) return Step::fault;
		if (paused) return Step::held;
		if (current.guard != Step::accepted) return current.guard;
		// FlightSession commits this incident before the next integration.
		// Losing a candidate must never restart the engine or regrow the blades.
		if (current.pending_strike) {
			current.strike_tick = current.tick;
			current.pending_strike = false;
			publish();
		}
		auto candidate = current;
		for (int i = 0; i < 3; ++i)
			candidate.inputs[i] = std::clamp(pilot[i] + initial.inputs[i], -1.0, 1.0);
		candidate.inputs[3] = pilot[3];
		outside = false;
		if (current.tick >= (uint64_t{1} << 51) || !installation.covers_tick(current.tick+1) ||
				!advance(candidate)) {
			if (outside) return Step::low_altitude;
			faulted = paused = true;
			return Step::fault;
		}
		current = candidate;
		return Step::accepted;
	}
};

} // namespace stik
