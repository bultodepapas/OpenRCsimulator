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
const FieldBuilder := preload("res://render/field.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const ParkedAircraftScript := preload("res://scenery/parked_aircraft.gd")
const AirfieldDetailScript := preload("res://scenery/airfield_detail.gd")
const Frames := preload("res://render/frames.gd")
const CasterColor := preload("res://render/ray_tracing/caster_color.gd")
const GroundFeatures := preload("res://scenery/ground_features.gd")
const MeshKit := preload("res://scenery/mesh_kit.gd")
const ImportedVegetation := preload("res://scenery/imported_vegetation.gd")
const FoliageCoverage := preload("res://render/ray_tracing/foliage_coverage.gd")
const SceneDetail := preload("res://render/scene_detail.gd")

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

## LGT-41: in Automatic a shelter casts with natural light only.
var sheltered := ON if preload("res://render/world/sky_light.gd").enabled else OFF
var checks := 0
var failures := 0


func _initialize() -> void:
	StaticCasters.vegetation_reach_limit_m = StaticCasters.VEGETATION_REACH_M # the rules at full reach; default reach below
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
	await _test_batch_admission()
	await _test_traced_only()
	_test_batch_plan()
	await _test_batch_classes()
	await _test_vegetation_batches()
	await _test_vegetation_hedges()
	_test_vegetation_plan()
	await _test_club_census()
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

	var originals := {model: SHADOWS_ONLY, people_cell: OFF, plain_cell: OFF, shelter: sheltered, prop: ON}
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
	var cast_owners: Dictionary = model.get_meta(&"field_cast_owners", {}) # ShadowFieldPolicy._request_cast
	check("native: the policy saved the real setting, not the traced Off", int(cast_owners.get("original", -1)) == SHADOWS_ONLY,
		str(cast_owners))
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
		and shelter.cast_shadow == sheltered and not people_cell.has_meta(Controller.PRIOR_CAST_META))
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
	controller._remember_source(fuselage) # as bind does: only a mesh in the bound scene leaves the shadow maps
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
	var originals := {built.model: SHADOWS_ONLY, built.people_cell: OFF, built.plain_cell: OFF, built.shelter: sheltered,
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
		var originals := {built.model: SHADOWS_ONLY, built.people_cell: OFF, built.plain_cell: OFF, built.shelter: sheltered,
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


# --- VQ-RT-M1b: vegetation (engine rules, lane patch 0015's coverage marks) ---

## The vegetation builder's own batches under the Scenery (cast On, as scenery.gd leaves its trees): a fagus (tree-wind
## shaders: bark and alpha-cut leaves in one mesh), a maple (opaque bark and alpha-scissor leaves, BaseMaterial3D) and
## lollipop grass (ground cover). The fagus items carry damage ids; `hull_for` lists the ids the scenery draws a contact
## hull for. Plus treeline cards and a billboard card.
func _vegetation_field(hull_for: Array = []) -> Dictionary:
	var built := _batch_field()
	var scenery: Node3D = built.scenery
	var queued := {}
	for index in 2:
		var spot := Transform3D(Basis.IDENTITY, Vector3(-20.0 + index * 9.0, 0.0, 15.0))
		ImportedVegetation.queue(queued, "landscapelab_fagus", ImportedVegetation.fit_to_height("landscapelab_fagus", 12.0, spot),
			index, "prop:test-trees:%02d" % index)
	ImportedVegetation.queue(queued, "maple_tree", ImportedVegetation.fit_to_height("maple_tree", 12.0,
		Transform3D(Basis.IDENTITY, Vector3(20, 0, 10))), 7, "prop:test-trees:07")
	ImportedVegetation.queue(queued, "grass_lolipop_small", Transform3D(Basis.IDENTITY, Vector3(5, 0, 5)), 3)
	var vegetation := ImportedVegetation.build(queued, false, {"tree_wind": true})
	scenery.remove_child(built.owners.ImportedVegetationBatches)
	(built.owners.ImportedVegetationBatches as Node).free()
	scenery.add_child(vegetation)
	var hulls := {}
	for id: String in hull_for:
		hulls[Vector2i(0, 0)] = (hulls.get(Vector2i(0, 0), []) as Array) + [{"transform": Transform3D.IDENTITY,
			"size": Vector3.ONE, "mode": "solid", "damage_id": id}]
	scenery.set_meta("directional_shadow_groups", hulls)
	var cards := _batch("Sector0", null, 3)
	var card_material := ShaderMaterial.new()
	card_material.shader = load("res://render/treeline.gdshader")
	(cards.multimesh.mesh as BoxMesh).material = card_material
	var treeline := Node3D.new()
	treeline.name = "treeline"
	treeline.add_child(cards)
	built.field.add_child(treeline)
	var billboard := StandardMaterial3D.new()
	billboard.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var bush := _batch("bush_card_Part_00", billboard, 2)
	bush.set_meta(StaticCasters.VEGETATION_META, false)
	built.owners.AirfieldDetail.add_child(bush)
	for child: Node in vegetation.get_children():
		built[StaticCasters.vegetation_asset(child)] = child
	_emulate_batch_bounds(built.field) # the maple has no custom AABB (no tree wind) and the dummy renderer none either
	built.cards = cards
	built.bush = bush
	return built


## Verdicts and classes of the vegetation field's batches: {name: class or refusal reason}.
func _vegetation_verdicts(field: Node3D, engine_rules := true) -> Dictionary:
	var collected := StaticCasters.collect(field, true, engine_rules)
	var verdicts := {}
	for entry: Dictionary in collected.multimesh:
		verdicts[str((entry.node as Node).name)] = ["shared", "exclusive", "traced_only"][int(entry.ownership)] \
			+ ("+vegetation" if bool(entry.get("vegetation", false)) else "")
	for entry: Dictionary in collected.multimesh_refused:
		verdicts[str((entry.node as Node).name)] = str(entry.reason)
	return verdicts


func _test_vegetation_batches() -> void:
	StaticCasters.coverage_api = true
	FoliageCoverage.clear()
	var built := _vegetation_field(["prop:test-trees:07"])
	var field: Node3D = built.field
	root.add_child(field)
	await process_frame
	var fagus: MultiMeshInstance3D = built.landscapelab_fagus
	var maple: MultiMeshInstance3D = built.maple_tree
	var grass: MultiMeshInstance3D = built.grass_lolipop_small
	var verdicts := _vegetation_verdicts(field)
	check("vegetation: the builder's trees are admitted; a contact hull makes a casting tree exclusive",
		verdicts.get(str(fagus.name), "") == "shared+vegetation" and verdicts.get(str(maple.name), "") == "exclusive+vegetation",
		str(verdicts))
	check("vegetation: ground cover, cards and billboards are refused with their reasons",
		verdicts.get(str(grass.name), "") == "multimesh_vegetation_ground_cover"
		and verdicts.get("Sector0", "") == "multimesh_vegetation_impostor"
		and verdicts.get("bush_card_Part_00", "") == "multimesh_vegetation_impostor", str(verdicts))
	fagus.cast_shadow = OFF
	check("vegetation: a tree with cast Off (the front trees) is traced only",
		_vegetation_verdicts(field).get(str(fagus.name), "") == "traced_only+vegetation")
	fagus.cast_shadow = ON
	field.get_node("Scenery").remove_meta("directional_shadow_groups")
	check("vegetation: without the scenery's hull records a casting tree is exclusive (conservative)",
		_vegetation_verdicts(field).get(str(fagus.name), "") == "exclusive+vegetation")
	fagus.material_override = StandardMaterial3D.new()
	check("vegetation: a material override refuses", _vegetation_verdicts(field).get(str(fagus.name), "")
		== "multimesh_vegetation_material")
	fagus.material_override = null
	var original := fagus.multimesh.mesh
	var foreign := original.duplicate() as ArrayMesh
	foreign.surface_set_material(0, _shader("shader_type spatial;\nvoid vertex() {\n\tVERTEX.y += 0.1;\n}\n"))
	fagus.multimesh.mesh = foreign
	check("vegetation: any other shader refuses", _vegetation_verdicts(field).get(str(fagus.name), "")
		== "multimesh_vegetation_material")
	fagus.multimesh.mesh = original
	check("vegetation: script rules keep every plant out", _vegetation_verdicts(field, false).get(str(fagus.name), "")
		== "multimesh_vegetation")
	StaticCasters.vegetation_casters = false
	check("vegetation: the switch off keeps every plant out", _vegetation_verdicts(field).get(str(fagus.name), "")
		== "multimesh_vegetation" and _vegetation_verdicts(field).get(str(grass.name), "") == "multimesh_vegetation")
	StaticCasters.vegetation_casters = true
	StaticCasters.coverage_api = false
	check("vegetation: an engine without coverage marks keeps every plant out",
		_vegetation_verdicts(field).get(str(maple.name), "") == "multimesh_vegetation")
	StaticCasters.coverage_api = true
	# Surfaces, coverage and cells.
	var casting := StaticCasters.batch_casting(fagus, {}, false, true)
	check("vegetation: bark and leaves both count as traced surfaces", int(casting.surfaces) == 2
		and int(casting.triangles) == StaticCasters.mesh_triangles(fagus.multimesh.mesh), str(casting))
	var leaves := StaticCasters.coverage_mark(fagus)
	var maple_leaves := StaticCasters.coverage_mark(maple)
	check("vegetation: a tree's coverage is measured from its leaf texture", (leaves.get("textures", []) as Array).size() == 1
		and str(leaves.textures[0]).to_lower() == "fagus_image_4.png" and float(leaves.coverage) > FoliageCoverage.MIN_COVERAGE and float(leaves.coverage) < FoliageCoverage.MAX_COVERAGE
		and not bool(leaves.fallback), str(leaves))
	check("vegetation: the maple's opaque bark takes no part in its coverage", (maple_leaves.textures as Array).size() == 1
		and str(maple_leaves.textures[0]).contains("leaves"), str(maple_leaves))
	check("vegetation: cells follow the leaf cards' size at the items' scale", int(leaves.cells) >= FoliageCoverage.MIN_CELLS
		and int(leaves.cells) <= FoliageCoverage.MAX_CELLS and StaticCasters.vegetation_scale(fagus) > 1.0,
		"%s scale %.2f" % [str(leaves), StaticCasters.vegetation_scale(fagus)])
	var person_material := ShaderMaterial.new()
	person_material.shader = load(StaticCasters.PEOPLE_SHADER)
	var person := _batch("standing_woman_tee_0", person_material, 1)
	person.set_meta("source_asset", "standing")
	var rock := _batch("rock_0")
	check("vegetation: people are solid, a plain prop gets no coverage", StaticCasters.coverage_mark(person)
		== {"coverage": 1.0, "cells": 1} and StaticCasters.coverage_mark(rock).is_empty())
	person.free()
	rock.free()
	var collected := StaticCasters.collect(field, true, true)
	var entry: Array = (collected.multimesh as Array).filter(func(item: Dictionary) -> bool: return item.node == fagus)
	check("vegetation: the plan entry carries the measured coverage and cells", entry.size() == 1
		and is_equal_approx(float(entry[0].coverage), float(leaves.coverage)) and int(entry[0].cells) == int(leaves.cells))
	print("RT vegetation: fagus %s, maple %s; textures %s" % [str(leaves), str(maple_leaves), str(FoliageCoverage.stats())])
	field.free()
	StaticCasters.coverage_api = null


## The hedge mesh path: under a Scenery hedge (HEDGE_PREFIX) the clump quads and an alpha-cut twig with a far cut-off
## are traced only; a billboard card and a foreign shader are refused; the reach is the vegetation reach; nothing is
## collected there with the switch off or without coverage marks.
func _test_vegetation_hedges() -> void:
	StaticCasters.coverage_api = true
	var field := Node3D.new()
	field.name = "Field"
	var scenery := Node3D.new()
	scenery.name = "Scenery"
	field.add_child(scenery)
	var hedge := Node3D.new()
	hedge.name = StaticCasters.HEDGE_PREFIX + "north"
	scenery.add_child(hedge)
	var clumps := ShaderMaterial.new()
	clumps.shader = load(StaticCasters.HEDGE_SHADER)
	var quads := _box("ContinuousShrubs", clumps, Vector3(40, 1.6, 2))
	quads.position = Vector3(0, 0.8, 200)
	quads.cast_shadow = OFF
	hedge.add_child(quads)
	var twig_material := StandardMaterial3D.new()
	twig_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	var twig := _box("holly_0", null, Vector3(1, 1, 1))
	twig.material_override = twig_material
	twig.visibility_range_end = 38.0
	twig.position = Vector3(3, 0.5, 200)
	twig.cast_shadow = OFF
	hedge.add_child(twig)
	var billboard := StandardMaterial3D.new()
	billboard.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var card := _box("card", billboard)
	card.position = Vector3(-3, 1, 200)
	hedge.add_child(card)
	var odd := _box("odd", _shader("shader_type spatial;\nvoid fragment() {\n\tALBEDO = vec3(0.2);\n}\n"))
	odd.position = Vector3(-6, 1, 200)
	hedge.add_child(odd)
	var far := _box("far", clumps, Vector3(4, 1.6, 2))
	far.position = Vector3(0, 0.8, 800)
	hedge.add_child(far)
	root.add_child(field)
	await process_frame
	var collected := StaticCasters.collect(field, false, true)
	var classes := {}
	for entry: Dictionary in collected.candidates:
		classes[str((entry.node as Node).name)] = ["shared", "exclusive", "traced_only"][int(entry.ownership)] \
			+ ("+vegetation" if bool(entry.get("vegetation", false)) else "")
	var reasons := {}
	for entry: Dictionary in collected.refused:
		reasons[str((entry.node as Node).name)] = str(entry.reason)
	check("hedge: the clump quads and the twig are traced only, the far one too before the reach", classes == {
		"ContinuousShrubs": "traced_only+vegetation", "holly_0": "traced_only+vegetation", "far": "shared+vegetation"},
		str(classes))
	check("hedge: a billboard card and another shader are refused", reasons.get("card", "") == "vegetation_impostor"
		and reasons.get("odd", "") == "vegetation_material", str(reasons))
	var plan := StaticCasters.prepare(collected, Vector3.ZERO, StaticCasters.WORLD_REACH_M, true)
	var listed: Array = (plan.nodes as Array).map(func(entry: Dictionary) -> String: return str((entry.node as Node).name))
	var plan_reasons := {}
	for entry: Dictionary in plan.refused:
		plan_reasons[str(entry.path)] = str(entry.reason)
	check("hedge: the plan keeps the near hedge (vegetation reach, beyond the 120 m one), not the far one",
		listed == ["ContinuousShrubs", "holly_0"] and plan_reasons.get("far", "") == "out_of_reach"
		and (plan.nodes as Array).all(func(entry: Dictionary) -> bool: return bool(entry.vegetation)), "%s %s" % [str(listed), str(plan_reasons)])
	check("hedge: foliage triangles count as traced", int(plan.triangles) == 24, str(plan.triangles))
	var mark := StaticCasters.coverage_mark(quads)
	check("hedge: the clump quads get a coverage mark", not mark.is_empty() and float(mark.coverage) <= FoliageCoverage.MAX_COVERAGE)
	StaticCasters.vegetation_casters = false
	var off := StaticCasters.collect(field, false, true)
	check("hedge: with the switch off nothing under the hedge is judged", off.candidates.is_empty() and off.refused.is_empty(),
		str(off.refused))
	StaticCasters.vegetation_casters = true
	StaticCasters.coverage_api = false
	var absent := StaticCasters.collect(field, false, true)
	check("hedge: nor without coverage marks", absent.candidates.is_empty() and absent.refused.is_empty())
	StaticCasters.coverage_api = true
	# The node budget: nearest first.
	for index in StaticCasters.MAX_VEGETATION_NODES:
		var extra := _box("twig_%02d" % index, twig_material)
		extra.position = Vector3(10.0 + index, 0.5, 210.0)
		hedge.add_child(extra)
	await process_frame
	var capped := StaticCasters.prepare(StaticCasters.collect(field, false, true), Vector3.ZERO, StaticCasters.WORLD_REACH_M, true)
	var cap_reasons: Array = (capped.refused as Array).filter(func(entry: Dictionary) -> bool: return entry.reason == "vegetation_cap")
	check("hedge: at most MAX_VEGETATION_NODES vegetation meshes, nearest first", (capped.nodes as Array).size()
		== StaticCasters.MAX_VEGETATION_NODES and cap_reasons.size() == 2 and cap_reasons.any(func(entry: Dictionary) -> bool:
			return entry.path == "twig_%02d" % (StaticCasters.MAX_VEGETATION_NODES - 1)), str(cap_reasons.map(func(entry: Dictionary) -> String: return entry.path)))
	field.free()
	StaticCasters.coverage_api = null


## The vegetation budget in prepare_batches: other batches first, the vegetation reach, the instance and triangle caps
## nearest first with the dropped counts, and the engine's cap over everything.
func _test_vegetation_plan() -> void:
	var nodes: Array[MultiMeshInstance3D] = []
	var candidates: Array = []
	# [name, vegetation, items, distance m, triangles per item]
	for spec: Array in [["prop_far", false, 10, 100.0, 12], ["tree_a", true, 100, 20.0, 1000], ["tree_b", true, 300, 300.0, 2000],
			["tree_c", true, 200, 400.0, 1000], ["tree_d", true, 10, 650.0, 1000], ["tree_far", true, 1, 800.0, 1000]]:
		var batch := MultiMeshInstance3D.new()
		batch.name = str(spec[0])
		batch.multimesh = MultiMesh.new()
		batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		batch.multimesh.mesh = BoxMesh.new()
		root.add_child(batch)
		nodes.append(batch)
		candidates.append({"node": batch, "ownership": StaticCasters.Ownership.TRACED_ONLY, "path": batch.name,
			"items": int(spec[2]), "surfaces": 2, "triangles_per_item": int(spec[4]), "vegetation": bool(spec[1]),
			"bounds": AABB(Vector3(float(spec[3]), 0, 0), Vector3.ONE), "coverage": 0.4, "cells": 6})
	# Instance budget 1024: tree_a (200) and tree_b (600) fit, tree_c (400) does not, so tree_d is dropped as well.
	var plan := StaticCasters.prepare_batches(candidates, [], Vector3.ZERO)
	var admitted: Array = (plan.batches as Array).map(func(entry: Dictionary) -> String: return str(entry.path))
	var reasons := {}
	for entry: Dictionary in plan.refused:
		reasons[str(entry.path)] = str(entry.reason)
	check("vegetation plan: other batches first, then trees nearest first within the budget", admitted == ["prop_far",
		"tree_a", "tree_b"], str(admitted))
	check("vegetation plan: the budget drops the farther trees, the reach the farthest", reasons.get("tree_c", "")
		== "multimesh_vegetation_cap" and reasons.get("tree_d", "") == "multimesh_vegetation_cap"
		and reasons.get("tree_far", "") == "multimesh_out_of_reach", str(reasons))
	check("vegetation plan: the summary counts admitted and dropped", plan.vegetation == {"batches": 2, "items": 400,
		"instances": 800, "triangles": 700_000, "dropped_batches": 2, "dropped_items": 210}, str(plan.vegetation))
	check("vegetation plan: entries carry coverage and cells", (plan.batches as Array).all(func(entry: Dictionary) -> bool:
		return not bool(entry.vegetation) or (is_equal_approx(float(entry.coverage), 0.4) and int(entry.cells) == 6)))
	plan = StaticCasters.prepare_batches(candidates, [], Vector3.ZERO, StaticCasters.WORLD_REACH_M,
		StaticCasters.MAX_MULTIMESH_INSTANCES, StaticCasters.VEGETATION_REACH_M, 4096, 350_000)
	admitted = (plan.batches as Array).map(func(entry: Dictionary) -> String: return str(entry.path))
	check("vegetation plan: the triangle budget; a batch alone over it does not block the farther ones",
		admitted == ["prop_far", "tree_a", "tree_c", "tree_d"], str(admitted))
	plan = StaticCasters.prepare_batches(candidates, [], Vector3.ZERO, StaticCasters.WORLD_REACH_M, 500)
	admitted = (plan.batches as Array).map(func(entry: Dictionary) -> String: return str(entry.path))
	check("vegetation plan: the engine's cap still bounds everything", admitted == ["prop_far", "tree_a"], str(admitted))
	for node in nodes:
		node.free()


# --- VQ-RT-E4 stage 2: MultiMesh batches (engine-owned scene with lane patch 0008 only) ---

## A batch of `items` unit boxes 2 m apart along x, drawn with `material`, with a custom AABB (the headless dummy
## renderer computes no MultiMesh AABB). `format_2d` builds 2D transforms.
func _batch(node_name: String, material: Material = null, items := 2, format_2d := false) -> MultiMeshInstance3D:
	var batch := MultiMeshInstance3D.new()
	batch.name = node_name
	var mesh := BoxMesh.new()
	mesh.material = material if material != null else StandardMaterial3D.new()
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D if format_2d else MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = items
	for i in items:
		if format_2d:
			multimesh.set_instance_transform_2d(i, Transform2D(0.0, Vector2(i * 2.0, 0.0)))
		else:
			multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(i * 2.0, 0.5, 0.0)))
	batch.multimesh = multimesh
	batch.custom_aabb = AABB(Vector3(-0.5, 0.0, -0.5), Vector3(maxf(items * 2.0 - 1.0, 1.0), 1.0, 1.0))
	return batch


