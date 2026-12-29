## C.2 private benchmark scene. Never install this as the player entry point.
extends Node

var flight: Node
var _loading_active := false


# Private desktop observation only. The reader samples one row inside this window.
class DesktopMarker extends Control:
	var tag: int
	var draws := 0
	var gaps := 0
	var last := -1

	func _draw() -> void:
		var frame := Engine.get_frames_drawn()
		if last >= 0 and frame != last + 1:
			gaps += 1
		last = frame
		draws += 1
		# 8-bit sync, 32 bits of the checked capture ID, then a counter and its complement.
		draw_rect(Rect2(32, 32, 288, 8), Color.BLACK)
		_word(0, 0xd3, 8)
		_word(8, tag, 32)
		_word(40, draws, 16)
		_word(56, ~draws, 16)

	func _word(offset: int, value: int, width: int) -> void:
		for i in width:
			if value & (1 << i):
				draw_rect(Rect2(32 + 4 * (offset + i), 32, 4, 8), Color.WHITE)


# Private Off diagnostics only. Use the recorder's exact endpoints so the eight
# phase durations add up to each wall interval. No extra render-server polls.
class WaitProbe extends RefCounted:
	const Phases := preload("res://render/frame_phases.gd")
	var flight: Node
	var phases: RefCounted
	var previous_usec: int
	var info: Dictionary

	func start(owner: Node) -> bool:
		flight = owner
		phases = Phases.acquire(owner.get_tree().root)
		if phases == null:
			return false
		info = phases.metadata()
		if info.separate_render_thread:
			stop()
			return false
		info.enabled = true
		return true

	func sample() -> Dictionary:
		return phases.split(previous_usec, flight._frametimes_last_usec)

	func metadata() -> Dictionary:
		info.engine_sha256 = FileAccess.get_sha256(OS.get_executable_path())
		return info

	func stop() -> void:
		Phases.release(phases)
		phases = null


