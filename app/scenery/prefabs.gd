## SCENERY-PLAN SC-06…SC-15: the procedural prop library. Each prefab draws itself into a MeshKit in local metres:
## X right, Y up, −Z the front, origin on the ground at the footprint centre. Sizes are real-world targets with their
## evidence (kind: borrowed = a published real structure, estimated = a design choice); test_scenery_build.gd checks
## every mesh against CATALOG. Moving parts (rotors, flags) are returned separately so they can animate on sim_clock.
extends RefCounted

const MeshKit = preload("res://scenery/mesh_kit.gd")
const Palette = preload("res://scenery/palette.gd")
const Furniture = preload("res://scenery/club_furniture.gd")
const ClubSign = preload("res://scenery/club_sign.gd")
const ClubShed = preload("res://scenery/club_shed.gd")
const PavilionRidge := preload("res://scenery/pavilion_ridge.gd")
const PitChair = preload("res://scenery/pit_chair.gd")
const People = preload("res://scenery/people.gd")
const Vegetation = preload("res://scenery/vegetation.gd")
const PIT_ROOF_FACE := Color(1.0, 0.0, 1.0)
const PIT_ROOF_UNDER := Color(0.0, 1.0, 1.0)
const PIT_SLAB_FACE := Color(1.0, 1.0, 0.0)
const PIT_ZINC := Color(0.25, 0.0, 0.0)
const PIT_PLY := Color(0.25, 0.25, 0.0)
const PIT_RUBBER := Color(0.25, 0.0, 0.25)
const PIT_FOAM := Color(0.30, 0.0, 0.25)

## id → size (w × h × l, m), tier (landmark | standard | ornament), shadow, evidence. `size` is the expected bounding box
## of the built mesh within ±10 % (test). Flight-box props must stay ≤ 1.5 m tall (loader rule).
const CATALOG := {
	"pit_shelter": {size = Vector3(29.0, 3.45, 5.8), tier = "landmark", shadow = true, kind = "borrowed",
		source = "Covered pit rows 3 × 28 m (Aeromodelers of Perrine, FL) and OTOW pole barn eaves ≈ 3 m (scenery report 03)"},
	"pavilion": {size = Vector3(10.0, 4.6, 9.6), tier = "landmark", shadow = true, kind = "borrowed",
		source = "Club pavilions 6 × 9 m (Perrine) to 10 × 5 m (Tri-County), hip roof (OTOW); veranda added (report 03)"},
	"shed": {size = Vector3(3.4, 3.0, 2.9), tier = "standard", shadow = true, kind = "estimated", source = "Garden shed 3 × 2.4 m"},
	"picnic_table": {size = Vector3(1.8, 0.76, 1.6), tier = "standard", shadow = true, kind = "estimated", source = "Standard 6 ft picnic table"},
	"bench": {size = Vector3(1.8, 0.85, 0.5), tier = "ornament", shadow = true, kind = "estimated", source = "Park bench"},
	"flagpole": {size = Vector3(0.5, 8.1, 0.5), tier = "standard", shadow = false, kind = "estimated", source = "8 m club flagpole"},
	"club_sign": {size = Vector3(2.5, 2.2, 0.14), tier = "standard", shadow = true, kind = "estimated", source = "Club sign board"},
	"round_bale": {size = Vector3(1.2, 1.2, 1.2), tier = "standard", shadow = true, kind = "borrowed", source = "Round bale 1.2 m (scenery report 01, SC-12)"},
	"bale_stack": {size = Vector3(2.5, 1.85, 2.4), tier = "standard", shadow = true, kind = "estimated", source = "Big square bales 2.4 × 1.2 × 0.9 m, two high"},
	"shade_tree": {size = Vector3(18.0, 14.0, 18.0), tier = "standard", shadow = true, imported_vegetation = true, variable = true, kind = "estimated", source = "Conservative alias envelope including the 14 m downloaded club maple; actual dimensions use VegetationPlacement"},
	"sapling": {size = Vector3(3.0, 4.8, 3.1), tier = "standard", shadow = true, imported_vegetation = true, variable = true, kind = "estimated", source = "LU-22 Quaternius Standard CommonTree_1 and CommonTree_3, uniformly fitted to 3.2–4.8 m"},
	"bush": {size = Vector3(1.6, 0.85, 1.6), tier = "ornament", shadow = false, variable = true, kind = "estimated", source = "Garden shrub"},
	"flower_clump": {size = Vector3(0.45, 0.40, 0.45), tier = "ornament", shadow = false, variable = true, kind = "estimated", source = "Compact flower-border bouquet (visual estimate)"},
	"person_standing": {size = Vector3(0.65, 1.78, 0.52), tier = "ornament", shadow = true, kind = "estimated", source = "SC-HUM-07-R3 CC0 standing poses (standing02/03/04; feet apart up to 0.51 m deep); uniform adult scale; capsule radius 0.325 m unchanged"},
	"person_working": {size = Vector3(0.68, 1.78, 0.68), tier = "ornament", shadow = true, kind = "estimated", source = "SC-HUM-06 work pose at a 0.90 m pit table (largest of three outfits 0.676 × 1.663 × 0.672 m); capsule radius 0.34 m"},
	"person_sitting": {size = Vector3(0.61, 1.444, 0.75), tier = "ornament", shadow = false, kind = "estimated", source = "LU-21 Anrico sitting03; seat-contact height 0.4742 m plus 0.006 m fitting offset"},
	"person_pilot": {size = Vector3(0.67, 1.78, 0.57), tier = "ornament", shadow = true, kind = "estimated", source = "SC-HUM-01 MPFB pilots holding the owner's Radiolink T12D (0.465 m deep; 0.556 m with the SC-HUM-07-R6 weight-shift stance); uniform adult scale; capsule radius 0.335 m unchanged"},
	"avanti_cradle": {size = Vector3(0.7, 0.48, 1.63), tier = "standard", shadow = true, kind = "estimated",
		source = "Original padded trestle cradle for the gear-up Vantage Jet fleet snapshot; visual support estimate"},
	"barn": {size = Vector3(10.8, 7.5, 14.8), tier = "landmark", shadow = false, kind = "estimated", source = "Gambrel barn 10 × 14 m"},
	"silo": {size = Vector3(5.6, 15.0, 5.6), tier = "landmark", shadow = false, kind = "estimated", source = "Farm silo, 14 m min (SC-13: tall parts carry the farmstead)"},
	"farmhouse": {size = Vector3(10.0, 7.2, 8.0), tier = "standard", shadow = false, kind = "estimated", source = "Two-storey farmhouse"},
	"tractor": {size = Vector3(2.35, 2.35, 3.6), tier = "ornament", shadow = true, kind = "estimated", source = "Utility tractor"},
	"turbine": {size = Vector3(6.4, 81.6, 11.0), tier = "landmark", shadow = false, kind = "estimated",
		source = "Onshore 2–3 MW turbine, 80 m hub, 41 m blades (82 m rotor, a separate moving part); rotor 6.6 m ahead of the tower axis (SC-01 depth rule)"},
	"pylon": {size = Vector3(8.65, 30.0, 8.45), tier = "landmark", shadow = false, kind = "estimated", source = "iPoly3D CC0 transmission tower TYK3rPu7E5, uniformly fitted to 30 m"},
	"church": {size = Vector3(9.0, 32.0, 25.0), tier = "landmark", shadow = false, kind = "estimated", source = "Village church with spire"},
	"village_house": {size = Vector3(9.0, 8.0, 11.0), tier = "standard", shadow = false, variable = true, kind = "estimated", source = "Village house"},
}


## Draws prefab `id` into `kit` (local frame). Returns moving parts: [{kind, kit, pivot (local), axis, rate}] (may be empty).
static func build(id: String, kit: MeshKit, seed: int, theme: String, fitted_roofs := false, west_pit_chairs := false, pit_detail := "") -> Array:
	match id:
		"pit_shelter": return _pit_shelter(kit, seed, west_pit_chairs, pit_detail)
		"pavilion": return _pavilion(kit, seed, fitted_roofs)
		"shed": _shed(kit)
		"picnic_table": _picnic_table(kit)
		"bench": _bench(kit)
		"flagpole": return _flagpole(kit)
		"club_sign": _club_sign(kit)
		"round_bale": _round_bale(kit, seed)
		"bale_stack": _bale_stack(kit)
		"shade_tree": return Vegetation.shade_tree(kit, seed, theme)
		"bush": return Vegetation.bush(kit, seed, theme)
		"flower_clump": _flower_clump(kit, seed, theme)
		"person_standing": return People.build(kit, seed, "standing")
		"person_sitting": return People.build(kit, seed, "sitting")
		"person_working": return People.build(kit, seed, "standing")
		"person_pilot": return People.build(kit, seed, "pilot")
		"avanti_cradle": _avanti_cradle(kit)
		"barn": _barn(kit)
		"silo": _silo(kit)
		"farmhouse": _farmhouse(kit)
		"tractor": _tractor(kit)
		"turbine": return _turbine(kit, seed)
		"pylon": _pylon(kit)
		"church": _church(kit)
		"village_house": _village_house(kit, seed)
		_: push_error("scenery: unknown prefab %s" % id)
	return []


static func _c(name: String) -> Color:
	return Palette.col(name)


# ---------------- the club ----------------

