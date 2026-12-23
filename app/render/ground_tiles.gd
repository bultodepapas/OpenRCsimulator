## LGT-12: the turf around the runway as several meshes, so every lamp there reaches the ground.
## Mobile lights one mesh with at most 8 omni and 8 spot lamps, Compatibility with a project limit, and both drop the
## rest without a warning. At night 47 lamps reach the Club turf, which used to be one mesh. Forward+ has no such limit
## and keeps the single mesh. The turf is flat here, so the tiles only change how it is cut, never its shape.
extends RefCounted

## Tile edges in metres, east (x) and south (z) of the field origin. The narrow rows part the threshold stakes, which
## stand 4 m apart; the columns part the runway edge stakes, 20 m apart, and the buildings along the pit line.
const EDGES_X: Array[float] = [-60.0, -20.0, 20.0, 60.0]
const EDGES_Z: Array[float] = [-24.0, -17.0, -13.0, -4.0, 11.0, 32.0]
## The mesh's own ring that the tiles are joined to. Everything beyond it keeps its original triangles.
const RING_M := 150.0
const RING_TOLERANCE_M := 0.01
## The turf outside the tiles is cut at the block's corners. One ring would hold every lamp inside its bounding box, and
## the engine pairs lamps with meshes by that box.
const WEDGES := 4


static func needed() -> bool:
	return RenderingServer.get_current_rendering_method() != "forward_plus"


## Cuts `ground` (centred on the origin) into {outer: ArrayMesh, tiles: Array[ArrayMesh]}, where `tiles` also holds the
## other wedges. Returns {} when the mesh is not flat inside RING_M or has no ring of vertices there, and the caller
## keeps its single mesh.
static func split(ground: Mesh) -> Dictionary:
	if ground == null or ground.get_surface_count() != 1:
		return {}
	var arrays: Array = ground.surface_get_arrays(0)
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
		return {}
	var source: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var ring: Array[Vector2] = [] # (azimuth, source index)
	var inside := PackedByteArray()
	inside.resize(source.size())
	for i in source.size():
		var radius := Vector2(source[i].x, source[i].z).length()
		if radius > RING_M + RING_TOLERANCE_M:
			continue
		if source[i].y != 0.0:
			return {}
		inside[i] = 1
		if radius >= RING_M - RING_TOLERANCE_M:
			ring.append(Vector2(atan2(source[i].z, source[i].x), i))
	if ring.size() < 3:
		return {}
	ring.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var moved := {}
	for i in range(0, triangles.size(), 3):
		if inside[triangles[i]] and inside[triangles[i + 1]] and inside[triangles[i + 2]]:
			continue
		for k in 3:
			indices.append(_moved(source, triangles[i + k], vertices, moved))
	var ring_loop: Array[Vector2] = []
	for point: Vector2 in ring:
		ring_loop.append(Vector2(point.x, _moved(source, int(point.y), vertices, moved)))
	var tile_loop: Array[Vector2] = []
	for corner: Vector2 in _outline():
		tile_loop.append(Vector2(atan2(corner.y, corner.x), vertices.size()))
		vertices.append(Vector3(corner.x, 0.0, corner.y))
	tile_loop.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	_join(ring_loop, tile_loop, vertices, indices)
	var tiles: Array[ArrayMesh] = []
	for ix in EDGES_X.size() - 1:
		for iz in EDGES_Z.size() - 1:
			var x0 := EDGES_X[ix]
			var x1 := EDGES_X[ix + 1]
			var z0 := EDGES_Z[iz]
			var z1 := EDGES_Z[iz + 1]
			tiles.append(_mesh(PackedVector3Array([Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x0, 0, z1), Vector3(x1, 0, z1)]),
				PackedInt32Array([0, 1, 2, 1, 3, 2])))
	var wedges := _wedges(vertices, indices)
	var outer: ArrayMesh = wedges.pop_front()
	wedges.append_array(tiles)
	return {outer = outer, tiles = wedges}


## Sorts the triangles by the side of the block they face, seen from the origin.
static func _wedges(vertices: PackedVector3Array, indices: PackedInt32Array) -> Array[ArrayMesh]:
	var corners := PackedFloat64Array([atan2(EDGES_Z[0], EDGES_X[0]), atan2(EDGES_Z[0], EDGES_X[-1]),
		atan2(EDGES_Z[-1], EDGES_X[-1]), atan2(EDGES_Z[-1], EDGES_X[0])]) # rising: north side first, then east, south
	var parts: Array[PackedInt32Array] = []
	for i in WEDGES:
		parts.append(PackedInt32Array())
	for i in range(0, indices.size(), 3):
		var centre := vertices[indices[i]] + vertices[indices[i + 1]] + vertices[indices[i + 2]]
		var side := corners.bsearch(atan2(centre.z, centre.x)) - 1
		parts[posmod(side, WEDGES)].append_array([indices[i], indices[i + 1], indices[i + 2]])
	var out: Array[ArrayMesh] = []
	for part in parts:
		var own := PackedVector3Array()
		var remapped := PackedInt32Array()
		var moved := {}
		for index in part:
			remapped.append(_moved(vertices, index, own, moved))
		out.append(_mesh(own, remapped))
	return out


static func _moved(source: PackedVector3Array, index: int, vertices: PackedVector3Array, moved: Dictionary) -> int:
	if not moved.has(index):
		moved[index] = vertices.size()
		vertices.append(source[index])
	return moved[index]


## Every tile corner on the outside of the block, so its edges share all their vertices with the turf around them.
static func _outline() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for x: float in EDGES_X:
		out.append(Vector2(x, EDGES_Z[0]))
		out.append(Vector2(x, EDGES_Z[-1]))
	for z: float in EDGES_Z.slice(1, -1):
		out.append(Vector2(EDGES_X[0], z))
		out.append(Vector2(EDGES_X[-1], z))
	return out


## Fills the band between two loops around the origin, each sorted by azimuth, advancing the one that is behind.
static func _join(outer: Array[Vector2], inner: Array[Vector2], vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var o := 0
	var n := 0
	while o < outer.size() or n < inner.size():
		var a := int(outer[o % outer.size()].y)
		var b := int(inner[n % inner.size()].y)
		var next_outer := outer[(o + 1) % outer.size()].x + (TAU if o + 1 >= outer.size() else 0.0)
		var next_inner := inner[(n + 1) % inner.size()].x + (TAU if n + 1 >= inner.size() else 0.0)
		var c: int
		if n >= inner.size() or (o < outer.size() and next_outer <= next_inner):
			o += 1
			c = int(outer[o % outer.size()].y)
		else:
			n += 1
			c = int(inner[n % inner.size()].y)
		# Godot draws clockwise faces: seen from above, the cross product of the two edges points down.
		if (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a]).y > 0.0:
			indices.append_array([a, c, b])
		else:
			indices.append_array([a, b, c])


static func _mesh(vertices: PackedVector3Array, indices: PackedInt32Array) -> ArrayMesh:
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
