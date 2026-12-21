## FWU-36. Fly the old post-conditioning commands from each installation's
## own trim. This is a conversion experiment, never a golden update.
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Compiler := preload("res://workshop/compiler.gd")
const Fleet := preload("../native-kernel/fleet.gd")
const Wind := preload("res://physics/wind_config.gd")
const Golden := preload("res://tests/golden_flights.gd")
const Log := preload("res://sim/flight_log.gd")
const Prop := preload("res://physics/propulsion.gd")
const Reader := preload("res://tools/flight_log_cli.gd")
const Session := preload("res://sim/flight_session.gd")
const Stage := preload("res://sim/native_stage.gd")
const BASIC := "jensen-das-ugly-stik-60"
const WITNESS := "stik-glow-61fx-2t"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[1] not in ["stik", "hub"] or not args[0].is_absolute_path() \
			or DirAccess.dir_exists_absolute(args[0]) \
			or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		printerr("Pass a new absolute directory and either stik or hub.")
		quit(2)
		return
	var ok := _trial(args[0]) if args[1] == "stik" else _hub_flights(args[0])
	quit(int(not ok))


# Scratch projection only. Preserve the basic propeller load, mass, hub and
# 15 m/s start. The witness supplies the full-throttle brake curve and loss
# slope. The legacy shaft adapter uses a different part-throttle schedule.
func _shaft(basic: Dictionary, witness: Dictionary) -> Dictionary:
	var profile: Dictionary = witness.glow.profile
	var losses: PackedFloat64Array = profile.parameters.mechanical_torque_nm
	var intercept := losses[1]
	var slope := (losses[3] - intercept) * 1000.0 / losses[2]
	var idle: float = basic.idle_rpm
	var idle_power := (Prop.prop_torque(idle, 0.0, basic, 1.225) + intercept + slope*idle/1000.0) * idle * TAU/60.0
	var curve := []
	var peak := 0.0
	for rpm in range(2000, 17001, 500):
		var omega := rpm * TAU/60.0
		var power := Prop.engine_torque(rpm, 1.0, witness) * omega
		if not is_finite(power) or power <= 0.0:
			return {}
		curve.append([rpm, power])
		peak = maxf(peak, power + (intercept + slope*rpm/1000.0) * omega)
	var source := "FWU-36 scratch estimate from the installed MAX-61FX candidate at reference density"
	return {
		power_curve = {value = curve, unit = "rpm, W", kind = "estimated", source = source},
		friction_torque = {value = [intercept, slope], unit = "N·m, N·m/krpm", kind = "estimated", source = source},
		idle_power = {value = idle_power, unit = "W", kind = "estimated", source = source + ", basic static idle load"},
		peak_indicated_power = {value = peak, unit = "W", kind = "estimated", source = source + ", peak before mechanical loss"},
	}


func _trial(out: String) -> bool:
	var basic := Catalog.data_for(BASIC)
	var witness := Catalog.data_for(WITNESS)
	if not _fly("baseline", basic, BASIC, out) or not _fly("witness", witness, WITNESS, out):
		return false
	var donor: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(basic))
	var trial := donor.duplicate(true)
	var shaft := _shaft(AD.load_file(basic).model.propulsion, AD.load_file(witness).model.propulsion)
	if shaft.is_empty():
		return false
	trial.propulsion.engine.shaft = shaft
	var path := out.path_join("trial.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(trial, "\t", false, true))
	file.close()
	if not _fly("sampled", path, BASIC, out) or not _fly("coupled", path, BASIC, out):
		return false
	for key: String in ["scale", "weight_multiplier", "power_multiplier"]:
		var recipe := {}
		recipe[key] = 1.25
		var before := Compiler.compile(donor, recipe)
		var after := Compiler.compile(trial, recipe)
		print(key, " accepted before/after ", before.ok, "/", after.ok)
		if not before.ok or after.ok or not (key + ": unsupported") in str(after.errors):
			return false
	# Candidate replay inherits the recorded split integrator and initial state.
	for name: String in Golden.NAMES:
		var base := out.path_join("candidate-" + name)
		var reader := Reader.new()
		reader.options = {log = out.path_join("reference-" + name + ".orfl"), csv = base + ".csv",
			report = base + ".json", replay = true, candidate = path}
		reader._run()
		var report: Dictionary = reader.report
		reader.free()
		var tape: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Golden.path(name)))
		if report.status != "ok" or not report.complete or report.mode != "candidate" or report.solver_changed \
				or report.first_tick != 0 or report.final_tick != tape.ticks or report.rows != tape.ticks + 1 \
				or report.candidate_identity.sha256 != FileAccess.get_sha256(path):
			return false
	return true


