# BG-14: the three optional separated-wing terms (aero.surfaces.wing_separated_cl_beta, separated_rotation_cm and
# wing_separated_aileron). Attached flow never sees them; removed and zero agree bit for bit; past the stall each one
# moves the load it names, and the curves stay near the FASER and TU Delft measurements they come from.
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const Aero := preload("res://physics/aero.gd")
const Air := preload("res://physics/air_data.gd")
const DATA := "res://data/aircraft/big_gasser_123.json"
const FIELDS := ["wing_separated_cl_beta", "separated_rotation_cm", "wing_separated_aileron"]
const RHO := 1.225
const V := 15.0

var _count := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	print(("ok   " if ok else "FAIL ") + label + ("" if detail.is_empty() else "  " + detail))
	if not ok:
		_failures += 1


func _raw() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DATA))


func _model(values: Dictionary) -> Dictionary:
	var raw := _raw()
	for field: String in values:
		if values[field] == null:
			raw.aero.surfaces.erase(field)
		else:
			raw.aero.surfaces[field].value = values[field]
	var data := AD.validate_and_derive(raw)
	return data.model if data.ok else {}


## Body-axis loads as coefficients [X, Y, Z, l, m, n]; `rate` is the reduced rotation about the wind.
func _loads(m: Dictionary, alpha_deg: float, beta_deg := 0.0, rate := 0.0, aileron_deg := 0.0) -> Array:
	var a := deg_to_rad(alpha_deg)
	var b := deg_to_rad(beta_deg)
	var w: float = rate * 2.0 * V / float(m.reference.b)
	var along := [cos(a) * cos(b), sin(b), sin(a) * cos(b)]
	var s := PackedFloat64Array([0.0, 0.0, -300.0, V * along[0], V * along[1], V * along[2], 1.0, 0.0, 0.0, 0.0,
		w * along[0], w * along[1], w * along[2]])
	var d := {elevator = 0.0, rudder = 0.0, aileron_right = -deg_to_rad(aileron_deg), aileron_left = deg_to_rad(aileron_deg)}
	var f: PackedFloat64Array = Aero.loads(s, Air.compute(s, PackedFloat64Array([0.0, 0.0, 0.0]), RHO), d, m, RHO)
	var qs: float = 0.5 * RHO * V * V * float(m.reference.S)
	return [f[0] / qs, f[1] / qs, f[2] / qs, f[3] / (qs * float(m.reference.b)), f[4] / (qs * float(m.reference.c)),
		f[5] / (qs * float(m.reference.b))]


func _initialize() -> void:
	var full := _model({})
	var none := _model({wing_separated_cl_beta = null, separated_rotation_cm = null, wing_separated_aileron = null})
	var zero := _model({wing_separated_cl_beta = 0.0, separated_rotation_cm = 0.0, wing_separated_aileron = 0.0})
	_check("the shipped data declares and loads the three terms", not full.is_empty() and FIELDS.all(func(k): return full.surfaces.has(k)))
	var same_zero := true
	var same_attached := true
	for alpha: float in [-40.0, -5.0, 0.0, 4.0, 7.0, 15.0, 30.0, 60.0, 90.0, 150.0]:
		for beta: float in [0.0, 6.0, 30.0]:
			var with_zero := _loads(zero, alpha, beta, 0.2, 10.0)
			same_zero = same_zero and with_zero == _loads(none, alpha, beta, 0.2, 10.0)
	for alpha: float in [-4.0, 0.0, 4.0]:
		same_attached = same_attached and _loads(full, alpha, 5.0, 0.01, 5.0) == _loads(none, alpha, 5.0, 0.01, 5.0)
	# Full-stick roll near its steady rate: the wing tip's own angle is past the stall and the aileron cancels it.
	var rolling := []
	for m: Dictionary in [full, none]:
		rolling.append(_loads(m, 1.0, 0.0, 0.3, 25.0)[3])
	_check("a fast full-stick roll keeps its rolling moment", absf(rolling[0] - rolling[1]) < 0.002 and absf(rolling[1]) < 0.06, "%.4f %.4f" % rolling)
	_check("zero and absent agree bit for bit", same_zero)
	_check("attached flow is unchanged bit for bit", same_attached)

	var slope := func(m: Dictionary, alpha: float) -> float:
		return (_loads(m, alpha, 2.0)[3] - _loads(m, alpha, -2.0)[3]) / deg_to_rad(4.0)
	_check("Clb past the stall is near FASER's -0.22 less its own dihedral and high wing",
		slope.call(full, 28.0) < -0.15 and slope.call(full, 28.0) > -0.22, "%.3f, without %.3f" % [slope.call(full, 28.0), slope.call(none, 28.0)])
	_check("sideslip roll is held past the linear range and gone broadside",
		absf(_loads(full, 30.0, 40.0)[3] - _loads(none, 30.0, 40.0)[3]) < 0.05
		and absf(_loads(full, 30.0, 89.9)[3] - _loads(none, 30.0, 89.9)[3]) < 1e-3)

	var turning := func(m: Dictionary, rate: float) -> float:
		return 0.5 * (_loads(m, 34.0, 0.0, rate)[4] + _loads(m, 34.0, 0.0, -rate)[4]) - _loads(m, 34.0)[4]
	_check("rotation pitches the stalled airplane down, FASER -0.095 at 0.3 and -0.22 at 0.5",
		absf(turning.call(full, 0.3) + 0.095) < 0.04 and absf(turning.call(full, 0.5) + 0.219) < 0.06,
		"%.3f %.3f" % [turning.call(full, 0.3), turning.call(full, 0.5)])
	_check("inverted rotation pitches the other way", 0.5 * (_loads(full, -34.0, 0.0, 0.3)[4] + _loads(full, -34.0, 0.0, -0.3)[4]) > _loads(full, -34.0)[4])

	var roll := func(m: Dictionary, alpha: float) -> float:
		return (_loads(m, alpha, 0.0, 0.0, 10.0)[3] - _loads(m, alpha, 0.0, 0.0, -10.0)[3]) / 2.0
	# [angle, share of the attached control force kept by the Delft wing with full and half flap]
	for point: Array in [[20.0, 0.48, 0.63], [30.0, 0.47, 0.54], [45.0, 0.33, 0.42], [60.0, 0.20, 0.27]]:
		var kept: float = roll.call(full, point[0]) / roll.call(full, 4.0)
		_check("ailerons keep TU Delft's share of their roll at %.0f deg" % point[0], kept > point[1] - 0.05 and kept < point[2] + 0.05,
			"%.2f in %.2f-%.2f, without %.2f" % [kept, point[1], point[2], roll.call(none, point[0]) / roll.call(none, 4.0)])

	for bad in [["wing_separated_cl_beta", 0.1], ["separated_rotation_cm", 0.5], ["wing_separated_aileron", 1.5]]:
		_check("%s %.1f is refused" % bad, _model({bad[0]: bad[1]}).is_empty())
	print("%d checks, %d failures" % [_count, _failures])
	quit(1 if _failures else 0)
