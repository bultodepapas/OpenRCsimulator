## Compile the parked Stik from individual posed parts before batching by material.
extends SceneTree

const Reduce := preload("reduce_indices.gd")
const Fleet := preload("res://scenery/fleet.gd")
const Models := preload("res://scenery/club_parked_models.gd")
const Covering := preload("res://scenery/club_stik_covering.gdshader")
const Hardware := preload("res://scenery/club_stik_hardware.gdshader")
const TAIL := ["stab", "fin", "elevator", "rudder"]
var reducer: String
var finishes := {}
var maps := {}
var map_content := {}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path() or not FileAccess.file_exists(args[0]):
		printerr("Pass the absolute path to the compiled parked reducer")
		quit(1)
		return
	reducer = args[0]
	for tier: String in ["low", "standard", "high"]:
		finishes.clear()
		maps.clear()
		map_content.clear()
		if not _bake("stik-electric-6s", tier, "assembled"):
			quit(1)
			return
		for variant: String in ["assembled", "service", "assembled_honeybee"]:
			if not _bake(Fleet.STIK_ID, tier, variant):
				quit(1)
				return
	print("PARKED STIK EXTERIORS COMPLETE")
	quit()

func _bake(id: String, tier: String, variant: String) -> bool:
	var plane := Fleet.AirplaneBuilder.build(id, NAN, {}, "honeybee" if variant.ends_with("honeybee") else "")
	var aircraft: Node3D = plane.root
	if variant == "service":
		Fleet._configure_service(plane)
	else:
		Fleet._deploy_gear(plane)
		Fleet.AirplaneBuilder.apply_gear(plane, {}, 0.0)
		Fleet._apply_ground_pitch(aircraft, plane)
		if id == Fleet.STIK_ID:
			aircraft.rotation.x = deg_to_rad(Models.info(id).ground_pitch_deg)
	var bounds := {}
	Fleet._collect_bounds(aircraft, Transform3D.IDENTITY, "body", bounds)
	var box: AABB = bounds.body
	for part: AABB in bounds.values(): box = box.merge(part)
	var offset := Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
	# Origin of the installed inventory is fixed by the three contact wheels.
	# The legacy mesh had been recentered after losing the trailing edge.
	if variant != "service" and id == Fleet.STIK_ID:
		var legacy: Array = Models.info(Fleet.STIK_ID).ground_wheel_contacts
		var posed := Fleet.snapshot(Fleet.STIK_ID, "assembled", true)
		var difference := float(legacy[0][2]) - float(posed.ground_wheel_contacts[0][2])
		offset.z += difference
	var batches := {}
	_collect(aircraft, Transform3D(Basis.IDENTITY, offset), batches, tier, variant)
	aircraft.free()
	var mesh := ArrayMesh.new()
	for key: String in batches:
		var builder: SurfaceTool = batches[key].builder
		# append_from retains the entire original vertex buffer behind the selected indices.
		builder.deindex()
		builder.index()
		if tier == "low" and key == "fittings":
			var arrays := builder.commit_to_arrays()
			if not Reduce.run(reducer, "--fittings", arrays): return false
			builder = SurfaceTool.new()
			builder.create_from_arrays(arrays)
			builder.deindex()
			builder.index()
		builder.commit(mesh)
		var s := mesh.get_surface_count() - 1
		mesh.surface_set_material(s, batches[key].finish)
	mesh = _distance_levels(mesh, batches.keys())
	var triangles := 0
	for s in mesh.get_surface_count(): triangles += mesh.surface_get_array_index_len(s) / 3
	var label := id + "_" + variant + "_" + tier
	print(label, " ", triangles, " triangles / ", mesh.get_surface_count(), " draws ", mesh.get_aabb())
	return ResourceSaver.save(mesh, Models.DIR.path_join(label + ".res"), ResourceSaver.FLAG_COMPRESS) == OK

