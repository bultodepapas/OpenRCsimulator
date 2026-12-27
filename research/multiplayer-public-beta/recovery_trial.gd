## Use the interactive launch and real key dispatch under the checked runner.
## The test supplies window focus on a headless host and a controlled endpoint.
extends "room_trial.gd"

const InputFixture := preload("res://tests/test_mp_readiness.gd")

class FailedTrace extends RefCounted:
	var recording := true
	var recording_generation := 1
	var writable := false
	var attempts := 0
	var discarded := false

	func stop() -> Error:
		recording = false
		attempts += 1
		return OK if writable else ERR_CANT_CREATE

	func discard_unsaved(generation: int) -> bool:
		discarded = generation == recording_generation
		return discarded


var _case := ""
var _lost_reason := ""
var _initial_tick := -1
var _resumed_offline := false
var _leaving := false
var _radio: InputFixture.LocalPilot
var _throttle := 1.0
var _held_tick := -1
var _radio_phase := 0


func _arguments() -> bool:
	if not super._arguments() or not _check or _address not in ["127.0.0.1", "127.0.0.2"]:
		return false
	_case = OS.get_environment("OPENRC_MP_RECOVERY_CHECK")
	_check = false # Exercise interactive admission, controls and disconnect.
	if _case == "radio":
		_device = 7
	return _case in ["handshake", "cancel", "baseline", "leave", "blocked", "outage", "radio"]


func _make_pilot_input() -> PilotReadiness:
	if _case != "radio":
		return super._make_pilot_input()
	_radio = InputFixture.LocalPilot.new()
	_radio.devices = [{id = 7, name = "Trial radio", guid = "radio", kind = "radio"}]
	_radio.profiles.profile = InputFixture.Profile.defaults("radio", "radio_custom")
	_radio.profiles.profile.actions.pause = {type = "button", button = JOY_BUTTON_START}
	_flight.read_axis = func(_id: int, axis: int) -> float: return _throttle if axis == 2 else 0.0
	_flight.read_button = func(_id: int, _button: int) -> bool: return false
	return _radio


func _advance(now: int, confirmed_hold_tick: int) -> void:
	super._advance(now, confirmed_hold_tick)
	_held_tick = confirmed_hold_tick


func _radio_start(id: int) -> void:
	_throttle = -1.0
	var motion := InputEventJoypadMotion.new()
	motion.device = id
	motion.axis = JOY_AXIS_RIGHT_X
	motion.axis_value = _throttle
	get_window().push_input(motion)
	var button := InputEventJoypadButton.new()
	button.device = id
	button.button_index = JOY_BUTTON_START
	get_window().push_input(button) # Raw switches need an observed release.
	button.pressed = true
	get_window().push_input(button)
	button.pressed = false
	get_window().push_input(button)


func _check_radio() -> void:
	if not _client or not _observer or not _lost_reason.is_empty() or Time.get_ticks_usec() - _started_at > 10_000_000:
		_fail("Radio recovery lost its room or timed out at step %d" % _radio_phase)
		return
	var sim := _flight.sim
	match _radio_phase:
		0:
			_key(KEY_P)
			if not sim.paused or sim.tick != 0:
				_fail("High throttle started the flight")
				return
			_radio_start(7)
			_radio_phase = 1
		1:
			if sim.tick < 24:
				return
			_initial_tick = sim.tick
			_radio.devices.clear()
			_radio._controllers.refresh()
			if not sim.paused or not _radio.needs_selection():
				_fail("Radio loss did not pause the flight")
				return
			_radio_phase = 2
		2:
			if not sim.paused or sim.tick != _initial_tick:
				_fail("Flight advanced before controller recovery")
				return
			if _held_tick != _initial_tick:
				return
			_throttle = 1.0
			_radio.devices = [{id = 12, name = "Trial radio", guid = "radio", kind = "radio"}]
			_radio._controllers.refresh()
			_key(KEY_ESCAPE)
			if not _overlay._menu.visible or _overlay._inputs.item_count != 3 or not _overlay.resume_button.disabled:
				_fail("Missing replacement control choice")
				return
			_overlay._inputs.select(2)
			_overlay._inputs.item_selected.emit(2)
			_overlay._apply.pressed.emit()
			_key(KEY_P)
			if not sim.paused or _device != 12 or _radio.needs_selection() or sim.tick != _initial_tick:
				_fail("Controller selection or high throttle bypassed the hold")
				return
			_radio_phase = 3
		3:
			if not sim.paused or sim.tick != _initial_tick:
				_fail("Automatic resume after radio replacement")
				return
			_radio_start(12)
			_radio_phase = 4
		4:
			if sim.tick >= _initial_tick + 24 and _held_tick < 0:
				print("MP-PUB radio ok=true held_tick=", _initial_tick, " resumed_tick=", sim.tick)
				_finish()


