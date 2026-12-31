# D6b: the radio calibration wizard and the saved profiles (pure, no device).
# Run: godot --headless --path . --script res://tests/test_rc_calibration.gd
extends SceneTree

const RcInput := preload("res://input/rc_input.gd")
const RcCalibration := preload("res://input/rc_calibration.gd")
const TMP := "user://test_rc_calibration.cfg"

var _failures := 0
var _count := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


## Raw axes for a radio whose layout is unusual: yaw on axis 0, pitch on 1 (stick back = −), throttle on 4 reversed
## (low = +0.9), roll on 6 with an off-centre rest (+0.05) and short endpoints (−0.8…+0.9). Others idle at 0.
func _axes(throttle: float, roll: float, pitch: float, yaw: float) -> PackedFloat64Array:
	var a := PackedFloat64Array()
	a.resize(RcInput.AXES)
	a[0] = yaw
	a[1] = -pitch
	a[4] = 0.9 - 1.8 * throttle # throttle 0 → +0.9, 1 → −0.9
	a[6] = 0.05 + (roll * 0.85 if roll >= 0.0 else roll * 0.85) # −0.8 … +0.9 around +0.05
	return a


func _hold(cal: RcCalibration, axes: PackedFloat64Array) -> void:
	for _i in RcCalibration.STABLE_SAMPLES:
		cal.sample(axes)


func _advance(cal: RcCalibration, axes: PackedFloat64Array) -> bool:
	_hold(cal, axes)
	return cal.advance(axes)


## Feeds a sweep through `points` (each [throttle, roll, pitch, yaw]) in small steps, like a pilot moving a stick.
func _sweep(cal: RcCalibration, points: Array) -> void:
	for k in range(1, points.size()):
		var p: Array = points[k - 1]
		var q: Array = points[k]
		for i in 20:
			var t := float(i + 1) / 20.0
			cal.sample(_axes(lerpf(p[0], q[0], t), lerpf(p[1], q[1], t), lerpf(p[2], q[2], t), lerpf(p[3], q[3], t)))
		_hold(cal, _axes(q[0], q[1], q[2], q[3]))


func _direction_case(center: float, requested: float, opposite: float) -> void:
	var cal := RcCalibration.new()
	var rest := PackedFloat64Array()
	rest.resize(RcInput.AXES)
	rest[4] = -0.8
	rest[6] = center
	_advance(cal, rest)
	var throttle := rest.duplicate()
	throttle[4] = 0.8
	_hold(cal, throttle)
	_advance(cal, rest)
	var held := rest.duplicate()
	held[6] = center + requested
	_advance(cal, held)
	_check("direction confirms held axis and shows the opposite prompt", cal.step == 2 and "LEFT" in cal.instruction() and not cal.profile.has("roll"), cal.error)
	var other := rest.duplicate()
	other[6] = center + opposite
	_hold(cal, other)
	_advance(cal, rest)
	var mapped: Dictionary = cal.profile.get("roll", {})
	_check("reduced/asymmetric held direction %s/%s at %s" % [requested, opposite, center], \
		cal.step == 3 and not mapped.is_empty() and mapped.invert == (requested < 0.0) \
		and is_equal_approx(RcInput.normalize(center + requested, mapped), 1.0) \
		and is_equal_approx(RcInput.normalize(center + opposite, mapped), -1.0), str(mapped))


