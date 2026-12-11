extends SceneTree
## VQ-RT-S5: static world casters for the ray-traced scene. Headless and deterministic; no GPU. Covers admission,
## the world-space merge, chunking, sphere reduction, the registry's static instances and the ownership hand-over
## with the field shadow policy (render/shadow_field_policy.gd) and the projected field cues.

const StaticCasters := preload("res://render/ray_tracing/static_casters.gd")
const Registry := preload("res://render/ray_tracing/scene_registry.gd")
const Controller := preload("res://render/ray_tracing/controller.gd")
const SceneGeometry := preload("res://render/ray_tracing/scene_geometry.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const FieldShadows := preload("res://render/field_projected_shadows.gd")
const FieldPolicy := preload("res://render/shadow_field_policy.gd")
const Spec := preload("res://spec.gd")

## The controller with the GPU calls replaced: the engine status confirms every scene and the render-thread commit only
## counts, so `_pre_draw` runs the real state machine headless. This subclass is the only test seam.
class FakeController extends "res://render/ray_tracing/controller.gd":
	var commits := 0

	func _engine(_method: StringName, _arguments: Array = []) -> Variant:
		return null

	func _engine_status() -> Dictionary:
		return {"enabled": true, "active": true}

	func _commit_frame(_registry_arg: RefCounted, _frame: Dictionary, _instances: Variant = null,
			_frame_spheres: Variant = null) -> void:
		commits += 1


const OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const ON := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
const SHADOWS_ONLY := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_admission()
	await _test_collect()
	await _test_merge()
	_test_chunks()
	_test_spheres()
	_test_registry()
	await _test_ownership()
	await _test_state_machine()
	await _test_manager_replacement()
	await _test_staleness()
	await _test_freed_field()
	await _test_exclusive_only()
	await _test_policy_not_applied()
	ShadowSettings.apply({})
	print("RT static: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)


func check(label: String, ok: bool, detail: String = "") -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label, (" " + detail) if detail != "" else "")


## Element-wise equality, whatever the arrays' element types.
func _same(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if a[i] != b[i]:
			return false
	return true


func _box(node_name: String, material: Material = null, size := Vector3(2, 2, 2)) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	node.mesh = box
	return node


func _shader(code: String) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


## Two triangles of a unit quad in the XZ plane, lifted to y = 1.
func _quad_mesh(blended_second_surface: bool = false) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(0, 1, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if blended_second_surface:
		var glass := []
		glass.resize(Mesh.ARRAY_MAX)
		glass[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 2, 0), Vector3(1, 2, 0), Vector3(1, 2, 1)])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, glass)
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mesh.surface_set_material(1, material)
	return mesh


## Admission reason of a fresh box with `material`; the node is freed again.
func _reason(material: Material, require_cast: bool = true, setup := Callable()) -> String:
	var node := _box("probe", material)
	if setup.is_valid():
		setup.call(node)
	var reason := StaticCasters.admission_reason(node, require_cast)
	node.free()
	return reason


func _test_admission() -> void:
	check("opaque box is admitted", _reason(StandardMaterial3D.new()) == "")
	var blended_material := StandardMaterial3D.new()
	blended_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	check("alpha-blended box casts nothing and is refused", _reason(blended_material) == "blended")
	var scissor := StandardMaterial3D.new()
	scissor.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	check("alpha-scissor box stays with the shadow maps", _reason(scissor) == "alpha_tested")
	var hashed := StandardMaterial3D.new()
	hashed.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	check("alpha-hash box stays with the shadow maps", _reason(hashed) == "alpha_tested")
	var prepass := StandardMaterial3D.new()
	prepass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	check("depth pre-pass casts solid and is admitted", _reason(prepass) == "")
	var waving := _shader("shader_type spatial;\nglobal uniform float sim_clock;\nvoid vertex() {\n\tVERTEX.y += sin(sim_clock);\n}\n")
	check("vertex-displacing shader is refused", _reason(waving) == "vertex_displacement")
	var reading := _shader("shader_type spatial;\nvarying float h;\nvoid vertex() {\n\th = VERTEX.y;\n\tUV = VERTEX.xz / 2.0;\n}\n")
	check("a vertex() that only reads VERTEX is admitted", _reason(reading) == "")
	var commented := _shader("shader_type spatial;\nvoid vertex() {\n\t// VERTEX.y += 1.0;\n\t/* POSITION = vec4(0.0); */\n}\n")
	check("a commented-out write is not displacement", _reason(commented) == "")
	check("POSITION and whole-VERTEX writes count", StaticCasters.displaces_vertices("void vertex(){ POSITION = vec4(1.0); }")
		and StaticCasters.displaces_vertices("void vertex(){ VERTEX = VERTEX * 2.0; }")
		and StaticCasters.displaces_vertices("void vertex(){ VERTEX.xz *= 0.5; }")
		and not StaticCasters.displaces_vertices("void vertex(){ if (VERTEX == vec3(0.0)) { UV = vec2(0.0); } }"))
	# The tree shader moves its vertices only inside its #include file.
	var tree_shader := load("res://scenery/imported_tree_wind.gdshader") as Shader
	check("vertex writes inside #include files are found", StaticCasters.displaces_vertices(StaticCasters.shader_code(tree_shader))
		and not StaticCasters.displaces_vertices(tree_shader.code.replace("#include", "//")))
	check("a shader that writes ALPHA is blended", _reason(_shader("shader_type spatial;\nvoid fragment() { ALPHA = 0.5; }\n")) == "blended")
	var clipped := _shader("shader_type spatial;\nvoid fragment() { ALPHA = 0.5; ALPHA_SCISSOR_THRESHOLD = 0.5; }\n")
	check("an alpha-clipped shader stays with the shadow maps", _reason(clipped) == "alpha_tested")
	var switch_off := func(node: MeshInstance3D) -> void: node.cast_shadow = OFF
	check("cast_shadow Off is refused when casting is required", _reason(StandardMaterial3D.new(), true, switch_off) == "cast_shadow_off")
	check("a field-policy caster is judged by material only", _reason(StandardMaterial3D.new(), false, switch_off) == "")
	var unshaded := StandardMaterial3D.new()
	unshaded.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	check("unshaded lamps stay out", _reason(unshaded) == "unshaded")
	check("visibility-ranged meshes stay out", _reason(StandardMaterial3D.new(), true,
		func(node: MeshInstance3D) -> void: node.visibility_range_end = 50.0) == "visibility_range")
	check("hidden meshes stay out", _reason(StandardMaterial3D.new(), true,
		func(node: MeshInstance3D) -> void: node.visible = false) == "hidden")
	check("faded instances stay out", _reason(StandardMaterial3D.new(), true,
		func(node: MeshInstance3D) -> void: node.transparency = 0.3) == "transparency")
	var overlay := func(node: MeshInstance3D) -> void: node.material_overlay = StandardMaterial3D.new()
	check("overlays stay out", _reason(StandardMaterial3D.new(), true, overlay) == "material_overlay")
	var mixed := MeshInstance3D.new()
	mixed.mesh = _quad_mesh(true)
	check("a mesh with one blended surface is admitted", StaticCasters.admission_reason(mixed) == "")
	var arrays := StaticCasters.mesh_arrays(mixed, Transform3D.IDENTITY)
	check("the blended surface is dropped from the traced geometry", int(arrays.triangles) == 2
		and (arrays.vertices as PackedVector3Array).size() == 6)
	mixed.free()


