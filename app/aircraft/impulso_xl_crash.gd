## Refine the imported whole-assembly tags on this instance. The wreck can then
## release a single wheel or control, or carry it with its parent assembly.
extends RefCounted

const PARTS := {
	"aileron_left_hinge": ["wing_left", "aileron_left"],
	"aileron_right_hinge": ["wing_right", "aileron_right"],
	"elevator_hinge": ["horizontal_tail", "elevator"],
	"rudder_hinge": ["vertical_tail", "rudder"],
	"wheel_left_axle": ["gear", "wheel"],
	"wheel_right_axle": ["gear", "wheel"],
	"tailwheel_axle": ["gear", "wheel"],
}


static func bind(model: Dictionary) -> bool:
	var root := model.get("root") as Node3D
	var asset: String = model.get("data", {}).get("inputs", {}).get("glb_sha256", "")
	if root == null or model.get("aircraft_id") != "impulso-xl" or asset.is_empty() \
			or root.get_meta(&"asset_sha256", "") != asset:
		return false
	var parts := {}
	var pivots: Array[Node3D] = []
	for node: Node3D in root.find_children("*", "Node3D", true, false):
		if node is MeshInstance3D: continue
		# Include the importer's wheel, steering and propeller wrappers as well
		# as all moving linkage frames. The twin is prepared before takeoff.
		pivots.append(node)
		var key := str(node.name)
		if PARTS.has(key):
			if parts.has(key): return false
			parts[key] = node
	if parts.size() != PARTS.size(): return false
	var overrides := {}
	for key: String in PARTS:
		var pivot: Node3D = parts[key]
		var meshes := pivot.find_children("*", "MeshInstance3D", true, false)
		if meshes.is_empty(): return false
		for part: Node3D in [pivot] + meshes:
			if part.get_meta(&"extras", {}).get("openrc_section") != PARTS[key][0] \
					or part.get_meta(&"crash_section_override", PARTS[key][1]) != PARTS[key][1]:
				return false
			overrides[part] = PARTS[key][1]
	for part: Node3D in overrides:
		part.set_meta(&"crash_section_override", overrides[part])
	for node: Node3D in pivots:
		node.set_meta(&"crash_pose_source", true)
	root.set_meta(&"premium_crash_parts", true)
	return true
