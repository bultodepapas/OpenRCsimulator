## MP-PUB-02c. Diagnostics only. Both processes share a monotonic clock.
## Keep accepted truth independent of network sampling, stamps and compression.
extends "room_trial.gd"

const Frames := preload("res://render/frames.gd")

var _overflow := false
var _interrupt_tick := -1
var _truth: Array = []
var _view: Array = []
var _arrivals: Array = []
var _initial: Array = []
var _terminal: Array = []
var _observe_wheels := false
var _resume_usec := -1
var _confirmed_poll := -1
var _first_sequence := -1
var _utc := false
var _max_probe_radius := 0
var _max_slew_remaining := 0
var _phase := -1
var _mapping_error := 0
var _display_delay := -1


func _arguments() -> bool:
	if not super._arguments() or not _check or _address not in ["127.0.0.1", "127.0.0.2"]:
		return false
	# Allow the reliable resume to cross both links before the roll.
	_turn_start = 1020 if _runway else 240
	_turn_length = 84
	if _pilot == 2:
		match OS.get_environment("OPENRC_MP_CHECK"):
			"outage": _interrupt_tick = 240
			# Wait until the aircraft have cleared shared-start overlap suppression.
			"burst": _interrupt_tick = 600
	return true


func _resume_local() -> void:
	if _resume_usec < 0:
		_resume_usec = _client.steady_usec()
	super._resume_local()
	if _held_at < 0 and not _flight.sim.stepped.is_connected(_sample_truth):
		_flight.sim.stepped.connect(_sample_truth)


func _sample_truth(_tick: int, _time: float, state: PackedFloat64Array, _loads: PackedFloat64Array,
		_inputs: PackedFloat64Array, _aux: PackedFloat64Array) -> void:
	if _held_at >= 0 or not _client:
		return
	if _truth.size() >= 8192:
		_overflow = true
		return
	var now: int = _client.steady_usec()
	var q := Frames.quat_to_render(state.slice(6, 10)).get_rotation_quaternion()
	var angular_speed := sqrt(state[10] ** 2 + state[11] ** 2 + state[12] ** 2)
	_truth.append([now, state[1], -state[2], -state[0], q.x, q.y, q.z, q.w, angular_speed])
	if _observe_wheels:
		var wheels := 0
		for depth: float in _flight.gear_compressions(state):
			if depth > 0.0:
				wheels += 1
		_truth.back().append(wheels)


func _receive(row: Dictionary, now: int, room_usec: int) -> bool:
	var closing: bool = _peer_active and row.status in ["held", "crashed"]
	if not super._receive(row, now, room_usec):
		return false
	if row.baseline and row.status == "active" and _initial.is_empty():
		_initial = [row.tick, row.capture_usec, row.received_usec, _view.size()]
		_display_delay = _plane.delay_usec()
	if closing and _terminal.is_empty():
		_terminal = [row.tick, row.capture_usec, row.received_usec]
	return true


func _present(state: Dictionary, delta: float) -> void:
	var was_stale := _plane.stale
	var hint := _overlay._hint.text
	super._present(state, delta)
	var presented: int = _client.steady_usec()
	if _resume_usec >= 0 and _confirmed_poll < 0 and state.confirmed_hold_tick < 0:
		_confirmed_poll = state.poll_usec
	# Include the initial hold. A late resume can leave the model waiting
	# after the sender's first tick was due on screen. Stop before reset.
	if not _peer or (not _terminal.is_empty() and _plane.latest_usec() != _terminal[1]):
		return
	_utc = state.utc
	if _utc:
		_phase = state.stable_phase_usec
		_mapping_error = state.max_mapping_error_usec
	_max_probe_radius = maxi(_max_probe_radius, state.probe_radius_usec)
	_max_slew_remaining = maxi(_max_slew_remaining, state.slew_remaining_usec)
	for row: Dictionary in state.rows:
		if not row.baseline and _arrivals.size() < 8192:
			if _first_sequence < 0:
				_first_sequence = row.sequence
			_arrivals.append([row.tick, row.capture_usec, row.received_usec, state.poll_usec])
	if _peer_active and was_stale != _plane.stale:
		var caption := "Other airplane delayed" if _plane.stale else "Other pilot flying"
		if not _overlay._link.text.ends_with(caption) or _overlay._hint.text != hint:
			_fail("Delayed traffic indicator replaced the local hint or failed to recover")
			return
	if _view.size() >= 32768:
		_overflow = true
		return
	if _interrupt_tick >= 0 and _flight.sim.tick >= _interrupt_tick:
		_interrupt_tick = -1
		var marker := FileAccess.open(_work.path_join("outage"), FileAccess.WRITE)
		if not marker:
			_fail("Cannot request the test outage")
			return
		marker.close()
	var model: Node3D = _plane.view.root
	var position := model.transform * _plane._cg_model
	var q := model.basis.get_rotation_quaternion()
	_view.append([presented, state.now_usec, _plane.display_usec, _plane.stale,
		position.x, position.y, position.z, q.x, q.y, q.z, q.w, _plane.latest_usec(), model.is_visible_in_tree(),
		state.poll_usec, state.spread_usec, _plane.target_usec])


func _finish_check() -> void:
	if _overflow or _truth.size() != _recorded_ticks:
		_fail("Incomplete impairment capture")
		return
	var file := FileAccess.open(_work.path_join("motion.json"), FileAccess.WRITE)
	if not file:
		_fail("Cannot save impairment evidence")
		return
	var clock := {utc = _utc, probe_radius_us = _max_probe_radius, slew_remaining_us = _max_slew_remaining}
	if _utc:
		clock.stable_phase_us = _phase
		clock.max_mapping_error_us = _mapping_error
	file.store_string(JSON.stringify({truth = _truth, view = _view, arrivals = _arrivals,
		initial = _initial, terminal = _terminal, delay = _display_delay, resume = _resume_usec,
		confirmed_poll = _confirmed_poll, first_sequence = _first_sequence,
		clock = clock
	}, "", false, true))
	file.close()
	super._finish_check()