## A field with the three prop owners under Scenery (and Birds), for batch admission.
func _batch_field() -> Dictionary:
	var field := Node3D.new()
	field.name = "Field"
	var scenery := Node3D.new()
	scenery.name = "Scenery"
	field.add_child(scenery)
	var owners := {}
	for owner_name: String in ["Population", "ParkedAircraft", "AirfieldDetail", "Birds", "ImportedVegetationBatches"]:
		var owner := Node3D.new()
		owner.name = owner_name
		scenery.add_child(owner)
		owners[owner_name] = owner
	return {"field": field, "scenery": scenery, "owners": owners}


## batch_reason of `batch` added under `owner_name` ("" = directly under the field); the batch is freed again.
func _batch_reason(built: Dictionary, batch: MultiMeshInstance3D, owner_name := "ParkedAircraft", native := false,
		setup := Callable(), engine_rules := false) -> String:
	var parent: Node = built.owners[owner_name] if owner_name != "" else built.field
	parent.add_child(batch)
	if setup.is_valid():
		setup.call(batch)
	var reason := StaticCasters.batch_reason(batch, built.field, owner_name if owner_name in StaticCasters.MULTIMESH_OWNERS
		else "", [], native, {}, engine_rules)
	batch.free()
	return reason


func _test_batch_admission() -> void:
	var built := _batch_field()
	var field: Node3D = built.field
	root.add_child(field)
	await process_frame
	check("batch: an opaque 3D batch under a prop owner is admitted", _batch_reason(built, _batch("stik")) == "")
	check("batch: 2D transforms are refused", _batch_reason(built, _batch("flat", null, 2, true)) == "multimesh_2d")
	var scissor := StandardMaterial3D.new()
	scissor.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	check("batch: alpha scissor is refused", _batch_reason(built, _batch("cut", scissor)) == "multimesh_alpha")
	var blended := StandardMaterial3D.new()
	blended.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	check("batch: a batch of blended surfaces only casts nothing", _batch_reason(built, _batch("glass", blended))
		== "multimesh_no_casting_surface")
	var canopy := func(batch: MultiMeshInstance3D) -> void: batch.multimesh.mesh = _quad_mesh(true)
	check("batch: one blended surface beside a casting one is left to the engine", _batch_reason(built, _batch("extra"),
		"ParkedAircraft", false, canopy) == "")
	var mixed := _batch("extra")
	mixed.multimesh.mesh = _quad_mesh(true)
	var casting := StaticCasters.batch_casting(mixed)
	check("batch: only the casting surface counts (TLAS instances, triangles)", int(casting.surfaces) == 1
		and int(casting.triangles) == 2, str(casting))
	mixed.free()
	var waving := _shader("shader_type spatial;\nvoid vertex() {\n\tVERTEX.x += INSTANCE_CUSTOM.x;\n}\n")
	check("batch: a vertex-displacing shader is refused", _batch_reason(built, _batch("sway", waving)) == "multimesh_vertex_shader")
	var off := func(batch: MultiMeshInstance3D) -> void: batch.cast_shadow = OFF
	check("batch: cast_shadow Off is admitted (traced only)", _batch_reason(built, _batch("parked"), "ParkedAircraft",
		false, off) == "")
	check("batch: flat items are refused", _batch_reason(built, _batch("mats"), "AirfieldDetail", false,
		func(batch: MultiMeshInstance3D) -> void: (batch.multimesh.mesh as BoxMesh).size = Vector3(1, 0.01, 1)) == "multimesh_flat")
	check("batch: ground overlays are refused by name", _batch_reason(built, _batch("contact_marks"), "AirfieldDetail")
		== "multimesh_ground_overlay")
	check("batch: a field-policy caster is judged without its cast setting", _batch_reason(built, _batch("parked"),
		"ParkedAircraft", true, off) == "")
	var person := _batch("standing_casual_shirt_0")
	person.set_meta("source_asset", "standing")
	check("batch: people are refused", _batch_reason(built, person, "Population") == "multimesh_population")
	var person_material := ShaderMaterial.new()
	person_material.shader = load(StaticCasters.PEOPLE_SHADER)
	check("batch: the people's shader is refused as population", _batch_reason(built,
		_batch("someone_0", person_material), "Population") == "multimesh_population")
	check("batch: the real people's shader also moves vertices", StaticCasters.displaces_vertices(
		StaticCasters.shader_code(load(StaticCasters.PEOPLE_SHADER) as Shader)))
	# VQ-RT-M1a: engine rules admit people by the explicit allow-rule only.
	var engine_person := _batch("standing_woman_tee_0", person_material)
	engine_person.set_meta("source_asset", "standing")
	check("people, engine rules: the people's shader (alpha cut, vertex motion) is admitted", _batch_reason(built,
		engine_person, "Population", false, Callable(), true) == "")
	check("people, engine rules: a field-policy native people batch keeps its shadow-map shadow", _batch_reason(built,
		_batch("pilot_polo_0", person_material), "Population", true, Callable(), true) == "multimesh_population_native")
	check("people, engine rules: people outside Population are refused", _batch_reason(built,
		_batch("someone_0", person_material), "AirfieldDetail", false, Callable(), true) == "multimesh_population")
	var cut_extra := func(batch: MultiMeshInstance3D) -> void:
		var mesh := _quad_mesh(true)
		mesh.surface_set_material(0, person_material)
		mesh.surface_set_material(1, scissor)
		batch.multimesh.mesh = mesh
	check("people, engine rules: another alpha-tested material in a people batch still refuses", _batch_reason(built,
		_batch("someone_0", person_material), "Population", false, cut_extra, true) == "multimesh_alpha")
	check("people, engine rules: other alpha-tested and vertex-displacing batches are still refused",
		_batch_reason(built, _batch("cut", scissor), "ParkedAircraft", false, Callable(), true) == "multimesh_alpha"
		and _batch_reason(built, _batch("sway", waving), "AirfieldDetail", false, Callable(), true) == "multimesh_vertex_shader")
	var people_casting := _batch("someone_0", person_material)
	var counted := StaticCasters.batch_casting(people_casting, {}, true)
	check("people: the people's surface counts as casting, solid", int(counted.surfaces) == 1 and int(counted.triangles) == 12
		and int(StaticCasters.batch_casting(people_casting).surfaces) == 0, str(counted))
	people_casting.free()
	check("batch: vegetation under a prop owner is refused", _batch_reason(built, _batch("flower_0"), "AirfieldDetail")
		== "multimesh_vegetation")
	check("batch: vegetation owners are refused", _batch_reason(built, _batch("maple_tree_Part_00"),
		"ImportedVegetationBatches") == "multimesh_vegetation")
	check("batch: birds are refused", _batch_reason(built, _batch("Birds_small"), "Birds") == "multimesh_birds")
	check("batch: a batch of any other owner is refused", _batch_reason(built, _batch("Crates"), "") == "multimesh_owner")
	check("batch: hidden batches are refused", _batch_reason(built, _batch("parked"), "ParkedAircraft", false,
		func(batch: MultiMeshInstance3D) -> void: batch.visible = false) == "multimesh_hidden")
	check("batch: a far cut-off alone is admitted", _batch_reason(built, _batch("parked"), "ParkedAircraft", false,
		func(batch: MultiMeshInstance3D) -> void: batch.visibility_range_end = 350.0) == "")
	check("batch: a range that begins above zero is a LOD level", _batch_reason(built, _batch("parked"), "ParkedAircraft",
		false, func(batch: MultiMeshInstance3D) -> void: batch.visibility_range_begin = 50.0) == "multimesh_visibility_range_lod")
	var far_level := MeshInstance3D.new()
	far_level.visibility_range_begin = 350.0
	(built.owners.ParkedAircraft as Node).add_child(far_level)
	check("batch: a cut-off with a complementary sibling is a LOD set", _batch_reason(built, _batch("parked"),
		"ParkedAircraft", false, func(batch: MultiMeshInstance3D) -> void: batch.visibility_range_end = 350.0)
		== "multimesh_visibility_range_lod")
	far_level.free()
	check("batch: a batch that draws no item is refused", _batch_reason(built, _batch("parked"), "ParkedAircraft", false,
		func(batch: MultiMeshInstance3D) -> void: batch.multimesh.visible_instance_count = 0) == "multimesh_empty")
	check("batch: overlays are refused", _batch_reason(built, _batch("parked"), "ParkedAircraft", false,
		func(batch: MultiMeshInstance3D) -> void: batch.material_overlay = StandardMaterial3D.new()) == "multimesh_overlay")
	var turbine := Node3D.new()
	turbine.name = "Turbine"
	turbine.add_child(AnimationPlayer.new())
	(built.owners.AirfieldDetail as Node).add_child(turbine)
	var blades := _batch("blades")
	turbine.add_child(blades)
	check("batch: an animated subtree is refused", StaticCasters.batch_reason(blades, field, "AirfieldDetail")
		== "multimesh_animated:animation_player")
	var partial := _batch("partial", null, 5)
	check("batch: items follow the instance count", StaticCasters.batch_items(partial.multimesh) == 5)
	partial.multimesh.visible_instance_count = 3
	check("batch: -1 draws every item, a visible count limits them", StaticCasters.batch_items(partial.multimesh) == 3)
	partial.free()
	field.free()


