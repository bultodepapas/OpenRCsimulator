## SG-15. Experimental pair tape. Only the checksum framing is shared with ORFL.
## Replay starts with a freshly prepared pair and recomputes the pilot and both
## bodies from tick zero. Recorded outputs are evidence, never restored state.
extends RefCounted

const Packet := preload("res://sim/orfl_packet.gd")
const FlightLog := preload("res://sim/flight_log.gd")
const Pair := preload("res://vehicles/glider/tow_pair.gd")
const Simulation := preload("res://sim/simulation.gd")
const MAGIC := "ORTW0001"
const DIRECTORY := "user://flight_logs"
const MAX_TICKS := 240 * 60 * 10
const MAX_BYTES := 128 * 1024 * 1024
const BLOCK_TICKS := 240

var recording := false
var failure := ""
var path := ""
var _file: FileAccess
var _chain := PackedByteArray()
var _rows: Array = []
var _tick := 0
var _sim_id := 0
var _generation := 0


static func _frame(sim: Simulation) -> PackedByteArray:
	# Includes the achieved pilot commands in aux. Compare the exact bytes,
	# including the sign of zero, without decoding any recorded frame.
	return var_to_bytes([sim.tick, sim.inputs, sim.state, sim.continuous, sim.aux,
		sim.modes, sim.last_loads, sim.last_events, sim.mass, sim.inertia, sim.gravity])


static func _header(pair: Pair) -> Dictionary:
	var sim := pair.sim
	var scripts := {}
	for script in ["tow_pair.gd", "tow_actor.gd", "tow_line.gd"]:
		var source: String = "res://vehicles/glider/" + script
		if FileAccess.file_exists(source):
			scripts[script] = FileAccess.get_sha256(source)
	if pair.native_line != null:
		for descriptor in GDExtensionManager.get_loaded_extensions():
			if descriptor.get_file() == "openrc_tow_line.gdextension":
				var binary := descriptor.get_base_dir().path_join("libopenrc_tow_line.so")
				scripts["line_binary"] = FileAccess.get_sha256(binary)
	return {kind = "openrc-tow-log v1", engine = Engine.get_version_info().string,
		solver = FlightLog.replay_identity("native" if pair.tug.native else "gdscript_reference", true),
		scripts = scripts, model = sim.model.identity,
		layout = sim.model.state_layout_identity, generation = pair.generation,
		dt = sim.dt(), initial_inputs = sim.inputs, initial = _frame(sim)}


static func _at_start(pair: Pair) -> bool:
	var sim := pair.sim
	return is_instance_valid(sim) and sim.tick == 0 and sim.fault_reason.is_empty() \
		and not sim.model.identity.is_empty() and not sim.modes.is_empty() \
		and sim.modes[Pair.Mode.GENERATION] == pair.generation \
		and sim.inputs.size() == 5 and sim.inputs[4] == pair.generation


func start(pair: Pair) -> bool:
	if recording: return false
	failure = ""
	path = ""
	var sim := pair.sim
	if not _at_start(pair):
		return _fail("Tow recording requires a prepared pair at tick zero.")
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIRECTORY)) != OK:
		return _fail("Cannot create the flight log directory.")
	path = DIRECTORY.path_join("tow-%d-%d-%d.ortow" % [int(Time.get_unix_time_from_system()),
		OS.get_process_id(), Time.get_ticks_usec()])
	if FileAccess.file_exists(path): return _fail("Tow log already exists.")
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null or not _file.store_buffer(MAGIC.to_ascii_buffer()):
		return _fail("Cannot open tow log for writing.")
	_chain.clear()
	_tick = 0
	_sim_id = sim.get_instance_id()
	_generation = pair.generation
	recording = _write(_header(pair))
	return recording


