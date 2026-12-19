# E5a: Extra taildragger through the real session (servos, engine, aero, surfaces and crash checks).
# Stationary trials use the supported runway equilibrium; rolling trials retain test-only starts.
extends SceneTree

const GroundStart := preload("res://physics/ground_start.gd")
const Propulsion := preload("res://physics/propulsion.gd")
const Flight: Script = preload("res://sim/flight_session.gd")
const Ground: Script = preload("res://physics/ground_contact.gd")
const RB: Script = preload("res://physics/rigid_body.gd")
const M: Script = preload("res://physics/math3d.gd")
const Field: Script = preload("res://data/field_loader.gd")
const ROLLING_HOLD_THROTTLE := 0.1

var failures: int = 0
var count: int = 0
var results: Dictionary = {}


func anchor_flags(flight: Node) -> Array:
	var flags: Array = []
	for i in flight.anchor_count():
		flags.append(flight.sim.aux[Flight.AUX_ANCHORS + i * Ground.ANCHOR_STRIDE + 2])
	return flags


func check(label: String, ok: bool, detail: String = "") -> void:
	count += 1
	var message: String = ("ok " if ok else "FAIL ") + label
	if not detail.is_empty():
		message += " " + detail
	print(message)
	if not ok:
		failures += 1


func trial(hz: int, initial_speed: float, yaw: float, powered: bool, pulse: bool,
		throttle_hold: bool = false) -> Dictionary:
	Engine.physics_ticks_per_second = hz
	var flight: Node = Flight.new()
	flight.setup("res://data/aircraft/gp_extra_300s_60.json")
	root.add_child(flight)
	flight.input_enabled = false
	var field: Dictionary = Field.load_from(Field.DEFAULT_PATH)
	if not flight.aircraft.ok or not flight.start.get("ok", false) or not flight.set_field(field.get("field", field)):
		var setup_error: String = "setup failed: %s; %s; %s" % [str(flight.aircraft.get("errors", [])),
			str(flight.start.get("message", "")), flight.pause_reason]
		flight.free()
		return {ok = false, message = setup_error}
	var gear: Dictionary = flight.aircraft.model.landing_gear
	if gear.is_empty():
		flight.free()
		return {ok = false, message = "missing gear"}
	var main: PackedFloat64Array = gear.contacts[0].position
	var tail: PackedFloat64Array = gear.contacts[2].position
	var pitch: float = atan2(main[2] - tail[2], main[0] - tail[0])
	var down: float = main[0] * sin(pitch) - main[2] * cos(pitch) + float(gear.static_sag)
	var state: PackedFloat64Array = RB.make_state(M.v3(15, -30, down),
		M.v3(initial_speed * cos(pitch), 0, initial_speed * sin(pitch)),
		M.q_from_euler(PI / 2, pitch, 0), M.v3(0, 0, 0))
	flight.reset()
	flight.trims = {roll = 0.0, pitch = 0.0, yaw = 0.0}
	flight.commands = {roll = 0.0, pitch = 0.0, yaw = 0.0,
		throttle = ROLLING_HOLD_THROTTLE if throttle_hold else 0.0}
	if initial_speed == 0.0:
		# Set up the normal runway session, including the finite glow fuel and wheel layout.
		var parked: Dictionary = flight.try_runway_start(15.0, -30.0, PI / 2.0)
		if not parked.ok:
			flight.free()
			return {ok = false, message = str(parked.message)}
	flight.engine_running = powered
	flight.sim.inputs = flight._inputs()
	var aux: PackedFloat64Array = flight.sim.aux.duplicate()
	aux[0] = float(flight.aircraft.model.propulsion.idle_rpm) if powered else 0.0
	if initial_speed == 0.0:
		# Glow runway starts park with the engine stopped. These two trials start at
		# running idle, so solve the support pose and stiction anchors at that same RPM.
		var rho: float = flight._weather.air_density(0.0)
		aux[0] = Propulsion.steady_rpm(0.0, 0.0, flight.aircraft.model.propulsion, rho, flight._weather.engine_charge_ratio(0.0))
		if not is_finite(aux[0]):
			flight.free()
			return {ok = false, message = "Extra has no steady idle operating point"}
		var solved := GroundStart.solve(flight._trim_model(flight.aircraft.model), flight.ground_surfaces, 15.0, -30.0, PI / 2.0,
			flight._deflections(aux), 0.0, aux[0], rho, flight.sim.gravity, flight._initial_wind(), flight.wheel_count() > 0)
		if not solved.ok:
			flight.free()
			return {ok = false, message = str(solved.message)}
		state = solved.state
		for i in solved.anchors.size():
			aux[Flight.AUX_ANCHORS + i] = solved.anchors[i]
	for i in range(1, 4):
		aux[i] = 0.0
	if flight.downwash_index() >= 0:
		aux[flight.downwash_index()] = flight._wing_cl(state, aux)
	flight.sim.aux = aux
	# EX-08: preserve the current wash/shaft/wheel layout, including GP rim-speed states.
	flight.sim.continuous = flight._settled_continuous(state, aux)
	flight.sim.reset(state)
	flight.sim.set_paused(false)
	var initial_anchors: Array = anchor_flags(flight)
	var previous_anchors: Array = initial_anchors.duplicate()
	var anchor_events: Array = []
	var rows: Array = []
	var maximum_compression: float = 0.0
	var peak_rpm: float = float(aux[0])
	var min_contacts: int = 3
	var completed: int = 0
	for tick in range(3 * hz):
		var time: float = float(tick) / hz
		flight.commands.yaw = yaw if time >= 0.25 else 0.0
		if throttle_hold:
			flight.commands.throttle = ROLLING_HOLD_THROTTLE
		else:
			flight.commands.throttle = 0.25 if pulse and time >= 0.5 and time < 1.5 else 0.0
		flight.sim.inputs = flight._inputs()
		flight._physics_process(1.0 / hz)
		if not flight.crash.is_empty():
			break
		flight.sim.step()
		completed += 1
		var current_anchors: Array = anchor_flags(flight)
		for i in current_anchors.size():
			if current_anchors[i] != previous_anchors[i]:
				anchor_events.append({tick = completed - 1, time_s = time, contact = i, stuck = current_anchors[i] == 1.0})
		previous_anchors = current_anchors
		peak_rpm = maxf(peak_rpm, float(flight.sim.aux[0]))
		if not flight.sim.fault_reason.is_empty():
			break
		var contacts: int = 0
		for compression in Ground.compressions(flight.sim.state, gear):
			maximum_compression = maxf(maximum_compression, compression)
			contacts += int(compression > 0.0)
		min_contacts = mini(min_contacts, contacts)
		if completed % roundi(float(hz) / 20.0) == 0:
			rows.append(Array(flight.sim.state))
	# Check the final boundary too: crashes are normally detected before the next integration tick.
	flight._physics_process(1.0 / hz)
	var end: PackedFloat64Array = flight.sim.state
	var angles: PackedFloat64Array = M.q_to_euler(M.quat(end[6], end[7], end[8], end[9]))
	var result: Dictionary = {ok = flight.crash.is_empty() and flight.sim.fault_reason.is_empty() and completed == 3 * hz,
		message = flight.pause_reason + " " + flight.sim.fault_reason, hz = hz, ticks = completed,
		state = Array(end), rows = rows, max_compression_m = maximum_compression, min_contacts = min_contacts,
		heading_change_deg = rad_to_deg(wrapf(angles[0] - PI / 2, -PI, PI)),
		distance_m = sqrt((end[0] - state[0]) ** 2 + (end[1] - state[1]) ** 2),
		final_speed_m_s = sqrt(end[3] ** 2 + end[4] ** 2 + end[5] ** 2), rpm = flight.sim.aux[0],
		peak_rpm = peak_rpm, expected_idle_rpm = flight.aircraft.model.propulsion.idle_rpm}
	result.initial_anchors = initial_anchors
	result.final_anchors = previous_anchors
	result.anchor_events = anchor_events
	flight.free()
	return result


