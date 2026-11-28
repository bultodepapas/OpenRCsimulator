## CAM-FPV-04a: run the actual stock cockpit through both flight solver selections.
## The fixed qualification host owns this object's lifetime and the application's exit.
extends Object

const Flight := preload("res://main.gd")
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
