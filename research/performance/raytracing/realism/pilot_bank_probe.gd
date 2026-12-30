## D.1. Separate silhouette, background and zoom in the Club pilot window.
## Extra draws hold the accepted state. Never use this recorder for timing.
extends SceneTree


class Bank extends "club_flight_probe.gd".Flight:
	const SUN_LAYER := 1 << 14
	const REGION := Rect2i(880, 492, 160, 96)

	var law := ""
	var bank_frames := {}

	func _capture_camera(tick: int, cut: String) -> bool:
		if tick == 0:
			_rig.set_zoom_law(law)
		return _rig.auto_zoom and _rig.zoom_law == law and super(tick, cut)

	func _sample_tick(tick: int) -> bool:
		return tick in [1888, 1920, 1952, 2400, 2748]

	func _signature() -> PackedByteArray:
		return var_to_bytes([session.sim.tick, session.sim.state, _airplane.root.global_transform,
			_camera.global_transform, _camera.fov, _env.tonemap_exposure, _sun.global_transform, ShaderClock.last_clock])

	func _tile(tick: int, label: String) -> String:
		var image := get_viewport().get_texture().get_image()
		var path := display_file.get_base_dir().path_join("%d-%s.png" % [tick, label])
		if image == null or image.get_size() != Vector2i(1920, 1080) or FileAccess.file_exists(path) \
				or image.get_region(REGION).save_png(path) != OK:
			return "Failed to save " + path
		bank_frames[tick][label] = FileAccess.get_sha256(path)
		return ""

	func _before_draw(tick: int) -> void:
		if absi(tick - 1920) > 32:
			return
		var initial := _signature()
		var mask := _camera.cull_mask
		# Reuse the reflection and magnifier layers without creating an inset.
		# The camera also culls the directional light. Preserve it in every isolation.
		var sun_layers := _sun.layers
		_sun.layers |= SUN_LAYER
		Magnifier.tag(_airplane.root)
		bank_frames[tick] = {}
		var masks := {"field": LakeReflection.FIELD_LAYER, "sky": Magnifier.LAYER, "clear": 0}
		for label: String in masks:
			_camera.cull_mask = int(masks[label]) | SUN_LAYER
			await RenderingServer.frame_post_draw
			if _signature() != initial:
				diagnostic_error = "Bank moved during a held draw"
				break
			diagnostic_error = _tile(tick, label)
			if not diagnostic_error.is_empty():
				break
		_camera.cull_mask = mask
		_sun.layers = sun_layers
		Magnifier.untag(_airplane.root)

	func _observe_draw(tick: int, report: Dictionary) -> String:
		var problem := super(tick, report)
		if not problem.is_empty() or not bank_frames.has(tick):
			return problem
		return _tile(tick, "scene")

	func _finish_draws(report: Dictionary) -> String:
		report.pilot_bank = {"law": law, "paint": livery, "frames": bank_frames}
		return await super(report)


func _initialize() -> void:
	var flight := Bank.new()
	var args := flight._user_args()
	flight.arm = OS.get_environment("OPENRC_RT_ARM")
	flight.law = OS.get_environment("OPENRC_BANK_ZOOM")
	var off := flight.arm == "patched_off"
	flight.light_trial = "flat_off" if off else "flat_high"
	flight.landing_direction = "east"
	flight.mode = "off" if off else "full"
	flight.requested_mode = flight.mode
	if flight.arm not in ["patched_off", "full"] or flight.law not in ["constant", "large"] \
			or not args.has("out") or not args.has("capture") or args.get("rt") != "settings" \
			or args.get("view") != "pilot" or args.get("weather") != "calm" or args.get("time-of-day") != "12:00" \
			or args.get("livery", "") not in ["", "silver_ace"] or args.get("physics-backend") != "gdscript_reference" \
			or not OS.get_environment("OPENRC_RT_TIMING").is_empty() or not OS.get_environment("OPENRC_RT_ARGS").is_empty() \
			or OS.get_environment("OPENRC_RT_TAPE").is_empty() != off:
		flight.free()
		printerr("Expected a dedicated Club pilot comparison")
		quit(2)
		return
	flight.display_file = str(args.out).get_base_dir().path_join("settings.cfg.display")
	var profile := ConfigFile.new()
	profile.set_value("meta", "schema", 1)
	profile.set_value("graphics", "ray_tracing", flight.mode)
	profile.set_value("graphics", "ray_tracing_quality", "high")
	if FileAccess.file_exists(flight.display_file) or profile.save(flight.display_file) != OK:
		flight.free()
		printerr("Expected a fresh output folder")
		quit(2)
		return
	root.add_child.call_deferred(flight)
