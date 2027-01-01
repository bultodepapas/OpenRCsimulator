extends SceneTree
## F1: GroundGearMotion re-poses a retraction rig only when the extension or rig changes, restoring the few nodes it
## rewrites afterwards. Every rig, wheel and compression node must match calling Retraction.apply every frame through
## spin, steering, ground compression, retraction travel and gear cycles, including the Corsair's quarter-turned
## retracted wheels, and must not drift over a long constant-extension stretch. The restored nodes go through the same
## setters with the same values as Retraction.apply, so every pose must be bit-identical.

const Session := preload("res://sim/flight_session.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")
const GroundGear := preload("res://render/ground_gear.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const GroundStart := preload("res://physics/ground_start.gd")
const Surfaces := preload("res://physics/control_surfaces.gd")
const RB := preload("res://physics/rigid_body.gd")
const M := preload("res://physics/math3d.gd")

const TOLERANCE := 0.0 # bit-identical: same setters, same values
const CASES := [
	["sebart-avanti-s-a200-p100rx", "res://data/aircraft/sebart_avanti_s_a200.json"],
	["f4u-corsair-250", "res://data/aircraft/f4u_corsair_250.json"],
]

class HookFlight extends "res://main.gd":
	var calls := 0
	var floor_y := 0.0
	var slope := 0.0
	var shadow_wheel := Vector3.ZERO

	func _update_aircraft_shadow(_pose: Dictionary, _snapshot: bool) -> void:
		shadow_wheel = _airplane.gear.left.global_position

	func _ground_height(x: float, z: float) -> float:
		calls += 1
		return floor_y + slope * (x - z)


var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for case: Array in CASES:
		await _case(str(case[0]), str(case[1]))
	for case: Array in CASES + [
			["p51d-mustang-120", "res://data/aircraft/p51d_mustang_120.json"],
			["guaro3d-twin-porter", "res://data/aircraft/guaro3d_twin_porter.json"],
			["mega-stick", "res://data/aircraft/mega_stick.json"],
			["mega-stick-aft-sweep", "res://data/aircraft/mega_stick_aft_sweep.json"]]:
		await _steering(case[0], case[1])
	print("ground gear pose cache: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _flight_gear(id: String, model: Dictionary, session: Node) -> Node:
	var flight := HookFlight.new()
	flight.session = session
	flight._airplane = model
	var motion := flight._attach_ground_gear(false)
	if session.gear_is_retractable():
		var index: int = session.gear_aux_index()
		var saved: PackedFloat64Array = session.sim.aux.duplicate()
		var positions := PackedVector3Array()
		var current := not motion.is_processing()
		for extension: float in [0.0, 0.5, 1.0]:
			session.sim.aux[index] = extension
			var before: Dictionary = session.sim.checkpoint()
			flight._render_pose({"pos": Vector3.ZERO, "basis": Basis.IDENTITY}, session.surfaces(), 0.0, true)
			positions.append(flight.shadow_wheel)
			motion.present_at(Engine.get_physics_interpolation_fraction())
			current = current and flight.shadow_wheel.is_equal_approx(model.gear.left.global_position) \
					and session.sim.checkpoint() == before
		_check(id + " shadow samples current retracts before the child process",
			current and positions[0].distance_to(positions[2]) > 0.01, str(positions))
		session.sim.aux = saved
		model.root.transform = Transform3D.IDENTITY
	else:
		_check(id + " fixed gear keeps child processing", motion.is_processing())
	flight.free()
	return motion


func _steering(id: String, path: String) -> void:
	var session := Session.new()
	session.setup(path, id)
	root.add_child(session)
	session.input_enabled = false
	var field: Dictionary = FieldLoader.load_from().field
	var spot := GroundStart.threshold(field)
	_check(id + " field setup", spot.ok and session.set_field(field))
	var model: Dictionary = AirplaneBuilder.build(id)
	root.add_child(model.root)
	var observer := _flight_gear(id, model, session)
	var pivot: Node3D = model.gear.steering
	var contacts: Array = session.aircraft.model.landing_gear.contacts
	var contact: Dictionary = contacts.filter(func(c: Dictionary) -> bool: return c.max_steering != 0.0).front()
	var wheel: Node3D = model.gear[GroundGear._key(contact.name)]
	var servo := session.AUX_SERVO + 2
	observer.present_at(1.0)
	var airborne: Dictionary = session.sim.checkpoint()
	var resting := pivot.transform
	var axle := wheel.global_transform
	var rest_fork := Basis.IDENTITY
	var rest_rudder := Basis.IDENTITY
	if id.begins_with("mega-stick"):
		var fork := (model.root as Node3D).find_child("mesh_tailwheel_fork", true, false) as MeshInstance3D
		rest_fork = fork.global_basis
		rest_rudder = (model.hinges.rudder.node as Node3D).global_basis
	for turn: float in [-0.45, 0.45]:
		_check(id + " runway start", session.reset_on_runway(spot.north, spot.east, spot.heading))
		session.sim.aux[servo] = turn
		observer.present_at(1.0)
		_check(id + " downlocked steering", is_equal_approx(pivot.rotation.y, -turn * contact.max_steering))
		if session.gear_is_retractable():
			var index := session.gear_aux_index()
			session.sim.aux[index] = 0.75
			session.sim.aux[index + 1] = 0.0
			observer.present_at(1.0)
			_check(id + " centers before stow", is_zero_approx(pivot.rotation.y))
			session.sim.aux[index] = 1.0
			session.sim.aux[index + 1] = 1.0
			observer.present_at(1.0)
		if id.begins_with("mega-stick"):
			# The wire runs up into the rudder, so both turn about one line, the same way.
			AirplaneBuilder.apply_surfaces(model, Surfaces.hinge_rotations_from_surfaces(session.surface_angles_deg()))
			var rudder: Node3D = model.hinges.rudder.node
			var fork := (model.root as Node3D).find_child("mesh_tailwheel_fork", true, false) as MeshInstance3D
			var up := pivot.global_basis.y.normalized()
			var gap := pivot.global_position - rudder.global_position
			_check(id + " steers on the rudder hinge line", (gap - up * gap.dot(up)).length() < 0.0005
				and absf(rudder.global_basis.x.normalized().dot(up)) > 0.9999)
			var turned := up.dot(rest_fork.z.cross(fork.global_basis.z))
			var swing := up.dot(rest_rudder.z.cross(rudder.global_basis.z))
			_check(id + " fork and rudder turn together", absf(turned) > 0.1 and turned * swing > 0.0,
				"%.4f %.4f" % [turned, swing])
		if turn < 0.0:
			_check(id + " airborne seek", session.sim.restore_checkpoint(airborne))
		else:
			session.reset()
		var before: Dictionary = session.sim.checkpoint()
		observer.present_at(1.0)
		_check(id + " previous turn cannot change airborne pivot or axle",
			pivot.transform.is_equal_approx(resting) and wheel.global_transform.is_equal_approx(axle))
		_check(id + " presentation preserves the simulation", session.sim.checkpoint() == before)
	model.root.queue_free()
	session.queue_free()
	await process_frame


func _tailhook(model: Dictionary) -> void:
	var flight := HookFlight.new()
	flight._airplane = model
	var part: Dictionary = model.mechanisms.tailhook.parts[0]
	var hook: Node3D = part.members[0].node
	var placement: Transform3D = model.root.transform
	var exact := true
	var sampled := 0
	var direct := 0
	for frame in 120:
		model.root.position = Vector3(21.0 + frame * 0.002, 0.0, 17.0)
		flight.floor_y = part.ground_point.y - 0.15
		flight.slope = 0.01 if frame % 2 else -0.01
		var request := 1.0 if frame % 3 else 0.8
		flight.calls = 0
		var reference := AirplaneBuilder.ground_limited_fraction(model, "tailhook", request, flight._ground_height)
		direct += flight.calls
		AirplaneBuilder.apply_mechanisms(model, {"tailhook": reference})
		var transform_bytes := var_to_bytes(hook.transform)
		flight.calls = 0
		var candidate := flight._ground_limited_tailhook(request)
		sampled += flight.calls
		AirplaneBuilder.apply_mechanisms(model, {"tailhook": candidate})
		exact = exact and reference == candidate and transform_bytes == var_to_bytes(hook.transform)
	_check("Corsair tailhook matches every direct solve and pose", exact)
	_check("Corsair repeated terrain points are sampled once per solve", sampled < direct, "%d / %d" % [sampled, direct])
	for height in [NAN, -30.0, 30.0]:
		flight.floor_y = height
		flight.calls = 0
		var fraction := flight._ground_limited_tailhook(1.0)
		_check("Corsair new surface sampled without a pose change", flight.calls > 0
			and fraction == (0.0 if height > 0.0 else 1.0))
	model.root.transform = placement
	AirplaneBuilder.apply_mechanisms(model, {"tailhook": 0.0})
	flight.free()


func _case(id: String, path: String) -> void:
	var session := Session.new()
	session.setup(path)
	root.add_child(session)
	session.input_enabled = false
	_check(id + " is retractable", session.gear_is_retractable())
	var cached: Dictionary = AirplaneBuilder.build(id)
	var reference: Dictionary = AirplaneBuilder.build(id)
	root.add_child(cached.root)
	root.add_child(reference.root)
	if id == "f4u-corsair-250":
		_tailhook(cached)
	var cached_observer: Node = GroundGear.attach(cached, session)
	var reference_observer: Node = GroundGear.attach(reference, session)
	_check(id + " has a sampled retraction rig", not cached.get("gear_retraction", {}).is_empty())
	var index: int = session.gear_aux_index()
	var extensions := [1.0, 1.0, 1.0, 0.75, 0.75, 0.4, 0.4, 0.4, 0.0, 0.0, 0.0, 0.0, 0.3, 1.0, 1.0]
	var heights := [0.18, 0.2, 0.25, 0.3, 200.0, 200.0, 200.0, 200.0, 200.0, 200.0, 200.0, 200.0, 200.0, 0.2, 0.19]
	var exact := true
	var skipped := 0
	for frame: int in extensions.size():
		session.sim.state = RB.make_state(M.v3(0, 0, -float(heights[frame])), M.v3(0, 0, 0), M.q_identity(), M.v3(0, 0, 0))
		session.sim.previous = session.sim.state.duplicate()
		session.sim.aux[index] = float(extensions[frame])
		session.sim.aux[index + 1] = 1.0 if float(extensions[frame]) >= 0.5 else 0.0
		session.sim.aux[session.AUX_SERVO + 2] = sin(float(frame) * 0.7)
		for observer: Node in [cached_observer, reference_observer]:
			for key: Variant in observer._angles.keys():
				observer._angles[key] = float(frame) * 0.37 + 0.1
		var before_apply: float = cached_observer._applied_extension
		cached_observer._process(1.0 / 60.0)
		reference_observer._applied_extension = NAN # forces Retraction.apply every frame: the original behaviour
		reference_observer._process(1.0 / 60.0)
		if before_apply == float(extensions[frame]):
			skipped += 1
		exact = exact and _largest_difference(cached, reference) <= TOLERANCE
	_check(id + " frames without a new pose skip Retraction.apply", skipped >= 9, str(skipped))
	_check(id + " every rig, wheel and compression node matches per-frame posing", exact)
	# A long constant stretch with spinning wheels and moving steering: the restored pose must not drift.
	var worst := 0.0
	for extension: float in [0.0, 1.0]:
		for frame: int in 600:
			session.sim.aux[index] = extension
			session.sim.aux[index + 1] = extension
			session.sim.aux[session.AUX_SERVO + 2] = sin(float(frame) * 0.05)
			for observer: Node in [cached_observer, reference_observer]:
				for key: Variant in observer._angles.keys():
					observer._angles[key] = fmod(float(frame) * 0.61, TAU)
			cached_observer._process(1.0 / 240.0)
			reference_observer._applied_extension = NAN
			reference_observer._process(1.0 / 240.0)
		worst = maxf(worst, _largest_difference(cached, reference))
	_check(id + " no drift after 600 frames at each end of travel", worst <= TOLERANCE, str(worst))
	var replaced: Dictionary = cached.gear_retraction.duplicate()
	cached.gear_retraction = replaced
	cached_observer._process(1.0 / 60.0)
	_check(id + " a replaced rig is posed again", is_same(cached_observer._applied_rig, replaced))
	cached.root.queue_free()
	reference.root.queue_free()
	session.queue_free()
	await process_frame


func _largest_difference(a: Dictionary, b: Dictionary) -> float:
	var pairs: Array = []
	var rig_a: Dictionary = a.gear_retraction
	var rig_b: Dictionary = b.gear_retraction
	for name: Variant in rig_a.nodes.keys():
		pairs.append([(rig_a.nodes[name] as Node3D).transform, (rig_b.nodes[name] as Node3D).transform])
	for key: Variant in a.get("gear", {}).keys():
		pairs.append([(a.gear[key] as Node3D).transform, (b.gear[key] as Node3D).transform])
	for role: Variant in rig_a.compression.keys():
		pairs.append([(rig_a.compression[role] as Node3D).transform, (rig_b.compression[role] as Node3D).transform])
		pairs.append([rig_a.rest[role], rig_b.rest[role]])
	var worst := 0.0
	for pair: Array in pairs:
		var x: Transform3D = pair[0]
		var y: Transform3D = pair[1]
		for column: int in 3:
			worst = maxf(worst, (x.basis[column] - y.basis[column]).abs().max_axis_index() * 0.0 + (x.basis[column] - y.basis[column]).length())
		worst = maxf(worst, (x.origin - y.origin).length())
	return worst


func _check(label: String, ok: bool, detail: String = "") -> void:
	_checks += 1
	print(("ok   " if ok else "FAIL ") + label + ("  " + detail if not detail.is_empty() else ""))
	if not ok:
		_failures += 1