class Circuit extends "club_flight_probe.gd".Flight:
	const TICKS := 60 * 240
	const PILOT_SEED := 20261021
	var pilot: RefCounted
	var live_start := 0.0
	var marker: DesktopMarker

	func expected_renderer() -> bool:
		var patched := arm != "official_off"
		return RenderingServer.has_method(&"openrc_rt_get_status") == patched \
			and RenderingServer.has_method(&"openrc_rt_is_available") == patched \
			and RayTracingSession.Settings.engine_offers_scene_queries() == patched

	func _install_pilot() -> bool:
		var script: Script = load("res://rt_circuit/sustained_input.gd")
		if script == null:
			return false
		pilot = script.new()
		session.input_enabled = true
		if not pilot.configure(session, field, PILOT_SEED):
			printerr(pilot.failure)
			return false
		session.read_raw = _read_circuit
		return true

	# The general companion gains saturate the Stik's rate-limited controls at
	# this trim. Reduce only the synthetic stick demands and keep its throttle.
	func _read_circuit() -> Dictionary:
		var raw: Dictionary = pilot.read_raw()
		raw.roll *= 0.10
		raw.pitch *= 0.10
		raw.yaw *= 0.10
		return raw

	func _log_frame_time(delta: float) -> void:
		if _frame_diagnostics is WaitProbe:
			_frame_diagnostics.previous_usec = _frametimes_last_usec
		super(delta)
		if live_start == 0.0 and _frametime_samples._actual_sample_start_usec >= 0:
			live_start = Time.get_unix_time_from_system()
			if marker != null:
				marker.show()
		if marker != null and live_start > 0.0:
			marker.queue_redraw()

	func _finish_frame_time(exit_code: int = OK) -> void:
		var end := Time.get_unix_time_from_system()
		if marker != null:
			print("Club desktop ", JSON.stringify({"pid": OS.get_process_id(), "tag": marker.tag,
				"draws": marker.draws, "gaps": marker.gaps,
				"engine_sha256": FileAccess.get_sha256(OS.get_executable_path())}))
		print("Club live ", JSON.stringify({"start": live_start, "end": end, "arm": arm,
			"backend": session.stage_backend_status(), "pilot_error": pilot.failure,
			"inputs": pilot.input_reads, "clearance_m": pilot.min_clearance_m,
			"cache_deferred": GPU._cache_ready(get_tree()), "rt": _ray_tracing_status()}))
		super(exit_code)

	# Run the ordinary input adapter on every tick in each arm. Hash accepted controls,
	# solver outputs and rendered poses separately. A mismatch invalidates the pair.
	func _capture(_time: float, _commands: Dictionary, out: String) -> void:
		var sim: Node = session.sim
		session.set_physics_process(false)
		sim.set_physics_process(false)
		var backend: Dictionary = session.stage_backend_status()
		if not _install_pilot() or backend.identity.backend != "native" or sim.tick != 0 \
				or not is_equal_approx(sim.dt(), 1.0 / 240.0) or not session.weather_is_calm() or get_viewport().size != Vector2i(1920, 1080) \
				or get_viewport().msaa_3d != Viewport.MSAA_4X or get_viewport().scaling_3d_scale != 1.0 \
				or DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
			_fail_probe("Invalid native circuit setup: " + str(backend))
			return
		var report := {"backend": backend, "cut": "", "frames": 0, "device": RenderingServer.get_video_adapter_name(),
			"engine_sha256": FileAccess.get_sha256(OS.get_executable_path()), "arguments": OS.get_cmdline_user_args(),
			"pilot_seed": PILOT_SEED, "seed": OS.get_environment("OPENRC_CLUB_PITS_SEED")}
		var controls := HashingContext.new()
		var states := HashingContext.new()
		var poses := HashingContext.new()
		for digest: HashingContext in [controls, states, poses]:
			digest.start(HashingContext.HASH_SHA256)
		var prop_angle := 0.0
		var distance := 0.0
		timing = GPU.new()
		for tick in TICKS + 1:
			if tick > 0:
				var north: float = sim.state[0]
				var east: float = sim.state[1]
				session._physics_process(sim.dt())
				sim.step()
				prop_angle += TAU * _prop_rate(sim) * sim.dt()
				distance += sqrt(pow(sim.state[0] - north, 2) + pow(sim.state[1] - east, 2))
			if sim.tick != tick or not sim.fault_reason.is_empty() or not session.crash.is_empty() \
					or not session.prop_strike.is_empty() or not pilot.failure.is_empty():
				_fail_probe("Circuit interrupted at %d: %s %s" % [tick, pilot.failure, sim.fault_reason])
				return
			controls.update(sim.inputs.to_byte_array())
			states.update(var_to_bytes([sim.state, sim.aux, sim.continuous, sim.modes, sim.last_loads]))
			if tick % STRIDE != 0:
				continue
			_flush_presentation_observers()
			_camera_dt = 0.0 if tick == 0 else STRIDE * sim.dt()
			_t = sim.time()
			var pose := _pose_of(sim.state)
			_render_pose(pose, session.surfaces(), prop_angle)
			World.update(_env, _t, _render_wind(_t), pose.pos, _camera, not _trace_carried_lights())
			_update_aircraft_lights(_t)
			_present_ambient(true)
			_update_aircraft_shadow(pose, true)
			if tick == 0:
				for draw in 900:
					await RenderingServer.frame_post_draw
					if draw > 60 and (mode == "off" or (is_instance_valid(_ray_tracing) \
							and _ray_tracing.owns_aircraft() and not _ray_tracing.engine_builds_pending())):
						break
				_update_aircraft_shadow(pose, true)
				var start_error := _observe_draw(0, report)
				if not start_error.is_empty():
					_fail_probe(start_error)
					return
			poses.update(var_to_bytes([_camera.global_transform, _camera.fov, _airplane.root.global_transform,
				_airplane.propeller.rotation.z, session.surfaces(), ShaderClock.last_clock]))
			await timing.submit(get_tree(), tick)
			if tick == 0:
				report.start = Time.get_unix_time_from_system()
			await RenderingServer.frame_post_draw
			report.frames += 1
		report.end = Time.get_unix_time_from_system()
		var error := await _finish_draws(report)
		if error.is_empty():
			error = _observe_draw(TICKS, report)
		if not error.is_empty() or pilot.input_reads != TICKS or pilot.min_clearance_m <= 0.0 or distance < 500.0:
			_fail_probe("Incomplete circuit: %s, %d reads, %.1f m" % [error, pilot.input_reads, distance])
			return
		report.merge({"ticks": sim.tick, "distance_m": distance, "clearance_m": pilot.min_clearance_m,
			"inputs_sha256": controls.finish().hex_encode(), "states_sha256": states.finish().hex_encode(),
			"poses_sha256": poses.finish().hex_encode()})
		var file := FileAccess.open(out, FileAccess.WRITE)
		if file == null:
			_fail_probe("Cannot write circuit result")
			return
		file.store_string(JSON.stringify(report))
		file.close()
		print("Club circuit ", sim.tick, " ticks, ", report.frames, " draws")
		get_tree().quit()


