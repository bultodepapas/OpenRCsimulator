# Radio calibration wizard (D6b): "move the stick" channel assignment, per-side endpoints, inversion. Pure state
# machine (the caller feeds raw axes, −1…+1, once per tick, and calls advance() when the pilot confirms the step).
# Steps: rest (sticks centred, throttle low) → throttle → aileron → elevator → rudder. Each centered stick's
# requested direction is confirmed while held, before measuring the opposite endpoint. Profiles are saved per device
# key in a ConfigFile (save/load below).
extends RefCounted

const RcInput := preload("res://input/rc_input.gd")
const SmokeAux := preload("res://input/smoke_aux.gd")

const STEPS := ["rest", "throttle", "roll", "pitch", "yaw"]
# UI-15-UX-01: prompts name the function first (Roll/Pitch/Yaw/Throttle) with the RC word second, and never a key:
# each host shows its own Next button or key hint.
const PROMPTS := {
	rest = "Centre the sticks EXCEPT the THROTTLE: leave the THROTTLE fully DOWN (LOW). Keep these positions.",
	throttle = "Move the THROTTLE to FULL, hold briefly, then return to LOW and hold.",
	roll = "Hold the ROLL stick (aileron) fully RIGHT.",
	pitch = "Hold the PITCH stick (elevator) fully BACK.",
	yaw = "Hold the YAW stick (rudder) fully RIGHT.",
}
const OPPOSITE_PROMPTS := {
	roll = "Move the ROLL stick (aileron) fully LEFT, hold briefly, then centre and hold.",
	pitch = "Move the PITCH stick (elevator) fully FORWARD, hold briefly, then centre and hold.",
	yaw = "Move the YAW stick (rudder) fully LEFT, hold briefly, then centre and hold.",
}
## Requested direction per centred function: the held endpoint first, then the opposite one (read-only queries).
const HELD_DIRECTIONS := { roll = "right", pitch = "back", yaw = "right" }
const OPPOSITE_DIRECTIONS := { roll = "left", pitch = "forward", yaw = "left" }
## AUX channels other than smoke that a recalibration keeps when they do not overlap the new flight axes. Mirrors
## ControllerActions.AUX_CHANNEL_IDS without "smoke" (checked by tests/test_multirotor_arm_mode_aux.gd).
const EXTRA_AUX_CHANNELS: PackedStringArray = ["flaps", "gear", "rates", "arm", "flight_mode", "toy_release", "toy_bomb", "toy_rocket"]
## An axis must sweep at least this much (of the −1…+1 range) to count as moved.
const MIN_SWEEP := 0.5
## A second moving channel or a stick left away from its starting position makes an assignment ambiguous.
const OTHER_AXIS_THRESHOLD := 0.25
## A bounded five-sample window estimates rest and returns; three consecutive
## samples support an endpoint. These are sample counts, not a timing guarantee.
const STABLE_SAMPLES := 5
const ENDPOINT_SAMPLES := 3
## Old USB simulator dongles report 8 bits (0.0078 per step) with two or three steps of jitter, and a worn gimbal
## returns within a few percent. D6-GP-07 measures both limits (docs/research/controller-support-2026-12-31).
const STABLE_SPREAD := 0.05
const REST_AGREEMENT := 0.04
const VERIFY_IDLE_FRACTION := 0.01
## A held deflection must be distinguishable from small center noise. Endpoint validation still
## requires a full sweep and adequate travel on both sides before accepting the channel.
const DIRECTION_THRESHOLD := 0.1
## A thumb pushing one stick to its stop also moves the other axis of that gimbal. Only movement above this share of
## the requested stick's own travel makes the assignment ambiguous.
const CROSSTALK_SHARE := 0.3
## Without a rest reading to compare with, a centre this far from mid-travel (share of the whole sweep) may be a stick
## still held to one side. The rest step is then repeated, and a heavily trimmed radio passes with its real rest.
const UNKNOWN_CENTRE_OFFSET := 0.1
## Likewise a LOW this far (share of the sweep) from the first value the throttle reported: it was not resting at LOW.
const UNKNOWN_LOW_OFFSET := 0.25
## Flight needs four steady axes; more may be ignored as unconnected channels.
const FLIGHT_AXES := 4

