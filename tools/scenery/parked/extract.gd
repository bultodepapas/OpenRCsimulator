## Offline input to reduce.cpp. Records the original, posed exterior colours in linear RGB.
extends SceneTree

const Fleet = preload("res://scenery/fleet.gd")
const Parked = preload("res://scenery/parked_aircraft.gd")
const Airplane = preload("res://render/airplane.gd")
const Catalog = preload("res://app_state/aircraft_catalog.gd")

const Finish := preload("sample_finish.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		printerr("Parked colour extraction requires the Compatibility renderer.")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1, 2] or not args[0].is_absolute_path() or (args.size() == 2 and args[1] not in ["honeybee", "factory-stik"]):
		printerr("expected one absolute scratch directory")
		quit(1)
		return
	if args.size() == 2:
		quit(0 if await _write(Catalog.DEFAULT_ID, "assembled", args[0], "honeybee" if args[1] == "honeybee" else "") else 1)
		return
	for entry: Dictionary in Catalog.player_entries():
		var id := str(entry.id)
		if Catalog.is_rotorcraft(id):
			continue
		if not await _write(id, "assembled", args[0]):
			quit(1)
			return
	if not await _write(Catalog.DEFAULT_ID, "service", args[0]):
		quit(1)
		return
	if not await _write(Catalog.DEFAULT_ID, "assembled", args[0], "honeybee"):
		quit(1)
		return
	print("PARKED SHELL EXTRACTION COMPLETE")
	quit()

func _write(id: String, config: String, scratch: String, paint := "") -> bool:
	var mesh: ArrayMesh
	var shift := Vector3.ZERO
	var info := Parked.info(id, config)
	if id == Catalog.DEFAULT_ID and config == "assembled":
		# The historical factory snapshot lost both tail surfaces before the Low reducer ran.
		var snapshot := Fleet.snapshot(id, config, true)
		mesh = snapshot.mesh
		if paint == "honeybee":
			var airframe := Airplane.build(id, NAN, {}, paint)
			if airframe.is_empty():
				return false
			var model: Node3D = airframe.root
			Fleet._deploy_gear(airframe)
			Airplane.apply_gear(airframe, {}, 0.0)
			model.rotation.x = deg_to_rad(info.ground_pitch_deg)
			mesh = Fleet._collect_mesh(model, true).mesh
			model.free()
		# Keep both finishes on the same wheel contacts after restoring the trailing edge.
		var box := mesh.get_aabb()
		shift = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
		shift.z += float(info.ground_wheel_contacts[0][2]) - float(snapshot.ground_wheel_contacts[0][2])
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
		var source_material := mesh.surface_get_material(surface)
		var finish := PackedColorArray()
		if source_material is ShaderMaterial:
			finish = await Finish.colors(self, arrays, source_material)
			if finish.size() != vertices.size(): return false
		var material := source_material as BaseMaterial3D
		var base := Color.WHITE
		var albedo: Image
		if material != null:
			base = material.albedo_color.srgb_to_linear()
			var tex := material.albedo_texture
			if tex != null:
				if not image_cache.has(tex):
					image_cache[tex] = Parked._small_mip(tex, 256)
				albedo = image_cache[tex]
				if albedo == null:
					printerr("Missing parked albedo: ", tex.resource_path)
					return false
		var vertex_colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var stream := PackedFloat32Array()
		stream.resize(vertices.size() * 6)
		for i in vertices.size():
			var v := vertices[i] + shift
			var color := finish[i] if not finish.is_empty() else base
			if material != null and material.vertex_color_use_as_albedo and not vertex_colors.is_empty():
				var tint := vertex_colors[i]
				color *= tint.srgb_to_linear() if material.vertex_color_is_srgb else tint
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
