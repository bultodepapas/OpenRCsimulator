# HELI-20. Fixed-step arrivals on the Club rotor pad. Engineering regression
# bounds for the estimated skids, not measured drop limits for a real aircraft.
extends SceneTree

const Session := preload("res://sim/helicopter_flight_session.gd")
const Field := preload("res://data/field_loader.gd")
const Data := preload("res://physics/rotorcraft_data.gd")
const Skids := preload("res://physics/rotorcraft/skid_contact.gd")
const M := preload("res://physics/math3d.gd")
var checks := 0
var failures := 0


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for name: String in ["xcell_60_research", "hx700_electric_3d_experimental"]:
		var aircraft := Data.load_file("res://data/aircraft/" + name + ".json")
		check(name + " loads for a skid component test", aircraft.ok)
		if aircraft.ok:
			check_contact(aircraft.skids, name)
	var field: Dictionary = Field.load_from().field
	landing(field, 0.25)
	landing(field, 2.0)
	landing(field, 5.0)
	landing(field, 1.5, true)
	print("HELI-20 landing: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check_contact(cfg: Dictionary, name: String) -> void:
	var body := PackedFloat64Array([0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	var passive := true
	for x: float in [0.0, 1.0e-10, 0.002, 0.01, 0.03]:
		body[2] = x - cfg.points_body_frd_m[2]
		var spring: float = cfg.spring_n_m * x
		for v: float in [-2.0, -0.05, 0.0, 0.05, 2.0, 5.0]:
			body[5] = v
			var result := Skids.evaluate(body, cfg, PackedFloat64Array(), true)
			var force: float = result.normal_forces_n[0]
			# Contact power + rate of stored elastic energy must be nonpositive.
			passive = passive and force >= 0.0 and force <= 3.0 * spring + 1.0e-9 \
				and (spring - force) * v <= 1.0e-9 and result.loaded == (force > 0.0)
			if v == 0.0:
				passive = passive and absf(force - spring) < 1.0e-9
	check(name + " no first-touch impulse, no adhesion, passive damping and unchanged static stiffness", passive)


func landing(field: Dictionary, sink: float, powered := false) -> void:
	var s := Session.new()
	s.physics_enabled = false
	s.input_enabled = false
	root.add_child(s)
	var ready := s.setup() and s.set_field(field) and s.set_start_choice("airborne" if powered else "ground") and s.reset()
	check("landing session ready", ready)
	if not ready:
		s.free()
		return
	check("both starts keep the four friction pairs", s.sim.continuous.size() == 14)
	var q := M.q_from_euler(0.0, 0.0, deg_to_rad(4.0) if powered else 0.0)
	var low := 0.0
	var points: PackedFloat64Array = s.aircraft.skids.points_body_frd_m
	for i: int in range(0, 12, 3):
		low = maxf(low, M.q_rotate(q, points.slice(i, i + 3))[2])
	var v := M.q_rotate(M.quat(q[0], -q[1], -q[2], -q[3]), M.v3(0, 0, sink))
	s.sim.state = PackedFloat64Array([6, 0, -low - 0.002, v[0], v[1], v[2], q[0], q[1], q[2], q[3], 0, 0, 0])
	if powered:
		check_yaw_support(s, points[2])
		s.commands.throttle = 0.3
		s.sim.inputs[3] = 0.3
	var peak := 0.0
	var up := 0.0
	var clearance := 0.0
	var first_points := 0
	var strained := false
	var accepted := true
	for i: int in 120:
		var tick: int = s.sim.tick
		s.sim.step()
		accepted = accepted and s.sim.tick == tick + 1
		if not accepted or not s.crash.is_empty():
			break
		var body: PackedFloat64Array = s.sim.state
		var memory: PackedFloat64Array = s.sim.continuous.slice(6)
		var contact := Skids.evaluate(body, s.aircraft.skids, s.ground_surfaces, true, memory)
		if first_points == 0 and contact.loaded:
			first_points = contact.contact_count
		if contact.loaded:
			for strain: float in memory:
				strained = strained or absf(strain) > 1.0e-9
		peak = maxf(peak, contact.max_depth_m)
		up = maxf(up, -M.q_rotate(body.slice(6, 10), body.slice(3, 6))[2])
		if first_points > 0 and not powered:
			clearance = maxf(clearance, -body[2] - low)
	check("no rejected integration step", accepted)
	if sink == 5.0:
		check("severe arrival hits the airframe before unchecked spring travel", s.crash.get("reason", "") == "tail fin ground strike")
	else:
		check("skids support the aircraft again", s.is_flyable() and s.crash.is_empty() and absf(s.sim.state[5]) < 0.01)
		check("correct first support", first_points == (2 if powered else 4))
		if powered:
			check("airborne arrival stores skid strain while the rotor turns", strained and s.sim.continuous[0] > 100.0)
		elif sink == 2.0:
			check("hard arrival compresses, rebounds and dissipates energy", peak > 0.018 and peak < 0.022 \
				and up > 0.5 and up < 0.7 and clearance > 0.003 and clearance < 0.008)
		else:
			check("gentle set-down stays on the pad", peak < 0.005 and clearance == 0.0)
	s.free()


func check_yaw_support(s: Node, skid_z: float) -> void:
	var pose := PackedFloat64Array([6, 0, 0.001 - skid_z, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0])
	var controls: PackedFloat64Array = s.sim.continuous.duplicate()
	controls[4] = 0.01
	var loaded: Dictionary = s._stage(pose, controls, 0.0)
	pose[5] = -1.0
	var rebounding: Dictionary = s._stage(pose, controls, 0.0)
	check("airborne start freezes yaw integration only under positive normal force",
		not loaded.is_empty() and not rebounding.is_empty() and loaded.derivative[5] == 0.0
		and absf(rebounding.derivative[5]) > 0.0)
