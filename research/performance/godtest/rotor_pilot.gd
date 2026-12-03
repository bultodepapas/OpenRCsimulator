extends RefCounted
## Experimental benchmark pilot. All commands use the normal keyboard input path;
## state and telemetry are observations, never replacement simulation state.

const M := preload("res://physics/math3d.gd")
const InputAdapter := preload("../sustained_input.gd")
const FC := preload("res://physics/multirotor/flight_controller.gd")
const ActuatorMap := preload("res://physics/multirotor/actuator_map.gd")
const HELI := "xcell-60-research"
const DRONE := "openrc-fpv5-x1"
const PHASES := ["rotor_takeoff", "rotor_hover"]
const UPDATE_TICKS := 4

var session: Node
var family := ""
var config: Dictionary = {}
var phase := "idle"
var phase_tick := 0
var last_tick := -1
var update_tick := -1
var flight_tick := -1
var done := false
var failed := false
var reason := ""
var packet := {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}
var telemetry: Dictionary = {}
var initial_position := PackedFloat64Array()
var target_agl := 1.2
var vertical_integral := 0.0
var north_integral := 0.0
var east_integral := 0.0
var hover_throttle := 0.0
var arm_sequence := 0
var takeoff_observed := false
var takeoff_completed := false
var inside_hover_ticks := 0
var inside_start_tick := -1
var window_min_agl := INF
var window_max_agl := -INF
var window_max_horizontal := 0.0
var window_max_speed := 0.0
var min_agl := INF
var max_agl := -INF
var max_horizontal := 0.0
var max_speed := 0.0
var pilot_updates := 0
var pilot_usec := 0


func configure(owner: Node, _field: Dictionary, _scenery: Dictionary, options: Dictionary) -> Dictionary:
	if not is_instance_valid(owner) or owner.sim == null or str(options.get("start", "")) != "runway" \
			or str(options.get("landscape", "")) != "club_field" or str(options.get("weather", "")) != "calm":
		return {ok = false, reason = "Club Field pad start and calm weather required"}
	var aircraft := str(options.get("aircraft", ""))
	if aircraft == HELI:
		if not owner.is_flyable() or owner.radio.connected or not owner.physics_enabled or not owner.input_enabled \
				or owner.start_choice != "ground" or not owner.trainer_enabled or owner.power.armed or not owner.zero_drive_hold:
			return {ok = false, reason = "unarmed, grounded helicopter keyboard session required"}
		family = "helicopter"
		packet.throttle = float(owner.startup_collective)
	elif aircraft == DRONE:
		if not owner.prepared or not owner.crash.is_empty() or not owner.fault_reason.is_empty() \
				or str(owner.options.start) != "pad" or str(owner.options.throttle_policy) != "rate" \
				or float(owner.options.wind_speed_mps) != 0.0:
			return {ok = false, reason = "prepared calm pad-start drone with keyboard throttle required"}
		family = "drone"
		target_agl = 1.5
		var actuator: Dictionary = owner.plant.config.actuator
		# The static map is only a starting estimate; vertical feedback closes the loop.
		var voltage := 4.0 * float(owner.data.battery.cells)
		var duty: float = ActuatorMap.command_for_thrust(actuator, float(owner.data.mass_kg) * 9.80665 / 4.0, voltage)
		hover_throttle = clampf((duty - float(actuator.idle)) / ((float(actuator.top) - float(actuator.idle)) * float(owner.options.throttle_limit)), 0.05, 0.9)
	else:
		return {ok = false, reason = "unknown rotor vehicle"}
	session = owner
	config = options.duplicate(true)
	initial_position = session.sim.state.slice(0, 3)
	phase_tick = session.sim.tick
	return {ok = true, profile = "experimental-god-rotor-v1", family = family, experimental = true,
		input_path = "keyboard", target_agl_m = target_agl, start = "ground" if family == "helicopter" else "pad"}


func begin_phase(name_value: String) -> Dictionary:
	if name_value not in PHASES or not is_instance_valid(session) or session.sim == null:
		return {ok = false, reason = "unknown phase or session unavailable"}
	if name_value == "rotor_hover" and not takeoff_completed:
		return {ok = false, reason = "hover requires a completed takeoff in this flight"}
	if name_value == "rotor_takeoff":
		if phase != "idle": return {ok = false, reason = "takeoff must start on the original pad"}
		if family == "helicopter":
			if not session.toggle_motor_arm() or not session.set_drive_hold(false):
				return {ok = false, reason = "helicopter arm/hold release refused: " + str(session.pause_reason)}
		else:
			# Send one accepted OFF sample before the ordinary keyboard arm edge.
			arm_sequence = 1
	phase = name_value
	phase_tick = session.sim.tick
	done = false
	inside_hover_ticks = 0
	inside_start_tick = -1
	window_min_agl = INF
	window_max_agl = -INF
	window_max_horizontal = 0.0
	window_max_speed = 0.0
	min_agl = INF
	max_agl = -INF
	max_horizontal = 0.0
	max_speed = 0.0
	return {ok = true, profile = "experimental-god-rotor-v1", experimental = true}