## Engine rules for meshes: a node refused only for cast_shadow Off is TRACED_ONLY; flat pieces, ground overlays,
## alpha-tested and vertex-displacing surfaces and LOD sets are refused; a far cut-off is admitted. Script rules unchanged.
func _test_traced_only() -> void:
	var field := Node3D.new()
	field.name = "Field"
	var scenery := Node3D.new()
	scenery.name = "Scenery"
	field.add_child(scenery)
	var cell := _box("cell_9_9", StandardMaterial3D.new())
	cell.cast_shadow = OFF
	cell.position = Vector3(10, 1, 0)
	scenery.add_child(cell)
	var flat := MeshInstance3D.new()
	flat.name = "cell_8_8"
	flat.mesh = _quad_mesh()
	flat.cast_shadow = OFF
	scenery.add_child(flat)
	var marking := _box("RunwayMarking", StandardMaterial3D.new())
	marking.cast_shadow = OFF
	scenery.add_child(marking)
	var scissor := StandardMaterial3D.new()
	scissor.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	var fence := _box("Fence", scissor)
	fence.cast_shadow = OFF
	scenery.add_child(fence)
	var banner := _box("Banner", _shader("shader_type spatial;\nvoid vertex() {\n\tVERTEX.y += 0.1;\n}\n"))
	banner.cast_shadow = OFF
	scenery.add_child(banner)
	var house := Node3D.new()
	house.name = "House"
	scenery.add_child(house)
	var near_level := _box("near", StandardMaterial3D.new())
	near_level.visibility_range_end = 60.0
	house.add_child(near_level)
	var far_level := _box("far", StandardMaterial3D.new())
	far_level.visibility_range_begin = 60.0
	house.add_child(far_level)
	var tower := _box("Tower", StandardMaterial3D.new())
	tower.visibility_range_end = 300.0
	tower.position = Vector3(-10, 1, 0)
	scenery.add_child(tower)
	var barn := _box("Barn", StandardMaterial3D.new())
	barn.cast_shadow = OFF
	barn.position = Vector3(500, 1, 0)
	scenery.add_child(barn)
	root.add_child(field)
	await process_frame
	var reasons_of := func(collected: Dictionary) -> Dictionary:
		var reasons := {}
		for entry: Dictionary in collected.refused:
			reasons[str(entry.path).trim_prefix("Scenery/")] = str(entry.reason)
		return reasons
	var classes_of := func(collected: Dictionary) -> Dictionary:
		var classes := {}
		for entry: Dictionary in collected.candidates:
			classes[str((entry.node as Node).name)] = ["shared", "exclusive", "traced_only"][int(entry.ownership)]
		return classes
	var script := StaticCasters.collect(field)
	var engine := StaticCasters.collect(field, false, true)
	var script_reasons: Dictionary = reasons_of.call(script)
	check("traced only, script rules: cast Off and ranges still refuse", (classes_of.call(script) as Dictionary).is_empty()
		and script_reasons.get("cell_9_9", "") == "cast_shadow_off" and script_reasons.get("Tower", "") == "visibility_range"
		and script_reasons.get("House/far", "") == "visibility_range", str(script_reasons))
	var classes: Dictionary = classes_of.call(engine)
	check("traced only, engine rules: a cast-Off node is traced only, a far cut-off is shared", classes == {
		"cell_9_9": "traced_only", "Tower": "shared", "Barn": "traced_only"}, str(classes))
	var reasons: Dictionary = reasons_of.call(engine)
	check("traced only: flat pieces and ground overlays are refused", reasons.get("cell_8_8", "") == "flat"
		and reasons.get("RunwayMarking", "") == "ground_overlay", str(reasons))
	check("traced only: alpha-tested and vertex-displacing nodes are refused", reasons.get("Fence", "") == "alpha_tested"
		and reasons.get("Banner", "") == "vertex_displacement", str(reasons))
	check("traced only: both levels of a LOD set are refused", reasons.get("House/near", "") == "visibility_range_lod"
		and reasons.get("House/far", "") == "visibility_range_lod", str(reasons))
	var plan := StaticCasters.prepare(engine, Vector3.ZERO, StaticCasters.WORLD_REACH_M, true)
	var listed: Array = (plan.nodes as Array).map(func(entry: Dictionary) -> String:
		return "%s:%s" % [(entry.node as Node).name, "traced_only" if entry.traced_only else ("exclusive" if entry.exclusive else "shared")])
	listed.sort()
	var plan_reasons := {}
	for entry: Dictionary in plan.refused:
		plan_reasons[str(entry.path)] = str(entry.reason)
	check("traced only: the engine plan lists nodes without chunks, within the reach", listed == ["Tower:shared",
		"cell_9_9:traced_only"] and (plan.chunks as Array).is_empty() and plan_reasons.get("Barn", "") == "out_of_reach"
		and int(plan.triangles) == 24 and plan.error == "", "%s %s" % [str(listed), str(plan_reasons)])
	var script_plan := StaticCasters.prepare(script, Vector3.ZERO)
	check("traced only: the script plan is unchanged (no traced-only node, chunks built)", (script_plan.nodes as Array).is_empty()
		and not script_plan.has("engine_rules"))
	field.free()


