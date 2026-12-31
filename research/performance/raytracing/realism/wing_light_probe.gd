## VQ-RTL-L1/L2/A4/L6a. One research editor, one Club approach and one near field.
## The lit arm records the source. Other arms verify each draw against that run.
extends SceneTree


class Flight extends "club_flight_probe.gd".Flight:
	const FLAGS := {"lit": 200, "raw": 712, "filtered": 1736, "three": 1736, "rotated": 1736, "fallback": 1736}
	const EXPECTED := {
		"enabled": true, "active": true, "engine_scene": true, "engine_shadow_ownership": true,
		"engine_error": "", "blas_failed": 0, "surface_table_available": true, "material_probe_result": "ready",
		"specular_samples": 1, "specular_range": 2.5, "specular_max_roughness": 0.25,
		"specular_hit_color": true, "specular_strength": 1.0, "ambient_range": 5.0, "ambient_strength": 1.0,
		"field_budget": "", "frame_index": 0,
	}
	var ssao := false
	var _source := {}
	var _sample := {}
	var _generation := 0
	var _review_folder := ""
	var _held := {}
	var _held_error := ""

	static func in_window(tick: int) -> bool:
		return absi(tick - 1920) <= 32 or absi(tick - 2400) <= 32 or absi(tick - 2880) <= 32

	func _sample_tick(tick: int) -> bool:
		if not _review_folder.is_empty():
			return tick in [1920, 2400, 2748, 2880]
		return super(tick)

	# Keep the extra camera draws outside all three uninterrupted motion windows.
	func _before_draw(tick: int) -> void:
		if _review_folder.is_empty():
			await super(tick)
			return
		if tick != 2436:
			return
		var view := _camera.global_transform
		var fov := _camera.fov
		var center: Vector3 = _airplane.root.global_position
		var eye := center + Vector3(-1.75, -0.95, 0.53)
		eye.y = maxf(eye.y, 0.10)
		_camera.fov = 53.0
		_camera.look_at_from_position(eye, center, Vector3.UP)
		_held_error = await _held_view("underside", tick)
		if _held_error.is_empty():
			var porch: Dictionary = preload("res://scenery/capture_views.gd").DETAIL_VIEWS.clubhouse_porch
			_camera.fov = porch.fov
			_camera.look_at_from_position(Frames.ned_to_render(porch.eye), Frames.ned_to_render(porch.at), Vector3.UP)
			_held_error = await _held_view("porch", tick)
		_camera.global_transform = view
		_camera.fov = fov

	func _held_view(label: String, tick: int) -> String:
		for draw in 6:
			await RenderingServer.frame_post_draw
		var engine: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		var error := check_terms(arm, engine, _generation)
		if not error.is_empty():
			return label + " " + error
		if session.sim.tick != tick or not engine.active or not engine.engine_shadow_ownership \
				or engine.pending_builds or _env.ssao_enabled != ssao or get_viewport().get_camera_3d() != _camera:
			return "Unsettled camera or lighting at " + label
		_generation = engine.material_probe_generation
		var row := {"tick": tick, "tlas_instances": engine.tlas_instances, "lit_instances": engine.lit_instances,
			"lit_reflection_only": engine.lit_reflection_only, "pending_builds": engine.pending_builds,
			"generation": _generation, "camera": str(_camera.global_transform), "fov": _camera.fov,
			"pose": var_to_bytes([tick, _camera.global_transform, _camera.fov, _airplane.root.global_transform,
				_airplane.propeller.rotation.z, session.surfaces(), _sun.global_basis.z, _sun.light_color,
				_sun.light_energy, _env.tonemap_exposure, _env.tonemap_mode, ShaderClock.last_clock]).hex_encode()}
		if not _record_source():
			error = match_draw(_source.held_views.get(label, {}), row)
			if not error.is_empty():
				return label + " " + error
		var path := _review_folder.path_join(label + ".png")
		if get_viewport().get_texture().get_image().save_png(path) != OK:
			return "Could not save " + label
		row.sha256 = FileAccess.get_sha256(path)
		_held[label] = row
		return ""

	func _record_source() -> bool:
		return arm == "lit"

	func _capture(time: float, commands: Dictionary, out: String) -> void:
		if OS.get_environment("OPENRC_RT_WING_REVIEW") == "1":
			_review_folder = out.get_base_dir()
		_env.ssao_enabled = ssao
		await super(time, commands, out)

	# V1 still checks the source header, every control and accepted state.
	func _load_tape(path: String) -> bool:
		if not super(path):
			return false
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path.get_base_dir().path_join("result.json")))
		if not data is Dictionary or data.get("arm") != "lit" or data.get("tape_sha256") != FileAccess.get_sha256(path) \
				or data.get("draws", []).size() != Approach.TICKS / STRIDE + 1:
			return false
		if bool(data.get("wing_review", false)) != (not _review_folder.is_empty()):
			return false
		if not _review_folder.is_empty():
			var held: Variant = data.get("held_views")
			if not held is Dictionary or not held.get("underside") is Dictionary or not held.get("porch") is Dictionary:
				return false
		_source = data
		return true

	static func check_terms(name_of_arm: String, engine: Dictionary, prior: int) -> String:
		var three := name_of_arm in ["three", "rotated"]
		var expected := EXPECTED.merged({"debug_flags": FLAGS[name_of_arm], "samples": 4 if three else 16,
			"ambient_samples": 3 if three else 4, "quad_azimuth": name_of_arm in ["rotated", "fallback"]})
		for key: String in expected:
			if engine.get(key) != expected[key]:
				return "%s expected %s, saw %s" % [key, expected[key], engine.get(key)]
		var generation := int(engine.get("material_probe_generation", 0))
		var count := int(engine.get("tlas_instances", 0))
		var lit := int(engine.get("lit_instances", 0))
		if generation <= prior or generation != engine.get("material_probe_attempt") \
				or count != engine.get("material_probe_count") or count != engine.get("surface_table_count"):
			return "Stale or mismatched material publication"
		if lit <= 0 or lit > count or engine.get("surface_table_reason") != ("lit_ready" if lit == count else "lit_partial") \
				or engine.get("lit_reflection_only", 0) <= 0 or engine.get("traced_instances", 0) <= 0:
			return "Missing lit spans or reflection-only field"
		return ""

	static func match_draw(source: Dictionary, draw: Dictionary) -> String:
		for key in ["tick", "pose", "tlas_instances", "lit_instances", "lit_reflection_only", "pending_builds"]:
			if not source.has(key) or source[key] != draw.get(key):
				return "Different %s from lit control at tick %d" % [key, draw.tick]
		return ""

	func _observe_draw(tick: int, report: Dictionary) -> String:
		if not _held_error.is_empty():
			return _held_error
		var flight := _ray_tracing_status()
		if flight.state != "ACTIVE" or not flight.owns_aircraft or not flight.engine_owns_casters or _shadow.visible \
				or flight.seam != "integrated" or flight.caster_scene.effective != "engine" or not flight.scene_live \
				or not flight.scene_confirmed or not flight.effect_error.is_empty() or flight.frames_submitted <= _last_count \
				or flight.engine_scene.marked.get("reflection_field", 0) <= 0 or not flight.static.whole_field.live:
			return "Expected integrated Full, aircraft ownership and a marked field at tick %d" % tick
		_last_count = flight.frames_submitted
		var engine: Dictionary = flight.engine_status
		var error := check_terms(arm, engine, _generation)
		if not error.is_empty():
			return "%s at tick %d" % [error, tick]
		_generation = engine.material_probe_generation
		if tick == 0:
			report.wing_review = not _review_folder.is_empty()
			if report.wing_review:
				report.motion = []
				report.held_views = _held
			report.arm = arm
			report.ssao = ssao
			report.draws = []
			report.field = landscape_id
			report.renderer = RenderingServer.get_current_rendering_method()
			report.driver = RenderingServer.get_current_rendering_driver_name()
			report.directional_fill = preload("res://render/world/sky_light.gd").by_direction()
			report.traced_field_caster = _traced_field_caster()
			if landscape_id != "club_field" or report.traced_field_caster.is_empty() or engine.pending_builds != 0:
				return "No field caster confirmed after warm-up"
			if not _record_source():
				for key in ["engine_sha256", "device", "field", "renderer", "driver", "seed", "msaa4", "ssao", "directional_fill", "sequence"]:
					if _source.get(key) != report[key]:
						return "Different %s from lit control" % key
		if _rig.view != _user_args().view or get_viewport().get_camera_3d() != _camera or _env.ssao_enabled != ssao \
				or not is_equal_approx(ShaderClock.last_clock, tick / 240.0) or not _sun.shadow_enabled or _sun.shadow_opacity <= 0.0 \
				or not session.crash.is_empty() or not session.prop_strike.is_empty():
			return "Lost requested view, SSAO, clock, light or aircraft at tick %d" % tick
		# Compare the displayed pose and light as bytes, independently of JSON float precision.
		var pose := var_to_bytes([tick, _rig.view, _camera.global_transform, _camera.fov, _airplane.root.global_transform,
			_airplane.propeller.rotation.z, session.surfaces(), _sun.global_basis.z, _sun.light_color, _sun.light_energy,
			_env.tonemap_exposure, _env.tonemap_mode, _sun.shadow_opacity, ShaderClock.last_clock]).hex_encode()
		_sample = {"debug_flags": engine.debug_flags, "samples": engine.samples, "ambient_samples": engine.ambient_samples,
			"specular_samples": engine.specular_samples, "lit_instances": engine.lit_instances}
		# Never save the borrowed RIDs in the research status.
		var draw := {"tick": tick, "pose": pose, "owns_aircraft": flight.owns_aircraft, "submitted": _last_count}
		for key in ["material_probe_generation", "material_probe_attempt", "surface_table_reason", "surface_table_count",
				"tlas_instances", "lit_reflection_only", "material_probe_edge_bytes", "pending_builds", "quad_azimuth",
				"frame_index", "specular_range", "ambient_range"]:
			draw[key] = engine[key]
		draw.merge(_sample)
		if report.wing_review and in_window(tick):
			var crop := get_viewport().get_texture().get_image().get_region(Rect2(640, 392, 640, 464))
			var path := _review_folder.path_join("motion_%d.png" % tick)
			if crop.save_png(path) != OK:
				return "Cannot save motion crop at %d" % tick
			report.motion.append({"tick": tick, "sha256": FileAccess.get_sha256(path)})
		report.draws.append(draw)
		return "" if _record_source() else match_draw(_source.draws[report.frames], draw)

	func _sample_status(_tick: int, _report: Dictionary) -> Dictionary:
		return _sample