func _test_collect() -> void:
	var field := Node3D.new()
	field.name = "Field"
	var scenery := Node3D.new()
	scenery.name = "Scenery"
	field.add_child(scenery)
	var prop := _box("Prop", StandardMaterial3D.new())
	scenery.add_child(prop)
	var off_cell := _box("cell_9_9", StandardMaterial3D.new())
	off_cell.cast_shadow = OFF
	scenery.add_child(off_cell)
	var batch := MultiMeshInstance3D.new()
	batch.name = "Benches"
	batch.multimesh = MultiMesh.new()
	scenery.add_child(batch)
	var animated := Node3D.new()
	animated.name = "Turbine"
	animated.add_child(AnimationPlayer.new())
	var blade := _box("Blade", StandardMaterial3D.new())
	animated.add_child(blade)
	scenery.add_child(animated)
	var sock := Node3D.new()
	sock.name = "Sock"
	sock.set_meta("windsock_motion", true)
	var pole := _box("Pole", StandardMaterial3D.new())
	sock.add_child(pole)
	scenery.add_child(sock)
	var flag := _box("Flag", StandardMaterial3D.new())
	scenery.add_child(flag)
	field.set_meta("wind_cues", [flag])
	var motion := Node3D.new()
	motion.name = "Motion"
	motion.add_child(_box("Arm", StandardMaterial3D.new()))
	scenery.add_child(motion)
	scenery.add_child(_box("shadows_0_0", StandardMaterial3D.new()))
	root.add_child(field)
	await process_frame
	var collected := StaticCasters.collect(field)
	var reasons := {}
	for entry: Dictionary in collected.refused:
		reasons[str(entry.path)] = str(entry.reason)
	check("a casting opaque prop under Scenery is a shared candidate", collected.candidates.size() == 1
		and collected.candidates[0].node == prop and int(collected.candidates[0].ownership) == StaticCasters.Ownership.SHARED,
		str(collected.candidates))
	check("a casting MultiMesh batch is refused as multimesh", reasons.get("Scenery/Benches", "") == "multimesh", str(reasons))
	check("Off cells are refused with their reason", reasons.get("Scenery/cell_9_9", "") == "cast_shadow_off", str(reasons))
	check("an animation player's subtree is refused", reasons.get("Scenery/Turbine/Blade", "") == "animated:animation_player", str(reasons))
	check("the windsock is refused", reasons.get("Scenery/Sock/Pole", "") == "animated:windsock", str(reasons))
	check("wind cues are refused", reasons.get("Scenery/Flag", "") == "animated:wind_cue", str(reasons))
	check("Motion and contact decals are never walked", not reasons.has("Scenery/Motion/Arm") and not reasons.has("Scenery/shadows_0_0"))
	batch.cast_shadow = OFF
	var again := StaticCasters.collect(field)
	var listed := false
	for entry: Dictionary in again.refused:
		listed = listed or entry.node == batch
	check("a MultiMesh that casts nothing is not listed", not listed)
	field.free()


