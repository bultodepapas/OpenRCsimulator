## FWU-22/23 hover measurement for one aircraft file (research tool, reference backend unless --require-native).
## Static roll moments nose-up (BG-05c table), high-incidence harrier trims, and vertical uplines to the hang (torque
## roll free and against full opposite aileron; one in a 1.5 m/s crosswind).
## Usage: godot --headless --path app --script <abs>/hover_check.gd -- --data=<aircraft json> [--require-native]
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Native := preload("res://sim/native_stage.gd")
const Data := preload("res://physics/aircraft_data.gd")
const Prop := preload("res://physics/propulsion.gd")
const Trim := preload("res://physics/trim.gd")
const Dynamics := preload("res://physics/dynamics.gd")
const Aero := preload("res://physics/aero.gd")
const Commands := preload("res://input/commands.gd")
const WindConfig := preload("res://physics/wind_config.gd")
const RB := preload("res://physics/rigid_body.gd")
const M := preload("res://physics/math3d.gd")
const DT := 1.0 / 240.0
const G := 9.80665
const RHO := 1.225

var pilot: Script
var path := ""
var native := false


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _run() -> void:
	pilot = load(ProjectSettings.globalize_path("res://").path_join("../research/flight-test/pilot.gd"))
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--data="): path = arg.trim_prefix("--data=")
	native = "--require-native" in OS.get_cmdline_user_args()
	var loaded: Dictionary = Data.load_file(path)
	if not loaded.ok:
		printerr("HOVER data refused ", loaded.errors)
		quit(1)
		return
	var model: Dictionary = loaded.model
	var hover := _hover_throttle(model)
	print("HOVER_DATA ", JSON.stringify({file = path, sha256 = FileAccess.get_sha256(path), mass_kg = model.mass_kg,
		inertia = str(model.get("inertia", "")), hub_force = model.propulsion.get("hover_h_force", 0.0),
		wing = model.propulsion.get("slipstream", {}).has("wing_stations"), hover_throttle = hover.throttle,
		hover_rpm = hover.rpm, static_thrust_full_N = hover.full_thrust, weight_N = model.mass_kg * G}))
	_static_roll(model, hover)
	_harrier(model)
	for case: Array in [[0.0, 0.0], [0.0, 1.0], [1.5, 0.0]]:
		_vertical(hover, case[0], case[1])
	quit(0)


## Throttle at which static steady thrust equals weight (full throttle if it cannot).
func _hover_throttle(model: Dictionary) -> Dictionary:
	var zero := M.v3(0.0, 0.0, 0.0)
	var weight: float = model.mass_kg * G
	var full_rpm := Prop.steady_rpm(1.0, 0.0, model.propulsion, RHO)
	var full: float = Prop.thrust_torque(zero, full_rpm, model.propulsion, RHO)[0]
	var low := 0.0
	var high := 1.0
	if full < weight:
		low = 1.0
	else:
		for i in 40:
			var mid := 0.5 * (low + high)
			var rpm := Prop.steady_rpm(mid, 0.0, model.propulsion, RHO)
			if Prop.thrust_torque(zero, rpm, model.propulsion, RHO)[0] < weight: low = mid
			else: high = mid
	var throttle := minf(high, 1.0) if full >= weight else 1.0
	return {throttle = throttle, rpm = Prop.steady_rpm(throttle, 0.0, model.propulsion, RHO), full_thrust = full, full_rpm = full_rpm}


func _deflections(model: Dictionary, roll: float, pitch: float, yaw: float) -> Dictionary:
	return Aero.deflections_from_surfaces(Commands.surface_deflections_deg({roll = roll, pitch = pitch, yaw = yaw},
		model.controls.throw_deg))


