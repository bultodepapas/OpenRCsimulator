extends SceneTree
## VQ-RT-F5: CPU geometry intake for ray-traced casters. Headless and deterministic; no GPU.

const SceneGeometry := preload("res://render/ray_tracing/scene_geometry.gd")
const Projected := preload("res://render/projected_shadow.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_test_arrays()
	_test_meshes()
	_test_shape()
	print("RT scene geometry: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _triangle(offset := Vector3.ZERO) -> PackedVector3Array:
	return PackedVector3Array([offset + Vector3(-1, -1, 0), offset + Vector3(1, -1, 0), offset + Vector3(0, 1, 0)])


func _quad() -> PackedVector3Array:
	return PackedVector3Array([Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)])


func _surface(mesh: ArrayMesh, vertices: PackedVector3Array, indices := PackedInt32Array(),
		primitive := Mesh.PRIMITIVE_TRIANGLES) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	if not indices.is_empty():
		arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(primitive, arrays)


func _test_arrays() -> void:
	var plain := SceneGeometry.from_arrays(_triangle())
	check("non-indexed triangle is accepted", plain.ok and plain.triangles == 1 and plain.vertex_count == 3 and plain.index_count == 0)
	check("positions are 12 bytes per vertex", plain.positions.size() == 36 and plain.indices.is_empty())
	check("positions round-trip as float32", plain.positions.to_float32_array() == PackedFloat32Array([-1, -1, 0, 1, -1, 0, 0, 1, 0]))
	check("bounds cover the triangle", (plain.bounds as AABB).is_equal_approx(AABB(Vector3(-1, -1, 0), Vector3(2, 2, 0))))
	var indexed := SceneGeometry.from_arrays(_quad(), PackedInt32Array([0, 1, 2, 0, 2, 3]))
	check("indexed quad is accepted", indexed.ok and indexed.triangles == 2 and indexed.index_count == 6)
	check("indices are uint32", indexed.indices.to_int32_array() == PackedInt32Array([0, 1, 2, 0, 2, 3]))
	check("no vertices is rejected", not SceneGeometry.from_arrays(PackedVector3Array()).ok)
	check("two vertices are rejected", not SceneGeometry.from_arrays(PackedVector3Array([Vector3.ZERO, Vector3.ONE])).ok)
	check("index count not a multiple of three is rejected", not SceneGeometry.from_arrays(_quad(), PackedInt32Array([0, 1, 2, 3])).ok)
	var beyond := SceneGeometry.from_arrays(_triangle(), PackedInt32Array([0, 1, 7]))
	check("index beyond the vertices is rejected", not beyond.ok and str(beyond.error).contains("index 7"))
	check("negative index is rejected", not SceneGeometry.from_arrays(_triangle(), PackedInt32Array([0, -1, 2])).ok)
	var not_finite := _triangle()
	not_finite[1] = Vector3(NAN, 0, 0)
	check("NaN vertex is rejected", not SceneGeometry.from_arrays(not_finite).ok)
	not_finite[1] = Vector3(INF, 0, 0)
	check("infinite vertex is rejected", not SceneGeometry.from_arrays(not_finite).ok)
	var far := _triangle()
	far[2] = Vector3(0, 2.0e6, 0)
	check("vertex outside the coordinate range is rejected", not SceneGeometry.from_arrays(far).ok)
	var rejected := SceneGeometry.from_arrays(PackedVector3Array())
	check("a rejection carries no streams", rejected.positions.is_empty() and rejected.triangles == 0 and rejected.error != "")


func _test_meshes() -> void:
	check("null mesh is rejected", not SceneGeometry.from_mesh(null).ok)
	var plain := ArrayMesh.new()
	_surface(plain, _triangle())
	var a := SceneGeometry.from_mesh(plain)
	check("non-indexed mesh stays non-indexed", a.ok and a.index_count == 0 and a.triangles == 1)
	var mixed := ArrayMesh.new()
	_surface(mixed, _quad(), PackedInt32Array([0, 1, 2, 0, 2, 3]))
	_surface(mixed, _triangle(Vector3(0, 0, 5)))
	var b := SceneGeometry.from_mesh(mixed)
	check("indexed and non-indexed surfaces merge into one indexed stream", b.ok and b.vertex_count == 7 and b.triangles == 3)
	check("merged indices are rebased", b.indices.to_int32_array() == PackedInt32Array([0, 1, 2, 0, 2, 3, 4, 5, 6]))
	var lines := ArrayMesh.new()
	_surface(lines, PackedVector3Array([Vector3.ZERO, Vector3.ONE]), PackedInt32Array(), Mesh.PRIMITIVE_LINES)
	check("a mesh without triangle surfaces is rejected", not SceneGeometry.from_mesh(lines).ok)
	var with_lines := ArrayMesh.new()
	_surface(with_lines, PackedVector3Array([Vector3.ZERO, Vector3.ONE]), PackedInt32Array(), Mesh.PRIMITIVE_LINES)
	_surface(with_lines, _triangle())
	var c := SceneGeometry.from_mesh(with_lines)
	check("line surfaces are skipped", c.ok and c.triangles == 1 and c.vertex_count == 3)


## A hand-built model: a fuselage mesh, an elevator under a `*_hinge` node, a blended canopy and a non-casting marker.
func _test_shape() -> void:
	check("an empty shape is rejected", not SceneGeometry.from_shape({}).ok)
	var model := Node3D.new()
	model.name = "airplane"
	var fuselage := MeshInstance3D.new()
	fuselage.name = "fuselage"
	var fuselage_mesh := ArrayMesh.new()
	_surface(fuselage_mesh, _quad(), PackedInt32Array([0, 1, 2, 0, 2, 3]))
	fuselage.mesh = fuselage_mesh
	model.add_child(fuselage)
	var hinge := Node3D.new()
	hinge.name = "elevator_hinge"
	hinge.position = Vector3(0, 0, 2)
	model.add_child(hinge)
	var elevator := MeshInstance3D.new()
	var elevator_mesh := ArrayMesh.new()
	_surface(elevator_mesh, _triangle())
	elevator.mesh = elevator_mesh
	hinge.add_child(elevator)
	var canopy := MeshInstance3D.new()
	canopy.name = "canopy"
	var canopy_mesh := ArrayMesh.new()
	_surface(canopy_mesh, _triangle(Vector3(0, 1, 0)))
	canopy.mesh = canopy_mesh
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	canopy.material_override = glass
	model.add_child(canopy)
	var marker := MeshInstance3D.new()
	var marker_mesh := ArrayMesh.new()
	_surface(marker_mesh, _triangle(Vector3(5, 0, 0)))
	marker.mesh = marker_mesh
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(marker)

	var shape := Projected.collect(model)
	var result := SceneGeometry.from_shape(shape)
	check("the model yields a caster set", result.ok)
	check("one static stream and one articulated part", result.casters.size() == 2)
	check("blended canopy and non-casting marker are excluded", result.triangles == 3)
	check("triangle total equals the cue's shape", result.triangles == int(shape.triangles))
	var static_caster: Dictionary = result.casters[0]
	var part: Dictionary = result.casters[1]
	check("the static stream has no node path", static_caster.key == "static" and (static_caster.path as NodePath).is_empty())
	check("the static stream holds the fuselage", static_caster.geometry.triangles == 2)
	check("the part is the hinge", str(part.path) == "elevator_hinge" and part.geometry.triangles == 1)
	check("the part stream is in the hinge frame",
		(part.geometry.bounds as AABB).is_equal_approx(AABB(Vector3(-1, -1, 0), Vector3(2, 2, 0))))
	check("the part's rest pose is the hinge transform", (part.rest as Transform3D).origin.is_equal_approx(Vector3(0, 0, 2)))
	check("from_aircraft matches from_shape", SceneGeometry.from_aircraft(model).triangles == result.triangles)
	var broken := shape.duplicate()
	var bad_mesh := ArrayMesh.new()
	_surface(bad_mesh, PackedVector3Array([Vector3.ZERO, Vector3.ONE]), PackedInt32Array(), Mesh.PRIMITIVE_LINES)
	broken.mesh = bad_mesh
	var failed := SceneGeometry.from_shape(broken)
	check("an invalid static mesh rejects the whole set", not failed.ok and failed.casters.is_empty())
	model.free()