func _test_merge() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var mesh := _quad_mesh()
	var a := MeshInstance3D.new()
	a.mesh = mesh
	a.position = Vector3(10, 0, 0)
	var b := MeshInstance3D.new()
	b.mesh = mesh
	b.transform = Transform3D(Basis(Vector3.UP, PI * 0.5).scaled(Vector3(2, 3, 2)), Vector3(5, 1, 4))
	holder.add_child(a)
	holder.add_child(b)
	await process_frame
	# Corner by corner: the quad's two triangles in get_faces() order are (0, 1, 2) and (0, 2, 3).
	var corners: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var local := PackedVector3Array([corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]])
	var arrays_b := StaticCasters.mesh_arrays(b, b.global_transform)
	var expected_b: PackedVector3Array = b.global_transform * local
	var match_b := (arrays_b.vertices as PackedVector3Array).size() == expected_b.size()
	for i in expected_b.size():
		match_b = match_b and (arrays_b.vertices[i] as Vector3).is_equal_approx(expected_b[i])
	check("a rotated, scaled instance is merged in world space", match_b and int(arrays_b.triangles) == 2,
		str(arrays_b.vertices) + " vs " + str(expected_b))
	var unit := StaticCasters.unit_arrays([a, b])
	var expected_a: PackedVector3Array = a.global_transform * local
	check("two instances merge into one triangle stream", int(unit.triangles) == 4
		and (unit.vertices as PackedVector3Array).slice(0, 6) == expected_a
		and (unit.bounds as AABB).has_point(expected_a[1]) and (unit.bounds as AABB).has_point(b.global_transform * corners[2]))
	var near := StaticCasters.prepare({"candidates": [
		{"node": a, "ownership": StaticCasters.Ownership.SHARED, "source": null},
		{"node": b, "ownership": StaticCasters.Ownership.SHARED, "source": null}], "refused": []})
	check("neighbouring instances in one grid cell share a chunk", near.chunks.size() == 1 and int(near.triangles) == 4
		and near.nodes.size() == 2, str(near.chunks.size()))
	if near.chunks.size() == 1:
		var geometry: Dictionary = near.chunks[0].geometry
		var floats: PackedFloat32Array = (geometry.positions as PackedByteArray).to_float32_array()
		var expected: PackedVector3Array = (a.global_transform * local) + expected_b
		var exact := floats.size() == expected.size() * 3
		# The plan orders objects nearest the origin first; compare as a set.
		for point in expected:
			var found := false
			for i in floats.size() / 3:
				found = found or Vector3(floats[i * 3], floats[i * 3 + 1], floats[i * 3 + 2]).is_equal_approx(point)
			exact = exact and found
		check("the chunk's validated stream holds both instances at their world positions", bool(geometry.ok) and exact)
	b.position = Vector3(100, 0, 0)
	var far := StaticCasters.prepare({"candidates": [
		{"node": a, "ownership": StaticCasters.Ownership.SHARED, "source": null},
		{"node": b, "ownership": StaticCasters.Ownership.SHARED, "source": null}], "refused": []})
	check("instances far apart get their own chunks", far.chunks.size() == 2 and int(far.triangles) == 4)
	var mixed := StaticCasters.prepare({"candidates": [
		{"node": a, "ownership": StaticCasters.Ownership.SHARED, "source": null},
		{"node": b, "ownership": StaticCasters.Ownership.EXCLUSIVE, "source": null}], "refused": []})
	var exclusive_flags := []
	for chunk: Dictionary in mixed.chunks:
		exclusive_flags.append(bool(chunk.exclusive))
	exclusive_flags.sort()
	check("shared and exclusive objects never share a chunk", exclusive_flags == [false, true]
		and mixed.spheres_shared.size() == 1 and mixed.spheres_all.size() == 2)
	b.position = Vector3(200, 0, 0)
	var candidates := [{"node": a, "ownership": StaticCasters.Ownership.SHARED, "source": null},
		{"node": b, "ownership": StaticCasters.Ownership.SHARED, "source": null}]
	var reach := StaticCasters.prepare({"candidates": candidates, "refused": []})
	var out_of_reach := false
	for entry: Dictionary in reach.refused:
		out_of_reach = out_of_reach or (entry.node == b and entry.reason == "out_of_reach")
	check("objects beyond the reach of the observer are refused", out_of_reach and reach.nodes.size() == 1
		and reach.error == "")
	var shifted := StaticCasters.prepare({"candidates": candidates, "refused": []}, Vector3(190, 0, 0))
	check("reach counts from the observer, not the world origin", shifted.nodes.size() == 1 and shifted.nodes[0].node == b)
	check("each admitted node keeps its baked transform", (shifted.nodes[0].transform as Transform3D) == b.global_transform)
	holder.free()


func _object(triangles: int, centre: Vector3, ownership := StaticCasters.Ownership.SHARED) -> Dictionary:
	return {"triangles": triangles, "bounds": AABB(centre - Vector3.ONE, Vector3.ONE * 2.0), "ownership": ownership}


func _test_chunks() -> void:
	var objects: Array[Dictionary] = [_object(100, Vector3(1, 0, 1)), _object(100, Vector3(3, 0, 2))]
	check("neighbours in one cell share a chunk", StaticCasters.plan_chunks(objects).chunks.size() == 1)
	objects = [_object(100, Vector3(1, 0, 1)), _object(100, Vector3(100, 0, 1))]
	check("objects 100 m apart are separate chunks", StaticCasters.plan_chunks(objects).chunks.size() == 2)
	objects = [_object(150_000, Vector3(1, 0, 1)), _object(150_000, Vector3(2, 0, 2))]
	var capped := StaticCasters.plan_chunks(objects)
	check("the per-chunk triangle cap splits a cell", capped.chunks.size() == 2 and capped.dropped.is_empty())
	objects = [_object(250_000, Vector3(1, 0, 1))]
	check("an object above the chunk cap is dropped with its reason",
		_same(StaticCasters.plan_chunks(objects).dropped, [{"index": 0, "reason": "object_over_chunk_limit"}]))
	objects = []
	for i in 7:
		objects.append(_object(190_000, Vector3(40.0 * (i + 1), 0, 0)))
	var total := StaticCasters.plan_chunks(objects)
	var dropped_indices := []
	for drop: Dictionary in total.dropped:
		dropped_indices.append(int(drop.index))
		check("the total cap reports triangle_cap", drop.reason == "triangle_cap")
	check("beyond 1.2 M triangles the farthest objects go first", dropped_indices == [6] and total.chunks.size() == 6,
		str(dropped_indices))
	objects = []
	for i in 15:
		objects.append(_object(1000, Vector3(40.0 * (i + 1), 0, 0)))
	var merged := StaticCasters.plan_chunks(objects)
	var covered := 0
	for chunk: Dictionary in merged.chunks:
		covered += (chunk.objects as Array).size()
	check("fifteen cells merge into at most twelve chunks", merged.chunks.size() == StaticCasters.MAX_CHUNKS
		and covered == 15 and merged.dropped.is_empty())
	objects = [_object(60, Vector3(10, 0, 0)), _object(60, Vector3(100, 0, 0)), _object(60, Vector3(300, 0, 0))]
	var stuck := StaticCasters.plan_chunks(objects, Vector3.ZERO, 16.0, 100, 2)
	check("when no merge fits the farthest chunk is dropped", stuck.chunks.size() == 2
		and _same(stuck.dropped, [{"index": 2, "reason": "chunk_cap"}]))
	objects = [_object(10, Vector3(1, 0, 1), StaticCasters.Ownership.EXCLUSIVE), _object(10, Vector3(2, 0, 2))]
	check("ownership classes stay apart in one cell", StaticCasters.plan_chunks(objects).chunks.size() == 2)