## Reach, nearest-first order and the engine's instance cap.
func _test_batch_plan() -> void:
	var candidates: Array = []
	var nodes: Array[MultiMeshInstance3D] = []
	# items x surfaces: 1000, 3000 and 1000 instances at 10, 20 and 30 m; one batch 200 m away.
	for spec: Array in [["near", 1000, 10.0], ["middle", 3000, 20.0], ["far", 1000, 30.0], ["remote", 2, 200.0]]:
		var batch := MultiMeshInstance3D.new()
		batch.name = str(spec[0])
		batch.multimesh = MultiMesh.new()
		batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		batch.multimesh.mesh = BoxMesh.new()
		root.add_child(batch)
		nodes.append(batch)
		candidates.append({"node": batch, "ownership": StaticCasters.Ownership.SHARED, "path": batch.name,
			"items": int(spec[1]), "surfaces": 1, "triangles_per_item": 12,
			"bounds": AABB(Vector3(float(spec[2]), 0, 0), Vector3.ONE)})
	var refused := [{"node": null, "path": "x", "reason": "multimesh_cast_off"}]
	var plan := StaticCasters.prepare_batches(candidates, refused, Vector3.ZERO)
	var reasons := {}
	for entry: Dictionary in plan.refused:
		reasons[str(entry.path)] = str(entry.reason)
	var admitted: Array = (plan.batches as Array).map(func(entry: Dictionary) -> String: return str(entry.path))
	check("plan: nearest first within the 4096-instance cap", admitted == ["near", "middle"], str(admitted))
	check("plan: the batch beyond the cap is refused, beyond reach too", reasons.get("far", "") == "multimesh_cap"
		and reasons.get("remote", "") == "multimesh_out_of_reach" and reasons.get("x", "") == "multimesh_cast_off", str(reasons))
	check("plan: totals", int(plan.items) == 4000 and int(plan.instances) == 4000 and int(plan.triangles) == 48000
		and int(plan.batches[0].triangles) == 12000, str(plan.items))
	candidates[1].surfaces = 2 # 6000 instances alone: over the cap, but it does not block the farther batch
	plan = StaticCasters.prepare_batches(candidates, [], Vector3.ZERO)
	admitted = (plan.batches as Array).map(func(entry: Dictionary) -> String: return str(entry.path))
	check("plan: a single batch over the cap is refused alone", admitted == ["near", "far"], str(admitted))
	for node in nodes:
		node.free()