func _quality_cases() -> void:
	var repeated := RcCalibration.new()
	var one_reading := PackedFloat64Array()
	one_reading.resize(RcInput.AXES)
	repeated.sample(one_reading)
	for _i in 10: repeated.advance(one_reading)
	_check("repeated confirmations cannot manufacture stable samples", repeated.step == 0 \
		and repeated._window.size() == 1 and not repeated.stable_axis(0).ok)
	for inverted in [false, true]:
		var cal := RcCalibration.new()
		var rest := PackedFloat64Array()
		rest.resize(RcInput.AXES)
		rest[4] = 0.8 if inverted else -0.8
		var first := rest.duplicate()
		first[6] = 0.05
		cal.sample(first) # One biased first reading cannot choose the centre.
		_advance(cal, rest)
		_check("stable neutral replaces the first biased sample", cal.step == 1 and cal.rest_value(6) == 0.0)
		var raised := rest.duplicate()
		raised[4] = -0.8 if inverted else 0.8
		_hold(cal, raised)
		var spike := rest.duplicate()
		spike[4] = 0.87 if inverted else -0.87
		cal.sample(spike)
		_advance(cal, rest)
		var throttle: Dictionary = cal.profile.get("throttle", {})
		_check("isolated idle spike ignored, both throttle directions", not throttle.is_empty() \
			and is_equal_approx(throttle.min, -0.8) and is_equal_approx(throttle.max, 0.8) \
			and RcInput.normalize_throttle(rest[4], throttle) == 0.0, str(throttle))
		var pushed := rest.duplicate()
		pushed[6] = 0.7
		_advance(cal, pushed)
		var pulled := rest.duplicate()
		pulled[6] = -0.5
		_hold(cal, pulled)
		spike = rest.duplicate()
		spike[6] = -0.9
		cal.sample(spike)
		_advance(cal, rest)
		var roll: Dictionary = cal.profile.get("roll", {})
		_check("isolated endpoint spike ignored with asymmetric travel", not roll.is_empty() \
			and is_equal_approx(roll.min, -0.5) and is_equal_approx(roll.max, 0.7) \
			and RcInput.normalize(0.0, roll) == 0.0, str(roll))

	var disagree := RcCalibration.new()
	var biased := PackedFloat64Array()
	biased.resize(RcInput.AXES)
	biased[4] = -0.8
	biased[6] = 0.05
	_advance(disagree, biased)
	var full := biased.duplicate()
	full[4] = 0.8
	_hold(disagree, full)
	_advance(disagree, biased)
	var held := biased.duplicate()
	held[6] = 0.7
	_advance(disagree, held)
	var opposite := biased.duplicate()
	opposite[6] = -0.5
	_hold(disagree, opposite)
	var actual_rest := biased.duplicate()
	actual_rest[6] = 0.0
	_advance(disagree, actual_rest)
	_check("stable return disagreeing with rest is rejected", disagree.step == 2 and not disagree.profile.has("roll") and "centre" in disagree.error)
	var jitter := RcCalibration.new()
	var neutral := actual_rest.duplicate()
	for offset in [-0.004, 0.003, 0.0, -0.002, 0.004]:
		neutral[6] = offset
		jitter.sample(neutral)
	var estimate := jitter.stable_axis(6)
	_check("bounded small jitter gives stable median", estimate.ok and estimate.value == 0.0)
	for _i in 100:
		jitter.sample(neutral)
	_check("sample storage remains bounded", jitter._window.size() == RcCalibration.STABLE_SAMPLES)


