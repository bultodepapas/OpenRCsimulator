## GTP-04: stock Twin Porter render bindings, synchronized rotors, blur and shadow regression.
## This checks software presentation behavior; it does not validate physical flight or target hardware.
extends SceneTree

const Airplane := preload("res://render/airplane.gd")
const Blur := preload("res://render/propeller_blur.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Projected := preload("res://render/projected_shadow.gd")
const Surfaces := preload("res://physics/control_surfaces.gd")

const ID := "guaro3d-twin-porter"
const TRAVEL := {aileron_left = 25.0, aileron_right = 25.0, elevator = 30.0, rudder = 30.0}
var checks := 0
var failures := 0


class FakeSession extends Node:
	var sim := {aux = PackedFloat64Array([0.0])}


func _check(label: String, passed: bool, detail := "") -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL GTP model: %s %s" % [label, detail])


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check("catalog admits the experimental airplane", Catalog.can_fly(ID)
		and Catalog.is_player_selectable(ID) and Catalog.entry(ID).get("status") == Catalog.EXPERIMENTAL
		and Catalog.visual_family(ID) == ID)
	var first: Dictionary = Airplane.build(ID)
	var second: Dictionary = Airplane.build(ID)
	_check("two stock builds succeed", not first.is_empty() and not second.is_empty())
	if first.is_empty() or second.is_empty():
		if first.get("root") is Node: first.root.free()
		if second.get("root") is Node: second.root.free()
		_finish()
		return
	_check("build identities and roots are independent", first.aircraft_id == ID and second.aircraft_id == ID
		and first.root != second.root and first.root.name == "airplane" and second.root.name == "airplane")
	root.add_child(first.root)
	root.add_child(second.root)
	_check_controls_and_gear(first, second)
	var rotors: Array = first.get("visual_propellers", [])
	var other_rotors: Array = second.get("visual_propellers", [])
	var valid_rotors := rotors.size() == 2 and other_rotors.size() == 2 and rotors[0] is Node3D and rotors[1] is Node3D \
			and other_rotors[0] is Node3D and other_rotors[1] is Node3D
	_check("both builds expose two rotor pivots", valid_rotors)
	if valid_rotors:
		_check_rotor_sync(first, second)
		await _check_blur_and_shadow(first)
	first.root.free()
	second.root.free()
	_finish()


func _check_controls_and_gear(first: Dictionary, second: Dictionary) -> void:
	var hinges: Dictionary = first.get("hinges", {})
	var other: Dictionary = second.get("hinges", {})
	var complete := true
	for role: String in TRAVEL:
		complete = complete and hinges.get(role) is Dictionary and other.get(role) is Dictionary
		if complete:
			complete = hinges[role].get("node") is Node3D and other[role].get("node") is Node3D
	_check("four control hinges are bound on both builds", complete)
	if complete:
		var witnesses := {}
		for role: String in TRAVEL:
			_check(role + " uses independent nodes", hinges[role].node != other[role].node)
			witnesses[role] = _surface_witness(first.root, hinges[role].node)
			_check(role + " hinge carries a trailing-edge mesh", not witnesses[role].is_empty())
		# The model contract defines positive deflection as trailing edge up, or right for the rudder.
		# The full-travel limits are the estimated GTP-04 interface, not measured servo limits.
		for sign: float in [-1.0, 1.0]:
			var angles := {}
			for role: String in TRAVEL:
				angles[role] = sign * float(TRAVEL[role])
			Airplane.apply_surfaces(first, Surfaces.hinge_rotations_from_surfaces(angles))
			for role: String in TRAVEL:
				var hinge: Dictionary = hinges[role]
				var node: Node3D = hinge.node
				var relative: Basis = node.basis * (hinge.rest as Basis).inverse()
				var aft: Vector3 = relative * Vector3.BACK
				var direction: float = aft.x if role == "rudder" else aft.y
				var degrees := rad_to_deg(Vector3.BACK.angle_to(aft))
				_check("%s %+.0f full travel moves trailing edge in the commanded direction" % [role, sign],
					direction * sign > 0.2 and absf(degrees - float(TRAVEL[role])) < 0.05,
					"direction=%f degrees=%f" % [direction, degrees])
				var witness: Dictionary = witnesses[role]
				if not witness.is_empty():
					var actual: Vector3 = Blur.relative(first.root, witness.mesh) * (witness.vertex as Vector3)
					var movement: Vector3 = actual - (witness.neutral as Vector3)
					var distance: float = movement.x if role == "rudder" else movement.y
					_check("%s %+.0f moves real surface geometry" % [role, sign], distance * sign > 0.0001,
						str(movement))
				_check(role + " does not move the other build", (other[role].node as Node3D).basis == other[role].rest)
		var neutral := {aileron_left = 0.0, aileron_right = 0.0, elevator = 0.0, rudder = 0.0}
		Airplane.apply_surfaces(first, Surfaces.hinge_rotations_from_surfaces(neutral))
		for role: String in TRAVEL:
			_check(role + " returns to its neutral rest", (hinges[role].node as Node3D).basis == hinges[role].rest)

	var gear: Dictionary = first.get("gear", {})
	var other_gear: Dictionary = second.get("gear", {})
	var gear_complete := true
	for role: String in ["left", "right", "tail", "steering"]:
		gear_complete = gear_complete and gear.get(role) is Node3D and other_gear.get(role) is Node3D
	_check("left, right, tail and steering gear nodes are bound", gear_complete)
	if not gear_complete:
		return
	_check("tailwheel is carried by its separate steering pivot", gear.tail != gear.steering
		and (gear.steering as Node).is_ancestor_of(gear.tail))
	Airplane.apply_gear(first, {left = 0.31, right = -0.42, tail = 0.57}, 0.24)
	_check("gear commands spin each wheel and steer the tailwheel",
		is_equal_approx((gear.left as Node3D).rotation.x, 0.31)
		and is_equal_approx((gear.right as Node3D).rotation.x, -0.42)
		and is_equal_approx((gear.tail as Node3D).rotation.x, 0.57)
		and is_equal_approx((gear.steering as Node3D).rotation.y, 0.24))
	var independent := true
	for role: String in ["left", "right", "tail", "steering"]:
		independent = independent and gear[role] != other_gear[role] \
			and (other_gear[role] as Node3D).rotation.is_equal_approx(Vector3.ZERO)
	_check("gear motion is isolated to the commanded build", independent)


## Choose a real mesh vertex furthest aft of the hinge in its neutral parent frame.
func _surface_witness(model: Node3D, hinge: Node3D) -> Dictionary:
	var result := {}
	var furthest := 0.0
	for item: Node in hinge.find_children("*", "MeshInstance3D", true, false):
		var mesh := item as MeshInstance3D
		if mesh.mesh == null:
			continue
		var to_hinge := Blur.relative(hinge, mesh)
		for surface in mesh.mesh.get_surface_count():
			var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for vertex: Vector3 in vertices:
				var aft := (hinge.basis * (to_hinge * vertex)).z
				if aft > furthest:
					furthest = aft
					result = {mesh = mesh, vertex = vertex, neutral = Blur.relative(model, mesh) * vertex}
	return result


func _check_rotor_sync(first: Dictionary, second: Dictionary) -> void:
	var rotors: Array = first.visual_propellers
	var other: Array = second.visual_propellers
	var primary := rotors[0] as Node3D
	var follower := rotors[1] as Node3D
	var other_primary := other[0] as Node3D
	var other_follower := other[1] as Node3D
	_check("primary propeller binding is the first of two independent pivots", primary != null and follower != null
		and primary == first.propeller and primary != follower and primary != other_primary and follower != other_follower)
	if primary == null or follower == null or other_primary == null or other_follower == null:
		return
	var first_center := Blur.relative(first.root, primary).origin
	var second_center := Blur.relative(first.root, follower).origin
	var left_axis := Blur.relative(first.root, primary).basis.z.normalized()
	var right_axis := Blur.relative(first.root, follower).basis.z.normalized()
	# Source geometry gives opposite outboard centers and slightly outward-canted, forward-facing shafts.
	_check("two outboard shafts retain their distinct centers and cant", first_center.x < -0.2 and second_center.x > 0.2
		and first_center.distance_to(second_center) > 0.4 and left_axis.x < -0.01 and right_axis.x > 0.01
		and left_axis.z < -0.9 and right_axis.z < -0.9)
	var other_first_transform := other_primary.transform
	var other_second_transform := other_follower.transform
	primary.rotation.z = 1.17
	_check("phase propagates to the follower", follower.basis.is_equal_approx(primary.basis))
	primary.scale = Vector3(1.13, 1.13, 1.0)
	_check("rotor scaling propagates without changing the phase", follower.basis.is_equal_approx(primary.basis)
		and follower.scale.is_equal_approx(primary.scale) and absf(primary.rotation.z - 1.17) < 0.0001)
	_check("phase and scale retain both shaft centers",
		Blur.relative(first.root, primary).origin.is_equal_approx(first_center)
		and Blur.relative(first.root, follower).origin.is_equal_approx(second_center))
	primary.visible = false
	_check("hiding the primary also hides the follower", not follower.visible)
	primary.visible = true
	_check("restoring the primary also restores the follower", follower.visible)
	_check("the second build is unaffected by rotor changes", other_primary.transform == other_first_transform
		and other_follower.transform == other_second_transform and other_primary.visible and other_follower.visible)


func _check_blur_and_shadow(airplane: Dictionary) -> void:
	var session := FakeSession.new()
	root.add_child(session)
	var holder := Node3D.new()
	root.add_child(holder)
	var bundle: Node3D = Blur.attach(airplane, session, holder)
	_check("one session-driven blur bundle attaches", bundle != null)
	if bundle == null:
		holder.free()
		session.free()
		return
	await process_frame
	var observers: Array = bundle._rotor_observers
	_check("each rotor has a manually driven child observer", bundle.is_processing() and observers.size() == 2)
	if observers.size() != 2:
		holder.free()
		session.free()
		return
	for observer: Node3D in observers:
		_check("rotor observer cannot process independently of the bundle", not observer.is_processing())
	bundle.update(0.0)
	for observer: Node3D in observers:
		var sharp: bool = observer.rpm == 0.0 and observer.blur == 0.0 and not observer._disc.visible \
			and not observer._originals.is_empty()
		for original: MeshInstance3D in observer._originals:
			sharp = sharp and original.visible
		_check("stopped rotor shows its original blades", sharp)

	Projected.tag_articulation(airplane)
	var shape: Dictionary = Projected.collect(airplane.root)
	var entries: Array = Projected.mesh_entries(airplane.root)
	var parts: Array = shape.get("parts", [])
	var blade_nodes: Array = []
	for rotor: Node3D in airplane.visual_propellers:
		_check("each rotor is tagged for projected shadows", bool(rotor.get_meta(Projected.ROTOR_META, false)))
		var rotor_blades := 0
		var no_static_rotor := true
		for entry: Dictionary in entries:
			var mesh := entry.instance as MeshInstance3D
			if rotor.is_ancestor_of(mesh):
				var live: bool = entry.part == mesh and bool(mesh.get_meta(Projected.ARTICULATED_META, false)) \
					and bool(mesh.get_meta(Projected.ROTOR_META, false))
				no_static_rotor = no_static_rotor and live
				if live:
					rotor_blades += 1
					blade_nodes.append(mesh)
					var found := false
					for part: Dictionary in parts:
						found = found or (airplane.root as Node3D).get_node_or_null(part.path) == mesh
					no_static_rotor = no_static_rotor and found
		_check("rotor blades enter the shadow only as live parts", rotor_blades > 0 and no_static_rotor)
	_check("aircraft shadow collects geometry", not shape.is_empty() and not blade_nodes.is_empty())
	var shadow: Node = null
	if not shape.is_empty() and not blade_nodes.is_empty():
		shadow = Projected.new()
		holder.add_child(shadow)
		shadow.setup(airplane.root, shape, 64, Viewport.MSAA_DISABLED)
		shadow.refresh(0.0, Vector3.UP, 0.5, true)
		_check("stopped rotor shadow parts are visible", _blade_proxies_visible(shadow, blade_nodes, true))

	# Give the aircraft a nontrivial pose: the discs must follow their own shafts, not the bundle origin.
	airplane.root.transform = Transform3D(Basis.from_euler(Vector3(0.13, 0.4, -0.21)), Vector3(2.0, 3.0, -4.0))
	airplane.propeller.rotation.z = 2.1
	session.sim.aux[0] = 6000.0
	await process_frame
	await process_frame
	for i in 2:
		var observer: Node3D = observers[i]
		var rotor: Node3D = airplane.visual_propellers[i]
		var disc: MeshInstance3D = observer._disc
		var fast: bool = observer.rpm == 6000.0 and observer.blur == 1.0 and disc.visible \
			and disc.global_transform.is_equal_approx(rotor.global_transform) and disc.mesh.get_surface_count() > 0 \
			and float(observer.measured.inner_radius) < .5 * float(observer.measured.radius)
		for original: MeshInstance3D in observer._originals:
			fast = fast and not original.visible
		_check("6000 RPM shows a disc at its own rotor and hides its blades", fast)
	_check("the two discs retain separate centers", (observers[0]._disc as Node3D).global_position.distance_to(
		(observers[1]._disc as Node3D).global_position) > 0.4)
	if shadow != null:
		shadow.refresh(0.0, Vector3.UP, 0.5, true)
		_check("spinning blades leave no frozen projected-shadow parts", _blade_proxies_visible(shadow, blade_nodes, false))

	# Water aftermath disables processing on this same root before requesting a stopped presentation.
	bundle.set_process(false)
	session.sim.aux[0] = 0.0
	await process_frame
	await process_frame
	for observer: Node3D in observers:
		_check("pausing the bundle freezes both child observers", observer.rpm == 6000.0
			and observer.blur == 1.0 and observer._disc.visible and not observer.is_processing())
	bundle.update(0.0)
	for observer: Node3D in observers:
		var stopped: bool = observer.rpm == 0.0 and observer.blur == 0.0 and not observer._disc.visible
		for original: MeshInstance3D in observer._originals:
			stopped = stopped and original.visible
		_check("manual stop restores each rotor while processing is paused", stopped)
	if shadow != null:
		shadow.refresh(0.0, Vector3.UP, 0.5, true)
		_check("restored blades resume casting articulated shadows", _blade_proxies_visible(shadow, blade_nodes, true))
	holder.free()
	session.free()


func _blade_proxies_visible(shadow: Node, blades: Array, expected: bool) -> bool:
	var found := 0
	for part: Dictionary in shadow._parts:
		if blades.has(part.node):
			found += 1
			if (part.proxy as MeshInstance3D).visible != expected:
				return false
	return found == blades.size() and found > 0


func _finish() -> void:
	print("GTP_MODEL_%s: %d checks, %d failed" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(1 if failures else 0)
