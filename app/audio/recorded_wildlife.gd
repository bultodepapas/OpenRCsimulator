## Recorded field layers. Keep one prefetched stream per eligible group and reuse
## two supplemental players. Bird phrases use the existing native mixer slots.
extends RefCounted

const Catalog = preload("res://audio/field_recordings.gd")
const ROOT := "res://assets/audio/field-recordings/"
const Variation = preload("res://audio/field_variation.gd")
const REGIONS := ["europe", "north-america", "colombia"]

var rng := RandomNumberGenerator.new()
var variation := Variation.new()
var banks: Dictionary = {}
var queued: Dictionary = {}
var pending: Dictionary = {}
var lengths: Dictionary = {}
var offsets: Dictionary = {}
var selected_length := 0.0
var selected_offset := 0.0
var sources: Dictionary = {}
var region := ""
var explicit_region := false
var _coordinates := Vector2(1000.0, 1000.0)
var insect: AudioStreamPlayer3D
var breeze: AudioStreamPlayer3D
var insect_wait := 0.0
var breeze_wait := 0.0
var insect_age := 0.0
var insect_length := 0.0
var breeze_age := 0.0
var breeze_length := 0.0
var breeze_family := ""
var pass_start := Vector3.ZERO
var pass_end := Vector3.ZERO
var insect_motion := false
var bird_max := PackedFloat64Array([0.0, 0.0, 0.0])
var bird_age := PackedFloat64Array([0.0, 0.0, 0.0])


func configure(owner: Node3D, bus: StringName, field: Dictionary, seed_value: int) -> void:
	rng.seed = seed_value ^ 0xAF17
	var configured := str(field.get("audio_region", ""))
	explicit_region = configured in REGIONS
	_set_region(configured if explicit_region else "europe")
	insect = _player(owner, bus, "InsectEncounter", 4.0, 80.0)
	breeze = _player(owner, bus, "FieldRustle", 9.0, 200.0)
	reset()


func select_region(latitude: float, longitude: float) -> void:
	if explicit_region or _coordinates == Vector2(latitude, longitude):
		return
	_coordinates = Vector2(latitude, longitude)
	if latitude >= -5 and latitude <= 14 and longitude >= -82 and longitude <= -66:
		_set_region("colombia")
	elif latitude >= 24 and latitude <= 83 and longitude >= -170 and longitude <= -50:
		_set_region("north-america")
	elif latitude >= 35 and latitude <= 72 and longitude >= -26 and longitude <= 45:
		_set_region("europe")
	else:
		_set_region("generic")


func _set_region(value: String) -> void:
	if value == region:
		return
	region = value
	queued.clear()
	_reap_finished()
	variation.clear()
	banks.clear()
	sources.clear()
	lengths.clear()
	offsets.clear()
	for row: Dictionary in Catalog.rows():
		var group := _group(row)
		if group.is_empty():
			continue
		var id := str(row.id)
		var path := ROOT + str(row.file)
		sources[id] = path
		lengths[path] = float(row.duration_s)
		offsets[path] = float(row.get("cue_offset_s", 0.0))
		var bank: PackedStringArray = banks.get(group, PackedStringArray())
		bank.append(id)
		banks[group] = bank
	_prime("bird")


func _group(row: Dictionary) -> String:
	var id := str(row.id)
	match str(row.family):
		"birds":
			if str(row.palette) != region:
				return ""
			match id:
				"nps_common_poorwill", "nps_spotted_owl": return "owl"
				"nps_common_raven": return "crow"
				"nps_dawn_chorus": return "dawn"
			return "bird"
		"insects":
			if str(row.palette) not in ["unassigned", region]:
				return ""
			if id in ["fs_662970", "fs_717891"]:
				return "mosquito"
			if id.begins_with("fs_") or id in ["nps_bee", "bsb_0101"]:
				return "buzz"
			if id in ["nps_grasshopper", "inat_23810", "inat_474332"]:
				return "meadow"
			return "cricket"
		"wind":
			return "storm" if id == "bsb_1450" else "wind"
		"fabric":
			return "soft_cloth" if id == "fs_330639" else "flag"
	return ""


