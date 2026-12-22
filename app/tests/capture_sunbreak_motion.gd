## VQ-04b-S09. Advance the pilot camera every eight native ticks. Each launch
## either captures images or measures viewport cost without reading any pixels.
extends "res://tests/capture_sunbreak_flight.gd"

const Spec := preload("res://spec.gd")
const Wing = preload("res://aircraft/ugly_stik_geometry.gd").DATA.wing
const DISTANCES := [50, 100, 200]
const BANK_TICK := 2640
const RANGE_FRAMES := 24
const STEP := 8
const LEAD := 24
const START := {"pass": 2408, "landing": 2648}
const FRAMES := 90

var _zoom_pairs := false
var _ranges := false
var _profile := false
var _unshaded := false


func _sequence() -> void:
	_profile = "--profile" in OS.get_cmdline_user_args()
	_unshaded = "--unshaded" in OS.get_cmdline_user_args()
	_ranges = "--ranges" in OS.get_cmdline_user_args()
	_zoom_pairs = "--zoom-pairs" in OS.get_cmdline_user_args()
	if _zoom_pairs:
		if _ranges or OS.get_environment("OPENRC_STIK_CLOUD_FILM") != "0":
			_report.errors.append("Camera pairs require the stock film and a separate launch")
			return
		_ranges = true
	if _ranges and _profile:
		_report.errors.append("Range trials require images")
		return
	if _unshaded and (_profile or OS.get_environment("OPENRC_STIK_CLOUD_FILM") != "1"):
		_report.errors.append("Unshaded control requires a film capture")
		return
	var rid := root.get_viewport_rid()
	if _profile:
		RenderingServer.viewport_set_measure_render_time(rid, true)
	await super._sequence()
	if _profile:
		RenderingServer.viewport_set_measure_render_time(rid, false)
	_report.format = "VQ-04b-S09-ranges" if _ranges else "VQ-04b-S09-motion"
	_report.profile = _profile
	_report.unshaded = _unshaded
	var parent := "res://tests/capture_sunbreak_flight.gd"
	_report.sources[parent] = FileAccess.get_sha256(parent)
	var expected := DISTANCES.size() * 4 * RANGE_FRAMES if _ranges else 2 * FRAMES
	if _zoom_pairs:
		# Leave the final frame_post_draw callback before freeing the flight and quitting.
		await process_frame
		_report.format = "CAM-22-zoom"
		expected += 4 * RANGE_FRAMES # Extra low crossing at 100 m.
		for path in ["res://render/pilot_camera.gd", "res://render/camera/camera_rig.gd"]:
			_report.sources[path] = FileAccess.get_sha256(path)
	if _report.frames.size() != expected:
		_report.errors.append("Incomplete pilot sequences")


func _trial_sky() -> Dictionary:
	var fair := super._trial_sky()
	if _ranges:
		# The default deck leaves both distant routes in direct sun. Use a
		# single fair-weather deck covering all six paths for the bank test.
		fair.seed = 1254
	return fair


func _maneuvers(trim: Dictionary) -> void:
	if not _ranges:
		await super._maneuvers(trim)
		return
	var rig := _flight._rig
	if not rig.auto_zoom or rig.zoom_law != "constant" or rig.pilot_zoom != 1.0 or rig.base_fov != Spec.CAMERA.fov_deg:
		_report.errors.append("Expected the default pilot camera")
		return
	for distance: int in DISTANCES:
		await _range_pair(distance, 8.0, "")
		if not _report.errors.is_empty():
			break
	if _zoom_pairs and _report.errors.is_empty():
		await _range_pair(100, 2.3, "_low")
	rig.auto_zoom = true
	rig.set_zoom_law("constant")


func _range_pair(distance: int, elevation: float, suffix: String) -> void:
	# Aim the end of the eastbound trim segment 45 degrees west of north.
	# Measure the accepted CG independently after each flight.
	var session := _flight.session
	var rig := _flight._rig
	var travel := Approach.SPEED_MPS * BANK_TICK / 240.0
	var north := distance * cos(deg_to_rad(elevation)) / sqrt(2.0)
	var height := float(Spec.CAMERA.eye_height) + distance * sin(deg_to_rad(elevation))
	var position := PackedFloat64Array([north, -north - travel, -height])
	session.set_start_altitude(height)
	var error := Approach.prepare(session, position, session.trim_at(Approach.SPEED_MPS), true)
	if not error.is_empty():
		_report.errors.append(error)
		return
	for mode in ["auto", "large" if _zoom_pairs else "fixed"]:
		rig.auto_zoom = mode != "fixed"
		rig.set_zoom_law("large" if mode == "large" else "constant")
		for direction: int in [-1, 1]:
			var track := "%s%s_%d_%s" % [mode, suffix, distance, "left" if direction < 0 else "right"]
			await _fly(false, session.start, track, direction)
			if not _report.errors.is_empty():
				return