## Open pole-barn pit shelter: 28 m long (X), 5 m deep (Z), roof sloping back, corrugated light steel, furniture under it.
static func _pit_shelter(k: MeshKit, seed: int, west_pit_chairs: bool, pit_detail: String) -> Array:
	var length := 28.0
	var depth := 5.0
	var front_h := 3.2
	var back_h := 2.7
	var slope := (back_h - front_h) / depth
	var roof_mid := (front_h + back_h) * 0.5 + 0.20
	var rafter_depth := 0.14
	# The sheet underside is 50 mm below the roof datum. A 50 mm purlin rests on the rafter.
	var rafter_mid := roof_mid - 0.05 - 0.05 - rafter_depth * 0.5
	# The top and exposed edges share the concrete aggregate at physical scale.
	k.block(Vector3(length + 0.6, 0.1, depth + 0.6), Vector3.ZERO, PIT_SLAB_FACE)
	# Fine saw cuts divide the existing slab without adding a raised border.
	for joint in 4:
		var joint_x := -length * 0.5 + length * (joint + 1) / 5.0
		var half_z := depth * 0.5 + 0.25
		k.quad(Vector3(joint_x - 0.007, 0.101, -half_z), Vector3(joint_x - 0.007, 0.101, half_z),
			Vector3(joint_x + 0.007, 0.101, half_z), Vector3(joint_x + 0.007, 0.101, -half_z), _c("concrete_dark"))
	for i in 9:
		var x := -length * 0.5 + i * length / 8.0
		var brace_direction := 1.0 if i < 4 else -1.0
		# Blue tags select lengthwise photographed timber only for these structural posts.
		var timber := Color(0.0, 0.0, 0.90 + 0.10 * Palette.hash01(seed, i, 31))
		for post_z: float in [-depth * 0.5 + 0.1, depth * 0.5 - 0.1]:
			var frame_h := front_h if post_z < 0.0 else back_h
			var rail_y := frame_h + 0.05
			var post_height := rail_y - 0.10 - 0.14
			_pit_shell(k, Vector3(x, 0.14, post_z), Vector2(0.16, 0.16), Vector2(0.16, 0.16), post_height, timber)
			# A raised steel standoff keeps the timber clear of standing water on the slab.
			k.box(Vector3(0.21, 0.015, 0.21), Vector3(x, 0.1075, post_z), PIT_ZINC)
			for face: float in [-1.0, 1.0]:
				_pit_post_shoe(k, x, post_z, face)
			_pit_knee_brace(k, x, rail_y - 0.10, post_z, brace_direction)
			var seat_y := rafter_mid + slope * post_z - rafter_depth * 0.5
			_pit_roof_joint(k, x, rail_y, post_z, seat_y, slope, i == 2 or i == 4 or i == 6)
		# The aisle-side hangers receive the rafter ends. The outboard tails carry the fascia and gutter.
		var tail_z := depth * 0.5 + 0.37
		var outer_z := depth * 0.5
		var inner_z := outer_z - 0.20
		_pit_rafter(k, x, rafter_mid, slope, rafter_depth, -tail_z, -outer_z, true, false)
		_pit_rafter(k, x, rafter_mid, slope, rafter_depth, -inner_z, inner_z, false, false)
		_pit_rafter(k, x, rafter_mid, slope, rafter_depth, outer_z, tail_z, false, true)
	_pit_spliced_rail(k, length, front_h + 0.05, -depth * 0.5 + 0.1, seed)
	_pit_spliced_rail(k, length, back_h + 0.05, depth * 0.5 - 0.1, seed + 1)
	# Folded standing-seam roof overhangs 0.4 m front/back and 0.3 m at the ends.
	var y0 := front_h + 0.2
	var y1 := back_h + 0.2
	var hx := length * 0.5 + 0.3
	var z0 := -depth * 0.5 - 0.4
	var z1 := depth * 0.5 + 0.4
	var yf := y0 - 0.4 * slope
	var yb := y1 + 0.4 * slope
	# Folded standing seams are part of the sheet, with sloping shoulders and a
	# closed crest. The photograph contributes finer corrugation and fasteners.
	var panels := int(roundf((2.0 * hx) / 0.75))
	var panel_width := (2.0 * hx) / float(panels)
	for panel in panels:
		var x0 := -hx + panel * panel_width
		var x1 := x0 + panel_width
		# One crest bridges adjacent panels. Each flat is emitted only once.
		var x_profile := [x0 + 0.012, x0 + 0.030, x1 - 0.030, x1 - 0.012, minf(x1 + 0.012, hx)]
		var rise_profile := [0.028, 0.0, 0.0, 0.028, 0.028]
		if panel == 0:
			x_profile.push_front(x0)
			rise_profile.push_front(0.028)
		for section in x_profile.size() - 1:
			var left_x: float = x_profile[section]
			var right_x: float = x_profile[section + 1]
			var left_rise: float = rise_profile[section]
			var right_rise: float = rise_profile[section + 1]
			k.quad(Vector3(left_x, yf + left_rise, z0), Vector3(left_x, yb + left_rise, z1),
				Vector3(right_x, yb + right_rise, z1), Vector3(right_x, yf + right_rise, z0), PIT_ROOF_FACE)
	k.quad(Vector3(-hx, yf - 0.05, z0), Vector3(hx, yf - 0.05, z0),
		Vector3(hx, yb - 0.05, z1), Vector3(-hx, yb - 0.05, z1), PIT_ROOF_UNDER)
	for purlin_z: float in [-1.55, 0.0, 1.55]:
		var purlin_y := roof_mid + slope * purlin_z - 0.075
		var saved := k.xf
		k.xf = saved * Transform3D(Basis(Vector3.RIGHT, -atan(slope)), Vector3(0, purlin_y, purlin_z))
		k.box(Vector3(length + 0.14, 0.05, 0.10), Vector3.ZERO, Color(0.81, 0.0, 0.0), true)
		k.xf = saved
	# Fascia butt joints land on the rafter tails. Both the exterior face and lower return are visible.
	for bay in 8:
		var left := -hx if bay == 0 else -length * 0.5 + bay * length / 8.0 + 0.002
		var right := hx if bay == 7 else -length * 0.5 + (bay + 1) * length / 8.0 - 0.002
		var timber := Color(0.72 + 0.22 * Palette.hash01(seed, bay, 81), 0.0, 0.0)
		k.box(Vector3(right - left, 0.218, 0.036), Vector3((left + right) * 0.5, yf - 0.111, z0 + 0.018), timber, true)
	var gutter_col := PIT_ZINC
	# Folded front drip lip conceals the open sheet edge above the timber fascia.
	k.quad(Vector3(hx, yf - 0.045, z0 - 0.003), Vector3(-hx, yf - 0.045, z0 - 0.003),
		Vector3(-hx, yf + 0.018, z0 - 0.003), Vector3(hx, yf + 0.018, z0 - 0.003), gutter_col)
	# Three thin folded steel strips form an open low-side gutter, not a solid rail.
	var outlet_x := length * 0.5 - 0.04
	var gutter_z := z1 + 0.04
	var bottom_limits := [-hx, -outlet_x - 0.045, -outlet_x + 0.045,
		outlet_x - 0.045, outlet_x + 0.045, hx]
	for segment in 3:
		var start_x: float = bottom_limits[segment * 2]
		var stop_x: float = bottom_limits[segment * 2 + 1]
		_pit_gutter_bottom(k, start_x, stop_x, yb - 0.135, gutter_z - 0.065, gutter_z + 0.065)
	# Narrow bottom rails leave two 90 mm square outlet holes, one at each end.
	for side: float in [-1.0, 1.0]:
		for rail_z: float in [-0.055, 0.055]:
			_pit_gutter_bottom(k, side * outlet_x - 0.045, side * outlet_x + 0.045,
				yb - 0.135, gutter_z + rail_z - 0.01, gutter_z + rail_z + 0.01)
	for lip: float in [-0.065, 0.065]:
		var z := gutter_z + lip
		_pit_sheet(k, Vector3(-hx, yb - 0.135, z), Vector3(hx, yb - 0.135, z),
			Vector3(hx, yb - 0.030, z), Vector3(-hx, yb - 0.030, z))
		_pit_gutter_bottom(k, -hx, hx, yb - 0.030, minf(z, z - lip * 0.22), maxf(z, z - lip * 0.22))
	# Rake caps fold over the sheet and down both exposed ends. The channels
	# terminate at outlet/downpipe assemblies attached to the back corner posts.
	for side: float in [-1.0, 1.0]:
		var outer_x := side * hx
		var inner_x := side * (hx - 0.10)
		if side > 0.0:
			k.quad(Vector3(inner_x, yf + 0.035, z0), Vector3(inner_x, yb + 0.035, z1),
				Vector3(outer_x, yb + 0.035, z1), Vector3(outer_x, yf + 0.035, z0), gutter_col)
			k.quad(Vector3(outer_x + 0.003, yf - 0.065, z0), Vector3(outer_x + 0.003, yf + 0.035, z0),
				Vector3(outer_x + 0.003, yb + 0.035, z1), Vector3(outer_x + 0.003, yb - 0.065, z1), gutter_col)
		else:
			k.quad(Vector3(outer_x, yf + 0.035, z0), Vector3(outer_x, yb + 0.035, z1),
				Vector3(inner_x, yb + 0.035, z1), Vector3(inner_x, yf + 0.035, z0), gutter_col)
			k.quad(Vector3(outer_x - 0.003, yb - 0.065, z1), Vector3(outer_x - 0.003, yb + 0.035, z1),
				Vector3(outer_x - 0.003, yf + 0.035, z0), Vector3(outer_x - 0.003, yf - 0.065, z0), gutter_col)
		_pit_sheet(k, Vector3(outer_x, yb - 0.135, gutter_z - 0.065), Vector3(outer_x, yb - 0.135, gutter_z + 0.065),
			Vector3(outer_x, yb - 0.030, gutter_z + 0.065), Vector3(outer_x, yb - 0.030, gutter_z - 0.065))
		var pipe_x := side * outlet_x
		var pipe_z := depth * 0.5 + 0.04
		_square_downpipe(k, pipe_x, pipe_z, yb - 0.135, gutter_z, PIT_ZINC)
		for band_y: float in [0.85, 2.15]:
			# A pressed clip wraps three faces of the downpipe and screws into the post.
			var clip_z := pipe_z + 0.035
			var post_face := depth * 0.5 - 0.019
			_pit_face_quad(k, pipe_x, band_y, clip_z, 0.074, 0.032, 1.0, PIT_ZINC)
			for edge: float in [-1.0, 1.0]:
				var edge_x := pipe_x + edge * 0.037
				var a := Vector3(edge_x, band_y - edge * 0.016, clip_z)
				var b := Vector3(edge_x, band_y + edge * 0.016, clip_z)
				var reach := Vector3.FORWARD * (clip_z - post_face)
				k.quad(b, a, a + reach, b + reach, PIT_ZINC)
				_pit_face_quad(k, edge_x + edge * 0.012, band_y, post_face, 0.024, 0.032, 1.0, PIT_ZINC)
	# Furniture under the roof: tables along the back, stands, boxes, chairs, coolers. Seeded variety.
	for i in 6:
		var tx := -length * 0.5 + 2.4 + i * 4.6
		var service := "charger" if i == 1 else "fuel" if i == 4 else ""
		_pit_table(k, Vector3(tx, 0.1, depth * 0.5 - 1.1), seed * 31 + i, service, pit_detail)
	for i in 5:
		var cx := -length * 0.5 + 4.2 + i * 5.3 + (Palette.hash01(seed, i, 7) - 0.5) * 1.2
		if Palette.hash01(seed, i, 3) < 0.75:
			var at := Vector3(cx, 0.1, -0.4 + Palette.hash01(seed, i, 5) * 0.8)
			var yaw := Palette.hash01(seed, i, 9) * 1.2 - 0.6
			if west_pit_chairs and i == 2:
				yaw = 0.0 # Face the runway across the open side of the shelter.
			elif west_pit_chairs and i == 3:
				at = Vector3(2.2, 0.1, 1.0) # Tuck the seat beneath the worktop.
				yaw = PI
			PitChair.build(k, at, yaw, seed + i, pit_detail)
		if Palette.hash01(seed, i, 11) < 0.45:
			var cool: Color = Palette.pick([_c("cooler_blue"), _c("cooler_red"), _c("cooler_white")], seed, i)
			var base := Vector3(cx + 1.2, 0.1, 0.9)
			_pit_shell(k, base, Vector2(0.54, 0.32), Vector2(0.59, 0.37), 0.36, cool.darkened(0.12))
			k.block(Vector3(0.60, 0.06, 0.38), base + Vector3.UP * 0.36, Color("#b4b1a3"), Color("#d3d0c1"))
			_pit_face_quad(k, base.x, base.y + 0.33, base.z - 0.188, 0.095, 0.026, -1, _c("box_black"))
	# Carry cases sit beside the aircraft; the fuel and charging equipment lives on the service benches.
	for i in 3:
		var bx := -length * 0.5 + 6.0 + i * 8.5
		var case_color: Color = Palette.pick([_c("box_black"), Color("#97623f"), Color("#5c6259")], seed, i, 1)
		var saved := k.xf
		var yaw := lerpf(-0.22, 0.22, Palette.hash01(seed, i, 6))
		k.xf = saved * Transform3D(Basis(Vector3.UP, yaw), Vector3(bx, 0.1, -1.4))
		_pit_field_case(k, Vector3.ZERO, Vector3(0.75, 0.32, 0.32), case_color)
		k.xf = saved
	return []