func _collect(node: Node3D, parent: Transform3D, batches: Dictionary, tier: String, variant: String) -> void:
	if not node.visible: return
	var part := str(node.name)
	# The closed fuselage conceals the radio, fuel tank and lining. Maintenance exposes them.
	if variant != "service" and (part == "fuselage_lining" or part.begins_with("fuel_tank") or part.begins_with("receiver_battery")): return
	var xf := parent * node.transform
	if node is MeshInstance3D and node.mesh:
		var piece := ImporterMesh.new()
		for s in node.mesh.get_surface_count():
			var indexed := SurfaceTool.new()
			indexed.create_from_arrays(node.mesh.surface_get_arrays(s))
			indexed.index()
			piece.add_surface(Mesh.PRIMITIVE_TRIANGLES, indexed.commit_to_arrays())
		piece.generate_lods(25.0, 60.0, [])
		for s in node.mesh.get_surface_count():
			var arrays := piece.get_surface_arrays(s)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var chosen := indices
			var mat := node.get_active_material(s) as BaseMaterial3D
			var coated := mat != null and (mat.resource_name.begins_with("classic-covering-v") or
				mat.resource_name.begins_with("propeller-varnished"))
			# Even Low needs the leading edge, prop and tyres in silhouette.
			var lean := tier == "low" and not coated and not (mat and mat.resource_name.begins_with("rubber:"))
			var ratio := 0.50 if tier == "high" else (0.025 if lean else 0.12)
			var target := maxi(24 if lean else 96, roundi(indices.size() * ratio))
			if part not in TAIL or tier == "low":
				if part in TAIL: target = maxi(24, indices.size() / 3)
				for l in piece.get_surface_lod_count(s):
					var candidate := piece.get_surface_lod_indices(s, l)
					if candidate.size() >= 18 and absi(candidate.size() - target) < absi(chosen.size() - target):
						chosen = candidate
			arrays[Mesh.ARRAY_INDEX] = chosen
			var key := Fleet._material_key(mat)
			if mat and not coated and (
					tier == "low" or (not mat.albedo_texture and not mat.normal_enabled and
					(tier == "standard" or not mat.roughness_texture))):
				# Wood, rubber, metal and plastic keep their individual finishes in one draw.
				key = "fittings"
				arrays = _hardware_arrays(arrays, mat)
			elif part in TAIL:
				key += "/tail"
			var selected := ArrayMesh.new()
			selected.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			if not batches.has(key):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				if not finishes.has(key):
					if key == "fittings":
						var hardware := ShaderMaterial.new()
						hardware.shader = Hardware
						finishes[key] = hardware
					else:
						finishes[key] = _finish(mat, tier)
				batches[key] = {builder = st, finish = finishes[key]}
			batches[key].builder.append_from(selected, 0, xf)
	for child in node.get_children():
		if child is Node3D: _collect(child, xf, batches, tier, variant)

