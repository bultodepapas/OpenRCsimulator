extends SceneTree
## VQ-RT-S5 whole field (the full ray-tracing mode): with the engine's shadow ownership (lane patch 0011) the field's
## exclusive casters are traced while the projected cues are shown too: a cue cell that also draws people together
## with those people, a pit shelter whose hull is not drawn, the policy's native people (only while the cues are
## shown) and a decal-cued casting prop batch. A cue hides only after the engine confirms everything it draws traced
## and comes back when tracing yields, drops its batches or retires. With the switch off, the plan and the marks are
## those of before. Headless, with a fake lane engine; the GPU captures are the lead's.

const Controller := preload("res://render/ray_tracing/controller.gd")
const EngineScene := preload("res://render/ray_tracing/engine_scene.gd")
const StaticCasters := preload("res://render/ray_tracing/static_casters.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")

const OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The controller over a fake lane engine with patches 0006, 0008, 0011 and 0015.
class FakeEngine extends "res://render/ray_tracing/controller.gd":
	var methods := {&"openrc_rt_is_available": true, &"openrc_rt_set_scene": true, &"openrc_rt_set_lights": true,
		&"openrc_rt_set_ambient": true, &"openrc_rt_get_status": true, &"openrc_rt_set_engine_scene": true,
		&"instance_set_openrc_rt_caster": true, &"openrc_rt_set_engine_shadow_ownership": true,
		&"openrc_rt_instance_is_traced": true, StaticCasters.COVERAGE_METHOD: true}
	var engine_status := {"engine_scene_available": true, "engine_scene": false, "engine_error": "", "instances": 0,
		"tlas_instances": 4, "blas_count": 4, "pending_builds": 0, "blas_failed": 0, "skipped_hidden": 0,
		"skipped_multimesh": 0, "skipped_skinned": 0, "skipped_other": 0, "skipped_alpha_tested": 0,
		"skipped_surfaces": 0, "last_build_usec": 12, "multimesh_batches": 0, "multimesh_items": 0,
		"multimesh_items_dropped": 0, "last_multimesh_rebuilds": 0, "engine_shadow_ownership": false,
		"traced_instances": 0, "instances_partial": 0, "excluded_from_shadow_maps": 0}
	var marks := {}
	var traced := {}

	func _engine_has(method: StringName) -> bool:
		return methods.has(method)

	func _engine(method: StringName, arguments: Array = []) -> Variant:
		if not _engine_has(method):
			return null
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
			&"openrc_rt_set_engine_shadow_ownership":
				engine_status.engine_shadow_ownership = bool(arguments[0])
			&"openrc_rt_instance_is_traced":
				return traced.get(arguments[0], false) and marks.has(arguments[0])
		return null

	func _engine_status() -> Dictionary:
		var status := engine_status.duplicate()
		status.enabled = true
		status.active = true
		status.instances = marks.size()
		return status


## The projected field cues' manager, as far as the controller and the collection use it.
class FakeManager extends Node:
	var projectors: Array = []
	var suppressed: Array = []

	func suppress_sources(sources: Array) -> int:
		suppressed = sources.duplicate()
		return sources.size()


class FakeProjector extends Node:
	var source: Node3D
	var bounds := AABB()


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
	StaticCasters.coverage_api = true
	await _test_plan()
	await _test_plan_refusals()
	await _test_marks_and_cues()
	await _test_switch_off()
	await _test_without_ownership()
	StaticCasters.coverage_api = null
	Controller._claim = null
	ShadowSettings.apply({})
	print("RT whole field: %d passed, %d failed" % [checks - failures, failures])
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


