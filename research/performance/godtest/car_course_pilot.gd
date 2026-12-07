extends RefCounted
## Experimental car-course pilot. All commands go through GroundVehicleActivity's
## ordinary scripted_controls input; samples are the preceding accepted tick.
## Pace is a requested speed, not evidence that the vehicle achieved it.

const M := preload("res://physics/math3d.gd")
const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const PROFILE := "experimental-god-course-v1"
const COURSE_FORMAT := "openrc-godtest-course-v1"
const ROUTE_FORMAT := "openrc-godtest-car-route-v1"
const VEHICLES := ["mt8-bisonte", "monster-car-2"]
const COURSE_KEYS := ["format", "kind", "course_id", "mode", "pace", "target_speed_mps", "laps",
	"pace_min_ratio", "pace_max_ratio", "pace_hold_ticks", "min_airborne_ticks", "settle_ticks",
	"stop_speed_mps", "contact_policy"]
const DT := 1.0 / 240.0
const WAYPOINT_STEP_M := 0.5
const WAYPOINT_LOOKAHEAD := 8
## A discontinuity guard, not a measured speed limit or a physical validation.
const MAX_STEP_M := 0.25
const UPRIGHT_MIN := 0.90
const MAX_EPISODES := 64
const EPS := 1.0e-12
## Slow the final fast-circuit approach before the finish line; the authored
## tabletop begins only 0.775 m beyond that line on the stock course.
const FINISH_APPROACH_M := 4.0
const FINISH_APPROACH_SPEED_MPS := 1.1

var session: Node
var config: Dictionary = {}
var track: Dictionary = {}
var route: Dictionary = {}
var course_identity: Dictionary = {}
var vehicle_id := ""
var phase := "idle"
var start_tick := -1
var last_tick := -1
var deadline_ticks := 0
var updates := 0
var done := false
var reason := ""
var controls := {armed = true, reverse = false, steering = 0.0, throttle = 0.0, brake = 0.0}
var _subphases: Array[Dictionary] = []
var _gate_events: Array[Dictionary] = []
var _jump_episodes: Array[Dictionary] = []
var _waypoints := PackedFloat64Array()
var _next_gate := 0
var _previous_north := NAN
var _previous_east := NAN
var _was_airborne := false
var _episode_active := false
var _episode_start_tick := -1
var _episode_start_north := 0.0
var _episode_start_east := 0.0
var _episode_target := false
var _target_jump_qualified := false
var _feature_seen := false
var _exit_passed := false
var _settle_count := 0
var _settle_resets := 0
var _peak_speed := 0.0
var _speed_sum := 0.0
var _distance_m := 0.0
var _max_cross_track_m := 0.0
var _last_speed := 0.0
var _current_step := ""


static func _number(value: Variant) -> bool:
	return typeof(value) in [TYPE_FLOAT, TYPE_INT] and is_finite(float(value))


