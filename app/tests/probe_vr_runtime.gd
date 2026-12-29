## X-PERC-9.2. Exercise the actual OpenXR session on an isolated simulator.
## Run with a timeout and require "VR_PROBE completed" (see tools/vr).
extends SceneTree

const FlightCard := preload("res://tests/test_vr_flight.gd")
const RB := preload("res://physics/rigid_body.gd")
const Observations := preload("res://tests/vr_flight_observations.gd")
var _app: Node
var _session: Node
var _samples := 0
var _digest := HashingContext.new()
var _crossed := false
var _runway_height: float


func _initialize() -> void:
	_run.call_deferred()


func _fail(reason: String) -> void:
	push_error("VR_PROBE " + reason)
	quit(1)


func _keys() -> Dictionary:
	_samples += 1
	return FlightCard.raw_keys(_session.sim.tick)


func _stepped(tick: int, _t: float, state: PackedFloat64Array, _loads: PackedFloat64Array,
		_inputs: PackedFloat64Array, _aux: PackedFloat64Array) -> void:
	_digest.update(FlightCard.numeric_frame(_session.sim))
	if tick % 60 == 0:
		print("VR_PROBE tick=", tick, " NED=", state.slice(0, 3),
			" head=", _app.flight.vr_view.camera.transform)
	if not _crossed and state[RB.POS + 1] >= _app.flight.field.pilot.east:
		if -state[RB.POS + 2] <= _runway_height + 1.0:
			_fail("Aircraft did not take off before crossing")
			return
		_crossed = true
		print("VR_PROBE crossing tick=", tick, " NED=", state.slice(0, 3))
	if tick == FlightCard.TICKS:
		_app.open_pause()


func _finite(p: Projection) -> bool:
	return p.x.is_finite() and p.y.is_finite() and p.z.is_finite() and p.w.is_finite()


## Exercise a nonzero tick after the recorded flight. Use the shell's real
## focus probe here and the same sequence with a supplied window in tests.
static func exercise_focus(app: Node) -> bool:
	var tree := app.get_tree()
	var session: Node = app.flight.session
	var sim: Node = session.sim
	if sim.paused or sim.tick <= 0 or not app._vr_pilot.can_operate():
		return false
	var frozen := PackedByteArray()
	for focused: bool in [false, true]:
		print("VR_PROBE request_window_focus=", focused, " tick=", sim.tick)
		var deadline := Time.get_ticks_msec() + 60000
		while true:
			await tree.process_frame
			var window_focused := bool(app.window_focus_probe.call())
			if not focused and window_focused and (sim.paused or app.pause_menu != null):
				return false # A manual pause before the switch cannot prove interruption.
			if focused and (not sim.paused or app.pause_menu == null or not session.holds.has("menu")):
				return false
			if window_focused == focused and app._vr_pilot.menu_focused() == focused \
					and session.holds.has("vr_tracking") != focused:
				break
			if Time.get_ticks_msec() >= deadline:
				return false
		if not sim.paused or app.pause_menu == null or not session.holds.has("menu") or sim.tick <= 0:
			return false
		print("VR_PROBE observed_window_focus=", focused, " tick=", sim.tick)
		if not focused:
			var checkpoint: Dictionary = sim.checkpoint()
			if checkpoint.is_empty():
				return false
			frozen = var_to_bytes(checkpoint)
			app.continue_flight() # Must be rejected while unfocused.
		for i in 2:
			await tree.process_frame
			if not sim.paused or app.pause_menu == null or var_to_bytes(sim.checkpoint()) != frozen:
				return false
	return app._vr_pilot.can_operate()


func _second_flight() -> bool:
	# Leave the first flight's input sequence and digest untouched.
	_session.read_raw = func() -> Dictionary: return {airplane_keys = true, throttle = 0.0, pitch = 0.0, roll = 0.0, yaw = 0.0}
	_app.pause_menu.continue_button.pressed.emit()
	await physics_frame
	await physics_frame
	if not await exercise_focus(_app):
		return false
	var held_tick: int = _session.sim.tick
	_app.pause_menu.continue_button.pressed.emit()
	await physics_frame
	await physics_frame
	if _session.sim.paused or _session.sim.tick <= held_tick or _app.pause_menu != null:
		return false
	print("VR_PROBE focus_resumed tick=", _session.sim.tick)
	_app.open_pause()
	return _session.sim.paused