func _player(owner: Node3D, bus: StringName, label: String, radius: float, reach: float) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.name = label
	voice.bus = bus
	voice.volume_db = -80.0
	voice.unit_size = radius
	voice.max_distance = reach
	owner.add_child(voice)
	return voice


func _prime(group: String) -> void:
	if not banks.has(group) or queued.has(group):
		return
	var id := variation.pick(group, banks[group], rng)
	var path: String = sources[id]
	queued[group] = path
	_reap_finished()
	if not pending.has(path) and pending.size() < 18:
		if ResourceLoader.load_threaded_request(path, "AudioStream") == OK:
			pending[path] = true


func _reap_finished() -> void:
	for path: String in pending.keys():
		if path not in queued.values() and ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			ResourceLoader.load_threaded_get(path)
			pending.erase(path)


func _take(group: String) -> AudioStream:
	_prime(group)
	selected_length = 0.0
	selected_offset = 0.0
	if not queued.has(group):
		return null
	var path: String = queued[group]
	selected_length = lengths[path]
	selected_offset = offsets[path]
	queued.erase(group)
	var stream: AudioStream
	if pending.has(path) and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
		stream = ResourceLoader.load_threaded_get(path) as AudioStream
		pending.erase(path)
	_prime(group)
	return stream


func bird(slot: int, species: String, dawn: bool) -> AudioStream:
	bird_max[slot] = 0.0
	var group := "dawn" if dawn and species == "bird" and banks.has("dawn") and rng.randf() < 0.18 else species
	var stream := _take(group)
	if selected_length > 0.0:
		bird_age[slot] = 0.0
		bird_max[slot] = minf(selected_length - selected_offset, rng.randf_range(4.0, 8.0))
	return stream


func apply_bird_fades(voices: Array[AudioStreamPlayer3D], first: int, dt: float, paused: bool) -> void:
	for i: int in bird_max.size():
		if bird_max[i] <= 0.0:
			continue
		if not paused:
			bird_age[i] += dt
		var remaining := bird_max[i] - bird_age[i]
		if remaining <= 0.0:
			voices[first+i].stop()
			bird_max[i] = 0.0
		else:
			voices[first+i].volume_db += linear_to_db(maxf(0.0001, smoothstep(0.0, 0.35, remaining) * smoothstep(0.0, 0.06, bird_age[i])))