## The copied geometry is both a guidance contract and a reviewable input for an
## independent observer. Width applies to the center of the car, not its footprint.
static func route_contract(source: Dictionary, course: Dictionary) -> Dictionary:
	if not Track.valid(source) or str(source.get("id", "")) != "bisonte-dirt-circuit":
		return {}
	var cn := float(source.center_north_m)
	var ce := float(source.center_east_m)
	var straight := float(source.half_straight_m)
	var radius := float(source.radius_m)
	var half_width := float(source.lane_width_m) * 0.5
	var spawn := {}
	for item: Dictionary in source.spawns:
		if str(item.id) == "track_start":
			spawn = item
			break
	if spawn.is_empty():
		return {}
	# The start/finish gate lies ahead of the declared spawn on the south straight.
	var start_east := float(spawn.east_m) + 3.0
	if absf(float(spawn.north_m) - (cn - radius)) > 0.01 \
			or absf(wrapf(float(spawn.heading_rad) - PI * 0.5, -PI, PI)) > 0.01 \
			or start_east >= ce or start_east <= ce - straight:
		return {}
	var gates: Array[Dictionary] = []
	var mode := str(course.get("mode", ""))
	var target := {}
	if mode == "circuit":
		gates = [
			_gate("start", cn - radius, start_east, 0.0, 1.0, half_width),
			_gate("south_mid", cn - radius, ce, 0.0, 1.0, half_width),
			_gate("east_turn", cn, ce + straight + radius, 1.0, 0.0, half_width),
			_gate("north_mid", cn + radius, ce, 0.0, -1.0, half_width),
			_gate("west_turn", cn, ce - straight - radius, -1.0, 0.0, half_width),
			_gate("finish", cn - radius, start_east, 0.0, 1.0, half_width),
		]
	elif mode in ["tabletop", "step_up"]:
		var found := {}
		for item: Dictionary in source.ramps:
			if str(item.id) == mode:
				found = item
				break
		if found.is_empty() or absf(float(found.north_m) - (cn - radius)) > 0.01:
			return {}
		var entry_east := float(found.east_m) - 0.5 * float(found.deck_m) - float(found.approach_m)
		var exit_east := float(found.east_m) + 0.5 * float(found.deck_m) + float(found.descent_m)
		if entry_east <= float(spawn.east_m) or exit_east >= ce + straight:
			return {}
		target = {id = mode, north_m = float(found.north_m), east_m = float(found.east_m),
			entry_east_m = entry_east, exit_east_m = exit_east,
			takeoff_max_east_m = exit_east + 1.5, height_m = float(found.height_m)}
		gates = [_gate("feature_entry", cn - radius, entry_east, 0.0, 1.0, half_width),
			_gate("feature_exit", cn - radius, exit_east, 0.0, 1.0, half_width)]
	else:
		return {}
	return {format = ROUTE_FORMAT, course_id = str(source.id), mode = mode,
		center_north_m = cn, center_east_m = ce, half_straight_m = straight,
		radius_m = radius, corridor_half_width_m = half_width, max_step_m = MAX_STEP_M,
		spawn = spawn.duplicate(true), gates = gates, target = target,
		gate_rule = "directed_center_chord_half_open_strict_width_v1",
		corridor_rule = "stadium_centerline_distance_v1", upright_min = UPRIGHT_MIN}


static func _gate(id: String, north: float, east: float, normal_north: float, normal_east: float,
		half_width: float) -> Dictionary:
	return {id = id, north_m = north, east_m = east, normal_north = normal_north,
		normal_east = normal_east, half_width_m = half_width}


## Signed crossing of the infinite vertical gate plane, then strict horizontal
## aperture. This is a chord observation; it does not prove continuous motion
## between ticks. Return none for a segment outside the gate width.
static func gate_crossing(gate: Dictionary, n0: float, e0: float, n1: float, e1: float) -> Dictionary:
	var nn := float(gate.normal_north)
	var ne := float(gate.normal_east)
	var d0 := (n0 - float(gate.north_m)) * nn + (e0 - float(gate.east_m)) * ne
	var d1 := (n1 - float(gate.north_m)) * nn + (e1 - float(gate.east_m)) * ne
	var forward := d0 < 0.0 and d1 >= 0.0
	var backward := d0 > 0.0 and d1 <= 0.0
	if not forward and not backward:
		return {}
	var fraction := -d0 / (d1 - d0)
	var north := lerpf(n0, n1, fraction)
	var east := lerpf(e0, e1, fraction)
	var lateral := -(north - float(gate.north_m)) * ne + (east - float(gate.east_m)) * nn
	if absf(lateral) >= float(gate.half_width_m):
		return {}
	return {direction = "forward" if forward else "backward", fraction = fraction,
		north_m = north, east_m = east, lateral_m = lateral}


