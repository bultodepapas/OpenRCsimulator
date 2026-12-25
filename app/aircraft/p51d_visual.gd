# P51-V16: the P-51D's Blender-built meshes. assets/aircraft/p51d-mustang-120/blender/ generates them from geometry.json and
# measured full-size references; p51d_model.gd keeps the node tree, hinges and gear rig and adopts each mesh by node name.
# A part's place comes from the GLB's airplane-frame transform in the built pose (gear down, controls neutral), so no
# position is written twice. The GLB's materials are slot names: `materials` supplies the project's own, or the number of a skin part
# of p51d_finish.gd, whose material also needs the mesh's place. Its empty nodes are the pins of the control linkage.
extends RefCounted

const Finish := preload("res://aircraft/p51d_finish.gd")

static var _parts := {}
static var _points := {}


## Node name -> {mesh, transform}; the meshes are shared by every build and never edited.
static func parts(materials: Dictionary) -> Dictionary:
	if _parts.is_empty():
		var scene := (load("res://assets/aircraft/p51d-mustang-120/p51d_visual.glb") as PackedScene).instantiate()
		var found := {}
		for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var mesh := node.mesh as ArrayMesh
			for s in mesh.get_surface_count():
				var slot := mesh.surface_get_material(s).resource_name
				if not materials.has(slot):
					push_error("p51d_visual.glb: %s uses the unknown material slot %s" % [node.name, slot])
					continue
				var place: Variant = materials[slot]
				mesh.surface_set_material(s, Finish.material(place, node.transform) if place is int else place)
			found[String(node.name)] = {mesh = mesh, transform = node.transform}
		for child in scene.get_children():
			if not child is MeshInstance3D: _points[String(child.name)] = (child as Node3D).position
		scene.free()
		_parts = found
	return _parts


## A linkage pin in the airplane frame (controls neutral). Read after parts().
static func point(label: String) -> Vector3:
	return _points[label]


## Adds the named part under `parent` (a node of the tree rooted at `root`, not yet in the scene) at its built place.
static func adopt(root: Node3D, parent: Node3D, label: String, materials: Dictionary) -> MeshInstance3D:
	var part: Dictionary = parts(materials)[label]
	var to_root := Transform3D.IDENTITY
	var n: Node3D = parent
	while n != root:
		to_root = n.transform * to_root
		n = n.get_parent() as Node3D
	var local: Transform3D = to_root.affine_inverse() * (part.transform as Transform3D)
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = part.mesh
	# A mesh written in its parent's own frame sits there exactly, without the matrix round trip.
	node.transform = Transform3D.IDENTITY if local.is_equal_approx(Transform3D.IDENTITY) else local
	parent.add_child(node)
	return node
