## VQ-04b-S01 / ONE-4d. Passive comparison fixture only. Run outside a game process.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Truck := preload("res://sim/ground_vehicle/session.gd")
const STIK := "jensen-das-ugly-stik-60"
const NEUTRAL := {steering = 0.0, brake = 0.0, throttle = 0.0, armed = true, reverse = false}
const PILOT := {roll = 0.17, pitch = -0.08, yaw = 0.11, throttle = 0.62}
const LATE := "shadow lab late telemetry refusal"
var failures := 0
var checks := 0


# Inject only after the real integrator returns, before the family's final decision.
class LateRefusal extends Truck:
	var refuse := false

	func _telemetry_for_model(state_value: PackedFloat64Array, model: Dictionary,
			road: Callable, controls: Dictionary) -> Dictionary:
		var actual := super._telemetry_for_model(state_value, model, road, controls)
		if refuse and _telemetry_is_valid(actual):
			return {ok = false, error = LATE}
		return actual


class Observer:
	var run := 1
	var branch := 1
	var operation := 0
	var input_id := 0
	var accepted_tick := 0
	var receipts: Array[Dictionary] = []
	var callbacks: Array[Dictionary] = []

	static func digest(value: Variant) -> String:
		var hash := HashingContext.new()
		hash.start(HashingContext.HASH_SHA256)
		hash.update(var_to_bytes(value))
		return hash.finish().hex_encode()

	func watch(sim: Node) -> void:
		sim.stepped.connect(func(tick: int, _time: float, state: PackedFloat64Array,
				loads: PackedFloat64Array, inputs: PackedFloat64Array, aux: PackedFloat64Array) -> void:
			callbacks.append({kind = "kernel", tick = tick, pose = digest(state),
				loads = digest(loads), inputs = digest(inputs), aux = digest(aux)}))

	# Only the driver's return boundary may advance the accepted sequence.
	func finish(sim: Node, kind: String, ok: bool, faulted: bool, input: Dictionary = {},
			committed_fault := false) -> void:
		if not input.is_empty():
			input_id += 1
		var before := accepted_tick
		var publish := false
		match kind:
			"initialize":
				publish = ok and operation == 0
			"reset":
				if ok:
					run += 1
					branch = 1
					publish = true
			"restore":
				if ok:
					branch += 1
					publish = true
			"intervention":
				publish = ok and sim.tick == before
			"step":
				publish = sim.tick == before + 1 and (ok or committed_fault)
		if publish:
			operation += 1
			accepted_tick = sim.tick
		receipts.append({kind = kind, returned = ok, faulted = faulted, published = publish,
			run = run, branch = branch, operation = operation, before = before, tick = accepted_tick,
			input_id = 0 if input.is_empty() else input_id, input = digest(input),
			pose = digest(sim.state), continuous = digest(sim.continuous), previous = digest(sim.previous),
			loads = digest(sim.last_loads),
			inputs = digest(sim.inputs), aux = digest(sim.aux), callbacks = callbacks})
		callbacks = []


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	return ok


func _fly(flight: Flight, observer: Observer, commands: Dictionary) -> bool:
	var owner: Node = flight.sim
	var transition := flight.last_transition()
	var before: int = owner.tick
	var staged := flight.prepare_external_tick(commands)
	var result := bool(staged.get("ok", false)) and flight.step_external_tick()
	var committed_fault: bool = not result and flight.sim == owner and flight.last_transition() == transition \
		and flight.sim.tick == before + 1 and not flight.sim.fault_reason.is_empty()
	observer.finish(flight.sim, "step", result, not flight.sim.fault_reason.is_empty(), commands, committed_fault)
	return result


