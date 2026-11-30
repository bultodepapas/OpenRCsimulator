## GTP-03: short reference/native trajectory and native ORFL replay checks.
## --require-native fails if unavailable; --out-dir=<absolute scratch path> retains six logs.
## This is software parity evidence, not a complete flight or physical validation.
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

const ID := "guaro3d-twin-porter"
const TICKS := 96
var checks := 0
var failures := 0
var output_dir := ""
var field: Dictionary = {}


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	output_dir = _default_output_dir()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out-dir="):
			output_dir = argument.trim_prefix("--out-dir=")
	_run.call_deferred()


func _default_output_dir() -> String:
	var base := ""
	if OS.get_name() == "Windows":
		# The owner's workstation keeps scratch off C:. Hosted Windows agents
		# without a second drive use their configured temporary directory.
		for drive: String in ["F:/", "U:/", "D:/"]:
			if DirAccess.dir_exists_absolute(drive):
				base = drive.path_join("OpenRC/scratch")
				break
		if base.is_empty(): base = OS.get_environment("TEMP")
	else:
		base = OS.get_environment("TMPDIR")
		if base.is_empty(): base = "/tmp"
	if base.is_empty(): return ""
	return base.path_join("gtp-native-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])


func check(label: String, passed: bool, detail := "") -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label, " ", detail)


func _run() -> void:
	var available := NativeStage.library_status()
	if OS.get_name() == "macOS" and not MacDomain.AIRCRAFT.has(ID):
		available = {"ok": false, "reason": "Twin Porter is outside the qualified macOS fleet"}
	if not available.get("ok", false):
		if "--require-native" in OS.get_cmdline_user_args():
			check("qualified native library and aircraft domain available", false, str(available))
			_finish()
		else:
			print("GTP_NATIVE_SKIP: no qualified native route: ", available)
			quit(0)
		return
	check("native library is qualified", true, str(available))
	var loaded := Field.load_from()
	check("stock field loads", loaded.get("ok", false), str(loaded.get("errors", [])))
	var output_ok: bool = not output_dir.is_empty() and output_dir.is_absolute_path() \
		and DirAccess.make_dir_recursive_absolute(output_dir) == OK
	check("absolute output directory created", output_ok, output_dir)
	if not loaded.get("ok", false) or not output_ok:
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
	var ready: bool = field_ok and session.is_flyable() and session.start_error.is_empty() \
		and session.sim != null and session.sim.tick == 0
	check("%s/%s %s starts" % [mode, route, backend], ready,
		str({start = session.start_error, backend = session.stage_backend_status()}))
	if route == "touchdown" and ready:
		# Lift the accepted runway pose by 20 mm and give it a small downward
		# velocity. This is a controlled contact transition, not a pilot landing.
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
	var ready: bool = reference.is_flyable() and native.is_flyable() \
		and reference.start_error.is_empty() and native.start_error.is_empty() \
		and reference.sim != null and native.sim != null and reference.sim.tick == 0 and native.sim.tick == 0 \
		and _owns_native(native) and reference.stage_backend_identity().get("backend") == NativeStage.BACKEND_REFERENCE
	check(label + " owns the requested native stage", ready, str(native.stage_backend_status()))
	if not ready:
		reference.free()
		native.free()
		return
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
	var completed := 0
	var mismatch := ""
	var was_clear := false
	var touched := false
	var ground_refined := 0
	for tick in TICKS:
		_inputs(reference, route, tick)
		_inputs(native, route, tick)
		var compression: PackedFloat64Array = native.gear_compressions(native.sim.state)
		var peak := -INF
		for value: float in compression:
			peak = maxf(peak, value)
		was_clear = was_clear or peak <= 0.0
		touched = touched or peak > 0.0
		if Ground.substeps(native.sim.state, native.current_landing_gear(), native.sim.dt(), native.ground_surfaces) > 1:
			ground_refined += 1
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
	var answered := int(after.get("answers", 0)) - int(before.get("answers", 0))
	print("GTP_NATIVE_CASE ", JSON.stringify({mode = mode, route = route, backend = identity,
		ticks = completed, native_tick_answers = answered, ground_refined = ground_refined,
		clear_wheels = was_clear, touched = touched, mismatch = mismatch}))
	check(label + " completes byte-exact state and contact-event parity", completed == TICKS and mismatch.is_empty(), mismatch)
	check(label + " every tick was integrated by the native kernel", answered == TICKS and _owns_native(native), str(after))
	if route == "airborne":
		check(label + " stays outside ground refinement", ground_refined == 0, str(ground_refined))
	else:
		check(label + " exercises the ground refinement path", ground_refined > 0, str(ground_refined))
	if route == "touchdown":
		check(label + " transitions from clear wheels to contact", was_clear and touched)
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
	print("GTP_NATIVE_REPLAY ", JSON.stringify({route = label, samples = rows, footer = footer,
		backend = replay.stage_backend_identity(), error = error}))
	check(label + " replays every sample on the native backend", error.is_empty() and footer
		and rows == TICKS + 1 and replay.sim.fault_reason.is_empty(), str({rows = rows, error = error}))
	replay.free()


func _finish() -> void:
	print("GTP_NATIVE_%s: %d checks, %d failed; ORFL %s" % ["OK" if failures == 0 else "FAIL", checks, failures, output_dir])
	quit(1 if failures else 0)
