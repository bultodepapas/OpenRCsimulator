## Render boundary for the authorized, immutable MT8 author rig.
extends RefCounted

const Rig = preload("res://vehicles/ground/mt8_rig.gd")
const Frames = preload("res://render/frames.gd")
const VehiclePaint = preload("res://render/vehicle_paint.gd")
const SCENE := "res://assets/vehicles/mt8-bisonte/MT8_Bisonte.glb"
const CORNERS := ["FL", "FR", "RL", "RR"]

## `skin` is a stock paint id from data/vehicle_paints.json ("" or unknown = the delivered orange).
static func build(skin := "") -> Dictionary:
	var packed := load(SCENE) as PackedScene
	if packed == null:
		return {"ok": false, "error": "Bisonte visual resource is unavailable"}
	var imported := packed.instantiate() as Node3D
	var nodes := {}
	var error := _collect(imported, nodes)
	for required in ["MT8_Root", "Body", "Collision"]:
		if not nodes.has(required):
			error = "Missing MT8 binding: " + required
	for corner in CORNERS:
		for part in ["Suspension", "Spin", "WheelMesh", "ArmLower", "ArmUpper", "DriveshaftIn", "DriveshaftOut", "ShockA_Body", "ShockA_Spring", "ShockA_Shaft", "ShockB_Body", "ShockB_Spring", "ShockB_Shaft"]:
			if not nodes.has(corner + "_" + part):
				error = "Missing MT8 binding: " + corner + "_" + part
		if corner in ["FL", "FR"]:
			for part in ["Steer", "Horn", "HornEye", "TieEye", "TieRod"]:
				if not nodes.has(corner + "_" + part):
					error = "Missing MT8 binding: " + corner + "_" + part
	if not error.is_empty():
		imported.free()
		return {"ok": false, "error": error}
	var rig: Node3D = Rig.new()
	rig.name = "BisonteMT8"
	rig.add_child(imported)
	rig.set("root_path", rig.get_path_to(nodes.MT8_Root))
	nodes.Collision.visible = false
	var shell_path := VehiclePaint.body_scene("mt8-bisonte", skin)
	if not shell_path.is_empty():
		var shell_scene := load(shell_path) as PackedScene
		var shell := shell_scene.instantiate() if shell_scene != null else null
		var body := shell.get_node_or_null("Body") as MeshInstance3D if shell != null else null
		if body == null or body.mesh == null:
			if shell != null: shell.free()
			rig.free()
			return {"ok": false, "error": "Missing MT8 replacement Body"}
		nodes.Body.mesh = body.mesh
		shell.free()
	var paint: Dictionary = VehiclePaint.apply(rig, "mt8-bisonte", skin)
	if not paint.ok:
		rig.free()
		return {"ok": false, "error": paint.error}
	var shafts := {}
	for corner in CORNERS:
		shafts[corner] = [nodes[corner + "_DriveshaftIn"], nodes[corner + "_DriveshaftOut"]]
	var links := []
	for corner in ["FL", "FR"]:
		var suspension: Node3D = nodes[corner + "_Suspension"]
		var steer: Node3D = nodes[corner + "_Steer"]
		var eye: Vector3 = nodes[corner + "_TieEye"].position
		var horn: Node3D = nodes[corner + "_Horn"]
		var pin: Vector3 = nodes[corner + "_HornEye"].position
		var outer := suspension.transform * (steer.transform * eye)
		links.append({"suspension": suspension, "steer": steer, "eye": eye, "horn": horn,
			"rod": nodes[corner + "_TieRod"], "side": Rig.side_of(corner), "radius": pin.z,
			"length_squared": outer.distance_squared_to(horn.transform * pin)})
	return {"ok": true, "error": "", "root": rig, "nodes": nodes, "shafts": shafts, "links": links, "travel_outside_art": false,
		"skin": str(paint.get("skin", ""))}

static func _collect(node: Node, nodes: Dictionary) -> String:
	if node is CollisionObject3D or node is CollisionShape3D or node is AnimationPlayer:
		return "Art must not own simulation: " + str(node.name)
	if node is Node3D:
		if nodes.has(str(node.name)):
			return "Duplicate MT8 binding: " + str(node.name)
		nodes[str(node.name)] = node
	for child in node.get_children():
		var error := _collect(child, nodes)
		if not error.is_empty():
			return error
	return ""

## State is read-only. Compliant physical stops can exceed the authored art envelope;
## only the drawn linkage is saturated, with an explicit diagnostic flag.
static func draw(visual: Dictionary, state: PackedFloat64Array, cg_height_m: float) -> bool:
	if state.size() != 31 or not visual.get("ok", false) or not is_finite(cg_height_m):
		return false
	for value in state:
		if not is_finite(value):
			return false
	var rotation := Frames.quat_to_render(state.slice(6, 10))
	var position := Frames.ned_to_render([state[0], state[1], state[2]])
	visual.root.transform = Frames.root_transform(rotation, position, Vector3(0, cg_height_m, 0))
	var travel := {}
	var spin := {}
	visual.travel_outside_art = absf(state[29]) > Rig.STEER_MAX + 0.000001
	for i in 4:
		travel[CORNERS[i]] = clampf(state[13 + i], -Rig.TRAVEL_DROOP, Rig.TRAVEL_BUMP)
		spin[CORNERS[i]] = -fmod(state[25 + i], TAU)
		visual.travel_outside_art = visual.travel_outside_art or absf(travel[CORNERS[i]] - state[13 + i]) > 0.001
	visual.root.set("travel", travel)
	visual.root.set("spin", spin)
	visual.root.set("steer", clampf(-state[29], -Rig.STEER_MAX, Rig.STEER_MAX))
	visual.root.call("_apply")
	for link: Dictionary in visual.links:
		_draw_link(link)
	# The delivered rig aims both telescoping halves but leaves their roll at
	# zero. Both use local X, including the outer half under the steering knuckle.
	for corner in CORNERS:
		var roll := Basis(Vector3.RIGHT, spin[corner])
		for shaft: Node3D in visual.shafts[corner]:
			shaft.basis = shaft.basis * roll
	return true


## Solve the two independent servo horns from the accepted wheel poses.
## Project each fixed-length rod onto the horn plane and intersect circles.
## The aft-facing branch stays continuous from full droop to full bump.
static func _draw_link(link: Dictionary) -> void:
	var horn: Node3D = link.horn
	var outer: Vector3 = link.suspension.transform * (link.steer.transform * link.eye)
	var delta := outer - horn.position
	var flat := Vector3(delta.x, 0.0, delta.z)
	var radius: float = link.radius
	var along := (delta.length_squared() + radius * radius - float(link.length_squared)) / (2.0 * flat.length())
	var across := sqrt(maxf(0.0, radius * radius - along * along)) * float(link.side)
	var direction := flat.normalized()
	var arm := direction * along + Vector3(-direction.z, 0.0, direction.x) * across
	horn.basis = Basis(Vector3.UP, atan2(arm.x, arm.z))
	var inner := horn.position + arm
	link.rod.transform = Transform3D(Basis(Quaternion(Vector3.RIGHT, (outer - inner).normalized())), inner)
