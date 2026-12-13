## Convert reduced native buffers to shared one-surface ArrayMesh resources, with native LOD indices.
extends SceneTree

const Stock = preload("res://scenery/parked_aircraft.gd")
const MeshKit = preload("res://scenery/mesh_kit.gd")
const ExtraGeometry := preload("res://aircraft/extra_300s_geometry.gd")
const PAINT := preload("res://scenery/club_parked_paint.gdshader")
const DIR := "res://assets/scenery/parked-shells"
const CRADLE_LIFT := 0.12
const CRADLE_PADS := [[-0.18, 0.162], [0.10, 0.172]]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1, 2] or not args[0].is_absolute_path() or (args.size() == 2 and args[1] != "--refit-contacts"):
		quit(1)
		return
	for name in DirAccess.get_files_at(args[0]):
		if name.get_extension() != "shell":
			continue
		if not _package(args[0], name, args.size() == 2):
			quit(1)
			return
	print("PARKED SHELL PACKAGE COMPLETE")
	quit()

func _package(scratch: String, name: String, refit_contacts: bool, input_name := "") -> bool:
	var file := FileAccess.open(scratch.path_join(name if input_name.is_empty() else input_name), FileAccess.READ)
	var nv := file.get_32()
	var ni := file.get_32()
	if nv < 3 or ni < 3 or file.get_length() != 8 + nv * 24 + ni * 4:
		return false
	var data := file.get_buffer(24 * nv).to_float32_array()
	var indices := file.get_buffer(4 * ni).to_int32_array()
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var stem := name.get_basename().rsplit("_", true, 1)[0]
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(scratch.path_join(stem + ".json")))
	var size: Array = info.size
	var is_wing := name.begins_with("moonrunner-x99_")
	for i in nv:
		var v := Vector3(data[6*i],data[6*i+1],data[6*i+2])
		if is_wing:
			v.y += CRADLE_LIFT
		vertices.append(v)
		normals.append(Vector3.ZERO)
		colors.append(Color(data[6*i+3],data[6*i+4],data[6*i+5]).linear_to_srgb())
		uvs.append(Vector2(0.5 + v.x / float(size[0]), 0.5 + v.z / float(size[2])))
	# A low-poly turbine can lose its separate main tires even when its nose wheel is
	# intact. Retain the next independently cooked mesh if a wheel loses contact.
	for contact: Array in info.get("ground_wheel_contacts", []):
		var supported := false
		for v in vertices:
			if absf(v.x - float(contact[0])) < 0.05 and absf(v.z - float(contact[2])) < 0.05 and v.y < 0.012:
				supported = true
				break
		if not supported:
			if name.ends_with("_low.shell") and input_name.is_empty():
				return _package(scratch, name, refit_contacts, name.replace("_low.shell", "_standard.shell"))
			printerr("wheel contact lost while reducing ", name)
			return false
	for i in range(0, ni, 3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		var n := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
		normals[a] += n
		normals[b] += n
		normals[c] += n
	for i in nv:
		normals[i] = normals[i].normalized() if normals[i].length_squared() > 0.0 else Vector3.UP
	var kit := MeshKit.new()
	if is_wing:
		for pad: Array in CRADLE_PADS:
			var z: float = pad[0]
			var height: float = pad[1]
			kit.block(Vector3(0.34, height - 0.035, 0.06), Vector3(0,0,z), Color("#875c36"))
			kit.box(Vector3(0.34, 0.035, 0.06), Vector3(0,height-0.0175,z), Color("#373838"), true)
	if stem == "gp-extra-300s-60_assembled":
		_add_extra_straps(kit, info)
	for i in kit.verts.size():
		indices.append(vertices.size())
		vertices.append(kit.verts[i])
		normals.append(kit.norms[i])
		colors.append(kit.cols[i])
		uvs.append(Vector2.ZERO)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var stik := stem.begins_with("jensen-das-ugly-stik-60_") or stem.begins_with("stik-electric-6s_")
	if not stik or name.ends_with("_low.shell"):
		var material := ShaderMaterial.new()
		material.shader = PAINT
		var imported := ImporterMesh.new()
		imported.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, material)
		imported.generate_lods(25, 60, [])
		var target := DIR.path_join(name.get_basename() + ".res")
		var mesh := imported.get_mesh()
		if stik:
			var surface := imported.get_surface_arrays(0)
			var tip := mesh.get_aabb().end
			if not _has_stik_tail(surface[Mesh.ARRAY_VERTEX], surface[Mesh.ARRAY_INDEX], tip):
				printerr("tail lost in the near shell ", name)
				return false
			var lods := {}
			for lod in imported.get_surface_lod_count(0):
				var reduced := imported.get_surface_lod_indices(0, lod)
				if _has_stik_tail(surface[Mesh.ARRAY_VERTEX], reduced, tip):
					lods[imported.get_surface_lod_size(0, lod)] = reduced
			mesh = ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface, [], lods)
			mesh.surface_set_material(0, material)
		if ResourceSaver.save(mesh, target, ResourceSaver.FLAG_COMPRESS) != OK:
			return false
		print("packaged ", name, " ", ni / 3, " triangles ", ImporterMesh.from_mesh(mesh).get_surface_lod_count(0), " LODs")
	var contact_path := Stock.DIR.path_join(stem + ".json")
	# Contact descriptions are replay inputs. Painting can change which triangles
	# survive attribute-weighted reduction without changing the airframe or its pose.
	if name.ends_with("_high.shell") and not info.has("source_identity") and (
			refit_contacts or not FileAccess.file_exists(contact_path)):
		# Source builders occasionally merge both wings into their central body region.
		# Fit boxes to narrow span/chord sections of the actual visible parked silhouette.
		var parts := _fit_parts(vertices, indices, ni, size)
		if is_wing:
			size[1] = float(size[1]) + CRADLE_LIFT
			for pad: Array in CRADLE_PADS:
				parts.append({part="cradle", center=[0, float(pad[1])/2, pad[0]], size=[0.34, pad[1], 0.06]})
		var record := {size = size, collision_parts = parts}
		var target_file := FileAccess.open(contact_path, FileAccess.WRITE)
		if target_file == null:
			return false
		target_file.store_string(JSON.stringify(record, "\t", true, true) + "\n")
	return true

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

