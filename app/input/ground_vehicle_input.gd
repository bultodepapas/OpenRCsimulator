## Testable sampler for RC ground-vehicle controls. The caller owns Input polling and
## passes only normalized booleans/axes; this class never reads engine input state.
extends RefCounted

const STEERING_DEADZONE := 0.12
const TRIGGER_NEUTRAL := 0.04
## Allow the electric truck to change direction despite slight creep on uneven ground.
const REVERSAL_CRAWL_M_PER_S := 0.20

var _keyboard_armed := true
var _gamepad_armed := false
var _gamepad_was_connected := false
var _gamepad_device_id := -1
var _track_limit := 0.0
enum LeftSource { NONE, TRIGGER, STICK }
var _left_source := LeftSource.NONE


## Zero selects the normal throttle/steering layout. Only the tracked
## vehicle supplies its differential limit. Re-arm on either transition.
func set_track_limit(limit: float) -> void:
	_track_limit = limit
	_keyboard_armed = false
	_gamepad_armed = false


func independent_tracks() -> bool:
	return _track_limit > 0.0


## `keys`: accelerate, reverse, left, right, brake, blocked, focused.
## `joy`: connected, device_id, left_x (-1..1), right_trigger/left_trigger (0..1), reverse.
## Independent tracks add left_y/right_y, or right_forward/right_reverse on keys.
## Gamepad presence is exclusive. Connect, reconnect, focus/modal release and device loss all
## require a neutral sample before drive commands can pass through.
func sample(keys: Dictionary, joy: Dictionary) -> Dictionary:
	var blocked := _flag(keys, "blocked") or (keys.has("focused") and not _flag(keys, "focused"))
	if blocked:
		_keyboard_armed = false
		_gamepad_armed = false
		return _result("none", false)

	var connected := _flag(joy, "connected")
	if connected:
		var device_id := _integer(joy.get("device_id", -1), -1)
		if not _gamepad_was_connected or device_id != _gamepad_device_id:
			_gamepad_armed = false
			_gamepad_device_id = device_id
			_keyboard_armed = false
		_gamepad_was_connected = true
		var values := _validated_gamepad(joy)
		if device_id < 0 or values.is_empty():
			_gamepad_armed = false
			return _result("gamepad", false)
		if not _gamepad_armed:
			if _gamepad_is_neutral(values):
				_gamepad_armed = true
				_left_source = LeftSource.NONE
			return _result("gamepad", _gamepad_armed)
		var steer := _shape_steering(float(values.left_x))
		var throttle := _shape_trigger(float(values.right_trigger))
		var brake := _shape_trigger(float(values.left_trigger))
		if independent_tracks():
			# Hold the first active source until both return to neutral. A
			# resting finger on RT must not take over a moving left stick.
			var stick := -_shape_steering(values.left_y)
			if throttle == 0.0 and stick == 0.0:
				_left_source = LeftSource.NONE
			elif _left_source == LeftSource.NONE:
				_left_source = LeftSource.TRIGGER if throttle >= absf(stick) else LeftSource.STICK
			var lhs := stick if _left_source == LeftSource.STICK else (-throttle if values.reverse else throttle)
			return _tracks("gamepad", lhs, -_shape_steering(values.right_y), brake, _gamepad_is_neutral(values))
		if brake > 0.0:
			throttle = 0.0
		return {
			"throttle": throttle,
			"steering": steer,
			"brake": brake,
			"reverse": bool(values.reverse),
			"source": "gamepad",
			"armed": true,
		}

	if _gamepad_was_connected:
		_gamepad_was_connected = false
		_gamepad_device_id = -1
		_gamepad_armed = false
		_keyboard_armed = false
		return _result("none", false)

	var key_neutral := not _flag(keys, "accelerate") and not _flag(keys, "reverse") \
		and not _flag(keys, "left") and not _flag(keys, "right") and not _flag(keys, "brake")
	if independent_tracks():
		key_neutral = key_neutral and not _flag(keys, "right_forward") and not _flag(keys, "right_reverse")
	if not _keyboard_armed:
		if key_neutral:
			_keyboard_armed = true
		return _result("keyboard", _keyboard_armed)

	var forward := _flag(keys, "accelerate")
	var backward := _flag(keys, "reverse")
	var left := _flag(keys, "left")
	var right := _flag(keys, "right")
	var brake := 1.0 if _flag(keys, "brake") else 0.0
	if independent_tracks():
		return _tracks("keyboard", int(forward) - int(backward),
			int(_flag(keys, "right_forward")) - int(_flag(keys, "right_reverse")),
			brake, key_neutral, 0.4 if _flag(keys, "precision") else 1.0)
	var throttle := 1.0 if forward != backward and brake == 0.0 else 0.0
	var reverse := backward and not forward and brake == 0.0
	var steering := float(int(right) - int(left))
	return {
		"throttle": throttle,
		"steering": steering,
		"brake": brake,
		"reverse": reverse,
		"source": "keyboard",
		"armed": true,
		"input_neutral": key_neutral,
	}


