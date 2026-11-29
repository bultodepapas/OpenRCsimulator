## Presentation-only club encounters, rain and lake beds. Positions are render metres.
extends Node3D

const Variation = preload("res://audio/field_variation.gd")
const Frames = preload("res://render/frames.gd")
const Recordings = preload("res://audio/field_recordings.gd")
const GROUP_ANCHORS := {
	"cars": "parking", "pits-workers": "bench", "access-track": "cycle",
	"village": "road", "countryside-hamlet": "road",
	"car-park": "gravel", "worn-parking-door": "grass", "pavilion": "wood",
	"pit-shelters": "roof", "shade-trees": "canopy", "church": "stone",
	"cows": "cattle", "countryside-cows": "cattle", "sheep": "sheep",
	"tractor": "tractor", "farm-tractor": "tractor",
}
const RANGE_M := {"parking": 100.0, "road": 155.0, "cycle": 45.0, "bench": 34.0, "gravel": 30.0,
	"grass": 28.0, "wood": 18.0, "canopy": 26.0, "stone": 18.0, "gate": 30.0,
	"cattle": 170.0, "sheep": 105.0, "tractor": 240.0, "roof": 18.0, "shore": 45.0}
const FIRST_HONK_END := {"bsb_0850": 0.52, "bsb_0968": 0.48, "bsb_0969": 0.7}

class Voice:
	var player := AudioStreamPlayer3D.new()
	var path := ""
	var clip := ""
	var kind := ""
	var start_s := 0.0
	var duration := 0.0
	var offset := 0.0
	var level_db := 0.0
	var requested_s := 0.0

var _voices: Array[Voice] = []
var _anchors := {}
var _clips := {}
var _banks := {}
var _pick := Variation.new()
var _rng := RandomNumberGenerator.new()
var _bus: StringName
var _next_event := 0.0
var _next_bed := 0.0
var _last := -1.0
var _last_rain := -100.0
var _next_horn := 0.0
var _sequence: Array[Dictionary] = []
var _sequence_due := 0.0


func configure(rows: Array, groups: Array, lake: Dictionary, bus: StringName, seed_value: int = 4102026) -> void:
	reset()
	_clips.clear()
	_banks.clear()
	_anchors.clear()
	rebind(bus)
	_rng.seed = seed_value
	for group: Dictionary in groups:
		var id := str(group.get("id", ""))
		var place := str(GROUP_ANCHORS.get(id, ""))
		if id.contains("-gate-"):
			place = "gate"
		if place.is_empty():
			continue
		var points: Variant = group.get("placements", group.get("points", []))
		if points is Dictionary:
			points = points.get("value", [])
		for p: Variant in points:
			var ne: Vector2
			if p is Dictionary and p.has("north") and p.has("east"):
				ne = Vector2(p.north, p.east)
			elif p is Vector2:
				ne = p
			elif p is Array and p.size() >= 2:
				ne = Vector2(p[0], p[1])
			else:
				continue
			_add_anchor(place, Frames.ned_to_render([ne.x, ne.y, -0.9]))
	var shore: PackedFloat64Array = lake.get("shoreline_ne_m", PackedFloat64Array())
	for i in range(0, shore.size() - 1, 2):
		_add_anchor("shore", Frames.ned_to_render([shore[i], shore[i+1], lake.get("water_level_down_m", 0.0)]))
	for row: Dictionary in rows:
		var bank := _bank_for(row)
		if bank.is_empty():
			continue
		var id := str(row.id)
		_clips[id] = row
		var ids: PackedStringArray = _banks.get(bank, PackedStringArray())
		ids.append(id)
		_banks[bank] = ids


func rebind(bus: StringName) -> void:
	_bus = bus
	for v in _voices:
		v.player.bus = bus


func _add_anchor(kind: String, point: Vector3) -> void:
	if not _anchors.has(kind):
		_anchors[kind] = PackedVector3Array()
	_anchors[kind].append(point)


func _bank_for(row: Dictionary) -> String:
	var id := str(row.id)
	match str(row.family):
		"horns": return "road-horn" if row.palette == "road" else "horn"
		"parking":
			if id in ["bsb_1524", "bsb_1526"]: return "door"
			if id == "fs_401557": return "shutdown"
			return "parking"
		"road": return "cycle" if row.palette == "cycle" else "road"
		"pits": return "bench"
		"footpaths": return str(row.palette)
		"pasture":
			if id == "bsb_2343": return "sheep"
			return "cattle" if row.palette == "livestock" else "tractor"
		"shelter": return str(row.palette)
		"shore": return "shore"
	return ""


