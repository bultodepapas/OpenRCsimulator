extends SceneTree
## F3: defer RenderingDevice pipeline-cache writes during a running vehicle activity.
## Run: godot --headless --path app --script res://tests/test_pipeline_cache_gate.gd

const Gate := preload("res://render/pipeline_cache_gate.gd")


class FakeApp extends Node:
	var flight: Node
	var ground_vehicle: Node3D
	var _loading_active := false


class Activity extends Node3D:
	var session: Node


class Session extends Node:
	var sim: Node
	var paused := true


class Kernel extends Node:
	var paused := false


var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, str(detail)])


func _chunk() -> float:
	return float(ProjectSettings.get_setting(Gate.SETTING))


func _run() -> void:
	var original := _chunk()
	_check("no AppRoot: nothing is running", not Gate.flight_running(self))
	var app := FakeApp.new()
	app.name = "AppRoot"
	root.add_child(app)
	var gate: Node = Gate.new()
	root.add_child(gate)
	_check("per-frame processing is limited to RenderingDevice", gate.is_processing() == (RenderingServer.get_rendering_device() != null))
	gate._process(0.0)
	_check("Home keeps the project value", _chunk() == original and not gate._deferring, _chunk())
	var flight := Activity.new()
	app.add_child(flight)
	app.flight = flight
	gate._process(0.0)
	_check("an activity awaiting its session keeps the idle value", _chunk() == original)
	var session := Session.new()
	var kernel := Kernel.new()
	app.add_child(session)
	session.add_child(kernel)
	session.sim = kernel
	flight.session = session
	gate._process(0.0)
	_check("a running flight defers the writes", _chunk() == Gate.FLIGHT_CHUNK_MB and gate._deferring, _chunk())
	kernel.paused = true
	gate._process(0.0)
	_check("a fixed-wing or helicopter menu pauses the kernel while the tree draws", not paused and _chunk() == original)
	kernel.paused = false
	gate._process(0.0)
	_check("resuming the kernel defers writes", _chunk() == Gate.FLIGHT_CHUNK_MB)
	paused = true
	gate._process(0.0)
	_check("the pause menu writes the deferred growth", _chunk() == original, _chunk())
	paused = false
	gate._process(0.0)
	app._loading_active = true
	gate._process(0.0)
	_check("a loading screen writes as configured", _chunk() == original, _chunk())
	app._loading_active = false
	gate._process(0.0)
	_check("the flight defers again after loading", _chunk() == Gate.FLIGHT_CHUNK_MB, _chunk())
	flight.free()
	gate._process(0.0)
	_check("a freed flight (back Home) restores the project value", _chunk() == original, _chunk())
	var truck := Activity.new()
	app.add_child(truck)
	app.ground_vehicle = truck
	truck.session = session
	gate._process(0.0)
	_check("the car, drone and airship Ready menu keeps the idle value", not kernel.paused and _chunk() == original)
	session.paused = false
	gate._process(0.0)
	_check("the RC truck defers the writes too", _chunk() == Gate.FLIGHT_CHUNK_MB, _chunk())
	session.paused = true
	gate._process(0.0)
	_check("opening the garage permits cache writes while the tree draws", not paused and _chunk() == original)
	session.paused = false
	gate._process(0.0)
	gate.free()
	# Exit: no background save may start once the autoload leaves (engine finalize would deadlock on it).
	_check("leaving the tree (application exit) keeps background saves off", _chunk() == Gate.FLIGHT_CHUNK_MB, _chunk())
	truck.free()
	app.free()
	ProjectSettings.set_setting(Gate.SETTING, original)
	print("pipeline cache gate: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