## D6-GP-07: what a pilot with an ordinary radio or an old USB dongle does, seen through the engine. SDL
## (SDL_SendJoystickAxis) withholds an axis until it moves 1/80 of its range from its first value and Godot reads
## 0.0 until then. `fixture` keys: noise (peak raw jitter), back (raw return error), floating (an unconnected
## channel's peak swing), parked ({axis: value}), crosstalk (share of a stick's travel seen on the other axis),
## trigger (Linux maps an EdgeTX radio as a gamepad, so its throttle arrives as a 0…1 trigger),
## touched (the pilot moved everything before opening the wizard, so the rest reading is real).
func _device_run(fixture: Dictionary) -> RcCalibration:
	var cal := RcCalibration.new()
	var pilot := {"roll": 0.0, "pitch": 0.0, "throttle": -1.0, "yaw": 0.0}
	var axis_of := {"roll": 0, "pitch": 1, "throttle": 2, "yaw": 3}
	var first := {}
	var awake := {}
	var tick := [0]
	var feed := func(count: int) -> PackedFloat64Array:
		var seen := PackedFloat64Array()
		for _i in count:
			tick[0] += 1
			var wave: float = [-1.0, 0.5, 1.0, -0.5, 0.0][tick[0] % 5]
			seen = PackedFloat64Array()
			seen.resize(RcInput.AXES)
			for stick: String in pilot:
				seen[axis_of[stick]] = clampf(float(pilot[stick]) + wave * float(fixture.get("noise", 0.0)), -1.0, 1.0)
			if fixture.has("trigger"): seen[2] = 0.5 * (seen[2] + 1.0)
			for axis: int in fixture.get("parked", {}): seen[axis] = fixture.parked[axis]
			if fixture.has("floating"): seen[7] = wave * float(fixture.floating)
			for axis in RcInput.AXES:
				if not first.has(axis): first[axis] = seen[axis]
				if not awake.has(axis) and not fixture.has("touched") and absf(seen[axis] - float(first[axis])) <= 1.0 / 80.0: seen[axis] = 0.0
				else: awake[axis] = true
			cal.sample(seen)
		return seen
	var move := func(stick: String, target: float) -> void:
		var other := "pitch" if stick == "roll" else "roll"
		var start: float = pilot[stick]
		for step in 6:
			pilot[stick] = lerpf(start, target, float(step + 1) / 6.0)
			if stick in ["roll", "pitch"]: pilot[other] = absf(float(pilot[stick])) * float(fixture.get("crosstalk", 0.0))
			feed.call(1)
		feed.call(RcCalibration.STABLE_SAMPLES)
	var back := float(fixture.get("back", 0.0))
	for _press in 2:
		if cal.step == 0: cal.advance(feed.call(RcCalibration.STABLE_SAMPLES))
	move.call("throttle", 1.0)
	move.call("throttle", minf(-1.0 + back, 1.0))
	cal.advance(feed.call(RcCalibration.STABLE_SAMPLES))
	for stick: String in ["roll", "pitch", "yaw"]:
		if cal.assigned_axis("throttle") < 0: break
		move.call(stick, 1.0)
		cal.advance(feed.call(RcCalibration.STABLE_SAMPLES))
		move.call(stick, -1.0)
		move.call(stick, back)
		cal.advance(feed.call(RcCalibration.STABLE_SAMPLES))
		move.call(stick, 0.0)
	return cal


func _hardware_cases() -> void:
	var step8 := 2.0 / 255.0
	for entry: Array in [
			["freshly plugged radio, sticks never touched", {}],
			["8-bit dongle with three steps of jitter", {"noise": 3.0 * step8}],
			["worn gimbal returns 3 % off centre", {"back": 0.03}],
			["an unconnected channel floats", {"floating": 0.4}],
			["unused channels rest at their ends", {"parked": {4: -1.0, 5: 1.0}}],
			["throttle arrives as a trigger", {"trigger": true, "noise": 0.001}],
			["a thumb drags the other axis by 20 %", {"crosstalk": 0.2}]]:
		var cal := _device_run(entry[1])
		var ok := cal.done() and RcCalibration.valid(cal.profile)
		_check("calibrates: " + str(entry[0]), ok, "step %d: %s" % [cal.step, cal.error])
		if not ok: continue
		_check("maps every stick: " + str(entry[0]), cal.profile.roll.axis == 0 and cal.profile.pitch.axis == 1 \
			and cal.profile.throttle.axis == 2 and cal.profile.yaw.axis == 3 and not cal.profile.throttle.invert, str(cal.profile))
		_check("LOW throttle reads idle: " + str(entry[0]), \
			RcInput.normalize_throttle(0.0 if entry[1].has("trigger") else -1.0, cal.profile.throttle) <= RcCalibration.VERIFY_IDLE_FRACTION \
			and RcInput.normalize_throttle(1.0, cal.profile.throttle) >= 0.95, str(cal.profile.throttle))
	_check("a stick returning 8 % away from its measured rest is still refused", not _device_run({"back": 0.08, "touched": true}).done())
	_check("a stick held half over is not accepted as an unknown centre", not _device_run({"back": 0.5}).done())
	_check("two sticks mixed together are still refused", not _device_run({"crosstalk": 0.7}).done())
	# A throttle untouched since plug-in, then confirmed at FULL by mistake: accepting it would make LOW full power.
	# The refusal goes back to the rest step, where the throttle can now be read.
	for low: float in [-1.0, 1.0]:
		var early := RcCalibration.new()
		var silent := PackedFloat64Array()
		silent.resize(RcInput.AXES)
		_advance(early, silent)
		var stick := silent.duplicate()
		for position in [1.0, 0.6, 0.0, -0.6, -1.0]:
			stick[2] = low * position
			early.sample(stick)
		_advance(early, stick)
		_check("throttle confirmed at FULL is refused, LOW at %s" % low, early.step == 0 and "LOW" in early.error, str(early.profile))
		_retry_throttle(early, low, "after a confirmation at FULL")
		# The throttle stood at FULL when the radio was plugged in; the pilot then does everything right.
		var high := RcCalibration.new()
		_advance(high, silent)
		for position in [-1.0, -0.5, 0.5, 1.0, 0.0, -1.0, 0.0, 1.0]:
			stick[2] = low * position
			high.sample(stick)
		_advance(high, stick)
		_check("a LOW far from the first report is measured again, LOW at %s" % low, high.step == 0, str(high.profile))
		_retry_throttle(high, low, "plugged in at FULL")
		# Next pressed twice while the throttle is still coming down: it is not a loose channel.
		var falling := RcCalibration.new()
		for position in [-1.0, -0.8, -0.6, -0.4, -0.2, 0.0, 0.2, 0.4, 0.6, 0.8]:
			stick[2] = low * position
			falling.sample(stick)
			if position in [-0.2, 0.8]: falling.advance(stick)
		stick[2] = low
		_advance(falling, stick)
		_check("a throttle taken for a loose channel is measured again, LOW at %s" % low, falling.step == 0, falling.error)
		_retry_throttle(falling, low, "taken for a loose channel")
	_retry_cases()