func _initialize() -> void:
	var original_hz: int = Engine.physics_ticks_per_second
	for scenario in ["coast_left", "coast_right", "idle", "pulse", "rolling_idle", "rolling_hold", "rolling_pulse"]:
		var coasting: bool = scenario.begins_with("coast")
		var yaw: float = -0.3 if scenario == "coast_left" else (0.3 if scenario == "coast_right" else 0.0)
		var pair: Array = []
		for hz in [240, 480, 960]:
			var rolling: bool = coasting or scenario.begins_with("rolling")
			var result: Dictionary = trial(hz, 3.0 if rolling else 0.0, yaw, not coasting,
				scenario.ends_with("pulse"), scenario.ends_with("hold"))
			check("%s at %d Hz completes without crash/fault" % [scenario, hz], result.ok, str(result.get("message", "")))
			pair.append(result)
			if result.ok:
				check("%s retains three wheel contacts" % scenario, result.min_contacts == 3, str(result.min_contacts))
				if scenario.begins_with("rolling"):
					check("%s remains sliding throughout the refinement interval" % scenario,
						result.initial_anchors == [0.0, 0.0, 0.0] and result.anchor_events.is_empty(), str(result.anchor_events))
				if scenario == "pulse":
					check("from-rest pulse exercises stick-to-slip breakaway",
						result.initial_anchors == [1.0, 1.0, 1.0] and result.final_anchors == [0.0, 0.0, 0.0]
						and not result.anchor_events.is_empty()
						and result.anchor_events.all(func(event: Dictionary) -> bool: return event.time_s >= 0.5 and event.time_s < 1.5),
						str(result.anchor_events))
				if scenario == "idle":
					check("idle engine remains running near its configured idle", result.rpm >= 0.9 * result.expected_idle_rpm,
						str(result.rpm))
				if coasting:
					check("ground heading follows yaw command", float(result.heading_change_deg) * yaw > 0.1,
						"%.6f deg" % float(result.heading_change_deg))
		results[scenario] = pair
		var differences: Array = []
		for level in range(2):
			if not pair[level].ok or not pair[level + 1].ok:
				continue
			var maxima: PackedFloat64Array = PackedFloat64Array([0, 0, 0, 0])
			for index in range(pair[level].rows.size()):
				for component in range(13):
					var error: float = absf(pair[level].rows[index][component] - pair[level + 1].rows[index][component])
					var group: int = 0 if component < 3 else (1 if component < 6 else (2 if component < 10 else 3))
					maxima[group] = maxf(maxima[group], error)
			# Sampled servos/engine advance before RK4; control transitions can converge at first order.
			check("%s refinement level %d: 2 mm / 1 cm/s / 0.001 quaternion / 0.005 rad/s" % [scenario, level],
				maxima[0] < 0.002 and maxima[1] < 0.01 and maxima[2] < 0.001 and maxima[3] < 0.005, str(maxima))
			differences.append(Array(maxima))
		# The from-rest pulse crosses stick/slip transitions. The rolling pulse has no contact-mode
		# changes, but its throttle edges and tick-sampled engine updates can still make its accumulated
		# position error oscillate. Both pulse cases keep all absolute bounds; rolling_hold is the
		# constant-command powered fixture for the strict smooth-branch order check.
		if differences.size() == 2 and scenario not in ["pulse", "rolling_pulse"]:
			for group in range(4):
				check("%s component group %d difference shrinks on second refinement" % [scenario, group],
					differences[1][group] <= maxf(1e-7, differences[0][group] / 1.5),
					str([differences[0][group], differences[1][group]]))
			if scenario == "rolling_hold":
				check("rolling-hold angular-rate order comparison resolves above the numerical floor",
					differences[0][3] > 1e-7 and differences[1][3] < differences[0][3] / 1.5,
					str([differences[0][3], differences[1][3]]))
		results[scenario + "_refinement"] = differences
	for prefix in ["", "rolling_"]:
		for index in range(3):
			var idle: Dictionary = results[prefix + "idle"][index]
			var pulse: Dictionary = results[prefix + "pulse"][index]
			if idle.ok and pulse.ok:
				check("%spulse produces resolved RPM response at %d Hz" % [prefix, pulse.hz], pulse.peak_rpm > idle.peak_rpm + 100.0,
					str([idle.peak_rpm, pulse.peak_rpm]))
				check("%spulse moves farther than idle by more than the refinement allowance" % prefix, pulse.distance_m > idle.distance_m + 0.01,
					str([idle.distance_m, pulse.distance_m]))
	for index in range(3):
		var idle: Dictionary = results.rolling_idle[index]
		var hold: Dictionary = results.rolling_hold[index]
		if idle.ok and hold.ok:
			check("rolling hold produces resolved RPM response at %d Hz" % hold.hz,
				hold.peak_rpm > idle.peak_rpm + 100.0, str([idle.peak_rpm, hold.peak_rpm]))
			check("rolling hold moves farther than idle at %d Hz" % hold.hz,
				hold.distance_m > idle.distance_m + 0.01, str([idle.distance_m, hold.distance_m]))
	Engine.physics_ticks_per_second = original_hz
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			var file: FileAccess = FileAccess.open(arg.trim_prefix("--out="), FileAccess.WRITE)
			check("report opened", file != null)
			if file != null:
				file.store_string(JSON.stringify({checks = count, failures = failures, results = results}, "\t") + "\n")
	print("%d checks, %d failed" % [count, failures])
	quit(1 if failures > 0 else 0)
