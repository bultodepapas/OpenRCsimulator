## Record the paired VR flight for exact source replay in the private edition profile.
# The external test also works with --main-pack, where tests are excluded.
extends "../../app/tests/test_vr_flight.gd"


func _start_vr(flight: Main) -> void:
	super._start_vr(flight)
	_check("started edition recording", flight.flight_log.start() == OK)


func _pause_restart(flight: Main, start: Vector3) -> void:
	_check("stopped edition recording", flight.flight_log.stop() == OK)
	super._pause_restart(flight, start)