## The pilot follows the prompts from the repeated rest step: LOW, then FULL and back.
func _retry_throttle(cal: RcCalibration, low: float, label: String) -> void:
	var stick := PackedFloat64Array()
	stick.resize(RcInput.AXES)
	stick[2] = low
	_advance(cal, stick)
	_check("the wizard continues with the throttle: %s, LOW at %s" % [label, low], cal.step == 1, cal.error)
	stick[2] = -low
	_hold(cal, stick)
	stick[2] = low
	_advance(cal, stick)
	var throttle: Dictionary = cal.profile.get("throttle", {})
	_check("then LOW is idle and FULL is full: %s, LOW at %s" % [label, low], cal.step == 2 and not throttle.is_empty() \
		and throttle.invert == (low > 0.0) and RcInput.normalize_throttle(low, throttle) == 0.0 \
		and RcInput.normalize_throttle(-low, throttle) == 1.0, cal.error + str(throttle))


## A refused attempt never leaves a wrong rest reading behind, so doing it right the next time always works.
func _retry_cases() -> void:
	var rest := PackedFloat64Array()
	rest.resize(RcInput.AXES)
	# A switch channel parked at its end first reports during another stick's step.
	var woken := RcCalibration.new()
	_advance(woken, rest)
	var awake := rest.duplicate()
	awake[2] = -1.0
	awake[5] = -1.0
	var raised := awake.duplicate()
	raised[2] = 1.0
	woken.sample(awake) # SDL sends the resting value first.
	_hold(woken, raised)
	_advance(woken, awake)
	_check("a channel that wakes up mid-step asks for the rest step again", woken.step == 0 and "one axis" in woken.error, woken.error)
	_advance(woken, awake)
	_hold(woken, raised)
	_advance(woken, awake)
	_check("and then the throttle is found", woken.step == 2 and woken.assigned_axis("throttle") == 2, woken.error)
	# Next pressed with the roll stick still LEFT, on a stick that had not reported before the wizard started.
	for left: float in [-1.0, 1.0]:
		var held := _at_roll(rest, awake, raised)
		var right := awake.duplicate()
		right[0] = -0.5 * left
		held.sample(right)
		right[0] = -left
		_advance(held, right)
		_check("roll direction is confirmed, LEFT at %s" % left, held.held_axis() == 0, held.error)
		var away := awake.duplicate()
		away[0] = left
		_advance(held, away)
		_check("roll confirmed while LEFT is refused, LEFT at %s" % left, held.step == 0 and not held.profile.has("roll"), held.error)
		_check("the calibrated throttle is kept, LEFT at %s" % left, held.assigned_axis("throttle") == 2)
		var centred := awake.duplicate()
		centred[0] = 0.02 # What this gimbal really reads at rest.
		_advance(held, centred)
		_check("the wizard continues with roll, LEFT at %s" % left, held.current_function() == "roll", held.error)
		_advance(held, right)
		_hold(held, away)
		_advance(held, centred)
		var roll: Dictionary = held.profile.get("roll", {})
		_check("the second attempt calibrates roll, LEFT at %s" % left, held.current_function() == "pitch" and not roll.is_empty() \
			and is_equal_approx(roll.center, 0.02) and roll.invert == (left > 0.0) and roll.min == -1.0 and roll.max == 1.0, held.error + str(roll))
	# The pilot rests at FULL and confirms at FULL. When LOW is asked for again, that throttle is dropped and redone.
	var upside := _at_roll(rest, raised, awake)
	_check("the fixture's throttle is reversed", upside.profile.throttle.invert)
	var with_roll := awake.duplicate()
	with_roll[0] = 1.0
	_advance(upside, with_roll)
	_check("the lowered throttle makes the rest step repeat", upside.step == 0, upside.error)
	_advance(upside, awake)
	_check("a throttle that rests at its calibrated FULL is measured again", upside.current_function() == "throttle" \
		and not upside.profile.has("throttle") and upside.profile.kind == "radio", str(upside.profile))
	_hold(upside, raised)
	_advance(upside, awake)
	_check("and is then the right way round", upside.current_function() == "roll" and not upside.profile.throttle.invert, upside.error)
	# A stick held away while its rest was read used to block its own step for ever.
	var wrong_rest := _at_roll(rest, awake, raised)
	wrong_rest._rest[0] = 1.0
	wrong_rest._rest_unknown.erase(0)
	wrong_rest._reset_sweep()
	var pushed := awake.duplicate()
	pushed[0] = 1.0
	_advance(wrong_rest, pushed)
	_check("the first refusal stays on the step", wrong_rest.current_function() == "roll" and "Hold" in wrong_rest.error, wrong_rest.error)
	_advance(wrong_rest, pushed)
	_check("the second one measures the rest position again", wrong_rest.step == 0 and "Hold" in wrong_rest.error, wrong_rest.error)


