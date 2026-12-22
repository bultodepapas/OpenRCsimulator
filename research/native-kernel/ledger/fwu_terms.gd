## FWU-61. Keep the session probe's catalog, battery and native checks on both
## arms. The low-charge case uses a temporary aircraft on both arms.
extends "../../performance/session_probe.gd"

const Spec := preload("res://spec.gd")
const M := preload("res://physics/math3d.gd")
const Wheels := preload("res://physics/ground_wheels.gd")
const RAMP_LEAD := 600

var _variant := ""
var _roll_percent := 0
var _witness := false
var _regime := ""
var _hull: Array[Dictionary] = []
var _electrical: Array[Dictionary] = []
var _air := {ticks = 0, min_height_m = INF, min_airspeed_m_s = INF, min_disc_w_m_s = 0.0}
var _native_window: Dictionary = {}
var _rolling := {ticks = 0, min_speed_m_s = INF, max_speed_m_s = 0.0, min_load_n = INF, min_rpm = INF,
	max_slip_ratio = 0.0, min_thrust_n = INF, min_ground_speed_m_s = INF, ground_distance_m = 0.0}


func _parse_extra(option: String, value: String) -> bool:
	if option in ["airborne", "soft-cut", "hull"] and value in ["on", "witness"]:
		if _witness or not _regime.is_empty(): return false
		_regime = option.replace("-", "_")
		_witness = value == "witness"
		return true
	if option == "roll-percent" and value.is_valid_int():
		_roll_percent = value.to_int()
		return _roll_percent > 0 and _roll_percent <= 100
	if option == "roll-witness" and _regime.is_empty() and value == "on":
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
	# The macOS start screen sees the runway start, before the custom body reset.
	if _regime == "hull" and (_experimental_native_macos or OS.get_name() == "macOS"):
		return _fail("inverted hull drop is outside the screened macOS start domain")
	if not _regime.is_empty():
		var start := "trim" if _regime == "airborne" else "runway"
		if _case != start or _trim_profile != "production" or _roll_percent != 0:
			return _fail(_regime + " requires production trim and " + start + " without a rolling command")
	if _regime == "soft_cut" and (_aircraft != "stik-electric-6s" or _battery_mode != "pack" or _variant.is_empty()):
		return _fail("soft cut requires a finite-pack Stik runway fixture with production trim")
	if _witness and ((_roll_percent == 0 and _regime.is_empty()) or _kernel_timing):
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
	if not _regime.is_empty():
		_case = _regime
		_session.cost_observations_enabled = true
		if _case == "hull": return _inverted_drop()
	if _roll_percent > 0:
		_case = "rolling"
		_session.cost_observations_enabled = true
		if _session.glow_is_active() and not _session.glow_start():
			return _fail("runway glow start failed")
	return true


# GP-07's inverted rest fixture at the runway threshold. On the stopped 61FX,
# start nearer the resting attitude to stay within the crank's static hold.
func _inverted_drop() -> bool:
	var sim: Node = _session.sim
	var points: PackedFloat64Array = _session.aircraft.model.crash_hull.duplicate()
	for wheel: Dictionary in _session.current_landing_gear().contacts:
		points.append_array(wheel.position)
	var q := M.q_from_euler(0.0, -0.1 if _session.glow_is_active() else 0.0, PI)
	var lowest := -INF
	for i in range(0, points.size(), 3):
		lowest = maxf(lowest, M.q_rotate(q, points.slice(i, i + 3))[2])
	var position := M.v3(sim.state[RB.POS], sim.state[RB.POS + 1], -lowest - 0.01)
	var zero := M.v3(0, 0, 0)
	if not sim.reset(RB.make_state(position, zero, q, zero)):
		return _fail("inverted hull drop reset failed")
	return _healthy()


func _read_raw() -> Dictionary:
	var raw := super._read_raw()
	if _case == "hull":
		raw.throttle = -1.0
	if _case == "soft_cut":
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
	if _case == "hull": return _check_hull(sim)
	if _case == "soft_cut":
		var point: Dictionary = _session.electrical_state()
		if not point.ok or not point.enabled or point.exhausted or point.tick != sim.tick:
			return _fail("invalid pack endpoint at tick %d" % sim.tick)
		_electrical.append({tick = point.tick, phase = point.esc_state, sensed_v = point.esc_sensed_voltage_v,
			cutoff_v = point.esc_cutoff_voltage_v, limit = point.esc_limit, duty = point.duty,
			effective = point.effective_duty, shaft_w = point.shaft_power_w, motor_a = point.motor_current_a})
		return true
	if _case == "airborne": return _check_airborne(sim)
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


# Penetration alone can coexist with zero force as the damper unloads.
# Require fresh native force rows bound to this accepted tick's active IDs.
func _check_hull(sim: Node) -> bool:
	var events: Dictionary = _session.contact_events()
	var before: int = _session.native_hull_row_answers
	var observation: Dictionary = _session.hull_scrape_observation()
	if not observation.available or observation.tick != sim.tick or events.tick != sim.tick \
			or _session.native_hull_row_answers != before + 1 or observation.contacts.is_empty():
		return _fail("missing native hull support at tick %d" % sim.tick)
	if _session.propulsion_throttle() != 0.0 or _session.last_scenery_event() != null \
			or _session.last_lake_event() != null or events.prop_strike.get("tick", -1) > _warmup:
		return _fail("unexpected command or impact during hull rest at tick %d" % sim.tick)
	if M.q_rotate(RB._att(sim.state), M.v3(0, 0, 1))[2] >= 0.0:
		return _fail("aircraft no longer inverted at tick %d" % sim.tick)
	for compression: float in _session.gear_compressions(sim.state):
		if not is_finite(compression) or compression > 0.0:
			return _fail("wheel support at tick %d" % sim.tick)
	var loads := {}
	for contact: Dictionary in observation.contacts:
		if contact.contact_id not in events.active_hull_ids or loads.has(contact.contact_id):
			return _fail("unbound or duplicate hull force at tick %d" % sim.tick)
		loads[contact.contact_id] = contact.normal_force_n
	var depth := 0.0
	for point: Dictionary in _session.soft_contacts:
		depth = maxf(depth, point.depth_m)
	_hull.append({tick = sim.tick, loads_n = loads, depth_m = depth,
		speed_m_s = M.norm(RB._slice3(sim.state, RB.VEL)), rate_rad_s = M.norm(RB._slice3(sim.state, RB.RATE))})
	return true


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
	if not _regime.is_empty() or _roll_percent > 0:
		report.cost_observations_enabled = _session != null and _session.cost_observations_enabled
	if _case == "hull":
		report.strike_tick = _session.prop_strike.get("tick", -1)
		if not _hull.is_empty():
			report.hull = {ticks = _hull.size(), endpoints = _hull}
	if not _electrical.is_empty():
		report.soft_cut = {ticks = _electrical.size(), endpoints = _electrical}
	if _witness and _air.ticks > 0:
		report.airborne = _air
	if _witness and _rolling.ticks > 0:
		report.rolling = _rolling
