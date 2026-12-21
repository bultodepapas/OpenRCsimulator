extends SceneTree
## GOD-14a: flight outcomes end their phase only; accidents keep the Home return; a sealed run stays quiet.
## Fakes stand in for the session, pilot and AppRoot; no scene, aircraft or artifact directory is used.


class ProbeDriver extends "res://debug/godtest_driver.gd":
	var runtime_reports := 0
	func _ready() -> void: pass
	func _process(_delta: float) -> void: pass
	func _write_json(filename: String, _value: Dictionary) -> void:
		if filename == "runtime.json":
			runtime_reports += 1


class FakePilot extends RefCounted:
	var failed := false
	var reason := ""
	var done := false
	func read_raw() -> Dictionary: return {}
	func begin_phase(_name: String) -> Dictionary: return {ok = true}
	func observe() -> Dictionary: return {failed = failed, reason = reason, done = done}


class FakeRadio extends RefCounted:
	var connected := false


class FakeSim extends RefCounted:
	var tick := 1
	var paused := false
	var fault_reason := ""
	var state := PackedFloat64Array([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13])
	func time() -> float: return tick / 240.0


class FakeScreenStack extends RefCounted:
	var current: Node
	func top() -> Node: return current
	func is_top(name_value: String) -> bool: return name_value == "home" and current == null


class FakeFlight extends Node:
	var session: Node


class FakeHome extends RefCounted:
	pass


class FakeApp extends Node:
	signal preparation_drained
	signal audio_drained
	var last_quit_audio_retirement := {}
	var flight: Node
	var ground_vehicle: Node
	var pause_menu: Node
	var home := FakeHome.new()
	var home_build_pending := false
	var _home_rebuild_queued := false
	var _keyboard_reader: Callable
	var screens := FakeScreenStack.new()
	var ended := 0
	func shutdown_home_for_exit() -> Dictionary:
		await preparation_drained
		return {complete = true}
	func retire_shutdown_audio(freeze_surface: bool) -> void:
		assert(not freeze_surface)
		await audio_drained
		last_quit_audio_retirement = {complete = true}
	func open_pause() -> void: pause_menu = self
	func end_flight() -> void:
		ended += 1
		flight = null
		pause_menu = null


class FakeSession extends Node:
	var sim := FakeSim.new()
	var radio := FakeRadio.new()
	var crash := {}
	var holds := {}
	var read_raw: Callable
	var physics_enabled := true
	var external_driver_enabled := false
	var mode := "success"
	var updates := 0
	var pilot: FakePilot
	func _process(_delta: float) -> void:
		updates += 1
		sim.tick += 1
		if updates != 4: return
		match mode:
			"pilot_failure":
				pilot.failed = true
				pilot.reason = "pilot simulation deadline reached"
			"crash": crash = {kind = "injected", reason = "nose first"}
			"done": pilot.done = true


var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _pilot_failure_ends_phase_only()
	await _accident_keeps_home_return()
	await _success_phase_completes()
	_completion_waits_for_preparation()
	_sealed_run_stays_quiet()
	print("GOD_OUTCOME_TESTS: ", failures, " failed")
	quit(0 if failures == 0 else 1)


func _setup(mode: String) -> Dictionary:
	var pilot := FakePilot.new()
	var session := FakeSession.new()
	var flight := FakeFlight.new()
	var app := FakeApp.new()
	var driver := ProbeDriver.new()
	app.name = "AppRoot"
	session.mode = mode
	session.pilot = pilot
	session.read_raw = pilot.read_raw
	flight.session = session
	app.flight = flight
	driver.app = app
	driver.config = {aircraft = "jensen-das-ugly-stik-60", phase_timeout_s = 5}
	driver.bound_activity = flight
	driver.bound_session = session
	driver.pilot = pilot
	driver.running = true
	driver.flight_outcome = "in_progress"
	root.add_child(app)
	root.add_child(session)
	root.add_child(driver)
	return {pilot = pilot, session = session, flight = flight, app = app, driver = driver}


func _teardown(fixture: Dictionary) -> void:
	for key: String in ["driver", "session", "flight", "app"]:
		var node: Node = fixture[key]
		if node.is_inside_tree(): root.remove_child(node)
		node.free()


