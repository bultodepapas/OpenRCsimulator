## VQ-04b-S04. Offline observation of the stock model. No flight, package or production cook depends on this file.
extends SceneTree

const Airplane := preload("res://render/airplane.gd")
const Projected := preload("res://render/projected_shadow.gd")
const DATA := "res://data/aircraft/jensen_ugly_stik_60.json"
const KEYS := ["left", "right", "nose"]
# Left, right and nose compression (mm), bank and steering (degrees). Last two cases hold and release.
const POSES := [[0,0,0,0,0], [20,0,0,0,0], [0,20,0,0,0], [0,0,42,0,0], [0,0,43,0,0],
	[0,0,44,0,0], [0,0,60,0,0], [18,8,60,12,-20], [18,8,60,12,-20], [0,0,0,0,0]]
const MAIN := ["leg0_x", "leg0_y", "leg0_z", "leg1_x", "leg1_y", "leg1_z"]
const NOSE := ["leg0_x", "leg0_y", "leg0_z", "leg0_bow"]

var _stream := StreamPeerBuffer.new()
var _parts: Array[Dictionary] = []
var _manifest: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _role(node: MeshInstance3D, gear: Dictionary) -> int:
	for i in KEYS.size():
		if gear[KEYS[i]].is_ancestor_of(node):
			return i + 1
	match node.name:
		&"main_gear_structure": return 4
		&"nose_gear_strut": return 5
		&"nose_spring": return 6
	return 0


func _collect(airplane: Dictionary) -> bool:
	# Include the complete stationary propeller, including the hub.
	for node: MeshInstance3D in airplane.root.find_children("*", "MeshInstance3D", true, false):
		if not node.is_visible_in_tree() or node.mesh == null or node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		var mesh := node.mesh
		var role := _role(node, airplane.gear)
		var names: Array = MAIN if role == 4 else NOSE if role == 5 else []
		if node.get_blend_shape_count() != names.size() or (not names.is_empty() and
				(mesh as ArrayMesh).blend_shape_mode != Mesh.BLEND_SHAPE_MODE_RELATIVE):
			return false
		for i in names.size():
			if (mesh as ArrayMesh).get_blend_shape_name(i) != names[i]:
				return false
		for surface in mesh.get_surface_count():
			if not Projected.surface_casts(node, surface):
				continue
			if mesh is ArrayMesh and mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
				return false
			var arrays := mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices := PackedInt32Array()
			if arrays[Mesh.ARRAY_INDEX] == null:
				indices = PackedInt32Array(range(vertices.size()))
			else:
				indices = arrays[Mesh.ARRAY_INDEX]
			var deltas: Array[PackedVector3Array] = []
			if not names.is_empty():
				for blend in mesh.surface_get_blend_shape_arrays(surface):
					deltas.append(blend[Mesh.ARRAY_VERTEX])
			if deltas.size() != names.size():
				return false
			_parts.append({node = node, vertices = vertices, indices = indices, deltas = deltas, role = role})
			_manifest.append({path = str(airplane.root.get_path_to(node)), surface = surface, role = role,
				channels = names, vertices = vertices.size(), indices = indices.size()})
	return not _parts.is_empty()


func _encode(airplane: Dictionary) -> void:
	_stream.put_u32(_parts.size())
	_stream.put_u32(POSES.size())
	for part in _parts:
		for value in [part.role, part.vertices.size(), part.indices.size(), part.deltas.size()]:
			_stream.put_u32(value)
		_stream.put_data(part.vertices.to_byte_array())
		_stream.put_data(part.indices.to_byte_array())
		for delta in part.deltas:
			_stream.put_data(delta.to_byte_array())
	var gear: Dictionary = airplane.gear
	var rest := [gear.left.position, gear.right.position, gear.nose.position]
	var flex: Node = airplane.root.find_child("gear_flex", false, false)
	for pose in POSES:
		airplane.root.basis = Basis(Vector3.BACK, deg_to_rad(pose[3]))
		gear.steering.rotation.y = deg_to_rad(pose[4])
		for i in KEYS.size():
			var wheel: Node3D = gear[KEYS[i]]
			var up := wheel.get_parent_node_3d().global_basis.inverse() * Vector3.UP
			wheel.position = rest[i] + up * (0.001 * pose[i])
		flex.update()
		for part in _parts:
			var node: MeshInstance3D = part.node
			var t := node.global_transform
			_stream.put_data(PackedVector3Array([t.basis.x, t.basis.y, t.basis.z, t.origin]).to_byte_array())
			if part.deltas.is_empty():
				continue
			# Independent vertex witnesses for the two flexible meshes only, never drawing input.
			var reference: PackedVector3Array = part.vertices.duplicate()
			for k in part.deltas.size():
				var weight := node.get_blend_shape_value(k)
				_stream.put_float(weight)
				var delta: PackedVector3Array = part.deltas[k]
				for j in reference.size():
					reference[j] += delta[j] * weight
			_stream.put_data((t * reference).to_byte_array())


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path() or DirAccess.dir_exists_absolute(args[0]):
		printerr("Expected one fresh absolute output directory")
		quit(2)
		return
	var airplane: Dictionary = Airplane.build(Airplane.STIK_ID)
	if airplane.is_empty():
		quit(1)
		return
	root.add_child(airplane.root)
	var contacts: Array = JSON.parse_string(FileAccess.get_file_as_string(DATA)).landing_gear.contacts
	var ids := []
	for contact in contacts:
		ids.append(contact.id)
	if ids != ["contact_main_left", "contact_main_right", "contact_nose"] or not _collect(airplane):
		printerr("Unexpected Stik contacts or mesh layout")
		airplane.root.free()
		quit(1)
		return
	_encode(airplane)
	airplane.root.free()
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(_stream.data_array)
	var sha := digest.finish()
	var dest := args[0]
	if DirAccess.make_dir_recursive_absolute(dest) != OK:
		quit(1)
		return
	var tape := FileAccess.open(dest.path_join("stik.bin"), FileAccess.WRITE)
	var manifest := FileAccess.open(dest.path_join("stik.json"), FileAccess.WRITE)
	if tape == null or manifest == null:
		quit(1)
		return
	tape.store_buffer("ORCSTIK1".to_ascii_buffer())
	tape.store_buffer(sha)
	tape.store_buffer(_stream.data_array)
	var sources := {}
	for path in [DATA, "res://aircraft/ugly_stik_model.gd", "res://aircraft/ugly_stik_equipment.gd",
			"res://aircraft/ugly_stik_gear_flex.gd", "res://render/projected_shadow.gd",
			ProjectSettings.globalize_path("res://").path_join("../assets/aircraft/ugly-stik-60/geometry.json")]:
		var hash := FileAccess.get_sha256(path)
		if hash.is_empty():
			quit(1)
			return
		sources[path.get_file()] = hash
	manifest.store_line(JSON.stringify({payload_sha256 = sha.hex_encode(), sources = sources, contacts = ids,
		model_manifest_sha256 = airplane.model_manifest_sha256, poses_mm_deg = POSES, parts = _manifest,
		engine = Engine.get_version_info()}, "\t"))
	tape.flush()
	manifest.flush()
	if tape.get_error() != OK or manifest.get_error() != OK:
		quit(1)
		return
	print("STIK FIXTURE ", sha.hex_encode(), " surfaces=", _parts.size(), " bytes=", tape.get_position())
	quit(0)
