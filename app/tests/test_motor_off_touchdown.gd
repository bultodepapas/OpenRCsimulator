# A motor-off landing with the propeller stopped: the wheels' bump rolls the airframe, which would slip the stopped
# rotor backwards. That used to refuse the step and freeze the flight. STATE is a recorded Turbo Lumber landing.
extends SceneTree

const FlightSession := preload("res://sim/flight_session.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const RB := preload("res://physics/rigid_body.gd")

const ID := "turbo-lumber-evolution"
const STATE := [13.322134978203607, 2.8849711847051207, -0.25925692425511326, 9.472757676259208, 1.1856461641009635, 1.15473163221219, 0.35669080133930847, 0.07945631402879648, -0.017208236229309514, 0.9306783778549687, -1.0608209195481593, -0.062017177391927615, 0.5421185851632723]
const POWER := [0.0, 10943.053545109273, 9055.53583040345, 472.964159466276, 0.01859870338457219, 0.01859870338457219, 289.24142796044333, 16.358878778202772, 1.0, 0.0, 0.0, 4.0, 9.732780098530268, 9.815149438243946, 2.131962603556445]
const INPUTS := [-0.31214418890057033, 0.6700266700519867, -0.5378122293415728, 0.0]

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	print(("ok   " if ok else "FAIL ") + label + ("" if detail.is_empty() else "  " + detail))
	if not ok:
		_failures += 1


func _initialize() -> void:
	call_deferred("_run")


## Steps the landing until it settles, crashes or faults; returns the fault.
func _land(field: Dictionary, roll_rate: float, sink: float, recorded := false) -> Dictionary:
	var session := FlightSession.new()
	session.setup(Catalog.data_for(ID, "pack"), ID)
	root.add_child(session)
	session.input_enabled = false
	session.set_field(field)
	session.start_choice = FlightSession.START_RUNWAY
	session.reset()
	var state := PackedFloat64Array(STATE)
	if not recorded:
		state[RB.RATE] = roll_rate
		state[RB.VEL + 2] = sink
	session.sim.state = state
	session.sim.continuous = PackedFloat64Array(POWER)
	var inputs: PackedFloat64Array = session.sim.inputs
	for channel: int in INPUTS.size(): # an aircraft with flaps has a further input
		inputs[channel] = INPUTS[channel]
	session.sim.inputs = inputs
	var ticks := 0
	while ticks < 240 and session.crash.is_empty() and session.sim.fault_reason.is_empty():
		session.sim.step()
		session._physics_process(session.sim.dt())
		ticks += 1
	var out := {fault = session.sim.fault_reason, ticks = ticks}
	session.free()
	return out


func _airborne(data: String, field: Dictionary) -> FlightSession:
	var session := FlightSession.new()
	session.setup(data)
	root.add_child(session)
	session.input_enabled = false
	session.set_field(field)
	session.reset()
	return session


func _run() -> void:
	var field: Dictionary = FieldLoader.load_from().field
	var first := _land(field, 0.0, 0.0, true)
	_check("the recorded touchdown keeps simulating", first.fault.is_empty() and first.ticks > 1, str(first))
	for roll_rate: float in [-3.0, -1.0, 1.0, 3.0]:
		for sink: float in [0.3, 1.2]:
			var landing := _land(field, roll_rate, sink)
			_check("touchdown rolling %.0f rad/s, sinking %.1f m/s keeps simulating" % [roll_rate, sink],
				landing.fault.is_empty(), landing.fault)
	for data: String in [Catalog.data_for(ID), Catalog.data_for(ID, "pack"),
			"res://data/aircraft/synthetic_stik_electric_4s_battery.json"]:
		var old := _airborne(data, field)
		var law := old.electric_law()
		var saved: Dictionary = old.checkpoint()
		var copy := _airborne(data, field)
		_check("%s: a save restores" % law, copy.restore_checkpoint(saved))
		saved.electric_law = law.replace("-v2", "-v1")
		_check("%s: a save from before the held rotor is refused" % law, saved.electric_law != law and not copy.restore_checkpoint(saved))
		old.free()
		copy.free()
	print("Motor-off touchdown: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)
