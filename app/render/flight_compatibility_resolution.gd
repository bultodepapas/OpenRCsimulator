extends RefCounted
## Compatibility fallback for the flight viewport. Intervals use the monotonic clock
## and the engine's draw counter. A step earns its place with a measured pacing gain.

const Reconstruction := preload("res://render/reconstruction.gd")
const Policy := preload("res://render/flight_resolution_policy.gd")
const STATUS_META := &"openrc_flight_dynamic_resolution"
const MIN_SCALE_PERCENT := 67
const _SAMPLE_COUNT := 30
const _SAMPLE_USEC := 1_000_000
const _SETTLE_USEC := 2_000_000
const _LOWER_SETTLE_USEC := 500_000
const _LOWER_COVERAGE_USEC := 5_000_000
const _RECOVERY_DWELL_USEC := 12_000_000
const _RECOVERY_RETRY_USEC := 25_000_000
const _RECOVERY_WINDOWS := 6
const _UPPER_RECOVERY_WINDOWS := 4
const _UPPER_DWELL_USEC := 6_000_000
const _AFFORDABILITY_USEC := 60_000_000
const _SLOW_RATIO := 1.05
const _HEADROOM_RATIO := 0.8
const _GAIN_RATIO := 0.95

# Even 60 intervals at the 30 FPS cutoff take at most 8 s.
const _COVERAGE_USEC := 9_000_000
const _MAX_LOST_SHARE := 0.05
const _LONG_TRANSITION_USEC := 100_000

var clock_usec := Callable(Time, "get_ticks_usec")
var draw_count := Callable(Engine, "get_frames_drawn")

var _pacing := Policy.Pacing.new()
var _deadline := 0
var _discarded := 0
var _discarded_usec := 0
var _excess_usec := 0.0
var _late := 0
var _tail_windows := 0
var _gaps := 0
var _summary: Dictionary = {}
var _trial_mean_usec := 0.0
var _retry_mean_usec := 0.0
var _affordable_until: Dictionary = {}
var _history_notifications := 0
var _viewport: WeakRef
var _flight_id := 0
var _target := 0
var _output := Vector2i.ZERO
var _reconstruction: Variant
var _status: Dictionary = {}
var _scales: Array[float] = []
var _level := 0
var _upper_steps := false
var _awaiting_scaled_draw := false
var _prepared := false
var _transition: Dictionary = {}
var _last_transition: Dictionary = {}
var _checking_relief := false
var _retry_native_after := 0
var _written := -1.0
var _parked := false
var _last_draw := -1
var _last_usec := -1
var _settle_until := 0
var _recover_after := 0
var _lower_after := 0
var _rejected_floor := 0
var _rejection: Dictionary = {}
var _view_retry_used := false
var _intervals := PackedInt64Array()
var _sampled_usec := 0
var _confirm_count := 0
var _confirm_usec := 0
var _confirm_p75 := 0
var _slow_windows := 0
var _fast_windows := 0
var _trial_from := -1
var _trial_reference_usec := 0.0


## Stage one real scaled draw under the loading cover. No flight samples or
## decision receipts until the same session actually becomes active.
func prepare_entry(viewport: Viewport, flight_id: int, config: Dictionary) -> bool:
	var target := int(config.get("dynamic_resolution_fps", 0))
	if _viewport != null or flight_id == 0 or target <= 0 or not is_instance_valid(viewport) \
			or viewport.scaling_3d_scale != 1.0:
		return false
	var now := int(clock_usec.call())
	_pacing.changed(viewport, now, true)
	_bind(viewport, flight_id, target)
	if not _configure(viewport).is_empty() or _scales[-1] != 1.0:
		stop(viewport)
		return false
	_prepared = true
	_level = _scales.size() - 2
	_written = _scales[_level]
	viewport.scaling_3d_scale = _written
	return true


func entry_prepared() -> bool:
	return _prepared