var step := 0
var error := ""
var profile := {}
var _rest := PackedFloat64Array()
var _lo := PackedFloat64Array()
var _hi := PackedFloat64Array()
var _direction_axis := -1
var _direction_sign := 0.0
var _used := {}
## Axes whose rest reading is not evidence. SDL reports nothing for an axis until it moves 1.25 % from its first value,
## and Godot reads 0.0 meanwhile: a throttle left LOW since it was plugged in looks centred (godot#105676).
var _rest_unknown := {}
## The first value each of those axes reported. SDL sends the resting value first, so it tells which end was LOW.
var _first_report := {}
## The step to continue with after the rest step was repeated, or 0; and how often the current step was refused.
var _resume_step := 0
var _refusals := 0
## Unconnected dongle channels that never hold still, ignored after a second confirmation with the sticks at rest.
var _floating := {}
var _rest_unstable := {}
var _preserved_smoke: Dictionary = {}
var _preserved_extra_aux: Dictionary = {}
## D6-ETX-07: who applies dual rates and the flap mix is the pilot's radio setup, not a measurement: a recalibrated
## profile keeps both owner fields (otherwise a simulated-rates radio would silently fall back to radio rates).
var _preserved_owners: Dictionary = {}
var aux_warning: String = ""
var aux_removals: Array[Dictionary] = []
var _window: Array[PackedFloat64Array] = []


func _init(existing_profile: Dictionary = {}) -> void:
	profile = { kind = "radio" }
	var clean := SmokeAux.sanitize_profile(existing_profile)
	for owner_field in ["rates_owner", "flap_elevator_mix_owner"]:
		if typeof(clean.get(owner_field)) == TYPE_STRING and str(clean.get(owner_field)) in ["simulator", "transmitter"]:
			_preserved_owners[owner_field] = str(clean.get(owner_field))
	var aux: Variant = clean.get("aux", {})
	if typeof(aux) == TYPE_DICTIONARY:
		var smoke: Variant = aux.get("smoke", {})
		if SmokeAux.valid_binding(smoke, SmokeAux.flight_axes(clean)):
			_preserved_smoke = smoke.duplicate(true)
		for channel_name in EXTRA_AUX_CHANNELS:
			if SmokeAux.valid_binding(aux.get(channel_name), SmokeAux.flight_axes(clean)):
				_preserved_extra_aux[channel_name] = aux[channel_name].duplicate(true)
	for a in [_rest, _lo, _hi]:
		a.resize(RcInput.AXES)


func done() -> bool:
	return step >= STEPS.size()


func prompt() -> String:
	return "" if done() else "%d/%d %s" % [step + 1, STEPS.size(), instruction()]


## The prompt changes within each centered-channel step after confirming direction.
func instruction() -> String:
	if done():
		return ""
	var name: String = STEPS[step]
	return str(OPPOSITE_PROMPTS[name]) if _direction_axis >= 0 else str(PROMPTS[name])


## Read-only presentation queries (UI-15-UX-01). They never change a step, a sweep or the profile.

## The function the current step calibrates ("rest", "throttle", "roll", "pitch", "yaw"), or "" when done.
func current_function() -> String:
	return "" if done() else str(STEPS[step])


## What the pilot is asked to do now: {function, direction, phase}. Phases: "rest" (direction "centre"), "sweep"
## (throttle, direction "full_low"), "hold" (held endpoint), "opposite" (opposite endpoint, then centre), "done".
func requested_target() -> Dictionary:
	if done():
		return { function = "", direction = "", phase = "done" }
	var name: String = STEPS[step]
	if name == "rest":
		return { function = name, direction = "centre", phase = "rest" }
	if name == "throttle":
		return { function = name, direction = "full_low", phase = "sweep" }
	if _direction_axis >= 0:
		return { function = name, direction = str(OPPOSITE_DIRECTIONS[name]), phase = "opposite" }
	return { function = name, direction = str(HELD_DIRECTIONS[name]), phase = "hold" }


## The raw axis assigned to `function` so far ("throttle", "roll", "pitch", "yaw"), or -1.
func assigned_axis(function: String) -> int:
	var channel: Variant = profile.get(function)
	return int(channel.get("axis", -1)) if typeof(channel) == TYPE_DICTIONARY else -1


