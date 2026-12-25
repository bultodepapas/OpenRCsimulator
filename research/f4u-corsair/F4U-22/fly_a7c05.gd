extends SceneTree
## F4U-22: repeats three NACA RM A7C05 flight tests of the full-size F4U-4 with an aircraft file's own aerodynamic law
## (Aero.loads, the blended law the session uses): steady sideslips, abrupt rudder-fixed aileron rolls and elevator
## angle against speed at three CG positions.
## The model is flown at the F4U-4's lift coefficient, relative density and Froude number: speed / sqrt(4.5) and mass /
## 4.5^3, corrected for the test altitude. Inertia keeps the RC file's radii of gyration. No propeller loads: see README.
##   godot --headless --path app --script <this file> -- <flight_data.json> <aircraft.json> [<aircraft.json> ...]

const AircraftData := preload("res://physics/aircraft_data.gd")
const Aero := preload("res://physics/aero.gd")
const Air := preload("res://physics/air_data.gd")
const G := 9.80665
const RHO := 1.225
const MPH := 0.44704
const SCALE := 4.5
const SIGMA := 0.786 # standard density ratio at 8,000 ft
const LATERAL_CG_MAC := 0.30 # not stated for the lateral tests; the report's test range is 0.262-0.336
var _data: Dictionary


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	_data = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	for path in args.slice(1):
		var loaded := AircraftData.load_file(path)
		if not loaded.ok:
			printerr(path, " refused: ", loaded.errors)
			quit(1)
			return
		print("F4U-22 ", path.get_file())
		_sideslips(loaded.model)
		_rolls(loaded.model)
		_elevator(loaded.model)
	quit()


func _case(mph: float, weight_lb: float) -> Dictionary:
	return {v = mph * MPH / sqrt(SIGMA) / sqrt(SCALE), m = weight_lb * 0.45359237 / pow(SCALE, 3) / SIGMA}


## Loads about a CG moved aft by dx metres.
func _loads(model: Dictionary, v: float, alpha: float, beta: float, w: Vector3, d: Dictionary, dx: float) -> PackedFloat64Array:
	var s := PackedFloat64Array([0, 0, -100, v * cos(alpha) * cos(beta), v * sin(beta), v * sin(alpha) * cos(beta), 1, 0, 0, 0, w.x, w.y, w.z])
	var f: PackedFloat64Array = Aero.loads(s, Air.compute(s, PackedFloat64Array([0, 0, 0]), RHO), d, model, RHO)
	return PackedFloat64Array([f[0], f[1], f[2], f[3], f[4] - dx * f[2], f[5] + dx * f[1]])


func _controls(x: PackedFloat64Array) -> Dictionary:
	# x[4]: half the total aileron, right aileron up positive (radians); the surface sign is trailing edge down positive.
	return {elevator = x[3], aileron_right = -x[4], aileron_left = x[4], rudder = x[5]}


## Steady straight flight at sideslip beta: solves alpha, bank, pitch attitude, elevator, aileron and rudder.
func _steady(model: Dictionary, c: Dictionary, beta: float, dx: float, x: PackedFloat64Array) -> PackedFloat64Array:
	var weight: float = c.m * G
	var L: float = model.reference.b
	var residual := func(y: PackedFloat64Array) -> PackedFloat64Array:
		var f := _loads(model, c.v, y[0], beta, Vector3.ZERO, _controls(y), dx)
		return PackedFloat64Array([(f[0] - weight * sin(y[2])) / weight, (f[1] + weight * sin(y[1]) * cos(y[2])) / weight,
			(f[2] + weight * cos(y[1]) * cos(y[2])) / weight, f[3] / (weight * L), f[4] / (weight * L), f[5] / (weight * L)])
	for iteration in 60:
		var e: PackedFloat64Array = residual.call(x)
		var a: Array = []
		for i in 6: a.append(PackedFloat64Array([0, 0, 0, 0, 0, 0, -e[i]]))
		for k in 6:
			var y := x.duplicate()
			y[k] += 1e-5
			var h: PackedFloat64Array = residual.call(y)
			for i in 6: a[i][k] = (h[i] - e[i]) / 1e-5
		var step := _solve(a)
		var worst := 0.0
		for k in 6:
			x[k] += clampf(step[k], -0.1, 0.1)
			worst = maxf(worst, absf(step[k]))
		if worst < 1e-9: return x
	return PackedFloat64Array()


