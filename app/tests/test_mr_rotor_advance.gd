# DR-04 (correction 1 and 4 of docs/research/flight-dynamics/rc-studies-2026-12-25.md): the `quadratic-advance-v1`
# rotor law. Still air returns the static law exactly, the factors stay continuous, finite and inside the tested range,
# the torque never drives the shaft, and the shape follows the 16x8 three-blade wind-tunnel test of NASA
# TM-20210014010 (points read from the vector figures 44 and 47; coefficients over their fitted static values).
extends SceneTree

const Rotor := preload("res://physics/multirotor/rotor.gd")
const MD := preload("res://physics/multirotor_data.gd")
const M := preload("res://physics/math3d.gd")
const Fixtures := preload("res://tests/mr_fixtures.gd")
const DATA_PATH := "res://data/multirotors/openrc-fpv5-x1.json"
## The NASA propeller, fitted with research/drone-racing/propeller_advance.py.
const NASA_LAW := {zero_thrust_advance = 0.72, thrust_slope = 0.212, thrust_crossflow = 0.202, torque_slope = 0.53,
	torque_curvature = -1.2, descent_loss = 0.10}
const NASA_STATIC_CT := 0.12196
const NASA_DIAMETER_M := 0.4064
## [incidence deg (0 = climbing axially, 180 = descending), advance ratio V/(nD), thrust ratio, torque ratio]
const NASA_POINTS := [
	[0, 0.1149, 0.954, 1.08], [0, 0.2876, 0.793, 1.047], [0, 0.4906, 0.477, 0.826], [0, 0.6847, 0.112, 0.361],
	[30, 0.1135, 0.979, 1.084], [30, 0.2858, 0.863, 1.058], [30, 0.4983, 0.617, 0.915], [30, 0.7456, 0.242, 0.516],
	[50, 0.1137, 0.99, 1.062], [50, 0.2865, 0.952, 1.058], [50, 0.5069, 0.816, 1.014], [50, 0.8027, 0.555, 0.871],
	[70, 0.1146, 0.995, 1.042], [70, 0.2319, 0.994, 1.043], [70, 0.3402, 0.975, 1.041], [70, 0.5361, 1.004, 1.06],
	[90, 0.1118, 1.004, 1.05], [90, 0.2343, 0.996, 1.078], [90, 0.3412, 1.02, 1.081], [90, 0.5459, 1.146, 1.195],
	[120, 0.1155, 1.003, 1.089], [120, 0.1919, 0.965, 1.071], [120, 0.3028, 1.18, 1.286], [120, 0.4281, 1.269, 1.252],
	[140, 0.1146, 0.968, 1.06], [140, 0.1922, 0.943, 1.028], [140, 0.2851, 1.073, 1.035], [140, 0.4168, 1.173, 1.039],
	[160, 0.1146, 0.989, 1.05], [160, 0.1889, 0.958, 0.974], [160, 0.2844, 0.915, 0.981], [160, 0.4055, 1.132, 0.957],
	[180, 0.1141, 0.993, 1.021], [180, 0.188, 0.937, 0.94], [180, 0.2843, 0.908, 0.99], [180, 0.4132, 1.106, 0.916],
]

var _count := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	if not ok:
		_failures += 1
	print("%s %s %s" % ["ok  " if ok else "FAIL", label, detail])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_still_air()
	_domain()
	_tunnel()
	_loader()
	print("%d checks, %d failed" % [_count, _failures])
	quit(1 if _failures > 0 else 0)


func _law() -> Dictionary:
	var law: Dictionary = Fixtures.electric().rotor_law
	law.advance = {zero_thrust_advance = 1.0, thrust_slope = 0.15, thrust_crossflow = 0.2, torque_slope = -0.05,
		torque_curvature = -0.77, descent_loss = 0.1}
	return law


func _still_air() -> void:
	var law := _law()
	_check("a law without the advance block has an empty table",
		Rotor.advance_table(Fixtures.electric().rotor_law, 0.12954).is_empty())
	var table: PackedFloat64Array = Rotor.advance_table(law, 0.12954)
	_check("still air keeps the static thrust and torque exactly", Rotor.thrust_factor(1100.0, 0.0, 0.0, table) == 1.0
		and Rotor.torque_factor(1100.0, 0.0, table) == 1.0)
	var rotor := {thrust_coefficient_n_s2 = 1.53e-6, torque_coefficient_n_m_s2 = 1.58e-8, rotor_drag_n_s2_per_m = 7.6e-5,
		inertia_kg_m2 = 7.0e-6}
	var hub := M.v3(0.07, 0.07, 0.0)
	var zero := M.v3(0.0, 0.0, 0.0)
	var before: Dictionary = Rotor.loads(1100.0, 1.0, hub, zero, zero, 0.0, rotor)
	rotor.advance = table
	var after: Dictionary = Rotor.loads(1100.0, 1.0, hub, zero, zero, 0.0, rotor)
	_check("the reference rotor returns the same loads in still air", before == after)
	var rolling: Dictionary = Rotor.loads(1100.0, 1.0, hub, zero, M.v3(5.0, 0.0, 0.0), 0.0, rotor)
	_check("a hub that the roll rate moves down gains or keeps thrust, one that it moves up loses it",
		rolling.thrust <= after.thrust * 1.01 and Rotor.loads(1100.0, 1.0, hub, zero, M.v3(-5.0, 0.0, 0.0), 0.0, rotor).thrust
		< after.thrust and rolling.thrust > Rotor.loads(1100.0, 1.0, hub, zero, M.v3(-5.0, 0.0, 0.0), 0.0, rotor).thrust)


