## FWU-36 / NITRO-06. Measure the first 2 s after commanding idle.
extends "powered_response.gd"

const Math3 := preload("res://physics/math3d.gd")
const END := PULSE_TICKS + 480
const IDS := [WITNESS, "stik-glow-55ax-2t", "stik-glow-fs64v-4t", "gp-extra-300s-60"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [2, 3] or args[1] not in IDS or not args[0].is_absolute_path() \
			or (args.size() == 3 and (args[1] != WITNESS or not args[2].is_absolute_path())) \
			or DirAccess.dir_exists_absolute(args[0]) or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		printerr("Pass a new absolute output directory, glow aircraft ID and optional absolute 61FX Stik trial path.")
		quit(2)
		return
	var path := args[2] if args.size() == 3 else Catalog.data_for(args[1])
	var expected := ""
	for backend: String in [Stage.BACKEND_NATIVE, Stage.BACKEND_REFERENCE]:
		var flight := Session.new()
		var digest := _coast(flight, path, args[1], backend, args[0].path_join(backend))
		flight.free()
		if digest.is_empty() or (not expected.is_empty() and digest != expected):
			printerr("FAIL ", args[1], " ", backend, " incomplete or mismatched response")
			quit(1)
			return
		expected = digest
	print("FWU-36 glow response matched ", args[1], " ", expected)
	quit(0)


func _coast(flight: Node, path: String, id: String, backend: String, base: String) -> String:
	if not is_finite(_prepare(flight, path, id, backend, 1.0, true, false)) or not flight.glow_is_active():
		return ""
	var prop: Dictionary = flight.aircraft.model.propulsion
	if backend == Stage.BACKEND_NATIVE:
		for speed: float in [0.0, 22.0]:
			var rpm := Prop.steady_rpm(1.0, speed, prop, RHO)
			var load := Prop.thrust_torque(Math3.scale(prop.axis, speed), rpm, prop, RHO)
			if not absf(Prop.engine_torque(rpm, 1.0, prop) - load[1]) < 1e-9:
				return ""
			if not (rpm > 0.0 and load[0] > 0.0 and load[1] > 0.0):
				return ""
			print("Steady axial %.0f m/s: %.1f rpm, %.2f N, %.1f W" % [speed, rpm, load[0], load[1]*rpm*TAU/60.0])
	var pulse := [0] + Array(flight.sim.inputs)
	var idle := pulse.duplicate()
	pulse[4] = 0.8
	idle[0] = PULSE_TICKS + 1
	idle[4] = 0.0
	var file := FileAccess.open(base + "-shaft.csv", FileAccess.WRITE)
	if file == null:
		return ""
	file.store_line("tick,rpm,servo,opening,admission,mixture_over_nominal,firing,drive_Nm,load_Nm,thrust_N,work_error_J")
	var history := {tick = -1, correction = 0.0, worst = 0.0}
	var sample := _observe.bind(flight, file, history)
	sample.call(0, 0.0, flight.sim.state, flight.sim.last_loads, flight.sim.inputs, flight.sim.aux)
	flight.sim.stepped.connect(sample)
	var digest := _maneuver(flight, {inputs = [pulse, idle], ticks = END}, base)
	flight.sim.stepped.disconnect(sample)
	file.close()
	print("Maximum absolute shaft work residual (J) ", history.worst)
	if history.tick != END or history.worst > 0.001:
		return ""
	return digest


# Rotor speed is relative to the airframe. Integrate J * omega * d(body rate along shaft)
# by trapezoids on accepted endpoints to close the work balance independently of RK stages.
func _observe(tick: int, _t: float, body: PackedFloat64Array, _loads: PackedFloat64Array,
		_inputs: PackedFloat64Array, _aux: PackedFloat64Array, flight: Node, file: FileAccess, history: Dictionary) -> void:
	if tick != history.tick + 1:
		return
	var point: Dictionary = flight.glow_state()
	if not point.ok or not point.running:
		return
	var prop: Dictionary = flight.aircraft.model.propulsion
	var inertia: float = prop.rotor_inertia
	var spin: float = point.rpm * TAU / 60.0
	var rate := Math3.dot(prop.axis, body.slice(Body.RATE, Body.RATE + 3))
	var work: float = point.shaft_work_j - point.propeller_work_j - 0.5 * inertia * spin * spin
	if tick == 0:
		history.initial = work
	else:
		history.correction += 0.5 * inertia * (history.spin + spin) * (rate - history.rate)
	var residual: float = work - history.initial - history.correction
	if not is_finite(residual):
		return
	history.worst = maxf(history.worst, absf(residual))
	history.spin = spin
	history.rate = rate
	history.tick = tick
	file.store_csv_line(PackedStringArray([tick, point.rpm, point.servo_fraction, point.throttle_opening,
		point.admission, point.actual_mixture / prop.glow.profile.operation.nominal_mixture,
		point.firing_fraction, point.shaft_torque_nm, point.propeller.torque_nm, point.propeller.thrust_n, residual]))
