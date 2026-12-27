## SG-01/05/06. Run after build.py --install-app. A reference fallback fails this gate.
## Both FlightSessions use body-only RK4. Only the installed one may call the C++ evaluator.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Stage := preload("res://sim/native_stage.gd")
const Trainer := preload("res://vehicles/glider/glider_visual.gd")
const Thermal := preload("res://vehicles/glider/thermal.gd")

var failures := 0


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		printerr("FAIL ", message)
	return ok


func _run() -> void:
	for scenario: String in ["glide", "throw", "lift", "touchdown"]:
		var reference := _session(scenario, Stage.BACKEND_REFERENCE)
		var native := _session(scenario, Stage.BACKEND_NATIVE)
		if reference != null and native != null:
			_compare(scenario, reference, native)
		if reference != null: reference.free()
		if native != null: native.free()
	print("Installed glider failures=", failures)
	quit(1 if failures else 0)


func _session(scenario: String, backend: String) -> Flight:
	var flight := Flight.new()
	flight.soft_hull_contacts = true
	flight.crash_auto_restart = false
	flight.external_controller_selection = true
	if scenario == "throw": flight.start_choice = Flight.START_HAND_LAUNCH
	if not _check(flight.setup_stage_backend(backend), "select " + backend) or \
			(scenario == "lift" and not _check(flight.setup_weather(Thermal.weather()), "set thermal")):
		flight.free()
		return null
	flight.setup(Trainer.DATA_PATH, Trainer.ID)
	if scenario in ["lift", "touchdown"]:
		flight.set_start_altitude(Thermal.HEIGHT_M if scenario == "lift" else 0.6)
		if scenario == "lift" and not _check(flight.trim_at(Thermal.TRAINER_ENTRY_MPS, "glide").ok, "thermal entry"):
			flight.free()
			return null
		flight.reset()
	if not _check(flight.is_flyable() and flight.stage_backend_identity().backend == backend,
			scenario + " " + str(flight.stage_backend_status()) + flight.start_error):
		flight.free()
		return null
	flight.read_raw = func() -> Dictionary:
		var tick: int = flight.sim.tick
		var roll := 0.0
		if scenario != "touchdown" and tick < 48: roll = 0.35 if tick < 24 else -0.35
		return {roll = roll, pitch = 0.0, yaw = 0.0, throttle = 1.0}
	return flight


func _advance(flight: Flight) -> void:
	flight._physics_process(flight.sim.dt())
	flight.sim._physics_process(flight.sim.dt())


func _frame(flight: Flight) -> PackedByteArray:
	var sim := flight.sim
	return var_to_bytes([sim.checkpoint(), sim.last_events, flight.soft_contacts])


func _compare(scenario: String, reference: Flight, native: Flight) -> void:
	var kernel: Object = native._native_stage._native
	var identity := native.stage_backend_identity()
	if not _check(native.sim.model.loads == Callable(kernel, "body_loads") \
			and native.sim.model.rotor_momentum == Callable(kernel, "body_rotor") \
			and native.sim._native_integrator() == null, scenario + " body-only callbacks"): return
	var count := 480 if scenario == "touchdown" else 240
	var before: Dictionary = kernel.stage_stats()
	var pre_steps := native.native_pre_step_answers
	var touched := false
	var saved := {}
	var tape: Array[PackedFloat64Array] = []
	if not _check(_frame(reference) == _frame(native), scenario + " initial frame"): return
	for tick in count:
		_advance(reference)
		_advance(native)
		if not _check(reference.sim.tick == tick + 1 and native.sim.tick == tick + 1 \
				and native.sim.inputs[3] == 0.0 and native.sim.aux[0] == 0.0 \
				and _frame(reference) == _frame(native), "%s frame %d: %s / %s" % [
					scenario, tick + 1, reference.sim.fault_reason, native.sim.fault_reason]): return
		touched = touched or not native.soft_contacts.is_empty()
		if tick == count - 17: saved = native.checkpoint()
		if tick >= count - 16: tape.append(reference.sim.inputs.duplicate())
	var stats: Dictionary = kernel.stage_stats()
	_check(touched == (scenario == "touchdown") and native.crash.is_empty(), scenario + " contact")
	_check(stats.stage_calls - before.stage_calls == 4 * count and stats.context_calls - before.context_calls == count \
		and native.native_pre_step_answers - pre_steps == count and reference.native_pre_step_answers == 0,
		scenario + " four C++ loads and one sampled pre-step per tick " + str(stats))
	if not _check(saved.get("stage_backend") == identity and not reference.restore_checkpoint(saved) \
			and native.restore_checkpoint(saved) \
			and native.stage_backend_identity() == identity, scenario + " native checkpoint"): return
	# Restores hold live controls. Feed the recorded inputs directly, as flight log replay does.
	for inputs in tape:
		native.sim.inputs = inputs
		native.sim.step()
	_check(_frame(reference) == _frame(native), scenario + " exact continuation")
	print("Installed glider ", scenario, " ticks=", count, " reference RK4, native loads=",
		stats.stage_calls - before.stage_calls, " backend=", native.stage_backend_status())
