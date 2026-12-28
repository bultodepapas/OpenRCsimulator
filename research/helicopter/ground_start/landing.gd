# HELI-20. Drop the same aircraft over the default pad. The powered cases retain
# the rotor, wake and controller initialized in hover, then reduce the collective.
extends SceneTree
const Session := preload("res://sim/helicopter_flight_session.gd")
const Field := preload("res://data/field_loader.gd")
const Skids := preload("res://physics/rotorcraft/skid_contact.gd")
const M := preload("res://physics/math3d.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var field: Dictionary = Field.load_from(Field.DEFAULT_PATH).field
	var model := "xcell_60_research"
	for hz: int in [240, 480, 960]:
		Engine.physics_ticks_per_second = hz
		for sink: float in [0.25, 1.0, 2.0, 3.0, 5.0]:
			drop(field, model, hz, sink)
		drop(field, model, hz, 1.5, 4.0)
		drop(field, model, hz, 1.5, 0.0, true)
		drop(field, model, hz, 1.5, 4.0, true)
		if hz == 240:
			for i: int in 10:
				drop(field, model, hz, 2.0, 0.0, false, 0.1 * i / hz)
	quit(1 if failed else 0)

func drop(field: Dictionary, model: String, hz: int, sink: float, bank := 0.0, powered := false, delay := -1.0) -> void:
	var s := Session.new()
	s.physics_enabled = false
	s.input_enabled = false
	root.add_child(s)
	if s.setup("res://data/aircraft/" + model + ".json") and s.set_field(field) and s.set_start_choice("airborne" if powered else "ground") and s.reset():
		measure(s, model, hz, sink, bank, powered, delay)
	else:
		print("FAIL setup ", model, " ", s.start_error)
		failed = true
	s.free()

func measure(s: Node, model: String, hz: int, sink: float, bank: float, powered: bool, delay: float) -> void:
	var body: PackedFloat64Array
	var q := M.q_from_euler(0.0, 0.0, deg_to_rad(bank))
	var points: PackedFloat64Array = s.aircraft.skids.points_body_frd_m
	var low := 0.0
	for i: int in range(0, 12, 3):
		low = maxf(low, M.q_rotate(q, points.slice(i, i + 3))[2])
	# Sweep time to first touch at fixed nominal impact speed in free fall.
	var gap: float = 0.002 if delay < 0.0 else delay * (sink - 0.5 * s.sim.gravity * delay)
	var speed: float = sink if delay < 0.0 else sink - s.sim.gravity * delay
	var v := M.q_rotate(M.quat(q[0], -q[1], -q[2], -q[3]), M.v3(0, 0, speed))
	body = PackedFloat64Array([6.0, 0.0, -low-gap, v[0], v[1], v[2], q[0], q[1], q[2], q[3], 0, 0, 0])
	s.sim.state = body
	if powered:
		s.commands.throttle = 0.3
		s.sim.inputs[3] = s.commands.throttle
	var peak := 0.0
	var depth := 0.0
	var rise := 0.0
	var clearance := 0.0
	var flap := 0.0
	var touches := 0
	var was_loaded := false
	var first := 0
	# Optional curves at the playable cadence. Each sample holds time (s),
	# lowest skid height (m), CG up speed (m/s) and total normal reaction (N).
	var samples: Array = []
	var trace := hz == 240 and delay < 0.0 and "--samples" in OS.get_cmdline_user_args()
	if trace: samples.append([0.0, gap, -speed, 0.0])
	for i: int in int(hz * 0.5):
		var before: int = s.sim.tick
		s.sim.step()
		if s.sim.tick != before + 1 or (not s.is_flyable() and s.crash.is_empty()):
			print("FAIL step ", model, " ", s.pause_reason)
			failed = true
			return
		body = s.sim.state
		var contact := Skids.evaluate(body, s.aircraft.skids, s.ground_surfaces, true, s.sim.continuous.slice(6))
		var force := 0.0
		for n: float in contact.normal_forces_n:
			force += n
		if force > 0.0 and not was_loaded:
			if touches == 0:
				first = contact.contact_count
			touches += 1
		was_loaded = force > 0.0
		peak = maxf(peak, force)
		depth = maxf(depth, contact.max_depth_m)
		flap = maxf(flap, maxf(absf(s.sim.continuous[1]), absf(s.sim.continuous[2])))
		if touches > 0 or trace:
			var up := -M.q_rotate(body.slice(6, 10), body.slice(3, 6))[2]
			var height := INF
			for j: int in range(0, 12, 3):
				height = minf(height, -body[2] - M.q_rotate(body.slice(6, 10), points.slice(j, j + 3))[2])
			if touches > 0:
				rise = maxf(rise, up)
				clearance = maxf(clearance, height)
			if trace: samples.append([s.sim.time(), height, up, force])
		if not s.crash.is_empty():
			break
	var result := {model=model, hz=hz, sink=sink, bank=bank, powered=powered,
		delay=delay, backend=s.stage_backend_identity(), load_n=peak, mm=1000.0*depth, up_m_s=rise,
		clearance_mm=1000.0*clearance, first_points=first, touches=touches, flap_rad=flap,
		omega=s.sim.continuous[0], final_vz=body[5], impact=s.crash.get("reason", "")}
	if trace: result.samples = samples
	print("DROP ", JSON.stringify(result, "", true, true))
