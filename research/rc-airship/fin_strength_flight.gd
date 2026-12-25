# Flies the 5 m blimp with different fin strengths and the same inputs, through the game's own session (240 Hz
# Simulation, real mixer, motors and battery) in calm air, default weigh-off (80 g heavy), 150 m up over flat ground.
# Run through tools/godot/run_checked.py, one variant per process:
#   ... --script <abs>/fin_strength_flight.gd -- today|scale14|slope|vortex|low|high [case ...]
# Extra cases: downhalf4, downhalf4_elevator (half forward stick), and any speed digit, such as down2.
# A variant can also be two numbers, lift_slope_scale:vortex_lift_coefficient, such as 1.0:0, and a third one,
# the mixer's elevator_on_pitch, such as 1.5:2.6:0.55. Named variants fly the full elevator travel.
# Prints one JSON line per case. See docs/research/rc-airship/fin-strength-trial-2026-12-25.md.
extends SceneTree

const M := preload("res://physics/math3d.gd")
const Data := preload("res://physics/airship/airship_data.gd")
const Dynamics := preload("res://physics/airship/airship_dynamics.gd")
const Session := preload("res://sim/airship/session.gd")
## Fin lift_slope_scale and vortex_lift_coefficient.
const VARIANTS := {today = [0.85, 0.0], scale14 = [1.4, 0.0], slope = [1.5, 0.0], vortex = [1.5, 2.6],
	low = [1.2, 1.5], high = [1.65, 3.3]}
const CASES := ["straight2", "straight4", "straight6", "turn2", "turn4", "turn4_rudder", "up4", "down4",
	"up4_elevator", "down4_elevator", "hover_yaw"]
const HZ := 240


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var variant: String = args[0] if not args.is_empty() else "today"
	var fins: Array = VARIANTS.get(variant, [])
	if fins.is_empty() and variant.count(":") in [1, 2]:
		fins = Array(variant.split_floats(":"))
	if fins.is_empty() or fins[0] <= 0.0:
		push_error("unknown variant " + variant)
		quit(1)
		return
	var document: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Session.DEFAULT_DATA))
	for fin: Dictionary in document.fins:
		fin.lift_slope_scale.value = fins[0]
		fin.erase("vortex_lift_coefficient")
		if fins[1] > 0.0:
			fin.vortex_lift_coefficient = {value = fins[1], unit = "1", kind = "estimate", source = "trial"}
	document.mixer.erase("elevator_on_pitch")
	if fins.size() > 2:
		document.mixer.elevator_on_pitch = {value = fins[2], unit = "1", kind = "estimate", source = "trial"}
	for case: String in (args.slice(1) if args.size() > 1 else PackedStringArray(CASES)):
		_fly(variant, case, document.duplicate(true))
	print("fin_strength_flight complete")
	quit()


