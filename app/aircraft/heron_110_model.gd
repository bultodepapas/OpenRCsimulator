## FLP-02 experimental blockout. The public root is the wing leading edge.
## Render coordinates are (right, up, aft). All pivot positions live in the GLB.
extends RefCounted

const SurfaceContract := preload("res://physics/control_surfaces.gd")
const Airplane := preload("res://render/airplane.gd")
const VehiclePaint := preload("res://render/vehicle_paint.gd")
const ASSET := "res://assets/aircraft/heron-110/heron_110.glb"
const AUTHORED_DIAMETER_M := 0.4572
const HINGES := {
	"aileron_right": ["aileron_right"],
	"aileron_left": ["aileron_left"],
	"elevator": ["elevator"],
	"rudder": ["rudder", "water_rudder_left", "water_rudder_right"],
}


static func build_installed(id: String, propulsion: Dictionary, skin := "") -> Dictionary:
	# Only the normalized electric installation requires an explicit kind.
	var model := build(propulsion.diameter, propulsion.get("kind") == "electric_prop")
	if model.is_empty(): return {}
	var paint := VehiclePaint.apply(model.root, id, skin)
	if not paint.ok:
		model.root.free()
		push_error(paint.error)
		return {}
	return model


static func build(diameter_m := AUTHORED_DIAMETER_M, electric := false) -> Dictionary:
	var scene := load(ASSET) as PackedScene
	if scene == null:
		return {}
	var root := scene.instantiate() as Node3D
	root.name = "airplane"
	var propeller := root.find_child("propeller", true, false) as Node3D
	var exhaust := root.find_child("exhaust", true, false) as MeshInstance3D
	if propeller == null or exhaust == null:
		root.free()
		return {}
	if electric:
		exhaust.free()
	var hinges := {}
	var controls := {}
	var roles := HINGES.duplicate()
	roles.flap = ["flap_left", "flap_right"]
	for role: String in roles:
		var bindings := []
		for key: String in roles[role]:
			var node := root.find_child(key + "_hinge", true, false) as Node3D
			if node == null:
				root.free()
				return {}
			hinges[key] = node
			bindings.append({key = key, node = node.name})
		controls[role] = {hinges = bindings}
	var model := {
		root = root, propeller = propeller, hinges = hinges, gear = {},
		_scaled_propeller_visual = true,
		_model_builder = load("res://aircraft/heron_110_model.gd"),
		model_manifest = {builder = {adapter = "euler_hinges"},
			bindings = {controls = controls, gear = {keys = {}}, rotor = {authored_diameter_m = AUTHORED_DIAMETER_M}}},
	}
	if not Airplane.apply_propeller_diameter(model, diameter_m):
		root.free()
		return {}
	Airplane.bind_propeller_spin(model)
	return model


static func set_surfaces(model: Dictionary, degrees: Dictionary) -> void:
	var rotations := SurfaceContract.hinge_rotations_from_surfaces(degrees)
	for role: String in HINGES:
		var r: Dictionary = rotations[role]
		for key: String in HINGES[role]:
			model.hinges[key].rotation = Vector3(r.x, r.y, 0.0)


static func set_flaps(model: Dictionary, degrees: float) -> void:
	var down := deg_to_rad(degrees)
	model.hinges.flap_left.rotation.x = down
	model.hinges.flap_right.rotation.x = down
