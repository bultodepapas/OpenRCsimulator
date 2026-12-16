extends RefCounted
## Flight viewport scale writer for the experimental completed-GPU-frame engine.

const Policy := preload("res://render/flight_resolution_policy.gd")
const Reconstruction := preload("res://render/reconstruction.gd")
const AutoGraphicsPolicy := preload("res://render/auto_graphics_policy.gd")
const TimingLease := preload("res://render/render_timing_lease.gd")
const MIN_SCALE_PERCENT := 75
const EXPERIMENT_FLAG := "--experimental-dynamic-resolution"
const SAMPLE_METHOD := &"viewport_get_completed_gpu_frame"
const SUPPORT_METHOD := &"viewport_supports_completed_gpu_frame"
const SAMPLE_TOGGLE_METHOD := &"viewport_set_completed_gpu_sampling"
const STATUS_META := &"openrc_flight_dynamic_resolution"

var _pacing := Policy.Pacing.new()
var _viewport: WeakRef
var _status: Dictionary = {}
var _last_valid: Dictionary = {}
var _policy: Policy
var _lease := 0
var _fixed := 1.0
var _written := -1.0
var _reconstruction: Variant
var _flight_id := 0
var _target := 0
var _output := Vector2i.ZERO
var _scales: Array[float] = []
var _failed := false
var _restore_since := -1
var _restore_generation := -1
var _failure_reason := ""
var _confirmed_frame: Dictionary = {}


static func supports(viewport: Viewport) -> bool:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(viewport):
		return false
	return RenderingServer.has_method(SAMPLE_METHOD) and RenderingServer.has_method(SUPPORT_METHOD) \
		and RenderingServer.has_method(SAMPLE_TOGGLE_METHOD) \
		and bool(RenderingServer.call(SUPPORT_METHOD, viewport.get_viewport_rid()))


static func supports_compatibility(viewport: Viewport) -> bool:
	return DisplayServer.get_name() != "headless" and is_instance_valid(viewport) \
		and RenderingServer.get_current_rendering_method() == "gl_compatibility" \
		and AutoGraphicsPolicy.compatibility_adaptation(
			AutoGraphicsPolicy.GpuCapability.lookup(RenderingServer.get_video_adapter_name()))


func tick(viewport: Viewport, flight_id: int, active: bool, config: Dictionary) -> void:
	var fps := int(config.get("dynamic_resolution_fps", 0))
	if not is_instance_valid(viewport) or flight_id == 0 or fps <= 0:
		stop(viewport)
		return
	if _viewport != null and _viewport.get_ref() != viewport:
		stop(viewport)
	if not active:
		if _lease != 0:
			_restore(viewport)
			_publish(viewport, "fixed_requested", "flight_suspended" if not _failed else _failure_reason)
		_flight_id = 0 # Next active frame opens a fresh evidence window.
		return
	var reconstruction: Variant = viewport.get_meta(Reconstruction.POLICY_META, null)
	var output := Reconstruction.viewport_output_size(viewport)
	var now := Time.get_ticks_usec()
	var restart := flight_id != _flight_id or fps != _target or output != _output or not is_same(reconstruction, _reconstruction)
	if _pacing.changed(viewport, now, restart) or restart:
		stop(viewport)
		_viewport = weakref(viewport)
		_reconstruction = reconstruction
		_output = output
		_flight_id = flight_id
		_target = fps
		if not _begin(viewport):
			return
	if _restore_since >= 0:
		_verify_fixed(viewport)
		return
	if _failed or _policy == null:
		return
	if viewport.scaling_3d_mode != Viewport.SCALING_3D_MODE_BILINEAR \
			or not is_equal_approx(viewport.scaling_3d_scale, _fixed if _written < 0.0 else _written):
		_fail(viewport, "viewport_owner_changed")
		return
	var raw: Variant = RenderingServer.call(SAMPLE_METHOD, viewport.get_viewport_rid())
	var sample: Dictionary = raw if raw is Dictionary else {}
	if not sample.is_empty() and sample.get("output_size") != _output:
		sample = {}
	var previous := _policy.window
	var next := _policy.observe(sample, Time.get_ticks_usec())
	if _policy.retired:
		_fail(viewport, _policy.reason)
		return
	var confirmed: bool = not sample.is_empty() and _policy.pending_level < 0 and sample.generation == _policy.generation \
			and sample.generation != _confirmed_frame.get("generation", -1)
	if confirmed:
		var input: Vector2i = sample.input_size
		_confirmed_frame = {frame_id = sample.frame_id, generation = sample.generation, recorded_usec = sample.recorded_usec,
			input_size = [input.x, input.y], output_size = [_output.x, _output.y]}
	if next >= 0:
		_written = _scales[next]
		viewport.scaling_3d_scale = _written
		_publish(viewport, "apply_pending", _policy.reason)
	elif confirmed or not is_same(previous, _policy.window):
		_publish(viewport, "observing", _policy.reason)


func stop(_current_viewport: Viewport) -> void:
	var viewport := _viewport.get_ref() as Viewport if _viewport != null else null
	if _lease != 0 or _policy != null:
		_restore(viewport)
	if is_instance_valid(viewport) and is_same(viewport.get_meta(STATUS_META, {}), _status):
		viewport.remove_meta(STATUS_META)
	_status = {}
	_last_valid = {}
	_viewport = null
	_reconstruction = null
	_flight_id = 0
	_failed = false


