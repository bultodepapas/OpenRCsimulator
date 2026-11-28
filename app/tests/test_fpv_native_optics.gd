## CAM-FPV-01e: exercise the checked payload factory independently of physics selection.
extends SceneTree

const Gimbal := preload("res://render/camera/fpv_gimbal.gd")
const Rig := preload("res://render/camera/camera_rig.gd")
const Evaluator := preload("res://render/camera/fpv_native_optics.gd")
const QuadCamera := preload("res://vehicles/multirotor/multirotor_camera.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL ", label)


func _fixture(optics: RefCounted) -> void:
	# Body yaw +90 degrees with differently scaled local axes. The mount pitches
	# +90 and the joint yaws +90 in that mount. The resulting axes are Y, X, -Z.
	var datum := Transform3D(Basis(Vector3(0, 0, -2), Vector3(0, 3, 0), Vector3(4, 0, 0)), Vector3(10, 20, 30))
	var mount := Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3(0.5, -0.2, -0.4))
	var joints := Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT)
	var result: Transform3D = optics.compose(datum, mount, joints)
	var expected := Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), Vector3(8.4, 19.4, 29))
	_check(result.is_equal_approx(expected), "independent noncommuting axes and scaled attachment point")

	var viewport := SubViewport.new()
	viewport.size = Vector2i(640, 360)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var camera := Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.fov = 90.0
	camera.transform = result
	viewport.add_child(camera)
	root.add_child(viewport)
	var ahead := expected.origin + Vector3.BACK * 4.0
	_check(viewport.get_camera_3d() == camera and not camera.is_position_behind(ahead), "fixture camera sees forward")
	_check(camera.unproject_position(ahead).distance_to(Vector2(320, 180)) < 0.02, "forward point at image center")
	var off_axis := ahead + Vector3.UP + Vector3.RIGHT * 0.5
	_check(camera.unproject_position(off_axis).distance_to(Vector2(400, 140)) < 0.02,
		"known optical offsets project into a non-square image")
	_check(camera.is_position_behind(expected.origin + Vector3.FORWARD), "rearward point is behind the lens")
	viewport.free()

	var reflected := Basis(Vector3.LEFT, Vector3.UP, Vector3.BACK)
	var collapsed := Basis(Vector3.ZERO, Vector3.UP, Vector3.BACK)
	for bad_basis in [reflected, collapsed]:
		var bad := Transform3D(bad_basis, Vector3.ZERO)
		_check(not (optics.compose(bad, mount, joints) as Transform3D).is_finite(), "refuses invalid datum")
		_check(not (optics.compose(datum, bad, joints) as Transform3D).is_finite(), "refuses invalid mount")
	_check(not (optics.compose(datum, Transform3D(Basis.IDENTITY, Vector3.INF), joints) as Transform3D).is_finite(),
		"refuses nonfinite mount")
	for bad_basis in [reflected, Basis.from_scale(Vector3(1, 1, 2))]:
		_check(not (optics.compose(datum, mount, bad_basis) as Transform3D).is_finite(), "refuses non-rotational joints")