func _airplane(observe: bool) -> Dictionary:
	var flight := Flight.new()
	flight.input_enabled = false
	if not _check(flight.setup_stage_backend("native"), "native selection"):
		flight.free()
		return {}
	flight.setup(str(Catalog.entry(STIK).data), STIK)
	var backend := flight.stage_backend_identity()
	if not _check(flight.is_flyable() and backend.get("backend") == "native" and
			flight.configure_external_driver(), "native installed Stik"):
		flight.free()
		return {}
	var observer := Observer.new()
	if observe:
		observer.watch(flight.sim)
	observer.finish(flight.sim, "initialize", true, false)
	var kernel: Object = flight._native_stage._native
	var answers: int = kernel.tick_stats().answers
	_check(_fly(flight, observer, PILOT) and flight.sim.tick == 1 and
		kernel.tick_stats().answers == answers + 1, "native Stik committed once")
	var saved := flight.checkpoint()
	var original := var_to_bytes(saved)
	flight.sim.set_paused(true)
	var refused := PILOT.duplicate()
	refused.roll = -0.6
	_check(not _fly(flight, observer, refused) and original == var_to_bytes(flight.checkpoint()) and
		kernel.tick_stats().answers == answers + 1, "held packet preserved checkpoint")
	flight.resume()
	_check(_fly(flight, observer, refused) and flight.sim.tick == 2, "second native step")
	var prior := var_to_bytes(flight.checkpoint())
	var damaged := saved.duplicate(true)
	damaged.format = "invalid"
	var origin := flight.last_transition()
	var restored := flight.restore_checkpoint(damaged)
	observer.finish(flight.sim, "restore", restored, false)
	_check(not restored and origin == flight.last_transition() and prior == var_to_bytes(flight.checkpoint()), "refused restore kept checkpoint")
	restored = flight.restore_checkpoint(saved)
	observer.finish(flight.sim, "restore", restored, false)
	_check(restored and origin != flight.last_transition() and flight.sim.tick == 1 and flight.sim.paused and
		flight.sim.state.to_byte_array() == saved.simulation.state.to_byte_array(), "paused rewind")
	flight.resume()
	_check(_fly(flight, observer, refused) and prior == var_to_bytes(flight.checkpoint()),
		"repeated command reproduces endpoint")
	# The family can return false after the kernel has irrevocably advanced.
	flight.sim.stepped.connect(func(_tick: int, _time: float, _state: PackedFloat64Array,
			_loads: PackedFloat64Array, _inputs: PackedFloat64Array, _aux: PackedFloat64Array) -> void:
		flight.sim._fail_safe("shadow lab committed fault"), CONNECT_ONE_SHOT)
	_check(not _fly(flight, observer, PILOT) and flight.sim.tick == 3 and
		flight.sim.fault_reason == "shadow lab committed fault", "committed fault preserved")
	_check(flight.stage_backend_identity() == backend, "same evaluator after restore")
	var prior_transition := flight.last_transition()
	flight.reset()
	var reset_ok: bool = flight.last_transition() != prior_transition and flight.sim.tick == 0 and flight.sim.fault_reason.is_empty()
	observer.finish(flight.sim, "reset", reset_ok, false)
	_check(reset_ok and flight.stage_backend_identity() == backend, "reset committed at tick zero")
	var rows := observer.receipts
	_check(rows.size() == 9 and rows[8].published and rows[8].run == 2 and rows[8].branch == 1 and not rows[2].published and not rows[4].published and
		rows[5].branch == 2 and rows[5].operation == 4 and rows[5].tick == 1 and
		rows[6].pose == rows[3].pose and rows[6].branch != rows[3].branch and
		rows[7].published and rows[7].faulted and rows[7].operation == 6, "Stik chronology")
	if observe:
		for i in [1, 3, 6, 7]:
			var row: Dictionary = rows[i]
			_check(row.callbacks.size() == 1 and _matches_kernel(row), "Stik accepted step %d" % i)
		_check(rows[8].callbacks.size() == 1 and _matches_kernel(rows[8]), "one tick-zero reset sample")
		for i in [0, 2, 4, 5]:
			_check(rows[i].callbacks.is_empty(), "no integrated step %d" % i)
	_check(rows[1].inputs != rows[3].inputs and rows[1].input != rows[3].input and
		rows[2].input == rows[3].input and rows[2].inputs == rows[1].inputs,
		"held input never became the accepted command")
	var report := {backend = backend, installation = flight.aircraft.input_identity.sha256, rows = rows}
	flight.free()
	return report


func _matches_kernel(row: Dictionary) -> bool:
	if row.callbacks.is_empty():
		return false
	var signal_row: Dictionary = row.callbacks.front()
	return signal_row.kind == "kernel" and row.published and signal_row.tick == row.tick and \
		signal_row.pose == row.pose and signal_row.loads == row.loads and \
		signal_row.inputs == row.inputs and signal_row.aux == row.aux


func _truck_snapshot(truck: Truck) -> PackedByteArray:
	return var_to_bytes([truck.sim.checkpoint(), truck.telemetry_snapshot(), truck.damage_snapshot(),
		truck.control_tape_snapshot(), truck.event_tape_snapshot(), truck.recovery_actions_snapshot(),
		truck._record_samples, truck.run_valid])


