extends RefCounted
## Commands for the ground, boat, airship, glider and floatplane activities' ordinary fixed-tick control inputs.
## Each input poll reads the body committed by the previous physics tick.

const M := preload("res://physics/math3d.gd")
const Manta := preload("res://data/boats/manta_720.gd")
const Cars := preload("res://vehicles/ground/vehicle_catalog.gd")
const InputAdapter := preload("../sustained_input.gd")
## Activities that fly an ordinary FlightSession. The pilot replaces its keyboard reader.
const FLIGHTS := {"glider_trainer": "glider", "heron-110-g30": "floatplane", "heron-110-n120": "floatplane",
	"heron-110-e6s": "floatplane"}
const MANEUVERS := {"car": "car_drive", "airship": "airship_cruise", "boat": "boat_oval",
	"glider": "glider_glide", "floatplane": "floatplane_taxi"}
const TAXI_MPS := 1.5
const MAX_TAXI_RISE_M := 0.3
const PROFILE := "experimental-god-activity-v1"
const DRIVE_PROFILE := "experimental-god-car-drive-v2"
const STOP_INTERVALS := 60
const MOVING_MPS := 0.35
const STOPPED_MPS := 0.30
const MIN_FORWARD_M := 0.5
const MIN_CRUISE_AGL_M := 1.0
# Stock Club figure eight: the lane over the tabletop crosses the centre along
# (0.6 north, 0.8 east), then joins the eastern turn 9.6 m past the crossing.
const TRACK_NORTH_M := 39.6
const TURN_EAST_M := 12.0
const TURN_RADIUS_M := 7.2
const LANE_TO_TURN_M := 9.6
# Lift-off window: 1 m before to 2 m past the tabletop, along the lane.
const LAUNCH_FROM_EAST_M := -5.6
const LAUNCH_TO_EAST_M := -3.2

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
var brake_entry_speed := 0.0
var previous_north := 0.0
var previous_east := 0.0
var brake_travel := 0.0
var stopping_distance := 0.0
var origin := PackedFloat64Array()
var initial_heading := 0.0
var forward_m := 0.0
var speed := 0.0
var peak_speed := 0.0
var min_agl := INF
var throttle := 0.0
var nitro_track := false
var route := ""
var steering := 0.0
var launch := -1
var launch_east := 0.0
var landing := -1
var landing_east := 0.0
var supported := false
var full_ticks := 0
var settled := false
var stopped_ticks := 0
var steer_ticks := 0
var entry := -1
var abeam := -1
var pitch := 0.0
var yaw := 0.0
var roll := 0.0
var max_rise := 0.0
var updates := 0
var done := false
var reason := ""


func _profile() -> String:
	return DRIVE_PROFILE if family == "car" and route.is_empty() else PROFILE


