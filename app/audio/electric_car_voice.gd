## Brushless motor and gears. The original 8:1 audio reduction and spectral
## orders are presentation estimates. Wheel rates and braking come from physics.
extends "res://audio/car_voice.gd"

const REDUCTION := 8.0
const SIZE := 4096
# Precompute the motor, gear mesh and braking waveforms together.
static var _tables := {}
var _table: PackedVector3Array
var _reduction: float
var _limit_hz: float

var shaft_hz := 0.0
var _phase := 0.0
var _target_hz := 0.0
var _load := 0.0
var _brake := 0.0
var _drive_gain := 0.0
var _gear_gain := 0.0
var _brake_gain := 0.0
var _no_load_speed := 0.0
var _brake_capacity := 0.0
var _reverse_scale := 0.0


func _init(reduction := REDUCTION, pinion_teeth := 14) -> void:
	_reduction = reduction
	_limit_hz = minf(700.0, 0.49 * RATE / (pinion_teeth + 1))
	if _tables.has(pinion_teeth):
		_table = _tables[pinion_teeth]
		return
	_table.resize(SIZE + 1)
	for i in SIZE:
		var angle := TAU * i / SIZE
		var motor := 0.57 * sin(2.0 * angle) + 0.26 * sin(6.0 * angle) + 0.17 * sin(12.0 * angle)
		var mesh := sin(pinion_teeth * angle) * (0.65 + 0.35 * sin(angle))
		_table[i] = Vector3(motor, mesh, sin(6.0 * angle))
	_table[SIZE] = _table[0]
	_tables[pinion_teeth] = _table


func set_wheels(state: PackedFloat64Array, model: Dictionary) -> void:
	super(state, model)
	_no_load_speed = _number(model.get("drive_torque_fade_rad_s"))
	_brake_capacity = _number(model.get("brake_torque_per_wheel_nm"))
	_reverse_scale = _number(model.get("reverse_torque_fraction"))


func _observe_motor(telemetry: Dictionary, controls: Dictionary) -> void:
	var reverse := bool(controls.get("reverse", false))
	var duty := clampf(_number(controls.get("throttle")), 0.0, 1.0)
	var damage: Variant = telemetry.get("damage")
	if damage is Dictionary:
		duty *= clampf(_number(damage.get("drive_scale", 1.0)), 0.0, 1.0)
	var mean_spin := 0.0
	_load = 0.0
	for spin in _spin:
		mean_spin += absf(spin) / Body.CORNER_COUNT
		var aligned := -spin if reverse else spin
		var emf := maxf(0.0, aligned) / _no_load_speed if _no_load_speed > 0.0 else 0.0
		_load += maxf(0.0, duty - emf) / Body.CORNER_COUNT
	if reverse:
		_load *= clampf(_reverse_scale, 0.0, 1.0)
	# Keep mesh sidebands below Nyquist even with anomalous spin.
	_target_hz = minf(mean_spin * _reduction / TAU, _limit_hz)
	_brake = 0.0
	var torques: Variant = telemetry.get("wheel_brake_torque_n_m")
	if torques is PackedFloat64Array and _brake_capacity > 0.0:
		for torque: float in torques:
			_brake += absf(_number(torque)) / (Body.CORNER_COUNT * _brake_capacity)
		_brake = minf(1.0, _brake)


func reset_output_fade() -> void:
	super()
	_drive_gain = 0.0
	_gear_gain = 0.0
	_brake_gain = 0.0
	shaft_hz = _target_hz


func _render_motor(output: PackedVector2Array) -> void:
	var speed := smoothstep(0.6, 14.0, _target_hz)
	if speed == 0.0 and _drive_gain + _gear_gain + _brake_gain < 0.00001:
		shaft_hz = 0.0
		return
	var drive := speed * (0.035 + 0.15 * sqrt(_load))
	var gear := speed * (0.012 + 0.016 * minf(_target_hz / 160.0, 1.0) + 0.028 * _load)
	var brake := speed * 0.056 * _brake
	var alpha := 1.0 - exp(-1.0 / (0.007 * RATE))
	for i in output.size():
		shaft_hz += alpha * (_target_hz - shaft_hz)
		_drive_gain += alpha * (drive - _drive_gain)
		_gear_gain += alpha * (gear - _gear_gain)
		_brake_gain += alpha * (brake - _brake_gain)
		var x := _phase * SIZE
		var lo := int(x)
		var wave := _table[lo].lerp(_table[lo + 1], x - lo)
		var sample := _drive_gain * wave.x + _gear_gain * wave.y + _brake_gain * wave.z
		output[i] = Vector2(sample, sample)
		_phase += shaft_hz / RATE
		if _phase >= 1.0:
			_phase -= 1.0