func _ground(observe: bool) -> Dictionary:
	var truck := LateRefusal.new()
	if not _check(truck.prepare_default() and truck.start_recording(), "truck prepared and recording"):
		truck.free()
		return {}
	var observer := Observer.new()
	_check(truck._prepared_backend_identity.get("backend") == "native", "truck evaluator")
	if observe:
		observer.watch(truck.sim)
		truck.tick_advanced.connect(func(tick: int, _time: float, state: PackedFloat64Array, _data: Dictionary) -> void:
			observer.callbacks.append({kind = "family", tick = tick, pose = Observer.digest(state)}))
		truck.event_added.connect(func(event: Dictionary) -> void:
			observer.callbacks.append({kind = event.type, tick = event.tick}))
		truck.recording_interrupted.connect(func(reason: String, count: int) -> void:
			observer.callbacks.append({kind = "interruption", reason = reason, count = count}))
		truck.faulted.connect(func(reason: String) -> void:
			observer.callbacks.append({kind = "fault", reason = reason}))
	observer.finish(truck.sim, "initialize", true, false)
	var ok := truck.tick_once(NEUTRAL)
	observer.finish(truck.sim, "step", ok, false, NEUTRAL)
	_check(ok and truck.tick == 0 and truck.resume(), "paused readiness without publication")
	var drive := NEUTRAL.duplicate()
	drive.throttle = 0.6
	ok = truck.tick_once(drive)
	observer.finish(truck.sim, "step", ok, false, drive)
	_check(ok and truck.tick == 1, "truck accepted")
	var combined: PackedFloat64Array = truck.sim.state.duplicate()
	combined.append_array(truck.sim.continuous)
	_check(combined.to_byte_array() == truck.state_snapshot().to_byte_array(), "truck state layout")
	ok = truck.manual_recovery()
	observer.finish(truck.sim, "intervention", ok, false)
	_check(ok and truck.tick == 1 and truck._recording_sample_count() == 3, "recovery at same tick")
	ok = truck.tick_once(NEUTRAL)
	observer.finish(truck.sim, "step", ok, false, NEUTRAL)
	_check(ok and truck.resume(), "ready after recovery")
	var prior := _truck_snapshot(truck)
	var log_events := truck._recording_events.duplicate(true)
	log_events.append({"type": "recording_interrupted", "tick": truck.tick,
		"time_s": truck.time_s(), "reason": LATE})
	truck.refuse = true
	ok = truck.tick_once(drive)
	observer.finish(truck.sim, "step", ok, not truck.fault_reason.is_empty(), drive)
	_check(log_events == truck._recording_events and not truck._recording_run_valid,
		"recording kept only the interruption")
	_check(not ok and truck.tick == 1 and truck.fault_reason == LATE and truck.is_paused() and
		not truck.recording and prior == _truck_snapshot(truck), "rollback includes dependent owners")
	var rows := observer.receipts
	_check(not rows[1].published and rows[2].operation == 2 and rows[3].published and
		rows[3].operation == 3 and not rows[4].published and not rows[5].published and
		rows[5].operation == 3 and rows[5].pose == rows[3].pose, "truck chronology")
	if observe:
		var accepted: Array = rows[2].callbacks
		var rejected: Array = rows[5].callbacks
		_check(rows[1].callbacks.is_empty() and rows[4].callbacks.is_empty(), "readiness has no callbacks")
		_check(_matches_kernel(rows[2]) and accepted.size() == 2 and accepted[1].kind == "family" and
			accepted[1].pose == Observer.digest(combined), "kernel then family")
		_check(rows[3].callbacks == [{kind = "manual_recovery", tick = 1}], "one recovery event")
		_check(rejected.size() == 3 and rejected[0].kind == "kernel" and rejected[0].tick == 2 and
			rejected[0].pose != rows[5].pose and rejected[1] == {kind = "interruption", reason = LATE, count = 3} and
			rejected[2] == {kind = "fault", reason = LATE}, "late rejection has no family event or sample")
	var report := {backend = truck._prepared_backend_identity, installation = truck.identities_snapshot(),
		recording = Observer.digest(truck._record_samples), rows = rows}
	truck.free()
	return report


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path() or DirAccess.dir_exists_absolute(args[0]):
		printerr("Pass a new absolute output directory")
		quit(1)
		return
	var report := {}
	for scenario in [_airplane, _ground]:
		var control: Dictionary = scenario.call(false)
		var observed: Dictionary = scenario.call(true)
		var comparable := observed.duplicate(true)
		for row: Dictionary in comparable.get("rows", []):
			row.callbacks.clear()
		_check(not control.is_empty() and var_to_bytes(control) == var_to_bytes(comparable),
			"passive callbacks preserve exact outcomes")
		report[str(scenario.get_method()).trim_prefix("_")] = observed
	if failures == 0 and DirAccess.make_dir_absolute(args[0]) == OK:
		var file := FileAccess.open(args[0].path_join("receipts.json"), FileAccess.WRITE)
		if _check(file != null, "open receipts"):
			file.store_string(JSON.stringify(report, "\t", true, true) + "\n")
			file.flush()
			_check(file.get_error() == OK, "write receipts")
			file.close()
	elif failures == 0:
		_check(false, "create output directory")
	print("SHADOW_SESSION checks=", checks, " failed=", failures)
	quit(1 if failures else 0)
