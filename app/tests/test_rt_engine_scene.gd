extends SceneTree
## VQ-RT-E4 stage 1, application side: the controller's use of the engine-owned caster scene (lane patch 0006).
## Headless, no GPU: a fake engine replaces `_engine`, `_engine_has` and `_engine_status`, records every call and keeps
## the marked instances, so `_pre_draw` runs the real state machine. Covers the fallback to the script registry, the
## marked set (stock Stik and a hand-built static field with shared and exclusive nodes), enable/disable ordering,
## confirmation from the engine status, the owned-state recheck, unmarking on yield, retire, static drop and freed
## nodes, the absence of any script-registry object and describe(). Flight shell: the silhouette instances are marked by
## RID beside the separate meshes, only with engine shadow ownership, and the cue follows the form drawn now.

const Session := preload("res://render/ray_tracing/flight_session.gd")
const Controller := preload("res://render/ray_tracing/controller.gd")
const EngineScene := preload("res://render/ray_tracing/engine_scene.gd")
const CasterColor := preload("res://render/ray_tracing/caster_color.gd")
const SceneGeometry := preload("res://render/ray_tracing/scene_geometry.gd")
const Projected := preload("res://render/projected_shadow.gd")
const PropBreak := preload("res://render/crash/prop_break.gd")
const PropellerBlur := preload("res://render/propeller_blur.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const StaticCasters := preload("res://render/ray_tracing/static_casters.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")
const ImportedVegetation := preload("res://scenery/imported_vegetation.gd")
const FoliageCoverage := preload("res://render/ray_tracing/foliage_coverage.gd")
const Emissive := preload("res://render/ray_tracing/emissive_casters.gd")
const KitLights := preload("res://render/world/aircraft_lights.gd")
const Shell := preload("res://render/aircraft_flight_shell.gd")

const OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const ON := GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## The controller over a fake lane engine with patch 0006. `marks` holds the instances marked now (RID -> true).
class FakeEngineController extends "res://render/ray_tracing/controller.gd":
	var methods := {&"openrc_rt_is_available": true, &"openrc_rt_set_scene": true, &"openrc_rt_set_lights": true,
		&"openrc_rt_set_ambient": true, &"openrc_rt_get_status": true, &"openrc_rt_set_engine_scene": true,
		&"instance_set_openrc_rt_caster": true}
	var engine_status := {"engine_scene_available": true, "engine_scene": false, "engine_error": "", "instances": 0,
		"tlas_instances": 4, "blas_count": 4, "pending_builds": 0, "blas_failed": 0, "skipped_hidden": 0,
		"skipped_multimesh": 0, "skipped_skinned": 0, "skipped_other": 0, "skipped_alpha_tested": 0,
		"skipped_surfaces": 0, "last_build_usec": 12}
	var calls: Array = [] # [method, arguments]
	var marks := {}
	## Meshes whose cast setting is recorded when the engine scene is disabled.
	var watched: Array = []
	var cast_at_disable: Array = []
	var status_reads := 0
	var completed_draws := 0

	func _drawn_frames() -> int:
		return completed_draws

	func _engine_has(method: StringName) -> bool:
		return methods.has(method)

	func _engine(method: StringName, arguments: Array = []) -> Variant:
		if not _engine_has(method):
			return null
		calls.append([method, arguments.duplicate()])
		match method:
			&"openrc_rt_set_debug_flags":
				engine_status.debug_flags = int(arguments[0])
			&"openrc_rt_is_available":
				return true
			&"instance_set_openrc_rt_caster":
				if bool(arguments[1]):
					marks[arguments[0]] = true
				else:
					marks.erase(arguments[0])
			&"openrc_rt_set_engine_scene":
				engine_status.engine_scene = bool(arguments[1])
				if not bool(arguments[1]):
					cast_at_disable = watched.map(func(mesh: Variant) -> int:
						return int((mesh as MeshInstance3D).cast_shadow) if is_instance_valid(mesh) else -1)
		return null

	func _engine_status() -> Dictionary:
		status_reads += 1
		var status := engine_status.duplicate()
		status.enabled = engine_status.get("enabled", true)
		status.active = engine_status.get("active", true)
		status.instances = marks.size()
		return status

	func count(method: StringName) -> int:
		return calls.filter(func(call: Array) -> bool: return call[0] == method).size()

	func index_of(method: StringName, first_argument_index: int, value: Variant) -> int:
		for index in calls.size():
			if calls[index][0] == method and calls[index][1][first_argument_index] == value:
				return index
		return -1


## VQ-RT-E4 stage 2: the same fake engine with lane patch 0008's MultiMesh status keys.
class FakeMultiMeshController extends FakeEngineController:
	func _init() -> void:
		engine_status.merge({"multimesh_batches": 0, "multimesh_items": 0, "multimesh_items_dropped": 0,
			"last_multimesh_rebuilds": 0}, true)


## Lane patch 0011 on top: the engine owns the traced instances' sun shadows and answers per instance. `traced` holds
## the instances it reports as traced (RID -> true).
class FakeOwnershipController extends FakeMultiMeshController:
	var traced := {}

	func _init() -> void:
		super()
		methods[&"openrc_rt_set_engine_shadow_ownership"] = true
		methods[&"openrc_rt_instance_is_traced"] = true
		engine_status.merge({"engine_shadow_ownership": false, "traced_instances": 0, "instances_partial": 0,
			"excluded_from_shadow_maps": 0}, true)

	func _engine(method: StringName, arguments: Array = []) -> Variant:
		var result: Variant = super(method, arguments)
		match method:
			&"openrc_rt_set_engine_shadow_ownership":
				engine_status.engine_shadow_ownership = bool(arguments[0])
			&"openrc_rt_instance_is_traced":
				return traced.get(arguments[0], false) and marks.has(arguments[0])
		return result


class NightController extends FakeOwnershipController:
	var lit := true

	func _select_lamps() -> Array[Dictionary]:
		var lamps: Array[Dictionary] = []
		if lit:
			for index in 16:
				lamps.append({"position": Vector3(index, 1, 0), "stop": 0.2})
		return lamps


## Lane patch 0010 on top of 0011: per-caster colours. `colors` holds the colour of each instance now (RID -> Color);
## `color_calls` counts the setter per instance; `unmarked_colors` counts calls for an instance that is not marked.
class FakeColorController extends FakeOwnershipController:
	var colors := {}
	var color_calls := {}
	var unmarked_colors := 0

	func _init() -> void:
		super()
		methods[&"instance_set_openrc_rt_caster_color"] = true
		methods[&"openrc_rt_set_specular"] = true

	func _engine(method: StringName, arguments: Array = []) -> Variant:
		var result: Variant = super(method, arguments)
		if method == &"instance_set_openrc_rt_caster_color":
			if not marks.has(arguments[0]):
				unmarked_colors += 1
			colors[arguments[0]] = arguments[1]
			color_calls[arguments[0]] = int(color_calls.get(arguments[0], 0)) + 1
		return result


## Lane patch 0015 on top of 0008: coverage marks. `coverages` holds each instance's coverage now (RID -> [coverage,
## cells]); `unmarked_coverage` counts a coverage set on an instance that is not marked.
class FakeCoverageController extends FakeMultiMeshController:
	var coverages := {}
	var unmarked_coverage := 0

	func _init() -> void:
		super()
		methods[StaticCasters.COVERAGE_METHOD] = true
		engine_status.merge({"coverage_instances": 0, "coverage_tlas_instances": 0, "alpha_tested_traced_solid": 0,
			"alpha_tested_traced_coverage": 0, "coverage_rays": 3, "coverage_rays_active": 0}, true)

	func _engine(method: StringName, arguments: Array = []) -> Variant:
		var result: Variant = super(method, arguments)
		if method == StaticCasters.COVERAGE_METHOD and _engine_has(method):
			if not marks.has(arguments[0]):
				unmarked_coverage += 1
			if float(arguments[1]) < 0.0:
				coverages.erase(arguments[0])
			else:
				coverages[arguments[0]] = [float(arguments[1]), int(arguments[2])]
		return result


## Lane patch 0016 on top of 0010: emissive casters. `emissions` holds each instance's last emission call (RID ->
## [Color, energy, emission_only]); `unmarked_emissions` counts a non-clearing call for an instance that is not marked.
class FakeEmissionController extends FakeColorController:
	var emissions := {}
	var unmarked_emissions := 0

	func _init() -> void:
		super()
		methods[Emissive.EMISSION] = true

	func _engine(method: StringName, arguments: Array = []) -> Variant:
		var result: Variant = super(method, arguments)
		if method == Emissive.EMISSION:
			if bool(arguments[3]) and not marks.has(arguments[0]):
				unmarked_emissions += 1
			emissions[arguments[0]] = [arguments[1], float(arguments[2]), bool(arguments[3])]
		return result


## The projected field cues' manager, as far as the controller uses it.
class FakeManager extends Node:
	var projectors: Array = []
	var suppressed: Array = []

	func suppress_sources(sources: Array) -> int:
		suppressed = sources.duplicate()
		return sources.size()


class FakeProjector extends Node:
	var source: Node3D
	## The cue's shape bounds in the source's frame (projected_shadow.gd `bounds`).
	var bounds := AABB()


## The field shadow policy's two queries the static world uses.
class FakePolicy extends Node:
	var natives: Array = []
	var cues_shown := true

	func native_casters() -> Array:
		return natives

	func projected_cues_shown() -> bool:
		return cues_shown


var checks := 0
var failures := 0


func _initialize() -> void:
	StaticCasters.vegetation_reach_limit_m = StaticCasters.VEGETATION_REACH_M # fixtures stand beyond the default reach
	_run.call_deferred()


func _run() -> void:
	ShadowSettings.apply({"shadow_technique": "auto"})
	_test_fallback()
	_test_frame_costs()
	_test_debug_claim()
	_test_world_audit()
	_test_reflection_field()
	await _test_stik_marks()
	await _test_static_marks()
	await _test_confirmation()
	await _test_owned_recheck()
	await _test_yield_and_retire()
	_test_freed_nodes()
	await _test_multimesh()
	await _test_multimesh_handback()
	await _test_multimesh_staleness()
	await _test_multimesh_absent()
	await _test_traced_only_marks()
	await _test_people_marks()
	await _test_coverage_marks()
	await _test_coverage_absent()
	await _test_engine_ownership()
	await _test_lamp_confirmation()
	await _test_night_maintenance()
	await _test_inactive_tlas()
	await _test_suspended_health()
	await _test_engine_ownership_teardown()
	await _test_mark_refresh()
	await _test_aircraft_probe_refresh()
	await _test_caster_colors()
	await _test_colors_absent()
	await _test_emissive_casters()
	await _test_emissive_absent()
	await _test_flight_shell()
	await _test_flight_shell_without_ownership()
	_test_shell_accessor()
	await _test_extra_shell()
	Controller._claim = null
	ShadowSettings.apply({})
	print("RT engine scene: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)


func check(label: String, ok: bool, detail: String = "") -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label, (" " + detail) if detail != "" else "")


func _box(node_name: String, size := Vector3(1, 1, 1)) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	var box := BoxMesh.new()
	box.size = size
	box.material = StandardMaterial3D.new()
	node.mesh = box
	return node


func _rids(nodes: Array) -> Array:
	var rids: Array = []
	for node: Variant in nodes:
		rids.append((node as GeometryInstance3D).get_instance())
	rids.sort()
	return rids


func _marked(controller: FakeEngineController) -> Array:
	var rids: Array = controller.marks.keys()
	rids.sort()
	return rids


func _test_frame_costs() -> void:
	var controller := FakeEngineController.new()
	check("disabled timing has no frame ring", controller._costs == null and not controller.describe().has("cpu_profile"))
	controller.enable_frame_costs()
	var costs := controller._costs
	check("empty profile", costs.report().retained == 0)
	for i in costs.CAPACITY + 1:
		costs.begin()
		costs.add(costs.CLOTH, Time.get_ticks_usec() - (10000000 if i == 0 else 10))
		costs.finish(Time.get_ticks_usec())
	var profile: Dictionary = controller.describe().cpu_profile
	check("bounded frame ring", profile.frames == costs.CAPACITY + 1 and profile.retained == costs.CAPACITY)
	check("overwritten outlier and ordered percentiles", profile.microseconds.cloth.max < 10000000
		and profile.microseconds.cloth.p95 >= profile.microseconds.cloth.p50 and profile.microseconds.cloth.p50 >= 10)
	check("empty stages stay zero", profile.microseconds.marks.max == 0)
	controller.free()


func _test_world_audit() -> void:
	var audit := Controller.WorldAudit.new()
	audit.begin(7, 3)
	audit.observe(7, 3)
	audit.end(0)
	audit.observe(8, 4)
	audit.begin(7, 4)
	audit.observe(7, 4)
	check("a scene restart advances only the native sequence", audit.errors == 0 and audit.comparisons == 2)
	audit.observe(7, 5)
	audit.observe(8, 4)
	audit.end(4)
	audit.begin(7, 4)
	check("reject external takeover, stale owner, incomplete retirement and reused generation", audit.errors == 4)


func _test_debug_claim() -> void:
	var owner := FakeEngineController.new()
	owner.integrated = true
	owner.methods[Controller.DEBUG_FLAGS] = true
	owner.engine_status.debug_flags = 2
	owner.requested_debug_flags = 1736
	owner._apply_debug_flags()
	check("refused claimant cannot change renderer flags", owner.count(Controller.DEBUG_FLAGS) == 0)
	Controller._claim = weakref(owner)
	owner._generation = Controller._world_generation
	owner._apply_debug_flags()
	check("bound controller applies comparison flags", owner.engine_status.debug_flags == 1736)
	owner._fail("test binding failure")
	check("binding failure restores previous flags", owner.engine_status.debug_flags == 2)
	owner.retire()
	check("late retirement leaves flags alone", owner.count(Controller.DEBUG_FLAGS) == 2)
	owner.free()
	var fresh := FakeEngineController.new()
	Controller._claim = weakref(fresh)
	fresh.integrated = true
	fresh._generation = Controller._world_generation
	fresh.methods[Controller.DEBUG_FLAGS] = true
	fresh._apply_debug_flags()
	check("ordinary flight never reads comparison status", fresh.status_reads == 0)
	fresh.requested_debug_flags = 200
	fresh._apply_debug_flags()
	fresh.retire()
	check("normal retirement clears comparison flags", fresh.engine_status.debug_flags == 0)
	fresh.free()


func _test_reflection_field() -> void:
	var field := Node3D.new()
	root.add_child(field)
	var ground := _box("NearField")
	var material := ShaderMaterial.new()
	material.shader = load("res://render/ground.gdshader")
	ground.material_override = material
	field.add_child(ground)
	var sector := _box("FarSector")
	sector.material_override = material
	sector.position = Vector3(900.0, 0.0, 0.0)
	sector.set_meta("rt_horizon_sector", true)
	ground.add_child(sector)
	field.add_child(_box("Other"))
	var controller := FakeEngineController.new()
	var emission := &"instance_set_openrc_rt_caster_emission"
	controller.methods[emission] = true
	controller.methods[EngineScene.COLOR] = true
	var scene := EngineScene.new()
	scene.engine = controller._engine
	scene.colors = true
	scene.enable(field.get_world_3d())
	scene.set_reflection_field(field)
	scene.mark_all([], false)
	check("H4a skips unqualified field geometry", controller.marks.is_empty())
	scene.unmark_all()
	field.set_meta("surfaces_consolidated", true)
	var camera := Camera3D.new()
	field.add_child(camera)
	material.set_shader_parameter("rt_terrain_center", Vector2.ZERO)
	var prior := OS.get_environment("OPENRC_RT_TERRAIN")
	OS.set_environment("OPENRC_RT_TERRAIN", "clipmap")
	scene.set_reflection_field(field, camera)
	OS.set_environment("OPENRC_RT_TERRAIN", prior)
	scene.mark_all([], false)
	camera.position = Vector3(288.5, 4.0, -20.5)
	scene.mark_all([], false)
	check("H4b camera cut snaps the live map", material.get_shader_parameter("rt_terrain_center") == Vector2(288, -24))
	camera.free()
	scene.mark_all([], false)
	check("H4b retired camera leaves the last map valid", material.get_shader_parameter("rt_terrain_center") == Vector2(288, -24))
	check("H4a only the near ground participates", scene.marked_nodes() == [ground])
	check("H4a reflected terrain takes no sun ownership", controller.index_of(emission, 3, true) >= 0)
	var calls := controller.calls.size()
	scene.refresh([])
	check("H4a unchanged field skips uploads", calls == controller.calls.size())
	scene.unmark_all()
	check("H4a yield removes the reflection mask", controller.marks.is_empty() and controller.index_of(emission, 3, false) >= 0)
	scene.mark_all([], false)
	ground.mesh = PlaneMesh.new()
	ground.cast_shadow = OFF
	scene.refresh([])
	check("H4a replacement reapplies the mask to receive-only turf", controller.count(emission) == 4
		and scene.marked_nodes() == [ground] and ground.cast_shadow == OFF)
	camera = Camera3D.new()
	field.add_child(camera)
	OS.set_environment("OPENRC_RT_TERRAIN", "clipmap")
	scene.set_reflection_field(field, camera)
	OS.set_environment("OPENRC_RT_TERRAIN", prior)
	scene.unmark_all()
	camera.position = Vector3(820, 5, 0)
	scene.mark_all([], false)
	check("H4b camera reaches far sector", scene.marked_nodes().has(sector) and scene.marked_nodes().has(ground))
	calls = controller.calls.size()
	camera.rotate_y(PI)
	scene.mark_all([], false)
	check("H4b off-screen sector retains its mark", calls == controller.calls.size())
	var aircraft := Node3D.new()
	field.add_child(aircraft)
	aircraft.position = Vector3(840, 12, 0)
	scene.set_aircraft(aircraft)
	camera.position = Vector3.ZERO
	scene.mark_all([], false)
	check("H4b distant aircraft keeps ground in range", scene.marked_nodes().has(sector))
	sector.visible = false
	scene.mark_all([], false)
	check("H4b missing sector leaves a gap", not scene.marked_nodes().has(sector))
	sector.visible = true
	scene.mark_all([], false)
	check("H4b sector returns", scene.marked_nodes().has(sector))
	aircraft.position = Vector3.ZERO
	scene.mark_all([], false)
	check("H4b teleport retires distant geometry", scene.marked_nodes() == [ground])
	scene.disable()
	check("H4a retirement withdraws terrain", controller.marks.is_empty())
	field.free()
	controller.free()


func _test_fallback() -> void:
	var controller := FakeEngineController.new()
	check("script is the default request", controller.caster_scene == "script")
	check("a script request stays on the registry", not controller._resolve_caster_scene()
		and controller._caster_scene_reason == "requested")
	controller.caster_scene = "engine"
	controller.integrated = false
	check("the composite seam falls back", not controller._resolve_caster_scene()
		and controller._caster_scene_reason == "seam not integrated")
	controller.integrated = true
	controller.methods.erase(&"openrc_rt_set_engine_scene")
	check("an engine without patch 0006 falls back", not controller._resolve_caster_scene()
		and controller._caster_scene_reason.contains("no caster-scene API"))
	controller.player_full = true
	controller.world_casters = true
	controller.trace_whole_field = true
	controller.ambient_samples = 4
	controller.specular_samples = 1
	controller.requested_debug_flags = 3389128
	check("partial player engine disables Full terms before binding", not controller._select_caster_scene()
		and not controller.world_casters and not controller.trace_whole_field and controller.ambient_samples == 0
		and controller.specular_samples == 0 and controller.requested_debug_flags == -1)
	controller.player_full = false
	controller.methods[&"openrc_rt_set_engine_scene"] = true
	controller.engine_status.engine_scene_available = false
	controller.engine_status.engine_error = "no ray-tracing pipeline"
	check("an unavailable engine scene falls back with the engine's error", not controller._resolve_caster_scene()
		and controller._caster_scene_reason == "engine scene unavailable: no ray-tracing pipeline", controller._caster_scene_reason)
	var described: Dictionary = controller.describe()
	check("describe() reports the fallback", described.caster_scene == {"requested": "engine", "effective": "script",
		"reason": "engine scene unavailable: no ray-tracing pipeline"} and described.engine_scene.is_empty(),
		str(described.caster_scene))
	controller.engine_status.engine_scene_available = true
	controller.engine_status.engine_error = ""
	check("an available engine scene is used", controller._resolve_caster_scene() and controller._caster_scene_reason == "")
	controller.player_full = true
	check("engine marks alone cannot support player Full", not controller._select_caster_scene()
		and controller._caster_scene_reason.contains("ownership") and not controller._engine_rules)
	controller.player_full = false
	controller.caster_scene = "gpu"
	check("an unknown request falls back", not controller._resolve_caster_scene()
		and controller._caster_scene_reason.begins_with("unknown request"))
	controller.free()
	# The patched editor exposes the API even with the headless dummy renderer.
	var real := Controller.new()
	real.caster_scene = "engine"
	real.integrated = true
	var lane: bool = Engine.get_version_info().build != "official" and RenderingServer.has_method(EngineScene.ENABLE)
	if lane:
		check("headless lane retains the registry when the renderer is unavailable",
			RenderingServer.has_method(EngineScene.MARK) and not real._resolve_caster_scene()
			and real._caster_scene_reason.begins_with("engine scene unavailable"), real._caster_scene_reason)
	else:
		check("the official engine falls back to the script registry", not real._resolve_caster_scene()
			and real._caster_scene_reason.contains("no caster-scene API"), real._caster_scene_reason)
	real.free()


## A controller bound in engine mode over `model`, at BINDING with the self-test passed, as configure() would leave it
## on the lane engine (configure itself needs Forward+ and a RenderingDevice). Returns the harness parts.
func _harness(model: Node3D, field: Node3D = null, controller: FakeEngineController = null,
		scene_request := "engine") -> Dictionary:
	var camera := Camera3D.new()
	root.add_child(camera)
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	ShadowSettings.apply_sun(sun, true)
	if controller == null:
		controller = FakeEngineController.new()
	root.add_child(controller)
	controller.caster_scene = scene_request
	controller.set("_model", model)
	controller.set("_camera", camera)
	controller.set("_sun", sun)
	controller.integrated = true
	controller._lamp_api = true
	controller._ambient_api = true
	if field != null:
		controller.world_casters = true
		controller.world_root = field
	check("harness: the engine scene is resolved", controller._resolve_caster_scene() == (scene_request == "engine"))
	controller._prepare_static()
	var scene := EngineScene.new()
	scene.engine = Callable(controller, &"_engine")
	controller._engine_scene = scene
	controller.state = Controller.State.BINDING
	controller._bound = true
	return {"controller": controller, "camera": camera, "sun": sun, "scene": scene}


func _frames(controller: FakeEngineController, count: int) -> void:
	for _frame in count:
		controller._pre_draw()
		controller.completed_draws += 1


func _health_check(controller: FakeEngineController) -> void:
	controller._engine_check_due_ms = 0
	_frames(controller, 1)


func _teardown(harness: Dictionary, nodes: Array = []) -> void:
	for key: String in ["controller", "camera", "sun"]:
		if is_instance_valid(harness[key]):
			(harness[key] as Node).free()
	for node: Variant in nodes:
		if is_instance_valid(node):
			(node as Node).free()
	Controller._claim = null


func _test_stik_marks() -> void:
	var airplane: Dictionary = AirplaneBuilder.build(AirplaneBuilder.STIK_ID)
	var model := airplane.get("root") as Node3D
	check("the stock Stik builds", model != null)
	if model == null:
		return
	root.add_child(model)
	await process_frame
	Projected.tag_articulation(airplane)
	var shape := Projected.collect(model)
	var intake := SceneGeometry.from_shape(shape)
	# The registry's set: the meshes whose casting faces the cue's shape (and so the registry's BLAS) contains.
	var registry_nodes: Array = []
	var registry_triangles := 0
	for entry: Dictionary in Projected.mesh_entries(model, true):
		var faces := Projected.casting_faces(entry.instance as MeshInstance3D)
		if not faces.is_empty():
			registry_nodes.append(entry.instance)
			registry_triangles += faces.size() / 3
	var casters := EngineScene.aircraft_casters(model)
	check("Stik: the cue's shape is the registry's intake", intake.ok and int(intake.triangles) == int(shape.triangles)
		and registry_triangles == int(shape.triangles), "%d %d %d" % [int(intake.triangles), int(shape.triangles), registry_triangles])
	check("Stik: the engine caster set is the registry's set", _rids(casters) == _rids(registry_nodes),
		"%d vs %d" % [casters.size(), registry_nodes.size()])
	var lamp_box := EngineScene.caster_bounds(model, casters)
	var projected_box: AABB = shape.bounds
	check("Stik: the engine lamp box stays within one millimetre of the collected faces",
		lamp_box.grow(0.001).encloses(projected_box) and projected_box.grow(0.001).encloses(lamp_box),
		"%s vs %s" % [lamp_box, projected_box])

	var harness := _harness(model)
	var controller: FakeEngineController = harness.controller
	_frames(controller, 1)
	check("Stik: binding enables the engine scene for the aircraft's scenario",
		controller.index_of(EngineScene.ENABLE, 0, model.get_world_3d().scenario) >= 0
		and controller.engine_status.engine_scene and controller.state == Controller.State.READY)
	check("Stik: the first traced frame marks exactly the registry's set", _marked(controller) == _rids(registry_nodes),
		"%d marked" % controller.marks.size())
	var marks_before := controller.count(EngineScene.MARK)
	_frames(controller, 3)
	check("Stik: repeated frames mark nothing again", controller.count(EngineScene.MARK) == marks_before)
	check("Stik: confirmed and owned", controller.state == Controller.State.ACTIVE and controller.owns_aircraft())
	check("Stik: legacy handoff covers only marked aircraft meshes", not controller._engine_ownership
		and _rids(controller._owned) == _rids(registry_nodes))
	check("Stik: no script-registry object exists in engine mode", controller._registry == null and controller._effect == null)
	var scene_calls := controller.calls.filter(func(call: Array) -> bool: return call[0] == &"openrc_rt_set_scene")
	var all_engine_frames := true
	for call: Array in scene_calls:
		all_engine_frames = all_engine_frames and not (call[1][0] as RID).is_valid() and (call[1][4] as PackedVector4Array).is_empty() and call[1][5] == 0
	var sun: DirectionalLight3D = harness.sun
	check("Stik: every frame sends the sun only (no TLAS, no spheres)", all_engine_frames and not scene_calls.is_empty()
		and (scene_calls[-1][1][1] as Vector3).is_equal_approx(sun.global_transform.basis.z) and int(scene_calls[-1][1][3]) == 16)
	controller.capture_sample = 31
	_frames(controller, 1)
	controller.capture_sample = 0
	_frames(controller, 1)
	scene_calls = controller.calls.filter(func(call: Array) -> bool: return call[0] == &"openrc_rt_set_scene")
	check("Stik: frozen film varies the ray pattern and restores the default",
		scene_calls[-2][1][5] == 31 and scene_calls[-1][1][5] == 0 and controller.count(EngineScene.MARK) == marks_before)
	_test_stik_prop_strike(airplane, shape, intake, controller)
	controller.retire()
	var stubs := airplane.propeller.get_node("propeller_stubs") as MeshInstance3D
	check("Stik: retire removes every mark and restores raster casting", controller.marks.is_empty()
		and stubs.cast_shadow == ON and not stubs.has_meta(Controller.PRIOR_CAST_META))
	_teardown(harness, [model])


## VQ-RT-E4: a nonterminal strike swaps visibility without replacing a mesh or rebinding the aircraft.
func _test_stik_prop_strike(airplane: Dictionary, shape: Dictionary, intake: Dictionary, controller: FakeEngineController) -> void:
	var rotor: Node3D = airplane.propeller
	var blades := rotor.get_node("propeller_blades") as MeshInstance3D
	var stubs := rotor.get_node("propeller_stubs") as MeshInstance3D
	var path: NodePath = airplane.root.get_path_to(stubs)
	var marks := controller.count(EngineScene.MARK)
	check("Stik: hidden stubs have an engine mark and a separate script caster at bind",
		not stubs.visible and controller.marks.has(stubs.get_instance())
		and intake.casters.any(func(caster: Dictionary) -> bool: return caster.path == path))
	var cue := Projected.new()
	root.add_child(cue)
	cue.setup(airplane.root, shape)
	var proxies := {}
	for part: Dictionary in cue._parts:
		proxies[part.node] = part.proxy
	check("Stik: each blade state has its own mask part", proxies.has(blades) and proxies.has(stubs))
	if not proxies.has(blades) or not proxies.has(stubs):
		cue.free()
		return
	var blur := PropellerBlur.attach(airplane, null, root)
	blur.update(6000.0)
	cue.refresh(0.0, Vector3.UP, 0.5, true)
	check("Stik: the blurred rotor leaves no blade in the mask", not proxies[blades].visible and not proxies[stubs].visible)
	rotor.rotation.z = 0.9
	var records := PropBreak.break_blades(rotor)
	blur.update(6000.0)
	_frames(controller, 1)
	cue.refresh(0.0, Vector3.UP, 0.5, true)
	var pose := PropellerBlur.relative(airplane.root, stubs)
	check("Stik: first strike frame shows the marked stubs at the live rotor angle",
		stubs.is_visible_in_tree() and controller.marks.has(stubs.get_instance()) and controller.count(EngineScene.MARK) == marks
		and proxies[stubs].visible and not proxies[blades].visible
		and proxies[stubs].material_override.get_shader_parameter("part_basis") == pose.basis
		and cue._drawn_box.grow(0.0001).encloses(pose * stubs.get_aabb()))
	PropBreak.restore(records)
	blur.update(0.0)
	_frames(controller, 1)
	cue.refresh(0.0, Vector3.UP, 0.5, true)
	check("Stik: restart restores just the stopped blades without remarking",
		blades.is_visible_in_tree() and not stubs.visible and controller.count(EngineScene.MARK) == marks
		and not proxies[stubs].visible and proxies[blades].visible)
	blur.free()
	cue.free()


## A field with a Scenery prop that casts natively (shared) and a shelter the policy casts natively (exclusive).
func _static_field() -> Dictionary:
	var field := Node3D.new()
	field.name = "Field"
	var scenery := Node3D.new()
	scenery.name = "Scenery"
	field.add_child(scenery)
	var prop := _box("Prop", Vector3(2, 2, 2))
	prop.position = Vector3(0, 1, 10)
	scenery.add_child(prop)
	var shelter := _box("PitShelter_a", Vector3(3, 2, 3))
	shelter.position = Vector3(-15, 1, 0)
	shelter.cast_shadow = OFF
	scenery.add_child(shelter)
	var policy := FakePolicy.new()
	policy.natives = [shelter]
	field.set_meta(StaticCasters.POLICY_META, policy)
	return {"field": field, "prop": prop, "shelter": shelter, "policy": policy}


func _test_static_marks() -> void:
	var built := _static_field()
	var field: Node3D = built.field
	root.add_child(field)
	var aircraft := Node3D.new()
	aircraft.name = "Aircraft"
	var fuselage := _box("Fuselage")
	aircraft.add_child(fuselage)
	root.add_child(aircraft)
	await process_frame
	var prop: MeshInstance3D = built.prop
	var shelter: MeshInstance3D = built.shelter
	var policy: FakePolicy = built.policy
	var harness := _harness(aircraft, field)
	var controller: FakeEngineController = harness.controller
	var nodes: Array = controller._static_nodes.map(func(entry: Dictionary) -> String:
		return "%s:%s" % [(entry.node as WeakRef).get_ref().name, "exclusive" if entry.exclusive else "shared"])
	nodes.sort()
	check("static: the plan admits the prop as shared and the shelter as exclusive",
		nodes == ["PitShelter_a:exclusive", "Prop:shared"], str(nodes))
	_frames(controller, 1)
	check("gate audit is absent without an explicit opt-in", not controller.describe().engine_scene.has("gate_audit"))
	# The fake engine supplies no prediction. Missing data must be counted and
	# must leave all subsequent marks, handback and retirement unchanged.
	controller._engine_scene.audit_gates = true
	check("static: while the cues draw, the aircraft and the shared node are marked", _marked(controller) == _rids([fuselage, prop]))
	policy.cues_shown = false
	_frames(controller, 1)
	check("static: with the cues off the exclusive node is marked too", _marked(controller) == _rids([fuselage, prop, shelter]))
	_frames(controller, 3)
	check("static: owned after confirmation", controller.owns_static() and prop.cast_shadow == OFF and shelter.cast_shadow == OFF)
	var described: Dictionary = controller.describe()
	check("static: describe() counts the marks per class", described.engine_scene.marked == {"aircraft": 1,
		"static_shared": 1, "static_exclusive": 1}, str(described.engine_scene.marked))
	policy.cues_shown = true
	_frames(controller, 1)
	check("static: cues back, the exclusive node is unmarked and released", _marked(controller) == _rids([fuselage, prop])
		and shelter.cast_shadow == OFF and not shelter.has_meta(Controller.PRIOR_CAST_META) and controller.owns_static())
	var marks_before := controller.count(EngineScene.MARK)
	_frames(controller, 2)
	var comparison: Dictionary = controller.describe().engine_scene.gate_audit
	check("missing predictions are observed once per changed gate without taking control",
		comparison.comparisons == 2 and comparison.actions == 2 and comparison.errors == 2, str(comparison))
	check("static: an unchanged exclusive state marks nothing", controller.count(EngineScene.MARK) == marks_before)
	prop.visible = false
	_frames(controller, 1)
	check("static: a stale node drops the static world and unmarks it, the aircraft stays",
		_marked(controller) == _rids([fuselage]) and controller._describe_static().dropped == "visibility_changed"
		and prop.cast_shadow == ON and controller.owns_aircraft(), str(controller._describe_static().dropped))
	controller.retire()
	_teardown(harness, [aircraft, field, policy])


## The engine status decides when the aircraft leaves the shadow maps.
func _test_confirmation() -> void:
	var aircraft := Node3D.new()
	var fuselage := _box("Fuselage")
	aircraft.add_child(fuselage)
	root.add_child(aircraft)
	await process_frame
	var harness := _harness(aircraft)
	var controller: FakeEngineController = harness.controller
	controller.engine_status.pending_builds = 5
	_frames(controller, 9)
	check("confirm: queued builds keep the aircraft in the shadow maps without failing",
		controller.state == Controller.State.READY and fuselage.cast_shadow == ON and controller._engine_pending_checks >= 2
		and controller._confirm_attempts == 0)
	controller.engine_status.pending_builds = 0
	controller.engine_status.tlas_instances = 0
	_frames(controller, 2)
	check("confirm: an empty engine TLAS is not confirmed", controller.state == Controller.State.READY
		and fuselage.cast_shadow == ON and controller._confirm_attempts == 1)
	controller.engine_status.tlas_instances = 3
	var reads := controller.status_reads
	_frames(controller, 2)
	check("confirm: a complete engine scene is taken", controller.state == Controller.State.ACTIVE
		and fuselage.cast_shadow == OFF and controller.status_reads == reads + 1)
	reads = controller.status_reads
	_frames(controller, 10)
	check("confirm: once owned the status is not read every frame", controller.status_reads == reads)
	controller.retire()
	_teardown(harness, [aircraft])

	for case: String in ["disabled", "failed_build", "error", "reentered", "replacement"]:
		aircraft = Node3D.new()
		fuselage = _box("Fuselage")
		aircraft.add_child(fuselage)
		var wing := _box("Wing")
		aircraft.add_child(wing)
		root.add_child(aircraft)
		await process_frame
		harness = _harness(aircraft)
		controller = harness.controller
		_frames(controller, 1)
		match case:
			"disabled":
				controller.engine_status.engine_scene = false
			"failed_build":
				controller.engine_status.blas_failed = 1
			"error":
				controller.engine_status.engine_error = "TLAS build failed"
			"reentered":
				# The fuselage still supplies a valid mark and can satisfy the TLAS count.
				aircraft.remove_child(wing)
				aircraft.add_child(wing)
			"replacement":
				wing.mesh = BoxMesh.new()
		_frames(controller, 8)
		check("confirm %s: never owned, ray tracing ends" % case, controller.state == Controller.State.FAILED
			and fuselage.cast_shadow == ON and wing.cast_shadow == ON and controller.marks.is_empty(), "%s %s" % [Controller.State.keys()[controller.state],
				controller.reason])
		_teardown(harness, [aircraft])


## Once owned: a failed build steps back to the shadow maps (disable before restore); a lost scene re-marks.
func _test_owned_recheck() -> void:
	var aircraft := Node3D.new()
	var fuselage := _box("Fuselage")
	aircraft.add_child(fuselage)
	root.add_child(aircraft)
	await process_frame
	var harness := _harness(aircraft)
	var controller: FakeEngineController = harness.controller
	controller.watched = [fuselage]
	_frames(controller, 3)
	check("recheck: owned", controller.state == Controller.State.ACTIVE and fuselage.cast_shadow == OFF)
	# The mesh is replaced: the engine drops the mark (instance_set_base) and its TLAS empties.
	fuselage.mesh = BoxMesh.new()
	controller.marks.erase(fuselage.get_instance())
	controller.engine_status.tlas_instances = 0
	controller._engine_check_due_ms = 0
	_frames(controller, 1)
	check("recheck: an emptied engine TLAS hands the aircraft back and waits for a new confirmation",
		controller.state == Controller.State.READY and fuselage.cast_shadow == ON
		and controller.reason.begins_with("engine scene lost"), controller.reason)
	controller.engine_status.tlas_instances = 2
	_frames(controller, 1)
	check("recheck: the replaced mesh is marked again", _marked(controller) == _rids([fuselage]))
	_frames(controller, 2)
	check("recheck: owned again", controller.state == Controller.State.ACTIVE and fuselage.cast_shadow == OFF)
	controller.engine_status.blas_failed = 2
	_frames(controller, 1)
	check("recheck: the status is read only at the slow cadence", controller.state == Controller.State.ACTIVE)
	controller._engine_check_due_ms = 0
	var enable_off_before := controller.index_of(EngineScene.ENABLE, 1, false)
	_frames(controller, 1)
	var disabled_at := controller.index_of(EngineScene.ENABLE, 1, false)
	check("recheck: a failed build ends ray tracing", controller.state == Controller.State.FAILED
		and controller.reason.contains("BLAS builds failed") and fuselage.cast_shadow == ON, controller.reason)
	check("recheck: the engine scene is disabled while the aircraft is still out of the shadow maps",
		enable_off_before < 0 and disabled_at >= 0 and controller.cast_at_disable == [OFF], str(controller.cast_at_disable))
	var unmarked_at := controller.index_of(EngineScene.MARK, 1, false)
	var last_unmark := -1
	for index in controller.calls.size():
		if controller.calls[index][0] == EngineScene.MARK and not bool(controller.calls[index][1][1]):
			last_unmark = index
	check("recheck: every mark is removed before the disable", controller.marks.is_empty() and unmarked_at >= 0
		and last_unmark < disabled_at)
	var stop := controller.calls.filter(func(call: Array) -> bool:
		return call[0] == &"openrc_rt_set_scene" and (call[1][1] as Vector3) == Vector3.ZERO)
	check("recheck: tracing is stopped with a zero sun direction while the engine scene is on", not stop.is_empty())
	_teardown(harness, [aircraft])


func _test_yield_and_retire() -> void:
	var aircraft := Node3D.new()
	var fuselage := _box("Fuselage")
	var wing := _box("Wing", Vector3(3, 0.1, 0.5))
	aircraft.add_child(fuselage)
	aircraft.add_child(wing)
	root.add_child(aircraft)
	await process_frame
	var harness := _harness(aircraft)
	var controller: FakeEngineController = harness.controller
	controller.watched = [fuselage, wing]
	_frames(controller, 3)
	check("yield: owned before", controller.state == Controller.State.ACTIVE and _marked(controller) == _rids([fuselage, wing]))
	controller.yield_ownership()
	check("yield: every mark is removed and the casts restored", controller.marks.is_empty()
		and fuselage.cast_shadow == ON and controller.state == Controller.State.SUSPENDED)
	_frames(controller, 2)
	check("yield: nothing is marked while held", controller.marks.is_empty())
	# The rebind replaces the wing's mesh and adds a part.
	wing.mesh = BoxMesh.new()
	var fin := _box("Fin", Vector3(0.1, 0.5, 0.3))
	aircraft.add_child(fin)
	controller.resume()
	_frames(controller, 1)
	check("resume: the new caster set is marked", _marked(controller) == _rids([fuselage, wing, fin]))
	_frames(controller, 2)
	check("resume: owned again after confirmation", controller.state == Controller.State.ACTIVE and fin.cast_shadow == OFF)
	aircraft.visible = false
	_frames(controller, 1)
	check("hidden: the suspension releases the marks", controller.state == Controller.State.SUSPENDED
		and controller.marks.is_empty() and fuselage.cast_shadow == ON)
	aircraft.visible = true
	_frames(controller, 3)
	check("shown: marked and owned again", controller.state == Controller.State.ACTIVE and controller.marks.size() == 3)
	fin.free()
	check("a marked node that leaves the tree is unmarked", controller.marks.size() == 2)
	_frames(controller, 1)
	controller.engine_status.skipped_skinned = 1
	var described: Dictionary = controller.describe()
	check("describe(): engine mode, status subset and marked counts", described.caster_scene.effective == "engine"
		and described.engine_scene.enabled and described.engine_scene.status.has("pending_builds")
		and described.engine_scene.status.has("last_build_usec") and described.engine_scene.marked.aircraft == 2
		and described.engine_scene.has("skipped_marked_deformed") and described.registry.is_empty(), str(described.engine_scene))
	var disables_before := controller.count(EngineScene.ENABLE)
	controller.retire()
	check("retire: the engine scene is disabled before the casts are restored", controller.cast_at_disable == [OFF, OFF]
		and controller.count(EngineScene.ENABLE) == disables_before + 1 and not controller.engine_status.engine_scene)
	check("retire: no mark left, every cast restored", controller.marks.is_empty() and fuselage.cast_shadow == ON
		and wing.cast_shadow == ON and controller.state == Controller.State.RETIRED)
	_teardown(harness, [aircraft])


## Freed nodes: a node freed outside the tree (no tree_exiting) is skipped without an engine call or error.
func _test_freed_nodes() -> void:
	var controller := FakeEngineController.new()
	var scene := EngineScene.new()
	scene.engine = Callable(controller, &"_engine")
	var model := Node3D.new()
	var part := _box("Part")
	var kept := _box("Kept")
	model.add_child(part)
	model.add_child(kept)
	scene.enabled = true
	scene.set_aircraft(model)
	scene.mark_all([], false)
	check("freed: both parts marked off-tree", controller.marks.size() == 2)
	var part_instance := part.get_instance()
	model.remove_child(part)
	part.free()
	var calls_before := controller.calls.size()
	scene.unmark_all()
	check("freed: only the live node is unmarked in the engine", controller.calls.size() == calls_before + 1
		and controller.marks.size() == 1 and controller.marks.has(part_instance) and scene.counts().aircraft == 0)
	scene.mark_all([], false)
	check("freed: a later mark skips the freed part", _rids(scene.marked_nodes()) == _rids([kept]))
	scene.disable()
	model.free()
	controller.free()


# --- VQ-RT-E4 stage 2: MultiMesh batches (lane patch 0008) ---

## A batch of `items` opaque unit boxes 2 m apart, with a custom AABB (the dummy renderer computes no MultiMesh AABB).
func _batch(node_name: String, items := 2) -> MultiMeshInstance3D:
	var batch := MultiMeshInstance3D.new()
	batch.name = node_name
	var mesh := BoxMesh.new()
	mesh.material = StandardMaterial3D.new()
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = items
	for i in items:
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(i * 2.0, 0.5, 0.0)))
	batch.multimesh = multimesh
	batch.custom_aabb = AABB(Vector3(-0.5, 0.0, -0.5), Vector3(items * 2.0, 1.0, 1.0))
	return batch


