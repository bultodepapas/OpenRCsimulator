class_name GroundDamageView
extends RefCounted
## Render-only local deformation for ground vehicle body shells and bumpers.
## It copies the imported ArrayMesh and keeps the source geometry/materials intact.

const MeshLods := preload("res://vehicles/ground/ground_mesh_lods.gd")
const MAX_DENT_M := 0.014
const FRONT_BUMPER_SHIFT_M := 0.018
const REAR_BUMPER_SHIFT_M := 0.018

## Only packed geometry and value types cross the worker boundary. Each job
## owns its array slots. Vertex and normal buffers are replaced, never edited in place.
class DentWork:
	var surfaces: Array[Array] = []
	var shadows: Array[Array] = []
	var shadow_sources: Array[PackedInt32Array]
	var deformable: Array[bool]
	var bounds: AABB
	var basis: Basis
	var inverse_basis: Basis
	var damage: PackedFloat64Array
	var signature: String

const CHANNELS := ["body_front_damage", "body_rear_damage", "body_left_damage",
	"body_right_damage", "body_bottom_damage"]

var _pending: DentWork
var _task := -1
var _prepared := false
var _body: MeshInstance3D
var _front_bumper: Node3D
var _rear_bumper: Node3D
var _source_mesh: ArrayMesh
var _base_arrays: Array = []
var _surface_primitives: Array[int] = []
var _surface_lods: Array[Dictionary] = []
var _shadow_arrays: Array[Array] = []
var _shadow_sources: Array[PackedInt32Array] = []
var _shadow_lods: Array[Dictionary] = []
var _surface_names: Array[String] = []
var _surface_materials: Array[Material] = []
var _surface_deformable: Array[bool] = []
var _body_bounds := AABB()
var _front_bumper_base := Transform3D.IDENTITY
var _rear_bumper_base := Transform3D.IDENTITY
var _last_signature := ""
var _damage_basis := Basis.IDENTITY
var _inverse_damage_basis := Basis.IDENTITY
var _front_offset_basis := Basis.IDENTITY
var _rear_offset_basis := Basis.IDENTITY


func prepare(visual: Dictionary) -> bool:
	if _prepared:
		return false
	if not bool(visual.get("ok", false)) or typeof(visual.get("nodes")) != TYPE_DICTIONARY:
		return false
	var nodes: Dictionary = visual.nodes
	var body_value: Variant = nodes.get("Body")
	var front_value: Variant = nodes.get("Bumper_F")
	var rear_value: Variant = nodes.get("Bumper_R")
	if not body_value is MeshInstance3D or not front_value is Node3D or not rear_value is Node3D:
		return false
	var source_value: Variant = body_value.mesh
	if not source_value is ArrayMesh:
		return false
	var source: ArrayMesh = source_value
	_damage_basis = visual.get("damage_basis", Basis.IDENTITY)
	_inverse_damage_basis = _damage_basis.inverse()
	if visual.has("damage_basis"):
		var vehicle_root: Node3D = visual.root
		_front_offset_basis = front_value.get_parent().global_basis.inverse() * vehicle_root.global_basis
		_rear_offset_basis = rear_value.get_parent().global_basis.inverse() * vehicle_root.global_basis
	if source.get_surface_count() <= 0 or source.get_blend_shape_count() > 0:
		return false
	var arrays_by_surface: Array = []
	var primitives: Array[int] = []
	var lods: Array[Dictionary] = []
	var names: Array[String] = []
	var materials: Array[Material] = []
	var deformable: Array[bool] = []
	var bounds := AABB()
	var has_vertex := false
	for surface in source.get_surface_count():
		var arrays: Array = source.surface_get_arrays(surface)
		if arrays.size() <= Mesh.ARRAY_VERTEX or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
			return false
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if vertices.is_empty():
			return false
		for vertex in vertices:
			vertex = _damage_basis * vertex
			if not has_vertex:
				bounds = AABB(vertex, Vector3.ZERO)
				has_vertex = true
			else:
				bounds = bounds.expand(vertex)
		arrays_by_surface.append(arrays)
		primitives.append(source.surface_get_primitive_type(surface))
		lods.append(MeshLods.read_surface(source, surface))
		names.append(source.surface_get_name(surface))
		var material := source.surface_get_material(surface)
		materials.append(material)
		deformable.append(_material_can_dent(material, names[surface]))
	if not has_vertex or bounds.size.x <= 0.0 or bounds.size.y <= 0.0 or bounds.size.z <= 0.0:
		return false
	_body = body_value
	_front_bumper = front_value
	_rear_bumper = rear_value
	_source_mesh = source
	_base_arrays = arrays_by_surface
	_surface_primitives = primitives
	_surface_lods = lods
	_surface_names = names
	_surface_materials = materials
	_surface_deformable = deformable
	_prepare_shadow(source.shadow_mesh)
	_body_bounds = bounds
	_front_bumper_base = _front_bumper.transform
	_rear_bumper_base = _rear_bumper.transform
	_prepared = true
	reset()
	return true