## SHARED and EXCLUSIVE on the real projected cue manager and shadow policy (_ownership_field): parked aircraft and cars
## draw contact decals in one shared mesh (EXCLUSIVE), a prop batch with no cue is SHARED, the people batch (whose cue
## the cell projector draws) is refused, and the mesh path is the same with and without batches.
func _test_batch_classes() -> void:
	for technique: String in ["auto", "native"]:
		ShadowSettings.apply({"shadow_technique": technique})
		var built := _ownership_field()
		var field: Node3D = built.field
		var scenery := field.get_node("Scenery")
		var parked_owner := Node3D.new()
		parked_owner.name = "ParkedAircraft"
		scenery.add_child(parked_owner)
		var parked := _batch("jensen-das-ugly-stik-60_assembled_west")
		parked.position = Vector3(5, 0, 5)
		parked_owner.add_child(parked)
		var car := _batch("sedan_0")
		car.set_meta("source_asset", "sedan")
		car.position = Vector3(-5, 0, 5)
		scenery.get_node("Population").add_child(car)
		var detail := Node3D.new()
		detail.name = "AirfieldDetail"
		scenery.add_child(detail)
		var rock := _batch("rock_0", null, 3)
		rock.position = Vector3(0, 0, -8)
		detail.add_child(rock)
		var hatch := _batch("hatch_0")
		hatch.cast_shadow = OFF # as the builders leave cars and parked aircraft: traced only
		hatch.position = Vector3(-8, 0, -5)
		scenery.get_node("Population").add_child(hatch)
		root.add_child(field)
		await process_frame
		var plain := StaticCasters.collect(field)
		var with_batches := StaticCasters.collect(field, true)
		var classes := {}
		for entry: Dictionary in with_batches.multimesh:
			classes[(entry.node as Node).name] = ["shared", "exclusive", "traced_only"][int(entry.ownership)]
		var refused := {}
		for entry: Dictionary in with_batches.multimesh_refused:
			refused[(entry.node as Node).name] = entry.reason
		check("classes %s: casting parked aircraft and cars exclusive, the prop batch shared, cast Off traced only" % technique,
			classes == {"jensen-das-ugly-stik-60_assembled_west": "exclusive", "sedan_0": "exclusive", "rock_0": "shared",
			"hatch_0": "traced_only"}, str(classes))
		check("classes %s: the people batch is refused" % technique, refused.get("pilot_0", "") == "multimesh_population",
			str(refused))
		var same: bool = plain.candidates.size() == with_batches.candidates.size() and _same(plain.sources, with_batches.sources)
		for i in mini(plain.candidates.size(), with_batches.candidates.size()):
			same = same and plain.candidates[i].node == with_batches.candidates[i].node \
				and plain.candidates[i].ownership == with_batches.candidates[i].ownership
		check("classes %s: the mesh path is unchanged and no batch adds a cue source" % technique, same
			and not plain.has("multimesh"), "%d %d" % [plain.candidates.size(), with_batches.candidates.size()])
		var mesh_refusals: Array = with_batches.refused.filter(func(entry: Dictionary) -> bool: return entry.reason == "multimesh")
		check("classes %s: with batches allowed no mesh-path multimesh refusal is listed" % technique, mesh_refusals.is_empty())
		var plan := StaticCasters.prepare(with_batches, Vector3.ZERO)
		var listed: Array = (plan.multimesh.batches as Array).map(func(entry: Dictionary) -> String: return str(entry.path))
		listed.sort()
		check("classes %s: the plan lists the batches apart from the chunks" % technique, listed == ["Scenery/AirfieldDetail/rock_0",
			"Scenery/ParkedAircraft/jensen-das-ugly-stik-60_assembled_west", "Scenery/Population/hatch_0",
			"Scenery/Population/sedan_0"] and int(plan.multimesh.items) == 9 and int(plan.multimesh.triangles) == 9 * 12
			and _same(plan.sources, StaticCasters.prepare(plain, Vector3.ZERO).sources), str(listed))
		await _check_people_classes(technique, field, plain)
		field.free()
	ShadowSettings.apply({"shadow_technique": "auto"})


## VQ-RT-M1a on the real cue manager and policy of `_ownership_field` (its pilot_0 batch is drawn by the people cell's
## cue and is a policy native caster), with people added after the cues were built: engine rules admit the people
## batches as traced only (a far standing person, a worker next to the people cell) and list the standing person whose
## item meets the people cell's cue as exclusive too; the native batch and the script rules refuse; the cue sources
## are unchanged.
func _check_people_classes(technique: String, field: Node3D, plain: Dictionary) -> void:
	var population := field.get_node("Scenery/Population")
	var person_material := ShaderMaterial.new()
	person_material.shader = load(StaticCasters.PEOPLE_SHADER)
	var added: Array[Node] = []
	for spec: Array in [["standing_far_0", "standing", Vector3(40, 0, 40)], ["standing_near_0", "standing", Vector3(1.5, 0, 0)],
			["working_near_0", "working", Vector3(1.5, 0, 0)]]:
		var person := _batch(str(spec[0]), person_material, 1)
		var placed := Transform3D(Basis.IDENTITY, (spec[2] as Vector3) + Vector3(0, 0.5, 0))
		person.multimesh.set_instance_transform(0, placed)
		person.custom_aabb = AABB(placed.origin - Vector3(0.5, 0.5, 0.5), Vector3.ONE)
		person.cast_shadow = OFF
		person.set_meta("source_asset", spec[1])
		person.set_meta("instance_transforms", [placed] as Array[Transform3D])
		population.add_child(person)
		added.append(person)
	await process_frame
	var engine := StaticCasters.collect(field, true, true)
	var classes := {}
	var cue_drawn := {}
	for entry: Dictionary in engine.multimesh:
		if bool(entry.get("people", false)):
			classes[str((entry.node as Node).name)] = ["shared", "exclusive", "traced_only"][int(entry.ownership)]
			cue_drawn[str((entry.node as Node).name)] = bool(entry.cue_drawn)
	var refused := {}
	for entry: Dictionary in engine.multimesh_refused:
		refused[str((entry.node as Node).name)] = entry.reason
	check("people %s: engine rules admit the people batches as traced only" % technique, classes == {"standing_far_0":
		"traced_only", "standing_near_0": "traced_only", "working_near_0": "traced_only"}, str(classes))
	check("people %s: only the standing person a people cue may draw is gated on the cues" % technique, cue_drawn == {
		"standing_far_0": false, "standing_near_0": true, "working_near_0": false}, str(cue_drawn))
	check("people %s: the policy's native people batch is refused" % technique,
		refused.get("pilot_0", "") == "multimesh_population_native", str(refused))
	var script := StaticCasters.collect(field, true)
	var script_people: Array = (script.multimesh as Array).filter(func(entry: Dictionary) -> bool:
		return StaticCasters.is_person(entry.node))
	check("people %s: the script rules admit no people" % technique, script_people.is_empty())
	check("people %s: no people batch adds or removes a cue source" % technique, _same(plain.sources, engine.sources))
	var plan := StaticCasters.prepare(engine, Vector3.ZERO, StaticCasters.WORLD_REACH_M, true)
	var flags := {}
	for entry: Dictionary in plan.multimesh.batches:
		if bool(entry.people):
			flags[str((entry.node as Node).name)] = "%s%s" % ["traced_only" if entry.traced_only else "owned",
				"+exclusive" if entry.exclusive else ""]
	check("people %s: the plan never owns people and gates the cue-drawn one" % technique, flags == {"standing_far_0":
		"traced_only", "standing_near_0": "traced_only+exclusive", "working_near_0": "traced_only"}, str(flags))
	for node in added:
		node.free()


