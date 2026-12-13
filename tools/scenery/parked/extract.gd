## Offline input to reduce.cpp. Records the original, posed exterior colours in linear RGB.
extends SceneTree

const Fleet = preload("res://scenery/fleet.gd")
const Parked = preload("res://scenery/parked_aircraft.gd")
const Airplane = preload("res://render/airplane.gd")
const Catalog = preload("res://app_state/aircraft_catalog.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1, 2] or not args[0].is_absolute_path():
		printerr("expected one absolute scratch directory")
		quit(1)
		return
	if args.size() == 2 and args[1] == "honeybee":
		quit(0 if _write(Catalog.DEFAULT_ID, "assembled", args[0], "honeybee") else 1)
		return
	for entry: Dictionary in Catalog.player_entries():
		var id := str(entry.id)
		if Catalog.is_rotorcraft(id):
			continue
		if not _write(id, "assembled", args[0]):
			quit(1)
			return
	if not _write(Catalog.DEFAULT_ID, "service", args[0]):
		quit(1)
		return
	if not _write(Catalog.DEFAULT_ID, "assembled", args[0], "honeybee"):
		quit(1)
		return
	print("PARKED SHELL EXTRACTION COMPLETE")
	quit()

func _write(id: String, config: String, scratch: String, paint := "") -> bool:
	var mesh: ArrayMesh
	var shift := Vector3.ZERO
	var info := Parked.info(id, config)
	if paint == "honeybee":
		var airframe := Airplane.build(id, NAN, {}, paint)
		if airframe.is_empty():
			return false
		var model: Node3D = airframe.root
		Fleet._apply_ground_pitch(model, airframe)
		mesh = Fleet._collect_mesh(model, true).mesh
		model.free()
		var box := mesh.get_aabb()
		shift = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
	elif not info.is_empty():
		mesh = Parked.mesh(id, config, "high")
	else:
		var snapshot := Fleet.snapshot(id, config, true)
		if snapshot.is_empty():
			return false
		mesh = snapshot.mesh
		var box := mesh.get_aabb()
		shift = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
		info = {size = [box.size.x, box.size.y, box.size.z], collision_parts = snapshot.collision_parts}
	if mesh == null:
		return false
	var stem := scratch.path_join(id + "_" + config + ("_" + paint if not paint.is_empty() else ""))
	var file := FileAccess.open(stem + ".bin", FileAccess.WRITE)
	if file == null:
		return false
	var image_cache := {}
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vertices.size()))
		var material := mesh.surface_get_material(surface) as BaseMaterial3D
		var base := Color.WHITE
		var albedo: Image
		if material != null:
			base = material.albedo_color.srgb_to_linear()
			var tex := material.albedo_texture
			if tex != null:
				if not image_cache.has(tex):
					image_cache[tex] = Parked._small_mip(tex, 256)
				albedo = image_cache[tex]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var stream := PackedFloat32Array()
		stream.resize(vertices.size() * 6)
		for i in vertices.size():
			var v := vertices[i] + shift
			var color := base
			if albedo != null and uv.size() == vertices.size():
				color *= albedo.get_pixel(posmod(floori(uv[i].x * albedo.get_width()), albedo.get_width()),
					posmod(floori(uv[i].y * albedo.get_height()), albedo.get_height())).srgb_to_linear()
			stream[i*6] = v.x
			stream[i*6+1] = v.y
			stream[i*6+2] = v.z
			stream[i*6+3] = color.r
			stream[i*6+4] = color.g
			stream[i*6+5] = color.b
		file.store_32(vertices.size())
		file.store_32(indices.size())
		file.store_buffer(stream.to_byte_array())
		file.store_buffer(indices.to_byte_array())
	var f := FileAccess.open(stem + ".json", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(info, "\t", true, true) + "\n")
	print("extracted ", id, " ", config, " ", mesh.get_aabb())
	return true
