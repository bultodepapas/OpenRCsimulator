## Render-only paint for the Twin Porter's integral blade/spinner meshes. Their
## repeating UVs cannot carry the design. The clone cuts triangles at the two
## radial paint boundaries, preserving the source silhouette and spin pivots.
extends RefCounted

const GRAPHITE := Color("#293949")
const IVORY := Color("#f1e9d8")
const CHAMPAGNE := Color("#b38345")
const SATIN_NICKEL := Color("#aeb4ad")
const EDGE_ALLOY := Color("#8f969c")
# Rest-frame centres measured from the pinned source GLB (metres).
const HUB_X := 0.24205
const HUB_Y := -0.0030
const SHOULDER_RADIUS := 0.120
const TIP_RADIUS := 0.125
static var _cache := {}


static func paint(source: ArrayMesh, node: MeshInstance3D, root: Node3D, fine_detail: bool) -> ArrayMesh:
	var rest_to_model := Transform3D.IDENTITY
	var ancestor: Node = node
	while ancestor != root and ancestor is Node3D:
		rest_to_model = (ancestor as Node3D).transform * rest_to_model
		ancestor = ancestor.get_parent()
	# Both rotors are fixed source parts. Reuse their immutable paint geometry
	# across previews and flights; materials remain per-instance overrides.
	var by_source: Dictionary = _cache.get(source, {})
	var by_pose: Dictionary = by_source.get(rest_to_model, {})
	if by_pose.has(fine_detail):
		return by_pose[fine_detail] as ArrayMesh
	var painted := ArrayMesh.new()
	painted.resource_name = source.resource_name
	for surface in source.get_surface_count():
		var arrays: Array = source.surface_get_arrays(surface)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var points: Array[Dictionary] = []
		for i in positions.size():
			points.append({id = i, local = positions[i], normal = normals[i], uv = uv[i],
				p = rest_to_model * positions[i], n = (rest_to_model.basis * normals[i]).normalized()})
		var out_vertices := PackedVector3Array()
		var out_normals := PackedVector3Array()
		var out_uv := PackedVector2Array()
		var out_colours := PackedColorArray()
		var out_indices := PackedInt32Array()
		var index_cache := {}
		for first in range(0, indices.size(), 3):
			var triangle: Array[Dictionary] = [points[indices[first]], points[indices[first + 1]], points[indices[first + 2]]]
			_append(_clip(triangle, SHOULDER_RADIUS, false), 0, fine_detail,
				out_vertices, out_normals, out_uv, out_colours, out_indices, index_cache)
			_append(_clip(_clip(triangle, SHOULDER_RADIUS, true), TIP_RADIUS, false), 1,
				fine_detail, out_vertices, out_normals, out_uv, out_colours, out_indices, index_cache)
			_append(_clip(triangle, TIP_RADIUS, true), 2, fine_detail,
				out_vertices, out_normals, out_uv, out_colours, out_indices, index_cache)
		var baked: Array = []
		baked.resize(Mesh.ARRAY_MAX)
		baked[Mesh.ARRAY_VERTEX] = out_vertices
		baked[Mesh.ARRAY_NORMAL] = out_normals
		baked[Mesh.ARRAY_TEX_UV] = out_uv
		baked[Mesh.ARRAY_COLOR] = out_colours
		baked[Mesh.ARRAY_INDEX] = out_indices
		painted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, baked)
		painted.surface_set_material(surface, source.surface_get_material(surface))
		painted.surface_set_name(surface, source.surface_get_name(surface))
	by_pose[fine_detail] = painted
	by_source[rest_to_model] = by_pose
	_cache[source] = by_source
	return painted


static func _radius(p: Vector3) -> float:
	return Vector2(p.x - signf(p.x) * HUB_X, p.y - HUB_Y).length()


static func _between(a: Dictionary, b: Dictionary, threshold: float) -> Dictionary:
	var t := clampf((threshold - _radius(a.p)) / (_radius(b.p) - _radius(a.p)), 0.0, 1.0)
	return {local = (a.local as Vector3).lerp(b.local, t),
		normal = (a.normal as Vector3).lerp(b.normal, t).normalized(),
		uv = (a.uv as Vector2).lerp(b.uv, t),
		p = (a.p as Vector3).lerp(b.p, t),
		n = (a.n as Vector3).lerp(b.n, t).normalized()}


static func _clip(polygon: Array[Dictionary], threshold: float, outer: bool) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in polygon.size():
		var a: Dictionary = polygon[i]
		var b: Dictionary = polygon[(i + 1) % polygon.size()]
		var inside_a := _radius(a.p) >= threshold if outer else _radius(a.p) <= threshold
		var inside_b := _radius(b.p) >= threshold if outer else _radius(b.p) <= threshold
		if inside_a != inside_b:
			result.append(_between(a, b, threshold))
		if inside_b:
			result.append(b)
	return result


static func _core_colour(p: Vector3, normal: Vector3, fine_detail: bool) -> Color:
	var colour := GRAPHITE
	var radius := _radius(p)
	if fine_detail and radius > 0.055 and radius < 0.115:
		var edge := 1.0 - smoothstep(0.28, 0.68, absf(normal.z))
		var cell := fposmod(sin(floorf(p.x * 520.0) * 12.9898
			+ floorf(p.y * 520.0) * 78.233) * 43758.5453, 1.0)
		var burnish := edge * (0.075 + 0.11 * smoothstep(0.82, 0.96, cell))
		colour = colour.lerp(EDGE_ALLOY, burnish)
	var spinner := ((1.0 - smoothstep(-0.253, -0.248, p.z))
		* (1.0 - smoothstep(0.027, 0.035, radius)))
	var turned := 0.5 + 0.5 * sin((p.z + 0.277) * 650.0)
	colour = colour.lerp(SATIN_NICKEL.darkened(0.075 * turned), spinner)
	var collar := spinner * (1.0 - smoothstep(0.0011, 0.0028, absf(p.z + 0.251)))
	return colour.lerp(CHAMPAGNE, 0.58 * collar)


static func _append(polygon: Array[Dictionary], region: int, fine_detail: bool,
		vertices: PackedVector3Array, normals: PackedVector3Array, uv: PackedVector2Array,
		colours: PackedColorArray, indices: PackedInt32Array, cache: Dictionary) -> void:
	if polygon.size() < 3:
		return
	for i in range(1, polygon.size() - 1):
		var triangle: Array[Dictionary] = [polygon[0], polygon[i], polygon[i + 1]]
		var a: Vector3 = triangle[0].local
		var b: Vector3 = triangle[1].local
		var c: Vector3 = triangle[2].local
		if (b - a).cross(c - a).length_squared() < 1e-16:
			continue
		for point: Dictionary in triangle:
			var key := Vector2i(region, int(point.id)) if point.has("id") else Vector2i(-1, -1)
			if point.has("id") and cache.has(key):
				indices.append(int(cache[key]))
				continue
			var index := vertices.size()
			vertices.append(point.local)
			normals.append(point.normal)
			uv.append(point.uv)
			colours.append(_core_colour(point.p, point.n, fine_detail) if region == 0
				else CHAMPAGNE if region == 1 else IVORY)
			indices.append(index)
			if point.has("id"):
				cache[key] = index
