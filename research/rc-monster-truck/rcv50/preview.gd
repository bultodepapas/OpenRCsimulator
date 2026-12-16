## Render both cars over the same flat-road commands. Mono before 3D attenuation.
extends SceneTree

const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")
const Vehicle := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Nitro := preload("res://physics/ground_vehicle/nitro_dynamics.gd")
const ElectricVoice := preload("res://audio/electric_car_voice.gd")
const NitroVoice := preload("res://audio/nitro_voice.gd")
const RATE := int(NitroVoice.RATE)
const TICKS := 240
const SECONDS := 9


func _initialize() -> void:
	var prefix := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			prefix = arg.trim_prefix("--output=")
	if not prefix.is_absolute_path() or not _drive(prefix, false) or not _drive(prefix, true):
		printerr("Car audio preview failed. Supply --output=/absolute/path/prefix")
		quit(1)
		return
	print("CAR_AUDIO_PREVIEW=pass")
	quit(0)


func _flat(_north: float, _east: float) -> Dictionary:
	return {"height_m": 0.0, "normal_ned": PackedFloat64Array([0.0, 0.0, -1.0]), "mu": 0.85, "rolling": 1.0}


func _drive(prefix: String, nitro: bool) -> bool:
	var id := "monster-car-2" if nitro else "mt8-bisonte"
	if FileAccess.file_exists(prefix + "-" + id + ".wav"):
		return false
	var model: Dictionary = Data.load_vehicle(id).model
	var weight := (float(model.sprung_mass_kg) + 4.0 * float(model.unsprung_mass_kg)) * 9.81
	var dynamics = Nitro if nitro else Vehicle
	var state: PackedFloat64Array = dynamics.initialize(model, _flat).state
	var voice: Variant = NitroVoice.new() if nitro else ElectricVoice.new()
	var samples := PackedByteArray()
	samples.resize(2 * RATE * SECONDS)
	var cursor := 0
	var costs := PackedInt64Array()
	var before := Vehicle.native_body_steps
	var engine_before := Nitro.native_midpoint_steps
	for tick in range(1, TICKS * SECONDS + 1):
		var t := float(tick - 1) / TICKS
		var throttle := 0.0
		if t >= 1.0 and t < 4.0:
			throttle = minf(1.0, (t - 1.0) * 0.9)
		elif t >= 5.0 and t < 6.0:
			throttle = 0.7
		var controls := {"throttle": throttle, "steering": 0.14 if t >= 4.0 and t < 4.6 else 0.0,
			"brake": 0.95 if t >= 6.0 and t < 8.5 else 0.0, "reverse": false}
		state = dynamics.step(state, model, controls, 1.0 / TICKS, _flat)
		var telemetry: Dictionary = dynamics.telemetry(state, model, _flat, controls)
		if not telemetry.ok:
			return false
		voice.capture_contact(telemetry, weight)
		if tick % 4 != 0:
			continue
		var count := roundi(float(tick * RATE) / TICKS) - cursor
		var start := Time.get_ticks_usec()
		voice.set_wheels(state, model)
		voice.observe(telemetry, controls, false, true)
		var block: PackedVector2Array = voice.render(count)
		costs.append(Time.get_ticks_usec() - start)
		for frame in block:
			if not is_finite(frame.x) or absf(frame.x) > NitroVoice.MAX_OUTPUT_PEAK:
				return false
			samples.encode_s16(cursor * 2, roundi(frame.x * 32767.0))
			cursor += 1
		if tick % TICKS == 0:
			print("%s t=%.1f v=%.2f m/s" % [id, float(tick) / TICKS, telemetry.speed_m_per_s])
	costs.sort()
	print("%s native body=%d midpoint=%d observe+render us p50=%d p95=%d" % [id,
		Vehicle.native_body_steps - before, Nitro.native_midpoint_steps - engine_before,
		costs[costs.size() >> 1], costs[int(costs.size() * 0.95)]])
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = samples
	return cursor == SECONDS * RATE and wav.save_to_wav(prefix + "-" + id + ".wav") == OK
