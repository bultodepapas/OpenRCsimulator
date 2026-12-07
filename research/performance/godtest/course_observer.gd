extends RefCounted
## Read-only accepted-tick evidence. Guidance and success decisions have separate owners.
## Contact coefficients are modeled values, never measurements of real turf or tyres.

const M := preload("res://physics/math3d.gd")
const Wheels := preload("res://physics/ground_wheels.gd")
const Ground := preload("res://physics/ground_contact.gd")
const CarCourse := preload("res://physics/ground_vehicle/airfield_course.gd")
const FORMAT := "openrc-godtest-course-evidence-v1"
const MAX_SAMPLES := 500000
const MAX_EVENTS := 20000
const MAX_BYTES := 512 * 1024 * 1024

var failure := ""
var output_path := ""
var stream: FileAccess
var course: Dictionary = {}
var aircraft := ""
var session: Node
var field: Dictionary = {}
var prepared_identity: Dictionary = {}
var car_course: Dictionary = {}
var active: Dictionary = {}
var last_tick := -1
var sample_count := 0
var event_count := 0
var phase_count := 0
var observer_usec := 0
var sealed := false


func configure(directory: String, options: Dictionary) -> bool:
	if stream != null or not options.get("course") is Dictionary:
		return false
	course = options.course.duplicate(true)
	aircraft = str(options.get("aircraft", ""))
	if course.get("format") != "openrc-godtest-course-v1" or course.get("kind") not in ["runway_takeoff", "drone_race", "car_track"]:
		failure = "unsupported physical course evidence contract"
		return false
	output_path = directory.path_join("course-evidence.jsonl")
	if FileAccess.file_exists(output_path):
		failure = "course evidence already exists"
		return false
	stream = FileAccess.open(output_path, FileAccess.WRITE)
	if stream == null:
		failure = "cannot create course evidence"
		return false
	_write({type = "header", format = FORMAT, course = course, aircraft = aircraft,
		tick_hz = 240, observation = "accepted_simulation_ticks", physical_validation = "not_performed"})
	return failure.is_empty()


func bind(owner: Node, loaded_field: Dictionary, actual_identity: Dictionary) -> bool:
	detach()
	if not is_instance_valid(owner) or owner.get("sim") == null or not active.is_empty():
		failure = "course observer cannot bind the accepted session"
		return false
	session = owner
	field = loaded_field.duplicate(true)
	prepared_identity = actual_identity.duplicate(true)
	match str(course.kind):
		"car_track":
			car_course = session.course_snapshot()
			session.tick_advanced.connect(_on_car_tick)
			session.event_added.connect(_on_event)
		"drone_race":
			session.tick_advanced.connect(_on_drone_tick)
			session.race_event.connect(_on_event)
			session.impact.connect(_on_impact)
			session.crashed.connect(_on_crash)
		_:
			session.sim.stepped.connect(_on_plane_tick)
	return true


func begin(record: Dictionary) -> void:
	if not active.is_empty() or not is_instance_valid(session) or not failure.is_empty():
		failure = "course phase began without an exclusive session"
		return
	active = {cycle = int(record.cycle), phase_index = int(record.index),
		phase_id = str(record.id), name = str(record.name)}
	last_tick = int(session.sim.tick)
	var entry := active.duplicate()
	entry.merge({type = "begin", tick = last_tick, identity = prepared_identity.duplicate(true)})
	if course.kind == "runway_takeoff":
		var state: PackedFloat64Array = session.sim.state
		if state.size() < 13:
			failure = "runway initial accepted state is unavailable"
			return
		entry.initial_state = {position = Array(state.slice(0, 3)), attitude = Array(state.slice(6, 10)),
			velocity_ned = Array(M.q_rotate(state.slice(6, 10), state.slice(3, 6)))}
	_write(entry)
	phase_count += 1


func end(record: Dictionary) -> void:
	if active.is_empty(): return
	var end_tick: int = int(record.get("end_tick", -1))
	if end_tick != last_tick and failure.is_empty():
		failure = "course samples do not reach the phase end tick"
	var entry := active.duplicate()
	entry.merge({type = "end", tick = end_tick, status = str(record.get("status", "failed"))})
	_write(entry)
	active.clear()


func detach() -> void:
	if is_instance_valid(session):
		match str(course.get("kind", "")):
			"car_track":
				if session.tick_advanced.is_connected(_on_car_tick): session.tick_advanced.disconnect(_on_car_tick)
				if session.event_added.is_connected(_on_event): session.event_added.disconnect(_on_event)
			"drone_race":
				if session.tick_advanced.is_connected(_on_drone_tick): session.tick_advanced.disconnect(_on_drone_tick)
				if session.race_event.is_connected(_on_event): session.race_event.disconnect(_on_event)
				if session.impact.is_connected(_on_impact): session.impact.disconnect(_on_impact)
				if session.crashed.is_connected(_on_crash): session.crashed.disconnect(_on_crash)
			_:
				if session.sim != null and session.sim.stepped.is_connected(_on_plane_tick): session.sim.stepped.disconnect(_on_plane_tick)
	if not active.is_empty() and failure.is_empty(): failure = "session detached before course phase ended"
	session = null