## The Club field built headless, under the engine rules: which nodes and batches the engine-owned scene would trace
## (printed for the GPU run) and the safety properties: no people, vegetation or birds, every batch judged once, every
## node the script rules admit admitted with the same class. The dummy renderer has no MultiMesh AABB, so batches the
## builders leave without one get the AABB the engine would compute, from the builders' own placements.
func _test_club_census() -> void:
	var had_scenery := OS.has_environment("OPENRC_SCENERY")
	var original_scenery := OS.get_environment("OPENRC_SCENERY")
	OS.set_environment("OPENRC_SCENERY", "on")
	var loaded := FieldLoader.load_from(FieldLoader.DEFAULT_PATH)
	check("census: the Club field data loads", bool(loaded.get("ok", false)))
	if bool(loaded.get("ok", false)):
		for technique: String in ["auto", "native"]:
			ShadowSettings.apply({"shadow_technique": technique})
			var field: Node3D = FieldBuilder.build(loaded.field, Spec.ATMOSPHERE.duplicate(true))
			root.add_child(field)
			await process_frame
			await process_frame
			var emulated := _emulate_batch_bounds(field)
			var pilot: Dictionary = loaded.field.pilot
			var observer := Vector3(float(pilot.east), float(pilot.get("eye_height", 1.7)), -float(pilot.north))
			# VQ-RT-M1b: as without coverage marks (VQ-RT-M1a) first, then with them.
			StaticCasters.coverage_api = false
			var before := StaticCasters.prepare(StaticCasters.collect(field, true, true), observer, StaticCasters.WORLD_REACH_M, true)
			var plants_before: Array = (before.multimesh.batches as Array).filter(func(entry: Dictionary) -> bool:
				return str(entry.path).containsn("vegetation") or str(entry.path).containsn("tree"))
			check("census %s: without coverage marks no vegetation is admitted (VQ-RT-M1a)" % technique,
				plants_before.is_empty() and not (before.nodes as Array).any(func(entry: Dictionary) -> bool:
					return bool(entry.get("vegetation", false))))
			StaticCasters.coverage_api = true
			var collected := StaticCasters.collect(field, true, true)
			var plan := StaticCasters.prepare(collected, observer, StaticCasters.WORLD_REACH_M, true)
			var batches: Dictionary = plan.multimesh
			var judged := {}
			var all_batches := field.find_children("*", "MultiMeshInstance3D", true, false)
			var unsafe: Array[String] = []
			for entry: Dictionary in batches.batches:
				judged[entry.node] = int(judged.get(entry.node, 0)) + 1
				var batch := entry.node as MultiMeshInstance3D
				# VQ-RT-M1a: people only as traced-only batches (never owned). VQ-RT-M1b: plants only as the builder's trees.
				var plant := str(entry.path).containsn("vegetation") or str(entry.path).containsn("tree")
				if (StaticCasters.is_person(batch) and not (bool(entry.people) and bool(entry.traced_only))) \
						or (plant and not (bool(entry.vegetation) and StaticCasters.vegetation_class_reason(batch).is_empty())) \
						or str(entry.path).contains("Birds"):
					unsafe.append(str(entry.path))
			for entry: Dictionary in batches.refused:
				judged[entry.node] = int(judged.get(entry.node, 0)) + 1
			var once := judged.size() == all_batches.size() and judged.values().all(func(count: int) -> bool: return count == 1)
			check("census %s: every batch is judged exactly once" % technique, once, "%d of %d" % [judged.size(), all_batches.size()])
			check("census %s: no bird or non-tree plant batch is admitted, people only as traced only" % technique,
				unsafe.is_empty(), str(unsafe))
			_check_people_census(technique, field, plan)
			_check_vegetation_census(technique, field, observer, plan)
			_check_whole_field_census(technique, field, observer, plan)
			# A front cell can fit inside the default reach. Check the full bounds independently of its name.
			StaticCasters.vegetation_reach_limit_m = StaticCasters.VEGETATION_REACH_DEFAULT_M
			var near := StaticCasters.prepare(StaticCasters.collect(field, true, true), observer, StaticCasters.WORLD_REACH_M, true)
			StaticCasters.vegetation_reach_limit_m = StaticCasters.VEGETATION_REACH_M
			var near_trees: Array = (near.multimesh.batches as Array).filter(func(entry: Dictionary) -> bool: return bool(entry.vegetation))
			var near_hedges: Array = (near.nodes as Array).filter(func(entry: Dictionary) -> bool: return bool(entry.get("vegetation", false)))
			var full_hedges: Array = (plan.nodes as Array).filter(func(entry: Dictionary) -> bool: return bool(entry.get("vegetation", false)))
			print("  default reach %s: %d tree batches, %d items, %d TLAS instances, %d triangles; %d hedge meshes" % [technique,
				near_trees.size(), int(near.multimesh.vegetation.items), int(near.multimesh.vegetation.instances),
				int(near.multimesh.vegetation.triangles), near_hedges.size()])
			var expected_trees: Array = []
			for tree: Dictionary in batches.batches:
				if not bool(tree.vegetation):
					continue
				var box: AABB = tree.bounds
				var farthest := (box.get_center() - observer).abs() + box.size * 0.5
				if Vector2(farthest.x, farthest.z).length() <= StaticCasters.VEGETATION_REACH_DEFAULT_M:
					expected_trees.append(tree.node)
			check("census %s: default reach keeps exactly the tree batches within its radius" % technique,
				near_trees.size() == expected_trees.size() and near_trees.all(func(entry: Dictionary) -> bool:
					return entry.node in expected_trees) and near_trees.any(func(entry: Dictionary) -> bool:
					return str(entry.path).begins_with("Scenery/ImportedVegetationBatches")),
				"%d of %d" % [near_trees.size(), expected_trees.size()])
			check("census %s: the hedge keeps the full reach" % technique, near_hedges.size() == full_hedges.size()
				and not near_hedges.is_empty(), "%d of %d" % [near_hedges.size(), full_hedges.size()])
			StaticCasters.coverage_api = null
			var script_plan := StaticCasters.prepare(StaticCasters.collect(field), observer)
			var engine_classes := {}
			for entry: Dictionary in plan.nodes:
				engine_classes[entry.node] = "exclusive" if entry.exclusive else ("traced_only" if entry.traced_only else "shared")
			var kept := true
			for entry: Dictionary in script_plan.nodes:
				kept = kept and engine_classes.get(entry.node, "") == ("exclusive" if entry.exclusive else "shared")
			check("census %s: every node of the script plan keeps its class under the engine rules" % technique, kept,
				"%s vs %s" % [str(script_plan.admitted_paths), str(plan.admitted_paths)])
			_print_census(technique, field, observer, plan, emulated)
			field.free()
			await process_frame
			await process_frame
	if had_scenery:
		OS.set_environment("OPENRC_SCENERY", original_scenery)
	else:
		OS.unset_environment("OPENRC_SCENERY")
	ShadowSettings.apply({"shadow_technique": "auto"})