## Follows the steady solution out from zero sideslip in half-degree steps, so a large sideslip stays on the same branch.
func _follow(model: Dictionary, c: Dictionary, beta_deg: float, dx: float) -> PackedFloat64Array:
	var x := PackedFloat64Array([0.1, 0, 0, 0, 0, 0])
	var steps := ceili(absf(beta_deg) / 0.5)
	for i in steps + 1:
		x = _steady(model, c, deg_to_rad(beta_deg) * i / maxi(steps, 1), dx, x)
		if x.is_empty():
			print("  no steady solution beyond sideslip %.1f deg" % (beta_deg * (i - 1) / steps))
			return x
	return x


func _solve(a: Array) -> PackedFloat64Array:
	for k in 6:
		var pivot := k
		for i in range(k + 1, 6):
			if absf(a[i][k]) > absf(a[pivot][k]): pivot = i
		var swap: PackedFloat64Array = a[k]
		a[k] = a[pivot]
		a[pivot] = swap
		for i in 6:
			if i == k: continue
			var f: float = a[i][k] / a[k][k]
			for j in range(k, 7): a[i][j] -= f * a[k][j]
	var out := PackedFloat64Array()
	for k in 6: out.append(a[k][6] / a[k][k])
	return out


func _slope(x: PackedFloat64Array, y: PackedFloat64Array) -> float:
	var n := x.size()
	var mx := 0.0
	var my := 0.0
	for i in n:
		mx += x[i] / n
		my += y[i] / n
	var xy := 0.0
	var xx := 0.0
	for i in n:
		xy += (x[i] - mx) * (y[i] - my)
		xx += (x[i] - mx) * (x[i] - mx)
	return xy / xx


func _dx(model: Dictionary, cg_mac: float) -> float:
	# The file's CG is 25.7 % MAC (derivation.md); its MAC is 0.5383 m, the F4U-4's 94 in is 0.5306 m at this scale.
	return (cg_mac - float(_data.airplane.get("model_cg_mac", 0.257))) * 0.5306


func _sideslips(model: Dictionary) -> void:
	var c := _case(140.0, _data.airplane.weight_lb)
	for limit: float in [11.0, 25.0]:
		var beta := PackedFloat64Array()
		var real: Array = [PackedFloat64Array(), PackedFloat64Array(), PackedFloat64Array()]
		var sim: Array = [PackedFloat64Array(), PackedFloat64Array(), PackedFloat64Array()]
		for row: Array in _data.sideslip_glide_140mph.rows:
			if absf(row[0]) > limit: continue
			var x := _follow(model, c, row[0], _dx(model, LATERAL_CG_MAC))
			if x.is_empty(): continue
			if limit > 11.0:
				print("  sideslip %.1f deg: rudder real %.1f sim %.1f | total aileron real %.1f sim %.1f | bank real %.1f sim %.1f | alpha %.1f elevator %.1f" % [row[0], row[1], -rad_to_deg(x[5]), row[2], rad_to_deg(2.0 * x[4]), row[3], rad_to_deg(x[1]), rad_to_deg(x[0]), rad_to_deg(x[3])])
			beta.append(row[0])
			# The rudder angle is trailing edge left positive in the kernel; the report's right rudder is the opposite.
			for k in 3:
				real[k].append(row[k + 1])
				sim[k].append(rad_to_deg([-x[5], 2.0 * x[4], x[1]][k]))
		print("  sideslip +-%.0f deg, per degree: rudder real %.3f sim %.3f | total aileron real %.3f sim %.3f | bank real %.3f sim %.3f" % [limit,
			_slope(beta, real[0]), _slope(beta, sim[0]), _slope(beta, real[1]), _slope(beta, sim[1]), _slope(beta, real[2]), _slope(beta, sim[2])])


