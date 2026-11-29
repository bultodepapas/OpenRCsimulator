extends SceneTree

const FieldSounds = preload("res://audio/recorded_wildlife.gd")
const Wildlife = preload("res://audio/wildlife.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(value: bool, label: String) -> void:
	if not value:
		push_error(label)
		failures += 1


func _run() -> void:
	var field := Node3D.new()
	root.add_child(field)
	var layer := FieldSounds.new()
	layer.configure(field, &"Master", {}, 31883)
	var all_ids := {}
	for location: Vector2 in [Vector2(48, 4), Vector2(42, -100), Vector2(5, -75)]:
		layer.select_region(location.x, location.y)
		all_ids.merge(layer.sources)
		check(layer.banks.has("bird"), "Expected regional songbirds")
	check(all_ids.size() == 74, "All 74 natural field recordings must have an eligible group")
	check(layer.region == "colombia" and layer.banks.bird.size() == 8, "Colombian morning bank")
	var prior := ""
	for i: int in 10:
		var path: String = layer.queued.bird
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await process_frame
		var stream := layer.bird(0, "bird", false)
		check(stream != null and stream.resource_path != prior, "Loaded nonrepeating regional bird")
		if stream != null:
			prior = stream.resource_path
			check(prior.contains("/colombia/"), "Bird source matches field region")
	var grass: Array[Vector3] = [Vector3(-4.0, 0.2, 3.0), Vector3(4.0, 0.2, 3.0)]
	var trees: Array[Vector3] = [Vector3(7.0, 3.0, -8.0)]
	var air := {listener = Vector3.ZERO, listener_right = Vector3.RIGHT, temperature_c = 24.0,
		field_wind_speed = 3.0, flag_wind_speed = 9.0, flag_source = Vector3(3.0, 5.0, 3.0),
		sun_elevation = -6.0}
	var heard_cricket := false
	var heard_pass := false
	var heard_flag := false
	for step: int in 15000:
		layer.update(air, 0.1, 1.0, grass, trees)
		if layer.insect.playing:
			heard_cricket = heard_cricket or not layer.insect_motion
			heard_pass = heard_pass or (layer.insect_motion and absf(layer.pass_end.x - layer.pass_start.x) > 5.0)
		heard_flag = heard_flag or (layer.breeze_family == "flag" and layer.breeze.playing)
		if heard_cricket and heard_pass and heard_flag:
			break
		if step % 50 == 0:
			await process_frame
	check(heard_cricket and heard_pass and heard_flag, "Warm dusk schedules recorded crickets, a stereo crossing and flag flutter")
	layer.reset()
	air.temperature_c = 0.0
	air.field_wind_speed = 0.0
	air.flag_wind_speed = 0.0
	for step: int in 200:
		layer.update(air, 0.1, 1.0, grass, trees)
	check(not layer.insect.playing and not layer.breeze.playing, "Cold still field suppresses seasonal insects and flutter")
	layer.select_region(-30, 145)
	check(not layer.banks.has("bird"), "Unmapped region retains stock songbirds")
	var day := Wildlife.new()
	var evening := Wildlife.new()
	var durations := {bird = [1.0, 1.0], crow = [1.0, 1.0], owl = [1.0, 1.0], dog = [1.0, 1.0]}
	day.configure(durations, 91)
	evening.configure(durations, 91)
	day.advance({morning = true, sun_elevation = 5.0}, 0.1, 2)
	evening.advance({morning = false, sun_elevation = 5.0}, 0.1, 2)
	check(day.timers.bird < evening.timers.bird, "Songbirds become eligible sooner at sunrise than sunset")
	layer.detach()
	field.free()
	# AudioServer retires stopped 3D playbacks on the mixer thread.
	await create_timer(0.2, true, false, true).timeout
	if failures == 0:
		print("Recorded wildlife integration passed")
	quit(int(failures != 0))