## A paced session must return to full size before the loading cover goes away.
## Report whether the caller should wait for a draw at the restored size.
func restore_paced_entry(viewport: Viewport) -> bool:
	if not _prepared or _starts_scaled():
		return false
	var restore: bool = is_instance_valid(viewport) and _viewport.get_ref() == viewport and _owns_write(viewport)
	stop(viewport)
	return restore


func _bind(viewport: Viewport, flight_id: int, target: int) -> void:
	_viewport = weakref(viewport)
	_flight_id = flight_id
	_target = target
	_output = Reconstruction.viewport_output_size(viewport)
	_reconstruction = viewport.get_meta(Reconstruction.POLICY_META, {})


func tick(viewport: Viewport, flight_id: int, active: bool, config: Dictionary) -> void:
	var target := int(config.get("dynamic_resolution_fps", 0))
	if not is_instance_valid(viewport) or not active or flight_id == 0 or target <= 0:
		if _viewport != null:
			stop(viewport)
		return
	var reconstruction: Variant = viewport.get_meta(Reconstruction.POLICY_META, {})
	var output := Reconstruction.viewport_output_size(viewport)
	var now := int(clock_usec.call())
	var restart: bool = (
		_viewport == null or viewport != _viewport.get_ref() or flight_id != _flight_id
		or target != _target or output != _output or not is_same(reconstruction, _reconstruction)
	)
	if _pacing.changed(viewport, now, restart) or restart:
		stop(viewport)
		_bind(viewport, flight_id, target)
		var reason := _configure(viewport)
		if not reason.is_empty():
			_park(viewport, reason)
			return
		_begin(viewport, now)
	elif _prepared:
		_prepared = false
		if not _owns_write(viewport):
			_written = -1.0
			_park(viewport, "viewport_owner_changed")
			return
		_begin(viewport, now)
	if _parked:
		return
	if (
		viewport.scaling_3d_mode != Viewport.SCALING_3D_MODE_BILINEAR
		or not is_equal_approx(viewport.scaling_3d_scale, _scales[_level])
	):
		_written = -1.0
		_park(viewport, "viewport_owner_changed")
		return
	var notifications := _history_count(viewport)
	if notifications != _history_notifications:
		_history_notifications = notifications
		_checking_relief = false
		if (_rejected_floor > 0 or _view_retry_used) and _changed_view(viewport):
			_rejected_floor = 0
			_view_retry_used = false
			_clear_rejection_hint(viewport)
		if _view_exhausted():
			if not _transition.is_empty():
				_sample(viewport, now)
			return
		_retry_mean_usec = 0.0
		_affordable_until.clear()
		_reset_window()
		_summary = {}
		if _trial_from >= 0:
			var from := _trial_from
			if _level < from:
				_lower_after = now + _RECOVERY_RETRY_USEC
			_trial_from = -1
			_apply(viewport, from, now, "workload_changed")
		else:
			_settle_until = now + _SETTLE_USEC
			_deadline = _settle_until + _COVERAGE_USEC
			_publish(viewport, "observing", "workload_changed")
		return
	if not _view_exhausted() or not _transition.is_empty():
		_sample(viewport, now)


func stop(_current_viewport: Viewport) -> void:
	var viewport := _viewport.get_ref() as Viewport if _viewport != null else null
	if not _transition.is_empty():
		_last_transition = _transition
	if is_instance_valid(viewport):
		if _owns_write(viewport):
			viewport.scaling_3d_scale = _scales[-1]
		if is_same(viewport.get_meta(STATUS_META, {}), _status):
			viewport.remove_meta(STATUS_META)
	_viewport = null
	_reconstruction = null
	_status = {}
	_summary = {}
	_gaps = 0
	_lower_after = 0
	_rejected_floor = 0
	_rejection = {}
	_view_retry_used = false
	_retry_mean_usec = 0.0
	_affordable_until.clear()
	_scales.clear()
	_upper_steps = false
	_prepared = false
	_checking_relief = false
	_transition = {}
	_retry_native_after = 0
	_awaiting_scaled_draw = false
	_written = -1.0
	_parked = false
	_trial_from = -1
	_last_draw = -1
	_last_usec = -1
	_reset_window()


