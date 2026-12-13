extends SceneTree

## Offline authoring. Use only the aircraft builder and its own linkage solver.
## Never load a flight, a rendered capture or a landing tape.
const Model := preload("res://aircraft/ugly_stik_model.gd")
const Linkages := preload("res://aircraft/ugly_stik_controls.gd")
const Flex := preload("res://aircraft/ugly_stik_gear_flex.gd")
const Surfaces := preload("res://physics/control_surfaces.gd")
const Aircraft := preload("res://physics/aircraft_data.gd")
const PropBreak := preload("res://render/crash/prop_break.gd")
const DATA := "res://data/aircraft/jensen_ugly_stik_60.json"
const KEYS := ["aileron_right", "aileron_left", "elevator", "rudder"]
const WHEELS := ["left", "right", "nose"]
const KNOTS := 65
const MAIN := ["leg0_x", "leg0_y", "leg0_z", "leg1_x", "leg1_y", "leg1_z"]
const NOSE := ["leg0_x", "leg0_y", "leg0_z", "leg0_bow"]

var stream := StreamPeerBuffer.new()
var nodes: Array[MeshInstance3D] = []
var rest: Array[Transform3D] = []
var tracks := {}
var manifest: Array[Dictionary] = []


func _frame(node: Node3D) -> Transform3D:
	var t := node.transform
	var parent := node.get_parent_node_3d()
	while parent != null:
		t = parent.transform * t
		parent = parent.get_parent_node_3d()
	return t


func _visible(node: Node3D) -> bool:
	while node != null:
		if not node.visible:
			return false
		node = node.get_parent_node_3d()
	return true


func _matrix(t: Transform3D) -> void:
	stream.put_data(PackedVector3Array([t.basis.x, t.basis.y, t.basis.z, t.origin]).to_byte_array())


func _sample(a: Dictionary, axis: int, fraction: float, limits: Array) -> bool:
	var angles := {}
	for i in 4:
		angles[KEYS[i]] = fraction * limits[i] if i == axis else 0.0
	var rotations := Surfaces.hinge_rotations_from_surfaces(angles)
	for key in KEYS:
		var r: Dictionary = rotations[key]
		a.hinges[key].rotation = Vector3(r.x, r.y, 0.0)
	Linkages.set_throttle(a.controls, (fraction + 1.0) * 0.5 if axis == 4 else 0.5)
	return a.controls.errors.solve_failures.is_empty()


func _curves(a: Dictionary, limits: Array) -> bool:
	# Each exposed linkage on this installation depends on exactly one axis.
	# The main hinges rotate analytically. Sample only the solved rods and hardware.
	for axis in 5:
		var samples := {}
		for k in KNOTS:
			if not _sample(a, axis, 2.0 * k / (KNOTS - 1) - 1.0, limits):
				return false
			for i in nodes.size():
				var node := nodes[i]
				if _hinge(a, node) != 0:
					continue
				if k == 0:
					samples[i] = []
				samples[i].append(_frame(node))
		for i in samples:
			for t: Transform3D in samples[i]:
				if not rest[i].is_equal_approx(t):
					if tracks.has(i):
						printerr("Coupled mechanism ", nodes[i].name)
						return false
					tracks[i] = {axis = axis + 1, poses = samples[i]}
					break
	return _sample(a, 4, 0.0, limits)


func _hinge(a: Dictionary, node: Node3D) -> int:
	for i in 4:
		if a.hinges[KEYS[i]].is_ancestor_of(node):
			return i + 1
	if node == a.propeller or a.propeller.is_ancestor_of(node):
		if node.has_meta(PropBreak.BREAKS_META):
			return 6
		if node.has_meta(PropBreak.STUBS_META):
			return 7
		return 5
	return 0


func _role(a: Dictionary, node: Node3D) -> int:
	for i in 3:
		if a.gear[WHEELS[i]].is_ancestor_of(node):
			return i + 1
	match node.name:
		&"main_gear_structure": return 4
		&"nose_gear_strut": return 5
		&"nose_spring": return 6
		&"nose_bearing": return 7
	return 0


