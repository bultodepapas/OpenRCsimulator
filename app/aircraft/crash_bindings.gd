## CR-09. Section bindings for shipped visuals that predate the authored
## parts. Apply to the disposable twin only, before splitting or clustering.
extends RefCounted

const AvantiSections := preload("res://aircraft/avanti_crash_sections.gd")


static func bind_twin(root: Node3D) -> void:
	if root.get_meta(&"asset_sha256", "") == AvantiSections.ASSET:
		var panel := root.find_child(AvantiSections.PANEL, true, false) as MeshInstance3D
		if panel != null and not panel.has_meta(&"crash_section_map"):
			panel.set_meta(&"crash_section_map", AvantiSections.MAP)
	elif root.get_meta(&"aircraft_id", "") == "p51d-mustang-120":
		_mustang(root)


static func _mustang(root: Node3D) -> void:
	# The incidence pivot carries no center panel. Preserve each dihedral
	# frame with its flap, aileron and linkages. Attach the root-level trim.
	var pivot := root.get_node_or_null("wing") as Node3D
	if pivot == null or pivot is MeshInstance3D or not pivot.has_node("wing_frame_left") \
			or not pivot.has_node("wing_frame_right"):
		return
	pivot.set_meta(&"crash_section_override", "core")
	for side: String in ["left", "right"]:
		var leg := root.get_node_or_null("main_gear_%s_pivot" % side) as Node3D
		if leg != null:
			leg.set_meta(&"crash_carrier", "wing_" + side)
		var parts := ["nav_light_" + side, "fuel_cap_" + side]
		for i in 3:
			parts.append("gun_port_%s_%d" % [side, i])
		if side == "right":
			parts.append_array(["pitot_mast", "pitot_tube"])
		else:
			parts.append("landing_lamp_hinge")
		for part: String in parts:
			var trim := root.get_node_or_null(part) as Node3D
			if trim != null:
				trim.set_meta(&"crash_follow", NodePath("wing/wing_frame_" + side))
