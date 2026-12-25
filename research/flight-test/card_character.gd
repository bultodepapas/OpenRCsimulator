# FT-06 (card v6): the tests that describe an aircraft's character: how fast it falls and climbs, how slowly it can
# fly, how it turns, how its sticks feel, what it does by itself on the F3A trim lines, and what its flaps change.
# Every number a player may want to vary is a parameter declared in PARAMS; bench.py reads that table, checks a plan
# against it and passes the choice as --params. Each function takes the runner and returns its { valid, metrics,
# notes, table } result. Model predictions, not physical validation.
extends RefCounted

const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const P := preload("pilot.gd")
const Power := preload("card_power.gd")

const DT := 1.0 / 240.0
## Feedforward of the slow-flight pilot only (per rad, a wing of aspect ratio 5-6); the airplane keeps its own lift law.
const LIFT_SLOPE := 4.5

## test -> parameter -> { value (default), min, max, unit, what }. An array default takes a list of 1 to 8 values.
const PARAMS := {
	dive = {
		throttles = { value = [0.0, 1.0], min = 0.0, max = 1.0, unit = "0-1", what = "throttle held in each dive" },
		altitude_m = { value = 1200.0, min = 400.0, max = 3000.0, unit = "m", what = "start height" },
		angle_deg = { value = 90.0, min = 20.0, max = 90.0, unit = "deg", what = "dive angle below the horizon" },
		pull_out_m = { value = 350.0, min = 150.0, max = 1000.0, unit = "m", what = "height where the pull-out starts" } },
	vertical_climb = {
		throttles = { value = [1.0], min = 0.3, max = 1.0, unit = "0-1", what = "throttle held in each up-line" },
		entry_vmax = { value = 0.9, min = 0.4, max = 1.0, unit = "x Vmax", what = "level entry speed" },
		seconds = { value = 25.0, min = 5.0, max = 60.0, unit = "s", what = "longest vertical line flown" } },
	slow_flight = {
		decel_mps2 = { value = 0.25, min = 0.05, max = 1.0, unit = "m/s2", what = "how fast the pilot slows down" },
		entry_vs = { value = 1.5, min = 1.2, max = 2.5, unit = "x Vs", what = "entry speed" } },
	turn_gentle = {
		banks_deg = { value = [15.0, 30.0, 45.0], min = 5.0, max = 60.0, unit = "deg", what = "bank of each level turn at cruise throttle" } },
	turn_envelope = {
		banks_deg = { value = [45.0, 60.0, 70.0, 75.0, 80.0], min = 20.0, max = 85.0, unit = "deg", what = "bank of each level turn" },
		throttle = { value = 1.0, min = 0.3, max = 1.0, unit = "0-1", what = "throttle held" },
		entry_vmax = { value = 0.9, min = 0.4, max = 1.0, unit = "x Vmax", what = "level entry speed" },
		seconds = { value = 20.0, min = 10.0, max = 60.0, unit = "s", what = "time in each turn; the last 6 s are measured" } },
	roll_feel = {
		sticks = { value = [0.25, 0.5, 1.0], min = 0.05, max = 1.0, unit = "stick", what = "aileron stick of each step (to the right)" } },
	pitch_feel = {
		sticks = { value = [0.1, 0.25, 0.5], min = 0.05, max = 1.0, unit = "stick", what = "up-elevator stick of each step" } },
	knife_edge_no_rudder = {
		throttle = { value = 1.0, min = 0.0, max = 1.0, unit = "0-1", what = "throttle held" },
		seconds = { value = 5.0, min = 2.0, max = 10.0, unit = "s", what = "time in knife-edge" } },
	trim_lines = {
		trim_vmax = { value = 0.75, min = 0.4, max = 0.95, unit = "x Vmax", what = "level speed the airplane is trimmed at for the down-line" },
		up_throttle = { value = 0.75, min = 0.4, max = 1.0, unit = "0-1", what = "throttle on the vertical up-line" },
		seconds = { value = 2.0, min = 1.0, max = 5.0, unit = "s", what = "hands-off time on each line" } },
	decel = {
		entry_vmax = { value = 0.95, min = 0.6, max = 1.0, unit = "x Vmax", what = "level speed where the throttle closes" } },
	loop_entry = {
		entries_vs = { value = [1.3, 1.6, 2.0, 2.5, 3.0], min = 1.1, max = 6.0, unit = "x Vs", what = "entry speed of each loop" },
		throttle = { value = 1.0, min = 0.0, max = 1.0, unit = "0-1", what = "throttle held" } },
	flaps_effect = {
		fractions = { value = [0.0, 0.5, 1.0], min = 0.0, max = 1.0, unit = "of travel", what = "flap positions compared" },
		speed_vs = { value = 1.6, min = 1.2, max = 3.0, unit = "x Vs", what = "speed where the flaps are lowered hands off" } },
}


## Fastest level start a test may ask for: just under the measured top speed and no faster than the last speed the trim
## sweep solved (the Corsair reaches 62 m/s but its level trim has no solution above 54).
static func _air_speed_limit(ft) -> float:
	var limit: float = 0.98 * ft.vmax
	var solved: Array = ft.results.get("trim_sweep", {}).get("table", [])
	return minf(limit, float(solved[-1].speed_mps)) if not solved.is_empty() else limit


static func _deg(x: float, step := 0.1) -> float:
	return snappedf(rad_to_deg(x), step)


## Nose direction that keeps the velocity on an earth direction: the nose leads the line by the drift it must remove.
static func _on_line(s: PackedFloat64Array, line: PackedFloat64Array) -> PackedFloat64Array:
	var v := P.to_earth(s, M.v3(s[RB.VEL], s[RB.VEL + 1], s[RB.VEL + 2]))
	var speed := maxf(P.speed(s), 1.0)
	var along := v[0] * line[0] + v[1] * line[1] + v[2] * line[2]
	var out := PackedFloat64Array([0.0, 0.0, 0.0])
	var norm := 0.0
	for i in 3:
		out[i] = line[i] - 0.8 * clampf((v[i] - along * line[i]) / speed, -0.3, 0.3)
		norm += out[i] * out[i]
	for i in 3:
		out[i] /= sqrt(norm)
	return out


