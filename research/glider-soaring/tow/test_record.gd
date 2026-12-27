## SG-15. Reproduce the accepted pair from zero, including a held release ID.
extends SceneTree

const Pair := preload("res://vehicles/glider/tow_pair.gd")
const Record := preload("res://vehicles/glider/tow_record.gd")
const Packet := preload("res://sim/orfl_packet.gd")
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var native := "--native" in args
	var line := false
	for arg in args:
		if arg.begins_with("--extension="):
			line = true
			check(GDExtensionManager.load_extension(arg.get_slice("=", 1)) == OK, "Native line load failed.")
	for large in [false, true]:
		var live := Pair.new()
		var replay := Pair.new()
		var log := Record.new()
		var error := live.prepare(large, native)
		if error.is_empty(): error = replay.prepare(large, native)
		if error.is_empty() and native and not (live.glider.native and live.tug.native):
			error = "Actor backend fell back to reference. Tug %s Glider %s" % [
				live.tug.evaluator.stage_backend_status(), live.glider.evaluator.stage_backend_status()]
		if error.is_empty() and line and live.native_line == null:
			error = "Native line unavailable."
		if check(error.is_empty(), error):
			print("Minuet ", large, " native tug/glider/line ", live.tug.native, "/",
				live.glider.native, "/", live.native_line != null)
			test_pair(live, replay, log)
		live.close()
		replay.close()
	print("Tow recorder failures ", failures)
	quit(int(failures > 0))


func test_pair(live: Pair, replay: Pair, log: Record) -> void:
	if not check(live.reset().is_empty() and log.start(live), log.failure): return
	var path := log.path
	var ticks := Record.BLOCK_TICKS + 2 if not live.large else 12
	for i in ticks:
		if not check(live.advance(0.01, -0.02, 0.0, int(i >= 3)), live.sim.fault_reason): return
		if not check(log.observe(live), log.failure): return
	check(log.stop("reset") and not log.recording, log.failure)
	check(not log.start(live), "Accepted a recording from mid-flight.")
	check(not log.verify(replay, path).ok and replay.sim.tick == 0, "Accepted a stale generation.")
	check(replay.reset().is_empty(), "Reset failed.")
	var result := log.verify(replay, path)
	check(result.ok and result.ticks == ticks and result.reason == "reset", result.error)
	check(not replay.attached() and replay.sim.modes == live.sim.modes and replay.sim.aux == live.sim.aux,
		"Release or guidance history mismatch.")
	if not live.large:
		check(replay.reset(false).is_empty(), "Reset failed.")
		mutate_input(path)
		result = log.verify(replay, path)
		check(not result.ok and result.error.contains("diverged at tick 2."), "Missed changed pilot input.")
	else:
		check(replay.reset(false).is_empty(), "Reset failed.")
		var file := FileAccess.open(path, FileAccess.READ_WRITE)
		file.resize(file.get_length() - 1)
		file.close()
		check(not log.verify(replay, path).ok, "Accepted an incomplete file.")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if not check(live.reset().is_empty() and log.start(live), log.failure): return
	check(live.advance(0, 0, 0, 0) and live.advance(0, 0, 0, 0), "Gap setup failed.")
	check(not log.observe(live) and not log.recording and not log.stop(), "Accepted a skipped tick.")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(log.path))


## Recompute the packet checksum. The solver must still detect the mismatch.
func mutate_input(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ_WRITE)
	file.seek(Record.MAGIC.length())
	var header := Packet.read_packet(file)
	var offset := file.get_position()
	var block := Packet.read_packet(file)
	block.value.rows[1][0][0] = -0.3
	file.seek(offset)
	check(Packet.append_packet(file, block.value, Packet.sha256(header.digest), Record.MAX_BYTES).ok, "Write failed.")
	file.close()


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		print("FAIL ", message)
	return ok