func _test_spheres() -> void:
	var boxes: Array[AABB] = []
	var seed_value := 7
	for i in 9:
		seed_value = (seed_value * 1103515245 + 12345) % 2147483648
		var x := float(seed_value % 400) - 200.0
		seed_value = (seed_value * 1103515245 + 12345) % 2147483648
		var z := float(seed_value % 400) - 200.0
		boxes.append(AABB(Vector3(x, 0, z), Vector3(4.0 + i, 3.0, 6.0)))
	var inputs := StaticCasters.bound_spheres(boxes)
	var merged := StaticCasters.merge_spheres(inputs)
	check("nine chunk spheres merge to three", merged.size() == 3)
	var worst := -INF
	for sphere in inputs:
		# Containment: |c_i - C_j| + r_i <= R_j for the best output sphere j.
		var gap := INF
		for outer in merged:
			gap = minf(gap, Vector3(sphere.x, sphere.y, sphere.z).distance_to(Vector3(outer.x, outer.y, outer.z)) + sphere.w - outer.w)
		worst = maxf(worst, gap)
	check("every chunk sphere lies inside a merged sphere", worst <= 1e-4, "worst gap %f m" % worst)
	for box in boxes:
		var corner_inside := true
		for corner in 8:
			var point := box.get_endpoint(corner)
			var any := false
			for outer in merged:
				any = any or point.distance_to(Vector3(outer.x, outer.y, outer.z)) <= outer.w + 1e-4
			corner_inside = corner_inside and any
		check("every chunk corner lies inside a merged sphere", corner_inside)
	var few := StaticCasters.merge_spheres(inputs.slice(0, 2))
	check("two spheres stay two, padded", few.size() == 2 and is_equal_approx(few[0].w, inputs[0].w + StaticCasters.SPHERE_PAD_M))
	# Overlapping big spheres merge before two small distant ones: the least added gate area (sum of r²) decides,
	# where the smallest union radius would have merged the small pair.
	var four_spheres: Array[Vector4] = [Vector4(0, 0, 0, 10), Vector4(1, 0, 0, 9.9), Vector4(100, 0, 0, 1),
		Vector4(104, 0, 0, 1)]
	var area := StaticCasters.merge_spheres(four_spheres)
	check("the merge minimises the total gate area", area.size() == 3
		and is_equal_approx(area[1].w, 1.0 + StaticCasters.SPHERE_PAD_M) and is_equal_approx(area[2].w, 1.0 + StaticCasters.SPHERE_PAD_M)
		and is_equal_approx(area[0].w, 10.45 + StaticCasters.SPHERE_PAD_M), str(area))
	var boxes_ok: Array[AABB] = [AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))]
	var wide: Array[Vector4] = [Vector4(0, 0, 0, 1.75)]
	var tight: Array[Vector4] = [Vector4(0, 0, 0, 1.5)]
	check("containment is verified", StaticCasters.spheres_contain(boxes_ok, wide)
		and not StaticCasters.spheres_contain(boxes_ok, tight))
	var nested := StaticCasters.enclosing(Vector4(0, 0, 0, 10), Vector4(1, 0, 0, 2))
	check("an enclosed sphere returns the outer one", nested == Vector4(0, 0, 0, 10))
	var pair := StaticCasters.enclosing(Vector4(0, 0, 0, 1), Vector4(10, 0, 0, 1))
	check("two apart enclose with the right centre and radius", pair.is_equal_approx(Vector4(5, 0, 0, 6)))


func _test_registry() -> void:
	var registry := Registry.new()
	var shared_sphere := Vector4(1, 2, 3, 4)
	var exclusive_sphere := Vector4(-10, 0, 0, 5)
	var chunks: Array[Dictionary] = [{"blas": RID(), "id": Registry.STATIC_ID_BASE, "exclusive": false, "triangles": 12},
		{"blas": RID(), "id": Registry.STATIC_ID_BASE + 1, "exclusive": true, "triangles": 30}]
	registry.adopt_static(chunks,
		{"spheres_shared": [shared_sphere], "spheres_all": [shared_sphere, exclusive_sphere],
		"nodes": [{}, {}, {}], "admitted_paths": ["a", "b", "c (exclusive)"], "refused": [{"path": "x", "reason": "multimesh"}]}, 3)
	registry.include_exclusive = false
	var count: int = registry.snapshot()
	var pending: Array = registry.get("_pending")
	check("shared chunks join every snapshot with the identity transform", count == 1
		and (pending[0].transform as Transform3D) == Transform3D.IDENTITY and int(pending[0].id) == Registry.STATIC_ID_BASE)
	check("only the shared spheres follow while exclusive chunks are out", _same(registry.spheres(), [shared_sphere]))
	registry.include_exclusive = true
	check("exclusive chunks join when allowed", registry.snapshot() == 2 and registry.spheres().size() == 2)
	var model := Node3D.new()
	root.add_child(model)
	(registry.get("_models") as Array).append({"model": weakref(model), "bounds": AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))})
	var three: Array[Vector4] = [shared_sphere, exclusive_sphere, Vector4(50, 0, 0, 1)]
	registry.set("_static_spheres_all", three)
	registry.snapshot()
	var spheres := registry.spheres()
	check("the aircraft sphere comes first, then the static ones", spheres.size() == Registry.MAX_SPHERES
		and is_equal_approx(spheres[0].w, sqrt(12.0) * 0.5 + Registry.BOUNDS_REACH_M) and spheres[1] == shared_sphere)
	var first: Dictionary = registry.frame()
	registry.include_exclusive = false
	registry.snapshot()
	check("a frame keeps its own instances and spheres after a newer snapshot", (first.instances as Array).size() == 2
		and (first.spheres as Array).size() == 4 and (registry.frame().instances as Array).size() == 1)
	var four: Array[Vector4] = [shared_sphere, exclusive_sphere, Vector4(50, 0, 0, 1), Vector4(60, 0, 0, 1)]
	registry.set("_static_spheres_all", four)
	registry.include_exclusive = true
	var fitted: int = registry.snapshot()
	check("static spheres that do not fit leave out the whole static world and say so", fitted == 0
		and registry.spheres().size() == 1 and registry.static_fit_failed)
	registry.static_fit_failed = false
	registry.set("_static_spheres_all", three)
	registry.drop_static("moved")
	check("a dropped static world joins no frame", registry.snapshot() == 0 and registry.spheres().size() == 1
		and registry.describe().static.dropped == "moved")
	var described: Dictionary = registry.describe().static
	check("describe reports the static world", int(described.nodes) == 3 and int(described.chunks) == 2
		and int(described.shared_chunks) == 1 and int(described.triangles) == 42 and int(described.world_generation) == 3)
	var report := registry.static_report()
	check("the static report lists admitted and refused nodes", report.admitted.size() == 3
		and _same(report.refused, [{"path": "x", "reason": "multimesh"}]))
	model.free()


