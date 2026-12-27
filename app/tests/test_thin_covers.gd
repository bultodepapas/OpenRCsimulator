## LGT-46: the list of thin parts that the sun shines through, the open bays of the Stik's wing, and the lines that the
## surface shader gets for them. check_cloud_shade.gd compares the drawn light. Runs headless.
extends SceneTree

const ThinCovers := preload("res://render/world/thin_covers.gd")
const Shaders := preload("res://render/world/cloud_shade_shaders.gd")
const FilmLight := preload("res://aircraft/ugly_stik_film_light.gd")
const Finish := preload("res://aircraft/ugly_stik_finish.gd")
const Appearance := preload("res://aircraft/ugly_stik_appearance.gd")
const Vegetation := preload("res://scenery/imported_vegetation.gd")
const Geometry := preload("res://aircraft/ugly_stik_geometry.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_list()
	_test_apply()
	_test_wing()
	_test_text()
	print("Thin covers: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(what: String, good: bool, detail := "") -> void:
	_checks += 1
	if not good:
		_failures += 1
		print("FAIL ", what, " ", detail)


func _test_list() -> void:
	var text := FileAccess.get_file_as_string(ThinCovers.PATH)
	var list := ThinCovers.parse(text)
	_check("the list reads without errors", list.errors.is_empty() and not list.covers.is_empty(), str(list.errors))
	_check("the Stik's covering is in it", list.covers.has("classic-covering-v4"))
	_check("six broadleaf trees and the bushes are in it", list.leaves.size() == 7)
	for broken: Array in [["\"unit\": \"m\"", "\"unit\": \"mm\""], ["\"kind\": \"estimated\"", "\"kind\": \"guess\""],
			["\"value\": 0.35", "\"value\": 1.5"], ["ugly_stik_film_light.gd", "missing.gd"], ["maple_leaves_basecolor.png", "missing.png"],
			["\"through_per_reflected\"", "\"through\""], [ThinCovers.FORMAT, "other v1"]]:
		_check("refuses %s" % broken[1], text.contains(broken[0]) and not ThinCovers.parse(text.replace(broken[0], broken[1])).errors.is_empty())


func _test_apply() -> void:
	var film := StandardMaterial3D.new()
	film.resource_name = "classic-covering-v4"
	ThinCovers.enabled = false
	ThinCovers.apply(film)
	_check("nothing changes while it is off", not film.subsurf_scatter_transmittance_enabled)
	ThinCovers.enabled = true
	ThinCovers.apply(film)
	_check("the covering gets its light", film.subsurf_scatter_transmittance_enabled
		and is_equal_approx(snappedf(film.subsurf_scatter_transmittance_color.srgb_to_linear().g, 0.001), 0.35)
		and film.subsurf_scatter_transmittance_texture == FilmLight.mask())
	_check("and never the engine's own, costly scattering", not film.subsurf_scatter_enabled)
	var other := StandardMaterial3D.new()
	other.resource_name = "classic-dowel-v1"
	ThinCovers.apply(other)
	_check("other materials stay solid", not other.subsurf_scatter_transmittance_enabled)
	# The bark of the same trees has another picture, or no cut-out. The list comes from the catalog, so that a new tree
	# cannot be left out: the ash and birch of SC-26 were, and stood black against the sun.
	var trees: Array = ["maple_tree"]
	for asset: Dictionary in Vegetation.catalog().assets:
		if str(asset.get("source_id", "")) in Vegetation.WORLD_LOD_SOURCE_IDS:
			trees.append(asset.id)
	_check("the catalog names its trees", trees.size() >= 7, str(trees))
	for id: String in trees:
		for part: Dictionary in Vegetation.get_parts(id):
			for source: BaseMaterial3D in part.materials:
				var leaf: bool = source.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and id != "landscapelab_pine"
				ThinCovers._leafy.clear()
				ThinCovers.apply(source)
				_check("%s %s" % [id, source.resource_name], ThinCovers._leafy.has(source.get_instance_id()) == leaf)
				var swaying := Vegetation._tree_wind_material(source, AABB(Vector3.ZERO, Vector3.ONE), 0.13)
				ThinCovers.apply(swaying)
				_check("%s %s in the wind" % [id, source.resource_name], ThinCovers._leafy.has(swaying.get_instance_id()) == leaf)


## Light at a point of the wing, by the same mapping as the covering itself.
func _at(mask: Image, x: float, chord: float) -> float:
	return mask.get_pixel(int((x / float(Geometry.DATA.wing.span) + 0.5) * FilmLight.SIZE),
		int(FilmLight.WING_TOP + FilmLight.WING_ROWS * chord)).get_luminance()


func _test_wing() -> void:
	var mask := FilmLight.image()
	var f: Dictionary = Appearance.DATA.film_structure
	var bay := (float(f.main_spar_fraction[1]) + float(f.trailing_sheet_front_fraction)) / 2.0
	for i in f.rib_centres_m.size():
		var rib := float(f.rib_centres_m[i])
		for side: float in [-1.0, 1.0]:
			_check("rib %d is dark" % i, _at(mask, side * rib, bay) < 0.1)
			if i > 0:
				var between := side * (rib + float(f.rib_centres_m[i - 1])) / 2.0
				_check("bay %d is open" % i, _at(mask, between, bay) > 0.9)
				_check("spar at bay %d is dark" % i, _at(mask, between, (float(f.main_spar_fraction[0]) + float(f.main_spar_fraction[1])) / 2.0) < 0.1)
	var below := mask.get_region(Rect2i(0, int(FilmLight.WING_TOP + FilmLight.WING_ROWS) + 1, FilmLight.SIZE, FilmLight.SIZE - int(FilmLight.WING_TOP + FilmLight.WING_ROWS) - 1))
	below.clear_mipmaps()
	_check("tail, fuselage and ailerons are solid", below.get_data().count(0) == below.get_data().size())


func _test_text() -> void:
	Shaders.expand = func(source: String) -> String:
		return "void fragment() {\n%s\n}\nvoid light() { float os_%s; }\n" % [source.get_slice("void fragment() {", 1).get_slice("\n}", 0), "through" if "OPENRC_SHADE_THROUGH" in source else "leaf" if "OPENRC_SHADE_LEAF" in source else "solid"]
	var plain := "shader_type spatial;\nvoid fragment() {\n\tALBEDO = vec3(1.0);\n}"
	var solid: String = Shaders.shaded(plain).get("code", "")
	_check("a solid surface pays nothing", solid.contains("os_solid") and not solid.contains("openrc_shade_through"), solid)
	Shaders._endings.clear()
	var thin: String = Shaders.shaded(plain.replace("ALBEDO", "SSS_TRANSMITTANCE_COLOR = vec4(0.3);\n\tALBEDO")).get("code", "")
	_check("a thin one stores its share", thin.contains("os_through") and thin.contains("openrc_shade_through = SSS_TRANSMITTANCE_COLOR.rgb"), thin)
	Shaders._endings.clear()
	var card: String = Shaders.shaded(plain.replace("ALBEDO", "if (UV.x < alpha_scissor_threshold) discard;\n\tALBEDO")).get("code", "")
	_check("a cut-out can be a leaf", card.contains("os_leaf"), card)
	_check("the engine's own scattering is left alone",
		Shaders.shaded(plain.replace("ALBEDO", "SSS_STRENGTH = 0.5;\n\tALBEDO")).get("why") == "SSS_STRENGTH")
