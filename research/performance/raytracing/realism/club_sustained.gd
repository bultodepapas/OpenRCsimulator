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


# Optional GPU timestamp boundaries for a private diagnostic flight only.
# Pre-opaque follows depth. The interval between callbacks also includes
# pre-opaque work such as shadow maps. Never qualify a preset with these on.
class PassMark extends CompositorEffect:
	var title: String

	func _render_callback(_kind: int, _data: RenderData) -> void:
		RenderingServer.get_rendering_device().capture_timestamp(title)


class PassTimer extends "club_gpu.gd":
	var stages: Array[Dictionary] = []

	func install(camera: Camera3D) -> void:
		if camera.compositor == null:
			camera.compositor = Compositor.new()
		var effects := camera.compositor.compositor_effects
		for before: bool in [true, false]:
			var mark := PassMark.new()
			mark.title = "club_pre" if before else "club_post"
			mark.effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_PRE_OPAQUE if before \
				else CompositorEffect.EFFECT_CALLBACK_TYPE_POST_OPAQUE
			effects.append(mark)
		camera.compositor.compositor_effects = effects

	func _timestamps(tick: int) -> void:
		var rd := RenderingServer.get_rendering_device()
		var record := {"frame": rd.get_captured_timestamps_frame()}
		for i in rd.get_captured_timestamps_count():
			var label := rd.get_captured_timestamp_name(i)
			if label.begins_with(TAG):
				record.tick = int(label.trim_prefix(TAG))
			elif label in ["club_pre", "club_post", "OpenRC Ray-Traced Caster Scene", "Render 3D Scene", "Render Opaque Pass"]:
				if record.has(label):
					record.duplicate_mark = true
				record[label] = rd.get_captured_timestamp_gpu_time(i)
		if record.has("tick"):
			_record_stage.call_deferred(record)
		super(tick)

	func _record_stage(record: Dictionary) -> void:
		stages.append(record)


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
		# The base recorder can finish synchronously. Never queue a draw after its receipt.
		if _frametime_samples.finished:
			return
		if live_start == 0.0 and _frametime_samples._actual_sample_start_usec >= 0:
			live_start = Time.get_unix_time_from_system()
			if marker != null:
				marker.show()
		if marker != null and live_start > 0.0:
			marker.queue_redraw()

	func _finish_frame_time(exit_code: int = OK) -> void:
		var end := Time.get_unix_time_from_system()
		if marker != null:
			marker.hide()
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
			"capture_id": OS.get_environment("OPENRC_DIAGNOSTIC_CAPTURE_ID"), "executable": OS.get_executable_path(),
			"engine_sha256": FileAccess.get_sha256(OS.get_executable_path()), "arguments": OS.get_cmdline_user_args(),
			"pilot_seed": PILOT_SEED, "seed": OS.get_environment("OPENRC_CLUB_PITS_SEED")}
		var controls := HashingContext.new()
		var states := HashingContext.new()
		var poses := HashingContext.new()
		for digest: HashingContext in [controls, states, poses]:
			digest.start(HashingContext.HASH_SHA256)
		var prop_angle := 0.0
		var distance := 0.0
		var profile_arm := OS.get_environment("OPENRC_CLUB_PASSES")
		var pass_timer: PassTimer
		var shadow_us := PackedInt64Array()
		if profile_arm.is_empty():
			timing = GPU.new()
		else:
			var variants := {"full": [16, 4, 1], "one_sun": [1, 4, 1], "no_ambient": [16, 0, 1], "no_gloss": [16, 4, 0]}
			if arm == "full" and variants.has(profile_arm) and is_instance_valid(_ray_tracing):
				_expected_full_rays = variants[profile_arm]
				_ray_tracing.samples = _expected_full_rays[0]
				_ray_tracing.ambient_samples = _expected_full_rays[1]
				_ray_tracing.specular_samples = _expected_full_rays[2]
			elif arm != "patched_off" or profile_arm != "off":
				_fail_probe("Unexpected pass diagnostic arm")
				return
			pass_timer = PassTimer.new()
			pass_timer.install(_camera)
			timing = pass_timer
		# At the player's 120 FPS cap draw twice as often, keeping all 60 s of flight.
		# Accelerated pass profiling deliberately retains the original 60 Hz tape.
		var stride := 2 if pass_timer == null and Engine.max_fps == 120 else STRIDE
		report.step_ticks = stride
		for tick in TICKS + 1:
			if tick > 0:
				var north: float = sim.state[0]
				var east: float = sim.state[1]
				# Manual stepping bypasses the normal pause loop. A lost input would
				# otherwise advance the aircraft on stale commands for the rest of the tape.
				session._physics_process(sim.dt())
				if sim.paused or pilot.input_reads != tick:
					_fail_probe("Circuit interrupted before tick %d, paused=%s, pilot reads=%d" % [tick, sim.paused, pilot.input_reads])
					return
				sim.step()
				prop_angle += TAU * _prop_rate(sim) * sim.dt()
				distance += sqrt(pow(sim.state[0] - north, 2) + pow(sim.state[1] - east, 2))
			if sim.tick != tick or not sim.fault_reason.is_empty() or not session.crash.is_empty() \
					or not session.prop_strike.is_empty() or not pilot.failure.is_empty():
				_fail_probe("Circuit interrupted at %d: %s %s" % [tick, pilot.failure, sim.fault_reason])
				return
			controls.update(sim.inputs.to_byte_array())
			states.update(var_to_bytes([sim.state, sim.aux, sim.continuous, sim.modes, sim.last_loads]))
			if tick % stride != 0:
				continue
			_flush_presentation_observers()
			_camera_dt = 0.0 if tick == 0 else stride * sim.dt()
			_t = sim.time()
			var pose := _pose_of(sim.state)
			_render_pose(pose, session.surfaces(), prop_angle)
			World.update(_env, _t, _render_wind(_t), pose.pos, _camera, not _trace_carried_lights())
			_update_aircraft_lights(_t)
			_present_ambient(true)
			var before := Time.get_ticks_usec() if pass_timer != null else 0
			_update_aircraft_shadow(pose, true)
			if pass_timer != null:
				shadow_us.append(Time.get_ticks_usec() - before)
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
		if pass_timer != null:
			report.passes = {"arm": profile_arm, "stages": pass_timer.stages, "shadow_update_us": shadow_us}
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
		print("Club result SHA256 ", FileAccess.get_sha256(out))
		print("Club circuit ", sim.tick, " ticks, ", report.frames, " draws")
		get_tree().quit()