func _person(node_name: String, pose: String, at: Vector3) -> MultiMeshInstance3D:
	var batch := MultiMeshInstance3D.new()
	batch.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.5, 1.8, 0.5)
	var material := ShaderMaterial.new()
	material.shader = load(StaticCasters.PEOPLE_SHADER)
	mesh.material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = 1
	var placed := Transform3D(Basis.IDENTITY, at)
	multimesh.set_instance_transform(0, placed)
	batch.multimesh = multimesh
	batch.custom_aabb = AABB(at - Vector3(0.25, 0.9, 0.25), Vector3(0.5, 1.8, 0.5))
	batch.cast_shadow = OFF
	batch.set_meta("source_asset", pose)
	batch.set_meta("instance_transforms", [placed] as Array[Transform3D])
	return batch


func _cue(manager: FakeManager, source: Node3D, bounds: AABB, people_triangles: int) -> FakeProjector:
	var projector := FakeProjector.new()
	projector.source = source
	projector.bounds = bounds
	projector.set_meta("population_triangles", people_triangles)
	manager.add_child(projector)
	manager.projectors.append(projector)
	return projector


## A field as the Club's near area: a station with a plain cue (shared), a cue cell that also draws two people (a
## pilot and a seated person, the policy's native people), a second cue cell with one person (a standing one), a pit
## shelter whose hull is replaced by the first cell's cue and one whose hull shows, a worker no cue draws, a parked
## aircraft batch that casts natively beside its contact decal, and the aircraft.
func _field() -> Dictionary:
	var field := Node3D.new()
	field.name = "Field"
	var policy := FakePolicy.new()
	policy.name = "Policy"
	field.set_meta(StaticCasters.POLICY_META, policy)
	var manager := FakeManager.new()
	manager.name = StaticCasters.MANAGER
	field.add_child(manager)
	var station := Node3D.new()
	station.name = "station"
	station.position = Vector3(0, 0, -6)
	var model := _box("model", Vector3(1.5, 1.2, 0.8))
	model.cast_shadow = OFF
	station.add_child(model)
	field.add_child(station)
	_cue(manager, station, AABB(Vector3(-1, 0, -1), Vector3(2, 1.2, 2)), 0)
	var scenery := Node3D.new()
	scenery.name = StaticCasters.SCENERY
	field.add_child(scenery)
	var cell_a := _box("cell_0_0", Vector3(6, 3, 6))
	cell_a.position = Vector3(20, 1.5, 0)
	cell_a.cast_shadow = OFF
	scenery.add_child(cell_a)
	_cue(manager, cell_a, AABB(Vector3(-4, -1.5, -4), Vector3(8, 3, 8)), 200)
	var cell_b := _box("cell_0_1", Vector3(4, 3, 4))
	cell_b.position = Vector3(20, 1.5, 30)
	cell_b.cast_shadow = OFF
	scenery.add_child(cell_b)
	_cue(manager, cell_b, AABB(Vector3(-3, -1.5, -3), Vector3(6, 3, 6)), 80)
	var shelter := _box("PitShelter_prop_pit_00", Vector3(4, 2.5, 3))
	shelter.position = Vector3(26, 1.25, 4)
	shelter.cast_shadow = OFF
	scenery.add_child(shelter)
	var hulled := _box("PitShelter_prop_pit_01", Vector3(4, 2.5, 3))
	hulled.position = Vector3(-30, 1.25, 4)
	hulled.cast_shadow = OFF
	scenery.add_child(hulled)
	# The first shelter's hull lies in the first cue cell's `shadows_` mesh (replaced by that cue); the second one's
	# in a cell without a cue, so it is drawn.
	for plane_name: String in ["shadows_0_0", "shadows_3_3"]:
		var plane := _box(plane_name, Vector3(4, 0.01, 4))
		plane.cast_shadow = OFF
		plane.visible = plane_name == "shadows_3_3"
		scenery.add_child(plane)
	scenery.set_meta("directional_shadow_groups", {Vector2i(0, 0): [{"damage_id": "prop:pit:00", "mode": "solid"}],
		Vector2i(3, 3): [{"damage_id": "prop:pit:01", "mode": "solid"}]})
	var population := Node3D.new()
	population.name = "Population"
	scenery.add_child(population)
	var pilot := _person("pilot_polo_0", "pilot", Vector3(21, 0.9, 1))
	var seated := _person("sitting_cap_0", "sitting", Vector3(19, 0.9, -1))
	var standing := _person("standing_tee_0", "standing", Vector3(20.5, 0.9, 30.5))
	var worker := _person("working_shirt_0", "working", Vector3(-12, 0.9, 12))
	for person: MultiMeshInstance3D in [pilot, seated, standing, worker]:
		population.add_child(person)
	var parked_owner := Node3D.new()
	parked_owner.name = "ParkedAircraft"
	scenery.add_child(parked_owner)
	var parked := _person("stik_west", "", Vector3(8, 0.5, -14))
	parked.remove_meta("source_asset")
	(parked.multimesh.mesh as BoxMesh).material = StandardMaterial3D.new()
	parked.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parked_owner.add_child(parked)
	policy.natives = [model, cell_a, cell_b, shelter, hulled, pilot, seated, standing]
	var aircraft := Node3D.new()
	aircraft.name = "Aircraft"
	var fuselage := _box("Fuselage")
	aircraft.add_child(fuselage)
	return {"field": field, "policy": policy, "manager": manager, "station": station, "model": model, "cell_a": cell_a,
		"cell_b": cell_b, "shelter": shelter, "hulled": hulled, "pilot": pilot, "seated": seated, "standing": standing,
		"worker": worker, "parked": parked, "aircraft": aircraft, "fuselage": fuselage, "scenery": scenery}


