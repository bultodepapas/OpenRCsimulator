## Deterministic club scheduling and one real threaded resource handoff.
extends SceneTree

const Site = preload("res://audio/field_site_audio.gd")
const Recordings = preload("res://audio/field_recordings.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, reason: String) -> void:
	if not value:
		failures += 1
		printerr("FAIL ", reason)


func _run() -> void:
	var site := Site.new()
	root.add_child(site)
	var rows := Recordings.rows()
	site.configure(rows, [], {}, &"Master", 17)
	site.update_at(1.0, Vector3.ZERO, 1.0, 0.0, 1.0, false)
	_check(site.get_child_count() == 0, "Empty scenery allocates no voices")
	var parking := [{"id":"cars", "placements":[{"north":12.0, "east":5.0}]}]
	site.configure(rows, parking, {}, &"Master", 17)
	var listener := Vector3(5, 1, -12)
	var ears := AudioListener3D.new()
	root.add_child(ears)
	ears.global_position = listener
	ears.make_current()
	_check(site._clips.size() == 55, "All club records are indexed")
	_check(site._nearest("parking", listener).distance_to(listener) < 1.0, "Normalized NED placement")
	_check(site._plan_encounter(0.0, Vector3.ONE * 3000.0, 0.0).is_empty(), "Silent outside the site")
	var last_horn := -300.0
	var horns := 0
	var matched := 0
	for i in 500:
		var now := float(i * 21)
		site._sequence.clear()
		var visit := site._plan_encounter(now, listener, 0.0)
		var id := str(visit.clip)
		if str(site._clips[id].family) == "horns":
			_check(now - last_horn >= 300.0, "Horn cooldown")
			_check(not site._sequence.is_empty(), "Parking horn tied to a vehicle visit")
			last_horn = now
			horns += 1
		elif id == "fs_401558":
			_check(site._sequence[0].clip == "fs_401557", "Diesel shutdown uses matching vehicle")
			matched += 1
	_check(horns > 0 and horns < 50 and matched > 0, "Seed exercises rare horn and matched visits")
	site.reset()
	site.update_at(0.0, listener, 1.0, 0.0, 1.0, false)
	_check(site.get_child_count() == 2, "Two pooled spatial voices")
	site._next_event = 0.0
	site.update_at(0.1, listener, 0.0, 0.0, 1.0, false)
	_check(site._voices[0].clip.is_empty(), "Quiet parking at night")
	site._next_event = 0.0
	site.update_at(0.2, listener, 1.0, 0.0, 1.0, false)
	_check(not site._voices[0].path.is_empty(), "A scheduled voice requests an imported clip")
	var deadline := Time.get_ticks_msec() + 5000
	while not site._voices[0].path.is_empty() and Time.get_ticks_msec() < deadline:
		await create_timer(0.01).timeout
		site.update_at(0.3, listener, 1.0, 0.0, 1.0, false)
	_check(site._voices[0].player.stream != null, "Threaded clip handed to spatial player")
	await physics_frame
	await physics_frame
	site.update_at(0.3, listener, 1.0, 0.0, 1.0, true)
	_check(site._voices[0].player.stream_paused, "Pause freezes the voice")
	site._next_horn = 305.0
	site.update_at(0.3, listener, 1.0, 0.0, 0.0, true)
	_check(site._voices[0].player.stream != null and site._next_horn == 305.0, "Silent pause preserves the visit and horn cooldown")
	site.update_at(0.0, listener, 1.0, 0.0, 1.0, false)
	_check(site._voices[0].player.stream == null and site._sequence.is_empty(), "Rewind clears pending encounter")
	site.configure(rows, [{"id":"pit-shelters","placements":{"value":[[12,5,0]]}}], {}, &"Master", 17)
	site.update_at(2.0, listener, 0.0, 0.0, 1.0, false)
	_check(site._voices[1].clip.is_empty(), "Dry roof silent")
	site.update_at(7.0, listener, 0.0, 0.9, 1.0, false)
	_check(str(site._clips[site._voices[1].clip].palette) == "metal-roof", "Local precipitation activates roof")
	site.reset()
	site.free()
	ears.free()
	# Let the audio mixer retire stopped playbacks before Godot tears down ObjectDB.
	await create_timer(0.2, true, false, true).timeout
	if failures == 0: print("Field site audio checks passed")
	quit(1 if failures else 0)
