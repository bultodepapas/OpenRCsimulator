## VQ-RT-F0 / VQ-RTL-V1d / D.1. Fresh processes, one accepted input log.
## Use --rt=settings and the isolated display file below. No research flags or vendor SDK.
extends SceneTree

const Live := preload("v2_live_probe.gd")
const MODES := {"official_off": "off", "aircraft": "aircraft_shadows", "patched_off": "off", "full": "full"}


class Flight extends "v1_flight_probe.gd".Flight:
	const Approach := preload("club_approach.gd")
	const Casters := preload("res://render/ray_tracing/engine_scene.gd")
	const GPU := preload("club_gpu.gd")
	const Review := preload("club_shadow_review.gd")
	var timing: GPU
	var review := false
	var light_trial := ""
	var green_bank := false
	var diagnostic: Review
	var diagnostic_error := ""
	var requested_mode := ""
	var arm := ""
	var mode := ""
	var display_file := ""
	var _last_count := 0
	var _sample_rays := [0, 0, 0]
	var expected_quality := "high"
	var _expected_full_rays := [16, 4, 1]
	var _composite_candidates: Array[MeshInstance3D] = []

	func _saved_display_path() -> String:
		return display_file

	func _capture_mode() -> String:
		return mode

	func _record_source() -> bool:
		return arm == "official_off" or light_trial == "flat_off"

	func _accept_header(header: Dictionary) -> bool:
		if arm not in ["patched_off", "full"]:
			return super(header)
		# Official and custom editors have different version strings. Never load an
		# official checkpoint in the other engine. Drive its own fresh flight with
		# inspected input rows and compare every accepted state from tick zero.
		var backend: Dictionary = session.stage_backend_identity()
		var solver := FlightLog.replay_identity(backend.backend, true)
		var recorded := Reader.recorded_replay_identity(header)
		var inputs := Reader.input_names(header.layout, header.metadata)
		var local := Reader.input_names({"inputs": session.sim.inputs.size()}, session.trace_meta())
		return recorded.ok and recorded.kind == "source-tree-v1" and solver.kind == recorded.kind \
			and solver.sha256.length() == 64 and solver.sha256 == recorded.sha256 \
			and header.stage_backend == backend and header.dt_s == session.sim.dt() \
			and header.aircraft_path == session.aircraft_path and header.ground_field_id == session.ground_field_id \
			and inputs.ok and local.ok and inputs.names == local.names

	func _prop_rate(sim: Node) -> float:
		return sim.aux[0] / 60.0

	func _capture_camera(tick: int, cut: String) -> bool:
		if green_bank:
			if tick == 128:
				return _rig.set_view("orbit")
			# Orbit inherits the previous eye on entry. Move under the wing on the next draw.
			if tick == 132 or tick == 260:
				_rig.orbit.elevation_deg = -20.0
				_rig.orbit.distance = 2.25
				_rig.orbit.azimuth_deg += 80.0 if tick == 132 else -125.0
				_rig.orbit.snap()
			if tick == 376:
				# Look west across the aircraft to include its long shadow on the grass.
				_rig.orbit.elevation_deg = 32.0
				_rig.orbit.azimuth_deg = 58.0
				_rig.orbit.distance = 10.0
				_rig.orbit.snap()
			return true
		if light_trial.is_empty() or timing != null:
			return super(tick, cut)
		# Settle the inspection view between the two pilot windows.
		var view := "closeup" if tick >= 2100 and tick < 2544 else "pilot"
		return _rig.view == view or _rig.set_view(view)

	func _half_ambient() -> void:
		RenderingServer.call(&"openrc_rt_set_ambient", 4, 5.0, 0.5)

	func _before_draw(tick: int) -> void:
		if timing != null:
			if tick == 0 and light_trial == "flat_half":
				# Include the candidate in the 10 s warm-up and every tagged draw.
				RenderingServer.frame_pre_draw.connect(_half_ambient)
			await timing.submit(get_tree(), tick)
		elif diagnostic != null and ((green_bank and tick == 160) or tick in [2400, 2744]):
			diagnostic_error = await diagnostic.capture(self, tick, display_file.get_base_dir())
		elif light_trial.ends_with("_half"):
			# Run after the controller submits normal High. Never change its saved profile.
			RenderingServer.frame_pre_draw.connect(_half_ambient, CONNECT_ONE_SHOT)

	func _finish_draws(report: Dictionary) -> String:
		if RenderingServer.frame_pre_draw.is_connected(_half_ambient):
			RenderingServer.frame_pre_draw.disconnect(_half_ambient)
		if diagnostic != null:
			report.shadow_terms = diagnostic.records
		if timing == null:
			return ""
		if report.backend.identity != session.stage_backend_identity():
			return "Backend changed during timing"
		return await timing.finish(get_tree(), report)

	func _sample_tick(tick: int) -> bool:
		if timing != null:
			return false
		if green_bank:
			return tick in [0, 60, 120, 156, 160, 164, 196, 220, 240, 280, 320, 360, 420, 480]
		if not light_trial.is_empty():
			return absi(tick - 1920) <= 32 or absi(tick - 2400) <= 32 or absi(tick - 2748) <= 32
		if review and _rig.view == "pilot":
			# Two one-second windows at 60 Hz. Keep the approach and landing on the same tape.
			return (tick >= 1800 and tick < 2040) or (tick >= 2628 and tick < 2868)
		return super(tick) or (not landing_direction.is_empty() and tick in [2744, 2748])

	func _start_ray_tracing() -> void:
		super()
		# The controller tags the model at bind. Capture eligibility before the
		# first draw hands eligible meshes to the composite.
		if arm == "aircraft" and is_instance_valid(_ray_tracing):
			_composite_candidates = Casters.aircraft_casters(_airplane.root)

	# A2 groups geometry into BLAS. Only the engine confirms per-instance coverage.
	func _coverage() -> Dictionary:
		var model: Node3D = _airplane.root
		var inventory := {}
		for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if not node.is_visible_in_tree() or node.mesh == null:
				continue
			var raster := node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var owner := "raster" if raster else "excluded"
			if arm == "aircraft" and node in _ray_tracing._owned and node in _composite_candidates:
				owner = "composite_candidate"
			elif mode == "full" and RenderingServer.call(Casters.IS_TRACED, node.get_instance()):
				owner = "integrated"
			inventory[str(model.get_path_to(node))] = owner
		return inventory

	func _traced_field_caster() -> String:
		# A positive TLAS count could be entirely aircraft. Ask the engine about
		# actual field geometry once at the settled first draw.
		for entry: Dictionary in _ray_tracing._static_nodes:
			var node := (entry.node as WeakRef).get_ref() as MeshInstance3D
			if node != null and _field_node.is_ancestor_of(node) and RenderingServer.call(Casters.IS_TRACED, node.get_instance()):
				return str(_field_node.get_path_to(node))
		return ""

	# Green has one flat receiver. The whole-field filter deliberately skips flat ground.
	func _green_receiver_only() -> bool:
		if landscape_id != "green_paradise":
			return false
		var grass := _field_node.get_node_or_null("rough") as MeshInstance3D
		return grass != null and grass.is_visible_in_tree() and grass.mesh is PlaneMesh \
			and _field_node.find_children("*", "GeometryInstance3D", true, false) == [grass]

	func _select_capture_view(view: String) -> bool:
		# Landing practice reapplies pilot preferences on reset. Restore the
		# requested inspection camera once, before advancing the tape.
		if not landing_direction.is_empty() and not _rig.set_view(view):
			return false
		return _rig.view == view

	func _source_inputs(sim: Node, tick: int, runway: bool) -> void:
		if green_bank:
			# Post-trim control inputs. The ordinary short flight dives through the
			# grass at a 4 m start, so fly this bank around the solved level trim.
			var roll := 0.30 if tick <= 160 else (-0.30 if tick <= 320 else 0.0)
			sim.inputs = PackedFloat64Array([session.trims.roll + roll, session.trims.pitch,
				session.trims.yaw + 0.22 * roll, session.start.throttle])
		elif landing_direction.is_empty():
			super(sim, tick, runway)
		else:
			sim.inputs = Approach.inputs(tick)

	func _capture(time: float, commands: Dictionary, out: String) -> void:
		# Full also covers the named lighting variants in the wing recorder.
		var lane := arm == "patched_off" or mode == "full"
		if lane != RenderingServer.has_method(&"openrc_rt_get_status") \
				or lane != RayTracingSession.Settings.engine_offers_scene_queries() \
				or RenderingServer.get_current_rendering_method() != "forward_plus" \
				or RenderingServer.get_current_rendering_driver_name() != "vulkan" \
				or not is_equal_approx(get_viewport().scaling_3d_scale, 1.0) or not Atmosphere.natural_light() \
				or not Atmosphere.engine_shadows or not session.weather_is_calm() or lighting_config.mode != "astronomical" \
				or not _select_capture_view(_user_args().view) or not _visual_pose.is_empty():
			_fail_probe("Expected the selected editor, Vulkan Forward+, native scale, calm natural light and requested camera")
			return
		if light_trial == "flat_ambient8":
			# Compare only the ambient count. Preserve the saved High profile.
			if not is_instance_valid(_ray_tracing):
				_fail_probe("Missing Full controller for the ambient comparison")
				return
			_expected_full_rays = [16, 8, 1]
			_ray_tracing.ambient_samples = 8
		if not landing_direction.is_empty():
			_ticks = Approach.TICKS
		await super(time, commands, out)

	func _observe_draw(tick: int, report: Dictionary) -> String:
		if not diagnostic_error.is_empty():
			return diagnostic_error
		var view: String = report.cut if not report.cut.is_empty() and tick >= _ticks / 2 else _user_args().view
		if not light_trial.is_empty():
			view = _rig.view # The reader checks the full cut schedule.
			var directional := light_trial.begins_with("directional_")
			var sky_material := _env.sky.sky_material as ShaderMaterial
			if _env.ambient_light_source != (Environment.AMBIENT_SOURCE_SKY if directional else Environment.AMBIENT_SOURCE_COLOR) \
					or _env.reflected_light_source != Environment.REFLECTION_SOURCE_SKY \
					or (directional and (sky_material == null or not sky_material.get_shader_parameter(&"field_hemisphere") \
					or not sky_material.get_shader_parameter(&"omit_solar_disc_in_ibl"))):
				return "Unexpected sky or ground fill at tick %d" % tick
			if tick == 0:
				report.light_trial = light_trial
				report.directional_fill = _env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY
				report.sky_reflections = _env.reflected_light_source == Environment.REFLECTION_SOURCE_SKY
		if _rig.view != view or get_viewport().get_camera_3d() != _camera or not session.crash.is_empty() \
				or not session.prop_strike.is_empty() or (view == "pilot" and not _camera.is_position_in_frustum(_airplane.root.global_position)) \
				or not is_equal_approx(ShaderClock.last_clock, tick / 240.0) or not _airplane.root.is_visible_in_tree():
			return "Wrong view, clock or aircraft at tick %d" % tick
		var wheels: PackedFloat64Array = session.gear_compressions(session.sim.state)
		var support := false
		for compression in wheels:
			support = support or compression > 0.00001
		if (green_bank and support) or (not landing_direction.is_empty() and support != (tick >= 2748)):
			return "Unexpected wheel contact at tick %d" % tick
		# This is offline inspection. Never add these synchronous status reads to live flight.
		var flight := _ray_tracing_status()
		var request: Dictionary = flight.get("admission", {})
		if request.get("route") != "settings" or request.requested.ray_tracing != requested_mode \
				or request.requested.ray_tracing_quality != expected_quality or request.effective_mode != mode:
			return "Player route mismatch at tick %d: %s" % [tick, request]
		if mode != requested_mode and "scene_queries_unavailable" not in request.notes:
			return "Missing official Full fallback note"
		var engine: Dictionary = flight.get("engine_status", {})
		if arm == "patched_off":
			engine = RenderingServer.call(&"openrc_rt_get_status")
		var count := 0
		if mode == "off":
			if is_instance_valid(_ray_tracing) or flight.state != "NOT_STARTED" or request.reason != "off_requested" \
					or _ray_tracing_session.latched or engine.get("enabled", false) or engine.get("active", false) \
					or engine.get("engine_scene", false) or engine.get("tlas_instances", 0) != 0:
				return "Off submitted tracing at tick %d" % tick
		else:
			if flight.state != "ACTIVE" or not flight.owns_aircraft or _shadow.visible or not flight.scene_confirmed or not flight.scene_live \
					or not _ray_tracing_session.latched or not request.self_test.passed or request.effective_quality != expected_quality \
					or flight.samples != _expected_full_rays[0] or not flight.effect_error.is_empty():
				return "Unconfirmed aircraft shadow at tick %d" % tick
			if arm == "aircraft":
				if flight.seam != "composite" or flight.caster_scene.effective != "script" or flight.owned_meshes <= 0:
					return "Expected the official composite at tick %d" % tick
				count = flight.applied_frames
				_sample_rays = [flight.samples, 0, 0]
			else:
				if flight.seam != "integrated" or flight.caster_scene.effective != "engine" or not flight.engine_owns_casters \
						or not engine.enabled or not engine.active or not engine.engine_scene or not engine.engine_shadow_ownership \
						or engine.tlas_instances <= 0 or engine.traced_instances <= 0 or engine.debug_flags != 0 \
						or not engine.engine_error.is_empty() or not flight.static.whole_field.live \
						or not flight.static.error.is_empty() or not flight.static.dropped.is_empty() \
						or (flight.static.admitted_nodes <= 0 and landscape_id != "green_paradise"):
					return "Expected integrated Full with field and engine ownership at tick %d" % tick
				count = flight.frames_submitted
				_sample_rays = [engine.samples, engine.ambient_samples, engine.specular_samples]
				if _sample_rays != _expected_full_rays:
					return "Unexpected Full rays at tick %d" % tick
			if count <= _last_count:
				return "Stalled trace at tick %d" % tick
			_last_count = count
		if tick == 0:
			report.arm = arm
			report.shadow_review = review
			report.admission = request
			report.field = landscape_id
			report.approach = not landing_direction.is_empty()
			report.milestones = Approach.MILESTONES if report.approach else {}
			report.renderer = RenderingServer.get_current_rendering_method()
			report.driver = RenderingServer.get_current_rendering_driver_name()
			report.viewport = [get_viewport().size.x, get_viewport().size.y]
			report.lighting = lighting_config
			report.sky = sky_config
			report.exposure = _env.tonemap_exposure
			report.sun = var_to_bytes([_sun.global_basis.z, _sun.light_energy, _sun.light_color]).hex_encode()
			report.draws = []
			report.casters = flight.get("static", {})
			report.coverage = _coverage()
			if arm == "full":
				report.traced_field_caster = _traced_field_caster()
				report.receiver_only = _green_receiver_only() and flight.static.admitted_nodes == 0
				if report.traced_field_caster.is_empty() and not report.receiver_only:
					return "No field caster confirmed after warm-up"
		if report.exposure != _env.tonemap_exposure or _sun.shadow_opacity <= 0.0 or not _sun.shadow_enabled:
			return "Exposure changed or lost the casting sun at tick %d" % tick
		report.draws.append({"tick": tick, "view": view, "clock": ShaderClock.last_clock, "fov": _camera.fov,
			"camera": var_to_bytes(_camera.global_transform).hex_encode(),
			"model": var_to_bytes([_airplane.root.global_transform, _airplane.propeller.rotation.z, session.surfaces()]).hex_encode(),
			"support": support, "active": flight.state == "ACTIVE", "cue": _shadow.visible,
			"state": session.sim.state.to_byte_array().hex_encode(), "count": count, "rays": _sample_rays,
			"seam": flight.seam, "owns_aircraft": flight.owns_aircraft, "engine_owner": flight.get("engine_owns_casters", false),
			"traced_instances": engine.get("traced_instances", 0)})
		if green_bank:
			var body: Basis = _airplane.root.global_basis
			report.draws.back().bank_deg = rad_to_deg(atan2(-body.x.y, body.y.y))
		if timing != null or not light_trial.is_empty():
			# Reject research engines even if the optional surface table is disabled.
			if engine.has("surface_table_available") or flight.has("cpu_profile"):
				return "Expected the regular editor with profiling off"
			if arm == "official_off":
				if not engine.is_empty() or RenderingServer.has_method(&"openrc_rt_get_status"):
					return "Unexpected scene query status on the official engine"
				report.draws.back().terms = null
				return ""
			var terms := {}
			for key in ["enabled", "active", "engine_scene", "engine_shadow_ownership", "tlas_instances",
					"debug_flags", "frame_index", "pending_builds", "ambient_samples", "specular_samples",
					"ambient_range", "ambient_strength", "specular_range", "specular_max_roughness",
					"specular_strength", "specular_hit_color", "light_count", "light_samples", "lights_matched"]:
				terms[key] = engine[key]
			report.draws.back().terms = terms
		return ""

	func _sample_status(_tick: int, _report: Dictionary) -> Dictionary:
		return {"samples": _sample_rays[0], "ambient_samples": _sample_rays[1], "specular_samples": _sample_rays[2],
			"debug_flags": 0, "lit_instances": 0}


