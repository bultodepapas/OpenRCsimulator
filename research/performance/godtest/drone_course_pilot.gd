extends RefCounted
## Experimental course guidance through the ordinary multirotor keyboard input seam.
## It observes accepted simulation frames and race events; it never writes simulation state.
## The horizontal controller is adapted from tests/test_race_session.gd's deterministic pilot.

const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const FC := preload("res://physics/multirotor/flight_controller.gd")
const ActuatorMap := preload("res://physics/multirotor/actuator_map.gd")
const Track := preload("res://sim/race/track.gd")
const PROFILE := "experimental-god-course-v1"
const COURSE_FORMAT := "openrc-godtest-course-v1"
const DRONE := "openrc-fpv5-x1"
const COURSE_IDS := ["openrc-practice-oval-1", "openrc-tower-sprint-1"]
const COURSE_KEYS := ["format", "kind", "course_id", "mode", "laps", "target_speed_mps", "contact_policy"]
const G := 9.80665
const K_CROSS := 1.5
const MAX_CROSS_MPS := 3.0
const K_VELOCITY := 2.5
const MAX_ACCEL_MPS2 := 6.0
const BRAKE_MPS2 := 3.0
const MIN_CORNER_MPS := 1.5
const SWITCH_M := 0.25
const TURN_MPS2 := 4.0
const CORNER_MPS := 6.0

var session: Node
var activity: Node
var course_spec := {}
var phase := "idle"
var phase_start_tick := -1
var phase_end_tick := -1
var pilot_updates := 0
var done := false
var failed := false
var reason := ""
var subphases: Array[Dictionary] = []
var route: Array[PackedFloat64Array] = [] # north, east and world-up, all metres
var route_index := 0
var origin := PackedFloat64Array()
var airborne := false
var arm_sequence := 0
var last_tick := -1
var deadline_ticks := 0
var gate_count := 0
var gate_ids: Array[String] = []
var accepted_gates: Array[Dictionary] = []
var accepted_laps: Array[Dictionary] = []
var attempt := -1
var countdown_seen := false
var go_seen := false
var finished_seen := false
var completion_pending := false
var completion_tick := -1
var event_ids := {}
var contact_count := 0
var max_speed_mps := 0.0
var last_agl_m := 0.0
var last_target_agl_m := 0.0
var last_packet := {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}


## Validate the entire versioned course choice before changing the activity.
static func _course_option(options: Dictionary) -> Dictionary:
	var value: Variant = options.get("course")
	if typeof(value) != TYPE_DICTIONARY:
		return {ok = false, reason = "course object required"}
	var course: Dictionary = value
	if course.size() != COURSE_KEYS.size() or not course.has_all(COURSE_KEYS):
		return {ok = false, reason = "course must contain exactly the declared fields"}
	if course.format != COURSE_FORMAT or course.kind != "drone_race" or course.course_id not in COURSE_IDS:
		return {ok = false, reason = "unsupported course format, kind or id"}
	if course.mode not in ["lap", "race"] or typeof(course.laps) not in [TYPE_INT, TYPE_FLOAT] \
			or not is_finite(float(course.laps)) or float(course.laps) != (1.0 if course.mode == "lap" else 3.0):
		return {ok = false, reason = "lap requires one lap; race requires three"}
	if typeof(course.target_speed_mps) not in [TYPE_INT, TYPE_FLOAT] \
			or not is_finite(float(course.target_speed_mps)) or float(course.target_speed_mps) != 7.0 \
			or course.contact_policy != "reject":
		return {ok = false, reason = "course requires target speed 7 m/s and reject-contact policy"}
	return {ok = true, course = course.duplicate(true)}


## Select a shipped course through the Ready menu's ordinary course action, before identity is recorded.
static func prepare_activity(target: Node, options: Dictionary) -> Dictionary:
	var checked := _course_option(options)
	if not checked.ok:
		return checked
	if not is_instance_valid(target) or target.get("session") == null or not target.session.prepared \
			or not target.session.paused or int(target.session.sim.tick) != 0 \
			or str(target.get("vehicle_id")) != DRONE or target.input.radio.connected \
			or target.scripted_pilot.is_valid() or target.hud == null or not target.hud.menu_visible:
		return {ok = false, reason = "prepared, paused drone Ready menu with keyboard input required"}
	var requested := str(checked.course.course_id)
	if str(target.session.course.get("track_id", "")) != requested:
		target.cycle_course()
	if not target.session.prepared or not target.session.paused or int(target.session.sim.tick) != 0 \
			or target.session.race == null or str(target.session.course.get("track_id", "")) != requested \
			or not target.hud.menu_visible:
		return {ok = false, reason = "requested course was not prepared on the Ready pad"}
	return {ok = true, course_id = requested, course_identity = str(target.session.course.get("identity", ""))}


