## D6-GP-07: can a pilot who made mistakes in the radio wizard always finish it, and with the right mapping? Up to four
## random errors (Next pressed too early, with the stick held away, or while it moves), then a pilot who follows every
## prompt. SDL's silent axes are simulated as in calibration_matrix.gd. Parts 0 to 3 take about 10 s each and can run
## together. An optional second argument names another wizard script, to compare with an older version:
##   "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --script "$PWD/research/input/D6-GP-07/pilot_mistakes.gd" -- 0
extends SceneTree
const RcInput := preload("res://input/rc_input.gd")
const AXIS := {"roll": 0, "pitch": 1, "throttle": 2, "yaw": 3}
const RUNS := 800
const MAX_PROMPTS := 40
## Name, SDL holds axes back until they move, throttle at FULL when the radio is plugged in.
const PARTS := [["silent axes", true, false], ["sticks moved before", false, false],
	["silent axes, starts at FULL", true, true], ["sticks moved before, starts at FULL", false, true]]
var cal: RefCounted
var silent := true
var pilot := {}
var side := {}
var trim := {}
var first := {}
var awake := {}
var frames := 2
var rng := RandomNumberGenerator.new()


func feed(count: int) -> PackedFloat64Array:
	var seen := PackedFloat64Array()
	for _i in count:
		seen = PackedFloat64Array()
		seen.resize(RcInput.AXES)
		for stick: String in pilot:
			seen[AXIS[stick]] = clampf(float(side[stick]) * (float(pilot[stick]) + float(trim[stick])) + rng.randf_range(-0.004, 0.004), -1.0, 1.0)
		for axis in RcInput.AXES:
			if not first.has(axis): first[axis] = seen[axis]
			if silent and not awake.has(axis) and absf(seen[axis] - float(first[axis])) <= 1.0 / 80.0: seen[axis] = 0.0
			else: awake[axis] = true
		cal.sample(seen)
	return seen


func move(stick: String, target: float) -> void:
	var start: float = pilot[stick]
	for index in frames:
		pilot[stick] = lerpf(start, target, float(index + 1) / frames)
		feed(1)
	feed(5)


func press() -> void:
	cal.advance(feed(5))


func follow_prompt() -> void:
	var target: Dictionary = cal.requested_target()
	if target.phase != "opposite":
		for stick: String in pilot: move(stick, -1.0 if stick == "throttle" else 0.0)
	match str(target.phase):
		"sweep":
			move("throttle", 1.0)
			move("throttle", -1.0)
		"hold": move(target.function, 1.0)
		"opposite":
			move(target.function, -1.0)
			move(target.function, 0.0)
	press()


func err() -> void:
	var stick := str(cal.requested_target().function)
	if stick in ["rest", ""]: stick = ["roll", "pitch", "yaw", "throttle"][rng.randi() % 4]
	match rng.randi() % 4:
		0: press()
		1:
			move(stick, [1.0, -1.0, 0.5, -0.5][rng.randi() % 4])
			press()
		2:
			move(stick, 1.0)
			move(stick, -1.0)
			move(stick, [1.0, -1.0, 0.4][rng.randi() % 3])
			press()
		3:
			move(stick, 1.0)
			for _press in 2:
				for _i in 5:
					pilot[stick] = float(pilot[stick]) - 0.15
					feed(1)
				cal.advance(feed(1))


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var part: Array = PARTS[int(args[0]) if not args.is_empty() else 0]
	var wizard: GDScript = load(args[1] if args.size() > 1 else "res://input/rc_calibration.gd")
	var stuck := 0
	var reversed := 0
	var prompts := 0
	var longest := 0
	silent = part[1]
	for run in RUNS:
		rng.seed = run * 7919 + 13
		cal = wizard.new()
		first = {}
		awake = {}
		pilot = {"roll": 0.0, "pitch": 0.0, "throttle": 1.0 if part[2] else -1.0, "yaw": 0.0}
		for stick: String in pilot:
			side[stick] = 1.0 if rng.randf() < 0.5 else -1.0
			trim[stick] = 0.0 if stick == "throttle" else rng.randf_range(-0.15, 0.15)
		frames = 2 + rng.randi() % 7
		if part[2]: press()
		for _i in rng.randi() % 5:
			if rng.randf() < 0.4: follow_prompt()
			else: err()
		var count := 0
		while not cal.done() and count < MAX_PROMPTS:
			follow_prompt()
			count += 1
		if not cal.done():
			stuck += 1
			continue
		prompts += count
		longest = maxi(longest, count)
		var throttle: Dictionary = cal.profile.throttle
		if throttle.axis != 2 or RcInput.normalize_throttle(-float(side.throttle), throttle) > 0.02: reversed += 1
	print("%s: %d pilots, %d never finish, %d reversed throttles; the others follow %.1f prompts, at most %d" % [part[0], RUNS, stuck, reversed,
		float(prompts) / maxi(1, RUNS - stuck), longest])
	quit()
