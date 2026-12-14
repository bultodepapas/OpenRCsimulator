## V2. Exercise the real Home button, interactive flight and return transaction.
## The parent first-draw metric includes the settle below. Use fly_ready_usec
## and the separate first_post_draw_usec here for transition measurements.
extends "res://realism/loading_probe.gd"

var _flights: Array[Dictionary] = []
var _returns: Array[Dictionary] = []
var _previous: WeakRef
var _issues: Array[String] = []
var _requested := 0


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--cycles="):
			_requested = int(arg.trim_prefix("--cycles="))
	if _requested < 1 or not RenderingServer.has_method(&"openrc_rt_get_status") or \
			OS.get_environment("OPENRC_RT_ARGS") != "--rt=full --rt_quality=high --rt_realism=balanced" or \
			OS.get_environment("OPENRC_RT_QUAD_AZIMUTH") != "1":
		_fail("Expected a cycle count and rotated balanced research route")
		return
	await super._run()
	if not _finishing and not _rt_complete():
		printerr("V2 lifecycle failed ", _issues)
		quit(2)


func _rt_complete() -> bool:
	return _returns.size() == _requested + 1 and _flights.size() == _requested and _issues.is_empty()


func _memory() -> Dictionary:
	return {"video": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		"static": int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))}


func _home_sample() -> void:
	for frame in 4:
		await RenderingServer.frame_post_draw
	var s: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var gone := _previous == null or _previous.get_ref() == null
	_returns.append({"memory": _memory(), "released": gone, "active": s.active, "enabled": s.enabled,
		"instances": s.tlas_instances, "table_bytes": s.surface_table_bytes, "pending": s.pending_builds})
	if not gone or s.active or s.enabled or s.tlas_instances or s.surface_table_bytes or s.pending_builds:
		_issues.append("Stale resources at Home " + str(_returns.back()))


func _wait_at_home(duration_msec: int) -> Dictionary:
	await _home_sample()
	return await super._wait_at_home(duration_msec)


func _wait_for_flight(app: Node, home: Node, max_frames: int = 7200) -> Dictionary:
	var handoff := await super._wait_for_flight(app, home, max_frames)
	if not handoff.ok:
		return handoff
	var flight: Node = handoff.flight
	_previous = weakref(flight)
	var first_draw := 0
	var s: Dictionary
	for index in 600:
		await RenderingServer.frame_post_draw
		if index == 0:
			first_draw = Time.get_ticks_usec()
		s = RenderingServer.call(&"openrc_rt_get_status")
		if index >= 11 and s.active and s.pending_builds == 0 and s.lit_instances > 0:
			break
	var settled := Time.get_ticks_usec()
	var identity: Dictionary = flight.session.stage_backend_identity()
	var row := {"first_post_draw_usec": first_draw, "settled_usec": settled,
		"ready_to_draw_usec": first_draw - handoff.ready_usec, "ready_to_settled_usec": settled - handoff.ready_usec,
		"memory": _memory(), "backend": identity, "active": s.active, "lit": s.lit_instances,
		"rays": [s.samples, s.ambient_samples, s.specular_samples], "flags": s.debug_flags,
		"pending": s.pending_builds, "rotated": s.quad_azimuth, "owns": flight._ray_tracing_status().owns_aircraft}
	_flights.append(row)
	print("V2 cycle ", _flights.size(), " ", JSON.stringify(row))
	if not row.active or not row.owns or row.pending or row.lit <= 0 or row.flags != 3389128 or \
			row.rays != [4, 3, 1] or not row.rotated or identity.backend != "native" or \
			identity != _flights.front().backend or root.size != Vector2i(1920,1080) or root.msaa_3d != Viewport.MSAA_4X:
		_issues.append("Wrong flight configuration in cycle %d" % _flights.size())
	return handoff


func _cleanup() -> Dictionary:
	if not _finishing and _flights.size() == _requested:
		await _home_sample()
	var result := await super._cleanup()
	result["rt_lifecycle"] = {"ok": _rt_complete(), "requested": _requested, "flights": _flights, "home": _returns, "issues": _issues,
		"engine_sha256": FileAccess.get_sha256(OS.get_executable_path())}
	return result
