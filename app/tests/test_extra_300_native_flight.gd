## Extra 300 EP: actual FlightSession native ownership, contact refinement, parity and ORFL replay.
## Pass --require-native on a qualified installation; an uninstalled library is otherwise a visible skip.
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Flight := preload("res://sim/flight_session.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const MacDomain := preload("res://sim/native_macos_domain.gd")
const Ground := preload("res://physics/ground_contact.gd")
const Field := preload("res://data/field_loader.gd")
const RB := preload("res://physics/rigid_body.gd")
const Log := preload("res://sim/flight_log.gd")
const Reader := preload("res://tools/flight_log_cli.gd")

const ID := "extra-300-electric"
const TICKS := 96
var checks := 0
var failures := 0
var output_dir := ""
var field: Dictionary = {}


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	output_dir = ProjectSettings.globalize_path("res://../tmp/extra-native-flight-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out-dir="):
			output_dir = argument.trim_prefix("--out-dir=")
	_run.call_deferred()


func check(label: String, passed: bool, detail := "") -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label, " ", detail)


func _run() -> void:
	var available := NativeStage.library_status()
	if OS.get_name() == "macOS" and not MacDomain.AIRCRAFT.has(ID):
		available = {"ok": false, "reason": "Extra 300 EP is outside the qualified macOS fleet"}
	if not available.get("ok", false):
		if "--require-native" in OS.get_cmdline_user_args():
			check("qualified native library available", false, str(available))
			_finish()
		else:
			print("EXTRA_NATIVE_SKIP: no qualified native library: ", available)
			quit(0)
		return
	check("native library is qualified", true, str(available))
	var loaded := Field.load_from()
	check("stock field loads", loaded.get("ok", false), str(loaded.get("errors", [])))
	check("output directory created", DirAccess.make_dir_recursive_absolute(output_dir) == OK, output_dir)
	if not loaded.get("ok", false) or failures > 0:
		_finish()
		return
	field = loaded.field
	for mode: String in ["ideal", "pack"]:
		for route: String in ["runway", "touchdown", "airborne"]:
			_run_pair(mode, route)
	_finish()


func _session(mode: String, route: String, backend: String) -> Node:
	var session := Flight.new()
	session.input_enabled = false
	session.crash_auto_restart = false
	check("select " + backend, session.setup_stage_backend(backend))
	session.setup(Catalog.data_for(ID, mode), ID)
	var field_ok: bool = session.is_flyable() and session.set_field(field)
	session.start_choice = Flight.START_AIRBORNE if route == "airborne" else Flight.START_RUNWAY
	if field_ok:
		session.reset()
	check("%s/%s %s starts" % [mode, route, backend], field_ok and session.is_flyable()
		and session.start_error.is_empty() and session.sim.tick == 0,
		str({start = session.start_error, backend = session.stage_backend_status()}))
	if route == "touchdown" and field_ok and session.is_flyable():
		# Controlled short drop from the accepted runway pose; this is a numerical
		# contact fixture, not a claimed pilot landing or physical qualification.
		var state: PackedFloat64Array = session.sim.state.duplicate()
		state[RB.POS + 2] -= 0.020
		state[RB.VEL + 2] = 0.20
		session.sim.state = state
		session.sim.previous = state.duplicate()
	return session


func _owns_native(session: Node) -> bool:
	return session.stage_backend_status().get("requested") == NativeStage.BACKEND_NATIVE \
		and session.stage_backend_identity().get("backend") == NativeStage.BACKEND_NATIVE \
		and session._native_stage != null and session._native_stage.owns_stage(session)


func _frame(session: Node) -> PackedByteArray:
	var sim: Node = session.sim
	return var_to_bytes([sim.tick, sim.state, sim.previous, sim.aux, sim.continuous,
		sim.inputs, sim.last_loads, sim.modes, sim.last_events, session.contact_events()])


func _inputs(session: Node, route: String, tick: int) -> void:
	var inputs: PackedFloat64Array = session.sim.inputs.duplicate()
	if route == "airborne":
		inputs[0] = 0.02 if tick < TICKS / 2 else -0.02
		inputs[1] = -0.01 if tick < TICKS / 2 else 0.01
		inputs[2] = 0.005
		inputs[3] = 0.45
	else:
		inputs[0] = 0.0
		inputs[1] = 0.0
		inputs[2] = 0.0
		inputs[3] = 0.0
	session.sim.inputs = inputs


