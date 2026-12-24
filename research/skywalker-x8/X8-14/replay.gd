extends SceneTree
## X8-14: flies the real Skywalker X8's longitudinal manoeuvres through the simulator's own aerodynamic law (Aero.loads,
## the blended law the session uses) and compares pitch rate and normal acceleration with the aircraft's gyro and
## accelerometer. Vertical velocity and pitch rate are integrated; logged airspeed, attitude, sideslip, roll and yaw rate
## and the elevator drive them, with NTNU's measured inertia and flying mass. Moments are taken about the aero reference
## point, which stands for the NTNU balance point. One constant pitching moment per manoeuvre absorbs that build's trim.
##   godot --headless --path app --script <this file> -- <tapes.json> <aircraft.json> [<aircraft.json> ...]

const AircraftData := preload("res://physics/aircraft_data.gd")
const Aero := preload("res://physics/aero.gd")
const Air := preload("res://physics/air_data.gd")
const G := 9.8218
const SAMPLE := 5 # score at the 20 Hz log rate
const BIN_DEG := 2.0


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
		for group in ["fit_2024", "validation_2024", "flight_2023"]:
			var rows := []
			for t: Dictionary in data.tapes:
				if t.group == group:
					rows.append_array(_solve(t, loaded.model, data.inertia, data.dt))
			if not rows.is_empty():
				_report("%s %s" % [path.get_file(), group], rows)
	quit()


## Two secant steps on the constant moment remove the mean pitch-rate error.
func _solve(t: Dictionary, model: Dictionary, j: Array, dt: float) -> Array:
	var moment: float = t.moment
	for i in 2:
		var a := _mean_error(_fly(t, model, j, dt, moment))
		var b := _mean_error(_fly(t, model, j, dt, moment + 0.002))
		if absf(b - a) > 1e-9:
			moment -= clampf(a * 0.002 / (b - a), -0.02, 0.02)
	return _fly(t, model, j, dt, moment)


func _mean_error(rows: Array) -> float:
	var sum := 0.0
	for r: PackedFloat64Array in rows:
		sum += r[0] - r[1]
	return sum / rows.size()


## Rows [q simulated, q measured, az simulated, az measured, angle of attack, dynamic pressure x S / m].
func _fly(t: Dictionary, model: Dictionary, j: Array, dt: float, moment: float) -> Array:
	var S: float = model.reference.S
	var c: float = model.reference.c
	var arm := -(float(model.reference.arp_le[0]) - float(model.cg_le[0])) # body x of the reference point from the CG
	var jy: float = j[1]
	var mass: float = t.mass
	var rho: float = t.rho
	var stage := func(i: int, w: float, q: float) -> PackedFloat64Array:
		var speed: float = t.V[i]
		var v: float = speed * sin(t.beta[i])
		var u := sqrt(maxf(speed * speed - v * v - w * w, 1.0))
		var p: float = t.p[i]
		var r: float = t.r[i]
		var s := PackedFloat64Array([0, 0, -100, u, v, w, 1, 0, 0, 0, p, q, r])
		var d := { elevator = float(t.de[i]), aileron_right = 0.0, aileron_left = 0.0, rudder = 0.0 }
		var air := Air.compute(s, PackedFloat64Array([0, 0, 0]), rho)
		var f := Aero.loads(s, air, d, model, rho)
		var my := f[4] + arm * f[2] + moment * float(air.qbar) * S * c # from the simulator's CG to the reference point
		var az := f[2] / mass
		return PackedFloat64Array([az + G * cos(t.theta[i]) * cos(t.phi[i]) + q * u - p * v,
			(my + (float(j[2]) - float(j[0])) * p * r - float(j[3]) * (p * p - r * r)) / jy, az, atan2(w, u), air.qbar * S / mass])
	# Start in the logged state: the angle of attack whose normal force matches the accelerometer.
	var q: float = t.q[0]
	var target := 0.0
	for i in SAMPLE:
		target += float(t.az[i]) / SAMPLE
	var w := 0.0
	for i in 12:
		var a0: float = stage.call(0, w, q)[2]
		var a1: float = stage.call(0, w + 0.05, q)[2]
		w += clampf((target - a0) * 0.05 / (a1 - a0), -2.0, 2.0)
	var rows := []
	for i in t.q.size():
		var k: PackedFloat64Array = stage.call(i, w, q)
		if i % SAMPLE == 0:
			rows.append(PackedFloat64Array([q, t.q[i], k[2], t.az[i], k[3], k[4]]))
		if i == t.q.size() - 1:
			break
		var h: PackedFloat64Array = stage.call(i, w + 0.5 * dt * k[0], q + 0.5 * dt * k[1])
		w += dt * h[0]
		q += dt * h[1]
	return rows


func _report(title: String, rows: Array) -> void:
	var q := _fit(rows, 0)
	var a := _fit(rows, 2)
	print("X8-14 %s q R2 %.3f gain %.3f rms %.2f deg/s | az R2 %.3f gain %.3f rms %.2f m/s2 (%d samples)" % [title,
		q[0], q[1], rad_to_deg(q[2]), a[0], a[1], a[2], rows.size()])
	var bins := {}
	for r: PackedFloat64Array in rows:
		var key := int(floorf(rad_to_deg(r[4]) / BIN_DEG))
		var b: PackedFloat64Array = bins.get_or_add(key, PackedFloat64Array([0, 0, 0]))
		bins[key] = PackedFloat64Array([b[0] + 1, b[1] - r[2] / r[5], b[2] - r[3] / r[5]])
	var keys := bins.keys()
	keys.sort()
	for key: int in keys:
		var b: PackedFloat64Array = bins[key]
		if b[0] >= 8:
			print("  alpha %+5.0f..%+.0f deg  n %4d  CN simulated %+.3f measured %+.3f" % [key * BIN_DEG, (key + 1) * BIN_DEG,
				b[0], b[1] / b[0], b[2] / b[0]])


## [R2, amplitude gain, rms] of column `k` against `k` + 1.
func _fit(rows: Array, k: int) -> PackedFloat64Array:
	var n := float(rows.size())
	var mz := 0.0
	var my := 0.0
	for r: PackedFloat64Array in rows:
		mz += r[k] / n
		my += r[k + 1] / n
	var e2 := 0.0
	var y2 := 0.0
	var zy := 0.0
	for r: PackedFloat64Array in rows:
		e2 += (r[k] - r[k + 1]) * (r[k] - r[k + 1])
		y2 += (r[k + 1] - my) * (r[k + 1] - my)
		zy += (r[k] - mz) * (r[k + 1] - my)
	return PackedFloat64Array([1.0 - e2 / y2, zy / y2, sqrt(e2 / n)])