func _cancel_loading() -> void:
	_overlay.loading.cancel_button.pressed.emit()
	if not _cancelled or _client or _observer or _started_at >= 0:
		_fail("Cancellation left the session bound")
	else:
		print("MP-PUB ", _case, " ok=true")


func _admitted(subject: int) -> void:
	if _case != "baseline":
		super._admitted(subject)
		return
	# The worker has confirmed the held start. Cancel before Main can
	# release loading, then have the fixture verify the relay freed the seat.
	if not _observer or not _flight.sim.paused or _flight.sim.tick != 0 or not _flight.holds.has("online"):
		_fail("Expected a held baseline before starting the interactive flight")
		return
	_cancel_loading()


func _checkpoint(label: String) -> bool:
	if _case == "handshake":
		# Keep the endpoint silent. The parent checks that it received a
		# QUIC Initial on this socket before crediting the cancellation.
		await get_tree().create_timer(0.25).timeout
		if not _client or _client.poll().synced or not _pending_loss.is_empty():
			_fail("Expected a pending handshake")
			return false
		_cancel_loading()
		return false
	if _case == "cancel" and label == "Checking flight":
		if not _client or not _client.poll().synced:
			_fail("Cancellation did not reach a reserved room")
			return false
		_cancel_loading()
		return false
	return await super._checkpoint(label)


func _connection_lost(reason: String) -> void:
	_lost_reason = reason
	super._connection_lost(reason)


func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	get_window().push_input(event)
	event.pressed = false
	get_window().push_input(event)


func _check_recordings() -> bool:
	var tick: int = _flight.sim.tick
	var trace := FailedTrace.new()
	var original: RefCounted = _main.recorder
	_main.recorder = trace
	get_window().close_requested.emit()
	if not _overlay._decision or not _flight.sim.paused or trace.attempts != 1:
		return false
	_key(KEY_P)
	if not _flight.sim.paused:
		return false
	_overlay._decision.confirmed.emit() # Stay
	if _deciding or _flight.sim.tick != tick or not _flight.sim.paused:
		return false
	_restart()
	if not _overlay._decision or trace.attempts != 1:
		return false
	_overlay._decision.custom_action.emit(&"retry")
	if not _overlay._decision or trace.attempts != 2 or _flight.sim.tick != tick:
		return false
	trace.writable = true
	_overlay._decision.custom_action.emit(&"retry")
	if _deciding or _flight.sim.tick != 0 or not _flight.sim.paused or trace.attempts != 3:
		return false
	trace = FailedTrace.new()
	_main.recorder = trace
	_restart()
	if not _overlay._decision:
		return false
	_overlay._decision.custom_action.emit(&"discard")
	_main.recorder = original
	return trace.discarded and not _deciding and _flight.sim.paused


func _process(delta: float) -> void:
	super._process(delta)
	if _started_at < 0 or _case == "cancel":
		return
	if _case == "radio":
		_check_radio()
		return
	if _case in ["leave", "outage"] and not _leaving:
		if _admitted_at < 0 or not _client or not _lost_reason.is_empty():
			_fail("No live connection before leave")
			return
		if _flight.sim.paused:
			_pilot_input.focus_probe = func() -> bool: return true
			_key(KEY_P)
		elif _flight.sim.tick >= 24:
			if _case == "leave":
				_key(KEY_F8)
			else:
				var marker := FileAccess.open(_work.path_join("flying"), FileAccess.WRITE)
				if not marker:
					_fail("Could not request relay shutdown")
					return
				marker.close()
			_leaving = true
		return
	if _case == "outage":
		if _client:
			return
		if _lost_reason.is_empty() or _flight.sim.tick < 24:
			_fail("Lost active flight at relay shutdown")
			return
	if _case == "blocked" and (_admitted_at >= 0 or not _lost_reason.begins_with("No relay response")):
		_fail("Expected blocked UDP timeout, got " + _lost_reason)
		return
	if _client or _observer or _plane or not _flight.holds.is_empty():
		_fail("Online resources survived offline transition")
		return
	if _initial_tick < 0:
		_initial_tick = _flight.sim.tick
		_pilot_input.focus_probe = func() -> bool: return false
		_key(KEY_P)
		if not _flight.sim.paused:
			_fail("Unfocused P bypassed local readiness")
	elif not _resumed_offline:
		if not _flight.sim.paused or _flight.sim.tick != _initial_tick:
			_fail("Unexpected automatic resume")
			return
		_pilot_input.focus_probe = func() -> bool: return true
		_key(KEY_P)
		_resumed_offline = true
	elif _flight.sim.tick >= _initial_tick + 24:
		var final_tick: int = _flight.sim.tick
		if _case == "leave":
			if not _check_recordings():
				_fail("Manual trace guard failed")
				return
			print("MP-PUB trace stay, retry, discard ok=true")
		print("MP-PUB ", _case, " ok=true held_tick=", _initial_tick, " offline_tick=", final_tick)
		get_window().close_requested.emit()
	return
