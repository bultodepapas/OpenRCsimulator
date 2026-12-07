# Real headless simulation, local race director and keyboard adapter; no fabricated positions or events.
# Software-only reference-backend integration evidence, not rendered Home or hardware qualification.
extends SceneTree

const Pilot := preload("drone_course_pilot.gd")
const CourseObserver := preload("course_observer.gd")
const InputAdapter := preload("res://input/multirotor_input.gd")
const FC := preload("res://physics/multirotor/flight_controller.gd")
const Session := preload("res://sim/multirotor/session.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")
const Director := preload("res://sim/race/race_director.gd")


class Activity extends Node:
	var session: Node
	var input := InputAdapter.new()
	var scripted_pilot := Callable()
	var race_action := 0
	func _init(owner: Node) -> void:
		session = owner
	func request_race() -> void:
		race_action = Director.ACTION_START


# The live session emits race events before tick_advanced. The last accepted position is therefore an independent
# endpoint for checking every directed gate crossing against the next committed position and the prepared aperture.
class RaceLog extends RefCounted:
	var session: Node
	var previous := PackedFloat64Array()
	var last_tick := 0
	var gates := 0
	var laps := 0
	var finishes := 0
	var countdowns := 0
	var go := 0
	var impacts := 0
	var attempt := 0
	var ids := {}
	var error := ""
	func _init(owner: Node) -> void:
		session = owner
		previous = session.sim.state.slice(0, 3)
		last_tick = session.sim.tick
	func reject(message: String) -> void:
		if error.is_empty(): error = message
	func dot(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
		return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
	func on_impact(event: Dictionary) -> void:
		impacts += 1
		reject("impact: " + str(event))
	func on_race(event: Dictionary) -> void:
		var kind := str(event.get("type", ""))
		var id := str(event.get("event_id", ""))
		var event_attempt := int(event.get("attempt", -1))
		if id.is_empty() or ids.has(id) or event_attempt <= 0:
			reject("missing or duplicate event identity")
			return
		ids[id] = true
		if attempt == 0: attempt = event_attempt
		if attempt != event_attempt: reject("attempt changed")
		if kind == "race_countdown":
			countdowns += 1
		elif kind == "race_go":
			go += 1
		elif kind == "race_gate":
			var expected: int = gates % session.course.gates.size()
			var gate: Dictionary = session.course.gates[expected]
			if go != 1 or int(event.get("gate", -1)) != expected or str(event.get("gate_id", "")) != str(gate.id) \
					or int(event.get("lap", -1)) != laps + 1:
				reject("gate event has wrong order or identity")
				return
			var next: PackedFloat64Array = session.sim.state.slice(0, 3)
			var a := PackedFloat64Array([previous[0] - gate.c[0], previous[1] - gate.c[1], previous[2] - gate.c[2]])
			var b := PackedFloat64Array([next[0] - gate.c[0], next[1] - gate.c[1], next[2] - gate.c[2]])
			var d0: float = dot(a, gate.n)
			var d1: float = dot(b, gate.n)
			if d0 >= 0.0 or d1 < 0.0 or (d1 - d0) * 240.0 < 1.0:
				reject("gate event lacks directed accepted motion")
				return
			var fraction := -d0 / (d1 - d0)
			var crossing := PackedFloat64Array([lerpf(a[0], b[0], fraction), lerpf(a[1], b[1], fraction), lerpf(a[2], b[2], fraction)])
			var u := dot(crossing, gate.u)
			var v := dot(crossing, gate.v)
			var epsilon := 250.0 / (240.0 * 240.0 * 8.0)
			var event_time := (float(session.sim.tick - 1) + fraction) / 240.0
			if absf(u) + epsilon >= float(gate.w) or absf(v) + epsilon >= float(gate.h) \
					or absf(u - float(event.get("u_m", INF))) > 1.0e-4 \
					or absf(v - float(event.get("v_m", INF))) > 1.0e-4 \
					or absf(event_time - float(event.get("time_s", INF))) > 1.0e-6:
				reject("gate event contradicts the accepted aperture crossing")
				return
			gates += 1
			print("GATE tick=%d lap=%d gate=%s" % [session.sim.tick, laps + 1, gate.id])
		elif kind == "race_lap":
			if gates != (laps + 1) * session.course.gates.size() or int(event.get("lap", -1)) != laps + 1 \
					or not is_finite(float(event.get("duration_s", NAN))) or float(event.duration_s) <= 0.0:
				reject("lap lacks a complete ordered gate sequence")
				return
			laps += 1
			print("LAP tick=%d lap=%d duration_s=%.3f" % [session.sim.tick, laps, float(event.duration_s)])
		elif kind == "race_finish":
			if laps != 3 or int(event.get("laps", -1)) != 3: reject("finish lacks three laps")
			finishes += 1
		elif kind in ["race_refused", "race_cancelled", "race_abort"]:
			reject("race refused or aborted: " + str(event))
	func on_tick(tick: int, _time_s: float) -> void:
		if tick != last_tick + 1: reject("accepted tick gap")
		last_tick = tick
		previous = session.sim.state.slice(0, 3)
		var state: Dictionary = session.telemetry().get("race", {})
		if int(state.get("unresolved", -1)) != 0: reject("unresolved crossing")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scenario := "oval-lap"
	var output := OS.get_environment("OPENRC_COURSE_TEST_OUT")
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--scenario="): scenario = argument.trim_prefix("--scenario=")
		if argument.begins_with("--test-output="): output = argument.trim_prefix("--test-output=")
	if scenario not in ["oval-lap", "oval-race", "tower-lap", "tower-race"] \
			or output.is_empty() or not output.is_absolute_path() or DirAccess.dir_exists_absolute(output):
		_fail("supported --scenario and a new absolute OPENRC_COURSE_TEST_OUT or --test-output are required")
		return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		_fail("cannot create isolated output directory")
		return
	var track := "openrc-practice-oval-1" if scenario.begins_with("oval") else "openrc-tower-sprint-1"
	var mode := "race" if scenario.ends_with("race") else "lap"
	var laps := 3 if mode == "race" else 1
	var options := {aircraft = "openrc-fpv5-x1", start = "runway", landscape = "club_field", weather = "calm",
		entry = "continuous", cycles = 1, camera = "fpv", time = "day", sky = "clear",
		phases = ["startup", "selection", "loading", "drone_course", "home", "shutdown"],
		phase_timeout_s = 150.0, course = {format = "openrc-godtest-course-v1", kind = "drone_race",
			course_id = track, mode = mode, laps = laps, target_speed_mps = 7.0, contact_policy = "reject"}}
	var loaded: Dictionary = FieldLoader.load_from(FieldLoader.DEFAULT_PATH)
	if not loaded.ok:
		_fail("could not load default field: " + str(loaded))
		return
	var built: Dictionary = CollisionSetup.build(loaded.field)
	if not built.ok or built.world.is_empty():
		_fail("could not build the real field collision world: " + str(built))
		return
	var s: Node = Session.new()
	root.add_child(s)
	if not s.set_collision_world(built.world):
		_fail("real collision world refused")
		s.queue_free()
		return
	var a := Activity.new(s)
	root.add_child(a)
	var session_options := {race_track = "res://data/race/tracks/%s.json" % track, start = "pad",
		throttle_policy = "rate", throttle_limit = 0.45, source_generation = a.input.source_generation,
		crash_model = "graded"}
	if not s.prepare(loaded.field, session_options):
		_fail("real race session refused: " + str(s.load_error))
		a.queue_free()
		s.queue_free()
		return
	var pilot := Pilot.new()
	var config: Dictionary = pilot.configure(s, loaded.field, {}, options)
	if not config.get("ok", false) or not pilot.bind_activity(a).get("ok", false):
		_fail("pilot configuration or keyboard binding refused: " + str(config))
		a.queue_free()
		s.queue_free()
		return
	var observer := CourseObserver.new()
	var actual_identity: Dictionary = config.evidence_identity.duplicate(true)
	actual_identity.merge({vehicle_id = options.aircraft, model_id = options.aircraft, field_id = loaded.field.id,
		backend = {backend = "gdscript_reference", source = "multirotor session"},
		collision_identity = s.collision_identity(), crash_model = session_options.crash_model}, true)
	if not observer.configure(output, options) or not observer.bind(s, loaded.field, actual_identity):
		_fail("independent accepted-tick observer refused: " + observer.failure)
		pilot.unbind_activity()
		a.queue_free()
		s.queue_free()
		return
	var log := RaceLog.new(s)
	s.race_event.connect(log.on_race)
	s.impact.connect(log.on_impact)
	s.tick_advanced.connect(log.on_tick)
	var begin_tick: int = s.sim.tick
	observer.begin({cycle = 0, index = 3, id = "0-3-drone_course", name = "drone_course"})
	a.input.read_keys = pilot.read_raw
	if not s.resume() or not pilot.begin_phase("drone_course").get("ok", false):
		_fail("real race phase refused")
		observer.end({end_tick = s.sim.tick, status = "failed"})
		observer.seal(false)
		pilot.unbind_activity()
		a.queue_free()
		s.queue_free()
		return
	var tick_ok := true
	var began := Time.get_ticks_msec()
	for _step: int in 240 * 150:
		var sample: Dictionary = a.input.sample(s.sim.dt(), true)
		var action: int = a.race_action
		a.race_action = Director.ACTION_NONE
		if not s.tick_once(sample.pilot, action):
			tick_ok = false
			break
		a.input.note_motor_state(s.sim.modes[FC.MODE_MOTOR] == FC.MOTOR_ARMED)
		if pilot.failed or pilot.done or not log.error.is_empty() or not observer.failure.is_empty(): break
	var observed: Dictionary = pilot.observe()
	var passed: bool = tick_ok and observed.done and not observed.failed and log.error.is_empty() \
		and log.countdowns == 1 and log.go == 1 and log.gates == s.course.gates.size() * laps \
		and log.laps == laps and log.finishes == (1 if mode == "race" else 0) and log.impacts == 0 \
		and observer.failure.is_empty()
	observer.end({end_tick = s.sim.tick, status = "complete" if passed else "failed"})
	var evidence: Dictionary = observer.seal(passed)
	passed = passed and evidence.complete and evidence.sample_count == s.sim.tick and evidence.phase_count == 1
	var runtime := {identity = {course = actual_identity, course_evidence = evidence,
		backend = actual_identity.backend, physics = s.identity(),
		flight_aircraft = {requested = options.aircraft, flight = options.aircraft, model = options.aircraft},
		field = {sha256 = FileAccess.get_sha256(FieldLoader.DEFAULT_PATH)}}}
	var phases := [{cycle = 0, index = 3, id = "0-3-drone_course", name = "drone_course", requested = true,
		start_tick = begin_tick, end_tick = int(s.sim.tick), status = "complete" if passed else "failed"}]
	var record := {manifest = options, runtime = runtime, phases = phases, passed = passed,
		scope = "headless reference session with simulated physics; not rendered Home or hardware qualification"}
	var record_file := FileAccess.open(output.path_join("course-session.json"), FileAccess.WRITE)
	if record_file == null:
		passed = false
	else:
		record_file.store_string(JSON.stringify(record, "", false, true))
		record_file.flush()
		if record_file.get_error() != OK: passed = false
		record_file.close()
	print("SESSION %s tick=%d seconds=%.3f gates=%d laps=%d finishes=%d impact=%d phase=%s pilot_reason=%s log_error=%s observer=%s" \
		% [scenario, s.sim.tick, float(Time.get_ticks_msec() - began) / 1000.0, log.gates, log.laps, log.finishes,
			log.impacts, s.telemetry().race.phase, observed.reason, log.error, evidence.reason])
	print("DRONE_SESSION %s %s" % [scenario, "PASS" if passed else "FAIL"])
	pilot.unbind_activity()
	a.queue_free()
	s.queue_free()
	quit(0 if passed else 1)


func _fail(reason: String) -> void:
	print("DRONE_SESSION FAIL " + reason)
	quit(1)