func _ready() -> void:
	var scene := Circuit.new()
	var args := scene._user_args()
	scene.arm = OS.get_environment("OPENRC_RT_ARM")
	if scene.arm not in ["official_off", "patched_off", "full"] or not scene.expected_renderer() \
			or args.get("rt") != "settings" \
			or args.has("capture") == args.has("frametimes") or args.get("physics-backend") != "native" \
			or args.get("view") != "chase" or OS.get_environment("OPENRC_CLUB_PITS_SEED") != "VQ-RTL" \
			or not OS.get_environment("OPENRC_RT_SMOKE").is_empty() or not OS.get_environment("OPENRC_RT_ARGS").is_empty():
		scene.free()
		get_tree().quit(2)
		return
	scene.mode = "full" if scene.arm == "full" else "off"
	scene.requested_mode = scene.mode
	scene.display_file = "user://settings.cfg.display"
	var profile := ConfigFile.new()
	profile.set_value("meta", "schema", 1)
	profile.set_value("graphics", "ray_tracing", scene.mode)
	profile.set_value("graphics", "ray_tracing_quality", "high")
	if FileAccess.file_exists(scene.display_file) or profile.save(scene.display_file) != OK:
		scene.free()
		get_tree().quit(2)
		return
	scene.external_controller_selection = true
	scene.trim_throttle = 0.5
	flight = scene
	add_child(scene)
	if args.has("frametimes") and (not scene.startup_complete or not scene._install_pilot()):
		scene._fail_probe("Invalid automatic circuit start")
		return
	if OS.get_environment("OPENRC_CLUB_DESKTOP") == "1":
		var capture := OS.get_environment("OPENRC_DIAGNOSTIC_CAPTURE_ID").replace("-", "")
		if not args.has("frametimes") or capture.length() != 32 or not capture.is_valid_hex_number() \
				or OS.get_environment("OPENRC_CLUB_PHASES") == "1":
			scene._fail_probe("Desktop marker requires a checked live flight without phase timing")
			return
		var layer := CanvasLayer.new()
		layer.layer = 127
		scene.add_child(layer)
		scene.marker = DesktopMarker.new()
		scene.marker.hide()
		scene.marker.tag = capture.left(8).hex_to_int()
		scene.marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(scene.marker)
	if OS.get_environment("OPENRC_CLUB_PHASES") == "1":
		var probe := WaitProbe.new()
		if not args.has("frametimes") or scene.mode != "off" or scene._frame_diagnostics != null \
				or not probe.start(scene):
			scene._fail_probe("Phase timing requires a live Off flight without other diagnostics on the main render thread")
			return
		scene._frame_diagnostics = probe