func _part(a: Dictionary, i: int) -> bool:
	var node := nodes[i]
	var mesh := node.mesh
	var role := _role(a, node)
	var names: Array = MAIN if role == 4 else NOSE if role == 5 else []
	if node.get_blend_shape_count() != names.size() or (not names.is_empty() and
			(mesh as ArrayMesh).blend_shape_mode != Mesh.BLEND_SHAPE_MODE_RELATIVE):
		return false
	for j in names.size():
		if (mesh as ArrayMesh).get_blend_shape_name(j) != names[j]:
			return false
	var hinge := _hinge(a, node)
	var track: Dictionary = tracks.get(i, {})
	var axis: int = track.get("axis", 0)
	for value in [role, hinge, axis, mesh.get_surface_count()]:
		stream.put_u32(value)
	_matrix(rest[i])
	for t: Transform3D in track.get("poses", []):
		_matrix(t)
	for surface in mesh.get_surface_count():
		var material := node.get_active_material(surface) as StandardMaterial3D
		if material == null or material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
				or material.next_pass or node.material_overlay or material.cull_mode not in [0, 2]:
			return false
		if mesh is ArrayMesh and mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			return false
		var arrays := mesh.surface_get_arrays(surface)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(positions.size()))
		for value in [material.cull_mode, positions.size(), indices.size(), names.size()]:
			stream.put_u32(value)
		stream.put_data(positions.to_byte_array())
		stream.put_data(indices.to_byte_array())
		if not names.is_empty():
			for blend in mesh.surface_get_blend_shape_arrays(surface):
				stream.put_data(blend[Mesh.ARRAY_VERTEX].to_byte_array())
		manifest.append({path = str(a.root.get_path_to(node)), surface = surface, role = role,
			hinge = hinge, linkage = axis, cull = material.cull_mode, channels = names,
			vertices = positions.size(), indices = indices.size()})
	return true


func _author(a: Dictionary, model: Dictionary) -> bool:
	if not a.controls.ok:
		return false
	var throws: Dictionary = model.controls.throw_deg
	var limits := [throws.aileron, throws.aileron, throws.elevator, throws.rudder]
	for node: MeshInstance3D in a.root.find_children("*", "MeshInstance3D", true, false):
		if _visible(node) or node.has_meta(PropBreak.STUBS_META):
			if node.has_meta(PropBreak.STUBS_META) and _visible(node):
				return false
			if node.mesh == null or node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
				return false
			nodes.append(node)
			rest.append(_frame(node))
	if not _curves(a, limits):
		return false
	stream.put_data("ORCASST2".to_ascii_buffer())
	stream.put_u32(nodes.size())
	stream.put_u32(KNOTS)
	for value in limits:
		stream.put_float(value)
	var flex: Node = a.root.get_node("gear_flex")
	for value in [Flex.UNIT_M, flex._nose_leg_length, flex._spring_length, flex._spring_travel,
			Flex.NOSE_BOW_MAX_M, Flex.NOSE_SPRING_SHARE]:
		stream.put_float(value)
	for key in KEYS:
		var pivot := _frame(a.hinges[key])
		var axis := pivot.basis.y if key == "rudder" else pivot.basis.x
		stream.put_data(PackedVector3Array([pivot.origin, axis.normalized()]).to_byte_array())
	for node: Node3D in [a.propeller, a.gear.left, a.gear.right, a.gear.nose, a.gear.steering]:
		stream.put_data(PackedVector3Array([_frame(node).origin]).to_byte_array())
	for i in nodes.size():
		if not _part(a, i):
			printerr("Unbound part ", nodes[i].name)
			return false
	return true


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var data := Aircraft.load_file(DATA)
	if args.size() != 1 or not data.ok or not args[0].is_absolute_path() or DirAccess.dir_exists_absolute(args[0]):
		quit(2)
		return
	var a := Model.build()
	var ok := _author(a, data.model)
	a.root.free()
	if not ok or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		quit(1)
		return
	var path := args[0].path_join("stik.asset")
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null or not out.store_buffer(stream.data_array):
		quit(1)
		return
	out.close()
	var digest := FileAccess.get_sha256(path)
	var sources := {}
	var repo := ProjectSettings.globalize_path("res://").path_join("..")
	var paths := ["tools/shadows/author_stik.gd", "app/physics/control_surfaces.gd", "app/render/crash/prop_break.gd",
		"app/physics/aircraft_data.gd", "app/data/ground/wheel_profiles.json",
		"app/data/aircraft/jensen_ugly_stik_60.json", "app/aircraft/livery.svg",
		"app/assets/aircraft/ugly-stik-60/os61_engine.glb",
		"app/assets/aircraft/ugly-stik-60/os61_engine.glb.import",
		"assets/aircraft/ugly-stik-60/geometry.json", "assets/aircraft/ugly-stik-60/appearance.json"]
	for name in DirAccess.get_files_at("res://aircraft"):
		if name.begins_with("ugly_stik_") and name.get_extension() in ["gd", "res"]:
			paths.append("app/aircraft/" + name)
	for source: String in paths:
		var sha := FileAccess.get_sha256(repo.path_join(source))
		if sha.is_empty():
			quit(1)
			return
		sources[source] = sha
	var inventory := FileAccess.open(args[0].path_join("stik.json"), FileAccess.WRITE)
	if inventory == null or not inventory.store_string(JSON.stringify({sha256 = digest, parts = manifest,
			aircraft = data.input_identity, wheels = data.wheel_profile_identity, sources = sources,
			engine = Engine.get_version_info().hash}, "\t") + "\n"):
		quit(1)
		return
	inventory.close()
	print("STIK ASSET ", digest, " surfaces=", manifest.size(), " tracks=", tracks.size())
	quit()
