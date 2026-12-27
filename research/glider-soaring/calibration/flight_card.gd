## SG-03. Compare power-off polar, roll response, and Minuet motor energy.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Data := preload("res://physics/aircraft_data.gd")
const Prop := preload("res://physics/propulsion.gd")
const Trim := preload("res://physics/trim.gd")
const M := preload("res://physics/math3d.gd")
const Log := preload("res://sim/flight_log.gd")
const Reader := preload("res://tools/flight_log_cli.gd")
const RHO := 1.225
var failures := 0


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func check(ok: bool, note: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", note)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--fleet" in args: _fleet()
	for id: String in ["glider_trainer", "minuet_e"]:
		var electric := id == "minuet_e"
		if ("--trainer" in args and electric) or ("--minuet" in args and not electric): continue
		var path := "res://data/aircraft/glider/" + id + ".json"
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var loaded := Data.load_file(path)
		check(loaded.ok, str(loaded.errors))
		if not loaded.ok: continue
		var model: Dictionary = loaded.model
		print("AIRCRAFT ", id, " ", FileAccess.get_sha256(path), " kg ", model.mass_kg, " CG ", model.cg_le)
		var tail: Dictionary = model.surfaces.horizontal
		var lift: float = tail.area / model.reference.S * tail.free_slope
		var arm: float = (tail.position[0] - model.reference.arp_le[0]) / model.reference.c
		check(absf(lift * tail.elevator_tau - model.aero.CLde) < 1e-12, "elevator lift across regimes")
		check(absf(arm * model.aero.CLde + model.aero.Cmde) < 1e-12, "elevator pitch across regimes")
		check(absf(arm * lift * (1 - tail.downwash_gradient) + model.aero.Cma) < 1e-12, "static tail pitch slope")
		if electric:
			check(model.reference.b == 4.2 and absf(model.mass_kg - 5.5) < 1e-6, "size and weight")
			raw.reference.wing_span.value = 4.201
			check(str(Data.validate_and_derive(raw).errors).contains("reference.wing_span:"), "reject excessive span")
			_motor(model.propulsion)
		_polar(model, electric)
		if "--trim-only" in args: continue
		var flight := Flight.new()
		flight.input_enabled = false
		flight.soft_hull_contacts = not electric
		flight.crash_auto_restart = false
		if "--native" in args: flight.setup_stage_backend("native")
		flight.setup(path, id)
		print("BACKEND ", flight.stage_backend_status())
		check(flight.is_flyable(), flight.start_error + flight.pause_reason)
		if flight.is_flyable():
			if "--native" in args: check(flight.stage_backend_identity().backend == "native", "native required")
			if electric:
				_power(flight)
				if "--climb" in args: _climb(flight)
			_roll(flight, 12.0 if electric else 10.0)
		flight.free()
	print("Soaring card failures ", failures)
	quit(1 if failures else 0)


func _polar(m: Dictionary, electric: bool) -> void:
	var best := 0.0
	var solved := 0
	var minimum := INF
	for i in range(16 if electric else 12, 39 if electric else 33):
		var v := i * 0.5
		var t := Trim.solve("glide", v, m, 9.80665, m.controls.throw_rad, RHO)
		if not t.ok:
			print("NO_TRIM ", v, " ", t.message)
			continue
		solved += 1
		var sink := -v * sin(t.gamma)
		var ratio := -1.0 / tan(t.gamma)
		print("POLAR ", v, " ", sink, " ", ratio, " ", t.pitch_command)
		check(t.thrust == 0 and t.throttle == 0 and sink > 0, "unassisted descent")
		best = maxf(best, ratio)
		minimum = minf(minimum, sink)
	print("SUMMARY ", best, " ", minimum)
	check(solved >= (21 if electric else 19), "polar coverage")
	check(best > (22 if electric else 17) and best < (28 if electric else 22) and minimum > 0.3 and minimum < 0.5, "glide envelope")


func _motor(prop: Dictionary) -> void:
	for speed: float in [0.0, 10.0, 12.0, 16.0]:
		var point := Prop.steady_operating_point(1.0, speed, prop, RHO)
		check(point.ok, point.message)
		if not point.ok: continue
		var e := Prop.electric_source_state(point.rpm, 1.0, prop)
		var loads := Prop.thrust_torque(M.v3(speed, 0, 0), point.rpm, prop, RHO)
		var shaft_w: float = loads[1] * TAU * point.rpm / 60
		print("MOTOR ", speed, " ", point.rpm, " ", e.bus_voltage_v, " ", e.pack_current_a,
			" ", e.pack_terminal_power_w, " ", shaft_w, " ", loads[0])
		check(loads[0] > 0.0 and e.pack_current_a > 0.0, "positive drive")
		check(loads[0] * speed < shaft_w and shaft_w < e.pack_terminal_power_w and e.bus_voltage_v < e.ocv_v, "motor power balance")


func _power(f: Flight) -> void:
	var path := "user://minuet-power-%d.orfl" % Time.get_ticks_usec()
	var log := Log.new(f)
	check(log.start(path) == OK, "record power pulse " + log.failure)
	var initial := f.electrical_state()
	var start: float = f.sim.state[2]
	for i in 480:
		f.sim.inputs[3] = 1.0 if i < 240 else 0.0
		f.sim.step()
		if i in [239, 479]:
			var e := f.electrical_state()
			print("POWER ", f.sim.tick, " ", e.rpm, " ", e.pack_current_a, " ", e.soc,
				" ", e.terminal_energy_j, " ", f.air_data(f.sim.state).V, " ", start - f.sim.state[2])
			check(e.soc < initial.soc and e.terminal_energy_j > 0.0, "energy drawn")
	check(f.sim.tick == 480 and f.sim.fault_reason.is_empty(), "power pulse")
	check(absf(f.electrical_state().pack_current_a - 0.32) < 1e-10, "auxiliary draw on cutoff")
	check(log.stop() == OK, "close power recording")
	_replay(path, f.sim.tick)
	f.reset()
	check(f.electrical_state().remaining_charge_c == initial.remaining_charge_c, "charge reset")


func _roll(f: Flight, speed: float) -> void:
	var trim := f.trim_at(speed, "glide")
	check(trim.ok, "glide trim")
	if not trim.ok: return
	for direction in [-1, 1]:
		f.reset()
		check(not f.engine_running, "power off")
		var initial: float = f.sim.inputs[0]
		for i in 240:
			f.sim.inputs[0] = initial + (direction * .25 if i < 120 else 0.0)
			f.sim.step()
			if i in [119, 239]:
				var rate := rad_to_deg(f.sim.state[10])
				var bank := rad_to_deg(M.q_to_euler(f.sim.state.slice(6, 10))[2])
				print("ROLL ", direction, " ", f.sim.tick, " ", rate, " ", bank, " ", f.air_data(f.sim.state).V)
				check(bank * direction > 0 and absf(bank) < 70, "responsive bank")
		check(f.sim.tick == 240 and f.sim.fault_reason.is_empty(), "roll pulse")


func _replay(path: String, ticks: int) -> void:
	var read := Reader.inspect(path)
	check(read.ok, "inspect " + str(read.get("error")))
	if not read.ok: return
	var replay := Reader.prepare_replay(read.header)
	check(replay.ok, "prepare replay " + str(replay.get("error")))
	if not replay.ok: return
	var stream := FileAccess.open(path, FileAccess.READ)
	stream.seek(Log.MAGIC.length())
	Log.read_packet(stream)
	var observer := Log.new(replay.flight)
	var sim: Node = replay.flight.sim
	while stream.get_position() < stream.get_length():
		var block: Dictionary = Log.read_packet(stream).value
		if block.kind == "footer": break
		for row: Dictionary in block.rows:
			if row.tick == 0: continue
			sim.inputs = row.inputs.duplicate()
			sim.step()
			var error := Reader.disagreement(row, observer._sample({}))
			if not error.is_empty():
				check(false, "power replay tick %d " % row.tick + error)
				replay.flight.free()
				return
	print("Power replay ticks ", sim.tick)
	check(sim.tick == ticks, "power replay length")
	stream.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	replay.flight.free()


## A bounded test pilot flies a stepped climb, then holds the glide speed on cutoff.
func _climb(f: Flight) -> void:
	var sim := f.sim
	var initial: float = -sim.state[2]
	var stopped := -1
	var worst_bank := 0.0
	var low := INF
	var high := 0.0
	for i in 4320:
		var air := f.air_data(sim.state)
		low = minf(low, air.V)
		high = maxf(high, air.V)
		var attitude := M.q_to_euler(sim.state.slice(6, 10))
		var bank := attitude[2]
		worst_bank = maxf(worst_bank, absf(bank))
		var throttle := 0.7 if i < 720 else (1.0 if i < 1920 else 0.0)
		f.commands = {
			roll = clampf(-bank - 0.2 * sim.state[10], -0.5, 0.5),
			pitch = clampf(0.14 * (air.V - 12) - 0.22 * sim.state[11] - 0.85 * (attitude[1] - 0.055), -0.6, 0.6),
			yaw = clampf(5.0 * air.beta, -0.5, 0.5), throttle = throttle,
		}
		sim.inputs = f._inputs()
		sim.step()
		if sim.tick != i + 1: break
		if i >= 1920 and stopped == -1 and sim.continuous[0] == 0: stopped = sim.tick
		if sim.tick == 1920:
			check(-sim.state[2] - initial > 10.0 and f.electrical_state().pack_current_a > 30.0, "powered climb")
		if sim.tick % 240 == 0:
			var pack := f.electrical_state()
			print("CLIMB ", sim.tick, " ", -sim.state[2] - initial, " ", f.air_data(sim.state).V, " ", pack.rpm, " ", pack.soc, " ", pack.pack_current_a)
	print("Stop tick ", stopped, " max bank ", rad_to_deg(worst_bank), " min/max TAS ", low, " ", high)
	check(sim.tick == 4320 and sim.fault_reason.is_empty() and stopped > 1920, "coast to stop")
	check(low > 9.0 and high < 15.0 and absf(f.air_data(sim.state).V - 12.0) < 1, "speed recovery")
	check(-sim.state[2] > initial and worst_bank < deg_to_rad(25), "bounded climb")
	f.reset()


## A common speed and density separate airframe drag from each aircraft's normal start.
func _fleet() -> void:
	for name: String in ["jensen_ugly_stik_60", "stik_electric_6s", "extra_300_electric",
			"turbo_lumber_evolution", "glider/glider_trainer", "glider/minuet_e"]:
		var loaded := Data.load_file("res://data/aircraft/" + name + ".json")
		check(loaded.ok, name + str(loaded.errors))
		if not loaded.ok: continue
		var m: Dictionary = loaded.model
		var trim := Trim.solve("glide", 15.0, m, 9.80665, m.controls.throw_rad, RHO)
		if trim.ok:
			print("FLEET ", name, " ", m.mass_kg, " ", -15 * sin(trim.gamma), " ", -1 / tan(trim.gamma))
		else:
			print("FLEET_NO_TRIM ", name, " ", trim.message)
		if Prop.is_electric(m.propulsion):
			var point := Prop.steady_operating_point(1.0, 0.0, m.propulsion, RHO)
			if point.ok:
				var e := Prop.electric_source_state(point.rpm, 1.0, m.propulsion)
				var loads := Prop.thrust_torque(M.v3(0, 0, 0), point.rpm, m.propulsion, RHO)
				check(e.ok, "static source " + name)
				if not e.ok: continue
				var current: float = e.get("pack_current_a", e.get("battery_current_a"))
				print("STATIC ", name, " ", point.rpm, " ", e.bus_voltage_v, " ", current,
					" ", current * e.bus_voltage_v, " ", loads[0], " ", m.propulsion.battery.kind)
			else:
				print("STATIC_UNAVAILABLE ", name, " ", point.message)