## The static field plus a parked-aircraft batch (exclusive: contact decal) and a prop batch (shared), both casting.
func _batch_world() -> Dictionary:
	var built := _static_field()
	var scenery: Node = (built.field as Node3D).get_node("Scenery")
	for owner_name: String in ["ParkedAircraft", "AirfieldDetail"]:
		var owner := Node3D.new()
		owner.name = owner_name
		scenery.add_child(owner)
	var parked := _batch("stik_west")
	parked.position = Vector3(10, 0, -10)
	scenery.get_node("ParkedAircraft").add_child(parked)
	var rock := _batch("rock_0", 3)
	rock.position = Vector3(-6, 0, 8)
	scenery.get_node("AirfieldDetail").add_child(rock)
	built.parked = parked
	built.rock = rock
	var aircraft := Node3D.new()
	aircraft.name = "Aircraft"
	var fuselage := _box("Fuselage")
	aircraft.add_child(fuselage)
	built.aircraft = aircraft
	built.fuselage = fuselage
	return built


## Marking and ownership with the fake engine reporting the MultiMesh keys.
func _test_multimesh() -> void:
	var built := _batch_world()
	var field: Node3D = built.field
	var aircraft: Node3D = built.aircraft
	root.add_child(field)
	root.add_child(aircraft)
	await process_frame
	var parked: MultiMeshInstance3D = built.parked
	var rock: MultiMeshInstance3D = built.rock
	var prop: MeshInstance3D = built.prop
	var shelter: MeshInstance3D = built.shelter
	var policy: FakePolicy = built.policy
	var fuselage: MeshInstance3D = built.fuselage
	var harness := _harness(aircraft, field, FakeMultiMeshController.new())
	var controller: FakeEngineController = harness.controller
	var classes: Array = controller._static_batches.map(func(entry: Dictionary) -> String:
		return "%s:%s" % [(entry.node as WeakRef).get_ref().name, "exclusive" if entry.exclusive else "shared"])
	classes.sort()
	check("multimesh: the probe finds the keys and the plan admits both batches", controller._multimesh_api
		and classes == ["rock_0:shared", "stik_west:exclusive"], str(classes))
	_frames(controller, 1)
	check("multimesh: the first traced frame marks the shared batch with the shared nodes",
		_marked(controller) == _rids([fuselage, prop, rock]), "%d marked" % controller.marks.size())
	policy.cues_shown = false
	_frames(controller, 1)
	check("multimesh: with the cues off the exclusive batch is marked too",
		_marked(controller) == _rids([fuselage, prop, shelter, rock, parked]))
	check("multimesh: nothing owned before confirmation", rock.cast_shadow == ON and parked.cast_shadow == ON)
	_frames(controller, 3)
	check("multimesh: owned after confirmation with no dropped item", controller.state == Controller.State.ACTIVE
		and controller.owns_static() and rock.cast_shadow == OFF and parked.cast_shadow == OFF
		and int(rock.get_meta(Controller.PRIOR_CAST_META)) == ON and controller._batches_owned.size() == 2)
	var described: Dictionary = controller.describe()
	var batches: Dictionary = described.static.multimesh
	check("multimesh: describe() reports batches, items, owned and the engine's status", batches.requested
		and int(batches.admitted) == 2 and int(batches.items) == 5 and int(batches.owned) == 2 and batches.dropped == ""
		and (batches.engine as Dictionary).has("multimesh_items_dropped") and (batches.batches as Array).size() == 2
		and described.engine_scene.marked.multimesh_shared == 1 and described.engine_scene.marked.multimesh_exclusive == 1,
		str(batches))
	controller.yield_world_casters()
	check("multimesh: the policy's hand-over restores the batches", rock.cast_shadow == ON and parked.cast_shadow == ON
		and not rock.has_meta(Controller.PRIOR_CAST_META))
	controller.resume_world_casters()
	check("multimesh: and takes them again", rock.cast_shadow == OFF and parked.cast_shadow == OFF)
	policy.cues_shown = true
	_frames(controller, 1)
	check("multimesh: cues back, the exclusive batch is unmarked and released", _marked(controller)
		== _rids([fuselage, prop, rock]) and parked.cast_shadow == ON and rock.cast_shadow == OFF)
	controller.retire()
	check("multimesh: retire restores every batch and removes every mark", controller.marks.is_empty()
		and rock.cast_shadow == ON and parked.cast_shadow == ON and not rock.has_meta(Controller.PRIOR_CAST_META))
	_teardown(harness, [aircraft, field, policy])