func _run_pair(mode: String, route: String) -> void:
	var label := mode + "/" + route
	var reference := _session(mode, route, NativeStage.BACKEND_REFERENCE)
	var native := _session(mode, route, NativeStage.BACKEND_NATIVE)
	var ready: bool = reference.is_flyable() and native.is_flyable() and _owns_native(native) \
		and reference.stage_backend_identity().get("backend") == NativeStage.BACKEND_REFERENCE
	check(label + " owns the requested native stage", ready, str(native.stage_backend_status()))
	if not ready:
		reference.free()
		native.free()
		return
	check(label + " has four declared gear substeps", int(native.aircraft.model.landing_gear.substeps) == 4)
	check(label + " starts with identical state and contact events", _frame(native) == _frame(reference))
	var identity: Dictionary = native.stage_backend_identity()
	var output := output_dir.path_join(label.replace("/", "-") + ".orfl")
	var writer := Log.new(native)
	var started: bool = writer.start(output) == OK
	check(label + " starts a native recording", started, writer.failure)
	if not started:
		reference.free()
		native.free()
		return
	var kernel: Object = native._native_stage._native
	var before: Dictionary = kernel.tick_stats()
	var stage_before: Dictionary = native._native_stage.stage_stats()
	var ground_four := 0
	var pack_plan_four := 0
	var min_compression := INF
	var max_compression := -INF
	var completed := 0
	var mismatch := ""
	var was_clear := false
	var touched := false
	for tick in TICKS:
		_inputs(reference, route, tick)
		_inputs(native, route, tick)
		var compression: PackedFloat64Array = native.gear_compressions(native.sim.state)
		var peak := -INF
		for value: float in compression:
			peak = maxf(peak, value)
		min_compression = minf(min_compression, peak)
		max_compression = maxf(max_compression, peak)
		was_clear = was_clear or peak <= 0.0
		touched = touched or peak > 0.0
		var count: int = Ground.substeps(native.sim.state, native.current_landing_gear(), native.sim.dt(), native.ground_surfaces)
		if count == 4: ground_four += 1
		if mode == "pack":
			var combined: PackedFloat64Array = native.sim.state.duplicate()
			combined.append_array(native.sim.continuous)
			var plan: PackedInt64Array = native.native_electric_step_plan(combined, native.sim.dt())
			if plan.size() == 4 and plan[0] == 1 and plan[1] == 4 and plan[3] == 1:
				pack_plan_four += 1
		if not reference._session_after_input() or not native._session_after_input():
			mismatch = "session stopped before tick %d" % tick
			break
		reference.sim.step()
		native.sim.step()
		if not _owns_native(native) or native.sim.tick != tick + 1 or reference.sim.tick != tick + 1 \
				or not native.sim.fault_reason.is_empty() or not reference.sim.fault_reason.is_empty():
			mismatch = "backend/tick fault at %d: %s / %s" % [tick, native.sim.fault_reason, reference.sim.fault_reason]
			break
		if _frame(native) != _frame(reference):
			mismatch = "physical state or event snapshot diverged at tick %d" % (tick + 1)
			break
		completed += 1
	var stopped: bool = writer.stop() == OK
	var after: Dictionary = kernel.tick_stats()
	var stages: Dictionary = native._native_stage.stage_stats() if _owns_native(native) else {}
	var answered := int(after.get("answers", 0)) - int(before.get("answers", 0))
	var refined := int(after.get("substep_refined", 0)) - int(before.get("substep_refined", 0))
	var stage_calls := int(stages.get("stage_calls", 0)) - int(stage_before.get("stage_calls", 0))
	print("EXTRA_NATIVE_CASE ", JSON.stringify({mode = mode, route = route, backend = identity,
		ticks = completed, native_tick_answers = answered, ground_four = ground_four,
		native_refined = refined, pack_plan_four = pack_plan_four, stage_calls = stage_calls,
		clear_wheels = was_clear, touched = touched, peak_compression_m = max_compression}))
	check(label + " completes byte-exact physical and contact-event parity", completed == TICKS and mismatch.is_empty(), mismatch)
	check(label + " each tick was integrated by the native kernel", answered == TICKS and _owns_native(native), str(after))
	if route == "airborne":
		check(label + " stays outside ground refinement", ground_four == 0 and refined == 0, str({ground_four = ground_four, refined = refined}))
	else:
		check(label + " exercises four contact pieces", ground_four > 0 and stage_calls >= 12 * ground_four,
			str({ground_four = ground_four, stage_calls = stage_calls}))
		if mode == "pack":
			# Finite pack owns subdivision within its electric policy. The outer
			# tick deliberately reports one piece and does not increment refined.
			check(label + " finite-pack policy plans all four pieces", pack_plan_four == ground_four,
				str({plan_four = pack_plan_four, ground_four = ground_four, refined = refined}))
		else:
			check(label + " native selector reports refined ticks", refined == ground_four,
				str({ground_four = ground_four, refined = refined}))
	if route == "touchdown":
		check(label + " transitions from clear wheels to contact", was_clear and touched,
			str({min_compression = min_compression, max_compression = max_compression}))
	check(label + " recording closes", stopped, writer.failure)
	if stopped and completed == TICKS:
		_replay(output, label, identity)
	reference.free()
	native.free()


