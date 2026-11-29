## CAM-FPV-04a: run the actual stock cockpit through both flight solver selections.
## The fixed qualification host owns this object's lifetime and the application's exit.
extends Object

const Flight := preload("res://main.gd")
const Helicopter := preload("res://helicopter_main.gd")
const Blimp := preload("res://vehicles/airship/airship_scene.gd")
const Quad := preload("res://vehicles/multirotor/multirotor_scene.gd")
const Car := preload("res://vehicles/ground/ground_scene.gd")
const QuadController := preload("res://physics/multirotor/flight_controller.gd")
const NATIVE_OPTICS := "native_gdextension"

var checks := 0
var failures := 0
var _native_exercised := false
var _finished := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FPV flight qualification failed: ", label)
	return condition


func _run() -> void:
	# Reference goes first so that the camera has to admit the extension itself.
	_fly("gdscript_reference")
	_fly("native")
	_helicopter()
	_activity(Blimp, "blimp")
	_activity(Quad, "quad")
	_activity(Car, "car")
	_native_exercised = failures == 0
	if _native_exercised:
		print("FPV_PACKAGE_NATIVE verdict=pass")
	_finished = true


func _fly(expected_physics: String) -> void:
	var args := PackedStringArray(["--aircraft=p51d-mustang-120", "--start=airborne", "--view=fpv",
		"--fpv-mount=cockpit", "--fpv-optics=native_gdextension", "--soundscape=off", "--smoke=off", "--crash-effects=off"])
	if expected_physics == "gdscript_reference":
		args.append("--physics-backend=gdscript_reference")
	var flight := Flight.new()
	flight.set_user_args(args)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(flight)
	if not _check(flight.startup_complete and flight.startup_error.is_empty() and is_instance_valid(flight.session)
			and flight.session.is_flyable(), expected_physics + " P-51 startup: " + flight.startup_error):
		flight.free()
		return
	var session := flight.session
	var sim: Node = session.sim
	var rig := flight._rig
	var body: Node3D = flight._airplane.root
	var camera := flight._camera
	var neutral := body.global_transform.affine_inverse() * camera.global_transform
	var physics: Dictionary = session.stage_backend_status()
	_check(physics.requested == expected_physics and physics.identity.backend == expected_physics,
		"requested and installed physics: " + str(physics))
	_check(flight._cockpit_active and rig.can_drag_fpv() and flight.fpv_mount_context().selected == "cockpit",
		"production cockpit and two-axis input")
	var initial: Dictionary = rig.evidence().get("fpv_native", {})
	_check(initial.get("backend") == NATIVE_OPTICS and int(initial.get("native_calls", 0)) > 0,
		"tick-zero lens served by C++: " + str(initial))
	_check(rig.submit_fpv_axes(Vector2(1, -1), "qualification"), "manual axes admitted")
	rig.seal_fpv_input_after(sim.tick)
	session.input_enabled = false
	sim.set_paused(false)
	sim.step()
	flight._render_pose(flight._pose_of(sim.state), session.surfaces(), 0.0)
	var evidence := rig.evidence()
	var lens: Dictionary = evidence.get("fpv_native", {})
	var joints: Dictionary = evidence.get("fpv_joints", {})
	var angles: Vector2 = rig.fpv_gimbal_status().get("achieved_deg", Vector2.ZERO)
	var expected_basis := neutral.basis * Basis(Vector3.DOWN, deg_to_rad(angles.x)) * Basis(Vector3.RIGHT, deg_to_rad(angles.y))
	var local := body.global_transform.affine_inverse() * camera.global_transform
	_check(sim.tick == 1 and angles.x > 0.0 and angles.y < 0.0 and local.basis.is_equal_approx(expected_basis)
		and local.origin.distance_to(neutral.origin) < 0.0001,
		"accepted tick steered the displayed lens about its mounted eye")
	_check(joints.get("backend") == NATIVE_OPTICS and joints.get("native_calls") == 1 and joints.get("reference_calls") == 0,
		"native joint step: " + str(joints))
	_check(lens.get("backend") == NATIVE_OPTICS and int(lens.get("native_calls", 0)) > int(initial.get("native_calls", 0))
		and str(lens.get("binary_sha256", "")).length() == 64, "verified binary served the updated pose")
	_check(session.stage_backend_status() == physics, "camera left the installed flight solver unchanged")
	print("FPV_PACKAGE_FLIGHT ", JSON.stringify({physics = physics.identity.backend, optics = lens.get("backend"),
		pose_calls = lens.get("native_calls"), joints = joints, binary_sha256 = lens.get("binary_sha256"), tick = sim.tick}))
	flight.free()