func configure(owner: Node, _field: Dictionary, _scenery: Dictionary, options: Dictionary) -> Dictionary:
	var vehicle := str(options.get("aircraft", ""))
	if not is_instance_valid(owner) or owner.sim == null:
		return {ok = false, reason = "prepared activity at its Ready menu required"}
	if FLIGHTS.has(vehicle):
		if not owner.is_flyable() or not owner.sim.paused or owner.sim.tick != 0 or owner.radio.connected \
				or owner.aircraft.model.id != vehicle:
			return {ok = false, reason = "requires the selected flight, paused before its first tick with the keyboard"}
		family = FLIGHTS[vehicle]
	elif not owner.prepared or not owner.paused:
		return {ok = false, reason = "prepared activity at its Ready menu required"}
	elif Cars.contains(vehicle):
		if owner.identities_snapshot().get("vehicle_id") != vehicle:
			return {ok = false, reason = "prepared car differs from requested car"}
		family = "car"
		nitro_track = vehicle == "monster-car-2" and owner.spawn_id == "track_start"
	elif vehicle == Manta.SPRINT or Manta.is_manta(vehicle):
		if owner.course == null or owner.course.slalom or owner.sim.model.identity.vehicle != vehicle:
			return {ok = false, reason = "requires the selected boat in an oval trial"}
		family = "boat"
	elif vehicle == "rc-blimp-5m":
		if owner.options.start != "air" or float(owner.options.wind_speed_mps) != 0.0:
			return {ok = false, reason = "airship cruise requires a calm airborne release"}
		family = "airship"
	else:
		return {ok = false, reason = "unknown activity vehicle"}
	var seconds := float(options.get("sample_s", 4.0))
	if not is_finite(seconds) or seconds < 2.0 or seconds > 8.0:
		return {ok = false, reason = "activity motion sample must be between 2 and 8 seconds"}
	if options.get("id") in ["bisonte-ramp", "bisonte-ramp-full", "blimp-turn"]:
		route = options.id
		if route == "blimp-turn":
			if family != "airship": return {ok = false, reason = "requires stock blimp"}
		elif options.aircraft != "mt8-bisonte" or owner.spawn_id != "track_start":
			return {ok = false, reason = "requires Bisonte south track start"}
		else:
			var track: Dictionary = owner.course_snapshot().get("track", {})
			if track.get("layout") != "figure_eight_v1" \
					or track.get("center_north_m") != TRACK_NORTH_M or track.get("center_east_m") != 0.0 \
					or track.get("radius_m") != TURN_RADIUS_M or track.get("half_straight_m") != TURN_EAST_M \
					or not track.ramps.any(func(r: Dictionary) -> bool: return r.id == "tabletop" and r.north_m == 36.0 and r.east_m == -4.8):
				return {ok = false, reason = "requires stock tabletop and eastern hairpin"}
	session = owner
	required_ticks = ceili(seconds * 240.0)
	deadline_ticks = ceili(float(options.get("phase_timeout_s", 180.0)) * 240.0)
	if not route.is_empty(): deadline_ticks = mini(deadline_ticks, 240 * (40 if family == "airship" else 20))
	return {ok = true, profile = _profile(), experimental = true, family = family,
		input_path = "keyboard" if FLIGHTS.has(vehicle) else "scripted_controls" if family == "car" else "scripted_sticks"}


func begin_phase(requested: String) -> Dictionary:
	if not is_instance_valid(session) or _paused() or phase != "idle" or requested != MANEUVERS.get(family):
		return {ok = false, reason = "motion requires the selected running activity"}
	var state: PackedFloat64Array = session.sim.state
	if state.size() != 13:
		return {ok = false, reason = "missing accepted rigid-body state"}
	origin = state.slice(0, 3)
	initial_heading = M.q_to_euler(state.slice(6, 10))[0]
	phase = requested
	start_tick = session.sim.tick
	last_tick = start_tick - 1
	return {ok = true, profile = _profile(), experimental = true}


func car_controls(tick: int) -> Dictionary:
	_sample(tick)
	return {armed = true, reverse = false, steering = steering, throttle = throttle,
		brake = 1.0 if brake_start >= 0 or not reason.is_empty() else 0.0}


func boat_sticks(tick: int) -> PackedFloat64Array:
	_sample(tick)
	return PackedFloat64Array([throttle, steering])


## Follow the tangent to the nearest straight or semicircle, correcting lateral error.
static func oval_steer(body: PackedFloat64Array) -> float:
	var north := body[0] - 110.0
	var east := body[1] - 125.0
	var offset := east - clampf(east, -14.0, 14.0)
	var distance := sqrt(offset * offset + north * north)
	var desired := atan2(-north, offset) - atan((distance - 8.0) / 3.0)
	var yaw := atan2(2.0 * (body[6] * body[9] + body[7] * body[8]),
			1.0 - 2.0 * (body[8] * body[8] + body[9] * body[9]))
	var feedforward := -0.78 if absf(east) > 14.0 else 0.0
	return clampf(feedforward + 2.4 * wrapf(desired - yaw, -PI, PI), -1.0, 1.0)