## Elevator and rudder that hold the velocity on an earth direction, with an integrator in each body axis: on a vertical
## line the lift must stay at zero, which asks for a steady stick away from the level trim.
static func _hold_line(s: PackedFloat64Array, line: PackedFloat64Array, k: float, st: Dictionary) -> PackedFloat64Array:
	var w := P.to_body(s, _on_line(s, line))
	var i_pitch := P._integrate(st, "line_pitch_i", 6.0 * k * atan2(-w[2], w[0]), DT, 1.0)
	var i_yaw := P._integrate(st, "line_yaw_i", 6.0 * k * atan2(w[1], w[0]), DT, 1.0)
	return P.point_nose(s, _on_line(s, line), k, PackedFloat64Array([i_pitch, i_yaw]))


## Ailerons and rudder that keep the wings square to the vertical plane the manoeuvre started in, in any attitude: the
## right wing of the first tick is the reference. A pilot does this against engine torque, which a roll damper only slows.
static func _hold_plane(s: PackedFloat64Array, k: float, st: Dictionary) -> PackedFloat64Array:
	if not st.has("plane"):
		var heading := P.track(s)
		st.plane = M.v3(-sin(heading), cos(heading), 0.0)
	var w := P.to_body(s, st.plane)
	var e_roll := atan2(w[2], w[1])
	var e_yaw := -asin(clampf(w[0], -1.0, 1.0))
	var i := P._integrate(st, "plane_i", 2.0 * k * e_roll, DT, 1.0)
	return PackedFloat64Array([clampf(k * (2.0 * e_roll - 0.3 * s[RB.RATE]) + i, -1.0, 1.0), clampf(k * (2.0 * e_yaw - 0.6 * s[RB.RATE + 2]), -1.0, 1.0)])


## Dive angle (rad) of a push-over at about -0.5 g from level to `angle`: quick enough for a pilot, slow enough that the
## wing does not stall on its back.
static func _push_over(ft, s: PackedFloat64Array, angle: float, st: Dictionary) -> float:
	st.push = minf(angle, float(st.get("push", 0.0)) + DT * (maxf(cos(float(st.get("push", 0.0))), 0.0) + 0.5) * ft.G / maxf(P.speed(s), 5.0))
	return st.push


## Angle (rad) between the velocity and an earth direction.
static func _off_line(s: PackedFloat64Array, line: PackedFloat64Array) -> float:
	var v := P.to_earth(s, M.v3(s[RB.VEL], s[RB.VEL + 1], s[RB.VEL + 2]))
	return acos(clampf((v[0] * line[0] + v[1] * line[1] + v[2] * line[2]) / maxf(P.speed(s), 0.1), -1.0, 1.0))


# --- Speed extremes -----------------------------------------------------------------------------------------------

## The dive to terminal speed. From a trimmed start the pilot pushes over at -0.5 g to the dive angle and the velocity is
## held on that line. The dive ends when the speed has changed less than 0.1 m/s in a second, or at the pull-out
## height; then an α-limited pull-out with the throttle closed. When the height runs out first, the terminal speed is
## the fit of dV/dt = A − B·V² over the straight part of the line, reported apart from the measured speed.
static func dive(ft) -> Dictionary:
	var rows := []
	var notes := []
	var angle := deg_to_rad(ft.param("dive", "angle_deg"))
	var pull_out: float = ft.param("dive", "pull_out_m")
	for throttle: float in ft.param("dive", "throttles"):
		var label := "%.0fpct" % (100.0 * throttle)
		var flight: Dictionary = ft._fly("dive", { speed = ft.v_start, altitude = ft.param("dive", "altitude_m") }, 90.0, func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
			ctx.suffix = label
			var k := P.schedule(s, ft.v_start)
			if not ctx.has("heading"):
				ctx.heading = P.track(s)
			if ctx.has("out_t"):
				ctx.max_g = maxf(float(ctx.get("max_g", 0.0)), -ft.session.sim.last_loads[2] / (ft.session.sim.mass * ft.G))
				return { roll = P.bank(s, 0.0, k) if absf(P.nose_elevation(s)) < 1.0 else P.roll_damper(s, k), pitch = P.alpha_hold(s, 0.5 * ft.a1, k, ctx, DT), throttle = 0.0 }
			var now := _push_over(ft, s, angle, ctx)
			var sticks := _hold_line(s, P.direction(ctx.heading, -now), k, ctx)
			if now >= angle and not ctx.has("line_t"):
				ctx.line_t = t
			var history: Array = ctx.get("history", [])
			if roundi(t / DT) % 24 == 0:
				history.append(P.speed(s))
				ctx.history = history
			var steady: bool = ctx.has("line_t") and t > float(ctx.line_t) + 3.0 and history.size() > 10 and absf(history[-1] - history[-11]) < 0.1
			if steady or P.altitude(s) < pull_out:
				ctx.out_t = t
				ctx.out_alt = P.altitude(s)
				ctx.out_v = P.speed(s)
				ctx.reached = steady
				ctx.out_rho = ft.session.air_density(s)
				ctx.erase("alpha_i")
			return { roll = _hold_plane(s, k, ctx)[0], pitch = sticks[0], yaw = sticks[1], throttle = throttle }, func(_t: float, s: PackedFloat64Array, ctx: Dictionary) -> bool:
			if ctx.has("out_t") and P.climb_rate(s) > 0.0:
				ctx.level_alt = P.altitude(s)
				return true
			return false)
		if not flight.ok:
			notes.append("%s: %s" % [label, flight.message])
			continue
		var ctx: Dictionary = flight.ctx
		var trace: RefCounted = flight.trace
		var row := { case = label, throttle = throttle, reached_terminal = ctx.get("reached", false),
			dive_speed_mps = snappedf(float(ctx.get("out_v", NAN)), 0.01), dive_speed_kmh = snappedf(3.6 * float(ctx.get("out_v", NAN)), 0.1),
			dive_speed_vmax = snappedf(float(ctx.get("out_v", NAN)) / ft.vmax, 0.01), air_density_kgm3 = snappedf(float(ctx.get("out_rho", NAN)), 0.001) }
		if ctx.has("line_t") and ctx.has("out_t"):
			var fit := _terminal_fit(trace, ft._row_at(trace, float(ctx.line_t) + 1.0), ft._row_at(trace, float(ctx.out_t)))
			row.terminal_speed_mps = row.dive_speed_mps if ctx.reached else snappedf(fit, 0.01)
			row.time_to_90_percent_s = snappedf(_time_to(trace, 0.9 * float(row.terminal_speed_mps)), 0.01)
			row.height_used_m = snappedf(trace.value(0, "alt_m") - float(ctx.out_alt), 0.1)
			row.rpm = roundi(trace.value(ft._row_at(trace, float(ctx.out_t)), "engine_rpm"))
			row.path_angle_deg = _deg(asin(clampf(ft._slope(trace, "alt_m", ft._row_at(trace, float(ctx.out_t) - 1.0), ft._row_at(trace, float(ctx.out_t))) / ft._mean(ft._col(trace, "speed_mps", ft._row_at(trace, float(ctx.out_t) - 1.0), ft._row_at(trace, float(ctx.out_t)))), -1.0, 1.0)))
			row.pull_out_height_m = snappedf(float(ctx.out_alt) - float(ctx.get("level_alt", NAN)), 0.1)
			row.pull_out_max_g = snappedf(float(ctx.get("max_g", NAN)), 0.01)
		row.completed = ctx.has("level_alt") and flight.crashed == ""
		if not row.completed:
			notes.append("%s: %s" % [label, flight.crashed if flight.crashed != "" else "the dive did not finish"])
		elif not ctx.reached:
			notes.append("%s: height ran out at %.1f m/s; the terminal speed is a fit" % [label, float(ctx.out_v)])
		rows.append(row)
	var metrics := {}
	for row in rows:
		metrics["terminal_speed_%s_mps" % row.case] = row.get("terminal_speed_mps", NAN)
	return ft._result(not rows.is_empty() and rows.size() == ft.param("dive", "throttles").size() and rows.all(func(r): return r.completed), metrics, notes, { table = rows })


