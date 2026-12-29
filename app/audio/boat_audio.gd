## RCB-07. The native mixer resamples the baked voices. This adapter only
## sets targets from accepted motion and the current listener, once per draw.
extends RefCounted

const Acoustics := preload("res://audio/soundscape_model.gd")
const BANK := "res://assets/audio/boats/"
const SPLASH := "res://assets/audio/cars/entry1.wav"
const SLAP := "res://assets/audio/cars/entry2.wav"
const SERVO := "res://assets/audio/mechanical/servo_standard_loop.wav"
const TILLER := "res://assets/audio/mechanical/servo_high_torque_loop.wav"

var motor: AudioStreamPlayer3D
var prop: AudioStreamPlayer3D
var wash: AudioStreamPlayer3D
var servo: AudioStreamPlayer3D
var splash: AudioStreamPlayer3D
var strike: AudioStreamPlayer3D
var _float_hit: AudioStreamWAV
var _ground_hit: AudioStreamWAV
var _slap: AudioStreamWAV
var _entry: AudioStreamWAV
var _manta: bool
var _nitro: bool
var _tick := 0
var _rudder := 0.0
var _rate := 0.0
var _gain := 1.0
var _pitch := 1.0
var _dt := 0.0
var _voices: Array[AudioStreamPlayer3D] = []


func _init(scene: Node3D, hull: Node3D, manta: bool, nitro: bool) -> void:
	_manta = manta
	_nitro = nitro
	var stern := 0.367 if manta else 0.18
	var engine := "two_stroke" if nitro else "outboard" if manta else "sprint"
	motor = _voice(hull, "Drive", BANK + engine + ".wav", stern * 0.84 if manta else 0.045)
	prop = _voice(hull, "BladePass", BANK + "prop.wav", stern)
	wash = _voice(hull, "Planing", BANK + "wash.wav", stern * 0.48)
	servo = _voice(hull, "Steering", TILLER if manta else SERVO, 0.12)
	# Keep transients at the point of contact as the hull bounces away.
	splash = _voice(scene, "WaterEntry")
	strike = _voice(scene, "HullStrike")
	_float_hit = load(BANK + "float.wav")
	_ground_hit = load(BANK + "ground.wav")
	_slap = load(SLAP)
	_entry = load(SPLASH)


func _voice(parent: Node3D, label: String, path := "", aft := 0.0) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = label
	player.position.z = aft
	player.panning_strength = 0.72
	player.volume_db = -80.0
	if not path.is_empty():
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		var loop := load(path) as AudioStreamWAV
		if loop.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			# The shared servo bank also supplies non-looping voices.
			loop = loop.duplicate() as AudioStreamWAV
			loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
			loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
		player.stream = loop
	else:
		player.unit_size = 3.5
		player.max_db = -3.0
	parent.add_child(player)
	_voices.append(player)
	return player


func reset() -> void:
	for voice in _voices:
		voice.stop()
		voice.volume_db = -80.0
	_tick = 0
	_rudder = 0.0
	_rate = 0.0


func _layer(voice: AudioStreamPlayer3D, level: float, ratio: float) -> void:
	var target := level * _gain
	var current := db_to_linear(voice.volume_db)
	var time_constant := 0.021 if target > current else 0.061
	var gain := lerpf(current, target, 1.0 - exp(-_dt / time_constant))
	if gain < 0.0008 and target < 0.0008:
		if voice.playing:
			voice.stop()
		voice.volume_db = -80.0
		return
	var pitch := clampf(ratio * _pitch, 0.055, 3.0)
	voice.volume_db = linear_to_db(maxf(0.0001, gain))
	if not voice.playing:
		voice.pitch_scale = pitch
		voice.play()
	else:
		voice.pitch_scale = lerpf(voice.pitch_scale, pitch, 1.0 - exp(-_dt / 0.026))


func present(tick: int, step: float, paused: bool, slow: bool, listener: Vector3,
		velocity: Vector3, rpm: float, drive: Dictionary, rudder: float,
		immersion: float, wet_speed: float, skid: float) -> void:
	if tick < _tick:
		reset()
	for voice in _voices:
		if voice.stream_paused != paused:
			voice.stream_paused = paused
			# A pending 3D start has no mixer stream to pause yet.
			if paused and not voice.stream_paused and voice.playing:
				voice.stop()
	if paused:
		return
	var elapsed := (tick - _tick) * step
	if elapsed > 0.0:
		_rate = absf(rudder - _rudder) / elapsed
		_rudder = rudder
		_tick = tick
	_dt = minf(elapsed, 0.1)
	var source := motor.global_position
	# Follow views supply zero relative velocity. Camera cuts cannot make
	# a Doppler spike. The near field is bounded even on the deck.
	_gain = 1.0 / sqrt(1.0 + source.distance_squared_to(listener) / 36.0)
	_pitch = Acoustics.doppler(source, listener, velocity, Vector3.ZERO) * (0.25 if slow else 1.0)
	var shaft := clampf(rpm / 19000.0, 0.0, 1.2)
	var engine_rpm := rpm
	if _nitro:
		engine_rpm = float(drive.rpm) if drive.running else 0.0
	var load_factor := clampf(float(drive.fuel_ml_s) / 0.36 if _nitro else
			float(drive.current) / (38.0 if _manta else 10.0), 0.0, 1.0)
	var drive_gain := (0.19 + 0.39 * load_factor) if _nitro else shaft * (0.095 + 0.28 * load_factor)
	_layer(motor, drive_gain * smoothstep(300.0, 2600.0, engine_rpm), engine_rpm / 12000.0)
	var blades := 3.0 if _manta else 2.0
	_layer(prop, 0.36 * shaft * sqrt(immersion), rpm * blades / 24000.0)
	var speed := clampf(wet_speed / 10.0, 0.0, 1.0)
	var spray := speed * (0.33 + 0.14 * clampf(skid, 0.0, 1.0))
	# A partially immersed disc throws spray even at low hull speed.
	spray += 0.16 * shaft * 4.0 * immersion * (1.0 - immersion)
	_layer(wash, spray, 0.72 + 0.45*speed + 0.09*shaft)
	var movement := smoothstep(0.11, 2.8, _rate)
	_layer(servo, 0.42 * movement, 0.75 + 0.36 * movement)


func _hit(voice: AudioStreamPlayer3D, clip: AudioStreamWAV, point: Vector3,
		level: float, pitch: float, slow: bool) -> void:
	voice.stop()
	voice.stream = clip
	voice.position = point
	voice.volume_db = linear_to_db(level)
	voice.pitch_scale = pitch * (0.25 if slow else 1.0)
	voice.play()


func landing(point: Vector3, closing: float, slow: bool) -> void:
	var strength := clampf(closing / 2.5, 0.0, 1.0)
	_hit(splash, _slap, point, 0.10 + 0.64 * strength, 1.46 - 0.42 * strength, slow)


func contact(point: Vector3, speed: float, buoy: bool, slow: bool) -> void:
	var strength := clampf(speed / 8.0, 0.0, 1.0)
	_hit(strike, _float_hit if buoy else _ground_hit, point, 0.10 + strength * 0.66,
			1.16 - 0.32 * strength, slow)
	_hit(splash, _entry, point, 0.16 + strength * 0.60, 1.24 if buoy else 0.94, slow)
