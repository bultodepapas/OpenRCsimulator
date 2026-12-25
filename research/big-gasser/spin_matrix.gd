# Forced spins of the UIUC 35 % Extra 260 (Ragheb and Selig, AIAA 2013-2806, table 6), flown by the Big Gasser with the
# study's own surface angles, engine idling. The study's speeds and rates are scaled to this wing loading and span:
# V ~ sqrt(W/S), rate ~ V/b. Another airframe: a comparison, not an acceptance band.
#   godot --headless --path app --audio-driver Dummy --script "$PWD/research/big-gasser/spin_matrix.gd" \
#     -- [--data=<absolute JSON>] [--cases=neutral,pro,crossed,high] [--sides=1,-1] [--hold=10] [--label=name]
#     [--elevator=20,30]   these elevator angles instead of the study's
#     [--aileron_at=3]   seconds before the ailerons go in
#     [--engine=cut]     engine cut at the start; some runs stop when the coasting propeller comes to rest (BG-14 note)
#     [--set=aero.surfaces.x=0.25,...]   overrides one scalar quantity each, for trials
# Prints one row per spin: means over the last 4 s of the hold.
extends SceneTree

const FlightSession := preload("res://sim/flight_session.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const RB := preload("res://physics/rigid_body.gd")
const P := preload("../flight-test/pilot.gd")

const G := 9.80665
const RHO := 1.225
const DATA := "res://data/aircraft/big_gasser_123.json"
const START_ALTITUDE := 900.0
const WINDOW := 4.0
const STUDY := {mass = 17.01, area = 1.31182, span = 2.667}
# rudder, elevator, aileron [deg, aileron positive with the spin]; measured |p|, |r| [deg/s], pitch [deg], sink [m/s]
const CASES := {
	neutral = {rudder = 29.0, elevator = 14.0, aileron = 0.0, p = 236.0, r = 156.0, pitch = -56.6, sink = 15.8},
	pro = {rudder = 29.0, elevator = 14.0, aileron = 22.0, p = 369.0, r = 104.0, pitch = -59.2, sink = 25.0},
	crossed = {rudder = 29.0, elevator = 14.0, aileron = -22.0, p = 187.0, r = 174.0, pitch = -46.4, sink = 14.0},
	high = {rudder = 40.0, elevator = 46.0, aileron = 0.0, p = 158.0, r = 124.0, pitch = -51.0, sink = 15.3},
}


func _initialize() -> void:
	var options := {data = DATA, cases = "neutral,pro,crossed,high", sides = "1", hold = "10", label = "", set = "", elevator = "", aileron_at = "0.25", engine = "idle"}
	for arg: String in OS.get_cmdline_user_args():
		var key := arg.trim_prefix("--").get_slice("=", 0)
		if not options.has(key) or not "=" in arg:
			printerr("unknown argument: ", arg)
			quit(2)
			return
		options[key] = arg.substr(arg.find("=") + 1)
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(options.data))
	for change in str(options.set).split(",", false):
		var node: Variant = raw
		for part in change.get_slice("=", 0).split("."):
			node = node[part]
		node.value = float(change.get_slice("=", 1))
	print("| Data | Spin | α (°) | \\|β\\| (°) | V (m/s) | \\|p\\| (°/s) | \\|r\\| (°/s) | θ (°) | Sink (m/s) | Turns in 6 s |")
	print("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
	for name in str(options.cases).split(",", false):
		for side in str(options.sides).split(",", false):
			for elevator in str(options.elevator if options.elevator else CASES[name].elevator).split(","):
				if not _fly(raw.duplicate(true), name, signf(float(side)), float(options.hold), str(options.label), float(elevator), float(options.aileron_at),
						options.engine == "cut"):
					quit(1)
					return
	quit(0)


func _fly(raw: Dictionary, name: String, side: float, hold: float, label: String, elevator: float, aileron_at: float,
		cut: bool) -> bool:
	var case: Dictionary = CASES[name]
	raw.controls.max_throw.rudder.value = case.rudder
	raw.controls.max_throw.elevator.value = elevator
	if case.aileron != 0.0:
		raw.controls.max_throw.aileron.value = absf(case.aileron)
	var path := "user://spin_matrix_%d.json" % OS.get_process_id()
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(raw, "", false, true))
	file.close()
	var session: Node = FlightSession.new()
	session.setup(path)
	root.add_child(session)
	session.input_enabled = false
	session.crash_auto_restart = false
	var field: Dictionary = FieldLoader.load_from(FieldLoader.DEFAULT_PATH)
	if not session.aircraft.get("ok", false) or not session.start.get("ok", false) or not session.set_field(field.get("field", field)):
		printerr("session setup failed: ", session.aircraft.get("errors", ""))
		return false
	var model: Dictionary = session.aircraft.model
	var mass: float = model.mass_kg
	var loading := mass / float(model.reference.S)
	var vs := sqrt(2.0 * loading * G / (RHO * float(model.envelope.CL_max)))
	session.start_choice = FlightSession.START_AIRBORNE
	var speed := 1.2 * vs
	var trim: Dictionary = session.trim_at(speed, "level")
	while not trim.ok and speed < 2.0 * vs:
		speed *= 1.05
		trim = session.trim_at(speed, "level")
	session.set_start_altitude(START_ALTITUDE)
	session.reset()
	if not trim.ok or not session.is_flyable():
		printerr("start failed: ", trim.get("message", ""), session.start_error)
		return false
	if label.is_empty():
		label = str(model.id) if model.has("id") else "data"
	if cut:
		session.engine_running = false
	var sim: Node = session.sim
	var dt: float = sim.dt()
	var rows := []
	var turned := 0.0
	for k in roundi((hold + 0.25) / dt):
		var s: PackedFloat64Array = sim.state
		var t := k * dt
		var up := P.up_body(s)
		var yaw_rate := -(s[RB.RATE] * up[0] + s[RB.RATE + 1] * up[1] + s[RB.RATE + 2] * up[2])
		if t <= 6.25:
			turned += yaw_rate * dt
		if k % 12 == 0:
			rows.append([t, P.altitude(s), P.speed(s), rad_to_deg(P.alpha(s)), rad_to_deg(P.beta(s)), rad_to_deg(s[RB.RATE]),
				rad_to_deg(s[RB.RATE + 2]), rad_to_deg(P.euler(s)[1])])
		var on := t >= 0.25
		session.commands = {roll = side * signf(case.aileron) if t >= aileron_at else 0.0, pitch = 1.0 if on else 0.0, yaw = side if on else 0.0,
			throttle = 0.0}
		sim.inputs = session._inputs()
		session._physics_process(dt)
		if not session.crash.is_empty() or not sim.fault_reason.is_empty():
			var probe: Dictionary = session._coupled_response(sim.state, sim.continuous, sim.time(), {}, true, {}, false)
			probe.erase("air")
			printerr("stopped: at ", t, " s, ", sim.fault_reason, session.crash, "; continuous ", sim.continuous, "; ", str(probe).left(600))
			break
		sim.step()
	if rows.size() < 40 or rows[-1][0] < hold: # stopped early: no steady window
		return false
	var last := rows.filter(func(r: Array) -> bool: return r[0] >= hold + 0.25 - WINDOW)
	var mean := func(i: int) -> float:
		return last.reduce(func(a: float, r: Array) -> float: return a + r[i], 0.0) / last.size()
	print("| %s | %s %s, elevator %.0f | %.1f | %.1f | %.1f | %.0f | %.0f | %.0f | %.1f | %.2f |" % [label, name, "right" if side > 0.0 else "left", elevator,
		mean.call(3), absf(mean.call(4)), mean.call(2), absf(mean.call(5)), absf(mean.call(6)), mean.call(7),
		(last[0][1] - last[-1][1]) / (last[-1][0] - last[0][0]), absf(turned) / TAU])
	var v_scale := sqrt(loading / (STUDY.mass / STUDY.area))
	var rate_scale: float = v_scale * STUDY.span / float(model.reference.b)
	print("| measured, scaled | %s | | | | %.0f | %.0f | %.0f | %.1f | |" % [name, case.p * rate_scale, case.r * rate_scale, case.pitch,
		case.sink * v_scale])
	if name == "neutral" and side > 0.0:
		var j: PackedFloat64Array = model.inertia
		var norm: float = mass * pow(float(model.reference.b), 2.0)
		print("# inertia / (m b^2): %.4f %.4f %.4f, study 0.0126 0.0402 0.0501" % [j[0] / norm, j[1] / norm, j[2] / norm])
	session.free()
	return true
