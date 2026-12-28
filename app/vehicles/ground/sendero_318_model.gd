## Sendero Rev B. The GLB's neutral pivots are in metres in chassis space.
## Only the rendered axles are rigid. Never write art constraints back to the four contacts.
extends RefCounted

const Lamps := preload("res://vehicles/ground/ground_lamps.gd")
const Frames := preload("res://render/frames.gd")
const VehiclePaint := preload("res://render/vehicle_paint.gd")
const SCENE := "res://assets/vehicles/sendero-318/sendero_318.glb"
const CORNERS := ["FL", "FR", "RL", "RR"]
const TRACK := 0.212
const LOCK := 0.3665191429188092


static func build(skin := "") -> Dictionary:
	var packed := load(SCENE) as PackedScene
	if packed == null:
		return {"ok": false, "error": "Sendero chassis unavailable"}
	var root := packed.instantiate() as Node3D
	var nodes := {}
	var rest := {}
	for child in root.get_children():
		if child is MeshInstance3D and child.mesh != null:
			nodes[str(child.name)] = child
			rest[str(child.name)] = child.position
	var required := ["Frame", "Bumper_F", "Bumper_R", "Spur", "Horn", "DragLink", "TieRod", "Panhard",
		"FL_Knuckle", "FR_Knuckle", "FR_Upper", "RL_Upper", "RR_Upper"]
	for axle in ["F", "R"]:
		for part in ["_Axle", "_Shaft", "_Pinion"]:
			required.append(axle + part)
	for corner in CORNERS:
		for part in ["_WheelMesh", "_Damper", "_Spring", "_Piston", "_Lower"]:
			required.append(corner + part)
	for binding in required:
		if not nodes.has(binding):
			root.free()
			return {"ok": false, "error": "Missing Sendero assembly " + binding}
	var shell_path := VehiclePaint.body_scene("sendero-318", skin)
	var body: MeshInstance3D
	if not shell_path.is_empty():
		var packed_body := load(shell_path) as PackedScene
		var shell := packed_body.instantiate() if packed_body != null else null
		if shell != null:
			body = shell.get_node_or_null("Body") as MeshInstance3D
		if body == null or body.mesh == null:
			if shell != null: shell.free()
			root.free()
			return {"ok": false, "error": "Missing Sendero Body"}
		root.add_child(shell)
		nodes.Body = body
	var paint := VehiclePaint.apply(root, "sendero-318", skin)
	if not paint.ok:
		root.free()
		return {"ok": false, "error": paint.error}
	var pods := _bumper_lamps(nodes.Bumper_F, nodes.Bumper_R)
	if body != null:
		# The clip-on lights share this rig's switching circuit with its permanent pods.
		var lenses := {"Cumbre_Light_Head": pods.head, "Cumbre_Light_Tail": pods.tail,
			"Cumbre_Light_Backup": pods.backup}
		for i in body.mesh.get_surface_count():
			var insert := body.mesh.surface_get_material(i) as StandardMaterial3D
			if insert != null and lenses.has(insert.resource_name):
				var lens: StandardMaterial3D = lenses[insert.resource_name]
				lens.albedo_color = insert.albedo_color
				body.set_surface_override_material(i, lens)
	return {"ok": true, "root": root, "nodes": nodes, "rest": rest,
		"bumper_lamps": pods,
		"skin": paint.get("skin", ""), "travel_outside_art": false}


