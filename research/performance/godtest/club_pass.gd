extends RefCounted
## Experimental calm Stik return. Coordinates are relative to the pavilion,
## except for the range guard which always uses the field's pilot station.
const PROFILE := "experimental-god-stik-club-v1"
const LIMIT_M := 220.0
const ALTITUDE_M := 40.0

var pitch_trim := 0.0
var station: Dictionary
var north: float
var east: float
var stage := "departure"
var gates: Array[Dictionary] = []
var max_range := 0.0
var min_range := INF
var stable_ticks := 0
var reason := ""
var heading := 0.0
var turn := 0.0
var last_course := PI / 2.0
var last_tick := -4
var previous_north := 0.0
var previous_east := 0.0
var last_agl := 0.0
var first_support := -1
var first_clear := -1


func configure(pilot: Dictionary, pavilion: Array) -> bool:
	if not pilot.has("north") or not pilot.has("east") or pavilion.size() < 2:
		return false
	for value: Variant in [pilot.north, pilot.east, pavilion[0], pavilion[1]]:
		if not (value is int or value is float) or not is_finite(float(value)): return false
	station = pilot
	north = pavilion[0]
	east = pavilion[1]
	# This profile is calibrated for the eastbound runway and a south-facing view.
	return absf(east - station.east) < 1.0 and absf(north - station.north + 22.0) < 1.0


func _gate(name: String, tick: int, dn: float, de: float, agl: float) -> void:
	stage = name
	gates.append({leg = name, tick = tick, north_m = dn, east_m = de, agl_m = agl})


func step(state: PackedFloat64Array, velocity: PackedFloat64Array, agl: float, roll: float, speed: float,
		tick: int, wheels: bool) -> void:
	if not reason.is_empty() or stage == "complete": return
	var dn := state[0] - north
	var de := state[1] - east
	if tick != last_tick + 4 or not is_finite(agl) or not is_finite(speed) or not is_finite(roll) \
			or not is_finite(dn) or not is_finite(de) or not is_finite(velocity[0]) \
			or not is_finite(velocity[1]) or not is_finite(velocity[2]):
		reason = "invalid club sample or tick gap"
		return
	# A metre per sample allows 60 m/s, twice the observed departure speed.
	if last_tick >= 0 and (pow(dn - previous_north, 2) + pow(de - previous_east, 2) + pow(agl - last_agl, 2)) > 1.0:
		reason = "club position discontinuity"
		return
	last_tick = tick
	previous_north = dn
	previous_east = de
	last_agl = agl
	var distance := sqrt((state[0] - float(station.north)) ** 2 + (state[1] - float(station.east)) ** 2)
	max_range = maxf(max_range, distance)
	if max_range > LIMIT_M or tick > 60 * 240:
		reason = "club range limit exceeded" if max_range > LIMIT_M else "club flight deadline reached"
		return
	if stage == "departure":
		if wheels:
			if first_support < 0: first_support = tick
			first_clear = -1
		elif first_support >= 0 and first_clear < 0:
			first_clear = tick
		if first_clear < 0 or tick - first_clear < 120 or agl < 15.0 or velocity[2] >= 0.0: return
		_gate("outbound", tick, dn, de, agl)
	if wheels or agl < 10.0:
		reason = "club pass clearance lost"
		return
	# Bounded integral of the height error at the pilot's 60 Hz update rate.
	pitch_trim = clampf(pitch_trim + (ALTITUDE_M - agl) * 0.000012, -0.12, 0.12)
	min_range = minf(min_range, distance)
	var course := atan2(velocity[1], velocity[0])
	turn += wrapf(course - last_course, -PI, PI)
	last_course = course
	if stage == "outbound":
		heading = PI / 2.0
		if de < 110.0: return
		_gate("turn", tick, dn, de, agl)
	if stage == "turn":
		heading = course + 1.0
		if turn < 2.9: return
		if dn >= 0.0 or de <= 32.0:
			reason = "right turn missed the return corridor"
			return
		_gate("return", tick, dn, de, agl)
	# Look ahead on the westbound leg and bleed off the intercept angle.
	heading = -PI / 2.0 - atan2(dn, 32.0)
	if stage == "return" and de <= 32.0:
		_gate("entry", tick, dn, de, agl)
	if stage == "entry" and de <= 0.0:
		_gate("overhead", tick, dn, de, agl)
		if absf(dn) > 3.5 or agl < 30.0 or agl > 60.0 or velocity[1] >= 0.0:
			reason = "missed westbound pavilion gate"
			return
	if stage == "overhead" and de < -24.0:
		_gate("exit", tick, dn, de, agl)
	if stage == "exit":
		var steady := absf(roll) < 0.15 and absf(velocity[2]) < 1.2 and absf(dn) < 5.0 and speed > 12.0
		stable_ticks = stable_ticks + 4 if steady else 0
		if stable_ticks >= 6 * 240: _gate("complete", tick, dn, de, agl)


func receipt() -> Dictionary:
	return {profile = PROFILE, leg = stage, gates = gates, max_range_m = max_range, min_airborne_range_m = min_range if is_finite(min_range) else null,
		turn_rad = turn, stable_ticks = stable_ticks, support_tick = first_support, separation_tick = first_clear}