## True once the rest sample has been taken (after the first step).
func has_rest() -> bool:
	return step > 0


## The rest reading of one raw axis (0.0 before the rest step or for an out-of-range axis).
func rest_value(axis: int) -> float:
	return _rest[axis] if has_rest() and axis >= 0 and axis < RcInput.AXES else 0.0


## The axis confirmed by the held direction of the current centred step, or -1.
func held_axis() -> int:
	return _direction_axis


## +1/−1 for the raw sign of the held (requested) direction, 0 before it is confirmed.
func held_sign() -> float:
	return _direction_sign


## The current step's measured sweep of one raw axis (the rest value when nothing moved yet).
func sweep_min(axis: int) -> float:
	return _lo[axis] if axis >= 0 and axis < RcInput.AXES else 0.0


func sweep_max(axis: int) -> float:
	return _hi[axis] if axis >= 0 and axis < RcInput.AXES else 0.0


## Feed the latest raw axes, once per tick.
func sample(axes: PackedFloat64Array) -> void:
	if not _valid_axis_sample(axes):
		error = "invalid axis sample; calibration needs ten finite axes in the -1…+1 range"
		_reset_sweep()
		return
	_window.append(axes.duplicate())
	if _window.size() > STABLE_SAMPLES:
		_window.pop_front()
	if step == 0 or done():
		return
	for i in _rest_unknown:
		if not _first_report.has(i) and axes[i] != 0.0:
			_first_report[i] = axes[i]
			_lo[i] = axes[i] # The sweep starts here, not at the 0.0 read while the axis was silent.
			_hi[i] = axes[i]
	for i in RcInput.AXES:
		if _rest_unknown.has(i) and not _first_report.has(i): continue
		var endpoint := stable_axis(i, ENDPOINT_SAMPLES)
		if endpoint.ok:
			_lo[i] = minf(_lo[i], endpoint.value)
			_hi[i] = maxf(_hi[i], endpoint.value)


## Median of the latest bounded window, only when its spread is small.
func stable_axis(axis: int, count: int = STABLE_SAMPLES) -> Dictionary:
	if axis < 0 or axis >= RcInput.AXES or count < 1 or count > STABLE_SAMPLES or _window.size() < count:
		return {"ok": false, "value": 0.0}
	var values: Array[float] = []
	for index in range(_window.size() - count, _window.size()):
		values.append(_window[index][axis])
	values.sort()
	if values.back() - values.front() > STABLE_SPREAD:
		return {"ok": false, "value": 0.0}
	return {"ok": true, "value": values[count >> 1]}


