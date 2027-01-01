extends RefCounted
## Uncalibrated maneuvers for any airplane: a fast pass over the field, a climb and a stunt sequence.
## The stunts hold plain stick positions. They look for faults, stalls that never end and slow frames; an airplane that
## cannot complete a loop is a result to read, not a failure. The flight fails when it cannot recover or gets too low.

const M := preload("res://physics/math3d.gd")
const PROFILE := "experimental-god-workout-v1"
const PHASES := ["full_throttle", "high_climb", "stunts"]
const PASS_AGL_M := 40.0
const PASS_LIMIT_S := 90.0
## Height of the turn back to the field: clear of the tallest trees around it.
const TURN_AGL_M := 60.0
const PASS_NEAR_M := 300.0
const CLIMB_AGL_M := 250.0
const CLIMB_LIMIT_S := 120.0
const TURN_HOME_M := 250.0
const CEILING_M := 320.0
const STUNT_FLOOR_M := 35.0
const STUNT_ENTRY_M := 200.0
## Seconds of cruise flight to stay above the ground: a jet needs about 160 m to leave a spin and pull out of the dive.
const STUNT_ENTRY_S := 5.5
const RECOVERY_LIMIT_S := 25.0
const RECOVERY_HOLD_S := 1.0
## Let go of the sticks this long before opposing a spin: full down elevator keeps the jet tumbling after a snap roll.
const RELEASE_S := 5.0
## Time to fly home and climb back to the entry height between two stunts; a weak airplane then starts lower.
const REGAIN_LIMIT_S := 30.0
## `turn` is the body axis (0 roll, 1 pitch) whose full rotation ends the stunt; otherwise it ends at `limit_s`.
const STUNTS := [
	{id = "roll_right", sticks = {roll = 1.0, pitch = 0.0, yaw = 0.0, throttle = 0.7}, turn = 0, limit_s = 6.0},
	{id = "roll_left", sticks = {roll = -1.0, pitch = 0.0, yaw = 0.0, throttle = 0.7}, turn = 0, limit_s = 6.0},
	{id = "loop", sticks = {roll = 0.0, pitch = 0.7, yaw = 0.0, throttle = 1.0}, turn = 1, limit_s = 12.0},
	{id = "inverted", sticks = {roll = 0.0, pitch = -0.2, yaw = 0.0, throttle = 0.7}, turn = -1, limit_s = 4.0},
	{id = "snap", sticks = {roll = 1.0, pitch = 1.0, yaw = 1.0, throttle = 0.6}, turn = -1, limit_s = 1.5},
	{id = "spin", sticks = {roll = 0.0, pitch = 1.0, yaw = 1.0, throttle = 0.0}, turn = -1, limit_s = 4.0},
	{id = "dive", sticks = {roll = 0.0, pitch = -0.35, yaw = 0.0, throttle = 1.0}, turn = -1, limit_s = 2.5},
]

var kind := ""
var done := false
var reason := ""
var seconds := 10.0
var elapsed := 0.0
var heading := 0.0
var base_speed := 15.0
var over_field := false
var reached := false
var held := 0.0
var peak_speed := 0.0
var min_speed := INF
var peak_agl := 0.0
var min_agl := INF
var stunt_min_agl := INF
var peak_rates := [0.0, 0.0, 0.0]
var results: Array[Dictionary] = []
var index := -1
var recovering := true
var stage_s := 0.0
var level_s := -1.0
var climb_rate := 0.0
var lift_trim := 0.0
var last_agl := INF
var turned := 0.0


func start(name_value: String, state: PackedFloat64Array, heading_rad: float, cruise_mps: float, sample_s: float) -> void:
	kind = name_value
	heading = heading_rad
	base_speed = cruise_mps
	seconds = sample_s
	index = -1
	peak_agl = -state[2]


## One control update. `guide` is the pilot's wings-level guidance: (heading, height above ground, speed) -> sticks.
func step(guide: Callable, state: PackedFloat64Array, euler: PackedFloat64Array, agl: float, speed: float, dt: float) -> Dictionary:
	elapsed += dt
	stage_s += dt
	if is_finite(last_agl) and dt > 0.0: climb_rate = (agl - last_agl) / dt
	last_agl = agl
	peak_speed = maxf(peak_speed, speed)
	min_speed = minf(min_speed, speed)
	peak_agl = maxf(peak_agl, agl)
	min_agl = minf(min_agl, agl)
	stunt_min_agl = minf(stunt_min_agl, agl)
	for axis: int in 3: peak_rates[axis] = maxf(peak_rates[axis], absf(rad_to_deg(state[10 + axis])))
	var distance := sqrt(state[0] * state[0] + state[1] * state[1])
	if kind == "full_throttle": return _pass(guide, state, euler, agl, distance, dt)
	if distance > TURN_HOME_M and (kind == "high_climb" or level_s >= 0.0): heading = atan2(-state[1], -state[0])
	if kind == "high_climb": return _climb(guide, state, euler, agl, speed, dt)
	return _stunt(guide, state, euler, agl, speed, dt)