func read_raw() -> Dictionary:
	var started := Time.get_ticks_usec()
	var neutral := {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0, arm = false, mode = false}
	if not is_instance_valid(session) or session.sim == null or failed:
		return neutral
	# The quad polls input even while its Ready/menu screen is paused. A poll is
	# not a sampled flight tick and must not consume its arming edge.
	if family == "drone" and session.paused: return neutral
	var tick: int = session.sim.tick
	if last_tick >= 0 and tick != last_tick + 1:
		failed = true
		reason = "input tick discontinuity"
		return neutral
	last_tick = tick
	if update_tick < 0 or tick - update_tick >= UPDATE_TICKS:
		var dt: float = float(tick - update_tick) * session.sim.dt() if update_tick >= 0 else UPDATE_TICKS * session.sim.dt()
		_update(dt)
		update_tick = tick
		pilot_updates += 1
	var result: Dictionary
	if family == "helicopter":
		var converted: Dictionary = InputAdapter.keyboard_sample(packet, float(session.commands.throttle), session.sim.dt())
		if not converted.get("ok", false):
			failed = true
			reason = str(converted.get("reason", "keyboard conversion refused"))
			return neutral
		result = converted.raw
	else:
		var virtual: float = session.sim.aux[FC.AUX_VIRTUAL_THROTTLE]
		var rate: float = session.plant.config.throttle_rate
		result = {roll = packet.roll, pitch = packet.pitch, yaw = packet.yaw,
			throttle = clampf((float(packet.throttle) - virtual) / (rate * session.sim.dt()), -1.0, 1.0),
			arm = arm_sequence == 2, mode = false}
		if arm_sequence == 1: arm_sequence = 2
		elif arm_sequence == 2: arm_sequence = 3
	pilot_usec += Time.get_ticks_usec() - started
	return result