static func cross_track(route_value: Dictionary, north: float, east: float) -> float:
	var dn := north - float(route_value.center_north_m)
	var de := east - float(route_value.center_east_m)
	var excess := de - clampf(de, -float(route_value.half_straight_m), float(route_value.half_straight_m))
	return absf(sqrt(dn * dn + excess * excess) - float(route_value.radius_m))


func configure(owner: Node, field: Dictionary, _scenery: Dictionary, options: Dictionary) -> Dictionary:
	if session != null or not is_instance_valid(owner) or not owner.prepared or not owner.paused or owner.sim == null:
		return {ok = false, reason = "prepared paused car at its Ready menu required"}
	var selection: Variant = options.get("course")
	if not selection is Dictionary:
		return {ok = false, reason = "missing course configuration"}
	var candidate: Dictionary = selection.duplicate(true)
	for key: Variant in candidate:
		# GDScript dictionary literals use StringName keys; JSON supplies String.
		# Accept either spelling while still refusing all other key types.
		if typeof(key) not in [TYPE_STRING, TYPE_STRING_NAME] or str(key) not in COURSE_KEYS:
			return {ok = false, reason = "unknown course field"}
	for key: String in COURSE_KEYS:
		if key != "min_airborne_ticks" and not candidate.has(key):
			return {ok = false, reason = "missing course field: " + key}
	for key: String in ["format", "kind", "course_id", "mode", "pace", "contact_policy"]:
		if typeof(candidate.get(key)) != TYPE_STRING:
			return {ok = false, reason = "course string value is invalid: " + key}
	if str(candidate.get("format", "")) != COURSE_FORMAT or str(candidate.get("kind", "")) != "car_track" \
			or str(candidate.get("course_id", "")) != "bisonte-dirt-circuit" \
			or str(candidate.get("mode", "")) not in ["circuit", "tabletop", "step_up"] \
			or str(candidate.get("pace", "")) not in ["slow", "fast"] \
			or str(candidate.get("contact_policy", "")) != "reject_damage":
		return {ok = false, reason = "unsupported course configuration"}
	for key: String in ["target_speed_mps", "laps", "pace_min_ratio", "pace_max_ratio",
			"pace_hold_ticks", "settle_ticks", "stop_speed_mps"]:
		if not _number(candidate.get(key)):
			return {ok = false, reason = "course numeric value is invalid: " + key}
	var expected_speed := 2.3 if candidate.pace == "slow" else 4.55
	var minimum_air := 20 if candidate.mode != "circuit" and candidate.pace == "fast" else 0
	if not candidate.has("min_airborne_ticks") and candidate.mode != "circuit":
		return {ok = false, reason = "obstacle configuration requires min_airborne_ticks"}
	var requested_air: Variant = candidate.get("min_airborne_ticks", 0)
	if not _number(requested_air) or float(requested_air) != float(minimum_air) \
			or float(candidate.target_speed_mps) != expected_speed or float(candidate.laps) != 1.0 \
			or float(candidate.pace_min_ratio) != 0.9 or float(candidate.pace_max_ratio) != 1.3 \
			or float(candidate.pace_hold_ticks) != 120.0 \
			or float(candidate.settle_ticks) != 120.0 or float(candidate.stop_speed_mps) != 0.3:
		return {ok = false, reason = "course bounds or pace do not match the supported contract"}
	var vehicle := str(options.get("aircraft", ""))
	var identities: Dictionary = owner.identities_snapshot()
	if vehicle not in VEHICLES or str(identities.get("vehicle_id", "")) != vehicle \
			or str(owner.spawn_id) != "track_start" or not Track.matches_field(field) \
			or not _number(owner.fixed_dt()) or absf(float(owner.fixed_dt()) - DT) > EPS:
		return {ok = false, reason = "requested stock car, Club Field and track_start are required"}
	var snapshot: Dictionary = owner.course_snapshot()
	var source: Variant = snapshot.get("track", {})
	if not source is Dictionary:
		return {ok = false, reason = "authored track unavailable"}
	var geometry := route_contract(source, candidate)
	var identity: Variant = identities.get("course", {})
	if geometry.is_empty() or not identity is Dictionary or (identity as Dictionary).is_empty():
		return {ok = false, reason = "authored track or course identity invalid"}
	var timeout: Variant = options.get("phase_timeout_s", 180.0)
	if not _number(timeout) or float(timeout) < 1.0 or float(timeout) > 3600.0:
		return {ok = false, reason = "invalid course deadline"}
	session = owner
	vehicle_id = vehicle
	candidate["min_airborne_ticks"] = minimum_air
	config = candidate
	track = (source as Dictionary).duplicate(true)
	route = geometry.duplicate(true)
	course_identity = (identity as Dictionary).duplicate(true)
	deadline_ticks = ceili(float(timeout) / DT)
	_build_waypoints()
	return {ok = true, profile = PROFILE, experimental = true, family = "car", input_path = "scripted_controls",
		course = config.duplicate(true), course_identity = course_identity.duplicate(true),
		route_contract = route.duplicate(true)}


