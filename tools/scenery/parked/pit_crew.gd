## Superseded by tools/scenery/population/low_people.gd (SC-HUM-14), which also ships the pilots and seated people.
## Do not run this over the current resource. It baked the working and standing SC-HUM-07 variants into unindexed, local-space cell arrays.
extends SceneTree

const Reduce := preload("reduce_indices.gd")
const Crew := preload("res://scenery/club_pit_crew.gd")
const Population := preload("res://scenery/population.gd")
const Prefabs := preload("res://scenery/prefabs.gd")
const Parked := preload("res://scenery/parked_aircraft.gd")
const ShaderClock := preload("res://render/shader_clock.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path() or not FileAccess.file_exists(args[0]):
		printerr("Pass the absolute path to the compiled parked reducer")
		quit(1)
		return
	ShaderClock.register()
	var crew := Crew.new()
	var atlases := {}
	for pose: String in ["working", "standing"]:
		for outfit: String in Population.ZONE_OUTFITS.pits.get(pose, Population.OUTFITS[pose]):
			var key := pose + "/" + outfit
			var source := Population._source(key)
			if source.parts.size() != 1 or source.parts[0].mesh.get_surface_count() != 1:
				printerr("Expected a merged outfit: ", key)
				quit(1)
				return
			var box: AABB = source.bounds
			var size: Vector3 = Prefabs.CATALOG["person_" + pose].size
			var fit := minf(1.0, minf(size.y / box.size.y, minf(size.x / box.size.x, size.z / box.size.z)))
			var center := Vector3(box.get_center().x, box.position.y, box.get_center().z)
			var part: Dictionary = source.parts[0]
			var xf: Transform3D = Transform3D(Basis.from_scale(Vector3.ONE * fit), -center * fit) * part.transform
			var mesh := ImporterMesh.from_mesh(part.mesh)
			var a := mesh.get_surface_arrays(0)
			var texture: Texture2D = mesh.get_surface_material(0).get_shader_parameter("base_texture")
			if not atlases.has(texture):
				atlases[texture] = Parked._small_mip(texture, 512)
			var atlas: Image = atlases[texture]
			var colors := PackedColorArray()
			for uv: Vector2 in a[Mesh.ARRAY_TEX_UV]:
				var pixel := Vector2i(uv * Vector2(atlas.get_size())).clamp(Vector2i.ZERO, atlas.get_size() - Vector2i.ONE)
				colors.append(Color(atlas.get_pixelv(pixel), 1.0))
			a[Mesh.ARRAY_COLOR] = colors
			a[Mesh.ARRAY_VERTEX] = xf * a[Mesh.ARRAY_VERTEX]
			if not Reduce.run(args[0], "--outfit", a):
				quit(1)
				return
			var pos := PackedVector3Array()
			var nrm := PackedVector3Array()
			var col := PackedColorArray()
			for index in a[Mesh.ARRAY_INDEX]:
				pos.append(a[Mesh.ARRAY_VERTEX][index])
				nrm.append((xf.basis * a[Mesh.ARRAY_NORMAL][index]).normalized())
				col.append(colors[index])
			# A collapse can move a smooth corner past the face horizon. Cell
			# normals must agree with the clockwise side of each surviving face.
			for i in range(0, pos.size(), 3):
				var face := (pos[i + 2] - pos[i]).cross(pos[i + 1] - pos[i])
				if face.length_squared() < 1e-12: continue
				for j in range(i, i + 3):
					if face.dot(nrm[j]) <= 0.0: nrm[j] = face.normalized()
			crew.poses[key] = {pos = pos, nrm = nrm, col = col}
			print(key, " ", pos.size()/3, " triangles")
	if ResourceSaver.save(crew, Crew.PATH, ResourceSaver.FLAG_COMPRESS) != OK:
		quit(1)
		return
	print("CLUB PIT CREW COMPLETE")
	quit()
