extends RefCounted

## HELI-15c. Eight calibrated, unmixed channels for the motor-inhibited HX stand.
## Each generation starts a new experiment with a level rig and no switch history.
const FBL := preload("res://physics/rotorcraft/sampled_fbl.gd")
const Lifecycle := preload("res://physics/rotorcraft/lifecycle.gd")
const FORMAT := "openrc-hx700-radio v1"
const FUNCTIONS := ["roll", "pitch", "drive", "yaw", "arm", "collective", "bank", "hold"]
const GYRO_HZ := 20.0
const SERVO_PERIOD := 2
const RATES := [4.0, 4.0, 4.0, 8.0]
const LAGS := [0.02, 0.02, 0.02, 0.01]

var _generation := -1
var _frame: FBL.Frame
var _axis := {}
var _scales := PackedFloat64Array()
var _bank := -1
var _arm_request := -1
var _hold_request := -1
var _armed := false
var _held := true
var _ready := false


func stop() -> void:
	_frame = null
	_bank = -1
	_arm_request = -1
	_hold_request = -1
	_armed = false
	_held = true
	_ready = false


func begin(raw: Dictionary, profile: Dictionary, generation: int) -> Dictionary:
	stop()
	if generation <= _generation:
		return _reject("expected a new receiver generation")
	_generation = generation
	if profile.size() != 4 or not profile.get("format") is String or profile.format != FORMAT \
			or not profile.get("input") is String or profile.input != "linear_unmixed_simulator_curves_and_rates" \
			or not profile.get("channel_order") is Array or profile.channel_order.size() != FUNCTIONS.size() \
			or not profile.get("rate_scales") is Array or profile.rate_scales.size() != 3:
		return _reject("expected a v1 linear unmixed profile with simulator curves, eight functions and three rate banks")
	_axis.clear()
	for role: Variant in profile.channel_order:
		if not role is String or role not in FUNCTIONS or _axis.has(role):
			return _reject("missing, duplicate or unknown function")
		_axis[role] = _axis.size()
	_scales.clear()
	for scale: Variant in profile.rate_scales:
		if typeof(scale) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(scale) or scale <= 0 or scale > 1:
			return _reject("expected a positive rate fraction up to one")
		_scales.append(scale)
	var start := FBL.begin(raw, generation, GYRO_HZ, SERVO_PERIOD,
		PackedFloat64Array(RATES), PackedFloat64Array(LAGS))
	if not start.ok:
		return _reject(start.message)
	_frame = start.frame
	return {ok = true}


## Retain a known endpoint through small fluctuations. An unknown or
## intermediate safety switch must never produce an arm or release edge.
static func _binary(value: float, previous: int) -> int:
	if value >= 0.8 or (previous == 1 and value >= 0.6):
		return 1
	if value <= -0.8 or (previous == 0 and value <= -0.6):
		return 0
	return -1


func _select_bank(value: float) -> int:
	if value <= -0.6 or (_bank == 0 and value < -0.4):
		return 0
	if value >= 0.6 or (_bank == 2 and value > 0.4):
		return 2
	if absf(value) <= 0.4 or _bank == 1:
		return 1
	return -1


## Any refused observation ends the run, including a failed mechanical solve.
## No caller can resume a stale continuation after loss or ambiguous input.
func sample(generation: int, tick: int, channels: PackedFloat64Array, gyro_tick: int,
		gyro_rad_s: PackedFloat64Array, phase_end_rad: float) -> Dictionary:
	if _frame == null or generation != _generation or channels.size() != FUNCTIONS.size():
		return _reject("inactive, replaced or incomplete receiver")
	for value: float in channels:
		if not is_finite(value) or absf(value) > 1.0:
			return _reject("invalid calibrated channel")
	var arm := _binary(channels[_axis.arm], _arm_request)
	var hold := _binary(channels[_axis.hold], _hold_request)
	var bank := _select_bank(channels[_axis.bank])
	if arm < 0 or hold < 0 or bank < 0:
		return _reject("ambiguous switch position")
	var sticks := PackedFloat64Array([-channels[_axis.pitch], channels[_axis.roll],
		channels[_axis.yaw], channels[_axis.collective]])
	var drive := 0.5 * (1.0 + channels[_axis.drive])
	# An accepted release requires zero drive, so it cannot start PI memory.
	var yaw_i_enabled := _armed and not _held and arm == 1 and hold == 0 and drive > 0.0
	var result := FBL.step(_frame, generation, tick, sticks, gyro_tick, gyro_rad_s,
		phase_end_rad, _scales[bank], yaw_i_enabled)
	if not result.ok:
		return _reject(result.message)

	# Evaluate pickup on the current curve and unscaled controls. A refused
	# edge is consumed, so centering later cannot complete a stale request.
	var pickup := drive == 0.0 and absf(result.requested_rad[0]) <= Lifecycle.PICKUP_TOLERANCE_RAD \
		and absf(sticks[0]) <= 0.05 and absf(sticks[1]) <= 0.05 and absf(sticks[2]) <= 0.05
	if arm == 0:
		_armed = false
	elif _ready and hold == 1 and pickup:
		_armed = true
	_ready = arm == 0 and hold == 1 and pickup
	if not _armed or hold == 1:
		_held = true
	elif _hold_request == 1 and pickup:
		_held = false
	_arm_request = arm
	_hold_request = hold
	_bank = bank
	_frame = result.frame
	result.erase("frame")
	result.radio = {generation = generation, input_tick = tick, channels = channels.duplicate(),
		sticks = sticks, bank = bank, rate_scale = _scales[bank], pickup = pickup,
		arm_requested = arm == 1, armed = _armed, hold_requested = hold == 1, held = _held,
		drive_requested = drive, drive_preview = drive if _armed and not _held else 0.0,
		yaw_i_enabled = yaw_i_enabled, motor_enabled = false}
	return result


func _reject(message: String) -> Dictionary:
	stop()
	return {ok = false, message = message, radio = {armed = false, held = true,
		drive_preview = 0.0, motor_enabled = false}}
