# Instrumented, level-entry Stik approach on the default east/west runway.
extends RefCounted

const Air = preload("res://physics/air_data.gd")
const Dynamics = preload("res://physics/dynamics.gd")
const FlightLog = preload("res://sim/flight_log.gd")
const M = preload("res://physics/math3d.gd")
const Pilot = preload("res://sim/landing_maneuver.gd")
const Approach = preload("res://scenarios/runway_approach.gd")
const WheelMetrics = preload("res://tests/crosswind_wheel_metrics.gd")
const Session = preload("res://sim/flight_session.gd")
const HOLD_SECONDS := 0.5

var direction: float
var runway_heading: float
var trim_beta: float
var hold_inputs := PackedFloat64Array()
var log_path: String
var logger: RefCounted
var fixed_final := false
var approach_power_reduction := 0.12
var result := {initial = {}, hold_end = {}, hold_ticks = 0, hold_inputs_constant = true,
	flown = [], touchdown = {}, backend = {}, trim_beta_rad = 0.0, trim_inputs = [],
	trim_rpm = 0.0, flare_tick = -1, roll_limit_ticks = 0, yaw_limit_ticks = 0}


func _init(eastbound: bool, recording_path := "") -> void:
	direction = 1.0 if eastbound else -1.0
	runway_heading = direction * PI / 2.0
	log_path = recording_path


# Level, wings level start. Reset adds the wind to this air-relative body velocity once.
func prepare(session: Node, position: PackedFloat64Array, trimmed: Dictionary) -> String:
	trim_beta = trimmed.beta
	result.trim_beta_rad = trim_beta
	result.trim_inputs = [trimmed.roll_command, trimmed.pitch_command, trimmed.yaw_command, trimmed.throttle]
	result.trim_rpm = trimmed.rpm
	return Approach.prepare(session, position, trimmed, direction > 0.0)


func observe(session: Node) -> Dictionary:
	var s: PackedFloat64Array = session.sim.state
	var wind: PackedFloat64Array = session.wind_at(session.sim.time(), s)
	var q := M.quat(s[6], s[7], s[8], s[9])
	var vg := M.q_rotate(q, M.v3(s[3], s[4], s[5]))
	var va := M.sub(vg, wind)
	var air := Air.compute(s, wind, session.air_density(s))
	var euler := M.q_to_euler(q)
	return {tick = session.sim.tick, time_s = session.sim.time(), north_m = s[0], east_m = s[1],
		height_m = -s[2], wind_ned_mps = Array(wind), airspeed_mps = air.V,
		beta_rad = air.beta, bank_rad = euler[2], heading_rad = euler[0],
		air_track_crab_rad = wrapf(atan2(va[1], va[0]) - runway_heading, -PI, PI),
		ground_track_rad = atan2(vg[1], vg[0]), cross_ground_mps = -direction * vg[0],
		along_ground_mps = direction * vg[1], sink_mps = vg[2],
		inputs = Array(session.sim.inputs), surfaces_deg = session.surface_angles_deg(),
		servo = session.surfaces(), rpm = session.sim.aux[Session.AUX_RPM], rates_radps = Array(s.slice(10, 13)),
		loads_tick = maxi(0, session.sim.tick - 1), body_loads_n_nm = Array(session.sim.last_loads)}


func start_recording(session: Node) -> String:
	result.initial = observe(session)
	result.backend = session.stage_backend_identity()
	hold_inputs = session.sim.inputs.duplicate()
	if not log_path.is_empty():
		logger = FlightLog.new(session)
		if logger.start(log_path) != OK:
			return logger.failure
	return ""


func finish_recording() -> String:
	if logger != null and logger.stop("crosswind landing card") != OK:
		return logger.failure
	return ""


