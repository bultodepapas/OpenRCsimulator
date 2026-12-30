## Offline artwork for parked airframes. Keep the original UV islands for small
## markings which cannot survive sampling only at the simplified vertices.
extends RefCounted

const Stock := preload("res://scenery/parked_aircraft.gd")
const JET := "sebart-avanti-s-a200-p100rx"
const PANELS := {
	"extra-300-electric": ["Film_Ala", "Film_Fuselaje", "Film_Estabilizador", "Film_Deriva_Timon"],
	"big-gasser-123": ["Film_Ala", "Film_Fuselaje", "Film_Estabilizador", "Film_Deriva_Timon"],
	"f4u-corsair-250": ["paint_wing", "paint_body", "paint_tail", "paint_wing_tip"],
	"moonrunner-x99": ["x8_livery"],
	"a10-thunderbolt": ["skin"],
	"impulso-xl": ["Print • upper", "Print • checks", "Print • tail"],
	JET: ["paint_wing", "paint_fuselage", "paint_stab", "paint_fin"],
}

# Long prints that share the tile after the panels above, one half each: material name -> row.
const STACKS := {
	"impulso-xl": {"Print • port": 0, "Print • starboard": 1},
}

# Laminated propellers, which the club repaints leave as wood. hidden_parts.gd drops the rest of this timber.
const PROPELLER_WOOD := {"impulso-xl": ["birch", "balsa", "oak", "walnut"]}

# Negative tags are opaque finishes. Nonnegative tags identify atlas tiles.
const SOLID := -1
const ALLOY := -2
const GLASS := -3
const BLADE := -4
const TYRE := -5
const GLASS_NAMES := ["Canopy_PETG_Claro", "canopy_glass", "glass", "x8_glass", "smoke"]

var shared_wrap: bool
var mustang: bool
var panels: Array
var stack: Dictionary
var propeller_wood: Array
var stacked := {}
var tiles := {}
var overrides := {}

func _init(id: String) -> void:
	shared_wrap = id == "f4u-corsair-250"
	mustang = id == "p51d-mustang-120"
	panels = PANELS.get(id, [])
	stack = STACKS.get(id, {})
	propeller_wood = PROPELLER_WOOD.get(id, [])
	if id == JET:
		# Reuse the registered Élan 35 print on the display jet. Its gear doors
		# have overlapping wing UVs and use the registry's solid finish.
		var registry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicle_paints.json"))
		for skin: Dictionary in registry.vehicles[id].skins:
			if skin.id == "elan_35":
				overrides = skin.materials
				break
		assert(not overrides.is_empty())

func tile_for(mat: BaseMaterial3D) -> int:
	var key := mat.resource_name
	if stack.has(key): return _stack_tile(mat)
	var panel := panels.find(key)
	if panel >= 0:
		# All four Corsair materials already share one UV layout and image.
		if shared_wrap: panel = 0
		if not tiles.has(panel):
			var tex := mat.albedo_texture
			if overrides.has(key): tex = load(overrides[key].get("high_albedo_texture", overrides[key].albedo_texture))
			var img := Stock._small_mip(tex, 2048)
			img.clear_mipmaps()
			img.convert(Image.FORMAT_RGB8)
			tiles[panel] = img
		return panel
	if mustang:
		# The stock Mustang materials have no names. Its tyres are the only surface in this rubber.
		if mat.albedo_color.to_html(false) == "1a1c20": return TYRE
		if mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED: return GLASS
	if key in GLASS_NAMES: return GLASS
	if key in ["Helice_Nylon_Carbono", "naval_blade_paint", "x8_black"] or key in propeller_wood: return BLADE
	if key in ["Goma", "rubber", "OpenRC Rubber"]: return TYRE
	return SOLID

func _stack_tile(mat: BaseMaterial3D) -> int:
	var panel := panels.size()
	if not stacked.has(mat.resource_name):
		var img := Stock._small_mip(mat.albedo_texture, 2048)
		img.clear_mipmaps()
		img.convert(Image.FORMAT_RGB8)
		var size := img.get_size()
		if not tiles.has(panel):
			tiles[panel] = Image.create_empty(size.x, size.y * stack.size(), false, Image.FORMAT_RGB8)
		tiles[panel].blit_rect(img, Rect2i(Vector2i.ZERO, size), Vector2i(0, size.y * int(stack[mat.resource_name])))
		stacked[mat.resource_name] = true
	return panel


## Print coordinates inside the tile. Only a stacked print moves.
func place(mat: BaseMaterial3D, uv: Vector2) -> Vector2:
	if mat == null or not stack.has(mat.resource_name): return uv
	return Vector2(uv.x, (clampf(uv.y, 0.0, 1.0) + float(stack[mat.resource_name])) / stack.size())


func save(stem: String) -> bool:
	if tiles.size() != (1 if shared_wrap else panels.size() + int(not stack.is_empty())): return false
	if stacked.size() != stack.size(): return false
	for slot: int in tiles:
		if tiles[slot].save_png(stem + ".panel%d.png" % slot) != OK: return false
	return true

static func texture(stem: String, side: int) -> PortableCompressedTexture2D:
	var cells := 2 if FileAccess.file_exists(stem + ".panel1.png") else 1
	var size := side / cells
	var image := Image.create_empty(side, side, false, Image.FORMAT_RGB8)
	for n in cells * cells:
		var tile := Image.load_from_file(stem + ".panel%d.png" % n)
		if not tile: return null
		tile.resize(size, size, Image.INTERPOLATE_LANCZOS)
		image.blit_rect(tile, Rect2i(0, 0, size, size), Vector2i(n % cells, n / cells) * size)
	image.generate_mipmaps()
	var packed := PortableCompressedTexture2D.new()
	packed.keep_compressed_buffer = true
	# The single wrap is photographic. Its grain dominates the lossless file.
	if stem.get_file().begins_with("moonrunner-x99_"):
		packed.create_from_image(image, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, 0.92)
	else:
		packed.create_from_image(image, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	return packed