func _enter(built: Dictionary) -> void:
	root.add_child(built.field)
	root.add_child(built.policy)
	root.add_child(built.aircraft)
	await process_frame


func _leave(built: Dictionary, harness: Dictionary = {}) -> void:
	for key: String in ["controller", "camera", "sun"]:
		if harness.has(key) and is_instance_valid(harness[key]):
			(harness[key] as Node).free()
	for key: String in ["aircraft", "field", "policy"]:
		if is_instance_valid(built[key]):
			(built[key] as Node).free()
	Controller._claim = null


## Plan entry of `node` as "class flags", or "" when it is not in the plan.
func _entry(plan: Dictionary, node: Node) -> String:
	for entry: Dictionary in (plan.nodes as Array) + ((plan.get("multimesh", {}) as Dictionary).get("batches", []) as Array):
		if entry.node == node:
			var flags: Array[String] = []
			for key: String in ["exclusive", "traced_only", "auto_only", "whole_field"]:
				if bool(entry.get(key, false)):
					flags.append(key)
			return " ".join(flags) if not flags.is_empty() else "shared"
	return ""


func _plan(field: Node3D, whole: bool) -> Dictionary:
	return StaticCasters.prepare(StaticCasters.collect(field, true, true, whole), Vector3.ZERO, StaticCasters.WORLD_REACH_M, true)


