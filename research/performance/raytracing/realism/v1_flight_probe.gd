## V1. Record once with lane Off and replay the accepted commands during Full draws.
extends SceneTree


class Flight extends "res://main.gd":
	const Reader := preload("res://tools/flight_log_cli.gd")
	const TICKS := 480
	const STRIDE := 4
	var _rows: Array = []

	func _fail_probe(message: String) -> void:
		printerr("V1 flight: ", message)
		get_tree().quit(2)

	func _capture(_time: float, _commands: Dictionary, out: String) -> void:
		var sim: Node = session.sim
		var full: bool = _user_args().get("rt") == "full"
		var backend: Dictionary = session.stage_backend_status()
		if _scripted or not session.physics_enabled or sim.tick != 0 or full != is_instance_valid(_ray_tracing) \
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
		if full and not _load_tape(source):
			_fail_probe("Missing or incompatible source log")
			return
		if flight_log.start(output_tape) != OK:
			_fail_probe(flight_log.failure)
			return
		var report := {"backend": backend, "full": full, "rate": 240, "frames": 0,
			"source_sha256": FileAccess.get_sha256(source) if full else "", "samples": []}
		var prop_angle := 0.0
		for tick in TICKS + 1:
			if tick > 0:
				if full:
					sim.inputs = _rows[tick].inputs.duplicate()
				else:
					sim.inputs[0] = 0.08 if tick < 160 else (-0.08 if tick < 320 else 0.0)
					sim.inputs[1] = -0.02
					sim.inputs[2] = 0.01
					sim.inputs[3] = 0.55
				sim.step()
				prop_angle += TAU * Commands.prop_rev_per_sec(session.commands) * sim.dt()
			if sim.tick != tick or not sim.fault_reason.is_empty():
				_fail_probe("Step %d stopped: %s" % [tick, sim.fault_reason])
				return
			if full:
				var error := Reader.disagreement(_rows[tick], flight_log._sample({}))
				if not error.is_empty():
					_fail_probe(error)
					return
			if tick % STRIDE != 0:
				continue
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
					if draw > 60 and (not full or (_ray_tracing.owns_aircraft() and not _ray_tracing.engine_builds_pending())):
						break
			await RenderingServer.frame_post_draw
			report.frames += 1
			if tick % 120 == 0:
				var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
				if (full and (not status.active or status.debug_flags != 3389128 or status.lit_instances <= 0 \
						or not _ray_tracing.owns_aircraft())) or (not full and status.enabled):
					_fail_probe("Wrong rendering mode at tick %d" % tick)
					return
				var image := get_viewport().get_texture().get_image()
				var path := out.get_base_dir().path_join(str(tick) + ".png")
				if image.save_png(path) != OK:
					_fail_probe("Could not save frame")
					return
				report.samples.append({"tick": tick, "sha256": FileAccess.get_sha256(path),
					"state": sim.state.to_byte_array().hex_encode(), "flags": status.debug_flags,
					"lit": status.lit_instances, "camera": str(_camera.global_transform)})
		if flight_log.stop() != OK:
			_fail_probe(flight_log.failure)
			return
		var checked := Reader.inspect(output_tape)
		if not checked.get("ok", false) or not checked.complete or checked.first_tick != 0 or checked.footer.final_tick != TICKS:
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

	func _load_tape(path: String) -> bool:
		var checked := Reader.inspect(path)
		if not checked.get("ok", false) or not checked.complete or checked.first_tick != 0 or checked.footer.final_tick != TICKS:
			return false
		var replay := Reader.prepare_replay(checked.header)
		if not replay.get("ok", false):
			printerr(replay.get("error", "replay refused"))
			return false
		var exact: bool = replay.stage_backend == session.stage_backend_identity()
		replay.flight.free()
		if not exact:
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
		return _rows.size() == TICKS + 1


func _initialize() -> void:
	root.add_child.call_deferred(Flight.new())
