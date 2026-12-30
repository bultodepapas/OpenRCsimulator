## R3's installed Ghost finish, display fans and moving crash sections.
extends RefCounted

const FAMILY := "a10-thunderbolt"
const MAPS := "res://assets/aircraft/a10-thunderbolt/"
const LAMPS := {
	light_red = "navigation", light_green = "navigation", light_tail = "navigation",
	light_strobe = "strobe", light_landing = "landing",
}
const PARTS := {
	aileron_left_hinge = "aileron_left", aileron_right_hinge = "aileron_right",
	elevator_left_hinge = "elevator", elevator_right_hinge = "elevator",
	rudder_left_hinge = "rudder", rudder_right_hinge = "rudder",
	wheel_left_spin = "wheel", wheel_right_spin = "wheel", wheel_nose_spin = "wheel",
}


## Both the Home loader and the installed airplane resolve the same two maps.
static func resources(tier: String) -> PackedStringArray:
	match tier:
		"low": return PackedStringArray([MAPS + "paint_1024.png"])
		"medium": return PackedStringArray([MAPS + "paint_2048.png", MAPS + "normal_1024.png"])
	return PackedStringArray([MAPS + "paint.png", MAPS + "normal.png"])


static func bind(airplane: Dictionary, tier: String) -> bool:
	var root: Node3D = airplane.root
	var frame := root.get_node_or_null("A10_RC") as Node3D
	if frame == null or root.get_meta(&"asset_sha256", "") != airplane.data.inputs.glb_sha256:
		return false
	# As on the Mustang, keep the sky reflection at grazing angles even on
	# clear acrylic. The imported material also serves the HUD and lenses.
	var hood := frame.get_node_or_null("Canopy_Plexiglass") as MeshInstance3D
	if hood == null: return false
	var source := hood.get_active_material(0) as StandardMaterial3D
	if source == null or source.resource_name != "glass": return false
	var glass := source.duplicate() as StandardMaterial3D
	glass.albedo_color = Color(Color("324958"), 0.23)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.blend_mode = BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA
	glass.metallic = 0.0
	glass.metallic_specular = 0.5
	glass.roughness = 0.06
	hood.set_surface_override_material(0, glass)
	var fans: Array[Node3D] = []
	for side: String in ["left", "right"]:
		var rotor := frame.get_node_or_null("fan_" + side) as Node3D
		if rotor == null: return false
		fans.append(rotor)
	airplane.a10_fans = fans
	root.set_meta(&"light_material_groups", LAMPS)
	# Preserve one instance-owned paint across controls, nacelles and skin.
	# Unselected tiers stay off the GPU, including both normal maps on Low.
	var maps := resources(tier)
	var paint: StandardMaterial3D
	var overrides := 0
	var parts := 0
	for node: Node3D in frame.find_children("*", "Node3D", true, false):
		if not node is MeshInstance3D:
			# Copy moving pivots at impact, after pose updates on the live model.
			node.set_meta(&"crash_pose_source", true)
			if PARTS.has(node.name):
				var section: String = PARTS[node.name]
				node.set_meta(&"crash_section_override", section)
				for child: Node3D in node.get_children():
					child.set_meta(&"crash_section_override", section)
				parts += 1
			continue
		var mesh := node as MeshInstance3D
		if mesh.name == &"Cockpit" or String(mesh.name).begins_with("Blades_fan_"):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mesh.set_meta(&"airframe_scuff_skip", true)
		var surface := mesh.get_active_material(0) as StandardMaterial3D
		if surface == null or surface.resource_name != "skin": continue
		if paint == null:
			paint = surface.duplicate() as StandardMaterial3D
			paint.albedo_texture = load(maps[0]) as Texture2D
			if paint.albedo_texture == null: return false
			if maps.size() == 2:
				paint.normal_texture = load(maps[1]) as Texture2D
				if paint.normal_texture == null: return false
				paint.normal_enabled = true
		mesh.set_surface_override_material(0, paint)
		overrides += 1
	root.set_meta(&"premium_crash_parts", true)
	return overrides == 20 and parts == PARTS.size()


## These are free-running scale display fans. Slow their apparent speed to
## keep the 28 blades below 14 blade passes/s and avoid strobing at 30 FPS.
## Integrate accepted time only. A rewind or engine stop restores the R3 pose.
static func apply_fans(airplane: Dictionary, seconds: float, rpm: float) -> void:
	if not is_finite(seconds) or not is_finite(rpm): return
	var elapsed := seconds - float(airplane.get("a10_fan_seconds", 0.0))
	airplane.a10_fan_seconds = seconds
	if elapsed == 0.0 and rpm > 0.0: return
	var angle := 0.0
	if rpm > 0.0 and elapsed > 0.0:
		var turns := elapsed * minf(0.5, rpm / 240000.0)
		angle = fposmod(float(airplane.get("a10_fan_angle", 0.0)) + TAU * turns, TAU)
	airplane.a10_fan_angle = angle
	for fan: Node3D in airplane.a10_fans:
		fan.rotation.z = angle
