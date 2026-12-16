extends SceneTree

const Policy := preload("res://render/flight_resolution_policy.gd")
const DynamicResolution := preload("res://render/flight_dynamic_resolution.gd")
const FULL := Vector2i(1920, 1080)
const LOWER := Vector2i(1632, 918)
var failures := 0


func _initialize() -> void:
	_test_observations()
	_test_followup_pressure()
	var policy := Policy.new([LOWER, FULL], 60, 0)
	var request := _feed(policy, 1, 363, 1, FULL, 18_000.0)
	_check(request == 0 and policy.level == 1, "sustained pressure proposes one rung without confirming it")
	_check(policy.observe(_sample(364, 1, FULL, 18_000.0), 364 * 16_667) == -1 and policy.pending_level == 0,
		"an old-generation frame cannot confirm a scale change")
	policy.observe(_sample(365, 2, LOWER, 9_000.0), 365 * 16_667)
	_check(policy.level == 0 and policy.pending_level == -1, "completed work with actual extent confirms the downstep")
	request = _feed(policy, 366, 969, 2, LOWER, 9_000.0)
	_check(request == 1 and policy.level == 0, "sustained headroom proposes recovery after dwell")
	policy.observe(_sample(970, 3, FULL, 9_000.0), 970 * 16_667)
	_check(policy.level == 1 and not policy.retired, "the observed full-size frame confirms recovery to the ceiling")

	var idle := Policy.new([LOWER, FULL], 60, 0)
	_check(_feed(idle, 1, 500, 1, FULL, 6_000.0) == -1 and idle.level == 1, "headroom leaves an existing ceiling intact")
	var cpu_limited := Policy.new([LOWER, FULL], 60, 0)
	for frame: int in range(1, 500):
		var sample := _sample(frame, 1, FULL, 18_000.0)
		sample.recorded_usec = frame * 40_000
		cpu_limited.observe(sample, sample.recorded_usec)
	_check(cpu_limited.pending_level == -1 and cpu_limited.level == 1, "long CPU or pacing intervals suppress reduction")
	var timed_out := Policy.new([LOWER, FULL], 60, 0)
	_feed(timed_out, 1, 363, 1, FULL, 18_000.0)
	timed_out.observe({}, 363 * 16_667 + Policy.APPLY_TIMEOUT_USEC)
	_check(timed_out.retired and timed_out.reason == "apply_timeout", "the deadline retires a missing callback")
	timed_out.observe(_sample(430, 2, LOWER, 9_000.0), 430 * 16_667)
	_check(timed_out.level == 1, "a late receipt cannot revive a retired request")
	var duplicate := Policy.new([LOWER, FULL], 60, 0)
	duplicate.observe(_sample(1, 1, FULL, 18_000.0), 16_667)
	var rewritten := _sample(1, 1, FULL, 18_000.0)
	rewritten.recorded_usec = 150_000
	duplicate.observe(rewritten, 150_000)
	_check(duplicate.retired and duplicate.reason == "gpu_feedback_expired", "duplicate polls cannot refresh completed work")
	var wrong_size := Policy.new([LOWER, FULL], 60, 0)
	_feed(wrong_size, 1, 363, 1, FULL, 18_000.0)
	wrong_size.observe(_sample(364, 2, FULL, 18_000.0), 364 * 16_667)
	_check(wrong_size.retired and wrong_size.reason == "apply_unverified", "a new generation with the wrong dimensions retires")
	if DisplayServer.get_name() == "headless":
		_check(not DynamicResolution.supports(root), "the headless renderer stays fixed")
	_check(DynamicResolution._minimum_scale(FULL) == 0.75, "1080p preserves the exact 75 percent rung")
	for output: Vector2i in [Vector2i(1366, 768), Vector2i(1365, 767)]:
		var minimum_scale := DynamicResolution._minimum_scale(output)
		var size := Vector2i(Vector2(output) * minimum_scale)
		_check(minimum_scale < 0.85 and size.x >= ceili(output.x * 0.75) and size.y >= ceili(output.y * 0.75),
			"%s retains a lower rung covering at least 75 percent of both axes" % output)
	print("Flight resolution policy: %d failed" % failures)
	quit(failures)


