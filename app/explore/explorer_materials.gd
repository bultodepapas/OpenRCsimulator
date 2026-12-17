## XPL-09: the explorer's material library. Exported airframe packs name their surfaces XPL_<class>
## (research/exploration/export_airframe_pack.py): woods by species, films by colour (XPL_covering_<rrggbb>[m]),
## hardware by finish. apply() swaps them for real materials: triplanar wood and carbon textures from
## research/exploration/make_materials.py (no UVs needed; grain follows each part as it moves), a see-through film
## shader for the covering and an opaque film for the Solid covering mode. Unknown names keep their material.
extends RefCounted

const FILM_SHADER := preload("res://explore/materials/film.gdshader")
const TEXTURED := {
	# class: [texture, roughness, metres per texture tile, normal strength]
	"balsa": ["balsa", 0.82, 0.12, 0.35], "wood": ["balsa", 0.8, 0.12, 0.35], "liteply": ["liteply", 0.78, 0.2, 0.3],
	"spruce": ["spruce", 0.7, 0.1, 0.4], "hardwood": ["hardwood", 0.62, 0.15, 0.35], "carbon": ["carbon", 0.32, 0.06, 0.6],
}
const PLAIN := {
	# class: [albedo (sRGB), metallic, roughness]
	"metal": [Color(0.78, 0.79, 0.8), 1.0, 0.32], "aluminium": [Color(0.86, 0.87, 0.89), 1.0, 0.38],
	"steel_dark": [Color(0.2, 0.2, 0.22), 1.0, 0.42], "brass": [Color(0.86, 0.7, 0.4), 1.0, 0.3],
	"ivory": [Color(0.9, 0.87, 0.78), 0.0, 0.5], "black": [Color(0.06, 0.06, 0.07), 0.0, 0.5],
	"white": [Color(0.9, 0.9, 0.88), 0.0, 0.45], "rubber": [Color(0.05, 0.05, 0.05), 0.0, 0.88],
	"red": [Color(0.72, 0.08, 0.08), 0.3, 0.35], "blue": [Color(0.12, 0.35, 0.8), 0.8, 0.35],
	"plain": [Color(0.75, 0.75, 0.75), 0.0, 0.5],
}

var _cache: Dictionary = {} # material name -> replacement
var _invisible: StandardMaterial3D
var _solid: Dictionary = {} # see-through film -> opaque film


## Replaces every XPL_* surface material under `root`; returns how many surfaces changed.
func apply(root: Node) -> int:
	var changed := 0
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(surface)
			if source == null or not source.resource_name.begins_with("XPL_"):
				continue
			var replacement := material(source.resource_name, source)
			if replacement != null:
				mesh.set_surface_override_material(surface, replacement)
				changed += 1
	return changed


## The library material for an exported name (cached), or null to keep the source.
func material(name: String, source: Material = null) -> Material:
	if _cache.has(name):
		return _cache[name]
	var cls := name.trim_prefix("XPL_")
	var made: Material = null
	if cls.begins_with("covering"):
		made = _film(cls, source)
	elif TEXTURED.has(cls):
		var spec: Array = TEXTURED[cls]
		var wood := StandardMaterial3D.new()
		wood.resource_name = name
		wood.albedo_texture = load("res://explore/materials/%s_albedo.png" % spec[0])
		wood.roughness = spec[1]
		wood.uv1_triplanar = true
		wood.uv1_world_triplanar = false
		wood.uv1_triplanar_sharpness = 6.0
		wood.uv1_scale = Vector3.ONE / float(spec[2])
		wood.heightmap_enabled = false
		wood.metallic = 0.25 if cls == "carbon" else 0.0
		made = wood
	elif PLAIN.has(cls):
		var spec: Array = PLAIN[cls]
		var plain := StandardMaterial3D.new()
		plain.resource_name = name
		plain.albedo_color = spec[0]
		plain.metallic = spec[1]
		plain.roughness = spec[2]
		made = plain
	elif cls == "epoxy":
		var glue := StandardMaterial3D.new()
		glue.resource_name = name
		glue.albedo_color = Color(0.85, 0.6, 0.22, 0.65)
		glue.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glue.roughness = 0.2
		made = glue
	_cache[name] = made
	return made


## A surface material that draws nothing (film surfaces of structural parts when the covering is hidden).
func invisible() -> Material:
	if _invisible == null:
		_invisible = StandardMaterial3D.new()
		_invisible.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_invisible.albedo_color = Color(0, 0, 0, 0)
		_invisible.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_invisible.cull_mode = BaseMaterial3D.CULL_BACK
	return _invisible


## The opaque version of a library film (Solid covering), or null if `film` is not one.
func solid_for(film: Material) -> Material:
	return _solid.get(film)


func _film(cls: String, source: Material) -> Material:
	var colour := Color(0.6, 0.05, 0.05)
	var metallic := 0.0
	var hexa := cls.trim_prefix("covering_")
	if hexa != cls and hexa.length() >= 6:
		colour = Color.html(hexa.substr(0, 6)).linear_to_srgb()
		metallic = 1.0 if hexa.ends_with("m") else 0.0
	elif source is BaseMaterial3D:
		colour = (source as BaseMaterial3D).albedo_color
		colour.a = 1.0
	var film := ShaderMaterial.new()
	film.resource_name = "XPL_" + cls
	film.shader = FILM_SHADER
	film.set_shader_parameter("film_color", colour)
	film.set_shader_parameter("film_metallic", metallic)
	var solid := StandardMaterial3D.new()
	solid.resource_name = "XPL_" + cls + "_solid"
	solid.albedo_color = colour
	solid.metallic = metallic
	solid.roughness = 0.16
	solid.clearcoat_enabled = true
	solid.clearcoat = 0.5
	solid.clearcoat_roughness = 0.06
	_solid[film] = solid
	return film
