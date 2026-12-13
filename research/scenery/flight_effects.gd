## SC-SKY-02. Exercise all study owners in one native stock flight. The sky-only
## and field captures separately check which of these submissions reach pixels.
## --player-balloon=classic|detailed|off exercises a menu-launched flight in Calm.
## Add --night-out=<fresh directory> to capture the first night burn from pilot height.
extends SceneTree

const FieldDetail := preload("res://render/field_detail_preferences.gd")
const MainScene := preload("res://main.tscn")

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
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--player-balloon="):
			model = arg.trim_prefix("--player-balloon=")
		elif arg.begins_with("--night-out="):
			night_out = arg.trim_prefix("--night-out=")
	if model not in ["", "classic", "detailed", "off"]:
		quit(1)
		return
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
		flight.start_choice = "runway"
		flight.weather_config = flight.FlightSession.WeatherConfig.preset("calm")
		flight.set_user_args(PackedStringArray())
	viewport.add_child(flight)
	for frame in 1200:
		if flight.startup_complete or not flight.startup_error.is_empty():
			break
		await process_frame
	var owner: Node3D = flight.get_node_or_null("AmbientSky")
	var ok: bool = flight.startup_complete
	if model == "off":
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
