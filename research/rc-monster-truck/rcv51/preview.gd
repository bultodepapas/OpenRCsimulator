## Record the spatial mixer from scripted inputs. No physics step or device latency measurement.
## At the end, feed the same force to wood, wire and metal with the engine stopped.
extends SceneTree

const Foley := preload("res://audio/car_foley.gd")
const Electric := preload("res://audio/electric_car_voice.gd")
const NitroPlayer := preload("res://audio/nitro_engine_audio.gd")
const Player := preload("res://audio/car_audio.gd")
const Body := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")
const DURATION := 11.0
var capture := AudioEffectCapture.new()
var prefix := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			prefix = arg.trim_prefix("--output=")
	_run.call_deferred()


func _run() -> void:
	root.audio_listener_enable_3d = true
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	capture.buffer_length = DURATION + 2.0
	AudioServer.add_bus_effect(0, capture)
	await create_timer(0.25).timeout
	for id in ["contact", "mt8-bisonte", "monster-car-2"]:
		if not await _capture(id):
			printerr("Preview failed for " + id + ". Supply a fresh absolute --output= prefix.")
			quit(1)
			return
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0)-1)
	print("PREVIEW_OK")
	quit()


func _capture(id: String) -> bool:
	var path := prefix + "-" + id + ".wav"
	if not prefix.is_absolute_path() or FileAccess.file_exists(path):
		return false
	var nitro := id == "monster-car-2"
	var model: Dictionary = Data.load_vehicle(id if nitro else "mt8-bisonte").model
	var player: Player = NitroPlayer.new() if nitro else Player.new()
	if not nitro:
		player.volume_db = -80.0 if id == "contact" else -9.0
		player.unit_size = 4.0
		player.max_distance = 50.0
		player.voice = Electric.new()
	var voice := player.voice
	player.position.z = -4.0
	root.add_child(player)
	var foley := Foley.new()
	player.add_child(foley)
	foley.prepare(false)
	var state := PackedFloat64Array()
	state.resize(Body.STATE_SIZE)
	var timer := Time.get_ticks_usec()
	var prev := 0.0
	var tick := 0
	capture.clear_buffer()
	while prev < DURATION:
		var t := (Time.get_ticks_usec() - timer) * 0.000001
		var speed := (9.0 + 1.5 * sin(t * 2.7)) * smoothstep(0.2, 1.3, t) * (1.0 - smoothstep(6.1, 6.9, t))
		var surface := "hard" if t < 1.65 or t > 5.6 else ("grass" if t < 2.6 else "rc_dirt")
		var slip := 4.0 if t > 1.2 and t < 1.45 else 0.0
		var wet := 0.6 if t > 4.65 and t < 5.65 else 0.0
		var mud := 0.85 if t > 4.1 and t < 5.1 else 0.0
		var duty := 0.66 if t > 0.2 and t < 3.5 else 0.0
		var telemetry := {"forward_speed_m_per_s": speed, "speed_m_per_s": speed, "surface_id": surface,
			"wheel_slip_speed_m_per_s": PackedFloat64Array([slip]), "wheel_in_contact": PackedByteArray([1, 1, 1, 1]),
			"environment": {"wheel_submersion": PackedFloat64Array([wet]), "wheel_mud": PackedFloat64Array([mud, mud, mud, mud])},
			"engine_running": t < 6.88, "fuel_kg": 0.1, "engine_rpm": 4500.0 + speed * 1900.0}
		while tick < int(t * 240):
			var air := tick >= 744 and tick < 868
			var load_n := 0.0 if air else (64.0 if tick in [868, 869] else 10.0)
			telemetry.wheel_load_n = PackedFloat64Array([load_n, load_n, load_n, load_n])
			telemetry.wall_normal_load_n = 220.0 if tick in [1704, 1920, 2160] else 0.0
			if voice.capture_contact(telemetry, 40.0):
				foley.wall_kind = "wood" if tick == 1704 else ("wire" if tick == 1920 else "rail")
			tick += 1
		for i in 4:
			state[Body.WHEEL_SPIN + i] = (speed + slip) / model.tire_radius_m
		if id != "contact":
			voice.set_wheels(state, model)
		player.observe(telemetry, {"throttle": duty}, false, true)
		foley.update_mix(voice, telemetry, t - prev)
		player.refill()
		prev = t
		await create_timer(0.013).timeout
	print("frames ", capture.get_frames_available(), " dropped ", capture.get_discarded_frames(), " events ", foley._cursor)
	player.free()
	var frames := capture.get_frames_available()
	if frames < 1 or capture.get_discarded_frames() != 0:
		return false
	var samples := capture.get_buffer(frames)
	var raw := PackedByteArray()
	raw.resize(2 * frames)
	var peak := 0.0
	for i in frames:
		var v := (samples[i].x + samples[i].y) * 0.5
		raw.encode_s16(2 * i, roundi(clampf(v, -1.0, 1.0) * 32767.0))
		peak = maxf(peak, absf(v))
	print("peak ", peak)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(AudioServer.get_mix_rate())
	wav.data = raw
	await create_timer(0.35).timeout
	return peak > 0.02 and peak < 1.0 and wav.save_to_wav(path) == OK