## Nose up, zero rates, the hover throttle held while climbing at 0-9 m/s; roll moment for full left, neutral and full
## right aileron, and the same with the wing stations removed.
func _static_roll(model: Dictionary, hover: Dictionary) -> void:
	var bare := model.duplicate(true)
	bare.propulsion.get("slipstream", {}).erase("wing_stations")
	var zero := M.v3(0.0, 0.0, 0.0)
	for speed: float in [0.0, 3.0, 6.0, 9.0]:
		var state := RB.make_state(M.v3(0.0, 0.0, -100.0), M.v3(speed, 0.0, 0.0), M.q_from_euler(0.0, PI / 2.0, 0.0), zero)
		var rpm := Prop.steady_rpm(hover.throttle, speed, model.propulsion, RHO)
		var row := {speed_mps = speed, rpm = rpm}
		for label: String in ["left", "neutral", "right"]:
			var u: float = {left = -1.0, neutral = 0.0, right = 1.0}[label]
			row[label] = Dynamics.loads(state, model, _deflections(model, u, 0.0, 0.0), rpm, RHO, zero)[3]
			row[label + "_tail_only"] = Dynamics.loads(state, bare, _deflections(model, u, 0.0, 0.0), rpm, RHO, zero)[3]
		row.torque_Nm = Prop.thrust_torque(M.v3(speed, 0.0, 0.0), rpm, model.propulsion, RHO)[1]
		print("HOVER_STATIC ", JSON.stringify(row))


## Level flight at 45 degree incidence (Selig's harrier): trim from a high-alpha seed, report the controls and the
## propeller's share of the pitching moment, then fly 3 s with the trimmed commands held.
func _harrier(model: Dictionary) -> void:
	var limits: Dictionary = model.controls.throw_rad
	for speed: float in [10.0, 12.0, 14.0]:
		var seed := PackedFloat64Array([deg_to_rad(35.0), deg_to_rad(-15.0), 0.9, 0.0, 0.0, 0.0])
		var t := Trim._solve_from("level", speed, model, G, limits, 0.6, RHO, 1.0, seed)
		var row := {speed_mps = speed, ok = t.ok, message = t.get("message", "")}
		if is_finite(t.get("residual", NAN)) and t.residual <= 1e-8:
			row.alpha_deg = rad_to_deg(t.alpha)
			row.elevator_deg = rad_to_deg(t.elevator)
			row.throttle = t.throttle
			row.rudder_deg = rad_to_deg(t.rudder)
			row.aileron_deg = rad_to_deg(t.aileron)
			row.beta_deg = rad_to_deg(t.beta)
			row.rpm = t.rpm
			var bounded := PackedFloat64Array([t.alpha, t.elevator, t.throttle, t.beta, t.aileron, t.rudder])
			var actual := Trim._evaluate(bounded, "level", speed, model, G, RHO, 1.0)
			row.prop_pitch_Nm = actual.propulsion_loads[4]
			row.prop_yaw_Nm = actual.propulsion_loads[5]
		print("HOVER_HARRIER ", JSON.stringify(row))
	# The glow trim finds no root at these speeds (T/W < 1): compare loads at a frozen 45 degree harrier attitude
	# instead, full throttle, neutral controls, zero rates; the variants differ only by the keys.
	var zero := M.v3(0.0, 0.0, 0.0)
	for speed: float in [6.0, 8.0, 11.0]:
		var a := deg_to_rad(45.0)
		var state := RB.make_state(M.v3(0.0, 0.0, -100.0), M.v3(speed * cos(a), 0.0, speed * sin(a)), M.q_from_euler(0.0, a, 0.0), zero)
		var rpm := Prop.steady_rpm(1.0, speed * cos(a), model.propulsion, RHO)
		var parts := Dynamics.evaluate(state, model, _deflections(model, 0.0, 0.0, 0.0), rpm, RHO, zero, G)
		print("HOVER_HARRIER_STATIC ", JSON.stringify({speed_mps = speed, rpm = rpm, loads = Array(parts.loads),
			propulsion = Array(parts.propulsion_loads), pitch_accel_dps2 = rad_to_deg(parts.loads[4] / model.inertia[1]),
			yaw_accel_dps2 = rad_to_deg(parts.loads[5] / model.inertia[2])}))


