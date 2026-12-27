## LGT-46: which surfaces the sun shines through, from data/lighting/thin_covers.json. cloud_shade.gd shows this script
## every material of a world. The materials keep their look: only the light of cloud_shade.gdshaderinc reads these values.
##   covers  Film over a frame, found by material name. They get the engine's "transmittance" values: how much light
##           comes out of the shaded side, how thick the part is, and where it is open. The engine itself would need
##           subsurface scattering for them, so nothing else changes.
##   leaves  Leaf cards, found by their picture, or by the model file that holds it. They get `openrc_leaf`: the light that a leaf lets through for each part
##           it returns, and the share of its highlight that is left.
extends RefCounted

const PATH := "res://data/lighting/thin_covers.json"
const FORMAT := "openrc-thin-covers v1"
const KINDS := ["measured", "derived", "borrowed", "estimated"]
const LEAF := &"openrc_leaf"

## Off only for a comparison (tests/capture_lighting.gd --through=0). Set it before a world is built.
static var enabled := true

## {covers: material name -> {through, depth, structure}, leaves: picture path -> Vector4 of openrc_leaf}
static var _list: Dictionary = {}
## Materials that have their leaf value: instance id -> true
static var _leafy: Dictionary = {}


static func apply(material: Material) -> void:
	if not enabled:
		return
	if material is ShaderMaterial:
		if material.get_shader_parameter(&"use_alpha_scissor") == true:
			_leaf(material, material.get_shader_parameter(&"albedo_texture") as Texture2D)
		return
	var surface := material as BaseMaterial3D
	if surface.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		_leaf(surface, surface.albedo_texture)
	if surface.resource_name.is_empty() or surface.subsurf_scatter_transmittance_enabled:
		return
	var cover: Dictionary = list().covers.get(surface.resource_name, {})
	if cover.is_empty():
		return
	var share: float = cover.through
	surface.subsurf_scatter_transmittance_color = Color(share, share, share).linear_to_srgb()
	surface.subsurf_scatter_transmittance_depth = cover.depth
	if cover.structure != "":
		surface.subsurf_scatter_transmittance_texture = load(cover.structure).mask()
	surface.subsurf_scatter_transmittance_enabled = true


static func _leaf(material: Material, picture: Texture2D) -> void:
	var id := material.get_instance_id()
	if picture == null or _leafy.has(id):
		return
	var values: Variant = list().leaves.get(picture.resource_path.get_slice("::", 0))
	if values != null:
		_leafy[id] = true
		# The original shader has no such value, so it goes straight to the renderer's copy.
		RenderingServer.material_set_param(material.get_rid(), LEAF, values)


static func list() -> Dictionary:
	if _list.is_empty():
		_list = parse(FileAccess.get_file_as_string(PATH))
		for error: String in _list.errors:
			push_error("%s: %s" % [PATH, error])
	return _list


static func parse(text: String) -> Dictionary:
	var out := {covers = {}, leaves = {}, errors = PackedStringArray()}
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary or data.get("format") != FORMAT or not data.get("covers") is Dictionary or not data.get("leaves") is Dictionary:
		out.errors.append("expected " + FORMAT)
		return out
	for id: String in data.covers:
		var entry: Dictionary = data.covers[id]
		var through: Array = _numbers(entry, "through", "1", 1)
		var depth: Array = _numbers(entry, "depth", "m", 1)
		var structure := str(entry.get("structure", ""))
		if through.is_empty() or depth.is_empty() or through[0] > 1.0:
			out.errors.append(id + " needs through (0 to 1) and depth, each with value, unit, kind and source")
		elif structure != "" and not ResourceLoader.exists(structure):
			out.errors.append("%s: no %s" % [id, structure])
		else:
			for material: String in entry.get("materials", []):
				out.covers[material] = {through = through[0], depth = depth[0], structure = structure}
	for id: String in data.leaves:
		var entry: Dictionary = data.leaves[id]
		var through: Array = _numbers(entry, "through_per_reflected", "1", 3)
		var highlight: Array = _numbers(entry, "highlight", "1", 1)
		if through.is_empty() or highlight.is_empty() or highlight[0] > 1.0:
			out.errors.append(id + " needs through_per_reflected (red, green, blue) and highlight (0 to 1), each with value, unit, kind and source")
			continue
		for picture: String in entry.get("pictures", []):
			if not ResourceLoader.exists(picture):
				out.errors.append("%s: no %s" % [id, picture])
			out.leaves[picture] = Vector4(through[0], through[1], through[2], highlight[0])
	return out


## The values of one quantity, all above zero, or an empty list when a part of it is missing.
static func _numbers(entry: Dictionary, key: String, unit: String, count: int) -> Array:
	var quantity: Dictionary = entry.get(key, {})
	var value: Variant = quantity.get("value")
	var values: Array = value if value is Array else [value]
	var good: bool = values.size() == count and values.all(func(v: Variant) -> bool: return v is float and v > 0.0)
	return values if good and quantity.get("unit") == unit and quantity.get("kind") in KINDS and str(quantity.get("source", "")) != "" else []