func _history_count(viewport: Viewport) -> int:
	if not viewport.has_meta(Reconstruction.HISTORY_RESET_META):
		return 0
	var history: Dictionary = viewport.get_meta(Reconstruction.HISTORY_RESET_META)
	return int(history.get("notifications", 0))


func _changed_view(viewport: Viewport) -> bool:
	# Zoom and automatic flyby updates break a comparison but do not justify a retry.
	var history: Dictionary = viewport.get_meta(Reconstruction.HISTORY_RESET_META, {})
	return history.get("last_reason", "") in [
		"camera_view_changed", "camera_fpv_mount_changed", "camera_chase_style_changed",
		"camera_flight_reset", "camera_target_teleport", "ground_camera_cut",
	]


func _view_exhausted() -> bool:
	return _view_retry_used and _rejected_floor == _scales.size() - 1


func _clear_rejection_hint(viewport: Viewport) -> void:
	if not _rejection.is_empty() and is_same(viewport.get_meta(Policy.LAST_STATUS_META, {}), _rejection):
		viewport.remove_meta(Policy.LAST_STATUS_META)
	_rejection = {}


func _configure(viewport: Viewport) -> String:
	if (
		not _reconstruction is Dictionary or _reconstruction.get("provider") != "native"
		or viewport.scaling_3d_mode != Viewport.SCALING_3D_MODE_BILINEAR
	):
		return "native_bilinear_required"
	var reason := Policy.pacing_reason(_target, _pacing.cap, _pacing.vsync, _pacing.refresh)
	if not reason.is_empty():
		return reason
	var ceiling := float(_reconstruction.get("scale", 0.0))
	if not is_equal_approx(viewport.scaling_3d_scale, ceiling):
		return "viewport_owner_changed"
	# If a limiter hides the required headroom, keep the original ladder.
	# In particular a capped recovery needs evidence at the exact next size.
	var headroom_fps := _target / _HEADROOM_RATIO
	_upper_steps = ceiling == 1.0 and (_pacing.cap == 0 or _pacing.cap > headroom_fps) \
		and (not _pacing.vsync or _pacing.refresh > headroom_fps)
	var previous_size := Vector2i.ZERO
	for scale: float in [MIN_SCALE_PERCENT / 100.0, 0.75, 0.85, 0.92, ceiling]:
		if scale > ceiling or (scale == 0.92 and not _upper_steps):
			continue
		var size := Vector2i(Vector2(_output) * scale)
		if size != previous_size and size.x > 0 and size.y > 0:
			_scales.append(scale)
			previous_size = size
	# If the ceiling shares the same input pixels as the preceding rung, retain the player's value.
	if not _scales.is_empty():
		_scales[-1] = ceiling
	if _scales.size() < 2:
		return "no_legal_scale_range"
	return ""


func _starts_scaled() -> bool:
	return _upper_steps and not _pacing.vsync and _scales[-2] == 0.92


func _begin(viewport: Viewport, now: int) -> void:
	_history_notifications = _history_count(viewport)
	_level = _scales.size() - 1
	_last_draw = int(draw_count.call())
	_last_usec = now
	# Move the first scaled draw to entry. With VSync, even a faster display
	# can lock to a multiple of its refresh interval and hide spare capacity.
	if _starts_scaled():
		_apply(viewport, _level - 1, now, "warming")
		_awaiting_scaled_draw = true
		return
	_recover_after = now + _RECOVERY_DWELL_USEC
	_settle_until = now + _SETTLE_USEC
	_deadline = _settle_until + _COVERAGE_USEC
	_publish(viewport, "observing", "warming")


