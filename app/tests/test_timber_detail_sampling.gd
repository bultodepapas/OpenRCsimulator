## Optimization review row 11 (X12): Timber's first-use detail construction prepares fuselage sampling, smoothing records
## and authored-region transforms once. Each prepared path must return exactly what the former per-call computation
## returned on the delivered model. The reference functions below are the former implementations, kept verbatim.
## Run: godot --headless --path . --script res://tests/test_timber_detail_sampling.gd
extends SceneTree

const Timber := preload("res://aircraft/timber_model.gd")
const Details := preload("res://aircraft/timber_visual_details.gd")
const ImportedModel := preload("res://aircraft/imported_model.gd")
const VisualData := preload("res://assets/aircraft/turbo-lumber-evolution/visual-upgrade/visual_detail_data.gd")

var _checks := 0
var _failed := 0


func _check(passed: bool, label: String, detail := "") -> void:
	_checks += 1
	if passed:
		print("ok   ", label)
	else:
		_failed += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	var model: Dictionary = Timber.build()
	var model_root: Node3D = model.root
	_test_fuselage_sampling(model_root)
	_test_smooth_normals(model_root)
	_test_authored_regions(model_root)
	_check(Details._normal_position_bucket(Vector3(0.25, -0.5, 1.0)) == Vector3i(25000, -50000, 100000),
		"in-range positions bucket by their rounded integer triple")
	_check(Details._normal_position_bucket(Vector3(1.0e5, 0.0, 0.0)) is String,
		"positions beyond the Vector3i range keep a distinct String bucket")
	model_root.free()
	print("Timber detail sampling: %d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed else 0)


func _test_fuselage_sampling(model_root: Node3D) -> void:
	var config: Dictionary = VisualData.DATA.surface_details.fuselage_label
	var host := model_root.find_child(str(config.host), true, false) as MeshInstance3D
	_check(host != null, "the fuselage label host exists")
	if host == null:
		return
	var host_to_root := ImportedModel.relative(model_root, host)
	var root_vertices := PackedVector3Array()
	for surface_index in host.mesh.get_surface_count():
		root_vertices.append_array(host_to_root * (host.mesh.surface_get_arrays(surface_index)[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	var bounds := AABB(root_vertices[0], Vector3.ZERO)
	for vertex in root_vertices:
		bounds = bounds.expand(vertex)
	var context := {}
	var mismatched: Array = []
	var hits := 0
	for side_sign: float in [-1.0, 1.0]:
		for row in 25:
			for column in 25:
				var y := bounds.position.y + bounds.size.y * (float(row) + 0.37) / 25.0
				var z := bounds.position.z + bounds.size.z * (float(column) + 0.61) / 25.0
				var expected := _reference_sample(model_root, host, side_sign, y, z)
				var actual: Dictionary = Details._sample_fuselage_side(model_root, host, side_sign, y, z, "", context)
				if var_to_bytes(actual) != var_to_bytes(expected):
					mismatched.append([side_sign, y, z])
				elif not actual.is_empty():
					hits += 1
	_check(mismatched.is_empty() and hits > 100, "prepared fuselage sampling equals per-call sampling on 1,250 targets",
		"hits=%d mismatched=%s" % [hits, str(mismatched.slice(0, 3))])
	var target: Array = config.target_yz_root
	var fresh: Dictionary = Details._sample_fuselage_side(model_root, host, 1.0, float(target[0]), float(target[1]))
	_check(var_to_bytes(fresh) == var_to_bytes(_reference_sample(model_root, host, 1.0, float(target[0]), float(target[1]))),
		"a sample without a shared context prepares its own")


func _test_smooth_normals(model_root: Node3D) -> void:
	var config: Dictionary = VisualData.DATA.paint_seam_repair
	var compared := 0
	for mesh_name: String in config.smooth_normals_meshes:
		var instance := model_root.find_child(mesh_name, true, false) as MeshInstance3D
		if instance == null or not instance.mesh is ArrayMesh:
			continue
		var expected := _reference_smooth_normal_lookup(instance.mesh, instance, config.smooth_normal_materials)
		var actual: Dictionary = Details._smooth_normal_lookup(instance.mesh, instance, config.smooth_normal_materials)
		_check(not expected.is_empty() and var_to_bytes(actual) == var_to_bytes(expected),
			"packed smoothing records equal dictionary records on " + mesh_name, "%d vs %d" % [actual.size(), expected.size()])
		compared += 1
	_check(compared > 0, "at least one delivered mesh is smoothed")


func _test_authored_regions(model_root: Node3D) -> void:
	var config: Dictionary = VisualData.DATA.paint_seam_repair
	var regions: Array = config.get("authored_paint_regions", [])
	var compared := 0
	var mismatched: Array = []
	for mesh_name: String in config.meshes:
		var instance := model_root.find_child(mesh_name, true, false) as MeshInstance3D
		if instance == null or not instance.mesh is ArrayMesh:
			continue
		var context: Dictionary = Details._authored_region_context(model_root, instance, regions)
		for surface_index in instance.mesh.get_surface_count():
			var arrays := instance.mesh.surface_get_arrays(surface_index)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = Details._triangle_indices(arrays, vertices.size())
			for triangle in range(0, floori(indices.size() / 3.0), 7):
				var a := vertices[indices[triangle * 3]]
				var b := vertices[indices[triangle * 3 + 1]]
				var c := vertices[indices[triangle * 3 + 2]]
				var normal: Vector3 = Details._surface_triangle_normal(arrays, vertices, indices[triangle * 3], indices[triangle * 3 + 1], indices[triangle * 3 + 2])
				var faces: Array[Dictionary] = []
				var expected := _reference_authored_region(model_root, instance, a, b, c, normal, faces, regions)
				var actual: String = Details._authored_paint_region_in(context, a, b, c, normal, faces)
				compared += 1
				if actual != expected:
					mismatched.append([mesh_name, surface_index, triangle])
	_check(compared > 100 and mismatched.is_empty(), "prepared authored regions equal per-triangle preparation",
		"compared=%d mismatched=%s" % [compared, str(mismatched.slice(0, 3))])


## The former _sample_fuselage_side() search, without its cache.
func _reference_sample(model_root: Node3D, host: MeshInstance3D, side_sign: float, target_y: float, target_z: float) -> Dictionary:
	var best_x := -INF if side_sign > 0.0 else INF
	var best_position := Vector3.ZERO
	var best_normal := Vector3.ZERO
	var mesh_to_root := ImportedModel.relative(model_root, host)
	var normal_to_root := mesh_to_root.basis.inverse().transposed()
	for surface_index in host.mesh.get_surface_count():
		var arrays := host.mesh.surface_get_arrays(surface_index)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = Details._triangle_indices(arrays, vertices.size())
		for triangle in range(floori(indices.size() / 3.0)):
			var ia := indices[triangle * 3]
			var ib := indices[triangle * 3 + 1]
			var ic := indices[triangle * 3 + 2]
			var a := mesh_to_root * vertices[ia]
			var b := mesh_to_root * vertices[ib]
			var c := mesh_to_root * vertices[ic]
			var weights: Vector3 = Details._barycentric_yz(Vector2(target_y, target_z), a, b, c)
			if weights.x < -0.00001 or weights.y < -0.00001 or weights.z < -0.00001:
				continue
			var point := a * weights.x + b * weights.y + c * weights.z
			var local_normal := (normals[ia] * weights.x + normals[ib] * weights.y + normals[ic] * weights.z) if not normals.is_empty() else (b - a).cross(c - a)
			var outward := (normal_to_root * local_normal).normalized()
			if side_sign * outward.x < 0.35:
				continue
			if (side_sign > 0.0 and point.x > best_x) or (side_sign < 0.0 and point.x < best_x):
				best_x = point.x
				best_position = point
				best_normal = outward
	return {} if best_normal.length_squared() < 0.5 else {position = best_position, normal = best_normal}


## The former dictionary-record _smooth_normal_lookup().
func _reference_smooth_normal_lookup(mesh: ArrayMesh, mesh_instance: MeshInstance3D, allowed_materials: Array) -> Dictionary:
	var records: Array[Dictionary] = []
	var buckets: Dictionary = {}
	for surface_index in mesh.get_surface_count():
		var surface_material := mesh_instance.get_active_material(surface_index) as Material
		if surface_material == null or not allowed_materials.has(String(surface_material.resource_name)):
			continue
		var arrays := mesh.surface_get_arrays(surface_index)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals_value: Variant = arrays[Mesh.ARRAY_NORMAL]
		var normals: PackedVector3Array = normals_value if normals_value is PackedVector3Array else PackedVector3Array()
		var indices: PackedInt32Array = Details._triangle_indices(arrays, vertices.size())
		for triangle in range(floori(indices.size() / 3.0)):
			var vertex_indices := PackedInt32Array([indices[triangle * 3], indices[triangle * 3 + 1], indices[triangle * 3 + 2]])
			var a := vertices[vertex_indices[0]]
			var b := vertices[vertex_indices[1]]
			var c := vertices[vertex_indices[2]]
			var cross := (b - a).cross(c - a)
			var area := cross.length() * 0.5
			if area < 1.0e-12:
				continue
			var face_normal := cross.normalized()
			if not normals.is_empty():
				var authored_normal := (normals[vertex_indices[0]] + normals[vertex_indices[1]] + normals[vertex_indices[2]]).normalized()
				if authored_normal.length_squared() > 0.5 and face_normal.dot(authored_normal) < 0.0:
					face_normal = -face_normal
			for corner in 3:
				var point := vertices[vertex_indices[corner]]
				var key := "%d:%d:%d" % [roundi(point.x * 100000.0), roundi(point.y * 100000.0), roundi(point.z * 100000.0)]
				var record := {surface = surface_index, triangle = triangle, corner = corner, key = key, normal = face_normal, area = area}
				records.append(record)
				var bucket: Array = buckets.get(key, [])
				bucket.append(record)
				buckets[key] = bucket
	var smoothed: Dictionary = {}
	for record: Dictionary in records:
		var sum := Vector3.ZERO
		for neighbour: Dictionary in buckets[record.key]:
			if record.normal.dot(neighbour.normal) >= 0.66:
				sum += neighbour.normal * float(neighbour.area)
		var normal: Vector3 = sum.normalized() if sum.length_squared() > 1.0e-12 else record.normal
		smoothed["%d:%d:%d" % [int(record.surface), int(record.triangle), int(record.corner)]] = normal
	return smoothed


## The former per-triangle _authored_paint_region().
func _reference_authored_region(model_root: Node3D, mesh_instance: MeshInstance3D, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, paint_faces: Array[Dictionary], regions: Array) -> String:
	var mesh_to_root := ImportedModel.relative(model_root, mesh_instance)
	var center_root := mesh_to_root * ((a + b + c) / 3.0)
	var normal_to_root := mesh_to_root.basis.inverse().transposed()
	var normal_root := (normal_to_root * normal).normalized()
	for region: Dictionary in regions:
		if String(region.get("mesh", "")) != String(mesh_instance.name):
			continue
		var bounds := AABB(Details._vector3(region.root_bounds_min), Vector3.ZERO).expand(Details._vector3(region.root_bounds_max))
		if not bounds.has_point(center_root):
			continue
		if bool(region.get("require_all_vertices_inside", false)):
			var all_vertices_inside := true
			for vertex_root: Vector3 in [mesh_to_root * a, mesh_to_root * b, mesh_to_root * c]:
				if not bounds.has_point(vertex_root):
					all_vertices_inside = false
					break
			if not all_vertices_inside:
				continue
		var axis := Details._vector3(region.get("normal_axis_root", [0.0, 1.0, 0.0])).normalized()
		if normal_root.dot(axis) < float(region.get("min_normal_axis_dot", 0.0)):
			continue
		if bool(region.get("allow_authored_override", false)):
			return String(region.paint_material)
		var covered: String = Details._fully_covered_paint(a, b, c, normal, paint_faces, float(region.max_projection_distance_m), float(region.min_normal_dot))
		if covered == String(region.paint_material):
			return covered
	return ""