## A field with the real projected cue manager and shadow policy: a cue station, a plain cell, a cell whose cue also
## draws a person, a pit shelter and a prop that casts natively in every technique. `only_exclusive` keeps the people
## cell and the shelter alone.
func _ownership_field(only_exclusive: bool = false) -> Dictionary:
	var field := Node3D.new()
	field.name = "Field"
	var station := Node3D.new()
	station.name = "station"
	var model := _box("model", StandardMaterial3D.new())
	model.cast_shadow = SHADOWS_ONLY # casts in every technique; the policy must save exactly this
	station.add_child(model)
	if not only_exclusive:
		field.add_child(station)
	var scenery := Node3D.new()
	scenery.name = "Scenery"
	field.add_child(scenery)
	var people_cell := _box("cell_0_0", StandardMaterial3D.new())
	people_cell.cast_shadow = OFF
	scenery.add_child(people_cell)
	var plain_cell := MeshInstance3D.new()
	plain_cell.name = "cell_0_1"
	var far_box := BoxMesh.new().surface_get_arrays(0)
	var vertices: PackedVector3Array = far_box[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		vertices[i] += Vector3(50.0, 1.0, 0.0)
	far_box[Mesh.ARRAY_VERTEX] = vertices
	var plain_mesh := ArrayMesh.new()
	plain_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, far_box)
	plain_cell.mesh = plain_mesh
	plain_cell.cast_shadow = OFF
	if not only_exclusive:
		scenery.add_child(plain_cell)
	var shelter := _box("PitShelter_a", null)
	var shelter_material := ShaderMaterial.new()
	shelter_material.shader = load("res://scenery/pit_shelter_roof.gdshader")
	(shelter.mesh as BoxMesh).material = shelter_material
	shelter.position = Vector3(-20, 0, 0)
	shelter.cast_shadow = OFF
	scenery.add_child(shelter)
	var prop := _box("Prop", StandardMaterial3D.new())
	prop.position = Vector3(0, 0, 60)
	if not only_exclusive:
		scenery.add_child(prop)
	var population := Node3D.new()
	population.name = "Population"
	scenery.add_child(population)
	var person := MultiMeshInstance3D.new()
	person.name = "pilot_0"
	var person_mesh := BoxMesh.new()
	person_mesh.size = Vector3(0.5, 1.8, 0.5)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = person_mesh
	mm.instance_count = 1
	var placement := Transform3D(Basis.IDENTITY, Vector3(1, 0.9, 1))
	mm.set_instance_transform(0, placement)
	person.multimesh = mm
	person.cast_shadow = OFF
	person.set_meta("source_asset", "pilot")
	person.set_meta("asset_key", "pilot_0")
	person.set_meta("placements", [{"transform": placement}])
	person.set_meta("instance_transforms", [placement] as Array[Transform3D])
	population.add_child(person)
	var data := {"pilot": {"east": 0.0, "north": 0.0},
		"flight_cues": [] if only_exclusive else [{"id": "station", "type": "pilot_station"}]}
	var lighting: Dictionary = Spec.ATMOSPHERE.duplicate(true)
	lighting.shadow_strength = 1.0
	FieldShadows.attach(field, data, lighting)
	FieldPolicy.attach(field, data)
	if only_exclusive:
		for unused: Node in [station, plain_cell, prop]:
			unused.free()
	return {"field": field, "model": model if not only_exclusive else null, "people_cell": people_cell,
		"plain_cell": plain_cell if not only_exclusive else null, "shelter": shelter,
		"prop": prop if not only_exclusive else null, "person": person, "data": data, "lighting": lighting}


func _receiver_layers(field: Node3D, source: Node) -> int:
	var manager := field.get_node("ProjectedFieldShadows")
	for projector: Node in manager.projectors:
		if projector.source == source:
			return (projector.receiver as MeshInstance3D).layers
	return -1


