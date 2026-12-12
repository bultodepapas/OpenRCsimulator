## ONE-1c: exercise real short writes through the three production recorders.
## Launched by tools/flight_log/check_packet_writes.py with a child-only Linux file size limit.
extends SceneTree

const FixedFlight := preload("res://sim/flight_session.gd")
const FixedLog := preload("res://sim/flight_log.gd")
const FixedReader := preload("res://tools/flight_log_cli.gd")
const Airship := preload("res://sim/airship/session.gd")
const AirshipLog := preload("res://sim/airship/flight_log.gd")
const Quad := preload("res://sim/multirotor/session.gd")
const QuadLog := preload("res://sim/multirotor/flight_log.gd")
const FILE_LIMIT := 65538
const DISK_ERROR := "Flight log disk write failed; file is incomplete."
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["control", "limited", "magic", "initial-row"]:
		quit(2)
		return
	var mode := args[0]
	for family: String in ["airplane", "blimp", "quad"]:
		if mode == "initial-row" and family != "airplane":
			continue
		var session: Node
		var recorder: RefCounted
		match family:
			"airplane":
				session = FixedFlight.new()
				session.input_enabled = false
				session.setup("res://data/aircraft/turbo_lumber_evolution.json")
				recorder = FixedLog.new(session)
			"blimp":
				session = Airship.new()
				_check(session.prepare({}, {}), "prepare blimp")
				recorder = AirshipLog.new(session)
			"quad":
				session = Quad.new()
				_check(session.prepare({}, {}), "prepare quad")
				recorder = QuadLog.new(session)
		if mode in ["magic", "initial-row"]:
			var path := args[1].path_join("%s-%s.orfl" % [mode, family])
			_check(_start(recorder, family, path) == ERR_FILE_CANT_WRITE, path + " refuses start")
			_check(not recorder.recording and recorder._file == null and recorder.get_incoming_connections().is_empty(),
				path + " closes and disconnects")
			_check(recorder.failure == DISK_ERROR and recorder.note == DISK_ERROR, path + " retains disk error")
			_check(not _inspect(family, path).get("complete", false), path + " incomplete recording")
		else:
			# Bytes available in the next frame. Force a short length, digest, buffered payload and large payload.
			for remaining: int in [2, 18, 38, 8194]:
				var path := args[1].path_join("%s-%s-%d.orfl" % [mode, family, remaining])
				_exercise(recorder, family, path, remaining, mode == "limited")
		session.free()
	print("ORFL write probe %s: %d failures" % [mode, failures])
	quit(1 if failures else 0)


func _start(recorder: RefCounted, family: String, path: String) -> Error:
	return recorder.start(path) if family == "airplane" else recorder.start({}, path)


func _inspect(family: String, path: String) -> Dictionary:
	match family:
		"airplane": return FixedReader.inspect(path, true)
		"blimp": return AirshipLog.inspect(path)
	return QuadLog.inspect(path)


## Each family accepts this marker-only block. An ignored padding field positions the following frame at the cut.
func _block(family: String, label: String) -> Dictionary:
	var block := {kind = "block", events = [{tick = 0, kind = "marker", detail = label}], padding = PackedByteArray()}
	match family:
		"airplane":
			block.rows = []
		"blimp", "quad":
			block.ticks = PackedInt64Array()
			block.states = PackedFloat64Array()
			block.continuous = PackedFloat64Array()
			if family == "blimp":
				block.sticks = PackedFloat64Array()
			else:
				block.pilot = PackedFloat64Array()
				block.aux = PackedFloat64Array()
				block.modes = PackedInt64Array()
	return block


func _exercise(recorder: RefCounted, family: String, path: String, remaining: int, limited: bool) -> void:
	if not _check(_start(recorder, family, path) == OK, path + " starts"): return
	var file: FileAccess = recorder._file
	var prefix := _block(family, "intact")
	var start := FILE_LIMIT - remaining
	var padding := start - file.get_position() - 36 - var_to_bytes(prefix).size()
	if not _check(padding >= 0 and padding % 4 == 0, path + " available padding"):
		recorder.stop()
		return
	prefix.padding.resize(padding)
	if not _check(recorder._write_packet(prefix) and file.get_position() == start, path + " valid prefix"):
		recorder.stop()
		return
	var chain: PackedByteArray = recorder._chain.duplicate()
	var subscriptions := recorder.get_incoming_connections().size()
	var block := _block(family, "second")
	if remaining > 4096: block.padding.resize(32768)
	var payload := var_to_bytes(block)
	var frame := PackedByteArray()
	frame.resize(4)
	frame.encode_u32(0, payload.size())
	frame.append_array(FixedLog.sha256(payload))
	frame.append_array(payload)
	var wrote: bool = recorder._write_packet(block)
	var reopened := FileAccess.open(path, FileAccess.READ)
	reopened.seek(start)
	var tail := reopened.get_buffer(reopened.get_length() - start)
	reopened.close()
	if limited:
		_check(not wrote and recorder.failure == DISK_ERROR and recorder.note == DISK_ERROR, path + " reports short write")
		_check(not recorder.recording and recorder._file == null and not file.is_open(), path + " closes handle")
		_check(recorder.get_incoming_connections().is_empty() and subscriptions > 0, path + " disconnects")
		_check(recorder._chain == chain and tail == frame.slice(0, remaining), path + " retains chain and exact partial frame")
		var recovered := _inspect(family, path)
		_check(not recovered.get("complete", false) and recovered.get("events", []).size() == 1
			and recovered.events[0].detail == "intact", path + " retains only the intact marker")
		if family == "airplane":
			_check(recovered.get("prefix_end") == start and recovered.get("rows") == 1, path + " recovers checkpoint row")
		_check(recorder.stop() == ERR_FILE_CANT_WRITE, path + " failed stop remains visible")
		_check(_start(recorder, family, path) == ERR_ALREADY_EXISTS, path + " preserves incomplete file")
		var retry := path + ".retry"
		_check(_start(recorder, family, retry) == OK and recorder.stop() == OK
			and _inspect(family, retry).get("complete", false), path + " fresh flight succeeds")
	else:
		_check(wrote and recorder.recording and recorder._chain != chain and tail == frame, path + " writes whole frame")
		_check(recorder.stop() == OK and _inspect(family, path).get("complete", false), path + " completes")


func _check(ok: bool, label: String) -> bool:
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	return ok