## The engine's counts: a skipped batch at confirmation keeps the batches out; dropped items while owned hand them back.
func _test_multimesh_handback() -> void:
	for case: String in ["skipped_at_confirm", "dropped_while_owned"]:
		var built := _batch_world()
		var field: Node3D = built.field
		var aircraft: Node3D = built.aircraft
		root.add_child(field)
		root.add_child(aircraft)
		await process_frame
		var rock: MultiMeshInstance3D = built.rock
		var prop: MeshInstance3D = built.prop
		var fuselage: MeshInstance3D = built.fuselage
		var controller := FakeMultiMeshController.new()
		var harness := _harness(aircraft, field, controller)
		if case == "skipped_at_confirm":
			controller.engine_status.skipped_multimesh = 1
			_frames(controller, 4)
		else:
			_frames(controller, 4)
			check("handback: owned first", rock.cast_shadow == OFF and controller.owns_static())
			controller.engine_status.multimesh_items_dropped = 7
			_frames(controller, 1)
			check("handback: the status is read only at the slow cadence", rock.cast_shadow == OFF)
			controller._engine_check_due_ms = 0
			_frames(controller, 1)
		var dropped := str(controller._describe_static().multimesh.dropped)
		check("handback %s: batches back in the shadow maps and unmarked" % case, rock.cast_shadow == ON
			and not rock.has_meta(Controller.PRIOR_CAST_META) and not controller.marks.has(rock.get_instance())
			and controller._static_batches.is_empty(), "%d %s" % [rock.cast_shadow, dropped])
		check("handback %s: the reason is recorded" % case, dropped.contains("skipped 1") if case == "skipped_at_confirm"
			else dropped.contains("dropped 7"), dropped)
		check("handback %s: the static meshes and the aircraft stay owned" % case, controller.state == Controller.State.ACTIVE
			and controller.owns_aircraft() and prop.cast_shadow == OFF and controller.marks.has(prop.get_instance())
			and controller.marks.has(fuselage.get_instance()))
		_frames(controller, 3)
		check("handback %s: never marked again" % case, not controller.marks.has(rock.get_instance()))
		controller.retire()
		_teardown(harness, [aircraft, field, built.policy])


