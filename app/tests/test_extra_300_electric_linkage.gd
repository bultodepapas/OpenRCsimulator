# Extra EP production presentation: achieved surfaces drive the owner's linkages.
extends SceneTree

const Builder := preload("res://render/airplane.gd")
const Importer := preload("res://aircraft/imported_model.gd")
const Geometry := preload("res://aircraft/extra_300_electric_geometry.gd")
const ID := "extra-300-electric"
const ROLES := ["aileron_left", "aileron_right", "elevator", "rudder"]
const SURFACE_MESH := {
	"aileron_left": "Film_Aleron_L", "aileron_right": "Film_Aleron_R",
	"elevator": "Film_Elevador_L", "rudder": "Film_Timon",
}
var checks := 0
var failures := 0


func check(label: String, condition: bool, detail := "") -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL ", label, " ", detail)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var source_samples := var_to_bytes(Geometry.DATA.linkage)
	var a: Dictionary = Builder.build(ID)
	var b: Dictionary = Builder.build(ID)
	check("two production models build", not a.is_empty() and not b.is_empty())
	if a.is_empty() or b.is_empty():
		if not a.is_empty(): a.root.free()
		if not b.is_empty(): b.root.free()
		quit(1)
		return
	check("linkage nodes bound once on each instance", a.has("extra_300_electric_linkage") and b.has("extra_300_electric_linkage"))
	if a.has("extra_300_electric_linkage") and b.has("extra_300_electric_linkage"):
		for role: String in ROLES:
			_check_role(a, b, role)
			_check_interpolation(a, role)
	check("binding and posing preserve the shared source samples", var_to_bytes(Geometry.DATA.linkage) == source_samples)
	_check_rotor(a)
	a.root.free()
	b.root.free()
	print("EXTRA_EP_LINKAGE %d checks %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _rotations(role: String, degrees: float) -> Dictionary:
	var result := {
		"aileron_left": {"x": 0.0, "y": 0.0}, "aileron_right": {"x": 0.0, "y": 0.0},
		"elevator": {"x": 0.0, "y": 0.0}, "rudder": {"x": 0.0, "y": 0.0},
	}
	if role == "rudder":
		result[role].y = deg_to_rad(degrees)
	else:
		result[role].x = -deg_to_rad(degrees)
	return result


func _check_role(a: Dictionary, b: Dictionary, role: String) -> void:
	var root: Node3D = a.root
	var mesh := root.find_child(SURFACE_MESH[role], true, false) as MeshInstance3D
	check(role + " surface exists", mesh != null and mesh.mesh != null)
	if mesh == null or mesh.mesh == null: return
	var witness := _aftmost_vertex(root, mesh)
	var neutral: Vector3 = Importer.relative(root, mesh) * witness
	var nodes: Array = Geometry.DATA.linkage.tracks[role].nodes
	var targets: Array[Node3D] = []
	var rests: Array[Transform3D] = []
	var other: Array[Node3D] = []
	var other_rests: Array[Transform3D] = []
	for node_name: String in nodes:
		var node := root.find_child(node_name, true, false) as Node3D
		var other_node := (b.root as Node3D).find_child(node_name, true, false) as Node3D
		check(role + " component exists " + node_name, node != null and other_node != null)
		if node == null or other_node == null: return
		targets.append(node)
		rests.append(node.transform)
		other.append(other_node)
		other_rests.append(other_node.transform)
	var limit := 30.0 if role.begins_with("aileron") else 35.0
	var samples: Array = Geometry.DATA.linkage.tracks[role].samples
	for sign: float in [-1.0, 1.0]:
		Builder.apply_surfaces(a, _rotations(role, sign * limit))
		var poses: Array = samples[0].poses if sign < 0.0 else samples[-1].poses
		var movement: Vector3 = Importer.relative(root, mesh) * witness - neutral
		var directional := movement.x if role == "rudder" else movement.y
		check(role + " trailing edge follows requested direction " + str(sign), directional * sign > 0.001, str(movement))
		for i in targets.size():
			var pose: Dictionary = poses[i]
			var node: Node3D = targets[i]
			check(role + " component moves " + nodes[i] + " " + str(sign), not node.transform.is_equal_approx(rests[i]))
			check(role + " independent instance remains at rest " + nodes[i], other[i].transform == other_rests[i])
			if pose.has("translation"):
				check(role + " source position " + nodes[i], node.position.distance_to(_v(pose.translation)) < 0.00001)
			if pose.has("rotation"):
				var expected := _q(pose.rotation)
				check(role + " source orientation " + nodes[i], absf(node.quaternion.normalized().dot(expected)) > 0.99999)
			if pose.has("scale"):
				check(role + " source scale " + nodes[i], node.scale.distance_to(_v(pose.scale)) < 0.00001)
		var current: Array[Transform3D] = []
		for node: Node3D in targets: current.append(node.transform)
		Builder.apply_surfaces(a, _rotations(role, sign * limit))
		for i in targets.size():
			check(role + " unchanged input is stable " + nodes[i], targets[i].transform == current[i])
		Builder.apply_surfaces(a, _rotations(role, 0.0))
		for i in targets.size():
			check(role + " exact neutral restored " + nodes[i], targets[i].transform == rests[i])


## Check all delivered keys and their midpoints from the raw source, independently
## of the runtime's predecoded samples. Keep the unchanged-input cache exercised.
func _check_interpolation(model: Dictionary, role: String) -> void:
	var definition: Dictionary = Geometry.DATA.linkage.tracks[role]
	var names: Array = definition.nodes
	var samples: Array = definition.samples
	var targets: Array[Node3D] = []
	var rests: Array[Transform3D] = []
	for node_name: String in names:
		var node := (model.root as Node3D).find_child(node_name, true, false) as Node3D
		targets.append(node)
		rests.append(node.transform)
	for index in samples.size() - 1:
		var a: Dictionary = samples[index]
		var b: Dictionary = samples[index + 1]
		for fraction: float in [0.0, 0.5, 1.0]:
			var degrees := lerpf(float(a.angle_deg), float(b.angle_deg), fraction)
			Builder.apply_surfaces(model, _rotations(role, degrees))
			for i in targets.size():
				var expected := _source_pose(rests[i], a.poses[i], b.poses[i], fraction)
				# Neutral uses the delivered rest transform, rather than a sampled
				# approximation. Otherwise allow only float32 boundary roundoff.
				if absf(degrees) < 0.00001: expected = rests[i]
				check(role + " source interpolation " + str(index) + ":" + str(fraction) + " " + names[i],
					targets[i].transform.is_equal_approx(expected))
			var posed: Array[Transform3D] = []
			for node: Node3D in targets: posed.append(node.transform)
			Builder.apply_surfaces(model, _rotations(role, degrees))
			for i in targets.size():
				check(role + " repeated sampled pose is exact", targets[i].transform == posed[i])
	Builder.apply_surfaces(model, _rotations(role, 0.0))
	for i in targets.size():
		check(role + " sampled sweep restores exact rest", targets[i].transform == rests[i])


func _source_pose(rest: Transform3D, a: Dictionary, b: Dictionary, fraction: float) -> Transform3D:
	var position := rest.origin
	var rotation := rest.basis.get_rotation_quaternion()
	var scale := rest.basis.get_scale()
	if a.has("translation"): position = _v(a.translation).lerp(_v(b.translation), fraction)
	if a.has("rotation"): rotation = _q(a.rotation).slerp(_q(b.rotation), fraction).normalized()
	if a.has("scale"): scale = _v(a.scale).lerp(_v(b.scale), fraction)
	return Transform3D(Basis(rotation).scaled_local(scale), position)


func _aftmost_vertex(root: Node3D, mesh: MeshInstance3D) -> Vector3:
	var xf: Transform3D = Importer.relative(root, mesh)
	var point := Vector3.ZERO
	var farthest := -INF
	for surface in mesh.mesh.get_surface_count():
		for v: Vector3 in mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			var z := (xf * v).z
			if z > farthest:
				farthest = z
				point = v
	return point


func _check_rotor(model: Dictionary) -> void:
	var root: Node3D = model.root
	var prop: Node3D = model.propeller
	var blade := root.find_child("Helice_9x6E", true, false) as MeshInstance3D
	check("delivered blade exists", blade != null and blade.mesh != null)
	if blade == null or blade.mesh == null: return
	var frame: Transform3D = Importer.relative(root, prop)
	var axis := frame.basis.z.normalized()
	var origin := frame.origin
	var blade_xf: Transform3D = Importer.relative(root, blade)
	var selected := Vector3.ZERO
	var radius := 0.0
	for surface in blade.mesh.get_surface_count():
		for vertex: Vector3 in blade.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			var arm: Vector3 = blade_xf * vertex - origin
			var r := (arm - axis * arm.dot(axis)).length()
			if r > radius:
				radius = r
				selected = vertex
	check("propeller axis points toward nose", axis.dot(Vector3.FORWARD) > 0.99999, str(axis))
	check("blade has delivered nine-inch diameter", absf(radius - 0.1143) < 0.001, str(radius))
	var before: Vector3 = blade_xf * selected
	var spin_sign := float(model.get("propeller_spin_sign", 1.0))
	prop.rotation.z = 0.2 * spin_sign
	var after: Vector3 = Importer.relative(root, blade) * selected
	var after_origin: Vector3 = Importer.relative(root, prop).origin
	check("positive production spin is CCW viewed from nose", (after - before).dot(axis.cross(before - origin)) > 0.0)
	check("shaft turns in place without orbiting", origin.distance_to(after_origin) < 0.000001)
	prop.rotation.z = 0.0


func _v(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


func _q(values: Array) -> Quaternion:
	return Quaternion(float(values[0]), float(values[1]), float(values[2]), float(values[3])).normalized()
