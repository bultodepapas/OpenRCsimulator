extends "res://tests/test_home_render_budget.gd"
## VQ-07h I2. Exercise the production scale policy with the existing deterministic fixture.
## --inspect records defects. --verify additionally requires every interrupted case to recover.

var deviations := 0
var interrupted := 0


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or args[0] not in ["--inspect", "--verify"]:
		printerr("Choose --inspect or --verify after the engine's -- separator.")
		quit(2)
		return
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	for base: float in [1.0, 0.9]:
		for second: bool in [false, true]:
			_case(base, second, "control", false)
			for event: String in ["cover", "blur"]:
				_case(base, second, event, false)
				_case(base, second, event, true)
	print("Menu scale probe: cases=", interrupted, " deviations=", deviations,
		" fixture_errors=", failures, " mode=", args[0])
	quit(1 if failures > 0 or interrupted != 16 or (args[0] == "--verify" and deviations > 0) else 0)


func _case(base: float, second: bool, event: String, mid_sample: bool) -> void:
	top = true
	focused = true
	root.scaling_3d_scale = base
	var host := Node3D.new()
	root.add_child(host)
	var budget := make_budget(host)
	var label := "base=%s step=%d event=%s mid_sample=%s" % [base, 2 if second else 1, event, mid_sample]
	window(budget, 20.0 if second else 16.7)
	if second:
		window(budget, 15.0) # The first step has proven its gain.
	var interval := 14.9 if second else 16.7 # The new trial produces no material gain.
	if mid_sample:
		drive(budget, Budget.SETTLE_FRAMES + (Budget.SAMPLE_FRAMES >> 1), interval)
	check(label + " starts on trial", is_equal_approx(root.scaling_3d_scale, base * (0.70 if second else 0.85)))
	if event != "control":
		interrupted += 1
		top = event != "cover"
		focused = event != "blur"
		drive(budget, 1, interval)
		check(label + " gives back base", is_equal_approx(root.scaling_3d_scale, base))
		top = true
		focused = true
		drive(budget, 1, interval)
	window(budget, interval)
	window(budget, interval)
	var expected := base * (0.85 if second else 1.0)
	var recovered := is_equal_approx(root.scaling_3d_scale, expected)
	if event == "control":
		check(label + " rejects unhelpful step", recovered)
	elif not recovered:
		deviations += 1
		print("OPEN ", label, " expected=", expected, " observed=", root.scaling_3d_scale)
	host.free()
	check(label + " restores player setting", is_equal_approx(root.scaling_3d_scale, base)
		and not root.has_meta(Budget.META))