func _test_ownership() -> void:
	ShadowSettings.apply({"shadow_technique": "auto"})
	var built := _ownership_field()
	var field: Node3D = built.field
	root.add_child(field)
	await process_frame
	var model: MeshInstance3D = built.model
	var people_cell: MeshInstance3D = built.people_cell
	var plain_cell: MeshInstance3D = built.plain_cell
	var shelter: MeshInstance3D = built.shelter
	var prop: MeshInstance3D = built.prop
	var manager := field.get_node_or_null("ProjectedFieldShadows")
	var policy: Node = field.get_meta("shadow_field_policy")
	check("the fixture has the cue manager and the policy", manager != null and manager.projectors.size() == 3
		and is_instance_valid(policy), str(manager.projectors.size() if manager != null else -1))
	var collected := StaticCasters.collect(field)
	var ownership := {}
	for candidate: Dictionary in collected.candidates:
		ownership[str(candidate.node.name)] = int(candidate.ownership)
	check("cue and plain cell are shared; the people cell and the shelter exclusive; the prop shared", ownership == {
		"model": StaticCasters.Ownership.SHARED, "cell_0_1": StaticCasters.Ownership.SHARED,
		"cell_0_0": StaticCasters.Ownership.EXCLUSIVE, "PitShelter_a": StaticCasters.Ownership.EXCLUSIVE,
		"Prop": StaticCasters.Ownership.SHARED}, str(ownership))
	var source_names: Array = collected.sources.map(func(s: Node) -> String: return str(s.name))
	source_names.sort()
	check("only fully traced projector sources have their cue hidden", source_names == ["cell_0_1", "station"], str(source_names))
	var person_refused := false
	for entry: Dictionary in collected.refused:
		person_refused = person_refused or (entry.node == built.person and entry.reason == "multimesh")
	check("the people batch the policy casts natively stays with the shadow maps", person_refused)

	var originals := {model: SHADOWS_ONLY, people_cell: OFF, plain_cell: OFF, shelter: OFF, prop: ON}
	var controller := Controller.new()
	root.add_child(controller)
	controller.world_casters = true
	controller.world_root = field
	controller.call("_prepare_static")
	check("the controller joins the policy's hook group", controller.is_in_group(FieldPolicy.RT_WORLD_OWNERS)
		and Controller.WORLD_OWNER_GROUP == FieldPolicy.RT_WORLD_OWNERS)
	controller.state = Controller.State.READY
	controller.yield_world_casters()
	controller.resume_world_casters()
	check("a resume before the traced frame is confirmed takes nothing", not controller.owns_static()
		and prop.cast_shadow == ON and not prop.has_meta(Controller.PRIOR_CAST_META))
	controller.state = Controller.State.ACTIVE
	controller.call("_take_static")
	check("auto: shared objects leave the shadow maps", controller.owns_static() and model.cast_shadow == OFF
		and prop.cast_shadow == OFF and plain_cell.cast_shadow == OFF and int(model.get_meta(Controller.PRIOR_CAST_META)) == SHADOWS_ONLY)
	check("auto: exclusive objects are not owned while the cues draw them", not people_cell.has_meta(Controller.PRIOR_CAST_META)
		and not shelter.has_meta(Controller.PRIOR_CAST_META))
	check("auto: the cues of owned sources are hidden, the people cell's stays", _receiver_layers(field, plain_cell) == 0
		and _receiver_layers(field, model.get_parent()) == 0 and _receiver_layers(field, people_cell) == 1)

	# Native: the policy snapshots and enables its casters; the controller yields first and takes them again after.
	ShadowSettings.apply({"shadow_technique": "native"})
	var prior: Array = policy.get("_native_prior")
	var casters: Array = policy.get("_native_casters")
	check("native: the policy saved the real setting, not the traced Off", int(prior[casters.find(model)]) == SHADOWS_ONLY,
		str(prior))
	check("native: every admitted object is traced and out of the shadow maps", model.cast_shadow == OFF
		and people_cell.cast_shadow == OFF and shelter.cast_shadow == OFF and plain_cell.cast_shadow == OFF
		and prop.cast_shadow == OFF and controller.owns_static())
	check("native: the saved settings are the policy's", int(people_cell.get_meta(Controller.PRIOR_CAST_META)) == ON
		and int(shelter.get_meta(Controller.PRIOR_CAST_META)) == ON
		and int(model.get_meta(Controller.PRIOR_CAST_META)) == SHADOWS_ONLY)
	check("native: the projected cues are off and the policy left the hidden layers alone", _receiver_layers(field, plain_cell) == 0)
	check("native: the people batch casts natively", (built.person as GeometryInstance3D).cast_shadow == ON)

	ShadowSettings.apply({"shadow_technique": "auto"})
	check("back to auto: the policy restored its originals under the yield", people_cell.cast_shadow == OFF
		and shelter.cast_shadow == OFF and not people_cell.has_meta(Controller.PRIOR_CAST_META))
	check("back to auto: shared objects are owned again", model.cast_shadow == OFF
		and int(model.get_meta(Controller.PRIOR_CAST_META)) == SHADOWS_ONLY and prop.cast_shadow == OFF)

	controller.yield_world_casters()
	controller.yield_world_casters()
	controller.resume_world_casters()
	check("nested yields keep the static world in the shadow maps", model.cast_shadow == SHADOWS_ONLY
		and not controller.owns_static() and _receiver_layers(field, plain_cell) == 1)
	controller.resume_world_casters()
	check("the last resume takes it again", controller.owns_static() and model.cast_shadow == OFF)

	controller.call("_restore_casting")
	var exact := true
	for node: MeshInstance3D in originals:
		exact = exact and node.cast_shadow == originals[node] and not node.has_meta(Controller.PRIOR_CAST_META)
	check("after every restore each object casts exactly as before", exact)
	check("every cue is shown again", _receiver_layers(field, plain_cell) == 1 and _receiver_layers(field, model.get_parent()) == 1)
	controller.state = Controller.State.ACTIVE
	controller.call("_take_static")
	controller.state = Controller.State.SUSPENDED
	controller.call("_restore_casting")
	check("suspension restores like the aircraft", prop.cast_shadow == ON and not controller.owns_static())

	# Control: without the hook the policy's restore leaves an owned object casting natively, and the controller's own
	# restore then writes the policy's temporary On back over the cue.
	ShadowSettings.apply({"shadow_technique": "native"})
	controller.remove_from_group(Controller.WORLD_OWNER_GROUP)
	controller.state = Controller.State.ACTIVE
	controller.call("_take_static")
	ShadowSettings.apply({"shadow_technique": "auto"})
	var doubled := model.cast_shadow == SHADOWS_ONLY and controller.owns_static()
	controller.call("_restore_casting")
	check("control: without the hook an owned object casts twice and a cell ends casting under its cue",
		doubled and people_cell.cast_shadow == ON)
	for node: MeshInstance3D in originals:
		node.cast_shadow = originals[node]

	# Requested Native while the policy has not applied it (a paused tree): nothing exclusive is traced or owned.
	policy.remove_from_group(&"shadow_policy_consumers")
	controller.call("_take_static")
	ShadowSettings.apply({"shadow_technique": "native"})
	var traced_exclusive: bool = controller.call("_reconcile_static")
	check("requested but not applied: exclusive objects are neither traced nor owned", not traced_exclusive
		and not people_cell.has_meta(Controller.PRIOR_CAST_META) and _receiver_layers(field, people_cell) == 1)
	# When the policy applies (as its _process would once the tree runs), the hand-over takes them. A hand-over missed
	# altogether is reconciled per frame (_test_exclusive_only); the policy's saved priors then need the hook.
	controller.add_to_group(Controller.WORLD_OWNER_GROUP)
	policy.apply_shadow_policy()
	traced_exclusive = controller.call("_reconcile_static")
	check("applied: the frame owns exactly what it traces", traced_exclusive
		and people_cell.has_meta(Controller.PRIOR_CAST_META) and people_cell.cast_shadow == OFF and model.cast_shadow == OFF)
	ShadowSettings.apply({"shadow_technique": "auto"})
	policy.apply_shadow_policy()
	traced_exclusive = controller.call("_reconcile_static")
	check("with the hand-over back to Automatic they are released", not traced_exclusive
		and not people_cell.has_meta(Controller.PRIOR_CAST_META) and people_cell.cast_shadow == OFF
		and model.cast_shadow == OFF and controller.owns_static())
	controller.retire()
	check("retire leaves the group, owns nothing and restores every setting", not controller.is_in_group(Controller.WORLD_OWNER_GROUP)
		and not controller.owns_static() and model.cast_shadow == SHADOWS_ONLY and prop.cast_shadow == ON
		and people_cell.cast_shadow == OFF, "group=%s owns=%s model=%d prop=%d cell=%d" % [
			controller.is_in_group(Controller.WORLD_OWNER_GROUP), controller.owns_static(), model.cast_shadow,
			prop.cast_shadow, people_cell.cast_shadow])
	controller.free()
	field.free()
	ShadowSettings.apply({})