func configure(owner: Node, _field: Dictionary, _scenery: Dictionary, options: Dictionary) -> Dictionary:
	var checked := _course_option(options)
	if not checked.ok:
		return checked
	if is_instance_valid(session):
		return {ok = false, reason = "pilot already configured"}
	if not is_instance_valid(owner) or not owner.prepared or not owner.paused or owner.sim == null \
			or owner.race == null or not owner.crash.is_empty() or not str(owner.fault_reason).is_empty() \
			or int(owner.sim.tick) != 0 or not is_finite(float(owner.sim.dt())) \
			or absf(float(owner.sim.dt()) - 1.0 / 240.0) > 1.0e-12 \
			or str(options.get("aircraft", "")) != DRONE or str(options.get("start", "")) != "runway" \
			or str(options.get("landscape", "")) != "club_field" or str(options.get("weather", "")) != "calm" \
			or str(owner.options.get("start", "")) != "pad" or str(owner.options.get("throttle_policy", "")) != "rate" \
			or float(owner.options.get("wind_speed_mps", -1.0)) != 0.0 \
			or str(owner.course.get("track_id", "")) != str(checked.course.course_id):
		return {ok = false, reason = "calm, keyboard-rate drone on the requested course pad required"}
	var gates: Variant = owner.course.get("gates")
	if typeof(gates) != TYPE_ARRAY or gates.is_empty() or str(owner.course.get("identity", "")).is_empty():
		return {ok = false, reason = "prepared course and gate identity required"}
	var ids: Array[String] = []
	var geometry: Array[Dictionary] = []
	for entry: Variant in gates:
		if typeof(entry) != TYPE_DICTIONARY or str(entry.get("id", "")).is_empty() \
				or str(entry.id) in ids:
			return {ok = false, reason = "invalid prepared gate geometry"}
		for key: String in ["c", "n", "u", "v"]:
			var vector: Variant = entry.get(key)
			if typeof(vector) != TYPE_PACKED_FLOAT64_ARRAY or vector.size() != 3:
				return {ok = false, reason = "prepared gate vectors must be float64 triplets"}
			for component: float in vector:
				if not is_finite(component): return {ok = false, reason = "nonfinite gate vector"}
		for key: String in ["w", "h"]:
			var extent: Variant = entry.get(key)
			if typeof(extent) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(extent)) or float(extent) <= 0.0:
				return {ok = false, reason = "invalid prepared gate half-extent"}
		ids.append(str(entry.id))
		geometry.append({id = str(entry.id), c = Array(entry.c), n = Array(entry.n), u = Array(entry.u),
			v = Array(entry.v), w = float(entry.w), h = float(entry.h)})
	var timeout: Variant = options.get("phase_timeout_s", 180.0)
	if typeof(timeout) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(timeout)) or float(timeout) <= 0.0:
		return {ok = false, reason = "finite positive phase timeout required"}
	var identity: Dictionary = owner.identity().get("race", {})
	if str(identity.get("course", "")) != str(owner.course.identity) \
			or str(identity.get("ruleset", "")) != Track.RULESET \
			or str(identity.get("path_policy", "")) != Track.PATH_POLICY:
		return {ok = false, reason = "prepared race identity does not match the supported rules"}
	var pad: Dictionary = owner.course.get("pad", {})
	if not pad.has_all(["north", "east"]) or not is_finite(float(pad.north)) \
			or not is_finite(float(pad.east)) or owner.sim.state.size() < RB.SIZE:
		return {ok = false, reason = "course pad or accepted flight state unavailable"}
	session = owner
	course_spec = checked.course
	gate_ids = ids
	gate_count = ids.size()
	deadline_ticks = ceili(float(timeout) * 240.0)
	origin = PackedFloat64Array([float(pad.north), float(pad.east), -float(gates[0].c[2])])
	for _lap: int in int(course_spec.laps):
		for gate: Dictionary in gates:
			var height := -float(gate.c[2])
			route.append(PackedFloat64Array([gate.c[0] - 4.0 * gate.n[0], gate.c[1] - 4.0 * gate.n[1], height]))
			route.append(PackedFloat64Array([gate.c[0] + 3.0 * gate.n[0], gate.c[1] + 3.0 * gate.n[1], height]))
	return {ok = true, profile = PROFILE, family = "drone", experimental = true, input_path = "keyboard",
		course_id = course_spec.course_id, course_identity = str(owner.course.identity),
		mode = course_spec.mode, requested_laps = int(course_spec.laps), target_speed_mps = 7.0,
		contact_policy = "reject", evidence_identity = {course_id = course_spec.course_id,
			course_identity = str(owner.course.identity), gate_ids = gate_ids.duplicate(), gates = geometry,
			ruleset = str(identity.ruleset), path_policy = str(identity.path_policy)}}


