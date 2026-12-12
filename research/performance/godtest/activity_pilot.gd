extends RefCounted
## Commands for the ground and airship activities' ordinary fixed-tick control inputs.
## Each input poll reads the body committed by the previous physics tick.

const M := preload("res://physics/math3d.gd")
const PROFILE := "experimental-god-activity-v1"
const MOVING_MPS := 0.35
const STOPPED_MPS := 0.30
const MIN_FORWARD_M := 0.5
const MIN_CRUISE_AGL_M := 1.0

var session: Node
var family := ""
var phase := "idle"
var required_ticks := 0
var deadline_ticks := 0
var start_tick := -1
var last_tick := -1
var moving_since := -1
var motion_ticks := 0
var brake_start := -1
var brake_ticks := 0
var origin := PackedFloat64Array()
var initial_heading := 0.0
var forward_m := 0.0
var speed := 0.0
var peak_speed := 0.0
var min_agl := INF
var throttle := 0.0
var nitro_track := false
var pitch := 0.0
var yaw := 0.0
var updates := 0
var done := false
var reason := ""


func configure(owner: Node, _field: Dictionary, _scenery: Dictionary, options: Dictionary) -> Dictionary:
	if not is_instance_valid(owner) or not owner.prepared or not owner.paused or owner.sim == null:
		return {ok = false, reason = "prepared activity at its Ready menu required"}
	match str(options.get("aircraft", "")):
		"mt8-bisonte", "monster-car-2":
			if owner.identities_snapshot().get("vehicle_id") != options.aircraft:
				return {ok = false, reason = "prepared car differs from requested car"}
			family = "car"
			nitro_track = options.aircraft == "monster-car-2" and owner.spawn_id == "track_start"
		"rc-blimp-5m":
			if owner.options.start != "air" or float(owner.options.wind_speed_mps) != 0.0:
				return {ok = false, reason = "airship cruise requires a calm airborne release"}
			family = "airship"
		_:
			return {ok = false, reason = "unknown activity vehicle"}
	var seconds := float(options.get("sample_s", 4.0))
	if not is_finite(seconds) or seconds < 2.0 or seconds > 8.0:
		return {ok = false, reason = "activity motion sample must be between 2 and 8 seconds"}
	session = owner
	required_ticks = ceili(seconds * 240.0)
	deadline_ticks = ceili(float(options.get("phase_timeout_s", 180.0)) * 240.0)
	return {ok = true, profile = PROFILE, experimental = true, family = family,
		input_path = "scripted_controls" if family == "car" else "scripted_sticks"}


func begin_phase(requested: String) -> Dictionary:
	var expected := "car_drive" if family == "car" else "airship_cruise"
	if not is_instance_valid(session) or session.paused or phase != "idle" or requested != expected:
		return {ok = false, reason = "motion requires the selected running activity"}
	var state: PackedFloat64Array = session.sim.state
	if state.size() != 13:
		return {ok = false, reason = "missing accepted rigid-body state"}
	origin = state.slice(0, 3)
	initial_heading = M.q_to_euler(state.slice(6, 10))[0]
	phase = requested
	start_tick = session.sim.tick
	last_tick = start_tick - 1
	return {ok = true, profile = PROFILE, experimental = true}


func car_controls(tick: int) -> Dictionary:
	_sample(tick)
	return {armed = true, reverse = false, steering = 0.0, throttle = throttle,
		brake = 1.0 if brake_start >= 0 or not reason.is_empty() else 0.0}


func airship_sticks(tick: int) -> PackedFloat64Array:
	_sample(tick)
	return PackedFloat64Array([0.0, pitch, yaw, throttle])


func _sample(tick: int) -> void:
	throttle = 0.0
	pitch = 0.0
	yaw = 0.0
	if phase == "idle" or done or not reason.is_empty() or session.paused:
		return
	if tick != last_tick + 1 or tick != session.sim.tick:
		reason = "activity input skipped or repeated an accepted tick"
		return
	last_tick = tick
	updates += 1
	var state: PackedFloat64Array = session.sim.state
	var attitude := state.slice(6, 10)
	var velocity: PackedFloat64Array = M.q_rotate(attitude, state.slice(3, 6))
	var euler: PackedFloat64Array = M.q_to_euler(attitude)
	speed = sqrt(velocity[0] ** 2 + velocity[1] ** 2)
	forward_m = (state[0] - origin[0]) * cos(initial_heading) + (state[1] - origin[1]) * sin(initial_heading)
	if not is_finite(speed) or not is_finite(forward_m) or not is_finite(euler[2]) or absf(euler[2]) > 0.8:
		reason = "invalid activity motion or excessive bank"
		return
	peak_speed = maxf(peak_speed, speed)
	if family == "airship":
		var ground: PackedFloat64Array = session.environment.ground(state[0], state[1])
		if ground.is_empty() or not is_finite(-state[2] - ground[0]):
			reason = "airship terrain height unavailable"
			return
		min_agl = minf(min_agl, -state[2] - ground[0])
		if min_agl < MIN_CRUISE_AGL_M:
			reason = "airship left the airborne cruise envelope"
			return
	if tick - start_tick >= deadline_ticks:
		reason = "activity motion exceeded its simulation deadline"
		return
	if brake_start >= 0:
		brake_ticks = tick - brake_start
		done = brake_ticks > 0 and speed <= STOPPED_MPS and forward_m >= MIN_FORWARD_M
		return
	# Count only consecutive intervals with observed movement at both ends.
	if speed >= MOVING_MPS:
		if moving_since < 0:
			moving_since = tick
		motion_ticks = tick - moving_since
	else:
		moving_since = -1
		motion_ticks = 0
	if motion_ticks >= required_ticks and forward_m >= MIN_FORWARD_M:
		if family == "car":
			brake_start = tick
		else:
			done = true
		return
	if family == "car":
		# The Nitro approaches the dirt tabletop from a short run-up.
		throttle = clampf(0.8 * (3.3 - speed), 0.0, 1.0) if nitro_track else clampf(0.40 * (2.0 - speed), 0.0, 0.75)
	else:
		# The blimp's ordinary pitch mix vectors the motors and moves the elevator.
		pitch = clampf(-0.03 * rad_to_deg(euler[1]) + 0.3 * velocity[2], -0.5, 0.5)
		yaw = clampf(0.04 * rad_to_deg(wrapf(initial_heading - euler[0], -PI, PI)), -0.5, 0.5)
		throttle = clampf(0.9 - 0.18 * speed, 0.35, 0.9)


func observe() -> Dictionary:
	return {profile = PROFILE, experimental = true, family = family, phase = phase,
		phase_start_tick = start_tick, phase_end_tick = last_tick, tick = last_tick,
		required_motion_ticks = required_ticks, motion_ticks = motion_ticks, brake_ticks = brake_ticks,
		forward_displacement_m = forward_m, peak_speed_mps = peak_speed, speed_mps = speed,
		min_agl_m = min_agl if is_finite(min_agl) else null, pilot_updates = updates,
		done = done, failed = not reason.is_empty(), reason = reason}
