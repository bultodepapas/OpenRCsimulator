extends SceneTree
## Integration probe: the actual stock GroundVehicleSession, authored Club Field
## track and ordinary tick_once controls. This does not render or certify physical
## fidelity. OPENRC_COURSE_TEST_OUT must name a new empty directory; each case
## writes an observer stream and enough identity to run the independent reducer.
## Optional engine user args: --vehicle=ID --mode=MODE --pace=PACE.

const FieldLoader := preload("res://data/field_loader.gd")
const Session := preload("res://sim/ground_vehicle/session.gd")
const Pilot := preload("car_course_pilot.gd")
const Observer := preload("course_observer.gd")
const M := preload("res://physics/math3d.gd")
const NEUTRAL := {throttle = 0.0, steering = 0.0, brake = 0.0, reverse = false, armed = true}
const TICK_LIMIT := 43200

var failures := 0
var cases := 0
var output_root := ""


func _initialize() -> void:
	output_root = OS.get_environment("OPENRC_COURSE_TEST_OUT").simplify_path()
	if output_root.is_empty() or not output_root.is_absolute_path() or not DirAccess.dir_exists_absolute(output_root):
		printerr("OPENRC_COURSE_TEST_OUT must name an existing, fresh absolute directory")
		quit(1)
		return
	var reader := DirAccess.open(output_root)
	if reader == null or not reader.get_files().is_empty() or not reader.get_directories().is_empty():
		printerr("OPENRC_COURSE_TEST_OUT must be empty")
		quit(1)
		return
	var loaded: Dictionary = FieldLoader.load_from()
	if not loaded.get("ok", false):
		printerr("Default field did not load: ", loaded.get("errors", []))
		quit(1)
		return
	var selected_vehicle := ""
	var selected_mode := ""
	var selected_pace := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--vehicle="): selected_vehicle = arg.trim_prefix("--vehicle=")
		elif arg.begins_with("--mode="): selected_mode = arg.trim_prefix("--mode=")
		elif arg.begins_with("--pace="): selected_pace = arg.trim_prefix("--pace=")
		else:
			printerr("Unknown selector: ", arg)
			quit(1)
			return
	for vehicle: String in ["mt8-bisonte", "monster-car-2"]:
		for mode: String in ["circuit", "tabletop", "step_up"]:
			for pace: String in ["slow", "fast"]:
				if not selected_vehicle.is_empty() and selected_vehicle != vehicle: continue
				if not selected_mode.is_empty() and selected_mode != mode: continue
				if not selected_pace.is_empty() and selected_pace != pace: continue
				_run_case(loaded, vehicle, mode, pace)
	if cases == 0:
		printerr("No requested vehicle/mode/pace matched")
		quit(1)
		return
	print("GOD_CAR_SESSION_TESTS: %d cases, %d failed" % [cases, failures])
	quit(1 if failures > 0 else 0)