func _test_followup_pressure() -> void:
	var floor_size := Vector2i(1440, 810)
	var policy := Policy.new([floor_size, LOWER, FULL], 60, 0)
	_check(_feed(policy, 1, 363, 1, FULL, 18_000) == 1, "first reduction reserves GPU headroom")
	policy.observe(_sample(364, 2, LOWER, 15_800), 364 * 16_667)
	_check(_feed(policy, 365, 850, 2, LOWER, 15_800) == -1 and policy.level == 1,
		"steady on-budget delivery at 85 percent preserves detail")
	if policy.pending_level >= 0:
		return
	_check(policy.window.high_pairs > 0 and policy.window.over_budget_pairs == 0,
		"reserve pressure is distinct from a budget overrun")
	_check(_feed(policy, 851, 971, 2, LOWER, 18_000) == -1,
		"one qualifying window cannot combine with old reserve pressure")
	_check(_feed(policy, 972, 1334, 2, LOWER, 18_000) == 0,
		"persistent GPU overruns at the intermediate level still reach the floor")
	for interval: int in [18_000, 22_000]:
		var paired := Policy.new([floor_size, LOWER, FULL], 60, 0)
		_feed(paired, 1, 363, 1, FULL, 18_000)
		for frame in range(364, 850):
			var sample := _sample(frame, 2, LOWER, 15_800)
			sample.recorded_usec = 363 * 16_667 + (frame - 363) * interval
			if paired.observe(sample, sample.recorded_usec) >= 0:
				break
		_check(not paired.retired and paired.pending_level == (0 if interval == 18_000 else -1),
			"late submissions require matching GPU pressure at %d us" % interval)


func _test_observations() -> void:
	for delay: int in [0, 1, 2, 4]:
		var policy := Policy.new([LOWER, FULL], 30, 0)
		var sample := _sample(1, 1, FULL, 10_000)
		policy.observe(sample, sample.recorded_usec + delay * 33_333)
		_check(policy.retired == (delay == 4), "30 FPS delivery delay of %d frames" % delay)
	var boundary := Policy.new([LOWER, FULL], 60, 0)
	boundary.observe(_sample(1, 1, FULL, 10_000), 116_667)
	_check(not boundary.retired and boundary.last_observation(116_667).age_usec == 100_000,
		"feedback at the age limit is accepted")
	boundary.observe(_sample(2, 1, FULL, 10_000), 133_335)
	_check(boundary.retired and boundary.reason == "stale_gpu_feedback"
		and boundary.last_observation(133_335).frame_id == 1, "expired feedback preserves the last accepted ID")
	var skipped := Policy.new([LOWER, FULL], 60, 0)
	_feed(skipped, 1, 30, 1, FULL, 18_000)
	_feed(skipped, 32, 152, 1, FULL, 18_000)
	var receipt := skipped.last_observation(152 * 16_667)
	_check(receipt.gaps == 1 and receipt.frame_id == 152 and skipped.window.samples == 121
		and skipped.window.high_pairs == 120, "skipped work starts a fresh window and counts only paired samples")
	_check(Policy.pacing_reason(60, 30, false, 120.0) == "target_exceeds_frame_cap"
		and Policy.pacing_reason(60, 0, true, 59.94).is_empty()
		and Policy.pacing_reason(90, 0, true, 60.0) == "target_exceeds_refresh_rate"
		and Policy.pacing_reason(90, 0, false, 60.0).is_empty()
		and Policy.pacing_reason(90, 0, true, -1.0).is_empty(), "only active, known constraints block the target")


func _sample(frame: int, generation: int, extent: Vector2i, usec: float) -> Dictionary:
	return {frame_id = frame, generation = generation, recorded_usec = frame * 16_667,
		input_size = extent, gpu_usec = usec}


func _feed(policy: RefCounted, first: int, last: int, generation: int, extent: Vector2i, usec: float) -> int:
	for frame: int in range(first, last + 1):
		var next: int = policy.observe(_sample(frame, generation, extent, usec), frame * 16_667)
		if next >= 0:
			return next
	return -1


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)
