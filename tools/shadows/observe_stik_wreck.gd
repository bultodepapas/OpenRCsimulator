extends SceneTree

## Passive comparison data only. Inspect the actual visible descendants of
## each pooled body, without consulting a native asset or ownership map.
const Model := preload("res://aircraft/ugly_stik_model.gd")
const WreckController := preload("res://render/crash/wreck.gd")
const Linkages := preload("res://aircraft/ugly_stik_controls.gd")
var file: FileAccess


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path() or FileAccess.file_exists(args[0]):
		quit(2)
		return
	file = FileAccess.open(args[0], FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_buffer("ORCWRFX2".to_ascii_buffer())
	file.store_buffer(Engine.get_version_info().hash.hex_decode())
	for path in ["res://aircraft/ugly_stik_model.gd", "res://render/crash/wreck.gd", "res://render/crash/section_splitter.gd", get_script().resource_path]:
		file.store_buffer(FileAccess.get_sha256(path).hex_decode())
	for sample in [[1, "", 0.0, false], [2, "left_aileron", 0.08, false], [2, "gear", 0.0, false],
			[3, "", 0.15, false], [3, "", 0.4, false], [3, "left_wing", 0.0, false], [3, "tail", 0.4, false],
			[3, "gear", 0.4, false], [4, "", 0.0, false], [4, "", 0.08, false],
			[4, "", 0.4, false], [4, "", 0.4, true]]:
		if not _observe(sample[0], sample[1], sample[2], sample[3]):
			quit(1)
			return
	# Leave every body where the incumbent places it on its flat ground.
	for sample in [[1, "", 0.0, false, Basis.IDENTITY],
			[3, "tail", 0.4, false, Basis(Vector3.RIGHT, PI/6)],
			[4, "", 0.4, false, Basis(Vector3.BACK, PI/2)],
			[4, "", 0.4, true, Basis(Vector3.RIGHT, PI/2)]]:
		if not _observe(sample[0], sample[1], sample[2], sample[3], true, sample[4]):
			quit(1)
			return
	file.close()
	print("STIK WRECK REFERENCES ", FileAccess.get_sha256(args[0]))
	quit()


func _observe(level: int, component: String, elapsed: float, broken: bool,
		grounded := false, attitude := Basis.IDENTITY) -> bool:
	var model := Model.build()
	Linkages.set_throttle(model.controls, 0.5)
	var plane: Node3D = model.root
	root.add_child(plane)
	plane.visible = false
	var wreck := WreckController.new()
	root.add_child(wreck)
	wreck.set_process(false)
	if not wreck.prepare(plane):
		return false
	# Deliberately change the live prop after preparation. Detect a change
	# to the incumbent's policy for copying live moving parts.
	var copy: Node3D = wreck._twin.get_node(plane.get_path_to(model.propeller))
	var rest := copy.transform
	model.propeller.rotate_z(0.7)
	var impact := {"class": level, "component": component, "prop_broken": broken, "seed": 61}
	if level == 2 and component == "gear":
		impact.contact_point_world = Vector3.UP + Vector3(0, -0.15, -0.2)
	wreck.start(Transform3D(attitude, Vector3.ZERO if grounded else Vector3.UP), Vector3.ZERO, Vector3.ZERO, impact)
	if level == 1:
		print("prepared_prop_unchanged=", copy.transform.is_equal_approx(rest),
			" live_prop_copied=", copy.transform.is_equal_approx(model.propeller.transform))
	wreck.set_paused(true)
	wreck._process(1.0)
	if wreck._elapsed_s != 0.0:
		return false
	wreck.set_paused(false)
	wreck._process(elapsed)
	var active := 0
	var triangles := 0
	for i in wreck._groups.size():
		var body: Node3D = wreck._bodies[i]
		if not body.visible:
			continue
		active |= 1 << i
		# A different rigid placement per owner exposes misassigned triangles.
		# No physics step occurs between these independent observations.
		if not grounded:
			var basis := Basis(Vector3.UP, PI/2) if i % 2 else Basis.IDENTITY
			var offset := Vector3(i, -i, 2*i) / 128.0
			body.global_transform = Transform3D(basis, offset) * body.global_transform.translated(Vector3.DOWN)
		elif i == 0:
			print("placed_core_y=", wreck._twin.global_position.y)
		for node: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			if not node.is_visible_in_tree():
				continue
			for s in node.mesh.get_surface_count():
				var arrays := node.mesh.surface_get_arrays(s)
				var points: PackedVector3Array = node.global_transform * arrays[Mesh.ARRAY_VERTEX]
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
				for value in [i, node.get_active_material(s).cull_mode, points.size(), indices.size()]:
					file.store_32(value)
				file.store_buffer(points.to_byte_array())
				file.store_buffer(indices.to_byte_array())
				triangles += indices.size() / 3
	file.store_32(0xffffffff)
	file.store_32(active)
	print("C", level, " ", component, " t=", elapsed, " broken=", broken,
		" bodies=", active, " triangles=", triangles)
	wreck.free()
	plane.free()
	return file.get_error() == OK
