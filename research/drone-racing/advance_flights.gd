# DR-04: the same automatic flights with two multirotor documents, to compare rotor laws.
#   godot --headless --path app --script "$PWD/research/drone-racing/advance_flights.gd" -- all A.json B.json
# The first argument picks one group (vertical, level, agility) so that they can run side by side, or `all`.
# Each flight starts in still air with a full pack. A simple test pilot (rate sticks, or full throttle) flies it; numbers
# are simulator results, not measurements of a real aircraft. Prints one JSON object.
extends SceneTree

const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const MD := preload("res://physics/multirotor_data.gd")
const FC := preload("res://physics/multirotor/flight_controller.gd")
const Plant := preload("res://physics/multirotor/controlled_plant.gd")
const Fixtures := preload("res://tests/mr_fixtures.gd")
const DT := 1.0 / 240.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var report := {}
	var args := OS.get_cmdline_user_args()
	var group := args[0]
	for path: String in args.slice(1):
		var loaded: Dictionary = MD.load_file(path)
		if not loaded.ok:
			printerr(loaded.errors)
			quit(1)
			return
		var data: Dictionary = MD.prepare(loaded.data, loaded.sha256).prepared
		var out := {law = loaded.data.rotor_law.law}
		if group in ["vertical", "all"]:
			out.merge({hover = _hover(data), climb = _climb(data), dive = _dive(data),
				punch_out = [_punch_out(data, 5.0), _punch_out(data, 8.0), _punch_out(data, 15.0)]})
		if group in ["level", "all"]:
			out.merge({top_speed = _top_speed(data), cruise = [_cruise(data, 10.0), _cruise(data, 20.0), _cruise(data, 30.0)]})
		if group in ["agility", "all"]:
			out.merge({roll_step = [_roll_step(data, 0.0), _roll_step(data, 30.0)], coast = _coast(data), damping = _damping(data)})
		report[path.get_file()] = out
	print("ADVANCE_FLIGHTS ", JSON.stringify(report))
	quit(0)


## A flying quad at `speed` along north, attitude `pitch` (rad, nose down negative), shafts at hover speed.
func _fly(data: Dictionary, velocity: PackedFloat64Array, pitch: float, altitude := 400.0) -> Dictionary:
	var h: Dictionary = Fixtures.install(root, data)
	var q: PackedFloat64Array = M.q_from_euler(0.0, pitch, 0.0)
	var body: PackedFloat64Array = RB.make_state(M.v3(0.0, 0.0, -altitude), M.q_rotate(M.q_conj(q), velocity), q, M.v3(0.0, 0.0, 0.0))
	var frame: Dictionary = h.plant.initial_frame(body)
	for i in 4:
		frame.continuous[i] = sqrt(float(data.mass_kg) * 9.80665 / (4.0 * float(data.rotor_law.thrust_coefficient_n_s2)))
	var message: String = Fixtures.reset(h.sim, frame, FC.neutral_input())
	assert(message.is_empty(), message)
	Fixtures.run(h.sim, Fixtures.pilot(0.0, 0.0, 0.0, 0.0, 0), 1)
	Fixtures.run(h.sim, Fixtures.pilot(0.0, 0.0, 0.0, 0.0, 1), 1)
	return h


func _attitude(sim: Node) -> PackedFloat64Array:
	return M.quat(sim.state[RB.ATT], sim.state[RB.ATT + 1], sim.state[RB.ATT + 2], sim.state[RB.ATT + 3])


func _velocity(sim: Node) -> PackedFloat64Array:
	return M.q_rotate(_attitude(sim), M.v3(sim.state[RB.VEL], sim.state[RB.VEL + 1], sim.state[RB.VEL + 2]))


## Forward tilt of the thrust axis from the vertical, rad.
func _tilt(sim: Node) -> float:
	var up: PackedFloat64Array = M.q_rotate(_attitude(sim), M.v3(0.0, 0.0, -1.0))
	return atan2(up[0], -up[2])


## Pitch stick that moves the tilt to `target` (positive stick raises the nose).
func _tilt_stick(sim: Node, target: float) -> float:
	return clampf(1.2 * (_tilt(sim) - target), -0.8, 0.8)


func _current(sim: Node, before: float, seconds: float) -> float:
	return (before - float(sim.continuous[Plant.C_CHARGE])) / seconds