## A wizard at the roll step, with the throttle on axis 2 calibrated and a switch parked on axis 5.
func _at_roll(rest: PackedFloat64Array, awake: PackedFloat64Array, raised: PackedFloat64Array) -> RcCalibration:
	var cal := RcCalibration.new()
	var start := rest.duplicate()
	start[2] = awake[2]
	start[5] = awake[5]
	_advance(cal, start)
	_hold(cal, raised)
	_advance(cal, awake)
	_check("the fixture reaches the roll step", cal.current_function() == "roll", cal.error)
	return cal


func _initialize() -> void:
	var cal := RcCalibration.new()
	var rest := _axes(0, 0, 0, 0)
	_check("starts at the rest step", "1/5" in cal.prompt() and "EXCEPT the THROTTLE" in cal.prompt() and "fully DOWN" in cal.prompt(), cal.prompt())
	_advance(cal, rest)
	_sweep(cal, [[0, 0, 0, 0], [1, 0, 0, 0], [0, 0, 0, 0]])
	_advance(cal, rest)
	_check("throttle found on axis 4, reversed", cal.profile.throttle.axis == 4 and cal.profile.throttle.invert, str(cal.profile.get("throttle")))
	# Enter without moving anything: rejected, same step.
	_advance(cal, rest)
	_check("no movement → error, stays on the step", cal.error != "" and "3/5" in cal.prompt(), cal.error)
	_sweep(cal, [[0, 0, 0, 0], [0, 1, 0, 0]])
	_advance(cal, _axes(0, 1, 0, 0))
	_sweep(cal, [[0, 1, 0, 0], [0, -1, 0, 0], [0, 0, 0, 0]])
	_advance(cal, rest)
	_check("aileron on axis 6, not inverted", cal.profile.roll.axis == 6 and not cal.profile.roll.invert, str(cal.profile.get("roll")))
	_sweep(cal, [[0, 0, 0, 0], [0, 0, 1, 0]])
	_advance(cal, _axes(0, 0, 1, 0))
	_sweep(cal, [[0, 0, 1, 0], [0, 0, -1, 0], [0, 0, 0, 0]])
	_advance(cal, rest)
	_check("elevator on axis 1, inverted (stick back reads −)", cal.profile.pitch.axis == 1 and cal.profile.pitch.invert, str(cal.profile.get("pitch")))
	# The requested RIGHT direction reports a negative axis on this fixture.
	_sweep(cal, [[0, 0, 0, 0], [0, 0, 0, -1]])
	_advance(cal, _axes(0, 0, 0, -1))
	_sweep(cal, [[0, 0, 0, -1], [0, 0, 0, 1], [0, 0, 0, 0]])
	var finished := _advance(cal, rest)
	_check("rudder on axis 0; right reports negative → inverted", cal.profile.yaw.axis == 0 and cal.profile.yaw.invert, str(cal.profile.get("yaw")))
	_check("wizard finished with a valid profile", finished and cal.done() and RcCalibration.valid(cal.profile))

	# A competing sweep used to silently win the throttle step (and could map yaw as throttle).
	var mixed := RcCalibration.new()
	_advance(mixed, rest)
	_sweep(mixed, [[0, 0, 0, 0], [0.5, 0, 0, 1], [0, 0, 0, 0]])
	_advance(mixed, rest)
	_check("mixed throttle and yaw motion is rejected", mixed.step == 0 and not mixed.profile.has("throttle") and "one axis" in mixed.error, mixed.error)
	mixed.sample(rest)
	_check("a rejected step remains readable during later sampling", "one axis" in mixed.error, mixed.error)
	var wrong_axis := RcCalibration.new()
	_advance(wrong_axis, rest)
	_sweep(wrong_axis, [[0, 0, 0, 0], [0, 0, 0, 1], [0, 0, 0, 0]])
	_advance(wrong_axis, rest)
	_sweep(wrong_axis, [[0, 0, 0, 0], [0, 0, 0, 1], [0, 0, 0, 0]])
	_advance(wrong_axis, rest)
	_check("reusing a mistaken throttle axis explains the conflict", wrong_axis.step == 2 and "already assigned" in wrong_axis.error, wrong_axis.error)
	var half_throttle := RcCalibration.new()
	_advance(half_throttle, rest)
	_sweep(half_throttle, [[0, 0, 0, 0], [1, 0, 0, 0]])
	_advance(half_throttle, _axes(0.5, 0, 0, 0))
	_check("throttle must return to its recorded low before assignment", half_throttle.step == 1 and not half_throttle.profile.has("throttle") and "LOW" in half_throttle.error, half_throttle.error)
	var short_travel := RcCalibration.new()
	_advance(short_travel, rest)
	_sweep(short_travel, [[0, 0, 0, 0], [0.5, 0, 0, 0]])
	_advance(short_travel, _axes(0.06, 0, 0, 0))
	_check("short-travel throttle return uses calibrated percentage", short_travel.step == 1 and not short_travel.profile.has("throttle") and "LOW" in short_travel.error, short_travel.error)
	var off_center := RcCalibration.new()
	_advance(off_center, rest)
	_sweep(off_center, [[0, 0, 0, 0], [1, 0, 0, 0], [0, 0, 0, 0]])
	_advance(off_center, rest)
	_sweep(off_center, [[0, 0, 0, 0], [0, 1, 0, 0]])
	_advance(off_center, _axes(0, 1, 0, 0))
	_sweep(off_center, [[0, 1, 0, 0], [0, -1, 0, 0]])
	_advance(off_center, _axes(0, 0.12, 0, 0))
	_check("centered channel must return to rest before assignment", off_center.step == 2 and not off_center.profile.has("roll") and "centre" in off_center.error, off_center.error)

	# The calibrated profile reproduces the pilot's sticks exactly (including the negative-reading rudder).
	var r := RcInput.new()
	r.connect_device(1, { name = "Odd radio" }, cal.profile)
	r.on_motion(1, 4, 0.9)
	for stick in [[0.0, 0.0, 0.0, 0.0], [0.5, 0.5, -0.25, 0.3], [1.0, -1.0, 1.0, -1.0]]:
		r.poll(func(_d: int, axis: int) -> float: return _axes(stick[0], stick[1], stick[2], stick[3])[axis], 1.0 / 240.0)
		var s := r.sticks()
		_check("calibrated sticks %s" % [stick], absf(r.throttle_position() - stick[0]) < 1e-9 and absf(s.roll - stick[1]) < 1e-9 and absf(s.pitch - stick[2]) < 1e-9 and absf(s.yaw + stick[3]) < 1e-9, str([r.throttle_position(), s]))
	_check("a calibrated radio arms on its own low throttle", r.armed)
	_direction_case(0.0, -0.2, 0.3)
	_direction_case(0.0, 0.2, -0.3)
	_direction_case(0.0, -0.25, 0.25)
	_direction_case(0.0, 0.25, -0.25)
	_direction_case(0.03, -0.22, 0.35)
	_direction_case(-0.04, 0.22, -0.35)
	_quality_cases()
	_hardware_cases()

	var ambiguous := RcCalibration.new()
	_advance(ambiguous, rest)
	_sweep(ambiguous, [[0, 0, 0, 0], [1, 0, 0, 0], [0, 0, 0, 0]])
	_advance(ambiguous, rest)
	_sweep(ambiguous, [[0, 0, 0, 0], [0, -0.25, 0, 0], [0, 0.35, 0, 0], [0, 0, 0, 0]])
	_advance(ambiguous, rest)
	_check("a completed sweep cannot replace held direction confirmation", ambiguous.step == 2 and not ambiguous.profile.has("roll") and "Hold" in ambiguous.error, ambiguous.error)
	var competing := _axes(0, 0.5, 0.5, 0)
	_advance(ambiguous, competing)
	_check("simultaneously held axes cannot establish direction", ambiguous.step == 0 and not ambiguous.profile.has("roll") and "one axis" in ambiguous.error, ambiguous.error)

	# One-way or off-centre sweeps are rejected for centred sticks.
	var c2 := RcCalibration.new()
	_advance(c2, rest)
	_sweep(c2, [[0, 0, 0, 0], [1, 0, 0, 0], [0, 0, 0, 0]])
	_advance(c2, rest)
	_sweep(c2, [[0, 0, 0, 0], [0, 1, 0, 0]]) # right only, Enter while still deflected... rest stays centred
	_advance(c2, rest)
	_check("aileron moved one way only → error", c2.error != "" and c2.profile.get("roll") == null, c2.error)

	# Saved per device key; other devices and broken files give nothing.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
	_check("no file → no profile", RcCalibration.load_profile(TMP, "k1").is_empty())
	_check("saves", RcCalibration.save_profile(TMP, "guid|1209:4f54|EdgeTX [x]", cal.profile) == OK)
	RcCalibration.save_profile(TMP, "other", RcInput.DEFAULT_PROFILE)
	var back := RcCalibration.load_profile(TMP, "guid|1209:4f54|EdgeTX [x]")
	_check("round trip keeps the profile", back == cal.profile, str(back))
	_check("each device keeps its own", RcCalibration.load_profile(TMP, "other").roll.axis == 0)
	_check("unknown device → none", RcCalibration.load_profile(TMP, "nobody").is_empty())
	var broken := cal.profile.duplicate(true)
	broken.roll.axis = 12
	_check("invalid calibration is refused before saving", RcCalibration.save_profile(TMP, "broken", broken) == ERR_INVALID_DATA)
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(TMP)
	cfg.set_value("broken".md5_text(), "device_key", "broken")
	cfg.set_value("broken".md5_text(), "profile", broken)
	cfg.save(TMP) # emulate an invalid on-disk profile without going through the writer
	_check("an invalid saved profile is ignored (axis 12)", RcCalibration.load_profile(TMP, "broken").is_empty())
	# (A corrupt file also returns {} via ConfigFile.load != OK, but Godot prints a parse ERROR, which test.sh
	# rightly treats as a failure, so that case is not exercised here.)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))

	print("%d checks, %d failed" % [_count, _failures])
	quit(1 if _failures > 0 else 0)