func _joints(evaluator: RefCounted) -> void:
	var pos := Vector2(12, 4)
	var neg := Vector2(7, 9)
	var slew := Vector2(45, 12)
	var next: PackedFloat64Array = evaluator.step_joints(2.0, -1.0, Gimbal.Command.ANGLE, Vector2(-5, 8), pos, neg, slew, 0.1)
	_check(next == PackedFloat64Array([-2.5, -1.0 + 12.0 * 0.1]), "independent two-axis slew")
	next = evaluator.step_joints(11.75, -8.5, Gimbal.Command.RATE, Vector2(70, -500), pos, neg, slew, 0.1)
	_check(next == PackedFloat64Array([12, -9]), "both asymmetric stops saturate")
	next = evaluator.step_joints(12.0, -9.0, Gimbal.Command.RATE, Vector2(-1, 2), pos, neg, slew, 0.25)
	_check(next == PackedFloat64Array([11.75, -8.5]), "reverse away from each stop")
	next = evaluator.step_joints(2.75, -1.25, Gimbal.Command.HOLD, Vector2(3, -4), pos, neg, slew, 2.0)
	_check(next == PackedFloat64Array([2.75, -1.25]), "hold ignores residual demands")
	next = evaluator.step_joints(0.0, 0.0, Gimbal.Command.ANGLE, Vector2(7, -8),
		Vector2(6, 0), Vector2(3, 0), Vector2(1, 0), 20.0)
	# A negative command can reach the fixed lower stop as IEEE negative zero.
	_check(next.size() == 2 and next[0] == 6.0 and next[1] == 0.0,
		"an axis may be physically fixed: %s" % [next])
	var fine_rate := Vector2(0.00001, 0)
	next = evaluator.step_joints(10.0, 0.0, Gimbal.Command.RATE, fine_rate, pos, neg, slew, 1.0 / 240.0)
	_check(next.size() == 2 and next[0] > 10.0 and next[0] == 10.0 + fine_rate.x / 240.0,
		"sub-float32 motion remains observable in the accepted float64 endpoint")
	for invalid in [NAN, -INF, -0.1, 0.0]:
		_check(evaluator.step_joints(0, 0, Gimbal.Command.RATE, Vector2.ZERO, pos, neg, slew, invalid).is_empty(),
			"refuses invalid servo timestep")
	_check(evaluator.step_joints(INF, 0, Gimbal.Command.HOLD, Vector2.ZERO, pos, neg, slew, 0.1).is_empty()
		and evaluator.step_joints(0, 0, 27, Vector2.ZERO, pos, neg, slew, 0.1).is_empty()
		and evaluator.step_joints(0, 0, Gimbal.Command.ANGLE, Vector2(NAN, 2), pos, neg, slew, 0.1).is_empty()
		and evaluator.step_joints(13, 0, Gimbal.Command.HOLD, Vector2.ZERO, pos, neg, slew, 0.1).is_empty()
		and evaluator.step_joints(0, 0, Gimbal.Command.HOLD, Vector2.ZERO, pos, neg, Vector2.ZERO, 0.1).is_empty(),
		"refuses invalid mode, endpoint, command and calibration")


func _joint_tape(reference: RefCounted, candidate: RefCounted) -> void:
	var expected := PackedFloat64Array([0.0, 0.0])
	var actual := expected.duplicate()
	for tick in 480:
		var mode: int = [Gimbal.Command.ANGLE, Gimbal.Command.RATE, Gimbal.Command.HOLD][(tick / 32) % 3]
		var demand := Vector2(19.37, -37.23) if tick % 76 < 38 else Vector2(-73.57, 48.91)
		var dt := 1.0 / 240.0
		expected = reference.step_joints(expected[0], expected[1], mode, demand, Vector2(14, 9), Vector2(8, 16), Vector2(65, 35), dt)
		actual = candidate.step_joints(actual[0], actual[1], mode, demand, Vector2(14, 9), Vector2(8, 16), Vector2(65, 35), dt)
		if actual != expected:
			_check(false, "float64 endpoint parity on mixed command tape tick %d" % tick)
			return


func _routing() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	var rig := Rig.new(camera, 1.5)
	rig.set_fpv_optics_backend(Evaluator.NATIVE)
	rig.set_fpv_mount(Transform3D.IDENTITY, 90, 0.01, Vector2(10, 5))
	rig.accept_fpv_tick(1, 0.1, 0.1)
	_check(rig._native_optics == null, "external view does not load the native evaluator on a tick")
	rig.set_fpv_gimbal_controls("fixed", "angle")
	rig.set_view("fpv")
	rig.accept_fpv_tick(2, 0.2, 0.1)
	_check(rig._native_optics == null, "fixed camera makes no native joint request")
	rig.set_fpv_gimbal_controls("manual", "angle")
	rig.submit_fpv_axes(Vector2(1, -1), "fixture")
	rig.seal_fpv_input_after(2)
	rig.accept_fpv_tick(3, 0.3, 0.1)
	var shared := rig._native_optics
	if shared == null:
		_check(false, "manual FPV tick acquires the selected evaluator")
		camera.free()
		return
	var joints := shared.joint_evidence()
	_check(joints.native_calls + joints.reference_calls == 1 and shared.evidence().native_calls == 0,
		"first active joint step is independent of displayed pose count")
	rig.update(Vector3.ZERO, Transform3D.IDENTITY, Basis.IDENTITY, 0.1, false, Callable())
	_check(rig._native_optics == shared and rig.evidence().fpv_joints == joints,
		"render and manual servo share the same loaded instance")
	rig.set_view("pilot")
	rig.accept_fpv_tick(4, 0.4, 0.1)
	_check(shared.joint_evidence() == joints, "leaving FPV stops joint evaluation")
	camera.free()


