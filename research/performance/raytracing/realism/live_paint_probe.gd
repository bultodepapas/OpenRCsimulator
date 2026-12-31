## D.3. Held Stik views through the saved Maximum path on the research editor.
## Modify only the hit array for the middle close-up. The raster material stays installed.
extends SceneTree

class Flight extends "res://main.gd":
	var display_file := ""

	func _saved_display_path() -> String:
		return display_file

	func _fail(message: String) -> void:
		printerr("D.3: ", message)
		get_tree().quit(2)

	func _snapshot(folder: String, label: String, report: Dictionary, expect_layer := true) -> bool:
		for draw in 12:
			await RenderingServer.frame_post_draw
		var flight := _ray_tracing_status()
		var receipt: Dictionary = flight.get("admission", {})
		var engine: Dictionary = flight.get("engine_status", {})
		if flight.state != "ACTIVE" or not flight.engine_owns_casters or not flight.owns_aircraft \
				or receipt.get("effective_quality") != "maximum" or receipt.get("effective_mode") != "full" \
				or not receipt.get("paint_layer_bound", false) or not engine.get("active", false) \
				or engine.debug_flags != RayTracingSession.COMBINED or (engine.get("baked_albedo_instances", 0) > 0) != expect_layer \
				or engine.material_probe_generation != engine.material_probe_attempt or engine.pending_builds != 0:
			_fail("No current saved Maximum paint publication at " + label + " " + str(receipt))
			return false
		var image := get_viewport().get_texture().get_image()
		report.memory = receipt.memory
		report.quality = receipt.effective_quality
		report.mode = receipt.effective_mode
		report.layer_bound = receipt.paint_layer_bound
		report.device = RenderingServer.get_video_adapter_name()
		var path := folder.path_join(label + ".png")
		if image == null or image.get_size() != Vector2i(1920, 1080) or FileAccess.file_exists(path) or image.save_png(path) != OK:
			_fail("Cannot capture " + label)
			return false
		var row := {"sha256": FileAccess.get_sha256(path),
			"pose": var_to_bytes([_camera.global_transform, _camera.fov, _airplane.root.global_transform,
				_sun.global_transform, _sun.light_energy, _env.tonemap_exposure]).hex_encode()}
		for key in ["baked_albedo_instances", "albedo_overflow_instances", "normal_map_instances", "roughness_map_instances",
				"material_probe_generation", "resident_albedos", "ambient_samples", "specular_samples", "frame_index", "lit_instances", "tlas_instances", "debug_flags"]:
			row[key] = engine[key]
		report.frames[label] = row
		return true

	func _capture(t: float, c: Dictionary, out: String) -> void:
		if not _scripted or _visual_pose.is_empty() or not is_instance_valid(_ray_tracing) \
				or _ray_tracing_session.route != "settings" or get_viewport().msaa_3d != Viewport.MSAA_4X:
			_fail("Expected a scripted Stik with Full through Settings and 4x MSAA")
			return
		var pose := _visual_pose.duplicate()
		pose.basis = Frames.attitude_to_render(PI * 0.5, 0.0, deg_to_rad(35.0))
		_t = t
		_render_pose(pose, c, 0.0)
		var report := {"step": "D.3", "livery": livery, "frames": {}, "engine": FileAccess.get_sha256(OS.get_executable_path())}
		var folder := out.get_base_dir()
		for distance: int in [20, 50, 100, 4]:
			var eye: Vector3 = pose.pos + Vector3(-4, 1.5, 3).normalized() * distance
			_camera.look_at_from_position(eye, pose.pos, Vector3.UP)
			_camera.fov = 35.0
			World.update(_env, t, _render_wind(t), pose.pos, _camera, not _trace_carried_lights())
			_update_aircraft_lights(t)
			_present_ambient(true)
			for draw in 900:
				await RenderingServer.frame_post_draw
				if _ray_tracing.owns_aircraft() and not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled():
					break
			if not _ray_tracing.cues_settled():
				_fail("Unsettled paint at %d m" % distance)
				return
			if not await _snapshot(folder, str(distance), report):
				return
		var layers: Variant = _ray_tracing.hero_layers
		var atlas: Texture2DArray = layers._atlas
		var original := atlas.get_layer_data(0)
		var signal_image := Image.create(512, 512, false, Image.FORMAT_RGBA8)
		signal_image.fill(Color(0.0, 1.0, 0.0))
		signal_image.generate_mipmaps()
		if original.get_format() == Image.FORMAT_BPTC_RGBA and signal_image.compress(Image.COMPRESS_BPTC) != OK:
			_fail("Cannot encode diagnostic BC7 layer")
			return
		atlas.update_layer(signal_image, 0)
		var captured := await _snapshot(folder, "marker", report)
		atlas.update_layer(original, 0)
		if not captured or not await _snapshot(folder, "restore", report):
			return
		for label in ["marker", "restore"]:
			for key in ["pose", "tlas_instances", "lit_instances", "baked_albedo_instances"]:
				if report.frames["4"][key] != report.frames[label][key]:
					_fail("Unmatched " + key + " in " + label)
					return
		report.stable = report.frames["4"].sha256 == report.frames.restore.sha256
		report.visible_change = report.frames["4"].sha256 != report.frames.marker.sha256
		var file := FileAccess.open(out, FileAccess.WRITE)
		if not file:
			_fail("Cannot save result")
			return
		file.store_string(JSON.stringify(report, "  ") + "\n")
		file.close()
		print("D.3 saved paint ", livery, " stable=", report.stable, " change=", report.visible_change)
		get_tree().quit(0 if report.stable and report.visible_change else 1)


func _new_flight() -> Flight:
	return Flight.new()


func _initialize() -> void:
	var flight := _new_flight()
	var args := flight._user_args()
	var out := str(args.get("out", ""))
	flight.display_file = out.get_base_dir().path_join("settings.cfg.display")
	var profile := ConfigFile.new()
	profile.set_value("meta", "schema", 1)
	profile.set_value("graphics", "ray_tracing", "full")
	profile.set_value("graphics", "ray_tracing_quality", "maximum")
	if args.get("rt") != "settings" or args.get("aircraft") != "jensen-das-ugly-stik-60" or not args.has("capture") \
			or out.is_empty() or FileAccess.file_exists(out) or FileAccess.file_exists(flight.display_file) \
			or profile.save(flight.display_file) != OK:
		flight.free()
		printerr("Expected a fresh Stik --capture --rt=settings output directory")
		quit(2)
		return
	root.add_child.call_deferred(flight)
