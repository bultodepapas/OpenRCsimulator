extends "res://render/smoke/profile_smoke.gd"
## Common presentation boundary for every vehicle. The renderer accepts immutable
## accepted-source observations; it never changes fuel, engine or vehicle state.

const Source := preload("res://physics/propulsion.gd")
const SOURCE_ROLE := "$propulsion"


## Emissions appearance is distinct from the solver's source kind. In particular,
## the gasoline P-51 retains glow_prop in its physical installation contract.
static func emissions_family(propulsion: Dictionary) -> String:
	return ExhaustState.classify_family(propulsion)


## Bounded visual load proxy, not an emissions mass-flow or temperature model.
## Call with accepted RPM/latch only. Missing combustion detail uses a conservative
## RPM/load envelope. Finite-glow firing fraction is optional accepted telemetry.
static func source_observation(propulsion: Dictionary, rpm: float, throttle: float,
		running: bool, firing_fraction: float = 1.0) -> Dictionary:
	var kind := Source.source_kind(propulsion)
	var valid := is_finite(rpm) and is_finite(throttle) and is_finite(firing_fraction)
	var accepted := running and valid and kind != "unsupported"
	var maximum := maxf(float(propulsion.get("max_rpm", 1.0)), 1.0)
	var idle := maxf(float(propulsion.get("idle_rpm", 0.0)), 0.0)
	var load := clampf(rpm / maximum, 0.0, 1.0) if valid else 0.0
	var firing := smoothstep(0.25 * idle, maxf(0.85 * idle, 1.0), maxf(rpm, 0.0)) if valid else 0.0
	var level := firing * lerpf(0.35, 1.0, load) * clampf(firing_fraction, 0.0, 1.0) if accepted else 0.0
	return {"kind": kind, "running": accepted, "level": level,
		"source_id": str(propulsion.get("id", SOURCE_ROLE)), "emissions_family": emissions_family(propulsion),
		"pump_ready": accepted and firing > 0.0 and throttle >= 0.08}


## A source may feed several outlets. The role alias and installation ID refer to
## the same accepted observation, never separate simulated engines.
static func source_map(observation: Dictionary) -> Dictionary:
	var result := {SOURCE_ROLE: observation}
	var installation := str(observation.get("source_id", ""))
	if not installation.is_empty() and installation != SOURCE_ROLE:
		result[installation] = observation
	return result


## Empty capability is explicit for an aircraft whose engine/model pairing has no
## verified outlets. This same record is usable by fixed-wing and rotorcraft hosts.
static func capabilities(bindings: Dictionary, unavailable_reason: String = "") -> Dictionary:
	var source_outlets := PackedStringArray()
	var show_outlets := PackedStringArray()
	for slot: Dictionary in bindings.get("smoke_slots", []):
		if str(slot.get("kind", "")) == "source":
			source_outlets.append(str(slot.id))
		elif str(slot.get("kind", "")) == "show":
			show_outlets.append(str(slot.id))
	return {"contract": "openrc-smoke-capabilities v1", "source_outlets": source_outlets,
		"show_outlets": show_outlets, "source_available": not source_outlets.is_empty(),
		"show_available": not show_outlets.is_empty(), "reason": unavailable_reason}