## The plan with and without the whole field: classes, flags, the people cues and what keeps a cue.
func _test_plan() -> void:
	var built := _field()
	await _enter(built)
	var field: Node3D = built.field
	var plain := _plan(field, false)
	var as_before := StaticCasters.prepare(StaticCasters.collect(field, true, true), Vector3.ZERO, StaticCasters.WORLD_REACH_M, true)
	var keys_added := false
	for entry: Dictionary in (plain.nodes as Array) + (plain.multimesh.batches as Array):
		keys_added = keys_added or entry.has("whole_field") or entry.has("auto_only") or entry.has("cue_source")
	check("off: the plan carries no whole-field key and no people cue", not keys_added and not plain.has("people_sources")
		and not plain.has("whole_field"))
	check("off: the same nodes, classes and batches as the three-argument collect",
		str(plain.admitted_paths) == str(as_before.admitted_paths) and str(plain.classes) == str(as_before.classes)
		and (plain.multimesh.batches as Array).size() == (as_before.multimesh.batches as Array).size())
	check("off: the cue cells and the shelters are exclusive, the policy's people are refused", _entry(plain, built.cell_a)
		== "exclusive" and _entry(plain, built.shelter) == "exclusive" and _entry(plain, built.pilot) == ""
		and _entry(plain, built.standing) == "" and _entry(plain, built.worker) == "traced_only"
		and _entry(plain, built.parked) == "exclusive" and _entry(plain, built.model) == "shared",
		"%s|%s|%s|%s" % [_entry(plain, built.cell_a), _entry(plain, built.pilot), _entry(plain, built.worker), _entry(plain, built.parked)])
	var refused: Array = (plain.multimesh.refused as Array).filter(func(entry: Dictionary) -> bool:
		return entry.reason == "multimesh_population_native")
	check("off: three native people batches are refused as before", refused.size() == 3, str(refused.size()))
	var plan := _plan(field, true)
	check("whole: the cue cells are traced beside the cues", _entry(plan, built.cell_a) == "exclusive whole_field"
		and _entry(plan, built.cell_b) == "exclusive whole_field", "%s|%s" % [_entry(plan, built.cell_a), _entry(plan, built.cell_b)])
	check("whole: the shelter whose hull a cue replaces is traced, the one whose hull shows is not",
		_entry(plan, built.shelter) == "exclusive whole_field" and _entry(plan, built.hulled) == "exclusive",
		"%s|%s" % [_entry(plan, built.shelter), _entry(plan, built.hulled)])
	for person: String in ["pilot", "seated", "standing"]:
		check("whole: the native %s batch joins as traced-only people for the cues-shown state" % person,
			_entry(plan, built[person]) == "exclusive traced_only auto_only whole_field", _entry(plan, built[person]))
	check("whole: the worker, the shared station and the decal-cued parked batch", _entry(plan, built.worker) == "traced_only"
		and _entry(plan, built.model) == "shared" and _entry(plan, built.parked) == "exclusive whole_field",
		"%s|%s|%s" % [_entry(plan, built.worker), _entry(plan, built.model), _entry(plan, built.parked)])
	var cues := {}
	for people_source: Dictionary in plan.people_sources:
		cues[(people_source.source as Node).name] = [people_source.nodes, people_source.batches]
	check("whole: each people cue lists its meshes and the people it may draw", cues.size() == 2
		and cues.get(&"cell_0_0") == [[built.cell_a], [built.pilot, built.seated]]
		and cues.get(&"cell_0_1") == [[built.cell_b], [built.standing]], str(cues))
	check("whole: the plan counts what it decided", plan.whole_field == {"nodes": 3, "batches": 4, "people_cues": 2,
		"people_cues_kept": 0}, str(plan.whole_field))
	check("whole: the shared sources are those of before", plan.sources == plain.sources)
	_leave(built)


