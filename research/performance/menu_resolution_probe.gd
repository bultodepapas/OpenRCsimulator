extends "res://tests/test_home_render_budget.gd"
## VQ-07h I2. Exercise the production policy with the deterministic 120 Hz fixture.
## --inspect records deviations by case. --verify fails if any case deviates.

var interrupted := 0
var controls := 0
var ownership := 0
var deviations := 0
var _issues := PackedStringArray()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or args[0] not in ["--inspect", "--verify"]:
		printerr("Choose --inspect or --verify after the engine's -- separator.")
		quit(2)
		return
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	for base: float in [1.0, 0.9]:
		for second: bool in [false, true]:
			_case(base, second, "control", false, false)
			for event: String in ["cover", "blur"]:
				for mid_sample: bool in [false, true]:
					for gain: bool in [false, true]:
						_case(base, second, event, mid_sample, gain)
	for writer: String in ["scale", "policy", "both", "active", "covered", "stopped"]:
		_ownership_case(writer)
	check("complete matrix", interrupted == 32 and controls == 4 and ownership == 6)
	print("Menu scale probe: cases=", interrupted, " controls=", controls, " ownership=", ownership,
		" deviations=", deviations, " fixture_errors=", failures, " mode=", args[0])
	quit(1 if failures > 0 or (args[0] == "--verify" and deviations > 0) else 0)


func _observe(passed: bool, detail: String) -> void:
	if not passed:
		_issues.append(detail)


func _scale(expected: float, stage: String) -> void:
	_observe(is_equal_approx(root.scaling_3d_scale, expected),
		"%s expected=%s observed=%s" % [stage, expected, root.scaling_3d_scale])


func _record(label: String) -> void:
	if not _issues.is_empty():
		deviations += 1
		print("OPEN ", label, " | ", " | ".join(_issues))
		_issues.clear()


func _case(base: float, second: bool, event: String, mid_sample: bool, gain: bool) -> void:
	top = true
	focused = true
	root.scaling_3d_scale = base
	var host := Node3D.new()
	root.add_child(host)
	var budget := make_budget(host)
	var label := "base=%s step=%d event=%s mid_sample=%s gain=%s" % [
		base, 2 if second else 1, event, mid_sample, gain]
	var proven := base * (0.85 if second else 1.0)
	var trial := base * (0.70 if second else 0.85)
	var slow := 15.0 if second else 16.7
	# Enter a provisional step at the exact decision boundary.
	drive(budget, 1 + Budget.SETTLE_FRAMES + 2 * Budget.SAMPLE_FRAMES, 20.0 if second else slow)
	if second:
		drive(budget, Budget.SETTLE_FRAMES + 2 * Budget.SAMPLE_FRAMES, slow)
	if mid_sample:
		drive(budget, Budget.SETTLE_FRAMES + (Budget.SAMPLE_FRAMES >> 1), slow)
	check(label + " starts on trial", is_equal_approx(root.scaling_3d_scale, trial) and reason(root) == "stepped")
	if event == "control":
		controls += 1
	else:
		interrupted += 1
		# Mid-sample cases also cover the screen again before sampling can restart.
		for repeat in (2 if mid_sample else 1):
			top = event != "cover"
			focused = event != "blur"
			drive(budget, 1, slow)
			_scale(base, "covered %d" % repeat)
			_observe(not root.has_meta(Budget.META), "covered metadata")
			top = true
			focused = true
			drive(budget, 1, slow)
			_scale(proven, "uncovered %d" % repeat)
		drive(budget, Budget.SETTLE_FRAMES + Budget.SAMPLE_FRAMES, slow)
		_scale(proven, "one slow window")
		_observe(reason(root) == "slow", "first window reason=" + reason(root))
		drive(budget, Budget.SAMPLE_FRAMES, slow)
		_scale(trial, "renewed trial")
		_observe(reason(root) == "stepped", "renewed trial reason=" + reason(root))
	drive(budget, Budget.SETTLE_FRAMES + Budget.SAMPLE_FRAMES, 7.0 if gain else slow)
	var expected := trial if gain else proven
	var expected_reason := "holds" if gain else ("no further gain" if second else "not pixel-bound")
	if event == "control":
		check(label + " rejects unhelpful step", is_equal_approx(root.scaling_3d_scale, expected)
			and reason(root) == expected_reason)
	else:
		_scale(expected, "judged")
		_observe(reason(root) == expected_reason, "judged reason=" + reason(root))
		# Revisit an accepted gain or a stopped decision, then leave for flight.
		top = false
		drive(budget, 1, slow)
		_scale(base, "revisit covered")
		top = true
		drive(budget, 1, slow)
		_scale(expected, "revisit uncovered")
		if not gain:
			window(budget, slow)
			_scale(expected, "stopped visit")
	host.free()
	check(label + " restores player setting", is_equal_approx(root.scaling_3d_scale, base)
		and not root.has_meta(Budget.META))
	_record(label)


## Replace a writer's scale, policy identity or both. No real display resize is performed.
func _ownership_case(writer: String) -> void:
	ownership += 1
	top = true
	focused = true
	root.scaling_3d_scale = 1.0
	root.set_meta(Reconstruction.POLICY_META, {"scale": 1.0})
	var host := Node3D.new()
	root.add_child(host)
	var budget := make_budget(host)
	var new_base := 0.9
	if writer in ["scale", "policy", "both"]:
		drive(budget, 1 + Budget.SETTLE_FRAMES + Budget.SAMPLE_FRAMES, 16.7)
		check(writer + " one old slow window", reason(root) == "slow")
		if writer == "policy":
			new_base = 1.0 # Equal dictionary contents, different object.
	else:
		window(budget, 16.7)
		check(writer + " starts on trial", is_equal_approx(root.scaling_3d_scale, 0.85))
		if writer == "active":
			new_base = 0.85 # New player value happens to match the override.
		elif writer == "covered":
			window(budget, 15.0)
			check("covered starts on second trial", is_equal_approx(root.scaling_3d_scale, 0.70))
			top = false
			drive(budget, 1, 16.7)
			new_base = 1.0
		else:
			window(budget, 16.7)
			check("stopped before writer", reason(root) == "not pixel-bound")
	if writer != "scale":
		root.set_meta(Reconstruction.POLICY_META, {"scale": new_base})
	var policy: Dictionary = root.get_meta(Reconstruction.POLICY_META)
	root.scaling_3d_scale = new_base
	top = true
	drive(budget, 1, 16.7)
	_scale(new_base, "handoff")
	_observe(not root.has_meta(Budget.META), "stale decision at handoff")
	drive(budget, Budget.SETTLE_FRAMES + Budget.SAMPLE_FRAMES, 16.7)
	_scale(new_base, "one fresh slow window")
	_observe(reason(root) == "slow", "first fresh reason=" + reason(root))
	drive(budget, Budget.SAMPLE_FRAMES, 16.7)
	_scale(new_base * 0.85, "rebased trial")
	_observe(reason(root) == "stepped", "rebased reason=" + reason(root))
	host.free()
	_scale(new_base, "exit")
	_observe(not root.has_meta(Budget.META), "stale decision on exit")
	_observe(is_same(root.get_meta(Reconstruction.POLICY_META, {}), policy), "lost player policy")
	root.remove_meta(Reconstruction.POLICY_META)
	_record("writer=" + writer)
