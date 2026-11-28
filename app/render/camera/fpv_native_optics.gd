## CAM-FPV-01e: one optional presentation evaluator per camera, independent of the flight solver.
extends RefCounted

const NativeStage := preload("res://sim/native_stage.gd")
const Gimbal := preload("res://render/camera/fpv_gimbal.gd")
const Optics := preload("res://render/camera/fpv_optics.gd")
const NATIVE := "native_gdextension"
const REFERENCE := "gdscript_reference"
const ENGINE := "godot_transform_ops"
const FACTORY := &"make_fpv_optics_v1"

var _evaluator: RefCounted
var _requested := REFERENCE
var _backend := "pending"
var _fallback_reason := ""
var _native_calls := 0
var _identity: Dictionary = {}
var _has_joint_step := false
var _joint_backend := "pending"
var _joint_native_calls := 0
var _joint_reference_calls := 0


## Strip only recognized optics options. Vehicle activities retain their strict route grammars.
static func launch_options(args: PackedStringArray, vehicle_route_only := false) -> Dictionary:
	if vehicle_route_only:
		var vehicle := false
		for arg: String in args:
			if arg.begins_with("--airship=") or arg.begins_with("--multirotor=") or arg.begins_with("--vehicle="):
				vehicle = true
				break
		if not vehicle:
			return {ok = true, error = "", route_args = args, options = {}}
	var rest := PackedStringArray()
	var values := {}
	for arg: String in args:
		var pair := arg.split("=", true, 1)
		var key := pair[0]
		if key not in ["--fpv-optics", "--experimental-fpv-macos"]:
			rest.append(arg)
			continue
		if values.has(key):
			return {ok = false, error = "Duplicate " + key}
		var value := pair[1] if pair.size() == 2 else "true"
		if key == "--fpv-optics" and value not in [ENGINE, REFERENCE, NATIVE]:
			return {ok = false, error = "--fpv-optics requires godot_transform_ops, gdscript_reference or native_gdextension"}
		if key == "--experimental-fpv-macos" and value not in ["true", "false"]:
			return {ok = false, error = "--experimental-fpv-macos requires true or false"}
		values[key] = value
	var options := {}
	if not values.is_empty():
		options = {backend = values.get("--fpv-optics", ENGINE), experimental_macos = values.get("--experimental-fpv-macos", "false") == "true"}
	return {ok = true, error = "", route_args = rest, options = options}


static func apply_options(owner: RefCounted, options: Dictionary) -> bool:
	return options.is_empty() or (options.get("backend") is String and options.get("experimental_macos") is bool
		and owner.set_fpv_optics_backend(options.backend, options.experimental_macos))


func select_reference() -> void:
	_evaluator = null
	_identity.clear()
	_requested = REFERENCE
	_backend = "pending"
	_fallback_reason = ""
	_native_calls = 0
	_has_joint_step = false
	_joint_backend = "pending"
	_joint_native_calls = 0
	_joint_reference_calls = 0


## Old verified binaries can still fly their supported models. The versioned factory
## distinguishes a payload that also provides independent presentation evaluation.
func select_native(allow_experimental_macos := false) -> bool:
	select_reference()
	_requested = NATIVE
	var status := NativeStage.library_status(allow_experimental_macos)
	if not status.ok:
		_fallback_reason = status.reason
		return false
	if OS.get_name() == "macOS" and OS.has_feature("template_release"):
		var package := NativeStage.macos_package_replay_identity(true)
		if not package.has("stage_backend"):
			_fallback_reason = "Mac native package differs from the verified loaded library"
			return false
	# Copy only the identity of the library the loader actually verified and loaded.
	# Re-reading the receipt from disk could describe a later installation in this process.
	var receipt: Dictionary = NativeStage._receipt_row
	_identity = {binary_sha256 = str(receipt.binary_sha256), source_sha256 = str(receipt.source_sha256),
		lock_sha256 = str(receipt.lock_sha256)}
	if not ClassDB.class_has_method(NativeStage.NATIVE_CLASS, FACTORY, true):
		_fallback_reason = "verified native library has no FPV optics v1"
		return false
	_evaluator = ClassDB.class_call_static(NativeStage.NATIVE_CLASS, FACTORY) as RefCounted
	if _evaluator == null or not _evaluator.has_method(&"compose"):
		_evaluator = null
		_fallback_reason = "verified native library could not create FPV optics v1"
		return false
	_has_joint_step = _evaluator.has_method(&"step_joints_v1")
	return true


## The v1 optical factory is extensible: older verified payloads can serve compose
## while a reference step advances the joints. Unsupported input yields no publication.
func step_joints(yaw: float, pitch: float, mode: int, demand: Vector2, positive: Vector2,
		negative: Vector2, slew: Vector2, dt: float) -> PackedFloat64Array:
	if _has_joint_step:
		_joint_native_calls += 1
		var result: PackedFloat64Array = _evaluator.call(&"step_joints_v1", yaw, pitch, mode, demand, positive, negative, slew, dt)
		if result.size() == 2 and is_finite(result[0]) and is_finite(result[1]):
			_joint_backend = NATIVE
			return result
		return PackedFloat64Array()
	_joint_reference_calls += 1
	var result := Gimbal.step_joints_reference(yaw, pitch, mode, demand, positive, negative, slew, dt)
	if result.size() == 2:
		_joint_backend = REFERENCE
	return result


func joint_evidence() -> Dictionary:
	var reason := _fallback_reason
	if _evaluator != null and not _has_joint_step:
		reason = "verified native library has no FPV joint-step v1"
	return {backend = _joint_backend, native_calls = _joint_native_calls, reference_calls = _joint_reference_calls,
		available = _has_joint_step, fallback_reason = reason}


## A rejected frame has a nonfinite origin; the camera owner keeps its last valid pose.
func compose(datum: Transform3D, mount: Transform3D, joints := Basis.IDENTITY) -> Transform3D:
	if _evaluator != null:
		_native_calls += 1
		var optical: Transform3D = _evaluator.call(&"compose", datum, mount, joints)
		if optical.is_finite():
			_backend = NATIVE
		return optical
	if not Optics.is_valid_frame(datum) or not Optics.is_valid_frame(mount) or not joints.is_finite() \
			or joints.determinant() <= 0.0 or not (joints.transposed() * joints).is_equal_approx(Basis.IDENTITY):
		return Transform3D(Basis.IDENTITY, Vector3.INF)
	var optical := Optics.compose_reference(datum, mount)
	optical.basis *= joints
	if not Optics.is_valid_frame(optical):
		return Transform3D(Basis.IDENTITY, Vector3.INF)
	_backend = REFERENCE
	return optical


func actual_backend() -> String:
	return _backend


func evidence() -> Dictionary:
	return {requested = _requested, backend = _backend, fallback_reason = _fallback_reason, native_calls = _native_calls,
		joints = joint_evidence(),
		binary_sha256 = _identity.get("binary_sha256", ""), source_sha256 = _identity.get("source_sha256", ""),
		lock_sha256 = _identity.get("lock_sha256", "")}
