## NK-10 fixture: a stand-in for research/performance/session_probe.gd with the members, call order and report
## writing that ledger_probe.gd relies on (_advance, _run, _kernel_begin, _sample_done, _samples, _output, _failure,
## _session, _native, _kernel_timing). Its "tick" is the instrumented fixture's root(). Not a flight; for the tiny test
## project only.
extends SceneTree

const Fixture := preload("res://fixture.gd")


class FakeSim:
	extends RefCounted
	var tick := 0


class FakeStage:
	extends RefCounted
	var enabled := false
	var resets := 0
	var calls := 0

	func tick() -> void:
		if enabled:
			calls += 1

	func reset_method_stats(value: bool) -> void:
		enabled = value
		resets += 1
		calls = 0

	func method_stats() -> Dictionary:
		return {enabled = enabled, names = PackedStringArray(["integrate_tick", "state_valid"]),
			calls = PackedInt64Array([calls, calls]), total_ns = PackedInt64Array([calls * 40000, calls * 1000]),
			max_ns = PackedInt64Array([50000, 2000]), callback_ns = PackedInt64Array([calls * 10000, 0]),
			engine_ns = PackedInt64Array([calls * 500, 0]), nested_ns = PackedInt64Array([0, 0]), overflow = false}


class FakeSession:
	extends Node
	var sim := FakeSim.new()
	var _native_stage := FakeStage.new()


var _session: Node
var _native: Object = null
var _output := ""
var _warmup := 10
var _samples := 360
var _failure := ""
var _warmup_done := 0
var _sample_done := 0
var _fixture: RefCounted = Fixture.new()
var _tick_usec := PackedInt64Array()
var _simulation_usec := PackedInt64Array()
var _digest := HashingContext.new()
var _kernel_timing := false


func _kernel_begin() -> bool:
	return true


func _fail(reason: String) -> bool:
	_failure = reason
	return false


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=", true, 1)
		match pair[0]:
			"output": _output = pair[1]
			"sample-ticks": _samples = pair[1].to_int()
			"warmup-ticks": _warmup = pair[1].to_int()
	call_deferred("_run")


func _advance(measure: bool) -> bool:
	var start: int = Time.get_ticks_usec()
	_fixture.threaded() # session work outside the root (the table's tick entry)
	var middle: int = Time.get_ticks_usec()
	var value: float = _fixture.root(3)
	var end: int = Time.get_ticks_usec()
	(_session.get("_native_stage") as FakeStage).tick()
	_session.sim.tick += 1
	if measure:
		_tick_usec.append(end - start)
		_simulation_usec.append(end - middle)
	_digest.update(var_to_bytes([_session.sim.tick, value]))
	return value == 13.0


func _run() -> void:
	_digest.start(HashingContext.HASH_SHA256)
	_session = FakeSession.new()
	for index in _warmup:
		if not _advance(false): _failure = "warmup"; break
		_warmup_done += 1
	if _failure.is_empty():
		for index in _samples:
			if not _advance(true): _failure = "sample"; break
			_sample_done += 1
	var report := {format = "openrc-session-cost v2", complete = _failure.is_empty(), failure = _failure,
		aircraft_id = "fixture", case_id = "trim", observer = true,
		requested = {warmup_ticks = _warmup, sample_ticks = _samples},
		completed = {warmup_ticks = _warmup_done, sample_ticks = _sample_done},
		tick_usec = _tick_usec, simulation_usec = _simulation_usec, input_usec = PackedInt64Array(),
		fingerprint = _digest.finish().hex_encode(), fingerprint_boundaries = _warmup_done + _sample_done,
		backend = {requested = "native", actual = {backend = "native"}}, final_tick = _session.sim.tick,
		input_reads = _warmup_done + _sample_done, aircraft_sha256 = "", machine = {os = OS.get_name()}}
	var file := FileAccess.open(_output, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t", true, true) + "\n")
	file.close()
	_session.free()
	print("session probe: fixture / trim / %d samples / %s" % [_sample_done, "complete" if _failure.is_empty() else _failure])
	quit(0 if _failure.is_empty() else 1)
