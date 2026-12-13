## SC-FLYBY. Requires the installed candidate and --fixed-fps 30. Exercise
## ordinary flight presentation and mixer ordering across the acoustic deadline.
extends SceneTree

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		root.content_scale_size = Vector2i(1920, 1080)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_run.call_deferred()


func _run() -> void:
	var missed := OS.get_cmdline_user_args().has("--miss-crossing")
	var tracking := OS.get_cmdline_user_args().has("--track-stik")
	var detailed := OS.get_cmdline_user_args().has("--detailed-blackbird")
	OS.set_environment("OPENRC_SCENERY_QUALITY", "balanced" if detailed else "low")
	var flight: Node = load("res://main.tscn").instantiate()
	var options := PackedStringArray(["--aircraft=jensen-das-ugly-stik-60", "--physics-backend=native",
		"--weather=calm", "--sky=clear", "--time_of_day=noon", "--ambient-study=blackbird",
		"--view=pilot", "--audio-seed=123"])
	if tracking:
		options.append_array(PackedStringArray(["--start=airborne", "--autozoom=1"]))
	else:
		options.append_array(PackedStringArray(["--start=runway", "--autozoom=0",
			"--look_az=180" if missed else "--look_az=0", "--look_el=1.203", "--look_alt=1.7"]))
	flight.set_user_args(options)
	root.add_child(flight)
	while not flight.startup_complete:
		await process_frame
	flight.set_overlays_visible(false)
	var sky: Node = flight._ambient_sky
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
	if (detailed and indices <= 752 * 3) or (not detailed and indices != 752 * 3):
		printerr("Unexpected Blackbird mesh for selected scene detail: %d indices" % indices)
		quit(1)
		return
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
	var first := -1
	var last := -1
	var sound_tick := -1
	var starts := 0
	var playing := false
	var length_px := 0.
	var closest_x := INF
	for frame in 600:
		await process_frame
		if body.visible and sky.visible:
			if first < 0:
				first = sky._shown_tick
			last = sky._shown_tick
			if absf(body.global_position.x) < closest_x:
				closest_x = absf(body.global_position.x)
				var camera: Camera3D = flight._camera
				var tip := body.global_transform.basis.x * (body.mesh.get_aabb().size.x / 2.)
				length_px = camera.unproject_position(body.global_position + tip).distance_to(
					camera.unproject_position(body.global_position - tip))
		if voice.playing and not playing:
			sound_tick = sky._shown_tick
			starts += 1
		playing = voice.playing
		if sim.tick > 3500:
			break
	var width := root.get_visible_rect().size.x
	var ok: bool = first < 2880 and first >= 0 and last > 2880 and length_px / width > 0.04 \
		and starts == 1 and sound_tick >= 3036 and sound_tick <= 3048 \
		and voice.bus == flight._soundscape_audio.soundscape.environment_bus()
	if tracking:
		ok = first >= 0 and last > first and starts == 1 and sound_tick >= 3036 and sound_tick <= 3048
	if missed:
		ok = sim.tick > 3500 and first == -1 and starts == 0
	print("Blackbird Club flight visible ticks %d..%d length %.1f px / %.0f, audio starts %d at %d, bus %s" %
		[first, last, length_px, width, starts, sound_tick, voice.bus])
	flight.queue_free()
	await process_frame
	await process_frame
	if ok:
		print("SC-FLYBY integrated crossing passed")
	quit(0 if ok else 1)