## Clamp the pods to the bumper tops, outside the front hoop. The lenses
## share materials within this chassis only, including in the parked preview.
static func _bumper_lamps(front: MeshInstance3D, rear: MeshInstance3D) -> Dictionary:
	var housing := StandardMaterial3D.new()
	housing.albedo_color = Color(0.12, 0.13, 0.15)
	housing.roughness = 0.42
	var head := _lens(Color(1.0, 0.94, 0.82))
	var tail := _lens(Lamps.STOP_RED)
	var backup := _lens(Color(0.91, 0.94, 1.0))
	var box := BoxMesh.new()
	var optic := SphereMesh.new()
	optic.radial_segments = 16
	optic.rings = 6
	var f := Vector3(0, front.get_aabb().end.y + 0.006, -0.006)
	var r := Vector3(0, rear.get_aabb().end.y + 0.005, 0.006)
	for side: float in [-1.0, 1.0]:
		var x := Vector3.RIGHT * side
		_pod(front, box, housing, f + x * 0.036 + Vector3.BACK * 0.006, Vector3(0.014, 0.012, 0.012))
		_pod(front, optic, head, f + x * 0.036, Vector3(0.010, 0.010, 0.003))
		_pod(rear, box, housing, r + x * 0.038 + Vector3.FORWARD * 0.005, Vector3(0.022, 0.010, 0.010))
		_pod(rear, box, tail, r + x * 0.041, Vector3(0.013, 0.007, 0.002))
		_pod(rear, box, backup, r + x * 0.031, Vector3(0.005, 0.007, 0.002))
	return {"head": head, "tail": tail, "backup": backup,
		"front": front.transform * f, "rear": rear.transform * r}


static func _lens(tint: Color) -> StandardMaterial3D:
	var lens := StandardMaterial3D.new()
	lens.albedo_color = tint.darkened(0.65)
	lens.emission_enabled = true
	lens.emission = tint
	lens.emission_energy_multiplier = 0.0
	lens.roughness = 0.2
	return lens


static func _pod(bumper: MeshInstance3D, mesh: Mesh, material: Material, center: Vector3, size_m: Vector3) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = center
	part.scale = size_m
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bumper.add_child(part)


static func draw(visual: Dictionary, state: PackedFloat64Array, cg_height_m: float) -> bool:
	if state.size() != 31 or not visual.get("ok", false) or not is_finite(cg_height_m):
		return false
	for value in state:
		if not is_finite(value):
			return false
	var rotation := Frames.quat_to_render(state.slice(6, 10))
	var position := Frames.ned_to_render([state[0], state[1], state[2]])
	visual.root.transform = Frames.root_transform(rotation, position, Vector3.UP * cg_height_m)
	visual.travel_outside_art = absf(state[29]) > LOCK + 0.0001
	# Visual reduction only. Use the average wheel phase, including reverse.
	var phase := (state[25] + state[26] + state[27] + state[28]) * 0.25
	visual.nodes.Spur.basis = Basis(Vector3.BACK, fmod(phase * 8.0, TAU))
	_axle(visual, state, 0, "F", -1.0)
	_axle(visual, state, 2, "R", 1.0)
	return true


static func _axle(visual: Dictionary, state: PackedFloat64Array, index: int, end: String, sign_z: float) -> void:
	var n: Dictionary = visual.nodes
	var rest: Dictionary = visual.rest
	var center: Vector3 = rest[end + "_Axle"]
	var left := clampf(state[13 + index], -0.010, 0.026)
	var right := clampf(state[14 + index], -0.010, 0.026)
	if left != state[13 + index] or right != state[14 + index]:
		visual.travel_outside_art = true
	var roll := Basis(Vector3.BACK, asin((right - left) / TRACK))
	var axle := Transform3D(roll, center + Vector3.UP * (left + right) * 0.5)
	n[end + "_Axle"].transform = axle
	# Map any neutral chassis point on the axle into its posed position.
	var motion := axle.translated_local(-center)
	var steer := Basis(Vector3.UP, clampf(-state[29], -LOCK, LOCK))
	for i in range(index, index + 2):
		var c: String = CORNERS[i]
		var side := -1.0 if i % 2 == 0 else 1.0
		var hub := motion
		if index == 0:
			var pivot: Vector3 = rest[c + "_Knuckle"]
			var knuckle := Transform3D(roll * steer, motion * pivot)
			n[c + "_Knuckle"].transform = knuckle
			hub = knuckle.translated_local(-pivot)
		var wheel := c + "_WheelMesh"
		n[wheel].transform = hub * Transform3D(Basis(Vector3.RIGHT, -fmod(state[25 + i], TAU)), rest[wheel])
		var lower := center + Vector3(side * 0.0405, 0.001, -sign_z * 0.022)
		_link(n[c + "_Lower"], rest[c + "_Lower"], lower, motion * lower)
		if c != "FL":
			var upper := center + Vector3(side * 0.010, 0.021, -sign_z * 0.011)
			_link(n[c + "_Upper"], rest[c + "_Upper"], upper, motion * upper)
		_shock(n, rest, c, motion)
	var shaft := end + "_Shaft"
	var pinion := end + "_Pinion"
	var fixed: Vector3 = rest[shaft]
	var moving: Vector3 = motion * rest[pinion]
	var direction := (moving - fixed).normalized()
	var aim := Basis(Quaternion((rest[pinion] - fixed).normalized(), direction))
	var spin := fmod((state[25 + index] + state[26 + index]) * 0.5 * 3.0, TAU)
	var drive := Basis(direction, spin * sign_z) * aim
	n[shaft].transform = Transform3D(drive, fixed)
	n[pinion].transform = Transform3D(drive, moving)
	if index == 0:
		var panhard := center + Vector3(0.069, 0.021, -0.012)
		_link(n.Panhard, rest.Panhard, panhard, motion * panhard)
		_steering(n, rest, motion, steer)