func _replay(path: String, label: String, identity: Dictionary) -> void:
	var inspected: Dictionary = Reader.inspect(path)
	check(label + " ORFL has a complete footer and all samples", inspected.get("ok", false)
		and inspected.get("complete", false) and inspected.get("rows", 0) == TICKS + 1,
		str(inspected.get("error", "")))
	if not inspected.get("ok", false) or not inspected.get("complete", false): return
	var recorded := Reader.recorded_stage_backend(inspected.header)
	check(label + " ORFL retains the exact native backend identity", recorded.get("ok", false)
		and recorded.get("identity", {}) == identity)
	var prepared: Dictionary = Reader.prepare_replay(inspected.header)
	check(label + " native ORFL replay prepares", prepared.get("ok", false), str(prepared.get("error", "")))
	if not prepared.get("ok", false): return
	var replay: Node = prepared.flight
	check(label + " replay retains the native backend and solver", _owns_native(replay)
		and replay.stage_backend_identity() == identity
		and not Reader.solver_changed(inspected.header.solver_sha256, Log.solver_identity(), identity, replay.stage_backend_identity()))
	var stream := FileAccess.open(path, FileAccess.READ)
	if stream == null:
		check(label + " replay stream opens", false)
		replay.free()
		return
	stream.seek(8)
	var header := Log.read_packet(stream)
	var observer := Log.new(replay)
	var first := true
	var rows := 0
	var error := "" if header.get("ok", false) else "invalid header packet"
	var footer := false
	while error.is_empty() and stream.get_position() < stream.get_length():
		var packet: Dictionary = Log.read_packet(stream)
		if not packet.get("ok", false):
			error = str(packet.get("error", "packet failure"))
			break
		var block: Dictionary = packet.value
		if block.kind == "footer":
			footer = true
			break
		for row: Dictionary in block.get("rows", []):
			if first:
				first = false
			else:
				for key: String in row.intervention:
					replay.sim.set(key, row.intervention[key].duplicate())
				replay.sim.inputs = row.inputs.duplicate()
				replay.sim.step()
			var disagreement: String = Reader.disagreement(row, observer._sample({}))
			if not disagreement.is_empty() or replay.sim.tick != row.tick or not _owns_native(replay):
				error = disagreement if not disagreement.is_empty() else "wrong tick or backend"
				break
			rows += 1
	stream.close()
	print("EXTRA_NATIVE_REPLAY ", JSON.stringify({route = label, samples = rows, footer = footer,
		backend = replay.stage_backend_identity(), error = error}))
	check(label + " replays every sample on the native backend", error.is_empty() and footer
		and rows == TICKS + 1 and replay.sim.fault_reason.is_empty(), str({rows = rows, error = error}))
	replay.free()


func _finish() -> void:
	print("EXTRA_NATIVE_%s: %d checks, %d failed; ORFL %s" % ["OK" if failures == 0 else "FAIL", checks, failures, output_dir])
	quit(1 if failures else 0)