func bind_activity(target: Node) -> Dictionary:
	if not is_instance_valid(session) or not is_instance_valid(target) or target.get("session") != session \
			or target.input.radio.connected or target.scripted_pilot.is_valid() \
			or target.input.flight_mode() != FC.FLIGHT_ANGLE or target.input.hold_keeps_arm():
		return {ok = false, reason = "activity does not own the configured keyboard session"}
	activity = target
	if not session.race_event.is_connected(_on_race_event): session.race_event.connect(_on_race_event)
	if not session.impact.is_connected(_on_impact): session.impact.connect(_on_impact)
	if not session.tick_advanced.is_connected(_on_tick_advanced): session.tick_advanced.connect(_on_tick_advanced)
	return {ok = true}


func unbind_activity() -> void:
	if is_instance_valid(session):
		if session.race_event.is_connected(_on_race_event): session.race_event.disconnect(_on_race_event)
		if session.impact.is_connected(_on_impact): session.impact.disconnect(_on_impact)
		if session.tick_advanced.is_connected(_on_tick_advanced): session.tick_advanced.disconnect(_on_tick_advanced)
	activity = null


func begin_phase(requested: String) -> Dictionary:
	if requested != "drone_course" or phase != "idle" or not is_instance_valid(activity) \
			or not is_instance_valid(session) or activity.get("session") != session or session.paused \
			or activity.input.radio.connected or activity.scripted_pilot.is_valid():
		return {ok = false, reason = "course phase requires the configured running keyboard activity"}
	var state: Dictionary = session.telemetry().get("race", {})
	if str(state.get("phase", "")) != "IDLE" or int(state.get("next_gate", -1)) != 0 \
			or int(state.get("attempt", -1)) != 0 or int(state.get("valid_laps", -1)) != 0 \
			or int(state.get("unresolved", -1)) != 0:
		return {ok = false, reason = "a fresh idle race on the pad is required"}
	phase = requested
	phase_start_tick = int(session.sim.tick)
	last_tick = phase_start_tick - 1
	arm_sequence = 1
	subphases.append({name = "countdown", start_tick = phase_start_tick, end_tick = -1, status = "running"})
	activity.request_race()
	return {ok = true, profile = PROFILE, experimental = true}


func _finish_subphase(status: String, tick: int) -> void:
	if not subphases.is_empty() and subphases.back().status == "running":
		subphases.back().end_tick = tick
		subphases.back().status = status


func _fail(message: String) -> void:
	if failed or done: return
	failed = true
	reason = message
	phase_end_tick = int(session.sim.tick) if is_instance_valid(session) and session.sim != null else -1
	_finish_subphase("failed", phase_end_tick)


func _on_impact(event: Dictionary) -> void:
	if phase != "drone_course" or done or failed: return
	contact_count += 1
	_fail("contact rejected: " + str(event.get("type", "unknown")))