func begin_phase(requested: String) -> Dictionary:
	if requested != "car_course" or not is_instance_valid(session) or session.paused or phase != "idle" \
			or not session.prepared or not session.run_valid:
		return {ok = false, reason = "course requires its original running car session"}
	var state: PackedFloat64Array = session.sim.state
	var telemetry: Dictionary = session.telemetry_snapshot()
	if not _valid_sample(state, telemetry) or bool(telemetry.airborne) or not _wheel_supported(telemetry) \
			or cross_track(route, state[0], state[1]) >= float(route.corridor_half_width_m):
		return {ok = false, reason = "course must start supported inside the track corridor"}
	var damage_error := _damage_error(telemetry)
	if not damage_error.is_empty():
		return {ok = false, reason = damage_error}
	phase = requested
	start_tick = int(session.sim.tick)
	last_tick = start_tick - 1
	_previous_north = state[0]
	_previous_east = state[1]
	_was_airborne = false
	_change_subphase("lap" if config.mode == "circuit" else "approach", start_tick)
	return {ok = true, profile = PROFILE, experimental = true}


func car_controls(tick: int) -> Dictionary:
	if phase == "idle":
		return controls.duplicate(true)
	if done or not reason.is_empty():
		return {armed = true, reverse = false, steering = 0.0, throttle = 0.0, brake = 1.0}
	_sample(tick)
	return controls.duplicate(true)


