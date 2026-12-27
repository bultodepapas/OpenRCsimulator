extends SceneTree
## SG-03. Private batch interface for compare.py. Reuse the app's six-axis trim.
const Data := preload("res://physics/aircraft_data.gd")
const Trim := preload("res://physics/trim.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or FileAccess.file_exists(args[2]):
		printerr("Expected aircraft, input conditions and a new output path.")
		quit(1)
		return
	var loaded := Data.load_file(args[0])
	if not loaded.ok or loaded.model.propulsion.kind != "absent":
		printerr("Expected a valid unpowered aircraft ", loaded.errors)
		quit(1)
		return
	var model: Dictionary = loaded.model
	var rows := []
	var conditions: Array = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	for point: Array in conditions:
		var speed: float = point[0]
		var t := Trim.solve("glide", speed, model, 9.80665, model.controls.throw_rad, point[1])
		var row := {speed_m_s = speed, density_kg_m3 = point[1], ok = t.ok, message = t.message}
		if t.ok:
			if t.thrust != 0.0 or t.throttle != 0.0 or not (t.gamma < 0.0 and t.gamma > -PI / 2.0):
				printerr("Invalid power-off descent ", t)
				quit(1)
				return
			row.merge({sink_m_s = -speed * sin(t.gamma), glide_ratio = -1.0 / tan(t.gamma),
				gamma_rad = t.gamma, alpha_rad = t.alpha, elevator_rad = t.elevator,
				pitch_command = t.pitch_command, residual = t.residual})
		rows.append(row)
	var report := {aircraft_sha256 = FileAccess.get_sha256(args[0]), warnings = loaded.warnings,
		mass_kg = model.mass_kg, cg_le_m = Array(model.cg_le), inertia_kg_m2 = Array(model.inertia),
		polar = rows}
	var output := FileAccess.open(args[2], FileAccess.WRITE)
	if output == null or not output.store_string(JSON.stringify(report, "", true, true)):
		quit(1)
		return
	output.close()
	quit(0)
