extends SceneTree
## X8-13: flies the real Skywalker X8's lateral manoeuvres through the simulator's own aerodynamic law (Aero.loads, the
## blended law the session uses) and compares the roll rate with the aircraft's gyro. Roll is the integrated axis; the
## logged airspeed, sideslip, pitch rate, yaw rate and elevon angles drive it, with NTNU's measured inertia. The angle of
## attack is the model's level-trim one at that airspeed. A constant roll moment per airframe absorbs that build's rigging.
##   godot --headless --path app --script <this file> -- <tapes.json> <aircraft.json> [<aircraft.json> ...]

const AircraftData := preload("res://physics/aircraft_data.gd")
const Aero := preload("res://physics/aero.gd")
const Air := preload("res://physics/air_data.gd")
const Trim := preload("res://physics/trim.gd")
const SAMPLE := 5 # score at the 20 Hz log rate


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("usage: replay.gd -- <tapes.json> <aircraft.json> ...")
		quit(2)
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	for path in args.slice(1):
		var loaded := AircraftData.load_file(path)
		if not loaded.ok:
			printerr(path, " refused: ", loaded.errors)
			quit(1)
			return
		for group in ["validation_2024", "flight_2023"]:
			var tapes: Array = data.tapes.filter(func(t: Dictionary) -> bool: return t.group == group)
			# The response to a constant moment is close to linear: two passes of a secant step remove the mean error.
			var bias := 0.0
			for i in 3:
				var r := _fly(tapes, loaded.model, data.inertia, bias)
				var h := _fly(tapes, loaded.model, data.inertia, bias + 0.001)
				bias -= r.mean_error * 0.001 / (h.mean_error - r.mean_error)
			var out := _fly(tapes, loaded.model, data.inertia, bias)
			print("X8-13 %s %s R2 %.3f gain %.3f rms %.2f deg/s (%d samples, local-law share %.2f)" % [path.get_file(),
				group, out.r2, out.gain, out.rms, out.n, out.local])
	quit()


func _fly(tapes: Array, model: Dictionary, j: Array, bias: float) -> Dictionary:
	var jx: float = j[0]
	var k: float = float(j[3]) / jx
	var S: float = model.reference.S
	var b: float = model.reference.b
	var n := 0
	var sums := PackedFloat64Array([0, 0, 0, 0, 0, 0]) # e, e2, y, y2, zy, blend
	for t: Dictionary in tapes:
		var dt: float = t.dt
		var trim := Trim.solve("level", 18.0, model, 9.80665, model.controls.throw_rad)
		var p: float = t.p[0]
		for i in t.p.size() - 1:
			if i % SAMPLE == 0:
				var y: float = t.p[i]
				sums[0] += p - y
				sums[1] += (p - y) * (p - y)
				sums[2] += y
				sums[3] += y * y
				sums[4] += p * y
				n += 1
			var v: float = t.v[i]
			var beta: float = t.beta[i]
			var d := { elevator = trim.elevator, aileron_right = -float(t.da[i]), aileron_left = float(t.da[i]), rudder = 0.0 }
			var q: float = t.q[i]
			var r: float = t.r[i]
			var gyro: float = float(j[3]) * p * q - (float(j[2]) - float(j[1])) * q * r
			var stage := func(rate: float) -> float:
				var s := PackedFloat64Array([0, 0, -100, v * cos(trim.alpha) * cos(beta), v * sin(beta),
					v * sin(trim.alpha) * cos(beta), 1, 0, 0, 0, rate, q, r])
				var air := Air.compute(s, PackedFloat64Array([0, 0, 0]), t.rho)
				if rate == p and i % SAMPLE == 0:
					sums[5] += Aero.local_flow_weight(s, air, d, model)
				return (Aero.loads(s, air, d, model, t.rho)[3] + bias * 0.5 * t.rho * v * v * S * b + gyro) / jx
			var a: float = stage.call(p)
			p += dt * stage.call(p + 0.5 * dt * a) + k * (float(t.r[i + 1]) - r)
	var mean := sums[2] / n
	return {n = n, mean_error = sums[0] / n, r2 = 1.0 - sums[1] / (sums[3] - n * mean * mean), gain = sums[4] / sums[3],
		rms = rad_to_deg(sqrt(sums[1] / n)), local = sums[5] / n}