func _fly(tag: String, path: String, id: String, out: String) -> bool:
	var digests := {}
	for backend: String in [Stage.BACKEND_REFERENCE, Stage.BACKEND_NATIVE]:
		var flight := Session.new()
		flight.input_enabled = false
		flight.crash_auto_restart = false
		if not flight.setup_stage_backend(backend):
			flight.free()
			return false
		flight.setup(path, id)
		if tag == "coupled":
			if not flight.setup_shaft_integrator("coupled-rk4"):
				printerr(flight.shaft_error)
				flight.free()
				return false
			flight.reset()
		var coupled := tag in ["coupled", "witness"]
		if not flight.is_flyable() or flight.shaft_is_coupled() != coupled \
				or flight.stage_backend_identity().backend != backend:
			printerr(tag, " setup failed ", flight.pause_reason, " ", flight.aircraft.get("errors", []), flight.stage_backend_status())
			flight.free()
			return false
		var prop: Dictionary = flight.aircraft.model.propulsion
		var slow := Prop.steady_rpm(0.8, 10.0, prop, 1.225)
		var fast := Prop.steady_rpm(0.8, 20.0, prop, 1.225)
		print(tag, " ", backend, " ", flight.shaft_integrator(), " rpm at 10/20 m/s ", slow, "/", fast)
		# The basic Cp table rises up to J=0.373. At these two speeds
		# the increasing torque demand lowers RPM, unlike the annular witness.
		var responds := fast == slow if tag == "baseline" else (fast > slow if tag == "witness" else fast < slow)
		if not is_finite(slow) or not is_finite(fast) or not responds:
			flight.free()
			return false
		for name: String in Golden.NAMES:
			var tape: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Golden.path(name)))
			var base := out.path_join(tag + "-" + name) if backend == Stage.BACKEND_NATIVE else ""
			if tag == "baseline" and backend == Stage.BACKEND_REFERENCE:
				base = out.path_join("reference-" + name)
			var digest := _maneuver(flight, tape, base)
			if digest.is_empty() or digest != digests.get(name, digest):
				printerr(tag, " ", backend, " ", name, " incomplete or mismatched at ", flight.sim.tick, " ", flight.sim.fault_reason)
				flight.free()
				return false
			digests[name] = digest
		flight.free()
	return true


# Still air through both installed weather routes. The spatial route samples
# rigid hub velocity and shares the stage propeller evaluation with the wake.
func _hub_flights(out: String) -> bool:
	for id: String in ["big-gasser-123", "p51d-mustang-120", "f4u-corsair-250"]:
		var tape := {}
		var calm := PackedFloat64Array()
		var samples := PackedFloat64Array()
		for spatial in [false, true]:
			var reference := ""
			var tag := id + ("-spatial" if spatial else "-calm")
			for backend: String in [Stage.BACKEND_REFERENCE, Stage.BACKEND_NATIVE]:
				var flight := Session.new()
				flight.input_enabled = false
				flight.crash_auto_restart = false
				var ok := flight.setup_stage_backend(backend)
				flight.setup(Catalog.data_for(id), id)
				ok = ok and flight.setup_weather(Wind.spatial_defaults() if spatial else Wind.defaults())
				flight.reset()
				if not ok or not flight.is_flyable() or not flight.shaft_is_coupled() or flight.stage_backend_identity().backend != backend:
					printerr(tag, " ", backend, " setup failed ", flight.weather_error, flight.pause_reason, flight.stage_backend_status())
					flight.free()
					return false
				if tape.is_empty():
					flight.commands = {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = flight.start.throttle}
					var neutral := [0] + Array(flight._inputs())
					var pulse := neutral.duplicate()
					pulse[0] = 31
					pulse[2] += 0.15
					pulse[3] += 0.25
					var release := neutral.duplicate()
					release[0] = 151
					tape = {inputs = [neutral, pulse, release], ticks = 240}
				var base := out.path_join(tag) if backend == Stage.BACKEND_NATIVE else ""
				samples.clear()
				var digest := _maneuver(flight, tape, base, samples)
				print(tag, " ", backend, " ", digest)
				flight.free()
				if digest.is_empty() or (not reference.is_empty() and digest != reference):
					return false
				reference = digest
			if not spatial:
				calm = samples.duplicate()
				continue
			var peak := 0.0
			for i in samples.size():
				peak = maxf(peak, absf(calm[i] - samples[i]))
			print(id, " peak rate difference rad/s ", String.num_scientific(peak))
			# Spatial continuation can change arithmetic order even for still air.
			if not is_finite(peak) or (peak > 1e-10 if id == "big-gasser-123" else peak < 1e-5):
				return false
	return true


func _maneuver(flight: Node, tape: Dictionary, base: String, rates := PackedFloat64Array()) -> String:
	if tape.has("speed"):
		var trim: Dictionary = flight.trim_at(tape.speed, tape.mode)
		if not trim.ok:
			printerr(trim.message)
			return ""
		flight.reset()
	var sim: Node = flight.sim
	var identity: Dictionary = flight.stage_backend_identity()
	var native: bool = identity.backend == Stage.BACKEND_NATIVE
	var logger := Log.new(flight)
	if not base.is_empty() and logger.start(base + ".orfl") != OK:
		return ""
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(Fleet._fleet_frame(flight))
	var index := 0
	for tick in range(1, int(tape.ticks) + 1):
		if index + 1 < tape.inputs.size() and tape.inputs[index + 1][0] == tick:
			index += 1
		sim.inputs = PackedFloat64Array(tape.inputs[index].slice(1))
		var before: Dictionary = flight._native_stage.stage_stats() if native else {}
		sim.step()
		if sim.tick != tick or not sim.fault_reason.is_empty() or flight.stage_backend_identity() != identity:
			return ""
		if native:
			var after: Dictionary = flight._native_stage.stage_stats()
			if after.stage_calls - before.stage_calls < 4 or after.context_calls <= before.context_calls:
				return ""
		rates.append_array(sim.state.slice(10, 13))
		digest.update(Fleet._fleet_frame(flight))
	if not base.is_empty():
		if logger.stop() != OK:
			return ""
		var reader := Reader.new()
		reader.options = {log = base + ".orfl", csv = base + ".csv", report = base + ".json", replay = true}
		reader._run()
		var report: Dictionary = reader.report
		reader.free()
		if report.status != "ok" or report.mode != "exact" or not report.complete or report.solver_changed \
				or report.first_tick != 0 or report.final_tick != tape.ticks or report.rows != tape.ticks + 1 \
				or report.baseline_stage_backend != identity or report.current_stage_backend != identity:
			return ""
	return digest.finish().hex_encode()