## Deterministic, presentation-only internal-combustion exhaust state machine.
## Tracks cold/warm startup clouds, warm-up oil haze, throttle-snap rich puffs,
## overrun deceleration wisps, and low-RPM firing cadence from accepted ticks.
class ExhaustState extends RefCounted:
	const TICKS_PER_SECOND := 240.0
	const MAX_GAP_TICKS := 240
	const NO_TINT := Color(-1.0, -1.0, -1.0, -1.0)

	var _initialized := false
	var _last_tick := -1
	var _was_running := false
	var _startup_surge := 0.0
	var _warmup := 0.0
	var _warm_factor := 0.0
	var _throttle_slow := 0.0
	var _accel_surge := 0.0
	var _decel_wisp := 0.0
	var _chug_phase := 0.0

	func reset() -> void:
		_initialized = false
		_last_tick = -1
		_was_running = false
		_startup_surge = 0.0
		_warmup = 0.0
		_warm_factor = 0.0
		_throttle_slow = 0.0
		_accel_surge = 0.0
		_decel_wisp = 0.0
		_chug_phase = 0.0

	static func classify_family(propulsion: Dictionary) -> String:
		match Source.source_kind(propulsion):
			"electric_prop": return "electric_clear"
			"turbine": return "turbine_clear"
			"glow_prop":
				if str(propulsion.get("liquid_fuel", {}).get("law", "")) == "gasoline_bsfc_v1":
					return "gasoline_light"
				var glow: Dictionary = propulsion.get("glow", {})
				return "glow_four_stroke" if str(glow.get("family", "")) == "glow_4t" else "glow_oil"
		return "unsupported"

	func observe(tick: int, propulsion: Dictionary, rpm: float, throttle: float, running: bool,
			speed_mps: float = 0.0, visual_family: String = "", firing_fraction: float = 1.0,
			mixture_ratio: float = 1.0, temperature_k: float = NAN) -> Dictionary:
		var kind := Source.source_kind(propulsion)
		var family := classify_family(propulsion)
		var source_id := str(propulsion.get("id", SOURCE_ROLE))
		var raw_idle := float(propulsion.get("idle_rpm", 0.0))
		var raw_max := float(propulsion.get("max_rpm", 0.0))
		var invalid := not is_finite(rpm) or not is_finite(throttle) or not is_finite(firing_fraction) \
			or not is_finite(speed_mps) or not is_finite(raw_idle) or not is_finite(raw_max) \
			or raw_idle < 0.0 or raw_max <= raw_idle or kind == "unsupported" \
			or family in ["electric_clear", "turbine_clear", "unsupported"]
		if invalid:
			_startup_surge = 0.0
			_accel_surge = 0.0
			_decel_wisp = 0.0
			_warmup = 0.0
			_was_running = false
			return {"kind": kind, "running": false, "level": 0.0, "tint": NO_TINT,
				"energy": 0.0, "heat": 0.0, "chug_spread": 0.0,
				"startup_surge": 0.0, "accel_surge": 0.0, "decel_wisp": 0.0,
				"source_id": source_id, "emissions_family": family, "pump_ready": false}

		if _last_tick >= 0 and (tick < _last_tick or tick - _last_tick > MAX_GAP_TICKS):
			reset()
		var dt := clampf(float(tick - _last_tick) / TICKS_PER_SECOND, 0.0, 0.25) if _initialized and tick > _last_tick else 0.0
		var thr := clampf(throttle, 0.0, 1.0)
		var firing_frac := clampf(firing_fraction, 0.0, 1.0)
		var mix_ratio := clampf(mixture_ratio, 0.4, 2.5) if is_finite(mixture_ratio) and mixture_ratio > 0.0 else 1.0
		var rpm_load := clampf((rpm - raw_idle) / maxf(raw_max - raw_idle, 1.0), 0.0, 1.0)
		var firing := smoothstep(0.25 * raw_idle, maxf(0.85 * raw_idle, 1.0), maxf(rpm, 0.0))
		var is_radial := visual_family == "f4u-corsair-250"
		var has_temp := is_finite(temperature_k) and temperature_k > 0.0

		if not _initialized:
			_throttle_slow = thr
			if running and speed_mps < 2.5:
				_startup_surge = 1.0 if is_radial else 0.92
				_warmup = 0.85
				_warm_factor = 0.15
			elif running:
				_startup_surge = 0.0
				_warmup = 0.0
				_warm_factor = 1.0
		elif running and not _was_running:
			var cold := clampf((365.0 - temperature_k) / 75.0, 0.25, 1.0) if has_temp else 1.0 - 0.55 * _warm_factor
			_startup_surge = clampf(0.55 + 0.45 * cold, 0.0, 1.0)
			_warmup = maxf(_warmup, 0.35 + 0.65 * cold)
			_throttle_slow = thr
			_accel_surge = maxf(_accel_surge, 0.32)

		_initialized = true
		_last_tick = tick
		_was_running = running

		if not running:
			if dt > 0.0:
				_warm_factor *= exp(-dt / 35.0)
			_startup_surge = 0.0
			_accel_surge = 0.0
			_decel_wisp = 0.0
			return {"kind": kind, "running": false, "level": 0.0, "tint": NO_TINT,
				"energy": 0.0, "heat": 0.0, "chug_spread": 0.0,
				"startup_surge": 0.0, "accel_surge": 0.0, "decel_wisp": 0.0,
				"source_id": source_id, "emissions_family": family, "pump_ready": false}

		if dt > 0.0:
			_warm_factor = lerpf(_warm_factor, 1.0, 1.0 - exp(-dt / lerpf(12.0, 4.0, rpm_load)))
			_startup_surge *= exp(-dt / (2.05 if is_radial else 1.65))
			_warmup *= exp(-dt / lerpf(9.5, 2.8, maxf(rpm_load, thr)))
		var cold_temp := clampf((355.0 - temperature_k) / 65.0, 0.0, 1.0) if has_temp else 0.0

		var throttle_rise := maxf(0.0, thr - _throttle_slow)
		var spool_deficit := maxf(0.0, thr - rpm_load - 0.05)
		var accel_target := clampf(throttle_rise * 2.5 + spool_deficit * 1.15, 0.0, 1.0)
		if dt > 0.0:
			var accel_tau := 0.075 if accel_target > _accel_surge else 0.72
			_accel_surge = lerpf(_accel_surge, accel_target, 1.0 - exp(-dt / accel_tau))
		else:
			_accel_surge = maxf(_accel_surge, accel_target)

		var throttle_drop := maxf(0.0, _throttle_slow - thr - 0.08)
		var overrun := maxf(0.0, rpm_load - thr - 0.20)
		var decel_target := clampf(throttle_drop * 1.8 * smoothstep(0.15, 0.55, rpm_load) + overrun * 0.45, 0.0, 1.0)
		if dt > 0.0:
			var decel_tau := 0.08 if decel_target > _decel_wisp else 0.45
			_decel_wisp = lerpf(_decel_wisp, decel_target, 1.0 - exp(-dt / decel_tau))
			_throttle_slow = lerpf(_throttle_slow, thr, 1.0 - exp(-dt / 0.45))

		var low_rpm_band := 1.0 - smoothstep(0.08, 0.42, rpm_load)
		var chug_hz := clampf(rpm / 60.0 * 0.14, 3.0, 14.0)
		_chug_phase = fposmod(_chug_phase + dt * chug_hz * TAU, TAU)
		var chug_wave := 0.65 * sin(_chug_phase) + 0.35 * sin(_chug_phase * 2.31 + 0.7)
		var chug_mod := 1.0 + low_rpm_band * (0.16 + 0.12 * _startup_surge) * chug_wave

		var mix_mult := clampf(0.55 + 0.45 * mix_ratio, 0.45, 1.45)
		var base := 0.0
		var idle_cruise := Color(0.56, 0.62, 0.69, 1.0)
		var startup_c := Color(0.76, 0.81, 0.86, 1.0)
		var accel_c := Color(0.26, 0.29, 0.33, 1.0)
		var decel_c := Color(0.58, 0.68, 0.80, 1.0)
		match family:
			"gasoline_light":
				base = lerpf(0.16, 0.36, pow(rpm_load, 0.90))
			"glow_oil":
				base = lerpf(0.22, 0.50, pow(rpm_load, 0.85))
				idle_cruise = Color(0.68, 0.78, 0.89, 1.0)
				startup_c = Color(0.82, 0.88, 0.95, 1.0)
				accel_c = Color(0.50, 0.59, 0.69, 1.0)
				decel_c = Color(0.72, 0.82, 0.92, 1.0)
			"glow_four_stroke":
				base = lerpf(0.16, 0.38, pow(rpm_load, 0.90))
				idle_cruise = Color(0.66, 0.72, 0.79, 1.0)
				startup_c = Color(0.78, 0.83, 0.88, 1.0)
				accel_c = Color(0.42, 0.46, 0.52, 1.0)
				decel_c = Color(0.66, 0.74, 0.83, 1.0)

		var startup_term := (0.78 if is_radial else 0.70) * _startup_surge + 0.16 * maxf(_warmup, cold_temp)
		var accel_term := 0.68 * _accel_surge
		var decel_term := 0.20 * _decel_wisp
		var level := clampf((base + startup_term + accel_term + decel_term) * firing * firing_frac * mix_mult * chug_mod, 0.0, 1.0)

		var blended := idle_cruise.srgb_to_linear()
		blended = blended.lerp(startup_c.srgb_to_linear(), clampf(_startup_surge + 0.35 * maxf(_warmup, cold_temp), 0.0, 1.0))
		blended = blended.lerp(decel_c.srgb_to_linear(), _decel_wisp * 0.65)
		blended = blended.lerp(accel_c.srgb_to_linear(), clampf(_accel_surge * 0.9, 0.0, 0.9))
		var tint := blended.linear_to_srgb()
		tint.a = 1.0

		var energy := clampf(0.15 + 0.55 * rpm_load + 0.30 * thr + 0.25 * _accel_surge + 0.15 * _startup_surge, 0.0, 1.0)
		var heat := clampf(0.35 + 0.45 * _startup_surge + 0.35 * _accel_surge + 0.20 * rpm_load, 0.0, 1.0)
		var chug_spread := clampf(low_rpm_band * (0.65 + 0.35 * _startup_surge) + 0.25 * _accel_surge, 0.0, 1.0)
		return {"kind": kind, "running": true, "level": level, "tint": tint,
			"energy": energy, "heat": heat, "chug_spread": chug_spread,
			"startup_surge": _startup_surge, "accel_surge": _accel_surge, "decel_wisp": _decel_wisp,
			"source_id": source_id, "emissions_family": family, "pump_ready": firing > 0.0 and thr >= 0.08}
