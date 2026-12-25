# FT-07 (card v7): what a club pilot asks next. Can it hang on the propeller, fly slowly with the nose high, slip into a
# crosswind landing? Does it level itself when the sticks are released in a turn? How far does a gust move it? How long
# does the tank or the battery last? Appended after the v6 tests, which run exactly as before. Same rules as
# card_character.gd: every number in PARAMS can be set with --params, and the notes say when a pilot missed the target.
extends RefCounted

const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const P := preload("pilot.gd")
const Character := preload("card_character.gd")

const DT := 1.0 / 240.0
# Aileron gains in the propeller's wake: stick per rad and per rad/s. The nose loops keep the scheduled gains.
const HANG_ROLL := 0.4
const HANG_DAMP := 0.08

const PARAMS := {
	hover = {
		seconds = { value = 12.0, min = 4.0, max = 40.0, unit = "s", what = "time hanging on the propeller" },
		release_s = { value = 2.0, min = 0.5, max = 5.0, unit = "s", what = "time with the ailerons released at the end" } },
	harrier = {
		pitches_deg = { value = [30.0, 45.0], min = 15.0, max = 75.0, unit = "deg", what = "nose attitude of each level high-alpha pass" },
		seconds = { value = 14.0, min = 8.0, max = 40.0, unit = "s", what = "time in each pass; the last 5 s are measured" } },
	sideslip = {
		rudders = { value = [0.25, 0.5, 1.0], min = 0.05, max = 1.0, unit = "stick", what = "rudder held in each slip" },
		speed_vs = { value = 1.4, min = 1.2, max = 3.0, unit = "x Vs", what = "speed of the slips" } },
	bank_release = {
		banks_deg = { value = [20.0, 40.0], min = 5.0, max = 60.0, unit = "deg", what = "bank where all the sticks are released" } },
	gust = {
		speed_mps = { value = 3.0, min = 0.5, max = 8.0, unit = "m/s", what = "peak speed of the gust" },
		duration_s = { value = 1.0, min = 0.5, max = 5.0, unit = "s", what = "length of the gust, 1-cos shape" } },
	endurance = {
		speeds_vs = { value = [1.3, 1.6, 2.0, 2.5, 3.0], min = 1.1, max = 6.0, unit = "x Vs", what = "level speeds flown" },
		reserve = { value = 0.2, min = 0.0, max = 0.5, unit = "0-1", what = "share of the tank or battery kept for landing" } },
}


static func _deg(x: float, step := 0.1) -> float:
	return snappedf(rad_to_deg(x), step)


## Elevator and rudder that hold the nose on an earth direction, with an integrator in each body axis and twice the usual
## rate damping: at these speeds the air itself damps almost nothing.
static func _hold_nose(s: PackedFloat64Array, want: PackedFloat64Array, k: float, st: Dictionary) -> PackedFloat64Array:
	var w := P.to_body(s, want)
	var i_pitch := P._integrate(st, "nose_pitch_i", 1.5 * k * atan2(-w[2], w[0]), DT, 1.0)
	var i_yaw := P._integrate(st, "nose_yaw_i", 1.5 * k * atan2(w[1], w[0]), DT, 1.0)
	return P.point_nose(s, want, k, PackedFloat64Array([i_pitch - 0.6 * k * s[RB.RATE + 1], i_yaw - 0.6 * k * s[RB.RATE + 2]]))


## The throttle whose static thrust carries the weight, by halving; 1.0 when none does.
static func _hang_throttle(ft) -> float:
	var low := 0.0
	var high := 1.0
	for i in 30:
		var mid := 0.5 * (low + high)
		if Character._thrust_ratio(ft, mid, 0.0) < 1.0:
			low = mid
		else:
			high = mid
	return high


# --- High alpha ---------------------------------------------------------------------------------------------------