func _pilot_failure_ends_phase_only() -> void:
	var fixture := _setup("pilot_failure")
	var driver: ProbeDriver = fixture.driver
	driver._begin("recover")
	await driver._fly_phase("recover")
	var record: Dictionary = driver.phases.back() if not driver.phases.is_empty() else {}
	_check(record.get("status") == "failed", "pilot failure ends the phase as failed")
	_check(str(record.get("reason", "")).begins_with("benchmark pilot failed: pilot simulation deadline"), "phase reason names the pilot outcome: " + str(record.get("reason")))
	_check(driver.failure.is_empty() and driver.running and not driver.sealed, "pilot outcome does not seal the run")
	_check(not driver.failure_snapshot.is_empty() and int(driver.failure_snapshot.get("tick", -1)) > 0, "first failed phase captures a state snapshot")
	_check(driver.failure_snapshot.get("state", []).size() == 13, "snapshot keeps the accepted state vector")
	_teardown(fixture)


func _accident_keeps_home_return() -> void:
	var fixture := _setup("crash")
	var driver: ProbeDriver = fixture.driver
	var app: FakeApp = fixture.app
	driver._begin("recover")
	await driver._fly_phase("recover")
	var record: Dictionary = driver.phases.back() if not driver.phases.is_empty() else {}
	_check(record.get("status") == "failed" and str(record.get("reason", "")).begins_with("aircraft accident"), "accident ends the flight phase with its reason")
	_check(driver.flight_lost and driver.flight_outcome == "accident", "accident is recorded as the flight outcome")
	_check(driver.failure_snapshot.get("reason") == "aircraft accident" and driver.failure_snapshot.get("detail", {}).has("crash"), "accident snapshot carries the crash record")
	driver._begin("home")
	var returned: bool = await driver._end_home()
	_check(returned, "Home return succeeds after an accident")
	_check(app.ended == 1, "the normal end-flight route was used once")
	_check(driver.failure.is_empty() and driver.running and not driver.sealed, "an accident does not seal the run; later cycles may continue")
	_check(driver.phase.get("name") == "home" and driver.phase.get("flight_problem_before_home", "").begins_with("aircraft accident"), "Home phase stays open and records the problem it followed")
	driver._end()
	_check(driver.phases.back().get("status") == "complete", "Home phase after an accident completes")
	_teardown(fixture)


func _success_phase_completes() -> void:
	var fixture := _setup("done")
	var driver: ProbeDriver = fixture.driver
	driver._begin("recover")
	await driver._fly_phase("recover")
	_check(driver.phase.get("name") == "recover" and driver.phase.get("pilot", {}).get("done") == true, "a completed pilot phase stays open for its normal end")
	driver._end()
	_check(driver.phases.back().get("status") == "complete" and driver.failure_snapshot.is_empty(), "completed phase has no failure snapshot")
	_teardown(fixture)


func _completion_waits_for_preparation() -> void:
	var fixture := _setup("success")
	var driver: ProbeDriver = fixture.driver
	driver._finish(true)
	_check(driver.sealed and driver.finishing and not driver.running, "measurement stops while the worker drains")
	_check(driver.runtime_reports == 0, "supervisor cannot quit while the worker is active")
	fixture.app.preparation_drained.emit()
	_check(driver.runtime_reports == 0 and driver.finishing, "supervisor waits for mixer retirement after worker drain")
	fixture.app.audio_drained.emit()
	_check(driver.runtime_reports == 1 and not driver.finishing and driver.identity.audio_retirement.complete
		and driver.identity.preview_retirement.complete,
		"retirement evidence precedes release of the supervisor")
	_teardown(fixture)


func _sealed_run_stays_quiet() -> void:
	var fixture := _setup("success")
	var driver: ProbeDriver = fixture.driver
	driver._begin("recover")
	driver._fail("injected instrumentation fault")
	_check(driver.sealed and not driver.running and not driver.finishing, "an instrumentation fault seals the run")
	_check(driver.phases.back().get("status") == "failed" and driver.phases.back().get("reason") == "injected instrumentation fault", "open phase closes with the fault")
	var count := driver.phases.size()
	driver._begin("home")
	driver._event("late", {})
	driver._progress("running")
	driver._end()
	_check(driver.phase.is_empty() and driver.phases.size() == count, "no phase begins, ends or is recorded after sealing")
	_check(driver.failure_snapshot.get("reason") == "injected instrumentation fault", "fault snapshot retained")
	_teardown(fixture)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)
