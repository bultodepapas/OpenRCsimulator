## Exit E. Isolate High aerial ripples on a moving Club chase view, using the
## same physics poses, camera and shader clock for both orders. No preset changes.
extends SceneTree

const Live := preload("v2_live_probe.gd")


class Chase extends "res://main.gd":
	const GPU := preload("club_gpu.gd")
	const LENGTH := 120

	func _capture(_time: float, _commands: Dictionary, path: String) -> void:
		var sim: Node = session.sim
		var args := _user_args()
		var night: bool = args.get("time-of-day") == "21:00"
		var size: Vector2i = get_viewport().size
		var water: ShaderMaterial = _field_node.get_node("Lake/Water").material_override
		var report := {"args": OS.get_cmdline_user_args(), "size": [size.x, size.y], "errors": [],
			"driver": RenderingServer.get_current_rendering_driver_name(), "device": RenderingServer.get_video_adapter_name(),
			"backend": session.stage_backend_status().identity, "blocks": [], "frames": 0, "images": {},
			"first_invalid_draw": -1}
		if FileAccess.file_exists(path) or not is_instance_valid(_ray_tracing) or not Atmosphere.HighGraphics.active() \
				or not Atmosphere.engine_shadows or not Atmosphere.natural_light() or not session.weather_is_calm() \
				or get_viewport().msaa_3d != Viewport.MSAA_4X or not is_equal_approx(get_viewport().scaling_3d_scale, 1.0) \
				or size not in [Vector2i(1920, 1080), Vector2i(2560, 1440)] or _rig.view != "chase" \
				or args.get("aircraft") != "jensen-das-ugly-stik-60" or report.backend.backend != "gdscript_reference" \
				or args.get("time-of-day") not in ["12:00", "21:00"] or args.get("start") != "airborne_half_power" \
				or water.get_shader_parameter("aerial_ripples") != true or _field_node.get_meta("rc_track_identity", "") == "":
			printerr("Expected a fresh High chase pass. ", report)
			get_tree().quit(2)
			return
		session.set_physics_process(false)
		sim.set_physics_process(false)
		# Capture the moving camera once. Reuse the accepted transforms for
		# every block so a camera spring or seek cannot bias one setting.
		var tape := []
		for tick in 240 + LENGTH * 4:
			sim.step()
			if sim.tick <= 240 or sim.tick % 4 != 0:
				continue
			var pose := _pose_of(sim.state)
			_render_pose(pose, session.surfaces(), 0.0)
			tape.append([sim.time(), pose, _camera.global_transform, _camera.fov, session.surfaces().duplicate()])
		if not session.crash.is_empty() or tape.size() != LENGTH or sim.tick != 720 or not sim.fault_reason.is_empty():
			printerr("Incomplete chase tape")
			get_tree().quit(2)
			return
		report.tape = Marshalls.raw_to_base64(var_to_bytes(tape)).sha256_text()
		report.from = str(tape.front()[1].pos)
		report.to = str(tape.back()[1].pos)
		var timing := GPU.new()
		_present(tape.front())
		for i in 300:
			await RenderingServer.frame_post_draw
			if i >= 59 and GPU._cache_ready(get_tree()) and not _ray_tracing.engine_builds_pending():
				break
		report.cache = {"ready": GPU._cache_ready(get_tree()), "paused": sim.paused, "reason": session.pause_reason,
			"holds": session.holds.keys(), "focused": get_window().has_focus(), "running": GPU.Gate.flight_running(get_tree())}
		print("Exit E before warmup ", report.cache)
		if not report.cache.ready:
			printerr("Flight cache did not settle")
			get_tree().quit(2)
			return
		for enabled in [false, true, true, false]:
			water.set_shader_parameter("aerial_ripples", enabled)
			for sample: Array in tape:
				_present(sample)
				await timing.submit(get_tree(), report.frames)
				await RenderingServer.frame_post_draw
				# A paused session can still replay this tape. Reject even short
				# interruptions without querying the renderer on every draw.
				if not GPU._cache_ready(get_tree()) and report.first_invalid_draw == -1:
					report.first_invalid_draw = report.frames
					report.errors.append("Pause or cache interruption at draw %d" % report.frames)
				report.frames += 1
			var flight := _ray_tracing_status()
			var engine: Dictionary = flight.engine_status
			var samples := [engine.samples, engine.ambient_samples, engine.specular_samples]
			var matches: int = engine.get("lights_matched", 0)
			report.blocks.append({"aerial": enabled, "active": engine.active, "tlas": engine.tlas_instances,
				"state": flight.state, "owns": flight.owns_aircraft, "samples": samples, "lights": matches})
			# With the sun suspended at night the renderer keeps a one-sample
			# placeholder. Confirm the active lamp submission separately.
			if not engine.active or engine.tlas_instances <= 0 or samples != [1 if night else 16, 4, 1] \
				or engine.pending_builds \
					or (night and (flight.state != "SUSPENDED" or matches <= 0 or flight.owns_aircraft)) \
					or (not night and not flight.owns_aircraft):
				report.errors.append("Check renderer " + str(report.blocks.back()))
		var error := await timing.finish(get_tree(), report)
		if not error.is_empty():
			report.errors.append(error)
		# Image reads and shader attribution belong outside the timing window.
		for label in ["original", "aerial"]:
			water.set_shader_parameter("aerial_ripples", label == "aerial")
			_present(tape[29])
			for draw in 12:
				await RenderingServer.frame_post_draw
			var png := path.get_base_dir().path_join(label + ".png")
			if FileAccess.file_exists(png) or get_viewport().get_texture().get_image().save_png(png) != OK:
				report.errors.append(label + " save failed")
			report.images[label] = FileAccess.get_sha256(png)
		report.ok = report.errors.is_empty()
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify(report) + "\n")
			file.close()
		print("Exit E chase ", report.ok, " ", report.errors)
		get_tree().quit(0 if file and report.ok else 1)

	func _present(sample: Array) -> void:
		_t = sample[0]
		var pose: Dictionary = sample[1]
		_render_pose(pose, sample[4], TAU * Commands.prop_rev_per_sec(session.commands) * _t)
		_camera.global_transform = sample[2]
		_camera.fov = sample[3]
		_update_field_world(_t, pose.pos, pose)
		_update_aircraft_lights(_t)
		_present_ambient(true)
		_update_aircraft_shadow(pose, lighting_config.get("mode", "legacy") != "legacy")


func _initialize() -> void:
	var host := Live.FlightHost.new()
	host.name = "AppRoot"
	host.flight = Chase.new()
	# Use the same isolated input selection as the Club circuit recorder.
	host.flight.external_controller_selection = true
	host.add_child(host.flight)
	root.add_child.call_deferred(host)