## Only the diagnostics reader requests a fresh receipt. Normal status is event-based.
func last_draw_receipt() -> Dictionary:
	return {draw_count = _last_draw, observed_usec = _last_usec}


## Retain a single receipt across suspension without leaving live viewport status.
func last_transition_receipt() -> Dictionary:
	return _last_transition.duplicate()


func _sample(viewport: Viewport, now: int) -> void:
	var drawn := int(draw_count.call())
	var previous := _last_draw
	var interval := now - _last_usec
	if drawn != previous:
		if not _transition.is_empty() and not _transition.complete:
			_track_transition(now, interval, drawn == previous + 1)
		_last_draw = drawn
		_last_usec = now
	if _view_exhausted():
		# The final rollback still costs a draw even though decisions have stopped.
		if _transition.complete or now >= _deadline:
			if not _transition.complete:
				_transition.gap = true
			_publish(viewport, "fixed", "no_measured_gain")
		return
	# A trial must end even when no usable interval arrives. Gaps cannot renew it.
	if now >= _deadline:
		_checking_relief = false
		if not _transition.is_empty() and not _transition.complete:
			_transition.gap = true
			if _transition.native_boundary:
				_retry_native_after = now + _AFFORDABILITY_USEC
		_affordable_until.clear()
		_summary = _window_summary(0)
		_reset_window()
		_deadline = now + _COVERAGE_USEC
		if _trial_from >= 0:
			_rollback(viewport, now, "trial_timeout")
		else:
			_publish(viewport, "observing", "insufficient_coverage")
		return
	if drawn == previous:
		return
	if _awaiting_scaled_draw:
		# The first scaled draw may include setup. Start settling on delivery,
		# without extending the coverage deadline or dropping raw flight time.
		_awaiting_scaled_draw = false
		_settle_until = now + _SETTLE_USEC
		return
	if now < _settle_until or previous < 0:
		return
	if drawn != previous + 1 or interval <= 0:
		_checking_relief = false
		_gaps += 1
		_affordable_until.clear()
		_reset_window()
		if _trial_from >= 0:
			_summary = {}
			_rollback(viewport, now, "trial_interrupted")
		return
	var budget := 1_000_000.0 / _target
	_excess_usec += maxf(0.0, interval - budget)
	if interval > budget * _SLOW_RATIO:
		_late += 1
	# Filter the estimator only. Raw time still governs confidence and recovery.
	if interval < 1000 or interval > _interval_limit():
		_discarded += 1
		_discarded_usec += interval
	else:
		_intervals.append(interval)
		_sampled_usec += interval
	# Keep the longer test when adding pixels. For a reduction, compare
	# nearby windows before camera motion changes the cost of the scene.
	var length := 2 if _trial_from >= 0 and _level > _trial_from else 1
	if _intervals.size() - _confirm_count < length * _SAMPLE_COUNT \
			or _sampled_usec - _confirm_usec < length * _SAMPLE_USEC:
		return
	_intervals.sort()
	var p75 := _intervals[ceili(_intervals.size() * 0.75) - 1]
	if _confirm_count == 0 and _needs_confirmation(p75):
		# Keep the original deadline, transition and samples. Sorting the
		# combined draws gives one nearest-rank p75, even at different rates.
		_confirm_count = _intervals.size()
		_confirm_usec = _sampled_usec
		_confirm_p75 = p75
		return
	_summary = _window_summary(p75)
	if _confirm_count > 0:
		var first := float(_confirm_usec) / _confirm_count
		var second := float(_sampled_usec - _confirm_usec) / (_intervals.size() - _confirm_count)
		_summary.confirmation = {first_count = _confirm_count, first_p75_usec = _confirm_p75,
			first_mean_usec = first, second_mean_usec = second}
		# A further drop as large as the required gain, without resizing,
		# can be workload relief hidden by the pooled percentile.
		if _discarded > 0 or second <= first * _GAIN_RATIO:
			_rollback(viewport, now, "trial_interrupted")
			return
	_clear_samples()
	_deadline = now + _COVERAGE_USEC
	_decide(viewport, now, p75, budget)


