extends SceneTree
## BG-14: a gasoline shaft that coasts to a stop never leaves the shaft's domain. A tick near the stop is split into
## pieces; each piece may start just above the cutoff speed, so none may drop by more than that speed. The Big Gasser
## is started at many rotor speeds near the stop, still and at spin rates, on the reference and the native backend.
## The native half skips (passes) when no verified native library is installed for this platform.

const Flight := preload("res://sim/flight_session.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const RB := preload("res://physics/rigid_body.gd")

const ID := "big-gasser-123"
const TICKS := 6
## Body rates (rad/s) of the starts: still, and both senses of a spin.
const RATES := [[0.0, 0.0, 0.0], [3.5, 0.6, 2.2], [-3.5, 0.6, -2.2]]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _run() -> void:
	for backend: String in [NativeStage.BACKEND_REFERENCE, NativeStage.BACKEND_NATIVE]:
		_case(backend)
	print("shaft rundown substeps: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _case(backend: String) -> void:
	var flight: Node = Flight.new()
	flight.input_enabled = false
	flight.crash_auto_restart = false
	flight.setup_stage_backend(backend)
	flight.setup("res://data/aircraft/big_gasser_123.json", ID)
	root.add_child(flight)
	flight.set_process(false)
	flight.set_physics_process(false)
	if flight.stage_backend_identity().backend != backend:
		print("SHAFT_RUNDOWN_SKIP %s: %s" % [backend, str(flight.stage_backend_status())])
		flight.free()
		return
	flight.engine_running = false
	var rotor: int = flight._rotor_index()
	var start: PackedFloat64Array = flight.sim.state.duplicate()
	var aux: PackedFloat64Array = flight.sim.aux.duplicate()
	var split := 0
	for rates: Array in RATES:
		var faults := PackedStringArray()
		for i: int in 125:
			var rpm := 1.02 + 0.04 * i
			var body: PackedFloat64Array = start.duplicate()
			for k: int in 3:
				body[RB.VEL + k] = body[RB.VEL + k] * 0.7
				body[RB.RATE + k] = rates[k]
			flight.sim.aux = aux.duplicate()
			flight.sim.aux[0] = rpm
			flight.sim.continuous[rotor] = rpm
			if not flight.sim.reset(body):
				faults.append("%.2f rpm: reset refused" % rpm)
				continue
			split += int(flight._substeps_joint(body, flight.sim.continuous, flight.sim.time(), {}) > 1)
			for tick: int in TICKS:
				flight.sim.step()
			if not flight.sim.fault_reason.is_empty():
				faults.append("%.2f rpm: %s" % [rpm, flight.sim.fault_reason])
		_check("%s stops cleanly at body rates %s" % [backend, str(rates)], faults.is_empty(),
			"%d of 125; %s" % [faults.size(), faults[0] if not faults.is_empty() else ""])
	_check(backend + " starts near the stop are split", split > 0, str(split))
	flight.free()


func _check(label: String, ok: bool, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s [%s]" % [label, detail])
