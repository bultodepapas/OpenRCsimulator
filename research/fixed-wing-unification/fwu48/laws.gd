# FWU-48: the roll and yaw derivatives of both aerodynamic laws at the start-speed level trim, about the CG.
# For each file: coefficient table (Aero._global_loads) / wing strips (Aero._local_loads), in body axes and again in
# stability axes (rates and moments both turned by the trim angle of attack). Clda and Cnda are per radian of one
# aileron in an antisymmetric pair (right trailing edge down positive), so they compare with the stored *_right value.
# `net` is the yaw left over per unit of steady roll, Cnp - Cnda * Clp / Clda: what a pilot must hold with rudder.
#   godot --headless --path app --audio-driver Dummy --script <this file> [-- file.json ...]
extends SceneTree

const AircraftData := preload("res://physics/aircraft_data.gd")
const Aero := preload("res://physics/aero.gd")
const Air := preload("res://physics/air_data.gd")
const Trim := preload("res://physics/trim.gd")
const RHO := 1.225
const Fleet := preload("res://tests/regime_aircraft.gd")
const G := 9.80665
const FOLDERS := ["res://data/aircraft", "res://data/aircraft/glider", "res://data/floatplanes"]
const NAMES := ["Clp", "Cnp", "Clr", "Cnr", "Clda", "Cnda"]


func _initialize() -> void:
	var files := OS.get_cmdline_user_args()
	if files.is_empty():
		for folder: String in FOLDERS:
			for file in DirAccess.get_files_at(folder):
				if file.ends_with(".json") and not file.begins_with("synthetic"):
					files.append(folder.path_join(file))
	for file: String in files:
		_airplane(file)
	quit()


func _airplane(file: String) -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not raw is Dictionary or not raw.has("aero"):
		return
	var loaded := AircraftData.load_file(file)
	if not loaded.ok:
		print("LAW %s refused %s" % [file.get_file(), loaded.errors])
		return
	var model: Dictionary = loaded.model
	var speed: float = model.start_speed
	var trim := Trim.solve(Fleet.trim_mode(model), speed, model, G, model.controls.throw_rad)
	if not trim.ok:
		print("LAW %s no trim: %s" % [file.get_file(), trim.message])
		return
	var line := "LAW %-32s a %5.2f" % [file.get_file().get_basename(), rad_to_deg(trim.alpha)]
	for axes: Array in [["body", 0.0], ["stability", trim.alpha]]:
		var table := _derivatives(model, speed, trim, axes[1], false)
		var strips := _derivatives(model, speed, trim, axes[1], true)
		line += " | " + axes[0]
		for i in NAMES.size():
			line += " %s %.4f/%.4f" % [NAMES[i], table[i], strips[i]]
		line += " net %.4f/%.4f" % [table[1] - table[5] * table[0] / table[4], strips[1] - strips[5] * strips[0] / strips[4]]
	print(line)


## [Clp, Cnp, Clr, Cnr, Clda, Cnda] about axes turned by `turn` from the body axes.
func _derivatives(model: Dictionary, speed: float, trim: Dictionary, turn: float, strips: bool) -> PackedFloat64Array:
	var span: float = model.reference.b
	var c := cos(turn)
	var s := sin(turn)
	var out := PackedFloat64Array()
	for input in 3:
		var step := 0.02 if input < 2 else 0.01
		var pair: Array = []
		for sign_: float in [1.0, -1.0]:
			var rate := sign_ * step * 2.0 * speed / span
			var p := rate * c if input == 0 else (-rate * s if input == 1 else 0.0)
			var r := rate * s if input == 0 else (rate * c if input == 1 else 0.0)
			var aileron := sign_ * step if input == 2 else 0.0
			var state := PackedFloat64Array([0, 0, -100, speed * cos(trim.alpha), 0, speed * sin(trim.alpha), 1, 0, 0, 0, p, 0, r])
			var air := Air.compute(state, PackedFloat64Array([0, 0, 0]), RHO)
			var controls := {elevator = trim.elevator, aileron_right = aileron, aileron_left = -aileron, rudder = 0.0}
			pair.append(Aero._local_loads(state, air, controls, model, RHO) if strips else Aero._global_loads(state, air, controls, model, RHO))
		var scale: float = 0.5 * RHO * speed * speed * float(model.reference.S) * span * 2.0 * step * (2.0 if input == 2 else 1.0)
		var roll: float = pair[0][3] - pair[1][3]
		var yaw: float = pair[0][5] - pair[1][5]
		out.append((roll * c + yaw * s) / scale)
		out.append((yaw * c - roll * s) / scale)
	return out
