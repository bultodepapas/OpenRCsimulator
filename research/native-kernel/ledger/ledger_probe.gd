## NK-10: the unchanged session_probe.gd workload with the cost ledger added to its report.
## instrument.py copies this file, session_probe.gd and the runtime into res://__ledger/ of a disposable
## instrumented app. Same arguments as session_probe.gd. The ledger window is the sampled window: it resets at the
## first measured tick and is captured right after the last one, before the session is freed. The report gains one
## key, "nk10_ledger"; every session_probe field, including the fingerprint, is the base probe's own.
## Switches: OPENRC_LEDGER=0 skips GDScript timing (wrappers stay). OPENRC_LEDGER_KERNEL=0|1 turns the kernel's
## method timers off or on; unset, it follows OPENRC_LEDGER. Off is passed to the kernel explicitly.
extends "res://__ledger/session_probe.gd"

const LedgerRuntime := preload("res://__ledger/ledger_runtime.gd")
const LEDGER_PROBE_FORMAT := "openrc-nk10-ledger-probe v1"

var _ledger_started := false
var _ledger_captured := false
var _ledger_report: Dictionary = {}
var _ledger_method_stats: Variant = null
var _ledger_method_source := ""
var _ledger_window: Dictionary = {}
var _ledger_kernel := "unavailable"


static func kernel_timing_requested() -> bool:
	var value := OS.get_environment("OPENRC_LEDGER_KERNEL")
	if value.is_empty():
		return OS.get_environment("OPENRC_LEDGER") != "0"
	return value != "0"


## The ledger owns the kernel timers in the copy (OPENRC_LEDGER_KERNEL); the base probe's --kernel-timing would reset
## them a second time with another setting.
func _kernel_begin() -> bool:
	if _kernel_timing:
		return _fail("ledger probe: use OPENRC_LEDGER_KERNEL in the instrumented copy, not --kernel-timing")
	return true


func _advance(measure: bool) -> bool:
	if measure and not _ledger_started:
		_ledger_started = true
		_ledger_begin()
	var advanced: bool = super(measure)
	if advanced and measure and _sample_done + 1 >= _samples:
		_ledger_capture()
	return advanced


func _ledger_stats_owner() -> Object:
	if _session == null or not is_instance_valid(_session):
		return null
	var stage: Variant = _session.get("_native_stage")
	if stage is Object and is_instance_valid(stage) and stage.has_method("reset_method_stats") \
			and stage.has_method("method_stats"):
		_ledger_method_source = "NativeStage"
		return stage
	if _native != null and is_instance_valid(_native) and _native.has_method("reset_method_stats") \
			and _native.has_method("method_stats"):
		_ledger_method_source = "OpenRCNativeKernel"
		return _native
	_ledger_method_source = ""
	return null


func _ledger_begin() -> void:
	var owner := _ledger_stats_owner()
	var kernel_on := kernel_timing_requested()
	if owner != null:
		owner.call("reset_method_stats", kernel_on)
		_ledger_kernel = "on" if kernel_on else "off"
	_ledger_window = {first_tick = _session.sim.tick, method_stats_source = _ledger_method_source}
	LedgerRuntime.reset()


func _ledger_capture() -> void:
	if _ledger_captured:
		return
	_ledger_captured = true
	_ledger_report = LedgerRuntime.report()
	var owner := _ledger_stats_owner()
	_ledger_method_stats = owner.call("method_stats") if owner != null else null
	_ledger_window.last_tick = _session.sim.tick
	_ledger_window.sample_ticks = _sample_done + 1


func _run() -> void:
	super()
	if not _ledger_captured:
		_ledger_report = LedgerRuntime.report() # an incomplete window; the base report says why
	var own: Script = get_script()
	var extra := {
		format = LEDGER_PROBE_FORMAT, complete = _ledger_captured, window = _ledger_window,
		ledger_switch = OS.get_environment("OPENRC_LEDGER"),
		kernel_switch = OS.get_environment("OPENRC_LEDGER_KERNEL"), kernel_timing = _ledger_kernel,
		ledger = _ledger_report,
		method_stats = _ledger_method_stats, method_stats_source = _ledger_method_source,
		session_probe_sha256 = FileAccess.get_sha256("res://__ledger/session_probe.gd"),
		ledger_probe_sha256 = FileAccess.get_sha256(own.resource_path) if own != null else "",
		scope = "Exclusive GDScript buckets from a disposable instrumented copy, around the unchanged session_probe workload. Headless detached session: no rendering, audio, OS input or presentation observers. Time.get_ticks_usec has 1 microsecond resolution, so short buckets carry rounding. Measurements for the NK-10 record, not a qualification.",
	}
	var text := FileAccess.get_file_as_string(_output) if FileAccess.file_exists(_output) else ""
	var body := text.strip_edges(false, true)
	if not body.ends_with("}"):
		printerr("ledger probe: the session report is missing or malformed; nothing appended")
		quit(1)
		return
	body = body.substr(0, body.length() - 1).strip_edges(false, true)
	body += ",\n\t\"nk10_ledger\": " + JSON.stringify(extra, "\t", true, true) + "\n}\n"
	var file := FileAccess.open(_output, FileAccess.WRITE)
	if file == null:
		printerr("ledger probe: cannot rewrite the report: %s" % FileAccess.get_open_error())
		quit(1)
		return
	file.store_string(body)
	file.close()
	if _failure.is_empty() and _ledger_captured:
		print("ledger probe: complete (%d buckets, method stats %s)" % [
			(_ledger_report.get("names", []) as Array).size(),
			_ledger_method_source if not _ledger_method_source.is_empty() else "unavailable"])
	else:
		printerr("ledger probe: incomplete: " + (_failure if not _failure.is_empty() else "window not captured"))
		quit(1)
