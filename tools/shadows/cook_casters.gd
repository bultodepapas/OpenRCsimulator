## Offline projected-shadow carrier cook. Uses the production collection and tagging paths.
extends SceneTree

const Airplane := preload("res://render/airplane.gd")
const Projected := preload("res://render/projected_shadow.gd")
const MultirotorData := preload("res://physics/multirotor_data.gd")
const MultirotorVisual := preload("res://vehicles/multirotor/multirotor_visual.gd")
const MULTIROTOR_ID := "openrc-fpv5-x1"

var scratch := ""
var destination := ""
var simplifier := ""
var serial := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--scratch="): scratch = argument.trim_prefix("--scratch=")
		if argument.begins_with("--dest="): destination = argument.trim_prefix("--dest=")
		if argument.begins_with("--simplifier="): simplifier = argument.trim_prefix("--simplifier=")
	if not scratch.is_absolute_path() or not destination.is_absolute_path() or not simplifier.is_absolute_path() \
			or DirAccess.dir_exists_absolute(scratch) or DirAccess.dir_exists_absolute(destination) \
			or not FileAccess.file_exists(simplifier):
		_fail("fresh absolute --dest and --scratch, and an absolute --simplifier are required")
		return
	if DirAccess.make_dir_recursive_absolute(scratch) != OK or DirAccess.make_dir_recursive_absolute(destination) != OK:
		_fail("cannot create output directories")
		return
	var airplane: Dictionary = Airplane.build(Airplane.STIK_ID, NAN)
	if airplane.is_empty():
		_fail("stock Ugly Stik failed to build")
		return
	root.add_child(airplane.root)
	Projected.tag_articulation(airplane)
	var shape: Dictionary = Projected.collect(airplane.root)
	var ok := _cook(Airplane.STIK_ID, shape)
	airplane.root.free()
	if not ok:
		_fail("Ugly Stik cook failed")
		return
	var data: Dictionary = MultirotorData.load_file("res://data/multirotors/openrc-fpv5-x1.json")
	if not data.get("ok", false):
		_fail("stock quad data was refused: " + str(data.get("errors")))
		return
	var prepared: Dictionary = MultirotorData.prepare(data.data, data.sha256)
	if not prepared.get("ok", false):
		_fail("stock quad data failed preparation: " + str(prepared.get("errors")))
		return
	var visual := MultirotorVisual.new()
	if not visual.build(prepared.prepared) or visual.fixture or not visual.complete_rotors:
		_fail("stock imported quad visual failed to build: " + visual.error + " " + visual.fallback_reason)
		return
	root.add_child(visual.root)
	for rotor: Dictionary in visual.rotors:
		Projected.tag_rotor(rotor.pivot)
	shape = Projected.collect(visual.root)
	ok = _cook(MULTIROTOR_ID, shape)
	visual.root.free()
	if not ok:
		_fail("quad cook failed")
		return
	print("SHADOW COOK: complete")
	quit(0)