# Exported flight logs are bound to the executable. Record each private build's
# own scripted flight and compare every accepted state, input and draw offline.
class Pictures extends "club_flight_probe.gd".Flight:
	var tape := HashingContext.new()

	# The optional pilot review keeps the usual comparison frames and fills in
	# motion at the probe's 60 Hz draw rate. Never read back a timed circuit.
	var motion_review := false

	func _sample_tick(tick: int) -> bool:
		if motion_review:
			if green_bank or (tick >= 1800 and tick < 2040) or (tick >= 2628 and tick < 2868):
				return true
		return super(tick)

	func _record_source() -> bool:
		return true

	func _source_inputs(sim: Node, tick: int, runway: bool) -> void:
		if tick == 1:
			tape.start(HashingContext.HASH_SHA256)
		_hash_tick(sim)
		super(sim, tick, runway)

	func _hash_tick(sim: Node) -> void:
		tape.update(var_to_bytes([sim.tick, sim.inputs, sim.state, sim.aux, sim.continuous, sim.modes, sim.last_loads]))

	func _finish_draws(report: Dictionary) -> String:
		_hash_tick(session.sim)
		report.accepted_sha256 = tape.finish().hex_encode()
		return await super(report)


# Use the real saved preset. Medium changes both the sun count and ambient range.
func _preset(scene) -> bool:
	var quality := OS.get_environment("OPENRC_CLUB_QUALITY")
	if quality.is_empty() or quality == "high":
		return true
	if quality != "medium" or scene.arm not in ["full", "patched_off"] \
			or not OS.get_environment("OPENRC_CLUB_PASSES").is_empty():
		return false
	scene.expected_quality = quality
	scene._expected_full_rays = [8, 4, 1]
	return true


func _pictures(view: String) -> void:
	var scene := Pictures.new()
	var args := scene._user_args()
	scene.motion_review = view.ends_with("_motion")
	view = view.trim_suffix("_motion")
	var bank := view == "bank"
	scene.arm = OS.get_environment("OPENRC_RT_ARM")
	# V1 checks the installed backend against this argument before recording.
	if not _preset(scene) or view not in ["bank", "landing"] or scene.arm not in ["full", "patched_off"] \
			or args.get("physics-backend") != "native" \
			or not args.has("capture") or not args.has("out") or args.get("rt") != "settings" \
			or args.get("view") != ("closeup" if bank else "pilot") \
			or args.get("time-of-day") != ("08:00" if bank else "12:00") \
			or args.get("landscape", "club_field") != ("green_paradise" if bank else "club_field") \
			or (bank and args.get("alt") != "4") or args.get("weather") != "calm" \
			or not OS.get_environment("OPENRC_RT_TAPE").is_empty() or not OS.get_environment("OPENRC_CLUB_PASSES").is_empty():
		scene.free()
		get_tree().quit(2)
		return
	scene.mode = "full" if scene.arm == "full" else "off"
	scene.requested_mode = scene.mode
	scene.light_trial = "flat_" + scene.expected_quality if scene.mode == "full" else "flat_off"
	scene.green_bank = bank
	scene.landing_direction = "" if bank else "east"
	scene.display_file = "user://settings.cfg.display"
	var profile := ConfigFile.new()
	profile.set_value("meta", "schema", 1)
	profile.set_value("graphics", "ray_tracing", scene.mode)
	profile.set_value("graphics", "ray_tracing_quality", scene.expected_quality)
	if FileAccess.file_exists(scene.display_file) or profile.save(scene.display_file) != OK:
		scene.free()
		get_tree().quit(2)
		return
	flight = scene
	add_child(scene)


func _ready() -> void:
	var view := OS.get_environment("OPENRC_CLUB_PICTURES")
	if not view.is_empty():
		_pictures(view)
		return
	var scene := Circuit.new()
	var args := scene._user_args()
	scene.arm = OS.get_environment("OPENRC_RT_ARM")
	if not _preset(scene) or scene.arm not in ["official_off", "patched_off", "full"] or not scene.expected_renderer() \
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
	profile.set_value("graphics", "ray_tracing_quality", scene.expected_quality)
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