## Imported shadows weld vertices across normal and UV seams and may reorder triangles.
## The dent depends only on position within each surface. Resolve the correspondence
## once, leaving Godot to use the visible mesh if a custom shadow is incompatible.
func _prepare_shadow(shadow: ArrayMesh) -> void:
	if shadow == null or shadow.get_surface_count() != _base_arrays.size():
		return
	var sources: Array[PackedInt32Array] = []
	var shadows: Array[Array] = []
	var lods: Array[Dictionary] = []
	for surface in shadow.get_surface_count():
		var arrays := shadow.surface_get_arrays(surface)
		if shadow.surface_get_primitive_type(surface) != _surface_primitives[surface] \
				or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
			return
		var vertices: PackedVector3Array = _base_arrays[surface][Mesh.ARRAY_VERTEX]
		var positions := {}
		for i in vertices.size():
			positions[vertices[i]] = i
		var indices := PackedInt32Array()
		for vertex in arrays[Mesh.ARRAY_VERTEX]:
			if not positions.has(vertex):
				return
			indices.append(positions[vertex])
		sources.append(indices)
		shadows.append(arrays)
		lods.append(MeshLods.read_surface(shadow, surface))
	_shadow_sources = sources
	_shadow_arrays = shadows
	_shadow_lods = lods


## Live rendering polls once per frame. Restores and isolated callers can
## still request the exact geometry synchronously.
func update(damage: Dictionary, background := false) -> bool:
	if not _prepared or not _damage_state_is_valid(damage):
		return false
	var signature := _signature(damage)
	if not background or signature == _last_signature:
		_pending = null
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		var completed := _pending
		finish_pending()
		# A sustained impact can add damage every frame. Display the last
		# completed dent while computing the next one, never a repaired dent.
		if completed != null and _still_damaged(completed, damage):
			_publish(completed)
	if signature == _last_signature or (background and _task >= 0):
		return true
	var work := DentWork.new()
	work.signature = signature
	work.bounds = _body_bounds
	work.basis = _damage_basis
	work.inverse_basis = _inverse_damage_basis
	work.deformable = _surface_deformable.duplicate()
	work.shadow_sources = _shadow_sources.duplicate()
	for arrays: Array in _base_arrays:
		work.surfaces.append(arrays.duplicate())
	for arrays in _shadow_arrays:
		work.shadows.append(arrays.duplicate())
	for key in CHANNELS:
		work.damage.append(float(damage.get(key, 0.0)))
	if background:
		_task = WorkerThreadPool.add_task(_deform.bind(work), false, "RC body deformation")
		if _task >= 0:
			_pending = work
			return true
	_deform(work)
	_publish(work)
	return true


static func _still_damaged(work: DentWork, damage: Dictionary) -> bool:
	for i in CHANNELS.size():
		if float(damage.get(CHANNELS[i], 0.0)) < work.damage[i]:
			return false
	return true