## What keeps a cue: an untraceable person it draws, a person out of the plan, a missing coverage API.
func _test_plan_refusals() -> void:
	var built := _field()
	await _enter(built)
	var field: Node3D = built.field
	(built.seated as Node3D).visible = false # drawn into the cue at field load, not traceable now
	var plan := _plan(field, true)
	check("refusal: a cue with an untraced person keeps its cue: its mesh and its other people stay gated",
		_entry(plan, built.cell_a) == "exclusive" and _entry(plan, built.pilot) == "exclusive traced_only auto_only"
		and _entry(plan, built.seated) == "", "%s|%s|%s" % [_entry(plan, built.cell_a), _entry(plan, built.pilot), _entry(plan, built.seated)])
	check("refusal: the other cue is unaffected", _entry(plan, built.cell_b) == "exclusive whole_field"
		and _entry(plan, built.standing) == "exclusive traced_only auto_only whole_field"
		and plan.whole_field.people_cues == 1 and plan.whole_field.people_cues_kept == 1, str(plan.whole_field))
	(built.seated as Node3D).visible = true
	# A person that two cues may draw ties them: one cue kept keeps the other.
	(built.manager.projectors[2] as FakeProjector).bounds = AABB(Vector3(-3, -1.5, -40), Vector3(6, 3, 46))
	(built.seated as Node3D).visible = false
	plan = _plan(field, true)
	check("refusal: a person two cues may draw ties them together", _entry(plan, built.cell_a) == "exclusive"
		and _entry(plan, built.cell_b) == "exclusive" and plan.whole_field.people_cues == 0, str(plan.whole_field))
	(built.seated as Node3D).visible = true
	(built.manager.projectors[2] as FakeProjector).bounds = AABB(Vector3(-3, -1.5, -3), Vector3(6, 3, 6))
	# The reach: a person beyond it leaves the plan and its cue stays.
	var near := StaticCasters.prepare(StaticCasters.collect(field, true, true, true), Vector3(20, 0, -70), 100.0, true)
	check("refusal: a person beyond the reach keeps its cue", _entry(near, built.standing) == "" and _entry(near, built.cell_b) != "exclusive whole_field"
		and _entry(near, built.cell_a) == "exclusive whole_field", "%s|%s|%s" % [_entry(near, built.standing), _entry(near, built.cell_b), _entry(near, built.cell_a)])
	StaticCasters.coverage_api = false
	plan = _plan(field, true)
	check("refusal: without coverage marks no people cue is traced and the native people stay refused",
		_entry(plan, built.cell_a) == "exclusive" and _entry(plan, built.pilot) == "" and (plan.people_sources as Array).is_empty()
		and _entry(plan, built.shelter) == "exclusive whole_field", "%s|%s" % [_entry(plan, built.cell_a), _entry(plan, built.pilot)])
	StaticCasters.coverage_api = true
	_leave(built)


func _harness(built: Dictionary, whole: bool, controller: FakeEngine = null) -> Dictionary:
	var camera := Camera3D.new()
	root.add_child(camera)
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	ShadowSettings.apply_sun(sun, true)
	if controller == null:
		controller = FakeEngine.new()
	root.add_child(controller)
	controller.caster_scene = "engine"
	controller.set("_model", built.aircraft)
	controller.set("_camera", camera)
	controller.set("_sun", sun)
	controller.integrated = true
	controller._lamp_api = true
	controller._ambient_api = true
	controller.world_casters = true
	controller.world_root = built.field
	controller.trace_whole_field = whole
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


func _marked(controller: FakeEngine, nodes: Array) -> Array:
	return nodes.filter(func(node: Variant) -> bool: return controller.marks.has((node as GeometryInstance3D).get_instance())) \
		.map(func(node: Variant) -> String: return str((node as Node).name))


func _names(nodes: Array) -> Array:
	return nodes.map(func(node: Variant) -> String: return str((node as Node).name))