func _run() -> void:
	_launch_options()
	_quad_camera()
	var reference := Evaluator.new()
	_fixture(reference)
	_check(reference.evidence().backend == Evaluator.REFERENCE and reference.evidence().native_calls == 0,
		"reference selection needs no library")
	var selected := Evaluator.new()
	var args := OS.get_cmdline_user_args()
	var available := selected.select_native(args.has("--allow-experimental-native-macos"))
	var selection := selected.evidence()
	_check(selection.requested == Evaluator.NATIVE and selection.backend == "pending" and selection.native_calls == 0,
		"selection does not count an unserved frame")
	if args.has("--require-fpv-native"):
		_check(available, "required native optics unavailable: " + str(selection.fallback_reason))
	_fixture(selected)
	for index in range(24):
		var angle := float(index) * 0.169 - 1.3
		var body := Basis(Vector3(1, 2, -1).normalized(), angle) * Basis.from_scale(Vector3(1.4, 0.8, 0.6))
		var datum := Transform3D(body, Vector3(87.2, -4.7, 906.0))
		var mount := Transform3D(Basis(Vector3.LEFT, angle * 0.73), Vector3(0.22, -0.13, 1.58))
		var joints := Basis(Vector3.DOWN, angle * 0.17) * Basis(Vector3.RIGHT, angle * 0.36)
		var expected := reference.compose(datum, mount, joints)
		var actual := selected.compose(datum, mount, joints)
		_check(actual.origin.distance_to(expected.origin) <= 0.0001 and actual.basis.x.distance_to(expected.basis.x) <= 0.00001
			and actual.basis.y.distance_to(expected.basis.y) <= 0.00001 and actual.basis.z.distance_to(expected.basis.z) <= 0.00001,
			"reference parity for rotated scaled mount %d" % index)
	_joints(reference)
	_joints(selected)
	_joint_tape(reference, selected)
	_routing()
	var evidence := selected.evidence()
	var joint_report := selected.joint_evidence()
	if args.has("--require-fpv-native"):
		_check(joint_report.available and joint_report.backend == Evaluator.NATIVE, "required native joint-step unavailable")
	_check(joint_report.native_calls > 480 and joint_report.reference_calls == 0 if joint_report.available
		else joint_report.native_calls == 0 and joint_report.reference_calls > 480 and not joint_report.fallback_reason.is_empty(),
		"joint evidence identifies the evaluator that actually advanced the endpoints")
	if available:
		_check(evidence.backend == Evaluator.NATIVE and evidence.native_calls > 24 and evidence.fallback_reason.is_empty(),
			"actual native calls served the lens")
		for key in ["binary_sha256", "source_sha256", "lock_sha256"]:
			_check(str(evidence[key]).length() == 64, "verified loaded identity " + key)
	else:
		_check(evidence.backend == Evaluator.REFERENCE and evidence.native_calls == 0 and not evidence.fallback_reason.is_empty(),
			"unavailable payload preserves the reference and reports the reason")
	selected.select_reference()
	_check(selected.evidence().requested == Evaluator.REFERENCE and selected.evidence().binary_sha256.is_empty()
		and selected.evidence().native_calls == 0, "reselection clears the previous binding and evidence")
	if available and _failures == 0:
		print("FPV_GDEXTENSION_OPTICS verdict=pass")
	print("FPV optics selection: ", evidence)
	print("FPV native optics: %d failed" % _failures)
	quit(1 if _failures else 0)


