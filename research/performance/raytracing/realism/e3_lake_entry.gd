## E.3. First presented chase pose, held draw and return after looking away.
## Keep the same displaced mesh, clock and reflection probe in every comparison.
extends SceneTree


class Entry extends "res://main.gd":
	var _water: MeshInstance3D
	var _surface: ShaderMaterial
	var _probe: ReflectionProbe
	var _full := false
	var _folder := ""
	var _report := {"frames": {}, "errors": []}

	func _fail(reason: String) -> void:
		printerr("E.3 lake entry ", reason)
		get_tree().quit(2)

	func _record(label: String, settled := true) -> void:
		await RenderingServer.frame_post_draw
		var view := get_viewport()
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		var state := LakeReflection.describe(_field_node)
		var planar: Variant = _surface.get_shader_parameter("planar_reflection_enabled")
		var active := bool(status.get("active", false))
		var flags := int(status.get("debug_flags", 0))
		var samples := [status.get("samples"), status.get("ambient_samples"), status.get("specular_samples")]
		var pose := var_to_bytes([_camera.global_transform, _camera.fov, _airplane.root.global_transform,
			session.sim.state, _sun.global_transform, _sun.light_color, _sun.light_energy,
			_env.tonemap_exposure, ShaderClock.last_clock, ShaderClock.last_wind, ShaderClock.last_travel]).hex_encode()
		var row := {"pose": pose, "camera": str(_camera.global_transform), "clock": ShaderClock.last_clock,
			"tick": session.sim.tick, "wind": str(ShaderClock.last_wind), "active": active, "flags": flags,
			"samples": samples, "lake": state, "probe_mask": _probe.reflection_mask, "probe_cull": _probe.cull_mask,
			"water_layers": _water.layers, "aerial": _surface.get_shader_parameter("aerial_ripples")}
		if state.mode != "probe" or state.planar_active_at_report or planar == true or flags & 32768 \
				or _probe.reflection_mask != 2 or _probe.cull_mask & 2 or _water.layers != 2 or not _probe.is_visible_in_tree() \
				or view.get_camera_3d() != _camera or session.sim.tick != 360 or not session.sim.fault_reason.is_empty() \
				or ShaderClock.last_clock != 1.5 or not ShaderClock.last_wind.is_zero_approx():
			_report.errors.append(label + " lake or flight changed")
		if (not _full and active) or (settled and _full and (not active or not _ray_tracing.owns_aircraft() \
				or status.pending_builds or samples != [16, 4, 1])):
			_report.errors.append(label + " wrong renderer")
		if _report.frames.has("first") and pose != _report.frames.first.pose:
			_report.errors.append(label + " pose changed")
		var png := _folder.path_join(label + ".png")
		var image := view.get_texture().get_image()
		if image == null or image.get_size() != Vector2i(1920, 1080) or FileAccess.file_exists(png) or image.save_png(png) != OK:
			_report.errors.append(label + " capture")
		row.sha256 = FileAccess.get_sha256(png)
		_report.frames[label] = row

	func _glint(path: String) -> void:
		# Reflect the direction to the sun about the mean lake plane. Keep
		# the sun, cubemap and waves in place while isolating direct specular.
		var point := _probe.global_position
		point.y = _water.global_position.y
		var direction := _sun.global_basis.z.normalized() * Vector3(-1, 1, -1)
		if direction.y < 0.5 or _sun.light_specular <= 0.0:
			_report.errors.append("Expected a high sun")
			return
		var eye := point + direction * (30.0 / direction.y)
		_camera.look_at_from_position(eye, point, Vector3.FORWARD)
		var strength := _sun.light_specular
		_report.glint = {"eye": str(eye), "point": str(point), "specular": strength, "images": {}}
		for label in ["sun", "no_specular", "sun_return"]:
			_sun.light_specular = 0.0 if label == "no_specular" else strength
			for i in 10:
				await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image().get_region(Rect2i(640, 300, 640, 480))
			var png := path.get_base_dir().path_join(label + ".png")
			if FileAccess.file_exists(png) or image.save_png(png) != OK:
				_report.errors.append("Glint capture " + label)
			_report.glint.images[label] = FileAccess.get_sha256(png)
		if _report.glint.images.sun != _report.glint.images.sun_return or _report.glint.images.sun == _report.glint.images.no_specular:
			_report.errors.append("Direct specular did not respond and restore")

	func _cost() -> void:
		# Diagnostic viewport intervals only. No readbacks inside the blocks.
		var rid := get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, true)
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < 10000:
			await RenderingServer.frame_post_draw
		_report.gpu = []
		for enabled in [false, true, true, false]:
			_surface.set_shader_parameter("aerial_ripples", enabled)
			var block := {"aerial": enabled, "ms": []}
			for i in 120:
				await RenderingServer.frame_post_draw
				if i >= 24:
					block.ms.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			_report.gpu.append(block)
		_surface.set_shader_parameter("aerial_ripples", true)
		RenderingServer.viewport_set_measure_render_time(rid, false)

	func _capture(t: float, _commands: Dictionary, path: String) -> void:
		var args := _user_args()
		var view := get_viewport()
		var sim: Node = session.sim
		_full = args.get("rt") == "full"
		_folder = path.get_base_dir()
		_water = _field_node.get_node("Lake/Water")
		_probe = _field_node.get_node("Lake/Reflection")
		_surface = _water.material_override as ShaderMaterial
		var backend: Dictionary = session.stage_backend_status().identity
		if t != 1.5 or _scripted or sim.tick != 0 or not session.physics_enabled or _rig.view != "chase" \
				or landscape_id != "club_field" or args.get("aircraft") != "jensen-das-ugly-stik-60" \
				or args.get("start") != "airborne_half_power" or backend.backend != "gdscript_reference" \
				or args.get("rt") not in ["off", "full"] or _full != is_instance_valid(_ray_tracing) \
				or not Atmosphere.HighGraphics.active() or not Atmosphere.engine_shadows or FileAccess.file_exists(path) \
				or view.size != Vector2i(1920, 1080) or view.msaa_3d != Viewport.MSAA_4X or view.scaling_3d_scale != 1.0 \
				or _surface.get_shader_parameter("aerial_ripples") != true or _surface.get_shader_parameter("wave_count") != 2:
			_fail("Expected airborne Stik and High Club water, " + str(backend))
			return
		_report.track = str(_field_node.get_meta("rc_track_identity", ""))
		if args.get("rc_track") == "on" and _report.track.is_empty():
			_fail("Missing Club circuit")
			return
		_report.args = OS.get_cmdline_user_args()
		_report.backend = backend
		_report.device = RenderingServer.get_video_adapter_name()
		_report.driver = RenderingServer.get_current_rendering_driver_name()
		_report.editor = FileAccess.get_sha256(OS.get_executable_path())
		_report.lighting = lighting_config
		_report.seed = OS.get_environment("OPENRC_CLUB_PITS_SEED")
		session.set_physics_process(false)
		sim.set_physics_process(false)
		for i in 360:
			sim.step()
		_t = sim.time()
		var pose := _pose_of(sim.state)
		_render_pose(pose, session.surfaces(), TAU * Commands.prop_rev_per_sec(session.commands) * _t)
		_update_field_world(_t, pose.pos, pose)
		_update_aircraft_lights(_t)
		_present_ambient(true)
		_update_aircraft_shadow(pose, lighting_config.get("mode", "legacy") != "legacy")
		await _record("first", false)
		for draw in 600:
			await RenderingServer.frame_post_draw
			if draw > 60 and (not _full or (_ray_tracing.owns_aircraft() and not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled())):
				_report.warmup = draw + 1
				break
		if not _report.has("warmup"):
			_fail("Warm-up timed out")
			return
		_update_aircraft_shadow(pose, lighting_config.get("mode", "legacy") != "legacy")
		await _record("settled")
		var eye := _camera.global_transform
		_camera.rotate_y(PI)
		for draw in 8:
			await RenderingServer.frame_post_draw
		_camera.global_transform = eye
		await _record("return")
		_surface.set_shader_parameter("aerial_ripples", false)
		for draw in 8:
			await RenderingServer.frame_post_draw
		await _record("original")
		_surface.set_shader_parameter("aerial_ripples", true)
		for draw in 8:
			await RenderingServer.frame_post_draw
		await _record("restored")
		if OS.get_environment("OPENRC_E3_GPU") == "1":
			await _cost()
		# Remove only fragment slopes in a throwaway shader. Vertex displacement remains live.
		var line := "vec3 wave_normal_world = normalize(vec3(-gradient_ne.y, 1.0, gradient_ne.x));"
		var source := _surface.shader.code
		if source.count(line) != 1:
			_fail("Missing normal control")
			return
		var control := Shader.new()
		control.code = source.replace(line, "vec3 wave_normal_world = vec3(0.0, 1.0, 0.0);")
		var original := _surface.shader
		_surface.shader = control
		for draw in 12:
			await RenderingServer.frame_post_draw
		await _record("flat")
		_surface.shader = original
		if _report.frames.restored.sha256 != _report.frames.settled.sha256 or _report.frames.original.sha256 == _report.frames.restored.sha256:
			_report.errors.append("Water did not change and restore")
		await _glint(path)
		_report.ok = _report.errors.is_empty()
		var output := FileAccess.open(path, FileAccess.WRITE)
		if output == null:
			_fail("Cannot save entry report")
			return
		output.store_string(JSON.stringify(_report, "  ") + "\n")
		output.close()
		print("E.3 lake entry ", _report.errors)
		get_tree().quit(0 if _report.ok else 1)


func _initialize() -> void:
	root.add_child.call_deferred(Entry.new())