func _range_sample(f: Dictionary) -> void:
	var airplane: Node3D = _flight._airplane.root
	var camera := _flight._camera
	# Use the nominal trailing tips in the two dihedral frames, including foreshortening.
	var tip := Vector3(Wing.span * 0.5, 0.0, Wing.chord)
	var right: Vector3 = airplane.get_node("wing_frame_right").to_global(tip)
	tip.x *= -1.0
	var left: Vector3 = airplane.get_node("wing_frame_left").to_global(tip)
	f.tip_px = camera.unproject_position(left).distance_to(camera.unproject_position(right))
	f.right_drop_m = left.y - right.y
	f.auto_zoom = _flight._rig.auto_zoom
	if _zoom_pairs:
		f.law = _flight._rig.zoom_law
		f.span_m = _flight._extent.x
	var cache := Atmosphere.CloudShadowMap.diagnostics()
	f.cache = cache.effective
	f.cache_seeds = cache.required_seeds
	if _candidate:
		var film: ShaderMaterial = _flight._stik_cloud_film.material
		f.film_cached = film.get_shader_parameter("cloud_shadow_map_enabled") == true \
			and film.get_shader_parameter("cloud_shadow_map_ground_enabled") == true \
			and film.get_shader_parameter("cloud_shadow_map_seed") == film.get_shader_parameter("appearance_shadow_seed")
	var attitude := Math3.q_to_euler(_flight.session.sim.state.slice(6, 10))
	f.heading_deg = rad_to_deg(attitude[0])
	f.pitch_deg = rad_to_deg(attitude[1])


func _sample(track: String, tick: int, _touchdown: int) -> void:
	if tick % STEP != 0:
		return
	var start := BANK_TICK - (RANGE_FRAMES - 1) * STEP if _ranges else int(START[track])
	var elapsed := tick - start
	if elapsed >= (RANGE_FRAMES if _ranges else FRAMES) * STEP:
		return
	_flight._camera_dt = 0.0 if tick == 0 else STEP * _flight.session.sim.dt()
	if elapsed < -(12 if _ranges else LEAD) * STEP:
		# Carry the pilot zoom and horizon history through the approach without
		# spending GPU frames on the part of the route outside the clip.
		_flight._render_pose(_flight._pose_of(_flight.session.sim.state), _flight.session.surfaces(), _phase)
		_pilot_fov = _flight._camera.fov
		return
	_present("pilot")
	_gear.present_at(1.0)
	_flight._airplane.propeller.rotation.z = _phase * float(_flight._airplane.get("propeller_spin_sign", 1.0))
	if not _bound() or _flight._rig.view != "pilot" or _flight._sun.light_angular_distance != 0.0:
		_report.errors.append("Unexpected wing, view or light at tick %d" % tick)
		return
	var film: ShaderMaterial = _flight._stik_cloud_film.material if _candidate else null
	var strength := 0.0
	if film != null:
		strength = film.get_shader_parameter("cloud_shadow_strength")
		if strength <= 0.0:
			_report.errors.append("Missing shade at tick %d" % tick)
			return
		if _unshaded:
			film.set_shader_parameter("cloud_shadow_strength", 0.0)
	var label := "%s_%04d" % [track, tick]
	if elapsed < 0 or _profile:
		await RenderingServer.frame_post_draw
	else:
		# Keep full frames for scale, with no extra draw.
		var full := tick == BANK_TICK if _ranges else tick in [2840, 3120]
		await _frame(label, 1, Rect2i() if full else CROP)
	var applied := 0.0
	if film != null:
		applied = film.get_shader_parameter("cloud_shadow_strength")
		if _unshaded:
			film.set_shader_parameter("cloud_shadow_strength", strength)
		if applied != (0.0 if _unshaded else strength):
			_report.errors.append("Unexpected shade strength at " + label)
			return
	if _flight.session.sim.tick != tick or not _bound():
		_report.errors.append("Flight advanced during draw at " + label)
		return
	if elapsed < 0:
		return
	var f: Dictionary
	if _profile:
		var rid := root.get_viewport_rid()
		f = {"gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(rid),
			"video_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
			"tick": tick, "camera": Evidence.transform(_flight._camera.global_transform),
			"fov": _flight._camera.fov, "light": Evidence.vector(_flight._sun.global_basis.z),
			"exposure": _flight._env.tonemap_exposure, "sun_energy": _flight._sun.light_energy}
		_report.frames[label] = f
	elif _report.frames.has(label):
		f = _report.frames[label]
	else:
		_report.errors.append("Missing capture at " + label)
		return
	if _ranges:
		_range_sample(f)
	f.strength = applied
	f.bank_deg = _bank()
	f.prop_phase = _phase
	f.model = Evidence.transform(_flight._airplane.root.global_transform)
	f.gear = Array(_flight.session.gear_compressions(_flight.session.sim.state))
	f.analytic_at_vertex = Atmosphere.cloud_sunlight(_panel.to_global(_vertex))
