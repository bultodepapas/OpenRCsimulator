extends SceneTree
## Real reference-session takeoff through the ordinary keyboard command path.
## This is a software integration check; no renderer, Home UI or hardware claim.
const Session := preload("res://sim/flight_session.gd")
const Field := preload("res://data/field_loader.gd")
const Start := preload("res://physics/ground_start.gd")
const Weather := preload("res://physics/wind_config.gd")
const WindPresets := preload("res://ui/wind_presets.gd")
const Pilot := preload("pilot.gd")
const Observer := preload("course_observer.gd")

var checks := 0
var failures := 0
var session: Node
var observer_before := PackedByteArray()
var observation_read_only := true


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures += 1
	print(("ok   " if condition else "FAIL ") + label)
	return condition


func _run() -> void:
	var path := OS.get_environment("OPENRC_COURSE_TEST_MANIFEST")
	var directory := OS.get_environment("OPENRC_COURSE_TEST_OUT")
	if not _check(not path.is_empty() and not directory.is_empty(), "explicit manifest and fresh evidence directory supplied"):
		quit(2)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not _check(parsed is Dictionary and parsed.get("course", {}).get("kind") == "runway_takeoff", "runway course manifest supplied"):
		quit(2)
		return
	var options: Dictionary = parsed
	if not _check(not DirAccess.dir_exists_absolute(directory) and DirAccess.make_dir_recursive_absolute(directory) == OK, "fresh evidence directory created"):
		quit(2)
		return
	var loaded := Field.load_from()
	if not _check(loaded.ok, "actual Club Field loaded"):
		quit(2)
		return
	session = Session.new()
	session.setup_stage_backend("gdscript_reference")
	session.setup()
	root.add_child(session)
	session.set_physics_process(false)
	session.sim.set_physics_process(false)
	session.crash_auto_restart = false
	_check(session.set_field(loaded.field), "actual runway surface table installed")
	_check(session.setup_weather(WindPresets.apply(Weather.defaults(), str(options.weather))), "requested weather installed")
	var spot := Start.threshold(loaded.field)
	if not _check(session.reset_on_runway(spot.north, spot.east, spot.heading), "ordinary runway start admitted: " + str(session.start_error) + " " + str(session.pause_reason)):
		_write_json(directory.path_join("preparation-failure.json"), {case = options.id,
			start_error = session.start_error, pause_reason = session.pause_reason,
			weather = session.weather_configuration(), qualified = false})
		session.free()
		quit(2)
		return
	var pilot := Pilot.new()
	if not _check(pilot.configure(session, loaded.field, {}, options).ok, "ordinary keyboard pilot configured"):
		session.free()
		quit(2)
		return
	session.read_raw = pilot.read_raw
	session.input_enabled = true
	# Exaggerate a slow loading/render boundary: ordinary input callbacks must
	# retain idle controls until the measured takeoff phase is explicitly begun.
	session.resume()
	var held_idle := true
	for _idle_tick: int in 480:
		session._physics_process(session.sim.dt())
		held_idle = held_idle and session.commands.throttle == 0.0 and pilot.pilot_updates == 0
		session.sim.step()
	_check(held_idle, "two-second pre-phase delay holds idle without recovery guidance")
	var field_hash := FileAccess.get_sha256(Field.DEFAULT_PATH)
	var identity := {vehicle_id = str(options.aircraft), model_id = str(session.aircraft.model.id),
		field_id = str(loaded.field.id), course_id = str(options.course.course_id),
		course_identity = field_hash, backend = session.stage_backend_identity()}
	for surface: Dictionary in loaded.field.surfaces:
		if surface.id == loaded.field.runway:
			identity.runway = {center_north_m = surface.center_north, center_east_m = surface.center_east,
				length_east_west_m = surface.length_east_west, width_north_south_m = surface.width_north_south}
	var observer := Observer.new()
	_check(observer.configure(directory, options), "raw evidence opened")
	session.sim.stepped.connect(_before_observation)
	_check(observer.bind(session, loaded.field, identity), "observer attached to accepted plane tick")
	session.sim.stepped.connect(_after_observation)
	var phase := {cycle = 0, index = 3, id = "0-3-takeoff", name = "takeoff", requested = true,
		start_tick = int(session.sim.tick), status = "running"}
	_check(pilot.begin_phase("takeoff").ok, "takeoff phase admitted")
	observer.begin(phase)
	session.resume()
	for _step: int in 240 * 60:
		session._physics_process(session.sim.dt())
		if pilot.done or pilot.failed or not session.crash.is_empty() or not observer.failure.is_empty(): break
		var before_tick: int = session.sim.tick
		session.sim.step()
		if session.sim.tick != before_tick + 1 or not session.sim.fault_reason.is_empty(): break
	var complete: bool = pilot.done and not pilot.failed and session.crash.is_empty() \
		and session.sim.fault_reason.is_empty() and observer.failure.is_empty()
	phase.end_tick = int(session.sim.tick)
	phase.status = "complete" if complete else "failed"
	observer.end(phase)
	var receipt := observer.seal(complete)
	var runtime := {identity = {flight_aircraft = {requested = options.aircraft, flight = options.aircraft,
		model = identity.model_id}, backend = identity.backend, field = {sha256 = field_hash},
		course = identity, course_evidence = receipt, physics = session.stage_backend_status(),
		effective_weather = session.weather_configuration()}, phases = [phase],
		scope = "headless_reference_session_no_home_renderer_or_hardware", pilot = pilot.observe()}
	# Keep the exact Python request bytes: Godot parses JSON numbers as floats.
	var manifest_copy := FileAccess.open(directory.path_join("manifest.json"), FileAccess.WRITE)
	if manifest_copy != null:
		manifest_copy.store_string(FileAccess.get_file_as_string(path))
		manifest_copy.close()
	_write_json(directory.path_join("course-session.json"), runtime)
	_check(observation_read_only, "observer preserved accepted physical state, modes and inputs")
	_check(observer.failure.is_empty() and receipt.complete, "continuous finite wheel evidence sealed: " + observer.failure)
	_check(complete, "actual runway takeoff completed: " + str(pilot.observe()))
	print("RUNWAY_COURSE_SESSION: ", JSON.stringify({case = options.id, tick = session.sim.tick,
		checks = checks, failures = failures, evidence = directory, receipt = receipt}))
	session.free()
	quit(0 if failures == 0 else 1)


func _physical_bytes() -> PackedByteArray:
	return var_to_bytes([session.sim.tick, session.sim.state, session.sim.aux,
		session.sim.continuous, session.sim.modes, session.sim.inputs])


func _before_observation(tick: int, _time: float, _state: PackedFloat64Array,
		_loads: PackedFloat64Array, _inputs: PackedFloat64Array, _aux: PackedFloat64Array) -> void:
	observer_before = _physical_bytes() if tick <= 120 or tick % 240 == 0 else PackedByteArray()


func _after_observation(_tick: int, _time: float, _state: PackedFloat64Array,
		_loads: PackedFloat64Array, _inputs: PackedFloat64Array, _aux: PackedFloat64Array) -> void:
	if not observer_before.is_empty(): observation_read_only = observation_read_only and observer_before == _physical_bytes()


static func _write_json(path: String, value: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(value, "\t", true, true) + "\n")
		file.close()