func _needs_confirmation(p75: int) -> bool:
	if _trial_from < 0 or _scales[_trial_from] != 0.75 or _scales[_level] != 0.67 \
			or _pacing.cap > 0 or _pacing.vsync or _discarded > 0 or _summary.discarded > 0 \
			or _transition.is_empty() or not _transition.complete or _transition.gap \
			or _transition.worst_usec > _LONG_TRANSITION_USEC:
		return false
	# Both metrics must already show more than half the required gain.
	# Clear failures and proven gains still resolve in one window.
	var mean_ratio := float(_sampled_usec) / _intervals.size() / _trial_mean_usec
	var p75_ratio := p75 / _trial_reference_usec
	var weaker := maxf(mean_ratio, p75_ratio)
	return weaker > _GAIN_RATIO and weaker < (1.0 + _GAIN_RATIO) * 0.5


func _interval_limit() -> float:
	return maxf(100_000.0, 4_000_000.0 / _target)


## Include delayed stalls and gaps in the transition record even though the
## settled comparison deliberately excludes setup. Only optional climbs wait.
func _track_transition(now: int, interval: int, contiguous: bool) -> void:
	_transition.draws += 1
	_transition.worst_usec = maxi(_transition.worst_usec, interval)
	_transition.excess_usec += maxf(0.0, interval - 1_000_000.0 / _target)
	if not contiguous:
		_transition.gap = true
	if _transition.native_boundary and (not contiguous or interval > _LONG_TRANSITION_USEC):
		_retry_native_after = now + _AFFORDABILITY_USEC
	if now >= _settle_until:
		_transition.complete = true


func _window_summary(p75: int) -> Dictionary:
	var elapsed := _sampled_usec + _discarded_usec
	var count := _intervals.size() + _discarded
	var result := {version = 2, accepted = _intervals.size(), accepted_usec = _sampled_usec,
		discarded = _discarded, discarded_usec = _discarded_usec, elapsed_usec = elapsed,
		draw_gaps = _gaps, scale = _scales[_level]}
	if elapsed > 0:
		result.draw_fps = count * 1_000_000.0 / elapsed
		result.mean_usec = float(elapsed) / count
		result.excess_ratio = _excess_usec / elapsed
	# Shadow signal only. More than 10% late is equivalent to nearest-rank
	# raw p90 over the threshold. A lone outlier cannot qualify a short window.
	var pressure := count >= 8 and elapsed >= _SAMPLE_USEC and _late >= 2 \
		and 10 * _late > count and _excess_usec > _MAX_LOST_SHARE * elapsed
	_tail_windows = _tail_windows + 1 if pressure else 0
	result.late = _late
	result.recurring_pressure = _tail_windows >= 2
	result.chronic_overload = pressure and _intervals.is_empty() and _late == count
	if p75 > 0:
		result.p75_usec = p75
	if _trial_from >= 0:
		result.trial_from = _scales[_trial_from]
		if _trial_from > _level:
			result.reference_usec = _trial_reference_usec
			result.reference_mean_usec = _trial_mean_usec
	return result


