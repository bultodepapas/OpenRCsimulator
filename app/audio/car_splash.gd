## One water entry per crossing. Sustained spray is mixed independently.
extends AudioStreamPlayer3D

const ONE := preload("res://assets/audio/cars/entry1.wav")
const TWO := preload("res://assets/audio/cars/entry2.wav")
var pulses := 0
var _wet := false
var _cooldown := 0.0


func _init() -> void:
	name = "WetTireSplashVoice"
	unit_size = 4.0
	max_distance = 30.0
	panning_strength = 0.7
	top_level = true


func reset() -> void:
	stop()
	stream = null
	stream_paused = false
	pulses = 0
	_wet = false
	_cooldown = 0.0


## Use the same accepted wheel observations with or without the visual droplet pool.
static func activity_for(telemetry: Dictionary) -> float:
	var env: Variant = telemetry.get("environment")
	if not env is Dictionary or env.get("ok", true) != true:
		return 0.0
	var immersion: Variant = env.get("wheel_submersion")
	if not immersion is PackedFloat64Array:
		return 0.0
	var slips: Variant = telemetry.get("wheel_slip_speed_m_per_s")
	var speed := absf(float(telemetry.get("speed_m_per_s", 0.0)))
	var movement := clampf((speed - 0.2) / 5.0, 0.0, 1.0)
	var peak := 0.0
	for i in mini(4, immersion.size()):
		var depth: float = immersion[i]
		if not is_finite(depth) or depth <= 0.0 or depth >= 0.98:
			continue
		var slip := 0.0
		if slips is PackedFloat64Array and i < slips.size() and is_finite(slips[i]):
			slip = clampf((absf(slips[i]) - 0.35) / 4.0, 0.0, 1.0)
		var exposed := 1.0 - smoothstep(0.84, 0.98, depth)
		peak = maxf(peak, sqrt(depth) * exposed * maxf(movement, slip))
	return peak * (1.0 - smoothstep(0.84, 0.99, float(env.get("body_submersion", 0.0))))


func update_entry(dt: float, telemetry: Dictionary, position_world: Vector3) -> void:
	_cooldown = maxf(0.0, _cooldown - dt)
	var env: Variant = telemetry.get("environment")
	var immersion: Variant = env.get("wheel_submersion") if env is Dictionary else null
	var depth := 0.0
	if immersion is PackedFloat64Array:
		for value: float in immersion:
			if is_finite(value):
				depth = maxf(depth, value)
	if depth < 0.005:
		_wet = false
	if _wet or depth < 0.035:
		return
	_wet = true
	var activity := activity_for(telemetry)
	if _cooldown > 0.0 or activity < 0.10:
		return
	global_position = position_world
	stream = ONE if pulses % 2 == 0 else TWO
	volume_db = lerpf(-11.0, -6.0, clampf(activity, 0.0, 1.0))
	pitch_scale = 1.12 if pulses % 2 == 0 else 1.04
	pulses += 1
	_cooldown = 0.38
	play()