func _sample(tick: int) -> void:
	if not is_instance_valid(session) or session.sim == null or not session.prepared or session.paused \
			or not session.run_valid or str(session.spawn_id) != "track_start" \
			or not str(session.fault_reason).is_empty() or not str(session.sim.fault_reason).is_empty():
		_fail("course session paused, changed, recovered or faulted")
		return
	if tick != last_tick + 1 or tick != int(session.sim.tick):
		_fail("course input skipped, repeated or reset an accepted tick")
		return
	last_tick = tick
	updates += 1
	if tick - start_tick >= deadline_ticks:
		_fail("course exceeded its simulation deadline")
		return
	var state: PackedFloat64Array = session.sim.state
	var telemetry: Dictionary = session.telemetry_snapshot()
	if not _valid_sample(state, telemetry):
		_fail("invalid accepted state or contact telemetry")
		return
	var damage_error := _damage_error(telemetry)
	if not damage_error.is_empty():
		_fail(damage_error)
		return
	var north := state[0]
	var east := state[1]
	var dn := north - _previous_north
	var de := east - _previous_east
	var distance := sqrt(dn * dn + de * de)
	if not is_finite(distance) or distance > MAX_STEP_M:
		_fail("course position is discontinuous")
		return
	_distance_m += distance
	var error := cross_track(route, north, east)
	_max_cross_track_m = maxf(_max_cross_track_m, error)
	if error >= float(route.corridor_half_width_m):
		_fail("car left the declared track-center corridor")
		return
	_last_speed = float(telemetry.speed_m_per_s)
	_peak_speed = maxf(_peak_speed, _last_speed)
	_speed_sum += _last_speed
	if _current_step != "stop_and_settle":
		_observe_gates(north, east, tick)
		if not reason.is_empty(): return
	if config.mode != "circuit":
		var feature := Track.sample(track, north, east)
		if _next_gate >= 1 and str(feature.get("feature_id", "")) == str(config.mode):
			_feature_seen = true
		if _exit_passed and not _feature_seen:
			_fail("target feature was not observed between its directed gates")
			return
	_observe_airborne(state, telemetry, tick)
	if not reason.is_empty(): return
	if config.mode == "circuit" and _next_gate == route.gates.size():
		_change_subphase("stop_and_settle", tick)
	elif config.mode != "circuit" and _exit_passed and _feature_seen \
			and (int(config.min_airborne_ticks) == 0 or _target_jump_qualified):
		_change_subphase("stop_and_settle", tick)
	elif config.mode != "circuit" and _exit_passed and int(config.min_airborne_ticks) > 0 \
			and east > float(route.target.takeoff_max_east_m) and not _episode_active and not _target_jump_qualified:
		_fail("target obstacle did not produce the required continuous jump")
		return
	if _current_step == "stop_and_settle":
		controls = {armed = true, reverse = false, steering = 0.0, throttle = 0.0, brake = 1.0}
		var qualifying := _last_speed <= float(config.stop_speed_mps) and _wheel_supported(telemetry) \
			and not bool(telemetry.airborne) and _upright(state) > UPRIGHT_MIN
		if qualifying:
			_settle_count += 1
		else:
			if _settle_count > 0: _settle_resets += 1
			_settle_count = 0
		if _settle_count >= int(config.settle_ticks):
			done = true
			_close_subphase("complete", tick)
	else:
		_guide(state, telemetry)
	_previous_north = north
	_previous_east = east


func _observe_gates(north: float, east: float, tick: int) -> void:
	var gates: Array = route.gates
	for index in gates.size():
		# The start and finish are intentionally the same physical line.
		if config.mode == "circuit" and ((index == gates.size() - 1 and _next_gate == 0) \
				or (index == 0 and _next_gate > 0)):
			continue
		var hit := gate_crossing(gates[index], _previous_north, _previous_east, north, east)
		if hit.is_empty(): continue
		if str(hit.direction) == "backward":
			_fail("course gate crossed in the wrong direction: " + str(gates[index].id))
			return
		if index != _next_gate:
			_fail("course gate crossed out of order: " + str(gates[index].id))
			return
		hit["id"] = str(gates[index].id)
		hit["tick"] = tick
		_gate_events.append(hit)
		_next_gate += 1
		if config.mode != "circuit":
			if index == 0: _change_subphase("traverse", tick)
			if index == 1: _exit_passed = true
		return


func _observe_airborne(state: PackedFloat64Array, telemetry: Dictionary, tick: int) -> void:
	var airborne := bool(telemetry.airborne)
	if airborne and not _was_airborne:
		if _jump_episodes.size() >= MAX_EPISODES:
			_fail("course jump episode bound reached")
			return
		_episode_active = true
		_episode_start_tick = tick
		_episode_start_north = state[0]
		_episode_start_east = state[1]
		_episode_target = config.mode != "circuit" and _next_gate >= 1 \
			and state[1] >= float(route.target.entry_east_m) \
			and state[1] <= float(route.target.takeoff_max_east_m)
	elif not airborne and _was_airborne:
		if not _episode_active or tick <= _episode_start_tick:
			_fail("invalid jump episode ordering")
			return
		var duration := tick - _episode_start_tick
		var qualified := _episode_target and duration >= int(config.min_airborne_ticks) \
			and int(config.min_airborne_ticks) > 0
		_jump_episodes.append({start_tick = _episode_start_tick, end_tick = tick, duration_ticks = duration,
			start_north_m = _episode_start_north, start_east_m = _episode_start_east,
			end_north_m = state[0], end_east_m = state[1], target = _episode_target, qualified = qualified})
		_target_jump_qualified = _target_jump_qualified or qualified
		_episode_active = false
	_was_airborne = airborne


