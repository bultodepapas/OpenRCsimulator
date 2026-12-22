## FWU-61. Keep the session probe's catalog, battery and native checks on both
## arms. The low-charge case uses a temporary aircraft on both arms.
extends "../../performance/session_probe.gd"

const Spec := preload("res://spec.gd")
const Wheels := preload("res://physics/ground_wheels.gd")
const RAMP_LEAD := 600

var _variant := ""
var _roll_percent := 0
var _witness := false
var _airborne := false
var _soft_cut := false
var _electrical: Array[Dictionary] = []
var _air := {ticks = 0, min_height_m = INF, min_airspeed_m_s = INF, min_disc_w_m_s = 0.0}
var _native_window: Dictionary = {}
var _rolling := {ticks = 0, min_speed_m_s = INF, max_speed_m_s = 0.0, min_load_n = INF, min_rpm = INF,
	max_slip_ratio = 0.0, min_thrust_n = INF, min_ground_speed_m_s = INF, ground_distance_m = 0.0}


func _parse_extra(option: String, value: String) -> bool:
	if option in ["airborne", "soft-cut"] and value in ["on", "witness"]:
		if _witness or _airborne or _soft_cut: return false
		_airborne = option == "airborne"
		_soft_cut = option == "soft-cut"
		_witness = value == "witness"
		return true
	if option == "roll-percent" and value.is_valid_int():
		_roll_percent = value.to_int()
		return _roll_percent > 0 and _roll_percent <= 100
	if option == "roll-witness" and not _airborne and not _soft_cut and value == "on":
		_witness = true
		return true
	if option not in ["without", "fixture"] or not _variant.is_empty() or not value.begins_with("res://data/aircraft/fwu61-"):
		return false
	_variant = value
	return true


func _parse() -> bool:
	if not super._parse():
		return false
	if not _battery_explicit or _backend_requested != "native":
		return _fail("FWU-61 requires explicit battery mode and native execution")
	if _airborne and (_case != "trim" or _trim_profile != "production"):
		return _fail("airborne requires production cruise trim")
	if _soft_cut and (_case != "runway" or _roll_percent != 0 or _aircraft != "stik-electric-6s" \
			or _trim_profile != "production" or _battery_mode != "pack" or _variant.is_empty()):
		return _fail("soft cut requires a finite-pack Stik runway fixture with production trim")
	if _witness and ((_roll_percent == 0 and not _airborne and not _soft_cut) or _kernel_timing):
		return _fail("witness requires a supported flight with timers off")
	if _roll_percent > 0 and (_case != "runway" or _warmup < RAMP_LEAD):
		return _fail("rolling requires a runway start and at least 600 warmup ticks")
	if not _variant.is_empty():
		_aircraft_data = _variant
		_aircraft_data_sha256 = FileAccess.get_sha256(_aircraft_data)
		if _aircraft_data_sha256.is_empty():
			return _fail("missing comparison aircraft")
	return true


func _prepare() -> bool:
	if not super._prepare(): return false
	if _airborne:
		_case = "airborne"
		_session.cost_observations_enabled = true
	if _soft_cut:
		_case = "soft_cut"
		_session.cost_observations_enabled = true
	if _roll_percent > 0:
		_case = "rolling"
		_session.cost_observations_enabled = true
		if _session.glow_is_active() and not _session.glow_start():
			return _fail("runway glow start failed")
	return true


func _read_raw() -> Dictionary:
	var raw := super._read_raw()
	if _soft_cut:
		raw.throttle = -1.0 if _session.sim.tick < _warmup else 1.0
	if _roll_percent > 0:
		# Open-loop command tape, identical across arms. Raw throttle is a rate.
		var elapsed: int = _session.sim.tick - (_warmup - RAMP_LEAD)
		if elapsed >= 0:
			var step: float = Spec.CONTROLS.throttle_rate * _session.sim.dt()
			raw.throttle = clampf(0.01 * _roll_percent / step - elapsed, 0.0, 1.0)
	return raw