func _domain() -> void:
	var table: PackedFloat64Array = Rotor.advance_table(_law(), 0.12954)
	var finite := true
	var driven := 0
	var low := INF
	var high := -INF
	var jump := 0.0
	for omega: float in [1.0e-6, 1.0, 60.0, 400.0, 1100.0, 3500.0]:
		for cross: float in [0.0, 3.0, 20.0, 90.0]:
			var previous := NAN
			for k in range(-900, 901):
				var axial := 0.1 * float(k)
				var thrust: float = Rotor.thrust_factor(omega, axial, cross, table)
				var torque: float = Rotor.torque_factor(omega, axial, table)
				finite = finite and is_finite(thrust) and is_finite(torque)
				driven += int(torque < 0.0)
				low = minf(low, thrust)
				high = maxf(high, thrust)
				if omega == 3500.0 and is_finite(previous):
					jump = maxf(jump, absf(thrust - previous))
				previous = thrust
	_check("the factors are finite for any speed and shaft speed", finite)
	_check("the air never drives the shaft: the torque factor stays at zero or above", driven == 0, str(driven))
	_check("the thrust factor stays inside the tested range", low > -0.2 and high < 2.7, "%.3f to %.3f" % [low, high])
	_check("the thrust factor has no jump along the axis (0.1 m/s steps at full shaft speed)", jump < 0.02, "%.4f" % jump)


func _tunnel() -> void:
	var speed := 400.0
	var n := speed / TAU
	var law := {thrust_coefficient_n_s2 = NASA_STATIC_CT * 1.225 * pow(NASA_DIAMETER_M, 4.0) / (TAU * TAU), advance = NASA_LAW}
	var table: PackedFloat64Array = Rotor.advance_table(law, NASA_DIAMETER_M)
	var climb := 0.0
	var descent := 0.0
	var torque := 0.0
	var climbs := 0
	for point: Array in NASA_POINTS:
		var angle := deg_to_rad(float(point[0]))
		var v: float = float(point[1]) * n * NASA_DIAMETER_M
		var error: float = Rotor.thrust_factor(speed, v * cos(angle), v * sin(angle), table) - float(point[2])
		if point[0] <= 90:
			climb += error * error
			torque += pow(Rotor.torque_factor(speed, v * cos(angle), table) - float(point[3]), 2.0)
			climbs += 1
		else:
			descent += error * error
	climb = sqrt(climb / float(climbs))
	torque = sqrt(torque / float(climbs))
	descent = sqrt(descent / float(NASA_POINTS.size() - climbs))
	_check("NASA three-blade, climb and edgewise flight: thrust within 3 % of static (rms)", climb < 0.03, "%.4f" % climb)
	_check("NASA three-blade, climb and edgewise flight: torque within 7 % of static (rms)", torque < 0.07, "%.4f" % torque)
	_check("NASA three-blade, descent: thrust within 6 % of static (rms)", descent < 0.06, "%.4f" % descent)


func _loader() -> void:
	var loaded: Dictionary = MD.load_file(DATA_PATH)
	_check("the candidate admits with its declared law", loaded.ok, str(loaded.errors))
	if not loaded.ok or loaded.data.rotor_law.law != MD.ROTOR_LAW_ADVANCE:
		return
	var prepared: Dictionary = MD.prepare(loaded.data, loaded.sha256).prepared
	_check("the prepared law carries exactly the six advance values", prepared.rotor_law.advance.size() == 6)
	var changes := [["zero_thrust_advance", 0.0], ["thrust_slope", 1.5], ["torque_curvature", -1.5], ["descent_loss", 0.9]]
	for change: Array in changes:
		var bad: Dictionary = loaded.data.duplicate(true)
		bad.rotor_law[change[0]].value = change[1]
		_check("%s = %s is refused" % change, not MD.load_document(bad).ok)
	var missing: Dictionary = loaded.data.duplicate(true)
	missing.rotor_law.erase("descent_loss")
	_check("a missing advance value is refused", not MD.load_document(missing).ok)
	var mixed: Dictionary = loaded.data.duplicate(true)
	mixed.rotor_law.law = MD.ROTOR_LAW
	_check("the static law refuses advance values", not MD.load_document(mixed).ok)