## The pilot pressed Enter. Returns true when the wizard finished. On a problem, sets `error` and stays on the step.
func advance(axes: PackedFloat64Array) -> bool:
	error = ""
	if done():
		return true
	if not _valid_axis_sample(axes):
		error = "invalid axis sample; calibration needs ten finite axes in the -1…+1 range"
		if step > 0:
			_reset_sweep()
		return false
	# Confirmation never counts as another observation. The owner must sample
	# each poll/tick once; a repeated button press cannot manufacture a window.
	if _window.is_empty():
		error = "Wait for the current radio reading before continuing."
		return false
	for i in RcInput.AXES:
		if step > 0 and not _floating.has(i) and absf(_window.back()[i] - axes[i]) > STABLE_SPREAD:
			error = "Wait for the current radio reading before continuing."
			return false
	if step == 0:
		if not _capture_rest():
			error = "Hold the sticks and throttle LOW still before continuing."
			return false
		if profile.has("throttle") and RcInput.normalize_throttle(_rest[profile.throttle.axis], profile.throttle) > 0.5:
			# Asked for LOW again, the throttle rests at its calibrated FULL: it was measured the wrong way round.
			for function: String in STEPS: profile.erase(function)
			_used.clear()
			_resume_step = 1
		_next()
		return false
	var name: String = STEPS[step]
	if name != "throttle" and _direction_axis < 0:
		_capture_direction(axes)
		return false
	var best := -1
	if name == "throttle":
		for i in RcInput.AXES:
			if not _used.has(i) and not _floating.has(i) and (best < 0 or _hi[i] - _lo[i] > _hi[best] - _lo[best]):
				best = i
	else:
		best = _direction_axis
	if best < 0 or _hi[best] - _lo[best] < MIN_SWEEP:
		_refuse("An already assigned axis moved. Restart calibration and check each requested stick." if _assigned_axis_moved() else "no stick moved enough (need a full sweep); try again")
		return false
	var other_limit := maxf(OTHER_AXIS_THRESHOLD, CROSSTALK_SHARE * (_hi[best] - _lo[best]))
	for i in RcInput.AXES:
		if i == best or _floating.has(i):
			continue
		if _hi[i] - _lo[i] >= other_limit or absf(axes[i] - _rest[i]) >= OTHER_AXIS_THRESHOLD:
			_refuse("More than one axis moved. Move only the requested stick; check transmitter mixes, then try again.")
			return false
	var returned := stable_axis(best)
	if not returned.ok:
		error = "Hold the stick still at LOW before continuing." if name == "throttle" else "Hold the stick still at centre before continuing."
		return false
	var lo := _lo[best]
	var hi := _hi[best]
	# With no rest reading, this return to LOW or centre is the first real one of this stick at rest.
	var rest: float = returned.value if _rest_unknown.has(best) else _rest[best]
	if name == "throttle":
		# The pilot started at LOW (the rest reading): whichever end is nearer rest is idle.
		# A silent throttle first reports near its resting place. If that was the other end, this may be FULL, and
		# accepting it would reverse the throttle.
		if absf(float(returned.value) - rest) > REST_AGREEMENT or minf(absf(rest - lo), absf(rest - hi)) > REST_AGREEMENT \
				or (_rest_unknown.has(best) and absf(rest - _first_report[best]) > UNKNOWN_LOW_OFFSET * (hi - lo)):
			_refuse("Return throttle to LOW before continuing; then try again.")
			return false
		var inverted := absf(rest - hi) < absf(rest - lo)
		# Of the two LOW readings keep the one nearer FULL, so a worn throttle still reads 0 % at either.
		if inverted: hi = minf(returned.value, rest)
		else: lo = maxf(returned.value, rest)
		profile.throttle = { axis = best, invert = inverted, min = lo, center = lo, max = hi }
	else:
		var c: float = 0.5 * (float(returned.value) + rest)
		if c - lo < 0.2 * (hi - lo) or hi - c < 0.2 * (hi - lo) or absf(float(returned.value) - rest) > REST_AGREEMENT \
				or (_rest_unknown.has(best) and absf(c - 0.5 * (lo + hi)) > UNKNOWN_CENTRE_OFFSET * (hi - lo)):
			_refuse("the stick did not return to centre before you continued (or moved only one way); try again")
			return false
		# The captured held direction is positive: aileron RIGHT, elevator BACK, rudder RIGHT.
		profile[name] = { axis = best, invert = _direction_sign < 0.0, min = lo, center = c, max = hi }
	_rest[best] = rest
	_rest_unknown.erase(best)
	_used[best] = true
	_next()
	return done()


## Refuses the current attempt. When an axis without a rest reading has reported meanwhile, or one ignored as floating
## now holds still, its real rest can be measured: the pilot repeats the rest step, then continues with this one. So does
## a second refusal in a row, because a stick held away at the rest step would otherwise block this one for ever.
func _refuse(message: String) -> void:
	error = message
	_refusals += 1
	var measurable := _refusals > 1 or _rest_unknown.keys().any(func(axis: int) -> bool: return _first_report.has(axis)) \
		or _floating.keys().any(func(axis: int) -> bool: return bool(stable_axis(axis).ok))
	if measurable:
		_resume_step = step
		step = 0
		_refusals = 0
		_rest_unstable = {}
	_reset_sweep()


