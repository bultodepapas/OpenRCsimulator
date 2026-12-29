extends SceneTree
const Activity := preload("res://vehicles/ground/ground_scene.gd")
const Course := preload("res://physics/ground_vehicle/airfield_course.gd")
const Field := preload("res://data/field_loader.gd")
const View := preload("res://vehicles/ground/airfield_track_view.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func _initialize() -> void:
	var built := Course.build(Field.load_from())
	check(built.ok, "default course loads")
	if not built.ok:
		printerr(built.errors)
		quit(1)
		return
	var course: Dictionary = built.course
	var road := func(n: float, e: float) -> Dictionary: return Course.sample(course, n, e)
	var key := Activity._drive_surface_key(course, false)
	var options := {track_bands = true, cache_key = key}
	var view := View.build(course, road, null, options)
	var surface := view.get_node("DirtLoopSurface") as MeshInstance3D
	var next := course.duplicate(true)
	var warm := View.build(next, road, null, {track_bands = true, cache_key = Activity._drive_surface_key(next, false)})
	var reused := warm.get_node("DirtLoopSurface") as MeshInstance3D
	check(reused.mesh == surface.mesh and reused.material_override != surface.material_override
		and warm.get_node("ReliefShadow").mesh == view.get_node("ReliefShadow").mesh,
		"repeated drive keeps both meshes and has a private finish")
	warm.free()
	var changed := course.duplicate(true)
	changed.track.shoulder_m += 0.01
	check(Activity._drive_surface_key(changed, false) != key, "drive cache follows the actual layout")
	changed = course.duplicate(true)
	changed.surface_rects[0] += 0.01
	check(Activity._drive_surface_key(changed, false) != key, "drive cache follows ground geometry")
	changed = course.duplicate(true)
	changed.lake.identity = "another lake"
	check(Activity._drive_surface_key(changed, false) != key and Activity._drive_surface_key(course, true) != key,
		"drive cache separates lakes and road samplers")
	var bridge := view.get_node("TrackBridge") as MeshInstance3D
	check(bridge.get_aabb().size.distance_to(Vector3(8.6, 0.37, 3.44)) < 0.0001
		and (bridge.transform * Vector3(4.3, 0.0, 0.0)).distance_to(Vector3(3.44, 1.195, -37.02)) < 0.0001
		and bridge.mesh.get_surface_count() == 1 and bridge.mesh.get_faces().size() <= 1150 * 3,
		"bridge batch matches the raised lane and both wheel stops")
	_check_structure(bridge, 5, 1.60, 0.0)
	var arrays := surface.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var max_vertex_error := 0.0
	var max_face_error := 0.0
	var max_normal_error := 0.0
	var winding_valid := true
	for triangle in range(0, int(indices.size() / 3), 17):
		var a := vertices[indices[triangle * 3]]
		var b := vertices[indices[triangle * 3 + 1]]
		var c := vertices[indices[triangle * 3 + 2]]
		var normal := normals[indices[triangle * 3]]
		winding_valid = winding_valid and (b - a).cross(c - a).dot(normal) < 0.0
		var sample: Dictionary = road.call(-a.z, a.x)
		max_vertex_error = maxf(max_vertex_error, absf(a.y - float(sample.height_m) - 0.002))
		var nd: PackedFloat64Array = sample.normal_ned
		max_normal_error = maxf(max_normal_error, normal.distance_to(Vector3(nd[1], -nd[2], -nd[0])))
		var midpoint := (a + b + c) / 3.0
		max_face_error = maxf(max_face_error, absf(midpoint.y - float(road.call(-midpoint.z, midpoint.x).height_m) - 0.002))
	check(max_vertex_error < 0.00001, "render vertices match physics height plus 2 mm separation: %.8f m" % max_vertex_error)
	check(max_face_error < 0.008, "triangle interpolation error stays below 8 mm: %.6f m" % max_face_error)
	# ArrayMesh packs normals; its angular quantization is distinct from the float64 sampler.
	check(max_normal_error < 0.0002, "render normals match physical gradient within packed-normal precision: %.8f" % max_normal_error)
	check(winding_valid, "terrain uses visible clockwise Godot front faces")
	var tunnel := view.get_node("QuarryTunnel") as MeshInstance3D
	var edited: Dictionary = course.track.duplicate(true)
	edited.walls[-1].north_min_m += 0.1
	check(View._tunnel_parts(edited).is_empty(), "misaligned roof keeps its independent collision dimensions")
	var envelope := tunnel.get_aabb()
	check((envelope.position + tunnel.position).distance_to(Vector3(-21.42, -0.03, -42.6)) < 0.0001
		and (envelope.end + tunnel.position).distance_to(Vector3(-15.96, 2.16, -36.6)) < 0.0001,
		"masonry and roof fit their shared collision envelope")
	check(tunnel.mesh.get_surface_count() == 1 and tunnel.mesh.get_faces().size() <= 4500,
		"west tunnel uses one opaque batch under 1500 triangles")
	_check_structure(tunnel, 8, 2.31, 1.86)
	_check_edited_structures(course.track)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var appeared := [false, false]
	for i in vertices.size():
		var v := vertices[i]
		if colors[i].a < 0.5 and absf(v.y) < 0.012:
			if absf(v.x - 9.7) < 0.30 and absf(v.z + 36.0) < 0.20: appeared[0] = true
			if absf(v.x - 14.1) < 0.30 and absf(v.z + 41.35) < 0.20: appeared[1] = true
	check(appeared[0] and appeared[1], "grass tracks swing around both obstacles at field level")
	var barrier_triangles := 0
	for wall: Dictionary in course.track.walls:
		if str(wall.id).begins_with("quarry_"): continue
		var rendered := view.get_node(str(wall.id)) as MeshInstance3D
		var bounds := rendered.get_aabb()
		var lower := bounds.position + rendered.position
		var upper := lower + bounds.size
		check(lower.is_equal_approx(Vector3(wall.east_min_m, wall.bottom_up_m, -float(wall.north_max_m))) and upper.is_equal_approx(Vector3(wall.east_max_m, wall.top_up_m, -float(wall.north_min_m))), "wall mesh matches its collision bounds: " + str(wall.id))
		var barrier_mesh := rendered.mesh as ArrayMesh
		check(barrier_mesh != null and barrier_mesh.get_surface_count() > 0, "wall has fitted source geometry: " + str(wall.id))
		if barrier_mesh != null and barrier_mesh.get_surface_count() > 0:
			var barrier_arrays := barrier_mesh.surface_get_arrays(0)
			var barrier_vertices: PackedVector3Array = barrier_arrays[Mesh.ARRAY_VERTEX]
			var barrier_uvs: PackedVector2Array = barrier_arrays[Mesh.ARRAY_TEX_UV]
			var barrier_indices: PackedInt32Array = barrier_arrays[Mesh.ARRAY_INDEX]
			barrier_triangles += barrier_indices.size() / 3
			check(barrier_vertices.size() > 500 and barrier_uvs.size() == barrier_vertices.size(), "wall retains detailed mapped geometry: " + str(wall.id))
			var finish := barrier_mesh.surface_get_material(0) as BaseMaterial3D
			check(finish != null and finish.albedo_texture != null and finish.normal_texture != null, "wall retains source PBR maps: " + str(wall.id))
			var stripe := rendered.material_override as ShaderMaterial
			check(stripe != null and stripe.get_shader_parameter("concrete") == true
				and stripe.get_shader_parameter("base_map") == finish.albedo_texture,
				"weathered barrier uses the original concrete map: " + str(wall.id))
	check(barrier_triangles > 0 and barrier_triangles < 40000, "infield barriers stay within render geometry budget: %d triangles" % barrier_triangles)
	var furniture := view.get_node("TrackFurniture") as Node3D
	check(furniture.find_children("*Sign", "", true, false).is_empty(), "the driving circuit has no signboards")
	var stacks := view.get_node("TrackTyreStacks") as Node3D
	var tyres := stacks.find_children("WornTyre*", "MeshInstance3D", true, false)
	var clear_tyres := true
	for stack in stacks.get_children():
		var anchor := stack as Node3D
		for sample_index in range(8):
			var angle := TAU * float(sample_index) / 8.0
			var east := anchor.position.x + cos(angle) * 0.35
			var north := -anchor.position.z + sin(angle) * 0.35
			clear_tyres = clear_tyres and float(road.call(north, east).track_coverage) < 0.0001
	check(clear_tyres, "tyre stacks remain beyond the sampled road shoulder")
	check(tyres.size() == 8, "eight sourced worn tyres dress the off-course margins")
	if not tyres.is_empty():
		var tyre_mesh := (tyres[0] as MeshInstance3D).mesh
		var tyre_finish := tyre_mesh.surface_get_material(0) as BaseMaterial3D
		check(tyre_finish != null and tyre_finish.albedo_texture != null and tyre_finish.normal_texture != null and tyre_finish.roughness_texture != null, "tyre source retains color, normal and roughness maps")
		var layers := {}
		var correct := true
		for tyre: MeshInstance3D in tyres:
			var paint := tyre.material_override as ShaderMaterial
			var layer := tyre.get_index()
			correct = correct and paint != null and paint.get_shader_parameter("tyre_layer") == float(layer) \
				and paint.get_shader_parameter("base_map") == tyre_finish.albedo_texture \
				and paint.get_shader_parameter("normal_map") == tyre_finish.normal_texture \
				and paint.get_shader_parameter("arm_map") == tyre_finish.roughness_texture \
				and layers.get(layer, paint) == paint
			layers[layer] = paint
		check(correct and layers.size() == 3, "drive stacks share one original-map paint material per layer")
	var service := view.get_node("TrackServiceDetail") as Node3D
	check(service.get_child_count() == 3, "two safety tape spans and a timing cabinet dress the verges")
	var service_clear := true
	var service_below_cap := true
	for asset_name in ["SouthJumpSafetyTape", "NorthRollerSafetyTape", "TimingControlCabinet"]:
		var asset := service.get_node(asset_name) as Node3D
		var half_east := 0.21 if asset_name == "TimingControlCabinet" else 1.73
		var half_north := 0.18 if asset_name == "TimingControlCabinet" else 0.23
		for east_offset in [-half_east, 0.0, half_east]:
			for north_offset in [-half_north, 0.0, half_north]:
				service_clear = service_clear and float(road.call(-asset.position.z + north_offset, asset.position.x + east_offset).track_coverage) < 0.0001
		service_below_cap = service_below_cap and asset.position.y + asset.scale.y * (1.121 if asset_name == "TimingControlCabinet" else 1.0) < 1.5
		check(not asset.find_children("*", "MeshInstance3D", true, false).is_empty(), "sourced service asset has visible geometry: " + asset_name)
	var batched := service.get_node("SouthJumpSafetyTape/TapeAndWeightedPosts") as MeshInstance3D
	var tape_mesh := batched.mesh as ArrayMesh
	var tape_triangles := 0
	var tape_textured := true
	for surface_index in range(tape_mesh.get_surface_count()):
		var tape_arrays := tape_mesh.surface_get_arrays(surface_index)
		var tape_indices: PackedInt32Array = tape_arrays[Mesh.ARRAY_INDEX]
		var tape_vertices: PackedVector3Array = tape_arrays[Mesh.ARRAY_VERTEX]
		tape_triangles += (tape_indices.size() if not tape_indices.is_empty() else tape_vertices.size()) / 3
		var tape_finish := tape_mesh.surface_get_material(surface_index) as BaseMaterial3D
		tape_textured = tape_textured and tape_finish != null and tape_finish.albedo_texture != null
	check(tape_mesh.get_surface_count() == 3 and tape_triangles == 4816 and tape_textured, "batched tape preserves all source triangles and three textured materials")
	check(tape_mesh.get_aabb().size.distance_to(Vector3(3.34975, 1.0, 0.34988)) < 0.002, "batched tape preserves supplier scale and bounds")
	var cabinet_meshes := service.get_node("TimingControlCabinet").find_children("*", "MeshInstance3D", true, false)
	var cabinet_mesh := (cabinet_meshes[0] as MeshInstance3D).mesh
	var cabinet_finish := cabinet_mesh.surface_get_material(0) as BaseMaterial3D
	check(cabinet_finish != null and cabinet_finish.albedo_texture != null and cabinet_finish.normal_texture != null, "timing cabinet retains source color and normal maps")
	check(service_clear, "service props remain beyond the sampled road shoulder")
	check(service_below_cap, "service props remain below the local 1.5 m height cap")
	check(view.find_children("*", "CollisionObject3D", true, false).is_empty(), "renderer creates no second physical world")
	view.free()
	print("RCV track view: %d failures" % failures)
	quit(1 if failures else 0)


func _check_structure(node: MeshInstance3D, expected_parts: int, lane_half: float, height: float) -> void:
	var arrays := node.mesh.surface_get_arrays(0)
	var parts := {}
	for c: Color in arrays[Mesh.ARRAY_COLOR]:
		parts[c.to_html(false)] = true
	check(parts.size() == expected_parts and node.material_override is ShaderMaterial,
		"%s preserves the Blender part colours and one track shader" % node.name)
	var clear := true
	for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		if height == 0.0:
			if absf(v.z) < lane_half - 0.001 and v.y > 0.001: clear = false
		elif absf(v.x) < lane_half - 0.001 and v.y > 0.004 and v.y < height - 0.001:
			clear = false
	check(clear, "%s keeps the driving aperture clear" % node.name)


func _check_edited_structures(track: Dictionary) -> void:
	var edited := track.duplicate(true)
	edited.bridge.curb_m = 0.24
	edited.walls[-1].top_up_m = 2.40
	var holder := Node3D.new()
	View._add_bridge(holder, edited)
	var pieces := View._tunnel_parts(edited)
	View._add_tunnel(holder, [pieces.quarry_outer, pieces.quarry_inner, pieces.quarry_roof], null)
	var bridge := holder.get_node("TrackBridge") as MeshInstance3D
	var gallery := holder.get_node("QuarryTunnel") as MeshInstance3D
	check(is_equal_approx(bridge.get_aabb().end.y, 0.24) and is_equal_approx(gallery.get_aabb().end.y, 2.40),
		"custom layouts retain their own curb and roof heights")
	holder.free()
