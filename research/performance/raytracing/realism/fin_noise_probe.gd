## F.1. Hold the D.3 factory Stik close-up on the regular editor. Compare the
## same three sample patterns with one ray term changed at a time.
extends SceneTree


class Flight extends "res://main.gd":
	# Ambient and specular rays per pixel. The sun stays at High's 16 rays.
	const ARMS := {
		"baseline": [4, 1], "no_ambient": [0, 1], "no_specular": [4, 0], "sun_only": [0, 0],
		"ambient8": [8, 1], "specular2": [4, 2], "repeat": [4, 1],
	}
	const PATTERNS := [0, 7, 19]
	const EXPECTED := {
		"enabled": true, "active": true, "engine_scene": true, "engine_shadow_ownership": true,
		"debug_flags": 0, "engine_error": "", "pending_builds": 0, "blas_failed": 0,
		"samples": 16, "ambient_range": 5.0, "ambient_strength": 1.0,
		"specular_range": 2.5, "specular_max_roughness": 0.25, "specular_strength": 1.0, "specular_hit_color": true,
	}
	var display_file := ""

	func _saved_display_path() -> String:
		return display_file

	func _fail(message: String) -> void:
		printerr("F.1 fin noise: ", message)
		get_tree().quit(2)

	func _sample(folder: String, arm: String, pattern: int, report: Dictionary) -> String:
		var label := "%s_%d" % [arm, pattern]
		_ray_tracing.capture_sample = pattern
		for draw in 6:
			await RenderingServer.frame_post_draw
		var flight := _ray_tracing_status()
		var engine: Dictionary = flight.engine_status
		if flight.state != "ACTIVE" or not flight.owns_aircraft or not flight.engine_owns_casters or _shadow.visible \
				or flight.admission.effective_mode != "full" or flight.admission.effective_quality != "high" \
				or not flight.static.whole_field.live or not _ray_tracing.cues_settled() or session.sim.tick != 0 \
				or engine.has("surface_table_available") or engine.get("tlas_instances", 0) <= 0 or engine.get("traced_instances", 0) <= 0:
			return "Unconfirmed regular Full scene at " + label
		var expected := EXPECTED.merged({"ambient_samples": ARMS[arm][0], "specular_samples": ARMS[arm][1], "frame_index": pattern})
		for key: String in expected:
			if engine.get(key) != expected[key]:
				return "%s expected %s = %s, saw %s" % [label, key, expected[key], engine.get(key)]
		var row := {"pose": var_to_bytes([_camera.global_transform, _camera.fov, _airplane.root.global_transform,
			_sun.global_transform, _sun.light_energy, _env.tonemap_exposure]).hex_encode()}
		for key in ["tlas_instances", "traced_instances", "samples", "ambient_samples", "specular_samples", "frame_index", "debug_flags"]:
			row[key] = engine[key]
		if not report.frames.is_empty():
			for key in ["pose", "tlas_instances", "traced_instances"]:
				if row[key] != report.frames.baseline_0[key]:
					return "Changed " + key + " at " + label
		var path := folder.path_join(label + ".png")
		var image := get_viewport().get_texture().get_image()
		if image == null or image.get_size() != Vector2i(1920, 1080) or FileAccess.file_exists(path) or image.save_png(path) != OK:
			return "Cannot save " + label
		row.sha256 = FileAccess.get_sha256(path)
		if row.sha256.length() != 64:
			return "Cannot hash " + label
		report.frames[label] = row
		return ""

	func _capture(t: float, c: Dictionary, out: String) -> void:
		if not _scripted or _visual_pose.is_empty() or not livery.is_empty() or t != 1.5 or not is_instance_valid(_ray_tracing) \
				or _ray_tracing_session.route != "settings" or get_viewport().msaa_3d != Viewport.MSAA_4X \
				or get_viewport().scaling_3d_scale != 1.0 or not Atmosphere.natural_light() or not Atmosphere.engine_shadows \
				or RenderingServer.get_current_rendering_method() != "forward_plus" or RenderingServer.get_current_rendering_driver_name() != "vulkan":
			_fail("Expected the held factory Stik with saved Full, Vulkan Forward+, native scale and 4x MSAA")
			return
		var pose := _visual_pose.duplicate()
		pose.basis = Frames.attitude_to_render(PI * 0.5, 0.0, deg_to_rad(35.0))
		_t = t
		_render_pose(pose, c, 0.0)
		_camera.look_at_from_position(pose.pos + Vector3(-4, 1.5, 3).normalized() * 4, pose.pos, Vector3.UP)
		_camera.fov = 35.0
		World.update(_env, t, _render_wind(t), pose.pos, _camera, not _trace_carried_lights())
		_update_aircraft_lights(t)
		_present_ambient(true)
		for draw in 900:
			await RenderingServer.frame_post_draw
			if draw > 60 and _ray_tracing.owns_aircraft() and not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled():
				break
		_update_aircraft_shadow(pose, lighting_config.get("mode", "legacy") != "legacy")
		var report := {"step": "F.1", "engine": FileAccess.get_sha256(OS.get_executable_path()), "frames": {},
			"device": RenderingServer.get_video_adapter_name(), "lighting": lighting_config, "field": landscape_id,
			"admission": _ray_tracing_status().admission, "stable": true}
		for arm: String in ARMS:
			# Observe the original saved profile before overriding the controller for the diagnostic arms.
			if arm != "baseline":
				_ray_tracing.ambient_samples = ARMS[arm][0]
				_ray_tracing.specular_samples = ARMS[arm][1]
			for pattern: int in PATTERNS:
				var error := await _sample(out.get_base_dir(), arm, pattern, report)
				if not error.is_empty():
					_fail(error)
					return
		_ray_tracing.capture_sample = 0
		for pattern: int in PATTERNS:
			if report.frames["baseline_%d" % pattern].sha256 != report.frames["repeat_%d" % pattern].sha256:
				report.stable = false
		var file := FileAccess.open(out, FileAccess.WRITE)
		if not file:
			_fail("Cannot save result")
			return
		file.store_string(JSON.stringify(report, "  ") + "\n")
		file.close()
		if not report.stable or report.frames.size() != ARMS.size() * PATTERNS.size():
			_fail("Missing frames or failed to reproduce the original High profile")
			return
		print("F.1 fin noise ", report.frames.size(), " frames")
		get_tree().quit()


func _initialize() -> void:
	var flight := Flight.new()
	var args := flight._user_args()
	var out := str(args.get("out", ""))
	flight.display_file = out.get_base_dir().path_join("settings.cfg.display")
	var profile := ConfigFile.new()
	profile.set_value("meta", "schema", 1)
	profile.set_value("graphics", "ray_tracing", "full")
	profile.set_value("graphics", "ray_tracing_quality", "high")
	if args.get("rt") != "settings" or args.get("aircraft") != "jensen-das-ugly-stik-60" or not args.has("capture") \
			or args.get("time-of-day") != "12:00" or args.get("visual_pose") != "level" or not OS.get_environment("OPENRC_RT_ARGS").is_empty() \
			or out.is_empty() or FileAccess.file_exists(out) or FileAccess.file_exists(flight.display_file) or profile.save(flight.display_file) != OK:
		flight.free()
		printerr("Expected a fresh factory Stik --capture --rt=settings output at noon")
		quit(2)
		return
	root.add_child.call_deferred(flight)