# A refused integrate_tick can still call native stages from reference integration.
# Read the C++ answer counters on both sides of the sample, outside all stopwatches.
func _kernel_begin() -> bool:
	if not _native.has_method("tick_stats"): return _fail("missing native integration counters")
	var counters: Dictionary = _native.tick_stats()
	for key: String in ["calls", "answers", "faults"]:
		_native_window[key] = counters[key]
	return super._kernel_begin()


func _kernel_capture() -> void:
	super._kernel_capture()
	var counters: Dictionary = _native.tick_stats()
	for key: String in _native_window:
		_native_window[key] = counters[key] - _native_window[key]
	if _failure.is_empty() and (_native_window.calls != _samples or _native_window.answers != _samples \
			or _native_window.faults != 0):
		_fail("incomplete native integration: " + str(_native_window))


func _advance(measure: bool) -> bool:
	if not super._advance(measure): return false
	if not measure or not _witness: return true
	var sim: Node = _session.sim
	if _soft_cut:
		var point: Dictionary = _session.electrical_state()
		if not point.ok or not point.enabled or point.exhausted or point.tick != sim.tick:
			return _fail("invalid pack endpoint at tick %d" % sim.tick)
		_electrical.append({tick = point.tick, phase = point.esc_state, sensed_v = point.esc_sensed_voltage_v,
			cutoff_v = point.esc_cutoff_voltage_v, limit = point.esc_limit, duty = point.duty,
			effective = point.effective_duty, shaft_w = point.shaft_power_w, motor_a = point.motor_current_a})
		return true
	if _airborne: return _check_airborne(sim)
	if not _session.soft_contacts.is_empty():
		return _fail("hull contact during rolling at tick %d" % sim.tick)
	# A rotating aircraft can move one wheel without translating its centre.
	var north: float = sim.state[RB.POS] - sim.previous[RB.POS]
	var east: float = sim.state[RB.POS + 1] - sim.previous[RB.POS + 1]
	var distance := sqrt(north * north + east * east)
	var ground_speed: float = distance / sim.dt()
	if not is_finite(ground_speed) or ground_speed <= Wheels.STICK_SPEED:
		return _fail("aircraft stopped at tick %d" % sim.tick)
	_rolling.ground_distance_m += distance
	_rolling.min_ground_speed_m_s = minf(_rolling.min_ground_speed_m_s, ground_speed)
	var rpm: float = sim.aux[Session.AUX_RPM]
	var throttle: float = _session.propulsion_throttle()
	if not is_finite(rpm) or rpm <= 0.0 or not _session.propulsion_source_running() \
			or not is_finite(throttle) or absf(throttle - 0.01 * _roll_percent) > 1e-9:
		return _fail("source or throttle mismatch at tick %d, rpm %f, throttle %f" % [sim.tick, rpm, throttle])
	var thrust := _running_thrust(rpm, throttle)
	if not is_finite(thrust) or thrust <= 0.0:
		return _fail("no powered thrust at tick %d" % sim.tick)
	_rolling.min_thrust_n = minf(_rolling.min_thrust_n, thrust)
	return _check_wheels(sim, rpm)


# Detached witness only. Check both boundaries against a conservative height
# above field datum, and ask the installed C++ stage for its endpoint wake.
func _check_airborne(sim: Node) -> bool:
	var height := minf(-sim.previous[RB.POS + 2], -sim.state[RB.POS + 2])
	if not is_finite(height) or height <= 5.0 or not _session.soft_contacts.is_empty():
		return _fail("lost airborne clearance at tick %d" % sim.tick)
	var speed: float = _session.air_data(sim.state, sim.time()).V
	if not is_finite(speed) or speed <= 0.0:
		return _fail("invalid airborne speed at tick %d" % sim.tick)
	if _session.aircraft.model.propulsion.has("slipstream"):
		var wash: PackedFloat64Array = _session.published_endpoint_wash(sim.state, sim.time(), sim.aux[Session.AUX_RPM])
		if wash.size() != 1 or not is_finite(wash[0]) or wash[0] <= 0.0:
			return _fail("missing positive native disc wake at tick %d" % sim.tick)
		_air.min_disc_w_m_s = wash[0] if _air.ticks == 0 else minf(_air.min_disc_w_m_s, wash[0])
	_air.min_height_m = minf(_air.min_height_m, height)
	_air.min_airspeed_m_s = minf(_air.min_airspeed_m_s, speed)
	_air.ticks += 1
	return true