# Re-evaluate the Stik at this accepted endpoint. The reported k1 loads belong to the previous tick. FWU-34: the Stik has the
# propeller wake, so the transported wash values enter exactly as in FlightSession._wheel_evaluate.
func endpoint_loads(session: Node) -> Dictionary:
	var s: PackedFloat64Array = session.sim.state
	var a: PackedFloat64Array = session.sim.aux
	var values: PackedFloat64Array = session.sim.continuous
	var t: float = session.sim.time()
	var air: Dictionary = session.air_data(s, t)
	var lag: int = session.downwash_index()
	var parts := Dynamics._components_from_air(s, session.aircraft.model, session._deflections(a),
		a[Session.AUX_RPM], session.air_density(s), air, a[lag] if lag >= 0 else NAN,
		values.slice(0, session._rotor_index()), session._ground_up(s))
	var ground: Dictionary = session._ground_evaluation(s, a, values)
	var total: Dictionary = session._wheel_evaluate(s, values, t)
	var contact: PackedFloat64Array = ground.loads
	contact.resize(6) # The stage uses an empty wrench when no contact is active.
	# The slipstream's tail loads are the third term of the component sum (Dynamics._components_from_air).
	var wash := []
	for i in 6: wash.append(parts.loads[i] - parts.aero_loads[i] - parts.propulsion_loads[i])
	return {aero = Array(parts.aero_loads), propulsion = Array(parts.propulsion_loads), wash = wash,
		ground = Array(contact), total = Array(total.loads)}


func commands(session: Node, pilot: RefCounted, clearance: float) -> Dictionary:
	if session.sim.tick < roundi(HOLD_SECONDS / session.sim.dt()):
		return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = session.start.throttle}
	if fixed_final:
		pilot.phase = "fixed_idle"
		return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}
	var s: PackedFloat64Array = session.sim.state
	var wind: PackedFloat64Array = session.wind_at(session.sim.time(), s)
	return steer(pilot, s, clearance, wind)


func steer(pilot: RefCounted, s: PackedFloat64Array, clearance: float, wind: PackedFloat64Array) -> Dictionary:
	var air := Air.compute(s, wind)
	# The calm pilot owns flare, pitch, idle and rollout latching. This card flies the transverse axes.
	var command: Dictionary = pilot.commands(s, clearance)
	var q := M.quat(s[6], s[7], s[8], s[9])
	var euler := M.q_to_euler(q)
	var vg := M.q_rotate(q, M.v3(s[3], s[4], s[5]))
	var offset := asin(clampf(direction * wind[0] / Pilot.APPROACH_SPEED, -1.0, 1.0)) - trim_beta
	var alignment := 0.0 if pilot.phase == "rollout" else clampf(clearance / Pilot.FLARE_HEIGHT, 0.0, 1.0)
	var heading_error := wrapf(runway_heading + alignment * offset - euler[0], -PI, PI)
	var displacement: float = direction * (s[0] - pilot.center_north)
	var bank_target := clampf(heading_error + 0.035 * displacement + 0.12 * direction * vg[0], -0.2, 0.2)
	command.roll = clampf(1.5 * (bank_target - euler[2]) - 0.35 * s[10], -1.0, 1.0)
	if pilot.phase != "rollout":
		command.yaw = clampf(5.0 * (air.beta - trim_beta) + 0.5 * heading_error - 0.2 * s[12], -1.0, 1.0)
	if pilot.phase == "approach":
		command.throttle = clampf(pilot.base_throttle + 0.08 * (Pilot.APPROACH_SPEED - air.V) - approach_power_reduction, 0.0, 1.0)
	return command


func accepted_tick(session: Node, pilot: RefCounted) -> void:
	var tick: int = session.sim.tick
	var hold_ticks := roundi(HOLD_SECONDS / session.sim.dt())
	if tick <= hold_ticks:
		result.hold_ticks += 1
		result.hold_inputs_constant = result.hold_inputs_constant and session.sim.inputs == hold_inputs
	if tick == hold_ticks:
		result.hold_end = observe(session)
		result.hold_end.endpoint_loads = endpoint_loads(session)
	if pilot.phase == "flare" and result.flare_tick < 0:
		result.flare_tick = tick
		if logger != null: logger.mark("flare")
	if absf(session.sim.inputs[0]) >= 1.0:
		result.roll_limit_ticks += 1
	if absf(session.sim.inputs[2]) >= 1.0:
		result.yaw_limit_ticks += 1
	if tick % maxi(1, roundi(0.1 / session.sim.dt())) == 0:
		var sample := observe(session)
		sample.phase = "trim_hold" if tick <= hold_ticks else pilot.phase
		if pilot.phase == "rollout":
			sample.tires = []
			for i: int in session.current_landing_gear().contacts.size():
				sample.tires.append(WheelMetrics.sample(session, i))
		result.flown.append(sample)


func wheel_metrics(session: Node, wheel: int) -> Dictionary:
	return WheelMetrics.sample(session, wheel)