## The prop hang. A pull from level flight to the vertical, then the throttle holds the height and the nose leans against
## the drift. The ailerons hold the wings against the torque; at the end they are released, which gives the torque roll.
## Skipped when the static thrust does not carry the weight, or the model has no propeller wake for the tail to work in.
static func hover(ft) -> Dictionary:
	if ft.flight_mass <= 0.0:
		ft.flight_mass = ft.session.sim.mass
	var ratio: float = Character._thrust_ratio(ft, 1.0, 0.0)
	if not is_finite(ratio) or ratio < 1.05:
		return ft._result(false, {}, ["static thrust is %.2f of the weight: it cannot hang on the propeller" % ratio], { skipped = true })
	var wake := str(ft.session.trace_meta().get("propwash_model", "none"))
	if not wake.contains("tail"):
		return ft._result(false, {}, ["this aircraft's model has no propeller wake over the tail, so a hover would test the model and not the aircraft"], { skipped = true })
	var hang := _hang_throttle(ft)
	var hold: float = ft.param("hover", "seconds")
	var release: float = ft.param("hover", "release_s")
	var flight: Dictionary = ft._fly("hover", { speed = ft.v_start, altitude = 150.0 }, hold + release + 25.0, func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
		var k := P.schedule(s, ft.v_start)
		var plane := Character._hold_plane(s, k, ctx)
		if not ctx.has("up_t"):
			if P.nose_elevation(s) < deg_to_rad(80.0):
				return { roll = plane[0], pitch = P.alpha_hold(s, ft.a1 - deg_to_rad(3.0), k, ctx, DT), yaw = plane[1], throttle = maxf(hang, float(ctx.start_throttle)) }
			ctx.up_t = t
		var v := P.to_earth(s, M.v3(s[RB.VEL], s[RB.VEL + 1], s[RB.VEL + 2]))
		var climb := -v[2]
		if not ctx.has("hang_t") and absf(climb) < 1.0:
			ctx.hang_t = t
			ctx.hang_alt = P.altitude(s)
			ctx.hang_pos = [s[RB.POS], s[RB.POS + 1]]
		# Lean against the drift; once hanging, also come back to the spot, as a pilot does.
		var lean := [clampf(-0.05 * v[0], -0.25, 0.25), clampf(-0.05 * v[1], -0.25, 0.25)]
		var throttle: float = hang - 0.08 * climb
		if ctx.has("hang_t"):
			for i in 2:
				lean[i] = clampf(lean[i] - 0.01 * (s[RB.POS + i] - float(ctx.hang_pos[i])), -0.25, 0.25)
			var low_by: float = float(ctx.hang_alt) - P.altitude(s)
			throttle += 0.03 * low_by + 0.02 * P._integrate(ctx, "hang_i", low_by, DT, 10.0)
		else:
			throttle = maxf(throttle, 0.6 * hang) # slow down on part throttle: the wake is what the tail steers with
		var length := sqrt(1.0 + lean[0] ** 2 + lean[1] ** 2)
		var sticks := _hold_nose(s, M.v3(lean[0] / length, lean[1] / length, -1.0 / length), k, ctx)
		if ctx.has("hang_t") and t > float(ctx.hang_t) + 3.0 and not ctx.has("free_t"):
			ctx.lean_max = maxf(float(ctx.get("lean_max", 0.0)), PI / 2.0 - P.nose_elevation(s))
			ctx.off_max = maxf(float(ctx.get("off_max", 0.0)), absf(P.altitude(s) - float(ctx.hang_alt)))
			ctx.drift_max = maxf(float(ctx.get("drift_max", 0.0)), sqrt((s[RB.POS] - ctx.hang_pos[0]) ** 2 + (s[RB.POS + 1] - ctx.hang_pos[1]) ** 2))
			if t > float(ctx.hang_t) + 3.0 + hold:
				ctx.free_t = t
		var wing := P.to_body(s, ctx.plane)
		var turned := atan2(wing[2], wing[1])
		var roll := clampf(HANG_ROLL * turned - HANG_DAMP * s[RB.RATE] + P._integrate(ctx, "hang_roll_i", HANG_ROLL * turned, DT, 1.0), -1.0, 1.0)
		return { roll = 0.0 if ctx.has("free_t") else roll, pitch = sticks[0], yaw = sticks[1], throttle = clampf(throttle, 0.0, 1.0) }, func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> bool:
		if ctx.has("up_t") and P.nose_elevation(s) < deg_to_rad(30.0):
			ctx.lost = true
			return true
		return ctx.has("free_t") and t > float(ctx.free_t) + release)
	if not flight.ok:
		return ft._failed(flight)
	var ctx: Dictionary = flight.ctx
	var trace: RefCounted = flight.trace
	if not ctx.has("hang_t"):
		return ft._result(false, {}, ["it never came to a stop on the propeller %s" % flight.crashed])
	var held: bool = ctx.has("free_t") and rad_to_deg(float(ctx.lean_max)) < 35.0 and float(ctx.off_max) < 5.0
	var r0: int = ft._row_at(trace, float(ctx.hang_t) + 3.0)
	var r1: int = ft._row_at(trace, float(ctx.free_t)) if ctx.has("free_t") else trace.row_count()
	var metrics := { held = held, static_thrust_to_weight = snappedf(ratio, 0.01), throttle = snappedf(ft._mean(ft._col(trace, "cmd_throttle", r0, r1)), 0.01),
		aileron_stick = snappedf(ft._mean(PackedFloat64Array(ctx.raw_roll).slice(r0, r1)), 0.01), full_aileron_share = snappedf(ft._saturated(ctx, "roll", r0, r1), 0.01),
		full_elevator_share = snappedf(ft._saturated(ctx, "pitch", r0, r1), 0.01), full_rudder_share = snappedf(ft._saturated(ctx, "yaw", r0, r1), 0.01),
		max_lean_deg = _deg(float(ctx.get("lean_max", NAN))), height_error_m = snappedf(float(ctx.get("off_max", NAN)), 0.1), drift_m = snappedf(float(ctx.get("drift_max", NAN)), 0.1),
		time_held_s = snappedf((float(ctx.free_t) if ctx.has("free_t") else flight.t_end) - float(ctx.hang_t), 0.1) }
	if ctx.has("free_t") and flight.crashed == "":
		metrics.torque_roll_dps = snappedf(rad_to_deg(trace.value(trace.row_count() - 1, "p_radps")), 1.0)
		# Without the wake over the wing nothing but the tail damps the roll, and the rate comes out too high.
		metrics.wake_over_wing = wake.contains("wing")
	return ft._result(flight.crashed == "", metrics, [] if held else ["the hover did not hold: %s" % (flight.crashed if flight.crashed != "" else ("the nose fell after %.1f s" % metrics.time_held_s if ctx.has("lost") else "nose lean %.0f°, height error %.1f m" % [rad_to_deg(float(ctx.lean_max)), float(ctx.off_max)]))])


