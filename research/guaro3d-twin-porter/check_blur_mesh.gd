extends SceneTree
## Compare runtime disc triangle streams with an explicitly retained baseline script.
const Airplane := preload("res://render/airplane.gd")
const Blur := preload("res://render/propeller_blur.gd")
const HeliModel := preload("res://aircraft/hx700_model.gd")
const HeliBlur := preload("res://render/rotor/heli_rotor_blur.gd")


func _initialize() -> void:
	_run.call_deferred()


func _stream(mesh: ArrayMesh, surface: int) -> PackedByteArray:
	var arrays := mesh.surface_get_arrays(surface)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if indices.is_empty():
		for index in arrays[Mesh.ARRAY_VERTEX].size(): indices.append(index)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for index in indices:
		vertices.append(arrays[Mesh.ARRAY_VERTEX][index])
		normals.append(arrays[Mesh.ARRAY_NORMAL][index])
		colors.append(arrays[Mesh.ARRAY_COLOR][index])
	return var_to_bytes([vertices,normals,colors])


func _run() -> void:
	var legacy_path := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--legacy="): legacy_path = arg.trim_prefix("--legacy=")
	var legacy: Script = load(legacy_path) if not legacy_path.is_empty() else null
	if legacy == null:
		push_error("Supply --legacy= with the retained baseline script")
		quit(1)
		return
	var model := Airplane.build("guaro3d-twin-porter")
	root.add_child(model.root)
	var holder := Node3D.new()
	root.add_child(holder)
	var old: Node3D = legacy.attach(model,null,holder)
	var current := Blur.attach(model,null,holder)
	var failures := 0
	var surfaces := 0
	for rotor in 2:
		var a: ArrayMesh = old._rotor_observers[rotor]._disc.mesh
		var b: ArrayMesh = current._rotor_observers[rotor]._disc.mesh
		if a.get_surface_count() != b.get_surface_count(): failures += 1
		for surface in a.get_surface_count():
			surfaces += 1
			if _stream(a,surface) != _stream(b,surface): failures += 1
			var am := a.surface_get_material(surface) as StandardMaterial3D
			var bm := b.surface_get_material(surface) as StandardMaterial3D
			if [am.albedo_color,am.roughness,am.metallic,am.cull_mode,am.transparency] != [bm.albedo_color,bm.roughness,bm.metallic,bm.cull_mode,bm.transparency]: failures += 1
	holder.free()
	model.root.free()
	# Force the shared-profile fallback in this isolated process, bypassing the
	# helicopter's unchanged static cache without changing any source assets.
	HeliBlur._profile_data_loaded = true
	HeliBlur._profile_data = {}
	HeliBlur._profile_data_error = ""
	var heli := HeliModel.build()
	root.add_child(heli.root)
	for rotor: Node3D in [heli.main_rotor_mount, heli.tail_rotor]:
		var before: Dictionary = legacy.profile(rotor, heli.root)
		var after := HeliBlur.measured_profile(rotor, heli.root)
		if before.is_empty() or after.is_empty() or before != after:
			failures += 1
	heli.root.free()
	print("GTP_BLUR_STREAM_%s: %d material bands, %d failures" % ["OK" if failures == 0 else "FAIL",surfaces,failures])
	quit(0 if failures == 0 else 1)
