# Optimization review row 3 (F41): RcInput.poll still reads every button each tick, but calls the stock Input
# reader directly and rebuilds the held set only on change. This checks state equality against the previous
# algorithm on random sequences, and the stock path against real Input state.
# Run: godot --headless --path . --script res://tests/test_rc_button_scan.gd
extends SceneTree

const RcInput := preload("res://input/rc_input.gd")
const Profile := preload("res://input/controller_profile.gd")
const DT := 1.0 / 240.0
const PAD_ID := 17

var _checks := 0
var _failures := 0


## The pre-change scan, kept verbatim as the reference.
class ReferenceScan extends "res://input/rc_input.gd":
	func _scan_held_buttons(read_button: Callable) -> void:
		var held_buttons: Array[int] = []
		for button in 128:
			if bool(read_button.call(device_id, button)):
				held_buttons.append(button)
		observe_pressed_buttons(held_buttons)


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	_run.call_deferred()


func _pad(input: RcInput) -> void:
	input.connect_device(PAD_ID, {"id": PAD_ID, "name": "Synthetic Xbox pad", "known": true})
	for axis in [2, 3, 0, 1]:
		input.on_motion(PAD_ID, axis, 0.0)


func _state(input: RcInput) -> Dictionary:
	var held: Array = input._pressed_buttons.keys()
	held.sort()
	return {held = held, pending = input._neutral_release_pending, armed = input.armed, sticks = input.sticks(),
		error = input.input_error}


func _run() -> void:
	_test_random_sequences_match_previous_algorithm()
	_test_stock_reader_uses_real_input_state()
	print("RC button scan: %d checks, %d failed" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_random_sequences_match_previous_algorithm() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261210
	var candidate := RcInput.new()
	var reference := ReferenceScan.new()
	_pad(candidate)
	_pad(reference)
	var held: Dictionary = {}
	var read_button := func(_device: int, button: int) -> bool: return held.has(button)
	var read_axis := func(_device: int, _axis: int) -> float: return 0.0
	var mismatches := 0
	var first_mismatch := ""
	var changes := 0
	var pending_polls := 0
	var armed_polls := 0
	for step in 6000:
		var roll := rng.randi_range(0, 99)
		if roll < 4:
			var previous: Dictionary = held.duplicate()
			held.clear()
			for _index in rng.randi_range(0, 3):
				held[[0, 4, 9, 21, 64, 127][rng.randi_range(0, 5)]] = true
			changes += 1
			if rng.randf() < 0.5:
				# Hardware usually delivers the matching events before the next poll: the scan then sees an
				# unchanged set and must still raise the release gate that a press event alone leaves untouched.
				for button: int in previous:
					if not held.has(button):
						candidate.on_button(PAD_ID, button, false)
						reference.on_button(PAD_ID, button, false)
				for button: int in held:
					if not previous.has(button):
						candidate.on_button(PAD_ID, button, true)
						reference.on_button(PAD_ID, button, true)
		elif roll < 6:
			# A button event that the next poll may or may not confirm.
			var button: int = [0, 4, 9, 127][rng.randi_range(0, 3)]
			var pressed := rng.randf() < 0.5
			candidate.on_button(PAD_ID, button, pressed)
			reference.on_button(PAD_ID, button, pressed)
		elif roll == 6:
			var profile := Profile.defaults("gamepad", "mode2")
			profile.require_release = rng.randf() < 0.5
			candidate.use_profile(profile.duplicate(true), "test-profile")
			reference.use_profile(profile.duplicate(true), "test-profile")
			for input: RcInput in [candidate, reference]:
				for axis in [2, 3, 0, 1]:
					input.on_motion(PAD_ID, axis, 0.0)
		var integrate := rng.randf() < 0.9
		candidate.poll(read_axis, DT, read_button, integrate)
		reference.poll(read_axis, DT, read_button, integrate)
		var left := _state(candidate)
		var right := _state(reference)
		if left != right:
			mismatches += 1
			if first_mismatch.is_empty():
				first_mismatch = "step %d: %s != %s" % [step, str(left), str(right)]
		pending_polls += int(right.pending)
		armed_polls += int(right.armed)
	_check("6,000 random polls match the previous scan exactly", mismatches == 0, first_mismatch)
	_check("the sequence exercised held changes, the release gate and arming",
		changes > 100 and pending_polls > 100 and armed_polls > 100,
		"changes=%d pending=%d armed=%d" % [changes, pending_polls, armed_polls])


func _test_stock_reader_uses_real_input_state() -> void:
	var stock: Callable = Input.is_joy_button_pressed
	var candidate := RcInput.new()
	var reference := ReferenceScan.new()
	_pad(candidate)
	_pad(reference)
	var read_axis := func(_device: int, _axis: int) -> float: return 0.0
	var press := InputEventJoypadButton.new()
	press.device = PAD_ID
	press.button_index = JOY_BUTTON_LEFT_SHOULDER
	press.pressed = true
	Input.parse_input_event(press)
	Input.flush_buffered_events() # parse_input_event buffers until the next frame
	_check("fixture: Input reports the injected held button",
		Input.is_joy_button_pressed(PAD_ID, JOY_BUTTON_LEFT_SHOULDER))
	for _tick in 80:
		candidate.poll(read_axis, DT, stock, true)
		reference.poll(read_axis, DT, stock, true)
	_check("the direct stock reader discovers a held button and blocks arming",
		candidate._pressed_buttons.has(int(JOY_BUTTON_LEFT_SHOULDER)) and candidate._neutral_release_pending
		and not candidate.armed and _state(candidate) == _state(reference),
		str(_state(candidate)) + " vs " + str(_state(reference)))
	var release := press.duplicate()
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	for _tick in 48:
		candidate.poll(read_axis, DT, stock, true)
		reference.poll(read_axis, DT, stock, true)
	_check("releasing it clears the gate and arms like the previous scan",
		candidate._pressed_buttons.is_empty() and not candidate._neutral_release_pending and candidate.armed
		and _state(candidate) == _state(reference), str(_state(candidate)))