## Whole field on the Club (the full mode, static_casters.gd header): beside the projected cues the two cue cells with
## people, both pit shelters and the policy's nine people batches are traced, each cue with all the people it may
## draw; everything else keeps its class, and the in-field trees keep their hull and shadow-map shadow.
func _check_whole_field_census(technique: String, field: Node3D, observer: Vector3, plan: Dictionary) -> void:
	var whole := StaticCasters.prepare(StaticCasters.collect(field, true, true, true), observer, StaticCasters.WORLD_REACH_M, true)
	var classes := {}
	for entry: Dictionary in plan.nodes:
		classes[entry.node] = [entry.exclusive, entry.traced_only]
	var same_nodes := true
	var added: Array[String] = []
	var traced_nodes: Array[String] = []
	for entry: Dictionary in whole.nodes:
		if not classes.has(entry.node):
			# VQ-RT-S9: the whole field adds the windsock's rigid hardware (its sock is stood in for by motion proxies).
			added.append("%s/%s%s" % [entry.node.get_parent().name, entry.node.name, " exclusive" if bool(entry.exclusive) else ""])
			continue
		same_nodes = same_nodes and classes.get(entry.node) == [entry.exclusive, entry.traced_only]
		if bool(entry.exclusive) and bool(entry.whole_field):
			traced_nodes.append(str(entry.node.name))
	traced_nodes.sort()
	added.sort()
	same_nodes = same_nodes and (whole.nodes as Array).size() == (plan.nodes as Array).size() + added.size()
	check("census %s whole field: every node keeps its class" % technique, same_nodes)
	check("census %s whole field: the only additions are the windsock's support and basket, shared" % technique,
		added == ["windsock/Basket", "windsock/Support"], str(added))
	var sock_refusal: Array = (StaticCasters.collect(field, true, true, true).refused as Array).filter(
		func(entry: Dictionary) -> bool: return str(entry.path).ends_with("windsock/Fabric"))
	check("census %s whole field: the sock is refused for its motion proxies" % technique,
		sock_refusal.size() == 1 and str(sock_refusal[0].reason) == StaticCasters.MOTION_PROXY_REASON, str(sock_refusal))
	check("census %s whole field: both cue cells with people and both pit shelters are traced beside the cues" % technique,
		traced_nodes == ["PitShelter_prop_pit-shelters_00", "PitShelter_prop_pit-shelters_01", "cell_-1_-1", "cell_-1_0"],
		str(traced_nodes))
	var known := {}
	for entry: Dictionary in plan.multimesh.batches:
		known[entry.node] = true
	var joined: Array[String] = []
	var kept_trees := 0
	var others_changed := false
	for entry: Dictionary in whole.multimesh.batches:
		if not known.has(entry.node):
			joined.append("%s%s" % [str(entry.path).get_file(), "" if bool(entry.people) and bool(entry.auto_only)
				and bool(entry.traced_only) and bool(entry.whole_field) else " (wrong class)"])
		elif bool(entry.exclusive) and bool(entry.vegetation):
			kept_trees += 1 if not bool(entry.whole_field) else 0
			others_changed = others_changed or bool(entry.whole_field)
	joined.sort()
	check("census %s whole field: the policy's nine people batches join for the cues-shown state" % technique, joined == [
		"pilot_pilot_polo_detailed_0", "pilot_pilot_veteran_detailed_0", "pilot_pilot_woman_detailed_0", "sitting_veteran_cap_0", "sitting_woman_tee_0",
		"standing_casual_jacket_detailed_0", "standing_casual_shirt_0", "standing_mechanic_overalls_detailed_0", "standing_woman_tee_0"],
		str(joined))
	check("census %s whole field: the in-field trees keep their hull and shadow-map shadow" % technique,
		kept_trees > 0 and not others_changed, str(kept_trees))
	check("census %s whole field: both people cues can be hidden, none is kept" % technique,
		whole.whole_field == {"nodes": 4, "batches": 9, "people_cues": 2, "people_cues_kept": 0}
		and (whole.people_sources as Array).size() == 2, str(whole.whole_field))
	check("census %s whole field: within the engine's instance cap" % technique,
		int(whole.multimesh.instances) <= StaticCasters.MAX_MULTIMESH_INSTANCES, str(whole.multimesh.instances))
	print("  whole field %s: %d nodes, %d batches, %d items, %d TLAS instances from batches, %d instanced triangles (before: %d batches, %d instances, %d triangles)" % [
		technique, (whole.nodes as Array).size(), (whole.multimesh.batches as Array).size(), int(whole.multimesh.items),
		int(whole.multimesh.instances), int(whole.multimesh.triangles), (plan.multimesh.batches as Array).size(),
		int(plan.multimesh.instances), int(plan.multimesh.triangles)])


## VQ-RT-M1a on the Club field: every people batch is admitted or refused with a people reason; prints the people census
## (batches, items, TLAS instances, triangles, the cue-gated ones, refusals by reason, reflection colours); the people's
## contact patch does not follow the sun (so it stays while people are traced); the script rules admit no people.
func _check_people_census(technique: String, field: Node3D, plan: Dictionary) -> void:
	var people: Array = (plan.multimesh.batches as Array).filter(func(entry: Dictionary) -> bool: return bool(entry.people))
	var refused: Array = (plan.multimesh.refused as Array).filter(func(entry: Dictionary) -> bool:
		return is_instance_valid(entry.node) and StaticCasters.is_person(entry.node as MultiMeshInstance3D))
	var population := field.get_node_or_null("Scenery/Population")
	var all_people: Array = (population.get_children() if population != null else []).filter(func(node: Node) -> bool:
		return node is MultiMeshInstance3D and StaticCasters.is_person(node as MultiMeshInstance3D))
	check("people census %s: every people batch is judged" % technique, people.size() + refused.size() == all_people.size()
		and not all_people.is_empty(), "%d + %d of %d" % [people.size(), refused.size(), all_people.size()])
	var items := 0
	var instances := 0
	var triangles := 0
	var gated := 0
	var colors: Array[String] = []
	for entry: Dictionary in people:
		items += int(entry.items)
		instances += int(entry.instances)
		triangles += int(entry.triangles)
		gated += 1 if bool(entry.exclusive) else 0
		var resolved := CasterColor.resolve(entry.node as MultiMeshInstance3D)
		colors.append("%s=%s%s" % [(entry.node as Node).name, (resolved.color as Color).to_html(false),
			" (fallback)" if bool(resolved.fallback) else ""])
	var reasons := {}
	for entry: Dictionary in refused:
		reasons[entry.reason] = int(reasons.get(entry.reason, 0)) + 1
	check("people census %s: admitted people are traced only, refusals have people or reach/cap reasons" % technique,
		people.all(func(entry: Dictionary) -> bool: return bool(entry.traced_only))
		and reasons.keys().all(func(reason: String) -> bool: return reason in ["multimesh_population_native",
			"multimesh_out_of_reach", "multimesh_cap"]), str(reasons))
	check("people census %s: every admitted people batch has an outfit colour" % technique,
		not colors.any(func(text: String) -> bool: return text.ends_with("(fallback)")), str(colors))
	print("RT people census (%s): %d of %d batches admitted, %d items, %d TLAS instances, %d triangles; %d gated on the projected cues; refused %s" % [
		technique, people.size(), all_people.size(), items, instances, triangles, gated, str(reasons)])
	for entry: Dictionary in people:
		print("  people %s: %d items x %d triangles%s" % [entry.path, int(entry.items), int(entry.triangles_per_item),
			", gated" if bool(entry.exclusive) else ""])
	for entry: Dictionary in refused:
		print("  people refused %s: %s" % [entry.path, entry.reason])
	print("  people colours: ", ", ".join(colors))
	var script_people: Array = (StaticCasters.collect(field, true).multimesh as Array).filter(func(entry: Dictionary) -> bool:
		return StaticCasters.is_person(entry.node))
	check("people census %s: the script rules admit no people" % technique, script_people.is_empty())
	var low := MeshKit.new()
	var high := MeshKit.new()
	var spot := Transform3D(Basis.IDENTITY, Vector3(3, 0, 4))
	GroundFeatures.contact_shadow(low, spot, Vector3(0.6, 1.8, 0.4), "person", Vector3(0.9, 0.2, 0.3).normalized())
	GroundFeatures.contact_shadow(high, spot, Vector3(0.6, 1.8, 0.4), "person", Vector3(-0.2, 0.95, -0.1).normalized())
	check("people census %s: the person contact patch does not follow the sun (kept while traced)" % technique,
		low.verts == high.verts and not low.verts.is_empty())
	var contacts := field.get_node_or_null("Scenery/PopulationContacts")
	check("people census %s: the contacts mesh is no cue source" % technique, contacts == null
		or not (StaticCasters.collect(field, true, true).sources as Array).has(contacts))