func _begin(viewport: Viewport) -> bool:
	if not supports(viewport) or not _reconstruction is Dictionary or _reconstruction.get("provider") != "native" \
			or viewport.scaling_3d_mode != Viewport.SCALING_3D_MODE_BILINEAR:
		_publish(viewport, "fixed", "completed_gpu_source_unavailable")
		return false
	var reason := Policy.pacing_reason(_target, _pacing.cap, _pacing.vsync, _pacing.refresh)
	if not reason.is_empty():
		_publish(viewport, "fixed", reason)
		return false
	_fixed = float(_reconstruction.get("scale", 0.0))
	if not is_equal_approx(viewport.scaling_3d_scale, _fixed):
		_publish(viewport, "fixed_unverified", "viewport_owner_changed")
		return false
	var ladder: Array[Vector2i] = []
	_scales.clear()
	var floor_scale := _minimum_scale(_output)
	for scale: float in [floor_scale, 0.85, _fixed]:
		# The server scales a Vector2 using its real_t precision and truncates per axis.
		var size := Vector2i(Vector2(_output) * scale)
		if scale < floor_scale or scale > _fixed or size in ladder:
			continue
		ladder.append(size)
		_scales.append(scale)
	if ladder.size() < 2 or not is_equal_approx(_scales[-1], _fixed):
		_publish(viewport, "fixed", "no_legal_scale_range")
		return false
	_lease = TimingLease.acquire(viewport, "flight dynamic resolution")
	if _lease == 0:
		_publish(viewport, "fixed", "timing_unavailable")
		return false
	RenderingServer.call(SAMPLE_TOGGLE_METHOD, viewport.get_viewport_rid(), true)
	_policy = Policy.new(ladder, _target, Time.get_ticks_usec())
	_publish(viewport, "observing", "warming")
	return true


static func _minimum_scale(output: Vector2i) -> float:
	var scale := MIN_SCALE_PERCENT / 100.0
	if output.x <= 0 or output.y <= 0:
		return scale
	var minimum := Vector2i(ceili(output.x * scale), ceili(output.y * scale))
	if Vector2i(Vector2(output) * scale) == minimum:
		return scale
	# Aim half a pixel above each integer floor to survive the engine's truncation and float rounding.
	return maxf((minimum.x + 0.5) / output.x, (minimum.y + 0.5) / output.y)


func _fail(viewport: Viewport, reason: String) -> void:
	_last_valid = _policy.last_observation(Time.get_ticks_usec())
	_failed = true
	_failure_reason = reason
	if _owns_write(viewport):
		_restore_generation = _policy.generation
		_restore_since = Time.get_ticks_usec()
		viewport.scaling_3d_scale = _fixed
		_written = -1.0
		_policy = null
		_publish(viewport, "fixed_requested", reason)
	else:
		_restore(viewport)
		_publish(viewport, "fixed_unverified", reason)


func _verify_fixed(viewport: Viewport) -> void:
	var report: Variant = RenderingServer.call(SAMPLE_METHOD, viewport.get_viewport_rid())
	var now := Time.get_ticks_usec()
	var expected: Vector2i = Vector2i(Vector2(_output) * _fixed)
	var recorded := int(report.get("recorded_usec", -1)) if report is Dictionary else -1
	var observed: bool = now - _restore_since < Policy.APPLY_TIMEOUT_USEC and recorded > _restore_since \
		and recorded <= now and now - recorded <= Policy.MAX_AGE_USEC \
		and int(report.get("frame_id", -1)) > int(_last_valid.get("frame_id", -1)) \
		and int(report.get("generation", -1)) > _restore_generation \
		and report.get("input_size") == expected and report.get("output_size") == _output \
		and is_finite(float(report.get("gpu_usec", 0.0))) and float(report.get("gpu_usec", 0.0)) > 0.0
	if observed or now - _restore_since >= Policy.APPLY_TIMEOUT_USEC:
		_restore(viewport)
		_publish(viewport, "fixed" if observed else "fixed_unverified", _failure_reason)


func _owns_write(viewport: Viewport) -> bool:
	return _written >= 0.0 and is_instance_valid(viewport) \
			and is_same(viewport.get_meta(Reconstruction.POLICY_META, null), _reconstruction) \
			and viewport.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR \
			and is_equal_approx(viewport.scaling_3d_scale, _written)


func _restore(viewport: Viewport) -> void:
	if _owns_write(viewport):
		viewport.scaling_3d_scale = _fixed
	if _lease != 0 and is_instance_valid(viewport):
		RenderingServer.call(SAMPLE_TOGGLE_METHOD, viewport.get_viewport_rid(), false)
	TimingLease.release(_lease)
	_lease = 0
	_policy = null
	_written = -1.0
	_restore_since = -1
	_confirmed_frame = {}


func _publish(viewport: Viewport, state: String, reason: String) -> void:
	var now := Time.get_ticks_usec()
	var status := {state = state, reason = reason, source = "completed_gpu", target_fps = _target,
		configured_scale = viewport.scaling_3d_scale, session_id = _flight_id, observed_usec = now,
		cap = _pacing.cap, vsync = _pacing.vsync, refresh_hz = _pacing.refresh,
		output_size = [_output.x, _output.y], timing_active = _lease != 0,
		saved_ceiling = _reconstruction.get("scale", 0.0) if _reconstruction is Dictionary else 0.0}
	if _policy != null:
		_last_valid = _policy.last_observation(now)
		if not _policy.window.is_empty() and _policy.window.generation == _policy.generation:
			status.window = _policy.window
	if not _last_valid.is_empty():
		status.last_valid = _last_valid
	if not _confirmed_frame.is_empty() and state == "observing":
		status.completed_frame = _confirmed_frame
	_status = status
	viewport.set_meta(STATUS_META, status)
	if state.begins_with("fixed") and reason != "flight_suspended":
		viewport.set_meta(Policy.LAST_STATUS_META, status)
	elif reason == "warming" and viewport.has_meta(Policy.LAST_STATUS_META):
		viewport.remove_meta(Policy.LAST_STATUS_META)