## The shared guidance holds the cruise pitch, which balloons at full speed and dives after an upset. This holds height
## with the climb rate instead, and waits for the wings before it pulls.
func _hold_height(guide: Callable, state: PackedFloat64Array, euler: PackedFloat64Array, agl: float, target: float, speed: float) -> Dictionary:
	var packet: Dictionary = guide.call(heading, target, base_speed)
	var sink := clampf((target - agl) * 0.25, -8.0, maxf(5.0, 0.2 * base_speed)) - climb_rate
	var pitch := clampf(euler[1] + sink / maxf(speed, 8.0), -0.45, 0.35)
	var wings := clampf(cos(euler[2]), 0.0, 1.0)
	packet.pitch = clampf((1.1 * (pitch - euler[1])) * wings - 0.12 * state[11], -0.5, 0.6)
	return packet


func _pass(guide: Callable, state: PackedFloat64Array, euler: PackedFloat64Array, agl: float, distance: float, dt: float) -> Dictionary:
	if distance > 120.0 and not over_field: heading = atan2(-state[1], -state[0])
	elif distance <= 120.0: over_field = true
	var speed := sqrt(state[3] * state[3] + state[4] * state[4] + state[5] * state[5])
	var target := PASS_AGL_M if distance < PASS_NEAR_M else TURN_AGL_M
	var packet := _hold_height(guide, state, euler, agl, target, speed)
	packet.throttle = 1.0
	# A steep turn needs more lift than level flight; without this slow correction a fast airplane sinks into the trees.
	lift_trim = clampf(lift_trim + 0.8 * (clampf((target - agl) * 0.25, -8.0, 5.0) - climb_rate) / maxf(speed, 8.0) * dt, -0.3, 0.3)
	packet.pitch = clampf(packet.pitch + lift_trim, -0.5, 0.6)
	# The shared 26 degrees of bank would carry a jet out of sight before it came round.
	var bank := clampf(wrapf(heading - euler[0], -PI, PI) * 1.4, -0.9, 0.9)
	packet.roll = clampf(1.8 * (bank - euler[2]) - 0.35 * state[10], -1.0, 1.0)
	reached = over_field
	done = (over_field and distance > 150.0 and elapsed >= seconds) or elapsed >= PASS_LIMIT_S
	return packet


func _climb(guide: Callable, state: PackedFloat64Array, euler: PackedFloat64Array, agl: float, speed: float, dt: float) -> Dictionary:
	reached = reached or agl >= CLIMB_AGL_M
	var packet := _hold_height(guide, state, euler, agl, CLIMB_AGL_M, speed)
	if not reached:
		# Trade only the speed above the cruise trim for height, so a weak motor climbs shallow instead of stalling.
		var target := clampf(0.10 + 0.06 * (speed - 0.95 * base_speed), -0.05, 0.7)
		packet.pitch = clampf(0.7 * (target - euler[1]) - 0.12 * state[11], -0.6, 0.6)
		packet.throttle = 1.0
	else: held += dt
	done = held >= 4.0 or elapsed >= CLIMB_LIMIT_S
	return packet