## VQ-RT-M1b on the Club field: the trees and hedges the engine scene would trace and their classes; prints the
## vegetation census (per class: batches, items, TLAS instances, triangles admitted and dropped; coverage and cells per
## foliage texture; refusals by reason).
func _check_vegetation_census(technique: String, field: Node3D, observer: Vector3, plan: Dictionary) -> void:
	var batches: Dictionary = plan.multimesh
	var classes := {}
	for entry: Dictionary in batches.batches:
		if not bool(entry.vegetation):
			continue
		var owner := str(entry.path).get_slice("/", 0)
		var key := "%s %s" % [owner if owner != "Scenery" else "Scenery/" + str(entry.path).get_slice("/", 1),
			"traced_only" if entry.traced_only else ("exclusive" if entry.exclusive else "shared")]
		var sums: Array = classes.get(key, [0, 0, 0, 0])
		classes[key] = [int(sums[0]) + 1, int(sums[1]) + int(entry.items), int(sums[2]) + int(entry.instances),
			int(sums[3]) + int(entry.triangles)]
	var reasons := {}
	for entry: Dictionary in batches.refused:
		if str(entry.reason).begins_with("multimesh_vegetation") or (is_instance_valid(entry.node)
				and StaticCasters.is_vegetation(entry.node as Node)):
			reasons[entry.reason] = int(reasons.get(entry.reason, 0)) + 1
			if not str(entry.reason).ends_with("ground_cover") and not str(entry.reason).ends_with("impostor"):
				print("  vegetation refused %s: %s" % [entry.path, entry.reason])
	var hedges: Array = (plan.nodes as Array).filter(func(entry: Dictionary) -> bool: return bool(entry.get("vegetation", false)))
	var front: Array = (batches.batches as Array).filter(func(entry: Dictionary) -> bool:
		return bool(entry.vegetation) and str(entry.path).begins_with("treelineDetail"))
	var scenery_trees: Array = (batches.batches as Array).filter(func(entry: Dictionary) -> bool:
		return bool(entry.vegetation) and str(entry.path).begins_with("Scenery/ImportedVegetationBatches"))
	var clumps: Array = hedges.filter(func(entry: Dictionary) -> bool:
		return str((entry.node as Node).name) == "ContinuousShrubs" and bool(entry.traced_only))
	check("vegetation census %s: the club hedge's clump quads are traced only" % technique, clumps.size() == 2,
		str(hedges.map(func(entry: Dictionary) -> String: return str((entry.node as Node).name))))
	check("vegetation census %s: the 3D front trees are traced only" % technique, not front.is_empty()
		and front.all(func(entry: Dictionary) -> bool: return bool(entry.traced_only)))
	var hull_rule := func(entry: Dictionary) -> bool:
		return not bool(entry.traced_only) \
			and bool(entry.exclusive) == StaticCasters.vegetation_hull_drawn(entry.node as MultiMeshInstance3D, field)
	check("vegetation census %s: an in-field tree is exclusive exactly when the scenery draws its contact hull" % technique,
		not scenery_trees.is_empty() and scenery_trees.all(hull_rule)
		and scenery_trees.any(func(entry: Dictionary) -> bool: return bool(entry.exclusive)))
	var stats := FoliageCoverage.stats()
	check("vegetation census %s: every foliage texture was read (no fallback)" % technique, int(stats.fallback) == 0, str(stats))
	check("vegetation census %s: within the vegetation and engine budgets" % technique, int(batches.vegetation.instances)
		<= StaticCasters.MAX_VEGETATION_INSTANCES and int(batches.instances) <= StaticCasters.MAX_MULTIMESH_INSTANCES)
	print("RT vegetation census (%s, scene detail %s): %s; dropped %d batches, %d items; nodes %d (%d triangles)" % [
		technique, SceneDetail.level(), str(batches.vegetation), int(batches.vegetation.dropped_batches),
		int(batches.vegetation.dropped_items), hedges.size(), hedges.reduce(func(total: int, entry: Dictionary) -> int:
			return total + int(entry.triangles), 0)])
	for key: String in classes:
		print("  vegetation %s: %d batches, %d items, %d TLAS instances, %d triangles" % [key, classes[key][0], classes[key][1],
			classes[key][2], classes[key][3]])
	for entry: Dictionary in batches.batches:
		if bool(entry.vegetation):
			var centre := (entry.bounds as AABB).get_center() - observer
			print("  tree %s: %d items x %d triangles, coverage %.2f, %d cells, %.0f m" % [entry.path, int(entry.items),
				int(entry.triangles_per_item), float(entry.coverage), int(entry.cells), Vector2(centre.x, centre.z).length()])
	for entry: Dictionary in hedges:
		var mark := StaticCasters.coverage_mark(entry.node as GeometryInstance3D)
		print("  hedge %s: %d triangles, coverage %.2f, %d cells" % [(entry.node as Node).get_path(), int(entry.triangles),
			float(mark.get("coverage", 1.0)), int(mark.get("cells", 1))])
	print("  vegetation refusals: ", reasons)
	print("  foliage textures: ", stats)


## Census only: sets the custom AABB the engine would compute for the parked-aircraft batches (their placements), the
## airfield rocks (AirfieldDetail.STONES) and the vegetation builder's batches (its records of the asset's items), which
## carry no AABB the dummy renderer can report. Returns their names.
func _emulate_batch_bounds(field: Node3D) -> Array[String]:
	var names: Array[String] = []
	for batch_node: Node in field.find_children("*", "MultiMeshInstance3D", true, false):
		var batch := batch_node as MultiMeshInstance3D
		var builder := batch.get_parent()
		if batch.custom_aabb.size != Vector3.ZERO or not batch.has_meta(StaticCasters.VEGETATION_META) \
				or builder == null or not builder.has_meta("_imported_vegetation_state") or str(batch.name).contains("_Cell_"):
			continue
		var merged := AABB()
		var count := 0
		for record: Dictionary in (builder.get_meta("_imported_vegetation_state") as Dictionary).get("bounds", []):
			if str(record.asset_id) == StaticCasters.vegetation_asset(batch):
				var placed: AABB = (record.transform as Transform3D) * (record.bounds as AABB)
				merged = placed if count == 0 else merged.merge(placed)
				count += 1
		if count > 0:
			batch.custom_aabb = merged
			names.append(str(batch.name))
	var scenery := field.get_node_or_null("Scenery")
	if scenery == null:
		return names
	var parked := scenery.get_node_or_null("ParkedAircraft")
	for node: Node in (parked.get_children() if parked != null else []):
		var batch := node as MultiMeshInstance3D
		if batch == null or batch.custom_aabb.size != Vector3.ZERO or batch.multimesh == null or batch.multimesh.mesh == null:
			continue
		var box := batch.multimesh.mesh.get_aabb()
		var merged := AABB()
		var placements: Array = batch.get_meta("placements", [])
		for index in placements.size():
			var placed: AABB = ParkedAircraftScript.transform_for(placements[index]) * box
			merged = placed if index == 0 else merged.merge(placed)
		if placements.size() > 0:
			batch.custom_aabb = merged
			names.append(str(batch.name))
	var detail := scenery.get_node_or_null("AirfieldDetail")
	for node: Node in (detail.get_children() if detail != null else []):
		var batch := node as MultiMeshInstance3D
		if batch == null or not str(batch.name).begins_with("rock_") or batch.custom_aabb.size != Vector3.ZERO:
			continue
		var variant := int(str(batch.name).trim_prefix("rock_"))
		var box := batch.multimesh.mesh.get_aabb()
		var merged := AABB()
		var count := 0
		for i in AirfieldDetailScript.STONES.size():
			var record: Array = AirfieldDetailScript.STONES[i]
			if int(record[2]) != variant or count >= batch.multimesh.instance_count:
				continue
			var scale := float(record[3])
			var origin := Frames.ned_to_render([float(record[0]), float(record[1]), 0.0])
			origin.y = -box.position.y * scale - 0.018
			var placed: AABB = Transform3D(Basis(Vector3.UP, float(i) * 2.15).scaled(Vector3.ONE * scale), origin) * box
			merged = placed if count == 0 else merged.merge(placed)
			count += 1
		if count > 0:
			batch.custom_aabb = merged
			names.append(str(batch.name))
	return names


## The engine plan: admitted nodes and batches with their class, the refusals the flat and overlay rules made, the
## instance total against the engine's cap and the caster spheres (one per marked instance) the engine merges to 16.
func _print_census(technique: String, field: Node3D, observer: Vector3, plan: Dictionary, emulated: Array[String]) -> void:
	var batches: Dictionary = plan.multimesh
	var label := func(entry: Dictionary) -> String:
		return "traced_only" if entry.get("traced_only", false) else ("exclusive" if entry.exclusive else "shared")
	print("RT census (%s, engine rules): %d nodes, %d casting triangles; %d batches, %d items, %d TLAS instances of %d, %d triangles; AABB emulated for %s" % [
		technique, (plan.nodes as Array).size(), int(plan.triangles), (batches.batches as Array).size(), int(batches.items),
		int(batches.instances), StaticCasters.MAX_MULTIMESH_INSTANCES, int(batches.triangles), ", ".join(emulated)])
	for entry: Dictionary in plan.nodes:
		print("  node %s: %d triangles, %s" % [field.get_path_to(entry.node), int(entry.triangles), label.call(entry)])
	for entry: Dictionary in batches.batches:
		var batch := entry.node as MultiMeshInstance3D
		var spots: Array[String] = []
		for placement: Variant in batch.get_meta("placements", []):
			var position := Vector3.ZERO
			if placement is Dictionary and (placement as Dictionary).has("north"):
				position = Vector3(float(placement.east), 0.0, -float(placement.north))
			elif placement is Dictionary and (placement as Dictionary).has("transform"):
				position = (placement.transform as Transform3D).origin
			var offset := position - observer
			spots.append("%.0fm@%.0f°" % [Vector2(offset.x, offset.z).length(), fposmod(rad_to_deg(atan2(offset.x, -offset.z)), 360.0)])
		print("  batch %s: %d items x %d triangles, %d surfaces, %s %s" % [entry.path, int(entry.items),
			int(entry.triangles_per_item), int(entry.surfaces), label.call(entry), " ".join(spots)])
	var reasons := {}
	for entry: Dictionary in plan.refused + (batches.refused as Array):
		reasons[entry.reason] = int(reasons.get(entry.reason, 0)) + 1
		if str(entry.reason) in ["flat", "ground_overlay", "visibility_range_lod", "multimesh_flat",
				"multimesh_ground_overlay", "multimesh_visibility_range_lod", "multimesh_cap", "multimesh_no_bounds"]:
			print("  refused %s: %s" % [entry.path, entry.reason])
	print("  refusals: ", reasons)
	print("  static instances marked (engine spheres before its merge to 16): %d nodes + %d batches" % [
		(plan.nodes as Array).size(), (batches.batches as Array).size()])
