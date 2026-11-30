# Revision-specific crash presentation for the owner's complete Extra 300 EP.
# Metadata is applied to one model instance only; the delivered GLB stays intact.
extends RefCounted

const ASSET_SHA256 := "037fb66280142a9b8effe70ba99b28d58f8c50393a27deb632c3a5592021baa0"
const FAMILY := "extra-300-electric"
const POSE_META := "crash_pose_source"
const SECTION_META := "crash_section_override"
const KEY := "extra_300_electric_crash"

# These rods and clevises follow the control horn; the servo arms stay with
# the wing or fuselage. The separate cowl pieces travel with the fixed motor.
const PARTS := {
	"Capota": ["core", "engine"],
	"Capota_Aro_Spinner": ["core", "engine"],
	"Capota_Toma_L": ["core", "engine"],
	"Capota_Toma_R": ["core", "engine"],
	"Horquilla_Aleron_L": ["wing_left", "aileron_left"],
	"Varilla_Aleron_L": ["wing_left", "aileron_left"],
	"Horquilla_Aleron_R": ["wing_right", "aileron_right"],
	"Varilla_Aleron_R": ["wing_right", "aileron_right"],
	"Horquilla_Elevador": ["core", "elevator"],
	"Varilla_Elevador_Cuerno": ["core", "elevator"],
	"Horquilla_Timon": ["core", "rudder"],
	"Varilla_Timon_Cuerno": ["core", "rudder"],
}
const HINGES := {
	"aileron_left": ["aileron_left_hinge", "wing_left", "aileron_left"],
	"aileron_right": ["aileron_right_hinge", "wing_right", "aileron_right"],
	"elevator": ["elevator_hinge", "horizontal_tail", "elevator"],
	"rudder": ["rudder_hinge", "core", "rudder"],
}
const TRACKS := {
	"aileron_left": ["Giro_Servo_Aleron_L", "Horquilla_Aleron_L", "Varilla_Aleron_L"],
	"aileron_right": ["Giro_Servo_Aleron_R", "Horquilla_Aleron_R", "Varilla_Aleron_R"],
	"elevator": ["Giro_Servo_Elevador", "Horquilla_Elevador", "Varilla_Elevador_Cuerno"],
	"rudder": ["Giro_Servo_Timon", "Horquilla_Timon", "Varilla_Timon_Cuerno"],
}
const WHEELS := {"left": "gear_left_wheel", "right": "gear_right_wheel", "tail": "gear_tail_wheel"}


## Resolve once at build, and make no changes unless the entire expected rig
## and its original sections match. The shared wreck reads these annotations.
static func bind(model: Dictionary) -> bool:
	var root := model.get("root") as Node3D
	if root == null or str(root.get_meta("asset_sha256", "")) != ASSET_SHA256 \
			or str(model.get("aircraft_id", "")) != FAMILY:
		return false
	if model.get(KEY, false): return bool(root.get_meta("premium_crash_parts", false))
	var hinges: Variant = model.get("hinges", {})
	var gear: Variant = model.get("gear", {})
	var data: Variant = model.get("data", {})
	if not hinges is Dictionary or not gear is Dictionary or not data is Dictionary: return false
	var linkage: Variant = data.get("linkage", {})
	if not linkage is Dictionary or not linkage.get("tracks", {}) is Dictionary: return false
	var by_name := {}
	for node: Node in root.find_children("*", "Node3D", true, false):
		var name := str(node.name)
		if not by_name.has(name): by_name[name] = []
		by_name[name].append(node)
	var sections := {}
	var pose_nodes: Array[Node3D] = []
	for role: String in HINGES:
		var definition: Array = HINGES[role]
		var binding: Variant = hinges.get(role, {})
		if not binding is Dictionary or not binding.get("node") is Node3D: return false
		var pivot: Node3D = binding.node
		if _unique(by_name, definition[0]) != pivot: return false
		var source_sections: Array = [definition[1]]
		# The tailwheel is steered by the rudder and rides with its real fork.
		if role == "rudder": source_sections = ["core", "vertical_tail", "gear"]
		if not _stage_subtree(sections, pivot, source_sections, definition[2]): return false
		pose_nodes.append(pivot)
		var track: Variant = linkage.tracks.get(role, {})
		if not track is Dictionary or track.get("nodes", []) != TRACKS[role]: return false
		for name: String in TRACKS[role]:
			var node := _unique(by_name, name)
			if node == null: return false
			pose_nodes.append(node)
	for role: String in WHEELS:
		var wheel: Variant = gear.get(role)
		if not wheel is Node3D or _unique(by_name, WHEELS[role]) != wheel: return false
		pose_nodes.append(wheel)
	for name: String in ["wheel_left_axle", "wheel_right_axle"]:
		var axle := _unique(by_name, name)
		if axle == null or not _stage_subtree(sections, axle, ["gear"], "wheel"): return false
	var propeller: Variant = model.get("propeller")
	if not propeller is Node3D or _unique(by_name, "propeller") != propeller: return false
	pose_nodes.append(propeller)
	for name: String in PARTS:
		var node := _unique(by_name, name)
		var definition: Array = PARTS[name]
		if node == null or not _stage(sections, node, [definition[0]], definition[1]): return false
	# Check pre-existing overrides before publishing anything, including the
	# opt-in bit. In particular, never overwrite a different aircraft mapping.
	for node: Node3D in sections:
		if node.has_meta(SECTION_META) and str(node.get_meta(SECTION_META)) != sections[node]: return false
	for node: Node3D in sections: node.set_meta(SECTION_META, sections[node])
	for node: Node3D in pose_nodes: node.set_meta(POSE_META, true)
	root.set_meta("premium_crash_parts", true)
	model[KEY] = true
	return true


static func _unique(by_name: Dictionary, name: String) -> Node3D:
	var found: Array = by_name.get(name, [])
	return found[0] as Node3D if found.size() == 1 else null


static func _stage(sections: Dictionary, node: Node3D, originals: Array, target: String) -> bool:
	var extras: Variant = node.get_meta("extras", {})
	if not extras is Dictionary or not originals.has(str(extras.get("openrc_section", ""))): return false
	if sections.has(node) and sections[node] != target: return false
	sections[node] = target
	return true


static func _stage_subtree(sections: Dictionary, pivot: Node3D, originals: Array, target: String) -> bool:
	var nodes: Array[Node] = [pivot]
	nodes.append_array(pivot.find_children("*", "Node3D", true, false))
	for node: Node3D in nodes:
		var extras: Variant = node.get_meta("extras", {})
		if extras is Dictionary and extras.has("openrc_section"):
			if not _stage(sections, node, originals, target): return false
		elif node == pivot or node is MeshInstance3D:
			return false
	return true
