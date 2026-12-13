## SC-SKY-02. Exercise all study owners in one native stock flight. The sky-only
## and field captures separately check which of these submissions reach pixels.
## --player-balloon=classic|detailed|off exercises a menu-launched flight in Calm.
## Add --night-out=<fresh directory> to capture the first night burn from pilot height.
## --drift-out=<fresh directory> --drift-weather=steady|crosswind verifies a short
## live flight against a detached native pass, then captures that complete pass.
extends SceneTree

const FieldDetail := preload("res://render/field_detail_preferences.gd")
const MainScene := preload("res://main.tscn")
const DisplayColor := preload("res://render/viewport_color.gd")
const Weather := preload("res://sim/native/weather_adapter.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# The headless window is 64x64. Give the projection and LOD policy the
	# nominal raster explicitly even when the rendering device is a dummy.
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 1080)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var flight: Node = MainScene.instantiate()
	var model := ""
	var night_out := ""
	var drift_out := ""
	var drift_weather := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--player-balloon="):
			model = arg.trim_prefix("--player-balloon=")
		elif arg.begins_with("--night-out="):
			night_out = arg.trim_prefix("--night-out=")
		elif arg.begins_with("--drift-out="):
			drift_out = arg.trim_prefix("--drift-out=")
		elif arg.begins_with("--drift-weather="):
			drift_weather = arg.trim_prefix("--drift-weather=")
	if model not in ["", "classic", "detailed", "off"]:
		quit(1)
		return
	if not drift_out.is_empty() or not drift_weather.is_empty():
		if model not in ["classic", "detailed"] or not night_out.is_empty() or drift_weather not in ["steady", "crosswind"] \
				or not drift_out.is_absolute_path() or DirAccess.dir_exists_absolute(drift_out) \
				or DirAccess.make_dir_recursive_absolute(drift_out) != OK:
			printerr("Drift capture needs a player balloon, a wind preset and a fresh absolute --drift-out")
			quit(1)
			return
		root.disable_3d = true
		viewport.msaa_3d = Viewport.MSAA_DISABLED
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		DisplayColor.configure(viewport)
		flight.lighting_config = flight.LightingConfig.defaults()
		flight.lighting_config.mode = "astronomical"
		flight.lighting_config.local_seconds = 17 * 3600 + 20 * 60
	if not night_out.is_empty():
		if model not in ["classic", "detailed"] or DisplayServer.get_name() == "headless" \
				or not night_out.is_absolute_path() or DirAccess.dir_exists_absolute(night_out) \
				or DirAccess.make_dir_recursive_absolute(night_out) != OK:
			printerr("Night capture needs a balloon model, a rendered window and a fresh absolute directory")
			quit(1)
			return
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		flight.lighting_config = flight.LightingConfig.defaults()
		flight.lighting_config.mode = "astronomical"
		flight.lighting_config.local_seconds = 19 * 3600
	if model.is_empty():
		flight.set_user_args(PackedStringArray(["--quick-flight", "--ambient-study=combined", "--start=runway",
			"--physics-backend=native", "--weather=calm", "--sky=clear", "--soundscape=off", "--crash-effects=off"]))
	else:
		FieldDetail.apply(self, {balloon_model = model})
		flight.interactive_start = true
		# The trainer's idle runway support solve refuses the 5 m/s crosswind.
		flight.start_choice = "airborne" if drift_weather == "crosswind" else "runway"
		flight.weather_config = flight.FlightSession.WeatherConfig.preset("calm" if drift_weather.is_empty() else drift_weather)
		flight.set_user_args(PackedStringArray())
	viewport.add_child(flight)
	for frame in 1200:
		if flight.startup_complete or not flight.startup_error.is_empty():
			break
		await process_frame
	var owner: Node3D = flight.get_node_or_null("AmbientSky")
	var ok: bool = flight.startup_complete
	if not drift_out.is_empty():
		if not ok or owner == null:
			printerr("Club drift startup failed: ", flight.startup_error, " ambient owner=", owner)
		ok = ok and owner != null and await _drift(viewport, flight, owner, model, drift_weather, drift_out)
	elif model == "off":
		ok = ok and owner == null
	elif owner == null:
		ok = false
	elif ok:
		flight.session.sim.set_physics_process(false)
		flight.session.sim.set_process(false)
		flight.session.input_enabled = false
		var camera: Camera3D = flight._camera
		camera.global_position = Vector3(0, 1.7, 0)
		camera.look_at(Vector3(245, 105, -520), Vector3.UP)
		camera.fov = 50.0
		var tick: int = flight.session.sim.tick
		for step in 12:
			flight.session.sim.step()
		flight._present_ambient(true)
		ok = flight.session.stage_backend_identity().get("backend") == "native" \
			and owner._committed == tick + 12 and owner.last_failure.is_empty() \
			and owner._balloon.is_visible_in_tree() \
			and owner.submitted_draws > 0 and owner.submitted_draws <= 8
		if model.is_empty():
			ok = ok and owner._features == (owner.BALLOON | owner.TRAFFIC | owner.HABITAT) and owner._anchors.size() == 5
		else:
			var expected := "detailed_" if model == "detailed" else ""
			var mesh: Mesh = owner._balloon.get_child(0).mesh
			ok = ok and owner._features == owner.BALLOON and owner.submitted_draws == 1 \
				and mesh != null and owner._balloon._asset_prefix == expected \
				and (mesh as ArrayMesh).surface_get_array_index_len(0) == (1524 if model == "detailed" else 540) * 3
		print("SC-SKY combined ", JSON.stringify({tick = owner._committed, mask = owner._features,
			draws = owner.submitted_draws, balloon_visible = owner._balloon.is_visible_in_tree(),
			habitat_sites = owner._anchors.size(), backend = flight.session.stage_backend_identity()}))
		if ok and not night_out.is_empty():
			ok = await _capture_night(viewport, flight, owner, camera, night_out)
		owner._spare = 0
		flight._present_ambient(true)
		ok = ok and owner.submitted_draws == 0 and not owner.visible
	viewport.free()
	await process_frame
	print("SC-SKY combined flight ", "passed" if ok else "failed")
	quit(0 if ok else 1)


