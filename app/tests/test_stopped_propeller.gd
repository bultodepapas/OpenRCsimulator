## FWU-44a: the opt-in drag of a stopped or barely turning propeller (NACA TR 464) and its admission.
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Propulsion := preload("res://physics/propulsion.gd")
const Dynamics := preload("res://physics/dynamics.gd")
const DATA := "res://data/aircraft/"
const ADOPTERS := ["stik_electric_6s", "extra_300_electric", "impulso_xl", "turbo_lumber_evolution", "guaro3d_twin_porter", "moonrunner_x99",
	"battery/stik_electric_6s_pack", "battery/extra_300_electric_pack", "battery/impulso_xl_pack", "battery/turbo_lumber_evolution_4s_pack",
	"battery/guaro3d_twin_porter_pack", "battery/moonrunner_x99_6s_pack"]
const SHAFT := "p51d_mustang_120"
const GLOW := "gp_extra_300s_60"
const RHO := 1.225

var _count := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _raw(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DATA + name + ".json"))


func _with(name: String, value: float) -> Dictionary:
	var raw := _raw(name)
	raw.propulsion.propeller.stopped_drag = {value = value, unit = "1", kind = "estimated", source = "test specimen"}
	return AD.validate_and_derive(raw)


func _state(u: float, rates := [0.0, 0.0, 0.0]) -> PackedFloat64Array:
	var state := PackedFloat64Array()
	state.resize(13)
	state[RB.ATT] = 1.0
	state[RB.VEL] = u
	for i in 3:
		state[RB.RATE + i] = rates[i]
	return state


func _law(name: String, prop: Dictionary) -> void:
	var D: float = prop.diameter
	var c: float = prop.stopped_drag
	var axis := Propulsion.axis(prop)
	var speed := 17.0
	var v := M.scale(axis, speed)
	var locked := -c * RHO * speed * speed * D * D
	_check(name + " stopped", absf(Propulsion.stopped_drag(v, 0.0, prop, RHO) / locked - 1.0) < 1e-12)
	_check(name + " grows with speed squared", absf(Propulsion.stopped_drag(M.scale(axis, 2.0 * speed), 0.0, prop, RHO) / locked - 4.0) < 1e-12)
	_check(name + " reverse flow keeps its law", Propulsion.stopped_drag(M.scale(axis, -speed), 0.0, prop, RHO) == 0.0
		and Propulsion.stopped_drag(PackedFloat64Array([0.0, 0.0, 0.0]), 0.0, prop, RHO) == 0.0)
	# From cruise to a stop at constant speed: untouched over the table, continuous past it, locked at the end.
	var last: float = prop.ct[-2]
	var untouched := true
	var jump := 0.0
	var below_table := true
	var least := INF
	var last_extra := 0.0
	var before := NAN
	for i in 6000:
		var J: float = 0.5 * last * pow(10.0, i / 1500.0)
		var rpm := 60.0 * speed / (J * D)
		if rpm < Propulsion.STOPPED_RPM:
			break
		var extra := Propulsion.stopped_drag(v, rpm, prop, RHO)
		var table: float = Propulsion.thrust_torque(v, rpm, prop, RHO)[0]
		if J <= last:
			untouched = untouched and extra == 0.0
		below_table = below_table and extra <= 1e-12
		jump = maxf(jump, absf(extra - last_extra)) # the table's own thrust is steep at low J; the added force must not jump
		last_extra = extra
		if J > 2.0 * last:
			least = minf(least, -(table + extra) / -locked)
		before = table + extra
	_check(name + " measured table untouched", untouched)
	_check(name + " only adds drag", below_table)
	_check(name + " continuous", jump < 0.01 * -locked, "largest step %f of locked %f" % [jump, locked])
	_check(name + " never below the locked drag", least > 1.0 - 1e-9, str(least))
	_check(name + " reaches the locked drag", absf(before / locked - 1.0) < 1e-6, "%f %f" % [before, locked])


func _dynamics(name: String, model: Dictionary) -> void:
	var plain: Dictionary = model.duplicate(true)
	plain.propulsion.erase("stopped_drag")
	var controls := {elevator = 0.0, aileron_right = 0.0, aileron_left = 0.0, rudder = 0.0}
	var state := _state(15.0, [0.2, -0.3, 0.1])
	var calm := PackedFloat64Array([0.0, 0.0, 0.0])
	for rpm: float in [0.0, 60.0, 6000.0]:
		var a: Dictionary = Dynamics.evaluate(state, plain, controls, rpm, RHO, calm, 9.81)
		var b: Dictionary = Dynamics.evaluate(state, model, controls, rpm, RHO, calm, 9.81)
		var hub := Propulsion.stage_air_velocity(state, b.air, model.propulsion)
		var force := Propulsion.stopped_drag(hub.velocity_body, rpm, model.propulsion, RHO)
		var f := M.scale(Propulsion.axis(model.propulsion), force)
		var r: PackedFloat64Array = model.propulsion.offset
		var m := M.cross(M.v3(-r[0], r[1], -r[2]), f)
		var error := 0.0
		for i in 3:
			error = maxf(error, absf(b.loads[i] - a.loads[i] - f[i]))
			error = maxf(error, absf(b.loads[3 + i] - a.loads[3 + i] - m[i]))
		_check("%s stage load at %d rpm" % [name, rpm], error < 1e-10, str(error))
		_check("%s stage effect at %d rpm" % [name, rpm], (force < 0.0) == (rpm < 1000.0), str(force))


func _init() -> void:
	for name: String in ADOPTERS:
		var loaded := AD.load_file(DATA + name + ".json")
		_check(name + " loads", loaded.ok, str(loaded.get("errors")))
		if not loaded.ok:
			continue
		_check(name + " declares the drag", loaded.model.propulsion.has("stopped_drag"))
		if loaded.model.propulsion.has("stopped_drag"):
			_law(name, loaded.model.propulsion)
			_dynamics(name, loaded.model)
	var shaft := _with(SHAFT, 0.03)
	_check("a shaft engine is admitted", shaft.ok and shaft.model.propulsion.get("stopped_drag") == 0.03, str(shaft.get("errors")))
	for value: float in [0.0, -0.03, 0.21]:
		_check("refuses %s" % value, not _with(ADOPTERS[0], value).ok)
	_check("a glow installation is refused", not _with(GLOW, 0.03).ok)
	var flat := _raw(ADOPTERS[0])
	flat.propulsion.propeller.stopped_drag = {value = 0.03, unit = "1", kind = "estimated", source = "test specimen"}
	var rows: Array = flat.propulsion.propeller.ct_table.value
	rows[-1][1] = rows[-2][1]
	var refused := AD.validate_and_derive(flat)
	_check("a flat continuation is refused", not refused.ok and "locked drag" in str(refused.get("errors")), str(refused.get("errors")))
	print("test_stopped_propeller: %d checks, %d failures" % [_count, _failures])
	quit(1 if _failures else 0)