## The marks under each cue state, the cue confirmation, and the ways back: yield, hand-back, retire.
func _test_marks_and_cues() -> void:
	var built := _field()
	await _enter(built)
	var harness := _harness(built, true)
	var controller: FakeEngine = harness.controller
	var manager: FakeManager = built.manager
	var policy: FakePolicy = built.policy
	var gated: Array = [built.cell_a, built.cell_b, built.shelter, built.hulled, built.pilot, built.seated, built.standing,
		built.parked]
	var tracked: Array = gated + [built.model, built.worker, built.fuselage]
	var casts := tracked.map(func(node: Variant) -> int: return (node as GeometryInstance3D).cast_shadow)
	_frames(controller, 4)
	check("marks: active with the engine's ownership", controller.state == Controller.State.ACTIVE and controller._engine_ownership)
	check("marks: under the shown cues everything but the hulled shelter is marked", _marked(controller, gated)
		== _names([built.cell_a, built.cell_b, built.shelter, built.pilot, built.seated, built.standing, built.parked]),
		str(_marked(controller, gated)))
	check("marks: no cue hides before the engine confirms", manager.suppressed.is_empty() and not controller.owns_static())
	var described: Dictionary = controller.describe()["static"]
	check("marks: describe() reports the whole field", described.whole_field == {"requested": true, "live": true, "nodes": 3,
		"batches": 4, "people_cues": 2, "people_cues_hidden": 0, "people_cues_kept": 0}, str(described.whole_field))
	# The first cue's meshes and one of its two people traced: the cue stays.
	for node: Variant in [built.fuselage, built.model, built.cell_a, built.pilot, built.cell_b, built.standing]:
		controller.traced[(node as GeometryInstance3D).get_instance()] = true
	_frames(controller, 120)
	check("cues: a cue hides once its meshes and all its people are traced; one with an untraced person stays",
		manager.suppressed.has(built.cell_b) and manager.suppressed.has(built.station) and not manager.suppressed.has(built.cell_a),
		str(_names(manager.suppressed)))
	controller.traced[(built.seated as GeometryInstance3D).get_instance()] = true
	_frames(controller, 120)
	check("cues: with the last person traced the first cue hides too", manager.suppressed.has(built.cell_a)
		and controller.owns_static(), str(_names(manager.suppressed)))
	check("cues: describe() counts the hidden people cues", int(controller.describe()["static"].whole_field.people_cues_hidden) == 2)
	controller.traced.erase((built.pilot as GeometryInstance3D).get_instance())
	_frames(controller, 40)
	check("cues: an untraced person shows its cue again", not manager.suppressed.has(built.cell_a) and manager.suppressed.has(built.cell_b),
		str(_names(manager.suppressed)))
	controller.traced[(built.pilot as GeometryInstance3D).get_instance()] = true
	# The projected cues off (the Native technique): the old exclusive rule; the native people cast in the shadow maps.
	policy.cues_shown = false
	_frames(controller, 1)
	check("native: the exclusive meshes and the parked batch are marked, the policy's people are not", _marked(controller, gated)
		== _names([built.cell_a, built.cell_b, built.shelter, built.hulled, built.parked]), str(_marked(controller, gated)))
	policy.cues_shown = true
	_frames(controller, 1)
	check("auto again: the whole-field marks are back and the hulled shelter is unmarked", _marked(controller, gated)
		== _names([built.cell_a, built.cell_b, built.shelter, built.pilot, built.seated, built.standing, built.parked]),
		str(_marked(controller, gated)))
	# The field policy's hand-over and the magnifier's yield: the cues come back at once.
	_frames(controller, 120)
	check("cues: hidden again after a new confirmation", manager.suppressed.has(built.cell_a) and manager.suppressed.has(built.cell_b))
	controller.yield_world_casters()
	check("yield of the world: every cue shows", manager.suppressed.is_empty())
	controller.resume_world_casters()
	check("resume of the world: no cue hides before a new confirmation", manager.suppressed.is_empty())
	var settled_after := -1
	for frame in 120:
		_frames(controller, 1)
		if controller.cues_settled() and settled_after < 0:
			settled_after = frame + 1
	check("cues: confirmed again", manager.suppressed.has(built.cell_a))
	# VQ-RT-S7: the burst asks each source once per frame, so the hand-over takes about max(6, nodes) frames, not
	# that many rounds of every source.
	check("cues: the hand-over settles within 40 frames", settled_after >= Controller.TRACED_CONFIRM and settled_after <= 40,
		str(settled_after))
	controller.yield_ownership()
	check("yield: every cue shows and every mark is released", manager.suppressed.is_empty() and controller.marks.is_empty())
	controller.resume()
	_frames(controller, 4)
	check("resume: marked again, the cues still shown", controller.marks.has((built.cell_a as GeometryInstance3D).get_instance())
		and controller.marks.has((built.pilot as GeometryInstance3D).get_instance()) and manager.suppressed.is_empty())
	_frames(controller, 120)
	check("resume: the cues hide after confirmation", manager.suppressed.has(built.cell_a) and manager.suppressed.has(built.cell_b))
	# The batches are handed back (an engine that dropped items, a changed batch): people cues show for good and their
	# meshes return to the old rule.
	controller._drop_batches("items_changed")
	check("hand-back: the people cues show at once, the plain cue stays hidden", not manager.suppressed.has(built.cell_a)
		and not manager.suppressed.has(built.cell_b) and manager.suppressed.has(built.station), str(_names(manager.suppressed)))
	_frames(controller, 2)
	check("hand-back: the cue cells are unmarked with the next frame, the shelter stays", _marked(controller, gated)
		== _names([built.shelter]), str(_marked(controller, gated)))
	_frames(controller, 120)
	check("hand-back: the people cues never hide again", not manager.suppressed.has(built.cell_a) and not manager.suppressed.has(built.cell_b))
	controller.retire()
	check("retire: every cue shows, no mark is left", manager.suppressed.is_empty() and controller.marks.is_empty())
	check("no cast setting was written and none is saved", tracked.map(func(node: Variant) -> int:
		return (node as GeometryInstance3D).cast_shadow) == casts and not tracked.any(func(node: Variant) -> bool:
			return (node as Node).has_meta(Controller.PRIOR_CAST_META)))
	_leave(built, harness)


