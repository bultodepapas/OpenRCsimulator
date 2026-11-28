## CAM-FPV-01e: one optional presentation evaluator per camera, independent of the flight solver.
extends RefCounted

const NativeStage := preload("res://sim/native_stage.gd")
const Optics := preload("res://render/camera/fpv_optics.gd")
const NATIVE := "native_gdextension"
const REFERENCE := "gdscript_reference"
const FACTORY := &"make_fpv_optics_v1"

var _evaluator: RefCounted
var _requested := REFERENCE
var _backend := "pending"
var _fallback_reason := ""
var _native_calls := 0
var _identity: Dictionary = {}


func select_reference() -> void:
	_evaluator = null
	_identity.clear()
	_requested = REFERENCE
	_backend = "pending"
	_fallback_reason = ""
	_native_calls = 0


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
	return true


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
		binary_sha256 = _identity.get("binary_sha256", ""), source_sha256 = _identity.get("source_sha256", ""),
		lock_sha256 = _identity.get("lock_sha256", "")}
