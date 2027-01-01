// NK-3: one joint RK stage for the fixed-wing "wheel" route, mirroring FlightSession._wheel_evaluate for an aircraft
// without wash pieces (rotor index 0): air_data (calm, non-spatial weather), Dynamics.loads_from_air (aero +
// untilted legacy propeller, no slipstream), _ground_up, _ground_evaluation (soft hull + GP-02 wheels, fixed gear,
// no glow/live mass) and rotor_momentum. The per-tick context (aux after pre_tick, inputs, the session's own
// deflections, sim time) is set once per tick by the caller; stage() then reads only packed scalars.
#pragma once

#include <array>
#include <memory>
#include <utility>
#include <vector>

#include "nk_aero.hpp"
#include "nk_hull.hpp"
#include "nk_prop.hpp"
#include "nk_wheels.hpp"
#include "nk_weather.hpp"
#include "nk_spatial_weather.hpp"
#include "nk_wake_spatial_flow.hpp"
#include "nk_wake_spatial_aero.hpp"
#include "nk_electric_stage.hpp"
#include "nk_electric_coupling.hpp"
#include "nk_retractable.hpp"
#include "nk_liquid_stage.hpp"
#include "nk_prescribed_stage.hpp"
#include "nk_legacy_ground.hpp"
#include "nk_floats.hpp"
#include "nk_glow_stage.hpp"