func _finish(h: Dictionary, result: Dictionary) -> Dictionary:
	if not str(h.sim.fault_reason).is_empty():
		result.fault = str(h.sim.fault_reason)
	h.sim.free()
	return result


func _hover(data: Dictionary) -> Dictionary:
	var h := _fly(data, M.v3(0.0, 0.0, 0.0), 0.0)
	var throttle := 0.2
	var integral := throttle
	for _i in 1200:
		var climb: float = -_velocity(h.sim)[2]
		integral = clampf(integral - 0.05 * climb * DT, 0.0, 1.0)
		throttle = clampf(integral - 0.05 * climb, 0.0, 1.0)
		Fixtures.run(h.sim, Fixtures.pilot(0.0, 0.0, 0.0, throttle, 1), 1)
	return _finish(h, {throttle = throttle, shaft_rad_s = h.sim.continuous[0], climb_m_s = -_velocity(h.sim)[2]})


## Full throttle straight up for 5 s.
func _climb(data: Dictionary) -> Dictionary:
	var h := _fly(data, M.v3(0.0, 0.0, 0.0), 0.0)
	var out := {}
	for second in 5:
		Fixtures.run(h.sim, Fixtures.pilot(0.0, 0.0, 0.0, 1.0, 1), 240)
		out["%ds_m_s" % (second + 1)] = snappedf(-_velocity(h.sim)[2], 0.01)
	out.height_m = -h.sim.state[RB.POS + 2] - 400.0
	out.shaft_rad_s = h.sim.continuous[0]
	return _finish(h, out)


## Full throttle, the tilt trimmed so that the quad neither climbs nor sinks.
func _top_speed(data: Dictionary) -> Dictionary:
	var h := _fly(data, M.v3(30.0, 0.0, 0.0), -1.2)
	var tilt := 1.3
	var best := 0.0
	var to_100 := -1.0
	for i in 2400:
		var v := _velocity(h.sim)
		var sink: float = v[2]
		tilt = clampf(tilt - 0.15 * sink * DT, 0.5, 1.56)
		var height_error: float = -h.sim.state[RB.POS + 2] - 400.0
		var target: float = clampf(tilt - 0.02 * sink + 0.004 * height_error, 0.4, 1.57)
		Fixtures.run(h.sim, Fixtures.pilot(0.0, _tilt_stick(h.sim, target), 0.0, 1.0, 1), 1)
		best = maxf(best, v[0])
		if to_100 < 0.0 and v[0] >= 100.0 / 3.6:
			to_100 = float(i) * DT
	var last := _velocity(h.sim)
	var charge: float = h.sim.continuous[Plant.C_CHARGE]
	Fixtures.run(h.sim, Fixtures.pilot(0.0, 0.0, 0.0, 1.0, 1), 24)
	return _finish(h, {speed_m_s = last[0], best_m_s = best, sink_m_s = last[2], tilt_deg = rad_to_deg(_tilt(h.sim)),
		shaft_rad_s = h.sim.continuous[0], current_a = _current(h.sim, charge, 0.1)})


## Level flight at a held speed: throttle, tilt, pack current.
func _cruise(data: Dictionary, speed: float) -> Dictionary:
	var h := _fly(data, M.v3(speed, 0.0, 0.0), -0.02 * speed)
	var tilt := 0.02 * speed
	var integral := 0.2
	var throttle := 0.2
	var charge := 0.0
	for i in 2880:
		if i == 2400:
			charge = h.sim.continuous[Plant.C_CHARGE]
		var v := _velocity(h.sim)
		tilt = clampf(tilt + 0.05 * (speed - v[0]) * DT, 0.0, 1.5)
		integral = clampf(integral + 0.06 * v[2] * DT, 0.0, 1.0)
		throttle = clampf(integral + 0.05 * v[2], 0.0, 1.0)
		Fixtures.run(h.sim, Fixtures.pilot(0.0, _tilt_stick(h.sim, clampf(tilt + 0.05 * (speed - v[0]), 0.0, 1.5)), 0.0, throttle, 1), 1)
	var end := _velocity(h.sim)
	return _finish(h, {speed_m_s = end[0], climb_m_s = -end[2], throttle = throttle, tilt_deg = rad_to_deg(_tilt(h.sim)),
		shaft_rad_s = h.sim.continuous[0], current_a = _current(h.sim, charge, 2.0)})


