## X-PERC-9.2. Exercise the evidence checks without opening a headset session.
extends SceneTree

const Observations := preload("res://tests/vr_flight_observations.gd")
const Diagnostics := preload("res://render/frame_diagnostics.gd")
var checks := 0
var failures := 0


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
	print("VR observations: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