func _launch_options() -> void:
	for selector: String in ["--airship=historico", "--vehicle=mt8-bisonte", "--multirotor=openrc-fpv5-x1"]:
		for backend: String in [Evaluator.ENGINE, Evaluator.REFERENCE, Evaluator.NATIVE]:
			var args := PackedStringArray(["--experimental-fpv-macos=false", selector, "--fpv-optics=" + backend])
			var parsed := Evaluator.launch_options(args, true)
			_check(parsed.ok and parsed.route_args == PackedStringArray([selector])
				and parsed.options == {backend = backend, experimental_macos = false}, "retains the exact owning vehicle route")
	var foreign := PackedStringArray(["--quick-flight", "--fpv-optics=bad"])
	_check(Evaluator.launch_options(foreign, true).route_args == foreign, "a vehicle-only parse leaves aircraft flags to their owner")
	for invalid: Array in [["--fpv-optics"], ["--fpv-optics="], ["--fpv-optics=cpp"], ["--experimental-fpv-macos="],
			["--experimental-fpv-macos=yes"], ["--fpv-optics=native_gdextension", "--fpv-optics=gdscript_reference"],
			["--experimental-fpv-macos", "--experimental-fpv-macos=false"]]:
		_check(not Evaluator.launch_options(PackedStringArray(invalid)).ok, "invalid optics request: " + str(invalid))


func _quad_camera() -> void:
	# This CG is between representable render coordinates. Rotating its FRD mount before narrowing
	# the sum preserves a metre that would disappear if the CG and offset were first rounded separately.
	var pose := PackedFloat64Array([16777216.75, -850.2, -12.4, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	var mount := PackedFloat64Array([0.5, -0.14, 0.027])
	var parent := Node3D.new()
	root.add_child(parent)
	var builtin := QuadCamera.new()
	var selected := QuadCamera.new()
	builtin.build(parent, 3000)
	selected.build(parent, 3000)
	selected.fpv.set_fpv_optics_backend(Evaluator.NATIVE, OS.get_cmdline_user_args().has("--allow-experimental-native-macos"))
	for tilt: float in [0.0, 40.0, 75.0]:
		builtin.tilt_deg = tilt
		selected.tilt_deg = tilt
		builtin.shake(0.7)
		selected.shake(0.7)
		builtin.update(pose, mount, 1.0 / 60.0, Callable())
		selected.update(pose, mount, 1.0 / 60.0, Callable())
		var actual := selected.camera.global_transform
		var expected := builtin.camera.global_transform
		_check(actual.origin == expected.origin and actual.origin.z == -16777218.0 and actual.basis.is_equal_approx(expected.basis)
			and selected.camera.fov == builtin.camera.fov, "quad preserves float64 CG-origin sum, uptilt, impact shake and projection")
	var report := selected.fpv.evidence()
	var calls: int = report.fpv_native.native_calls
	if OS.get_cmdline_user_args().has("--require-fpv-native"):
		_check(report.fpv_optics_backend == Evaluator.NATIVE and calls == 3, "native quad served all three drawn poses")
	selected.fpv.set_fpv_gimbal_controls("stabilized_lock", "angle")
	selected.fpv.accept(1, 1.0 / 240.0, 1.0 / 240.0, pose)
	var stabilized := selected.fpv.evidence()
	_check(stabilized.fpv_stabilization.backend == Evaluator.REFERENCE and stabilized.fpv_stabilization.accepted_tick == 1,
		"stabilized pose separately identifies the three-axis tracking law")
	if OS.get_cmdline_user_args().has("--require-fpv-native"):
		_check(stabilized.fpv_joints.backend == Evaluator.NATIVE and stabilized.fpv_joints.native_calls == 1,
			"two-axis commands for the stabilized mount use the selected native joint step")
	selected.cycle_view()
	selected.update(pose, mount, 1.0 / 60.0, Callable())
	_check(selected.fpv.evidence().fpv_native.native_calls == calls, "quad chase makes no native pose call")
	parent.free()