func airship_sticks(tick: int) -> PackedFloat64Array:
	_sample(tick)
	return PackedFloat64Array([0.0, pitch, yaw, throttle])


## The glider and the Heron read the keyboard seam once before each tick.
func read_raw() -> Dictionary:
	var neutral := {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}
	if not is_instance_valid(session) or session.sim == null: return neutral
	_sample(session.sim.tick)
	var converted: Dictionary = InputAdapter.keyboard_sample({roll = roll, pitch = pitch, yaw = yaw, throttle = throttle},
			float(session.commands.throttle), session.sim.dt())
	if not converted.ok:
		reason = str(converted.reason)
		return neutral
	return converted.raw


func _paused() -> bool:
	return session.sim.paused if family in ["glider", "floatplane"] else session.paused


func _sample(tick: int) -> void:
	roll = 0.0
	throttle = 0.0
	steering = 0.0
	pitch = 0.0
	yaw = 0.0
	if phase == "idle" or done or not reason.is_empty() or _paused():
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
	if family == "floatplane":
		max_rise = maxf(max_rise, origin[2] - state[2])
		if max_rise > MAX_TAXI_RISE_M:
			reason = "floatplane left the water while taxiing"
			return
	if family in ["airship", "glider"]:
		var ground: PackedFloat64Array = session.environment.ground(state[0], state[1])
		if ground.is_empty() or not is_finite(-state[2] - ground[0]):
			reason = family + " terrain height unavailable"
			return
		min_agl = minf(min_agl, -state[2] - ground[0])
		if min_agl < MIN_CRUISE_AGL_M:
			reason = family + " came too close to the ground"
			return
	if tick - start_tick >= deadline_ticks:
		reason = "activity motion exceeded its simulation deadline"
		return
	if brake_start >= 0:
		brake_ticks = tick - brake_start
		if route.is_empty():
			_check_drive_stop(state, euler)
		else:
			stopped_ticks = stopped_ticks + 1 if speed <= STOPPED_MPS else 0
			done = stopped_ticks >= 60 and forward_m >= MIN_FORWARD_M
		return
	# Count only consecutive intervals with observed movement at both ends.
	if speed >= MOVING_MPS:
		if moving_since < 0:
			moving_since = tick
		motion_ticks = tick - moving_since
	else:
		moving_since = -1
		motion_ticks = 0
	if family == "boat":
		if session.course.invalid or session.sim.modes[0] != 0:
			reason = "invalid oval or disabled boat"
			return
		done = motion_ticks >= required_ticks and session.course.next >= 3
		throttle = 0.88
		steering = oval_steer(state)
		return
	if not route.is_empty():
		if route == "blimp-turn":
			_blimp_turn(tick, state, euler, velocity)
		else:
			_ramp(tick, state, euler)
		return
	if motion_ticks >= required_ticks and forward_m >= MIN_FORWARD_M:
		if family == "car":
			brake_start = tick
			brake_entry_speed = speed
			previous_north = state[0]
			previous_east = state[1]
		else:
			done = true
		return
	if family == "car":
		# The Nitro approaches the dirt tabletop from a short run-up.
		throttle = clampf(0.8 * (3.3 - speed), 0.0, 1.0) if nitro_track else clampf(0.40 * (2.0 - speed), 0.0, 0.75)
	elif family == "glider":
		# A calm trimmed glide needs no elevator. Hold the heading with a shallow bank.
		roll = clampf(1.2 * wrapf(initial_heading - euler[0], -PI, PI) - 1.5 * euler[2], -0.4, 0.4)
	elif family == "floatplane":
		yaw = clampf(2.0 * wrapf(initial_heading - euler[0], -PI, PI), -0.6, 0.6)
		throttle = clampf(0.12 + 0.25 * (TAXI_MPS - speed), 0.0, 0.45)
	else:
		# The blimp's ordinary pitch mix vectors the motors and moves the elevator.
		pitch = clampf(-0.03 * rad_to_deg(euler[1]) + 0.3 * velocity[2], -0.5, 0.5)
		yaw = clampf(0.04 * rad_to_deg(wrapf(initial_heading - euler[0], -PI, PI)), -0.5, 0.5)
		throttle = clampf(0.9 - 0.18 * speed, 0.35, 0.9)