## A batch that is hidden, freed or whose item counts change drops the batches only (one-shot, like the static world).
func _test_multimesh_staleness() -> void:
	for case: String in ["hidden", "freed", "items", "visible_count", "moved"]:
		var built := _batch_world()
		var field: Node3D = built.field
		var aircraft: Node3D = built.aircraft
		root.add_child(field)
		root.add_child(aircraft)
		await process_frame
		var rock: MultiMeshInstance3D = built.rock
		var parked: MultiMeshInstance3D = built.parked
		var prop: MeshInstance3D = built.prop
		var harness := _harness(aircraft, field, FakeMultiMeshController.new())
		var controller: FakeEngineController = harness.controller
		_frames(controller, 4)
		var expected := ""
		match case:
			"hidden":
				rock.visible = false
				expected = "visibility_changed"
			"freed":
				rock.free()
				expected = "left_tree"
			"items":
				rock.multimesh.instance_count = 4
				expected = "items_changed"
			"visible_count":
				rock.multimesh.visible_instance_count = 1
				expected = "items_changed"
			"moved":
				rock.position.x += 1.0
				expected = "moved"
		if case in ["items", "visible_count", "moved"]:
			_frames(controller, 1)
			check("stale %s: not walked every frame" % case, controller._static_batches.size() == 2)
			controller._static_check_due_ms = 0
		_frames(controller, 1)
		var described: Dictionary = controller._describe_static()
		check("stale %s: the batches are dropped with the reason" % case, controller._static_batches.is_empty()
			and str(described.multimesh.dropped) == expected and described.dropped == ""
			and parked.cast_shadow == ON and not controller.marks.has(parked.get_instance()), str(described.multimesh.dropped))
		check("stale %s: the static meshes stay owned and marked" % case, prop.cast_shadow == OFF
			and controller.marks.has(prop.get_instance()) and controller.owns_static())
		controller.retire()
		_teardown(harness, [aircraft, field, built.policy])


## No MultiMesh path without the patch 0008 keys, or in script mode, even with the keys.
func _test_multimesh_absent() -> void:
	for case: String in ["no_keys", "script"]:
		var built := _batch_world()
		var field: Node3D = built.field
		var aircraft: Node3D = built.aircraft
		root.add_child(field)
		root.add_child(aircraft)
		await process_frame
		var rock: MultiMeshInstance3D = built.rock
		var parked: MultiMeshInstance3D = built.parked
		var controller: FakeEngineController = FakeEngineController.new() if case == "no_keys" else FakeMultiMeshController.new()
		var harness := _harness(aircraft, field, controller, "engine" if case == "no_keys" else "script")
		check("absent %s: no MultiMesh probe, plan or batch" % case, not controller._multimesh_api
			and controller._static_batches.is_empty() and not controller._static_plan.has("multimesh"))
		if case == "no_keys":
			_frames(controller, 4)
			check("absent no_keys: the batches are never marked or owned", controller.state == Controller.State.ACTIVE
				and not controller.marks.has(rock.get_instance()) and not controller.marks.has(parked.get_instance())
				and rock.cast_shadow == ON and parked.cast_shadow == ON)
			var described: Dictionary = controller.describe()
			check("absent no_keys: describe() says why", not described.static.multimesh.requested
				and str(described.static.multimesh.reason).contains("patch 0008")
				and described.engine_scene.marked.keys() == ["aircraft", "static_shared", "static_exclusive"],
				str(described.static.multimesh))
		controller.retire()
		_teardown(harness, [aircraft, field, built.policy])


# --- VQ-RT-E4: traced-only casters and engine-owned shadow ownership (lane patch 0011) ---

## The batch world plus a traced-only batch (cast Off under Population) and a traced-only cell, and a projected cue
## source (a station with its manager) whose cue the engine's answers hide.
func _ownership_world() -> Dictionary:
	var built := _batch_world()
	var field: Node3D = built.field
	var scenery: Node = field.get_node("Scenery")
	var population := Node3D.new()
	population.name = "Population"
	scenery.add_child(population)
	var hatch := _batch("hatch_0")
	hatch.cast_shadow = OFF
	hatch.position = Vector3(-10, 0, -12)
	population.add_child(hatch)
	var cell := _box("cell_7_7", Vector3(2, 1.2, 2))
	cell.cast_shadow = OFF
	cell.position = Vector3(20, 0.6, 5)
	scenery.add_child(cell)
	var station := Node3D.new()
	station.name = "station"
	station.position = Vector3(0, 0, -4)
	var model := _box("model", Vector3(1.5, 1.2, 0.8))
	station.add_child(model)
	field.add_child(station)
	var manager := FakeManager.new()
	manager.name = "ProjectedFieldShadows"
	var projector := FakeProjector.new()
	projector.source = station
	manager.add_child(projector)
	manager.projectors = [projector]
	field.add_child(manager)
	(built.policy as FakePolicy).natives.append(model)
	built.hatch = hatch
	built.cell = cell
	built.station = station
	built.model = model
	built.manager = manager
	# Aircraft parts of different sizes: the sample is the three with the most triangles.
	var aircraft: Node3D = built.aircraft
	for spec: Array in [["Wing", SphereMesh.new()], ["Fin", CylinderMesh.new()], ["Wheel", BoxMesh.new()]]:
		var part := MeshInstance3D.new()
		part.name = spec[0]
		part.mesh = spec[1]
		(part.mesh as PrimitiveMesh).material = StandardMaterial3D.new()
		aircraft.add_child(part)
		built[str(spec[0]).to_lower()] = part
	return built


## Every tracked node's cast setting, for the no-write checks.
func _casts(nodes: Array) -> Array:
	return nodes.map(func(node: Variant) -> String:
		return "%s=%d%s" % [(node as Node).name, (node as GeometryInstance3D).cast_shadow,
			"*" if (node as Node).has_meta(Controller.PRIOR_CAST_META) else ""])


## Engine mode with 0006/0008 only: traced-only nodes and batches are marked with the shared ones, never owned.
func _test_traced_only_marks() -> void:
	var built := _ownership_world()
	var field: Node3D = built.field
	var aircraft: Node3D = built.aircraft
	root.add_child(field)
	root.add_child(aircraft)
	await process_frame
	var hatch: MultiMeshInstance3D = built.hatch
	var cell: MeshInstance3D = built.cell
	var harness := _harness(aircraft, field, FakeMultiMeshController.new())
	var controller: FakeEngineController = harness.controller
	var classes: Array = (controller._static_nodes + controller._static_batches).map(func(entry: Dictionary) -> String:
		return "%s:%s" % [(entry.node as WeakRef).get_ref().name, "traced_only" if entry.traced_only else
			("exclusive" if entry.exclusive else "shared")])
	classes.sort()
	check("traced only: the engine plan admits the cast-Off batch and cell as traced only", classes.has("hatch_0:traced_only")
		and classes.has("cell_7_7:traced_only") and classes.has("Prop:shared") and classes.has("PitShelter_a:exclusive"),
		str(classes))
	_frames(controller, 1)
	check("traced only: marked with the first traced frame", controller.marks.has(hatch.get_instance())
		and controller.marks.has(cell.get_instance()))
	_frames(controller, 3)
	check("traced only: never owned (no cast write, no saved setting)", controller.state == Controller.State.ACTIVE
		and hatch.cast_shadow == OFF and cell.cast_shadow == OFF and not hatch.has_meta(Controller.PRIOR_CAST_META)
		and not cell.has_meta(Controller.PRIOR_CAST_META) and not controller._batches_owned.has(hatch)
		and not controller._static_owned.has(cell))
	check("traced only: describe() counts the kinds", controller.describe().engine_scene.marked.get("multimesh_traced_only", 0) == 1
		and controller.describe().engine_scene.marked.get("static_traced_only", 0) == 1, str(controller.describe().engine_scene.marked))
	aircraft.visible = false
	_frames(controller, 1)
	check("traced only: unmarked while nothing is traced", not controller.marks.has(hatch.get_instance())
		and not controller.marks.has(cell.get_instance()))
	aircraft.visible = true
	_frames(controller, 1)
	check("traced only: marked again with the next traced frame", controller.marks.has(hatch.get_instance())
		and controller.marks.has(cell.get_instance()))
	controller.retire()
	_teardown(harness, [aircraft, field, built.policy])


## VQ-RT-M1a: people batches are marked as traced-only casters and never owned. A worker is marked with the first
## traced frame; a standing person whose item a people-carrying cue may draw is marked only while the projected cues
## are off. Suspension and retire unmark both; no cast setting is ever written.
func _test_people_marks() -> void:
	var built := _ownership_world()
	var field: Node3D = built.field
	var aircraft: Node3D = built.aircraft
	var scenery: Node = field.get_node("Scenery")
	var cell := Node3D.new()
	cell.name = "cell_5_5"
	cell.position = Vector3(30, 0, 30)
	scenery.add_child(cell)
	var people_cue := FakeProjector.new()
	people_cue.source = cell
	people_cue.bounds = AABB(Vector3(-2, 0, -2), Vector3(4, 2, 4))
	people_cue.set_meta("population_triangles", 120)
	(built.manager as FakeManager).add_child(people_cue)
	(built.manager as FakeManager).projectors.append(people_cue)
	var person_material := ShaderMaterial.new()
	person_material.shader = load(StaticCasters.PEOPLE_SHADER)
	var people := {}
	for spec: Array in [["working_casual_shirt_0", "working", Vector3(-20, 0.5, 20)],
			["standing_woman_tee_0", "standing", Vector3(30.5, 0.5, 30)]]:
		var person := _batch(str(spec[0]), 1)
		(person.multimesh.mesh as BoxMesh).material = person_material
		var placed := Transform3D(Basis.IDENTITY, spec[2])
		person.multimesh.set_instance_transform(0, placed)
		person.custom_aabb = AABB(placed.origin - Vector3(0.5, 0.5, 0.5), Vector3.ONE)
		person.cast_shadow = OFF
		person.set_meta("source_asset", spec[1])
		person.set_meta("instance_transforms", [placed] as Array[Transform3D])
		scenery.get_node("Population").add_child(person)
		people[spec[1]] = person
	root.add_child(field)
	root.add_child(aircraft)
	await process_frame
	var worker: MultiMeshInstance3D = people.working
	var standing: MultiMeshInstance3D = people.standing
	var policy: FakePolicy = built.policy
	var harness := _harness(aircraft, field, FakeMultiMeshController.new())
	var controller: FakeEngineController = harness.controller
	var classes := {}
	for entry: Dictionary in controller._static_batches:
		var node: Node = (entry.node as WeakRef).get_ref()
		if node in [worker, standing]:
			classes[str(node.name)] = "%s%s" % ["traced_only" if entry.traced_only else "owned", "+exclusive" if entry.exclusive else ""]
	check("people: the engine plan admits both people batches as traced only, the cue-drawn one gated", classes == {
		"working_casual_shirt_0": "traced_only", "standing_woman_tee_0": "traced_only+exclusive"}, str(classes))
	_frames(controller, 1)
	check("people: the worker is marked with the first traced frame, the gated person is not",
		controller.marks.has(worker.get_instance()) and not controller.marks.has(standing.get_instance()))
	policy.cues_shown = false
	_frames(controller, 1)
	check("people: with the projected cues off the gated person is marked too", controller.marks.has(standing.get_instance()))
	_frames(controller, 3)
	check("people: never owned (no cast write, no saved setting)", controller.state == Controller.State.ACTIVE
		and worker.cast_shadow == OFF and standing.cast_shadow == OFF and not worker.has_meta(Controller.PRIOR_CAST_META)
		and not standing.has_meta(Controller.PRIOR_CAST_META) and not controller._batches_owned.has(worker)
		and not controller._batches_owned.has(standing))
	check("people: counted as traced-only batches", int(controller.describe().engine_scene.marked.get("multimesh_traced_only", 0))
		== 3, str(controller.describe().engine_scene.marked))
	policy.cues_shown = true
	_frames(controller, 1)
	check("people: cues back, the gated person is unmarked, the worker stays", not controller.marks.has(standing.get_instance())
		and controller.marks.has(worker.get_instance()))
	aircraft.visible = false
	_frames(controller, 1)
	check("people: suspension unmarks them", not controller.marks.has(worker.get_instance()))
	aircraft.visible = true
	_frames(controller, 1)
	check("people: marked again with the next traced frame", controller.marks.has(worker.get_instance()))
	controller.retire()
	check("people: retire unmarks them and leaves their cast setting", controller.marks.is_empty()
		and worker.cast_shadow == OFF and standing.cast_shadow == OFF and not worker.has_meta(Controller.PRIOR_CAST_META))
	_teardown(harness, [aircraft, field, policy])


