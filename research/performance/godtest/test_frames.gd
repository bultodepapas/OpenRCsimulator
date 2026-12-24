extends SceneTree
## Event completion must not relabel interrupted fixed-duration benchmark data.
const Samples := preload("frames.gd")
const Driver := preload("res://debug/godtest_driver.gd")
var failed := 0


func _initialize() -> void:
	var output := ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--test-output="): output = argument.trim_prefix("--test-output=")
	if output.is_empty() or DirAccess.dir_exists_absolute(output):
		printerr("Provide a fresh --test-output directory")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output)
	var samples := Samples.new()
	_check(samples.configure(0, 60, 100, output.path_join("success.frames.jsonl")), "configure stream")
	_check(samples.record_frame(0.016, 16000, 1000000, {phase_index = 0}), "first frame")
	_check(samples.record_frame(0.020, 20000, 1020000, {phase_index = 1}), "second contiguous frame")
	var report := samples.seal_event(true, "scenario_finished")
	_check(report.complete and report.frames == 2, "complete event-bound stream")
	_check(report.format == "openrc-godtest-frames-v1" and report.collector_format == "openrc-frametimes v3", "distinct consumer contract")
	_check(report.requested_seconds == null and report.collection_bound_seconds == 60, "duration bound is not measured duration")
	_check(report.stream.complete and report.stream.frames == 2 and report.stream.sha256.length() == 64, "sealed stream receipt")
	var interrupted := Samples.new()
	_check(interrupted.configure(0, 60, 100, output.path_join("interrupted.frames.jsonl")), "configure interruption")
	interrupted.record_frame(0.01, 10000, 1000000, {})
	var prefix := interrupted.seal_event(false, "aircraft route abandoned")
	_check(not prefix.complete and not prefix.stream.complete and prefix.frames == 1, "interruption preserves partial frame")
	var bounded := Samples.new()
	bounded.configure(0, 60, 1, output.path_join("bounded.frames.jsonl"))
	bounded.record_frame(0.01, 10000, 1000000, {})
	_check(not bounded.record_frame(0.01, 10000, 1010000, {}), "frame cap refused")
	var capped := bounded.seal_event(true, "cannot repair a failed collector")
	_check(not capped.complete and not capped.stream.complete, "event success cannot promote capped data")
	_check_progress(output)
	_check_logs(output)
	_check_drive_sampling()
	print("GOD_FRAME_TESTS: ", failed, " failed")
	quit(0 if failed == 0 else 1)


func _check_drive_sampling() -> void:
	var driver := Driver.new()
	driver.phase = {name = "car_drive"}
	# Eleven ticks per draw used to give only one sample between 3002 and 3061.
	var stopped := []
	for tick in range(2999, 3062, 11):
		var now := roundi(tick * 1000000.0 / 240.0)
		if driver._trajectory_due(now, tick):
			driver.last_telemetry_usec = now
			driver.last_telemetry_tick = tick
			if tick >= 3002: stopped.append(tick)
	_check(stopped.size() >= 2, "independent samples cover a short stop at low frame rates")
	driver.phase = {name = "rotor_hover"}
	_check(not driver._trajectory_due(driver.last_telemetry_usec + 60000, 3100),
		"rotor telemetry keeps its normal cadence")
	driver.free()


func _check_logs(output: String) -> void:
	var driver := Driver.new()
	var path := output.path_join("samples.csv")
	driver.trajectory = FileAccess.open(path, FileAccess.WRITE)
	driver.events = FileAccess.open(output.path_join("events.jsonl"), FileAccess.WRITE)
	var gate := Semaphore.new()
	driver._flush_task = WorkerThreadPool.add_task(gate.wait, true, "Hold log flush")
	driver._record_row(PackedStringArray(["1", "a,b"]))
	driver._record_row(PackedStringArray(["2", "c"]))
	driver._flush_logs()
	_check(driver._queued_rows.size() == 2, "a slow flush queues samples without replacing the worker")
	gate.post()
	driver._join_logs()
	driver._flush_logs()
	driver._event("phase_end", {})
	_check(driver._queued_rows.is_empty() and driver._flush_task == -1, "a phase boundary reclaims both handles")
	driver.trajectory.close()
	driver.events.close()
	_check(FileAccess.get_file_as_string(path) == '1,"a,b"\n2,c\n', "queued samples keep order and quoting")
	driver.free()


func _check_progress(output: String) -> void:
	var driver := Driver.new()
	driver.output_dir = output
	var path := output.path_join("progress.json")
	# Hold the slot to simulate a slow disk without relying on I/O timings.
	var gate := Semaphore.new()
	var held := WorkerThreadPool.add_task(gate.wait, true, "Hold progress writer")
	driver._progress_task = held
	driver.phase = {name = "recover"}
	driver._progress("running")
	driver.phase.name = "runway_circuit"
	driver._progress("running")
	driver.phase.clear()
	_check(driver._progress_task == held and not FileAccess.file_exists(path), "only one writer runs at once")
	gate.post()
	driver._join_progress()
	driver._dispatch_progress()
	_check(driver._progress_task >= 0, "live progress leaves the main thread")
	driver._join_progress()
	var live: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(live.phase == "runway_circuit" and live.state == "running", "write the latest captured phase")
	driver._progress("finishing")
	driver._progress("completed")
	var terminal: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(terminal.state == "completed" and driver._progress_task == -1 and driver._pending_progress.is_empty(),
		"the final state supersedes all outstanding progress")
	_check(not FileAccess.file_exists(path + ".pending"), "progress replacement finished")
	driver.free()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failed += 1
		printerr("FAIL: ", message)