## The private Linux API layer changes only the VIEW location flags. Godot
## still updates the real camera. The product never reads this test file.
func _exercise_position_loss(mode: String, expected: int) -> bool:
	var pilot: Node = _app._vr_pilot
	var sim: Node = _session.sim
	var path := "user://vr-position-test"
	if pilot._tracking == null or pilot._last_flags != 15 or not pilot.can_operate():
		return false
	var start: int = sim.tick
	_app.pause_menu.continue_button.pressed.emit()
	await physics_frame
	await physics_frame
	if sim.paused or sim.tick <= start or _app.pause_menu != null:
		return false
	var control := FileAccess.open(path, FileAccess.WRITE)
	if control == null:
		return false
	control.store_string(mode)
	control.close()
	var deadline := Time.get_ticks_msec() + 20000
	while not sim.paused and Time.get_ticks_msec() < deadline:
		await process_frame
	if not sim.paused or pilot._last_flags != expected or pilot._last_reason != "Waiting for headset position" \
			or _app.pause_menu == null or not _session.holds.has("vr_tracking") or not _session.holds.has("menu"):
		return false
	var checkpoint: Dictionary = sim.checkpoint()
	if checkpoint.is_empty():
		return false
	var frozen := var_to_bytes(checkpoint)
	var tick: int = sim.tick
	print("VR_PROBE position=", mode, " flags=", pilot._last_flags, " tick=", tick,
		" engine_tracking=", _app.flight.vr_view.tracking_ready())
	_app.continue_flight()
	for i in 3:
		await process_frame
		if not sim.paused or pilot.can_operate() or var_to_bytes(sim.checkpoint()) != frozen:
			return false
	if DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) != OK:
		return false
	deadline = Time.get_ticks_msec() + 20000
	while not pilot.menu_focused() and Time.get_ticks_msec() < deadline:
		await process_frame
	for i in 2:
		await process_frame
		if not sim.paused or not pilot.can_operate() or pilot._last_flags != 15 or _session.holds.has("vr_tracking") \
				or _app.pause_menu == null or not _session.holds.has("menu") or var_to_bytes(sim.checkpoint()) != frozen:
			return false
	_app.pause_menu.continue_button.pressed.emit()
	await physics_frame
	await physics_frame
	if sim.paused or sim.tick <= tick or _app.pause_menu != null:
		return false
	print("VR_PROBE position_resumed=", mode, " held=", tick, " tick=", sim.tick)
	_app.open_pause()
	return sim.paused


## The simulator holds the head still during each placement check.
func _panel_aligned(camera: Camera3D) -> bool:
	var center := camera.to_local(_app.pause_menu._panel.global_position)
	print("VR_PROBE panel_center=", center)
	return center.distance_to(Vector3(0.0, 0.0, -1.65)) < 0.02


## The active simulator supplies every pose. Never write to a tracker or
## replace the XR camera in a rendered test.
func _check_recenter(camera: Camera3D) -> bool:
	var before := camera.transform
	_app.pause_menu._recenter()
	for i in 3:
		await process_frame
	print("VR_PROBE recenter before=", before, " after=", camera.transform,
		" hmd=", XRServer.get_hmd_transform(), " reference=", XRServer.get_reference_frame(),
		" note=", _app.pause_menu._note)
	return _app._vr_pilot.menu_focused() and _session.sim.tick == 0 and _session.sim.paused \
		and Observations.pose_matches("centered", camera.transform) and _panel_aligned(camera)


func _exercise_motion(camera: Camera3D) -> bool:
	var start := camera.transform
	var panel: Transform3D = _app.pause_menu._panel.global_transform
	for step: String in ["lean", "away", "return"]:
		print("VR_PROBE move=", step, " head=", camera.transform)
		var deadline := Time.get_ticks_msec() + 60000
		while true:
			await process_frame
			if not _app._vr_pilot.menu_focused() or _session.sim.tick != 0 or not _session.sim.paused \
					or _app.pause_menu == null or _app.pause_menu._panel.global_transform != panel:
				return false
			var local := start.affine_inverse() * camera.transform
			if Observations.pose_matches(step, local):
				print("VR_PROBE observed=", step, " delta=", local)
				break
			if Time.get_ticks_msec() >= deadline:
				printerr("VR_PROBE motion timeout ", step, " last=", local)
				return false
		if step == "lean" and OS.get_environment("OPENRC_VR_CAPTURE_LEAN") == "1":
			# Read the settled pose before recenter moves the panel. The driver
			# holds its command until the next cue.
			await process_frame
			var capture: GDScript = load("res://tests/vr_eye_capture.gd")
			if not await capture.capture(camera, true) or not _app._vr_pilot.menu_focused() \
					or _session.sim.tick != 0 or not _session.sim.paused or _app.pause_menu == null \
					or _app.pause_menu._panel.global_transform != panel \
					or not Observations.pose_matches("lean", start.affine_inverse() * camera.transform):
				return false
		if step == "lean" and not _app.flight.vr_view.uses_local_space():
			# Recenter from a known displacement. Rebase the original physical
			# pose so "return" still means the simulator's starting location.
			var before := camera.transform
			if not await _check_recenter(camera):
				return false
			start = camera.transform * before.affine_inverse() * start
			panel = _app.pause_menu._panel.global_transform
			print("VR_PROBE centered_from_lean=", camera.transform)
	if not _app.flight.vr_view.uses_local_space():
		return await _check_recenter(camera)
	return _session.sim.tick == 0 and _session.sim.paused


