## E1. Isolate profiling from the uninstrumented V2 live runs. Sample the
## existing engine counters in process_frame, before the normal flight callback.
extends "v2_live_probe.gd"

const COUNTERS := [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH,
	Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW,
	Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]
var _previous := PackedInt64Array()
var _last_us := 0
var _index := 0


func _initialize() -> void:
	if "--rt_profile=on" not in OS.get_cmdline_user_args():
		printerr("Require --rt_profile=on for E1")
		quit(2)
		return
	process_frame.connect(_observe)
	super._initialize()


func _observe() -> void:
	var now := Time.get_ticks_usec()
	var counters := PackedInt64Array()
	for monitor: Performance.Monitor in COUNTERS:
		counters.append(int(Performance.get_monitor(monitor)))
	_index += 1
	if counters != _previous or now - _last_us > 25000:
		print("E1 counters ", JSON.stringify([_index, now, now - _last_us if _last_us else 0, counters]))
	_last_us = now
	_previous = counters