func reset() -> void:
	for v in _voices:
		v.player.stop()
		v.player.stream = null
		v.player.stream_paused = false
		v.clip = "" # A pending threaded request is collected before this slot is reused.
	_pick.clear()
	_sequence.clear()
	_last = -1.0
	_last_rain = -100.0
	_next_horn = 0.0


func _exit_tree() -> void:
	for v in _voices:
		if not v.path.is_empty():
			ResourceLoader.load_threaded_get(v.path)
			v.path = ""


func _nearest(kind: String, listener: Vector3) -> Vector3:
	var best := Vector3.INF
	var limit := float(RANGE_M.get(kind, 0.0)) ** 2
	for point: Vector3 in _anchors.get(kind, PackedVector3Array()):
		var d := point.distance_squared_to(listener)
		if d < limit:
			limit = d
			best = point
	return best


func _ensure_voices() -> void:
	if not _voices.is_empty():
		return
	for index in 2:
		var v := Voice.new()
		v.player.name = "ClubEncounter" if index == 0 else "LocalWeatherOrShore"
		v.player.bus = _bus
		v.player.max_db = -6.0
		v.player.unit_size = 7.0
		add_child(v.player)
		_voices.append(v)


func update_at(now: float, listener: Vector3, daylight: float, rain: float, gain: float, paused: bool) -> void:
	if _anchors.is_empty() or _clips.is_empty() or AudioServer.get_bus_index(_bus) < 0:
		if _last >= 0: reset()
		return
	if _last >= 0.0 and now < _last: reset()
	if paused:
		for v in _voices:
			# A 3D play request can still await the next physics audio update.
			v.player.volume_db = -80.0
			v.player.stream_paused = true
		return
	if gain <= 0.0001:
		if _last >= 0.0: reset()
		return
	if _last < 0.0:
		_next_event = now + _rng.randf_range(12.0, 40.0)
		_next_bed = now
	_last = now
	_ensure_voices()
	for v in _voices:
		if v.player.stream_paused: v.player.stream_paused = false
	if rain > 0.03: _last_rain = now
	for v in _voices:
		_tick_voice(v, now, listener, gain, rain)
	var event := _voices[0]
	if event.clip.is_empty() and event.path.is_empty():
		if not _sequence.is_empty() and now >= _sequence_due:
			var next := _sequence.pop_front() as Dictionary
			if daylight > 0.1 and listener.distance_to(next.point) < float(RANGE_M[next.place]):
				_play(event, next.clip, next.place, next.point, now)
			else:
				_sequence.clear()
		elif _sequence.is_empty() and now >= _next_event:
			_next_event = now + _rng.randf_range(28.0, 95.0)
			if daylight > 0.1:
				var visit := _plan_encounter(now, listener, rain)
				if not visit.is_empty(): _play(event, visit.clip, visit.place, visit.point, now)
	var bed := _voices[1]
	if bed.clip.is_empty() and bed.path.is_empty() and now >= _next_bed:
		_next_bed = now + _rng.randf_range(1.0, 3.0)
		_local_bed(bed, now, listener, rain)


func _choose(bank: String) -> String:
	return _pick.pick(bank, _banks.get(bank, PackedStringArray()), _rng)


func _plan_encounter(now: float, listener: Vector3, rain: float) -> Dictionary:
	var places := PackedStringArray()
	for key: String in _anchors:
		if key in ["shore", "roof", "canopy"] or not _nearest(key, listener).is_finite(): continue
		places.append(key)
	if places.is_empty(): return {}
	var place := _pick.pick("encounter", places, _rng)
	var point := _nearest(place, listener)
	var bank := place
	if place == "gravel" and rain > 0.1: bank = "wet-gravel"
	if place == "grass" and rain > 0.1: bank = "mud"
	elif place == "grass" and _nearest("canopy", point).is_finite() and _rng.randf() < 0.2:
		bank = "leaves"
	var clip := _choose(bank)
	if place in ["parking", "road"] and now >= _next_horn and _rng.randf() < 0.09:
		var vehicle_clip := clip
		clip = _choose("horn" if place == "parking" else "road-horn")
		_next_horn = now + 300.0
		if place == "parking":
			_follow(vehicle_clip, place, point)
			if vehicle_clip == "fs_401558": _follow("fs_401557", place, point)
	elif place == "parking":
		if clip == "fs_401558": _follow("fs_401557", place, point)
		elif clip in ["bsb_0188", "bsb_0847"]: _follow(_choose("door"), place, point)
	elif clip.begins_with("oga_step_"):
		for step in _rng.randi_range(2, 4):
			_follow(clip if bank == "gravel" else _choose(bank), place, point)
	return {"clip": clip, "place": place, "point": point}