func _publish(work: DentWork) -> void:
	_body.mesh = _make_mesh(work)
	var front_damage := work.damage[0]
	var rear_damage := work.damage[1]
	_front_bumper.transform = _bumper_transform(
		_front_bumper_base, FRONT_BUMPER_SHIFT_M * front_damage, front_damage, _front_offset_basis,
	)
	_rear_bumper.transform = _bumper_transform(
		_rear_bumper_base, -REAR_BUMPER_SHIFT_M * rear_damage, rear_damage, _rear_offset_basis,
	)
	_last_signature = work.signature


func reset() -> void:
	if not _prepared:
		return
	_pending = null
	_body.mesh = _source_mesh
	_front_bumper.transform = _front_bumper_base
	_rear_bumper.transform = _rear_bumper_base
	_last_signature = _signature({
		"body_front_damage": 0.0,
		"body_rear_damage": 0.0,
		"body_left_damage": 0.0,
		"body_right_damage": 0.0,
		"body_bottom_damage": 0.0,
	})


func finish_pending() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_pending = null


static func _deform(work: DentWork) -> void:
	for surface in work.surfaces.size():
		if not work.deformable[surface]:
			continue
		var arrays := work.surfaces[surface]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
		for vertex_index in vertices.size():
			vertices[vertex_index] = _dent_vertex(vertices[vertex_index], work)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		if not work.shadows.is_empty():
			var sources := work.shadow_sources[surface]
			var projected := PackedVector3Array()
			projected.resize(sources.size())
			for i in sources.size():
				projected[i] = vertices[sources[i]]
			work.shadows[surface][Mesh.ARRAY_VERTEX] = projected
		if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
			var indices := PackedInt32Array()
			if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
				indices = arrays[Mesh.ARRAY_INDEX]
			arrays[Mesh.ARRAY_NORMAL] = _recalculate_normals(vertices, indices)