## Level flight far beyond the stall: the elevator holds a high nose, the throttle the height, the ailerons the wings and
## the rudder the heading. It reports the speed, the throttle and how much the wings rock.
static func harrier(ft) -> Dictionary:
	var rows := []
	var notes := []
	var seconds: float = ft.param("harrier", "seconds")
	if ft.flight_mass <= 0.0:
		ft.flight_mass = ft.session.sim.mass
	var hang := _hang_throttle(ft)
	for degrees: float in ft.param("harrier", "pitches_deg"):
		var label := "%.0fdeg" % degrees
		var alt0: float = ft.HIGH
		var entry := maxf(1.2 * ft.vs, 0.8 * ft.v_start)
		var flight: Dictionary = ft._fly("harrier", { speed = entry, altitude = alt0 }, seconds, func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
			ctx.suffix = label
			var k := P.schedule(s, ft.v_start)
			if not ctx.has("heading"):
				ctx.heading = P.track(s)
				ctx.pitch0 = P.euler(s)[1]
			var nose: float = minf(deg_to_rad(degrees), float(ctx.pitch0) + deg_to_rad(20.0) * t)
			var sticks := _hold_nose(s, P.direction(ctx.heading, nose), k, ctx)
			var low: float = alt0 - P.altitude(s)
			# The thrust carries part of the weight, and its wake is what lets the elevator hold the nose up.
			var throttle: float = maxf(float(ctx.start_throttle), hang * sin(nose)) + 0.06 * low - 0.10 * P.climb_rate(s) + 0.05 * P._integrate(ctx, "height_i", low, DT, 20.0)
			return { roll = P.bank_pi(s, 0.0, k, ctx, DT), pitch = sticks[0], yaw = sticks[1], throttle = clampf(throttle, 0.0, 1.0) }, func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> bool:
			if t > 3.0 and absf(P.euler(s)[2]) > deg_to_rad(80.0):
				ctx.end = "rolled off"
			elif P.altitude(s) < alt0 - 25.0:
				ctx.end = "sank"
			return ctx.has("end"))
		if not flight.ok:
			notes.append("%s: %s" % [label, flight.message])
			continue
		var trace: RefCounted = flight.trace
		var n: int = trace.row_count()
		var r0: int = maxi(n - 1200, 0)
		var banks: PackedFloat64Array = ft._col(trace, "roll_deg", r0)
		var pitch: float = ft._mean(ft._col(trace, "pitch_deg", r0))
		var climb: float = ft._slope(trace, "alt_m", r0, n)
		var held: bool = not flight.ctx.has("end") and flight.crashed == "" and absf(pitch - degrees) < 8.0 and absf(climb) < 1.0
		rows.append({ case = label, pitch_deg = degrees, held = held, speed_mps = snappedf(ft._mean(ft._col(trace, "speed_mps", r0)), 0.01), pitch_held_deg = snappedf(pitch, 0.1),
			throttle = snappedf(ft._mean(ft._col(trace, "cmd_throttle", r0)), 0.01), wing_rock_deg = snappedf(0.5 * (ft._max(banks) - ft._min(banks)), 0.1), vertical_speed_mps = snappedf(climb, 0.01),
			elevator_stick = snappedf(ft._mean(PackedFloat64Array(flight.ctx.raw_pitch).slice(r0)), 0.01), full_elevator_share = snappedf(ft._saturated(flight.ctx, "pitch", r0, n), 0.01),
			ends_with = str(flight.ctx.get("end", flight.crashed if flight.crashed != "" else "time")) })
	var kept := rows.filter(func(r): return r.held)
	return ft._result(rows.size() == ft.param("harrier", "pitches_deg").size() and rows.all(func(r): return not str(r.ends_with).begins_with("simulation")),
		{ steepest_held_deg = kept[-1].pitch_deg, slowest_held_mps = kept.map(func(r): return r.speed_mps).min() } if not kept.is_empty() else {}, notes, { table = rows })


