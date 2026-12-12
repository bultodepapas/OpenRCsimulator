## VQ-RT-F5: CPU-side geometry intake for ray-traced casters (docs/plans/optional-ray-tracing.md §4.2).
## Decodes mesh surfaces into private float32 position and uint32 index streams and validates them with 64-bit
## arithmetic before anything reaches the GPU. The pinned engine does not check index values and its span checks
## are 32-bit, so no acceleration structure may be built from a stream this module has not accepted.
## Pure: no RenderingDevice, no scene access beyond the meshes it is given.
extends RefCounted

const ProjectedShadow := preload("res://render/projected_shadow.gd")

## Upper bounds for one caster. They bound memory and build time, not image quality.
const MAX_VERTICES := 4_000_000
const MAX_TRIANGLES := 2_000_000
const POSITION_STRIDE := 12
const MAX_COORDINATE := 1.0e6


## One triangle-list surface as validated streams. `indices` is empty for a non-indexed list.
## Returns {ok, error, positions: PackedByteArray, indices: PackedByteArray, vertex_count, index_count, triangles, bounds}.
static func from_arrays(vertices: PackedVector3Array, indices: PackedInt32Array = PackedInt32Array()) -> Dictionary:
	var vertex_count := vertices.size()
	var index_count := indices.size()
	if vertex_count == 0:
		return _rejected("no vertices")
	if vertex_count > MAX_VERTICES:
		return _rejected("too many vertices: %d" % vertex_count)
	var element_count := index_count if index_count > 0 else vertex_count
	if element_count % 3 != 0:
		return _rejected("element count %d is not a multiple of three" % element_count)
	var triangles := element_count / 3
	if triangles > MAX_TRIANGLES:
		return _rejected("too many triangles: %d" % triangles)
	var box := AABB(vertices[0], Vector3.ZERO)
	for point in vertices:
		if not (is_finite(point.x) and is_finite(point.y) and is_finite(point.z)):
			return _rejected("non-finite vertex")
		if absf(point.x) > MAX_COORDINATE or absf(point.y) > MAX_COORDINATE or absf(point.z) > MAX_COORDINATE:
			return _rejected("vertex outside the supported coordinate range")
		box = box.expand(point)
	for index in indices:
		if index < 0 or index >= vertex_count:
			return _rejected("index %d outside %d vertices" % [index, vertex_count])
	var positions := vertices.to_byte_array()
	# Checked span: the last element must end inside the stream (64-bit integers in GDScript).
	var end: int = (vertex_count - 1) * POSITION_STRIDE + POSITION_STRIDE
	if positions.size() != vertex_count * POSITION_STRIDE or end > positions.size():
		return _rejected("position stream is %d bytes for %d vertices" % [positions.size(), vertex_count])
	return {"ok": true, "error": "", "positions": positions, "indices": indices.to_byte_array(),
		"vertex_count": vertex_count, "index_count": index_count, "triangles": triangles, "bounds": box}


## Every triangle surface of `mesh`, merged into one stream in the mesh's own frame.
static func from_mesh(mesh: Mesh) -> Dictionary:
	if mesh == null:
		return _rejected("no mesh")
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var any_indexed := false
	for surface in mesh.get_surface_count():
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays := mesh.surface_get_arrays(surface)
		if arrays.size() <= Mesh.ARRAY_VERTEX or not (arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array):
			continue
		var surface_vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var base := vertices.size()
		if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] is PackedInt32Array \
				and not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			any_indexed = true
			for index in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
				indices.append(base + index)
		else:
			# A non-indexed surface joins the stream with explicit sequential indices.
			for i in surface_vertices.size():
				indices.append(base + i)
		vertices.append_array(surface_vertices)
	if vertices.is_empty():
		return _rejected("no triangle surfaces")
	return from_arrays(vertices, indices) if any_indexed else from_arrays(vertices)


## The hero-aircraft caster set, taken from the projected cue's bind-time shape so both always agree on what casts:
## one static stream in the model frame and one stream per articulated part in that part's frame.
## Returns {ok, error, casters: [{key, path, geometry, rest}], triangles}. `path` is empty for the static stream.
static func from_shape(shape: Dictionary) -> Dictionary:
	if shape.is_empty():
		return {"ok": false, "error": "empty shape", "casters": [], "triangles": 0}
	var casters: Array[Dictionary] = []
	var total := 0
	var merged: Mesh = shape.get("mesh")
	if merged != null:
		var geometry := from_mesh(merged)
		if not geometry.ok:
			return {"ok": false, "error": "static mesh: " + str(geometry.error), "casters": [], "triangles": 0}
		casters.append({"key": "static", "path": NodePath(), "geometry": geometry, "rest": Transform3D.IDENTITY})
		total += int(geometry.triangles)
	for part: Dictionary in shape.get("parts", []):
		var geometry := from_mesh(part.get("mesh"))
		if not geometry.ok:
			return {"ok": false, "error": "part %s: %s" % [str(part.get("path")), str(geometry.error)], "casters": [], "triangles": 0}
		casters.append({"key": "part:" + str(part.path), "path": part.path, "geometry": geometry,
			"rest": part.get("rest", Transform3D.IDENTITY)})
		total += int(geometry.triangles)
	if casters.is_empty():
		return {"ok": false, "error": "shape has no casting geometry", "casters": [], "triangles": 0}
	return {"ok": true, "error": "", "casters": casters, "triangles": total}


## Convenience for tests and probes: the caster set of a built aircraft root.
static func from_aircraft(model: Node3D) -> Dictionary:
	return from_shape(ProjectedShadow.collect(model))


static func _rejected(message: String) -> Dictionary:
	return {"ok": false, "error": message, "positions": PackedByteArray(), "indices": PackedByteArray(),
		"vertex_count": 0, "index_count": 0, "triangles": 0, "bounds": AABB()}
