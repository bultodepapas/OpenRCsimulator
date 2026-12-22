## FWU-36. Compare short powered entries at equal weight / (dynamic pressure × area).
## Reuse the shaft harness's native counters, complete-frame digest and exact replay.
extends "shaft_flights.gd"

const Body := preload("res://physics/rigid_body.gd")
const ELECTRIC := "stik-electric-6s"
const TARGET_WEIGHT_COEFFICIENT := 0.55
const RHO := 1.225
const PULSE_TICKS := 60


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[1] not in ["power", "left", "right"] or not args[0].is_absolute_path() or DirAccess.dir_exists_absolute(args[0]) \
			or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		printerr("Pass a new absolute output directory and power, left or right.")
		quit(2)
		return
	for spec in [[WITNESS, "ideal", 1.0], [WITNESS, "ideal", 0.25], [BASIC, "ideal", 1.0],
			[ELECTRIC, "ideal", 1.0], [ELECTRIC, "pack", 1.0]]:
		var tag := "%s-%s-%d" % [spec[0], spec[1], roundi(100 * spec[2])]
		var expected := ""
		for backend: String in [Stage.BACKEND_NATIVE, Stage.BACKEND_REFERENCE]:
			var flight := Session.new()
			var base := args[0].path_join(tag + "-" + backend)
			var digest := _response(flight, spec[0], spec[1], spec[2], backend, base, args[1])
			flight.free()
			if digest.is_empty() or (not expected.is_empty() and expected != digest):
				printerr("FAIL ", tag, " ", backend, " incomplete response or frame mismatch")
				quit(1)
				return
			expected = digest
		print("Matched ", tag, " ", expected)
	print("FWU-36 powered response: 5 conditions matched")
	quit(0)


func _prepare(flight: Node, path: String, id: String, backend: String, fill: float, finite: bool, pack: bool) -> float:
	flight.input_enabled = false
	flight.crash_auto_restart = false
	if not flight.setup_stage_backend(backend):
		return NAN
	flight.setup(path, id)
	if not flight.is_flyable() or flight.stage_backend_identity().backend != backend:
		printerr(flight.pause_reason, flight.stage_backend_status())
		return NAN
	if flight.finite_fuel_is_active():
		if not flight.set_fuel_start_fill(fill):
			return NAN
		flight.reset()
	var initial: Dictionary = flight.mass_properties()
	if not initial.ok or initial.finite_fuel != finite or flight.battery_is_pack() != pack:
		return NAN
	var area: float = flight.aircraft.model.reference.S
	var speed := sqrt(2.0 * initial.mass_kg * flight.sim.gravity / (RHO * area * TARGET_WEIGHT_COEFFICIENT))
	var trim: Dictionary = flight.trim_at(speed)
	if not trim.ok:
		printerr(trim.message)
		return NAN
	flight.reset()
	var start: Dictionary = flight.mass_properties()
	if not flight.is_flyable() or flight.stage_backend_identity().backend != backend or not start.ok \
			or start.mass_kg != initial.mass_kg or absf(flight.air_data(flight.sim.state).V - speed) > 1e-9:
		return NAN
	return speed


func _response(flight: Node, id: String, battery: String, fill: float, backend: String, base: String, mode: String) -> String:
	var speed := _prepare(flight, Catalog.data_for(id, battery), id, backend, fill, id == WITNESS, battery == "pack")
	if not is_finite(speed):
		return ""
	var start: Dictionary = flight.mass_properties()
	# Commands are after conditioning, in maximum-throw units about each installed trim.
	var neutral := [0] + Array(flight.sim.inputs)
	var tape := {inputs = [neutral], ticks = PULSE_TICKS}
	if mode == "power":
		var idle := neutral.duplicate()
		neutral[4] = 0.8
		idle[0] = PULSE_TICKS + 1
		idle[4] = 0.0
		tape.inputs.append(idle)
		tape.ticks += PULSE_TICKS
	else:
		neutral[1] += 0.25 if mode == "right" else -0.25
	var digest := _maneuver(flight, tape, base)
	if mode != "power" and flight.sim.state[Body.RATE] * (1.0 if mode == "right" else -1.0) <= 0.0:
		return ""
	var final: Dictionary = flight.mass_properties()
	if digest.is_empty() or not final.ok:
		return ""
	var burn: float = start.mass_kg - final.mass_kg
	if start.finite_fuel:
		if not (burn > 0.0 and absf(burn - (start.fuel_remaining_kg - final.fuel_remaining_kg)) < 1e-12):
			return ""
	elif burn != 0.0:
		return ""
	var charge := 0.0
	if flight.battery_is_pack():
		var source: Dictionary = flight.electrical_state()
		if not source.ok or not (source.consumed_charge_c > 0.0 and source.terminal_energy_j > 0.0):
			return ""
		charge = source.consumed_charge_c
	if backend == Stage.BACKEND_NATIVE:
		print("%s mass=%.6f kg, V=%.4f m/s, fuel used=%.6f g, charge used=%.5f C" %
			[base.get_file(), start.mass_kg, speed, burn * 1000.0, charge])
	return digest