## VQ-RT-M1b: the ownership world plus a worker (people's shader) under Population, the vegetation builder's 3D trees
## (cast Off, as the front trees) under the field, and a hedge quad mesh with the club hedge's shader under Scenery.
func _coverage_world() -> Dictionary:
	var built := _ownership_world()
	var field: Node3D = built.field
	var scenery: Node = field.get_node("Scenery")
	var person_material := ShaderMaterial.new()
	person_material.shader = load(StaticCasters.PEOPLE_SHADER)
	var worker := _batch("working_casual_shirt_0", 1)
	(worker.multimesh.mesh as BoxMesh).material = person_material
	var placed := Transform3D(Basis.IDENTITY, Vector3(-20, 0.5, 20))
	worker.multimesh.set_instance_transform(0, placed)
	worker.custom_aabb = AABB(placed.origin - Vector3(0.5, 0.5, 0.5), Vector3.ONE)
	worker.cast_shadow = OFF
	worker.set_meta("source_asset", "working")
	scenery.get_node("Population").add_child(worker)
	var queued := {}
	for index in 3:
		var spot := Transform3D(Basis.IDENTITY, Vector3(300.0 + index * 12.0, 0.0, -200.0))
		ImportedVegetation.queue(queued, "landscapelab_fagus", ImportedVegetation.fit_to_height("landscapelab_fagus", 14.0, spot), index)
	var trees := ImportedVegetation.build(queued, false, {"tree_wind": true})
	var front := Node3D.new()
	front.name = "treelineDetail"
	front.add_child(trees)
	field.add_child(front)
	for child: Node in trees.get_children():
		(child as GeometryInstance3D).cast_shadow = OFF
	var hedge_root := Node3D.new()
	hedge_root.name = "ImportedHedge_test"
	scenery.add_child(hedge_root)
	var hedge := MeshInstance3D.new()
	hedge.name = "ContinuousShrubs"
	var quad := QuadMesh.new()
	quad.size = Vector2(4.0, 1.5)
	var clumps := ShaderMaterial.new()
	clumps.shader = load(StaticCasters.HEDGE_SHADER)
	quad.material = clumps
	hedge.mesh = quad
	hedge.position = Vector3(10, 0.75, 30)
	hedge.cast_shadow = OFF
	hedge_root.add_child(hedge)
	built.worker = worker
	built.tree = trees.get_child(0)
	built.trees = front
	built.hedge = hedge
	return built


## VQ-RT-M1b, lane patch 0015: people get a solid coverage mark, the trees and the hedge a measured partial one, with
## their marks; suspension, the static drop, retire and failure remove every coverage with its mark; never for the
## aircraft; describe() reports them.
func _test_coverage_marks() -> void:
	StaticCasters.coverage_api = true
	FoliageCoverage.clear()
	for ending: String in ["retire", "fail"]:
		var built := _coverage_world()
		var field: Node3D = built.field
		var aircraft: Node3D = built.aircraft
		root.add_child(field)
		root.add_child(aircraft)
		await process_frame
		var worker: MultiMeshInstance3D = built.worker
		var tree: MultiMeshInstance3D = built.tree
		var hedge: MeshInstance3D = built.hedge
		var fuselage: MeshInstance3D = built.fuselage
		var controller := FakeCoverageController.new()
		var harness := _harness(aircraft, field, controller)
		var classes := {}
		for entry: Dictionary in controller._static_batches + controller._static_nodes:
			var node: Node = (entry.node as WeakRef).get_ref()
			if node in [worker, tree, hedge]:
				classes[str(node.name)] = "traced_only" if entry.traced_only else ("exclusive" if entry.exclusive else "shared")
		check("coverage %s: the plan admits the worker, the tree and the hedge as traced only" % ending, classes == {
			"working_casual_shirt_0": "traced_only", str(tree.name): "traced_only", "ContinuousShrubs": "traced_only"},
			str(classes))
		_frames(controller, 1)
		var solid: Variant = controller.coverages.get(worker.get_instance())
		var leaves: Variant = controller.coverages.get(tree.get_instance())
		var clump: Variant = controller.coverages.get(hedge.get_instance())
		check("coverage %s: people are solid (coverage 1, one cell)" % ending, solid == [1.0, 1], str(solid))
		check("coverage %s: the tree and the hedge get a partial coverage and their cells" % ending, leaves is Array
			and float(leaves[0]) >= FoliageCoverage.MIN_COVERAGE and float(leaves[0]) <= FoliageCoverage.MAX_COVERAGE
			and int(leaves[1]) >= FoliageCoverage.MIN_CELLS and int(leaves[1]) <= FoliageCoverage.MAX_CELLS
			and clump is Array and float(clump[0]) < 1.0, "%s %s" % [str(leaves), str(clump)])
		check("coverage %s: only marked instances, never the aircraft or a plain prop" % ending, controller.unmarked_coverage == 0
			and not controller.coverages.has(fuselage.get_instance()) and not controller.coverages.has(built.prop.get_instance())
			and controller.coverages.size() == 3, str(controller.coverages.size()))
		var described: Dictionary = controller.describe().engine_scene
		check("coverage %s: describe() reports the marks and the measured textures" % ending, described.coverage.api
			and int(described.coverage.solid) == 1 and int(described.coverage.partial) == 2
			and int(described.coverage.items) == 3 + 1 and (described.coverage.textures as Dictionary).size() >= 2
			and int(described.coverage.texture_fallbacks) == 0 and (described.status as Dictionary).has("coverage_rays"),
			str(described.coverage))
		_frames(controller, 3)
		check("coverage %s: traced only, so never owned" % ending, controller.state == Controller.State.ACTIVE
			and tree.cast_shadow == OFF and not tree.has_meta(Controller.PRIOR_CAST_META) and not controller._batches_owned.has(tree))
		aircraft.visible = false
		_frames(controller, 1)
		check("coverage %s: suspension removes every coverage with its mark" % ending, controller.coverages.is_empty()
			and not controller.marks.has(tree.get_instance()))
		aircraft.visible = true
		_frames(controller, 1)
		check("coverage %s: set again with the next traced frame" % ending, controller.coverages.size() == 3)
		var removals_before := controller.calls.filter(func(call: Array) -> bool:
			return call[0] == StaticCasters.COVERAGE_METHOD and float(call[1][1]) < 0.0).size()
		if ending == "retire":
			controller.retire()
		else:
			controller.call("_fail", "test failure")
		var removals: int = controller.calls.filter(func(call: Array) -> bool:
			return call[0] == StaticCasters.COVERAGE_METHOD and float(call[1][1]) < 0.0).size() - removals_before
		check("coverage %s: no mark and no coverage remain" % ending, controller.marks.is_empty()
			and controller.coverages.is_empty() and removals == 3, "%d removals" % removals)
		_teardown(harness, [aircraft, field, built.policy])
	StaticCasters.coverage_api = null


## VQ-RT-M1b without the method (an engine before patch 0015), with the vegetation switch off, and with ray tracing
## off: no coverage call; vegetation stays out as before; people are still traced (VQ-RT-M1a) without a coverage.
func _test_coverage_absent() -> void:
	for case: String in ["no_method", "switch_off", "rt_off"]:
		StaticCasters.coverage_api = case != "no_method"
		StaticCasters.vegetation_casters = case != "switch_off"
		FoliageCoverage.clear()
		var built := _coverage_world()
		var field: Node3D = built.field
		var aircraft: Node3D = built.aircraft
		root.add_child(field)
		root.add_child(aircraft)
		await process_frame
		var worker: MultiMeshInstance3D = built.worker
		var tree: MultiMeshInstance3D = built.tree
		var controller: FakeEngineController = FakeMultiMeshController.new() if case == "no_method" else FakeCoverageController.new()
		var harness := _harness(aircraft, null if case == "rt_off" else field, controller)
		var admitted: Array = (controller._static_batches + controller._static_nodes).map(func(entry: Dictionary) -> Node:
			return (entry.node as WeakRef).get_ref())
		var refusals: Dictionary = StaticCasters.summarize_refused((controller._static_plan.get("multimesh", {}) as Dictionary)
			.get("refused", [])).reasons
		_frames(controller, 4)
		check("absent %s: no tree or hedge in the plan" % case, not admitted.has(tree) and not admitted.has(built.hedge)
			and (case == "rt_off" or int(refusals.get("multimesh_vegetation", 0)) >= 1), str(refusals))
		check("absent %s: no coverage call, nothing measured" % case, controller.count(StaticCasters.COVERAGE_METHOD) == 0
			if case == "no_method" else (controller as FakeCoverageController).coverages.size() == (1 if case == "switch_off" else 0),
			str(controller.calls.filter(func(call: Array) -> bool: return call[0] == StaticCasters.COVERAGE_METHOD)))
		check("absent %s: no texture was measured" % case, int(FoliageCoverage.stats().measured) == 0, str(FoliageCoverage.stats()))
		if case != "rt_off":
			check("absent %s: the worker is still marked (VQ-RT-M1a)" % case, controller.marks.has(worker.get_instance()))
		controller.retire()
		_teardown(harness, [aircraft, field, built.policy])
	StaticCasters.coverage_api = null
	StaticCasters.vegetation_casters = true


## Lane patch 0011: no cast setting is ever written; the cues follow the engine's per-instance answers.
func _test_engine_ownership() -> void:
	var built := _ownership_world()
	var field: Node3D = built.field
	var aircraft: Node3D = built.aircraft
	root.add_child(field)
	root.add_child(aircraft)
	await process_frame
	var tracked: Array = [built.fuselage, built.wing, built.fin, built.wheel, built.prop, built.shelter, built.parked,
		built.rock, built.hatch, built.cell, built.model]
	var initial := _casts(tracked)
	var controller := FakeOwnershipController.new()
	controller.engine_status.pending_builds = 5 # no longer a gate
	var harness := _harness(aircraft, field, controller)
	var policy: FakePolicy = built.policy
	var manager: FakeManager = built.manager
	controller.player_full = true
	check("ownership: the probe finds patch 0011", controller._engine_ownership and controller._engine_rules)
	check("ownership: API support alone is not a handoff", not controller.activation().engine_owns_casters)
	_frames(controller, 1)
	var enabled_at := controller.index_of(EngineScene.ENABLE, 1, true)
	var owned_at := controller.index_of(EngineScene.OWNERSHIP, 0, true)
	check("ownership: switched on once, after the engine scene", enabled_at >= 0 and owned_at > enabled_at
		and controller.count(EngineScene.OWNERSHIP) == 1 and controller.engine_status.engine_shadow_ownership)
	var sample: Array = controller._aircraft_sample.map(func(reference: WeakRef) -> String: return reference.get_ref().name)
	check("ownership: the sample is the three largest aircraft casters", sample == ["Wing", "Fin", "Fuselage"], str(sample))
	_frames(controller, 3)
	check("ownership: active with builds still queued, nothing owned before the engine says so",
		controller.state == Controller.State.ACTIVE and not controller.owns_aircraft() and not controller.owns_static())
	check("ownership: no cast setting written on the way to active", _casts(tracked) == initial, str(_casts(tracked)))
	for node: Variant in [built.wing, built.fin, built.fuselage, built.model]:
		controller.traced[(node as GeometryInstance3D).get_instance()] = true
	var queries := controller.count(EngineScene.IS_TRACED)
	_frames(controller, Controller.TRACED_CONFIRM - 1)
	check("ownership: at most one aircraft query and one query per source per frame (VQ-RT-S7 burst)",
		controller.count(EngineScene.IS_TRACED) - queries <= (1 + controller._source_states.size()) * (Controller.TRACED_CONFIRM - 1))
	check("ownership: the cue stays until enough consecutive traced answers", not controller.owns_aircraft()
		and manager.suppressed.is_empty())
	_frames(controller, 1)
	check("ownership: then the aircraft's cue hides", controller.owns_aircraft())
	for shown in [false, true]:
		built.wheel.visible = shown
		controller._engine_check_due_ms = 0
		_frames(controller, 1)
		check("ownership: changing an unsampled wheel keeps confirmed coverage", controller.owns_aircraft()
			and controller.describe().engine_ownership.sample == sample)
	var session := Session.new()
	session.controller = controller
	session.note_admission({"ray_tracing": "full", "ray_tracing_quality": "high"}, [], true, 16, false, "full")
	var reads := controller.status_reads
	check("player result sees the actual engine owner without a GPU read", session._player_result() ==
		{"mode": "full", "quality": "high", "reason": ""} and controller.status_reads == reads)
	var observed := session.status()
	check("confirmed integrated ownership is exposed with Full", observed.admission.effective_mode == "full"
		and observed.engine_owns_casters and observed.owns_aircraft and observed.caster_scene.effective == "engine")
	check("ownership: and the traced source's cue", manager.suppressed == [built.station] and controller.owns_static(),
		str(manager.suppressed))
	controller.traced.erase((built.fin as GeometryInstance3D).get_instance())
	var shown_after := -1
	for frame in 3:
		_frames(controller, 1)
		if not controller.owns_aircraft() and shown_after < 0:
			shown_after = frame + 1
	check("player result observes the loss of aircraft coverage", session._player_result().reason == "shadow_suspended")
	check("ownership: the first untraced answer shows the cue again", shown_after >= 1 and shown_after <= 3, str(shown_after))
	controller.traced.erase((built.model as GeometryInstance3D).get_instance())
	_frames(controller, 1)
	check("ownership: an untraced source shows its cue at once", manager.suppressed.is_empty() and not controller.owns_static())
	policy.cues_shown = false
	_frames(controller, 1)
	check("ownership: the exclusive casters are marked while the cues are off",
		controller.marks.has((built.shelter as GeometryInstance3D).get_instance())
		and controller.marks.has((built.parked as GeometryInstance3D).get_instance()))
	controller.yield_world_casters()
	controller.resume_world_casters()
	controller.yield_ownership()
	check("ownership: yield releases every mark", controller.marks.is_empty() and not controller.owns_aircraft())
	check("yield clears confirmation", not controller.activation().engine_owns_casters and session._player_result().mode == "off")
	controller.resume()
	_frames(controller, 3)
	check("ownership: resumed and marked again", controller.state == Controller.State.ACTIVE
		and controller.marks.has((built.fuselage as GeometryInstance3D).get_instance()))
	check("ownership: no cast setting written through yield and resume", _casts(tracked) == initial, str(_casts(tracked)))
	var described: Dictionary = controller.describe()
	check("ownership: describe() reports the mode and the engine's keys", described.engine_ownership.enabled
		and described.engine_scene.status.has("excluded_from_shadow_maps"), str(described.engine_ownership))
	controller.retire()
	check("ownership: retired engine owns nothing", not controller.activation().engine_owns_casters
		and not controller.describe().engine_ownership.enabled)
	check("ownership: no cast setting written at retire, the cues shown", _casts(tracked) == initial
		and manager.suppressed.is_empty() and controller.marks.is_empty(), str(_casts(tracked)))
	_teardown(harness, [aircraft, field, built.policy])