func _update(dt: float) -> void:
	var state: PackedFloat64Array = session.sim.state
	if state.size() < 13:
		failed = true
		reason = "incomplete rotor state"
		return
	var ground: PackedFloat64Array = session.environment.ground(state[0], state[1])
	if ground.is_empty() or not is_finite(ground[0]):
		failed = true
		reason = "invalid rotor state or terrain observation"
		return
	var velocity: PackedFloat64Array = M.q_rotate(state.slice(6, 10), state.slice(3, 6))
	var euler: PackedFloat64Array = M.q_to_euler(state.slice(6, 10))
	var agl := -state[2] - ground[0]
	var horizontal := sqrt((state[0] - initial_position[0]) ** 2 + (state[1] - initial_position[1]) ** 2)
	var speed := M.norm(velocity)
	var elapsed: float = float(session.sim.tick - phase_tick) * session.sim.dt()
	if not is_finite(agl) or not is_finite(horizontal) or not is_finite(speed):
		failed = true
		reason = "nonfinite rotor observation"
		return
	if phase != "idle":
		min_agl = minf(min_agl, agl)
		max_agl = maxf(max_agl, agl)
		max_horizontal = maxf(max_horizontal, horizontal)
		max_speed = maxf(max_speed, speed)
		if agl > target_agl - 0.4: takeoff_observed = true
		if horizontal > 5.0 or agl > 4.0 or absf(euler[1]) > 0.8 or absf(euler[2]) > 0.8:
			failed = true
			reason = "rotor flight left the bounded test area"
		if family == "helicopter" and flight_tick < 0:
			if agl > 0.3:
				failed = true
				reason = "helicopter lifted during zero-pitch spool"
			elif elapsed >= 14.0:
				if session.power_phase() != "GOVERNED":
					failed = true
					reason = "helicopter did not reach governed speed"
				else: flight_tick = session.sim.tick
		elif family == "drone" and flight_tick < 0 and session.sim.modes[FC.MODE_MOTOR] == FC.MOTOR_ARMED:
			flight_tick = session.sim.tick
		if flight_tick >= 0:
			var flight_s: float = float(session.sim.tick - flight_tick) * session.sim.dt()
			var target := minf(target_agl, 0.11 + flight_s * 0.18)
			_guidance(state, velocity, euler, agl, target, dt)
			var inside := takeoff_observed and absf(agl - target_agl) <= 0.6 and horizontal <= 3.0 and speed <= 1.5
			if inside:
				if inside_start_tick < 0: inside_start_tick = session.sim.tick
				inside_hover_ticks = session.sim.tick - inside_start_tick
				window_min_agl = minf(window_min_agl, agl)
				window_max_agl = maxf(window_max_agl, agl)
				window_max_horizontal = maxf(window_max_horizontal, horizontal)
				window_max_speed = maxf(window_max_speed, speed)
			else:
				inside_start_tick = -1
				inside_hover_ticks = 0
				window_min_agl = INF
				window_max_agl = -INF
				window_max_horizontal = 0.0
				window_max_speed = 0.0
			var required_s := 1.0 if phase == "rotor_takeoff" else float(config.get("sample_s", 10.0))
			done = inside_hover_ticks >= int(ceil(required_s / session.sim.dt()))
			if done and phase == "rotor_takeoff": takeoff_completed = true
		if elapsed > float(config.get("phase_timeout_s", 180)):
			failed = true
			reason = "pilot simulation deadline reached"
	var required_s := 1.0 if phase == "rotor_takeoff" else float(config.get("sample_s", 10.0))
	telemetry = {profile = "experimental-god-rotor-v1", experimental = true, family = family, phase = phase,
		tick = session.sim.tick, elapsed_sim_s = elapsed, target_agl_m = target_agl, agl_m = agl,
		min_agl_m = min_agl if is_finite(min_agl) else agl, max_agl_m = max_agl if is_finite(max_agl) else agl,
		max_horizontal_displacement_m = max_horizontal, max_speed_mps = max_speed,
		inside_hover_ticks = inside_hover_ticks, required_hover_ticks = int(ceil(required_s / session.sim.dt())), observation_stride_ticks = UPDATE_TICKS,
		hover_window_start_tick = inside_start_tick, hover_window_end_tick = session.sim.tick if inside_start_tick >= 0 else -1,
		hover_window_min_agl_m = window_min_agl if is_finite(window_min_agl) else null,
		hover_window_max_agl_m = window_max_agl if is_finite(window_max_agl) else null,
		hover_window_max_horizontal_m = window_max_horizontal, hover_window_max_speed_mps = window_max_speed,
		takeoff_observed = takeoff_observed, pilot_updates = pilot_updates, pilot_usec = pilot_usec,
		command = packet.duplicate()}


func _guidance(state: PackedFloat64Array, velocity: PackedFloat64Array, euler: PackedFloat64Array, agl: float, target: float, dt: float) -> void:
	var down_target := clampf((agl - target) * 0.8, -0.25, 0.2)
	var error := down_target - velocity[2]
	if family == "helicopter":
		vertical_integral = clampf(vertical_integral + 0.03 * error * dt, -0.15, 0.3)
		packet.throttle = clampf(0.49 - 0.07 * error - vertical_integral, 0.16, 0.7)
	else:
		vertical_integral = clampf(vertical_integral - 0.02 * error * dt, -0.2, 0.2)
		packet.throttle = clampf(hover_throttle - 0.12 * error + vertical_integral, 0.0, 1.0)
	north_integral = clampf(north_integral + 0.12 * (initial_position[0] - state[0]) * dt, -0.8, 0.8)
	east_integral = clampf(east_integral + 0.12 * (initial_position[1] - state[1]) * dt, -0.8, 0.8)
	var an := 0.7 * (initial_position[0] - state[0]) - 1.4 * velocity[0] + north_integral
	var ae := 0.7 * (initial_position[1] - state[1]) - 1.4 * velocity[1] + east_integral
	var ax := cos(euler[0]) * an + sin(euler[0]) * ae
	var ay := -sin(euler[0]) * an + cos(euler[0]) * ae
	var max_tilt: float = session.aircraft.context.electronics_model.trainer_max_tilt_rad if family == "helicopter" else session.plant.config.angle_max_tilt
	packet.roll = clampf(ay / 9.80665 / max_tilt, -0.4, 0.4)
	packet.pitch = clampf(-ax / 9.80665 / max_tilt, -0.4, 0.4)
	packet.yaw = 0.0


func observe() -> Dictionary:
	return telemetry.merged({phase = phase, done = done, failed = failed, reason = reason}, true)