func _run_case(loaded: Dictionary, vehicle: String, mode: String, pace: String) -> void:
	cases += 1
	var name_value := vehicle + "-" + pace + "-" + mode
	var case_dir := output_root.path_join(name_value)
	if DirAccess.make_dir_absolute(case_dir) != OK:
		_case_failure(name_value, "could not create fresh case directory")
		return
	var session := Session.new()
	if not session.prepare_airfield(loaded, {}, {}, vehicle) or not session.reset("track_start"):
		_case_failure(name_value, "session preparation: " + session.load_error)
		session.free()
		return
	var course := {format = "openrc-godtest-course-v1", kind = "car_track", course_id = "bisonte-dirt-circuit",
		mode = mode, pace = pace, target_speed_mps = 2.3 if pace == "slow" else 4.55, laps = 1,
		pace_min_ratio = 0.9, pace_max_ratio = 1.3, pace_hold_ticks = 120,
		min_airborne_ticks = 20 if mode != "circuit" and pace == "fast" else 0,
		settle_ticks = 120, stop_speed_mps = 0.3, contact_policy = "reject_damage"}
	var manifest := {schema = "openrc-godtest-scenario-v1", aircraft = vehicle, course = course,
		start = "track", camera = "chase", landscape = "club_field", weather = "calm", entry = "continuous",
		cycles = 1, phases = ["startup", "selection", "loading", "car_course", "home", "shutdown"],
		phase_timeout_s = 180.0}
	var pilot := Pilot.new()
	var configured: Dictionary = pilot.configure(session, loaded.field, {}, manifest)
	if not configured.get("ok", false):
		_case_failure(name_value, "pilot configuration: " + str(configured.get("reason", "unknown")))
		session.free()
		return
	var physics: Dictionary = session.identities_snapshot()
	physics.spawn_id = session.spawn_id
	physics.solver = session._solver_identity()
	var backend: Dictionary = physics.solver.backend_identity.duplicate(true)
	var course_identity := {vehicle_id = vehicle, model_id = str(physics.model.id), field_id = str(loaded.field.id),
		course_id = str(course.course_id), course_identity = str(physics.course.sha256), backend = backend,
		track = session.course_snapshot().track.duplicate(true), spawn_id = session.spawn_id,
		route_contract = configured.route_contract.duplicate(true)}
	var observer := Observer.new()
	if not observer.configure(case_dir, manifest) or not observer.bind(session, loaded.field, course_identity):
		_case_failure(name_value, "course observer: " + observer.failure)
		observer.seal(false)
		session.free()
		return
	if not session.tick_once(NEUTRAL) or not session.resume():
		_case_failure(name_value, "normal neutral-armed resume failed: " + session.load_error)
		observer.seal(false)
		session.free()
		return
	var began: Dictionary = pilot.begin_phase("car_course")
	if not began.get("ok", false):
		_case_failure(name_value, "pilot begin: " + str(began.get("reason", "unknown")))
		observer.seal(false)
		session.free()
		return
	var start_tick := session.tick
	var phase := {cycle = 0, index = 3, id = "0-3-car_course", name = "car_course", requested = true,
		start_tick = start_tick, end_tick = start_tick, status = "running"}
	observer.begin(phase)
	var max_speed := 0.0
	var speed_hold := 0
	var longest_hold := 0
	var breadcrumbs: Array[Dictionary] = []
	var tick_ok := true
	while session.tick - start_tick < TICK_LIMIT:
		var input: Dictionary = pilot.car_controls(session.tick)
		var result: Dictionary = pilot.observe()
		if result.done or result.failed or not observer.failure.is_empty(): break
		if not session.tick_once(input):
			tick_ok = false
			break
		var state: PackedFloat64Array = session.sim.state
		var velocity: PackedFloat64Array = M.q_rotate(state.slice(6, 10), state.slice(3, 6))
		var horizontal := sqrt(velocity[0] * velocity[0] + velocity[1] * velocity[1])
		max_speed = maxf(max_speed, horizontal)
		var in_pace := horizontal >= float(course.target_speed_mps) * float(course.pace_min_ratio) \
			and horizontal <= float(course.target_speed_mps) * float(course.pace_max_ratio)
		speed_hold = speed_hold + 1 if in_pace else 0
		longest_hold = maxi(longest_hold, speed_hold)
		if session.tick % 240 == 0:
			var telem: Dictionary = session.telemetry_snapshot()
			breadcrumbs.append({tick = session.tick, north_m = state[0], east_m = state[1],
				speed_mps = horizontal, airborne = telem.airborne, damage = telem.damage,
				next_gate = pilot.observe().next_gate})
	var observation: Dictionary = pilot.observe()
	var reason := str(observation.reason)
	if not tick_ok: reason = "accepted tick rejected: " + session.fault_reason
	if not observer.failure.is_empty(): reason = "observer: " + observer.failure
	if reason.is_empty() and not observation.done: reason = "harness tick limit reached"
	if reason.is_empty() and longest_hold < 120: reason = "requested pace not sustained for 120 accepted ticks"
	phase.end_tick = session.tick
	phase.status = "complete" if reason.is_empty() else "failed"
	phase.pilot = observation
	observer.end(phase)
	var evidence: Dictionary = observer.seal(true)
	if not evidence.complete:
		phase.status = "failed"
		reason = "observer evidence: " + str(evidence.reason)
	var runtime := {identity = {course = course_identity, course_evidence = evidence, backend = backend,
		flight_aircraft = {requested = vehicle, flight = vehicle, model = str(physics.model.id)},
		physics = physics, field = {sha256 = str(loaded.get("sha256", ""))}}, phases = [phase]}
	_write_json(case_dir.path_join("manifest.json"), manifest)
	_write_json(case_dir.path_join("course-session.json"), runtime)
	var final_state: PackedFloat64Array = session.sim.state
	var summary := {name = name_value, status = phase.status, reason = reason, end_tick = session.tick,
		backend = backend, north_m = final_state[0], east_m = final_state[1],
		max_horizontal_speed_mps = max_speed, longest_speed_hold_ticks = longest_hold,
		damage = session.damage_visual_state(), pilot = observation, breadcrumbs = breadcrumbs,
		observer = evidence}
	_write_json(case_dir.path_join("summary.json"), summary)
	print("GOD_CAR_SESSION_CASE: ", JSON.stringify(summary))
	if not reason.is_empty():
		failures += 1
	session.free()


func _write_json(path: String, value: Variant) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("Cannot create evidence: ", path)
		failures += 1
		return
	file.store_string(JSON.stringify(value, "  ", true, true))
	file.close()


func _case_failure(name_value: String, reason: String) -> void:
	failures += 1
	print("GOD_CAR_SESSION_CASE: ", JSON.stringify({name = name_value, status = "failed", reason = reason}))
