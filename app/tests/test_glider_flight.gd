## SG-01/03. Unpowered session admission, descending equilibrium and exact continuation.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Log := preload("res://sim/flight_log.gd")
const Reader := preload("res://tools/flight_log_cli.gd")
const Trace := preload("res://sim/trace.gd")
const TRAINER := "res://tests/fixtures/glider_trainer.json"
var failures := 0


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var flight := Flight.new()
	flight.input_enabled = false
	flight.soft_hull_contacts = true
	flight.trim_throttle = 0.5
	flight.setup(TRAINER, "glider_trainer")
	check(flight.is_flyable(), "glide start " + flight.pause_reason + flight.start_error)
	if flight.is_flyable():
		var staged := Flight.new()
		staged.soft_hull_contacts = true
		staged.input_enabled = false
		var done: bool = await staged.setup_staged(TRAINER, "glider_trainer", flight.aircraft, process_frame, Callable())
		check(done and staged.is_flyable() and staged.sim.state == flight.sim.state and staged.trims == flight.trims, "staged start")
		staged.free()
		_glide(flight)
		_refit(flight)
	flight.free()
	print("Glider flight failures: ", failures)
	quit(1 if failures else 0)


func _glide(flight: Node) -> void:
	var sim: Node = flight.sim
	var start: Dictionary = flight.start
	print("trim speed=", start.V, " gamma=", start.gamma, " alpha=", start.alpha, " residual=", start.residual)
	check(start.mode == "glide" and start.gamma < 0 and start.V == flight.aircraft.model.glide_speed, "signed trim at authored speed")
	check(not flight.cruise_trim_active() and not flight.engine_running and sim.inputs[3] == 0.0, "no power")
	check(sim.continuous.is_empty() and sim.model.events.is_empty(), "no rotor state or event")
	var observed: Dictionary = flight.propulsion_observation()
	check(observed.ok and observed.kind == "absent" and not observed.has("actual_rpm") and not observed.has("installation_id"), "explicit absence")
	var initial: Dictionary = flight.checkpoint()
	check(not initial.is_empty(), "initial checkpoint")
	if initial.is_empty(): return
	for key in ["inputs", "aux", "modes"]:
		var bad: Dictionary = initial.duplicate(true)
		bad.simulation[key][3 if key == "inputs" else 0] = 1
		check(not flight.restore_checkpoint(bad) and sim.tick == 0 and not flight.engine_running, "reject corrupt " + key)
	for tick in 240:
		sim.step()
		if not sim.fault_reason.is_empty(): break
	print("after ", sim.tick, " ticks down=", sim.state[2], " fault=", sim.fault_reason)
	check(sim.tick == 240 and absf(sim.state[2] - start.state[2] + start.V * sin(start.gamma)) < 0.001, "one second of trimmed sink")
	var expected: PackedByteArray = sim.state.to_byte_array()
	check(flight.restore_checkpoint(initial), "restore")
	for tick in 240:
		sim.step()
		if not sim.fault_reason.is_empty(): break
	check(sim.state.to_byte_array() == expected, "repeatable glide")
	flight.reset()
	check(sim.tick == 0 and sim.state == initial.simulation.state and not flight.engine_running, "reset to trim")
	_record(flight)
	flight.reset()
	flight.set_start_altitude(0.6)
	flight.reset()
	var touched := false
	for tick in 480:
		sim.step()
		if not sim.fault_reason.is_empty() or not flight.crash.is_empty(): break
		if not flight.soft_contacts.is_empty():
			var observation: Dictionary = flight.hull_support_observation()
			if observation.available and observation.facts.intended_support:
				touched = true
	print("low pass down=", sim.state[2], " tick=", sim.tick, " fault=", sim.fault_reason, " crash=", flight.crash)
	check(touched and sim.tick == 480 and sim.fault_reason.is_empty() and flight.crash.is_empty(), "soft belly contact")


func _record(flight: Node) -> void:
	var path := "user://test-glide-%d.orfl" % Time.get_ticks_usec()
	var log := Log.new(flight)
	check(log.start(path) == OK, "log " + log.failure)
	if not log.recording: return
	var trace := Trace.new()
	trace.meta = flight.trace_meta()
	var sim: Node = flight.sim
	trace.record(0, 0.0, sim.state, sim.last_loads, sim.inputs, sim.aux, sim.continuous)
	check(trace.row_count() == 1 and trace.columns().has("reserved_zero") and not trace.columns().has("engine_rpm"), "trace roles")
	for tick in 32:
		sim.inputs[0] = 0.1 if tick < 16 else -0.1
		sim.step()
	check(log.stop() == OK, "close recording")
	var read := Reader.inspect(path)
	check(read.ok, "inspect " + str(read.get("error")))
	if not read.ok: return
	var columns := Reader.columns(read.header.layout, read.header.metadata)
	check(columns.has("cmd_reserved_zero") and not columns.has("engine_rpm"), "CSV roles")
	var legacy: Dictionary = read.header.metadata.duplicate(true)
	legacy.erase("input_layout")
	check(not Reader.input_names(read.header.layout, legacy).ok, "reject ambiguous 4-channel tape")
	var replay := Reader.prepare_replay(read.header)
	check(replay.ok, "prepare replay " + str(replay.get("error")))
	if not replay.ok: return
	var stream := FileAccess.open(path, FileAccess.READ)
	stream.seek(Log.MAGIC.length())
	Log.read_packet(stream)
	var observer := Log.new(replay.flight)
	while stream.get_position() < stream.get_length():
		var block: Dictionary = Log.read_packet(stream).value
		if block.kind == "footer": break
		for row: Dictionary in block.rows:
			if row.tick == 0:
				row.inputs[3] = 1.0
				check(not Reader.validate_row(row, read.header.layout, 0, true).is_empty(), "reject recorded drive demand")
				continue
			replay.flight.sim.inputs = row.inputs.duplicate()
			replay.flight.sim.step()
			check(Reader.disagreement(row, observer._sample({})).is_empty(), "exact replay tick " + str(row.tick))
	check(replay.flight.sim.tick == sim.tick, "all recorded ticks consumed")
	stream.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	replay.flight.free()


func _refit(flight: Node) -> void:
	var powered := Flight.new()
	powered.input_enabled = false
	powered.soft_hull_contacts = true
	powered.setup()
	var forged: Dictionary = flight.aircraft.duplicate(true)
	forged.model.propulsion.id = "forged"
	var before: Dictionary = powered.checkpoint()
	check(not powered._apply(forged) and powered.checkpoint() == before, "failed glider refit leaves powered state")
	forged = powered.aircraft.duplicate(true)
	forged.model.mass_kg = -1.0
	before = flight.checkpoint()
	check(not flight._apply(forged) and flight.checkpoint() == before, "failed powered refit leaves glider state")
	check(not flight.trim_at(10.0, "level").ok, "reject level trim")
	check(powered.trim_at(15.0, "glide").ok, "powered airplane can glide")
	powered.reset()
	check(not powered.is_unpowered() and not powered.engine_running and powered.propulsion_observation().has("actual_rpm"), "stopped engine still installed")
	powered.start_choice = Flight.START_HALF_POWER
	check(not powered._apply(flight.aircraft), "reject half-power request")
	powered.free()