namespace nk {

struct StageLayout {
	int aux_size = 0;
	int rpm = 0;          // FlightSession.AUX_RPM
	int servo = 1;        // FlightSession.AUX_SERVO (steer = aux[servo + 2])
	int anchors = 4;      // FlightSession.AUX_ANCHORS
	int anchor_count = 0;
	int downwash = -1;    // downwash_index()
	int wheel_count = 0;
	int rotor_index = 0;  // _rotor_index(): continuous wash pieces before the wheels (0 here)
	int wheel_index = 0;  // wheel_index()
	int brake_input = -1; // wheel_brake_input_index()
	int input_count = 0;
	int turbulence = -1;
	int battery_size = 0;
	int gear_aux = -1;
	int liquid_index = -1;
};

struct StageModel {
	AeroModel aero;
	PropModel prop;
	GroundContext ground;
	RetractableModel retraction;
	HullPrepared hull;
	bool soft_hull = false;
	StageLayout layout;
	R density = 0.0;            // weather.air_density(): uniform field, no vertical column
	R ground_effect_reach = 0.0; // FlightSession._ground_effect_reach
	R rc_relief_min = 0.0; // FlightSession.RC_RELIEF_MIN_M, read only with a circuit (ground.track)
	bool has_weather = false;
	WeatherModel weather;
	bool spatial_weather = false;
	SpatialWeather spatial;
	std::shared_ptr<const SpatialWeather> spatial_identity;
	WakeModel wake;
	bool propulsion_absent = false; // SG-01 gearless, body-only installation
	bool electric = false;
	LiquidStageModel liquid;
	PrescribedModel prescribed;
	GlowStageModel glow;
	FloatModel floats; // FloatplaneSession, prepare_floats after the stage
	R gravity = 0.0;
	ElectricPreparedSource electric_source;
	std::array<R, 6> inertia{}, inverse{};
	R dt = 0.0;
};

struct TickContext {
	bool ready = false;
	std::vector<R> aux;
	R brake = 0.0;
	Deflections deflections;
	R time_now = 0.0;
	bool power_ready = false, power_enabled = false;
	bool injected_cut = false;
	R throttle = 0.0;
	GroundContext posed_ground;
	bool capture_preview = false;
	std::array<R, 13> preview_body{};
	std::vector<R> preview_values;
	// FlightSession.set_carried_load: a world force at a body point, held until it is set again.
	bool carried = false;
	std::array<R, 3> carried_force{}, carried_arm{};
	// Allocated for the validated gear layout at preparation, then reused for
	// every stage of the session. A kernel instance has one tick owner.
	mutable std::vector<double> ground_anchors;
	mutable std::vector<double> wheel_speeds;
};

struct StageResult {
	bool shaped = false; // false: the reference returns {} (kernel rejects the stage)
	std::array<R, 6> loads{};
	std::vector<R> derivative;
	std::array<R, 3> rotor{};
	bool has_body_derivative = false;
	std::array<R, 13> body_derivative{};
	bool has_preview = false, preview_spatial = false;
	Air preview_air;
	R preview_time = 0.0, preview_rho = 0.0;
	SpatialFlowResult preview_flow;
	SpatialPointContext preview_point;
	std::array<R, 6> pre_reaction{};
	std::vector<R> preview_wheel_rates;
	bool has_preview_source_off = false; // NK-5b: liquid gas preview's finite source-off shaft rate
	R preview_source_off_rpm_rate = 0.0;
	R glow_firing_fraction = kNan; // NK-6b: the glow lifecycle point's firing fraction
};

// NK-13: a fresh result in place: every field as `StageResult()` sets it, the vectors emptied but keeping their storage.
inline void stage_result_clear(StageResult &r) {
	std::vector<R> derivative = std::move(r.derivative), wheel_rates = std::move(r.preview_wheel_rates);
	derivative.clear();
	wheel_rates.clear();
	r = StageResult();
	r.derivative = std::move(derivative);
	r.preview_wheel_rates = std::move(wheel_rates);
}

// NK-13: storage one stage evaluation reuses, owned by the kernel instance beside its prepared stage. It carries
// nothing from one evaluation to the next: each use clears or assigns it first. An evaluation never nests in another
// (no callback runs inside stage_evaluate), so one instance serves every caller of that kernel.
struct StageScratch {
	std::vector<R> rates;       // the wheel rates of stage_ground
	std::vector<R> wheel_loads; // wheels_evaluate's loads
	std::vector<R> legacy;      // legacy_ground_loads' loads
	GlowStageResult glow;       // glow_stage_finish's result
	LiquidStageResult liquid;   // liquid_stage_finish's result
	ElectricStagePoint source;  // the electric source point
	PackEcmPoint pack;          // the pack point behind it
	std::vector<R> ge;          // aero_loads' ground-effect factors
	HullScratch hull;           // the soft hull's samples and live-hull copy
	std::vector<char> wet_cells; // float cells over water beside the shore
	std::vector<R> overflow;    // liquid_trial_properties' amounts beyond 16 resources
};

// A callback into immutable native weather only. Its context is local to one RK stage (the tick's aux) or to one
// pre-step air sample (NK-5g: the incoming aux, as FlightSession.air_data reads sim.aux before the tick installs).
struct StageWindContext {
	const StageModel *model;
	const TickContext *tick;
	const std::vector<R> *aux = nullptr; // overrides tick->aux when set
};

inline bool stage_wind_sample(void *opaque, const R *position, R time, R *wind) {
	const auto &context = *static_cast<const StageWindContext *>(opaque);
	const StageModel &m = *context.model;
	const std::vector<R> &aux = context.aux != nullptr ? *context.aux : context.tick->aux;
	const auto sample = m.spatial_weather ? spatial_weather_wind(m.spatial, position, time) :
		weather_wind(m.weather, position, time, aux, m.layout.turbulence, m.dt);
	for (int i = 0; i < 3; ++i) wind[i] = sample[i];
	return spatial_flow_finite3(wind);
}

// FlightSession._ground_up.
inline R stage_ground_up(const R *s, const StageModel &m) {
	if (m.ground_effect_reach.v <= 0.0) {
		return kNan;
	}
	if ((-s[2]).v >= (m.ground_effect_reach + (max_height_validated(m.ground.surfaces) +
			rc_track_max_height(m.ground.track))).v) {
		return kNan;
	}
	static const LakeTerrain kNoLake;
	const R up = ground_sample(s[0], s[1], m.ground.surfaces, kNoLake, m.ground.track).terrain[0];
	if (!m.floats.present || !is_finite(up)) return up;
	// FloatplaneSession._ground_up: the air cushion stands on the water.
	return lerpf(up, -m.ground.lake.water_level_down, lake_blend_fraction(m.ground.lake, s[0], s[1]));
}

// FlightSession._ground_evaluation for fixed gear: false = {ok: false}.
inline bool stage_ground(const R *s, const StageModel &m, const TickContext &ctx, const R *values, int value_count,
		std::array<R, 6> &loads, bool &has_loads, std::vector<R> &rates, StageScratch &scratch,
		const Air *air = nullptr, SpatialPointContext *point = nullptr, R rho = 0.0,
		const LiquidMassProperties *live = nullptr) {
	const StageLayout &L = m.layout;
	const GroundContext &ground = m.retraction.enabled ? ctx.posed_ground : m.ground;
	const R steer = ctx.aux[L.servo + 2];
	const R brake = ctx.brake;
	// Prepared storage covers both legacy contacts and rotating wheel profiles.
	std::vector<double> &anchors = ctx.ground_anchors;
	if (anchors.size() != static_cast<size_t>(L.anchor_count) * 3 ||
			ctx.wheel_speeds.size() != static_cast<size_t>(L.wheel_count)) return false;
	const int anchor_values = static_cast<int>(anchors.size());
	for (int i = 0; i < anchor_values; ++i) anchors[static_cast<size_t>(i)] = ctx.aux[L.anchors + i].v;
	std::array<R, 6> hull{};
	bool has_hull = false;
	if (m.soft_hull) {
		if (live != nullptr) {
			if (!m.hull.present) return false;
			// FlightSession avoids live contact evaluation entirely above geometry reach.
			if (-s[2] <= m.hull.reach) {
				const auto sampled = hull_loads_at_properties(s, m.hull, *live, nullptr, &scratch.hull);
				if (!sampled.ok) return false;
				has_hull = sampled.touched;
				hull = sampled.loads;
			}
		} else {
			has_hull = hull_loads(s, m.hull, hull, nullptr, &scratch.hull);
		}
		if (has_hull) {
			for (const R &value : hull) {
				if (!is_finite(value)) {
					return false;
				}
			}
		}
	}
	if (m.retraction.enabled) {
		if (air == nullptr || L.gear_aux < 0) return false;
		const R extension = ctx.aux[L.gear_aux];
		R delta[3];
		const R *delta_ptr = nullptr;
		if (point != nullptr && extension > 0.0) {
			if (!spatial_point_delta(point, m.retraction.drag_center.data(), delta)) return false;
			delta_ptr = delta;
		}
		const RetractableDrag drag = retractable_drag(s, air->v, m.retraction, extension, rho, delta_ptr, delta_ptr ? 3 : 0);
		if (!drag.empty()) {
			if (drag.size() != 6) return false;
			for (int i = 0; i < 6; ++i) {
				if (!is_finite(drag[i])) return false;
				hull[i] = has_hull ? hull[i] + drag[i] : drag[i];
			}
			has_hull = true;
		}
	}
	if (ctx.carried) {
		const R inverse[4] = {s[6], -s[7], -s[8], -s[9]};
		const std::array<R, 3> f = q_rotate3(inverse, ctx.carried_force.data());
		const std::array<R, 3> &arm = ctx.carried_arm;
		const R load[6] = {f[0], f[1], f[2], arm[1] * f[2] - arm[2] * f[1], arm[2] * f[0] - arm[0] * f[2],
			arm[0] * f[1] - arm[1] * f[0]};
		for (int i = 0; i < 6; ++i) {
			if (!is_finite(load[i])) return false;
#ifdef NK_MUTATION
			hull[i] = has_hull ? load[i] * (1.0 + 1.0e-15) + hull[i] : load[i] * (1.0 + 1.0e-15); // negative control
#else
			hull[i] = has_hull ? hull[i] + load[i] : load[i];
#endif
		}
		has_hull = true;
	}
	if (m.floats.present) {
		std::array<R, 6> load{};
		float_loads(s, m.floats, m.ground.lake, rho, -ctx.deflections.rudder, load, scratch.wet_cells);
		for (int i = 0; i < 6; ++i) {
			if (!is_finite(load[i])) return false;
			hull[i] = has_hull ? hull[i] + load[i] : load[i];
		}
		has_hull = true;
	}
	if (L.wheel_count == 0) {
		if (value_count != L.wheel_index) return false;
		std::vector<R> &legacy = scratch.legacy; // legacy_ground_loads clears it first
		if (!legacy_ground_loads(s, ground, steer, anchors.data(), anchor_values, legacy) ||
				(!legacy.empty() && legacy.size() != 6)) return false;
		has_loads = !legacy.empty() || has_hull;
		for (int i = 0; i < 6 && has_loads; ++i) {
			loads[i] = legacy.empty() ? hull[i] : (has_hull ? legacy[i] + hull[i] : legacy[i]);
		}
		rates.clear();
		return true;
	}
	if (value_count != L.wheel_index + L.wheel_count) {
		return false;
	}
	std::vector<double> &speeds = ctx.wheel_speeds;
	for (int i = 0; i < L.wheel_count; ++i) {
		speeds[i] = values[L.wheel_index + i].v;
		if (!std::isfinite(speeds[i])) {
			return false;
		}
	}
	std::vector<R> &wheel_loads = scratch.wheel_loads; // wheels_evaluate clears it first
	wheels_evaluate(s, ground, steer, anchors.data(), anchor_values, speeds.data(), L.wheel_count, brake, wheel_loads, rates);
	if ((!wheel_loads.empty() && wheel_loads.size() != 6) || static_cast<int>(rates.size()) != L.wheel_count) {
		return false;
	}
	for (const R &value : wheel_loads) {
		if (!is_finite(value)) {
			return false;
		}
	}
	for (const R &value : rates) {
		if (!is_finite(value)) {
			return false;
		}
	}
	// _add_loads(wheels, hull)
	if (!has_hull) {
		has_loads = !wheel_loads.empty();
		for (int i = 0; i < 6 && has_loads; ++i) {
			loads[i] = wheel_loads[i];
		}
	} else if (wheel_loads.empty()) {
		has_loads = true;
		loads = hull;
	} else {
		has_loads = true;
		for (int i = 0; i < 6; ++i) {
			loads[i] = wheel_loads[i] + hull[i];
		}
	}
	return true;
}

// FlightSession._wheel_evaluate, into `out` (NK-13: the caller's result is reused, never returned by value).
inline void stage_evaluate(const R *s, const R *values, int value_count, R stage_time, const StageModel &m,
		const TickContext &ctx, StageResult &out, StageScratch &scratch) {
	stage_result_clear(out);
	const StageLayout &L = m.layout;
	const int expected = L.rotor_index;
	if (value_count != L.wheel_index + L.wheel_count + (m.liquid.ready ? 2 : 0) || !ctx.ready ||
			((m.electric || m.liquid.ready || m.glow.ready || m.prescribed.ready()) && !ctx.power_ready)) {
		return;
	}
	const LiquidStageLayout liquid_layout{L.rotor_index, L.wheel_index, L.wheel_count};
	const auto liquid_trial = m.liquid.ready ? liquid_trial_properties(m.liquid, liquid_layout, values, value_count, ctx.power_enabled,
		scratch.overflow) : LiquidStageTrial{};
	if (m.liquid.ready && !liquid_trial.ok) return;
	const bool turbine = (m.liquid.ready && !m.liquid.gas) || m.prescribed.is_turbine();
	const bool prescribed_joint = m.prescribed.coupled() || m.prescribed.continuous_turbine();
	const LiquidTurbine &turbine_model = m.liquid.ready ? m.liquid.turbine : m.prescribed.turbine;
	const std::vector<R> &a = ctx.aux;
	const R trial_rpm = (m.electric || m.liquid.ready || m.glow.ready || prescribed_joint) ? values[L.rotor_index] : a[L.rpm];
	if (m.electric && !is_finite(trial_rpm)) return;
	const R rpm = (m.electric || m.glow.ready) ? maxf(0.0, trial_rpm) : trial_rpm;
	const int lag = L.downwash;
	const R downwash_cl = lag >= 0 && lag < static_cast<int>(a.size()) ? a[lag] : R(kNan);
	// Each trial pose/time samples its own atmosphere and point flow; no sampled endpoint reuse.
	const R at = is_nan(stage_time) ? ctx.time_now : stage_time;
	std::array<R, 3> wind{0.0, 0.0, 0.0};
	if (m.has_weather) {
		wind = weather_wind(m.weather, s, at, ctx.aux, L.turbulence, m.dt);
	} else if (!is_finite(s[0]) || !is_finite(s[1]) || !is_finite(s[2]) || !is_finite(at) || at.v < 0.0) {
		wind = {kNan, kNan, kNan};
	}
	const WeatherAir atmosphere = weather_air(m.weather, s[2]);
	const R rho = m.has_weather ? atmosphere.density : m.density;
	Air air = air_compute(s, wind.data(), rho);
	StageWindContext wind_context{&m, &ctx};
	SpatialPointContext point_context;
	SpatialFlowResult spatial_flow;
	if (m.spatial_weather) {
		const SpatialWindProvider provider{stage_wind_sample, &wind_context};
		spatial_flow = spatial_flow_sample(s, m.aero, m.prop.offset, provider, at, rho, point_context, m.propulsion_absent);
		if (spatial_flow.ok) {
			air = spatial_flow.air;
		} else {
			// FlightSession.air_data's rejected point field becomes invalid datum air, not calm flow.
			const R invalid_wind[3] = {kNan, kNan, kNan};
			air = air_compute(s, invalid_wind, rho);
		}
	}
	const R ground_up = stage_ground_up(s, m);
	// Dynamics.loads_from_air: Aero.loads, then the propeller at its stage inflow.
	Loads aero;
	bool aero_valid = true;
	if (m.spatial_weather && spatial_flow.ok) {
		const auto evaluated = spatial_aero_loads(s, air, ctx.deflections, m.aero, rho, spatial_flow.aero_deltas.data(),
			spatial_flow.aero_deltas.size(), downwash_cl, ground_up, true);
		aero_valid = evaluated.ok;
		aero = evaluated.loads;
	} else {
		aero = aero_loads(s, air, ctx.deflections, m.aero, rho, downwash_cl, ground_up, scratch.ge);
	}
	std::array<R, 6> total;
	const R *explicit_air = m.spatial_weather && spatial_flow.ok ? spatial_flow.propulsion_air.data() : nullptr;
	const PropAir prop_air = m.propulsion_absent ? PropAir{} : turbine ? liquid_turbine_stage_air_velocity(s, air.v, turbine_model, explicit_air) :
		prop_stage_air_velocity(s, air.v, m.prop, m.electric || m.glow.ready, explicit_air);
	if ((m.electric || m.liquid.ready || m.glow.ready || prescribed_joint) && !prop_air.ok) return;
	const auto turbine_point = (m.liquid.ready && turbine) ? liquid_turbine_stage(prop_air.velocity.data(), rpm, ctx.throttle,
		m.liquid.turbine, rho, liquid_trial.running) : LiquidTurbineStage{};
	const auto prescribed_turbine = m.prescribed.is_turbine() ? prescribed_turbine_stage(prop_air.velocity.data(), rpm,
		ctx.throttle, turbine_model, rho, ctx.power_enabled, m.prescribed.continuous_turbine()) : PrescribedTurbineStage{};
	if ((m.liquid.ready && turbine && !turbine_point.ok) || (m.prescribed.is_turbine() && !prescribed_turbine.ok)) return;
	const auto glow_trial = m.glow.ready ? glow_stage_prepare(m.glow, m.prop, s, values, value_count, L.wheel_count,
		prop_air.velocity.data(), rho, atmosphere.engine_charge_ratio,
		spatial_flow_finite3(s) ? atmosphere.temperature_k : R(kNan), ctx.power_enabled, ctx.injected_cut) : GlowStageTrial{};
	if (m.glow.ready && !glow_trial.ok) return;
	if (!aero_valid || (!m.propulsion_absent && !prop_air.ok)) {
		total = {kNan, kNan, kNan, kNan, kNan, kNan}; // Propulsion.stage_air_velocity refuses: _invalid_components
	} else if (m.propulsion_absent) {
		total = aero;
	} else {
		const bool shared_hub = m.wake.enabled && (m.spatial_weather || m.prop.hover_h_force > 0.0);
		const auto local_tq = !turbine && !m.glow.ready && shared_hub ?
			prop_thrust_torque(prop_air.velocity.data(), rpm, m.prop, rho) : std::array<R, 3>{};
		std::array<R, 6> propulsion = m.prescribed.is_turbine() ? prescribed_turbine.loads : turbine ? turbine_point.loads : m.glow.ready ? glow_trial.blade_loads :
			(shared_hub && rpm >= kStoppedRpm ? prop_loads_from_thrust_torque(prop_air.velocity.data(), rpm, m.prop, rho,
				local_tq[0], local_tq[1]) : prop_loads(prop_air.velocity.data(), rpm, m.prop, rho));
		if (!turbine && !m.glow.ready && m.prop.stopped_drag > 0.0)
			prop_add_stopped_drag(propulsion.data(), prop_air.velocity.data(), rpm, m.prop, rho);
		total = aero;
		for (int i = 0; i < 6; ++i) {
			total[i] += propulsion[i];
		}
		if (m.wake.enabled) {
			// Reuse the hub result. Wake drift still follows ambient flow at the source.
			const auto tq = m.glow.ready ? std::array<R, 3>{glow_trial.blade.thrust_n, glow_trial.blade.torque_nm, 0.0} :
				shared_hub ? local_tq : prop_thrust_torque(air.v, rpm, m.prop, rho);
			const WakePointSampler sampler = spatial_wake_sampler(point_context);
			// Dynamics._wake_downwash: without a held lag, on the ground, the wake takes the tail's ground-aware source.
			R wake_downwash = downwash_cl;
			if (is_nan(downwash_cl) && !is_nan(ground_up) && m.aero.horizontal.present && m.aero.horizontal.free) {
				ge_factors(s, m.aero, ground_up, scratch.ge);
				wake_downwash = wing_lift_coefficient_with(s, air, ctx.deflections, m.aero, scratch.ge, true);
			}
			const auto wash = wake_loads(s, air, ctx.deflections, m.aero, m.prop, m.wake, rpm, rho,
				tq[0], tq[1], wake_downwash, expected > 0 ? values : nullptr,
				m.spatial_weather ? spatial_flow.wake_source_delta.data() : nullptr, m.spatial_weather ? &sampler : nullptr);
			for (int i = 0; i < 6; ++i) total[i] += wash[i];
		}
	}
	std::array<R, 6> ground_loads{};
	bool has_ground_loads = false;
	std::vector<R> &rates = scratch.rates;
	rates.clear();
	if (!stage_ground(s, m, ctx, values, value_count - (m.liquid.ready ? 2 : 0), ground_loads, has_ground_loads, rates, scratch, &air,
			m.spatial_weather && spatial_flow.ok ? &point_context : nullptr, rho, m.liquid.ready ? &liquid_trial.mass : (m.glow.ready ? &glow_trial.raw_mass : nullptr))) {
		return;
	}
	if (has_ground_loads) {
		for (int i = 0; i < 6; ++i) {
			total[i] += ground_loads[i];
		}
	}
	if (m.glow.ready) {
		GlowStageResult &result = scratch.glow;
		glow_stage_finish(m.glow, glow_trial, m.prop, s, values, total.data(), rates.data(),
			static_cast<int>(rates.size()), ctx.throttle, m.gravity, result);
		if (!result.ok) return;
		out.shaped = true;
		out.loads = result.loads;
		out.derivative = result.derivative;
		out.rotor = result.rotor;
		out.has_body_derivative = true;
		out.body_derivative = result.body_derivative;
		out.glow_firing_fraction = result.firing_fraction;
		return;
	}
	ElectricStagePoint &source = scratch.source; // written and read only for an electric stage
	ElectricCouplingResult coupling;
	if (m.electric) {
		const bool dynamic = m.electric_source.kind != ElectricBatteryKind::FixedVoltage;
		const R ambient = spatial_flow_finite3(s) ? atmosphere.temperature_k : R(kNan);
		const R cooling = m.electric_source.kind == ElectricBatteryKind::PackEcm ?
			m.electric_source.pack.cooling_airflow_fraction * sqrt_(air.v[0] * air.v[0] + air.v[1] * air.v[1] + air.v[2] * air.v[2]) : R(0.0);
		m.electric_source.evaluate(rpm, ctx.throttle, values + L.rotor_index + 1, L.battery_size,
			ctx.power_enabled, ambient, cooling, source, scratch.pack);
		const ElectricCouplingSource drive{source.ok, source.values[0], source.values[1]};
		coupling = electric_coupled_response(s, trial_rpm, m.prop, m.electric_source.motor, m.inertia.data(), m.inverse.data(),
			prop_air.velocity.data(), rho, atmosphere.engine_charge_ratio, ctx.throttle, dynamic, drive, total.data());
		if (!coupling.ok) return;
		total = coupling.loads;
	}
	if (expected == 0 && !m.electric && !m.liquid.ready && !prescribed_joint) {
		out.derivative = rates;
	} else if (expected > 0) {
		R wake_source[3] = {air.v[0], air.v[1], air.v[2]};
		if (m.spatial_weather && spatial_flow.ok) {
			for (int i = 0; i < 3; ++i) if (spatial_flow.wake_source_delta[i] != 0.0) wake_source[i] += spatial_flow.wake_source_delta[i];
		}
		// Nonspatial WashTransport reads datum air; spatial transport shares the explicit propeller point.
		const auto tq = prop_thrust_torque(m.spatial_weather && spatial_flow.ok ? prop_air.velocity.data() : air.v,
			rpm, m.prop, rho);
		const auto target = wake_transport_target(wake_source, rpm, tq[0], tq[1], m.prop, m.wake, rho);
		// A refused spatial sample becomes ordinary NaN datum air in
		// FlightSession.air_data; WashTransport then follows its legacy branch.
		// Only a valid explicit point field applies the stricter target check.
		if (m.spatial_weather && spatial_flow.ok && (!is_finite(target[0]) || !is_finite(target[1]))) return;
		out.derivative.resize(expected);
		wake_transport_derivative(target, values, m.wake, out.derivative.data());
	}
	if (m.liquid.ready) {
		bool capture = ctx.capture_preview && m.liquid.gas && stage_time == ctx.time_now &&
			static_cast<int>(ctx.preview_values.size()) == value_count;
		for (int i = 0; i < 13 && capture; ++i) capture = s[i] == ctx.preview_body[i];
		for (int i = 0; i < value_count && capture; ++i) capture = values[i] == ctx.preview_values[i];
		LiquidStageResult &result = scratch.liquid;
		liquid_stage_finish(m.liquid, liquid_layout, liquid_trial, s, total.data(), prop_air.velocity.data(),
			air.v, explicit_air != nullptr, m.prop, ctx.throttle, rho, atmosphere.engine_charge_ratio, m.gravity,
			out.derivative.data(), expected, rates.data(), static_cast<int>(rates.size()), turbine ? &turbine_point : nullptr,
			result, capture);
		if (!result.ok) return;
		out.shaped = true;
		out.loads = result.loads;
		out.derivative = result.derivative;
		out.rotor = result.rotor;
		out.has_body_derivative = true;
		out.body_derivative = result.body_derivative;
		if (result.has_pre_reaction) {
			out.has_preview = true;
			out.pre_reaction = result.pre_reaction;
			out.preview_air = air;
			out.preview_time = at;
			out.preview_rho = rho;
			out.preview_spatial = m.spatial_weather && spatial_flow.ok;
			out.preview_flow = spatial_flow;
			out.preview_point = point_context;
			out.preview_point.provider = {}; // stack-owned provider must never escape
			out.preview_wheel_rates = rates;
			out.has_preview_source_off = result.has_source_off_rate;
			out.preview_source_off_rpm_rate = result.source_off_rpm_rate;
		}
		return;
	}
	if (m.electric) {
		out.derivative.push_back(coupling.rpm_rate);
		out.derivative.insert(out.derivative.end(), source.rates.begin(), source.rates.end());
	}
	if (m.prescribed.coupled()) {
		const auto before = total;
		const auto gas = prescribed_gas_coupled_stage(s, total.data(), prop_air.velocity.data(), air.v,
			explicit_air != nullptr, rpm, ctx.throttle, rho, atmosphere.engine_charge_ratio, ctx.power_enabled,
			m.prescribed.shaft, m.prop, m.inertia.data(), m.inverse.data());
		if (!gas.ok) return;
		total = gas.loads;
		out.derivative.push_back(gas.rpm_rate);
		bool capture = ctx.capture_preview && stage_time == ctx.time_now &&
			static_cast<int>(ctx.preview_values.size()) == value_count;
		for (int i = 0; i < 13 && capture; ++i) capture = s[i] == ctx.preview_body[i];
		for (int i = 0; i < value_count && capture; ++i) capture = values[i] == ctx.preview_values[i];
		if (capture) {
			out.has_preview = true;
			out.pre_reaction = before;
			out.preview_air = air;
			out.preview_time = at;
			out.preview_rho = rho;
			out.preview_spatial = m.spatial_weather && spatial_flow.ok;
			out.preview_flow = spatial_flow;
			out.preview_point = point_context;
			out.preview_point.provider = {};
			out.preview_wheel_rates = rates;
		}
	} else if (m.prescribed.continuous_turbine()) {
		out.derivative.push_back(prescribed_turbine.rpm_rate);
	}
	if (expected > 0 || m.electric || prescribed_joint) out.derivative.insert(out.derivative.end(), rates.begin(), rates.end());
	if (static_cast<int>(out.derivative.size()) != value_count) {
		return;
	}
	out.shaped = true;
	out.loads = total;
	if (!m.propulsion_absent) out.rotor = m.prescribed.is_turbine() ? prescribed_turbine.rotor : prop_rotor_momentum(m.prop, rpm);
}

} // namespace nk