## The FakeController at READY over `built` (from _ownership_field), with an aircraft, camera and casting sun. The
## static chunks are adopted without a device. Returns the harness parts.
func _harness(built: Dictionary) -> Dictionary:
	var field: Node3D = built.field
	var aircraft := Node3D.new()
	aircraft.name = "Aircraft"
	var fuselage := _box("Fuselage", StandardMaterial3D.new())
	aircraft.add_child(fuselage)
	root.add_child(aircraft)
	var camera := Camera3D.new()
	root.add_child(camera)
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	ShadowSettings.apply_sun(sun, true)
	var controller := FakeController.new()
	root.add_child(controller)
	controller.world_casters = true
	controller.world_root = field
	controller.set("_model", aircraft)
	controller.set("_camera", camera)
	controller.set("_sun", sun)
	controller.integrated = true
	controller.call("_prepare_static")
	var plan: Dictionary = controller.get("_static_plan")
	var registry := Registry.new()
	var chunks: Array[Dictionary] = []
	for index in (plan.get("chunks", []) as Array).size():
		chunks.append({"blas": RID(), "id": Registry.STATIC_ID_BASE + index, "exclusive": plan.chunks[index].exclusive,
			"triangles": plan.chunks[index].triangles})
	registry.adopt_static(chunks, plan, 1)
	controller.set("_registry", registry)
	controller.state = Controller.State.READY
	return {"controller": controller, "aircraft": aircraft, "fuselage": fuselage, "camera": camera, "sun": sun,
		"registry": registry}


func _frames(controller: Node, count: int) -> void:
	for _frame in count:
		controller.call("_pre_draw")


func _teardown(harness: Dictionary, field: Node) -> void:
	for key: String in ["controller", "aircraft", "camera", "sun"]:
		if is_instance_valid(harness[key]):
			(harness[key] as Node).free()
	if is_instance_valid(field):
		field.free()
	ShadowSettings.apply({"shadow_technique": "auto"})


## Every listed mesh casts as at the start and carries no saved setting, and every cue of the field is shown.
func _all_restored(originals: Dictionary, field: Node3D) -> bool:
	for node: Variant in originals:
		if not is_instance_valid(node):
			continue
		var mesh := node as MeshInstance3D
		if mesh.cast_shadow != originals[node] or mesh.has_meta(Controller.PRIOR_CAST_META):
			return false
	var manager := field.get_node_or_null("ProjectedFieldShadows")
	if manager != null:
		for projector: Node in manager.projectors:
			if (projector.receiver as MeshInstance3D).layers != 1:
				return false
	return true


## Reviewer 7a: the real `_pre_draw` state machine, no direct take: ACTIVE, sun not casting, aircraft hidden, FAILED,
## retire, with exact cast flags, cue layers and no saved setting left at each step.
func _test_state_machine() -> void:
	ShadowSettings.apply({"shadow_technique": "auto"})
	var built := _ownership_field()
	var field: Node3D = built.field
	root.add_child(field)
	await process_frame
	var harness := _harness(built)
	var controller: Node = harness.controller
	var sun: DirectionalLight3D = harness.sun
	var aircraft: Node3D = harness.aircraft
	var originals := {built.model: SHADOWS_ONLY, built.people_cell: OFF, built.plain_cell: OFF, built.shelter: OFF,
		built.prop: ON, harness.fuselage: ON}
	_frames(controller, 3)
	check("state machine: three traced frames confirm and take", controller.state == Controller.State.ACTIVE
		and controller.owns_aircraft() and controller.owns_static() and (harness.fuselage as MeshInstance3D).cast_shadow == OFF
		and (built.prop as MeshInstance3D).cast_shadow == OFF and _receiver_layers(field, built.plain_cell) == 0
		and _receiver_layers(field, built.people_cell) == 1, Controller.State.keys()[controller.state])
	sun.light_energy = 0.0
	_frames(controller, 1)
	check("state machine: a sun that stops casting restores everything at once",
		controller.state == Controller.State.SUSPENDED and controller.reason == "native_shadows_inactive"
		and _all_restored(originals, field))
	sun.light_energy = 1.0
	_frames(controller, 3)
	check("state machine: the sun's return takes everything again after confirmation", controller.state == Controller.State.ACTIVE
		and controller.owns_static() and (built.model as MeshInstance3D).cast_shadow == OFF)
	aircraft.visible = false
	_frames(controller, 1)
	check("state machine: a hidden aircraft restores everything", controller.state == Controller.State.SUSPENDED
		and controller.reason == "aircraft hidden" and _all_restored(originals, field))
	aircraft.visible = true
	_frames(controller, 3)
	check("state machine: shown again, owned again", controller.state == Controller.State.ACTIVE and controller.owns_static())
	controller.set("_commit_failed", true)
	_frames(controller, 1)
	check("state machine: a failed commit restores everything", controller.state == Controller.State.FAILED
		and _all_restored(originals, field) and not controller.is_in_group(Controller.WORLD_OWNER_GROUP))
	controller.retire()
	check("state machine: retire after failure leaves nothing behind", controller.state == Controller.State.RETIRED
		and _all_restored(originals, field) and not controller.owns_static())
	_teardown(harness, field)


## Reviewer 7b: the field replaces its cue manager through apply_lighting while the static world is owned.
func _test_manager_replacement() -> void:
	ShadowSettings.apply({"shadow_technique": "auto"})
	var built := _ownership_field()
	var field: Node3D = built.field
	root.add_child(field)
	await process_frame
	var harness := _harness(built)
	var controller: Node = harness.controller
	_frames(controller, 3)
	var old_manager := field.get_node("ProjectedFieldShadows")
	check("replacement: owned before", controller.owns_static() and _receiver_layers(field, built.plain_cell) == 0)
	field.remove_child(old_manager)
	FieldShadows.attach(field, built.data, built.lighting)
	var policy: Node = field.get_meta("shadow_field_policy")
	policy.apply_lighting(built.lighting)
	var old_layers := []
	for projector: Node in old_manager.projectors:
		old_layers.append((projector.receiver as MeshInstance3D).layers)
	check("replacement: the old manager's cues are shown again", old_layers == [1, 1, 1], str(old_layers))
	check("replacement: the new manager hides the owned sources' cues only", _receiver_layers(field, built.plain_cell) == 0
		and _receiver_layers(field, (built.model as Node).get_parent()) == 0 and _receiver_layers(field, built.people_cell) == 1)
	check("replacement: the static world stays owned with its saved settings", controller.owns_static()
		and int((built.model as MeshInstance3D).get_meta(Controller.PRIOR_CAST_META)) == SHADOWS_ONLY
		and (built.prop as MeshInstance3D).cast_shadow == OFF)
	old_manager.free()
	controller.retire()
	check("replacement: retire restores against the new manager", _all_restored({built.model: SHADOWS_ONLY,
		built.prop: ON, built.plain_cell: OFF}, field))
	_teardown(harness, field)