## With the switch off the engine route is that of before: exclusive entries only while the cues are off.
func _test_switch_off() -> void:
	var built := _field()
	await _enter(built)
	var harness := _harness(built, false)
	var controller: FakeEngine = harness.controller
	var manager: FakeManager = built.manager
	var gated: Array = [built.cell_a, built.cell_b, built.shelter, built.hulled, built.pilot, built.seated, built.standing,
		built.parked]
	_frames(controller, 4)
	check("off: no exclusive caster is marked while the cues are shown", _marked(controller, gated).is_empty(), str(_marked(controller, gated)))
	check("off: the policy's people are not in the plan", controller._static_batches.all(func(entry: Dictionary) -> bool:
		return (entry.node as WeakRef).get_ref() not in [built.pilot, built.seated, built.standing]))
	for node: Variant in [built.fuselage, built.model, built.cell_a, built.cell_b]:
		controller.traced[(node as GeometryInstance3D).get_instance()] = true
	_frames(controller, 120)
	check("off: only the plain source's cue hides", manager.suppressed == [built.station], str(_names(manager.suppressed)))
	(built.policy as FakePolicy).cues_shown = false
	_frames(controller, 1)
	check("off: with the cues off the exclusive ones are marked as before", _marked(controller, gated)
		== _names([built.cell_a, built.cell_b, built.shelter, built.hulled, built.parked]), str(_marked(controller, gated)))
	check("off: describe() says so", controller.describe()["static"].whole_field.live == false
		and controller.describe()["static"].whole_field.requested == false)
	controller.retire()
	_leave(built, harness)


## Requested on an engine without the shadow ownership of patch 0011: not live, the plan of before.
func _test_without_ownership() -> void:
	var built := _field()
	await _enter(built)
	var controller := FakeEngine.new()
	controller.methods.erase(&"openrc_rt_set_engine_shadow_ownership")
	controller.methods.erase(&"openrc_rt_instance_is_traced")
	var harness := _harness(built, true, controller)
	check("no ownership: the whole field is requested and not live", not controller._engine_ownership
		and controller.describe()["static"].whole_field == {"requested": true, "live": false, "nodes": 0, "batches": 0,
			"people_cues": 0, "people_cues_hidden": 0, "people_cues_kept": 0}, str(controller.describe()["static"].whole_field))
	check("no ownership: the policy's people are not in the plan", controller._static_batches.all(func(entry: Dictionary) -> bool:
		return (entry.node as WeakRef).get_ref() not in [built.pilot, built.seated, built.standing]))
	controller.retire()
	_leave(built, harness)