## Stamped cheeks carry the timber above the sole plate. The section under the end grain
## shows through the gap from either side. The shallow domed through-bolt catches a glint.
static func _pit_post_shoe(k: MeshKit, x: float, post_z: float, face: float) -> void:
	var saved := k.xf
	k.xf = saved * Transform3D(Basis(Vector3.RIGHT * face, Vector3.UP, Vector3.BACK * face), Vector3(x, 0, post_z))
	var z := 0.084
	k.poly(PackedVector3Array([
		Vector3(-0.079, 0.115, z), Vector3(0.079, 0.115, z), Vector3(0.079, 0.23, z),
		Vector3(0.047, 0.275, z), Vector3(-0.047, 0.275, z), Vector3(-0.079, 0.23, z),
	]), PIT_ZINC)
	k.quad(Vector3(0.079, 0.115, z), Vector3(0.079, 0.115, -z),
		Vector3(0.079, 0.14, -z), Vector3(0.079, 0.14, z), PIT_ZINC)
	var bolt := Vector3(0, 0.23, z)
	for side in 6:
		var a := TAU * float(side) / 6.0
		var b := TAU * float(side + 1) / 6.0
		k.tri(bolt + Vector3(cos(a), sin(a), 0) * 0.015,
			bolt + Vector3(cos(b), sin(b), 0) * 0.015, bolt + Vector3.BACK * 0.007, PIT_ZINC)
	k.xf = saved


