extends SceneTree
## VQ-RT-S9: the windsock's sock and the flags cast through rigid motion proxies (render/ray_tracing/motion_proxies.gd)
## in the Full mode's engine scene. The module alone: pieces follow the windsock's centreline and the flag's cloth grid,
## cost nothing when the cloth did not change, allocate nothing per frame and are freed. In the controller with a fake
## lane engine: the windsock's support and basket join the plan, its proxies join its cue source, the soft cue hides only
## once all are traced and shows again on one untraced answer, the flag's proxies are always marked, nothing is built on
## the script route or without the whole field, and retire frees everything. Headless, no GPU.

const ShaderClock := preload("res://render/shader_clock.gd")
const Controller := preload("res://render/ray_tracing/controller.gd")
const EngineScene := preload("res://render/ray_tracing/engine_scene.gd")
const StaticCasters := preload("res://render/ray_tracing/static_casters.gd")
const MotionProxies := preload("res://render/ray_tracing/motion_proxies.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const Windsock := preload("res://render/windsock.gd")
const FlagShader := preload("res://render/flag.gdshader")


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
	var trace_all := false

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
				return (trace_all or traced.get(arguments[0], false)) and marks.has(arguments[0])
		return null

	func _engine_status() -> Dictionary:
		var status := engine_status.duplicate()
		status.enabled = true
		status.active = true
		status.instances = marks.size()
		return status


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


## A flag as far as the proxies read it: a MeshInstance3D with the flag's wind method and cloth grid uniform.
class FakeFlag extends MeshInstance3D:
	func advance_wind(_time_s: float, _wind_ned: Array) -> void:
		pass


var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ShaderClock.register()
	ShadowSettings.apply({"shadow_technique": "auto"})
	StaticCasters.coverage_api = true
	await _test_module()
	await _test_controller()
	await _test_routes_without_proxies()
	StaticCasters.coverage_api = null
	Controller._claim = null
	ShadowSettings.apply({})
	print("RT motion proxies: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)


func check(label: String, ok: bool, detail: String = "") -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label, (" " + detail) if detail != "" else "")


func _grid(length_m: float, height_m: float, sway: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for row in MotionProxies.FLAG_ROWS:
		for column in MotionProxies.FLAG_COLUMNS:
			var u := float(column) / float(MotionProxies.FLAG_COLUMNS - 1)
			points.append(Vector3(length_m * u, -height_m * float(row) / float(MotionProxies.FLAG_ROWS - 1), sway * u * u))
	return points


## A field with a real windsock (windsock.gd) and a flag on a mast, both listed as wind cues; with the projected cue
## manager and field policy the collector and the controller read.
func _field() -> Dictionary:
	var field := Node3D.new()
	field.name = "Field"
	var policy := FakePolicy.new()
	policy.name = "Policy"
	field.set_meta(StaticCasters.POLICY_META, policy)
	var manager := FakeManager.new()
	manager.name = StaticCasters.MANAGER
	field.add_child(manager)
	var sock := Windsock.build({"id": "windsock", "north": 10.0, "east": 5.0, "length": 1.6, "pole_height": 3.6,
		"throat_diameter": 0.4, "tail_diameter": 0.2})
	field.add_child(sock)
	var projector := FakeProjector.new()
	projector.source = sock
	projector.set_meta("population_triangles", 0)
	manager.add_child(projector)
	manager.projectors.append(projector)
	var flag := FakeFlag.new()
	flag.name = "flag_1"
	flag.mesh = QuadMesh.new()
	var material := ShaderMaterial.new()
	material.shader = FlagShader
	material.set_shader_parameter(&"cloth_points", _grid(1.5, 0.9, 0.0))
	flag.material_override = material
	flag.position = Vector3(-8.0, 7.0, -12.0)
	flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	field.add_child(flag)
	field.set_meta("wind_cues", [sock, flag])
	policy.natives = [sock.get_node("Support"), sock.get_node("Basket"), sock.get_node("Fabric")]
	var aircraft := Node3D.new()
	aircraft.name = "Aircraft"
	var fuselage := MeshInstance3D.new()
	fuselage.name = "Fuselage"
	fuselage.mesh = BoxMesh.new()
	aircraft.add_child(fuselage)
	return {"field": field, "policy": policy, "manager": manager, "sock": sock, "flag": flag, "material": material,
		"aircraft": aircraft, "fuselage": fuselage}


func _enter(built: Dictionary) -> void:
	root.add_child(built.field)
	root.add_child(built.policy)
	root.add_child(built.aircraft)
	Windsock.reset(built.sock, 0.0, [0.0, 0.0, 0.0])
	await process_frame


func _leave(built: Dictionary, harness: Dictionary = {}) -> void:
	for key: String in ["controller", "camera", "sun"]:
		if harness.has(key) and is_instance_valid(harness[key]):
			(harness[key] as Node).free()
	for key: String in ["aircraft", "field", "policy"]:
		if is_instance_valid(built[key]):
			(built[key] as Node).free()
	Controller._claim = null
	await process_frame


func _test_module() -> void:
	var built := _field()
	await _enter(built)
	var owner := Node.new()
	root.add_child(owner)
	var proxies := MotionProxies.new()
	var count: int = proxies.build(built.field, owner)
	var flag_pieces := (MotionProxies.FLAG_STRIP_COLUMNS.size() - 1) * (MotionProxies.FLAG_BAND_ROWS.size() - 1)
	check("module: one windsock and one flag, with their pieces", count == MotionProxies.WINDSOCK_SEGMENTS + flag_pieces
		and proxies.windsocks.size() == 1 and proxies.flags.size() == 1, str(proxies.describe()))
	var holder: Node3D = proxies.holder
	check("module: the pieces live under the owner's holder, never under a cue", holder.get_parent() == owner
		and not built.sock.is_ancestor_of(holder) and not built.flag.is_ancestor_of(holder))
	var pieces: Array[MeshInstance3D] = proxies.nodes()
	check("module: every piece casts shadows only", pieces.all(func(piece: MeshInstance3D) -> bool:
		return piece.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and piece.mesh != null))
	check("module: an unmarked piece stays hidden, so it never reaches the shadow maps", pieces.all(
		func(piece: MeshInstance3D) -> bool: return not piece.visible))
	MotionProxies.set_marked(pieces[0], true)
	check("module: a marked piece of a drawn cloth shows", pieces[0].visible)
	MotionProxies.set_marked(pieces[0], false)
	check("module: unmarked again it hides", not pieces[0].visible)
	# The first sock segment starts at the drawn throat.
	var chain: PackedVector3Array = (built.sock.get_node("Fabric") as Node).get_meta("centreline")
	var sock_pieces: Array[MeshInstance3D] = proxies.windsock_pieces(built.sock)
	var throat: Vector3 = (built.sock as Node3D).global_transform * chain[0]
	check("module: the first sock segment starts at the drawn throat",
		sock_pieces[0].global_position.distance_to(throat) < 1.0e-3, "%s vs %s" % [sock_pieces[0].global_position, throat])
	check("module: an unchanged cloth costs nothing", not proxies.update())
	var displacement := Vector3(5, -0.5, -1)
	var flag_origin: Vector3 = proxies.flags[0].pieces[0].global_position
	built.field.position += displacement
	check("module: a world move updates both unchanged cloth shapes", proxies.update()
		and sock_pieces[0].global_position.is_equal_approx(throat + displacement)
		and proxies.flags[0].pieces[0].global_position.is_equal_approx(flag_origin + displacement))
	built.field.position -= displacement
	check("module: a world move back restores the throat", proxies.update() and sock_pieces[0].global_position.is_equal_approx(throat))
	var before := sock_pieces[sock_pieces.size() - 1].global_transform
	for step in 240:
		Windsock.update(built.sock, float(step) / 60.0, [0.0, 6.0, 0.0])
	check("module: a new wind moves the sock's pieces", proxies.update()
		and not sock_pieces[sock_pieces.size() - 1].global_transform.is_equal_approx(before))
	var flag_record: Dictionary = proxies.flags[0]
	var flag_piece: MeshInstance3D = (flag_record.pieces as Array)[0]
	var flag_before := flag_piece.global_transform
	(built.material as ShaderMaterial).set_shader_parameter(&"cloth_points", _grid(1.5, 0.9, 0.4))
	check("module: a new cloth grid moves the flag's pieces", proxies.update()
		and not flag_piece.global_transform.is_equal_approx(flag_before))
	var grid := _grid(1.5, 0.9, 0.4)
	var centre: Vector3 = (grid[0] + grid[2] + grid[18] + grid[20]) * 0.25
	check("module: a flag piece sits at its grid patch's centre",
		flag_piece.global_position.distance_to((built.flag as Node3D).global_transform * centre) < 1.0e-4)
	proxies.audit = func(_method: StringName, _args: Array) -> Variant: return null
	var held := flag_piece.global_transform
	proxies.update(true)
	check("module: an absent native prediction cannot displace a piece",
		proxies.describe().cloth_audit.errors == 2 and held == flag_piece.global_transform)
	proxies.audit = RenderingServer.callv if RenderingServer.has_method(MotionProxies.PLAN_CLOTH) else Callable()
	proxies.update(true)
	# Drain renderer work from fixture construction before counting objects.
	if RenderingServer.get_rendering_device() != null:
		await RenderingServer.frame_post_draw
		RenderingServer.force_sync()
	var children := holder.get_child_count()
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	for step in 120:
		Windsock.update(built.sock, 4.0 + float(step) / 60.0, [0.0, 3.0 + float(step % 7), 1.0])
		proxies.update()
	check("module: per-frame updates create no node or object", holder.get_child_count() == children
		and Performance.get_monitor(Performance.OBJECT_COUNT) <= objects,
		"%d objects before, %d after" % [objects, Performance.get_monitor(Performance.OBJECT_COUNT)])
	if proxies.audit.is_valid():
		var compared: Dictionary = proxies.describe().cloth_audit
		check("native world transforms match every changing piece", compared.errors == 2 and compared.pieces >= 720, str(compared))
		print("E2a cloth ",compared)
	built.flag.visible = false
	proxies.update()
	check("module: a hidden flag hides its pieces", not flag_piece.visible)
	built.flag.visible = true
	var filtered := MotionProxies.new()
	check("module: a windsock outside the filter gets no pieces", filtered.build(built.field, owner, []) == flag_pieces
		and filtered.windsocks.is_empty())
	_test_flag_batches(filtered, built)
	filtered.free_all()
	proxies.free_all()
	await process_frame
	check("module: free_all frees the holder and forgets every piece", not is_instance_valid(holder)
		and proxies.nodes().is_empty() and proxies.holder == null)
	owner.free()
	await _leave(built)


func _test_flag_batches(proxies: RefCounted, built: Dictionary) -> void:
	var pieces: Array[MeshInstance3D] = proxies.nodes()
	var first := pieces[0].global_transform
	var incomplete := [Transform3D.IDENTITY]
	var invalid := []
	invalid.resize(pieces.size())
	invalid.fill(Transform3D.IDENTITY)
	invalid[-1] = Transform3D(Basis.IDENTITY, Vector3(NAN, 0, 0))
	check("flag: malformed final transform changes no piece",
		not MotionProxies._apply_flag_batch(invalid, pieces) and pieces[0].global_transform == first)
	proxies.native_flag = func(_method: StringName, _args: Array) -> Variant: return incomplete
	var material := built.material as ShaderMaterial
	material.set_shader_parameter(&"cloth_points", _grid(1.5, 0.9, -0.2))
	proxies.update()
	var current := pieces[0].global_transform
	check("flag: partial upload falls back on the new grid", current != first
		and proxies.describe().flag_provider == {"batches": 0, "fallbacks": 1})
	proxies.native_flag = Callable()
	proxies.update(true)
	check("flag: current pose survives handback", pieces[0].global_transform == current)
	if not RenderingServer.has_method(MotionProxies.PLAN_CLOTH):
		return
	var mismatch := 0
	var start := 0
	var usec := [0, 0]
	for step in 256:
		var phase := float(step) * 0.05
		material.set_shader_parameter(&"cloth_points", _grid(1.5, 0.9, sin(phase) * 0.5))
		built.flag.rotation.y = phase
		var poses: Array[Transform3D] = []
		for arm in 2:
			var native := (step + arm) % 2
			proxies.native_flag = RenderingServer.callv if native else Callable()
			start = Time.get_ticks_usec()
			proxies.update(true)
			usec[native] += Time.get_ticks_usec() - start
			for i in pieces.size():
				if arm == 0:
					poses.append(pieces[i].global_transform)
				elif pieces[i].global_transform != poses[i]:
					mismatch += 1
	proxies.native_flag = RenderingServer.callv
	check("flag: every world transform matches exactly", mismatch == 0, str(mismatch))
	check("flag: no repeated upload for an unchanged grid", not proxies.update()
		and proxies.describe().flag_provider == {"batches": 256, "fallbacks": 1})
	print("E2b flag ", proxies.describe().flag_provider, " differing=", mismatch, " script/native usec=", usec)


func _harness(built: Dictionary, whole: bool, scene := "engine") -> Dictionary:
	var camera := Camera3D.new()
	root.add_child(camera)
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	ShadowSettings.apply_sun(sun, true)
	var controller := FakeEngine.new()
	root.add_child(controller)
	controller.caster_scene = scene
	controller.set("_model", built.aircraft)
	controller.set("_camera", camera)
	controller.set("_sun", sun)
	controller.integrated = true
	controller._lamp_api = true
	controller._ambient_api = true
	controller.world_casters = true
	controller.world_root = built.field
	controller.trace_whole_field = whole
	controller._resolve_caster_scene()
	controller._prepare_static()
	if scene == "engine":
		var engine_scene := EngineScene.new()
		engine_scene.engine = Callable(controller, &"_engine")
		controller._engine_scene = engine_scene
		controller.state = Controller.State.BINDING
		controller._bound = true
	return {"controller": controller, "camera": camera, "sun": sun}


func _frames(controller: Node, count: int) -> void:
	for _frame in count:
		controller.call("_pre_draw")


func _instance(node: Node) -> RID:
	return (node as GeometryInstance3D).get_instance()


func _test_controller() -> void:
	var built := _field()
	await _enter(built)
	var harness := _harness(built, true)
	var controller: FakeEngine = harness.controller
	var manager: FakeManager = built.manager
	var support: MeshInstance3D = built.sock.get_node("Support")
	var basket: MeshInstance3D = built.sock.get_node("Basket")
	var proxies: RefCounted = controller.get("_motion_proxies")
	check("controller: the Full whole field builds the proxies", proxies != null and proxies.windsocks.size() == 1
		and proxies.flags.size() == 1)
	var sock_pieces: Array[MeshInstance3D] = proxies.windsock_pieces(built.sock) if proxies != null else []
	var flag_pieces: Array = (proxies.flags[0].pieces as Array) if proxies != null else []
	var source_nodes: Array = []
	for state_entry: Dictionary in controller.get("_source_states"):
		if (state_entry.source as WeakRef).get_ref() == built.sock:
			source_nodes = (state_entry.nodes as Array).map(func(reference: WeakRef) -> Object: return reference.get_ref())
	check("controller: the windsock's cue source is its support, basket and sock proxies",
		source_nodes.size() == 2 + sock_pieces.size() and source_nodes.has(support) and source_nodes.has(basket)
		and sock_pieces.all(func(piece: MeshInstance3D) -> bool: return source_nodes.has(piece)), str(source_nodes.size()))
	_frames(controller, 4)
	check("controller: active with the engine's ownership", controller.state == Controller.State.ACTIVE
		and controller._engine_ownership)
	check("controller: support, basket, sock and flag proxies are marked under the shown cues",
		controller.marks.has(_instance(support)) and controller.marks.has(_instance(basket))
		and sock_pieces.all(func(piece: MeshInstance3D) -> bool: return controller.marks.has(piece.get_instance()))
		and flag_pieces.all(func(piece: Variant) -> bool: return controller.marks.has(_instance(piece))))
	check("controller: the marked proxies are visible", sock_pieces.all(func(piece: MeshInstance3D) -> bool: return piece.visible)
		and flag_pieces.all(func(piece: Variant) -> bool: return (piece as Node3D).visible))
	# The hardware traced, the sock not yet: the soft cue stays.
	controller.traced[_instance(built.fuselage)] = true
	controller.traced[_instance(support)] = true
	controller.traced[_instance(basket)] = true
	_frames(controller, 60)
	check("cue: it stays while the sock's proxies are not traced", not manager.suppressed.has(built.sock))
	for piece: MeshInstance3D in sock_pieces:
		controller.traced[piece.get_instance()] = true
	_frames(controller, 60)
	check("cue: it hides once the support, basket and sock proxies are all traced", manager.suppressed.has(built.sock))
	controller.traced.erase(sock_pieces[2].get_instance())
	_frames(controller, 20)
	check("cue: one untraced sock proxy shows it again", not manager.suppressed.has(built.sock))
	controller.traced[sock_pieces[2].get_instance()] = true
	# Wind turns the basket and swings the sock: the static world is not dropped for that.
	for step in 240:
		Windsock.update(built.sock, float(step) / 60.0, [0.0, 7.0, 0.0])
		if step % 60 == 0:
			_frames(controller, 1)
	controller.set("_static_check_due_ms", 0)
	_frames(controller, 2)
	check("wind: the turning basket and moving proxies keep the static world", str(controller.get("_static_dropped")).is_empty()
		and not (controller.get("_static_nodes") as Array).is_empty(), str(controller.get("_static_dropped")))
	check("describe: motion proxies are reported", controller.describe().motion_proxies.windsocks == 1
		and int(controller.describe().motion_proxies.segments) == sock_pieces.size() + flag_pieces.size())
	# The Native technique (cues off): the sock casts natively, so its proxies are unmarked; the flag's stay.
	built.policy.cues_shown = false
	_frames(controller, 1)
	check("native: the sock's proxies are unmarked, the hardware and the flag's proxies stay",
		sock_pieces.all(func(piece: MeshInstance3D) -> bool: return not controller.marks.has(piece.get_instance()))
		and controller.marks.has(_instance(support))
		and flag_pieces.all(func(piece: Variant) -> bool: return controller.marks.has(_instance(piece))))
	check("native: the unmarked sock proxies are hidden (the sock casts natively)", sock_pieces.all(
		func(piece: MeshInstance3D) -> bool: return not piece.visible))
	var before_queries := int(controller.get("_traced_queries"))
	_frames(controller, 24)
	check("native: only aircraft ownership is queried while field projections are disabled",
		int(controller.get("_traced_queries")) - before_queries == 24 and controller.owns_aircraft())
	check("native: capture does not wait for disabled field cues", controller.cues_settled())
	built.policy.cues_shown = true
	_frames(controller, 1)
	check("handback: the projected cue needs fresh confirmation",
		not controller.cues_settled() and not manager.suppressed.has(built.sock))
	_frames(controller, 60)
	check("handback: fresh answers restore cue suppression", manager.suppressed.has(built.sock))
	controller.yield_ownership()
	check("yield: every mark is released and the cue shows", controller.marks.is_empty() and not manager.suppressed.has(built.sock))
	check("yield: every proxy is hidden", (sock_pieces + flag_pieces).all(func(piece: Variant) -> bool:
		return not (piece as Node3D).visible))
	controller.resume()
	_frames(controller, 4)
	check("resume: the proxies are marked again", sock_pieces.all(func(piece: MeshInstance3D) -> bool:
		return controller.marks.has(piece.get_instance())))
	var holder: Node3D = proxies.holder
	controller.retire()
	await process_frame
	check("retire: no mark left, the proxies freed", controller.marks.is_empty() and not is_instance_valid(holder)
		and controller.get("_motion_proxies") == null)
	await _leave(built, harness)


func _test_routes_without_proxies() -> void:
	for variant: String in ["script", "no_whole_field"]:
		var built := _field()
		await _enter(built)
		var harness := _harness(built, variant != "no_whole_field", "script" if variant == "script" else "engine")
		var controller: FakeEngine = harness.controller
		check("%s: no motion proxy is built" % variant, controller.get("_motion_proxies") == null
			and controller.find_children(MotionProxies.HOLDER_NAME, "", true, false).is_empty())
		var plan: Dictionary = controller.get("_static_plan")
		var sock_entries := (plan.get("nodes", []) as Array).filter(func(entry: Dictionary) -> bool:
			return MotionProxies.moves_with_wind(entry.node))
		check("%s: the windsock keeps today's refusal" % variant, sock_entries.is_empty())
		await _leave(built, harness)
