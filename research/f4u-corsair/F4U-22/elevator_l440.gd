extends SceneTree
## F4U-22: elevator power of an aircraft file against the 1/2.75-scale F4U-1 in the 19-foot pressure tunnel
## (NACA WR L-440 fig. 31: propeller off, flaps neutral, elevator nose 5, Cm on the mean aerodynamic chord).
##   godot --headless --path app --script <this file> -- <aircraft.json> [<aircraft.json> ...]

const AircraftData := preload("res://physics/aircraft_data.gd")
const Aero := preload("res://physics/aero.gd")
const Air := preload("res://physics/air_data.gd")
const MAC := 0.5306 # 2.85 ft at 1/2.75 scale, brought to 1/4.5
## alpha (deg): Cm(elevator) - Cm(0) read from the figure at elevator +20, +10, -10, -20, -30 deg; about 0.01
const TUNNEL := {0.0: [-0.325, -0.175, 0.185, 0.340, 0.390], 4.0: [-0.320, -0.180, 0.190, 0.345, 0.400], 8.0: [-0.300, -0.165, 0.190, 0.355, 0.420]}


func _init() -> void:
	for path in OS.get_cmdline_user_args():
		var m: Dictionary = AircraftData.load_file(path).model
		print("F4U-22 L-440 ", path.get_file())
		for a_deg: float in TUNNEL:
			var a := deg_to_rad(a_deg)
			var v := 30.0
			var s := PackedFloat64Array([0, 0, -100, v * cos(a), 0, v * sin(a), 1, 0, 0, 0, 0, 0, 0])
			var cm := func(elevator_deg: float) -> float:
				var d := {elevator = deg_to_rad(elevator_deg), aileron_left = 0.0, aileron_right = 0.0, rudder = 0.0}
				return Aero.loads(s, Air.compute(s, PackedFloat64Array([0, 0, 0]), 1.225), d, m, 1.225)[4] / (0.5 * 1.225 * v * v * float(m.reference.S) * MAC)
			var zero: float = cm.call(0.0)
			var line := "  alpha %.0f:" % a_deg
			for i in 5:
				line += "  %+.0f real %+.3f sim %+.3f" % [[20.0, 10.0, -10.0, -20.0, -30.0][i], TUNNEL[a_deg][i], cm.call([20.0, 10.0, -10.0, -20.0, -30.0][i]) - zero]
			print(line)
	quit()