func _on_tick_advanced(tick: int, _time_s: float) -> void:
	if phase != "drone_course" or failed or done:
		return
	if not countdown_seen and tick > phase_start_tick:
		_fail("race start was not accepted on the next tick")
		return
	var state: Dictionary = session.telemetry().get("race", {})
	if int(state.get("unresolved", -1)) != 0:
		_fail("unresolved crossing or unavailable race telemetry")
		return
	if not completion_pending:
		return
	if tick != completion_tick:
		_fail("completion did not belong to the accepted tick")
		return
	var expected_phase := "RACING" if str(course_spec.mode) == "lap" else "FINISHED"
	if str(state.get("phase", "")) != expected_phase or int(state.get("unresolved", -1)) != 0 \
			or int(state.get("attempt", -1)) != attempt or int(state.get("valid_laps", -1)) != int(course_spec.laps) \
			or int(state.get("gates_passed", -1)) != gate_count * int(course_spec.laps) \
			or int(state.get("next_gate", -1)) != 0 or not session.crash.is_empty() \
			or not str(session.fault_reason).is_empty():
		_fail("completion evidence disagrees with the accepted race state")
		return
	completion_pending = false
	done = true
	phase_end_tick = tick
	_finish_subphase("complete", tick)


## The activity emits these only after committing the tick. The caller records its own independent event stream.
func _on_race_event(event: Dictionary) -> void:
	if phase != "drone_course" or done or failed: return
	var kind := str(event.get("type", ""))
	var tick := int(session.sim.tick)
	var event_attempt := int(event.get("attempt", -1))
	var event_id := str(event.get("event_id", ""))
	if event_attempt < 1 or event_id.is_empty():
		_fail("race event identity unavailable")
		return
	if event_ids.has(event_id):
		_fail("duplicate race event identity")
		return
	event_ids[event_id] = true
	if kind == "race_countdown":
		if countdown_seen:
			_fail("duplicate countdown")
			return
		attempt = event_attempt
		countdown_seen = true
	elif event_attempt != attempt:
		_fail("race attempt changed")
	elif kind == "race_go":
		if not countdown_seen or go_seen:
			_fail("unexpected GO")
			return
		go_seen = true
		_finish_subphase("complete", tick)
		subphases.append({name = "course", start_tick = tick, end_tick = -1, status = "running"})
	elif kind == "race_gate":
		var index := accepted_gates.size()
		var expected_index := index % gate_count
		var expected_lap := floori(float(index) / float(gate_count)) + 1
		if not go_seen or int(event.get("gate", -1)) != expected_index \
				or int(event.get("lap", -1)) != expected_lap or str(event.get("gate_id", "")) != gate_ids[expected_index]:
			_fail("unexpected gate order or identity")
			return
		accepted_gates.append({tick = tick, event_id = event_id, attempt = event_attempt,
			gate = expected_index, gate_id = gate_ids[expected_index], lap = expected_lap, time_s = event.get("time_s")})
	elif kind == "race_lap":
		var expected_lap := accepted_laps.size() + 1
		if not go_seen or int(event.get("lap", -1)) != expected_lap \
				or accepted_gates.size() != expected_lap * gate_count:
			_fail("lap did not contain the complete ordered gates")
			return
		accepted_laps.append({tick = tick, event_id = event_id, attempt = event_attempt,
			lap = expected_lap, time_s = event.get("time_s"), duration_s = event.get("duration_s")})
		if str(course_spec.mode) == "lap" and expected_lap == 1:
			completion_pending = true
			completion_tick = tick
	elif kind == "race_finish":
		if str(course_spec.mode) != "race" or accepted_laps.size() != 3 or int(event.get("laps", -1)) != 3:
			_fail("unexpected race finish")
			return
		finished_seen = true
		completion_pending = true
		completion_tick = tick
	elif kind in ["race_refused", "race_cancelled", "race_abort"]:
		_fail("race did not continue: " + str(event.get("reason", kind)))


