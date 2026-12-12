extends SceneTree
## VQ-RT-E4 stage 1, application side: the controller's use of the engine-owned caster scene (lane patch 0006).
## Headless, no GPU: a fake engine replaces `_engine`, `_engine_has` and `_engine_status`, records every call and keeps
## the marked instances, so `_pre_draw` runs the real state machine. Covers the fallback to the script registry, the
## marked set (stock Stik and a hand-built static field with shared and exclusive nodes), enable/disable ordering,
## confirmation from the engine status, the owned-state recheck, unmarking on yield, retire, static drop and freed
## nodes, the absence of any script-registry object and describe().

const Controller := preload("res://render/ray_tracing/controller.gd")
const EngineScene := preload("res://render/ray_tracing/engine_scene.gd")
const SceneGeometry := preload("res://render/ray_tracing/scene_geometry.gd")
const Projected := preload("res://render/projected_shadow.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const StaticCasters := preload("res://render/ray_tracing/static_casters.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")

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

	func _engine_has(method: StringName) -> bool:
		return methods.has(method)

	func _engine(method: StringName, arguments: Array = []) -> Variant:
		if not _engine_has(method):
			return null
		calls.append([method, arguments.duplicate()])
		match method:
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
		status.enabled = true
		status.active = true
		status.instances = marks.size()
		return status

	func count(method: StringName) -> int:
		return calls.filter(func(call: Array) -> bool: return call[0] == method).size()

	func index_of(method: StringName, first_argument_index: int, value: Variant) -> int:
		for index in calls.size():
			if calls[index][0] == method and calls[index][1][first_argument_index] == value:
				return index
		return -1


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
	_run.call_deferred()


func _run() -> void:
	ShadowSettings.apply({"shadow_technique": "auto"})
	_test_fallback()
	await _test_stik_marks()
	await _test_static_marks()
	await _test_confirmation()
	await _test_owned_recheck()
	await _test_yield_and_retire()
	_test_freed_nodes()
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
		rids.append((node as MeshInstance3D).get_instance())
	rids.sort()
	return rids


func _marked(controller: FakeEngineController) -> Array:
	var rids: Array = controller.marks.keys()
	rids.sort()
	return rids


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
	controller.caster_scene = "gpu"
	check("an unknown request falls back", not controller._resolve_caster_scene()
		and controller._caster_scene_reason.begins_with("unknown request"))
	controller.free()
	# The real (official, headless) engine has none of the lane methods.
	var real := Controller.new()
	real.caster_scene = "engine"
	real.integrated = true
	check("the official engine falls back to the script registry", not real._resolve_caster_scene()
		and real._caster_scene_reason.contains("no caster-scene API"), real._caster_scene_reason)
	real.free()


## A controller bound in engine mode over `model`, at BINDING with the self-test passed, as configure() would leave it
## on the lane engine (configure itself needs Forward+ and a RenderingDevice). Returns the harness parts.
func _harness(model: Node3D, field: Node3D = null) -> Dictionary:
	var camera := Camera3D.new()
	root.add_child(camera)
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	ShadowSettings.apply_sun(sun, true)
	var controller := FakeEngineController.new()
	root.add_child(controller)
	controller.caster_scene = "engine"
	controller.set("_model", model)
	controller.set("_camera", camera)
	controller.set("_sun", sun)
	controller.integrated = true
	controller._lamp_api = true
	controller._ambient_api = true
	if field != null:
		controller.world_casters = true
		controller.world_root = field
	check("harness: the engine scene is resolved", controller._resolve_caster_scene())
	controller._prepare_static()
	var scene := EngineScene.new()
	scene.engine = Callable(controller, &"_engine")
	controller._engine_scene = scene
	controller.state = Controller.State.BINDING
	controller._bound = true
	return {"controller": controller, "camera": camera, "sun": sun, "scene": scene}


func _frames(controller: Node, count: int) -> void:
	for _frame in count:
		controller.call("_pre_draw")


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
	check("Stik: no script-registry object exists in engine mode", controller._registry == null and controller._effect == null)
	var scene_calls := controller.calls.filter(func(call: Array) -> bool: return call[0] == &"openrc_rt_set_scene")
	var all_engine_frames := true
	for call: Array in scene_calls:
		all_engine_frames = all_engine_frames and not (call[1][0] as RID).is_valid() and (call[1][4] as PackedVector4Array).is_empty()
	var sun: DirectionalLight3D = harness.sun
	check("Stik: every frame sends the sun only (no TLAS, no spheres)", all_engine_frames and not scene_calls.is_empty()
		and (scene_calls[-1][1][1] as Vector3).is_equal_approx(sun.global_transform.basis.z) and int(scene_calls[-1][1][3]) == 16)
	controller.retire()
	check("Stik: retire removes every mark", controller.marks.is_empty())
	_teardown(harness, [model])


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

	for case: String in ["disabled", "failed_build", "error"]:
		aircraft = Node3D.new()
		fuselage = _box("Fuselage")
		aircraft.add_child(fuselage)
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
		_frames(controller, 8)
		check("confirm %s: never owned, ray tracing ends" % case, controller.state == Controller.State.FAILED
			and fuselage.cast_shadow == ON and controller.marks.is_empty(), "%s %s" % [Controller.State.keys()[controller.state],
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
