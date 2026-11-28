## CAM-FPV-06c. Replay the same physical tape with and without live camera and OSD changes.
extends SceneTree

const Airplane := preload("res://main.gd")
const Helicopter := preload("res://helicopter_main.gd")
const Blimp := preload("res://vehicles/airship/airship_scene.gd")
const Quad := preload("res://vehicles/multirotor/multirotor_scene.gd")
const Car := preload("res://vehicles/ground/ground_scene.gd")
const CarSession := preload("res://sim/ground_vehicle/session.gd")
const WingLog := preload("res://sim/flight_log.gd")
const WingReader := preload("res://tools/flight_log_cli.gd")
const CameraMath := preload("res://render/camera/camera_math.gd")
const CameraSettings := preload("res://render/camera/camera_settings.gd")
const BlimpLog := preload("res://sim/airship/flight_log.gd")
const QuadLog := preload("res://sim/multirotor/flight_log.gd")
const QuadPilot := preload("res://tests/mr_fixtures.gd")
const STEPS := 24
const DRIVE_NEUTRAL := {throttle = 0.0, steering = 0.0, brake = 0.0, reverse = false, armed = true}

var _failures := 0
var _dir: String


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> bool:
	if not ok:
		_failures += 1
		printerr("FAIL FPV recording: ", label)
	return ok