func _running_thrust(rpm: float, throttle: float) -> float:
	var prop: Dictionary = _session.aircraft.model.propulsion
	if Session.Turbine.is_turbine(prop):
		var turbine: Dictionary = _session.turbine_state()
		return turbine.net_thrust_n if turbine.ok else NAN
	if _session.glow_is_active():
		var glow: Dictionary = _session.glow_state()
		if not glow.ok or not is_finite(glow.shaft_torque_nm) or glow.shaft_torque_nm <= 0.0: return NAN
		return glow.propeller.thrust_n
	if Session.Propulsion.is_electric(prop):
		var point: Dictionary = _session.electrical_state()
		if not point.ok or not is_finite(point.shaft_power_w) or point.shaft_power_w <= 0.0: return NAN
	elif Session.Propulsion.has_shaft(prop):
		var torque := Session.Propulsion.engine_torque(rpm, throttle, prop, _session.engine_charge_ratio())
		if not is_finite(torque) or torque <= 0.0: return NAN
	var sim: Node = _session.sim
	var air: Dictionary = _session.air_data(sim.state, sim.time())
	var inlet := Session.Propulsion.stage_air_velocity(sim.state, air, prop)
	if not inlet.ok: return NAN
	return Session.Propulsion.thrust_torque(inlet.velocity_body, rpm, prop, _session.air_density())[0]


func _check_wheels(sim: Node, rpm: float) -> bool:
	var contacts: Array = _session.current_landing_gear().contacts
	if contacts.is_empty() or _session.wheel_count() != contacts.size():
		return _fail("rolling requires wheel dynamics")
	for i in contacts.size():
		var frame := Wheels.frame(sim.state, contacts[i], sim.aux[Session.AUX_SERVO + 2],
			_session.ground_surfaces, PackedFloat64Array(), false, _session.lake_context(), _session.rc_track_context())
		var rim: float = sim.continuous[_session.wheel_index() + i]
		var speed := minf(frame.long_speed, rim)
		if frame.valid_heading and is_finite(frame.normal_load) and frame.normal_load > 0.0 \
				and is_finite(frame.long_speed) and is_finite(rim) and speed > Wheels.STICK_SPEED:
			# Screen out a sliding wheel. This cutoff defines the workload only.
			var slip := absf(frame.long_speed - rim) / float(frame.long_speed)
			if slip > 0.1: continue
			_rolling.max_slip_ratio = maxf(_rolling.max_slip_ratio, slip)
			_rolling.ticks += 1
			_rolling.min_speed_m_s = minf(_rolling.min_speed_m_s, speed)
			_rolling.max_speed_m_s = maxf(_rolling.max_speed_m_s, speed)
			_rolling.min_load_n = minf(_rolling.min_load_n, frame.normal_load)
			_rolling.min_rpm = minf(_rolling.min_rpm, rpm)
			return true
	return _fail("no loaded wheel rolling forward at tick %d" % sim.tick)


func _extend_report(report: Dictionary) -> void:
	report.native_window = _native_window
	if _roll_percent > 0:
		report.roll_percent = _roll_percent
	if _airborne or _soft_cut or _roll_percent > 0:
		report.cost_observations_enabled = _session != null and _session.cost_observations_enabled
	if not _electrical.is_empty():
		report.soft_cut = {ticks = _electrical.size(), endpoints = _electrical}
	if _witness and _air.ticks > 0:
		report.airborne = _air
	if _witness and _rolling.ticks > 0:
		report.rolling = _rolling