func _session(wind: float) -> Node:
	var flight: Node = Flight.new()
	flight.input_enabled = false
	flight.crash_auto_restart = false
	flight.setup_stage_backend(Native.BACKEND_NATIVE if native else Native.BACKEND_REFERENCE)
	flight.setup(path, "")
	if wind > 0.0:
		var config := WindConfig.preset("calm")
		config.speed_mps = wind
		config.from_deg = 90.0
		flight.setup_weather(config)
	flight.start_choice = Flight.START_AIRBORNE
	flight.reset()
	return flight


## Vertical upline to the hang (the Extra cannot hover: full-power static thrust is below its weight). Start nose up
## at 10 m/s with full throttle; elevator and rudder hold the nose up; aileron neutral, or full right (against the
## reaction roll) from the start. Report roll rate and turn at 1, 2 and 3 s and at the hang (vertical speed zero),
## and the horizontal drift there; optional 1.5 m/s crosswind from the right.
func _vertical(hover: Dictionary, wind: float, aileron: float) -> void:
	var flight := _session(wind)
	if not flight.is_flyable():
		printerr("HOVER session failed ", flight.start_error)
		flight.free()
		return
	if flight.glow_is_active() and not flight.engine_running: flight.glow_start()
	var zero := M.v3(0.0, 0.0, 0.0)
	var rpm: float = Prop.steady_rpm(1.0, 10.0, flight.aircraft.model.propulsion, RHO)
	flight.sim.state = RB.make_state(M.v3(0.0, 0.0, -100.0), M.v3(10.0, 0.0, 0.0), M.q_from_euler(0.0, PI / 2.0, 0.0), zero)
	flight.sim.continuous[0] = rpm
	flight.sim.aux[Flight.AUX_RPM] = rpm
	for i in 3: flight.sim.aux[Flight.AUX_SERVO + i] = 0.0
	flight.sim.aux[flight.downwash_index()] = 0.0
	var data := {wind_mps = wind, aileron = aileron}
	var turn := 0.0
	var held := PackedFloat64Array([aileron, 0.0, 0.0, 1.0])
	for tick in 960:
		var s: PackedFloat64Array = flight.sim.state
		var up: PackedFloat64Array = pilot.up_body(s)
		var c := PackedFloat64Array([aileron, 0.0, 0.0, 1.0])
		c[1] = clampf(-0.6 * s[11] - 3.0 * up[2], -1.0, 1.0)
		c[2] = clampf(-0.6 * s[12] + 3.0 * up[1], -1.0, 1.0)
		if tick % 12 == 0: held = c
		if tick in [240, 480, 720]:
			data["roll_dps_%ds" % (tick / 240)] = rad_to_deg(s[10])
			data["turn_deg_%ds" % (tick / 240)] = rad_to_deg(turn)
			data["pitch_yaw_dps_%ds" % (tick / 240)] = [rad_to_deg(s[11]), rad_to_deg(s[12])]
		if not data.has("hang_s") and pilot.climb_rate(s) <= 0.0:
			data.hang_s = tick * DT
			data.hang_roll_dps = rad_to_deg(s[10])
			data.hang_turn_deg = rad_to_deg(turn)
			data.hang_drift_m = sqrt(s[0] * s[0] + s[1] * s[1])
			data.hang_height_m = -100.0 - s[2]
			data.hang_tilt_deg = rad_to_deg(acos(clampf(up[0], -1.0, 1.0)))
		turn += s[10] * DT
		flight.sim.inputs = held
		var before: int = flight.sim.tick
		flight.sim.step()
		if flight.sim.tick != before + 1:
			data.fault = str(flight.sim.fault_reason)
			break
	data.backend = flight.stage_backend_identity().get("backend", "")
	data.rpm_end = flight.sim.aux[Flight.AUX_RPM]
	print("HOVER_UPLINE ", JSON.stringify(data))
	flight.free()
