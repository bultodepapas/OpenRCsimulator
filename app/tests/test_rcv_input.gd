extends SceneTree

const InputSampler := preload("res://input/ground_vehicle_input.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_test_keyboard_mapping_and_interlocks()
	_test_gamepad_neutral_arm_and_mapping()
	_test_modal_rearm_and_disconnect()
	_test_malformed_gamepad_fails_safe()
	_test_resting_deadzone_and_full_range()
	_test_direction_change()
	_test_independent_tracks()
	print("RCV input: %d checks, %d failed" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		push_error("FAIL: " + label)


func _test_independent_tracks() -> void:
	var sampler := InputSampler.new()
	var pad := {"connected": true, "device_id": 7, "left_x": 0.0, "right_y": 0.0, "left_y": 0.0,
		"right_trigger": 0.0, "left_trigger": 0.0, "reverse": false}
	var limit := 0.47
	sampler.set_track_limit(limit)
	_check("arm both sticks at rest", sampler.sample({}, pad).armed)
	# Check the settled ESC targets, including zero, unequal and opposite requests.
	for left: float in [-1.0, -0.4, 0.0, 0.4, 1.0]:
		for right: float in [-1.0, -0.4, 0.0, 0.4, 1.0]:
			pad.left_y = -(left * 0.88 + signf(left) * 0.12)
			pad.right_y = -(right * 0.88 + signf(right) * 0.12)
			var u := sampler.sample({}, pad)
			var drive := float(u.throttle) * (-1.0 if u.reverse else 1.0)
			var turn := float(u.steering) * limit
			var gain := minf(1.0, 2.0 * limit / maxf(absf(left - right), 0.001))
			_check("preserve track ratio %.1f / %.1f" % [left, right], u.armed and absf(u.steering) <= 1.0
				and absf(drive + turn - gain * left) < 1e-9 and absf(drive - turn - gain * right) < 1e-9)
	for direction in [-1.0, 1.0]:
		pad.left_y = direction
		pad.right_y = direction
		for trigger in [0.04, 0.05, 0.8, 1.0, 0.0]:
			pad.right_trigger = trigger
			var straight := sampler.sample({}, pad)
			_check("stick keeps authority when the trigger moves", straight.steering == 0.0 and straight.throttle == 1.0)
	pad.left_y = 0.0
	pad.right_y = 0.0
	sampler.sample({}, pad)
	pad.left_y = 1.0
	pad.right_trigger = 1.0
	var launch := sampler.sample({}, pad)
	_check("trigger outranks conflicting left stick", launch.track_left == 1.0 and launch.track_right == 0.0)
	sampler.follow_track_mixer(launch, 0.0)
	_check("one-sided launch waits for the differential", launch.throttle == 0.0 and launch.steering == 1.0)
	launch = sampler.sample({}, pad)
	sampler.follow_track_mixer(launch, 0.5)
	_check("idle track target stays at rest as the mixer moves", launch.throttle == limit * 0.5)
	launch = sampler.sample({}, pad)
	sampler.follow_track_mixer(launch, 0.5, 0.5)
	_check("damage applies once to each channel", launch.throttle == limit)
	for rhs in [-0.001, 0.0, 0.001]:
		var reduced := sampler._tracks("gamepad", 0.4, rhs, 0.0, false)
		sampler.follow_track_mixer(reduced, 1.0)
		_check("analogue reduction is continuous either side of zero", absf(reduced.throttle - limit) < 0.003)
	var unpowered := sampler._tracks("gamepad", 0.0, 1.0, 0.0, false)
	sampler.follow_track_mixer(unpowered, -0.5, 0.0)
	_check("no division under complete drive loss", is_finite(unpowered.throttle))
	sampler.sample({}, {}) # Disconnect, then rearm on a neutral sample.
	sampler.sample({}, {})
	var fine := sampler.sample({"accelerate": true, "precision": true}, {})
	sampler.follow_track_mixer(fine, 1.0)
	_check("downshift leaves the passive track idle", fine.throttle == limit and fine.steering == 0.4)
	pad.left_y = 0.0
	pad.right_trigger = 0.0
	sampler.sample({}, pad)
	pad.right_trigger = 1.0
	pad.left_y = 1.0
	sampler.sample({}, pad)
	pad.right_trigger = 0.0
	_check("release trigger without stick takeover", sampler.sample({}, pad).throttle == 0.0)
	pad.left_trigger = 1.0
	var stopped := sampler.sample({}, pad)
	_check("braking cancels a pivot request", stopped.brake == 1.0 and stopped.throttle == 0.0 and stopped.steering == 0.0)
	pad.erase("right_y")
	_check("missing right stick fails closed in independent mode", not sampler.sample({}, pad).armed)


func _test_direction_change() -> void:
	for reverse: bool in [true, false]:
		var speed := 6.0 if reverse else -6.0
		var request := {"throttle": 0.65, "steering": -0.4, "brake": 0.0, "reverse": reverse}
		var opposed := request.duplicate()
		InputSampler.apply_direction(opposed, speed, false)
		_check("opposing drive uses proportional brake and preserves steering",
			opposed.brake == 0.65 and opposed.throttle == 0.0 and not opposed.reverse and opposed.steering == -0.4)
		for allowed: float in [-speed, 0.0, signf(speed) * InputSampler.REVERSAL_CRAWL_M_PER_S]:
			var drive := request.duplicate()
			InputSampler.apply_direction(drive, allowed, false)
			_check("same direction and crawl permit electric drive", drive == request)
		var nitro := request.duplicate()
		InputSampler.apply_direction(nitro, 0.0, true)
		_check("nitro retains brake-only reverse even at rest", not nitro.reverse and
			(nitro.brake == 0.65 and nitro.throttle == 0.0 if reverse else nitro == request))


func _neutral() -> Dictionary:
	return {"throttle": 0.0, "steering": 0.0, "brake": 0.0, "reverse": false}


func _test_keyboard_mapping_and_interlocks() -> void:
	var sampler = InputSampler.new()
	var result: Dictionary = sampler.sample({"accelerate": true, "left": true}, {})
	_check("W/A map to forward and left", result.throttle == 1.0 and result.steering == -1.0 and not result.reverse)
	result = sampler.sample({"reverse": true, "right": true}, {})
	_check("S/D map to reverse and right", result.throttle == 1.0 and result.reverse and result.steering == 1.0)
	result = sampler.sample({"accelerate": true, "reverse": true, "left": true, "right": true}, {})
	_check("opposed keys cancel safely", result.throttle == 0.0 and not result.reverse and result.steering == 0.0)
	result = sampler.sample({"accelerate": true, "brake": true}, {})
	_check("space brake overrides drive", result.throttle == 0.0 and result.brake == 1.0)
	result = sampler.sample({"accelerate": true, "blocked": true}, {})
	_check("modal held keys are immediately neutral", result == {"throttle": 0.0, "steering": 0.0, "brake": 0.0,
		"reverse": false, "source": "none", "armed": false})
	result = sampler.sample({"accelerate": true}, {})
	_check("closing modal cannot reuse held key", result.throttle == 0.0 and not result.armed)
	result = sampler.sample({}, {})
	_check("neutral key sample rearms only", result.throttle == 0.0 and result.armed)
	result = sampler.sample({"accelerate": true}, {})
	_check("fresh key press works after neutral", result.throttle == 1.0)


func _test_gamepad_neutral_arm_and_mapping() -> void:
	var sampler = InputSampler.new()
	var neutral_joy := {"connected": true, "device_id": 3, "left_x": 0.0,
		"right_trigger": 0.0, "left_trigger": 0.0, "reverse": false}
	var first_drive := neutral_joy.duplicate(true)
	first_drive.right_trigger = 0.7
	var result: Dictionary = sampler.sample({"accelerate": true}, first_drive)
	_check("gamepad connection is exclusive and requires neutral", result.source == "gamepad"
		and result.throttle == 0.0 and not result.armed)
	result = sampler.sample({}, neutral_joy)
	_check("neutral gamepad sample arms", result.armed and result.throttle == 0.0)
	var drive_joy := {"connected": true, "device_id": 3, "left_x": 0.56,
		"right_trigger": 0.72, "left_trigger": 0.0, "reverse": false}
	result = sampler.sample({}, drive_joy)
	_check("left X and right trigger map to steering and throttle",
		absf(result.steering - ((0.56 - 0.12) / 0.88)) < 1.0e-12 and is_equal_approx(result.throttle, (0.72 - 0.04) / 0.96))
	drive_joy.left_trigger = 0.4
	result = sampler.sample({}, drive_joy)
	_check("left trigger brakes and cuts throttle", is_equal_approx(result.brake, (0.4 - 0.04) / 0.96) and result.throttle == 0.0)
	drive_joy.left_trigger = 0.0
	drive_joy.reverse = true
	result = sampler.sample({}, drive_joy)
	_check("B selects reverse", result.reverse and is_equal_approx(result.throttle, (0.72 - 0.04) / 0.96))
	var replacement := neutral_joy.duplicate(true)
	replacement.device_id = 4
	replacement.right_trigger = 0.8
	result = sampler.sample({}, replacement)
	_check("replacement controller must neutral-arm", not result.armed and result.throttle == 0.0)


func _test_modal_rearm_and_disconnect() -> void:
	var sampler = InputSampler.new()
	var neutral_joy := {"connected": true, "device_id": 1, "left_x": 0.0,
		"right_trigger": 0.0, "left_trigger": 0.0, "reverse": false}
	sampler.sample({}, neutral_joy)
	sampler.sample({}, neutral_joy)
	var drive_joy := neutral_joy.duplicate(true)
	drive_joy.right_trigger = 0.8
	var result: Dictionary = sampler.sample({}, drive_joy)
	_check("armed pad drives before modal", is_equal_approx(result.throttle, (0.8 - 0.04) / 0.96))
	result = sampler.sample({"blocked": true}, drive_joy)
	_check("modal stops gamepad controls", result.throttle == 0.0 and not result.armed)
	result = sampler.sample({}, drive_joy)
	_check("held trigger stays inhibited after modal", result.throttle == 0.0 and not result.armed)
	sampler.sample({}, neutral_joy)
	result = sampler.sample({}, drive_joy)
	_check("gamepad works again after neutral rearm", is_equal_approx(result.throttle, (0.8 - 0.04) / 0.96) and result.armed)
	result = sampler.sample({"accelerate": true}, {})
	_check("device loss outputs one neutral sample", result.throttle == 0.0 and result.source == "none")
	result = sampler.sample({"accelerate": true}, {})
	_check("keyboard cannot take over while key remains held", result.throttle == 0.0 and not result.armed)
	sampler.sample({}, {})
	result = sampler.sample({"accelerate": true}, {})
	_check("keyboard can take over after a neutral sample", result.throttle == 1.0 and result.source == "keyboard")


func _test_malformed_gamepad_fails_safe() -> void:
	var sampler = InputSampler.new()
	var neutral_joy := {"connected": true, "device_id": 5, "left_x": 0.0,
		"right_trigger": 0.0, "left_trigger": 0.0, "reverse": false}
	sampler.sample({}, neutral_joy)
	sampler.sample({}, neutral_joy)
	var bad_joy := neutral_joy.duplicate(true)
	bad_joy.right_trigger = NAN
	var result: Dictionary = sampler.sample({}, bad_joy)
	_check("nonfinite gamepad axis disarms to neutral", result.throttle == 0.0 and not result.armed)
	bad_joy.right_trigger = 1.5
	result = sampler.sample({}, bad_joy)
	_check("out-of-range gamepad axis disarms to neutral", result.throttle == 0.0 and not result.armed)


func _test_resting_deadzone_and_full_range() -> void:
	var sampler = InputSampler.new()
	var joy := {"connected": true, "device_id": 4, "left_x": 0.10,
		"right_trigger": 0.03, "left_trigger": 0.02, "reverse": false}
	for i in 4:
		var rest: Dictionary = sampler.sample({}, joy)
		_check("resting drift stays armed and exactly neutral, sample %d" % i,
			rest.armed and rest.throttle == 0.0 and rest.brake == 0.0 and rest.steering == 0.0)
	joy.left_x = -1.0
	joy.right_trigger = 1.0
	var full: Dictionary = sampler.sample({}, joy)
	_check("deadzone preserves full throttle and full left", full.throttle == 1.0 and full.steering == -1.0)
	joy.left_x = 1.0
	joy.left_trigger = 1.0
	full = sampler.sample({}, joy)
	_check("full brake overrides throttle and full right survives", full.brake == 1.0 and full.throttle == 0.0 and full.steering == 1.0)
	joy.left_x = 0.0
	joy.left_trigger = 0.041
	full = sampler.sample({}, joy)
	_check("brake just outside deadzone already cuts drive", full.brake > 0.0 and full.throttle == 0.0)
	joy.left_trigger = 0.0
	joy.right_trigger = 0.04
	full = sampler.sample({}, joy)
	_check("trigger deadzone boundary is exactly zero", full.throttle == 0.0)
	joy.right_trigger = -0.1
	full = sampler.sample({}, joy)
	_check("negative mapped trigger disarms instead of becoming neutral", not full.armed)