# --- Everyday handling --------------------------------------------------------------------------------------------

## Steady slips: rudder held, ailerons keep the ground track straight, elevator the speed, throttle at the level trim. The
## sideslip is the crosswind the airplane can take on a wing-low landing at that speed.
static func sideslip(ft) -> Dictionary:
	var rows := []
	var notes := []
	var speed: float = minf(ft.param("sideslip", "speed_vs") * ft.vs, Character._air_speed_limit(ft))
	for rudder: float in ft.param("sideslip", "rudders"):
		var label := "rudder_%.0f" % (100.0 * rudder)
		var flight: Dictionary = ft._fly("sideslip", { speed = speed, altitude = ft.HIGH }, 14.0, func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
			ctx.suffix = label
			var k := P.schedule(s, ft.v_start)
			if not ctx.has("track"):
				ctx.track = P.track(s)
			var off := wrapf(ctx.track - P.track(s), -PI, PI)
			var bank := clampf(2.0 * off + 1.0 * P._integrate(ctx, "track_i", off, DT, 1.0), deg_to_rad(-60.0), deg_to_rad(60.0))
			return { roll = P.bank_pi(s, bank, k, ctx, DT), pitch = P.hold_speed(s, speed, k, ctx, DT), yaw = rudder * clampf(t - 0.5, 0.0, 1.0), throttle = ctx.start_throttle })
		if not flight.ok:
			notes.append("%s: %s" % [label, flight.message])
			continue
		var trace: RefCounted = flight.trace
		var n: int = trace.row_count()
		var r0: int = maxi(n - 960, 0)
		var v: float = ft._mean(ft._col(trace, "speed_mps", r0))
		var beta: float = ft._mean(PackedFloat64Array(range(r0, n, 12).map(func(r): return ft._beta_deg(trace, r))))
		var turning: float = ft._track_rate(trace, r0, n)
		var full: float = ft._saturated(flight.ctx, "roll", r0, n)
		var held: bool = flight.crashed == "" and absf(turning) < 1.5 and full < 0.5 and n >= 14 * 240 - 2
		rows.append({ case = label, rudder_stick = rudder, held = held, sideslip_deg = snappedf(beta, 0.1), crosswind_mps = snappedf(v * absf(sin(deg_to_rad(beta))), 0.01), bank_deg = snappedf(ft._mean(ft._col(trace, "roll_deg", r0)), 0.1),
			aileron_stick = snappedf(ft._mean(PackedFloat64Array(flight.ctx.raw_roll).slice(r0)), 0.01), full_aileron_share = snappedf(full, 0.01), speed_mps = snappedf(v, 0.01),
			vertical_speed_mps = snappedf(ft._slope(trace, "alt_m", r0, n), 0.01), turn_rate_dps = snappedf(turning, 0.1) })
		if not held:
			notes.append("%s: not a steady straight slip (turning %.1f°/s, full aileron %.0f %%) %s" % [label, turning, 100.0 * full, flight.crashed])
	var kept := rows.filter(func(r): return r.held)
	return ft._result(rows.size() == ft.param("sideslip", "rudders").size() and not kept.is_empty(), { speed_mps = snappedf(speed, 0.01), max_crosswind_mps = kept.map(func(r): return r.crosswind_mps).max() } if not kept.is_empty() else {}, notes, { table = rows })


