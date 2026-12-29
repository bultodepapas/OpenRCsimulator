## Visual counterparts of blender/controls.py. The importer has already applied
## the accepted surface angles. All linkage pivots share the neutral model frame.
extends RefCounted

const KEY := "impulso_xl_linkage"


static func bind(model: Dictionary) -> bool:
	if model.has(KEY): return true
	var frame := (model.root as Node3D).find_child("visual_frame", true, false) as Node3D
	if frame == null: return false
	var tracks := {}
	var data: Dictionary = model.data.linkage
	for role: String in ["aileron_left", "aileron_right", "elevator", "rudder"]:
		var servo := frame.get_node_or_null("servo_" + role) as Node3D
		var hinge: Dictionary = model.hinges[role]
		if servo == null or hinge.node.get_parent() != frame: return false
		var track := {servo = servo, hinge = hinge.node, inverse = hinge.rest.inverse(), last = Basis.IDENTITY}
		if role == "rudder":
			track.cables = []
			for key: String in data.guides:
				var eye := frame.get_node_or_null("rod_" + key) as Node3D
				var wire := frame.get_node_or_null("wire_" + key) as Node3D
				if eye == null or wire == null: return false
				var guide := _point(data.guides[key])
				var pivot: Vector3 = servo.position if key.begins_with("input") else hinge.node.position
				track.cables.append({eye = eye, wire = wire, guide = guide, rest = eye.position,
					pivot = pivot, span = guide - eye.position})
		else:
			var rod := frame.get_node_or_null("rod_" + role) as Node3D
			if rod == null: return false
			track.rod = rod
			track.arm = rod.position - servo.position
			track.horn = _point(data.horns[role]) - hinge.node.position
			track.span = _point(data.horns[role]) - rod.position
		tracks[role] = track
	model[KEY] = tracks
	return true


static func _point(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])


static func apply(model: Dictionary) -> void:
	var tracks: Dictionary = model[KEY]
	for role: String in tracks:
		var track: Dictionary = tracks[role]
		var hinge: Node3D = track.hinge
		if not is_instance_valid(hinge): continue
		var turn: Basis = hinge.basis * track.inverse
		if track.last == turn: continue
		track.last = turn
		if role == "rudder":
			track.servo.basis = turn
			for cable: Dictionary in track.cables:
				_pose_cable(cable, turn)
		else:
			_pose_rod(track, turn, role == "elevator")


static func _pose_rod(track: Dictionary, turn: Basis, elevator: bool) -> void:
	var servo: Node3D = track.servo
	var rod: Node3D = track.rod
	var hinge: Node3D = track.hinge
	var horn: Vector3 = hinge.position + turn * track.horn
	# The elevator's parallel arms turn together. On each wing, intersect the
	# servo arm circle with the sphere centred on the horn at fixed rod length.
	if elevator:
		servo.basis = turn
	else:
		var arm: Vector3 = track.arm
		var delta := horn - servo.position
		var span: Vector3 = track.span
		var offset := (delta.length_squared() + arm.length_squared() - span.length_squared()) / (2.0 * arm.x)
		var angle := acos(clampf(offset / Vector2(delta.x, delta.z).length(), -1.0, 1.0))
		angle -= atan2(delta.z, delta.x)
		servo.basis = Basis(Vector3.UP, angle) if turn != Basis.IDENTITY else Basis.IDENTITY
	var start: Vector3 = servo.position + servo.basis * track.arm
	var span: Vector3 = track.span
	rod.transform = Transform3D(_align(span, horn - start), start)


## These spans stay on the same side of the guide. Preserve small rotations
## near neutral where Quaternion(from, to) treats the directions as identical.
static func _align(rest: Vector3, current: Vector3) -> Basis:
	var axis := rest.cross(current)
	var w := rest.length() * current.length() + rest.dot(current)
	return Basis(Quaternion(axis.x, axis.y, axis.z, w).normalized())


static func _pose_cable(cable: Dictionary, turn: Basis) -> void:
	# Keep the swaged eye rigid. Only the free wire changes length along Z.
	var span: Vector3 = cable.span
	var start: Vector3 = cable.pivot + turn * (cable.rest - cable.pivot)
	var current: Vector3 = cable.guide - start
	var basis := _align(span, current)
	cable.eye.transform = Transform3D(basis, start)
	cable.wire.transform = Transform3D(basis.scaled_local(Vector3(1, 1, current.length() / span.length())), start)