func _helicopter() -> void:
	var heli := Helicopter.new()
	heli.set_user_args(PackedStringArray(["--view=pilot", "--physics-backend=gdscript_reference",
		"--soundscape=off", "--fpv-optics=native_gdextension"]))
	(Engine.get_main_loop() as SceneTree).root.add_child(heli)
	if not _check(heli.startup_error.is_empty() and is_instance_valid(heli.session) and heli.session.is_flyable(), "HX-700 starts"):
		heli.free()
		return
	_check(heli._rig._native_optics == null, "pilot view has no helicopter payload")
	var session: Node = heli.session
	session.sim.set_paused(false)
	_check(heli._rig.set_view("fpv"), "HX-700 selects installed nose")
	_check(heli._rig.submit_fpv_axes(Vector2.ONE, "qualification"), "HX-700 accepts camera controls")
	heli._rig.seal_fpv_input_after(session.sim.tick)
	session.sim.step()
	heli._present(0.0, 1.0)
	_served("helicopter", heli._rig.evidence(), heli._rig.fpv_gimbal_status())
	_check(session.stage_backend_identity().backend == "gdscript_reference", "native helicopter camera preserves reference physics")
	heli.free()


func _activity(script: Script, family: String) -> void:
	var scene: Node = script.new()
	scene.fpv_optics_options = {backend = NATIVE_OPTICS, experimental_macos = false}
	scene.enable_audio = false
	if family == "car":
		scene.use_practice_fixture = true
		scene.enable_course_visual = false
	else:
		scene.enable_world = false
	(Engine.get_main_loop() as SceneTree).root.add_child(scene)
	if not _check(scene.startup_error.is_empty() and is_instance_valid(scene.session) and scene.session.prepared,
			family + " starts: " + str(scene.startup_error)):
		scene.free()
		return
	var session: Node = scene.session
	var controls: RefCounted
	if family == "car":
		controls = scene.camera_rig.fpv
		_check(controls._native_optics == null, "garage has no camera payload")
		var neutral := {throttle = 0.0, steering = 0.0, brake = 0.0, reverse = false, armed = true}
		session.tick_once(neutral)
		scene.handle_action("resume")
		for i in 5:
			if scene.camera_rig.mode == Car.CameraRig.FPV: break
			scene.handle_action("camera")
		_check(scene.camera_rig.mode == Car.CameraRig.FPV and not session.paused, "driver selects actual bumper")
		_pointer(controls)
		scene._process(0.0)
		_check(session.tick_once(neutral), "driver accepts one tick")
	elif family == "blimp":
		controls = scene._rig
		_check(controls._native_optics == null, "external blimp camera has no payload")
		_check(session.resume() and controls.set_view("fpv"), "blimp enters installed nose")
		scene.hud.hide_menu()
		_check(controls.submit_fpv_axes(Vector2.ONE, "qualification"), "blimp admits camera controls")
		controls.seal_fpv_input_after(session.sim.tick)
		_check(session.tick_once(PackedFloat64Array([0.0, 0.0, 0.0, 0.2])), "blimp accepts one tick")
	else:
		controls = scene.view.fpv
		_check(session.resume() and scene.view.view_name() == "fpv", "quad starts in cockpit")
		scene.hud.hide_menu()
		_pointer(controls)
		scene._process(0.0)
		_check(session.tick_once(QuadController.neutral_input()), "quad accepts one tick")
	scene._process(0.0)
	_served(family, controls.evidence(), controls.fpv_gimbal_status())
	scene.free()


func _pointer(controls: RefCounted) -> void:
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(20, -10)
	motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
	_check(controls.pointer(motion), "installed two-axis mount accepts pointer")


func _served(family: String, evidence: Dictionary, gimbal: Dictionary) -> void:
	var lens: Dictionary = evidence.get("fpv_native", {})
	var joints: Dictionary = evidence.get("fpv_joints", {})
	var angles: Vector2 = gimbal.get("achieved_deg", Vector2.ZERO)
	_check(evidence.get("fpv_optics_backend") == NATIVE_OPTICS and lens.get("backend") == NATIVE_OPTICS
		and int(lens.get("native_calls", 0)) > 0 and str(lens.get("binary_sha256", "")).length() == 64,
		family + " rendered using receipt-bound native optics")
	_check(joints.get("backend") == NATIVE_OPTICS and joints.get("native_calls") == 1 and joints.get("reference_calls") == 0
		and angles.x > 0.0 and angles.y > 0.0, family + " steered two axes at its accepted tick: " + str(joints))
	print("FPV_PACKAGE_VEHICLE ", JSON.stringify({family = family, pose_calls = lens.get("native_calls"),
		joints = joints, angles = [angles.x, angles.y], binary_sha256 = lens.get("binary_sha256")}))