## Thin folded steel has a visible face on each side, including from below the eaves.
static func _pit_sheet(k: MeshKit, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	k.quad(a, b, c, d, PIT_ZINC)
	k.quad(d, c, b, a, PIT_ZINC)


static func _pit_gutter_bottom(k: MeshKit, left: float, right: float, y: float, back: float, front: float) -> void:
	_pit_sheet(k, Vector3(left, y, back), Vector3(left, y, front), Vector3(right, y, front), Vector3(right, y, back))


## Mating bevels join four lengths of sawn timber above the alternate posts.
static func _pit_spliced_rail(k: MeshKit, length: float, y: float, z: float, seed: int) -> void:
	for member in 4:
		var left := -length * 0.5 + member * length * 0.25
		var right := left + length * 0.25
		var left_bevel := 0.19 if member > 0 else 0.0
		var right_bevel := 0.19 if member < 3 else 0.0
		left += 0.0015 if member > 0 else -0.08
		right -= 0.0015 if member < 3 else -0.08
		var a := Vector3(left + left_bevel, y - 0.10, z - 0.10)
		var b := Vector3(right + right_bevel, y - 0.10, z - 0.10)
		var c := Vector3(right - right_bevel, y + 0.10, z - 0.10)
		var d := Vector3(left - left_bevel, y + 0.10, z - 0.10)
		var width := Vector3.BACK * 0.20
		var timber := Color(0.73 + 0.24 * Palette.hash01(seed, member, 83), 0, 0)
		k.quad(d, c, b, a, timber)
		k.quad(a + width, b + width, c + width, d + width, timber)
		k.quad(a, b, b + width, a + width, timber)
		k.quad(d + width, c + width, c, d, timber)
		k.quad(a + width, d + width, d, a, timber)
		k.quad(b, c, c + width, b + width, timber)


## Plumb-cut stock. The main span and the two tails terminate at the rail faces.
static func _pit_rafter(k: MeshKit, x: float, mid_y: float, slope: float, depth: float,
		z0: float, z1: float, cap_start: bool, cap_end: bool) -> void:
	var half_width := Vector3.RIGHT * 0.07
	var height := Vector3.UP * depth
	var a := Vector3(x, mid_y + slope * z0 - depth * 0.5, z0) - half_width
	var b := a + half_width * 2.0
	var c := b + Vector3(0, slope, 1) * (z1 - z0)
	var d := c - half_width * 2.0
	var timber := Color(0.0, 0.77, 0.0)
	k.quad(a, b, c, d, timber)
	k.quad(d + height, c + height, b + height, a + height, timber)
	k.quad(a, d, d + height, a + height, timber)
	k.quad(c, b, b + height, c + height, timber)
	if cap_start:
		k.quad(b, a, a + height, b + height, timber)
	if cap_end:
		k.quad(d, c, c + height, d + height, timber)


## The heel is plumb against the post and the toe is cut level to the rail soffit.
static func _pit_knee_brace(k: MeshKit, x: float, soffit_y: float, z: float, direction: float) -> void:
	var saved := k.xf
	k.xf = saved * Transform3D(Basis.from_scale(Vector3(direction, 1, 1)), Vector3(x, soffit_y, z))
	var a := Vector3(0.08, -0.70, 0.055)
	var b := Vector3(0.62, 0.0, 0.055)
	var c := Vector3(0.48, 0.0, 0.055)
	var d := Vector3(0.08, -0.518, 0.055)
	var width := Vector3.FORWARD * 0.11
	var timber := Color(1.0, 0.5, 0.0) if direction > 0.0 else Color(0.0, 0.5, 1.0)
	k.quad(a, b, c, d, timber)
	k.quad(d + width, c + width, b + width, a + width, timber)
	k.quad(a + width, b + width, b, a, timber)
	k.quad(d, c, c + width, d + width, timber)
	k.xf = saved


static func _pit_roof_joint(k: MeshKit, x: float, y: float, post_z: float, seat_y: float, slope: float, spliced: bool) -> void:
	var outward := -1.0 if post_z < 0.0 else 1.0
	var plate_z := post_z + outward * 0.103
	if spliced:
		# The steel fishplate spans the splice with a fixing in each timber.
		_pit_face_quad(k, x, y, plate_z, 0.42, 0.105, outward, PIT_ZINC)
		for dx: float in [-0.155, 0.155]:
			_pit_face_quad(k, x + dx, y, plate_z + outward * 0.002, 0.023, 0.023, outward, _c("steel_dark"))
	else:
		# A drawbore peg marks the housed post tenon on the exterior face.
		var peg := Vector3(x, y - 0.045, post_z + outward * 0.101)
		var side := Vector3.RIGHT * outward * 0.013
		var up := Vector3.UP * 0.013
		k.quad(peg - side, peg - up, peg + side, peg + up, _c("wood_dark"))
	# A folded hanger wraps beneath the rafter and rises along its sides in the aisle.
	var across := Vector3.RIGHT * -outward * 0.073
	var near := Vector3(x, seat_y - outward * 0.101 * slope - 0.002, post_z - outward * 0.101)
	var far := near + Vector3(0, slope, 1) * -outward * 0.13
	k.quad(near - across, near + across, far + across, far - across, PIT_ZINC)
	k.quad(near - across, far - across, far - across + Vector3.UP * 0.045, near - across + Vector3.UP * 0.12, PIT_ZINC)
	k.quad(far + across, near + across, near + across + Vector3.UP * 0.12, far + across + Vector3.UP * 0.045, PIT_ZINC)


static func _pit_face_quad(k: MeshKit, x: float, y: float, z: float,
		width: float, height: float, outward: float, color: Color) -> void:
	var left := x - width * 0.5
	var right := x + width * 0.5
	var bottom := y - height * 0.5
	var top := y + height * 0.5
	if outward < 0.0:
		k.quad(Vector3(right, bottom, z), Vector3(left, bottom, z),
			Vector3(left, top, z), Vector3(right, top, z), color)
	else:
		k.quad(Vector3(left, bottom, z), Vector3(right, bottom, z),
			Vector3(right, top, z), Vector3(left, top, z), color)


## A square throat feeds one folded rectangular leader. Each elbow shares a miter ring
## with the adjacent run. The shoe opens beyond the slab.
static func _square_downpipe(k: MeshKit, x: float, z: float, gutter_y: float, gutter_z: float, metal: Color) -> void:
	var centres := PackedVector3Array([
		Vector3(x, gutter_y, gutter_z), Vector3(x, gutter_y - 0.16, z),
		Vector3(x, 0.20, z), Vector3(x, 0.17, z + 0.40)])
	var previous := PackedVector3Array()
	for i in centres.size():
		var cross_z := Vector3.BACK * 0.045
		var cross_x := Vector3.RIGHT * (0.045 if i == 0 else 0.034)
		if i > 0:
			var incoming := (centres[i] - centres[i - 1]).normalized().cross(Vector3.RIGHT)
			var miter := incoming
			if i < centres.size() - 1:
				var outgoing := (centres[i + 1] - centres[i]).normalized().cross(Vector3.RIGHT)
				miter = (incoming + outgoing).normalized()
			cross_z = miter * (0.032 / miter.dot(incoming))
		var ring := PackedVector3Array([centres[i] - cross_x - cross_z, centres[i] + cross_x - cross_z,
			centres[i] + cross_x + cross_z, centres[i] - cross_x + cross_z])
		if i > 0:
			for face in 4:
				var next := (face + 1) % 4
				k.quad(previous[face], previous[next], ring[next], ring[face], metal)
				if i == centres.size() - 1:
					k.quad(ring[face], ring[next], previous[next], previous[face], _c("steel_dark"))
		previous = ring


static func _pit_table(k: MeshKit, at: Vector3, seed: int, service: String = "", pit_detail := "") -> void:
	# Extruded ply edge with a planed arris on the side where pilots lean over.
	var profile := PackedVector2Array([
		Vector2(-0.4, 0.768), Vector2(-0.4, 0.792), Vector2(-0.39, 0.8),
		Vector2(0.4, 0.8), Vector2(0.4, 0.768)])
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for p: Vector2 in profile:
		left.append(at + Vector3(-1.2, p.y, p.x))
		right.append(at + Vector3(1.2, p.y, p.x))
	for i in profile.size():
		var next := (i + 1) % profile.size()
		k.quad(left[i], left[next], right[next], right[i], PIT_PLY)
	k.poly(right, PIT_PLY)
	left.reverse()
	k.poly(left, PIT_PLY)
	for sx: float in [-1.1, 1.1]:
		for sz: float in [-0.32, 0.32]:
			_pit_shell(k, at + Vector3(sx, 0, sz), Vector2(0.045, 0.049), Vector2(0.06, 0.06), 0.768, PIT_ZINC)
	for side: float in [-1.0, 1.0]:
		_pit_face_quad(k, at.x, at.y + 0.736, at.z + side * 0.344, 2.18, 0.062, side, PIT_ZINC)
	if pit_detail in ["standard", "detailed"]:
		# Stretcher rail and triangular corner gussets below the worktop.
		for side: float in [-1.0, 1.0]:
			k.beam(at + Vector3(-1.1, 0.26, side*0.32), at + Vector3(1.1, 0.26, side*0.32), 0.029, PIT_ZINC)
			if pit_detail == "detailed":
				for end: float in [-1.0, 1.0]:
					k.beam(at + Vector3(end*1.1, 0.48, side*0.32), at + Vector3(end*0.84, 0.74, side*0.32), 0.022, PIT_ZINC)
	var surface := at + Vector3.UP * 0.8
	if service == "charger" or Palette.hash01(seed, 1) > 0.82:
		# Cut mat leaves a border of exposed wood and leaves both ends free for tools.
		_pit_bench_patch(k, surface + Vector3.UP * 0.001, 1.46, 0.62, PIT_RUBBER)
	if Palette.hash01(seed, 2) < 0.7:
		_pit_cradle(k, surface + Vector3.LEFT * 0.5)
		_pit_cradle(k, surface + Vector3.RIGHT * 0.5)
	if Palette.hash01(seed, 3) < 0.6:
		# A cork sanding block wrapped in a strip of ochre abrasive paper.
		var block := surface + Vector3(0.8, 0, 0.15)
		k.block(Vector3(0.145, 0.042, 0.073), block, _c("wood_light"), Color("#9b744d"))
		_pit_bench_patch(k, block + Vector3.UP * 0.0425, 0.087, 0.073, Color("#754e37"))
	elif Palette.hash01(seed, 4) < 0.5:
		# A clipped preflight sheet occupies one free bench corner.
		var saved := k.xf
		k.xf = saved * Transform3D(Basis(Vector3.UP, -0.14), surface + Vector3(-0.88, 0, 0.16))
		_pit_bench_patch(k, Vector3.UP * 0.003, 0.215, 0.30, Color("#74583d"))
		_pit_bench_patch(k, Vector3.UP * 0.0038, 0.195, 0.278, Color("#d7d3bf"))
		_pit_bench_patch(k, Vector3(0, 0.006, 0.126), 0.095, 0.024, PIT_ZINC)
		for mark in 3:
			_pit_bench_patch(k, Vector3(-0.018, 0.0044, 0.065 - mark * 0.036),
				0.112 - 0.011 * mark, 0.003, Color("#6c7270"))
		k.xf = saved
	match service:
		"charger":
			_battery_charger(k, surface, seed)
		"fuel":
			_fuel_jug(k, surface, seed)


## Thin material lying on a worktop, measured across X and Z.
static func _pit_bench_patch(k: MeshKit, at: Vector3, width: float, depth: float, color: Color) -> void:
	var x := Vector3.RIGHT * width * 0.5
	var z := Vector3.BACK * depth * 0.5
	k.quad(at - x - z, at - x + z, at + x + z, at + x - z, color)


## On the service bench the mesh datum is at 1.12 m, but the Stik belly meets the two pads at 1.161–1.163 m.
static func _pit_cradle(k: MeshKit, at: Vector3) -> void:
	var left := at + Vector3.LEFT * 0.15
	var right := at + Vector3.RIGHT * 0.15
	var shoulder := Vector3.RIGHT * 0.034
	var z := [-0.25, -0.09, 0.09, 0.25]
	var heights := [0.28, 0.262, 0.262, 0.28]
	for i in 3:
		var a := Vector3(0, heights[i], z[i] * 0.84)
		var b := Vector3(0, heights[i + 1], z[i + 1] * 0.84)
		k.quad(left + shoulder + a, left + shoulder + b, right - shoulder + b, right - shoulder + a, PIT_FOAM)
		var foot_a := Vector3(0, 0, z[i])
		var foot_b := Vector3(0, 0, z[i + 1])
		k.quad(left + foot_a, left + foot_b, left + shoulder + b, left + shoulder + a, PIT_FOAM)
		k.quad(right + foot_b, right + foot_a, right - shoulder + a, right - shoulder + b, PIT_FOAM)
	for side: float in [-1.0, 1.0]:
		var bottom := Vector3(0, 0, 0.25 * side)
		var top := Vector3(0, 0.28, 0.21 * side)
		var width := Vector3.RIGHT * side
		k.quad(at + bottom - width * 0.15, at + bottom + width * 0.15,
			at + top + width * 0.116, at + top - width * 0.116, PIT_FOAM)


static func _pit_field_case(k: MeshKit, at: Vector3, size: Vector3, color: Color) -> void:
	var split := size.y * 0.74
	var rim := Vector2(size.x, size.z)
	_pit_shell(k, at, rim - Vector2(0.035, 0.035), rim, split, color)
	k.block(Vector3(size.x + 0.012, size.y - split, size.z + 0.012), at + Vector3.UP * split, color.darkened(0.18))
	var front := at.z - size.z * 0.5 - 0.008
	for side: float in [-1.0, 1.0]:
		_pit_face_quad(k, at.x + side * size.x * 0.32, at.y + split, front, 0.032, 0.063, -1, PIT_ZINC)
	_pit_face_quad(k, at.x, at.y + split * 0.75, front + 0.005, 0.18, 0.048, -1, _c("box_black"))
	k.box(Vector3(0.16, 0.018, 0.022), Vector3(at.x, at.y + split * 0.75 + 0.013, front - 0.004), PIT_RUBBER)


## Four outer faces. A lid or worktop closes the top; the floor closes the bottom.
static func _pit_shell(k: MeshKit, base: Vector3, foot: Vector2, rim: Vector2, height: float, color: Color) -> void:
	var corners := [Vector2(-0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, -0.5)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		k.quad(base + Vector3(a.x * foot.x, 0, a.y * foot.y), base + Vector3(b.x * foot.x, 0, b.y * foot.y),
			base + Vector3(b.x * rim.x, height, b.y * rim.y), base + Vector3(a.x * rim.x, height, a.y * rim.y), color)


## Compact charger and LiPo pack, kept in the gap between the table's two foam cradles.
static func _battery_charger(k: MeshKit, at: Vector3, seed: int) -> void:
	var case: Color = Palette.pick([_c("box_black"), _c("steel_dark")], seed, 17)
	k.block(Vector3(0.27, 0.14, 0.22), at, case, _c("steel"))
	k.block(Vector3(0.11, 0.045, 0.014), at + Vector3(-0.03, 0.065, -0.116), _c("fabric_green"))
	k.block(Vector3(0.022, 0.026, 0.014), at + Vector3(0.07, 0.04, -0.116), _c("fuel_red"))
	k.block(Vector3(0.022, 0.026, 0.014), at + Vector3(0.10, 0.04, -0.116), _c("fuel_green"))
	var pack := at + Vector3(0.235, 0, 0.01)
	k.block(Vector3(0.14, 0.08, 0.13), pack, _c("box_black"), _c("tablecloth"))
	k.beam(at + Vector3(0.13, 0.09, 0.02), pack + Vector3(-0.07, 0.06, -0.025), 0.009, _c("fuel_red"))
	k.beam(at + Vector3(0.13, 0.075, 0.04), pack + Vector3(-0.07, 0.045, 0.005), 0.009, _c("steel_dark"))


## Small moulded fuel can with a raised handle, filler neck and cap.
static func _fuel_jug(k: MeshKit, at: Vector3, seed: int) -> void:
	var body: Color = Palette.pick([_c("fuel_red"), _c("fuel_green")], seed, 29)
	k.block(Vector3(0.16, 0.19, 0.13), at, body, body.darkened(0.1))
	var left := at + Vector3(-0.045, 0.17, 0.02)
	var right := at + Vector3(0.045, 0.17, 0.02)
	k.beam(left, left + Vector3(0, 0.09, 0), 0.016, body.darkened(0.1))
	k.beam(right, right + Vector3(0, 0.09, 0), 0.016, body.darkened(0.1))
	k.beam(left + Vector3(0, 0.09, 0), right + Vector3(0, 0.09, 0), 0.016, body)
	var neck := at + Vector3(0.035, 0.19, -0.025)
	k.cylinder(0.023, 0.023, 0.035, 8, neck, body.lightened(0.12))
	k.cylinder(0.031, 0.031, 0.012, 8, neck + Vector3(0, 0.035, 0), _c("wood_light"))


## The club pavilion: white walls with windows and a door, hip roof, veranda toward the field (−Z).
static func _pavilion(k: MeshKit, seed: int, fitted_roofs: bool) -> Array:
	var w := 9.0
	var d := 6.0
	var h := 2.7
	k.block(Vector3(w + 1.0, 0.15, d + 3.6), Vector3(0, 0, -1.3), _c("concrete"), _c("concrete"))
	# Two fine joints break the broad porch slab into realistic pours.
	for joint_x: float in [-1.7, 1.7]:
		k.block(Vector3(0.012, 0.003, 2.7), Vector3(joint_x, 0.15, -4.55), _c("concrete_dark"))
	k.block(Vector3(w, h, d), Vector3(0, 0.15, 0), _c("wall_white"))
	k.block(Vector3(w + 0.04, 0.3, d + 0.04), Vector3(0, 0.15, 0), _c("concrete_dark")) # plinth
	for sx: float in [-1.0, 1.0]: # corner trims
		for sz: float in [-1.0, 1.0]:
			k.block(Vector3(0.14, h, 0.14), Vector3(sx * w * 0.5, 0.15, sz * d * 0.5), _c("trim"))
	var f := -d * 0.5 - 0.02
	_window(k, Vector3(-2.8, 1.05, f), 1.5, 1.05, false, true)
	_window(k, Vector3(2.8, 1.05, f), 1.5, 1.05, false, true)
	_door(k, Vector3(0, 0.15, f), 1.0, 2.1, _c("door_green"), false, true)
	# Flush, slightly wider concrete threshold at the existing entry.
	k.block(Vector3(1.14, 0.035, 0.16), Vector3(0, 0.15, f - 0.06), _c("concrete_dark"))
	var rear_z := d * 0.5 + 0.02
	_window(k, Vector3(-2.2, 1.3, rear_z), 1.0, 0.7, true, true)
	_window(k, Vector3(2.2, 1.3, rear_z), 1.0, 0.7, true, true)
	var saved := k.xf
	for side: float in [-1.0, 1.0]: # side windows: rotate the frame
		k.xf = saved * Transform3D(Basis(Vector3.UP, side * PI / 2.0), Vector3.ZERO)
		_window(k, Vector3(0, 1.1, -w * 0.5 - 0.02), 1.2, 0.9, false, true)
	k.xf = saved
	_pavilion_wall_course(k, w, d)
	k.hip_roof(w, d, h + 0.15, 1.8, 0.5, _c("roof_slate"))
	# A fitted roof owns the visible stone courses. Its bedding stays in the cell for shadows.
	PavilionRidge.build(seed, func(a: Vector3, b: Vector3, c: Vector3, d_: Vector3, shade: float, _wing: int) -> void:
		k.quad(a, b, c, d_, _c("roof_slate").lightened(0.115 + 0.055 * shade)), fitted_roofs)
	_pavilion_eaves(k, w, d)
	# veranda: mono-pitch roof on four posts in front
	var vz0 := -d * 0.5
	var vz1 := -d * 0.5 - 3.0
	for x: float in [-4.2, -1.4, 1.4, 4.2]:
		var z := vz1 + 0.15
		_pit_shell(k, Vector3(x, 0.15, z), Vector2(0.20, 0.20), Vector2(0.20, 0.20), 0.18, _c("trim").darkened(0.10))
		_pit_shell(k, Vector3(x, 0.33, z), Vector2(0.20, 0.20), Vector2(0.14, 0.14), 0.028, _c("trim"))
		_pit_shell(k, Vector3(x, 0.358, z), Vector2(0.14, 0.14), Vector2(0.14, 0.14), 2.03, _c("trim"))
		_pit_shell(k, Vector3(x, 2.388, z), Vector2(0.14, 0.14), Vector2(0.21, 0.21), 0.06, _c("trim"))
		k.box(Vector3(0.23, 0.04, 0.23), Vector3(x, 2.468, z), _c("trim"), true)
	k.quad(Vector3(-w * 0.5 - 0.2, 2.62, vz1 - 0.2), Vector3(-w * 0.5 - 0.2, 2.95, vz0), Vector3(w * 0.5 + 0.2, 2.95, vz0),
		Vector3(w * 0.5 + 0.2, 2.62, vz1 - 0.2), _c("roof_metal_dark"))
	k.quad(Vector3(-w * 0.5 - 0.2, 2.58, vz1 - 0.2), Vector3(w * 0.5 + 0.2, 2.58, vz1 - 0.2), Vector3(w * 0.5 + 0.2, 2.91, vz0),
		Vector3(-w * 0.5 - 0.2, 2.91, vz0), _c("wood_light"))
	# Folded laps meet the fitted corrugated metal skin, 18 mm above the carrier.
	for i in 12:
		var x := -4.18 + float(i) * 0.76
		var toe := Vector3(x, 2.639, vz1 - 0.198)
		var run := Vector3(0, 0.33, 3.198)
		var a := toe - Vector3.RIGHT * 0.021
		var b := toe + Vector3.UP * 0.019
		var c := toe + Vector3.RIGHT * 0.021
		var seam := _c("roof_metal_dark").lightened(0.12)
		k.quad(a, a + run, b + run, b, seam)
		k.quad(b, b + run, c + run, c, seam)
		k.tri(a, b, c, seam)
	# The veranda's front fascia and slim side barge trim close the exposed sheet edges.
	k.beam(Vector3(-4.62, 2.64, vz1 - 0.16), Vector3(4.62, 2.64, vz1 - 0.16), 0.08, _c("wood_light"))
	for side: float in [-1.0, 1.0]:
		k.beam(Vector3(side * 4.62, 2.62, vz1 - 0.16), Vector3(side * 4.62, 2.95, vz0 + 0.08), 0.055, _c("wood_light"))
	k.beam(Vector3(-w * 0.5 - 0.2, 2.55, vz1 + 0.15), Vector3(w * 0.5 + 0.2, 2.55, vz1 + 0.15), 0.14, _c("trim"))
	# railing between the posts, open at the steps in the middle
	for seg: Array in [[-4.2, -1.4], [1.4, 4.2]]:
		k.box(Vector3(seg[1] - seg[0] - 0.14, 0.08, 0.055), Vector3((seg[0] + seg[1]) * 0.5, 0.295, vz1 + 0.15), _c("trim"), true)
		k.beam(Vector3(seg[0], 0.95, vz1 + 0.15), Vector3(seg[1], 0.95, vz1 + 0.15), 0.06, _c("trim"))
		for i in 6:
			var x: float = lerpf(seg[0], seg[1], (i + 0.5) / 6.0)
			_pit_shell(k, Vector3(x, 0.335, vz1 + 0.15), Vector2(0.04, 0.04), Vector2(0.04, 0.04), 0.585, _c("trim"))
	# a bench against the front wall
	var bs := k.xf
	k.xf = bs * Transform3D(Basis.IDENTITY, Vector3(-2.8, 0.15, -d * 0.5 - 0.5))
	_bench(k)
	k.xf = bs
	return []


static func _pavilion_eaves(k: MeshKit, w: float, d: float) -> void:
	var fascia := _c("trim").darkened(0.18)
	var soffit := _c("trim").darkened(0.09)
	# Mitered fascia and boxed soffits run back to the wall from the slate drip edge.
	var rim := [Vector3(-4.98, 2.73, -3.48), Vector3(4.98, 2.73, -3.48),
		Vector3(4.98, 2.73, 3.444), Vector3(-4.98, 2.73, 3.444)]
	for i in 4:
		var a: Vector3 = rim[i]
		var b: Vector3 = rim[(i + 1) % 4]
		var wall_a := Vector3(signf(a.x) * w * 0.5, a.y, signf(a.z) * d * 0.5)
		var wall_b := Vector3(signf(b.x) * w * 0.5, b.y, signf(b.z) * d * 0.5)
		k.quad(b, a, a + Vector3.UP * 0.121, b + Vector3.UP * 0.121, fascia)
		k.quad(a, b, wall_b, wall_a, soffit)
	# Folded metal rear gutter, with open outlet slots directly above both rear leaders.
	var metal := _c("steel")
	var xl := -4.95
	var xr := 4.95
	var rear := 3.53
	var front := 3.445
	var bed := 2.744
	for z: float in [front, rear]:
		var top := 2.83 if z == rear else 2.856
		var a := Vector3(xl, bed, z)
		var b := Vector3(xr, bed, z)
		k.quad(a, b, Vector3(xr, top, z), Vector3(xl, top, z), metal)
		k.quad(b, a, Vector3(xl, top, z), Vector3(xr, top, z), metal)
	for span: Vector2 in [Vector2(xl, -4.325), Vector2(-4.235, 4.235), Vector2(4.325, xr)]:
		var a := Vector3(span.x, bed, rear)
		var b := Vector3(span.y, bed, rear)
		var c := Vector3(span.y, bed, front)
		var e := Vector3(span.x, bed, front)
		k.quad(a, b, c, e, metal)
		k.quad(e, c, b, a, metal)
	var saved := k.xf
	for side: float in [-1.0, 1.0]:
		var x := side * 4.28
		var cap_x := side * xr
		var a := Vector3(cap_x, bed, front)
		var b := Vector3(cap_x, bed, rear)
		var c := Vector3(cap_x, 2.83, rear)
		var e := Vector3(cap_x, 2.856, front)
		k.quad(a, b, c, e, metal)
		k.quad(e, c, b, a, metal)
		k.xf = saved.translated_local(Vector3.UP * 0.055)
		_square_downpipe(k, x, 3.09, bed - 0.055, (front + rear) * 0.5, metal)
		k.xf = saved
		for height: float in [0.60, 2.10]:
			# A U-shaped strap folds back to the wall at both ears.
			var strap := _c("steel_dark")
			var rise := Vector3(0, 0.03, 0)
			var l := Vector3(x - 0.04, height, 3.127)
			var r := Vector3(x + 0.04, height, 3.127)
			var tail := Vector3.FORWARD * 0.126
			k.quad(l, r, r + rise, l + rise, strap)
			k.quad(l + tail, l, l + rise, l + tail + rise, strap)
			k.quad(r, r + tail, r + tail + rise, r + rise, strap)


## A binding course separates the pavilion wall from its concrete plinth.
static func _pavilion_wall_course(k: MeshKit, w: float, d: float) -> void:
	var y0 := 0.49
	var y1 := 0.63
	var color := _c("wall_white").darkened(0.09)
	var x0 := -w * 0.5 + 0.1
	var x1 := w * 0.5 - 0.1
	var z_front := -d * 0.5 - 0.006
	var z_back := d * 0.5 + 0.006
	k.quad(Vector3(x1, y0, z_front), Vector3(x0, y0, z_front), Vector3(x0, y1, z_front), Vector3(x1, y1, z_front), color)
	k.quad(Vector3(x0, y0, z_back), Vector3(x1, y0, z_back), Vector3(x1, y1, z_back), Vector3(x0, y1, z_back), color)
	var z0 := -d * 0.5 + 0.1
	var z1 := d * 0.5 - 0.1
	var x_left := -w * 0.5 - 0.006
	var x_right := w * 0.5 + 0.006
	k.quad(Vector3(x_right, y0, z1), Vector3(x_right, y0, z0), Vector3(x_right, y1, z0), Vector3(x_right, y1, z1), color)
	k.quad(Vector3(x_left, y0, z0), Vector3(x_left, y0, z1), Vector3(x_left, y1, z1), Vector3(x_left, y1, z0), color)


static func _window(k: MeshKit, c: Vector3, w: float, h: float, back: bool, detailed: bool = false) -> void:
	var s := 1.0 if back else -1.0 # the wall's outward normal along z
	var z := c.z
	var g := _c("glass")
	var p := [Vector3(c.x - w * 0.5, c.y, z), Vector3(c.x + w * 0.5, c.y, z), Vector3(c.x + w * 0.5, c.y + h, z), Vector3(c.x - w * 0.5, c.y + h, z)]
	if detailed:
		p.reverse() # Orient the pavilion fallback glazing towards its exterior reveal.
	if back:
		k.quad(p[1], p[0], p[3], p[2], g)
	else:
		k.quad(p[0], p[1], p[2], p[3], g)
	var t := 0.07
	var trim := _c("trim")
	k.box(Vector3(w + 2 * t, t, 0.06), Vector3(c.x, c.y - t * 0.5, z + s * 0.02), trim, true)
	k.box(Vector3(w + 2 * t, t, 0.06), Vector3(c.x, c.y + h + t * 0.5, z + s * 0.02), trim, true)
	k.box(Vector3(t, h, 0.06), Vector3(c.x - w * 0.5 - t * 0.5, c.y + h * 0.5, z + s * 0.02), trim, true)
	k.box(Vector3(t, h, 0.06), Vector3(c.x + w * 0.5 + t * 0.5, c.y + h * 0.5, z + s * 0.02), trim, true)
	k.box(Vector3(0.04, h, 0.04), Vector3(c.x, c.y + h * 0.5, z + s * 0.02), trim, true) # mullion
	if not detailed:
		k.box(Vector3(w + 0.3, 0.06, 0.16), Vector3(c.x, c.y - 0.1, z + s * 0.08), trim, true)
	else:
		# The sloped sill projects beyond the glazing rebate. Its underside has a cut-back drip nose.
		var left := c + Vector3(-(w + 0.30) * 0.5, -0.07, 0)
		var right := left + Vector3.RIGHT * (w + 0.30)
		var nose := Vector3(0, -0.023, s * 0.19)
		var lip := Vector3(0, -0.055, s * 0.19)
		var lower := Vector3(0, -0.072, s * 0.165)
		var bed := Vector3.DOWN * 0.072
		var profile := PackedVector3Array([Vector3.ZERO, nose, lip, lower, bed])
		if not back:
			profile.reverse()
		var cap := PackedVector3Array()
		for i in profile.size():
			var a := profile[i]
			var b := profile[(i + 1) % profile.size()]
			k.quad(right + a, left + a, left + b, right + b, trim)
			cap.append(right + a)
		k.poly(cap, trim)
		cap.clear()
		for i in range(profile.size() - 1, -1, -1):
			cap.append(left + profile[i])
		k.poly(cap, trim)
		# A simple transom divides the glass into readable upper and lower sashes.
		k.box(Vector3(w - 0.16, 0.035, 0.045), Vector3(c.x, c.y + h * 0.58, z + s * 0.035), trim.darkened(0.06), true)


static func _door(k: MeshKit, base: Vector3, w: float, h: float, col: Color, back: bool, detailed: bool = false) -> void:
	var s := 1.0 if back else -1.0
	k.box(Vector3(w, h, 0.05), base + Vector3(0, h * 0.5, s * 0.02), col, true)
	k.box(Vector3(w + 0.16, 0.08, 0.07), base + Vector3(0, h + 0.04, s * 0.03), _c("trim"), true)
	k.box(Vector3(0.08, h, 0.07), base + Vector3(-w * 0.5 - 0.04, h * 0.5, s * 0.03), _c("trim"), true)
	k.box(Vector3(0.08, h, 0.07), base + Vector3(w * 0.5 + 0.04, h * 0.5, s * 0.03), _c("trim"), true)
	if not detailed:
		k.box(Vector3(0.06, 0.06, 0.06), base + Vector3(w * 0.35, 1.0, s * 0.06), _c("steel"), true)
		return
	var latch := base + Vector3(w * 0.38, 1.0, s * 0.05)
	k.box(Vector3(0.055, 0.16, 0.016), latch, _c("steel_dark"), true)
	k.box(Vector3(0.030, 0.030, 0.058), latch + Vector3(0, 0.035, s * 0.035), _c("steel"), true)
	k.box(Vector3(0.118, 0.025, 0.03), latch + Vector3(-0.045, 0.035, s * 0.067), _c("steel"), true)
	for fraction: float in [0.30, 0.70]:
		# Four mitered bevels per panel sit on the door leaf. Both fields stay clear of the lock stile.
		var center := base + Vector3(0, h * fraction, s * 0.045)
		var outside := Vector2(w * 0.33, h * 0.137)
		var inset := outside - Vector2(0.036, 0.036)
		var face := PackedVector3Array()
		var corners := [Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)]
		for i in 4:
			var a: Vector2 = corners[i]
			var b: Vector2 = corners[(i + 1) % 4]
			var inner_a := center + Vector3(a.x * inset.x, a.y * inset.y, s * 0.019)
			var inner_b := center + Vector3(b.x * inset.x, b.y * inset.y, s * 0.019)
			k.quad(center + Vector3(a.x * outside.x, a.y * outside.y, 0),
				center + Vector3(b.x * outside.x, b.y * outside.y, 0), inner_b, inner_a, col.lightened(0.08))
			face.append(inner_a)
		k.poly(face, col.darkened(0.05))
	for hinge_y: float in [0.42, 1.02, 1.72]:
		k.box(Vector3(0.024, 0.108, 0.029), base + Vector3(-w * 0.49, hinge_y, s * 0.058), _c("steel"), true)


static func _shed(k: MeshKit) -> void:
	ClubShed.build(k)


static func _picnic_table(k: MeshKit) -> void:
	Furniture.picnic(k)


static func _bench(k: MeshKit) -> void:
	Furniture.bench(k)


static func _flagpole(k: MeshKit) -> Array:
	k.cylinder(0.06, 0.04, 8.0, 8, Vector3.ZERO, _c("trim"))
	k.cylinder(0.25, 0.25, 0.25, 8, Vector3.ZERO, _c("concrete"))
	k.blob(Vector3(0, 8.03, 0), Vector3(0.12, 0.12, 0.12), Color("#c9a64a"), 3, 0.05)
	# A fixed halyard and two short ties connect the constrained hoist to the mast.
	k.beam(Vector3(0.06, 6.95, 0), Vector3(0.06, 7.85, 0), 0.006, _c("trim"))
	for height: float in [6.95, 7.85]:
		k.beam(Vector3(0.04, height, 0), Vector3(0.06, height, 0), 0.009, _c("trim"))
	# Cloth geometry/materials belong to the scalable landscape flag renderer.
	return [{kind = "flag", pivot = Vector3(0.06, 7.85, 0), axis = Vector3.UP, rate = 0.0}]



static func _club_sign(k: MeshKit) -> void:
	ClubSign.build(k)


# ---------------- hay and vegetation ----------------

static func _round_bale(k: MeshKit, seed: int) -> void:
	var tone := 0.92 + 0.12 * Palette.hash01(seed, 1)
	k.roll(0.6, 1.2, 14, Vector3.ZERO, _c("hay") * Color(tone, tone, tone), _c("hay_end"), _c("hay_ring"))


static func _bale_stack(k: MeshKit) -> void:
	for i in 2:
		for j in 2:
			var c := Vector3(-0.61 + i * 1.22, j * 0.91, 0)
			k.block(Vector3(1.2, 0.9, 2.4), c, _c("hay"), _c("hay").lightened(0.05))
			for s: float in [-0.6, 0.0, 0.6]: # twine
				k.box(Vector3(1.22, 0.02, 0.03), c + Vector3(0, 0.9, s), _c("hay_ring"), true)


static func _flower_clump(k: MeshKit, seed: int, theme: String) -> void:
	# A compact border bouquet: visible stems, paired leaves and cupped petals replace the old green cushion mound.
	# Geometry stays in this cell's existing mesh and within the flower-clump catalog footprint.
	var stem := Palette.veg("stem", theme)
	var leaf := Palette.veg("leaf", theme)
	var species: Array = Palette.FLOWERS.keys()
	for i in 6:
		var a := TAU * (float(i) / 6.0 + 0.04 * (Palette.hash01(seed, i, 1) - 0.5))
		var r := 0.025 + 0.085 * Palette.hash01(seed, i, 2)
		var base := Vector3(cos(a) * r, 0.012, sin(a) * r)
		var lean := a + 0.28 * (Palette.hash01(seed, i, 3) - 0.5)
		var height := 0.25 + 0.11 * Palette.hash01(seed, i, 4)
		var head := base + Vector3(cos(lean) * 0.035, height, sin(lean) * 0.035)
		k.beam(base, head, 0.012, stem)

		var attach := base.lerp(head, 0.48)
		var leaf_angle := a + (0.85 if i % 2 == 0 else -0.85)
		var leaf_dir := Vector3(cos(leaf_angle), 0.0, sin(leaf_angle))
		var tip := attach + leaf_dir * (0.08 + 0.04 * Palette.hash01(seed, i, 5)) + Vector3(0, 0.035, 0)
		var side := Vector3(-leaf_dir.z, 0.0, leaf_dir.x) * 0.013
		var p0 := attach - side * 0.55
		var p1 := tip - side * 0.10
		var p2 := tip + side * 0.10
		var p3 := attach + side * 0.55
		k.quad(p0, p1, p2, p3, leaf)
		k.quad(p3, p2, p1, p0, leaf.darkened(0.08)) # back face stays visible from the path

		# One species per bouquet; rounded petals with a shallow cup replace star-like spikes.
		var index := int(Palette.hash01(seed, 6) * species.size()) % species.size()
		var petal: Color = Palette.FLOWERS[species[index]]
		if theme == "autumn":
			petal = Palette.vegetation(petal, theme)
		var center := head + Vector3(0, 0.008, 0)
		var petals := 8 if species[index] == "daisy" else 6
		for petal_index in petals:
			var pa := TAU * float(petal_index) / float(petals) + 0.18 * float(i % 3)
			var root := center + Vector3(cos(pa) * 0.018, 0, sin(pa) * 0.018)
			var left := center + Vector3(cos(pa - 0.22) * 0.060, 0.009, sin(pa - 0.22) * 0.060)
			var outer := center + Vector3(cos(pa) * 0.075, 0.012, sin(pa) * 0.075)
			var right := center + Vector3(cos(pa + 0.22) * 0.060, 0.009, sin(pa + 0.22) * 0.060)
			k.tri(root, left, outer, petal)
			k.tri(root, outer, left, petal)
			k.tri(root, outer, right, petal)
			k.tri(root, right, outer, petal)
		var pollen_a := center + Vector3(0.012, 0.008, 0.0)
		var pollen_b := center + Vector3(-0.006, 0.008, 0.010)
		var pollen_c := center + Vector3(-0.006, 0.008, -0.010)
		k.tri(pollen_a, pollen_c, pollen_b, Color("#d7b64a"))


# ---------------- the Vantage Jet display cradle ----------------

static func _avanti_cradle(k: MeshKit) -> void:
	var steel := _c("steel_dark")
	var foam := _c("foam")
	for z: float in [-0.62, 0.62]:
		# Two padded trestles lift the gear-up airframe clear of the gravel.
		k.beam(Vector3(-0.31, 0.02, z - 0.16), Vector3(0.0, 0.40, z), 0.055, steel)
		k.beam(Vector3(0.31, 0.02, z + 0.16), Vector3(0.0, 0.40, z), 0.055, steel)
		k.beam(Vector3(0.31, 0.02, z - 0.16), Vector3(0.0, 0.40, z), 0.055, steel)
		k.beam(Vector3(-0.31, 0.02, z + 0.16), Vector3(0.0, 0.40, z), 0.055, steel)
		k.block(Vector3(0.70, 0.07, 0.34), Vector3(0.0, 0.40, z), foam, foam.lightened(0.12))
		k.box(Vector3(0.52, 0.035, 0.18), Vector3(0.0, 0.46, z), _c("box_black"), true)


# ---------------- the farmstead ----------------

static func _barn(k: MeshKit) -> void:
	var w := 10.0
	var l := 14.0
	var wall := 3.6
	var red := _c("barn_red")
	k.block(Vector3(w, wall, l), Vector3.ZERO, red)
	# gambrel profile (half-widths and heights): eave, knee, ridge
	var knee_x := 3.3
	var knee_y := wall + 2.2
	var ridge_y := wall + 3.7
	var o := 0.35
	var hl := l * 0.5 + o
	var roof := _c("roof_metal_dark")
	for side: float in [-1.0, 1.0]:
		var e := Vector3(side * (w * 0.5 + o), wall - 0.25, 0)
		var kn := Vector3(side * knee_x, knee_y, 0)
		var r := Vector3(0, ridge_y, 0)
		if side < 0.0:
			k.quad(Vector3(e.x, e.y, -hl), Vector3(e.x, e.y, hl), Vector3(kn.x, kn.y, hl), Vector3(kn.x, kn.y, -hl), roof)
			k.quad(Vector3(kn.x, kn.y, -hl), Vector3(kn.x, kn.y, hl), Vector3(0, r.y, hl), Vector3(0, r.y, -hl), roof.lightened(0.05))
		else:
			k.quad(Vector3(e.x, e.y, hl), Vector3(e.x, e.y, -hl), Vector3(kn.x, kn.y, -hl), Vector3(kn.x, kn.y, hl), roof)
			k.quad(Vector3(kn.x, kn.y, hl), Vector3(kn.x, kn.y, -hl), Vector3(0, r.y, -hl), Vector3(0, r.y, hl), roof.lightened(0.05))
	for zs: float in [-1.0, 1.0]: # gable ends (pentagon above the walls)
		var z := zs * l * 0.5
		var pts := PackedVector3Array([Vector3(-w * 0.5, wall, z), Vector3(w * 0.5, wall, z), Vector3(knee_x, knee_y, z), Vector3(0, ridge_y, z), Vector3(-knee_x, knee_y, z)])
		if zs < 0.0:
			pts.reverse()
		k.poly(pts, red)
	# big front doors (−Z end) with white X bracing, hayloft door, corner trims
	var f := -l * 0.5 - 0.03
	k.box(Vector3(4.2, 3.2, 0.06), Vector3(0, 1.6, f), red.darkened(0.15), true)
	for x: float in [-1.05, 1.05]:
		k.beam(Vector3(x - 1.0, 0.1, f - 0.04), Vector3(x + 1.0, 3.1, f - 0.04), 0.12, _c("barn_trim"))
		k.beam(Vector3(x + 1.0, 0.1, f - 0.04), Vector3(x - 1.0, 3.1, f - 0.04), 0.12, _c("barn_trim"))
		k.box(Vector3(2.1, 3.2, 0.03), Vector3(x, 1.6, f - 0.02), red.darkened(0.15), true)
	k.box(Vector3(4.4, 0.15, 0.1), Vector3(0, 3.27, f - 0.05), _c("barn_trim"), true)
	k.box(Vector3(1.6, 1.4, 0.06), Vector3(0, wall + 1.2, f), _c("barn_trim"), true)
	k.box(Vector3(1.3, 1.1, 0.07), Vector3(0, wall + 1.2, f - 0.01), red.darkened(0.25), true)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			k.block(Vector3(0.18, wall, 0.18), Vector3(sx * w * 0.5, 0, sz * l * 0.5), _c("barn_trim"))


static func _silo(k: MeshKit) -> void:
	k.cylinder(2.6, 2.6, 13.0, 16, Vector3.ZERO, _c("silo"), false)
	for i in 4:
		k.cylinder(2.64, 2.64, 0.18, 16, Vector3(0, 2.0 + i * 3.2, 0), _c("silo").darkened(0.2), false)
	k.cylinder(2.7, 0.4, 1.9, 16, Vector3(0, 13.0, 0), _c("silo_dome"))
	k.beam(Vector3(0, 0.3, -2.75), Vector3(0, 13.2, -2.75), 0.08, _c("steel_dark"))
	k.beam(Vector3(0.35, 0.3, -2.72), Vector3(0.35, 13.2, -2.72), 0.08, _c("steel_dark"))


static func _farmhouse(k: MeshKit) -> void:
	var w := 9.0
	var d := 7.0
	k.block(Vector3(w, 5.2, d), Vector3.ZERO, _c("wall_cream"))
	k.gable_roof(w, d, 5.2, 2.0, 0.4, _c("roof_terracotta"), _c("wall_cream"))
	k.block(Vector3(0.7, 2.4, 0.7), Vector3(2.4, 5.0, 0.8), _c("wall_brick"))
	var f := -d * 0.5 - 0.02
	for x: float in [-3.0, 3.0]:
		_window(k, Vector3(x, 1.0, f), 1.1, 1.2, false)
		_window(k, Vector3(x, 3.4, f), 1.1, 1.0, false)
	_window(k, Vector3(0, 3.4, f), 0.9, 1.0, false)
	_door(k, Vector3(0, 0, f), 1.0, 2.1, _c("door"), false)


static func _tractor(k: MeshKit) -> void:
	var g := _c("tractor")
	k.block(Vector3(0.9, 0.8, 2.2), Vector3(0, 0.75, -0.6), g)
	k.block(Vector3(1.1, 0.5, 1.4), Vector3(0, 0.55, 0.9), g.darkened(0.15))
	for sx: float in [-1.0, 1.0]: # roll() lays the axle along X already
		k.roll(0.78, 0.45, 12, Vector3(sx * 0.95, 0, 1.0), _c("tyre"), _c("tractor_yellow"))
		k.roll(0.45, 0.3, 10, Vector3(sx * 0.8, 0, -1.3), _c("tyre"), _c("tractor_yellow"))
	for sx: float in [-0.55, 0.55]: # cab frame
		for sz: float in [0.35, 1.45]:
			k.block(Vector3(0.07, 1.2, 0.07), Vector3(sx, 1.05, sz), _c("steel_dark"))
	k.block(Vector3(1.25, 0.08, 1.3), Vector3(0, 2.25, 0.9), g)
	k.box(Vector3(1.0, 0.9, 0.04), Vector3(0, 1.65, 0.36), _c("glass_light"), true)
	k.cylinder(0.05, 0.05, 1.0, 6, Vector3(0.3, 1.1, -1.2), _c("steel_dark"))


# ---------------- far landmarks ----------------

static func _turbine(k: MeshKit, seed: int) -> Array:
	var hub_h := 80.0
	k.cylinder(2.1, 1.35, hub_h - 1.6, 12, Vector3.ZERO, _c("turbine"), false)
	k.cylinder(3.2, 3.2, 0.8, 12, Vector3.ZERO, _c("concrete"))
	k.block(Vector3(3.2, 3.2, 11.0), Vector3(0, hub_h - 1.6, -1.0), _c("turbine"))
	var rotor := MeshKit.new() # blades in the rotor's XY plane, spinning about Z; the hub sits 6.6 m ahead of the tower
	for i in 3:
		var a := TAU * i / 3.0
		var dir := Vector3(cos(a), sin(a), 0.0)
		var side := Vector3(-sin(a), cos(a), 0.0)
		var root := dir * 1.2
		var tip := dir * 41.0
		var w_root := 1.25
		var w_tip := 0.35
		var t := Vector3(0, 0, 0.35)
		var p := [root - side * w_root, tip - side * w_tip, tip + side * w_tip * 0.3, root + side * w_root * 0.6]
		rotor.quad(p[0] - t, p[1] - t, p[2] - t, p[3] - t, _c("turbine"))
		rotor.quad(p[3] + t, p[2] + t, p[1] + t, p[0] + t, _c("turbine").darkened(0.06))
		rotor.quad(p[1] - t, p[1] + t, p[2] + t, p[2] - t, _c("turbine"))
		rotor.quad(p[0] + t, p[0] - t, p[3] - t, p[3] + t, _c("turbine"))
	# the spinner cone points forward (−Z)
	var cone := MeshKit.new()
	cone.xf = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3.ZERO)
	cone.cylinder(1.3, 0.0, 2.6, 10, Vector3.ZERO, _c("turbine"))
	rotor.verts.append_array(cone.verts)
	rotor.norms.append_array(cone.norms)
	rotor.cols.append_array(cone.cols)
	# 1/1024-Hz multiple: 0.25 Hz = 15 rpm, a typical rated speed; phase from the seed so turbines are not in step
	return [{kind = "rotor", kit = rotor, pivot = Vector3(0, hub_h, -6.6), axis = Vector3(0, 0, 1),
		rate = 256.0 / 1024.0, phase = Palette.hash01(seed, 5)}]


