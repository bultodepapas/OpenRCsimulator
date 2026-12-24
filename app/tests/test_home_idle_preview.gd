extends SceneTree
## UI-39-S4: Home builds a predicted model only from loaded inputs, after enough idle time, into a free
## slot and without memory pressure; the stream reports every known completion as ready.

const Capacity := preload("res://ui/home_preview_capacity.gd")
const BuildCosts := preload("res://ui/home_preview_build_costs.gd")
const Stream := preload("res://ui/home_preview_stream.gd")
const PreviewResources := preload("res://ui/home_preview_resources.gd")
const VehiclePaint := preload("res://render/vehicle_paint.gd")
const CustomSkin := preload("res://aircraft/custom_skin.gd")
const TRUCK := "mt8-bisonte"
const QUAD := "openrc-fpv5-x1"
const PATH := "user://test_home_idle_preview_costs.cfg"

var _checks := 0
var _failures := 0
var _pressure := false
var _held: Array[Resource] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_stream()
	await _home()
	print("Home idle preview: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


class FakeBroker:
	extends Node
	var completions: Array[Callable] = []
	func warm_vehicle(_vehicle: String, _paint: String, done: Callable, _known: bool, _idle: bool, _part: StringName) -> bool:
		completions.append(done)
		return true
	func cancel_warm(_release := false) -> void:
		pass
	func trim_warm(_suspended := false) -> void:
		pass


func _stream() -> void:
	var stream := Stream.new()
	var broker := FakeBroker.new()
	var targets := [{vehicle = TRUCK, paint = "", known = true}, {vehicle = QUAD, paint = "", known = true},
		{vehicle = "rc-blimp-5m", paint = "tiburon-blanco", known = true}, {vehicle = "monster-car-2", paint = "", known = false}]
	var next := func(_cursor: Dictionary) -> Dictionary: return targets.pop_front() if not targets.is_empty() else {}
	var t := 10_000
	stream.tick(broker, "home|a", next, t)
	_check("a new intent records when it began", stream.context_since_msec == t)
	for step in 40:
		t += 40
		stream.tick(broker, "home|a", next, t)
		while not broker.completions.is_empty():
			broker.completions.pop_front().call(true)
	_check("near and idle completions with a known paint are ready",
		stream.ready.map(func(row: Dictionary) -> String: return row.vehicle) == [TRUCK, QUAD, "rc-blimp-5m"])
	_check("the intent start is unchanged while it lasts", stream.context_since_msec == 10_000)
	stream.tick(broker, "home|b", next, t + 40)
	_check("a new intent clears the ready list", stream.ready.is_empty() and stream.context_since_msec == t + 40)
	broker.free()


func _hold_inputs(id: String) -> void:
	var scene := PreviewResources.home_path_for(id, "")
	if not scene.is_empty():
		_held.append(load(scene))
	for path: String in VehiclePaint.resource_paths(PreviewResources._paint_family(id), ""):
		_held.append(load(path))


func _home() -> void:
	BuildCosts.enabled = true
	BuildCosts.path = PATH
	BuildCosts.clear()
	Capacity.override = 3
	Capacity.pressure_probe = func() -> bool: return _pressure
	var home: Node3D = load("res://ui/home_scene.gd").new()
	root.add_child(home)
	await process_frame
	_check("unloaded inputs are never built here", home.stage_idle_preview(TRUCK, "", 60_000) == "skip"
		or home.inputs_resident(TRUCK, ""))
	_hold_inputs(TRUCK)
	_hold_inputs(QUAD)
	_check("loaded inputs are resident", home.inputs_resident(TRUCK, "") and home.inputs_resident(QUAD, ""))
	_check("an unmeasured build stays out of visible Home", home.stage_idle_preview(TRUCK, "", 60_000) == "skip")
	BuildCosts.record(TRUCK, "", home.QUICK_BUILD_USEC)
	_check("a quick measured build waits for the short pause", home.stage_idle_preview(TRUCK, "", home.IDLE_QUICK_MSEC - 1) == "wait")
	_check("a quick measured build starts after the short pause", home.stage_idle_preview(TRUCK, "", home.IDLE_QUICK_MSEC) == "built")
	var truck: Dictionary = home._preview_models.get(TRUCK, {})
	_check("the predicted model stays detached", not truck.is_empty() and truck.root.get_parent() == null)
	_check("a model already kept is skipped", home.stage_idle_preview(TRUCK, "", 60_000) == "skip")
	var custom: String = CustomSkin.ID_PREFIX + "0".repeat(CustomSkin.HASH_PREFIX_LENGTH)
	_check("the custom paint fixture has the installed-paint form", CustomSkin.is_custom_id(custom))
	_check("a custom paint is never predicted", home.stage_idle_preview(QUAD, custom, 60_000) == "skip")
	_pressure = true
	_check("memory pressure skips predictions", home.stage_idle_preview(QUAD, "", 60_000) == "skip")
	_pressure = false
	home.preview_pending = true
	_check("a pending selection makes a prediction wait", home.stage_idle_preview(QUAD, "", 60_000) == "wait")
	home.preview_pending = false
	BuildCosts.record(QUAD, "", home.QUICK_BUILD_USEC + 1)
	_check("more idle time cannot admit a slow build", home.stage_idle_preview(QUAD, "", 60_000) == "skip")
	BuildCosts.record(QUAD, "", 1_000)
	_check("a cheaper estimate admits the model", home.stage_idle_preview(QUAD, "", 60_000) == "built")
	_check("the prediction records its cost", BuildCosts.usec(QUAD, "") > 0)
	_check("a full cache skips predictions instead of evicting", home._preview_models.size() == 3
		and home.stage_idle_preview("rc-blimp-5m", "tiburon-blanco", 60_000) == "skip" and home._preview_models.size() == 3)
	home.show_aircraft(TRUCK)
	_check("selecting a predicted model reuses it", home.airplane.root == truck.root and truck.root.get_parent() == home)
	home.free()
	load("res://ui/home_scene.gd").discard_parked_preview()
	_held.clear()
	Capacity.override = -1
	Capacity.pressure_probe = Callable()
	BuildCosts.clear()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	BuildCosts.path = BuildCosts.PATH
	BuildCosts.enabled = false
	await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("FAIL: " + label)