func _stunt(guide: Callable, state: PackedFloat64Array, euler: PackedFloat64Array, agl: float, speed: float, dt: float) -> Dictionary:
	if agl < STUNT_FLOOR_M:
		reason = "below %.0f m after %s" % [STUNT_FLOOR_M, STUNTS[index].id if index >= 0 else "entry"]
	if recovering: return _recover(guide, state, euler, agl, speed, dt)
	var stunt: Dictionary = STUNTS[index]
	var packet: Dictionary = stunt.sticks.duplicate()
	if stunt.turn >= 0: turned += state[10 + stunt.turn] * dt
	if stunt.id == "loop":
		# Ease the pull before the stall, as a person does: a jet held there rolls out of the loop instead.
		packet.pitch = clampf(4.0 * (0.27 - atan2(state[5], state[3])), 0.0, packet.pitch)
	elif stunt.id == "inverted":
		# Roll to inverted first, then hold it there.
		var error := wrapf(PI - euler[2], -PI, PI)
		packet.roll = clampf(1.8 * error - 0.35 * state[10], -1.0, 1.0)
		# A steady push points a fast airplane straight up, so hold the nose just above the horizon.
		if absf(error) < 0.4:
			turned += dt
			packet.pitch = clampf(-0.05 - 1.2 * (0.08 - euler[1]), -0.3, 0.05)
	var finished: bool = absf(turned) >= TAU - 0.15 if stunt.turn >= 0 else (turned >= 2.0 if stunt.id == "inverted" else stage_s >= stunt.limit_s)
	if finished or stage_s >= stunt.limit_s:
		results[index].merge({completed = finished, seconds = stage_s, exit_speed_mps = speed, exit_agl_m = agl,
			turned = turned, peak_rates_dps = peak_rates.duplicate()})
		recovering = true
		stage_s = 0.0
		held = 0.0
	return packet


func _recover(guide: Callable, state: PackedFloat64Array, euler: PackedFloat64Array, agl: float, speed: float, dt: float) -> Dictionary:
	var entry := maxf(STUNT_ENTRY_M, STUNT_ENTRY_S * base_speed)
	if level_s < 0.0:
		var level := absf(euler[2]) < 0.6 and absf(euler[1]) < 0.45 and absf(state[10]) < 0.8 and speed > 0.7 * base_speed
		held = held + dt if level else 0.0
		if held >= RECOVERY_HOLD_S:
			level_s = stage_s
			if index >= 0: results[index].merge({recovery_s = stage_s, height_lost_m = results[index].entry_agl_m - stunt_min_agl})
		elif stage_s > RECOVERY_LIMIT_S:
			reason = "did not fly level within %.0f s after %s" % [RECOVERY_LIMIT_S, STUNTS[index].id if index >= 0 else "entry"]
	elif index + 1 == STUNTS.size():
		done = true
		reached = results.all(func(r: Dictionary) -> bool: return r.completed)
	elif agl >= entry and agl <= entry + CEILING_M - STUNT_ENTRY_M and absf(euler[2]) < 0.35 and absf(euler[1]) < 0.35 or stage_s - level_s > REGAIN_LIMIT_S:
		_enter(agl, speed)
	var packet := _hold_height(guide, state, euler, agl, entry + CLIMB_AGL_M - STUNT_ENTRY_M, speed)
	var alpha := atan2(state[5], state[3])
	if absf(alpha) > 0.5 or level_s < 0.0 and (speed < 0.6 * base_speed or absf(state[12]) > 1.5 and speed < 1.2 * base_speed):
		# Spinning or stalled (a fast turn is a spiral dive, which needs the ailerons): power off and let go, then rudder against the rotation and nose down until it flies again.
		var oppose := 1.0 if level_s >= 0.0 or stage_s > RELEASE_S else 0.0
		packet = {roll = 0.0, pitch = -oppose if alpha > 0.0 else 0.0, yaw = oppose * clampf(-state[12], -1.0, 1.0), throttle = 0.0}
	else:
		# Ease the pull near the stall and keep the rudder gentle, or the dive ends in one new stall after another.
		packet.pitch = minf(packet.pitch, clampf(3.0 * (0.20 - alpha), -0.5, 0.6))
		if level_s < 0.0: packet.yaw = clampf(0.3 * packet.yaw, -0.3, 0.3)
		if euler[1] < -0.3: packet.throttle = 0.0
	return packet


func _enter(agl: float, speed: float) -> void:
	index += 1
	level_s = -1.0
	results.append({id = STUNTS[index].id, entry_agl_m = agl, entry_speed_mps = speed})
	recovering = false
	stage_s = 0.0
	turned = 0.0
	stunt_min_agl = agl
	peak_rates = [0.0, 0.0, 0.0]


func receipt() -> Dictionary:
	return {profile = PROFILE, kind = kind, reached = reached, elapsed_sim_s = elapsed, cruise_mps = base_speed,
		peak_speed_mps = peak_speed, min_speed_mps = min_speed if is_finite(min_speed) else 0.0, peak_agl_m = peak_agl,
		min_agl_m = min_agl if is_finite(min_agl) else 0.0, stunts = results.duplicate(true)}
