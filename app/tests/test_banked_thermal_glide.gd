# M5-W-AUD-12/23/26. A stopped-prop Stik flies real fixed-step banked glides.
# The cell is the stock drifting preset; the offset orbit shares that same cell.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Wind := preload("res://physics/wind_config.gd")
const Trim := preload("res://physics/trim.gd")
const Dynamics := preload("res://physics/dynamics.gd")
const Air := preload("res://physics/air_data.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const STIK := "res://data/aircraft/jensen_ugly_stik_60.json"
const EPOCH := 191.0
const DURATION := 12.0
const BANK := PI / 4.0
const CELL_N := 220.0
const RADIUS := 35.0
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var backend := "gdscript_reference"
	var only := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--backend="):
			backend = arg.trim_prefix("--backend=")
		elif arg.begins_with("--case="):
			only = arg.trim_prefix("--case=")
	var calm := Wind.preset("calm")
	var thermal := Wind.preset("spatial-thermal-soaring-v2")
	if not _check("stock weather presets exist", not calm.is_empty() and not thermal.is_empty()):
		quit(1)
		return
	thermal.spatial_wind.identity.epoch_offset_s = EPOCH
	thermal.spatial_wind.thermal_field.identity.epoch_offset_s = EPOCH
	var background := thermal.duplicate(true)
	background.spatial_wind.thermal_field.cells = []
	var results := {}
	for speed: float in [13.0, 14.0, 15.0]:
		for direction: float in [-1.0, 1.0]:
			var label := "calm_%.0f_%+.0f" % [speed, direction]
			if only.is_empty() or only == label:
				results[label] = _fly(label, calm, speed, direction, false, 0.0, backend)
	for direction: float in [-1.0, 1.0]:
		var background_label := "background_13_%+.0f" % direction
		if only.is_empty() or only == background_label:
			results[background_label] = _fly(background_label, background, 13.0, direction, false, 0.0, backend)
		for offset: float in [0.0, 55.0]:
			var label := "thermal_%.0f_%+.0f" % [offset, direction]
			if only.is_empty() or only == label:
				results[label] = _fly(label, thermal, 13.0, direction, true, offset, backend)
	_check("requested cases exist", not results.is_empty())
	if only.is_empty():
		for direction: float in [-1.0, 1.0]:
			var reference: Dictionary = results["background_13_%+.0f" % direction]
			var centered: Dictionary = results["thermal_0_%+.0f" % direction]
			var offset: Dictionary = results["thermal_55_%+.0f" % direction]
			if not reference.is_empty() and not centered.is_empty() and not offset.is_empty():
				_check("centered orbit spends more time in core", centered.core_fraction > 0.65 and offset.core_fraction < centered.core_fraction - 0.35)
				_check("centered cell supplies more mean lift", centered.mean_updraft > offset.mean_updraft + 0.2 and centered.mean_updraft > 0.3)
				_check("centered cell improves energy trend over matching background", centered.energy_rate > reference.energy_rate + 0.2)
	print("Banked thermal glide: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


# Independent six-equation steady-turn solve: beta=0 and bank are prescribed;
# alpha, elevator, gamma, aileron, rudder and yaw rate solve three body-velocity
# and three angular accelerations. It uses the installed aircraft force law.
func _turn_state(x: PackedFloat64Array, speed: float, bank: float, position: PackedFloat64Array) -> PackedFloat64Array:
	var state: PackedFloat64Array = Trim.state_for(speed, x[0], x[2], 0.0, position, 0.0, bank)
	var theta: float = M.q_to_euler(state.slice(RB.ATT, RB.ATT + 4))[1]
	state[RB.RATE] = -x[5] * sin(theta)
	state[RB.RATE + 1] = x[5] * sin(bank) * cos(theta)
	state[RB.RATE + 2] = x[5] * cos(bank) * cos(theta)
	return state


func _turn_residual(x: PackedFloat64Array, speed: float, bank: float, model: Dictionary, gravity: float) -> PackedFloat64Array:
	var state := _turn_state(x, speed, bank, M.v3(0, 0, -100))
	var deflections := {elevator = x[1], aileron_right = x[3], aileron_left = -x[3], rudder = x[4]}
	var evaluated: Dictionary = Dynamics.evaluate(state, model, deflections, 0.0, Air.RHO_SEA_LEVEL, M.v3(0, 0, 0), gravity)
	var dot: PackedFloat64Array = evaluated.derivative
	return PackedFloat64Array([dot[3], dot[4], dot[5], dot[10], dot[11], dot[12]])


func _norm6(a: PackedFloat64Array) -> float:
	var maximum := 0.0
	for v: float in a:
		if not is_finite(v):
			return INF
		maximum = maxf(maximum, absf(v))
	return maximum


func _equilibrium(speed: float, bank: float, model: Dictionary, gravity: float, glide: Dictionary) -> Dictionary:
	var x := PackedFloat64Array([glide.alpha, glide.elevator, glide.gamma, glide.aileron, glide.rudder, gravity * tan(bank) / speed])
	for iteration: int in 30:
		var residual := _turn_residual(x, speed, bank, model, gravity)
		var norm := _norm6(residual)
		if norm < 1e-9:
			return {ok = true, x = x, residual = norm, iterations = iteration}
		if not is_finite(norm):
			break
		var jac := []
		for row: int in 6:
			jac.append(PackedFloat64Array([0, 0, 0, 0, 0, 0]))
		for column: int in 6:
			var delta := 1e-7 * maxf(1.0, absf(x[column]))
			var shifted := x.duplicate()
			shifted[column] += delta
			var r := _turn_residual(shifted, speed, bank, model, gravity)
			for row: int in 6:
				jac[row][column] = (r[row] - residual[row]) / delta
		var rhs := PackedFloat64Array()
		for v: float in residual:
			rhs.append(-v)
		var step: PackedFloat64Array = Trim.solve_linear(jac, rhs)
		if step.size() != 6:
			break
		for j: int in 6:
			x[j] += step[j]
	return {ok = false, x = x, residual = _norm6(_turn_residual(x, speed, bank, model, gravity))}


func _cell_center_east(time_s: float) -> float:
	return -120.0 - 1.5 * log(100.0 / 0.03) / log(10.0 / 0.03) * (EPOCH + time_s - 15.0)


func _fly(label: String, weather: Dictionary, speed: float, direction: float, has_cell: bool, offset: float, backend: String) -> Dictionary:
	var session := Flight.new()
	session.input_enabled = false
	session.physics_enabled = false
	if not _check(label + " setup", session.setup_stage_backend(backend) and session.setup_weather(weather)):
		session.free()
		return {}
	session.setup(STIK)
	if not _check(label + " Stik flyable", session.is_flyable()):
		session.free()
		return {}
	session.set_start_altitude(100.0)
	var glide: Dictionary = session.trim_at(speed, "glide")
	if not _check(label + " glide trim", glide.ok):
		session.free()
		return {}
	var bank := direction * BANK
	var eq := _equilibrium(speed, bank, session.aircraft.model, session.sim.gravity, glide)
	if not _check(label + " turn equilibrium", eq.ok):
		printerr("equilibrium ", label, " ", eq)
		session.free()
		return {}
	var x: PackedFloat64Array = eq.x
	var turns: Dictionary = session.throws_deg()
	var controls := PackedFloat64Array([-x[3] / deg_to_rad(turns.aileron), -x[1] / deg_to_rad(turns.elevator), -x[4] / deg_to_rad(turns.rudder)])
	if not _check(label + " turn controls in range", absf(controls[0]) < 1.0 and absf(controls[1]) < 1.0 and absf(controls[2]) < 1.0):
		session.free()
		return {}
	var radius := speed * cos(x[2]) / absf(x[5])
	var spatial_world := not label.begins_with("calm_")
	var center_e := _cell_center_east(0.0) if spatial_world else 0.0
	var position := M.v3(CELL_N + offset, center_e - direction * radius, -100.0)
	session.start.state = _turn_state(x, speed, bank, position)
	session.start.roll_command = controls[0]
	session.start.pitch_command = controls[1]
	session.start.yaw_command = controls[2]
	session.reset()
	var sim: Node = session.sim
	if not _check(label + " reset and actual backend", session.start_error.is_empty() and sim.tick == 0 and sim.dt() == 1.0/240.0
			and session.stage_backend_identity().backend == backend and session.start.mode == "glide"):
		printerr(label, " ", session.start_error, " ", session.stage_backend_status())
		session.free()
		return {}
	var initial := _sample(session, spatial_world)
	var last := initial
	var min_speed: float = initial.speed
	var max_speed: float = initial.speed
	var min_bank: float = initial.bank
	var max_bank: float = initial.bank
	var rate_roll := eq_state_rate(x, bank, speed, 0)
	var rate_pitch := eq_state_rate(x, bank, speed, 1)
	var yaw_total := 0.0
	var core_count := 0
	var up_sum := 0.0
	var air_sink_sum := 0.0
	var climbing_count := 0
	var gaining_count := 0
	var max_control := 0.0
	var max_beta := 0.0
	var min_height: float = initial.height
	var max_radius := 0.0
	var min_radius := INF
	var running_ok := true
	var ticks := roundi(DURATION / sim.dt())
	for i: int in ticks:
		# Feedback preserves the solved steady bank and airspeed while allowing
		# atmospheric forces to affect the trajectory and energy.
		var state: PackedFloat64Array = sim.state
		var roll_cmd := clampf(1.0 * (bank - last.bank) - 0.2 * (state[10] - rate_roll), -0.5, 0.5)
		var pitch_cmd := clampf(0.05 * (last.speed - speed) - 0.12 * (state[11] - rate_pitch), -0.5, 0.5)
		var yaw_cmd := clampf(5.0 * last.beta, -0.5, 0.5)
		session.commands = {roll = roll_cmd, pitch = pitch_cmd, yaw = yaw_cmd, throttle = 0.0}
		sim.inputs = session._inputs()
		for axis: int in 3:
			max_control = maxf(max_control, absf(sim.inputs[axis]))
		sim.step()
		if sim.tick != i + 1:
			running_ok = false
			break
		var sample := _sample(session, spatial_world)
		min_speed = minf(min_speed, sample.speed)
		max_speed = maxf(max_speed, sample.speed)
		min_bank = minf(min_bank, sample.bank)
		max_bank = maxf(max_bank, sample.bank)
		yaw_total += wrapf(sample.yaw - last.yaw, -PI, PI)
		if spatial_world and sample.radius < RADIUS:
			core_count += 1
		up_sum += sample.up
		air_sink_sum += sample.air_sink
		if sample.ground_sink < 0.0:
			climbing_count += 1
		if sample.energy > last.energy:
			gaining_count += 1
		max_beta = maxf(max_beta, absf(sample.beta))
		min_height = minf(min_height, sample.height)
		if spatial_world:
			max_radius = maxf(max_radius, sample.radius)
			min_radius = minf(min_radius, sample.radius)
		running_ok = running_ok and sim.inputs[3] == 0.0 and not session.engine_running and sim.aux[Flight.AUX_RPM] == 0.0
		last = sample
	var complete := _check(label + " all 240 Hz ticks, stopped prop and no fault", running_ok and sim.tick == ticks and sim.fault_reason.is_empty())
	if not complete:
		printerr(label, " tick=", sim.tick, " fault=", sim.fault_reason)
		session.free()
		return {}
	var energy_rate: float = (last.energy - initial.energy) / DURATION
	var sink: float = (initial.height - last.height) / DURATION
	var result := {backend = session.stage_backend_identity().backend, speed_target = speed, bank_target_deg = rad_to_deg(bank),
		bank_min_deg = rad_to_deg(min_bank), bank_max_deg = rad_to_deg(max_bank), speed_min = min_speed, speed_max = max_speed,
		turns = yaw_total / TAU, sink_mps = sink, air_sink_mps = air_sink_sum / ticks, energy_rate = energy_rate,
		climbing_fraction = float(climbing_count) / ticks, energy_gain_fraction = float(gaining_count) / ticks,
		core_fraction = float(core_count) / ticks if spatial_world else -1.0, max_beta_deg = rad_to_deg(max_beta),
		mean_updraft = up_sum / ticks, radius_min = min_radius if spatial_world else -1.0, radius_max = max_radius if spatial_world else -1.0,
		max_control = max_control, min_height = min_height,
		initial_radius = radius, equilibrium_residual = eq.residual, controls = Array(controls)}
	print("Banked glide ", label, " ", JSON.stringify(result))
	_check(label + " actual bank remains within 10 deg", absf(min_bank - bank) < deg_to_rad(10.0) and absf(max_bank - bank) < deg_to_rad(10.0))
	_check(label + " actual airspeed remains near target", min_speed > speed - 2.0 and max_speed < speed + 2.0)
	_check(label + " completes signed orbit", direction * yaw_total > TAU)
	_check(label + " remains above ground", min_height > 5.0)
	_check(label + " retains control margin and coordination", max_control < 0.95 and max_beta < deg_to_rad(8.0))
	if not has_cell:
		_check(label + " calm glide loses height and energy", sink > 0.5 and energy_rate < -0.5)
	session.free()
	return result


func eq_state_rate(x: PackedFloat64Array, bank: float, speed: float, axis: int) -> float:
	return _turn_state(x, speed, bank, M.v3(0, 0, -100))[RB.RATE + axis]


func _sample(session: Node, has_cell: bool) -> Dictionary:
	var sim: Node = session.sim
	var s: PackedFloat64Array = sim.state
	var wind: PackedFloat64Array = session.wind_at(sim.time(), s)
	var attitude: PackedFloat64Array = s.slice(RB.ATT, RB.ATT + 4)
	var ground := M.q_rotate(attitude, s.slice(RB.VEL, RB.VEL + 3))
	var air := M.sub(ground, wind)
	var body_air := M.q_rotate(M.q_conj(attitude), air)
	var euler := M.q_to_euler(attitude)
	var dn: float = s[0] - CELL_N
	var de: float = s[1] - _cell_center_east(sim.time()) if has_cell else 0.0
	return {height = -s[2], speed = M.norm(air), beta = atan2(body_air[1], sqrt(body_air[0] * body_air[0] + body_air[2] * body_air[2])),
		bank = euler[2], yaw = euler[0], radius = sqrt(dn * dn + de * de), up = -wind[2],
		ground_sink = ground[2], air_sink = air[2],
		energy = -s[2] + M.dot(air, air) / (2.0 * sim.gravity)}


func _check(label: String, passed: bool) -> bool:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL ", label)
	return passed
