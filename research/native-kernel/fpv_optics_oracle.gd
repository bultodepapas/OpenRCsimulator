## CAM-FPV-01e: checked research DLL/SO before production installation. All poses are render-space.
extends "oracle.gd"

const Gimbal := preload("res://render/camera/fpv_gimbal.gd")
const Optics := preload("res://render/camera/fpv_optics.gd")
const Backend := preload("res://render/camera/fpv_native_optics.gd")

var _bodies: Array[Transform3D] = []
var _mounts: Array[Transform3D] = []
var _joints: Array[Basis] = []


func _checks() -> void:
	_report.format = "openrc-fpv-optics-oracle v1"
	if not ClassDB.class_has_method(&"OpenRCNativeKernel", Backend.FACTORY, true):
		_failures.append("research payload is missing the versioned FPV factory")
		return
	var optics := ClassDB.class_call_static(&"OpenRCNativeKernel", Backend.FACTORY) as RefCounted
	if optics == null or not optics.has_method(&"compose") or not optics.has_method(&"step_joints_v1"):
		_failures.append("research payload did not create the FPV evaluator")
		return
	if _states < 1 or _timing_rounds < 1:
		_failures.append("FPV oracle needs at least one pose and timing round")
		return
	for i in _states:
		var dir := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1))
		if dir.length_squared() < 0.001:
			dir = Vector3.UP
		var angle := _rng.randf_range(-PI, PI)
		var scale_m := Vector3(_rng.randf_range(0.1, 3), _rng.randf_range(0.1, 3), _rng.randf_range(0.1, 3))
		var origin := Vector3(_rng.randf_range(-1000, 1000), _rng.randf_range(0, 200), _rng.randf_range(-1000, 1000))
		_bodies.append(Transform3D(Basis(dir.normalized(), angle) * Basis.from_scale(scale_m), origin))
		_mounts.append(Transform3D(Basis(Vector3.RIGHT, angle * 0.5), Vector3(0.2, -0.1, -0.4)))
		_joints.append(Basis(Vector3.DOWN, angle * 0.18) * Basis(Vector3.RIGHT, angle * 0.24))
	var max_origin_error := 0.0
	var max_axis_error := 0.0
	for i in _bodies.size():
		var expected := Optics.compose_reference(_bodies[i], _mounts[i])
		expected.basis *= _joints[i]
		var actual: Transform3D = optics.call(&"compose", _bodies[i], _mounts[i], _joints[i])
		if not actual.is_finite():
			_failures.append("native refused finite fixture %d" % i)
			return
		max_origin_error = maxf(max_origin_error, actual.origin.distance_to(expected.origin))
		for axis in 3:
			max_axis_error = maxf(max_axis_error, actual.basis[axis].distance_to(expected.basis[axis]))
	if max_origin_error > 0.0002 or max_axis_error > 0.00001:
		_failures.append("FPV native/reference pose tolerance exceeded")
	var reflected := Transform3D(Basis(Vector3.LEFT, Vector3.UP, Vector3.BACK), Vector3.ZERO)
	if (optics.call(&"compose", reflected, Transform3D.IDENTITY, Basis.IDENTITY) as Transform3D).is_finite():
		_failures.append("native evaluator accepted a reflected datum")
	_report.fpv_optics = {states = _bodies.size(), max_origin_error_m = max_origin_error,
		max_axis_error = max_axis_error, timing_scope = "one displayed pose including binding conversion and composition"}
	_check_joints(optics)
	var samples := {reference = [], engine = [], native = []}
	var modes := ["reference", "engine", "native"]
	for round_index in range(-1, _timing_rounds):
		for offset in 3:
			var mode: String = modes[posmod(round_index + offset, 3)]
			var elapsed := _time_batch(mode, optics)
			if round_index >= 0:
				samples[mode].append(elapsed)
	for mode: String in modes:
		var times: Array = samples[mode]
		times.sort()
		_report.fpv_optics[mode + "_us_per_call"] = {
			p50 = times[ceili(0.50 * times.size()) - 1], p95 = times[ceili(0.95 * times.size()) - 1],
			p99 = times[ceili(0.99 * times.size()) - 1]}


func _check_joints(optics: RefCounted) -> void:
	var reference := PackedFloat64Array([0.0, 0.0])
	var actual := reference.duplicate()
	var pos := Vector2(27.3, 14.5)
	var neg := Vector2(12.1, 9.5)
	var slew := Vector2(60.2, 49.5)
	var calls := maxi(_states, 240)
	var matched := 0
	for i in calls:
		var demand := Vector2(_rng.randf_range(-80.0, 80.0), _rng.randf_range(-90.0, 90.0))
		var mode := i % 3
		reference = Gimbal.step_joints_reference(reference[0], reference[1], mode, demand, pos, neg, slew, 1.0 / 240.0)
		actual = optics.call(&"step_joints_v1", actual[0], actual[1], mode, demand, pos, neg, slew, 1.0 / 240.0)
		if not _compare("fpv_joint_endpoints", reference, actual, [i, mode, demand]):
			_failures.append("native/reference servo endpoint difference on tick %d" % i)
			break
		matched += 1
	_report.fpv_joints = {calls = calls, matched_float64_endpoints = matched}


func _time_batch(mode: String, optics: RefCounted) -> float:
	var pose := Transform3D.IDENTITY
	var start := Time.get_ticks_usec()
	match mode:
		"reference":
			for i in _bodies.size():
				pose = Optics.compose_reference(_bodies[i], _mounts[i])
				pose.basis *= _joints[i]
		"engine":
			for i in _bodies.size():
				pose = Optics.compose(_bodies[i], _mounts[i])
				pose.basis *= _joints[i]
		"native":
			for i in _bodies.size():
				pose = optics.call(&"compose", _bodies[i], _mounts[i], _joints[i])
	var elapsed := Time.get_ticks_usec() - start
	if not pose.is_finite():
		_failures.append("timed optical pose was not finite")
	return float(elapsed) / _bodies.size()
