## B.3. Observe the same first visible draw that the Home loading probe saves.
extends "../../loading_probe.gd"

const Casters := preload("res://render/ray_tracing/engine_scene.gd")
var _flight_ref: WeakRef
var _views := []
var _full := false
var _issues := []


func _configure_visit(prefs: Dictionary) -> void:
	prefs.paint_favorites[prefs.aircraft] = ""
	prefs.random_sky_on_start = false
	prefs.time_of_day = "day"
	prefs.check_updates = false


func _run() -> void:
	var mode := OS.get_environment("OPENRC_RT_ARGS")
	if mode not in ["--rt=full --rt_quality=high", "--rt=off --rt_quality=high"] \
			or not RenderingServer.has_method(&"openrc_rt_get_status"):
		_fail("Use the patched editor with explicit Off or Full High")
		return
	_full = mode.contains("full")
	await super._run()


func _capture_camera_frame() -> void:
	if not _camera_capture_pending:
		return
	var path := _camera_capture_prefix + ".camera-%d.png" % _camera_uncovered_frames
	if FileAccess.file_exists(path):
		_issues.append("Pre-existing picture " + path)
	super()
	var flight: Node = _app.flight
	_flight_ref = weakref(flight)
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var traced := 0
	var missed := []
	var meshes := Casters.aircraft_casters(flight._airplane.root)
	for mesh in meshes:
		if RenderingServer.call(Casters.IS_TRACED, mesh.get_instance()):
			traced += 1
		elif mesh.is_visible_in_tree():
			missed.append(str(flight._airplane.root.get_path_to(mesh)))
	var row := {"covered": _camera_frames.back().covered, "draw": _camera_uncovered_frames, "sha256": FileAccess.get_sha256(path),
		"livery": flight.livery, "aircraft": flight.aircraft_id, "visible_untraced": missed,
		"candidates": meshes.size(), "traced": traced, "pending": status.pending_builds, "active": status.active,
		"owns": _full and is_instance_valid(flight._ray_tracing) and flight._ray_tracing.owns_aircraft(),
		"tick": flight.session.sim.tick, "backend": flight.session.stage_backend_identity(),
		"gear": flight.session.gear_state(), "lighting": flight.lighting_config,
		"msaa4": root.msaa_3d == Viewport.MSAA_4X, "scale": root.scaling_3d_scale,
		"rays": [status.samples, status.ambient_samples, status.specular_samples]}
	_views.append(row)
	if row.aircraft != "p51d-mustang-120" or row.livery != "" or row.gear.status != "down" \
			or row.covered or row.sha256.is_empty() or meshes.is_empty() or not _camera_frames.back().camera_current \
			or not _camera_frames.back().has_render_pose or root.size != Vector2i(1920, 1080) \
			or not row.msaa4 or row.scale != 1.0 or _full != is_instance_valid(flight._ray_tracing) \
			or (not _full and (status.active or traced)) or (row.owns and (not row.active or not traced)):
		_issues.append("Wrong Home reveal at draw %d" % row.draw)


static func _flight_advanced(views: Array) -> bool:
	return views.size() == 2 and views[0].draw == 1 and views[1].draw == 10 \
		and views[0].tick == 0 and views[1].tick > views[0].tick


func _cleanup() -> Dictionary:
	if not _finishing:
		for frame in 30:
			await RenderingServer.frame_post_draw
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		if not _flight_advanced(_views):
			_issues.append("Expected an advancing flight between uncovered draws one and ten")
		elif _flight_ref == null or _flight_ref.get_ref() != null or status.enabled \
				or status.active or status.tlas_instances or status.pending_builds:
			_issues.append("Missing handoff or stale session at Home")
		elif _full and (not _views.back().active or not _views.back().owns or _views.back().traced == 0 \
				or not _views.back().visible_untraced.is_empty() or _views.back().rays != [16, 4, 1]):
			_issues.append("Full did not reach the aircraft by draw ten")
	var result := await super._cleanup()
	result.issues = _issues
	result.rt = {"full": _full, "views": _views,
		"editor": FileAccess.get_sha256(OS.get_executable_path())}
	print("B.3 Home ", _views.size(), " views, issues ", _issues)
	return result
