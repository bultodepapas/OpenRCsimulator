## E.1. Advance real runway simulation between S2 draws. Compare against
## the same windy flight with fixed coverage, separately from the frozen pan.
extends SceneTree


class WindPan extends "s2_motion_probe.gd".Pan:
	const Contact := preload("res://physics/ground_contact.gd")
	const Views := preload("res://scenery/capture_views.gd")
	const SHOTS := ["pilot", "people", "hedge_ash", "hedge_meadow", "wheels"]
	const CUTOUT := 8388608
	const SOLID := 16777216
	const ARMS := {"fixed": 0, "scissor": CUTOUT, "reserved": CUTOUT | SOLID}
	const STRIDE := 4
	const DRAWS := 2 * STEPS + 1
	const START := 360

	static func crop_for(shot: String) -> Rect2i:
		# Keep the east fence and its shadow in the right half for both pilot pans.
		return Rect2i(960 if shot in ["pilot", "edge"] else 480, 180, 960, 720)

	static func match_frame(source: Dictionary, frame: Dictionary) -> String:
		for key in ["shot", "step", "tick", "state", "pose", "instances", "wheels"]:
			if not source.has(key) or source[key] != frame.get(key):
				return "Different " + key
		return ""

	func _fail_pan(message: String) -> void:
		printerr("E.1 pan: ", message)
		get_tree().quit(2)

	func _place(shot: String, step: int) -> void:
		if shot not in ["pilot", "edge"]:
			var target: Dictionary
			if shot == "people":
				target = {eye = [3.15, 7.5, -1.05], at = [0.0, 7.5, -0.95], fov = 44.0}
			elif shot == "wheels":
				var center: Vector3 = _airplane.root.global_position
				var focus := Vector3(center.x, 0.10, center.z)
				_camera.fov = 37.0
				_camera.look_at_from_position(focus + Vector3(0.78, 0.19, 0.88), focus, Vector3.UP)
			else:
				target = Views.DETAIL_VIEWS[shot]
			if not target.is_empty():
				_camera.fov = target.fov
				_camera.look_at_from_position(Frames.ned_to_render(target.eye), Frames.ned_to_render(target.at), Vector3.UP)
		var base := _camera.global_transform
		var yaw := deg_to_rad(step * 0.5 + (4.0 if shot == "edge" else 0.0))
		_camera.global_transform = Transform3D(Basis(Vector3.UP, yaw) * base.basis, base.origin)

	func _capture(t: float, _commands: Dictionary, path: String) -> void:
		var arm := OS.get_environment("OPENRC_RT_PAN")
		var source := OS.get_environment("OPENRC_RT_PAN_SOURCE")
		var shots := ["edge"] if OS.get_environment("OPENRC_RT_PAN_EDGE") == "1" else SHOTS
		var sim: Node = session.sim
		var view := get_viewport()
		var args := _user_args()
		var backend: Dictionary = session.stage_backend_status().identity
		var seed := OS.get_environment("OPENRC_CLUB_PITS_SEED")
		if not ARMS.has(arm) or (arm == "fixed") != source.is_empty() or seed != "VQ-RTL" \
				or not Atmosphere.engine_shadows or _scripted or not session.physics_enabled or not is_instance_valid(_ray_tracing) or t != 1.5 \
				or sim.tick != 0 or not is_equal_approx(sim.dt(), 1.0 / 240.0) or backend.backend != "gdscript_reference" \
				or view.size != Vector2i(1920, 1080) or view.msaa_3d != Viewport.MSAA_4X or view.scaling_3d_scale != 1.0 \
				or ProjectSettings.get_setting(Atmosphere.HighGraphics.CONTACT_SHADOW_SETTING) or not Atmosphere.HighGraphics.active() \
				or landscape_id != "club_field" or args.get("rt") != "full" or args.get("rt_quality") != "high" \
				or args.get("rt_apertures") != "on" or args.get("rt_field") != "on" or args.get("rt_specular_range") != "100" \
				or args.get("look_az") != "0" or args.get("look_el") != "-14" or args.get("look_alt") != "1.65" \
				or args.get("start") != "runway" or args.get("weather") != "steady" or args.get("time-of-day") != "09:00" \
				or args.get("aircraft") != "jensen-das-ugly-stik-60" or FileAccess.file_exists(path):
			_fail_pan("Expected a fresh High comparison on the Club runway")
			return
		session.set_physics_process(false)
		sim.set_physics_process(false)
		var flags: int = RayTracingSession.COMBINED | ARMS[arm]
		var report := {"arm": arm, "flags": flags, "editor": FileAccess.get_sha256(OS.get_executable_path()),
			"seed": seed, "backend": backend, "arguments": OS.get_cmdline_user_args(), "frames": [],
			"device": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_current_rendering_driver_name(),
			"renderer": RenderingServer.get_current_rendering_method()}
		var control: Array = []
		if not source.is_empty():
			var reference: Variant = JSON.parse_string(FileAccess.get_file_as_string(source))
			if not reference is Dictionary or reference.get("arm") != "fixed" or reference.get("editor") != report.editor \
					or reference.get("flags") != RayTracingSession.COMBINED or reference.get("device") != report.device \
					or reference.get("seed") != seed or reference.get("renderer") != report.renderer or reference.get("driver") != report.driver \
				or not reference.get("frames") is Array or reference.frames.size() != shots.size() * DRAWS:
				_fail_pan("Missing or incomplete fixed-coverage reference")
				return
			control = reference.frames
			report.source = FileAccess.get_sha256(source)
		var generation := 0
		for shot: String in shots:
			for index in DRAWS:
				var tick: int = START + STRIDE * report.frames.size()
				for advance in range(sim.tick, tick):
					sim.inputs[3] = 0.0
					sim.step()
					if sim.tick != advance + 1 or not sim.fault_reason.is_empty():
						_fail_pan("Step %d stopped: %s" % [advance, sim.fault_reason])
						return
				var step := STEPS - absi(STEPS - index)
				_t = sim.time()
				_camera_dt = 0.0 if index == 0 else STRIDE * sim.dt()
				var pose := _pose_of(sim.state)
				_render_pose(pose, session.surfaces(), 0.0)
				_place(shot, step)
				World.update(_env, _t, _render_wind(_t), pose.pos, _camera, not _trace_carried_lights())
				_update_aircraft_lights(_t)
				_present_ambient(true)
				if index == 0:
					for draw in 900:
						await RenderingServer.frame_post_draw
						if draw >= 60 and _ray_tracing.owns_aircraft() and not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled():
							break
				_update_aircraft_shadow(pose, lighting_config.get("mode", "legacy") != "legacy")
				await RenderingServer.frame_post_draw
				var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
				var wheels := Contact.compressions(sim.state, session.aircraft.model.landing_gear)
				if sim.tick != tick or not is_equal_approx(ShaderClock.last_clock, _t) or ShaderClock.last_wind.is_zero_approx() \
						or not status.active or not _ray_tracing.owns_aircraft() or status.pending_builds or not _ray_tracing.cues_settled() \
						or status.frame_index != 0 or status.debug_flags != flags or view.get_camera_3d() != _camera \
						or status.surface_table_count != status.tlas_instances or status.lit_instances <= 0 \
						or status.material_probe_generation <= generation or status.material_probe_generation != status.material_probe_attempt \
						or [status.samples, status.ambient_samples, status.specular_samples] != [16, 4, 1] \
						or wheels.size() != 3 or Array(wheels).min() <= 0:
					_fail_pan("Invalid draw %s %d, tick %d, flags %d, wheels %s, wind %s" % [
						shot, index, sim.tick, status.debug_flags, wheels, ShaderClock.last_wind])
					return
				generation = status.material_probe_generation
				var frame := {"shot": shot, "step": step, "tick": tick, "state": sim.state.to_byte_array().hex_encode(),
					"pose": var_to_bytes([_camera.global_transform, _camera.fov, _airplane.root.global_transform,
						session.surfaces(), _sun.global_transform, _sun.light_color, _sun.light_energy, _env.tonemap_exposure,
						ShaderClock.last_clock, ShaderClock.last_wind, ShaderClock.last_travel]).hex_encode(),
					"camera": str(_camera.global_transform), "fov": _camera.fov, "wind": str(ShaderClock.last_wind),
					"clock": ShaderClock.last_clock, "wheels": wheels.to_byte_array().hex_encode(), "generation": generation,
					"instances": status.tlas_instances, "lit": status.lit_instances, "maps": status.resident_albedos,
					"textured": status.textured_instances, "overflow": status.albedo_overflow_instances}
				if not control.is_empty():
					var row: Variant = control[report.frames.size()]
					var reason := match_frame(row, frame) if row is Dictionary else "Missing control draw"
					if not reason.is_empty():
						_fail_pan("%s at %s %d" % [reason, shot, index])
						return
				var image := view.get_texture().get_image()
				if index % STEPS != 0:
					image = image.get_region(crop_for(shot))
				var png := path.get_base_dir().path_join("%s_%02d.png" % [shot, index])
				if image.save_png(png) != OK:
					_fail_pan("Could not write " + png)
					return
				frame.sha256 = FileAccess.get_sha256(png)
				report.frames.append(frame)
			print("E.1 ", shot, " complete")
		var output := FileAccess.open(path, FileAccess.WRITE)
		if output == null:
			_fail_pan("Cannot save report")
			return
		output.store_string(JSON.stringify(report, "  ") + "\n")
		output.close()
		print("E.1 pan ", report.frames.size(), " draws")
		get_tree().quit()


func _initialize() -> void:
	root.add_child.call_deferred(WindPan.new())