## Lofted leg straps disappear from the legacy Extra snapshot. Preserve two closed
## aluminium strips after reduction using the plan's wheel axles, mount spacing and chord.
func _add_extra_straps(kit: MeshKit, info: Dictionary) -> void:
	var gear: Dictionary = ExtraGeometry.DATA.gear
	var leg: Dictionary = gear.leg
	var pitch := Basis(Vector3.RIGHT, deg_to_rad(float(info.ground_pitch_deg)))
	var axle := Vector3(0.0, gear.main_axle[1], gear.main_axle[0])
	var contact: Array = info.ground_wheel_contacts[0]
	var posed_axle := Vector3(0.0, float(contact[1]) + float(gear.main_wheel_diameter) * 0.5, contact[2])
	var chord := 0.5 * (float(leg.root[1]) - float(leg.root[0]) + float(leg.tip[1]) - float(leg.tip[0]))
	for side: float in [-1.0, 1.0]:
		var root_point := Vector3(side * float(gear.leg_root_half_spacing), float(leg.root[2]) + 0.008,
			0.5 * (float(leg.root[0]) + float(leg.root[1])))
		var tip_point := Vector3(side * (float(gear.track) * 0.5 - 0.016), float(leg.tip[2]) - 0.01,
			0.5 * (float(leg.tip[0]) + float(leg.tip[1])))
		var along := (tip_point - root_point).normalized()
		var normal := along.cross(Vector3.BACK).normalized()
		var axes := Basis(normal, along, normal.cross(along))
		kit.xf = Transform3D(pitch * axes, posed_axle + pitch * ((root_point + tip_point) * 0.5 - axle))
		# The 4.8 mm prototype is subpixel edge-on at the pilot station.
		kit.box(Vector3(2.0 * float(leg.thickness), root_point.distance_to(tip_point), chord),
			Vector3.ZERO, Color("#acb3bc"), true)
	kit.xf = Transform3D.IDENTITY


## Clip each triangle to a sparse horizontal grid. Compute real bounds inside occupied
## cells so swept tips and the empty corners around small aircraft remain distinguishable.
func _fit_parts(vertices: PackedVector3Array, indices: PackedInt32Array, ni: int, size: Array) -> Array:
	var bounds := {}
	var width := float(size[0]) / 7.0
	var length_z := float(size[2]) / 5.0
	var origin_x := -float(size[0]) * 0.5
	var origin_z := -float(size[2]) * 0.5
	for i in range(0, ni, 3):
		var v := PackedVector3Array([vertices[indices[i]],vertices[indices[i+1]],vertices[indices[i+2]]])
		var box := AABB(v[0], Vector3.ZERO).expand(v[1]).expand(v[2])
		for x in range(clampi(floori((box.position.x-origin_x)/width),0,6), clampi(floori((box.end.x-origin_x)/width),0,6)+1):
			for z in range(clampi(floori((box.position.z-origin_z)/length_z),0,4), clampi(floori((box.end.z-origin_z)/length_z),0,4)+1):
				var poly := _clip(v, 0, origin_x + x*width, true)
				poly = _clip(poly, 0, origin_x + (x+1)*width, false)
				poly = _clip(poly, 2, origin_z + z*length_z, true)
				poly = _clip(poly, 2, origin_z + (z+1)*length_z, false)
				if poly.size() < 3:
					continue
				var key := z * 7 + x
				var cell: AABB = bounds.get(key, AABB(poly[0], Vector3.ZERO))
				for point in poly:
					cell = cell.expand(point)
				bounds[key] = cell
	var result := []
	for id in 35:
		if not bounds.has(id):
			continue
		var box: AABB = bounds[id]
		var c := box.get_center()
		var s := box.size.max(Vector3.ONE * 0.003)
		result.append({part="section_%02d" % id, center=[c.x,c.y,c.z], size=[s.x,s.y,s.z]})
	return result

func _clip(poly: PackedVector3Array, axis: int, plane: float, above: bool) -> PackedVector3Array:
	var clipped := PackedVector3Array()
	if poly.is_empty():
		return clipped
	var previous := poly[-1]
	var sign_value := 1.0 if above else -1.0
	for current in poly:
		var a := sign_value * (previous[axis] - plane)
		var b := sign_value * (current[axis] - plane)
		if (a < 0) != (b < 0):
			clipped.append(previous.lerp(current, a / (a - b)))
		if b >= 0:
			clipped.append(current)
		previous = current
	return clipped
