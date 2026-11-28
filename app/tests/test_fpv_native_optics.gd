## CAM-FPV-01e: exercise the checked payload factory independently of physics selection.
extends SceneTree

const Evaluator := preload("res://render/camera/fpv_native_optics.gd")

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


func _run() -> void:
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
	var evidence := selected.evidence()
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
