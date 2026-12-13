## Independent installed-model witnesses for native Stik articulation.
extends "export_stik_fixture.gd"

const PropBreak := preload("res://render/crash/prop_break.gd")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var broken := args.size() == 2 and args[1] == "--broken"
	if (args.size() != 1 and not broken) or not args[0].is_absolute_path() or FileAccess.file_exists(args[0]):
		quit(2)
		return
	var airplane: Dictionary = Airplane.build(Airplane.STIK_ID)
	root.add_child(airplane.root)
	if broken:
		PropBreak.break_blades(airplane.propeller)
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	var ok := file != null and _collect(airplane) and _witnesses(airplane, file, broken)
	airplane.root.free()
	if file:
		file.close()
	quit(0 if ok else 1)


func _witnesses(a: Dictionary, file: FileAccess, broken: bool) -> bool:
	# Ascending, descending, then alternating ends. Exercise the owner's crank solution history.
	for sample in 72:
		if broken and sample not in [0, 23, 37, 65]:
			continue
		var i := sample if sample < 24 else 47 - sample
		if sample >= 48:
			i = (sample - 48) / 2
			if sample % 2:
				i = 23 - i
		var x := 2.0 * i / 23.0 - 1.0
		var angles := {aileron_right = x * 20.0, aileron_left = -x * 20.0,
			elevator = 20.0 * sin(i * 1.1), rudder = 25.0 * cos(i * 0.41)}
		var throttle := 0.5 * (x + 1.0)
		var phase := 0.73 * i
		var steer := 0.4 * sin(i * 0.53)
		var wheels := [i * 0.22, i * 0.31, i * -0.41]
		Airplane.apply_controls(a, Controls.hinge_rotations_from_surfaces(angles), throttle)
		if not a.controls.errors.solve_failures.is_empty():
			return false
		a.propeller.rotation.z = phase
		a.gear.steering.rotation.y = steer
		for j in 3:
			a.gear[KEYS[j]].rotation.x = wheels[j]
		var inputs := PackedFloat32Array([angles.aileron_right, angles.aileron_left, angles.elevator,
			angles.rudder, throttle, phase, steer, wheels[0], wheels[1], wheels[2]])
		if not file.store_buffer(inputs.to_byte_array()):
			return false
		for part in _parts:
			var transform: Transform3D = part.node.global_transform
			var vertices: PackedVector3Array = transform * part.vertices
			if not file.store_buffer(vertices.to_byte_array()):
				return false
	return true
