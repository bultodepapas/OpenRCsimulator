## D6-GP-07: how often the radio wizard finishes, by device quality. Runs the real RcCalibration behind a copy of SDL's
## rule that an axis sends nothing until it moves (SDL_joystick.c), with Godot reading 0.0 until then. Parts a and b take
## a few seconds each and can run together; an optional second argument names another wizard script to compare with:
##   "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --script "$PWD/research/input/D6-GP-07/calibration_matrix.gd" -- a
extends SceneTree
var Cal: GDScript
var rng := RandomNumberGenerator.new()
const MAP := {"roll": 0, "pitch": 1, "throttle": 2, "yaw": 3}

class Dev:
	var bits := 11; var jit := 0.0; var ret := 0.0; var travel := 1.0
	var noisy := -1; var amp := 0.0; var fixed := {}      # unused axes parked at a value
	var sdl := true; var touched := false                 # touched: pilot wiggled every stick before opening the wizard
	var init := {}; var sent := {}; var val := {}

func q(v: float, bits: int) -> float:
	var n := float((1 << bits) - 1)
	return clampf(roundf((clampf(v, -1.0, 1.0) + 1.0) * 0.5 * n) / n * 2.0 - 1.0, -1.0, 1.0)

func frame(d: Dev, pos: Dictionary) -> PackedFloat64Array:
	var a := PackedFloat64Array(); a.resize(10)
	for n in MAP: a[MAP[n]] = q(float(pos[n]) * d.travel + (rng.randf_range(-d.jit, d.jit) if d.jit > 0.0 else 0.0), d.bits)
	for x in d.fixed: a[x] = d.fixed[x]
	if d.noisy >= 0: a[d.noisy] = q(rng.randf_range(-d.amp, d.amp), d.bits)
	if not d.sdl: return a
	for i in 10:
		if not d.init.has(i): d.init[i] = a[i]
		if not d.sent.has(i):
			if absf(a[i] - d.init[i]) <= 1.0 / 80.0: a[i] = 0.0; continue
			d.sent[i] = true
	return a

func hold(c, d: Dev, pos: Dictionary, n: int) -> PackedFloat64Array:
	var last: PackedFloat64Array
	for i in n:
		last = frame(d, pos)
		if c != null: c.sample(last)
	return last

func move(c, d: Dev, pos: Dictionary, ch: String, to: float) -> void:
	var from: float = pos[ch]
	for i in 8:
		pos[ch] = lerpf(from, to, float(i + 1) / 8.0)
		var f := frame(d, pos)
		if c != null: c.sample(f)
	hold(c, d, pos, 7)

func back(d: Dev, at := 0.0) -> float: return clampf(at + rng.randf_range(-d.ret, d.ret), -1.0, 1.0)

func run(d: Dev, tries: int) -> Array:
	var pos := {"roll": back(d), "pitch": back(d), "yaw": back(d), "throttle": -1.0}
	hold(null, d, pos, 1)
	if d.touched:
		for ch in MAP:
			move(null, d, pos, ch, 1.0); move(null, d, pos, ch, back(d, -1.0) if ch == "throttle" else back(d))
	var c = Cal.new()
	var attempts := {}
	var err := ""
	while not c.done():
		var ch: String = c.STEPS[c.step]
		if ch != "rest": attempts["rest"] = 0 # The wizard may ask for the rest position again later.
		attempts[ch] = int(attempts.get(ch, 0)) + 1
		if attempts[ch] > tries: return [false, ch + ": " + err]
		if ch == "rest":
			c.advance(hold(c, d, pos, 7)); err = str(c.error)
			continue
		move(c, d, pos, ch, 1.0)
		if ch == "throttle":
			move(c, d, pos, ch, back(d, -1.0))
		else:
			c.advance(hold(c, d, pos, 6)); err = str(c.error)
			if c._direction_axis < 0: move(c, d, pos, ch, back(d)); continue
			move(c, d, pos, ch, -1.0); move(c, d, pos, ch, back(d))
		c.advance(hold(c, d, pos, 6)); err = str(c.error)
	# Final FULL -> LOW check, as RadioCalibrationSetup applies it to the throttle.
	var th: Dictionary = c.profile.throttle
	for t in tries:
		move(c, d, pos, "throttle", 1.0); move(c, d, pos, "throttle", back(d, -1.0))
		var s: Dictionary = c.stable_axis(int(th.axis))
		if s.ok:
			var x: float = (float(s.value) - float(th.min)) / (float(th.max) - float(th.min))
			if (1.0 - x if th.invert else x) <= Cal.VERIFY_IDLE_FRACTION: return [true, ""]
	return [false, "final throttle check"]

func cell(label: String, make: Callable, n := 60) -> void:
	var ok := 0; var errs := {}
	for i in n:
		var r := run(make.call(), 3)
		if r[0]: ok += 1
		else: errs[r[1]] = int(errs.get(r[1], 0)) + 1
	var top := ""; var best := 0
	for e in errs:
		if errs[e] > best: best = errs[e]; top = e
	print("%-52s %5.1f%%  %s" % [label, 100.0 * ok / n, top.left(105)])

func mk(bits: int, lsb: float, ret: float, touched := true, extra := {}) -> Callable:
	return func() -> Dev:
		var d := Dev.new(); d.bits = bits; d.jit = lsb * 2.0 / float((1 << bits) - 1); d.ret = ret; d.touched = touched
		for k in extra: d.set(k, extra[k].duplicate() if extra[k] is Dictionary else extra[k])
		return d

func _init() -> void:
	rng.seed = 20261231
	var args := OS.get_cmdline_user_args()
	var part := args[0] if not args.is_empty() else "a"
	Cal = load(args[1] if args.size() > 1 else "res://input/rc_calibration.gd")
	if part == "a":
		cell("EdgeTX 11-bit, sticks touched before the wizard", mk(11, 1.0, 0.005))
		cell("EdgeTX 11-bit, freshly plugged, nothing touched", mk(11, 1.0, 0.005, false))
		cell("8-bit dongle, freshly plugged, nothing touched", mk(8, 1.0, 0.005, false))
		for r in [0.01, 0.02, 0.03, 0.04, 0.05]: cell("11-bit, return error +-%d%%" % int(r * 100), mk(11, 1.0, r))
		for r in [0.01, 0.02, 0.03, 0.04]: cell("8-bit, return error +-%d%%" % int(r * 100), mk(8, 1.0, r))
	else:
		for j in [1.5, 2.0, 3.0, 4.0]: cell("8-bit, jitter +-%.1f steps" % j, mk(8, j, 0.005))
		for a in [0.02, 0.05, 0.2, 1.0]: cell("8-bit, unused channel floats +-%.2f" % a, mk(8, 1.0, 0.005, true, {"noisy": 6, "amp": a}))
		cell("unused channels parked at -1 / +1", mk(8, 1.0, 0.005, true, {"fixed": {4: -1.0, 5: 1.0, 6: -1.0}}))
		for t in [0.3, 0.25, 0.2, 0.15]: cell("8-bit, reduced travel +-%.2f" % t, mk(8, 1.0, 0.005 * t, true, {"travel": t}))
	quit()
