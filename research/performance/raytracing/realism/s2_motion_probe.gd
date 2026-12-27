## S2. Rotate the pilot camera through the same frozen world in both directions.
extends SceneTree


class Pan extends "res://main.gd":
	const STEPS := 12

	func _capture(t: float, commands: Dictionary, path: String) -> void:
		var enabled: bool = ProjectSettings.get_setting(Atmosphere.HighGraphics.CONTACT_SHADOW_SETTING)
		var flags := RayTracingSession.COMBINED
		var view := get_viewport()
		if not _scripted or not is_instance_valid(_ray_tracing) or t != 1.5 or session.sim.tick != 0 \
				or view.size != Vector2i(1920,1080) or view.msaa_3d != Viewport.MSAA_4X or view.scaling_3d_scale != 1.0 \
				or enabled or not Atmosphere.HighGraphics.active() or _user_args().get("rt_realism") != "combined":
			printerr("S2 requires a fixed combined High capture with engine contact shadows off")
			get_tree().quit(2)
			return
		_t = t
		var pose := _current_pose()
		_render_pose(pose, commands, TAU * Commands.prop_rev_per_sec(commands) * t)
		World.update(_env, t, _render_wind(t), pose.pos, _camera, not _trace_carried_lights())
		_update_aircraft_lights(t)
		_present_ambient(true)
		for index in 900:
			await RenderingServer.frame_post_draw
			if index >= 60 and _ray_tracing.owns_aircraft() and not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled():
				break
		_update_aircraft_shadow(pose, lighting_config.get("mode", "legacy") != "legacy")
		var north := _camera.global_transform
		var report := {"enabled": enabled, "flags": flags, "t": t, "fov": _camera.fov, "frames": [], "changed_on_return": [],
			"editor": FileAccess.get_sha256(OS.get_executable_path()), "seed": OS.get_environment("OPENRC_CLUB_PITS_SEED"),
			"arguments": OS.get_cmdline_user_args(), "sun": var_to_bytes(_sun.global_transform).hex_encode()}
		for index in 2 * STEPS + 1:
			var step := STEPS - absi(STEPS - index)
			_camera.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(step * 0.5)) * north.basis, north.origin)
			await RenderingServer.frame_post_draw
			var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
			var png := path.get_base_dir().path_join("%d.png" % index)
			if session.sim.tick != 0 or not status.active or not _ray_tracing.owns_aircraft() or status.pending_builds \
					or status.frame_index != 0 or status.debug_flags != flags or not _ray_tracing.cues_settled() \
					or view.get_texture().get_image().save_png(png) != OK:
				printerr("S2 invalid draw ", index)
				get_tree().quit(2)
				return
			report.frames.append({"step": step, "camera": var_to_bytes(_camera.global_transform).hex_encode(),
				"sha256": FileAccess.get_sha256(png), "instances": status.tlas_instances})
			if index > STEPS:
				var here: Dictionary = report.frames[index]
				var there: Dictionary = report.frames[step]
				if here.camera != there.camera or here.instances != there.instances:
					printerr("S2 unmatched camera or scene on return at step ", step)
					get_tree().quit(2)
					return
				if here.sha256 != there.sha256:
					report.changed_on_return.append(step)
		var output := FileAccess.open(path, FileAccess.WRITE)
		if output == null:
			get_tree().quit(2)
			return
		output.store_string(JSON.stringify(report, "  ") + "\n")
		output.close()
		print("S2 pan ", report.frames.size(), " draws")
		get_tree().quit()


func _initialize() -> void:
	root.add_child.call_deferred(Pan.new())
