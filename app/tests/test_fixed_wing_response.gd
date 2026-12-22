## FWU-03. Unpowered airframe response at the installation's reference mass.
## No shaft, wash, ground or live inventory. Compare accelerations at the same
## airspeed and angle before comparing pilots, trim schedules or powertrains.
extends SceneTree

const Data := preload("res://physics/aircraft_data.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Air := preload("res://physics/air_data.gd")
const Aero := preload("res://physics/aero.gd")
const Surfaces := preload("res://physics/control_surfaces.gd")
const Gear := preload("res://physics/retractable_gear.gd")
const RB := preload("res://physics/rigid_body.gd")
const M := preload("res://physics/math3d.gd")
const RHO := 1.225
const G := 9.80665
const SPEED := 20.0

var checks := 0
var failures := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	for entry: Dictionary in Catalog.airplane_flyable_entries():
		for battery: String in Catalog.BATTERY_MODES:
			if not Catalog.has_battery_mode(entry.id, battery):
				continue
			var label: String = entry.id + "/" + battery
			var loaded := Data.load_file(Catalog.data_for(entry.id, battery))
			_check(loaded.ok, label + " data")
			if loaded.ok:
				_response(label, loaded.model)
	_check(checks > 0, "catalog has fixed-wing installations")
	print("FWU-03 fixed-wing response: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _controls(model: Dictionary, roll: float, yaw: float) -> Dictionary:
	var command := {roll = roll, pitch = 0.0, yaw = yaw}
	return Surfaces.deflections_from_surfaces(Surfaces.surface_deflections_deg(command, model.controls.throw_deg))


func _response(label: String, model: Dictionary) -> void:
	# Level ground track to the east.
	# A 4° nose-up attitude gives 4° angle of attack to a horizontal airstream.
	var alpha := deg_to_rad(4.0)
	var q := M.q_from_euler(PI / 2.0, alpha, 0.0)
	var zero := M.v3(0, 0, 0)
	var v := M.v3(SPEED * cos(alpha), 0, SPEED * sin(alpha))
	var state := RB.make_state(M.v3(0, 0, -100), v, q, zero)
	var neutral := _controls(model, 0.0, 0.0)
	var air := Air.compute(state, zero, RHO)
	var loads := Aero.loads(state, air, neutral, model, RHO)
	var force := M.q_rotate(q, loads.slice(0, 3))
	_check(force[1] < 0.0 and force[2] < 0.0, label + " drag opposes eastward flight and lift points up")
	var inverse := RB.inertia_inverse(model.inertia)
	var derivative := RB.derivative(state, model.mass_kg, model.inertia, inverse,
		loads.slice(0, 3), loads.slice(3, 6), G)
	var acceleration := M.q_rotate(q, derivative.slice(RB.VEL, RB.VEL + 3))
	var balance := M.sub(M.scale(M.sub(acceleration, M.v3(0, 0, G)), model.mass_kg), force)
	_check(M.norm(balance) < 1e-9, label + " gravity and force balance in world axes")

	# Hold ground velocity. Doubling head-on relative speed must quadruple
	# aerodynamic loads, including moments, with no rotation or held wake.
	var headwind := Air.compute(state, M.v3(0, -SPEED, 0), RHO)
	var fast := Aero.loads(state, headwind, neutral, model, RHO)
	for i in 6:
		_check(absf(fast[i] - 4.0 * loads[i]) < 1e-9, label + " dynamic pressure component " + str(i))

	var right := Aero.loads(state, air, _controls(model, 0.25, 0.0), model, RHO)
	var delta_moment := M.sub(right.slice(3, 6), loads.slice(3, 6))
	var angular_acceleration := RB.derivative(state, model.mass_kg, model.inertia, inverse, zero, delta_moment, 0.0).slice(RB.RATE)
	_check(angular_acceleration[0] > 0.0 and M.norm(M.sub(RB.inertia_mul(model.inertia, angular_acceleration), delta_moment)) < 1e-10,
		label + " right roll accelerates the installed inertia tensor")
	var yaw := Aero.loads(state, air, _controls(model, 0.0, 0.25), model, RHO)
	if model.controls.get("layout", "") == "elevon":
		_check(yaw == loads, label + " no rudder authority")
	else:
		_check(yaw[5] > loads[5], label + " right rudder yaws right")

	var gear: Dictionary = model.get("landing_gear", {})
	var deployed := Gear.drag_loads(state, air.v_air, gear, 1.0, RHO)
	_check(Gear.drag_loads(state, air.v_air, gear, 0.0, RHO).is_empty(), label + " no stowed increment")
	if Gear.enabled(gear):
		var power := M.dot(deployed.slice(0, 3), v)
		_check(absf(power + air.qbar * gear.retraction.drag_area * SPEED) < 1e-9 and power < 0.0,
			label + " deployed gear extracts expected power")
	else:
		_check(deployed.is_empty(), label + " no retract drag on fixed or absent gear")
	print("%s at 20 m/s, 4 deg: drag/m %.4f m/s², lift/weight %.4f, 25%% roll acceleration %.4f rad/s²" %
		[label, -acceleration[1], -force[2] / (model.mass_kg * G), angular_acceleration[0]])