func _decide(viewport: Viewport, now: int, p75: float, budget: float) -> void:
	var reliable: bool = _summary.discarded_usec <= _summary.elapsed_usec * _MAX_LOST_SHARE
	var on_target: bool = reliable and _summary.mean_usec <= budget * _SLOW_RATIO \
		and _summary.excess_ratio <= _MAX_LOST_SHARE and p75 <= budget * _SLOW_RATIO
	if _trial_from >= 0:
		# At 75 -> 67, a paced CPU control showed a 46% drop without
		# pixel benefit. Check the old size once if the switch was cheap.
		# A second convincing gain under renewed pressure gets to stand.
		var relief := 0.60 if _scales[_trial_from] == 0.75 and _scales[_level] == 0.67 else 0.50
		var recheck: bool = not _checking_relief and _transition.complete and not _transition.gap \
			and _transition.worst_usec <= _LONG_TRANSITION_USEC
		_checking_relief = false
		if recheck and _level < _trial_from and on_target and _summary.mean_usec < budget * _HEADROOM_RATIO \
				and p75 < budget * _HEADROOM_RATIO and _summary.mean_usec < _trial_mean_usec * relief \
				and p75 < _trial_reference_usec * relief:
			_checking_relief = true
			_rollback(viewport, now, "workload_relief")
			return
		if _level < _trial_from and not reliable:
			_rollback(viewport, now, "trial_interrupted")
			return
		if _level < _trial_from and (p75 > _trial_reference_usec * _GAIN_RATIO \
				or _summary.mean_usec > _trial_mean_usec * _GAIN_RATIO):
			_rollback(viewport, now, "no_measured_gain")
			return
		if _level > _trial_from and not on_target:
			_rollback(viewport, now, "recovery_no_headroom")
			return
		_trial_from = -1
		_clear_rejection_hint(viewport)
		_publish(viewport, "observing", "trial_kept")
		return
	if on_target:
		_affordable_until[_level] = now + _AFFORDABILITY_USEC
	# A limiter can hide headroom. Require prior successful delivery at the next
	# level in this same session and display configuration before probing it.
	var paced := _pacing.cap == _target or (_pacing.vsync and ceili(_pacing.refresh) == _target)
	var can_probe := paced and int(_affordable_until.get(_level + 1, 0)) >= now
	# Cooldown alone would repeat the same failed trial throughout a long flight.
	var retry_ready: bool = _retry_mean_usec == 0.0 or _summary.mean_usec <= _retry_mean_usec * _GAIN_RATIO
	var slow: bool = reliable and p75 > budget * _SLOW_RATIO and _summary.mean_usec > budget * _SLOW_RATIO
	if not slow:
		_checking_relief = false
	_slow_windows = _slow_windows + 1 if slow else 0
	_fast_windows = _fast_windows + 1 if retry_ready and on_target and (p75 < budget * _HEADROOM_RATIO or can_probe) else 0
	# A continuous pilot view can cross from trees into clear sky without a cut.
	# Allow one fresh comparison after sustained headroom and renewed pressure.
	if _rejected_floor > 0 and not _view_retry_used and _level == _scales.size() - 1 and _fast_windows >= _RECOVERY_WINDOWS:
		_rejected_floor = 0
		_view_retry_used = true
		_clear_rejection_hint(viewport)
	var upper := _upper_steps and _scales[_level] >= 0.85
	var recovery_windows := _UPPER_RECOVERY_WINDOWS if upper else _RECOVERY_WINDOWS
	if _slow_windows >= 2 and _level > _rejected_floor and now >= _lower_after:
		_trial_from = _level
		_trial_reference_usec = p75
		_trial_mean_usec = _summary.mean_usec
		var next := _level - 1
		# Preserve the old reduction for misses beyond the usual tolerance.
		# A smaller step might fail the gain test and block a useful reduction.
		if _scales[_level] == 1.0 and next > _rejected_floor and _scales[next] == 0.92:
			next -= 1
		_apply(viewport, next, now, "testing_lower_scale")
	elif _fast_windows >= recovery_windows and _level < _scales.size() - 1 and now >= _recover_after \
			and (_scales[_level + 1] != 1.0 or now >= _retry_native_after):
		_trial_from = _level
		_trial_mean_usec = _summary.mean_usec
		_apply(viewport, _level + 1, now, "testing_higher_scale")
	else:
		var holding := "holding" if reliable else "insufficient_coverage"
		_publish(viewport, "observing", "scale_floor" if _level == 0 and _slow_windows >= 2 else holding)