func _test_lamp_confirmation() -> void:
	var built := _ownership_world()
	root.add_child(built.field)
	root.add_child(built.aircraft)
	await process_frame
	var controller := NightController.new()
	var harness := _harness(built.aircraft, built.field, controller)
	controller.player_full = true
	controller._generation = Controller._world_generation
	controller.ambient_samples = 4
	harness.sun.light_energy = 0.0
	var status := controller.engine_status
	status.merge({"traced_instances": 12, "light_count": 16, "lights_matched": 14, "light_samples": 4}, true)
	for _frame in 4:
		controller._pre_draw()
	check("dusk: submissions without a new draw cannot reuse the last light buffer",
		controller._lamp_check_draw > controller.completed_draws and not controller.activation().lamps_confirmed)
	_frames(controller, Controller.CONFIRM_FRAMES + 1)
	var reads := controller.status_reads
	var night := controller.activation()
	check("dusk: 14 matches across 16 lamps confirm the scene without taking the aircraft shadow", night.lamps_confirmed
		and night.state == "SUSPENDED" and not night.scene_confirmed and not night.engine_owns_casters
		and not night.owns_aircraft and controller._frames_submitted == 0)
	_frames(controller, 5)
	check("dusk: Settings and subsequent frames do not poll the engine again", controller.status_reads == reads)
	status.lights_matched = 18
	controller._engine_check_due_ms = 0
	_frames(controller, 1)
	check("dusk: 18 buffer matches can come from 16 lamps", controller.activation().lamps_confirmed)
	status.light_count = 15
	controller._engine_check_due_ms = 0
	_frames(controller, 1)
	check("dusk: a positive count for a different submission is unconfirmed", not controller.activation().lamps_confirmed)
	status.light_count = 16
	for key: String in ["lights_matched", "light_count", "light_samples", "traced_instances", "tlas_instances"]:
		var value: Variant = status[key]
		status.erase(key)
		controller._engine_check_due_ms = 0
		_frames(controller, 1)
		check("dusk: missing %s is unconfirmed" % key, not controller.activation().lamps_confirmed)
		status[key] = value
	controller._engine_check_due_ms = 0
	_frames(controller, 1)
	check("dusk: matching can resume", controller.activation().lamps_confirmed)
	controller.lit = false
	_frames(controller, 1)
	check("dusk: ambient alone cannot keep a lamp match", controller.activation().scene_live
		and not controller.activation().lamps_confirmed)
	controller.lit = true
	_frames(controller, 1)
	controller._engine_check_due_ms = 0
	_frames(controller, 1)
	controller.yield_ownership()
	check("dusk: a yield clears the observation", not controller.activation().lamps_confirmed)
	controller.resume()
	_frames(controller, 1)
	check("dusk: after resume the scene needs a fresh draw", not controller.activation().lamps_confirmed)
	_teardown(harness, [built.aircraft, built.field, built.policy])


func _light_harness(aircraft: Node3D, mode: String) -> Dictionary:
	var controller := NightController.new()
	var harness := _harness(aircraft, null, controller)
	controller.player_full = true
	controller._generation = Controller._world_generation
	controller.lit = mode != "ambient"
	controller.ambient_samples = 0 if controller.lit else 4
	controller.engine_status.merge({"traced_instances": 1, "light_count": 16, "lights_matched": 14,
		"light_samples": 4}, true)
	if mode in ["night", "ambient"]:
		harness.sun.light_energy = 0.0
	_frames(controller, 4)
	if mode == "sunset":
		harness.sun.light_energy = 0.0
		_frames(controller, Controller.CONFIRM_FRAMES)
	return harness


func _test_night_maintenance() -> void:
	for mode: String in ["night", "sunset", "ambient"]:
		var aircraft := Node3D.new()
		var wing := _box("Wing")
		aircraft.add_child(wing)
		var shell := FakeShell.new()
		shell.name = Shell.NODE_NAME
		aircraft.add_child(shell)
		var silhouette := RenderingServer.instance_create()
		shell.records = [{"instance": silhouette, "mesh": _array_mesh(BoxMesh.new(), StandardMaterial3D.new()),
			"carrier": aircraft, "members": [wing]}]
		root.add_child(aircraft)
		await process_frame
		var harness := _light_harness(aircraft, mode)
		var controller: NightController = harness.controller
		check("%s: both forms start marked" % mode, controller.marks.has(wing.get_instance())
			and controller.marks.has(silhouette))
		wing.mesh = BoxMesh.new()
		shell.records[0].mesh = _array_mesh(BoxMesh.new(), StandardMaterial3D.new())
		controller.marks.clear() # patch 0006 drops both marks when their bases change
		var reads := controller.status_reads
		var sun_frames := controller._frames_submitted
		var queries := controller.count(EngineScene.IS_TRACED)
		controller.enable_frame_costs()
		_health_check(controller)
		_frames(controller, 5)
		var profile: Dictionary = controller._costs.report()
		check("%s: one timed scene check independent of sun cue polling" % mode,
			profile.health_checks == 1 and profile.microseconds.health.max >= profile.microseconds.status_wait.max
			and profile.microseconds.poll.max == 0)
		check("%s: one slow read repairs both bases and checks the previous lamp buffer" % mode,
			controller.status_reads == reads + 1 and controller.marks.has(wing.get_instance())
			and controller.marks.has(silhouette) and controller._lamps_confirmed == controller.lit)
		check("%s: no sun takeover" % mode, controller.state == Controller.State.SUSPENDED
			and not controller.owns_aircraft() and controller._frames_submitted == sun_frames
			and controller._submitted_light == null and controller.count(EngineScene.IS_TRACED) == queries)
		var original := wing.mesh
		wing.mesh = SphereMesh.new()
		controller.marks.erase(wing.get_instance())
		wing.mesh = original
		_health_check(controller)
		check("%s: restoring the old mesh between checks repairs its mark" % mode,
			controller.marks.has(wing.get_instance()) and controller._scene_restarts == 0)
		if mode == "night":
			var status := controller.engine_status
			status.merge({"enabled": false, "active": false, "traced_instances": 0, "engine_error": "TLAS build failed"}, true)
			_health_check(controller)
			check("one lost draw clears lamp confirmation", not controller._lamps_confirmed and controller._scene_restarts == 0)
			status.merge({"enabled": true, "active": true, "traced_instances": 1}, true)
			_health_check(controller)
			check("a healthy match recovers despite the retained TLAS diagnostic",
				controller._lamps_confirmed and controller._scene_restarts == 0 and controller._lost_tlas_checks == 0)
			status.engine_error = "pipeline unavailable"
			_health_check(controller)
			check("an unrelated error still blocks lamp confirmation", not controller._lamps_confirmed)
			status.engine_error = ""
		var lost := "engine_shadow_ownership" if mode == "sunset" else "engine_scene"
		controller.engine_status[lost] = false
		_health_check(controller)
		check("%s: lost %s restarts once and clears both confirmations" % [mode, lost],
			controller._scene_restarts == 1 and controller.engine_status[lost] and not controller._scene_live
			and not controller._lamps_confirmed and not controller._scene_confirmed and controller.marks.is_empty())
		_frames(controller, Controller.CONFIRM_FRAMES)
		_health_check(controller)
		check("%s: new draws can confirm after restart" % mode, controller._scene_live
			and controller._lamps_confirmed == controller.lit and controller.marks.has(silhouette))
		controller.engine_status.erase("engine_shadow_ownership")
		_health_check(controller)
		check("%s: missing ownership on the retry retires the scene" % mode, controller.state == Controller.State.FAILED
			and controller.marks.is_empty() and not controller._lamps_confirmed)
		_teardown(harness, [aircraft])
		RenderingServer.free_rid(silhouette)


func _test_inactive_tlas() -> void:
	for mode: String in ["day", "night", "sunset", "ambient"]:
		for error: String in ["TLAS build failed", ""]:
			var aircraft := Node3D.new()
			var wing := _box("Wing")
			aircraft.add_child(wing)
			root.add_child(aircraft)
			await process_frame
			var harness := _light_harness(aircraft, mode)
			var controller: NightController = harness.controller
			var status := controller.engine_status
			var label := "%s %s" % [mode, error if error != "" else "H1"]
			status.merge({"active": false, "enabled": false, "traced_instances": 0, "engine_error": error,
				"pending_builds": 2}, true)
			for _attempt in 3:
				_health_check(controller)
			check("%s: pending work does not consume a restart" % label, controller._scene_restarts == 0)
			status.pending_builds = 0
			controller._engine_check_due_ms = 0
			controller._pre_draw()
			var reads := controller.status_reads
			controller._engine_check_due_ms = 0
			controller._pre_draw()
			check("%s: a repeated draw cannot count as sustained loss" % label,
				controller.status_reads == reads and controller._scene_restarts == 0)
			controller.completed_draws += 1
			_health_check(controller)
			var session := Session.new()
			session.admission = {"requested": {"ray_tracing": "full", "ray_tracing_quality": "high"}}
			check("%s: positive TLAS inputs with no tracing restart once and clear Full" % label,
				status.tlas_instances == 4 and controller._scene_restarts == 1 and not controller._scene_live
				and session._outcome(controller.activation()).mode == "off" and wing.cast_shadow == ON)
			status.pending_builds = 2
			for _attempt in 8:
				_health_check(controller)
			check("%s: re-confirmation waits for outstanding builds" % label,
				controller.state != Controller.State.FAILED and controller._confirm_attempts == 0)
			status.pending_builds = 0
			for _attempt in 8:
				_health_check(controller)
			check("%s: sustained failure leaves raster casting and no active scene" % label,
				controller.state == Controller.State.FAILED and controller._scene_restarts == 1
				and not status.engine_scene and not status.engine_shadow_ownership and controller.marks.is_empty()
				and wing.cast_shadow == ON and session._outcome(controller.activation()).mode == "off")
			_teardown(harness, [aircraft])


func _test_suspended_health() -> void:
	var aircraft := Node3D.new()
	aircraft.add_child(_box("Wing"))
	root.add_child(aircraft)
	await process_frame
	var harness := _light_harness(aircraft, "night")
	var controller: NightController = harness.controller
	controller.engine_status.merge({"active": false, "enabled": false, "traced_instances": 0}, true)
	for mode: String in ["hidden", "yielded", "unlit"]:
		_health_check(controller)
		var reads := controller.status_reads
		match mode:
			"hidden": aircraft.hide()
			"yielded": controller.yield_ownership()
			"unlit": controller.lit = false
		for _attempt in 3:
			_health_check(controller)
		check("%s: no scene reads or restarts during intentional suspension" % mode,
			not controller._scene_live and controller.status_reads == reads and controller._scene_restarts == 0)
		aircraft.show()
		if mode == "yielded":
			controller.resume()
		controller.lit = true
		_frames(controller, Controller.CONFIRM_FRAMES)
	_health_check(controller)
	check("after suspension a single inactive draw cannot trigger a restart", controller._scene_restarts == 0)
	_teardown(harness, [aircraft])


## Ownership must be switched off before the engine scene is disabled.
func _test_engine_ownership_teardown() -> void:
	var built := _ownership_world()
	var field: Node3D = built.field
	var aircraft: Node3D = built.aircraft
	root.add_child(field)
	root.add_child(aircraft)
	await process_frame
	var tracked: Array = [built.fuselage, built.wing, built.prop, built.rock, built.hatch]
	var initial := _casts(tracked)
	var controller := FakeOwnershipController.new()
	var harness := _harness(aircraft, field, controller)
	controller.player_full = true
	controller.ambient_samples = 2
	harness.sun.light_energy = 0.0
	_frames(controller, 2)
	var night := controller.activation()
	check("night-only submission does not confirm player Full", night.state == "SUSPENDED" and night.scene_live
		and not night.scene_confirmed and not night.engine_owns_casters)
	harness.sun.light_energy = 1.0
	controller.engine_status.engine_shadow_ownership = false
	_frames(controller, 3)
	check("a missing ownership acknowledgement keeps Full pending", controller.state == Controller.State.READY
		and not controller.activation().engine_owns_casters)
	controller.engine_status.engine_shadow_ownership = true
	_frames(controller, 4)
	controller.engine_status.blas_failed = 3
	controller.engine_status.tlas_instances = 0
	controller._engine_check_due_ms = 0
	_frames(controller, 1)
	check("health: failed builds and one empty-TLAS check do not end ray tracing", controller.state == Controller.State.ACTIVE)
	controller.engine_status.tlas_instances = 4
	controller.engine_status.engine_error = "BLAS build failed"
	for _check in 2:
		controller._engine_check_due_ms = 0
		_frames(controller, 1)
	var health: Dictionary = controller.describe().engine_ownership
	check("health: an engine error is a recorded warning, not the end", controller.state == Controller.State.ACTIVE
		and health.engine_error == "BLAS build failed" and int(health.error_checks) == 2, str(health))
	controller.engine_status.tlas_instances = 0
	controller._engine_check_due_ms = 0
	_frames(controller, 1)
	check("health: one empty-TLAS check is tolerated", controller.state == Controller.State.ACTIVE)
	controller._engine_check_due_ms = 0
	_frames(controller, 1)
	check("health: a TLAS empty for two checks restarts the engine scene once", controller.state == Controller.State.READY
		and controller.reason.contains("TLAS stayed empty") and int(controller.describe().engine_ownership.restarts) == 1
		and controller.engine_status.engine_scene and controller.engine_status.engine_shadow_ownership, controller.reason)
	controller.engine_status.tlas_instances = 4
	_frames(controller, 3)
	check("health: re-marked and active again after the restart", controller.state == Controller.State.ACTIVE
		and controller.marks.has((built.fuselage as GeometryInstance3D).get_instance()))
	var disables_before := controller.count(EngineScene.ENABLE)
	controller.engine_status.engine_scene = false # turned off behind the controller
	controller._engine_check_due_ms = 0
	_frames(controller, 1)
	var calls_after: Array = controller.calls.slice(0)
	var ownership_off := -1
	var disabled := -1
	for index in range(calls_after.size() - 1, -1, -1):
		if disabled < 0 and calls_after[index][0] == EngineScene.ENABLE and not bool(calls_after[index][1][1]):
			disabled = index
		if ownership_off < 0 and calls_after[index][0] == EngineScene.OWNERSHIP and not bool(calls_after[index][1][0]):
			ownership_off = index
	check("health: a second failure ends ray tracing with the reason", controller.state == Controller.State.FAILED
		and controller.reason.contains("engine scene was disabled") and controller.count(EngineScene.ENABLE) > disables_before,
		controller.reason)
	check("health: ownership is switched off before the engine scene", ownership_off >= 0 and disabled > ownership_off)
	check("a failed controller no longer reports a handoff", not controller.activation().engine_owns_casters)
	check("health: no cast setting written", _casts(tracked) == initial, str(_casts(tracked)))
	_teardown(harness, [aircraft, field, built.policy])
	# A setting an earlier owner left Off is restored when the engine takes over.
	built = _ownership_world()
	field = built.field
	aircraft = built.aircraft
	root.add_child(field)
	root.add_child(aircraft)
	await process_frame
	var wing: MeshInstance3D = built.wing
	wing.set_meta(Controller.PRIOR_CAST_META, ON)
	wing.cast_shadow = OFF
	controller = FakeOwnershipController.new()
	harness = _harness(aircraft, field, controller)
	_frames(controller, 1)
	check("ownership: a cast setting left Off by an earlier owner is restored", wing.cast_shadow == ON
		and not wing.has_meta(Controller.PRIOR_CAST_META))
	controller.retire()
	_teardown(harness, [aircraft, field, built.policy])