## Does it level itself? A coordinated level turn, then every stick released: the bank after 5 and 10 s, and the height.
static func bank_release(ft) -> Dictionary:
	var rows := []
	var notes := []
	for degrees: float in ft.param("bank_release", "banks_deg"):
		for side in [1.0, -1.0]:
			var label := "%s_%.0f" % ["right" if side > 0.0 else "left", degrees]
			var alt0: float = ft.HIGH
			var flight: Dictionary = ft._fly("bank_release", { speed = ft.v_start, altitude = alt0 }, 15.0, func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
				ctx.suffix = label
				if t >= 5.0:
					return { throttle = ctx.start_throttle }
				var k := P.schedule(s, ft.v_start)
				return { roll = P.bank(s, side * deg_to_rad(degrees) * clampf(t - 0.5, 0.0, 1.0), k), pitch = P.hold_altitude(s, alt0, k, ctx, DT), yaw = P.ball(s, k, ctx, DT), throttle = ctx.start_throttle }, func(t: float, s: PackedFloat64Array, _ctx: Dictionary) -> bool:
				return t > 5.0 and absf(P.euler(s)[2]) > deg_to_rad(100.0))
			if not flight.ok:
				notes.append("%s: %s" % [label, flight.message])
				continue
			var trace: RefCounted = flight.trace
			var last: int = trace.row_count() - 1
			var r5: int = ft._row_at(trace, 5.0)
			var bank5: float = side * trace.value(r5, "roll_deg")
			var after5: float = side * trace.value(mini(r5 + 1200, last), "roll_deg")
			var after10: float = side * trace.value(last, "roll_deg")
			var answer := "levels itself" if after10 < 0.5 * bank5 else ("tightens" if after10 > 1.3 * bank5 else "keeps the bank")
			rows.append({ case = label, bank_deg = degrees, side = "right" if side > 0.0 else "left", released_at_deg = snappedf(bank5, 0.1), after_5_s_deg = snappedf(after5, 0.1), after_10_s_deg = snappedf(after10, 0.1),
				seconds = snappedf(trace.value(last, "t_s") - 5.0, 0.1), height_change_m = snappedf(trace.value(last, "alt_m") - trace.value(r5, "alt_m"), 0.1), answer = answer })
			if flight.crashed != "":
				notes.append("%s: %s" % [label, flight.crashed])
	return ft._result(rows.size() == 2 * ft.param("bank_release", "banks_deg").size() and notes.is_empty(), {}, notes, { table = rows })