func _initialize() -> void:
	var flight := Flight.new()
	var args := flight._user_args()
	flight.arm = OS.get_environment("OPENRC_RT_ARM")
	var ao := OS.get_environment("OPENRC_RT_SSAO")
	var valid: bool = Flight.FLAGS.has(flight.arm) and ao in ["on", "off"] and args.has("capture") and args.has("out") \
		and args.get("rt") == "full" and args.get("rt_quality") == "high" and args.get("view") in ["pilot", "chase", "closeup"] \
		and args.get("time-of-day") == "12:00" and args.get("weather") == "calm" and OS.get_environment("OPENRC_CLUB_PITS_SEED") == "VQ-RTL" \
		and flight._record_source() == OS.get_environment("OPENRC_RT_TAPE").is_empty()
	for key in ["ARGS", "CUT", "HORIZON", "TERRAIN", "SKY", "FIELD_BUDGET", "HIT_DATA", "BAKED"]:
		valid = valid and OS.get_environment("OPENRC_RT_" + key).is_empty()
	for key: String in args:
		if key not in ["out", "capture", "t", "aircraft", "view", "physics-backend", "time-of-day", "weather", "engine_shadows",
				"rt", "rt_quality", "rt_realism", "rt_samples", "rt_ambient", "rt_debug_flags", "rt_field"]:
			valid = false
	if not valid:
		flight.free()
		printerr("Expected an isolated Wing light comparison. See the flight recipe.")
		quit(2)
		return
	flight.mode = "full"
	flight.ssao = ao == "on"
	flight.landing_direction = "east"
	root.add_child.call_deferred(flight)