func _capture_night(viewport: SubViewport, flight: Node, owner: Node3D, camera: Camera3D, out: String) -> bool:
	flight.set_process(false)
	for layer: CanvasLayer in flight.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	for batch in 600:
		for step in 12:
			flight.session.sim.step()
		flight._present_ambient()
		if not owner.last_failure.is_empty():
			return false
		if not owner._balloon.visible:
			continue
		var glow: float = owner._balloon._material.get_shader_parameter("glow")
		if glow > 0.97:
			var sun: float = flight._lighting.solar.elevation_deg
			print("SC-BAL Club night ", JSON.stringify({tick = owner._committed, elevation = sun,
				draws = owner.submitted_draws, glow = glow}))
			for fov: float in [50.0, 8.0]:
				camera.fov = fov
				camera.look_at(owner._balloon.global_position + Vector3.DOWN * 2.5, Vector3.UP)
				flight._present_ambient(true)
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var image := viewport.get_texture().get_image()
				if image == null or image.save_png(out.path_join("club-%d.png" % int(fov))) != OK:
					return false
			return sun < -12.0 and owner.submitted_draws == 1
	return false


func _drift(viewport: SubViewport, flight: Node, owner: Node3D, model: String, wind: String, out: String) -> bool:
	var backend: Dictionary = flight.session.stage_backend_identity()
	if backend.get("backend") != "native" or owner._features != owner.BALLOON or not owner.last_failure.is_empty():
		return false
	flight.session.sim.set_physics_process(false)
	flight.session.sim.set_process(false)
	flight.session.input_enabled = false
	flight.set_process(false)
	flight.set_physics_process(false)
	for layer: CanvasLayer in flight.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	var eastward := wind == "steady"
	var duration_ticks := (330 if eastward else 54) * 240
	var camera: Camera3D = flight._camera
	camera.look_at(Vector3(0, 105, -520), Vector3.UP)
	camera.fov = 64.0 if eastward else 26.0
	var pilot_view := camera.global_transform
	# The first second really steps the installed RC airframe in the normal Club
	# scene. Match its native presentation to the detached route at the same tick.
	const LIVE_TICK := 252
	if flight.session.sim.tick > LIVE_TICK:
		return false
	while flight.session.sim.tick < LIVE_TICK:
		var before: int = flight.session.sim.tick
		flight.session.sim.step()
		if flight.session.sim.tick != before + 1:
			return false
	flight._present_ambient(true)
	if owner._committed != LIVE_TICK or not owner.last_failure.is_empty() or not owner._balloon.is_visible_in_tree():
		printerr("The Club flight did not publish the expected entry at tick ", LIVE_TICK)
		return false
	var live_position: Vector3 = owner._balloon.position
	var provider := Weather.provider_identity(flight.session)
	if not provider.get("ok", false):
		return false
	var native: RefCounted = ClassDB.instantiate(&"OpenRCNativeAmbient")
	var ticket: PackedInt64Array = owner._ticket.duplicate()
	var view: PackedFloat64Array = owner._view.duplicate()
	var id := PackedInt64Array([1, ticket[1], ticket[2], 0, owner.BALLOON, 0,
			owner._seed, owner._skin, owner._detail, ticket[3]])
	if not native.configure(id, provider.prepared_snapshot, PackedVector3Array()):
		return false
	ticket[5] = 0
	var samples: Array[Dictionary] = []
	var first := Vector3.ZERO
	var last := Vector3.ZERO
	var altitude_min := INF
	var altitude_max := -INF
	var rendered := DisplayServer.get_name() != "headless"
	# The presentation is 12 ticks behind its accepted endpoint. Draw the
	# surveyed boundaries at that cursor and check retirement after the drain.
	for at: int in [0, LIVE_TICK, duration_ticks / 4 + 12, duration_ticks / 2 + 12,
			3 * duration_ticks / 4 + 12, 99 * duration_ticks / 100 + 12, duration_ticks + 12]:
		while ticket[5] < at:
			var end := mini(at, ticket[5] + 12)
			if not native.accept(ticket[2], ticket[5] + 1, end):
				return false
			ticket[5] = end
		ticket[7] += 1
		var frame: Array = native.evaluate(ticket, view)
		if frame.size() != 5 or frame[0] != ticket:
			return false
		var data: PackedFloat64Array = frame[2]
		var elapsed_s := maxi(0, at - 12) / 240.0
		var row := {tick = at, elapsed_s = elapsed_s, draws = frame[1]}
		if data.is_empty():
			owner._balloon.hide()
			if frame[1] != 0 or owner._balloon.get_child(0).is_visible_in_tree() or at not in [0, duration_ticks + 12]:
				printerr("Missing visible drift packet at ", at)
				return false
		else:
			if frame[1] != 1 or data.size() != 10 or at in [0, duration_ticks + 12]:
				return false
			var pos := Vector3(data[0], data[1], data[2])
			var expected_e := -495.0 + 3.0 * elapsed_s if eastward else 0.0
			var expected_n := 520.0 if eastward else 655.0 - 5.0 * elapsed_s
			if absf(pos.x - expected_e) > 0.05 or absf(-pos.z - expected_n) > 0.05 or pos.y < 90.0 or pos.y > 115.0:
				printerr("Native drift position outside the surveyed path at ", elapsed_s, " s: ", pos)
				return false
			if at == LIVE_TICK:
				if live_position.distance_to(pos) > 0.001:
					printerr("Club and detached native positions differ at tick ", at)
					return false
				first = pos
			last = pos
			row.east_m = data[0]
			row.up_m = data[1]
			row.north_m = -data[2]
			row.coverage = data[7]
			var screen := camera.unproject_position(pos)
			row.pixel = [screen.x, screen.y]
			altitude_min = minf(altitude_min, pos.y)
			altitude_max = maxf(altitude_max, pos.y)
			owner.show()
			owner._balloon.publish(pos, Vector2(data[3], data[4]), data[5], data[6], data[7], int(data[8]), int(data[9]))
		if rendered:
			viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			var image := DisplayColor.display_image(viewport.get_texture().get_image(), viewport.use_hdr_2d)
			row.image = "club-%05d.jpg" % at
			if image == null or image.get_size() != viewport.size or image.save_jpg(out.path_join(row.image), 0.92) != OK:
				return false
		if not camera.global_transform.is_equal_approx(pilot_view):
			printerr("Pilot camera moved during drift capture")
			return false
		samples.append(row)
	var heading := fposmod(rad_to_deg(atan2(last.x - first.x, first.z - last.z)), 360.0)
	var report := {weather = wind, model = model, aircraft_start = flight.start_choice, session_backend = backend, live_match_tick = LIVE_TICK,
		scene = "Club; aircraft and sky held after live match; native balloon advanced at 240 Hz",
		fov_y_deg = camera.fov, pilot_xyz = [pilot_view.origin.x, pilot_view.origin.y, pilot_view.origin.z],
		resolution = [viewport.size.x, viewport.size.y],
		renderer = RenderingServer.get_current_rendering_method(), adapter = RenderingServer.get_video_adapter_name(),
		heading_deg_true = heading, sampled_altitude_range_m = [altitude_min, altitude_max], samples = samples}
	var file := FileAccess.open(out.path_join("drift.json"), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	return absf(heading - (90.0 if eastward else 180.0)) < 0.1 and altitude_max - altitude_min > 0.05
