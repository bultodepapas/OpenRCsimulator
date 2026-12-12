# Instrumented, level-entry Stik approach on the default east/west runway.
extends RefCounted

const Air = preload("res://physics/air_data.gd")
const M = preload("res://physics/math3d.gd")
const Pilot = preload("res://sim/landing_maneuver.gd")
const Trim = preload("res://physics/trim.gd")
const HOLD_SECONDS := 0.5

var direction: float
var runway_heading: float
var trim_beta: float
var hold_inputs := PackedFloat64Array()
var result := {initial = {}, hold_end = {}, hold_ticks = 0, hold_inputs_constant = true,
	flown = [], touchdown = {}, backend = {}, trim_beta_rad = 0.0}


func _init(eastbound: bool) -> void:
	direction = 1.0 if eastbound else -1.0
	runway_heading = direction * PI / 2.0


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
		inputs = Array(session.sim.inputs), surfaces_deg = session.surface_angles_deg()}


func start_recording(session: Node) -> void:
	result.initial = observe(session)
	result.backend = session.stage_backend_identity()
	hold_inputs = session.sim.inputs.duplicate()


func commands(session: Node, pilot: RefCounted, clearance: float) -> Dictionary:
	if session.sim.tick < roundi(HOLD_SECONDS / session.sim.dt()):
		return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = session.start.throttle}
	var s: PackedFloat64Array = session.sim.state
	var wind: PackedFloat64Array = session.wind_at(session.sim.time(), s)
	var air := Air.compute(s, wind, session.air_density(s))
	var offset := asin(clampf(direction * wind[0] / Pilot.APPROACH_SPEED, -1.0, 1.0)) - trim_beta
	return pilot.commands(s, clearance, air, offset, trim_beta)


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