func _run() -> void:
	if not OS.get_cmdline_user_args().has("--vr-pilot") or DisplayServer.get_name() == "headless":
		_fail("Requires --vr-pilot and a rendered display")
		return
	if change_scene_to_file("res://ui/startup.tscn") != OK:
		_fail("Could not open startup scene")
		return
	while _app == null or _app._vr_pilot == null or not _app._vr_pilot._ready_reported:
		await process_frame
		_app = root.get_node_or_null("AppRoot")
	var camera := root.get_camera_3d()
	var xr := XRServer.primary_interface as OpenXRInterface
	if not root.use_xr or not camera is XRCamera3D or xr == null \
			or xr.get_active_view_configuration() != OpenXRInterface.VIEW_CONFIGURATION_STEREO:
		_fail("Expected the current XR camera and a stereo OpenXR viewport")
		return
	var size := xr.get_render_target_size()
	var eyes := xr.get_camera_offsets(&"head")
	var projections := xr.get_camera_projections(&"head", size.aspect(), camera.near, camera.far)
	if size.x <= 0 or size.y <= 0 or eyes.size() != 2 or projections.size() != 2 \
			or not eyes[0].is_finite() or not eyes[1].is_finite() or eyes[0].origin.x >= eyes[1].origin.x \
			or not _finite(projections[0]) or not _finite(projections[1]):
		_fail("Invalid stereo parameters")
		return
	_session = _app.flight.session
	_runway_height = -_session.sim.state[RB.POS + 2]
	for i in 6:
		await process_frame
	if _session.radio.connected or _session.sim.tick != 0 or not _session.sim.paused:
		_fail("Expected a held keyboard flight at tick zero")
		return
	if not _panel_aligned(camera):
		_fail("Start panel was not centered after the first tracked pose")
		return
	if OS.get_environment("OPENRC_VR_CAPTURE_EYES") == "1":
		var capture: GDScript = load("res://tests/vr_eye_capture.gd")
		if not await capture.capture(camera):
			_fail("Eye readback failed")
			return
	var motion := OS.get_environment("OPENRC_VR_MOTION") == "1"
	if motion and not await _exercise_motion(camera):
		_fail("Tracked motion, station or focus check failed")
		return
	_app.pause_menu.continue_button.pressed.emit()
	if _session.sim.paused or _app.flight.flight_log.start() != OK:
		_fail("Could not start flight and recorder")
		return
	_session.read_raw = _keys
	_digest.start(HashingContext.HASH_SHA256)
	_session.sim.stepped.connect(_stepped)
	var observations := Observations.new()
	observations.start(root, _session)
	while not _session.sim.paused:
		await process_frame
		observations.sample(camera, _app.flight._last_render_pose.pos)
	_session.sim.stepped.disconnect(_stepped)
	var result := observations.finish(_session)
	result.numeric_sha256 = _digest.finish().hex_encode()
	print("VR_PROBE flight ", JSON.stringify(result))
	if _app.flight.flight_log.stop() != OK:
		_fail("Could not finish flight log")
		return
	print("VR_PROBE log=", ProjectSettings.globalize_path(_app.flight.flight_log.path),
		" backend=", _session.stage_backend_identity().backend)
	for i in 2:
		await process_frame
	if not result.backend_ok or _session.sim.tick != FlightCard.TICKS or _samples != FlightCard.TICKS or not _crossed \
			or not _session.crash.is_empty() or _app.pause_menu == null:
		_fail("Flight or pause failed at tick %d with %d samples" % [_session.sim.tick, _samples])
		return
	if motion and not result.aircraft_reacquired:
		_fail("Expected a head turn and aircraft reacquisition in flight")
		return
	_app.pause_menu.restart_button.pressed.emit()
	await process_frame
	if _session.sim.tick != 0 or not _session.sim.paused or _app.pause_menu == null:
		_fail("Restart did not return to held tick zero")
		return
	if OS.get_environment("OPENRC_VR_FOCUS") == "1" and not await _second_flight():
		_fail("Window focus interruption or explicit resume failed")
		return
	if not OS.get_environment("OPENRC_VR_POSITION_TEST").is_empty():
		if not await _exercise_position_loss("I", 7) or not await _exercise_position_loss("L", 5):
			_fail("Inferred or missing position did not hold and recover")
			return
	print("VR_PROBE completed ", _samples, " ticks, paused and restarted")
	_app.quit_app()
