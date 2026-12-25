# The rotary-balance sweep of Denham and Owens (NASA FASER, 2016, figs. 20, 23, 25 and 30; Ultra Stick 120) repeated on
# paper with an aircraft file: rotation about the wind at a fixed angle of attack and 1.3 deg of sideslip, controls
# neutral, static value subtracted. Another airframe: the shape of the curves is the comparison.
#   godot --headless --path app --script "$PWD/research/big-gasser/rotary_balance.gd" -- [--data=<absolute JSON>]
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const Aero := preload("res://physics/aero.gd")
const Air := preload("res://physics/air_data.gd")
const V := 15.0
const RHO := 1.225
const RATES := [0.05, 0.15, 0.3, 0.5]
# Read from the figures, mean of both rotation directions (roll and yaw antisymmetric, pitch and force symmetric).
const FASER := {
	15.0: {roll = [-0.017, -0.024, -0.049, -0.111], pitch = [-0.013, -0.026, -0.045, -0.107], force = [-0.01, -0.11, -0.17, -0.155], yaw = [-0.003, 0.003, -0.005, -0.013]},
	25.0: {roll = [0.004, 0.003, -0.011, -0.055], pitch = [-0.008, -0.025, -0.054, -0.098], force = [0.0, 0.025, 0.10, NAN], yaw = [0.0, 0.001, -0.001, -0.005]},
	34.0: {roll = [-0.001, -0.003, -0.006, -0.033], pitch = [-0.003, -0.026, -0.095, -0.219], force = [0.0, 0.035, 0.135, NAN], yaw = [-0.001, -0.001, -0.004, -0.009]},
	50.0: {roll = [0.0, 0.001, -0.010, -0.027], pitch = [-0.025, -0.038, -0.099, -0.269], force = [0.0, 0.045, 0.14, NAN], yaw = [0.005, 0.004, -0.004, -0.011]},
}


func _initialize() -> void:
	var path := "res://data/aircraft/big_gasser_123.json"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--data="):
			path = arg.trim_prefix("--data=")
	var data := AD.validate_and_derive(JSON.parse_string(FileAccess.get_file_as_string(path)))
	if not data.ok:
		printerr(data.errors)
		quit(1)
		return
	print("| α | static force | static pitch | | rate 0.05 | 0.15 | 0.3 | 0.5 |")
	print("| --- | --- | --- | --- | --- | --- | --- | --- |")
	for alpha: float in FASER:
		var still := _loads(data.model, alpha, 0.0)
		var ours := {roll = [], pitch = [], force = [], yaw = []}
		for rate: float in RATES:
			var a := _loads(data.model, alpha, rate)
			var b := _loads(data.model, alpha, -rate)
			ours.roll.append(0.5 * (a[0] - b[0]))
			ours.yaw.append(0.5 * (a[3] - b[3]))
			ours.pitch.append(0.5 * (a[1] + b[1]) - still[1])
			ours.force.append(0.5 * (a[2] + b[2]) - still[2])
		for key: String in ours:
			for row in [["ours", ours[key]], ["FASER", FASER[alpha][key]]]:
				print("| %.0f | %.2f | %.2f | %s %s | %s |" % [alpha, still[2], still[1], key, row[0],
					" | ".join(row[1].map(func(x: float) -> String: return "%+.3f" % x))])
	quit(0)


## Roll, pitch and normal-force coefficients in body axes.
func _loads(m: Dictionary, alpha_deg: float, rate: float) -> Array:
	var a := deg_to_rad(alpha_deg)
	var b := deg_to_rad(1.3)
	var w: float = rate * 2.0 * V / float(m.reference.b)
	var along := [cos(a) * cos(b), sin(b), sin(a) * cos(b)]
	var s := PackedFloat64Array([0.0, 0.0, -300.0, V * along[0], V * along[1], V * along[2], 1.0, 0.0, 0.0, 0.0,
		w * along[0], w * along[1], w * along[2]])
	var d := {elevator = 0.0, rudder = 0.0, aileron_right = 0.0, aileron_left = 0.0}
	var f: PackedFloat64Array = Aero.loads(s, Air.compute(s, PackedFloat64Array([0.0, 0.0, 0.0]), RHO), d, m, RHO)
	var qs: float = 0.5 * RHO * V * V * float(m.reference.S)
	return [f[3] / (qs * float(m.reference.b)), f[4] / (qs * float(m.reference.c)), -f[2] / qs, f[5] / (qs * float(m.reference.b))]
