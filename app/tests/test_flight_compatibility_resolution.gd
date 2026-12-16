extends SceneTree

const Controller := preload("res://render/flight_compatibility_resolution.gd")
const Reconstruction := preload("res://render/reconstruction.gd")

var _view: SubViewport
var _controller: RefCounted
var _config := {dynamic_resolution_fps = 30, render_scale = 75}
var _time_usec := 0
var _draws := 0
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(1920, 1080)
	root.add_child(_view)

	_start(0.75)
	_frames(85, 40_000) # Initial settle and fewer than two slow windows.
	_check("one slow window leaves the saved scale alone", _at(0.75))
	_frames(30, 40_000)
	_check("sustained slow rendered frames try the measured 67 percent rung",
		_at(0.67) and _reason() == "testing_lower_scale")
	_frames(44, 32_000)
	_check("a pacing gain keeps the lower rung without changing the saved setting",
		_at(0.67) and _config.render_scale == 75)
	_check("status separately identifies rendered-frame timing", _view.get_meta(Controller.STATUS_META).source == "rendered_frame_interval")
	_frames(550, 20_000)
	_check("sustained headroom tries the higher rung", _at(0.75) and _reason() == "testing_higher_scale")
	_frames(170, 26_000)
	_check("the higher rung stays when it meets the target", _at(0.75))
	_controller.stop(_view)

	_start(0.75)
	_frames(115, 40_000)
	_check("the comparison starts at the lower rung", _at(0.67))
	_frames(180, 39_000)
	_check("a lower scale with no meaningful gain restores the previous rung",
		_at(0.75) and _reason() == "holding" and _view.has_meta(Controller.Policy.LAST_STATUS_META))
	_frames(800, 42_000)
	_check("a rejected reduction stays blocked under steady pressure", _at(0.75) and _reason() == "holding")
	_frames(400, 20_000)
	_until_reason("testing_lower_scale", 110, 40_000)
	_until_reason("no_measured_gain", 60, 40_000)
	_frames(1600, 20_000)
	_frames(900, 40_000)
	_check("one continuous view gets only one retry after clean headroom",
		_at(0.75) and _view.get_meta(Controller.STATUS_META).state == "fixed")
	var rollback: Dictionary = _view.get_meta(Controller.STATUS_META).transition
	_check("the final rollback still reports its cost",
		rollback.complete and rollback.from_scale == 0.67 and rollback.to_scale == 0.75)
	_controller.stop(_view)

	_start(0.75)
	_frames(250, 40_000, 0)
	_frames(250, 40_000, 2)
	_frames(250, 300_000)
	_check("process-only ticks, draw gaps and long stalls do not cause a reduction", _at(0.75))
	_frames(115, 40_000)
	_check("normal draw intervals are sampled after gaps", _at(0.67))
	_controller.tick(_view, 1, false, _config)
	_check("suspending restores the saved scale and clears status",
		_at(0.75) and not _view.has_meta(Controller.STATUS_META))
	_frames(115, 40_000)
	_check("resuming starts a fresh comparison", _at(0.67))
	_config.dynamic_resolution_fps = 0
	_frames(1, 40_000)
	_check("turning dynamic resolution off restores the saved scale", _at(0.75))
	_controller.stop(_view)

	_start(0.75)
	_frames(115, 40_000)
	_view.size = Vector2i(1367, 769)
	_frames(1, 40_000)
	_check("resizing restores the ceiling before making new decisions", _at(0.75) and _reason() == "warming")
	_frames(115, 40_000)
	_view.set_meta(Reconstruction.POLICY_META, {provider = "native", scale = 0.85})
	_view.scaling_3d_scale = 0.85
	_controller.stop(_view)
	_check("another reconstruction owner keeps its value on stop", _at(0.85))

	_start(0.67)
	_frames(250, 42_000)
	_check("a saved scale at the floor stays fixed", _at(0.67) and _reason() == "no_legal_scale_range")
	_controller.stop(_view)
	_test_recovery()
	_test_coverage()
	_test_pacing()
	_test_changing_load()
	_test_marginal_reduction()
	_test_rejected_level()
	_test_full_resolution()
	_test_prepared_entry()
	_test_transition_tails()
	_view.queue_free()
	print("%d checks, %d failed" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _lower() -> void:
	_start(0.75)
	_frames(115, 40_000)
	_frames(44, 32_000)
	_check("fixture kept a lower trial", _at(0.67) and _reason() == "trial_kept")


func _test_recovery() -> void:
	for tail: int in [120_000, 200_000]:
		for late in [14, 15, 16]:
			_lower()
			var changed := false
			for i in 600:
				_frames(1, tail if (i * late) % 60 < late else 20_000)
				changed = changed or not _at(0.67)
			_check("no false recovery at %d us with %d late frames" % [tail, late], not changed)
			var window: Dictionary = _view.get_meta(Controller.STATUS_META).get("window", {})
			_check("unfiltered evidence retains stalls", window.get("excess_ratio", 0.0) > 0.35
				and window.get("draw_fps", 60) < 25 and (window.get("discarded", 0) > 0) == (tail == 200_000))
			_frames(750, 20_000)
			_check("clean headroom still recovers", _at(0.75))
			_controller.stop(_view)
	_lower()
	_frames(570, 20_000)
	_check("recovery trial in progress", _at(0.75) and _reason() == "testing_higher_scale")
	for i in 160:
		_frames(1, 120_000 if i % 4 == 3 else 20_000)
	_check("a misleading p75 cannot keep a recovery trial", _at(0.67))
	_frames(2000, 20_000)
	_check("cooldown alone cannot repeat a failed recovery", _at(0.67))
	_frames(1000, 16_000)
	_check("a lighter workload permits a new trial", _at(0.75))
	_controller.stop(_view)
	_lower()
	_frames(350, 20_000)
	_frames(1, 20_000, 2)
	_frames(230, 20_000)
	_check("a draw gap clears partial fast evidence", _at(0.67))
	_controller.stop(_view)


func _test_coverage() -> void:
	_start(0.75)
	_frames(115, 40_000)
	Reconstruction.request_history_reset(_view, "camera_view_changed")
	_frames(1, 20_000)
	_check("a camera cut cancels a lower trial", _at(0.75) and _reason() == "workload_changed")
	_frames(200, 40_000)
	_check("a cut during the trial also enforces cooldown", _at(0.75) and _reason() == "holding")
	_controller.stop(_view)
	_start(0.75)
	_frames(115, 40_000)
	_frames(12, 32_000)
	_frames(1, 200_000)
	_until_reason("trial_interrupted", 36, 32_000)
	_check("discarded time invalidates the trial without rejecting the level", _at(0.75))
	_until_reason("testing_lower_scale", 680, 40_000)
	_controller.stop(_view)
	_start(0.85)
	_frames(110, 45_000)
	_until_reason("no_measured_gain", 380, 40_000)
	_check("second reduction restores only the previous proven level", _at(0.75) and _reason() == "no_measured_gain")
	_check("partial rejection keeps observing for recovery", _view.get_meta(Controller.STATUS_META).state == "observing")
	_controller.stop(_view)
	_check("stop restores the saved ceiling after a failed second reduction", _at(0.85))
	_start(0.75)
	_frames(300, 200_000)
	_check("sustained discarded draws report insufficient coverage without descending",
		_at(0.75) and _reason() == "insufficient_coverage"
		and _view.get_meta(Controller.STATUS_META).window.chronic_overload)
	_controller.stop(_view)
	_start(0.75)
	_frames(60, 200_000, 0)
	_check("no draw progress is distinct from chronic overload",
		not _view.get_meta(Controller.STATUS_META).window.chronic_overload)
	_controller.stop(_view)
	_start(0.75)
	_frames(115, 40_000)
	_frames(70, 200_000, 0)
	_check("an unverified lower trial times out even without draws", _at(0.75) and _reason() == "trial_timeout")
	_check("Settings retains the timeout", _view.get_meta(Controller.Policy.LAST_STATUS_META, {}).get("reason") == "trial_timeout")
	_frames(300, 40_000)
	_check("no immediate repeat after a timeout", _at(0.75))
	_until_reason("testing_lower_scale", 300, 40_000)
	_check("fresh draws can retry an inconclusive trial after cooldown", _at(0.67))
	_controller.stop(_view)
	_lower()
	_frames(570, 20_000)
	_check("recovery trial in progress", _at(0.75) and _reason() == "testing_higher_scale")
	_frames(70, 200_000)
	_check("a recovery trial with no usable evidence rolls back", _at(0.67))
	_controller.stop(_view)
	_start(0.75)
	_frames(85, 40_000)
	_frames(1, 9_000_000)
	_frames(32, 40_000)
	_check("a long interruption invalidates earlier slow evidence", _at(0.75))
	_controller.stop(_view)


func _until_reason(reason: String, limit: int, period: int) -> void:
	for i in limit:
		_frames(1, period)
		if _reason() == reason:
			return
	_check("expected %s within %d draws at %d us, got %s" % [reason, limit, period, _reason()], false)


func _test_rejected_level() -> void:
	_start(0.75)
	_frames(115, 40_000)
	_until_reason("no_measured_gain", 60, 39_000)
	Reconstruction.request_history_reset(_view, "camera_chase_zoom")
	_frames(750, 40_000)
	_check("zoom alone cannot reopen a rejected level", _at(0.75) and _reason() == "holding")
	Reconstruction.request_history_reset(_view, "camera_view_changed")
	_frames(1, 40_000)
	_check("an explicit view switch clears the old failure and starts fresh",
		_reason() == "workload_changed" and not _view.has_meta(Controller.Policy.LAST_STATUS_META))
	_frames(82, 40_000)
	_check("a new view needs its own pressure evidence", _at(0.75))
	_until_reason("testing_lower_scale", 40, 40_000)
	_until_reason("trial_kept", 65, 32_000)
	_check("the new view can benefit from the rejected scale", _at(0.67))
	_controller.stop(_view)
	_start(0.75)
	_frames(115, 40_000)
	_until_reason("no_measured_gain", 60, 40_000)
	var foreign := {reason = "no_measured_gain"}
	_view.set_meta(Controller.Policy.LAST_STATUS_META, foreign)
	for i in 3:
		Reconstruction.request_history_reset(_view, "ground_camera_cut")
		_frames(135, 40_000)
	_check("consecutive ground camera cuts cannot bypass cooldown", _at(0.75) and _reason() == "holding")
	_check("a retry preserves another owner's hint", is_same(_view.get_meta(Controller.Policy.LAST_STATUS_META, {}), foreign))
	_until_reason("testing_lower_scale", 300, 40_000)
	_controller.stop(_view)
	_start(0.85)
	_frames(110, 45_000)
	_until_reason("no_measured_gain", 380, 40_000)
	_frames(760, 40_000)
	_check("a failed second reduction does not retry under constant pressure", _at(0.75))
	_until_reason("testing_higher_scale", 600, 20_000)
	_until_reason("trial_kept", 220, 26_000)
	_check("a rejected lower level cannot trap a lighter scene below the ceiling", _at(0.85))
	_check("recovery clears the stale failure hint", not _view.has_meta(Controller.Policy.LAST_STATUS_META))
	_controller.stop(_view)
	_start(0.75)
	_frames(115, 40_000)
	_until_reason("no_measured_gain", 60, 40_000)
	_view.scaling_3d_scale = 0.85
	Reconstruction.request_history_reset(_view, "camera_view_changed")
	_frames(800, 40_000)
	_check("a camera cut cannot reclaim another owner's scale", _at(0.85) and _reason() == "viewport_owner_changed")
	_controller.stop(_view)
	_start(0.67)
	_frames(1, 40_000)
	Reconstruction.request_history_reset(_view, "camera_view_changed")
	_frames(800, 40_000)
	_check("a camera change cannot override a fixed-only ladder", _at(0.67) and _reason() == "no_legal_scale_range")
	_controller.stop(_view)


func _test_pacing() -> void:
	var cap := Engine.max_fps
	_lower()
	Engine.max_fps = 20
	_frames(1, 40_000)
	_check("a lower frame cap immediately restores and blocks", _at(0.75) and _reason() == "target_exceeds_frame_cap")
	Engine.max_fps = 30
	_frames(1, 33_333)
	_check("raising the cap starts fresh evidence", _reason() == "warming")
	_frames(115, 40_000)
	_frames(800, 33_333)
	_check("a cap alone cannot authorize an unmeasured recovery", _at(0.67))
	_controller.stop(_view)
	for fps: int in [30, 60]:
		Engine.max_fps = fps
		_start(0.75)
		_config.dynamic_resolution_fps = fps
		var period := roundi(1_000_000.0 / fps)
		_frames(5 * fps, period)
		for i in 8 * fps:
			_frames(1, roundi(period * 1.25))
			if _at(0.67):
				break
		_check("previously affordable %d FPS scale steps down under pressure" % fps, _at(0.67))
		_frames(roundi(1.75 * fps), period)
		_check("measured gain settles before capped recovery", _at(0.67) and _reason() == "trial_kept")
		_frames(18 * fps, period)
		_check("%d FPS cap allows one verified recovery at target" % fps, _at(0.75))
		_controller.stop(_view)
	Engine.max_fps = 30
	_start(1.0)
	_frames(180, 34_500)
	_check("matching cap keeps the wider timing tolerance", _at(1.0))
	_until_reason("testing_lower_scale", 120, 41_000)
	_until_reason("trial_kept", 70, 33_333)
	_until_reason("testing_higher_scale", 400, 33_333)
	_check("capped recovery goes straight to the proven native size", _at(1.0))
	_controller.stop(_view)
	Engine.max_fps = 35
	_start(1.0)
	_frames(1, 29_000)
	_check("a nearby limiter cannot strand the player below native", _at(1.0))
	_controller.stop(_view)
	Engine.max_fps = cap


func _test_changing_load() -> void:
	_start(0.75)
	_config.dynamic_resolution_fps = 60
	_frames(125, 16_000)
	_frames(56, 18_800)
	_check("a one-second pulse cannot trigger a resize", _at(0.75))
	_frames(54, 18_800)
	_check("sustained overload starts a bounded comparison within 2.1 s", _at(0.67))
	_frames(90, 17_100)
	var window: Dictionary = _view.get_meta(Controller.STATUS_META).window
	_check("nearby one-second observations retain a useful reduction", _reason() == "trial_kept"
		and window.version == 2 and window.accepted >= 30 and window.accepted_usec >= 1_000_000
		and window.reference_mean_usec == 18_800 and window.mean_usec == 17_100)
	_frames(130, 20_500)
	_check("later scene pressure cannot invalidate an already verified step", _at(0.67))
	_controller.stop(_view)

	_start(0.75)
	_frames(115, 40_000)
	_frames(190, 8_000)
	_check("removing a CPU stall cannot earn an implausible gain", _at(0.75) and _reason() == "workload_relief")
	_frames(190, 40_000)
	_check("workload relief has a retry cooldown", _at(0.75) and _reason() == "holding")
	_controller.stop(_view)
	_start(0.75)
	_frames(115, 40_000)
	_frames(20, 32_000)
	_frames(1, 32_000, 2)
	_check("a gap during a lower comparison restores the proven level", _at(0.75) and _reason() == "trial_interrupted")
	_check("Settings retains the interruption", _view.get_meta(Controller.Policy.LAST_STATUS_META, {}).get("reason") == "trial_interrupted")
	_frames(400, 40_000)
	_check("an interrupted comparison cannot immediately repeat", _at(0.75))
	for i in 300:
		_frames(1, 40_000)
		if _at(0.67):
			break
	_check("persistent pressure after interruption permits another trial", _at(0.67) and _reason() == "testing_lower_scale")
	_controller.stop(_view)
	_start(0.75)
	_config.dynamic_resolution_fps = 60
	_frames(121, 33_400)
	_frames(98, 16_600)
	_check("crossing a pacing boundary can halve frame time without losing the gain",
		_at(0.67) and _reason() == "trial_kept")
	_controller.stop(_view)
	_start(0.75)
	for i in 600:
		_frames(1, 36_000 if i % 3 == 0 else 25_000)
	_check("one late frame per three with an on-budget mean cannot drive a reduction",
		_at(0.75) and _reason() == "holding")
	_controller.stop(_view)


func _borderline_trial() -> void:
	_start(0.75)
	_config.dynamic_resolution_fps = 60
	_until_reason("testing_lower_scale", 215, 20_000)
	_frames(25, 19_800) # 495 ms of settling
	# First window has 6% p75 gain and 4.28% mean gain.
	_frames(40, 18_800)
	_frames(13, 20_200)


func _test_marginal_reduction() -> void:
	_start(0.75)
	_config.dynamic_resolution_fps = 60
	_until_reason("testing_lower_scale", 215, 20_000)
	_frames(25, 19_800)
	_frames(53, 19_200)
	_check("two 4% gains get one more observation", _at(0.67) and _reason() == "testing_lower_scale")
	_frames(54, 18_600)
	_check("a pooled mean gain cannot override a weak pooled p75",
		_at(0.75) and _reason() == "no_measured_gain" and _view.get_meta(Controller.STATUS_META).window.p75_usec == 19_200)
	_controller.stop(_view)

	_borderline_trial()
	_check("borderline mean keeps collecting at the requested scale",
		_at(0.67) and _reason() == "testing_lower_scale")
	_frames(54, 18_600)
	var result: Dictionary = _view.get_meta(Controller.STATUS_META)
	_check("one resize, pooled rank and raw mean against the original reference",
		_at(0.67) and _reason() == "trial_kept" and result.window.accepted == 107
		and result.window.p75_usec == 18_800 and result.window.elapsed_usec == 2_019_000
		and result.window.confirmation.first_count == 53 and result.window.confirmation.first_p75_usec == 18_800
		and result.window.reference_mean_usec == 20_000 and result.transition.complete)
	_controller.stop(_view)

	_borderline_trial()
	_frames(52, 19_400)
	_check("a second marginal window cannot renew the comparison",
		_at(0.75) and _reason() == "no_measured_gain")
	_controller.stop(_view)

	_borderline_trial()
	_frames(130, 8_000)
	_check("sudden unrelated relief cannot rescue a near miss", _at(0.75) and _reason() == "trial_interrupted")
	_controller.stop(_view)

	_borderline_trial()
	_frames(1, 101_000)
	_frames(54, 18_600)
	_check("discarded time cannot be diluted by the first window",
		_at(0.75) and _reason() == "trial_interrupted")
	_controller.stop(_view)

	_borderline_trial()
	Reconstruction.request_history_reset(_view, "camera_view_changed")
	_frames(1, 18_000)
	_check("a cut cancels both windows", _at(0.75) and _reason() == "workload_changed")
	_controller.stop(_view)

	_borderline_trial()
	_controller.tick(_view, 1, false, _config)
	_frames(1, 18_000)
	_check("pause restores the ceiling and drops the confirmation", _at(0.75) and _reason() == "warming")
	_controller.stop(_view)

	_borderline_trial()
	_frames(1, 19_000, 2)
	_check("a draw gap cancels confirmation", _at(0.75) and _reason() == "trial_interrupted")
	_controller.stop(_view)

	_borderline_trial()
	_frames(1, 4_100_000, 0)
	_check("confirmation cannot extend the original deadline", _at(0.75) and _reason() == "trial_timeout")
	_controller.stop(_view)

	var cap := Engine.max_fps
	_borderline_trial()
	Engine.max_fps = 60
	_frames(1, 18_000)
	_check("a new cap starts clean observations", _at(0.75) and _reason() == "warming")
	_controller.stop(_view)
	_borderline_trial()
	_check("capped pacing keeps the single-window decision", _at(0.75) and _reason() == "no_measured_gain")
	_controller.stop(_view)
	Engine.max_fps = cap


func _test_full_resolution() -> void:
	_start(1.0)
	_frames(1, 32_000)
	_check("an uncapped native ceiling starts one step below full size", _at(0.92))
	_frames(1, 1_400_000)
	_frames(115, 20_000)
	_check("the first scaled draw does not consume settling time", _reason() == "warming")
	_frames(200, 32_000)
	_check("a useful intermediate size holds near budget", _at(0.92))
	_until_reason("testing_higher_scale", 260, 20_000)
	_check("clean headroom above 85 percent can return to native", _at(1.0))
	_until_reason("recovery_no_headroom", 135, 40_000)
	_frames(850, 16_000)
	_check("a failed full-size probe still observes the long retry delay", _at(0.92))
	_until_reason("testing_higher_scale", 880, 16_000)
	_until_reason("trial_kept", 230, 20_000)
	_check("a verified recovery reaches exactly 100 percent", _at(1.0) and _config.render_scale == 100)
	_controller.stop(_view)

	_start(1.0)
	_until_reason("testing_higher_scale", 340, 20_000)
	_until_reason("trial_kept", 230, 20_000)
	_until_reason("testing_lower_scale", 130, 38_000)
	_check("a mixed workload still tests a meaningful reduction", _at(0.85))
	_until_reason("no_measured_gain", 65, 37_000)
	_check("a failed direct drop restores full size", _at(1.0))
	_controller.stop(_view)

	_start(1.0)
	_until_reason("testing_higher_scale", 340, 20_000)
	_until_reason("trial_kept", 230, 20_000)
	_until_reason("testing_lower_scale", 130, 46_000)
	_check("large overruns retain the direct drop to 85 percent", _at(0.85))
	_until_reason("trial_kept", 60, 32_000)
	_until_reason("testing_higher_scale", 280, 20_000)
	_check("recovery probes 92 percent before full size", _at(0.92))
	_until_reason("trial_kept", 230, 20_000)
	_until_reason("testing_higher_scale", 230, 20_000)
	_check("a light scene can climb both upper steps", _at(1.0))
	_controller.stop(_view)

	_start(1.0)
	_frames(160, 32_000)
	_controller.stop(_view)
	_check("suspension restores the saved native ceiling", _at(1.0))

	_start(1.0)
	_frames(1, 20_000)
	_frames(1, 12_000_000, 0)
	_check("a missing first draw still expires", _reason() == "insufficient_coverage")
	_controller.stop(_view)

	_start(0.85)
	_frames(1300, 16_000)
	_check("a lower user ceiling remains binding even with ample headroom", _at(0.85))
	_controller.stop(_view)


func _test_prepared_entry() -> void:
	var cap := Engine.max_fps
	Engine.max_fps = 0
	_start(0.75)
	_check("the automatic ceiling needs no second draw", not _controller.prepare_entry(_view, 1, _config) and _at(0.75))
	_start(1.0)
	_config.dynamic_resolution_fps = 0
	_check("Off never warms", not _controller.prepare_entry(_view, 1, _config) and _at(1.0))
	_config.dynamic_resolution_fps = 30
	_view.set_meta(Reconstruction.POLICY_META, {provider = "fsr2", scale = 1.0})
	_check("a different reconstruction mode owns the viewport", not _controller.prepare_entry(_view, 1, _config))
	_start(1.0)
	_check("loading prepares exactly one scaled draw", _controller.prepare_entry(_view, 1, _config)
		and not _controller.prepare_entry(_view, 1, _config) and _at(0.92)
		and not _controller.restore_paced_entry(_view) and not _view.has_meta(Controller.STATUS_META))
	_time_usec += 12_000_000
	_draws += 1
	_frames(1, 20_000)
	_check("entry keeps the prepared scale and starts a fresh observation", _at(0.92)
		and _reason() == "warming" and not _controller.entry_prepared()
		and _view.get_meta(Controller.STATUS_META).observed_usec == _time_usec)
	_controller.stop(_view)
	_check("the prepared scale restores on stop", _at(1.0))
	_start(1.0)
	_controller.prepare_entry(_view, 1, _config)
	_controller.tick(_view, 1, false, _config)
	_check("cancel restores before a first sample", _at(1.0) and not _view.has_meta(Controller.STATUS_META))
	_start(1.0)
	_controller.prepare_entry(_view, 1, _config)
	_view.scaling_3d_scale = 0.8
	_frames(1, 20_000)
	_check("a new viewport owner wins during loading", _at(0.8) and _reason() == "viewport_owner_changed")
	_controller.stop(_view)
	_check("stop preserves the new owner", _at(0.8))
	Engine.max_fps = 30
	_start(1.0)
	_check("a capped entry warms its next legal step", _controller.prepare_entry(_view, 1, _config) and _at(0.85))
	_check("paced restoration happens under cover", _controller.restore_paced_entry(_view)
		and _at(1.0) and not _view.has_meta(Controller.STATUS_META))
	_frames(1, 33_333)
	_check("a capped flight begins at native size", _at(1.0) and _reason() == "warming")
	_controller.stop(_view)
	Engine.max_fps = 0
	_start(1.0)
	_until_reason("testing_higher_scale", 400, 20_000)
	_frames(1, 320_000)
	_until_reason("recovery_no_headroom", 140, 40_000)
	_check("a costly native transition still rolls back", _at(0.92)
		and _view.get_meta(Controller.STATUS_META).has("retry_native_after_usec"))
	_frames(2400, 16_000)
	_check("a costly native transition delays an optional repeat", _at(0.92))
	_until_reason("testing_higher_scale", 1500, 16_000)
	_check("native is available again after the cooldown", _at(1.0))
	_controller.stop(_view)
	Engine.max_fps = cap


func _test_transition_tails() -> void:
	_start(0.75)
	_until_reason("testing_lower_scale", 150, 46_850)
	_until_reason("workload_relief", 80, 25_250)
	_check("paced CPU relief restores detail", _at(0.75))
	_until_reason("testing_lower_scale", 610, 46_850)
	_until_reason("trial_kept", 80, 25_250)
	_check("a reproducible paced gain survives the higher-size recheck", _at(0.67))
	_controller.stop(_view)

	_start(0.75)
	_until_reason("testing_lower_scale", 150, 46_850)
	_frames(1, 160_000)
	_until_reason("trial_kept", 80, 25_250)
	_check("an expensive switch suppresses the optional relief recheck", _at(0.67))
	_controller.stop(_view)

	_start(0.75)
	_until_reason("testing_lower_scale", 150, 46_850)
	_frames(1, 115_000)
	_controller.stop(_view)
	var interrupted: Dictionary = _controller.last_transition_receipt()
	_check("suspension keeps a partial receipt without retaining scale ownership",
		not interrupted.complete and interrupted.worst_usec == 115_000 and _at(0.75)
		and not _view.has_meta(Controller.STATUS_META))

	_start(0.75)
	_config.dynamic_resolution_fps = 60
	for i in 100:
		_frames(4, 16_000)
		_frames(1, 25_000)
	var window: Dictionary = _view.get_meta(Controller.STATUS_META).window
	_check("recurring tail pressure is diagnostic only", window.recurring_pressure and _at(0.75))
	_frames(150, 16_000)
	_check("a clear window removes the warning", not _view.get_meta(Controller.STATUS_META).window.recurring_pressure)
	_controller.stop(_view)

	for gap: bool in [false, true]:
		_start(1.0)
		_until_reason("testing_higher_scale", 400, 16_000)
		_frames(1, 16_000)
		_frames(1, 16_000 if gap else 300_000, 2 if gap else 1)
		_until_reason("trial_kept", 270, 16_000)
		var status: Dictionary = _view.get_meta(Controller.STATUS_META)
		var transition: Dictionary = status.transition
		_check("delayed native cost survives settling without a forced reversal",
			_at(1.0) and status.retry_native_after_usec > _time_usec and transition.complete
			and transition.gap == gap and transition.worst_usec == (16_000 if gap else 300_000))
		_frames(150, 16_000)
		_check("a later window cannot report the transition again", not _view.get_meta(Controller.STATUS_META).has("transition"))
		_controller.stop(_view)


func _start(scale: float) -> void:
	_view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	_view.scaling_3d_scale = scale
	_view.set_meta(Reconstruction.POLICY_META, {provider = "native", scale = scale})
	_config.dynamic_resolution_fps = 30
	_config.render_scale = roundi(scale * 100.0)
	_controller = Controller.new()
	_controller.clock_usec = func() -> int: return _time_usec
	_controller.draw_count = func() -> int: return _draws


func _frames(count: int, elapsed_usec: int, draws: int = 1) -> void:
	for i in count:
		_time_usec += elapsed_usec
		_draws += draws
		_controller.tick(_view, 1, true, _config)


func _at(scale: float) -> bool:
	return is_equal_approx(_view.scaling_3d_scale, scale)


func _reason() -> String:
	return str(_view.get_meta(Controller.STATUS_META, {}).get("reason", ""))


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL ", label)