func seal(complete: bool) -> Dictionary:
	if not sealed:
		detach()
		_write({type = "trailer", complete = complete and failure.is_empty(),
			sample_count = sample_count, event_count = event_count, phase_count = phase_count,
			reason = failure, observer_usec = observer_usec}, true)
		if stream != null:
			stream.flush()
			if stream.get_error() != OK and failure.is_empty(): failure = "course evidence flush failed"
			stream.close()
			stream = null
		sealed = true
	return {format = FORMAT, file = "course-evidence.jsonl", complete = complete and failure.is_empty(),
		sample_count = sample_count, event_count = event_count, phase_count = phase_count,
		sha256 = FileAccess.get_sha256(output_path) if FileAccess.file_exists(output_path) else "",
		reason = failure, observer_usec = observer_usec}


func _on_car_tick(tick: int, time_s: float, _state: PackedFloat64Array, telemetry: Dictionary) -> void:
	if active.is_empty() or not failure.is_empty(): return
	var began := Time.get_ticks_usec()
	var row := _body(tick, time_s)
	if row.is_empty(): return
	var wheel_contacts: Variant = telemetry.get("wheel_in_contact", [])
	var hull_contacts: Variant = telemetry.get("hull_in_contact", [])
	if wheel_contacts.size() != 4 or hull_contacts.is_empty():
		failure = "accepted car contact telemetry is missing"
		return
	var wheel_count := 0
	var hull_count := 0
	for contact: Variant in wheel_contacts:
		if bool(contact): wheel_count += 1
	for contact: Variant in hull_contacts:
		if bool(contact): hull_count += 1
	row.support = {wheel_count = wheel_count, hull_count = hull_count, airborne = bool(telemetry.get("airborne", false))}
	row.contact_rows = []
	for index: int in 4:
		var contact_row := {id = ["FL", "FR", "RL", "RR"][index], grounded = bool(wheel_contacts[index])}
		for pair: Array in [["normal_n", "wheel_load_n"], ["longitudinal_force_n", "wheel_longitudinal_force_n"],
			["lateral_force_n", "wheel_lateral_force_n"], ["slip_speed_mps", "wheel_slip_speed_m_per_s"],
			["brake_torque_nm", "wheel_brake_torque_n_m"], ["slip_ratio", "wheel_slip_ratio"]]:
			var values: Variant = telemetry.get(pair[1], [])
			if values.size() != 4:
				failure = "accepted car wheel diagnostics are missing: " + str(pair[1])
				return
			contact_row[pair[0]] = float(values[index])
		row.contact_rows.append(contact_row)
	var surface := CarCourse.sample(car_course, float(row.position[0]), float(row.position[1]))
	row.center_surface = {surface_id = surface.get("surface_id", ""), feature_id = surface.get("feature_id", ""),
		track_coverage = surface.get("track_coverage", 0.0), mu = surface.get("mu", null),
		observation_point = "body_center_not_per_wheel"}
	row.agl_m = -float(row.position[2]) - float(surface.get("height_m", NAN))
	var damage: Dictionary = session.damage_visual_state()
	row.damage_stage = str(damage.get("stage", ""))
	row.damage = {body_damage = damage.get("body_damage", null),
		suspension_damage = damage.get("suspension_damage", null), drive_scale = damage.get("drive_scale", null)}
	row.wall_contact_count = int(telemetry.get("wall_contact_count", 0))
	row.crashed = not session.run_valid or row.damage_stage == "disabled"
	_record_sample(row)
	observer_usec += Time.get_ticks_usec() - began


func _on_drone_tick(tick: int, time_s: float) -> void:
	if active.is_empty() or not failure.is_empty(): return
	var began := Time.get_ticks_usec()
	var row := _body(tick, time_s)
	if row.is_empty(): return
	var telemetry: Dictionary = session.telemetry()
	row.agl_m = telemetry.get("altitude_agl_m", null)
	row.race = telemetry.get("race", {}).duplicate(true)
	row.crashed = not session.crash.is_empty()
	_record_sample(row)
	observer_usec += Time.get_ticks_usec() - began


