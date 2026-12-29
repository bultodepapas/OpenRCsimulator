## RCB-06. Open-water manoeuvres at the accepted tick, without a steering pilot.
extends SceneTree

const Session := preload("res://sim/boat/session.gd")
const M := Session.Boat.M
const HZ := 240
const START := 3 * HZ
const HOLD := 2 * HZ


func _initialize() -> void:
	var s := Session.new()
	var waves := "--waves" in OS.get_cmdline_user_args()
	var ok := s.prepare(waves)
	if ok:
		print("HANDLING ", JSON.stringify(s.sim.model.identity), " waves=", waves)
		for test in ["straight", "coast", "left", "right", "partial", "lift", "keys",
				"reverse_helm", "keys_coast", "keys_reverse", "quick_return", "trim", "balanced"]:
			if not _run(s, test):
				printerr("Incomplete manoeuvre ", test, " at ", s.sim.tick, " ", s.error)
				ok = false
				break
	s.free()
	quit(0 if ok else 1)


func _run(s: Session, test: String) -> bool:
	if not s.launch():
		return false
	# Translate the trimmed start into open water. The practice launch is
	# too close to the southern bank for a matched left and right turn.
	var b := s.sim.state.duplicate()
	var lake := Session.Boat.Lake
	b[2] += lake.water_height_down(s.lake, 110.0, 105.0) - lake.water_height_down(s.lake, b[0], b[1])
	b[0] = 110.0
	b[1] = 105.0
	if not s.sim.reset(b) or not s.arm(0, 0):
		return false
	# Counterfactual control to isolate the reaction of the spinning drive.
	# Retain the original propeller thrust, shaft speed law and pack drain.
	var stage: Callable = s.sim.model.stage_sampled
	if test == "balanced":
		s.sim.model.stage_sampled = func(body, continuous, time, context):
			var sample: Dictionary = stage.call(body, continuous, time, context)
			var drive := Session.Boat.drive(continuous, context.aux[0])
			sample.loads[3] += drive.mount
			sample.rotor_momentum = M.v3(0.0, 0.0, 0.0)
			return sample
	var throttle := 0.0
	var previous := PI / 2.0
	var heading := 0.0
	var initial := 0.0
	var entry := 0.0
	var path := 0.0
	var helm := 0.0
	var command := 0.0
	var peak_roll := 0.0
	var half_time := -1.0
	var half_distance := -1.0
	var helm90 := -1.0
	var turn90 := -1.0
	var reversal := -1.0
	var effort := 0.0
	var step: float = s.sim.dt()
	if absf(step * HZ - 1.0) > 1e-10:
		return false
	for i in START + HOLD + HZ:
		var n := i - START
		if n >= 0 and test == "keys_coast":
			throttle = move_toward(throttle, 0.0, 5.0 * step)
		else:
			throttle = minf(1.0, (i + 1) * 1.6 * step)
		if n >= 0 and test in ["coast", "lift"]:
			throttle = 0.0
		command = 0.02 if test == "trim" else 0.0
		if n >= 0 and n < HOLD:
			match test:
				"left": command = -1.0
				"right", "lift", "keys", "quick_return": command = 1.0
				"partial": command = 0.35
				"reverse_helm", "keys_reverse": command = 1.0 if n < HZ else -1.0
		# Same keyboard slew as the activity. Other cases use direct commands.
		var slew := 6.0 if test == "quick_return" and n >= HOLD else 3.0
		helm = move_toward(helm, command, slew * step) if test in ["keys", "keys_reverse", "quick_return"] else command
		var north := b[0]
		var east := b[1]
		if not s.tick_once(throttle, helm) or s.sim.modes[0] != 0:
			s.sim.model.stage_sampled = stage
			return false
		b = s.sim.state
		var angles := M.q_to_euler(b.slice(6, 10))
		var yaw_step := wrapf(angles[0] - previous, -PI, PI)
		heading += yaw_step
		previous = angles[0]
		var speed := M.norm(b.slice(3, 6))
		var servo := s.sim.continuous[1] / Session.Boat.RUDDER_TRAVEL
		var t := (n + 1) * step
		if n == -1:
			initial = heading
			entry = speed
		if n >= 0:
			path += sqrt((b[0]-north)**2 + (b[1]-east)**2)
			peak_roll = maxf(peak_roll, absf(angles[2]))
			if speed <= entry * 0.5 and half_time < 0:
				half_time = t
				half_distance = path
			if absf(servo) >= 0.9 and helm90 < 0:
				helm90 = t
			if absf(heading - initial) >= PI * 0.5 and turn90 < 0:
				turn90 = t
			if test in ["reverse_helm", "keys_reverse"] and n >= HZ and yaw_step < 0.0 and reversal < 0:
				reversal = t - 1.0
			if n < HOLD:
				effort += absf(helm) * step
		if (i + 1) % 12 == 0:
			print("TRACE ", JSON.stringify([test, t, b[0], b[1], speed, rad_to_deg(heading),
					rad_to_deg(angles[1]), rad_to_deg(angles[2]), throttle, helm, servo, path]))
		if n + 1 == HOLD or n + 1 == HOLD + HZ:
			print("CARD ", JSON.stringify({test = test, time_s = t, entry_m_s = entry, speed_m_s = speed,
					entry_heading_delta_deg = rad_to_deg(initial), turn_deg = rad_to_deg(heading-initial),
					travel_m = path, peak_heel_deg = rad_to_deg(peak_roll), half_s = half_time,
					half_m = half_distance, servo90_s = helm90, heading90_s = turn90, reversal_s = reversal,
					helm_integral_s = effort}))
	s.sim.model.stage_sampled = stage
	return true