func _hardware_arrays(arrays: Array, mat: BaseMaterial3D) -> Array:
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	var color := mat.albedo_color
	var metallic := mat.metallic
	var roughness := mat.roughness
	var colors := PackedColorArray()
	colors.resize(count)
	colors.fill(color)
	# Low samples the small engine maps at bake time. The other tiers retain them.
	if mat.albedo_texture and not mat.resource_name.begins_with("classic-covering-gap"):
		var image := Models.Stock._small_mip(mat.albedo_texture, 64)
		if image and arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array:
			for i in count:
				var uv: Vector2 = arrays[Mesh.ARRAY_TEX_UV][i]
				colors[i] *= image.get_pixel(posmod(int(uv.x * image.get_width()), image.get_width()),
					posmod(int(uv.y * image.get_height()), image.get_height()))
		metallic *= Models.Stock._mean_channel(mat.metallic_texture, mat.metallic_texture_channel)
		roughness *= Models.Stock._mean_channel(mat.roughness_texture, mat.roughness_texture_channel)
	var finish := PackedVector2Array()
	finish.resize(count)
	finish.fill(Vector2(metallic, roughness))
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = arrays[Mesh.ARRAY_VERTEX]
	out[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
	out[Mesh.ARRAY_COLOR] = colors
	out[Mesh.ARRAY_TEX_UV] = finish
	out[Mesh.ARRAY_INDEX] = arrays[Mesh.ARRAY_INDEX]
	return out

func _distance_levels(mesh: ArrayMesh, keys: Array) -> ArrayMesh:
	var source := ImporterMesh.from_mesh(mesh)
	source.generate_lods(25.0, 60.0, [])
	var result := ArrayMesh.new()
	for s in source.get_surface_count():
		var arrays := source.get_surface_arrays(s)
		var lods := {}
		var key: String = keys[s]
		for i in source.get_surface_lod_count(s):
			var reduced := source.get_surface_lod_indices(s, i)
			if key.ends_with("/tail") and not _has_stik_tail(arrays[Mesh.ARRAY_VERTEX], reduced, mesh.get_aabb().end):
				continue
			lods[source.get_surface_lod_size(s, i)] = reduced
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
		result.surface_set_material(s, mesh.surface_get_material(s))
	return result

## The service and painted variants collapse at different triangle counts.
## Require actual projected area (m²) on both sides and above the rear fuselage.
func _has_stik_tail(points: PackedVector3Array, indices: PackedInt32Array, tip: Vector3) -> bool:
	var left := 0.0
	var right := 0.0
	var fin := 0.0
	for i in range(0, indices.size(), 3):
		var a := points[indices[i]]
		var b := points[indices[i + 1]]
		var c := points[indices[i + 2]]
		var center := (a + b + c) / 3.0
		if center.z < tip.z - 0.33: continue
		var area := (b - a).cross(c - a) * 0.5
		if center.x < -0.09: left += absf(area.y)
		if center.x > 0.09: right += absf(area.y)
		if center.y > tip.y - 0.13: fin += absf(area.x)
	return minf(left, right) > 0.012 and fin > 0.025

func _finish(source: Material, tier: String) -> Material:
	if not source is BaseMaterial3D: return source
	var mat := source.duplicate() as BaseMaterial3D
	# Workshop paint bindings keep an undo copy of the entire original material.
	for tag: StringName in mat.get_meta_list(): mat.remove_meta(tag)
	for property: Dictionary in source.get_property_list():
		if property.type != TYPE_OBJECT: continue
		var tex := source.get(property.name) as Texture2D
		if not tex: continue
		# Imported embedded textures can have a path but discard their backing buffer.
		# A standalone compressed texture is already owned by a distributable resource.
		if tier != "low" and tex is CompressedTexture2D and ResourceLoader.exists(tex.resource_path): continue
		if not maps.has(tex):
			var img := tex.get_image()
			if img.is_compressed(): img.decompress()
			var limit := 1024 if tier == "high" else (512 if tier == "standard" else 256)
			if not source.resource_name.contains("covering"): limit /= 4
			elif str(property.name) != "albedo_texture": limit /= 2
			var scale := minf(1.0, float(limit) / maxi(img.get_width(), img.get_height()))
			img.resize(maxi(1, roundi(img.get_width()*scale)), maxi(1, roundi(img.get_height()*scale)), Image.INTERPOLATE_LANCZOS)
			img.generate_mipmaps()
			var digest := HashingContext.new()
			digest.start(HashingContext.HASH_SHA256)
			digest.update(img.get_data())
			var key := "%s/%s/%s" % [img.get_size(), img.get_format(), digest.finish().hex_encode()]
			if not map_content.has(key):
				var packed := PortableCompressedTexture2D.new()
				packed.keep_compressed_buffer = true
				packed.create_from_image(img, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
				map_content[key] = packed
			maps[tex] = map_content[key]
		mat.set(property.name, maps[tex])
	if source.resource_name.begins_with("classic-covering-v") and mat.albedo_texture:
		var film := ShaderMaterial.new()
		film.shader = Covering
		film.set_shader_parameter("covering", mat.albedo_texture)
		film.set_shader_parameter("roughness", mat.roughness)
		return film
	return mat
