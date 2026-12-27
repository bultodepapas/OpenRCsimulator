## SG-07…10. Experimental airborne pair. One sampled kernel owns both bodies,
## controls, actuator histories, release ledger and controller phase.
extends RefCounted

const Actor := preload("res://vehicles/glider/tow_actor.gd")
const Line := preload("res://vehicles/glider/tow_line.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const RK := preload("res://physics/integrator.gd")
const Prop := preload("res://physics/propulsion.gd")
const Wind := preload("res://physics/wind_config.gd")
const Sim := preload("res://sim/simulation.gd")
const Vehicle := preload("res://sim/vehicle_model.gd")
const MAX_ID := 9007199254740991
const LAYOUT := "sg-air-tow-v1"
const STEP := 240
const OPEN_BY := 24
enum Mode { GENERATION, SEQUENCE, OPENED, REASON, ESCAPE, END }
enum End { FLYING, NEAR, LOW }
enum Release { NONE, PILOT, LIMIT, TIMEOUT }

var tug := Actor.new()
var glider := Actor.new()
var sim := Sim.new()
var generation := 1
var large := false
var breeze := false
var tug_name := ""
var speed := 13.0
var length_m := 20.0
var stiffness := 32.0
var damping := 4.0
var tow_arm := M.v3(-0.07, 0, -0.10)
var nose := M.v3(0.38, 0, 0.0)
var native_line: Object
var airspeed_trim := 0.0
var climb_duty := 0.0
# Aux spans: tug servos, glider servos, held tug controls, glider
# controls, detached spring energy and two orbit centre coordinates.
# The continuous tail holds glider body, tug extras, then glider extras.
var ta := 0
var ga := 0
var tx := 0
var tc := 0
var start: Dictionary


func close() -> void:
	if is_instance_valid(sim): sim.free()
	tug.close()
	glider.close()


func prepare(minuet: bool, prefer_native: bool, crosswind := false) -> String:
	if not start.is_empty() or Engine.physics_ticks_per_second != STEP: return "Expected fresh 240 Hz tow."
	large = minuet
	if large:
		speed = 15.0
		length_m = 25.0
		stiffness = 70.0
		damping = 10.0
		nose = M.v3(0.52, 0, 0.12)
	tug_name = "stik_electric_6s" if large else "turbo_lumber_evolution"
	breeze = crosswind
	var weather := Wind.spatial_defaults()
	if breeze:
		var profile: Dictionary = weather.spatial_wind.profile
		profile.reference_speed_mps = 1.5
		profile.reference_from_deg = 135.0
		profile.free_air_wind_ned_mps = [1.5, -1.5, 0.0]
	var error := tug.prepare("res://data/aircraft/" + tug_name + ".json", speed, true, weather, prefer_native)
	if not error.is_empty(): return error
	var name := "minuet_e" if large else "glider_trainer"
	error = glider.prepare("res://data/aircraft/glider/" + name + ".json", speed, false, weather, prefer_native)
	if not error.is_empty(): return error
	if prefer_native and ClassDB.class_exists("OpenRCTowLine"):
		native_line = ClassDB.instantiate("OpenRCTowLine")
	ta = tug.initial.aux.size()
	ga = ta + glider.initial.aux.size()
	tc = ga + tug.controls.size()
	tx = 13 + tug.initial.extra.size()
	airspeed_trim = tug.evaluator.start.alpha
	var vehicle := Vehicle.new()
	vehicle.callback_protocol = Vehicle.PROTOCOL_FRAMED_SAMPLED
	vehicle.state_layout_identity = LAYOUT + (":minuet" if large else ":trainer") + (":se" if breeze else ":calm")
	vehicle.identity = {vehicle = LAYOUT, tug = tug.source, glider = glider.source,
		weather = weather, tug_stage = tug.evaluator.stage_backend_identity(),
		glider_stage = glider.evaluator.stage_backend_identity(), native_line = native_line != null,
		tow_arm = tow_arm, nose = nose, length_m = length_m, stiffness = stiffness, damping = damping}
	vehicle.input_size = 5
	vehicle.modes_size = Mode.size()
	vehicle.aux_size = tc + 7
	vehicle.continuous_size = tx + glider.initial.extra.size()
	vehicle.sample_tick = _sample
	vehicle.stage_sampled = _stage
	vehicle.endpoint_transition = _endpoint
	vehicle.state_validator = _valid
	if not sim.set_model(vehicle): return "Tow model refused."
	sim.mass = tug.data.mass_kg
	sim.inertia = tug.data.inertia.duplicate()
	start = _initial_frame()
	if start.is_empty(): return "No climb reserve at tow airspeed."
	return reset(false)


func reset(next := true) -> String:
	var id := generation + int(next)
	var frame := start.duplicate(true)
	frame.modes[Mode.GENERATION] = id
	var candidate := sim.prepare_reset_frame(frame, PackedFloat64Array([0, 0, 0, 0, id]))
	if not candidate.ok: return candidate.message
	if not sim.commit_prepared_reset_frame(candidate): return "Tow reset refused."
	generation = id
	return ""


## Match both flight paths and approximate the initial drag and weight along
## the tow. The resulting state is a launch estimate, not a joint trim solve.
func _initial_frame() -> Dictionary:
	var climb := M.asin_(1.5 / speed)
	var t: PackedFloat64Array = tug.initial.body.duplicate()
	var g: PackedFloat64Array = glider.initial.body.duplicate()
	var gt: Dictionary = glider.evaluator.start
	var tt: Dictionary = tug.evaluator.start
	var tq := M.q_from_euler(PI/2, tt.alpha + climb, 0.0)
	var gq := M.q_from_euler(PI/2, gt.alpha + climb, 0.0)
	for i in 4:
		t[6+i] = tq[i]
		g[6+i] = gq[i]
	var pull: float = glider.data.mass_kg * sim.gravity * (M.sin_(climb) - M.sin_(gt.gamma))
	var target: float = tt.thrust + pull + tug.data.mass_kg * sim.gravity * M.sin_(climb)
	var low := tug.controls[3]
	var high := 0.95
	var rpm := 0.0
	var prop: Dictionary = tug.data.propulsion
	var rho := tug.evaluator.air_density(t)
	var u := M.dot(tt.state.slice(3, 6), Prop.axis(prop))
	for i in 14:
		climb_duty = (low + high) * 0.5
		var point := Prop.steady_operating_point(climb_duty, u, prop, rho)
		if not point.ok: return {}
		rpm = point.rpm
		if Prop.thrust_torque(tt.state.slice(3, 6), rpm, prop, rho)[0] < target: low = climb_duty
		else: high = climb_duty
	if high >= 0.95: return {}
	var angle := climb - (0.20 if large else 0.0)
	var delta := M.scale(M.v3(0, M.cos_(angle), -M.sin_(angle)), length_m + pull / stiffness)
	var relative := M.add(delta, M.sub(M.q_rotate(gq, nose), M.q_rotate(tq, tow_arm)))
	g[0] = 80.0
	g[1] = -80.0
	for i in 3: t[i] = g[i] + relative[i]
	# Re-orient the aerodynamic trim velocity first. Add the local field
	# exactly once, after the final climb attitude and hook spacing are set.
	var tv := M.add(tt.state.slice(3, 6), M.q_rotate(M.q_conj(tq), tug.evaluator.wind_at(0, t)))
	var gv := M.add(gt.state.slice(3, 6), M.q_rotate(M.q_conj(gq), glider.evaluator.wind_at(0, g)))
	for i in 3:
		t[3+i] = tv[i]
		g[3+i] = gv[i]
	var aux: PackedFloat64Array = tug.initial.aux + glider.initial.aux + tug.controls + glider.controls + PackedFloat64Array([0, 0, 0])
	var extra: PackedFloat64Array = g + tug.initial.extra + glider.initial.extra
	extra[13+tug.rotor] = rpm
	aux[0] = rpm
	aux[ga+3] = climb_duty
	return {body = t, continuous = extra, aux = aux, modes = PackedInt64Array([generation, 0, -1, 0, 0, End.FLYING])}


func line(t: PackedFloat64Array, g: PackedFloat64Array, connected: bool) -> Dictionary:
	if native_line != null:
		return native_line.evaluate(t, g, tow_arm, nose, length_m, stiffness, damping, connected)
	return Line.evaluate(t, g, tow_arm, nose, length_m, stiffness, damping, connected)


func attached() -> bool:
	return sim.modes[Mode.OPENED] < 0


func finished() -> bool:
	return sim.modes[Mode.END] != End.FLYING


func advance(roll: float, pitch: float, yaw: float, release_id: int) -> bool:
	if finished(): return false
	var before := sim.tick
	sim.inputs = PackedFloat64Array([roll, pitch, yaw, release_id, generation])
	sim.step()
	return sim.tick == before + 1


func _sample(frame: Dictionary, input: PackedFloat64Array, clock: Dictionary) -> Variant:
	var m: PackedInt64Array = frame.modes.duplicate()
	if m[Mode.END] != End.FLYING: return null
	var id := input[3]
	if input[4] != m[Mode.GENERATION] or id < 0 or id > MAX_ID or floorf(id) != id or (id > 0 and id < m[Mode.SEQUENCE]):
		return null
	for i in 3:
		if absf(input[i]) > 1: return null
	var t: PackedFloat64Array = frame.body
	var g: PackedFloat64Array = frame.continuous.slice(0, 13)
	var held: PackedFloat64Array = frame.aux.slice(ga, tc)
	var energy: float = frame.aux[tc+4]
	var centre: PackedFloat64Array = frame.aux.slice(tc+5)
	var linked := m[Mode.OPENED] < 0
	var cable := line(t, g, linked)
	if cable.is_empty(): return null
	var opening := false
	if linked:
		var reason := Release.NONE
		if id > m[Mode.SEQUENCE]: reason = Release.PILOT
		elif clock.tick >= OPEN_BY * STEP: reason = Release.TIMEOUT
		elif cable.tension > (55.0 if large else 18.0) or cable.distance < length_m * 0.65 \
				or absf(t[2] - g[2]) > length_m * 0.55 or minf(-t[2], -g[2]) < 18.0:
			reason = Release.LIMIT
		if reason != Release.NONE:
			m[Mode.OPENED] = clock.tick
			m[Mode.REASON] = reason
			# Favour the orbit farther from the projected glider track.
			var v := M.q_rotate(t.slice(6, 10), t.slice(3, 6))
			var gv := M.q_rotate(g.slice(6, 10), g.slice(3, 6))
			var track := M.atan2_(v[1], v[0])
			var best := -INF
			for side: int in [-1, 1]:
				var n := t[0] + 2.3*v[0] - side * _radius() * M.sin_(track)
				var e := t[1] + 2.3*v[1] + side * _radius() * M.cos_(track)
				var dn := n - g[0] - 5.0*gv[0]
				var de := e - g[1] - 5.0*gv[1]
				var score := dn*dn + de*de + 4.0*n
				if score > best:
					centre = PackedFloat64Array([n, e])
					best = score
					m[Mode.ESCAPE] = side
			energy = cable.energy
			opening = true
	m[Mode.SEQUENCE] = maxi(m[Mode.SEQUENCE], int(id))
	if clock.tick % 4 == 0 or opening:
		held = _guide(t, m, clock.tick, cable, centre)
	var pilot := glider.controls.duplicate()
	for i in 3: pilot[i] = clampf(pilot[i] + input[i], -1, 1)
	var a := tug.sample(t, frame.continuous.slice(13, tx), frame.aux.slice(0, ta), held, clock)
	var b := glider.sample(g, frame.continuous.slice(tx), frame.aux.slice(ta, ga), pilot, clock)
	if a.size() != ta or b.size() != ga-ta: return null
	return {aux = a + b + held + pilot + PackedFloat64Array([energy]) + centre, modes = m}


func _radius() -> float:
	return speed * speed / (sim.gravity * M.tan_(deg_to_rad(20)))


func _guide(body: PackedFloat64Array, modes: PackedInt64Array, tick: int, cable: Dictionary, centre: PackedFloat64Array) -> PackedFloat64Array:
	var e := M.q_to_euler(body.slice(6, 10))
	var air := tug.evaluator.air_data(body, float(tick)/STEP)
	var connected := modes[Mode.OPENED] < 0
	var target := 0.0
	var gamma := M.asin_(1.5 / speed)
	var duty := climb_duty
	if connected:
		# Hold the departure heading, then ease into a broad left turn.
		var remaining := wrapf(e[0] + PI/2, -PI/2, PI*1.5)
		var departure := clampf((PI/2 - e[0]) * 1.1, -0.14, 0.14)
		var turn := clampf(-0.65 * remaining, -deg_to_rad(6 if large else 8), 0.14)
		target = lerpf(departure, turn, clampf((float(tick)/STEP - 6.0)/3.0, 0, 1))
		if large:
			# Compensate propeller roll and damp yaw from the offset hitch.
			target += 0.060 + 0.55 * (target * sim.gravity / speed - body[12])
		if cable.tension == 0.0: target *= 0.5
	else:
		var elapsed := float(tick - modes[Mode.OPENED]) / STEP
		# Ground-referenced orbit. Close the radial error with a bounded
		# intercept angle, then track the tangent even in a drifting air mass.
		var side := modes[Mode.ESCAPE]
		var n := body[0] - centre[0]
		var east := body[1] - centre[1]
		var v := M.q_rotate(body.slice(6, 10), body.slice(3, 6))
		var radius := _radius()
		var intercept := M.atan2_(sqrt(n*n + east*east) - radius, radius * 0.55)
		var course := M.atan2_(east, n) + side * (PI/2 + intercept)
		var error := wrapf(course - M.atan2_(v[1], v[0]), -PI, PI)
		var bank := M.atan2_(v[0]*v[0] + v[1]*v[1], sim.gravity * radius)
		target = clampf(side * bank + 0.85 * error, -0.53, 0.53) * clampf(elapsed - 1, 0, 1)
		gamma = clampf((-body[2] - 60.0) * -0.003, -0.06, 0.06)
		duty = tug.controls[3] + 0.02
	var dv: float = air.V - speed
	var result := tug.controls.duplicate()
	result[0] = clampf(result[0] + 1.2 * (target - e[2]) - 0.18 * body[10], -0.8, 0.8)
	result[1] = clampf(result[1] + 1.45 * (airspeed_trim + gamma - e[1]) - 0.28 * body[11] + 0.035 * dv + 0.18 * e[2]*e[2], -0.8, 0.8)
	result[2] = clampf(result[2] + 3.0 * air.beta - 0.15 * body[12] + 0.2 * target, -0.7, 0.7)
	result[3] = clampf(duty - 0.08 * dv, 0.24, 0.97)
	return result


func _stage(t: PackedFloat64Array, x: PackedFloat64Array, at: float, ctx: Dictionary) -> Variant:
	var g := x.slice(0, 13)
	if not Sim.state_is_valid(g) or not Sim.state_is_valid(t): return null
	var cable := line(t, g, ctx.modes[Mode.OPENED] < 0)
	if cable.is_empty(): return null
	var a := tug.stage(t, x.slice(13, tx), ctx.aux.slice(0, ta), ctx.aux.slice(ga, tc), at, ctx.sample_time_s, cable.tug)
	var b := glider.stage(g, x.slice(tx), ctx.aux.slice(ta, ga), ctx.aux.slice(tc, tc+4), at, ctx.sample_time_s, cable.glider)
	if a.is_empty() or b.is_empty(): return null
	var loads: PackedFloat64Array = b.loads
	var rate := RB.derivative(g, glider.data.mass_kg, glider.data.inertia, glider.inverse,
		loads.slice(0, 3), loads.slice(3), sim.gravity, b.rotor_momentum)
	return {loads = a.loads, derivative = rate + a.derivative + b.derivative, rotor_momentum = a.rotor_momentum}


func _endpoint(previous: Dictionary, frame: Dictionary, _ctx: Dictionary) -> Variant:
	var x: PackedFloat64Array = frame.continuous
	if not Sim.state_is_valid(x.slice(0, 13)): return null
	frame.continuous = RK.normalize_attitude(x.slice(0, 13)) + x.slice(13)
	frame.aux[0] = x[13+tug.rotor]
	# Stop this airborne exercise before possible ground or airframe contact.
	# Relative swept CG segment against deliberately padded exclusion spheres.
	var a := M.sub(previous.body.slice(0, 3), previous.continuous.slice(0, 3))
	var b := M.sub(frame.body.slice(0, 3), x.slice(0, 3))
	var d := M.sub(b, a)
	var dd := M.dot(d, d)
	var u := clampf(-M.dot(a, d) / dd, 0, 1) if dd > 0 else 0.0
	if M.norm(M.add(a, M.scale(d, u))) < (4.0 if large else 3.0):
		frame.modes[Mode.END] = End.NEAR
	elif minf(-frame.body[2], -x[2]) < 3.0:
		frame.modes[Mode.END] = End.LOW
	frame.events = []
	return frame


func _valid(frame: Dictionary, ctx: Dictionary) -> bool:
	var g: PackedFloat64Array = frame.continuous.slice(0, 13)
	var m: PackedInt64Array = frame.modes
	if m[Mode.GENERATION] < 1 or m[Mode.GENERATION] > MAX_ID or m[Mode.SEQUENCE] < 0 or m[Mode.SEQUENCE] > MAX_ID: return false
	if m[Mode.OPENED] < 0 and (m[Mode.SEQUENCE] != 0 or frame.aux[tc+4] != 0): return false
	if m[Mode.REASON] == Release.PILOT and m[Mode.SEQUENCE] == 0: return false
	if m[Mode.REASON] == Release.TIMEOUT and m[Mode.OPENED] != STEP * OPEN_BY: return false
	if frame.aux[tc+4] < 0 or frame.aux[0] != frame.continuous[13+tug.rotor]: return false
	for i in range(ga, tc+4):
		if absf(frame.aux[i]) > 1: return false
	var q := g.slice(6, 10)
	var norm := q[0]*q[0] + q[1]*q[1] + q[2]*q[2] + q[3]*q[3]
	return Sim.state_is_valid(g) and absf(norm - 1) < 1e-12 \
		and m[Mode.OPENED] >= -1 and m[Mode.OPENED] < ctx.tick \
		and (m[Mode.OPENED] == -1) == (m[Mode.REASON] == Release.NONE) \
		and m[Mode.REASON] in Release.values() and m[Mode.END] in End.values() \
		and (m[Mode.ESCAPE] == 0 if m[Mode.OPENED] < 0 else absi(m[Mode.ESCAPE]) == 1) \
		and frame.aux[0] > 0.0 and frame.aux[ta] == 0.0 and frame.aux[tc+3] == 0.0 \
		and (not large or (frame.continuous[tx] == 0.0 and frame.continuous[tx+1] > 0.0))