# Measure the horizontal path up to the first supported low-speed sample
# that holds for a quarter second. A bounce or rollback restarts the hold.
func _check_drive_stop(state: PackedFloat64Array, euler: PackedFloat64Array) -> void:
	brake_travel += sqrt((state[0] - previous_north) ** 2 + (state[1] - previous_east) ** 2)
	previous_north = state[0]
	previous_east = state[1]
	if speed > STOPPED_MPS or cos(euler[1]) * cos(euler[2]) < 0.9:
		stopped_ticks = 0
		return
	var contact: Dictionary = session.telemetry_snapshot()
	if contact.wheel_in_contact.count(1) < 2 or contact.wall_contact_count > 0:
		stopped_ticks = 0
		return
	if stopped_ticks == 0:
		stopping_distance = brake_travel
	stopped_ticks += 1
	# Include both endpoints of the 60 accepted intervals.
	done = stopped_ticks > STOP_INTERVALS and forward_m >= MIN_FORWARD_M


func _ramp(tick: int, state: PackedFloat64Array, euler: PackedFloat64Array) -> void:
	var north := state[0]
	var east := state[1]
	if not (30.0 < north and north < 49.0 and -10.0 <= east and east < 22.0):
		reason = "left dirt circuit"
		return
	if landing < 0:
		var report: Dictionary = session.telemetry_snapshot()
		var wheels: int = report.wheel_in_contact.count(1)
		if east < LAUNCH_FROM_EAST_M and wheels > 0: supported = true
		if supported and east > LAUNCH_FROM_EAST_M and report.airborne and wheels == 0 and report.hull_in_contact.count(1) == 0:
			if launch < 0:
				launch = tick
				launch_east = east
			return
		if launch >= 0:
			if tick - launch < 20 or (wheels == 0 and report.hull_in_contact.count(1) == 0):
				reason = "tabletop jump too short or landing unsupported"
				return
			landing = tick
			landing_east = east
		elif east > LAUNCH_TO_EAST_M:
			reason = "missed tabletop launch"
		else:
			var right_of_lane := 0.6 * east - 0.8 * (north - TRACK_NORTH_M)
			var approach := atan2(0.8, 0.6) - atan2(right_of_lane, 3.0)
			steering = clampf(1.6 * wrapf(approach - euler[0], -PI, PI), -0.5, 0.5)
			throttle = 1.0 if route == "bisonte-ramp-full" else clampf((4.55 - absf(state[3])) * 0.8, 0.0, 1.0)
			if throttle == 1.0: full_ticks += 1
		return
	if not settled:
		if tick - landing < 120: return
		if session.telemetry_snapshot().wheel_in_contact.count(1) < 2 or cos(euler[1]) * cos(euler[2]) < 0.9:
			if tick - landing > 360: reason = "failed to settle upright after tabletop"
			return
		settled = true
	# Follow a point three metres ahead along the lane and the eastern turn.
	var joint := atan2(-0.6, 0.8)
	var angle := atan2(east - TURN_EAST_M, north - TRACK_NORTH_M)
	var ahead := 0.6 * (north - TRACK_NORTH_M) + 0.8 * east + 3.0
	if ahead - 3.0 > LANE_TO_TURN_M or east > TURN_EAST_M:
		ahead = LANE_TO_TURN_M + TURN_RADIUS_M * (angle - joint) + 3.0
	var target_n := TRACK_NORTH_M + 0.6 * ahead
	var target_e := 0.8 * ahead
	if ahead > LANE_TO_TURN_M:
		var aim := joint + (ahead - LANE_TO_TURN_M) / TURN_RADIUS_M
		target_n = TRACK_NORTH_M + TURN_RADIUS_M * cos(aim)
		target_e = TURN_EAST_M + TURN_RADIUS_M * sin(aim)
	var error := wrapf(atan2(target_e - east, target_n - north) - euler[0], -PI, PI)
	steering = clampf(error * 1.8, -1.0, 1.0)
	if steering > 0.1: steer_ticks += 1
	throttle = clampf(0.4 * (2.5 - speed), 0.0, 0.75)
	if east > TURN_EAST_M and entry < 0: entry = tick
	if entry >= 0 and north < TRACK_NORTH_M and east > 15.0 and steer_ticks >= 60 and motion_ticks >= required_ticks:
		brake_start = tick
		throttle = 0.0