func _rolls(model: Dictionary) -> void:
	for mph: String in _data.rolls_clean.speeds_mph:
		var c := _case(float(mph), _data.airplane.weight_lb)
		var dx := _dx(model, LATERAL_CG_MAC)
		var trim := _steady(model, c, 0.0, dx, PackedFloat64Array([0.1, 0, 0, 0, 0, 0]))
		var xs := PackedFloat64Array()
		var real := PackedFloat64Array()
		var sim := PackedFloat64Array()
		var side := 0.0
		for row: Array in _data.rolls_clean.speeds_mph[mph]:
			var r := _roll(model, c, trim, deg_to_rad(row[0]) / 2.0, dx)
			xs.append(row[0])
			real.append(row[1])
			sim.append(r.x)
			side = maxf(side, r.y)
		print("  rolls %s mph, pb/2V per total degree: real %.5f sim %.5f (ratio %.2f) | at %.1f deg real %.4f sim %.4f, sideslip %.1f deg" % [mph,
			_slope(xs, real), _slope(xs, sim), _slope(xs, sim) / _slope(xs, real), xs[-1], real[-1], sim[-1], side])


## Peak pb/2V after an abrupt aileron input: free sideslip, roll, yaw and bank; speed, alpha and pitch rate held.
func _roll(model: Dictionary, c: Dictionary, trim: PackedFloat64Array, half: float, dx: float) -> Vector2:
	var k: float = c.m / float(model.mass_kg)
	var jx: float = model.inertia[0] * k
	var jz: float = model.inertia[2] * k
	var b: float = model.reference.b
	var y := PackedFloat64Array([0, 0, 0, 0]) # beta, p, r, bank
	var peak := 0.0
	var side := 0.0
	var dt := 1.0 / 480.0
	for i in 1440:
		var slew := minf(1.0, i * dt / (0.2 / sqrt(SCALE)))
		var rate := func(z: PackedFloat64Array) -> PackedFloat64Array:
			var x := trim.duplicate()
			x[4] += half * slew
			var f := _loads(model, c.v, trim[0], z[0], Vector3(z[1], 0, z[2]), _controls(x), dx)
			return PackedFloat64Array([f[1] / (c.m * c.v) + G * sin(z[3]) * cos(trim[2]) / c.v + z[1] * sin(trim[0]) - z[2] * cos(trim[0]), f[3] / jx, f[5] / jz, z[1]])
		var a: PackedFloat64Array = rate.call(y)
		var h := y.duplicate()
		for j in 4: h[j] += 0.5 * dt * a[j]
		a = rate.call(h)
		for j in 4: y[j] += dt * a[j]
		if absf(y[1]) > absf(peak):
			peak = y[1]
			side = absf(y[0])
		elif absf(y[1]) < 0.9 * absf(peak): break
	return Vector2(peak * b / (2.0 * c.v), rad_to_deg(side))


func _elevator(model: Dictionary) -> void:
	for case: Dictionary in _data.elevator_glide.cases:
		var cl := PackedFloat64Array()
		var real := PackedFloat64Array()
		var sim := PackedFloat64Array()
		for row: Array in case.rows:
			if row[0] < 125.0 or row[0] > 305.0: continue
			var c := _case(row[0], case.weight_lb)
			var x := _steady(model, c, 0.0, _dx(model, case.cg_mac), PackedFloat64Array([0.1, 0, 0, 0, 0, 0]))
			cl.append(c.m * G / (0.5 * RHO * c.v * c.v * float(model.reference.S)))
			real.append(row[1])
			sim.append(-rad_to_deg(x[3]))
		print("  elevator, CG %.3f MAC: deg per CL real %.2f sim %.2f | at CL %.2f real %.2f sim %.2f deg up" % [case.cg_mac,
			_slope(cl, real), _slope(cl, sim), cl[0], real[0], sim[0]])