## Every engine mode: a replaced mesh loses its mark in the engine; the slow check marks it again, and a node that
## left the tree and came back.
func _test_mark_refresh() -> void:
	for mode: String in ["0006", "0011"]:
		var built := _ownership_world()
		var field: Node3D = built.field
		var aircraft: Node3D = built.aircraft
		root.add_child(field)
		root.add_child(aircraft)
		await process_frame
		var controller: FakeEngineController = FakeEngineController.new() if mode == "0006" else FakeOwnershipController.new()
		var harness := _harness(aircraft, field, controller)
		_frames(controller, 4)
		var wing: MeshInstance3D = built.wing
		var fin: MeshInstance3D = built.fin
		check("refresh %s: active" % mode, controller.state == Controller.State.ACTIVE and controller.marks.has(wing.get_instance()))
		# A broken propeller or fracture swaps the mesh: the engine drops the mark with the base change.
		wing.mesh = SphereMesh.new()
		controller.marks.erase(wing.get_instance())
		_frames(controller, 1)
		check("refresh %s: not marked again every frame" % mode, not controller.marks.has(wing.get_instance()))
		controller._engine_check_due_ms = 0
		_frames(controller, 1)
		check("refresh %s: the slow check marks the replaced mesh again" % mode, controller.marks.has(wing.get_instance())
			and harness.scene.remarks >= 1 and controller.state == Controller.State.ACTIVE, Controller.State.keys()[controller.state])
		var replacement := wing.mesh
		var before: int = harness.scene.remarks
		wing.mesh = BoxMesh.new()
		controller.marks.erase(wing.get_instance())
		wing.mesh = replacement
		controller._engine_check_due_ms = 0
		_frames(controller, 1)
		check("refresh %s: a repair between checks re-marks the original mesh" % mode,
			controller.marks.has(wing.get_instance()) and harness.scene.remarks == before + 1)
		before = harness.scene.remarks
		wing.mesh = null
		controller.marks.erase(wing.get_instance()) # instance_set_base clears the mark, even for an invalid base.
		controller._engine_check_due_ms = 0
		_frames(controller, 1)
		check("refresh %s: an empty base loses its local mark without counting a rebuild" % mode,
			not harness.scene.is_marked(wing) and harness.scene.remarks == before)
		wing.mesh = replacement
		controller._engine_check_due_ms = 0
		_frames(controller, 1)
		check("refresh %s: reattaching the same resource restores the engine mark" % mode,
			controller.marks.has(wing.get_instance()) and harness.scene.remarks == before + 1)
		aircraft.remove_child(fin)
		check("refresh %s: a part that leaves the tree is unmarked" % mode, not controller.marks.has(fin.get_instance()))
		aircraft.add_child(fin)
		controller._engine_check_due_ms = 0
		_frames(controller, 1)
		check("refresh %s: and marked again when it is back" % mode, controller.marks.has(fin.get_instance()))
		controller.retire()
		_teardown(harness, [aircraft, field, built.policy])


## A hidden or detached part cannot confirm in patch 0011. Probe the remaining visible parts,
## including a second instance of the same mesh, and re-confirm after a part returns.
func _test_aircraft_probe_refresh() -> void:
	var aircraft := Node3D.new()
	var wing := _box("Wing")
	var gear := _box("Gear")
	gear.mesh = wing.mesh
	aircraft.add_child(wing)
	aircraft.add_child(gear)
	root.add_child(aircraft)
	await process_frame
	var controller := FakeOwnershipController.new()
	var harness := _harness(aircraft, null, controller)
	controller.traced[wing.get_instance()] = true
	controller.traced[gear.get_instance()] = true
	_frames(controller, Controller.TRACED_CONFIRM + 4)
	check("probes: both instances confirm", controller.owns_aircraft() and controller.marks.size() == 2)
	gear.hide()
	controller.traced.erase(gear.get_instance())
	controller._engine_check_due_ms = 0
	_frames(controller, Controller.TRACED_CONFIRM + 1)
	check("probes: hidden gear cannot veto the visible wing", controller.owns_aircraft()
		and controller.describe().engine_ownership.sample == ["Wing"])
	gear.show()
	controller._engine_check_due_ms = 0
	_frames(controller, 1)
	check("probes: returning gear needs its own new confirmation", not controller.owns_aircraft()
		and controller.describe().engine_ownership.sample == ["Gear", "Wing"])
	# Give the damaged gear its own mesh so its BLAS can fail independently of the wing.
	gear.mesh = BoxMesh.new()
	controller.marks.erase(gear.get_instance())
	controller.engine_status.blas_failed = 1
	controller.engine_status.instances_partial = 1
	controller._engine_check_due_ms = 0
	_frames(controller, Controller.TRACED_CONFIRM + 1)
	check("probes: a failed visible gear build keeps the cue and raster casting", not controller.owns_aircraft()
		and controller.state == Controller.State.ACTIVE and controller.marks.has(gear.get_instance())
		and gear.cast_shadow == ON and wing.cast_shadow == ON)
	gear.free()
	controller._engine_check_due_ms = 0
	_frames(controller, Controller.TRACED_CONFIRM + 1)
	check("probes: a freed part leaves the sample and the surviving wing confirms", controller.owns_aircraft()
		and controller.describe().engine_ownership.sample == ["Wing"] and controller.marks.size() == 1)
	wing.hide()
	controller.traced.clear()
	controller._engine_check_due_ms = 0
	_frames(controller, 1)
	check("probes: no visible candidates means no confirmation", not controller.owns_aircraft()
		and controller.describe().engine_ownership.sample.is_empty())
	controller.retire()
	check("probes: retire removes the last mark", controller.marks.is_empty())
	_teardown(harness, [aircraft])


## Lane patch 0010: a colour per marked caster, once per mark, none without the API, none in script-scene mode.
func _test_caster_colors() -> void:
	var airplane: Dictionary = AirplaneBuilder.build(AirplaneBuilder.STIK_ID)
	var model := airplane.get("root") as Node3D
	root.add_child(model)
	await process_frame
	Projected.tag_articulation(airplane)
	# Bind-time cost of the colours of the whole Stik caster set, textures averaged from a cold cache.
	CasterColor.clear_cache()
	var started := Time.get_ticks_usec()
	var casters := EngineScene.aircraft_casters(model)
	var examples: Array[String] = []
	for node in casters:
		var color := CasterColor.for_mesh_instance(node)
		if examples.size() < 3:
			examples.append("%s=#%s" % [node.name, color.to_html(false)])
	print("Stik caster colours: %d parts, %.2f ms, %d textures averaged, e.g. %s" % [casters.size(),
		(Time.get_ticks_usec() - started) / 1000.0, CasterColor.averages_computed, ", ".join(examples)])
	CasterColor.clear_cache()

	var controller := FakeColorController.new()
	controller.specular_samples = 2
	controller._specular_api = true
	var harness := _harness(model, null, controller)
	_frames(controller, 3)
	var scene: RefCounted = harness.scene
	check("colours: the scene knows the API", scene.colors)
	var once := not controller.marks.is_empty()
	for rid: RID in controller.marks:
		once = once and int(controller.color_calls.get(rid, 0)) == 1
	check("colours: every marked caster gets its colour exactly once", once and controller.color_calls.size() == controller.marks.size()
		and controller.count(EngineScene.COLOR) == controller.marks.size(), "%d calls for %d marks" % [
		controller.count(EngineScene.COLOR), controller.marks.size()])
	check("colours: never for an unmarked instance", controller.unmarked_colors == 0)
	var valid := true
	for rid: RID in controller.colors:
		var color: Color = controller.colors[rid]
		valid = valid and color.a == 1.0 and maxf(color.r, maxf(color.g, color.b)) >= CasterColor.MIN_CHANNEL - 0.001
	check("colours: opaque and never decoding as unset", valid)
	var before := controller.count(EngineScene.COLOR)
	_frames(controller, 3)
	check("colours: nothing per frame", controller.count(EngineScene.COLOR) == before)
	var described: Dictionary = controller.describe().engine_scene
	check("colours: describe() reports them", described.colors.api and int(described.colors.set) == controller.marks.size()
		and described.colors.examples.size() == 3 and (described.colors.examples.values()[0] as String).length() == 6
		and int(described.colors.fallback) <= int(described.colors.set), str(described.colors))
	print("Stik colours described: ", described.colors)
	# The specular call carries the hit-colour flag only with the API.
	var specular: Array = controller.calls.filter(func(call: Array) -> bool: return call[0] == &"openrc_rt_set_specular")
	check("specular: five arguments with the colour API", not specular.is_empty() and specular[-1][1].size() == 5
		and specular[-1][1][4] == true, str(specular[-1][1] if not specular.is_empty() else []))
	# A mesh swap re-marks the part and sets its colour again.
	var wing: MeshInstance3D = null
	for node in scene.marked_nodes():
		if wing == null or node.mesh.get_surface_count() > 0:
			wing = node
			break
	var rid := wing.get_instance()
	var calls_before := int(controller.color_calls[rid])
	var swapped := StandardMaterial3D.new()
	swapped.albedo_color = Color(0.9, 0.1, 0.1)
	var sphere := SphereMesh.new()
	sphere.material = swapped
	wing.mesh = sphere
	controller.marks.erase(rid)
	controller._engine_check_due_ms = 0
	_frames(controller, 1)
	check("colours: a mesh swap re-marks and sets the colour again", controller.marks.has(rid)
		and int(controller.color_calls[rid]) == calls_before + 1
		and (controller.colors[rid] as Color).is_equal_approx(Color(0.9, 0.1, 0.1)), str(controller.colors[rid]))
	# A livery change (another material on the same mesh) is picked up by the slow check without a new mark.
	var marks_before := controller.count(EngineScene.MARK)
	var livery := StandardMaterial3D.new()
	livery.albedo_color = Color(0.1, 0.2, 0.8)
	wing.set_surface_override_material(0, livery)
	controller._engine_check_due_ms = 0
	_frames(controller, 1)
	check("colours: a material change is coloured again by the slow check", int(controller.color_calls[rid]) == calls_before + 2
		and (controller.colors[rid] as Color).is_equal_approx(Color(0.1, 0.2, 0.8))
		and controller.count(EngineScene.MARK) == marks_before, str(controller.colors[rid]))
	controller.retire()
	check("colours: retire leaves no mark", controller.marks.is_empty() and controller.unmarked_colors == 0)
	_teardown(harness, [model])


## Without the API (patch 0006/0011 engine) and in script-scene mode no colour is ever set.
func _test_colors_absent() -> void:
	var airplane: Dictionary = AirplaneBuilder.build(AirplaneBuilder.STIK_ID)
	var model := airplane.get("root") as Node3D
	root.add_child(model)
	await process_frame
	Projected.tag_articulation(airplane)
	var controller := FakeColorController.new()
	controller.methods.erase(&"instance_set_openrc_rt_caster_color")
	controller.specular_samples = 2
	controller._specular_api = true
	var harness := _harness(model, null, controller)
	_frames(controller, 3)
	check("no API: marked but no colour", not controller.marks.is_empty() and controller.color_calls.is_empty()
		and not harness.scene.colors and controller.describe().engine_scene.colors.set == 0)
	var specular: Array = controller.calls.filter(func(call: Array) -> bool: return call[0] == &"openrc_rt_set_specular")
	check("no API: the specular call keeps four arguments", not specular.is_empty() and specular[-1][1].size() == 4)
	controller.retire()
	_teardown(harness, [model])

	# Script-scene mode never creates the engine scene object (configure() does so only for a resolved engine request).
	var script_mode := FakeColorController.new()
	script_mode.caster_scene = "script"
	check("script scene: not resolved, no scene object, no colour call", not script_mode._resolve_caster_scene()
		and script_mode._engine_scene == null and script_mode.count(EngineScene.COLOR) == 0
		and script_mode.count(EngineScene.MARK) == 0)
	script_mode.free()


## VQ-RT-N2b (patch 0016): with specular rays and hit colours the stock kit's lit lamps and strips are emission-only
## casters beside the aircraft's; they go with specular or hit colours off, a yield and retire.
func _test_emissive_casters() -> void:
	var airplane: Dictionary = AirplaneBuilder.build(AirplaneBuilder.STIK_ID)
	var model := airplane.get("root") as Node3D
	root.add_child(model)
	await process_frame
	Projected.tag_articulation(airplane)
	KitLights.attach(model)
	var controller := FakeEmissionController.new()
	controller.specular_samples = 1
	controller._specular_api = true
	var harness := _harness(model, null, controller)
	_frames(controller, 3)
	var scene: RefCounted = harness.scene
	var emissive: RefCounted = controller._emissive
	check("emission: the controller creates the module with the engine API", emissive != null and scene.emissive == emissive)
	if emissive == null:
		_teardown(harness, [model])
		return
	var lamps: Array = _rids(emissive.marked_nodes())
	var aircraft: Array = _rids(scene.marked_nodes(EngineScene.Kind.AIRCRAFT))
	check("emission: the lit lamps and strips are marked beside the aircraft's casters", lamps.size() >= 6
		and lamps.all(func(rid: RID) -> bool: return controller.marks.has(rid) and not aircraft.has(rid))
		and aircraft.size() == EngineScene.aircraft_casters(model).size(), "%d lamps" % lamps.size())
	check("emission: every lamp is emission-only, never set while unmarked", lamps.all(func(rid: RID) -> bool:
		return bool(controller.emissions[rid][2])) and controller.unmarked_emissions == 0)
	var described: Dictionary = controller.describe().emission
	check("emission: describe() reports the marks", described.api and int(described.marked) == lamps.size() and described.wanted)
	controller.specular_samples = 0
	_frames(controller, 1)
	check("emission: specular off unmarks the lamps, keeps the aircraft", lamps.all(func(rid: RID) -> bool:
		return not controller.marks.has(rid) and controller.emissions[rid] == [Color.BLACK, 0.0, false])
		and aircraft.all(func(rid: RID) -> bool: return controller.marks.has(rid)))
	controller.specular_samples = 1
	_frames(controller, 1)
	check("emission: specular on marks them again", lamps.all(func(rid: RID) -> bool: return controller.marks.has(rid)))
	controller.specular_hit_color = false
	_frames(controller, 1)
	check("emission: hit colours off unmark them", lamps.all(func(rid: RID) -> bool: return not controller.marks.has(rid)))
	controller.specular_hit_color = true
	_frames(controller, 1)
	controller.yield_ownership()
	check("emission: a yield unmarks them", lamps.all(func(rid: RID) -> bool: return not controller.marks.has(rid)))
	controller.resume()
	_frames(controller, 3)
	check("emission: after resume they are marked again", lamps.all(func(rid: RID) -> bool: return controller.marks.has(rid)))
	controller.retire()
	check("emission: retire leaves no mark and no emission-only instance", controller.marks.is_empty()
		and lamps.all(func(rid: RID) -> bool: return controller.emissions[rid] == [Color.BLACK, 0.0, false])
		and controller.unmarked_emissions == 0)
	_teardown(harness, [model])


