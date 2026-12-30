## RCV: vertical drops from the supported suspension pose. Run with --refine for 480/960 Hz.
## Include moving hubs in the center of mass. The sprung body alone does not fall ballistically.
extends SceneTree

const Vehicle := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")

var checks := 0
var failures := 0
var require_native := false
var reference := false


func _flat(_north: float, _east: float) -> Dictionary:
	return {"height_m": 0.0, "normal_ned": PackedFloat64Array([0.0, 0.0, -1.0]),
		"mu": 0.85, "rolling": 0.025, "surface_id": "asphalt"}


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	require_native = "--require-native" in args
	reference = "--reference" in args
	if reference:
		_check(Vehicle.set_backend_override_for_tests(Vehicle.BACKEND_GDSCRIPT_REFERENCE), "select reference")
	for id: String in ["mt8-bisonte", "monster-car-2", "sendero-318"]:
		var loaded := Data.load_vehicle(id)
		_check(loaded.ok, id + " loads")
		if loaded.ok:
			for inverted: bool in [false, true]:
				for gap: float in [0.1, 0.3]:
					var rows: Array[Dictionary] = []
					for hz: int in ([240, 480, 960] if "--refine" in args else [240]):
						rows.append(_drop(id, loaded.model, gap, hz, inverted))
					if rows.size() == 3 and not rows.has({}):
						_compare(rows[0], rows[2])
						_compare(rows[1], rows[2])
	Vehicle.set_backend_override_for_tests("")
	print("RCV drop: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _compare(row: Dictionary, fine: Dictionary) -> void:
	var label := "%s inverted=%s %.2f m %d vs 960 Hz" % [row.id, row.inverted, row.gap_m, row.hz]
	for key: String in ["tire_tick", "hull_tick"]:
		if fine[key] > 0:
			_check(absi(row[key] * (960 / row.hz) - fine[key]) <= 960 / row.hz, label + " " + key)
	if not row.inverted:
		_check(absf(row.peak_tire_weight - fine.peak_tire_weight) < 0.03 * fine.peak_tire_weight, label + " load")
	_check(absf(row.down_m - fine.down_m) < 0.005, label + " chassis height after 0.5 s")
	_check(absf(row.rebound_mps - fine.rebound_mps) < 0.05, label + " rebound")


func _center_of_mass_down(x: PackedFloat64Array, model: Dictionary) -> float:
	var q := RB._att(x)
	var arm: float = model.arm_length_m
	var offset := 0.0
	for i in Vehicle.CORNER_COUNT:
		var travel := x[Vehicle.TRAVEL + i]
		var y: float = model.corner_y_m[i]
		var hub := M.v3(model.corner_x_m[i], y + signf(y) * (sqrt(arm * arm - travel * travel) - arm),
			model.cg_height_above_chassis_datum_m + model.wheel_center_rest_below_chassis_datum_m - travel)
		offset += M.q_rotate(q, hub)[2]
	return x[2] + offset * model.unsprung_mass_kg / (model.sprung_mass_kg + Vehicle.CORNER_COUNT * model.unsprung_mass_kg)


func _drop(id: String, model: Dictionary, gap: float, hz: int, inverted: bool) -> Dictionary:
	var label := "%s %s %.2f m %d Hz" % [id, "roof" if inverted else "tires", gap, hz]
	# Compared with exact free fall. test_rcv_air_drag.gd covers the air.
	model = model.duplicate(true)
	model.erase("drag_area_m2")
	var start := Vehicle.initialize(model, _flat)
	_check(start.ok, label + " flat start")
	if not start.ok:
		return {}
	var x: PackedFloat64Array = start.state
	var mass: float = model.sprung_mass_kg + Vehicle.CORNER_COUNT * model.unsprung_mass_kg
	var weight: float = mass * model.gravity_m_per_s2
	if inverted:
		# Half-turn about x. Each sphere now extends down by its radius minus body z.
		x[RB.ATT] = 0.0
		x[RB.ATT + 1] = 1.0
		var reach := -INF
		for i in model.hull_probe_radii_m.size():
			reach = maxf(reach, model.hull_probe_radii_m[i] - model.hull_probe_centers_frd_m[3 * i + 2])
		x[RB.POS + 2] = -reach - gap
	else:
		var tire_sag: float = weight / (Vehicle.CORNER_COUNT * model.tire_stiffness_n_per_m)
		x[RB.POS + 2] -= gap + tire_sag
	var initial := Vehicle.telemetry(x, model, _flat)
	if not initial.ok or not initial.airborne or not is_finite(initial.total_energy_j):
		_check(false, label + " invalid initial state")
		return {}
	var down := _center_of_mass_down(x, model)
	var first_hull := -1
	var first_tire := -1
	var peak_tire_load := 0.0
	var rebound := 0.0
	var worst := 0.0
	var energy: float = initial.total_energy_j
	var largest_gain := 0.0
	var peak := energy
	var native_before := Vehicle.native_body_steps
	var dt := 1.0 / hz
	var steps := roundi(0.5 * hz)
	for tick in range(1, steps + 1):
		x = Vehicle.step(x, model, Vehicle.DEFAULT_CONTROLS, dt, _flat)
		var t := Vehicle.telemetry(x, model, _flat)
		if not t.ok or not is_finite(t.total_energy_j):
			_check(false, label + " invalid step " + str(tick))
			return {}
		if t.hull_in_contact.has(1) and first_hull < 0:
			first_hull = tick
		if t.wheel_in_contact.has(1) and first_tire < 0:
			first_tire = tick
		var wheel_load := 0.0
		for force: float in t.wheel_load_n:
			wheel_load += force
		peak_tire_load = maxf(peak_tire_load, wheel_load)
		var velocity := M.q_rotate(RB._att(x), RB._slice3(x, RB.VEL))
		rebound = maxf(rebound, -velocity[2])
		if first_hull < 0 and first_tire < 0:
			var time := tick * dt
			worst = maxf(worst, absf(_center_of_mass_down(x, model) - down - 0.5 * model.gravity_m_per_s2 * time * time))
		largest_gain = maxf(largest_gain, t.total_energy_j - energy)
		energy = t.total_energy_j
		peak = maxf(peak, energy)
	var native_steps := Vehicle.native_body_steps - native_before
	if require_native:
		_check(native_steps == steps, label + " all steps native")
	if reference:
		_check(native_steps == 0, label + " all steps reference")
	var row := {id=id, mass_kg=mass, gap_m=gap, hz=hz, inverted=inverted, hull_tick=first_hull,
		tire_tick=first_tire, peak_tire_weight=peak_tire_load / weight, rebound_mps=rebound,
		error_m=worst, initial_j=initial.total_energy_j, peak_j=peak, gain_j=largest_gain,
		final_j=energy, down_m=x[RB.POS + 2], native_steps=native_steps}
	print("RCV_DROP ", JSON.stringify(row, "", true, true))
	if inverted:
		_check(first_hull > 1 and first_tire < 0, label + " hull impact without tire support")
	else:
		_check(first_tire > 1 and peak_tire_load > weight, label + " tires absorb the landing")
		# A heavy upright landing can bottom the chassis after the tires touch.
		var bottoms := id == "monster-car-2" and gap == 0.3
		_check(first_hull > first_tire if bottoms else first_hull < 0, label + " chassis contact order")
	_check(worst < 1.0e-6, label + " airborne center of mass follows gravity")
	_check(largest_gain <= 1.0e-6 and peak <= initial.total_energy_j + 1.0e-6 and energy < initial.total_energy_j,
		label + " unpowered landing dissipates energy")
	return row