## The rest step. An axis that is still moving is refused once, so the pilot can settle the sticks. If it is moving
## at the next confirmation too, while four others hold still, it is an unconnected channel and is ignored.
func _capture_rest() -> bool:
	var readings := {}
	var unstable := {}
	for i in RcInput.AXES:
		var neutral := stable_axis(i)
		if neutral.ok: readings[i] = neutral.value
		else: unstable[i] = true
	for i in unstable:
		if _window.size() < STABLE_SAMPLES or not _rest_unstable.has(i) or readings.size() < FLIGHT_AXES:
			if _window.size() >= STABLE_SAMPLES:
				_rest_unstable = unstable
			return false
	_floating = unstable
	_rest_unknown.clear()
	_first_report.clear()
	for i in readings:
		_rest[i] = readings[i]
		if readings[i] == 0.0: _rest_unknown[i] = true
	return true


## Confirm the axis and sign from the currently held requested direction, not from a later larger sweep.
func _capture_direction(axes: PackedFloat64Array) -> void:
	var best := -1
	for i in RcInput.AXES:
		if not _used.has(i) and not _floating.has(i) and absf(axes[i] - _rest[i]) >= DIRECTION_THRESHOLD \
				and (best < 0 or absf(axes[i] - _rest[i]) > absf(axes[best] - _rest[best])):
			best = i
	if best < 0:
		_refuse("An already assigned axis moved. Restart calibration and check each requested stick." if _assigned_axis_moved() else "Hold the requested direction away from centre before continuing; then try again.")
		return
	var held := stable_axis(best)
	if not held.ok:
		error = "Hold the requested direction still before continuing."
		return
	var held_limit := clampf(CROSSTALK_SHARE * absf(axes[best] - _rest[best]), DIRECTION_THRESHOLD, OTHER_AXIS_THRESHOLD)
	for i in RcInput.AXES:
		if i == best or _floating.has(i):
			continue
		if _hi[i] - _lo[i] >= OTHER_AXIS_THRESHOLD or absf(axes[i] - _rest[i]) >= held_limit:
			_refuse("More than one axis moved. Move only the requested stick; check transmitter mixes, then try again.")
			return
	var direction := signf(float(held.value) - _rest[best])
	# Only the explicitly held endpoint and subsequent opposite sweep form the accepted range.
	_reset_sweep()
	_direction_axis = best
	_direction_sign = direction
	_lo[best] = minf(_lo[best], held.value)
	_hi[best] = maxf(_hi[best], held.value)


func _assigned_axis_moved() -> bool:
	for axis in _used:
		if _hi[axis] - _lo[axis] >= MIN_SWEEP:
			return true
	return false


func _next() -> void:
	step = maxi(step + 1, _resume_step)
	_resume_step = 0
	_refusals = 0
	_reset_sweep()
	if done():
		_preserve_smoke_if_clear()


func _reset_sweep() -> void:
	_direction_axis = -1
	_direction_sign = 0.0
	_window.clear()
	for i in RcInput.AXES:
		_lo[i] = _first_report[i] if _rest_unknown.has(i) and _first_report.has(i) else _rest[i]
		_hi[i] = _lo[i]


static func _valid_axis_sample(axes: PackedFloat64Array) -> bool:
	if axes.size() != RcInput.AXES:
		return false
	for value in axes:
		if not is_finite(value) or value < -1.0 or value > 1.0:
			return false
	return true


## Saves a profile for a device. Sections are keyed by an MD5 of the device key (ConfigFile-safe).
static func save_profile(path: String, device_key: String, p: Dictionary) -> Error:
	var clean := SmokeAux.sanitize_profile(p)
	if device_key.is_empty() or not valid(clean):
		return ERR_INVALID_DATA
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(path)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		return err # Do not overwrite other devices when the existing file cannot be read.
	var section := device_key.md5_text()
	cfg.set_value(section, "device_key", device_key)
	cfg.set_value(section, "profile", clean)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path).get_base_dir())
	return cfg.save(path)


## The saved profile for a device, or {} if none (or the file is unreadable).
static func load_profile(path: String, device_key: String) -> Dictionary:
	if device_key.is_empty():
		return {}
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return {}
	var section := device_key.md5_text()
	var identity: Variant = cfg.get_value(section, "device_key", "")
	if typeof(identity) != TYPE_STRING or identity != device_key:
		return {}
	var p = cfg.get_value(section, "profile", {})
	return SmokeAux.sanitize_profile(p) if valid(p) else {}