## Full roll stick from trimmed flight: time to 90 % of the commanded rate, and the rate after half a second.
func _roll_step(data: Dictionary, speed: float) -> Dictionary:
	var h := _fly(data, M.v3(speed, 0.0, 0.0), -0.02 * speed)
	Fixtures.run(h.sim, Fixtures.pilot(0.0, 0.0, 0.0, 0.3, 1), 24)
	var trace: Array[float] = []
	for _i in 120:
		Fixtures.run(h.sim, Fixtures.pilot(1.0, 0.0, 0.0, 0.3, 1), 1)
		trace.append(h.sim.state[RB.RATE])
	var command: float = h.sim.aux[FC.AUX_SETPOINT]
	var rise := -1.0
	var peak := 0.0
	for i in trace.size():
		peak = maxf(peak, trace[i])
		if rise < 0.0 and trace[i] >= 0.9 * command:
			rise = float(i + 1) * DT * 1000.0
	return _finish(h, {speed_m_s = speed, command_deg_s = rad_to_deg(command), rise_90_ms = rise, peak_deg_s = rad_to_deg(peak),
		half_second_deg_s = rad_to_deg(trace[-1])})


## Straight down at idle for 4 s (upright), the speed the quad reaches.
func _dive(data: Dictionary) -> Dictionary:
	var h := _fly(data, M.v3(0.0, 0.0, 0.0), 0.0)
	Fixtures.run(h.sim, Fixtures.pilot(0.0, 0.0, 0.0, 0.0, 1), 960)
	return _finish(h, {sink_m_s = _velocity(h.sim)[2], shaft_rad_s = h.sim.continuous[0]})


## A steady upright descent at `sink`, then 60 % throttle: height lost and time until the sink stops.
func _punch_out(data: Dictionary, sink: float) -> Dictionary:
	var h := _fly(data, M.v3(0.0, 0.0, sink), 0.0)
	var throttle := 0.2
	var integral := 0.2
	for _i in 720:
		var error: float = _velocity(h.sim)[2] - sink
		integral = clampf(integral + 0.05 * error * DT, 0.0, 1.0)
		throttle = clampf(integral + 0.05 * error, 0.0, 1.0)
		Fixtures.run(h.sim, Fixtures.pilot(0.0, 0.0, 0.0, throttle, 1), 1)
	var steady := throttle
	var shaft: float = h.sim.continuous[0]
	var start: float = h.sim.state[RB.POS + 2]
	var ticks := 0
	while _velocity(h.sim)[2] > 0.0 and ticks < 960:
		Fixtures.run(h.sim, Fixtures.pilot(0.0, 0.0, 0.0, 0.4, 1), 1)
		ticks += 1
	return _finish(h, {sink_m_s = sink, steady_throttle = steady, steady_shaft_rad_s = shaft,
		stop_height_m = float(h.sim.state[RB.POS + 2]) - start, stop_time_s = float(ticks) * DT})


## Throttle closed at 40 m/s level: speed after 1 and 2 s with the quad held level.
func _coast(data: Dictionary) -> Dictionary:
	var h := _fly(data, M.v3(40.0, 0.0, 0.0), 0.0)
	var out := {}
	for second in 2:
		for _i in 240:
			Fixtures.run(h.sim, Fixtures.pilot(0.0, _tilt_stick(h.sim, 0.0), 0.0, 0.0, 1), 1)
		out["%ds_m_s" % (second + 1)] = _velocity(h.sim)[0]
	return _finish(h, out)


## Rolling moment per roll rate with the shaft speeds held at hover, N·m·s/rad (negative resists the roll).
func _damping(data: Dictionary) -> Dictionary:
	var plant: RefCounted = Fixtures.install(root, data).plant
	var speed: float = sqrt(float(data.mass_kg) * 9.80665 / (4.0 * float(data.rotor_law.thrust_coefficient_n_s2)))
	var out := {}
	for climb: float in [0.0, 5.0, 15.0]:
		var moments: Array[float] = []
		for rate: float in [-2.0, 2.0]:
			var body: PackedFloat64Array = RB.make_state(M.v3(0.0, 0.0, -100.0), M.v3(0.0, 0.0, -climb), M.q_identity(), M.v3(rate, 0.0, 0.0))
			var frame: Dictionary = plant.initial_frame(body)
			for i in 4:
				frame.continuous[i] = speed
			moments.append(plant._evaluate(frame.body, frame.continuous, 0.0, frame.aux, frame.modes).loads[3])
		out["climb_%d" % int(climb)] = (moments[1] - moments[0]) / 4.0
	return out
