# Instrumented, level-entry Stik approach on the default east/west runway.
extends RefCounted

const Air = preload("res://physics/air_data.gd")
const FlightLog = preload("res://sim/flight_log.gd")
const M = preload("res://physics/math3d.gd")
const Pilot = preload("res://sim/landing_maneuver.gd")
const Trim = preload("res://physics/trim.gd")
const HOLD_SECONDS := 0.5

var direction: float
var runway_heading: float
var trim_beta: float
var hold_inputs := PackedFloat64Array()
var log_path: String
var logger: RefCounted
var result := {initial = {}, hold_end = {}, hold_ticks = 0, hold_inputs_constant = true,
	flown = [], touchdown = {}, backend = {}, trim_beta_rad = 0.0}


func _init(eastbound: bool, recording_path := "") -> void:
	direction = 1.0 if eastbound else -1.0
	runway_heading = direction * PI / 2.0
	log_path = recording_path


# Level, wings level start. Reset adds the wind to this air-relative body velocity once.
func prepare(session: Node, position: PackedFloat64Array, trimmed: Dictionary) -> String:
	var wind: PackedFloat64Array = session._initial_wind(position)
	var crosswind := -direction * wind[0]
	var speed := Pilot.APPROACH_SPEED
	if not is_finite(crosswind) or absf(crosswind) > speed:
		return "crosswind exceeds horizontal airspeed"
	if sqrt(speed * speed - crosswind * crosswind) + direction * wind[1] <= 0.0:
		return "wind prevents forward ground track"
	trim_beta = trimmed.beta
	result.trim_beta_rad = trim_beta
	var yaw := runway_heading + asin(-crosswind / speed) - trim_beta
	session.start.state = Trim.state_for(speed, trimmed.alpha, 0.0, yaw, position, trim_beta)
	return ""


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


func commands(session: Node, pilot: RefCounted, clearance: float) -> Dictionary:
	if session.sim.tick < roundi(HOLD_SECONDS / session.sim.dt()):
		return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = session.start.throttle}
	var s: PackedFloat64Array = session.sim.state
	var wind: PackedFloat64Array = session.wind_at(session.sim.time(), s)
	var air := Air.compute(s, wind, session.air_density(s))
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
		command.throttle = clampf(pilot.base_throttle + 0.08 * (Pilot.APPROACH_SPEED - air.V) - 0.12, 0.0, 1.0)
	return command


func accepted_tick(session: Node, pilot: RefCounted) -> void:
	var tick: int = session.sim.tick
	var hold_ticks := roundi(HOLD_SECONDS / session.sim.dt())
	if tick <= hold_ticks:
		result.hold_ticks += 1
		result.hold_inputs_constant = result.hold_inputs_constant and session.sim.inputs == hold_inputs
	if tick == hold_ticks:
		result.hold_end = observe(session)
	if tick % maxi(1, roundi(0.1 / session.sim.dt())) == 0:
		var sample := observe(session)
		sample.phase = "trim_hold" if tick <= hold_ticks else pilot.phase
		result.flown.append(sample)


func wheel_metrics(session: Node, wheel: int) -> Dictionary:
	return preload("res://tests/crosswind_wheel_metrics.gd").sample(session, wheel)