## Without the emission API (patch 0010 engine) no module exists and no emission call is made.
func _test_emissive_absent() -> void:
	var airplane: Dictionary = AirplaneBuilder.build(AirplaneBuilder.STIK_ID)
	var model := airplane.get("root") as Node3D
	root.add_child(model)
	await process_frame
	Projected.tag_articulation(airplane)
	KitLights.attach(model)
	var controller := FakeColorController.new()
	controller.specular_samples = 1
	controller._specular_api = true
	var harness := _harness(model, null, controller)
	_frames(controller, 3)
	check("emission: no API, no module, no call", controller._emissive == null and controller.count(Emissive.EMISSION) == 0
		and controller.describe().emission == {"api": false} and not controller.marks.is_empty())
	controller.retire()
	_teardown(harness, [model])


## A stand-in for a flight shell that offers the accessor (EngineScene.SHELL_ACCESSOR).
class FakeShell extends Node:
	var active := true
	var records: Array = []

	func casting_batches() -> Array:
		return records


func _array_mesh(source: PrimitiveMesh, material: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.get_mesh_arrays())
	mesh.surface_set_material(0, material)
	return mesh


## An aircraft the flight shell can batch: four body meshes under the root and three under a hinge (two carriers, two
## silhouettes), and a propeller-like primitive mesh the shell leaves separate. The propeller has the most triangles.
func _shell_aircraft() -> Dictionary:
	var aircraft := Node3D.new()
	aircraft.name = "airplane"
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.8, 0.1, 0.1)
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.1, 0.2, 0.8)
	var ball := SphereMesh.new()
	ball.radial_segments = 16
	ball.rings = 8
	var bodies: Array = []
	for index in 4:
		var part := MeshInstance3D.new()
		part.name = "body_%d" % index
		part.mesh = _array_mesh(ball, paint)
		part.position = Vector3(index * 0.4, 0, 0)
		aircraft.add_child(part)
		bodies.append(part)
	var hinge := Node3D.new()
	hinge.name = "aileron_hinge"
	hinge.position = Vector3(0, 0, 1.0)
	aircraft.add_child(hinge)
	var surfaces: Array = []
	for index in 3:
		var part := MeshInstance3D.new()
		part.name = "aileron_%d" % index
		part.mesh = _array_mesh(BoxMesh.new(), trim)
		part.position = Vector3(index * 0.3, 0, 0)
		hinge.add_child(part)
		surfaces.append(part)
	var spinner := MeshInstance3D.new()
	spinner.name = "spinner"
	var big := SphereMesh.new()
	big.radial_segments = 48
	big.rings = 24
	big.material = StandardMaterial3D.new()
	spinner.mesh = big
	spinner.position = Vector3(-0.6, 0, 0)
	aircraft.add_child(spinner)
	return {"aircraft": aircraft, "bodies": bodies, "surfaces": surfaces, "hinge": hinge, "spinner": spinner}


## The shell of `_shell_aircraft`, built and held in the separate form.
func _bind_shell(built: Dictionary) -> Node:
	var aircraft: Node3D = built.aircraft
	var moving: Array[Node3D] = [built.hinge]
	Shell.bind(aircraft, moving)
	check("shell: the fixture's shell builds", Shell.prepare(aircraft))
	var shell := Shell.of(aircraft)
	shell.forced = "separate"
	return shell


func _is_traced_arguments(controller: FakeEngineController, from: int) -> Array:
	var asked: Array = []
	for call: Array in controller.calls.slice(from):
		if call[0] == EngineScene.IS_TRACED:
			asked.append(call[1][0])
	return asked


## Flight shell with engine ownership (patches 0006, 0010, 0011): both forms are marked, the visible batches never;
## the cue follows the form drawn now; a retired shell's silhouettes are forgotten without an engine call.
func _test_flight_shell() -> void:
	var built := _shell_aircraft()
	var aircraft: Node3D = built.aircraft
	root.add_child(aircraft)
	var shell := _bind_shell(built)
	await process_frame
	var batches := EngineScene.shell_batches(aircraft)
	var member_counts: Array = batches.map(func(batch: Dictionary) -> int: return (batch.members as Array).size())
	member_counts.sort()
	check("shell: one silhouette per carrier, with the meshes it stands for", batches.size() == 2
		and member_counts == [3, 4], str(member_counts))
	var silhouettes: Array = batches.map(func(batch: Dictionary) -> RID: return batch.instance)
	var visible_batches: Array = []
	for batch: Dictionary in shell.get("_batches"):
		if int(batch.kind) != Shell.KIND_SHADOW:
			visible_batches.append(batch.instance)
	var nodes := EngineScene.aircraft_casters(aircraft)
	check("shell: the separate meshes stay casters (8 of them)", nodes.size() == 8, str(nodes.size()))
	var collected: AABB = Projected.collect(aircraft).bounds
	var boxed := EngineScene.caster_bounds(aircraft, nodes)
	check("shell: the bounds from mesh boxes enclose the collected shape", boxed.grow(1e-4).encloses(collected)
		and boxed.size.length() < collected.size.length() * 1.5, "%s vs %s" % [boxed, collected])

	var controller := FakeColorController.new()
	var harness := _harness(aircraft, null, controller)
	var scene: RefCounted = harness.scene
	_frames(controller, 1)
	check("shell: with engine ownership the silhouettes are casters", scene.shell_casters
		and controller._shell_sample.size() == 2 and scene.shell_covers(built.bodies[0]) and not scene.shell_covers(built.spinner))
	var sample: Array = controller._aircraft_sample.map(func(reference: WeakRef) -> String: return reference.get_ref().name)
	check("shell: the mesh sample holds the uncovered spinner and covered bodies", sample.size() == 3 and sample[0] == "spinner"
		and str(sample[1]).begins_with("body_"), str(sample))
	_frames(controller, 3)
	var expected: Array = _rids(nodes) + silhouettes
	expected.sort()
	check("shell: separate meshes and silhouettes are marked", controller.state == Controller.State.ACTIVE
		and _marked(controller) == expected, "%d marked" % controller.marks.size())
	check("shell: the visible batches are never marked", visible_batches.size() >= 2
		and visible_batches.all(func(instance: RID) -> bool: return not controller.marks.has(instance)))
	var counted: Dictionary = scene.counts()
	check("shell: counts() lists the silhouettes", int(counted.aircraft) == 8 and int(counted.get("aircraft_shell", 0)) == 2,
		str(counted))
	check("shell: each silhouette gets the colour of the largest mesh it stands for",
		silhouettes.all(func(instance: RID) -> bool: return controller.colors.has(instance))
		and controller.unmarked_colors == 0, str(controller.colors.size()))
	# The separate form is drawn: the mesh probes answer.
	for node: MeshInstance3D in nodes:
		controller.traced[node.get_instance()] = true
	var from := controller.calls.size()
	_frames(controller, Controller.TRACED_CONFIRM + 1)
	check("shell: while the separate meshes draw, their answers hide the cue", controller.owns_aircraft()
		and _is_traced_arguments(controller, from).all(func(instance: RID) -> bool: return not silhouettes.has(instance)))
	# The shell draws: covered meshes are hidden in the server and cannot answer; the silhouettes do.
	shell.forced = "exact"
	await process_frame
	check("shell: the fixture's shell draws now", shell.active and scene.shell_active())
	from = controller.calls.size()
	_frames(controller, 5)
	var asked := _is_traced_arguments(controller, from)
	var covered: Array = _rids(built.bodies + built.surfaces)
	check("shell: an untraced silhouette shows the cue", not controller.owns_aircraft())
	check("shell: only the form drawn now is asked about, one query per frame", asked.size() == 5
		and asked.all(func(instance: RID) -> bool: return not covered.has(instance))
		and asked.any(func(instance: RID) -> bool: return silhouettes.has(instance)), str(asked.size()))
	for instance: RID in silhouettes:
		controller.traced[instance] = true
	_frames(controller, Controller.TRACED_CONFIRM + 2)
	check("shell: traced silhouettes hide the cue again", controller.owns_aircraft())
	shell.forced = "separate"
	await process_frame
	_frames(controller, 1)
	check("shell: separate meshes cannot inherit the silhouettes' confirmation", not controller.owns_aircraft())
	_frames(controller, Controller.TRACED_CONFIRM - 1)
	check("shell: the separate meshes confirm again", controller.owns_aircraft())
	shell.forced = "exact"
	await process_frame
	_frames(controller, 1)
	check("shell: silhouettes cannot inherit the separate meshes' confirmation", not controller.owns_aircraft())
	_frames(controller, Controller.TRACED_CONFIRM - 1)
	check("shell: the silhouettes confirm again", controller.owns_aircraft())
	var described: Dictionary = controller.describe()
	check("shell: describe() reports the shell", described.engine_scene.get("shell", {}).get("active", false) == true
		and int(described.engine_scene.shell.silhouettes) == 2 and int(described.engine_scene.shell.covered_meshes) == 7
		and int(described.engine_ownership.shell_sample) == 2, str(described.engine_scene.get("shell", {})))
	# Yield and resume take both forms.
	controller.yield_ownership()
	check("shell: yield releases the silhouette marks too", controller.marks.is_empty() and not controller.owns_aircraft())
	controller.resume()
	_frames(controller, 3)
	check("shell: resumed with both forms marked", _marked(controller) == expected, "%d marked" % controller.marks.size())
	# The shell retires in flight (a repainted or hidden part): its instances are freed with their marks.
	from = controller.calls.size()
	Shell.release(aircraft, true)
	controller._engine_check_due_ms = 0
	_frames(controller, 1)
	var touched := false
	for call: Array in controller.calls.slice(from):
		touched = touched or (call[1].size() > 0 and call[1][0] is RID and silhouettes.has(call[1][0]))
	check("shell: a retired shell's silhouettes are forgotten without any engine call", not touched
		and int(scene.counts().get("aircraft_shell", 0)) == 0 and not scene.shell_active(), str(scene.counts()))
	_frames(controller, Controller.TRACED_CONFIRM + 3)
	check("shell: the separate meshes answer again after the shell retired", controller.owns_aircraft())
	controller.retire()
	check("shell: retire removes every mesh mark", _rids(nodes).all(func(instance: RID) -> bool:
		return not controller.marks.has(instance)))
	_teardown(harness, [aircraft])
	# Retire with a live shell unmarks its silhouettes in the engine.
	built = _shell_aircraft()
	aircraft = built.aircraft
	root.add_child(aircraft)
	_bind_shell(built)
	await process_frame
	controller = FakeColorController.new()
	harness = _harness(aircraft, null, controller)
	_frames(controller, 4)
	check("shell: a second flight marks its own silhouettes", int((harness.scene as RefCounted).counts().get("aircraft_shell", 0)) == 2)
	controller.retire()
	check("shell: retire with a live shell removes every mark", controller.marks.is_empty(), str(controller.marks.size()))
	_teardown(harness, [aircraft])


## Without engine shadow ownership (patches 0006 to 0010 only) nothing can take a silhouette out of the shadow maps:
## none is marked or asked about. (configure() refuses such an aircraft with `flight_shell`; it needs a device.)
func _test_flight_shell_without_ownership() -> void:
	var built := _shell_aircraft()
	var aircraft: Node3D = built.aircraft
	root.add_child(aircraft)
	_bind_shell(built)
	await process_frame
	var controller := FakeMultiMeshController.new()
	var harness := _harness(aircraft, null, controller)
	var scene: RefCounted = harness.scene
	_frames(controller, 4)
	var silhouettes: Array = EngineScene.shell_batches(aircraft).map(func(batch: Dictionary) -> RID: return batch.instance)
	check("no ownership: the silhouettes are not casters", not scene.shell_casters and controller._shell_sample.is_empty()
		and silhouettes.size() == 2 and silhouettes.all(func(instance: RID) -> bool: return not controller.marks.has(instance))
		and not scene.counts().has("aircraft_shell") and not scene.describe(controller.engine_status).has("shell"))
	controller.retire()
	_teardown(harness, [aircraft])


## The shell's accessor is used when it exists; records without a valid instance or mesh are dropped.
func _test_shell_accessor() -> void:
	var aircraft := Node3D.new()
	var shell := FakeShell.new()
	shell.name = Shell.NODE_NAME
	aircraft.add_child(shell)
	var instance := RenderingServer.instance_create()
	var mesh := _array_mesh(BoxMesh.new(), StandardMaterial3D.new())
	shell.records = [{"instance": instance, "mesh": mesh, "carrier": aircraft, "members": []},
		{"instance": RID(), "mesh": mesh}, {"instance": instance}, "not a record"]
	var batches := EngineScene.shell_batches(aircraft)
	check("accessor: the shell's own records are used, invalid ones dropped", batches.size() == 1
		and batches[0].instance == instance)
	var bare := Node3D.new()
	check("accessor: no aircraft or no shell, no silhouettes", EngineScene.shell_batches(null).is_empty()
		and EngineScene.shell_batches(bare).is_empty())
	bare.free()
	RenderingServer.free_rid(instance)
	aircraft.free()


## The real shell (Extra 300 electric): its silhouettes are found and stand for most of the casting meshes.
func _test_extra_shell() -> void:
	var airplane: Dictionary = AirplaneBuilder.build("extra-300-electric")
	var model := airplane.get("root") as Node3D
	check("Extra: the electric Extra 300 builds", model != null)
	if model == null:
		return
	root.add_child(model)
	Projected.tag_articulation(airplane)
	AirplaneBuilder.prepare_flight_view(airplane)
	await process_frame
	var shell := Shell.of(model)
	check("Extra: the flight shell is built", shell != null and int(shell.stats.get("shell_meshes", 0)) > 0)
	if shell == null:
		model.free()
		return
	var batches := EngineScene.shell_batches(model)
	var silhouette_triangles := 0
	var covered := {}
	for batch: Dictionary in batches:
		silhouette_triangles += EngineScene._surface_triangles(batch.mesh, 0)
		for member: MeshInstance3D in batch.members:
			covered[member] = true
	var casters := EngineScene.aircraft_casters(model)
	var covered_casters := casters.filter(func(node: MeshInstance3D) -> bool: return covered.has(node)).size()
	check("Extra: one silhouette per carrier, with the shell's shadow triangles", batches.size() >= 2
		and silhouette_triangles == int(shell.stats.shadow_triangles), "%d silhouettes, %d triangles" % [batches.size(), silhouette_triangles])
	check("Extra: the silhouettes stand for most casting meshes", covered_casters * 2 > casters.size()
		and covered_casters < casters.size(), "%d of %d" % [covered_casters, casters.size()])
	var bounds := EngineScene.caster_bounds(model, casters)
	check("Extra: the bounds from mesh boxes are finite and aircraft sized", bounds.size.is_finite()
		and bounds.size.length() > 0.5 and bounds.size.length() < 20.0, str(bounds))
	model.free()