func update(snapshot: Dictionary, dt: float, gain: float, grass: Array[Vector3], trees: Array[Vector3]) -> void:
	if insect == null or grass.is_empty():
		return
	if snapshot.has("latitude_deg") and snapshot.has("longitude_deg"):
		select_region(float(snapshot.latitude_deg), float(snapshot.longitude_deg))
	var paused := bool(snapshot.get("paused", false))
	insect.stream_paused = paused and gain <= 0.0
	breeze.stream_paused = insect.stream_paused
	var elapsed := 0.0 if paused else dt
	var listener: Vector3 = snapshot.get("listener", Vector3.ZERO)
	var wind := float(snapshot.get("field_wind_speed", snapshot.get("wind_speed", 0.0)))
	var sun := float(snapshot.get("sun_elevation", 45.0))
	var warmth := smoothstep(8.0, 20.0, float(snapshot.get("temperature_c", 15.0)))
	var insect_gain := warmth * (1.0 - smoothstep(3.0, 12.0, wind))
	insect_age += elapsed
	breeze_age += elapsed
	if insect_age < insect_length:
		if insect_motion:
			insect.global_position = pass_start.lerp(pass_end, insect_age / insect_length)
		_envelope(insect, insect_age, insect_length, gain * insect_gain * (0.08 if insect_motion else 0.14))
	else:
		if insect_length > 0.0:
			insect.stop()
			insect_length = 0.0
		insect_wait -= elapsed * insect_gain
		if insect_wait < 4.0 and not paused and insect_gain > 0.1:
			_prime("cricket" if sun < -2.0 else "meadow")
			_prime("mosquito" if sun < 15.0 else "buzz")
		if not paused and insect_wait <= 0.0 and insect_gain > 0.1 and listener.distance_squared_to(grass[0]) < 90.0 * 90.0:
			var group := "cricket" if sun < -2.0 else "meadow"
			insect_motion = rng.randf() < (0.12 if sun < -2.0 else 0.32)
			if insect_motion:
				group = "mosquito" if sun < 2.0 or (sun < 15.0 and rng.randf() < 0.45) else "buzz"
			var stream := _take(group)
			insect_wait = rng.randf_range(15.0, 32.0) if selected_length > 0.0 else 2.0
			if selected_length > 0.0:
				insect_age = 0.0
				insect_length = minf(selected_length, rng.randf_range(1.1, 2.5) if insect_motion else rng.randf_range(4.0, 9.0))
				pass_start = grass[rng.randi_range(0, grass.size()-1)]
				if insect_motion:
					var right: Vector3 = snapshot.get("listener_right", Vector3.RIGHT)
					if rng.randf() < 0.5:
						right = -right
					pass_start = listener - right * 3.0 + Vector3(0, 0.35, -1.0)
					pass_end = pass_start + right * 6.0
				_start(insect, stream, pass_start, insect_length)
	var gate := smoothstep(1.1, 8.0, wind)
	var flag_gate := smoothstep(1.1, 8.0, float(snapshot.get("flag_wind_speed", wind))) if snapshot.get("flag_source") is Vector3 else 0.0
	if breeze_age < breeze_length:
		if breeze_family == "flag":
			gate = flag_gate
		var position: Variant = snapshot.get("flag_source" if breeze_family == "flag" else "fabric_source")
		if breeze_family in ["flag", "soft_cloth"] and not position is Vector3:
			gate = 0.0
		_envelope(breeze, breeze_age, breeze_length, gain * gate * 0.20)
	else:
		if breeze_length > 0.0:
			breeze.stop()
			breeze_length = 0.0
		gate = maxf(gate, flag_gate)
		breeze_wait -= elapsed * gate
		if breeze_wait < 3.0 and not paused and gate > 0.05:
			_prime("storm" if wind >= 11.0 else "wind")
			if snapshot.get("flag_source") is Vector3:
				_prime("flag")
			if snapshot.get("fabric_source") is Vector3:
				_prime("soft_cloth")
		if not paused and breeze_wait <= 0.0 and gate > 0.05:
			var anchor := grass[0]
			breeze_family = "storm" if wind >= 11.0 else "wind"
			if not trees.is_empty():
				anchor = trees[rng.randi_range(0, trees.size()-1)]
			if flag_gate > 0.05 and rng.randf() < 0.4:
				breeze_family = "flag"
				anchor = snapshot.flag_source
			elif snapshot.get("fabric_source") is Vector3 and rng.randf() < 0.35:
				breeze_family = "soft_cloth"
				anchor = snapshot.fabric_source
			var stream := _take(breeze_family)
			breeze_wait = rng.randf_range(3.0, 10.0) if selected_length > 0.0 else 0.8
			if selected_length > 0.0:
				breeze_age = 0.0
				breeze_length = minf(selected_length, rng.randf_range(4.0, 12.0))
				_start(breeze, stream, anchor, breeze_length)


func _start(voice: AudioStreamPlayer3D, stream: AudioStream, anchor: Vector3, duration: float) -> void:
	var offset := rng.randf_range(0.0, maxf(0.0, selected_length - duration))
	voice.stream = stream
	if stream == null:
		return
	voice.volume_db = -80.0
	voice.global_position = anchor
	voice.play(offset)


func _envelope(voice: AudioStreamPlayer3D, age: float, length: float, gain: float) -> void:
	var edge := minf(0.4, length * 0.2)
	voice.volume_db = linear_to_db(maxf(0.0001, gain * smoothstep(0, edge, age) * smoothstep(0, edge, length-age)))


func reset() -> void:
	if insect != null:
		insect.stop()
		breeze.stop()
	insect_length = 0.0
	breeze_length = 0.0
	insect_wait = rng.randf_range(7, 21)
	breeze_wait = rng.randf_range(1, 5)
	bird_max.fill(0.0)


func detach() -> void:
	reset()
	_drain_queue()


func _drain_queue() -> void:
	for path: String in pending.keys():
		ResourceLoader.load_threaded_get(path)
	pending.clear()
	queued.clear()


func rebind(bus: StringName) -> void:
	if insect != null:
		insect.bus = bus
		breeze.bus = bus