## One 1-cos gust with the sticks released, from below and from the right. Up: the load it adds and the height it gives.
## Side: the bank and heading it leaves. The air is calm again before the next test.
static func gust(ft) -> Dictionary:
	var rows := []
	var notes := []
	var peak: float = ft.param("gust", "speed_mps")
	var duration: float = ft.param("gust", "duration_s")
	for from in ["below", "right"]:
		# The start flies east, so its right is south.
		var problem := _weather(ft, { format = "openrc-weather v1", speed_mps = 0.0, from_deg = 180.0, gust_mps = peak if from == "right" else 0.0, gust_up_mps = peak if from == "below" else 0.0,
			gust_duration_s = duration, gust_period_s = 120.0, gust_delay_s = 1.0 })
		if problem != "":
			notes.append("%s: %s" % [from, problem])
			break
		var flight: Dictionary = ft._fly("gust", { speed = ft.v_start, altitude = ft.HIGH }, 1.0 + duration + 5.0, func(_t: float, _s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
			ctx.suffix = from
			return { throttle = ctx.start_throttle })
		if not flight.ok:
			notes.append("%s: %s" % [from, flight.message])
			continue
		var trace: RefCounted = flight.trace
		var n: int = trace.row_count()
		var r1: int = ft._row_at(trace, 1.0)
		var r2: int = ft._row_at(trace, 1.0 + duration)
		var loads := PackedFloat64Array(range(r1, r2).map(func(r): return ft._load_factor(trace, r)))
		var banks := PackedFloat64Array(range(r1, n).map(func(r): return absf(trace.value(r, "roll_deg"))))
		var pitches: PackedFloat64Array = ft._col(trace, "pitch_deg", r1)
		var alts: PackedFloat64Array = ft._col(trace, "alt_m", r1)
		var row := { case = from, gust_mps = peak, speed_mps = snappedf(trace.value(r1, "speed_mps"), 0.01), peak_extra_load_g = snappedf(ft._max(loads) - loads[0], 0.01), max_bank_deg = snappedf(ft._max(banks), 0.1),
			heading_change_deg = snappedf(wrapf(trace.value(n - 1, "yaw_deg") - trace.value(r1, "yaw_deg"), -180.0, 180.0), 0.1),
			max_pitch_change_deg = snappedf(maxf(ft._max(pitches) - pitches[0], pitches[0] - ft._min(pitches)), 0.1),
			height_change_m = snappedf(alts[-1] - alts[0], 0.1), max_height_change_m = snappedf(maxf(ft._max(alts) - alts[0], alts[0] - ft._min(alts)), 0.1) }
		rows.append(row)
		if flight.crashed != "":
			notes.append("%s: %s" % [from, flight.crashed])
	var calm := _weather(ft, {})
	if calm != "":
		ft.backend_error = "the air did not go back to calm: " + calm # every later test would be wrong
	else:
		ft.session.reset() # a session with a setting still waiting does not report its backend
	return ft._result(rows.size() == 2 and notes.is_empty(), {}, notes, { table = rows })


## Sets the air for the next start; {} is the calm default. The session takes a change only before its first tick.
static func _weather(ft, settings: Dictionary) -> String:
	ft.session.reset()
	var wanted: Dictionary = settings if not settings.is_empty() else load("res://physics/wind_config.gd").defaults()
	return "" if ft.session.setup_weather(wanted) else str(ft.session.weather_error)


# --- Energy -------------------------------------------------------------------------------------------------------

## How long it flies: steady level flight at several speeds and flat out, and what the engine or motor takes there.
## Liquid fuel from the tank's own columns; a finite battery from its charge. An ideal battery never empties, so only
## the electric power is reported.
static func endurance(ft) -> Dictionary:
	var rows := []
	var notes := []
	var limit: float = Character._air_speed_limit(ft)
	var speeds: Array = ft.param("endurance", "speeds_vs").map(func(x): return x * ft.vs).filter(func(v): return v < 0.95 * limit)
	speeds.append(limit)
	var source := ""
	var full := NAN
	for i in speeds.size():
		var flat_out: bool = i == speeds.size() - 1
		var speed: float = speeds[i]
		var label: String = "full_throttle" if flat_out else "%.1fVs" % (speed / ft.vs)
		var alt0: float = ft.HIGH
		var flight: Dictionary = ft._fly("endurance", { speed = speed, altitude = alt0 }, 10.0, func(_t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
			ctx.suffix = label
			var k := P.schedule(s, ft.v_start)
			if not ctx.has("pitch0"):
				ctx.pitch0 = P.euler(s)[1] # the solved level attitude: the height loop has nothing to find
			var error := speed - P.speed(s)
			var throttle := 1.0 if flat_out else clampf(float(ctx.start_throttle) + 0.05 * error + 0.03 * P._integrate(ctx, "speed_hold_i", error, DT, 20.0), 0.0, 1.0)
			return { roll = P.bank(s, 0.0, k), pitch = P.hold_altitude(s, alt0, k, ctx, DT, ctx.pitch0), yaw = P.ball(s, k, ctx, DT), throttle = throttle })
		if not flight.ok:
			notes.append("%s: %s" % [label, flight.message])
			continue
		var trace: RefCounted = flight.trace
		var n: int = trace.row_count()
		var r0: int = maxi(n - 1200, 0)
		var columns: Array = trace.columns()
		var column := ""
		for name in ["fuel_usable_kg", "glow_fuel_kg", "remaining_charge_c"]:
			if name in columns:
				column = name
				break
		var row := { case = label, speed_mps = snappedf(ft._mean(ft._col(trace, "speed_mps", r0)), 0.01), throttle = snappedf(ft._mean(ft._col(trace, "cmd_throttle", r0)), 0.01), vertical_speed_mps = snappedf(ft._slope(trace, "alt_m", r0, n), 0.01) }
		if "bus_voltage_v" in columns and "drive_bus_current_a" in columns:
			row.electric_power_w = snappedf(ft._mean(PackedFloat64Array(range(r0, n, 12).map(func(r): return trace.value(r, "bus_voltage_v") * trace.value(r, "drive_bus_current_a")))), 0.1)
		if column != "":
			source = column
			full = trace.value(0, column) if is_nan(full) else full
			var used: float = -ft._slope(trace, column, r0, n)
			if used > 0.0:
				var seconds: float = (1.0 - ft.param("endurance", "reserve")) * full / used
				row.use_per_minute = snappedf(60.0 * used * (1000.0 if column != "remaining_charge_c" else 1.0 / 3.6), 0.1)
				row.minutes = snappedf(seconds / 60.0, 0.1)
				row.range_km = snappedf(seconds * float(row.speed_mps) / 1000.0, 0.1)
		if flight.crashed != "":
			notes.append("%s: %s" % [label, flight.crashed])
		rows.append(row)
	if rows.is_empty():
		return ft._result(false, {}, notes)
	var metrics := { source = { fuel_usable_kg = "liquid fuel", glow_fuel_kg = "glow fuel", remaining_charge_c = "battery" }.get(source, "ideal battery" if rows[0].has("electric_power_w") else "none") }
	var timed := rows.filter(func(r): return r.has("minutes"))
	if timed.is_empty() and not rows[0].has("electric_power_w"):
		return ft._result(false, {}, ["this aircraft's fuel use is not modelled"], { skipped = true })
	if not timed.is_empty():
		var longest: Dictionary = timed.reduce(func(a, b): return b if b.minutes > a.minutes else a)
		var farthest: Dictionary = timed.reduce(func(a, b): return b if b.range_km > a.range_km else a)
		metrics.merge({ full_g_or_mah = snappedf(full * (1000.0 if source != "remaining_charge_c" else 1.0 / 3.6), 0.1), longest_minutes = longest.minutes, longest_at_mps = longest.speed_mps,
			farthest_km = farthest.range_km, farthest_at_mps = farthest.speed_mps })
		if timed[-1].case == "full_throttle":
			metrics.full_throttle_minutes = timed[-1].minutes
	return ft._result(rows.size() == speeds.size() and notes.is_empty(), metrics, notes, { table = rows })
