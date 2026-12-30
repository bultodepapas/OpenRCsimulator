## Deterministic runway drops and the actual GLB's detachable assemblies.
extends SceneTree

const Builder := preload("res://render/airplane.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const Flight := preload("res://sim/flight_session.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Wreck := preload("res://render/crash/wreck.gd")
const ID := "impulso-xl"

var checks := 0
var failures := 0


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func check(label: String, ok: bool, detail: Variant = "") -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label, " ", detail)


func _run() -> void:
	_drops()
	await _breakup()
	print("Impulso XL crash %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _drops() -> void:
	var flight := Flight.new()
	flight.input_enabled = false
	flight.crash_auto_restart = false
	flight.soft_hull_contacts = true
	flight.setup(Catalog.data_for(ID, Catalog.default_battery_mode(ID)), ID)
	check("load stock airfield", flight.set_field(FieldLoader.load_from().field))
	flight.start_choice = Flight.START_RUNWAY
	flight.reset()
	check("runway launch with the stock pack", flight.is_flyable(), flight.pause_reason)
	if not flight.is_flyable():
		flight.free()
		return
	# Descend from clear of the field. The soft landing should settle without
	# hitting the disc or airframe. Hard drops must freeze on the struck part.
	for drop: Dictionary in [
		{height = 0.32, sink = 0.8, hit = ""},
		{height = 0.32, sink = 2.0, forward = 10.0, roll = deg_to_rad(-5.0), hit = ""},
		{height = 0.32, sink = 6.0, forward = 10.0, roll = deg_to_rad(-5.0), powered = true, hit = "gear_limit"},
		{height = 0.32, sink = 12.0, hit = "gear_limit"},
		{height = 0.32, sink = 5.0, forward = 10.0, hit = "gear_limit"},
		{height = 0.8, sink = 12.0, roll = -PI / 2, hit = "left_wing_tip"},
		{height = 0.8, sink = 12.0, roll = PI / 2, hit = "right_wing_tip"},
		{height = 0.52, sink = 25.0, pitch = -PI / 2, hit = "spinner"},
	]:
		# Use the airborne trim shaft speed for a powered approach. Runway resets start at rest.
		flight.start_choice = Flight.START_AIRBORNE if drop.get("powered", false) else Flight.START_RUNWAY
		flight.reset()
		if drop.get("powered", false):
			flight.sim.inputs[3] = 0.1
		var q := M.q_from_euler(0.0, drop.get("pitch", 0.0), drop.get("roll", 0.0))
		var v := M.q_rotate(M.q_conj(q), M.v3(drop.get("forward", 0.0), 0, drop.sink))
		flight.sim.state = RB.make_state(M.v3(0, 0, -drop.height), v, q, M.v3(0, 0, 0))
		flight.sim.previous = flight.sim.state.duplicate()
		for tick in 90:
			flight._physics_process(flight.sim.dt())
			if flight.sim.paused: break
			flight.sim.step()
		check("drop accepted ticks without a fault", flight.sim.tick > 0 and flight.sim.fault_reason.is_empty(),
			flight.sim.fault_reason)
		if drop.hit == "":
			check("wheels cushion a survivable touchdown", flight.sim.tick == 90 and flight.crash.is_empty()
				and flight.prop_strike.is_empty() and -flight.sim.state[RB.POS + 2] < 0.30, drop)
			continue
		check("terminal " + drop.hit, flight.sim.paused and not flight.crash.is_empty())
		if flight.crash.is_empty(): continue
		var hit: Variant = flight.crash.impact
		if drop.hit == "gear_limit":
			if drop.get("powered", false):
				check("spinning propeller and left wheel first", flight.electrical_state().rpm > 0.0
					and hit.component_name == "main_left", hit.description())
			check("main gear exceeds stroke", hit.trigger == "gear_limit" and hit.component_name.begins_with("main")
				and hit.compression_m > hit.travel_limit_m, hit.description())
		else:
			check("hull strike identifies " + drop.hit, hit.trigger == "hull_contact" and hit.point_index >= 0
				and flight.aircraft.model.crash_hull_components[hit.point_index] == drop.hit, hit.description())
	flight.reset()
	check("reset clears the frozen impact", flight.crash.is_empty() and flight.sim.tick == 0 and not flight.sim.paused)
	flight.free()


func _breakup() -> void:
	var model := Builder.build(ID)
	check("production model builds", not model.is_empty())
	if model.is_empty(): return
	var plane: Node3D = model.root
	root.add_child(plane)
	plane.position.y = 4.0 # Exclude wreck-floor clearance corrections from the pose comparison.
	var wreck := Wreck.new()
	root.add_child(wreck)
	await process_frame
	wreck.set_process(false)
	check("prepare real crash parts", plane.get_meta("premium_crash_parts", false) and wreck.prepare(plane))
	if wreck._groups.is_empty():
		wreck.free()
		plane.free()
		return
	var counts := {}
	for group: Dictionary in wreck._groups:
		counts[group.kind] = counts.get(group.kind, 0) + 1
	for kind: String in ["wing_left", "wing_right", "horizontal_tail", "vertical_tail", "engine", "canopy",
			"propeller", "elevator", "rudder", "aileron_left", "aileron_right", "gear", "wheel"]:
		var expected := 3 if kind == "wheel" else 2 if kind == "gear" else 1
		check(kind + " assembly count", counts.get(kind) == expected, counts)
	Builder.apply_surfaces(model, {"aileron_left": {"x": -0.3, "y": 0.0}, "aileron_right": {"x": 0.3, "y": 0.0},
		"elevator": {"x": -0.2, "y": 0.0}, "rudder": {"x": 0.0, "y": 0.25}})
	Builder.apply_gear(model, {"left": 0.4, "right": -0.6, "tail": 0.7}, 0.18)
	model.propeller.rotation.z = 0.82
	var pose := plane.global_transform
	wreck.start(pose, Vector3.DOWN * 5, Vector3.ZERO, {"class": 2, "component": "wheel",
		"contact_point_world": pose * Vector3(-0.218, -0.287, 0.263)})
	for group: Dictionary in wreck._groups:
		if group.kind == "wheel":
			check("wheel strike releases only the left main", group.detached == (group.center.x < -0.1))
	wreck.reset()
	wreck.start(pose, Vector3.DOWN * 10, Vector3.ZERO, {"class": 3, "component": "left_wing_tip"})
	for group: Dictionary in wreck._groups:
		if group.kind == "aileron_left":
			check("left aileron rides with struck wing", group.get("carried", false))
		if group.kind in ["wing_left", "wing_right"]:
			check("only struck panel releases", group.detached == (group.kind == "wing_left"))
	wreck.reset()
	var pairs := {}
	for node: Node3D in plane.find_children("*", "MeshInstance3D", true, false):
		pairs[node] = wreck._twin.get_node(plane.get_path_to(node))
	wreck.start(pose, Vector3.DOWN * 25, Vector3.ZERO, {"class": 4, "component": "airframe"})
	wreck._process(1.0)
	for group: Dictionary in wreck._groups.slice(1):
		check("destructive impact releases " + group.kind, group.activated)
	for node: Node3D in pairs:
		check("impact preserves " + str(node.name), node.global_transform.is_equal_approx(pairs[node].global_transform))
	wreck.reset()
	wreck.free()
	plane.free()