func _on_plane_tick(tick: int, time_s: float, _state: PackedFloat64Array,
		_loads: PackedFloat64Array, _inputs: PackedFloat64Array, _aux: PackedFloat64Array) -> void:
	if active.is_empty() or not failure.is_empty(): return
	var began := Time.get_ticks_usec()
	var row := _body(tick, time_s)
	if row.is_empty(): return
	var state: PackedFloat64Array = session.sim.state
	var aux: PackedFloat64Array = session.sim.aux
	var gear: Dictionary = session.current_landing_gear(aux)
	var count: int = session.wheel_count()
	var offset: int = session.wheel_index()
	if aux.size() < 4 or count <= 0 or count != gear.get("contacts", []).size() \
			or offset < 0 or offset + count > session.sim.continuous.size():
		failure = "accepted runway wheel state is unavailable"
		return
	var anchors: PackedFloat64Array = aux.slice(4, 4 + session.anchor_count() * Ground.ANCHOR_STRIDE)
	var speeds: PackedFloat64Array = session.sim.continuous.slice(offset, offset + count)
	var lake: Dictionary = session.get("_lake")
	var overlay: Dictionary = session.get("_rc_track")
	var brake := 0.0
	if session.gear_is_retractable() and session.sim.inputs.size() > 5: brake = float(session.sim.inputs[5])
	var evaluated := Wheels.evaluate(state, gear, float(aux[3]), session.ground_surfaces, anchors, speeds, brake, true, lake, overlay)
	var diagnostics: Array = evaluated.get("wheels", [])
	var contacts: Array = []
	var supported := 0
	for index: int in count:
		var contact: Dictionary = gear.contacts[index]
		var frame := Wheels.frame(state, contact, float(aux[3]), session.ground_surfaces,
			PackedFloat64Array(), true, lake, overlay)
		var force: Dictionary = diagnostics[index] if diagnostics.size() == count else {}
		if force.is_empty() and float(frame.normal_load) > 0.0:
			failure = "loaded runway wheel has no force diagnostics"
			return
		var normal_n := maxf(0.0, float(force.get("normal_load", 0.0)))
		if normal_n > 0.0: supported += 1
		var coefficients := Wheels.coefficients(gear, contact, session.ground_surfaces,
			frame.position, overlay, float(frame.get("track_coverage", 0.0)))
		contacts.append({id = str(contact.get("name", "wheel_%d" % index)), position = Array(frame.position),
			grounded = normal_n > 0.0, normal_n = normal_n,
			longitudinal_force_n = float(force.get("longitudinal_force", 0.0)),
			lateral_force_n = float(force.get("lateral_force", 0.0)),
			slip_speed_mps = float(force.get("longitudinal_slip", 0.0)),
			rolling_force_n = float(force.get("rolling_force", 0.0)), compression_m = float(frame.compression),
			mu = float(coefficients[0]), rolling = float(coefficients[1]), surface_table_index = int(coefficients[2])})
	row.contact_rows = contacts
	row.support = {wheel_count = supported, hull_count = 0, airborne = supported == 0,
		observation = "landing_gear_loads_body_collision_checked_separately"}
	var ground: PackedFloat64Array = session.environment.ground(state[0], state[1])
	row.agl_m = -state[2] - ground[0]
	row.crashed = not session.crash.is_empty()
	row.controls = Array(session.sim.inputs)
	_record_sample(row)
	observer_usec += Time.get_ticks_usec() - began


func _body(tick: int, time_s: float) -> Dictionary:
	if not is_instance_valid(session) or session.sim == null or int(session.sim.tick) != tick \
			or tick != last_tick + 1 or absf(time_s - float(tick) / 240.0) > 0.000001:
		failure = "course accepted tick or time is discontinuous"
		return {}
	var state: PackedFloat64Array = session.sim.state
	if state.size() < 13:
		failure = "course rigid-body state is missing"
		return {}
	var row := active.duplicate()
	row.merge({type = "sample", tick = tick, time_s = time_s, position = Array(state.slice(0, 3)),
		velocity_ned = Array(M.q_rotate(state.slice(6, 10), state.slice(3, 6))),
		attitude = Array(state.slice(6, 10)), paused = bool(session.sim.paused), crashed = false})
	return row


func _record_sample(row: Dictionary) -> void:
	if sample_count >= MAX_SAMPLES:
		failure = "course sample bound reached"
		return
	_write(row)
	if failure.is_empty():
		last_tick = int(row.tick)
		sample_count += 1


func _on_event(event: Dictionary) -> void:
	if active.is_empty() or not failure.is_empty(): return
	if event_count >= MAX_EVENTS:
		failure = "course event bound reached"
		return
	var row := active.duplicate()
	row.merge({type = "event", tick = int(session.sim.tick), event = event.duplicate(true)})
	_write(row)
	if failure.is_empty(): event_count += 1


func _on_impact(event: Dictionary) -> void:
	var observed := event.duplicate(true)
	if not observed.has("type"): observed.type = "impact"
	_on_event(observed)


func _on_crash(reason: String) -> void:
	_on_event({type = "crash", reason = reason})


func _write(value: Dictionary, closing: bool = false) -> void:
	if stream == null or sealed or (not closing and not failure.is_empty()): return
	if not _finite(value):
		failure = "nonfinite or unsupported course observation"
		return
	var line := JSON.stringify(value, "", true, true)
	if stream.get_position() + line.to_utf8_buffer().size() + 1 > MAX_BYTES:
		failure = "course byte bound reached"
		return
	stream.store_line(line)
	if stream.get_error() != OK: failure = "course evidence write failed"


static func _finite(value: Variant) -> bool:
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING, TYPE_STRING_NAME: return true
		TYPE_FLOAT: return is_finite(float(value))
		TYPE_DICTIONARY:
			for key: Variant in value:
				if not _finite(value[key]): return false
			return true
		TYPE_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_STRING_ARRAY:
			for item: Variant in value:
				if not _finite(item): return false
			return true
	return false