static func _pylon(k: MeshKit) -> void:
	preload("res://scenery/power_lines.gd").append_tower(k)


static func _church(k: MeshKit) -> void:
	var stone := _c("stone")
	k.block(Vector3(8.0, 7.0, 18.0), Vector3(0, 0, 3.5), stone)
	k.gable_roof(8.0, 18.0, 7.0, 4.5, 0.3, _c("roof_slate"), stone)
	k.block(Vector3(5.0, 17.0, 5.0), Vector3(0, 0, -7.5), _c("stone_dark"))
	k.cylinder(3.4, 0.05, 12.0, 4, Vector3(0, 17.0, -7.5), _c("roof_slate"))
	k.beam(Vector3(0, 29.0, -7.5), Vector3(0, 32.0, -7.5), 0.15, Color("#c9a64a"))
	k.beam(Vector3(-0.6, 31.0, -7.5), Vector3(0.6, 31.0, -7.5), 0.12, Color("#c9a64a"))
	for i in 4: # tall dark windows on the nave
		for side: float in [-1.0, 1.0]:
			k.box(Vector3(0.06, 2.4, 0.9), Vector3(side * 4.02, 3.2, -1.0 + i * 3.6), _c("glass"), true)
	k.box(Vector3(1.4, 2.8, 0.06), Vector3(0, 1.4, -10.02), _c("door"), true)


static func _village_house(k: MeshKit, seed: int) -> void:
	var w := 7.0 + 2.0 * Palette.hash01(seed, 1)
	var d := 8.0 + 3.0 * Palette.hash01(seed, 2)
	var wall: Color = Palette.pick([_c("wall_white"), _c("wall_cream"), _c("wall_brick"), _c("wall_cream")], seed, 3)
	var roof: Color = Palette.pick([_c("roof_terracotta"), _c("roof_slate"), _c("roof_terracotta")], seed, 4)
	var eave := 5.2 if Palette.hash01(seed, 5) < 0.6 else 3.0
	k.block(Vector3(w, eave, d), Vector3.ZERO, wall)
	k.gable_roof(w, d, eave, 2.4, 0.3, roof, wall)
	k.block(Vector3(0.6, 2.2, 0.6), Vector3(w * 0.25, eave, d * 0.2), _c("wall_brick"))
	for x: float in [-w * 0.28, w * 0.28]:
		_window(k, Vector3(x, 1.0, -d * 0.5 - 0.02), 1.0, 1.1, false)