func read_raw() -> Dictionary:
	var neutral := {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0, arm = false, mode = false}
	if not is_instance_valid(session) or session.sim == null or phase == "idle" or session.paused or failed or done:
		return neutral
	var tick := int(session.sim.tick)
	if tick != last_tick + 1:
		_fail("keyboard input skipped or repeated an accepted tick")
		return neutral
	last_tick = tick
	pilot_updates += 1
	if tick - phase_start_tick >= deadline_ticks:
		_fail("course simulation deadline reached")
		return neutral
	if not session.crash.is_empty() or not str(session.fault_reason).is_empty():
		_fail("flight crashed or faulted")
		return neutral
	if not go_seen:
		var arm_now := arm_sequence == 2
		if arm_sequence == 1: arm_sequence = 2
		elif arm_sequence == 2: arm_sequence = 3
		return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0, arm = arm_now, mode = false}
	var observed: Dictionary = session.telemetry().get("race", {})
	if int(observed.get("unresolved", -1)) != 0 or str(observed.get("phase", "")) != "RACING":
		_fail("race telemetry is unresolved or no longer racing")
		return neutral
	var packet := _guidance()
	if failed: return neutral
	last_packet = packet.duplicate(true)
	var virtual: float = session.sim.aux[FC.AUX_VIRTUAL_THROTTLE]
	var rate: float = float(session.plant.config.throttle_rate)
	var dt: float = float(session.sim.dt())
	if not is_finite(virtual) or not is_finite(rate) or rate <= 0.0 or not is_finite(dt) or dt <= 0.0:
		_fail("invalid keyboard throttle conversion")
		return neutral
	return {roll = packet.roll, pitch = packet.pitch, yaw = packet.yaw,
		throttle = clampf((float(packet.throttle) - virtual) / (rate * dt), -1.0, 1.0), arm = false, mode = false}


func _leg(index: int) -> PackedFloat64Array:
	var start: PackedFloat64Array = origin if index == route_index else route[index - 1]
	var dn := route[index][0] - start[0]
	var de := route[index][1] - start[1]
	var length := maxf(sqrt(dn * dn + de * de), 1.0e-9)
	return PackedFloat64Array([dn / length, de / length, length])


