extends RefCounted
## GTP-04: source-derived RC rig; the flight data separately owns the aggregate drive.
const Geometry := preload("res://aircraft/guaro3d_twin_porter_geometry.gd")
const Scene := preload("res://assets/aircraft/guaro3d-twin-porter/guaro3d-twin-porter.glb")
const SynchronizedPropeller := preload("res://aircraft/synchronized_propeller.gd")
const D: Dictionary = Geometry.DATA


static func build() -> Dictionary:
	var root := Scene.instantiate() as Node3D
	if root == null:
		return {}
	root.name = "airplane"
	root.scene_file_path = ""
	var frame := root.find_child("visual_frame", true, false) as Node3D
	if frame == null:
		root.free()
		return {}
	var hinges := {}
	var gear := {}
	for key: String in D.articulations:
		var record: Dictionary = D.articulations[key]
		var matches := root.find_children(key, "Node3D", true, false)
		if matches.size() != 1:
			root.free()
			return {}
		var node := matches[0] as Node3D
		if node.get_parent() != frame or node.position.distance_to(_vector(record.rest_translation)) > 0.00002:
			root.free()
			return {}
		if record.has("axis"):
			var role := key.trim_suffix("_hinge")
			hinges[role] = {node = node, axis = _vector(record.axis).normalized(), rest = node.basis,
				range_deg = record.range_deg, app_sign = float(record.app_sign), positive = record.positive}
	for side: String in ["left", "right", "tail", "steering"]:
		var key := "wheel_" + side + "_axle" if side in ["left", "right"] else "tailwheel_axle" if side == "tail" else "tailwheel_steering"
		var node := root.find_child(key, true, false) as Node3D
		if node != null:
			gear[side] = node
	var steering := Node3D.new()
	steering.name = "tailwheel_steering"
	steering.position = gear.tail.position
	frame.add_child(steering)
	for node: Node in [gear.tail] + gear.tail.find_children("*", "", true, false):
		node.owner = null
	gear.tail.reparent(steering, false)
	gear.tail.position = Vector3.ZERO
	gear.steering = steering
	var rotors: Array[Node3D] = []
	for side: String in ["left", "right"]:
		var record: Dictionary = D.articulations["propeller_"+side+"_spin"]
		var source := root.find_child(record.node, true, false) as Node3D
		var axis := _vector(record.shaft_axis).normalized()
		var x := Vector3.UP.cross(axis).normalized()
		var orientation := Basis(x, axis.cross(x), axis)
		var mount := Node3D.new()
		mount.name = "propeller_mount_" + side
		mount.transform = Transform3D(orientation, source.position)
		frame.add_child(mount)
		var spin: Node3D = SynchronizedPropeller.new() if side == "left" else Node3D.new()
		spin.name = "propeller" if side == "left" else "propeller_secondary"
		mount.add_child(spin)
		for node: Node in [source] + source.find_children("*", "", true, false):
			node.owner = null
		source.reparent(spin, false)
		source.transform = Transform3D(orientation.inverse(), Vector3.ZERO)
		rotors.append(spin)
	var primary: Node3D = rotors[0]
	var paths: Array[NodePath] = [primary.get_path_to(rotors[1])]
	primary.follower_paths = paths
	primary.sync_followers()
	root.set_meta("visual_revision", D.revision)
	root.set_meta("asset_sha256", D.inputs.glb_sha256)
	root.set_meta("aircraft_id", D.catalog_id)
	root.set_meta("author", "Luis Fernando Corado Granadillo (guaro3d)")
	return {root = root, propeller = primary, visual_propellers = rotors, hinges = hinges, gear = gear,
		has_propeller = true, aircraft_id = D.catalog_id, data = D}


static func apply_surfaces(model: Dictionary, degrees: Dictionary) -> void:
	for role: String in degrees:
		if not model.hinges.has(role):
			continue
		var hinge: Dictionary = model.hinges[role]
		var angle := float(degrees[role]) * float(hinge.app_sign)
		hinge.node.basis = hinge.rest if angle == 0.0 else Basis(hinge.axis, deg_to_rad(angle)) * hinge.rest


static func _vector(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))