func _make_mesh(work: DentWork) -> ArrayMesh:
	var result := ArrayMesh.new()
	result.resource_name = _source_mesh.resource_name + " Damage Copy"
	if _source_mesh.custom_aabb.size.length_squared() > 0.0:
		result.custom_aabb = _source_mesh.custom_aabb.grow(MAX_DENT_M)
	for surface in work.surfaces.size():
		result.add_surface_from_arrays(_surface_primitives[surface], work.surfaces[surface], [],
			_surface_lods[surface], Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
		if not _surface_names[surface].is_empty():
			result.surface_set_name(surface, _surface_names[surface])
		result.surface_set_material(surface, _surface_materials[surface])
	if not work.shadows.is_empty():
		var shadow := ArrayMesh.new()
		for surface in work.shadows.size():
			shadow.add_surface_from_arrays(_surface_primitives[surface], work.shadows[surface], [],
				_shadow_lods[surface])
		result.shadow_mesh = shadow
	return result


static func _dent_vertex(vertex: Vector3, work: DentWork) -> Vector3:
	var damage := work.damage
	vertex = work.basis * vertex
	var min_corner := work.bounds.position
	var max_corner := work.bounds.position + work.bounds.size
	var span := work.bounds.size
	var x_mid := 0.5 * (min_corner.x + max_corner.x)
	var z_mid := 0.5 * (min_corner.z + max_corner.z)
	var depth := MAX_DENT_M
	var offset := Vector3.ZERO
	if damage[0] > 0.0:
		var front_weight := _falloff(vertex.z - min_corner.z, span.z * 0.36) \
			* _falloff(absf(vertex.x - x_mid), span.x * 0.52)
		offset += Vector3(0.0, -depth * 0.25, depth) * float(damage[0]) * front_weight
	if damage[1] > 0.0:
		var rear_weight := _falloff(max_corner.z - vertex.z, span.z * 0.36) \
			* _falloff(absf(vertex.x - x_mid), span.x * 0.52)
		offset += Vector3(0.0, -depth * 0.25, -depth) * float(damage[1]) * rear_weight
	if damage[2] > 0.0:
		var left_weight := _falloff(vertex.x - min_corner.x, span.x * 0.24) \
			* _falloff(absf(vertex.z - z_mid), span.z * 0.72)
		offset += Vector3(depth, -depth * 0.18, 0.0) * float(damage[2]) * left_weight
	if damage[3] > 0.0:
		var right_weight := _falloff(max_corner.x - vertex.x, span.x * 0.24) \
			* _falloff(absf(vertex.z - z_mid), span.z * 0.72)
		offset += Vector3(-depth, -depth * 0.18, 0.0) * float(damage[3]) * right_weight
	if damage[4] > 0.0:
		var bottom_weight := _falloff(vertex.y - min_corner.y, span.y * 0.32)
		offset += Vector3(0.0, depth, 0.0) * float(damage[4]) * bottom_weight
	var magnitude := offset.length()
	if magnitude > depth:
		offset *= depth / magnitude
	return work.inverse_basis * (vertex + offset)


static func _recalculate_normals(vertices: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	for vertex_index in normals.size():
		normals[vertex_index] = Vector3.ZERO
	if indices.size() >= 3:
		for triangle_start in range(0, indices.size() - 2, 3):
			_add_face_normal(normals, vertices, indices[triangle_start], indices[triangle_start + 1], indices[triangle_start + 2])
	else:
		for triangle_start in range(0, vertices.size() - 2, 3):
			_add_face_normal(normals, vertices, triangle_start, triangle_start + 1, triangle_start + 2)
	for vertex_index in normals.size():
		if normals[vertex_index].length_squared() > 1.0e-12:
			normals[vertex_index] = normals[vertex_index].normalized()
	return normals


static func _add_face_normal(
	normals: PackedVector3Array,
	vertices: PackedVector3Array,
	index_a: int,
	index_b: int,
	index_c: int,
) -> void:
	if index_a < 0 or index_a >= vertices.size() or index_b < 0 or index_b >= vertices.size() \
			or index_c < 0 or index_c >= vertices.size():
		return
	# Godot front faces wind clockwise, so the outward normal is (c - a) x (b - a).
	var normal := (vertices[index_c] - vertices[index_a]).cross(vertices[index_b] - vertices[index_a])
	normals[index_a] += normal
	normals[index_b] += normal
	normals[index_c] += normal


func _material_can_dent(material: Material, surface_name: String) -> bool:
	var identity := surface_name.to_lower()
	if material != null:
		identity += " " + material.resource_name.to_lower()
	return not identity.contains("glass") and not identity.contains("light")


static func _falloff(distance: float, radius: float) -> float:
	if radius <= 0.0:
		return 0.0
	var t := clampf(1.0 - maxf(distance, 0.0) / radius, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _bumper_transform(base: Transform3D, local_z_offset: float, damage: float, offset_basis: Basis = Basis.IDENTITY) -> Transform3D:
	var result := base
	result.origin += offset_basis * Vector3(0.0, -0.003 * damage, local_z_offset)
	return result


func _damage_state_is_valid(damage: Dictionary) -> bool:
	for key in CHANNELS:
		var value: Variant = damage.get(key, 0.0)
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or typeof(value) == TYPE_BOOL \
				or not is_finite(float(value)) or float(value) < 0.0 or float(value) > 1.0:
			return false
	return true


func _signature(damage: Dictionary) -> String:
	return "%0.6f,%0.6f,%0.6f,%0.6f,%0.6f" % [
		float(damage.get("body_front_damage", 0.0)),
		float(damage.get("body_rear_damage", 0.0)),
		float(damage.get("body_left_damage", 0.0)),
		float(damage.get("body_right_damage", 0.0)),
		float(damage.get("body_bottom_damage", 0.0)),
	]