func _follow(clip: String, place: String, point: Vector3) -> void:
	if _clips.has(clip): _sequence.append({"clip": clip, "place": place, "point": point})


func _local_bed(v: Voice, now: float, listener: Vector3, rain: float) -> void:
	var roof := _nearest("roof", listener)
	if roof.is_finite() and (rain > 0.03 or now - _last_rain < 9.0):
		_play(v, _choose("metal-roof" if rain > 0.03 else "gutter"), "roof", roof, now)
		return
	var tree := _nearest("canopy", listener)
	if tree.is_finite() and rain > 0.03:
		_play(v, _choose("foliage"), "canopy", tree, now)
		return
	var shore := _nearest("shore", listener)
	if shore.is_finite(): _play(v, _choose("shore"), "shore", shore, now)


func _play(v: Voice, clip: String, place: String, point: Vector3, now: float) -> void:
	if not _clips.has(clip): return
	var row: Dictionary = _clips[clip]
	var path := Recordings.ROOT + str(row.file)
	if ResourceLoader.load_threaded_request(path, "AudioStream") != OK:
		if v == _voices[0]: _sequence.clear()
		return
	v.path = path
	v.requested_s = now
	v.clip = clip
	v.kind = place
	v.player.global_position = point
	v.player.max_distance = RANGE_M[place]
	v.level_db = -13.0 if place in ["road", "shore", "roof", "canopy"] else -8.0
	var length_s := float(row.duration_s)
	var is_bed := v == _voices[1]
	v.duration = minf(length_s, _rng.randf_range(10.0, 23.0) if is_bed else 45.0)
	v.duration = minf(v.duration, float(FIRST_HONK_END.get(clip, length_s)))
	v.offset = _rng.randf_range(0.0, maxf(0.0, length_s - v.duration)) if is_bed else 0.0
	v.player.panning_strength = 0.35 if row.channels == 2 else 1.0


func _tick_voice(v: Voice, now: float, listener: Vector3, gain: float, rain: float) -> void:
	if not v.path.is_empty():
		var state := ResourceLoader.load_threaded_get_status(v.path)
		if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return
		var stream := ResourceLoader.load_threaded_get(v.path) as AudioStream if state != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE else null
		v.path = ""
		if stream == null or v.clip.is_empty() or now - v.requested_s > 2.0:
			if v == _voices[0]: _sequence.clear()
			v.clip = ""
			return
		v.player.stream = stream
		v.start_s = now
		v.player.volume_db = -80.0 if v == _voices[1] else v.level_db + linear_to_db(gain)
		v.player.play(v.offset)
		if v == _voices[0]:
			_sequence_due = now + v.duration + _rng.randf_range(0.15, 0.45)
			_next_event = maxf(_next_event, _sequence_due + _rng.randf_range(15.0, 45.0))
	if v.clip.is_empty(): return
	var age := maxf(now - v.start_s, 0.0)
	var remain := v.duration - age
	if v == _voices[1]:
		if (v.kind == "roof" or v.kind == "canopy") and rain <= 0.03 and v.clip != "fs_180948":
			v.duration = minf(v.duration, age + 0.7)
		if v.clip == "fs_180948" and now - _last_rain > 9.0: v.duration = minf(v.duration, age + 0.7)
	if remain <= 0.0 or not v.player.playing or listener.distance_to(v.player.global_position) > v.player.max_distance:
		v.player.stop()
		v.player.stream = null
		v.clip = ""
		return
	var ramp := minf(1.0, remain / minf(0.7, v.duration * 0.15))
	if v == _voices[1]: ramp *= minf(1.0, age / 0.8)
	v.player.volume_db = v.level_db + linear_to_db(maxf(0.0001, gain * ramp))
