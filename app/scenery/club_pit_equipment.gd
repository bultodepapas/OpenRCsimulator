## SC-09-R3. Original static Club equipment, baked offline by tools/scenery/bake_pit_equipment.py.
## Local contact arrays are metres in the same X / up / Z basis as the imported shell.
extends RefCounted

const MESH_DIR := "res://assets/scenery/pit_equipment/"
const CONTACTS := "res://data/club_pit_contacts.json"
const KINDS := ["heli", "blimp_cart", "fuselage_cart", "folded_chair", "wing_rack"]
static var _contacts: Dictionary = {}

## Keep overrides local to the bench or cart. The imported materials can be shared.
static func apply_finish(prop: MeshInstance3D, tier: String) -> void:
	var compatibility := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	for surface in prop.mesh.get_surface_count():
		var original := prop.mesh.surface_get_material(surface) as BaseMaterial3D
		if not original: continue
		if original.albedo_texture:
			# The canopy and narrow blades stretch the print along one axis.
			if tier != "lightweight":
				var painted := original.duplicate() as BaseMaterial3D
				painted.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				prop.set_surface_override_material(surface, painted)
			continue
		# GLTF swatches are linear. Compatibility expects display colours here.
		if not compatibility or not original.vertex_color_use_as_albedo: continue
		var finish := ShaderMaterial.new()
		finish.shader = load("res://scenery/club_pit_color.gdshader")
		finish.set_shader_parameter("roughness", original.roughness)
		finish.set_shader_parameter("metallic", original.metallic)
		prop.set_surface_override_material(surface, finish)


static func placements(cargo: String) -> Array[Dictionary]:
	var cart_kind := "fuselage_cart" if cargo == "fuselage" else "blimp_cart"
	return [
		# East shelter, final worktop, clear of the sanding block at the far end.
		{id = "helicopter_bench", kind = "heli", north = -19.9, east = 42.26, elevation = 0.90, heading = 0.0},
		{id = "transport_cart", kind = cart_kind, north = -17.42, east = 42.8, elevation = 0.10, heading = 0.0},
		{id = "service_wing", kind = "wing_rack", north = -20.67, east = -18.63, elevation = 0.10, heading = 0.0},
		{id = "folded_chair", kind = "folded_chair", north = -20.60, east = -44.75, elevation = 0.10, heading = 90.0},
	]


static func mesh_path(kind: String, quality: String) -> String:
	if kind not in KINDS:
		return ""
	var suffix := ""
	match quality:
		"standard", "medium", "balanced": suffix = "_medium"
		"high", "detailed", "extreme": suffix = "_detail"
	return MESH_DIR + kind + suffix + ".glb"


static func mesh(kind: String, quality: String) -> ArrayMesh:
	var path := mesh_path(kind, quality)
	if path.is_empty(): return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var model := scene.instantiate()
	var instance := model as MeshInstance3D
	if instance == null:
		var children := model.find_children("*", "MeshInstance3D", true, false)
		if not children.is_empty():
			instance = children[0] as MeshInstance3D
	var result: ArrayMesh = instance.mesh as ArrayMesh if instance != null else null
	model.free()
	return result


static func parts(kind: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if kind not in KINDS:
		return result
	if _contacts.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONTACTS))
		if typeof(data) != TYPE_DICTIONARY:
			push_error("Club pit equipment contact manifest could not be loaded")
			return result
		_contacts = data
	result.assign(_contacts[kind])
	return result