func observe(pair: Pair) -> bool:
	if not recording: return false
	var sim := pair.sim
	if not is_instance_valid(sim) or sim.get_instance_id() != _sim_id or pair.generation != _generation \
			or sim.tick != _tick + 1 or not sim.fault_reason.is_empty():
		return _fail("Missing or invalid accepted tow tick.")
	_tick = sim.tick
	_rows.append([sim.inputs.duplicate(), _frame(sim)])
	if _rows.size() == BLOCK_TICKS and not _flush(): return false
	# Reserve room for one final bounded block and the footer.
	if _tick >= MAX_TICKS or _file.get_position() >= MAX_BYTES - 2 * Packet.MAX_PACKET:
		return stop("limit")
	return true


func stop(reason := "stopped") -> bool:
	if not recording: return failure.is_empty()
	if not _flush() or not _write({kind = "footer", ticks = _tick, chain = _chain, reason = reason.left(160)}):
		return false
	_file.close()
	_file = null
	recording = false
	return true


func _write(packet: Dictionary) -> bool:
	var result := Packet.append_packet(_file, packet, _chain, MAX_BYTES)
	if not result.ok: return _fail(result.error)
	_chain = result.chain
	return true


func _flush() -> bool:
	if _rows.is_empty(): return true
	if not _write({kind = "block", rows = _rows}): return false
	_rows.clear()
	return true


func _fail(message: String) -> bool:
	failure = message
	recording = false
	_rows.clear()
	if _file != null:
		_file.close()
		_file = null
	return false


## Offline only. The caller owns and discards the replay pair, including on error.
func verify(pair: Pair, source: String) -> Dictionary:
	var sim := pair.sim
	if recording or not _at_start(pair):
		return {ok = false, error = "Replay requires an idle, freshly prepared pair."}
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES or file.get_buffer(MAGIC.length()) != MAGIC.to_ascii_buffer():
		return {ok = false, error = "Invalid tow log."}
	var packet := Packet.read_packet(file)
	if not packet.ok: return packet
	if packet.digest != Packet.sha256(var_to_bytes(_header(pair))):
		return {ok = false, error = "Different tow installation, solver or initial frame."}
	var chain := Packet.sha256(packet.digest)
	while file.get_position() < file.get_length():
		packet = Packet.read_packet(file)
		if not packet.ok: return packet
		var data: Dictionary = packet.value
		if not data.get("kind") is String: return {ok = false, error = "Missing tow packet type."}
		if data.kind == "footer":
			if not data.get("chain") is PackedByteArray or data.chain != chain \
					or not data.get("ticks") is int or data.ticks != sim.tick or file.get_position() != file.get_length() \
					or not data.get("reason") is String or data.reason.length() > 160:
				return {ok = false, error = "Invalid tow footer."}
			return {ok = true, error = "", ticks = sim.tick, reason = data.reason}
		if data.kind != "block" or not data.get("rows") is Array or data.rows.is_empty() \
				or data.rows.size() > BLOCK_TICKS or sim.tick + data.rows.size() > MAX_TICKS:
			return {ok = false, error = "Invalid tow block."}
		chain = Packet.sha256(chain + packet.digest)
		for row: Variant in data.rows:
			if not _valid_row(row, pair.generation):
				return {ok = false, error = "Invalid tow input at tick %d." % (sim.tick + 1)}
			var next := sim.tick + 1
			sim.inputs = row[0]
			sim.step()
			if sim.tick != next or not sim.fault_reason.is_empty() or _frame(sim) != row[1]:
				return {ok = false, error = "Tow replay diverged at tick %d." % next}
	return {ok = false, error = "Missing tow footer."}


static func _valid_row(row: Variant, generation: int) -> bool:
	if not row is Array or row.size() != 2 or not row[0] is PackedFloat64Array or not row[1] is PackedByteArray:
		return false
	var inputs: PackedFloat64Array = row[0]
	if inputs.size() != 5 or inputs[4] != generation: return false
	for i in 3:
		if not is_finite(inputs[i]) or absf(inputs[i]) > 1.0: return false
	return inputs[3] >= 0.0 and inputs[3] <= Pair.MAX_ID and floorf(inputs[3]) == inputs[3]