func _run() -> void:
	_dir = ProjectSettings.globalize_path("user://fpv-replay-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if not _check(DirAccess.make_dir_recursive_absolute(_dir) == OK, "create private output directory"):
		quit(1)
		return
	for family: String in ["airplane", "helicopter", "blimp", "quad", "car"]:
		var baseline := _record(family, false)
		var configured := _record(family, true)
		_check(not baseline.is_empty() and baseline == configured, family + " recorded physics and controls are byte-identical")
	var chase_contact := _quad_trunk_contact(false)
	var fpv_contact := _quad_trunk_contact(true)
	_check(not chase_contact.is_empty() and chase_contact == fpv_contact,
		"quad race keeps the same trunk, course, accepted tape, frames and contact events in FPV and chase")
	for file: String in DirAccess.get_files_at(_dir):
		_check(DirAccess.remove_absolute(_dir.path_join(file)) == OK, "remove " + file)
	_check(DirAccess.remove_absolute(_dir) == OK, "remove private directory")
	print("FPV replay invariance: 5 families, %d failures" % _failures)
	quit(1 if _failures else 0)


func _record(family: String, configured: bool) -> PackedByteArray:
	var base := _dir.path_join(family + ("-fpv" if configured else "-outside"))
	match family:
		"airplane", "helicopter": return _aircraft(family, configured, base)
		"blimp", "quad": return _electric(family, configured, base + ".orfl")
	return _car(configured)


func _drag() -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_RIGHT
	event.relative = Vector2(24, -12)
	return event


func _profile(activity: Node, profile: String) -> void:
	var requested := 65 if profile == "openrc" else (135 if profile == "ardupilot" else 0)
	activity.apply_camera_preferences({camera_osd_profile = profile, camera_osd_screen = 1, camera_onboard_hfov = requested})


func _check_lens(camera: Camera3D, expected: float, family: String) -> void:
	var aspect := camera.get_viewport().get_visible_rect().size.aspect()
	var hfov := camera.fov if camera.keep_aspect == Camera3D.KEEP_WIDTH else CameraMath.horizontal_fov(camera.fov, aspect)
	_check(absf(hfov - expected) < 0.01, "%s draws %.1f° horizontal, expected %.1f°" % [family, hfov, expected])


func _aircraft(family: String, configured: bool, base: String) -> PackedByteArray:
	var wing := family == "airplane"
	var scene: Node = Airplane.new() if wing else Helicopter.new()
	var args := PackedStringArray(["--view=pilot", "--physics-backend=gdscript_reference", "--soundscape=off"])
	if wing:
		args.append_array(PackedStringArray(["--aircraft=gp-extra-300s-60", "--start=airborne", "--smoke=off"]))
	scene.camera_preferences = CameraSettings.normalized({camera_view = "pilot", camera_onboard_hfov = 75 if configured else 0})
	scene.set_user_args(args)
	root.add_child(scene)
	var result := PackedByteArray()
	if not _check(scene.startup_error.is_empty() and is_instance_valid(scene.session) and scene.session.is_flyable(), family + " starts"):
		scene.free()
		return result
	_check(scene._rig._fpv_hfov_deg == (75.0 if configured else 90.0), family + " honors startup lens")
	var sim: Node = scene.session.sim
	var log_path := base + ".orfl"
	if wing:
		scene.session.input_enabled = false
		_check(scene.flight_log.start(log_path) == OK, "airplane starts .orfl")
	else:
		scene.recorder.start(scene.session.trace_meta())
		_check(scene.recorder.recording, "helicopter starts its recorder")
	sim.set_paused(false)
	for i in STEPS:
		if configured and i == 3:
			_profile(scene, "openrc")
			if wing: _check(scene.select_fpv_mount("cockpit"), "select inside mount")
			_check(scene._rig.set_view("fpv"), family + " selects onboard view")
			scene._rig.drag(_drag().relative)
			scene._rig.seal_fpv_input_after(sim.tick)
		if configured and i == 12:
			var angles: Vector2 = scene._rig.fpv_gimbal_status().achieved_deg
			_check(angles.x > 0.0 and angles.y > 0.0 and scene._fpv_osd != null and scene._fpv_osd.visible,
				family + " served both gimbal axes and OSD")
			_profile(scene, "ardupilot")
			if wing: _check(scene.select_fpv_mount("tail"), "select fixed fin")
		if configured and i == 18:
			_profile(scene, "off")
			_check(scene._rig.set_view("pilot"), family + " returns outside")
		sim.inputs[0] = sin(0.3 * i) * 0.12
		sim.inputs[1] = -0.04
		sim.inputs[2] = 0.025
		sim.step()
		if wing: scene._process(1.0 / 60.0)
		else: scene._present(0.0, 1.0)
		if configured and i in [4, 13]:
			_check_lens(scene._camera, 65.0 if i == 4 else 90.0, family)
	_check(sim.tick == STEPS, family + " accepted every tick")
	if wing:
		_check(scene.flight_log.stop() == OK, "airplane closes .orfl")
		result = _verify_wing(log_path, base)
	else:
		_check(scene.recorder.trace.row_count() == STEPS + 1, "helicopter captured initial and accepted rows")
		result = scene.recorder.trace.rows.to_byte_array()
		_check(scene.recorder.stop(base + ".csv") == OK, "helicopter saves its stock CSV")
	scene.free()
	return result


func _verify_wing(path: String, base: String) -> PackedByteArray:
	var reader := WingReader.new()
	reader.options = {log = path, replay = true, csv = base + ".csv", report = base + ".json"}
	reader._run()
	var report := reader.report
	var ok := _check(report.get("status") == "ok" and report.get("mode") == "exact" and report.get("complete") == true
		and report.get("solver_changed") == false and report.get("rows") == STEPS + 1, "complete exact fixed-wing replay: " + str(report.get("error")))
	reader.free()
	if not ok:
		return PackedByteArray()
	var file := FileAccess.open(path, FileAccess.READ)
	file.seek(8)
	WingLog.read_packet(file)
	var rows: Array = []
	while file.get_position() < file.get_length():
		var packet: Dictionary = WingLog.read_packet(file).value
		if packet.kind == "footer": break
		rows.append_array(packet.rows)
	file.close()
	return var_to_bytes(rows)


func _electric(family: String, configured: bool, path: String) -> PackedByteArray:
	var quad := family == "quad"
	var scene: Node = Quad.new() if quad else Blimp.new()
	scene.enable_audio = false
	scene.enable_world = false
	scene.camera_preferences = CameraSettings.normalized({camera_view = "chase", camera_onboard_hfov = 105 if configured else 0})
	root.add_child(scene)
	if not _check(scene.startup_error.is_empty() and is_instance_valid(scene.session) and scene.session.prepared, family + " starts"):
		scene.free()
		return PackedByteArray()
	var session: Node = scene.session
	var startup_hfov: float = scene.view.hfov_deg if quad else scene._rig._fpv_hfov_deg
	_check(startup_hfov == ((105.0 if configured else 120.0) if quad else 90.0), family + " honors startup lens")
	var format: Script = QuadLog if quad else BlimpLog
	var recorder: RefCounted = format.new(session)
	_check(recorder.start({field_path = scene.field_path}, path) == OK and session.resume(), family + " starts recording and resumes")
	scene.hud.hide_menu()
	if quad: scene.view.cycle_view() # Both flights begin in chase.
	for i in STEPS:
		if configured and i == 3:
			_profile(scene, "openrc")
			if quad:
				scene.view.cycle_view()
				scene.view.cycle_view()
				_check(scene.view.view_name() == "fpv" and scene.view.fpv.pointer(_drag()), "quad admits onboard drag")
			else:
				_check(scene._rig.set_view("fpv"), "blimp selects onboard view")
				scene._rig.drag(_drag().relative)
			scene._process(0.0) # The presenter seals the command against the last accepted tick.
		if configured and i == 12:
			var angles: Vector2 = Vector2.ZERO
			if quad:
				if scene.view.fpv.joints != null:
					angles = scene.view.fpv.joints.status().achieved_deg
			else:
				angles = scene._rig.fpv_gimbal_status().achieved_deg
			_check(angles.x > 0.0 and angles.y > 0.0 and scene._fpv_osd != null and scene._fpv_osd.visible,
				family + " served both gimbal axes and OSD")
			_profile(scene, "ardupilot")
		if configured and i == 18:
			_profile(scene, "off")
			if quad: scene.view.cycle_view()
			else: _check(scene._rig.set_view("chase"), "blimp returns outside")
		var cmd := QuadPilot.pilot(0.1 * sin(i), -0.08, 0.03, 0.28 if i > 1 else 0.0, 1 if i > 0 else 0) if quad else \
			PackedFloat64Array([0.1 * sin(i), -0.08, 0.03, 0.28])
		_check(session.tick_once(cmd), family + " accepts tick " + str(i))
		scene._process(0.0)
		if configured and i in [4, 13]:
			var expected := (90.0 if quad else 65.0) if i == 4 else (135.0 if quad else 90.0)
			_check_lens(scene.camera, expected, family)
	_check(recorder.stop() == OK, family + " closes recording")
	scene.free()
	var report: Dictionary = format.verify(path)
	if not _check(report.ok and report.complete and report.exact and report.identity_match and not report.solver_changed
			and report.rows == STEPS, family + " exact replay: " + str(report.error)):
		return PackedByteArray()
	var read: Dictionary = format.inspect(path)
	var rows := [read.ticks, read.states, read.continuous, read.events]
	if quad: rows.append_array([read.pilot, read.aux, read.modes])
	else: rows.append(read.sticks)
	return var_to_bytes(rows)


## CAM-FPV-06d. Strike the side of an installed vertical trunk capsule on the practice oval.
## The frame starts clear of the bark, disarmed, travelling north at a non-terminal 4 m/s.
func _quad_trunk_contact(onboard: bool) -> PackedByteArray:
	var scene := Quad.new()
	scene.enable_audio = false
	scene.enable_world = false
	var pilot := QuadPilot.pilot(0.0, 0.0, 0.0, 0.0, 0)
	scene.scripted_pilot = func(_tick: int) -> PackedFloat64Array: return pilot
	root.add_child(scene)
	var session: Node = scene.session
	if not _check(is_instance_valid(session) and session.prepared and session.race != null,
			"trunk contact starts the stock race activity"):
		scene.free()
		return PackedByteArray()
	var trunk := {}
	for solid: Dictionary in session._obstacles.solids:
		if solid.kind == "tree_trunk" and solid.part == "trunk" and solid.shape == "capsule" and solid.half_length >= 0.6:
			trunk = solid
			break
	if not _check(not trunk.is_empty() and session.course.track_id == "openrc-practice-oval-1"
			and not session.records_identity().is_empty() and not session.collision_identity().is_empty(),
			"the stock course and its resolved tree inventory are installed"):
		scene.free()
		return PackedByteArray()
	var frame: Dictionary = session.frame()
	frame.body = PackedFloat64Array([trunk.north - trunk.radius - 0.40, trunk.east, trunk.down,
		4.0, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	var candidate: Dictionary = session.sim.prepare_reset_frame(frame, session.sim.inputs)
	if not _check(candidate.get("ok", false) and session.sim.commit_prepared_reset_frame(candidate) and session.resume(),
			"the race model admits the moving frame before contact"):
		scene.free()
		return PackedByteArray()
	scene.hud.hide_menu()
	if onboard:
		_profile(scene, "openrc")
	else:
		scene.view.cycle_view()
	scene._process(0.0)
	_check(scene.view.view_name() == ("fpv" if onboard else "chase")
		and (not onboard or (scene._fpv_osd != null and scene._fpv_osd.visible)), "contact uses the selected live view")
	var events: Array = []
	session.sim.events_located.connect(func(tick: int, located: Array[Dictionary]) -> void:
		if not located.is_empty(): events.append([tick, located.duplicate(true)]))
	var impacts: Array[Dictionary] = []
	session.impact.connect(func(event: Dictionary) -> void: impacts.append(event))
	var frames := []
	for _step in 40:
		scene._physics_process(1.0 / 240.0)
		scene._process(0.0)
		frames.append(session.frame())
	var bark_contact := false
	for event: Dictionary in impacts:
		if event.type != "impact" or event.surface != "hard_terminal" or event.part != "frame" or event.normal_speed_mps < 1.0:
			continue
		var at: PackedFloat64Array = event.point_ned
		var radius := Vector2(at[0] - trunk.north, at[1] - trunk.east).length()
		if absf(radius - trunk.radius) < 0.025 and absf(at[2] - trunk.down) < trunk.half_length:
			bark_contact = true
	var tape: PackedFloat64Array = session.tape()
	_check(session.sim.tick == 40 and tape.size() == 40 * session.input_size() and not events.is_empty()
		and bark_contact and session.crash.is_empty(),
		"accepted impacts include a frame witness on the selected trunk's cylindrical side")
	var result := var_to_bytes([session.course.identity, session.collision_identity(), session.records_identity(),
		trunk.id, tape, frames, events, impacts])
	scene.free()
	return result


func _car(configured: bool) -> PackedByteArray:
	var scene := Car.new()
	scene.use_practice_fixture = true
	scene.enable_audio = false
	scene.enable_course_visual = false
	scene.camera_preferences = CameraSettings.normalized({camera_onboard_hfov = 75 if configured else 0})
	root.add_child(scene)
	if not _check(scene.startup_error.is_empty() and is_instance_valid(scene.session), "driver starts"):
		scene.free()
		return PackedByteArray()
	_check(scene.camera_rig._hfov_deg == (75.0 if configured else 90.0), "driver honors startup lens")
	var session: Node = scene.session
	session.tick_once(DRIVE_NEUTRAL)
	scene.handle_action("resume")
	_check(not session.paused and not scene.dashboard.menu_visible, "driver leaves the garage")
	for i in STEPS:
		if configured and i == 3:
			_profile(scene, "openrc")
			for attempt in 5:
				if scene.camera_rig.mode == Car.CameraRig.FPV: break
				scene.handle_action("camera")
			_check(scene.camera_rig.mode == Car.CameraRig.FPV, "driver selects bumper")
			scene._unhandled_input(_drag())
			scene._process(0.0)
		if i == 12:
			if configured:
				var gimbal: RefCounted = scene.camera_rig.fpv.joints
				_check(gimbal != null and gimbal.status().achieved_deg.length() > 0.0
					and scene._fpv_osd != null and scene._fpv_osd.visible, "driver's gimbal and OSD active")
				_profile(scene, "ardupilot")
			_check(session.manual_recovery() and session.tick_once(DRIVE_NEUTRAL) and session.resume(), "re-arm after recorded recovery")
		if configured and i == 18:
			_profile(scene, "off")
			scene.handle_action("camera")
		_check(session.tick_once({throttle = 0.3, steering = 0.12 * sin(i), brake = 0.0, reverse = false, armed = true}), "driver accepts " + str(i))
		scene._process(0.0)
		if configured and i in [4, 13]:
			_check_lens(scene.camera, 65.0 if i == 4 else 90.0, "car")
	session.pause()
	var tape: PackedFloat64Array = session.control_tape_snapshot()
	var actions: Array = session.recovery_actions_snapshot()
	var checkpoint: Dictionary = session.checkpoint()
	var replay := CarSession.new()
	var exact := replay.prepare_default({}, scene.vehicle_id) and replay.replay(tape, actions)
	_check(exact and replay.tick == STEPS and actions.size() == 1 and not checkpoint.is_empty()
		and replay.checkpoint().get("checkpoint_sha256") == checkpoint.get("checkpoint_sha256"), "driver's tape and recovery replay exactly")
	replay.free()
	scene.free()
	return var_to_bytes([tape, actions, checkpoint.get("checkpoint_sha256")])