## Aim along the line between the two pins. Correct length only along that axis.
static func _span(before: Vector3, after: Vector3) -> Basis:
	var axis := before.normalized()
	var scale_axis := axis.outer(axis) * (after.length() / before.length() - 1.0)
	scale_axis.x.x += 1.0
	scale_axis.y.y += 1.0
	scale_axis.z.z += 1.0
	return Basis(Quaternion(axis, after.normalized())) * scale_axis


static func _link(node: Node3D, anchor: Vector3, old_pin: Vector3, pin: Vector3) -> void:
	node.transform = Transform3D(_span(old_pin - anchor, pin - anchor), anchor)


static func _shock(n: Dictionary, rest: Dictionary, c: String, motion: Transform3D) -> void:
	var top: Vector3 = rest[c + "_Damper"]
	var lower: Vector3 = rest[c + "_Piston"]
	var pin: Vector3 = motion * lower
	var before := lower - top
	var after := pin - top
	var aim := Basis(Quaternion(before.normalized(), after.normalized()))
	n[c + "_Damper"].transform = Transform3D(aim, top)
	n[c + "_Piston"].transform = Transform3D(aim, pin)
	# Seats are 48.3 mm from the top eye and 13.3 mm from the lower eye.
	var spring := _span(before.normalized() * (before.length() - 0.0616),
		after.normalized() * (after.length() - 0.0616))
	n[c + "_Spring"].transform = Transform3D(spring, top + after.normalized() * 0.0483)


static func _steering(n: Dictionary, rest: Dictionary, motion: Transform3D, steer: Basis) -> void:
	var left := Vector3(0.005, 0.014, -0.021)
	var right := Vector3(-0.005, 0.014, -0.021)
	var a: Vector3 = motion * (rest.FL_Knuckle + steer * left)
	var b: Vector3 = motion * (rest.FR_Knuckle + steer * right)
	var bar := _span(Vector3.RIGHT * 0.162, b - a)
	n.TieRod.transform = Transform3D(bar, a - bar * Vector3(-0.081, 0.014, -0.021))
	# Find the servo horn angle that preserves the drag link length under axle roll.
	right.y += 0.010
	var pin: Vector3 = motion * (rest.FR_Knuckle + steer * right)
	var before: Vector3 = rest.FR_Knuckle + right - rest.DragLink
	var arm: Vector3 = rest.DragLink - rest.Horn
	var horn := Basis.IDENTITY
	for step in 4:
		var lever := horn * arm
		var delta: Vector3 = pin - rest.Horn - lever
		var slope := 2.0 * delta.dot(Vector3.UP.cross(lever))
		if absf(slope) < 0.000001: break
		var angle := (delta.length_squared() - before.length_squared()) / slope
		horn = Basis(Vector3.UP, clampf(angle, -0.3, 0.3)) * horn
	n.Horn.transform = Transform3D(horn, rest.Horn)
	var joint: Vector3 = rest.Horn + horn * arm
	n.DragLink.transform = Transform3D(_span(before, pin - joint), joint)
