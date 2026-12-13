## SC-FLYBY. Requires the installed candidate and --fixed-fps 30. Exercise
## ordinary flight presentation and mixer ordering across the acoustic deadline.
extends SceneTree

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		root.content_scale_size = Vector2i(1920, 1080)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_run.call_deferred()


## Independently find the earliest pressure arrival among emission points
## on this particular segment. The sample spacing is below one accepted tick.
func _first_wave(route: PackedVector3Array, listener: Vector3, c: float) -> int:
	var duration := route[0].distance_to(route[1]) / 410.
	var earliest := INF
	for step in 1601:
		var fraction := step / 1600.
		var emitted := 12. + (fraction - .5) * duration
		var distance := listener.distance_to(route[0].lerp(route[1], fraction))
		earliest = minf(earliest, emitted + distance / c)
	return ceili(earliest * 240.)


func _run() -> void:
	var automatic := OS.get_cmdline_user_args().has("--automatic")
	var missed := OS.get_cmdline_user_args().has("--miss-crossing")
	var tracking := OS.get_cmdline_user_args().has("--track-stik")
	var restart := OS.get_cmdline_user_args().has("--restart-pass")
	var detailed := OS.get_cmdline_user_args().has("--detailed-blackbird")
	OS.set_environment("OPENRC_SCENERY_QUALITY", "balanced" if detailed else "low")
	var flight: Node = load("res://main.tscn").instantiate()
	var options := PackedStringArray(["--aircraft=jensen-das-ugly-stik-60", "--physics-backend=native",
		"--weather=calm", "--sky=clear", "--time_of_day=noon", "--ambient-study=blackbird",
		"--view=pilot", "--audio-seed=123"])
	var seed_arg := "--ambient-seed=1"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ambient-seed="):
			seed_arg = arg
	if not OS.get_cmdline_user_args().has("--random-route"):
		options.append(seed_arg)
	if automatic:
		options.remove_at(options.find("--ambient-study=blackbird"))
		options[options.find("--sky=clear")] = "--sky=classic"
		options.append_array(PackedStringArray(["--start=airborne", "--autozoom=0"]))
	elif tracking:
		options.append_array(PackedStringArray(["--start=airborne", "--autozoom=1"]))
	else:
		options.append_array(PackedStringArray(["--start=runway", "--autozoom=0",
			"--look_az=180" if missed else "--look_az=0", "--look_el=1.203", "--look_alt=1.7"]))
	flight.set_user_args(options)
	root.add_child(flight)
	while not flight.startup_complete:
		await process_frame
	flight.set_overlays_visible(false)
	if automatic:
		await _check_encounter(flight)
		return
	var sky: Node = flight._ambient_views.front() if not flight._ambient_views.is_empty() else null
	if sky == null or sky._passes == null or sky._passes._player == null:
		printerr("Blackbird flight or environment voice unavailable")
		quit(1)
		return
	if OS.get_cmdline_user_args().has("--reenter"):
		root.remove_child(flight)
		root.add_child(flight)
		await process_frame
		await process_frame
		if sky._passes._player == null:
			printerr("Blackbird voice missing after flight re-entry")
			quit(1)
			return
	var body: MeshInstance3D = sky._passes._blackbird
	var indices: int = body.mesh.surface_get_array_index_len(0)
	if indices != 17224 * 3:
		printerr("Unexpected Blackbird mesh for selected scene detail: %d indices" % indices)
		quit(1)
		return
	var route: PackedVector3Array = sky._native.blackbird_route()
	var center := route[0].lerp(route[1], .5)
	var heading := route[0].direction_to(route[1])
	if not tracking:
		# Exercise the real fixed pilot view looking into or away from the
		# selected corridor. Gameplay never points this camera at the visitor.
		var eye := Vector3(0, 1.7, 0)
		var bearing := rad_to_deg(atan2(center.x, -center.z))
		var elevation := rad_to_deg(atan2(center.y - eye.y, Vector2(center.x, center.z).length()))
		if sky._seed == 1:
			elevation = 1.203 # Historical north-facing 99 px baseline.
		flight._rig.look = Vector2(bearing + (180. if missed else 0.), elevation)
	var voice: AudioStreamPlayer = sky._passes._player
	var sim: Node = flight.session.sim
	# Advance only the uneventful lead-in. The crossing then goes through
	# normal accepted ticks, camera updates, native evaluations and audio.
	while sim.tick < 2399:
		var previous: int = sim.tick
		sim.step()
		if sim.tick == previous:
			printerr("Blackbird flight clock stopped before crossing")
			quit(1)
			return
		if sim.tick % 12 == 0:
			sky.flush()
	var window: Vector2i = sky._native.blackbird_tick_window()
	var previous_calls: int = sky.evaluations
	var idle_skipped := previous_calls == 0
	var first := -1
	var last := -1
	var sound_tick := -1
	var starts := 0
	var playing := false
	var length_px := 0.
	var closest := INF
	var aligned := true
	for frame in 600:
		await process_frame
		if sky._committed < window.x or sky._committed >= window.y:
			idle_skipped = idle_skipped and sky.evaluations == previous_calls and sky.submitted_draws == 0
		previous_calls = sky.evaluations
		if body.visible and sky.visible:
			if first < 0:
				first = sky._shown_tick
			last = sky._shown_tick
			aligned = aligned and body.global_basis.x.dot(heading) > .999
			var midpoint_distance := body.global_position.distance_to(center)
			if midpoint_distance < closest:
				closest = midpoint_distance
				var camera: Camera3D = flight._camera
				var tip := body.global_transform.basis.x * (body.mesh.get_aabb().size.x / 2.)
				length_px = camera.unproject_position(body.global_position + tip).distance_to(
					camera.unproject_position(body.global_position - tip))
		if voice.playing and not playing:
			sound_tick = sky._shown_tick
			starts += 1
		playing = voice.playing
		if sim.tick > 3500 or (restart and playing):
			break
	var width := root.get_visible_rect().size.x
	var due := _first_wave(route, flight._soundscape_audio.listener_position(), flight._soundscape_audio.sound_speed_mps())
	var ok: bool = starts == 1 and sound_tick >= due and sound_tick < due + 12 \
		and voice.bus == flight._soundscape_audio.soundscape.environment_bus() and aligned and idle_skipped
	if missed:
		ok = ok and sim.tick > 3500 and first == -1
	elif tracking:
		ok = ok and first >= 0 and last > first
	else:
		ok = ok and first >= 0 and first < 2880 and last > 2880 and length_px / width > 0.04
	print("Blackbird Club flight seed %d, route %s to %s, visible ticks %d..%d, length %.1f px / %.0f, audio starts %d at %d (due %d), bus %s" %
		[sky._seed, route[0], route[1], first, last, length_px, width, starts, sound_tick, due, voice.bus])
	if restart:
		var generation: int = sky._generation
		ok = ok and voice.playing
		flight.session.reset()
		ok = ok and not voice.playing
		await process_frame
		await process_frame
		ok = ok and sky._native != null and sky._generation != generation
		if not OS.get_cmdline_user_args().has("--random-route") and sky._native != null:
			ok = ok and sky._native.blackbird_route() == route
	flight.queue_free()
	await process_frame
	await process_frame
	if ok:
		print("SC-FLYBY integrated crossing passed")
	quit(0 if ok else 1)

