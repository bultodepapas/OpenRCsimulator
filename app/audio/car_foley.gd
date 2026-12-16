## Shared car contact recordings. Continuous layers follow the car, transients stay at the hit.
extends Node3D

const Voice := preload("res://audio/car_voice.gd")
const Bank := preload("res://audio/powertrain_audio.gd")
const Splash := preload("res://audio/car_splash.gd")
const CLIP_DIR := "res://assets/audio/cars/"
const ROAD_LOOPS := ["hard", "grass", "dirt", "mud", "spray"]
const TRANSIENTS := ["shell", "rail", "resonance", "wire", "wood", "stones", "suspension", "rubber"]
const PITCH := [1.0, 0.96, 1.055, 0.985, 1.025]
const TRIM := {"hard": 0.37, "grass": 0.32, "dirt": 0.46, "mud": 0.60}
var wall_kind := "shell"
var _loops := {}
var _clips := {}
var _hits: Array[AudioStreamPlayer3D] = []
var _cursor := 0
var _bump_cooldown := 0.0
var _wall_cooldown := 0.0
var _active := false
var _skidding := false
var _entry: Splash


func prepare(has_wet_effects: bool) -> void:
	# Resolve the bank once on enabling audio. No file access during contact.
	for key: String in TRANSIENTS:
		_clips[key] = load(CLIP_DIR + key + ".wav")
	for key: String in ROAD_LOOPS:
		var path := "res://assets/audio/landing_gear/hard_roll.wav" if key == "hard" else CLIP_DIR + key + ".wav"
		var player := _player(false)
		player.stream = Bank.guarded_loop(load(path) as AudioStreamWAV)
		_loops[key] = player
	for i in 4:
		_hits.append(_player(true))
	# The wet-effects node already owns an entry player when installed.
	if not has_wet_effects:
		_entry = Splash.new()
		add_child(_entry)


func _player(fixed: bool) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.unit_size = 4.0
	player.max_distance = 50.0
	player.volume_db = -80.0
	player.top_level = fixed
	add_child(player)
	return player


func reset() -> void:
	if not _active:
		return
	_active = false
	for key: String in _loops:
		var player: AudioStreamPlayer3D = _loops[key]
		player.stop()
		player.volume_db = -80.0
	for hit in _hits:
		hit.stop()
		hit.stream = null
	if _entry != null:
		_entry.reset()
	_cursor = 0
	_bump_cooldown = 0.0
	_wall_cooldown = 0.0
	_skidding = false
	wall_kind = "shell"


func update_mix(voice: Voice, telemetry: Dictionary, dt: float) -> void:
	_active = true
	var wet := 0.0
	var mud := voice.mud_fraction
	var environment: Variant = telemetry.get("environment")
	if environment is Dictionary:
		wet = _peak(environment.get("wheel_submersion"))
		wet *= 1.0 - smoothstep(0.84, 0.99, Voice._number(environment.get("body_submersion")))
	var motion := clampf((absf(Voice._number(telemetry.get("speed_m_per_s"))) - 0.2) / 5.0, 0.0, 1.0)
	var spray := Splash.activity_for(telemetry)
	if _entry != null:
		_entry.update_entry(dt, telemetry, global_position)
	var pitch := 0.69 + 0.79 * sqrt(clampf(voice.roll_speed / 16.0, 0.0, 1.0))
	var dry := 1.0 - wet * 0.88
	var roll := maxf(voice.roll_level, voice.slip_level * 0.75) * dry
	var kind := voice.road_kind
	var blend := 1.0 - exp(-dt / 0.038)
	for key: String in _loops:
		var level := 0.0
		if key == "spray":
			level = 0.49 * spray
		elif key == "mud":
			level = TRIM.mud * roll * mud
		elif key == kind:
			level = TRIM[key] * roll * (1.0 - mud)
		_fade(_loops[key], level, 0.92 + 0.34 * motion if key == "spray" else pitch, blend)

	_wall_cooldown = maxf(0.0, _wall_cooldown - dt)
	_bump_cooldown = maxf(0.0, _bump_cooldown - dt)
	var strike := voice.wall_hit > 0.0 and _wall_cooldown <= 0.0
	if strike:
		var force := sqrt(voice.wall_hit)
		_hit("shell", 0.46 * force, 1.06)
		if wall_kind != "shell":
			_hit(wall_kind, 0.47 * force, 1.0)
		if wall_kind == "rail":
			_hit("resonance", 0.17 * force, 1.0)
		_wall_cooldown = 0.10
	# A simultaneous rail hit leaves one voice for suspension. Omit duplicate
	# shell and debris layers, and debounce subsequent chatter independently.
	var shell := 0.0 if voice.wall_hit > 0.0 else voice.shell_hit
	if voice.touchdown or (_bump_cooldown <= 0.0 and maxf(shell, voice.landing) > 0.0):
		var force := sqrt(maxf(shell, voice.landing))
		_hit("shell" if shell > voice.landing else "suspension", 0.51 * force, 1.12)
		if not strike and (kind == "dirt" or mud > 0.5):
			_hit("stones", 0.34 * force * dry, 1.13)
		_bump_cooldown = 0.13
	elif voice.takeoff and not strike and _bump_cooldown <= 0.0:
		_hit("suspension", 0.085, 1.52)
	if voice.slip_level < 0.2:
		_skidding = false
	elif voice.slip_level > 0.68 and not _skidding:
		_skidding = true
		if kind == "hard" and wet < 0.05 and mud < 0.05 and maxf(_wall_cooldown, _bump_cooldown) <= 0.0:
			_hit("rubber", 0.15 * voice.slip_level, 1.19)
	voice.clear_events()


static func _peak(values: Variant) -> float:
	var peak := 0.0
	if values is PackedFloat64Array:
		for value: float in values:
			if is_finite(value):
				peak = maxf(peak, value)
	return minf(1.0, peak)


static func _fade(player: AudioStreamPlayer3D, target: float, pitch: float, blend: float) -> void:
	if target == 0.0 and not player.playing:
		return
	var gain := lerpf(db_to_linear(player.volume_db), target, blend)
	if gain < 0.001:
		player.stop()
		player.volume_db = -80.0
		return
	player.volume_db = linear_to_db(gain)
	player.pitch_scale = lerpf(player.pitch_scale, pitch, blend) if player.playing else pitch
	if not player.playing:
		player.play()


func _hit(kind: String, gain: float, pitch: float) -> void:
	var player := _hits[_cursor % _hits.size()]
	player.stream = _clips[kind]
	player.pitch_scale = pitch * PITCH[_cursor % PITCH.size()]
	player.volume_db = linear_to_db(gain)
	player.global_position = global_position
	player.play()
	_cursor += 1