func _cook(id: String, shape: Dictionary) -> bool:
	if shape.is_empty():
		printerr(id, ": no collected geometry")
		return false
	var carriers: Array[ArrayMesh] = []
	if shape.get("mesh") is ArrayMesh:
		carriers.append(shape.mesh)
	for part: Dictionary in shape.get("parts", []):
		if not part.get("mesh") is ArrayMesh:
			printerr(id, ": invalid articulated carrier")
			return false
		carriers.append(part.mesh)
	if carriers.is_empty():
		return false
	var meshes := {}
	var source_bounds := {}
	var full_triangles := 0
	var reduced_triangles := 0
	for carrier: ArrayMesh in carriers:
		if carrier.get_surface_count() != 1 or carrier.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
			printerr(id, ": expected one triangle surface per carrier")
			return false
		var arrays := carrier.surface_get_arrays(0)
		if arrays[Mesh.ARRAY_INDEX] != null and not arrays[Mesh.ARRAY_INDEX].is_empty():
			printerr(id, ": original carrier is unexpectedly indexed")
			return false
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if vertices.is_empty() or vertices.size() % 3 != 0:
			return false
		var bytes := vertices.to_byte_array()
		if bytes.size() != vertices.size() * 12:
			printerr(id, ": the cook requires 32-bit Vector3 positions")
			return false
		var bounds := Projected._mesh_box(carrier, vertices)
		if not bounds.is_finite():
			printerr(id, ": invalid source carrier bounds")
			return false
		var context := HashingContext.new()
		context.start(HashingContext.HASH_SHA256)
		context.update(bytes)
		var digest := context.finish().hex_encode()
		source_bounds[digest] = bounds
		full_triangles += vertices.size() / 3
		var reduced: ArrayMesh = meshes.get(digest)
		if reduced == null:
			reduced = _simplify(bytes, vertices.size())
			if reduced == null:
				return false
			reduced.resource_scene_unique_id = "ArrayMesh_" + digest
			reduced.set_meta("source_bounds", bounds)
			meshes[digest] = reduced
		elif reduced.get_meta("source_bounds") != bounds:
			printerr(id, ": equal source vertices produced different bounds")
			return false
		reduced_triangles += reduced.surface_get_array_index_len(0) / 3
	var resource := Resource.new()
	resource.resource_scene_unique_id = "Resource_shadow"
	resource.set_meta("casters", meshes)
	var path := destination.path_join(id + ".res")
	var error := ResourceSaver.save(resource, path, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		printerr(id, ": resource save error ", error)
		return false
	# Check the persisted resource, not just the in-memory objects: runtime uses
	# these original bounds before it has uploaded the full-detail carrier.
	var saved := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if saved == null or not saved.get_meta("casters", null) is Dictionary:
		printerr(id, ": saved caster resource cannot be read")
		return false
	var saved_meshes: Dictionary = saved.get_meta("casters")
	if saved_meshes.size() != source_bounds.size():
		printerr(id, ": saved caster count differs")
		return false
	for digest: String in source_bounds:
		var saved_mesh: Variant = saved_meshes.get(digest)
		if not saved_mesh is ArrayMesh or not saved_mesh.has_meta("source_bounds") \
				or saved_mesh.get_meta("source_bounds") != source_bounds[digest]:
			printerr(id, ": saved source bounds differ for ", digest)
			return false
	print("SHADOW COOK ", id, ": ", carriers.size(), " carriers, ", meshes.size(), " unique, ",
		full_triangles, " -> ", reduced_triangles, " triangles; ", path)
	return true


func _simplify(bytes: PackedByteArray, count: int) -> ArrayMesh:
	serial += 1
	var input := scratch.path_join("%d.in" % serial)
	var output := scratch.path_join("%d.out" % serial)
	var file := FileAccess.open(input, FileAccess.WRITE)
	if file == null:
		return null
	file.store_32(count)
	file.store_buffer(bytes)
	file.close()
	var log := []
	var code := OS.execute(simplifier, [input, output], log, true)
	if code != 0:
		printerr("simplifier failed ", code, ": ", str(log))
		return null
	var result := FileAccess.get_file_as_bytes(output)
	if result.size() < 8:
		return null
	var vertex_count := result.decode_u32(0)
	var index_count := result.decode_u32(4)
	if vertex_count == 0 or vertex_count > count or index_count == 0 or index_count > count or index_count % 3 != 0 \
			or result.size() != 8 + vertex_count * 12 + index_count * 4:
		printerr("invalid simplifier output")
		return null
	var floats := result.slice(8, 8 + vertex_count * 12).to_float32_array()
	var vertices := PackedVector3Array()
	vertices.resize(vertex_count)
	for i in vertex_count:
		vertices[i] = Vector3(floats[3 * i], floats[3 * i + 1], floats[3 * i + 2])
		if not vertices[i].is_finite():
			printerr("non-finite simplified vertex")
			return null
	var indices := result.slice(8 + vertex_count * 12).to_int32_array()
	for index: int in indices:
		if index < 0 or index >= vertex_count:
			printerr("invalid simplified index")
			return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _fail(message: String) -> void:
	printerr("SHADOW COOK ERROR: ", message)
	quit(1)