func _guidance() -> Dictionary:
	var body: PackedFloat64Array = session.sim.state
	if body.size() < RB.SIZE or session.sim.aux.size() <= FC.AUX_VIRTUAL_THROTTLE:
		_fail("accepted drone frame unavailable")
		return {}
	for item: float in body:
		if not is_finite(item):
			_fail("nonfinite accepted drone frame")
			return {}
	var q := M.quat(body[RB.ATT], body[RB.ATT + 1], body[RB.ATT + 2], body[RB.ATT + 3])
	var velocity: PackedFloat64Array = M.q_rotate(q, M.v3(body[RB.VEL], body[RB.VEL + 1], body[RB.VEL + 2]))
	var n := float(body[RB.POS])
	var e := float(body[RB.POS + 1])
	var ground: PackedFloat64Array = session.environment.ground(n, e)
	if ground.is_empty() or not is_finite(ground[0]):
		_fail("terrain observation unavailable")
		return {}
	var agl := -float(body[RB.POS + 2]) - ground[0]
	var psi: float = FC.heading(q)
	var speed := sqrt(velocity[0] * velocity[0] + velocity[1] * velocity[1])
	if not is_finite(agl) or not is_finite(psi) or not is_finite(speed) or agl > 15.0:
		_fail("invalid or out-of-bounds course observation")
		return {}
	last_agl_m = agl
	max_speed_mps = maxf(max_speed_mps, speed)
	var first_agl := origin[2] - ground[0]
	if agl > 0.8 * first_agl: airborne = true
	while airborne and route_index < route.size():
		var leg := _leg(route_index)
		var lead := SWITCH_M
		if route_index + 1 < route.size():
			var next := _leg(route_index + 1)
			var turn := acos(clampf(leg[0] * next[0] + leg[1] * next[1], -1.0, 1.0))
			lead = clampf(speed * speed / TURN_MPS2 * tan(minf(0.5 * turn, 1.2)), SWITCH_M, 2.5)
		if (n - origin[0]) * leg[0] + (e - origin[1]) * leg[1] < leg[2] - lead: break
		origin = route[route_index]
		route_index += 1
	if route_index >= route.size():
		_fail("route ended before the requested race evidence")
		return {}
	if floori(float(route_index) / 2.0) > accepted_gates.size():
		_fail("gate missed or crossed without accepted scoring")
		return {}
	var leg := _leg(route_index)
	var along: float = (n - origin[0]) * leg[0] + (e - origin[1]) * leg[1]
	var cross_n: float = (n - origin[0]) - along * leg[0]
	var cross_e: float = (e - origin[1]) - along * leg[1]
	var corner := float(course_spec.target_speed_mps)
	if route_index + 1 < route.size():
		var next := _leg(route_index + 1)
		var half_cos: float = 0.5 + 0.5 * (leg[0] * next[0] + leg[1] * next[1])
		corner = clampf(CORNER_MPS * half_cos * half_cos, MIN_CORNER_MPS, float(course_spec.target_speed_mps))
	var wanted_speed := minf(float(course_spec.target_speed_mps), sqrt(corner * corner + 2.0 * BRAKE_MPS2 * maxf(leg[2] - along, 0.0)))
	# The tower course changes height between gates. Slow the transition while retaining normal crossing speed.
	var height_delta := absf(route[route_index][2] - origin[2])
	if height_delta > 0.25:
		wanted_speed = minf(wanted_speed, maxf(1.5, leg[2] / (0.8 + height_delta / 0.7)))
	var fix_n := -K_CROSS * cross_n
	var fix_e := -K_CROSS * cross_e
	var fix := sqrt(fix_n * fix_n + fix_e * fix_e)
	if fix > MAX_CROSS_MPS:
		fix_n *= MAX_CROSS_MPS / fix
		fix_e *= MAX_CROSS_MPS / fix
	var want_n := wanted_speed * leg[0] + fix_n
	var want_e := wanted_speed * leg[1] + fix_e
	var accel_n: float = K_VELOCITY * (want_n - velocity[0])
	var accel_e: float = K_VELOCITY * (want_e - velocity[1])
	var accel := sqrt(accel_n * accel_n + accel_e * accel_e)
	if accel > MAX_ACCEL_MPS2:
		accel_n *= MAX_ACCEL_MPS2 / accel
		accel_e *= MAX_ACCEL_MPS2 / accel
	var forward := accel_n * cos(psi) + accel_e * sin(psi)
	var right := -accel_n * sin(psi) + accel_e * cos(psi)
	var tilt: float = float(session.plant.config.angle_max_tilt)
	if not is_finite(tilt) or tilt <= 0.0:
		_fail("invalid angle-mode tilt")
		return {}
	var roll := clampf(atan(right / G) / tilt, -1.0, 1.0) if airborne else 0.0
	var pitch := clampf(-atan(forward / G) / tilt, -1.0, 1.0) if airborne else 0.0
	var yaw := clampf(0.6 * wrapf(atan2(leg[1], leg[0]) - psi, -PI, PI), -0.6, 0.6) if airborne else 0.0
	var target_up: float = lerpf(origin[2], route[route_index][2], clampf((along + 1.0) / leg[2], 0.0, 1.0))
	last_target_agl_m = target_up - ground[0]
	var up := clampf(4.0 * (last_target_agl_m - agl) + 3.0 * velocity[2], -4.0, 5.0)
	var level: float = maxf(M.q_rotate(q, M.v3(0.0, 0.0, 1.0))[2], 0.5)
	var mapping: Dictionary = session.plant.config.actuator
	var limit: float = float(session.plant.config.throttle_limit)
	var span: float = (float(mapping.top) - float(mapping.idle)) * limit
	if not is_finite(span) or span <= 0.0:
		_fail("invalid actuator range")
		return {}
	var command: float = ActuatorMap.command_for_thrust(mapping, float(session.data.mass_kg) * (G + up) / level / 4.0,
		session.plant.supply_voltage(session.sim.continuous))
	if not is_finite(command):
		_fail("nonfinite actuator command")
		return {}
	return {roll = roll, pitch = pitch, yaw = yaw, throttle = clampf((command - float(mapping.idle)) / span, 0.0, 1.0)}


func observe() -> Dictionary:
	return {profile = PROFILE, family = "drone", phase = phase, phase_start_tick = phase_start_tick,
		phase_end_tick = phase_end_tick, pilot_updates = pilot_updates, done = done, failed = failed, reason = reason,
		subphases = subphases.duplicate(true), course_id = course_spec.get("course_id", ""), mode = course_spec.get("mode", ""),
		requested_laps = course_spec.get("laps", 0), attempt = attempt, gate_count = gate_count,
		accepted_gates = accepted_gates.duplicate(true), accepted_laps = accepted_laps.duplicate(true),
		countdown_seen = countdown_seen, go_seen = go_seen, finished_seen = finished_seen,
		contact_count = contact_count, route_index = route_index, max_speed_mps = max_speed_mps,
		agl_m = last_agl_m, target_agl_m = last_target_agl_m, command = last_packet.duplicate(true)}