func _guide(state: PackedFloat64Array, telemetry: Dictionary) -> void:
	var steering := 0.0
	if config.mode == "circuit":
		var nearest := 0
		var best := INF
		for index in int(_waypoints.size() / 2):
			var dn := _waypoints[index * 2] - state[0]
			var de := _waypoints[index * 2 + 1] - state[1]
			var distance := dn * dn + de * de
			if distance < best:
				best = distance
				nearest = index
		var target := (nearest + WAYPOINT_LOOKAHEAD) % int(_waypoints.size() / 2)
		var heading := atan2(_waypoints[target * 2 + 1] - state[1], _waypoints[target * 2] - state[0])
		var yaw := float(M.q_to_euler(state.slice(6, 10))[0])
		steering = clampf(wrapf(heading - yaw, -PI, PI) * 1.8, -1.0, 1.0)
	else:
		var yaw := float(M.q_to_euler(state.slice(6, 10))[0])
		var center_north := float(route.center_north_m) - float(route.radius_m)
		var heading := atan2(2.5, center_north - state[0])
		steering = clampf(wrapf(heading - yaw, -PI, PI) * 1.8, -0.5, 0.5)
	var throttle := 0.0
	var brake := 0.0
	if config.pace == "slow":
		# The nitro car's powertrain needs more throttle than the electric truck
		# to climb the first authored tabletop from this standing start.
		var drive := 0.70 if vehicle_id == "monster-car-2" else 0.35
		throttle = drive if float(telemetry.speed_m_per_s) < float(config.target_speed_mps) else 0.0
		brake = 0.05 if float(telemetry.speed_m_per_s) > 3.0 else 0.0
	else:
		throttle = clampf((float(config.target_speed_mps) - absf(state[3])) * 0.8, 0.0, 1.0)
		if _episode_active and _episode_target: throttle = 0.0
		# The final gate precedes the tabletop. At full circuit speed the
		# ordinary post-finish braking distance reaches it; reduce speed only
		# after the preceding gates, while still crossing the actual finish.
		if config.mode == "circuit" and _next_gate == route.gates.size() - 1 \
				and state[1] >= float(route.gates.back().east_m) - FINISH_APPROACH_M:
			var speed := float(telemetry.speed_m_per_s)
			brake = 0.5 if speed > FINISH_APPROACH_SPEED_MPS + 0.2 else 0.0
			throttle = 0.35 if speed < FINISH_APPROACH_SPEED_MPS else 0.0
	controls = {armed = true, reverse = false, steering = steering, throttle = throttle, brake = brake}


func _build_waypoints() -> void:
	_waypoints = PackedFloat64Array()
	var straight := 2.0 * float(route.half_straight_m)
	var arc := PI * float(route.radius_m)
	var length := 2.0 * (straight + arc)
	var count := ceili(length / WAYPOINT_STEP_M)
	for index in count:
		var distance := float(index) * WAYPOINT_STEP_M
		var n := float(route.center_north_m)
		var e := float(route.center_east_m)
		var r := float(route.radius_m)
		var half := float(route.half_straight_m)
		if distance < straight:
			n -= r
			e += -half + distance
		elif distance < straight + arc:
			var angle := -PI * 0.5 + (distance - straight) / r
			n += r * sin(angle)
			e += half + r * cos(angle)
		elif distance < 2.0 * straight + arc:
			n += r
			e += half - (distance - straight - arc)
		else:
			var angle := PI * 0.5 + (distance - 2.0 * straight - arc) / r
			n += r * sin(angle)
			e += -half + r * cos(angle)
		_waypoints.append(n)
		_waypoints.append(e)


