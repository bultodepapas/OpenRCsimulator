## V1. Record once with lane Off and replay the accepted commands during Full draws.
extends SceneTree


class Flight extends "res://main.gd":
	const Reader := preload("res://tools/flight_log_cli.gd")
	const Contact := preload("res://physics/ground_contact.gd")
	var _ticks := 480
	const STRIDE := 4
	var _rows: Array = []

	func _fail_probe(message: String) -> void:
		printerr("V1 flight: ", message)
		get_tree().quit(2)

	func _before_draw(_tick: int) -> void:
		pass

	func _capture_camera(tick: int, cut: String) -> bool:
		return tick != _ticks / 2 or cut.is_empty() or _rig.set_view(cut)

	func _finish_draws(_report: Dictionary) -> String:
		return ""

	# Additional diagnostics consume an already drawn pose on the fixed tape.
	func _observe_draw(_tick: int, _report: Dictionary) -> String:
		return ""

	# The research fixture keeps its original renderer and input checks. The Club
	# comparison overrides these hooks to replay the same log across two editors.
	func _sample_status(tick: int, report: Dictionary) -> Dictionary:
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		if status.get("hit_data_available", false) != report.hit_data_requested or \
				status.get("field_budget", "") != report.field_budget or \
				status.get("quad_azimuth", false) != report.quad_azimuth_requested or status.get("frame_index", -1) != 0:
			_fail_probe("Renderer startup configuration mismatch")
			return {}
		if (report.full and (not status.active or status.debug_flags != 3389128 or status.lit_instances <= 0 \
				or not _ray_tracing.owns_aircraft())) or (not report.full and status.enabled):
			_fail_probe("Wrong rendering mode at tick %d" % tick)
			return {}
		var rays := [status.samples, status.ambient_samples, status.specular_samples]
		if report.full and _user_args().get("rt_realism") == "balanced" and rays != [4, 3, 1]:
			_fail_probe("Wrong balanced samples at tick %d" % tick)
			return {}
		return status

	func _capture_mode() -> String:
		return "full" if _user_args().get("rt") == "full" else "off"

	func _record_source() -> bool:
		return _capture_mode() == "off"

	func _prop_rate(_sim: Node) -> float:
		return Commands.prop_rev_per_sec(session.commands)

	func _sample_tick(tick: int) -> bool:
		return tick % 120 == 0

	func _source_inputs(sim: Node, tick: int, runway: bool) -> void:
		if runway:
			# Same hands-off trim and throttle step as the takeoff roll check.
			sim.inputs[3] = 1.0
		else:
			sim.inputs[0] = 0.08 if tick < 160 else (-0.08 if tick < 320 else 0.0)
			sim.inputs[1] = -0.02
			sim.inputs[2] = 0.01
			sim.inputs[3] = 0.55

	func _capture(_time: float, _commands: Dictionary, out: String) -> void:
		var sim: Node = session.sim
		var runway: bool = _user_args().get("start", "") == "runway"
		if runway:
			_ticks = 960
		var mode := _capture_mode()
		var tracing := mode != "off"
		var replay := not _record_source()
		var backend: Dictionary = session.stage_backend_status()
		if _scripted or not session.physics_enabled or sim.tick != 0 or tracing != is_instance_valid(_ray_tracing) \
				or _user_args().get("aircraft") != "jensen-das-ugly-stik-60" or out.is_empty() or FileAccess.file_exists(out) \
				or get_viewport().size != Vector2i(1920, 1080) or get_viewport().msaa_3d != Viewport.MSAA_4X \
				or backend.identity.backend != _user_args().get("physics-backend") or not is_equal_approx(sim.dt(), 1.0 / 240.0):
			_fail_probe("Invalid setup " + str(backend))
			return
		# The capture owns the draw schedule. Only Simulation.step advances the clock.
		session.set_physics_process(false)
		sim.set_physics_process(false)
		var output_tape := out.get_base_dir().path_join("flight.orfl")
		var source := OS.get_environment("OPENRC_RT_TAPE")
		if replay and not _load_tape(source):
			_fail_probe("Missing or incompatible source log")
			return
		if FileAccess.file_exists(output_tape) or (replay and source == output_tape):
			_fail_probe("Expected a fresh output directory")
			return
		if flight_log.start(output_tape) != OK:
			_fail_probe(flight_log.failure)
			return
		var report := {"backend": backend, "full": mode == "full", "rate": 240, "frames": 0,
			"source_sha256": FileAccess.get_sha256(source) if replay else "", "samples": []}
		var every_frame := OS.get_environment("OPENRC_RT_SEQUENCE") == "1"
		var cut := OS.get_environment("OPENRC_RT_CUT")
		if not cut.is_empty() and (cut not in ["pilot", "chase", "orbit"] or cut == _rig.view):
			_fail_probe("Expected a different view for the camera cut")
			return
		report.sequence = every_frame
		report.liftoff_tick = -1
		report.holds = []
		report.start = "runway" if runway else "airborne"
		report.cut = cut
		report.step_ticks = STRIDE
		report.engine_sha256 = FileAccess.get_sha256(OS.get_executable_path())
		report.device = RenderingServer.get_rendering_device().get_device_name()
		report.arguments = OS.get_cmdline_user_args()
		report.quad_azimuth_requested = OS.get_environment("OPENRC_RT_QUAD_AZIMUTH") == "1"
		report.hit_data_requested = OS.get_environment("OPENRC_RT_HIT_DATA") == "1"
		report.field_budget = OS.get_environment("OPENRC_RT_FIELD_BUDGET")
		report.seed = OS.get_environment("OPENRC_CLUB_PITS_SEED")
		report.msaa4 = get_viewport().msaa_3d == Viewport.MSAA_4X
		report.scale_3d = get_viewport().scaling_3d_scale
		var prop_angle := 0.0
		for tick in _ticks + 1:
			if tick > 0:
				if replay:
					sim.inputs = _rows[tick].inputs.duplicate()
				else:
					_source_inputs(sim, tick, runway)
				sim.step()
				prop_angle += TAU * _prop_rate(sim) * sim.dt()
			if sim.tick != tick or not sim.fault_reason.is_empty():
				_fail_probe("Step %d stopped: %s" % [tick, sim.fault_reason])
				return
			if runway and report.liftoff_tick < 0:
				var wheels := Contact.compressions(sim.state, session.aircraft.model.landing_gear)
				if wheels[0] <= 0 and wheels[1] <= 0 and wheels[2] <= 0:
					report.liftoff_tick = tick
			if replay:
				var error := Reader.disagreement(_rows[tick], flight_log._sample({}))
				if not error.is_empty():
					_fail_probe(error)
					return
			if tick % STRIDE != 0:
				continue
			if not _capture_camera(tick, cut):
				_fail_probe("Camera cut was rejected")
				return
			_camera_dt = 0.0 if tick == 0 else STRIDE * sim.dt()
			_t = sim.time()
			var pose := _pose_of(sim.state)
			_render_pose(pose, session.surfaces(), prop_angle)
			World.update(_env, _t, _render_wind(_t), pose.pos, _camera, not _trace_carried_lights())
			_update_aircraft_lights(_t)
			_present_ambient(true)
			_update_aircraft_shadow(pose, lighting_config.get("mode", "legacy") != "legacy")
			if tick == 0:
				for draw in 900:
					await RenderingServer.frame_post_draw
					if draw > 60 and (not tracing or (_ray_tracing.owns_aircraft() and not _ray_tracing.engine_builds_pending())):
						break
				# Ownership can change during warm-up while the simulation is stopped.
				_update_aircraft_shadow(pose, lighting_config.get("mode", "legacy") != "legacy")
			await _before_draw(tick)
			await RenderingServer.frame_post_draw
			var observation := _observe_draw(tick, report)
			if not observation.is_empty():
				_fail_probe(observation)
				return
			report.frames += 1
			if every_frame or _sample_tick(tick):
				var status := _sample_status(tick, report)
				if status.is_empty():
					return
				var rays := [status.samples, status.ambient_samples, status.specular_samples]
				var image := get_viewport().get_texture().get_image()
				var path := out.get_base_dir().path_join(str(tick) + ".png")
				if image.save_png(path) != OK:
					_fail_probe("Could not save frame")
					return
				report.samples.append({"tick": tick, "sha256": FileAccess.get_sha256(path),
					"state": sim.state.to_byte_array().hex_encode(), "flags": status.debug_flags,
					"lit": status.lit_instances, "baked": status.get("baked_albedo_instances", 0),
					"normal_maps": status.get("normal_map_instances", 0), "roughness_maps": status.get("roughness_map_instances", 0),
					"rays": rays, "view": _rig.view, "fov": _camera.fov,
					"camera": str(_camera.global_transform), "transform": var_to_bytes(_camera.global_transform).hex_encode()})
				if runway and tick in [240, 960]:
					# Draw the exact same accepted state for eight additional frames.
					var before: PackedByteArray = sim.state.to_byte_array()
					for hold in 8:
						await RenderingServer.frame_post_draw
					var held := out.get_base_dir().path_join("held_%d.png" % tick)
					if sim.tick != tick or sim.state.to_byte_array() != before or get_viewport().get_texture().get_image().save_png(held) != OK:
						_fail_probe("Unstable frozen state at %d" % tick)
						return
					report.holds.append({"tick": tick, "sha256": FileAccess.get_sha256(held),
						"identical": FileAccess.get_sha256(held) == report.samples.back().sha256})
		var draw_error := await _finish_draws(report)
		if not draw_error.is_empty():
			_fail_probe(draw_error)
			return
		if runway and report.liftoff_tick <= 0:
			_fail_probe("Runway roll failed to reach lift-off")
			return
		if flight_log.stop() != OK:
			_fail_probe(flight_log.failure)
			return
		var checked := Reader.inspect(output_tape)
		if not checked.get("ok", false) or not checked.complete or checked.first_tick != 0 or checked.footer.final_tick != _ticks:
			_fail_probe("Incomplete output log")
			return
		report.tape_sha256 = FileAccess.get_sha256(output_tape)
		report.matched = _rows.size()
		var output := FileAccess.open(out, FileAccess.WRITE)
		if output == null:
			_fail_probe("Cannot write report")
			return
		output.store_string(JSON.stringify(report, "  ") + "\n")
		output.close()
		print("V1 flight ", report.frames, " frames, ", report.matched, " matched ticks")
		get_tree().quit()

	func _accept_header(header: Dictionary) -> bool:
		var replay := Reader.prepare_replay(header)
		if not replay.get("ok", false):
			printerr(replay.get("error", "replay refused"))
			return false
		var exact: bool = replay.stage_backend == session.stage_backend_identity()
		replay.flight.free()
		return exact

	func _load_tape(path: String) -> bool:
		var checked := Reader.inspect(path)
		if not checked.get("ok", false) or not checked.complete or checked.first_tick != 0 \
				or checked.footer.final_tick != _ticks or not _accept_header(checked.header):
			return false
		var stream := FileAccess.open(path, FileAccess.READ)
		stream.seek(8)
		FlightLog.read_packet(stream)
		while stream.get_position() < stream.get_length():
			var packet := FlightLog.read_packet(stream)
			if not packet.ok:
				return false
			if packet.value.kind == "footer":
				break
			for row: Dictionary in packet.value.rows:
				if row.tick != _rows.size() or not row.intervention.is_empty():
					return false
				_rows.append(row)
		return _rows.size() == _ticks + 1


func _initialize() -> void:
	root.add_child.call_deferred(Flight.new())
