# Optimization review row 14: the flight-log writer encodes and hashes each row when it is sampled, so a block tick only
# joins bytes. Every packet must equal the whole-block encoder's output, including the initial, paused and final partial
# blocks, and the reader's checksums and footer must accept the file.
# Run: godot --headless --path . --script res://tests/test_flight_log_streamed_blocks.gd
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Log := preload("res://sim/flight_log.gd")
const Reader := preload("res://tools/flight_log_cli.gd")
const AIRCRAFT := ["res://data/aircraft/jensen_ugly_stik_60.json", "res://data/aircraft/stik_glow_61fx_2t.json"]

var _checks := 0
var _failed := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if ok:
		print("ok   ", label)
	else:
		_failed += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	for aircraft: String in AIRCRAFT:
		_compare(aircraft)
	print("Flight log streamed blocks: %d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed else 0)


func _packets(file_path: String) -> Array:
	var file := FileAccess.open(file_path, FileAccess.READ)
	file.seek(8)
	var packets: Array = []
	while file.get_position() < file.get_length():
		var start := file.get_position()
		var read: Dictionary = Log.read_packet(file)
		if not read.ok:
			packets.append({error = read.error})
			break
		var end := file.get_position()
		file.seek(start)
		var size := file.get_32()
		file.get_buffer(32)
		var payload := file.get_buffer(size)
		file.seek(end)
		packets.append({kind = str(read.value.get("kind", "")), digest = read.digest, payload = payload, value = read.value})
	return packets


func _compare(aircraft: String) -> void:
	var name := aircraft.get_file()
	var flight: Node = Flight.new()
	flight.input_enabled = false
	flight.setup(aircraft)
	var directory := ProjectSettings.globalize_path("res://../tmp/")
	DirAccess.make_dir_recursive_absolute(directory)
	var stamp := Time.get_ticks_usec()
	var streamed_path := directory + "streamed-%d.orfl" % stamp
	var whole_path := directory + "whole-%d.orfl" % stamp
	var streamed: RefCounted = Log.new(flight)
	var whole: RefCounted = Log.new(flight)
	_check(name + " both writers start", streamed.start(streamed_path) == OK and whole.start(whole_path) == OK)
	_check(name + " the checked block frame is active", not streamed._block_frame.is_empty())
	whole._block_frame = {} # the retained whole-block encoder, the former writer
	flight.sim.inputs[3] = 0.8
	var encoded_at_sample := true
	for tick in 240 * 3 + 131:
		if tick == 300 or tick == 610:
			for writer: RefCounted in [streamed, whole]:
				writer.mark("check %d" % tick)
		if tick == 500:
			flight.sim.set_paused(true)
			flight.sim.set_paused(false)
		if tick == 239:
			encoded_at_sample = streamed._rows.is_empty() and streamed._row_count > 0 and not streamed._row_bytes.is_empty()
		flight.sim.step()
	_check(name + " rows are encoded when sampled, not kept for the block tick", encoded_at_sample)
	_check(name + " both writers stop", streamed.stop("check end") == OK and whole.stop("check end") == OK)
	var a := _packets(streamed_path)
	var b := _packets(whole_path)
	var blocks := 0
	var partial := 0
	var identical := a.size() == b.size() and a.size() > 2
	var reencoded := true
	for index in mini(a.size(), b.size()):
		if a[index].has("error") or b[index].has("error"):
			identical = false
			break
		if a[index].kind != "block":
			continue
		blocks += 1
		if (a[index].value.rows as Array).size() != Log.CHUNK_TICKS:
			partial += 1
		if a[index].payload != b[index].payload or a[index].digest != b[index].digest:
			identical = false
		if var_to_bytes(a[index].value) != a[index].payload:
			reencoded = false
	_check(name + " every block equals the whole-block encoder", identical and blocks >= 6, "blocks=%d" % blocks)
	_check(name + " partial blocks (start, pause, stop) are covered", partial >= 3, "partial=%d" % partial)
	_check(name + " each streamed payload re-encodes from its decoded value", reencoded)
	var footer: Dictionary = a[-1].value if not a.is_empty() and a[-1].has("value") else {}
	_check(name + " the footer counts every tick", int(footer.get("rows", -1)) == 240 * 3 + 131 + 1
		and int(footer.get("rows", -1)) == int(b[-1].value.get("rows", -2)))
	var read: Dictionary = Reader.inspect(streamed_path)
	_check(name + " the reader accepts the streamed log", read.get("ok", false), str(read.get("error", "")))
	flight.free()
	DirAccess.remove_absolute(streamed_path)
	DirAccess.remove_absolute(whole_path)