## Install after setup so the check controls the independent lottery without
## exposing a production switch. The actual flight drives every accepted tick.
func _check_encounter(flight: Node) -> void:
	const AmbientSky := preload("res://scenery/ambient_sky.gd")
	var opts := preload("res://scenery/scenery.gd").options()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	assert(AmbientSky.install_flight(flight, {}, opts, "off", rng).is_empty())
	rng.seed = 2506 # First draw wins, 2 s delay, climbing route.
	assert(AmbientSky.install_flight(flight, {"ambient-draws": 0}, opts, "off", rng).is_empty())
	assert(AmbientSky.install_flight(flight, {capture = true}, opts, "off", rng).is_empty())
	assert(not ResourceLoader.has_cached("res://data/scenery/blackbird/detailed.glb"))
	var start: int = flight.session.sim.tick
	flight._ambient_views = AmbientSky.install_flight(flight, {}, opts, "classic", rng)
	assert(flight._ambient_views.size() == 2)
	var balloon: Node = flight._ambient_views[0]
	var visitor: Node = flight._ambient_views[1]
	assert(visitor._blackbird_first_tick == start + 2976 and visitor._seed == 1906125127)
	assert(balloon._seed == 0 and balloon._balloon != null)
	visitor.bind_flight_audio(flight._soundscape_audio)
	await visitor.finish_preparation()
	var route: PackedVector3Array = visitor._native.blackbird_route()
	var center := route[0].lerp(route[1], .5)
	flight._rig.look = Vector2(rad_to_deg(atan2(center.x, -center.z)), 18.)
	var visible := 0
	var starts := 0
	var playing := false
	var onset := -1
	for frame in 650:
		await process_frame
		if not is_instance_valid(visitor):
			break
		if visitor._observed < start + 2976:
			assert(visitor.evaluations == 0)
		if visitor._passes._blackbird.is_visible_in_tree():
			visible += 1
		if visitor._passes.pressure_playing() and not playing:
			starts += 1
			onset = visitor._shown_tick
		playing = visitor._passes.pressure_playing()
	var audio: Node = flight._soundscape_audio
	var due := start + 480 + _first_wave(route, audio.listener_position(), audio.sound_speed_mps())
	print("Automatic crossing visible frames %d, audio starts %d at %d (due %d)" % [visible, starts, onset, due])
	assert(visible > 0 and starts == 1 and onset >= due and onset < due + 12)
	# Dummy drains the audio on wall time even when --fixed-fps runs faster.
	var deadline := Time.get_ticks_msec() + 2000
	while is_instance_valid(visitor) and Time.get_ticks_msec() < deadline:
		await process_frame
	await process_frame
	print("Remaining views %d, balloon tick %d" % [flight._ambient_views.size(), balloon._committed])
	assert(flight._ambient_views == [balloon] and balloon._committed > start + 3744)
	# A fresh reservation must expire on reset. The balloon alone may rebind.
	rng.seed = 2506
	flight._ambient_views.append_array(AmbientSky.install_flight(flight, {}, opts, "off", rng))
	assert(flight._ambient_views.size() == 2)
	flight.session.reset()
	await process_frame
	await process_frame
	assert(flight._ambient_views == [balloon] and balloon._native != null)
	flight.queue_free()
	await process_frame
	await process_frame
	print("SC-FLYBY automatic encounter passed")
	quit()
