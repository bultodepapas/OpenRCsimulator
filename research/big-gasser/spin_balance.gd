# Rotary balance on paper: the Big Gasser's loads in the attitude, rates and sink measured in the UIUC Extra 260 spins
# (Ragheb and Selig, AIAA 2013-2806, table 6), scaled as in spin_matrix.gd. In a steady spin the residual moments are zero
# and the vertical force equals the weight, so a residual names the axis and the part the model gets wrong.
#   godot --headless --path app --script "$PWD/research/big-gasser/spin_balance.gd" -- [--data=<absolute JSON>] [--drift=0,2,4]
# Drift is the unmeasured horizontal speed around the spin axis (m/s, toward the outer wing). Spins to the right.
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const Aero := preload("res://physics/aero.gd")
const Air := preload("res://physics/air_data.gd")
const G := 9.80665
const RHO := 1.225
const STUDY := {loading = 17.01 / 1.31182, span = 2.667}
# elevator up, rudder right, aileron with the spin [deg]; |p|, |r| [deg/s]; pitch, bank into the spin [deg]; sink [m/s]
const CASES := {
	neutral = [14.0, 29.0, 0.0, 236.0, 156.0, -56.6, 0.0, 15.8],
	pro = [14.0, 29.0, 22.0, 369.0, 104.0, -59.2, 58.0, 25.0],
	crossed = [14.0, 29.0, -22.0, 187.0, 174.0, -46.4, -13.0, 14.0],
	high = [46.0, 40.0, 0.0, 158.0, 124.0, -51.0, 14.0, 15.3],
}


func _initialize() -> void:
	var path := "res://data/aircraft/big_gasser_123.json"
	var drifts := "0,2,4"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--data="):
			path = arg.trim_prefix("--data=")
		elif arg.begins_with("--drift="):
			drifts = arg.trim_prefix("--drift=")
	var data := AD.validate_and_derive(JSON.parse_string(FileAccess.get_file_as_string(path)))
	if not data.ok:
		printerr(data.errors)
		quit(1)
		return
	var m: Dictionary = data.model
	print("| Spin | drift | α | β | roll wing | roll tails+body | roll left over | pitch wing | pitch tails+body | needed | yaw wing | yaw fin | yaw rest | yaw left over | lift/weight | toward axis / needed |")
	print("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
	for name: String in CASES:
		for drift in drifts.split(","):
			_row(m, name, CASES[name], float(drift))
	quit(0)


func _row(m: Dictionary, name: String, c: Array, drift: float) -> void:
	var v_scale := sqrt(float(m.mass_kg) / float(m.reference.S) / STUDY.loading)
	var rate: float = deg_to_rad(v_scale * STUDY.span / float(m.reference.b))
	var th := deg_to_rad(c[5])
	var ph := deg_to_rad(c[6])
	var p: float = c[3] * rate
	var r: float = c[4] * rate
	var q := r * tan(ph)
	# Earth axes with the nose heading north: down is the sink, the drift goes west (left) in a right spin.
	var down := [-sin(th), cos(th) * sin(ph), cos(th) * cos(ph)]
	var east := [0.0, cos(ph), -sin(ph)]
	var sink: float = c[7] * v_scale
	var v := PackedFloat64Array([0.0, 0.0, 0.0])
	for i in 3:
		v[i] = sink * down[i] - drift * east[i]
	var s := PackedFloat64Array([0.0, 0.0, -300.0, v[0], v[1], v[2], 1.0, 0.0, 0.0, 0.0, p, q, r])
	var air: Dictionary = Air.compute(s, PackedFloat64Array([0.0, 0.0, 0.0]), RHO)
	var d := {elevator = -deg_to_rad(c[0]), rudder = -deg_to_rad(c[1]), aileron_right = -deg_to_rad(c[2]), aileron_left = deg_to_rad(c[2])}
	var total: PackedFloat64Array = Aero.loads(s, air, d, m, RHO)
	var wing := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	for strip: Dictionary in Aero.wing_strip_loads(s, air, d, m, RHO):
		for i in 3:
			wing[i] += strip.force_body_n[i]
			wing[i + 3] += strip.moment_body_nm[i]
	var fin: PackedFloat64Array = Aero.tail_surface_load(air.v_air, PackedFloat64Array([p, q, r]), d, m, "vertical", float(m.surfaces.vertical.area),
		PackedFloat64Array([0.0, 0.0, 0.0]), PackedFloat64Array([0.0, 0.0, 0.0]), RHO)
	var j: PackedFloat64Array = m.inertia
	var qs: float = 0.5 * RHO * air.V * air.V * float(m.reference.S)
	var qb: float = qs * float(m.reference.b)
	var qc: float = qs * float(m.reference.c)
	var need := [(j[2] - j[1]) * q * r / qb, (j[0] - j[2]) * p * r / qc, (j[1] - j[0]) * p * q / qb]
	var weight: float = float(m.mass_kg) * G
	var vertical: float = -(total[0] * down[0] + total[1] * down[1] + total[2] * down[2]) / weight
	var north := [cos(th), sin(th) * sin(ph), sin(th) * cos(ph)]
	var inward: float = total[0] * north[0] + total[1] * north[1] + total[2] * north[2]
	var turn: float = p * down[0] + q * down[1] + r * down[2]
	print("| %s | %.0f | %.1f | %.1f | %.3f | %.3f | %.3f | %.2f | %.2f | %.2f | %.3f | %.3f | %.3f | %.3f | %.2f | %.0f / %.0f N |" % [name, drift,
		rad_to_deg(air.alpha), rad_to_deg(air.beta), wing[3] / qb, (total[3] - wing[3]) / qb, total[3] / qb - need[0],
		wing[4] / qc, (total[4] - wing[4]) / qc, need[1], wing[5] / qb, fin[5] / qb, (total[5] - wing[5] - fin[5]) / qb, total[5] / qb - need[2],
		vertical, inward, float(m.mass_kg) * turn * drift])
