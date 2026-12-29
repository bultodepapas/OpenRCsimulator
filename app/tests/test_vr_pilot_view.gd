## X-PERC-9. Deterministic station, tracking and listener checks with OpenXR off.
extends SceneTree

const VrPilotView := preload("res://render/camera/vr_pilot_view.gd")
const FlightAudio := preload("res://audio/flight_audio.gd")
const FieldAudio := preload("res://audio/field_audio_scene.gd")
const PILOT := {north = 16.0, east = -8.0, down = -3.0, eye_height = 1.8}
const EYE := Vector3(-8.0, 4.8, -16.0)
const START := Vector3(12.0, 3.0, -16.0) # due east
var checks := 0
var failures := 0


class Flight extends Node3D:
	var _camera: Camera3D


class DelayedCamera extends VrPilotView:
	# A local tracker allows the reference pose to change independently of
	# XRCamera3D without registering a headset or enabling an XR viewport.
	var head := XRPositionalTracker.new()

	func _ready() -> void:
		pass

	func _exit_tree() -> void:
		pass

	func _head_pose() -> XRPose:
		return head.get_pose(&"default")


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _stage() -> void:
	var view := VrPilotView.new(PILOT, START, true)
	root.add_child(view)
	var camera := view.camera
	_check(camera.current and root.get_camera_3d() == camera and not root.use_xr, "one current test camera")
	_check(camera.process_mode == Node.PROCESS_MODE_ALWAYS and not camera.is_physics_interpolated_and_enabled(),
		"head tracking stays live without interpolation")
	_check(is_equal_approx(camera.near, 0.1) and camera.far == 21000.0, "pilot clip planes")
	_check(camera.global_position.is_equal_approx(EYE) and (-camera.global_basis.z).is_equal_approx(Vector3.RIGHT),
		"nonzero NED station and horizontal runway bearing")
	_check(not view.tracking_ready() and not view.recenter(), "missing initial pose")
	var overhead := Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0.5, 1.6, 0.2))
	view.set_simulated_pose(overhead)
	_check(not view.tracking_ready(), "defer initial center for a vertical heading")
	var tilt := Basis(Vector3.RIGHT, 0.21) * Basis(Vector3.BACK, -0.13)
	var yaw := Basis(Vector3.UP, 1.1)
	var head := Transform3D(yaw * tilt, Vector3(-2.0, 1.65, 1.0))
	view.set_simulated_pose(head)
	var centered := view.transform * Transform3D(tilt, Vector3.ZERO)
	_check(view.tracking_ready() and camera.global_transform.is_equal_approx(centered),
		"Stage centers once at the reference eye and retains pitch and roll")
	head.origin += yaw.x * 0.2
	head.basis = yaw * Basis(Vector3.UP, PI / 2.0)
	view.set_simulated_pose(head)
	_check(view.tracking_ready() and camera.global_position.is_equal_approx(EYE + Vector3.BACK * 0.2)
		and (-camera.global_basis.z).is_equal_approx(Vector3.FORWARD), "20 cm lean and 90 degree turn applied once")
	var last_pose := camera.global_transform
	view.set_simulated_pose(head, false)
	_check(not view.tracking_ready() and not view.recenter(), "lost tracking refuses recenter")
	view.set_simulated_pose(Transform3D(Basis.IDENTITY, Vector3.INF))
	_check(not view.tracking_ready() and camera.global_transform == last_pose, "invalid pose leaves the last finite view")
	view.set_simulated_pose(head)
	_check(view.tracking_ready() and camera.global_transform.is_equal_approx(last_pose), "recovery preserves offsets")
	head.basis *= tilt
	view.set_simulated_pose(head)
	for attempt in 2:
		_check(view.recenter() and camera.global_transform.is_equal_approx(centered), "repeat Stage center %d" % attempt)
	view.set_simulated_pose(overhead)
	_check(view.tracking_ready() and not view.recenter() and (-camera.global_basis.z).is_equal_approx(Vector3.UP),
		"overhead tracking remains valid but cannot reset yaw")
	view.free()


func _local_and_audio() -> void:
	var previous := AudioListener3D.new()
	root.add_child(previous)
	previous.make_current()
	var flight := Flight.new()
	root.add_child(flight)
	var view := VrPilotView.new(PILOT, START, true, XRInterface.XR_PLAY_AREA_SITTING)
	flight.add_child(view)
	flight._camera = view.camera
	var audio := FlightAudio.new()
	audio.flight = flight
	var site := FieldAudio.new()
	var pose := Transform3D(Basis.IDENTITY, Vector3(0.2, -0.1, 0.0))
	view.set_simulated_pose(pose)
	_check(view.uses_local_space() and view.tracking_ready() and not view.recenter()
		and view.camera.transform == pose, "Local leaves existing offsets and recenter to the runtime")
	_check(audio.listener_position().is_equal_approx(EYE + Vector3(0.0, -0.1, 0.2)),
		"the tracked head overrides an active desktop listener")
	var source := EYE + Vector3.BACK * 5.0
	for direction: float in [1.0, -1.0]:
		view.set_simulated_pose(Transform3D(Basis(Vector3.UP, 0.0 if direction > 0.0 else PI), Vector3.ZERO))
		var sound := {listener = audio.listener_position()}
		site.observe(sound, view.camera, {}, {})
		_check(sound.listener.is_equal_approx(EYE) and (source - sound.listener).dot(sound.listener_right) * direction > 4.99,
			"stationary source changes ear after turning around")
	site.free()
	audio.free()
	flight.free()
	_check(root.get_audio_listener_3d() == previous, "restores previous listener on flight exit")
	previous.free()


func _panel_after_center() -> void:
	var view := DelayedCamera.new(PILOT, START)
	root.add_child(view)
	view.camera.position = Vector3.UP * 1.7
	var stale := view.camera.global_transform
	_check(view.panel_head().is_equal_approx(stale), "no tracker sample uses the current camera")
	var pose := Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3.ZERO)
	view.head.set_pose(&"default", pose, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	var menu := preload("res://ui/vr_pause.gd").new()
	menu._view = view
	menu.add_child(menu._panel)
	root.add_child(menu)
	var expected := view.global_transform * pose.translated_local(Vector3(0, 0, -1.65))
	_check(menu._panel.global_transform.is_equal_approx(expected) and view.camera.global_transform == stale,
		"the panel uses the centered eye and pitch even when the camera still has raw Stage height")
	menu.free()
	view.free()


func _run() -> void:
	_stage()
	_local_and_audio()
	_panel_after_center()
	var unsupported := VrPilotView.new(PILOT, START, true, XRInterface.XR_PLAY_AREA_ROOMSCALE)
	root.add_child(unsupported)
	unsupported.set_simulated_pose(Transform3D.IDENTITY)
	_check(not unsupported.tracking_ready() and not unsupported.recenter(), "unsupported space cannot start")
	unsupported.free()
	var live := VrPilotView.new(PILOT, START)
	_check(live.camera is XRCamera3D and live.camera.get_parent() is XROrigin3D,
		"live camera is a direct child of the XR origin")
	live.free()
	print("VR pilot view: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