## Reviewer 7c and item 1: an admitted node hidden (or an ancestor hidden), freed or moved after collection drops the
## whole static world for the flight, with every setting and cue restored and no static chunk traced.
func _test_staleness() -> void:
	for change: String in ["hidden", "ancestor_hidden", "freed", "moved"]:
		ShadowSettings.apply({"shadow_technique": "auto"})
		var built := _ownership_field()
		var field: Node3D = built.field
		root.add_child(field)
		await process_frame
		var harness := _harness(built)
		var controller: Node = harness.controller
		var registry: RefCounted = harness.registry
		_frames(controller, 3)
		var owned_before: bool = controller.owns_static()
		var originals := {built.model: SHADOWS_ONLY, built.people_cell: OFF, built.plain_cell: OFF, built.shelter: OFF,
			built.prop: ON}
		var expected := "visibility_changed"
		match change:
			"hidden":
				(built.plain_cell as Node3D).visible = false
			"ancestor_hidden":
				((built.model as Node).get_parent() as Node3D).visible = false
			"freed":
				originals.erase(built.prop)
				(built.prop as Node).free()
				expected = "left_tree"
			"moved":
				(built.plain_cell as Node3D).position.x += 1.0
				controller.set("_static_check_due_ms", 0) # the once-per-second comparison is due
				expected = "moved"
		_frames(controller, 1)
		var described: Dictionary = controller.call("_describe_static")
		check("stale %s: the static world is dropped with its reason" % change, owned_before
			and described.dropped == expected and not controller.owns_static(), str(described.dropped))
		check("stale %s: every setting and cue is restored, the aircraft stays owned" % change,
			_all_restored(originals, field) and controller.owns_aircraft())
		var frame: Dictionary = registry.frame()
		check("stale %s: no static chunk or sphere is traced any more" % change, (frame.instances as Array).is_empty()
			and (frame.spheres as Array).is_empty())
		_teardown(harness, field)


## Item 2: the field is freed before the controller retires (flight exit, scene reload): no error, nothing left behind.
func _test_freed_field() -> void:
	ShadowSettings.apply({"shadow_technique": "auto"})
	var built := _ownership_field()
	var field: Node3D = built.field
	root.add_child(field)
	await process_frame
	var harness := _harness(built)
	var controller: Node = harness.controller
	_frames(controller, 3)
	check("freed field: owned before", controller.owns_static())
	field.free()
	controller.retire()
	var fuselage: MeshInstance3D = harness.fuselage
	check("freed field: retire after the field is gone restores the aircraft and owns nothing",
		fuselage.cast_shadow == ON and not fuselage.has_meta(Controller.PRIOR_CAST_META) and not controller.owns_static())
	_teardown(harness, null)


## Item 4a: a field with only exclusive objects; Automatic to Native without the hand-over still owns what is traced.
func _test_exclusive_only() -> void:
	ShadowSettings.apply({"shadow_technique": "auto"})
	var built := _ownership_field(true)
	var field: Node3D = built.field
	root.add_child(field)
	await process_frame
	var harness := _harness(built)
	var controller: Node = harness.controller
	var registry: RefCounted = harness.registry
	_frames(controller, 3)
	check("exclusive only: under Automatic nothing is owned or traced", controller.state == Controller.State.ACTIVE
		and not controller.owns_static() and (registry.frame().instances as Array).is_empty())
	controller.remove_from_group(Controller.WORLD_OWNER_GROUP)
	ShadowSettings.apply({"shadow_technique": "native"})
	_frames(controller, 1)
	var people_cell: MeshInstance3D = built.people_cell
	check("exclusive only: under Native the traced objects are owned without the hand-over", controller.owns_static()
		and people_cell.cast_shadow == OFF and int(people_cell.get_meta(Controller.PRIOR_CAST_META)) == ON
		and (registry.frame().instances as Array).size() == 2)
	controller.add_to_group(Controller.WORLD_OWNER_GROUP)
	ShadowSettings.apply({"shadow_technique": "auto"})
	_frames(controller, 1)
	check("exclusive only: back to Automatic, released and untraced", not controller.owns_static()
		and people_cell.cast_shadow == OFF and not people_cell.has_meta(Controller.PRIOR_CAST_META)
		and (registry.frame().instances as Array).is_empty())
	_teardown(harness, field)


## Item 4b: Native requested while the policy has not applied it (its _process does not run in a paused tree, but
## frame_pre_draw still fires): exclusive objects stay with their drawn cues until the policy applies.
func _test_policy_not_applied() -> void:
	ShadowSettings.apply({"shadow_technique": "auto"})
	var built := _ownership_field()
	var field: Node3D = built.field
	root.add_child(field)
	await process_frame
	var harness := _harness(built)
	var controller: Node = harness.controller
	var registry: RefCounted = harness.registry
	_frames(controller, 3)
	var policy: Node = field.get_meta("shadow_field_policy")
	policy.remove_from_group(&"shadow_policy_consumers")
	ShadowSettings.apply({"shadow_technique": "native"})
	_frames(controller, 2)
	var people_cell: MeshInstance3D = built.people_cell
	check("policy not applied: exclusive objects are neither owned nor traced while their cue draws",
		controller.owns_static() and not people_cell.has_meta(Controller.PRIOR_CAST_META)
		and _receiver_layers(field, people_cell) == 1 and (registry.frame().instances as Array).size() == 3)
	policy.apply_shadow_policy()
	_frames(controller, 1)
	check("policy applied: now they are owned and traced", int(people_cell.get_meta(Controller.PRIOR_CAST_META)) == ON
		and people_cell.cast_shadow == OFF and (registry.frame().instances as Array).size() == 5)
	_teardown(harness, field)