## Terminal speed from dV/dt = A − B·V² by least squares over trace rows [r0, r1), 0.1 s differences.
static func _terminal_fit(trace: RefCounted, r0: int, r1: int) -> float:
	var n := 0.0
	var sx := 0.0
	var sy := 0.0
	var sxx := 0.0
	var sxy := 0.0
	for r in range(r0, r1 - 24, 12):
		var a: float = (trace.value(r + 24, "speed_mps") - trace.value(r, "speed_mps")) / (24.0 * DT)
		var v2: float = trace.value(r + 12, "speed_mps") ** 2
		n += 1.0
		sx += v2
		sy += a
		sxx += v2 * v2
		sxy += v2 * a
	var d := n * sxx - sx * sx
	if n < 8.0 or d <= 0.0:
		return NAN
	var slope := (n * sxy - sx * sy) / d
	var offset := (sy - slope * sx) / n
	return sqrt(-offset / slope) if slope < 0.0 and offset > 0.0 else NAN


static func _time_to(trace: RefCounted, speed: float) -> float:
	for r in trace.row_count():
		if trace.value(r, "speed_mps") >= speed:
			return trace.value(r, "t_s")
	return NAN


## The vertical up-line: how high full power carries it, and whether it can stay there. Level entry, a pull at 3° below
## the stall start, then the velocity held vertical until the speed falls to 0.3 Vs or the time is up. An airplane whose
## speed stops falling above that has unlimited vertical, and its steady vertical speed is reported.
static func vertical_climb(ft) -> Dictionary:
	var rows := []
	var notes := []
	var entry := maxf(minf(ft.param("vertical_climb", "entry_vmax") * ft.vmax, _air_speed_limit(ft)), 1.2 * ft.vs)
	var longest: float = ft.param("vertical_climb", "seconds")
	var up := M.v3(0.0, 0.0, -1.0)
	for throttle: float in ft.param("vertical_climb", "throttles"):
		var label := "%.0fpct" % (100.0 * throttle)
		var flight: Dictionary = ft._fly("vertical_climb", { speed = entry, altitude = 100.0 }, longest + 10.0, func(_t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
			ctx.suffix = label
			var k := P.schedule(s, ft.v_start)
			if not ctx.has("line_t"):
				if P.climb_rate(s) > sin(deg_to_rad(80.0)) * P.speed(s):
					ctx.line_t = _t
					ctx.line_alt = P.altitude(s)
					ctx.line_v = P.speed(s)
				else:
					var plane := _hold_plane(s, k, ctx)
					return { roll = plane[0], pitch = P.alpha_hold(s, ft.a1 - deg_to_rad(3.0), k, ctx, DT), yaw = plane[1], throttle = throttle }
			var sticks := _hold_line(s, up, k, ctx)
			ctx.line_ticks = int(ctx.get("line_ticks", 0)) + 1
			ctx.full_ticks = int(ctx.get("full_ticks", 0)) + (1 if absf(sticks[1]) > 0.98 else 0)
			ctx.lean = maxf(float(ctx.get("lean", 0.0)), PI / 2.0 - P.nose_elevation(s)) if _t > float(ctx.line_t) + 1.0 else 0.0
			return { roll = _hold_plane(s, k, ctx)[0], pitch = sticks[0], yaw = sticks[1], throttle = throttle }, func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> bool:
			ctx.top_alt = maxf(float(ctx.get("top_alt", -INF)), P.altitude(s))
			if ctx.has("line_t") and P.climb_rate(s) < 0.3 * ft.vs:
				ctx.end = "out of speed"
				return true
			if ctx.has("line_t") and P.nose_elevation(s) < deg_to_rad(45.0):
				ctx.end = "fell off the line"
				return true
			return ctx.has("line_t") and t > float(ctx.line_t) + longest)
		if not flight.ok:
			notes.append("%s: %s" % [label, flight.message])
			continue
		var ctx: Dictionary = flight.ctx
		var trace: RefCounted = flight.trace
		var n: int = trace.row_count()
		var alt0: float = trace.value(0, "alt_m")
		var ran_out: bool = ctx.has("end")
		var v_end: float = trace.value(n - 1, "speed_mps")
		var decel: float = ft._slope(trace, "speed_mps", maxi(n - 480, 0), n)
		var row := { case = label, throttle = throttle, entry_speed_mps = snappedf(entry, 0.01), speed_at_vertical_mps = snappedf(float(ctx.get("line_v", NAN)), 0.01),
			height_gained_m = snappedf(float(ctx.get("top_alt", NAN)) - alt0, 0.1), vertical_time_s = snappedf(flight.t_end - float(ctx.get("line_t", NAN)), 0.01),
			unlimited_vertical = ctx.has("line_t") and not ran_out and decel > -0.1, speed_end_mps = snappedf(v_end, 0.01), acceleration_end_mps2 = snappedf(decel, 0.01),
			max_lean_deg = _deg(float(ctx.get("lean", NAN))), full_rudder_share = snappedf(float(ctx.get("full_ticks", 0)) / maxf(float(ctx.get("line_ticks", 1)), 1.0), 0.01), ends_with = str(ctx.get("end", "time")) }
		if ran_out:
			# The last 0.3 Vs still coasts up: at most v²/2g more.
			row.height_with_coast_m = snappedf(float(ctx.top_alt) - alt0 + v_end * v_end / (2.0 * ft.G), 0.1)
		row.static_thrust_to_weight = snappedf(_thrust_ratio(ft, throttle, 0.0), 0.01)
		row.thrust_to_weight_at_entry = snappedf(_thrust_ratio(ft, throttle, entry), 0.01)
		row.completed = ctx.has("line_t") and flight.crashed == ""
		if not row.completed:
			notes.append("%s: %s" % [label, flight.crashed if flight.crashed != "" else "the pull never reached the vertical"])
		elif row.max_lean_deg > 30.0:
			notes.append("%s: the nose leaned %.0f° off the vertical while holding the line" % [label, row.max_lean_deg])
		rows.append(row)
	return ft._result(not rows.is_empty() and rows.all(func(r): return r.completed), {}, notes, { table = rows })


## Steady thrust over weight at an axial speed, from the session's own propulsion law; NAN when it has no steady point.
static func _thrust_ratio(ft, throttle: float, speed: float) -> float:
	var s0: PackedFloat64Array = ft.session.start.get("state", PackedFloat64Array())
	if s0.size() < RB.SIZE or not ft.model.has("propulsion"):
		return NAN
	return Power._steady_thrust(ft.model.propulsion, PackedFloat64Array([speed, 0.0, 0.0]), throttle, ft.session.air_density(s0), ft.session.engine_charge_ratio(s0)) / (ft.flight_mass * ft.G)


## The slowest the airplane flies level under power. Height with the elevator, speed with the throttle, the wanted speed
## falling slowly until the airplane sinks 1 m/s, drops a wing past 30°, or loses 3 m. An airplane that never gives up
## (thrust near its weight) ends when the wanted speed reaches 0.3 Vs.
static func slow_flight(ft) -> Dictionary:
	var rate: float = ft.param("slow_flight", "decel_mps2")
	var entry: float = minf(ft.param("slow_flight", "entry_vs") * ft.vs, _air_speed_limit(ft))
	var alt0: float = ft.HIGH
	var seconds: float = (entry - 0.3 * ft.vs) / rate + 3.0
	var flight: Dictionary = ft._fly("slow_flight", { speed = entry, altitude = alt0 }, seconds, func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
		var k := P.schedule(s, ft.v_start)
		var wanted := entry - rate * maxf(t - 2.0, 0.0)
		var error := wanted - P.speed(s)
		ctx.thr_i = clampf(float(ctx.get("thr_i", 0.0)) + error * DT, -20.0, 20.0)
		var good: bool = absf(P.altitude(s) - alt0) < 2.0 and P.climb_rate(s) > -0.5 and absf(P.euler(s)[2]) < deg_to_rad(15.0)
		if good and P.speed(s) < float(ctx.get("least_v", INF)):
			ctx.least_v = P.speed(s)
			ctx.least_t = t
			ctx.least_alpha = P.alpha(s)
			ctx.least_pitch = P.euler(s)[1]
		var throttle := clampf(float(ctx.start_throttle) + 0.15 * error + 0.15 * float(ctx.thr_i), 0.0, 1.0)
		# The nose rises ahead of the falling speed by the angle of attack the lost pressure asks for.
		if not ctx.has("pitch0"):
			ctx.pitch0 = P.euler(s)[1]
		var lift: float = 2.0 * ft.session.sim.mass * ft.G / (ft.session.air_density(s) * ft.model.reference.S)
		var ahead := minf(lift * (1.0 / P.speed(s) ** 2 - 1.0 / entry ** 2) / LIFT_SLOPE, 1.5 * ft.a1)
		var low: float = alt0 - P.altitude(s)
		var height_i := P._integrate(ctx, "altitude_i", low, DT, 100.0)
		var nose := clampf(float(ctx.pitch0) + ahead + 0.02 * low - 0.03 * P.climb_rate(s) + 0.005 * height_i, -0.3, 1.2)
		return { roll = P.bank(s, 0.0, k), pitch = P.pitch(s, nose, k, ctx, DT), yaw = P.ball(s, k, ctx, DT), throttle = throttle }, func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> bool:
		if t < 3.0:
			return false
		var bank := absf(P.euler(s)[2])
		if bank > deg_to_rad(30.0):
			ctx.end = "wing drop"
		elif P.climb_rate(s) < -1.0 or P.altitude(s) < alt0 - 3.0:
			ctx.end = "sink"
		return ctx.has("end"))
	if not flight.ok:
		return ft._failed(flight)
	var ctx: Dictionary = flight.ctx
	var trace: RefCounted = flight.trace
	if not ctx.has("least_t"):
		return ft._result(false, {}, ["the height was never held " + flight.crashed])
	var r: int = ft._row_at(trace, float(ctx.least_t))
	var r0: int = maxi(r - 240, 0)
	return ft._result(flight.crashed == "", { slowest_level_speed_mps = snappedf(float(ctx.least_v), 0.01), slowest_level_speed_kmh = snappedf(3.6 * float(ctx.least_v), 0.1),
		ratio_to_power_off_stall = snappedf(float(ctx.least_v) / ft.vs, 0.01), throttle = snappedf(ft._mean(ft._col(trace, "cmd_throttle", r0, r + 1)), 0.01),
		alpha_deg = _deg(float(ctx.least_alpha)), pitch_attitude_deg = _deg(float(ctx.least_pitch)),
		elevator_stick = snappedf(ft._mean(ft._col(trace, "cmd_pitch", r0, r + 1)), 0.01), rudder_stick = snappedf(ft._mean(ft._col(trace, "cmd_yaw", r0, r + 1)), 0.01),
		ends_with = str(ctx.get("end", "still flying")) }, [] if flight.crashed == "" else [flight.crashed])


# --- Turns --------------------------------------------------------------------------------------------------------

## Everyday level turns: the cruise throttle stays put, so the row shows the speed a turn costs and the elevator and
## rudder it asks for.
static func turn_gentle(ft) -> Dictionary:
	return _turns(ft, "turn_gentle", ft.param("turn_gentle", "banks_deg"), ft.v_start, NAN, 18.0, false)


## The turning limit: level turns at full throttle and rising bank. The entry is fast, because a steep bank asked near the
## cruise speed can stall the wing before the thrust has a say (at 70° the stall speed is 1.7 Vs). A bank it cannot hold is a result (the airplane sinks
## or stalls), so the test is valid when every turn was flown; the metrics keep the best sustained ones.
static func turn_envelope(ft) -> Dictionary:
	var entry := maxf(minf(ft.param("turn_envelope", "entry_vmax") * ft.vmax, _air_speed_limit(ft)), 1.2 * ft.vs)
	return _turns(ft, "turn_envelope", ft.param("turn_envelope", "banks_deg"), entry, ft.param("turn_envelope", "throttle"), ft.param("turn_envelope", "seconds"), true)


static func _turns(ft, name: String, banks: Array, entry: float, throttle: float, seconds: float, limit: bool) -> Dictionary:
	var rows := []
	var notes := []
	var alt0: float = ft.HIGH
	for degrees: float in banks:
		var flight: Dictionary = ft._fly(name, { speed = entry, altitude = alt0 }, seconds, func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
			ctx.suffix = "%.0fdeg" % degrees
			var k := P.schedule(s, ft.v_start)
			var bank := deg_to_rad(degrees) * clampf(t - 0.5, 0.0, 1.0)
			if not ctx.has("elevator0") and t > 0.4:
				ctx.elevator0 = ctx.raw_pitch[-1]
			return { roll = P.bank(s, bank, k), pitch = P.hold_altitude(s, alt0, k, ctx, DT), yaw = P.ball(s, k, ctx, DT),
				throttle = float(ctx.start_throttle) if is_nan(throttle) else throttle })
		if not flight.ok:
			notes.append("%.0f°: %s" % [degrees, flight.message])
			continue
		var trace: RefCounted = flight.trace
		var n: int = trace.row_count()
		var r0: int = maxi(n - 1440, 0)
		var v: float = ft._mean(ft._col(trace, "speed_mps", r0))
		var rate := absf(ft._track_rate(trace, r0, n))
		var bank: float = ft._mean(ft._col(trace, "roll_deg", r0))
		var climb: float = ft._slope(trace, "alt_m", r0, n)
		var held: bool = absf(bank - degrees) < 5.0 and absf(climb) < 1.0 and flight.crashed == ""
		var n_z: float = ft._mean(PackedFloat64Array(range(r0, n).map(func(r): return ft._load_factor(trace, r))))
		rows.append({ case = "%.0fdeg" % degrees, bank_deg = degrees, held = held, speed_mps = snappedf(v, 0.01), speed_change_mps = snappedf(v - trace.value(0, "speed_mps"), 0.01),
			still_slowing_mps2 = snappedf(ft._slope(trace, "speed_mps", r0, n), 0.01), turn_rate_dps = snappedf(rate, 0.1), radius_m = snappedf(v / deg_to_rad(rate), 0.1) if rate > 0.0 else NAN,
			time_360_s = snappedf(360.0 / rate, 0.1) if rate > 0.0 else NAN, load_factor_g = snappedf(n_z, 0.01), vertical_speed_mps = snappedf(climb, 0.01), bank_held_deg = snappedf(bank, 0.1),
			max_alpha_deg = snappedf(ft._max(PackedFloat64Array(range(r0, n).map(func(r): return ft._alpha_deg(trace, r)))), 0.1),
			extra_elevator_stick = snappedf(ft._mean(PackedFloat64Array(flight.ctx.raw_pitch).slice(r0)) - float(flight.ctx.get("elevator0", NAN)), 0.001),
			rudder_stick = snappedf(ft._mean(PackedFloat64Array(flight.ctx.raw_yaw).slice(r0)), 0.001) })
		if not held:
			notes.append("%.0f°: not sustained (bank %.0f°, %.1f m/s vertical) %s" % [degrees, bank, climb, flight.crashed])
	var kept := rows.filter(func(r): return r.held)
	var metrics := {}
	if limit and not kept.is_empty():
		var tight: Dictionary = kept.reduce(func(a, b): return b if b.radius_m < a.radius_m else a)
		var fast: Dictionary = kept.reduce(func(a, b): return b if b.turn_rate_dps > a.turn_rate_dps else a)
		metrics = { steepest_sustained_bank_deg = kept.map(func(r): return r.bank_deg).max(), tightest_radius_m = tight.radius_m, tightest_radius_bank_deg = tight.bank_deg,
			best_turn_rate_dps = fast.turn_rate_dps, best_turn_rate_bank_deg = fast.bank_deg, best_turn_rate_g = fast.load_factor_g }
	return ft._result(rows.size() == banks.size() and (limit or rows.all(func(r): return r.held)) and not kept.is_empty(), metrics, notes, { table = rows })


# --- Stick feel ---------------------------------------------------------------------------------------------------

## Aileron steps from level flight at the start speed: how fast it rolls for the stick it gets, how soon, and how far it
## still rolls after the stick is centred. The step ends at 90° of bank or after 4 s.
static func roll_feel(ft) -> Dictionary:
	var rows := []
	var notes := []
	for stick: float in ft.param("roll_feel", "sticks"):
		var label := "stick_%.0f" % (100.0 * stick)
		var flight: Dictionary = ft._fly("roll_feel", { speed = ft.v_start, altitude = ft.HIGH }, 6.0, func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
			ctx.suffix = label
			ctx.turned = float(ctx.get("turned", 0.0)) + (s[RB.RATE] * DT if t >= 0.25 else 0.0)
			ctx.turned_col = ctx.get("turned_col", []) + [ctx.turned]
			if t >= 0.25 and not ctx.has("release_t") and (ctx.turned >= PI / 2.0 or t >= 4.25):
				ctx.release_t = t
				ctx.release_turned = ctx.turned
			return { roll = stick if t >= 0.25 and not ctx.has("release_t") else 0.0, throttle = ctx.start_throttle }, func(t: float, _s: PackedFloat64Array, ctx: Dictionary) -> bool:
			return ctx.has("release_t") and t > float(ctx.release_t) + 1.0)
		if not flight.ok:
			notes.append("%s: %s" % [label, flight.message])
			continue
		var trace: RefCounted = flight.trace
		var ctx: Dictionary = flight.ctx
		var p: PackedFloat64Array = ft._col(trace, "p_radps", 0, ft._row_at(trace, float(ctx.release_t)) + 1)
		var peak: float = ft._max(p)
		var t63 := NAN
		for i in range(60, p.size()):
			if p[i] >= 0.632 * peak:
				t63 = i * DT - 0.25
				break
		var bank_times := {}
		for target in [30.0, 90.0]:
			for i in ctx.turned_col.size():
				if ctx.turned_col[i] >= deg_to_rad(target) and i * DT <= float(ctx.release_t) + DT:
					bank_times[target] = i * DT - 0.25
					break
		rows.append({ case = label, stick = stick, peak_roll_rate_dps = _deg(peak), roll_rate_per_stick_dps = _deg(peak / stick),
			time_to_63_percent_s = snappedf(t63, 0.001), time_to_30_deg_s = snappedf(bank_times.get(30.0, NAN), 0.01), time_to_90_deg_s = snappedf(bank_times.get(90.0, NAN), 0.01),
			roll_after_release_deg = _deg(float(ctx.turned) - float(ctx.release_turned)),
			adverse_sideslip_deg = snappedf(ft._max(PackedFloat64Array(range(60, p.size()).map(func(r): return absf(ft._beta_deg(trace, r))))), 0.1) })
	var metrics := {}
	if rows.size() >= 2:
		metrics.rate_per_stick_first_to_last = snappedf(rows[0].roll_rate_per_stick_dps / maxf(rows[-1].roll_rate_per_stick_dps, 0.1), 0.01)
	return ft._result(rows.size() == ft.param("roll_feel", "sticks").size(), metrics, notes, { table = rows })


## Elevator steps from level flight at the start speed, held 1.5 s: load factor and pitch rate per stick, how soon the
## load comes and how much it overshoots.
static func pitch_feel(ft) -> Dictionary:
	var rows := []
	var notes := []
	for stick: float in ft.param("pitch_feel", "sticks"):
		var label := "stick_%.0f" % (100.0 * stick)
		var flight: Dictionary = ft._fly("pitch_feel", { speed = ft.v_start, altitude = ft.HIGH }, 1.75, func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
			ctx.suffix = label
			return { roll = P.roll_damper(s, P.schedule(s, ft.v_start)), pitch = stick if t >= 0.25 else 0.0, throttle = ctx.start_throttle })
		if not flight.ok:
			notes.append("%s: %s" % [label, flight.message])
			continue
		var trace: RefCounted = flight.trace
		var n: int = trace.row_count()
		var g0: float = ft._load_factor(trace, 48)
		var peak := -INF
		var peak_r := 60
		for r in range(60, n):
			if ft._load_factor(trace, r) > peak:
				peak = ft._load_factor(trace, r)
				peak_r = r
		var a0: float = ft._alpha_deg(trace, 48)
		var a_peak: float = ft._alpha_deg(trace, peak_r)
		var t50 := NAN
		for r in range(60, peak_r + 1):
			if ft._load_factor(trace, r) - g0 >= 0.5 * (peak - g0):
				t50 = (r - 60) * DT
				break
		var max_a: float = ft._max(PackedFloat64Array(range(60, n).map(func(r): return ft._alpha_deg(trace, r))))
		rows.append({ case = label, stick = stick, load_gain_g = snappedf(peak - g0, 0.01), load_per_stick_g = snappedf((peak - g0) / stick, 0.01),
			time_to_half_load_s = snappedf(t50, 0.001), time_to_peak_load_s = snappedf((peak_r - 60) * DT, 0.01), peak_pitch_rate_dps = _deg(ft._max(ft._col(trace, "q_radps", 60))),
			load_per_alpha_g_per_rad = snappedf((peak - g0) / deg_to_rad(a_peak - a0), 0.1) if absf(a_peak - a0) > 0.2 else NAN,
			max_alpha_deg = snappedf(max_a, 0.1), stalls = max_a > rad_to_deg(ft.a1) })
	return ft._result(rows.size() == ft.param("pitch_feel", "sticks").size(), {}, notes, { table = rows })


# --- Lines the airplane flies by itself ---------------------------------------------------------------------------

## Knife-edge with the feet off: 90° of bank held with the ailerons, rudder and elevator left at trim. What the
## fuselage and the thrust do alone: how fast it falls and where the nose goes. Its pair is `knife_edge`.
static func knife_edge_no_rudder(ft) -> Dictionary:
	var rows := []
	var notes := []
	var hold: float = ft.param("knife_edge_no_rudder", "seconds")
	var throttle: float = ft.param("knife_edge_no_rudder", "throttle")
	for side in [1.0, -1.0]:
		var label := "right" if side > 0.0 else "left"
		var flight: Dictionary = ft._fly("knife_edge_no_rudder", { speed = maxf(0.8 * ft.vmax, 1.2 * ft.vs), altitude = ft.HIGH }, hold + 3.0, func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
			ctx.suffix = label
			if not ctx.has("in_t") and absf(P.euler(s)[2]) > deg_to_rad(80.0):
				ctx.in_t = t
			return { roll = P.bank_pi(s, side * PI / 2.0, P.schedule(s, ft.v_start), ctx, DT), throttle = throttle }, func(t: float, _s: PackedFloat64Array, ctx: Dictionary) -> bool:
			return ctx.has("in_t") and t >= float(ctx.in_t) + hold)
		if not flight.ok:
			notes.append("%s: %s" % [label, flight.message])
			continue
		var trace: RefCounted = flight.trace
		var ctx: Dictionary = flight.ctx
		if not ctx.has("in_t"):
			notes.append("%s: never reached 80° of bank %s" % [label, flight.crashed])
			continue
		var r0: int = ft._row_at(trace, float(ctx.in_t))
		var n: int = trace.row_count()
		var alt0: float = trace.value(r0, "alt_m")
		var t10 := NAN
		for r in range(r0, n):
			if trace.value(r, "alt_m") <= alt0 - 10.0:
				t10 = (r - r0) * DT
				break
		rows.append({ case = label, seconds = snappedf((n - 1 - r0) * DT, 0.01), height_lost_m = snappedf(alt0 - trace.value(n - 1, "alt_m"), 0.1), time_to_lose_10_m_s = snappedf(t10, 0.01),
			vertical_speed_end_mps = snappedf(ft._slope(trace, "alt_m", maxi(n - 120, r0), n), 0.01),
			nose_drop_deg = snappedf(trace.value(r0, "pitch_deg") - trace.value(n - 1, "pitch_deg"), 0.1),
			heading_change_deg = snappedf(wrapf(trace.value(n - 1, "yaw_deg") - trace.value(r0, "yaw_deg"), -180.0, 180.0), 0.1),
			mean_bank_deg = snappedf(ft._mean(PackedFloat64Array(range(r0, n).map(func(r): return absf(trace.value(r, "roll_deg"))))), 0.1), completed = flight.crashed == "" })
		if flight.crashed != "":
			notes.append("%s: %s" % [label, flight.crashed])
	return ft._result(rows.size() == 2 and rows.all(func(r): return r.completed), {}, notes, { table = rows })


## The two vertical lines of the F3A trim chart (Chipchase/Walpole). The pilot sets a vertical up-line at 3/4 throttle, or
## a down-line at idle, then lets go of the sticks: where the nose goes in body axes is what a pattern pilot corrects
## with thrust angles, decalage and CG. Positive pitch is toward the canopy, positive yaw and roll to the right.
static func trim_lines(ft) -> Dictionary:
	var rows := []
	var notes := []
	var free: float = ft.param("trim_lines", "seconds")
	for named in [["up", 1.0], ["down", -1.0]]:
		var label: String = named[0]
		var upward: bool = named[1] > 0.0
		var line := M.v3(0.0, 0.0, -float(named[1]))
		var start := { speed = maxf(minf(0.9 * ft.vmax, _air_speed_limit(ft)), 1.2 * ft.vs) if upward else maxf(ft.param("trim_lines", "trim_vmax") * ft.vmax, 1.2 * ft.vs), altitude = 150.0 if upward else 800.0 }
		var flight: Dictionary = ft._fly("trim_lines", start, 25.0, func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
			ctx.suffix = label
			var k := P.schedule(s, ft.v_start)
			var throttle: float = ft.param("trim_lines", "up_throttle") if upward else 0.0
			if ctx.has("free_t"):
				for i in 3:
					ctx.swing[i] += s[RB.RATE + i] * DT
				return { throttle = throttle }
			if upward and not ctx.has("line_t"):
				if P.climb_rate(s) < sin(deg_to_rad(75.0)) * P.speed(s):
					var plane := _hold_plane(s, k, ctx)
					return { roll = plane[0], pitch = P.alpha_hold(s, ft.a1 - deg_to_rad(3.0), k, ctx, DT), yaw = plane[1], throttle = 1.0 }
				ctx.line_t = t
			elif not upward and not ctx.has("line_t"):
				if not ctx.has("heading"):
					ctx.heading = P.track(s)
				var now := _push_over(ft, s, PI / 2.0, ctx)
				if now >= PI / 2.0:
					ctx.line_t = t
				var down := _hold_line(s, P.direction(ctx.heading, -now), k, ctx)
				return { roll = _hold_plane(s, k, ctx)[0], pitch = down[0], yaw = down[1], throttle = throttle }
			var sticks := _hold_line(s, line, k, ctx)
			# Let go with the flight path on the line and the body rates stopped, after 4 s of trying, or while an up-line still has 1.2 Vs.
			var still: bool = _off_line(s, line) < deg_to_rad(3.0) and absf(s[RB.RATE + 1]) < 0.07 and absf(s[RB.RATE + 2]) < 0.07
			if t > float(ctx.line_t) + 0.5 and (still or t > float(ctx.line_t) + 4.0 or upward and P.speed(s) < 1.2 * ft.vs):
				ctx.free_t = t
				ctx.still = still
				ctx.free_v = P.speed(s)
				ctx.swing = [0.0, 0.0, 0.0]
			return { roll = _hold_plane(s, k, ctx)[0], pitch = sticks[0], yaw = sticks[1], throttle = throttle }, func(t: float, _s: PackedFloat64Array, ctx: Dictionary) -> bool:
			return ctx.has("free_t") and t >= float(ctx.free_t) + free)
		if not flight.ok:
			notes.append("%s: %s" % [label, flight.message])
			continue
		var ctx: Dictionary = flight.ctx
		if not ctx.has("free_t") or flight.crashed != "":
			notes.append("%s: %s" % [label, flight.crashed if flight.crashed != "" else "the line was not set"])
			continue
		if not ctx.still:
			notes.append("%s: no steady line; released with the nose still moving" % label)
		rows.append({ case = label, release_speed_mps = snappedf(float(ctx.free_v), 0.01), hands_off_s = free, set_cleanly = ctx.still,
			pitch_drift_deg = _deg(ctx.swing[1]), yaw_drift_deg = _deg(ctx.swing[2]), roll_drift_deg = _deg(ctx.swing[0]) })
	return ft._result(rows.size() == 2 and rows.all(func(r): return r.set_cleanly), {}, notes, { table = rows })


## Throttle closed at high level speed and the height held: how long the airplane carries its speed, to 1.3 Vs.
static func decel(ft) -> Dictionary:
	var entry: float = minf(ft.param("decel", "entry_vmax") * ft.vmax, _air_speed_limit(ft))
	var alt0 := 150.0
	var flight: Dictionary = ft._fly("decel", { speed = entry, altitude = alt0 }, 60.0, func(_t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
		var k := P.schedule(s, ft.v_start)
		return { roll = P.bank(s, 0.0, k), pitch = P.hold_altitude(s, alt0, k, ctx, DT), yaw = P.ball(s, k, ctx, DT), throttle = 0.0 }, func(_t: float, s: PackedFloat64Array, _ctx: Dictionary) -> bool:
		return P.speed(s) < 1.3 * ft.vs)
	if not flight.ok:
		return ft._failed(flight)
	var trace: RefCounted = flight.trace
	var n: int = trace.row_count()
	var distance := 0.0
	for r in range(1, n):
		distance += trace.value(r, "speed_mps") * DT
	var v0: float = trace.value(0, "speed_mps")
	var half := NAN
	for r in n:
		if trace.value(r, "speed_mps") <= 0.7071 * v0:
			half = trace.value(r, "t_s")
			break
	var slowed: bool = trace.value(n - 1, "speed_mps") < 1.3 * ft.vs + 0.1
	var height_error := maxf(absf(ft._max(ft._col(trace, "alt_m")) - alt0), absf(ft._min(ft._col(trace, "alt_m")) - alt0))
	return ft._result(slowed and flight.crashed == "" and height_error < 5.0, { entry_speed_mps = snappedf(v0, 0.01), time_to_1_3vs_s = snappedf(trace.value(n - 1, "t_s"), 0.01),
		distance_to_1_3vs_m = snappedf(distance, 0.1), time_to_half_energy_s = snappedf(half, 0.01), initial_deceleration_g = snappedf(-ft._slope(trace, "speed_mps", 60, 300) / ft.G, 0.001),
		height_error_m = snappedf(height_error, 0.01) }, [] if slowed else ["did not slow to 1.3 Vs in 60 s: idle thrust carries it"])


## The slowest loop: the `loop` law flown from rising entry speeds. The first entry that closes with airspeed left over
## the top is the least a pilot needs.
static func loop_entry(ft) -> Dictionary:
	var rows := []
	var notes := []
	var target: float = ft.a1 - deg_to_rad(2.0)
	for factor: float in ft.param("loop_entry", "entries_vs"):
		var speed: float = factor * ft.vs
		if speed > _air_speed_limit(ft):
			notes.append("%.1f Vs is above the level speed and was not flown" % factor)
			continue
		var flight: Dictionary = ft._fly("loop_entry", { speed = speed, altitude = ft.HIGH }, 15.0, func(_t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
			ctx.suffix = "%.1fVs" % factor
			ctx.turned = float(ctx.get("turned", 0.0)) + s[RB.RATE + 1] * DT
			ctx.beta = maxf(float(ctx.get("beta", 0.0)), absf(P.beta(s)))
			if ctx.turned <= PI:
				ctx.top_up = P.up_body(s)[2] # +1 on its back, -1 upright
			ctx.end_up = P.up_body(s)[2]
			var k := P.schedule(s, ft.v_start)
			var plane := _hold_plane(s, k, ctx)
			return { roll = plane[0], yaw = plane[1], pitch = P.alpha_hold(s, target, k, ctx, DT), throttle = ft.param("loop_entry", "throttle") }, func(_t: float, _s: PackedFloat64Array, ctx: Dictionary) -> bool:
			return float(ctx.get("turned", 0.0)) >= TAU)
		if not flight.ok:
			notes.append("%.1f Vs: %s" % [factor, flight.message])
			continue
		var trace: RefCounted = flight.trace
		var n: int = trace.row_count()
		var alt0: float = trace.value(0, "alt_m")
		var closed: bool = float(flight.ctx.turned) >= TAU and flight.crashed == ""
		var least: float = ft._min(ft._col(trace, "speed_mps"))
		# A loop: on its back at the half, upright at the end, and no more height given away than a tenth of its size.
		var size: float = ft._max(ft._col(trace, "alt_m")) - ft._min(ft._col(trace, "alt_m"))
		var upright: bool = float(flight.ctx.top_up) > cos(deg_to_rad(40.0)) and float(flight.ctx.end_up) < -cos(deg_to_rad(40.0))
		var clean: bool = closed and upright and rad_to_deg(float(flight.ctx.beta)) < 20.0 and trace.value(n - 1, "alt_m") > alt0 - 0.1 * size
		rows.append({ case = "%.1fVs" % factor, entry_speed_mps = snappedf(speed, 0.01), closed = closed, clean = clean, off_plane_at_top_deg = _deg(acos(clampf(float(flight.ctx.top_up), -1.0, 1.0))), time_s = snappedf(flight.t_end, 0.01),
			height_m = snappedf(ft._max(ft._col(trace, "alt_m")) - alt0, 0.1), height_change_m = snappedf(trace.value(n - 1, "alt_m") - alt0, 0.1), min_speed_mps = snappedf(least, 0.01),
			max_load_factor_g = snappedf(ft._max_load(trace), 0.01), max_sideslip_deg = _deg(float(flight.ctx.beta)) })
	var clean := rows.filter(func(r): return r.clean)
	return ft._result(not rows.is_empty(), { least_clean_entry_mps = clean[0].entry_speed_mps if not clean.is_empty() else NAN, least_clean_entry = clean[0].case if not clean.is_empty() else "none" }, notes, { table = rows })


# --- Flaps --------------------------------------------------------------------------------------------------------

## What the flaps change: the power-off stall at each position, the lift-off from the runway, and the trim change when
## they come down hands off. Skipped on an aircraft without flaps.
static func flaps_effect(ft) -> Dictionary:
	if not ft.session.flaps_available():
		return ft._result(false, {}, ["this aircraft has no flaps"], { skipped = true })
	var rows := []
	var notes := []
	var clean_vs: float = ft.vs
	var own: float = ft.flap_fraction
	for fraction: float in ft.param("flaps_effect", "fractions"):
		ft.flap_fraction = fraction
		ft.trace_tag = "flaps_%.0f_" % (100.0 * fraction)
		var row := { case = "flaps_%.0f" % (100.0 * fraction), flaps = fraction }
		var stall: Dictionary = ft._stall("stall", 0.0, false)
		row.stall_valid = stall.valid
		if stall.valid:
			row.stall_speed_mps = stall.metrics.stall_speed_mps
			ft.vs = float(stall.metrics.stall_speed_mps)
		else:
			notes.append("flaps %.0f %%: no power-off stall" % (100.0 * fraction))
		if ft.runway_supported():
			var takeoff: Dictionary = ft._takeoff()
			row.takeoff_valid = takeoff.valid
			row.liftoff_speed_mps = takeoff.metrics.get("liftoff_speed_mps", NAN)
			row.ground_roll_m = takeoff.metrics.get("ground_roll_m", NAN)
		ft.vs = clean_vs
		rows.append(row)
	ft.flap_fraction = 0.0
	ft.trace_tag = ""
	var speed: float = ft.param("flaps_effect", "speed_vs") * clean_vs
	var full: float = ft.param("flaps_effect", "fractions").max()
	var flight: Dictionary = ft._fly("flaps_lowered", { speed = speed, altitude = ft.HIGH }, 9.0, func(t: float, s: PackedFloat64Array, ctx: Dictionary) -> Dictionary:
		if t >= 1.0:
			ft.session._flap_requested = full
		return { roll = P.bank(s, 0.0, P.schedule(s, ft.v_start)), throttle = ctx.start_throttle })
	ft.flap_fraction = own
	var metrics := {}
	if flight.ok and flight.crashed == "":
		var trace: RefCounted = flight.trace
		var alts: PackedFloat64Array = ft._col(trace, "alt_m")
		var pitches: PackedFloat64Array = ft._col(trace, "pitch_deg")
		metrics = { lowered_at_mps = snappedf(speed, 0.01), lowered_to = full, balloon_m = snappedf(ft._max(alts) - alts[0], 0.1), most_nose_up_deg = snappedf(ft._max(pitches) - pitches[0], 0.1),
			most_nose_down_deg = snappedf(ft._min(pitches) - pitches[0], 0.1), speed_change_8_s_mps = snappedf(trace.value(trace.row_count() - 1, "speed_mps") - trace.value(0, "speed_mps"), 0.01) }
	else:
		notes.append("flaps lowered in flight: %s" % (flight.message if not flight.ok else flight.crashed))
	return ft._result(not metrics.is_empty() and rows.all(func(r): return r.stall_valid and r.get("takeoff_valid", true)), metrics, notes, { table = rows })