func _fly(variant: String, case: String, document: Dictionary) -> void:
	# Control parts on their own: rudder without the stern thruster, elevator without vectored thrust.
	if case.ends_with("_rudder"):
		document.mixer.lateral_on_yaw.value = 0.0
	if case.ends_with("_elevator"):
		document.mixer.vector_on_pitch.value = 0.0
		document.mixer.stern_vector_on_pitch.value = 0.0
	var session: Node = Session.new()
	if not session.prepare({}, {data = document, altitude_m = 150.0, heading_deg = 0.0}):
		push_error(session.load_error)
		quit(1)
		return
	var speed := 0.0 if case == "hover_yaw" else float(case.trim_suffix("_rudder").trim_suffix("_elevator").right(1))
	var throttle := _cruise_throttle(session.model, speed) if speed > 0.0 else 0.0
	var body: PackedFloat64Array = session.sim.state.duplicate()
	var slip := deg_to_rad(2.0) if case.begins_with("straight") else 0.0
	body[3] = speed * cos(slip)
	body[4] = speed * sin(slip)
	var continuous: PackedFloat64Array = session.sim.continuous.duplicate()
	var supply := _supply(session.model, throttle)
	for i in 3:
		continuous[Data.MOTOR + i] = throttle * supply * (0.7 if i == 2 else 1.0)
	session.sim.continuous = continuous
	if not session.sim.reset(body) or not session.resume():
		push_error("start refused: " + session.sim.fault_reason + session.pause_reason)
		quit(1)
		return
	var stick := PackedFloat64Array([0.0, 0.0, 0.0, throttle])
	var act := 60.0
	if case.begins_with("turn"):
		stick[2] = 1.0
		act = 40.0
	elif case.begins_with("up"):
		stick[1] = 1.0
		act = 30.0
	elif case.begins_with("down"):
		stick[1] = -0.5 if case.contains("half") else -1.0
		act = 30.0
	elif case == "hover_yaw":
		stick[2] = 1.0
		act = 20.0
	var release := 40.0 if case.begins_with("turn") else (20.0 if case == "hover_yaw" else 0.0)
	var out := {variant = variant, case = case, throttle = snappedf(throttle, 0.001)}
	var heading := 0.0
	var peak_slip := 0.0
	var peak_rate := 0.0
	var peak_pitch := 0.0
	var tail := _empty()
	for tick in int((act + release) * HZ):
		if tick == int(act * HZ):
			_store(out, "", tail)
			out.heading_at_release = snappedf(heading, 0.1)
			tail = _empty()
			stick[1] = 0.0
			stick[2] = 0.0
		if not session.tick_once(stick):
			out.stopped = session.pause_reason + session.fault_reason
			break
		var s: PackedFloat64Array = session.sim.state
		var e := M.q_to_euler(s.slice(6, 10))
		var vel := M.q_rotate(s.slice(6, 10), s.slice(3, 6))
		var beta := rad_to_deg(atan2(s[4], s[3]))
		# Heading rate; the body yaw rate alone misleads once the nose is high.
		var rate := rad_to_deg((s[11] * sin(e[2]) + s[12] * cos(e[2])) / maxf(cos(e[1]), 0.05))
		heading += rate / HZ
		var since := (tick + 1.0) / HZ
		if since <= act:
			peak_slip = maxf(peak_slip, absf(beta))
			peak_rate = maxf(peak_rate, absf(rate))
			peak_pitch = maxf(peak_pitch, absf(rad_to_deg(e[1])))
			if absf(beta) >= 5.0 and not out.has("slip5_s"):
				out.slip5_s = snappedf(since, 0.1)
		else:
			for mark: float in [2.0, 5.0, 10.0]:
				if absf(since - act - mark) < 0.5 / HZ:
					out["rate_%ds_after" % int(mark)] = snappedf(rate, 0.1)
		var end := act if since <= act else act + release
		if since > end - 10.0:
			tail.n += 1
			tail.speed += M.norm(s.slice(3, 6))
			tail.slip += beta
			tail.rate += rate
			tail.pitch += rad_to_deg(e[1])
			tail.climb -= vel[2]
			tail.ground += sqrt(vel[0] * vel[0] + vel[1] * vel[1])
			tail.low = minf(tail.low, rate)
			tail.high = maxf(tail.high, rate)
	_store(out, "end_" if release > 0.0 else "", tail)
	out.peak_slip = snappedf(peak_slip, 0.1)
	out.peak_rate = snappedf(peak_rate, 0.1)
	out.peak_pitch = snappedf(peak_pitch, 0.1)
	out.heading_total = snappedf(heading, 0.1)
	print("CASE ", JSON.stringify(out))
	session.free()


## Mean of the last 10 s of a phase.
func _empty() -> Dictionary:
	return {n = 0, speed = 0.0, slip = 0.0, rate = 0.0, pitch = 0.0, climb = 0.0, ground = 0.0, low = INF, high = -INF}


func _store(out: Dictionary, prefix: String, tail: Dictionary) -> void:
	if tail.n == 0:
		return
	for key: String in ["speed", "slip", "rate", "pitch", "climb"]:
		out[prefix + key] = snappedf(tail[key] / tail.n, 0.01)
	out[prefix + "rate_swing"] = snappedf(tail.high - tail.low, 0.01)
	var turn := deg_to_rad(absf(tail.rate / tail.n))
	if turn > 0.005:
		out[prefix + "radius"] = snappedf(tail.ground / tail.n / turn, 0.1)


func _supply(model: Dictionary, throttle: float) -> float:
	var supply := 1.0
	for i in 30:
		supply = _level(model, 0.0, throttle, supply).supply
	return supply


## Throttle that holds a straight, level speed with the motors settled; the drag is the same for every variant.
func _cruise_throttle(model: Dictionary, speed: float) -> float:
	var low := 0.0
	var high := 1.0
	for i in 30:
		var mid := 0.5 * (low + high)
		if _level(model, speed, mid, _supply(model, mid)).surge > 0.0:
			high = mid
		else:
			low = mid
	return 0.5 * (low + high)


func _level(model: Dictionary, speed: float, throttle: float, supply: float) -> Dictionary:
	var c := PackedFloat64Array()
	c.resize(Data.CONTINUOUS_SIZE)
	for i in 3:
		c[Data.MOTOR + i] = throttle * supply * (0.7 if i == 2 else 1.0)
	c[Data.SOC] = float(model.battery.initial_soc)
	var body := PackedFloat64Array([0.0, 0.0, -150.0, speed, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	var r := Dynamics.evaluate(model, body, c, PackedFloat64Array([0.0, 0.0, 0.0, throttle]), PackedFloat64Array([0.0, 0.0, 0.0]),
		Callable(), true)
	var battery: Dictionary = r.info.battery
	return {surge = r.loads[0], supply = float(battery.volts) / float(model.battery.reference_voltage) * float(battery.cutoff)}