## Invert the existing drive ± turn mixer. Scale both requests together when
## the differential reaches its limit so a stopped belt stays at zero demand.
## The session still records the same four normalized control channels.
func _tracks(source: String, lhs: float, rhs: float, brake: float, neutral: bool, rate := 1.0) -> Dictionary:
	var result := _result(source, true)
	result.input_neutral = neutral
	result.brake = brake
	if brake > 0.0:
		return result
	var turn := (lhs - rhs) * 0.5
	var scale := _track_limit / maxf(_track_limit, absf(turn))
	var drive := (lhs + rhs) * 0.5 * scale * rate
	result.throttle = absf(drive)
	result.reverse = drive < 0.0
	result.steering = clampf(turn / _track_limit, -1.0, 1.0) * rate
	result.track_left = lhs * rate
	result.track_right = rhs * rate
	return result


## The ESC turns more slowly than the throttle changes. During a one-sided
## launch, feeding the entire mean immediately would drive the idle belt too.
## Let the common part through and build the imbalance with the actual mixer.
func follow_track_mixer(controls: Dictionary, actual_steering: float, drive_scale := 1.0) -> void:
	if not controls.has("track_left") or drive_scale <= 0.0:
		return
	var turn := float(controls.steering) * _track_limit
	# The accepted servo includes damage. Compare in request space since the
	# session will apply the same loss to both channels after recording.
	var reached := clampf(signf(turn) * actual_steering / drive_scale, 0.0, 1.0) * _track_limit
	if turn == 0.0:
		return
	# Scale opposing commands as a pair. For same-direction travel, pass
	# the shared demand immediately and follow the differential on both
	# edges. A small analogue input must not reverse the slower track.
	if controls.track_left * controls.track_right < 0.0:
		controls.throttle *= reached / absf(turn)
	else:
		controls.throttle = clampf(controls.throttle - absf(turn) + reached, 0.0, 1.0)


## Condition the fresh device sample before the session records its effective
## command. A held request crosses into drive at crawl without a second press.
static func apply_direction(controls: Dictionary, forward_m_per_s: float, nitro: bool) -> void:
	var backward: bool = controls.reverse
	var opposing_speed := forward_m_per_s if backward else -forward_m_per_s
	var brake_requested := backward if nitro else opposing_speed > REVERSAL_CRAWL_M_PER_S
	if brake_requested:
		controls.brake = maxf(controls.brake, controls.throttle)
		controls.throttle = 0.0
		controls.reverse = false


func reset() -> void:
	_keyboard_armed = true
	_gamepad_armed = false
	_gamepad_was_connected = false
	_gamepad_device_id = -1


func _validated_gamepad(joy: Dictionary) -> Dictionary:
	var axes := ["left_x", "right_trigger", "left_trigger"]
	if independent_tracks():
		axes.append_array(["left_y", "right_y"])
	for key in axes:
		var value: Variant = joy.get(key, NAN)
		if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(value)) or absf(float(value)) > 1.0:
			return {}
	var left_x := float(joy.left_x)
	var right_trigger := float(joy.right_trigger)
	var left_trigger := float(joy.left_trigger)
	if right_trigger < 0.0 or left_trigger < 0.0:
		return {}
	if joy.has("reverse") and typeof(joy.reverse) != TYPE_BOOL:
		return {}
	return {"left_x": left_x, "right_trigger": right_trigger, "left_trigger": left_trigger,
		"left_y": joy.get("left_y", 0.0), "right_y": joy.get("right_y", 0.0),
		"reverse": _flag(joy, "reverse")}


func _gamepad_is_neutral(values: Dictionary) -> bool:
	var at_rest := absf(float(values.left_x)) <= STEERING_DEADZONE
	if independent_tracks():
		at_rest = absf(values.left_y) <= STEERING_DEADZONE and absf(values.right_y) <= STEERING_DEADZONE
	return at_rest \
		and float(values.right_trigger) <= TRIGGER_NEUTRAL \
		and float(values.left_trigger) <= TRIGGER_NEUTRAL \
		and not bool(values.reverse)


func _shape_steering(value: float) -> float:
	var magnitude := absf(value)
	if magnitude <= STEERING_DEADZONE:
		return 0.0
	return signf(value) * (magnitude - STEERING_DEADZONE) / (1.0 - STEERING_DEADZONE)


## Use the same rest region for arming and driving. Raw trigger noise must not
## become a command immediately after the one neutral sample that armed the pad.
func _shape_trigger(value: float) -> float:
	return maxf(0.0, (value - TRIGGER_NEUTRAL) / (1.0 - TRIGGER_NEUTRAL))


func _flag(source: Dictionary, key: String) -> bool:
	return source.get(key, false) == true


func _integer(value: Variant, fallback: int) -> int:
	return int(value) if typeof(value) == TYPE_INT else fallback


func _result(source: String, armed: bool) -> Dictionary:
	return {"throttle": 0.0, "steering": 0.0, "brake": 0.0, "reverse": false,
		"source": source, "armed": armed}
