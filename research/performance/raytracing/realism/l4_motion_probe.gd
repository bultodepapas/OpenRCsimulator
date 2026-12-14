## L4. Move an off-screen Stik 0.5 m per pose over the lake and rewind.
## Compare each new reflected pose with two extra draws at exactly that state.
extends SceneTree


class Sweep extends "res://main.gd":
	const LIT := 3389128
	const CLASSES := LIT | 16384
	const REGION := Rect2i(320, 280, 1280, 520)

	func _capture(t: float, commands: Dictionary, path: String) -> void:
		var args := _user_args()
		var flags := int(args.get("rt_debug_flags", 0))
		var reach := float(args.get("rt_specular_range", 0))
		var view := get_viewport()
		if not _scripted or t != 1.5 or args.get("lake_target") != "level" or not is_instance_valid(_ray_tracing) \
				or flags not in [LIT, CLASSES] or reach not in [2.5, 100.0] or flags == CLASSES and reach != 100.0 \
				or view.size != Vector2i(1920, 1080) or view.msaa_3d != Viewport.MSAA_4X or view.scaling_3d_scale != 1.0 \
				or LakeReflection.describe(_field_node).mode != "probe":
			printerr("Expected traced water, fixed lake view and explicit range")
			get_tree().quit(2)
			return
		var surface: Vector3 = _field_node.get_node("Lake/Reflection").global_position
		surface.y = _field_node.get_node("Lake/Water").global_position.y
		var target := VisualEvidence.lake_target("level", surface)
		var report := {"flags": flags, "reach": reach, "seed": OS.get_environment("OPENRC_CLUB_PITS_SEED"),
			"editor": FileAccess.get_sha256(OS.get_executable_path()), "arguments": OS.get_cmdline_user_args(), "frames": []}
		for index in 15:
			var step := index if index < 13 else (0 if index == 13 else 6)
			_t = t + step / 60.0
			_visual_pose = target.pose.duplicate()
			_visual_pose.pos.x += (step - 6) * 0.5
			_render_pose(_visual_pose, commands, TAU * Commands.prop_rev_per_sec(commands) * _t)
			_camera.fov = 50.0
			_camera.look_at_from_position(target.eye, target.aim, Vector3.UP)
			World.update(_env, _t, _render_wind(_t), _visual_pose.pos, _camera, not _trace_carried_lights())
			_update_aircraft_lights(_t)
			_present_ambient(true)
			if index == 0:
				for frame in 900:
					await RenderingServer.frame_post_draw
					if frame >= 60 and _ray_tracing.owns_aircraft() and not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled():
						break
			_update_aircraft_shadow(_visual_pose, lighting_config.get("mode", "legacy") != "legacy")
			for draw in 3:
				await RenderingServer.frame_post_draw
				if draw == 1:
					continue
				var state: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
				var png := path.get_base_dir().path_join("%d-%d.png" % [index, draw])
				if session.sim.tick != 0 or not state.active or not _ray_tracing.owns_aircraft() or state.pending_builds \
						or state.frame_index != 0 or state.specular_range != reach or state.lit_instances <= 0 \
						or state.debug_flags != (CLASSES | 2 if flags == CLASSES else LIT) or not _ray_tracing.cues_settled() \
						or ShaderClock.last_clock != ShaderClock.value(_t) or _camera.is_position_in_frustum(_visual_pose.pos) \
						or view.get_texture().get_image().get_region(REGION).save_png(png) != OK:
					printerr("L4 invalid draw ", index, " ", draw, " flags ", state.debug_flags, " range ", state.specular_range)
					get_tree().quit(2)
					return
				report.frames.append({"step": step, "draw": draw, "time": ShaderClock.last_clock,
					"model": var_to_bytes(_airplane.root.global_transform).hex_encode(),
					"camera": var_to_bytes(_camera.global_transform).hex_encode(),
					"sun": var_to_bytes(_sun.global_transform).hex_encode(), "sha256": FileAccess.get_sha256(png),
					"lit": state.lit_instances, "instances": state.tlas_instances})
		# Withdraw and restore just the water ray without tearing down the
		# flight or replacing the static fallback. Observe the very first draw.
		if flags == LIT:
			report["switches"] = []
			for request: int in [LIT & ~32768, LIT]:
				RenderingServer.call(&"openrc_rt_set_debug_flags", request)
				for draw in 3:
					await RenderingServer.frame_post_draw
					var state: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
					var png := path.get_base_dir().path_join("switch-%d-%d.png" % [request, draw])
					if state.debug_flags != request or not state.active or state.pending_builds or state.specular_range != reach \
							or session.sim.tick != 0 or ShaderClock.last_clock != ShaderClock.value(_t) \
							or LakeReflection.describe(_field_node).planar_active_at_report \
							or view.get_texture().get_image().get_region(REGION).save_png(png) != OK:
						printerr("L4 failed water switch ", request, " ", draw)
						get_tree().quit(2)
						return
					report.switches.append({"flags": request, "draw": draw, "sha256": FileAccess.get_sha256(png)})
		var output := FileAccess.open(path, FileAccess.WRITE)
		if output == null:
			get_tree().quit(2)
			return
		output.store_string(JSON.stringify(report) + "\n")
		output.close()
		get_tree().quit()


func _initialize() -> void:
	root.add_child.call_deferred(Sweep.new())