static func _valid_sample(state: PackedFloat64Array, telemetry: Dictionary) -> bool:
	if state.size() != 13 or telemetry.get("ok") != true or not _number(telemetry.get("speed_m_per_s")) \
			or float(telemetry.speed_m_per_s) < 0.0 or typeof(telemetry.get("airborne")) != TYPE_BOOL:
		return false
	for value: float in state:
		if not is_finite(value): return false
	var qnorm := state[6] * state[6] + state[7] * state[7] + state[8] * state[8] + state[9] * state[9]
	if absf(qnorm - 1.0) > 0.0001: return false
	var wheels: Variant = telemetry.get("wheel_in_contact")
	var hull: Variant = telemetry.get("hull_in_contact")
	if typeof(wheels) != TYPE_PACKED_BYTE_ARRAY or wheels.size() != 4 or typeof(hull) != TYPE_PACKED_BYTE_ARRAY:
		return false
	var total := 0
	for value: int in wheels:
		if value not in [0, 1]: return false
		total += value
	for value: int in hull:
		if value not in [0, 1]: return false
		total += value
	return bool(telemetry.airborne) == (total == 0)


static func _wheel_supported(telemetry: Dictionary) -> bool:
	var wheels: PackedByteArray = telemetry.wheel_in_contact
	return wheels.count(1) > 0


static func _upright(state: PackedFloat64Array) -> float:
	return 1.0 - 2.0 * (state[7] * state[7] + state[8] * state[8])


static func _damage_error(telemetry: Dictionary) -> String:
	var damage: Variant = telemetry.get("damage")
	if not damage is Dictionary or str(damage.get("stage", "")) != "intact":
		return "car damage state is unavailable or not intact"
	for key: String in ["body_damage", "suspension_damage", "drive_scale"]:
		if not _number(damage.get(key)):
			return "car damage data is unavailable"
	if float(damage.body_damage) > EPS or float(damage.suspension_damage) > EPS \
			or float(damage.drive_scale) < 1.0 - EPS:
		return "car sustained damage"
	return ""


func _change_subphase(name_value: String, tick: int) -> void:
	if _current_step == name_value: return
	_close_subphase("complete", tick)
	_current_step = name_value
	_subphases.append({name = name_value, start_tick = tick, end_tick = -1, status = "running"})


func _close_subphase(status: String, tick: int) -> void:
	if _subphases.is_empty() or _subphases.back().status != "running": return
	_subphases.back()["end_tick"] = tick
	_subphases.back()["status"] = status


func _fail(message: String) -> void:
	if reason.is_empty():
		reason = message
		_close_subphase("failed", last_tick if last_tick >= 0 else start_tick)
	controls = {armed = true, reverse = false, steering = 0.0, throttle = 0.0, brake = 1.0}


func observe() -> Dictionary:
	return {profile = PROFILE, experimental = true, family = "car", phase = phase,
		phase_start_tick = start_tick, phase_end_tick = last_tick, tick = last_tick,
		pilot_updates = updates, done = done, failed = not reason.is_empty(), reason = reason,
		course = config.duplicate(true), course_identity = course_identity.duplicate(true),
		route_contract = route.duplicate(true), subphases = _subphases.duplicate(true),
		gate_events = _gate_events.duplicate(true), next_gate = _next_gate,
		completed_laps = 1 if config.get("mode", "") == "circuit" and _next_gate == route.get("gates", []).size() and _next_gate > 0 else 0,
		feature_seen = _feature_seen, feature_exit = _exit_passed, target_jump_qualified = _target_jump_qualified,
		jump_episodes = _jump_episodes.duplicate(true), jump_active = _episode_active,
		settle_ticks = _settle_count, settle_resets = _settle_resets,
		speed_mps = _last_speed, peak_speed_mps = _peak_speed,
		mean_sample_speed_mps = _speed_sum / float(updates) if updates > 0 else 0.0,
		distance_m = _distance_m, max_center_cross_track_m = _max_cross_track_m}
