## Compile the parked Stik from individual posed parts before batching by material.
extends SceneTree

const Fleet := preload("res://scenery/fleet.gd")
const Models := preload("res://scenery/club_parked_models.gd")
const Covering := preload("res://scenery/club_stik_covering.gdshader")
const TAIL := ["stab", "fin", "elevator", "rudder"]
var finishes := {}
var maps := {}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for tier: String in ["standard", "high"]:
		finishes.clear()
		maps.clear()
		for variant: String in ["assembled", "service", "assembled_honeybee"]:
			if not _bake(tier, variant):
				quit(1)
				return
	print("PARKED STIK EXTERIORS COMPLETE")
	quit()

func _bake(tier: String, variant: String) -> bool:
	var plane := Fleet.AirplaneBuilder.build(Fleet.STIK_ID, NAN, {}, "honeybee" if variant.ends_with("honeybee") else "")
	var aircraft: Node3D = plane.root
	if variant == "service":
		Fleet._configure_service(plane)
	else:
		Fleet._deploy_gear(plane)
		Fleet.AirplaneBuilder.apply_gear(plane, {}, 0.0)
		aircraft.rotation.x = deg_to_rad(Models.info(Fleet.STIK_ID).ground_pitch_deg)
	var bounds := {}
	Fleet._collect_bounds(aircraft, Transform3D.IDENTITY, "body", bounds)
	var box: AABB = bounds.body
	for part: AABB in bounds.values(): box = box.merge(part)
	var offset := Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
	# Origin of the installed inventory is fixed by the three contact wheels.
	# The legacy mesh had been recentered after losing the trailing edge.
	if variant != "service":
		var legacy: Array = Models.info(Fleet.STIK_ID).ground_wheel_contacts
		var posed := Fleet.snapshot(Fleet.STIK_ID, "assembled", true)
		var difference := float(legacy[0][2]) - float(posed.ground_wheel_contacts[0][2])
		offset.z += difference
	var batches := {}
	_collect(aircraft, Transform3D(Basis.IDENTITY, offset), batches, tier, variant)
	aircraft.free()
	var mesh := ArrayMesh.new()
	var triangles := 0
	for key: String in batches:
		var builder: SurfaceTool = batches[key].builder
		builder.index()
		builder.commit(mesh)
		var s := mesh.get_surface_count() - 1
		mesh.surface_set_material(s, batches[key].finish)
		triangles += mesh.surface_get_array_index_len(s) / 3
	var label := Fleet.STIK_ID + "_" + variant + "_" + tier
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
			# Keep the outline of small parts, including the four sheet-built tail surfaces.
			var ratio := 0.50 if tier == "high" else 0.12
			var target := maxi(96, roundi(indices.size() * ratio))
			if part not in TAIL:
				for l in piece.get_surface_lod_count(s):
					var candidate := piece.get_surface_lod_indices(s, l)
					if candidate.size() >= 18 and absi(candidate.size() - target) < absi(chosen.size() - target):
						chosen = candidate
			arrays[Mesh.ARRAY_INDEX] = chosen
			var selected := ArrayMesh.new()
			selected.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var mat: Material = node.get_active_material(s)
			var key := Fleet._material_key(mat)
			if not batches.has(key):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				if not finishes.has(key): finishes[key] = _finish(mat, tier)
				batches[key] = {builder = st, finish = finishes[key]}
			batches[key].builder.append_from(selected, 0, xf)
	for child in node.get_children():
		if child is Node3D: _collect(child, xf, batches, tier, variant)

func _finish(source: Material, tier: String) -> Material:
	if not source is BaseMaterial3D: return source
	var mat := source.duplicate() as BaseMaterial3D
	for property: Dictionary in source.get_property_list():
		if property.type != TYPE_OBJECT: continue
		var tex := source.get(property.name) as Texture2D
		if not tex or not tex.resource_path.is_empty(): continue
		if not maps.has(tex):
			var img := tex.get_image()
			if img.is_compressed(): img.decompress()
			var limit := 1024 if tier == "high" else 512
			var scale := minf(1.0, float(limit) / maxi(img.get_width(), img.get_height()))
			img.resize(maxi(1, roundi(img.get_width()*scale)), maxi(1, roundi(img.get_height()*scale)), Image.INTERPOLATE_LANCZOS)
			img.generate_mipmaps()
			var packed := PortableCompressedTexture2D.new()
			packed.keep_compressed_buffer = true
			packed.create_from_image(img, PortableCompressedTexture2D.COMPRESSION_MODE_S3TC, str(property.name).contains("normal"))
			maps[tex] = packed
		mat.set(property.name, maps[tex])
	if source.resource_name.begins_with("classic-covering-v") and mat.albedo_texture:
		var film := ShaderMaterial.new()
		film.shader = Covering
		film.set_shader_parameter("covering", mat.albedo_texture)
		film.set_shader_parameter("roughness", mat.roughness)
		return film
	return mat
