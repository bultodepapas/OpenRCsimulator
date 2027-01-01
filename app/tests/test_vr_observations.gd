## X-PERC-9.2. Exercise the evidence checks without opening a headset session.
extends SceneTree

const Observations := preload("res://tests/vr_flight_observations.gd")
const Diagnostics := preload("res://render/frame_diagnostics.gd")
var checks := 0
var failures := 0


class TimingSession extends Node:
	var sim := {"tick": 30}
	var _native_stage := {}
	var answers := 20

	func stage_backend_identity() -> Dictionary:
		return {"backend": "native"}

	func tick_stats() -> Dictionary:
		return {"answers": answers}


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)


func _run() -> void:
	var lean := Transform3D(Basis.IDENTITY, Vector3.RIGHT * 0.2)
	var turn := Transform3D(Basis(Vector3.UP, 2.0), Vector3.ZERO)
	check("20 cm lateral translation", Observations.pose_matches("lean", lean))
	check("lean must move right", not Observations.pose_matches("lean", lean.inverse()))
	check("no double eye height", not Observations.pose_matches("lean", lean.translated(Vector3.UP)))
	check("turn away", Observations.pose_matches("away", turn))
	check("turning is not leaning", not Observations.pose_matches("lean", turn))
	check("return needs position", not Observations.pose_matches("return", lean))
	check("return needs heading", not Observations.pose_matches("return", turn))
	check("initial pose recovered", Observations.pose_matches("return", Transform3D.IDENTITY))
	check("recenter must remove translation", not Observations.pose_matches("centered", lean))
	check("recenter must remove yaw", not Observations.pose_matches("centered", turn))
	var tilt := Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3.ZERO)
	check("recenter permits tilt", Observations.pose_matches("centered", tilt))
	check("invalid pose rejected", not Observations.pose_matches("away", Transform3D(Basis.IDENTITY, Vector3.INF)))
	var observations := Observations.new()
	observations.observe_target(Vector3.FORWARD, Vector3.FORWARD)
	observations.observe_target(Vector3.FORWARD, Vector3.BACK)
	check("aircraft alone cannot qualify a head turn", not observations.reacquired)
	observations.observe_target(Vector3.BACK, Vector3.BACK)
	check("turning once after a passive fly-by cannot qualify", not observations.reacquired)
	observations.observe_target(Vector3.BACK, Vector3.FORWARD)
	check("a turn away still requires reacquisition", not observations.reacquired)
	observations.observe_target(Vector3.RIGHT, Vector3.RIGHT)
	check("turned and reacquired", observations.reacquired)
	observations._last_usec = 1000
	observations._pre_usec = 3000
	observations._post_usec = 7500
	observations._first_tick_usec = 9000
	observations.observe_phases(12000)
	check("ordered engine phases", observations._before_draw == PackedFloat64Array([2.0])
		and observations._draw == PackedFloat64Array([4.5]) and observations._after_draw == PackedFloat64Array([4.5])
		and observations._physics == PackedFloat64Array([3.0]))
	observations.observe_phases(21000)
	check("missing draws leave no stale timings", observations._draw.size() == 1)
	observations._pre_usec = 14000
	observations._post_usec = 13000
	observations.observe_phases(22000)
	check("reordered signals rejected", observations._draw.size() == 1 and observations._physics.size() == 1)
	var metrics := {render_cpu_ms = 1.5, frame_setup_cpu_ms = 0.0, render_gpu_ms = 0.0,
		render_gpu_status = Diagnostics.GPU_STATUS_ZERO_AMBIGUOUS, pipeline_draw = 0}
	observations.observe(20.0, metrics)
	metrics.render_gpu_status = Diagnostics.GPU_STATUS_POSITIVE_UNVERIFIED
	metrics.render_gpu_ms = 2.8
	observations.observe(10.0, metrics)
	var summary := Observations.distribution(observations._interval)
	check("nearest-rank timing", summary.samples == 2 and summary.p50 == 10.0 and summary.p99 == 20.0)
	check("cached positives only", observations._gpu == PackedFloat64Array([2.8]))
	check("no measured value stays unknown", Observations.distribution(observations._setup) == {"samples": 0})
	var session := TimingSession.new()
	session._native_stage = {"_native": session}
	var run := Observations.new()
	run.start(root, session)
	check("sampling begins at the first boundary", run.elapsed_usec() == 0 and run.sampling_limit().is_empty())
	run._last_usec += 59_999_999
	check("a partial run cannot meet the warm window", run.sampling_limit().is_empty())
	run._last_usec += 1
	check("stop on the first boundary at 60 seconds", run.sampling_limit() == "window")
	session.sim.tick += 40
	session.answers += 40
	run.stop(session)
	check("sampling releases its callbacks before reporting", not physics_frame.is_connected(run._physics_frame)
		and not RenderingServer.frame_pre_draw.is_connected(run._pre_draw)
		and not RenderingServer.frame_post_draw.is_connected(run._post_draw))
	session.sim.tick = 0
	session.answers += 10
	var result := run.finish(session)
	check("later restart cannot change captured backend evidence", result.backend_ok
		and result.accepted_ticks == 40 and result.native_ticks == 40 and result.elapsed_usec == 60_000_000)
	check("headless timing cannot prove delivery", result.cached_gpu_ms.samples == 0
		and result.compositor_misses == null and result.dropped_frames == null and result.synthesized_frames == null)
	run = Observations.new()
	run.start(root, session)
	run._interval.resize(run.MAX_FRAMES)
	check("high process rates hit an explicit capacity limit", run.sampling_limit() == "capacity")
	session.sim.tick += 1
	result = run.finish(session)
	check("a missing native answer remains visible", not result.backend_ok and result.native_ticks == 0)
	session.free()
	print("VR observations: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
