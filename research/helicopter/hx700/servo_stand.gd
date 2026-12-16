# HELI-13a. Fixed-hub sensitivity experiment. All response settings are synthetic.
extends SceneTree

const Data := preload("res://physics/rotorcraft_data.gd")
const Flight := preload("res://physics/rotorcraft/flight_dynamics.gd")
const Servos := preload("res://physics/rotorcraft/servo_interval.gd")
const Stage := preload("res://physics/rotorcraft/aerodynamic_stage.gd")
const HX := "res://data/aircraft/hx700_electric_3d_experimental.json"
const HZ := 240
const ZERO := [0.0, 0.0, 0.0]
# Longitudinal, lateral, yaw, collective. Each command lasts 1/4 s.
const COMMANDS := [[0, 0, 0, 0.5], [1, 0.5, -1, 0.9], [-1, -0.5, 1, -0.9], [0, 0, 0, 0]]


func _initialize() -> void:
	var output := ""
	for arg: String in OS.get_cmdline_user_args():
		if not arg.begins_with("--out=") or arg == "--out=" or not output.is_empty():
			printerr("expected one optional --out=PATH")
			quit(1)
			return
		output = arg.trim_prefix("--out=")
	var hx := Data.load_file(HX)
	if not hx.ok or hx.release_gate.flight_qualified:
		printerr("expected laboratory HX-700 installation")
		quit(1)
		return
	var results := {format = "openrc-hx700-servo-stand v1", law = Servos.LAW, hz = HZ,
		aircraft_sha256 = FileAccess.get_sha256(HX), omega_rad_s = hx.context.main_model.omega_nominal_rad_s,
		commands = COMMANDS, runs = []}
	for rear_left_rate: float in [8.0, 4.0, 0.0]:
		var run := _run(hx.context, rear_left_rate)
		if not run.ok:
			printerr(run.message)
			quit(1)
			return
		results.runs.append(run)
		print("Rear-left rate ", rear_left_rate, "/s, peak cyclic during pure collective (rad) ",
			run.peak_leak_rad, ", main thrust at 50 ms (N) ", run.samples[11].main_thrust_n)
	if not output.is_empty():
		var file := FileAccess.open(output, FileAccess.WRITE)
		if file == null or not file.store_string(JSON.stringify(results, "", true, true)):
			printerr("cannot write servo stand results")
			quit(1)
			return
		file.flush()
		var error := file.get_error()
		file.close()
		if error != OK:
			printerr("cannot flush servo stand results")
			quit(1)
			return
	print("HELI-13a fixed-hub servo stand passed")
	quit(0)


func _run(context: Dictionary, rear_left_rate: float) -> Dictionary:
	var model: Dictionary = context.electronics_model
	var rates := PackedFloat64Array([8, 8, rear_left_rate, 3])
	var lag_s := PackedFloat64Array([0.02, 0.02, 0.02, 0.01])
	var actual := PackedFloat64Array([0, 0, 0, model.tail_collective_trim_rad])
	var state := PackedFloat64Array()
	state.resize(Flight.STATE_SIZE)
	state[6] = 1.0
	state[Flight.OMEGA] = context.main_model.omega_nominal_rad_s
	var zero := PackedFloat64Array(ZERO)
	var rows: Array = []
	var peak := 0.0
	for command_index: int in COMMANDS.size():
		var held := Servos.prepare(model, state, PackedFloat64Array(COMMANDS[command_index]),
			actual, rates, lag_s, 0.25)
		if not held.ok:
			return held
		var requested: Dictionary = held.demand
		for i: int in range(1, (HZ >> 2) + 1):
			var achieved := Servos.sample(held.plan, float(i) / HZ)
			if not achieved.ok:
				return achieved
			# Prescribe zero flap, inflow, airspeed and body rates throughout.
			# Use only the achieved pitch at the sample time to evaluate loads.
			var stage := Stage.fast_evaluate(context.aero_context, zero, state[Flight.OMEGA], zero, zero,
				achieved.collective_75_rad, achieved.cyclic_forward_rad, achieved.cyclic_right_rad,
				achieved.tail_collective_rad)
			if not stage.ok:
				return {ok = false, message = "aerodynamic refusal at sample %d" % (rows.size() + 1)}
			if command_index == 0:
				peak = maxf(peak, sqrt(achieved.cyclic_forward_rad ** 2 + achieved.cyclic_right_rad ** 2))
			actual = achieved.positions
			rows.append({tick = rows.size() + 1, command = command_index,
				mixed = Array(requested.swash_servo_commands), limited = Array(requested.swash_servo_targets),
				tail_target_rad = requested.tail_collective_rad, actual = Array(actual),
				collective_rad = achieved.collective_75_rad, forward_rad = achieved.cyclic_forward_rad,
				right_rad = achieved.cyclic_right_rad, main_thrust_n = stage.main_rotor.thrust_n,
				tail_thrust_n = stage.tail_rotor.thrust_n, flap_rate_rad_s = Array(stage.derivative.slice(0, 2))})
	return {ok = true, rates = Array(rates), lag_s = Array(lag_s), samples = rows, peak_leak_rad = peak}
