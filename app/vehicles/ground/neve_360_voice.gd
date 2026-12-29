## Two R4 transmissions in one spatial emitter. CarVoice mixes the road and
## impacts once. Each side has its own brushless shaft, spur mesh and belt.
extends "res://audio/car_voice.gd"

const Electric := preload("res://audio/electric_car_voice.gd")
const REDUCTION := (81.0 / 16.0) * (72.0 / 18.0)
const DOGS := 12.0 # 14 mm shoe pitch, 168 mm of belt travel per sprocket turn.
var shafts: Array[Electric] = [Electric.new(REDUCTION, 16), Electric.new(REDUCTION, 16)]
var _belts: Array[Belt] = [Belt.new(0.0, 47123), Belt.new(0.19, 87139)]
var _turn := 0.0
var _side_weight := 0.0
var _drive_capacity := 0.0
var _scrub_speed := 0.0


class Belt extends RefCounted:
	var support := 0.0
	var slip := 0.0
	var _phase: float
	var _seed: int
	var _gain := 0.0
	var _ring := 0.0
	var _previous := 0.0

	func _init(offset: float, seed_value: int) -> void:
		_phase = offset
		_seed = seed_value

	func reset() -> void:
		_gain = 0.0
		_ring = 0.0
		_previous = 0.0

	func mix(output: PackedVector2Array, shaft: Electric, hardness: float) -> void:
		# Integrate the same speed ramp as Electric. The output gear passes
		# six teeth per shoe. The short case resonance stays at a fixed pitch.
		var hz := shaft.shaft_hz
		shaft._render_motor(output)
		var moving := smoothstep(1.0, 19.0, shaft._target_hz)
		if moving == 0.0 and _gain == 0.0 and shaft.shaft_hz == 0.0:
			return
		var alpha := 1.0 - exp(-1.0 / (0.007 * RATE))
		var pole := exp(-1.0 / (0.0015 * RATE))
		var resonator := 2.0 * pole * cos(TAU * 740.0 / RATE)
		var mesh := 0.013 + 0.025 * maxf(shaft._load, shaft._brake)
		# A free track still runs over the sprocket. A loaded shoe adds a
		# sharper strike on pavement, softened on turf and in mud.
		var knock := 0.004 + (0.006 + 0.012 * hardness + 0.005 * slip) * support
		for i in output.size():
			hz += alpha * (shaft._target_hz - hz)
			_gain = move_toward(_gain, moving, FADE_STEP)
			_phase += hz * DOGS / (REDUCTION * RATE)
			var strike := 0.0
			if _phase >= 1.0:
				_phase -= 1.0
				# Vary strike energy, never the cadence or the shaft speed.
				_seed = (_seed * 1103515245 + 12345) & 0x7fffffff
				strike = knock * (0.72 + 0.56 * float(_seed) / 2147483647.0)
			var ring := resonator * _ring - pole * pole * _previous + strike
			_previous = _ring
			_ring = ring
			var angle := TAU * _phase
			var belt := 0.022 * sin(angle) + mesh * sin(6.0 * angle) + ring
			var sample := 0.78 * output[i].x + _gain * belt
			output[i] = Vector2(sample, sample)
		if _gain == 0.0:
			reset()


func _init() -> void:
	# The two rotors have no shared electrical phase.
	shafts[1]._phase = 0.063


func set_wheels(state: PackedFloat64Array, model: Dictionary) -> void:
	super(state, model)
	_turn = clampf(state[Body.STEER] / model.max_steer_angle_rad, -1.0, 1.0) * model.track_steer_fraction
	_side_weight = (0.5 * model.sprung_mass_kg + 2.0 * model.unsprung_mass_kg) * model.gravity_m_per_s2
	_drive_capacity = 2.0 * model.drive_torque_per_wheel_nm
	_scrub_speed = model.track_scrub_speed_m_per_s
	for i in 2:
		shafts[i].set_wheels(state, model)
		shafts[i]._spin.fill(_spin[i])


func _observe_motor(telemetry: Dictionary, controls: Dictionary) -> void:
	var drive := _number(controls.get("throttle")) * (-1.0 if controls.get("reverse", false) else 1.0)
	var damage: Variant = telemetry.get("damage")
	var scale := clampf(_number(damage.get("drive_scale", 1.0)), 0.0, 1.0) if damage is Dictionary else 1.0
	var contacts: Variant = telemetry.get("wheel_in_contact")
	var neutral := drive == 0.0 and _number(controls.get("steering")) == 0.0
	for i in 2:
		var command := (drive + (_turn if i == 0 else -_turn)) / maxf(1.0, absf(drive) + absf(_turn))
		if neutral or _number(controls.get("brake")) > 0.0:
			command = 0.0
		var shaft := shafts[i]
		shaft._observe_motor(telemetry, {"throttle": absf(command), "reverse": command < 0.0})
		var load_n := 0.0
		var traction := 0.0
		var brake := 0.0
		var slip := 0.0
		for corner: int in [i, i + 2]:
			brake += absf(_corner(telemetry.get("wheel_brake_torque_n_m"), corner))
			if not contacts is PackedByteArray or corner >= contacts.size() or not contacts[corner]:
				continue
			var weight := _corner(telemetry.get("wheel_load_n"), corner)
			if weight <= 0.0:
				continue
			load_n += weight
			traction += _corner(telemetry.get("wheel_longitudinal_force_n"), corner)
			slip = maxf(slip, absf(_corner(telemetry.get("wheel_slip_speed_m_per_s"), corner)))
		# Ground reaction at the sprocket is a load cue, not a motor torque measurement.
		if command != 0.0 and _drive_capacity > 0.0:
			shaft._load = maxf(shaft._load, scale * minf(1.0, absf(traction) * _radius / _drive_capacity))
		if shaft._brake_capacity > 0.0:
			shaft._brake = minf(1.0, brake / (2.0 * shaft._brake_capacity))
		_belts[i].support = sqrt(clampf(load_n / _side_weight, 0.0, 1.5)) if _side_weight > 0.0 else 0.0
		_belts[i].slip = smoothstep(0.025, _scrub_speed, slip) if _scrub_speed > 0.025 else 0.0


static func _corner(values: Variant, index: int) -> float:
	return _number(values[index]) if values is PackedFloat64Array and index < values.size() else 0.0


func reset_output_fade() -> void:
	super()
	for shaft in shafts:
		shaft.reset_output_fade()
	for belt in _belts:
		belt.reset()


func _render_motor(output: PackedVector2Array) -> void:
	var hardness := (1.0 if road_kind == "hard" else (0.55 if road_kind == "dirt" else 0.15)) * (1.0 - mud_fraction)
	# Pivot scrub occurs well below car skid speeds, including a locked belt sliding sideways.
	for belt in _belts:
		_scrub = maxf(_scrub, (0.055 + 0.023 * hardness) * belt.support * belt.slip)
	var right := PackedVector2Array()
	right.resize(output.size())
	_belts[0].mix(output, shafts[0], hardness)
	_belts[1].mix(right, shafts[1], hardness)
	for i in output.size():
		output[i] = (output[i] + right[i]) * 0.5