func _initialize() -> void:
	var flight := Flight.new()
	var args := flight._user_args()
	flight.arm = OS.get_environment("OPENRC_RT_ARM")
	var approach := OS.get_environment("OPENRC_RT_APPROACH") == "1"
	flight.review = OS.get_environment("OPENRC_RT_SHADOW_REVIEW") == "1"
	flight.light_trial = OS.get_environment("OPENRC_RT_LIGHT_TRIAL")
	var valid: bool = MODES.has(flight.arm) and args.get("rt") == "settings" and args.has("capture") \
		and args.get("view") in ["pilot", "chase", "closeup"] and args.has("out") \
		and OS.get_environment("OPENRC_CLUB_PITS_SEED") == "VQ-RTL" and OS.get_environment("OPENRC_RT_ARGS").is_empty() \
		and (flight._record_source() == OS.get_environment("OPENRC_RT_TAPE").is_empty())
	for key: String in args:
		if key not in ["capture", "out", "aircraft", "physics-backend", "t", "weather", "engine_shadows",
				"time-of-day", "sky", "rt", "view", "landscape", "alt", "start"]:
			valid = false
	if approach and (args.has("alt") or args.get("start", "airborne") != "airborne" or args.get("landscape", "club_field") != "club_field"):
		valid = false
	var timed := OS.get_environment("OPENRC_RT_TIMING") == "1"
	if not flight.light_trial.is_empty():
		var prefix := "directional_" if OS.get_environment("OPENRC_RT_DIRECTIONAL_FILL") == "1" else "flat_"
		var trials := [prefix + "high", prefix + "half"]
		if prefix == "flat_" and not timed:
			trials.append("flat_ambient8")
		flight.green_bank = not approach and args.get("landscape") == "green_paradise"
		valid = valid and not flight.review and args.get("view") == ("closeup" if flight.green_bank else "pilot") and ( \
			(flight.arm == "patched_off" and flight.light_trial == prefix + "off") or \
			(flight.arm == "full" and flight.light_trial in trials))
	if OS.get_environment("OPENRC_RT_BANK_TERMS") == "1":
		# Keep the held draws in a separate replay so the moving comparison has no pauses.
		valid = valid and flight.green_bank and flight.light_trial == "flat_high"
		flight.diagnostic = Flight.Review.new()
	if flight.review or (not flight.light_trial.is_empty() and not timed):
		if flight.green_bank:
			valid = valid and args.get("alt") == "4" and args.get("start", "airborne") == "airborne" and args.get("time-of-day") == "08:00"
		else:
			valid = valid and approach and args.get("view") in ["pilot", "chase"] and args.get("time-of-day") == "12:00"
		valid = valid and args.get("weather") == "calm" \
			and OS.get_environment("OPENRC_RT_TIMING").is_empty() and OS.get_environment("OPENRC_RT_SEQUENCE").is_empty() \
			and OS.get_environment("OPENRC_RT_CUT").is_empty()
	if timed:
		valid = valid and approach and flight.arm in ["patched_off", "full"] \
			and (flight.light_trial.is_empty() or flight.light_trial.begins_with("flat_")) \
			and args.get("time-of-day") == "12:00" and args.get("weather") == "calm" \
			and OS.get_environment("OPENRC_RT_FLIGHT_HOST") == "1" and OS.get_environment("OPENRC_RT_SEQUENCE").is_empty() \
			and OS.get_environment("OPENRC_RT_CUT").is_empty() and DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED \
			and "--gpu-validation" not in OS.get_cmdline_args() and OS.get_environment("VK_INSTANCE_LAYERS").is_empty()
		flight.timing = Flight.GPU.new()
	if not valid:
		flight.free()
		printerr("Club flight: expected an isolated settings comparison. See the flight recipe.")
		quit(2)
		return
	flight.mode = MODES[flight.arm]
	flight.requested_mode = flight.mode
	if flight.review and args.view == "chase":
		if flight.arm == "aircraft":
			flight.requested_mode = "full" # Exercise official fallback through saved settings.
		elif flight.arm == "full":
			flight.diagnostic = Flight.Review.new()
	flight.landing_direction = "east" if approach else ""
	flight.display_file = str(args.out).get_base_dir().path_join("settings.cfg.display")
	var profile := ConfigFile.new()
	profile.set_value("meta", "schema", 1)
	profile.set_value("graphics", "ray_tracing", flight.requested_mode)
	profile.set_value("graphics", "ray_tracing_quality", "high")
	if FileAccess.file_exists(flight.display_file) or profile.save(flight.display_file) != OK:
		flight.free()
		printerr("Club flight: expected a fresh writable output directory")
		quit(2)
		return
	if flight.timing != null:
		var host := Live.FlightHost.new()
		host.name = "AppRoot"
		host.flight = flight
		host.add_child(flight)
		root.add_child.call_deferred(host)
	else:
		root.add_child.call_deferred(flight)