func _rollback(viewport: Viewport, now: int, reason: String) -> void:
	var from := _trial_from
	var reduction := _level < from
	_trial_from = -1
	_affordable_until.clear()
	# A failed second reduction must leave the previous step free to recover.
	if reason == "no_measured_gain":
		_rejected_floor = from
	_apply(viewport, from, now, reason)
	if reduction:
		_lower_after = now + _RECOVERY_RETRY_USEC
	else:
		_recover_after = now + _RECOVERY_RETRY_USEC
		_retry_mean_usec = _trial_mean_usec


func _apply(viewport: Viewport, level: int, now: int, reason: String) -> void:
	var previous_scale := _scales[_level]
	_level = level
	_retry_mean_usec = 0.0
	viewport.scaling_3d_scale = _scales[level]
	_written = _scales[level]
	var lowering := _trial_from > level
	_settle_until = now + (_LOWER_SETTLE_USEC if lowering else _SETTLE_USEC)
	_deadline = _settle_until + (_LOWER_COVERAGE_USEC if lowering else _COVERAGE_USEC)
	var upper := _upper_steps and _scales[level] >= 0.85
	_recover_after = now + (_UPPER_DWELL_USEC if upper else _RECOVERY_DWELL_USEC)
	_reset_window()
	_publish(viewport, "fixed" if _view_exhausted() else "observing", reason)
	_transition = {} if reason == "warming" else {
		session_id = _flight_id, from_scale = previous_scale, to_scale = _written, requested_usec = now,
		native_boundary = previous_scale == 1.0 or _written == 1.0,
		draws = 0, worst_usec = 0, excess_usec = 0.0, gap = false, complete = false}


func _clear_samples() -> void:
	_intervals.clear()
	_sampled_usec = 0
	_confirm_count = 0
	_confirm_usec = 0
	_confirm_p75 = 0
	_discarded = 0
	_discarded_usec = 0
	_excess_usec = 0.0
	_late = 0


func _reset_window() -> void:
	_clear_samples()
	_tail_windows = 0
	_slow_windows = 0
	_fast_windows = 0


func _owns_write(viewport: Viewport) -> bool:
	return (
		_written >= 0.0 and is_same(viewport.get_meta(Reconstruction.POLICY_META, {}), _reconstruction)
		and viewport.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR
		and is_equal_approx(viewport.scaling_3d_scale, _written)
	)


func _park(viewport: Viewport, reason: String) -> void:
	_parked = true
	_publish(viewport, "fixed", reason)


func _publish(viewport: Viewport, state: String, reason: String) -> void:
	var value := {state = state, reason = reason, target_fps = _target, ladder_version = 2 if _upper_steps else 1,
		source = "rendered_frame_interval", session_id = _flight_id, observed_usec = int(clock_usec.call()),
		draw_count = _last_draw, output_size = [_output.x, _output.y], cap = _pacing.cap,
		vsync = _pacing.vsync, refresh_hz = _pacing.refresh, configured_scale = viewport.scaling_3d_scale,
		saved_ceiling = _reconstruction.get("scale", 0.0) if _reconstruction is Dictionary else 0.0}
	if not _summary.is_empty():
		value.window = _summary
	if not _transition.is_empty():
		value.transition = _transition
		_last_transition = _transition
		_transition = {}
	if _retry_native_after > value.observed_usec:
		value.retry_native_after_usec = _retry_native_after
	_status = value
	viewport.set_meta(STATUS_META, value)
	var keep_hint := reason in ["no_measured_gain", "trial_timeout", "trial_interrupted"]
	if keep_hint:
		_rejection = value
	if state == "fixed" or keep_hint:
		viewport.set_meta(Policy.LAST_STATUS_META, value)
	elif reason == "warming" and viewport.has_meta(Policy.LAST_STATUS_META):
		viewport.remove_meta(Policy.LAST_STATUS_META)