func _blimp_turn(tick: int, state: PackedFloat64Array, euler: PackedFloat64Array, velocity: PackedFloat64Array) -> void:
	if state[0] ** 2 + state[1] ** 2 > 50.0 ** 2 or min_agl < 3.0:
		reason = "blimp left local flight envelope"
		return
	if forward_m >= 10.0 and entry < 0: entry = tick
	var heading := initial_heading
	if entry >= 0:
		heading += minf(PI, (tick - entry) / 240.0 * 0.28)
	var error := wrapf(heading - euler[0], -PI, PI)
	yaw = clampf(2.3 * error - 0.45 * state[12], -0.8, 0.8)
	pitch = clampf(-0.03 * rad_to_deg(euler[1]) + 0.3 * velocity[2] + 0.08 * (9.0 + state[2]), -0.6, 0.6)
	throttle = clampf(0.9 - 0.18 * speed, 0.35, 0.9)
	if yaw > 0.1: steer_ticks += 1
	if entry >= 0 and state[0] < origin[0] - 10.0 and velocity[1] < -0.5:
		if abeam < 0: abeam = tick
		if forward_m < 8.0: throttle = 0.15
		if forward_m < 4.0:
			if forward_m < MIN_FORWARD_M or state[0] ** 2 + state[1] ** 2 > 12.0 ** 2:
				reason = "blimp missed the return gate near the pilot"
			elif motion_ticks >= required_ticks and steer_ticks > 60:
				done = true


func observe() -> Dictionary:
	var result := {profile = _profile(), experimental = true, family = family, phase = phase,
		phase_start_tick = start_tick, phase_end_tick = last_tick, tick = last_tick,
		required_motion_ticks = required_ticks, motion_ticks = motion_ticks, brake_ticks = brake_ticks,
		forward_displacement_m = forward_m, peak_speed_mps = peak_speed, speed_mps = speed,
		min_agl_m = min_agl if is_finite(min_agl) else null, pilot_updates = updates,
		done = done, failed = not reason.is_empty(), reason = reason}
	if family == "floatplane":
		result.max_rise_m = max_rise
	if family == "boat":
		result.gates = session.course.next
		if session.sim.model.identity.vehicle == Manta.NITRO:
			result.fuel_ml = session.sim.continuous[2] * session.spec.capacity
		else:
			result.charge = session.sim.continuous[2]
	if _profile() == DRIVE_PROFILE:
		result.brake_entry_mps = brake_entry_speed
		result.braking_distance_m = stopping_distance
		result.stopped_ticks = stopped_ticks
	if not route.is_empty():
		result.maneuver = {id = route, entry_tick = entry, steer_ticks = steer_ticks}
		if family == "airship":
			result.maneuver.abeam_tick = abeam
		else:
			result.maneuver.merge({launch_tick = launch, landing_tick = landing, launch_east_m = launch_east,
				landing_east_m = landing_east, settled = settled, full_ticks = full_ticks, stopped_ticks = stopped_ticks})
	return result