## Saves only the optional smoke binding in the existing per-device section.
## Gamepad AUX never enters or weakens the radio flight-profile schema.
static func save_smoke_binding(path: String, device_key: String, binding: Variant) -> Error:
	if device_key.is_empty() or not SmokeAux.valid_binding(binding):
		return ERR_INVALID_DATA
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(path)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		return err # Never overwrite another device's settings when storage is unreadable.
	var section := device_key.md5_text()
	if cfg.has_section(section):
		var identity: Variant = cfg.get_value(section, "device_key", "")
		if typeof(identity) != TYPE_STRING or identity != device_key:
			return ERR_INVALID_DATA
	cfg.set_value(section, "device_key", device_key)
	cfg.set_value(section, "smoke_binding", binding.duplicate(true))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path).get_base_dir())
	return cfg.save(path)


## The device's valid smoke binding, or {} if it is unknown or storage is unreadable/corrupt.
static func load_smoke_binding(path: String, device_key: String) -> Dictionary:
	if device_key.is_empty():
		return {}
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return {}
	var section := device_key.md5_text()
	var identity: Variant = cfg.get_value(section, "device_key", "")
	if typeof(identity) != TYPE_STRING or identity != device_key:
		return {}
	var binding: Variant = cfg.get_value(section, "smoke_binding", {})
	return binding.duplicate(true) if SmokeAux.valid_binding(binding) else {}


func _preserve_smoke_if_clear() -> void:
	profile.merge(_preserved_owners, true)
	var extra: Dictionary = {}
	for channel_name in _preserved_extra_aux:
		if SmokeAux.valid_binding(_preserved_extra_aux[channel_name], SmokeAux.flight_axes(profile)):
			extra[channel_name] = _preserved_extra_aux[channel_name].duplicate(true)
		else:
			_record_aux_removal(channel_name, _preserved_extra_aux[channel_name])
	if not extra.is_empty(): profile["aux"] = extra
	if _preserved_smoke.is_empty():
		return
	if SmokeAux.valid_binding(_preserved_smoke, SmokeAux.flight_axes(profile)):
		if not profile.has("aux"): profile["aux"] = {}
		profile.aux["smoke"] = _preserved_smoke.duplicate(true)
		return
	_record_aux_removal("smoke", _preserved_smoke)


func _record_aux_removal(channel_name: String, binding: Dictionary) -> void:
	aux_removals.append({"channel": channel_name, "axis": int(binding.get("axis", -1)), "binding": binding.duplicate(true)})
	var message := "Existing %s control on axis %d overlaps a newly calibrated flight axis; reassign it." % [channel_name, int(binding.get("axis", -1))]
	aux_warning += (" " if not aux_warning.is_empty() else "") + message


## Persisted wizard profiles are radios; the built-in gamepad rate profile is not a calibration.
## Reject the whole profile before it reaches RcInput. Throttle ignores center, so its endpoints are allowed;
## centred sticks require min < center < max. Do not coerce malformed types into plausible control mappings.
static func valid(p: Variant) -> bool:
	if typeof(p) != TYPE_DICTIONARY:
		return false
	if typeof(p.get("kind")) != TYPE_STRING or p.kind != "radio":
		return false
	var used_axes: Dictionary = {}
	for name in ["throttle", "roll", "pitch", "yaw"]:
		var ch: Variant = p.get(name)
		if typeof(ch) != TYPE_DICTIONARY:
			return false
		if typeof(ch.get("axis")) != TYPE_INT or typeof(ch.get("invert")) != TYPE_BOOL:
			return false
		var axis: int = ch.axis
		if axis < 0 or axis >= RcInput.AXES or used_axes.has(axis):
			return false
		used_axes[axis] = true
		for key in ["min", "center", "max"]:
			var value: Variant = ch.get(key)
			if not (typeof(value) in [TYPE_INT, TYPE_FLOAT]):
				return false
			if not is_finite(float(value)) or float(value) < -1.0 or float(value) > 1.0:
				return false
		if ch.min >= ch.max or ch.center < ch.min or ch.center > ch.max:
			return false
		if name != "throttle" and (ch.center == ch.min or ch.center == ch.max):
			return false
	return true
