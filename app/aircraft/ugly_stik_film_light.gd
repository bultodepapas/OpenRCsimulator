## LGT-46: where the sun shines through the Stik's covering. The wing is film over ribs and spars, so its open bays glow
## and the wood stays dark. Ribs, spars and sheeting come from the same plan trace as the film's normal map
## (Appearance film_structure). The tail, the fuselage and the ailerons are sheet or solid wood: no light.
## Loaded by render/world/thin_covers.gd, from data/lighting/thin_covers.json.
extends RefCounted

const Geometry := preload("res://aircraft/ugly_stik_geometry.gd")
const Appearance := preload("res://aircraft/ugly_stik_appearance.gd")
const SIZE := 1024 # of the atlas (ugly_stik_finish.gd uv())
const WING_TOP := 16.0
const WING_ROWS := 224.0
const WOOD := 0.04 # share that thin balsa lets through, against an open bay (estimate)

static var _mask: ImageTexture


## White: an open bay with film on both sides. In the UV layout of the covering.
static func mask() -> ImageTexture:
	if _mask == null:
		_mask = ImageTexture.create_from_image(image())
	return _mask


static func image() -> Image:
	var f: Dictionary = Appearance.DATA.film_structure
	var span := float(Geometry.DATA.wing.span)
	var out := Image.create(SIZE, SIZE, false, Image.FORMAT_L8)
	var ribs: Array[Vector2] = []
	var false_ribs: Array[Vector2] = []
	for i in f.rib_centres_m.size():
		var centre := float(f.rib_centres_m[i])
		ribs.append(Vector2.ONE * centre + Vector2(-0.5, 0.5) * float(f.rib_widths_m[i]))
		if i > 0:
			var middle := (centre + float(f.rib_centres_m[i - 1])) / 2.0
			false_ribs.append(Vector2.ONE * middle + Vector2(-0.5, 0.5) * float(f.false_rib_width_m))
	# Thin wood first: everything between the leading edge and the outermost rib.
	var tip: float = ribs[-1].y
	_fill(out, span, -tip, tip, 0.0, 1.0, WOOD)
	for bay: Array in [[f.leading_edge_fraction, f.secondary_spar_fraction[0], true], [f.secondary_spar_fraction[1], f.main_spar_fraction[0], false],
			[f.main_spar_fraction[1], f.trailing_sheet_front_fraction, false]]:
		var supports := ribs.duplicate()
		if bay[2]:
			supports.append_array(false_ribs)
			supports.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		for i in supports.size() - 1:
			for side: float in [-1.0, 1.0]:
				_fill(out, span, side * supports[i].y, side * supports[i + 1].x, float(bay[0]), float(bay[1]), 1.0)
	out.generate_mipmaps()
	return out


static func _fill(out: Image, span: float, from_m: float, to_m: float, from_chord: float, to_chord: float, level: float) -> void:
	var left := roundi((minf(from_m, to_m) / span + 0.5) * SIZE)
	var right := roundi((maxf(from_m, to_m) / span + 0.5) * SIZE)
	var top := roundi(WING_TOP + WING_ROWS * from_chord)
	var bottom := roundi(WING_TOP + WING_ROWS * to_chord)
	out.fill_rect(Rect2i(left, top, right - left, bottom - top), Color(level, level, level))
