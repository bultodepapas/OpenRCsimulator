extends SceneTree
## Exit teardown: the night kit (field lights, campfire) leaves the tree within a time bound, the pipeline-cache gate
## leaves background saves off at exit (the pinned engine deadlocks finalizing the RenderingDevice while a
## "PipelineCacheSave" task is pending), and the --quit_trace diagnostic stays silent until enabled.
## Run: godot --headless --path app --audio-driver Dummy --script res://tests/test_quit_teardown.gd

const Gate := preload("res://render/pipeline_cache_gate.gd")
const QuitTrace := preload("res://render/quit_trace.gd")
const Campfire := preload("res://render/world/campfire.gd")
const FieldLights := preload("res://render/world/field_lights.gd")
const TEARDOWN_BOUND_MS := 2000


class Owner extends Node:
	var exited := false

	func _exit_tree() -> void:
		exited = true


## A capture: the flight exists but its kernel is paused, so the gate keeps the idle (background-save) value.
class FakeApp extends Node:
	var flight: Node
	var ground_vehicle: Node3D
	var _loading_active := false


class Activity extends Node3D:
	var session: Node


class Session extends Node:
	var sim: Node


class Kernel extends Node:
	var paused := true


var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, str(detail)])


func _run() -> void:
	_test_trace_off_by_default()
	_test_gate_exit()
	await _test_night_kit_teardown()
	_test_trace_reports_owners()
	print("quit teardown: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_trace_off_by_default() -> void:
	_check("quit trace is off unless --quit_trace", not QuitTrace.enabled)
	QuitTrace.mark("test", "ignored")
	_check("a disabled trace records nothing", QuitTrace._last_ms == -1 and not QuitTrace._quitting)


## Capture route: the kernel is paused, so the gate never deferred; its exit must still stop background saves.
func _test_gate_exit() -> void:
	var original: Variant = ProjectSettings.get_setting(Gate.SETTING)
	var app := FakeApp.new()
	app.name = "AppRoot"
	root.add_child(app)
	var flight := Activity.new()
	var session := Session.new()
	var kernel := Kernel.new()
	app.add_child(flight)
	flight.add_child(session)
	session.add_child(kernel)
	session.sim = kernel
	flight.session = session
	app.flight = flight
	var gate: Node = Gate.new()
	root.add_child(gate)
	gate._process(0.0)
	_check("a paused capture keeps the idle chunk", float(ProjectSettings.get_setting(Gate.SETTING)) == float(original))
	gate.free()
	_check("exit raises the chunk beyond any growth", float(ProjectSettings.get_setting(Gate.SETTING)) == Gate.FLIGHT_CHUNK_MB)
	# Deferring flight at exit: the old gate restored the idle value here, re-enabling saves during engine cleanup.
	gate = Gate.new()
	root.add_child(gate)
	kernel.paused = false
	gate._process(0.0)
	gate.free()
	_check("exit after a running flight keeps saves off", float(ProjectSettings.get_setting(Gate.SETTING)) == Gate.FLIGHT_CHUNK_MB)
	app.free()
	ProjectSettings.set_setting(Gate.SETTING, original)


func _test_night_kit_teardown() -> void:
	var loaded: Dictionary = FieldLights.load_from()
	_check("default field lights load", bool(loaded.get("ok", false)), loaded.get("errors", []))
	var world := Node3D.new()
	world.name = "NightKit"
	root.add_child(world)
	if loaded.get("ok", false):
		world.add_child(FieldLights.build(loaded.lights))
	var fire: Node3D = Campfire.build()
	world.add_child(fire)
	fire.configure(true, Environment.new(), 1.0)
	for frame: int in 5:
		fire.update_visual(1.0 + frame / 60.0)
		await process_frame
	var started := Time.get_ticks_msec()
	world.free()
	var elapsed := Time.get_ticks_msec() - started
	_check("night kit teardown is bounded", elapsed < TEARDOWN_BOUND_MS, "%d ms" % elapsed)


func _test_trace_reports_owners() -> void:
	QuitTrace.enable(self)
	var owner := Owner.new()
	root.add_child(owner)
	_check("removals before the quit mark are not reported", QuitTrace._last_ms == -1)
	QuitTrace.mark("test", "quit requested")
	var marked: int = QuitTrace._last_ms
	_check("the quit mark prints", marked >= 0 and QuitTrace._quitting)
	QuitTrace._last_ms = marked - 1 # any later report moves it forward
	owner.free()
	_check("an owner with teardown is reported after its exit", QuitTrace._last_ms >= marked)
	QuitTrace.enabled = false
	QuitTrace._quitting = false
	QuitTrace._last_ms = -1
	if node_removed.is_connected(QuitTrace._on_node_removed):
		node_removed.disconnect(QuitTrace._on_node_removed)
	QuitTrace._watched = null
