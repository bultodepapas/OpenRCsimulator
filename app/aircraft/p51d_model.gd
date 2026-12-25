# Visual model of a 1/4-scale P-51D Mustang (120 cc class, span 2.82 m). P51-V16: the airframe, enclosure, propeller, gear and
# fittings are Blender meshes (p51d_visual.gd, generator in assets/aircraft/p51d-mustang-120/blender/); the outer wing, tailplane
# and hinged wing and tail surfaces stay native lofts of the generated p51d_geometry.gd (see its DATA.evidence), so the
# drawn control surfaces are the physics ones. Interface as the Stik/Extra builders: build() -> {root, propeller, hinges,
# gear}; hinge nodes carry only the commanded deflection, their static parent frames carry dihedral, incidence and sweep:
#   wing (incidence about +X, pivot at the root LE on the chord plane) > wing_frame_<side> (dihedral about +Z)
#   > aileron_frame_<side> (hinge sweep about +Y; local +X along the hinge toward +X, +Y up, +Z aft) > <key>_hinge.
#   tail_frame (stab incidence about +X, on the mean elevator hinge) > elevator_hinge;  fin_frame > rudder_hinge.
# Positive hinge rotation.x moves the trailing edge DOWN (ailerons, elevator); positive rotation.y moves the rudder
# trailing edge RIGHT (+X): the sense input/commands.gd hinge_rotations() produces, same as the Stik and the Extra.
# Finish: original generic natural-metal look (no unit markings or copied artwork).
extends RefCounted

const Geometry := preload("res://aircraft/p51d_geometry.gd")
const D: Dictionary = Geometry.DATA
const Finish := preload("res://aircraft/p51d_finish.gd")
const Visual := preload("res://aircraft/p51d_visual.gd")
const VISUAL_REVISION := "p51d-mustang-120-v2"
const OLIVE := Color("3f4a2a")
const RED := Color("b8232c")
const YELLOW := Color("e9c227")
const GLASS := Color("1c2733")
const GLASS_ALPHA := 0.16
const METAL := Color("8b9299")
const TIRE := Color("1a1c20")
const PROP := Color("24262b")
const CHORD_SAMPLES := 22
const TIP_ROUND_M := 0.03 # elliptical thickness fade at the wing tips
const END_GAP_M := 0.002 # spanwise clearance at the ends of moving surfaces
## P51-11a: flap nose wedge 2:1 (about 27 deg) so the plain flap clears its cove through the 45 deg landing setting.
const FLAP_BEVEL_RATIO := 2.0
## P51-11a: extra cove gap ahead of the flap nose (m): the swept hinge carries the nose apex at the flap's ends ~0.5 mm
## forward at 40-45 deg; with the hinge gap this keeps >= 0.5 mm clearance at the landing setting.
const FLAP_COVE_M := 0.003
## P51-V12: estimated canister outlet radius (an MTW 110-class outlet, about 16 mm bore) and its height above the door edge;
## the open door runs from its hinge to its trailing edge along these [y, z] points (blender/parts_body.py exit_door).
const EXHAUST_OUTLET_RADIUS_M := 0.008
const EXHAUST_LIP_M := 0.005
const EXIT_DOOR_HINGE := [-0.2179, 0.8483]
const EXIT_DOOR_EDGE := [-0.1719, 1.0082]
## P51-V16: Blender parts fixed to the airplane frame.
const AIRFRAME_PARTS := ["fuselage", "cowl_band", "cowl_screws", "anti_glare", "carb_intake", "carb_throat", "exhaust_shroud", "scoop", "scoop_throat", "scoop_outlet",
	"scoop_exit_door", "windscreen", "windscreen_frame", "canopy", "canopy_frame", "hood_rail_left", "hood_rail_right", "hood_slot", "cockpit_tub", "gunsight",
	"gunsight_glass", "armour_plate", "root_fillet_left", "root_fillet_right", "tail_well", "stab_fillet_left", "stab_fillet_right", "antenna_mast"]
const PILOT_PARTS := ["pilot_torso", "pilot_kit", "pilot_neck", "pilot_head", "pilot_helmet", "pilot_goggles"]
const EXHAUSTS_PER_SIDE := 6
## P51-V15: the physics data file (flown throws for the inspector and clearance checks).
const DATA_PATH := "res://data/aircraft/p51d_mustang_120.json"
const HORN_CLEARANCE_M := 0.002 # spanwise gap between the stab's horn cut and the elevator horn (V01)
const LAMP_FACE_M := 0.0040 # landing-lamp lens ahead of the lamp's origin (blender/parts_wing.py landing_lamp)
const LAMP_HINGE := Vector3(-0.342, -0.163, 0.137) # rear edge of the left strut slot (blender/parts_wing.py LAMP_PIN)
const STEP_M := 0.0005 # half-length of the near-vertical span step at the horn cut

static var _materials := {}
static var _columns := {}
static var _slots := {}


## Shared, immutable materials: one instance per finish, reused by every build.
static func material(color: Color, roughness := 0.55, metallic := 0.0) -> StandardMaterial3D:
	var key := "%s/%.2f/%.2f" % [color.to_html(), roughness, metallic]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = roughness
		m.metallic = metallic
		_materials[key] = m
	return _materials[key]


# V08: natural-metal finish with panel lines and rivets (p51d_finish.gd), one shared material per part.
static func _skin(part: int) -> ShaderMaterial:
	return Finish.material(part, D)


# Clear canopy glass. Premultiplied blending keeps the reflections at full strength whatever the tint, so the sky shows on
# the glass more and more towards its edges, as on real acrylic, while the middle stays clear.
static func _glass() -> StandardMaterial3D:
	if not _materials.has("glass"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(GLASS, GLASS_ALPHA)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA
		m.roughness = 0.03
		m.metallic = 0.0
		m.metallic_specular = 0.4
		_materials["glass"] = m
	return _materials["glass"]


## P51-V16: the project material for each material slot of p51d_visual.glb.
static func _slot_materials() -> Dictionary:
	if _slots.is_empty():
		var lens := func(color: String) -> StandardMaterial3D:
			return material(Color(color), 0.15)
		_slots = {
			skin_fuselage = _skin(Finish.FUSELAGE), skin_wing = _skin(Finish.WING), skin_tail_v = _skin(Finish.TAIL_V), skin_plain = _skin(Finish.PLAIN),
			red = material(RED, 0.35, 0.2), olive = material(OLIVE, 0.8), yellow = material(YELLOW, 0.4),
			tyre = material(TIRE, 0.75), rubber = material(Color("16171a"), 0.7), glass = _glass(), black = material(Color("121316"), 0.55),
			dark = material(Color("0c0d0f"), 0.95), gear_alloy = material(Color("a7acb2"), 0.38, 0.7), gear_dark = material(Color("4a4d50"), 0.5, 0.5),
			chrome = material(Color("e6e8ea"), 0.08, 1.0), steel = material(METAL, 0.4, 0.7), burnt = material(Color("5a4a40"), 0.5, 0.75),
			prop = material(PROP, 0.45), prop_tip = material(YELLOW, 0.45), chromate = material(Color("8f9650"), 0.65), interior = material(Color("4f6440"), 0.7),
			leather = material(Color("4a3626"), 0.65), cloth = material(Color("6b6142"), 0.85), flesh = material(Color("d9a67a"), 0.6),
			strap = material(Color("b9ad8a"), 0.85), dial = material(Color("e8e8e0"), 0.5), white = material(Color("e8e8e4"), 0.7),
			lamp_glass = lens.call("f2f0e6"), tail_lens = lens.call("f4f4f0"), red_lens = lens.call("d02020"), green_lens = lens.call("20b040"),
		}
	return _slots


static func _part(root: Node3D, parent: Node3D, label: String) -> MeshInstance3D:
	return Visual.adopt(root, parent, label, _slot_materials())


# Airframe, enclosure, cockpit, exhausts and pilot: fixed to the airplane frame.
static func _airframe(root: Node3D) -> void:
	for label: String in AIRFRAME_PARTS: _part(root, root, label)
	for side in ["left", "right"]:
		for k in EXHAUSTS_PER_SIDE: _part(root, root, "exhaust_%s_%d" % [side, k])
	var pilot := Node3D.new()
	pilot.name = "pilot"
	root.add_child(pilot)
	for label: String in PILOT_PARTS: _part(root, pilot, label)
	# P51-V12 / SM-01: the RC exhaust outlet. The CARF 1:4.3 manual (pp. 11-13) installs the gas engine with a wrap-around
	# header and an MTW canister inside the fuselage, in a plywood tunnel along the floor, and opens the radiator exit for the
	# cooling air; it does not state where the canister outlet leaves. Estimated here at that exit: the door's trailing edge,
	# pointing along the open door. The smoke pump is optional presentation equipment (not in the mass inventory).
	var hinge := Vector3(0, EXIT_DOOR_HINGE[0], EXIT_DOOR_HINGE[1])
	var edge := Vector3(0, EXIT_DOOR_EDGE[0], EXIT_DOOR_EDGE[1])
	root.set_meta("exhausts", [{position = edge + Vector3(0, EXHAUST_LIP_M, 0), direction = (edge - hinge).normalized(),
		radius_m = EXHAUST_OUTLET_RADIUS_M, kind = "glow_prop", pump = true}])


# Godot front faces are clockwise; order the vertices so the face normal agrees with the outward hint.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, outward: Vector3) -> void:
	var face := (c - a).cross(b - a)
	if face.length_squared() < 1e-14:
		return
	var order := [0, 1, 2] if face.dot(outward) >= 0.0 else [0, 2, 1]
	var points := [a, b, c]
	var normals := [na, nb, nc]
	for k in order:
		st.set_normal(normals[k])
		st.add_vertex(points[k])


static func _instance(label: String, mesh: Mesh, parent: Node3D, position := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.position = position
	parent.add_child(node)
	return node


static func _surface(mat: Material) -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	return st


# Loft through closed rings that share a point count. Vertex normals come from the grid tangents and are turned
# away from each ring's centroid; flat caps close the first and last rings when requested. `into` appends the loft
# as a new surface of an existing mesh (one MeshInstance3D, several materials).
static func _loft(rings: Array, mat: Material, caps := [true, true], into: ArrayMesh = null) -> ArrayMesh:
	var st := _surface(mat)
	var count: int = rings[0].size()
	var centers: Array[Vector3] = []
	for ring in rings:
		var c := Vector3.ZERO
		for p in ring: c += p
		centers.append(c / count)
	var normals: Array = []
	for i in rings.size():
		var row: Array[Vector3] = []
		for j in count:
			var around: Vector3 = rings[i][(j + 1) % count] - rings[i][(j - 1 + count) % count]
			var along: Vector3 = rings[mini(i + 1, rings.size() - 1)][j] - rings[maxi(i - 1, 0)][j]
			var n := around.cross(along)
			var out: Vector3 = rings[i][j] - centers[i]
			if n.length_squared() < 1e-14: n = out
			if n.dot(out) < 0.0: n = -n
			row.append(n.normalized() if n.length_squared() > 1e-14 else Vector3.UP)
		normals.append(row)
	for i in rings.size() - 1:
		for j in count:
			var k := (j + 1) % count
			var out: Vector3 = (rings[i][j] + rings[i + 1][k]) * 0.5 - (centers[i] + centers[i + 1]) * 0.5
			_tri(st, rings[i][j], rings[i][k], rings[i + 1][k], normals[i][j], normals[i][k], normals[i + 1][k], out)
			_tri(st, rings[i][j], rings[i + 1][k], rings[i + 1][j], normals[i][j], normals[i + 1][k], normals[i + 1][j], out)
	for end in [0, rings.size() - 1]:
		if not caps[0 if end == 0 else 1]: continue
		var axis: Vector3 = (centers[end] - centers[1 if end == 0 else end - 1]).normalized()
		for j in count:
			_tri(st, centers[end], rings[end][j], rings[end][(j + 1) % count], axis, axis, axis, axis)
	return st.commit(into)


static func _table(rows: Array, x: float) -> float:
	if x <= rows[0][0]: return rows[0][1]
	for i in rows.size() - 1:
		if x <= rows[i + 1][0]:
			return lerpf(rows[i][1], rows[i + 1][1], (x - rows[i][0]) / (rows[i + 1][0] - rows[i][0]))
	return rows[-1][1]


static func _station_value(z: float, column: int) -> float:
	var rows: Array = D.fuselage_stations
	if z <= rows[0][0]: return rows[0][column]
	for i in rows.size() - 1:
		if z <= rows[i + 1][0]:
			return lerpf(rows[i][column], rows[i + 1][column], (z - rows[i][0]) / (rows[i + 1][0] - rows[i][0]))
	return rows[-1][column]


## Monotone cubic (Fritsch-Carlson) through [x, y] points sorted by x: exact at every station, smooth between them,
## never beyond the neighbouring values. Constant outside the range.
static func monotone(points: Array, x: float) -> float:
	var n := points.size()
	if x <= points[0][0]: return points[0][1]
	if x >= points[n - 1][0]: return points[n - 1][1]
	var i := 0
	while x > points[i + 1][0]: i += 1
	var x0: float = points[i][0]
	var h: float = points[i + 1][0] - x0
	var t := (x - x0) / h
	var m0 := _tangent(points, i)
	var m1 := _tangent(points, i + 1)
	return (2*t*t*t - 3*t*t + 1) * points[i][1] + (t*t*t - 2*t*t + t) * h * m0 + (-2*t*t*t + 3*t*t) * points[i + 1][1] + (t*t*t - t*t) * h * m1


static func _secant(points: Array, k: int) -> float:
	return (points[k + 1][1] - points[k][1]) / (points[k + 1][0] - points[k][0])


static func _tangent(points: Array, k: int) -> float:
	var n := points.size()
	if k == 0 or k == n - 1:
		return 0.0 # flat ends: no extrapolated bulge at the spinner back or the tail post
	var a := _secant(points, k - 1)
	var b := _secant(points, k)
	if a * b <= 0.0:
		return 0.0
	var h0: float = points[k][0] - points[k - 1][0]
	var h1: float = points[k + 1][0] - points[k][0]
	return 3.0 * (h0 + h1) / ((2.0 * h1 + h0) / a + (h1 + 2.0 * h0) / b)


## Smooth fuselage profile: column 1 half-width, 2 top, 3 bottom (monotone cubic through the stations).
static func profile(z: float, column: int) -> float:
	if not _columns.has(column):
		var points := []
		for s in D.fuselage_stations: points.append([s[0], s[column]])
		_columns[column] = points
	return monotone(_columns[column], z)


## Skin height at lateral position x: the upper (or lower) superellipse contour of station z.
static func skin_y(z: float, x: float, upper := true) -> float:
	var hw := profile(z, 1)
	var n := _station_value(z, 4 if upper else 5)
	var a := profile(z, 2) if upper else profile(z, 3)
	var u := clampf(absf(x) / hw, 0.0, 1.0)
	return a * pow(maxf(1.0 - pow(u, n), 0.0), 1.0 / n)


# Half-thickness/chord of the section table normalised to t/c = 1 (peak 0.5), linear between samples.
static func _half_thickness(x: float) -> float:
	return _table(D.wing.section, x)


# Closed section ring in an abstract (s, y, z) frame: s spanwise, y thickness, z chordwise (LE at le, TE at le + c).
# x0, x1 chord fractions; bevel_nose puts the nose on the camber line at x0 and starts the skin 45 deg behind it so a
# deflecting surface turns about its own nose (bevel_ratio 2: a 27 deg wedge that clears up to ~60 deg, used by the flaps). shrink scales the thickness (tip rounding). `map` relabels axes.
static func _foil_ring(s: float, le: float, c: float, t_max: float, camber: float, x0: float, x1: float, bevel_nose := false, shrink := 1.0, map := Basis.IDENTITY, bevel_ratio := 1.0) -> Array[Vector3]:
	var tr := shrink * t_max / c
	var start := x0
	if bevel_nose: start = x0 + bevel_ratio * _half_thickness(x0) * tr
	var upper: Array[Vector3] = []
	var lower: Array[Vector3] = []
	for k in CHORD_SAMPLES + 1:
		var u := float(k) / CHORD_SAMPLES
		var xc := lerpf(start, x1, 0.5 - 0.5 * cos(PI * u)) if start <= 0.0 else lerpf(start, x1, u)
		var yc := 4.0 * camber * xc * (1.0 - xc) * c
		var h := _half_thickness(xc) * tr * c
		upper.append(map * Vector3(s, yc + h, le + xc * c))
		lower.append(map * Vector3(s, yc - h, le + xc * c))
	var ring: Array[Vector3] = []
	if bevel_nose: ring.append(map * Vector3(s, 4.0 * camber * x0 * (1.0 - x0) * c, le + x0 * c))
	for p in upper: ring.append(p)
	for k in range(lower.size() - 1, -1, -1):
		if k == 0 and x0 <= 0.0: continue # shared leading-edge point
		ring.append(lower[k])
	return ring


# Elliptical fade of the thickness over the last `radius` of span.
static func _round_factor(distance_to_end: float, radius: float) -> float:
	if distance_to_end >= radius: return 1.0
	var u := 1.0 - distance_to_end / radius
	return sqrt(maxf(1.0 - u * u, 0.0025))


static func _chord(span: float) -> float:
	var w: Dictionary = D.wing
	return lerpf(w.root_chord, w.tip_chord, span / (w.span / 2.0))


# Straight (trapezoid) leading edge; the measured root extension is added separately (V02).
static func _le_z(span: float) -> float:
	var w: Dictionary = D.wing
	return lerpf(w.le_z_root, w.le_z_tip, span / (w.span / 2.0))


# V02: forward extension of the leading edge at the root (the D's "kink"), measured in the plan view; zero outboard.
static func _root_ext(span: float) -> float:
	return monotone(D.wing.root_extension, span)


# V02: planform rounding of the tip over the last tip_round_plan of span, about mid chord: returns [le_shift, chord_factor].
static func _tip_plan(span: float) -> Array:
	var r: float = D.wing.tip_round_plan
	var d: float = D.wing.span / 2.0 - span
	if d >= r: return [0.0, 1.0]
	var u := 1.0 - d / r
	var f := sqrt(maxf(1.0 - u * u, 0.0016))
	return [0.5 * (1.0 - f), f]


static func _thickness_ratio(span: float) -> float:
	var w: Dictionary = D.wing
	return lerpf(w.root_thickness_ratio, w.tip_thickness_ratio, span / (w.span / 2.0))


# Wing stations are projected (plan-view) spans; the dihedral frame's X runs along the tilted panel, so the panel
# coordinate is span / cos(dihedral) and the projected span of the model stays exactly D.wing.span.
static func _panel_x(x_projected: float) -> float:
	return x_projected / cos(deg_to_rad(D.wing.dihedral_deg))


# Section ring at the signed projected station x, in the dihedral frame (chord plane at y = 0, LE on the frame's z).
# x0, x1 are fractions of the BASE chord (straight LE to TE), so hinge lines never move. with_ext: the ring's leading
# edge moves forward by the root extension (fixed panels only; its thickness stays that of the base chord). The tip
# rounding shrinks the planform about mid chord.
static func _wing_ring(x: float, x0: float, x1: float, bevel_nose := false, with_ext := false, bevel_ratio := 1.0) -> Array[Vector3]:
	var span := absf(x)
	var c_b := _chord(span)
	var le_b: float = _le_z(span) - D.wing.le_z_root
	var tip := _tip_plan(span)
	var e: float = _root_ext(span) if with_ext else 0.0
	var le: float = le_b + float(tip[0]) * c_b - e
	var c: float = c_b * float(tip[1]) + e
	# convert base-chord fractions to fractions of the drawn chord
	var f0: float = (le_b + x0 * c_b - le) / c if x0 > 0.0 else 0.0
	var f1: float = (le_b + x1 * c_b - le) / c if x1 < 1.0 else 1.0
	return _foil_ring(_panel_x(x), le, c, c_b * float(tip[1]) * _thickness_ratio(span), D.wing.camber_ratio, f0, f1, bevel_nose,
		_round_factor(D.wing.span / 2.0 - span, TIP_ROUND_M), Basis.IDENTITY, bevel_ratio)


# Wing panel between spanwise stations, as lofts per material group ([[material, [stations...]], ...], consecutive
# groups share their end station) in one mesh. part: full | fixed (LE to hinge - gap) | moving (bevel nose at hinge + gap).
# chord_fraction: the hinged surface's chord fraction (default the aileron's; P51-V15: the flap and the panel ahead of it
# pass the flap's, which differs since P51-13 set the ailerons to the XP-51's 0.19).
static func _wing_panel(label: String, groups: Array, part: String, parent: Node3D, sign: float, to_local := Transform3D.IDENTITY, chord_fraction := -1.0) -> MeshInstance3D:
	var g: float = D.wing.hinge_gap / 2.0
	var h: float = 1.0 - (float(D.wing.aileron_chord_fraction) if chord_fraction < 0.0 else chord_fraction)
	var mesh: ArrayMesh = null
	for gi in groups.size():
		var rings := []
		for station in groups[gi][1]:
			var c := _chord(station)
			var ring: Array[Vector3]
			match part:
				"full": ring = _wing_ring(sign * station, 0.0, 1.0, false, true)
				"fixed": ring = _wing_ring(sign * station, 0.0, h - g / c, false, true)
				"moving": ring = _wing_ring(sign * station, h + g / c, 1.0, true)
				"flap": ring = _wing_ring(sign * station, h + (g + FLAP_COVE_M) / c, 1.0, true, false, FLAP_BEVEL_RATIO)
			var local: Array[Vector3] = []
			for p in ring: local.append(to_local * p)
			rings.append(local)
		mesh = _loft(rings, groups[gi][0], [gi == 0, gi == groups.size() - 1], mesh)
	return _instance(label, mesh, parent)


# Point on the wing skin at projected station x and chord fraction xc, in the dihedral frame.
static func _wing_skin_point(x: float, xc: float, upper: bool, with_ext := false) -> Vector3:
	var span := absf(x)
	var c_b := _chord(span)
	var e: float = _root_ext(span) if with_ext else 0.0
	var le: float = _le_z(span) - D.wing.le_z_root - e
	var c := c_b + e
	var f: float = (e + xc * c_b) / c # base-chord fraction -> drawn-chord fraction
	var h := _half_thickness(f) * _thickness_ratio(span) * c_b
	var yc: float = 4.0 * D.wing.camber_ratio * f * (1.0 - f) * c
	return Vector3(_panel_x(x), yc + (h if upper else -h), le + f * c)


# Aileron/flap hinge point at a projected station: constant chord fraction, on the camber line, in the dihedral frame.
static func _hinge_point(x: float, chord_fraction := -1.0) -> Vector3:
	var span := absf(x)
	var c := _chord(span)
	var h: float = 1.0 - (float(D.wing.aileron_chord_fraction) if chord_fraction < 0.0 else chord_fraction)
	return Vector3(_panel_x(x), 4.0 * D.wing.camber_ratio * h * (1.0 - h) * c, _le_z(span) - D.wing.le_z_root + h * c)


static func _hinge(label: String, parent: Node3D, hinges: Dictionary) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = label + "_hinge"
	parent.add_child(pivot)
	hinges[label] = pivot
	return pivot


# Returns the root-relative transforms of the two dihedral frames (for parts attached to the wing).
static func _wings(root: Node3D, hinges: Dictionary, flaps: Dictionary) -> Dictionary:
	var w: Dictionary = D.wing
	var half: float = w.span / 2.0
	var wing := Node3D.new()
	wing.name = "wing"
	wing.position = Vector3(0, w.chord_plane_y, w.le_z_root)
	wing.rotation.x = deg_to_rad(w.incidence_deg) # positive: trailing edge down = nose up
	root.add_child(wing)
	var alu := _skin(Finish.WING) # fixed skins: ribs and spars
	var plain := _skin(Finish.PLAIN) # moving surfaces: same metal, no lines
	var yellow := material(YELLOW, 0.4)
	var band := half - 0.1 # yellow tips: last 0.1 m of span
	var frames := {}
	for sign in [-1.0, 1.0]:
		var suffix := "right" if sign > 0 else "left"
		var frame := Node3D.new()
		frame.name = "wing_frame_" + suffix
		frame.rotation.z = sign * deg_to_rad(w.dihedral_deg)
		wing.add_child(frame)
		frames[suffix] = wing.transform * frame.transform
		# P51-V16: the root panels keep the native section law and leading-edge extension, with the wheel well cut into them.
		for label in ["wing_%s_root", "wing_%s_ahead_of_flap", "wheel_well_%s"]: _part(root, frame, label % suffix)
		# P51-11a: the plain flap on its own hinge (constant chord fraction on the camber line, like the aileron), drawn in
		# the hinge frame with the hinge gap and driven by set_flaps(); positive rotation.x lowers the trailing edge.
		var flap_in := _hinge_point(sign * w.flap_inner, float(w.flap_chord_fraction))
		var flap_out := _hinge_point(sign * w.flap_outer, float(w.flap_chord_fraction))
		var flap_along: Vector3 = (flap_out - flap_in) * sign
		var flap_frame := Node3D.new()
		flap_frame.name = "flap_frame_" + suffix
		flap_frame.position = (flap_in + flap_out) / 2.0
		flap_frame.rotation.y = atan2(-flap_along.z, flap_along.x)
		frame.add_child(flap_frame)
		var flap_pivot := Node3D.new()
		flap_pivot.name = "flap_%s_hinge" % suffix
		flap_frame.add_child(flap_pivot)
		flaps[suffix] = flap_pivot
		_wing_panel("flap_" + suffix, [[plain, [w.flap_inner + END_GAP_M, w.flap_outer - END_GAP_M]]], "flap", flap_pivot, sign,
			flap_frame.transform.affine_inverse(), float(w.flap_chord_fraction))
		_wing_panel("wing_%s_between" % suffix, [[alu, [w.flap_outer, w.aileron_inner]]], "full", frame, sign)
		_wing_panel("wing_%s_ahead_of_aileron" % suffix, [[alu, [w.aileron_inner, band]], [yellow, [band, w.aileron_outer]]], "fixed", frame, sign)
		var tip_stations: Array = [w.aileron_outer]
		var r_plan: float = w.tip_round_plan
		# P51-V15: only rounding stations outboard of the aileron's end, or the full-chord tip panel overlaps the aileron.
		for k in range(0, 9):
			var st: float = half - r_plan * (1.0 - float(k) / 9.0) ** 1.6 - 0.001 * (8 - k)
			if st > float(w.aileron_outer) + 0.001: tip_stations.append(st)
		for s in [half - 0.012, half - 0.006, half - 0.002, half]: tip_stations.append(s)
		tip_stations.sort()
		_wing_panel("wing_%s_tip" % suffix, [[yellow, tip_stations]], "full", frame, sign)
		# Static frame on the swept hinge line (constant chord fraction): local +X along the hinge toward +X.
		var inner := _hinge_point(sign * w.aileron_inner)
		var outer := _hinge_point(sign * w.aileron_outer)
		var along: Vector3 = (outer - inner) * sign
		var aileron_frame := Node3D.new()
		aileron_frame.name = "aileron_frame_" + suffix
		aileron_frame.position = (inner + outer) / 2.0
		aileron_frame.rotation.y = atan2(-along.z, along.x)
		frame.add_child(aileron_frame)
		var pivot := _hinge("aileron_" + suffix, aileron_frame, hinges)
		_wing_panel("aileron_" + suffix, [[plain, [w.aileron_inner + END_GAP_M, band]], [yellow, [band, w.aileron_outer - END_GAP_M]]], "moving", pivot, sign,
			aileron_frame.transform.affine_inverse())
	return frames


# Horizontal tail section at signed span s, in the tail frame (origin on the elevator hinge). Symmetric section
# with the wing's thickness distribution; thickness scales with the local chord.
# V01: the tailplane is built from the outline measured on the AN 01-60-3 plan view (geometry.json → tail.stab_planform).

# Stab planform from the measured plan view (clamped outside the samples), rounded in plan over the last
# stab_tip_round of span about mid chord. Returns [le_z, te_z] (model z).
static func _stab_plan(span: float) -> Array:
	var t: Dictionary = D.tail
	var pf: Dictionary = t.stab_planform
	var le: float = monotone(pf.le, span)
	var te: float = monotone(pf.te, span)
	var d: float = t.stab_half_span - span
	if d < float(t.stab_tip_round):
		var u := 1.0 - d / float(t.stab_tip_round)
		var f := sqrt(maxf(1.0 - u * u, 0.0016))
		var mid := 0.5 * (le + te)
		le = mid - 0.5 * (te - le) * f
		te = mid + 0.5 * (te - le) * f
	return [le, te]


# Elevator hinge fraction along the span: the manual's fraction, except the tip horn balance where the elevator's
# leading edge moves forward to horn.chord_fraction (the fixed stab is cut back accordingly).
static func _elevator_hinge_fraction(span: float, moving := false) -> float:
	var t: Dictionary = D.tail
	var horn: Dictionary = t.elevator_horn
	# The horn's inboard face sits HORN_CLEARANCE_M outboard of the stab's cut, so the part of the elevator ahead of the
	# hinge never shares a span station with fixed stab ahead of the hinge (a straight step, as on the real airplane).
	var step: float = float(horn.span_from_fraction) * t.stab_half_span + (HORN_CLEARANCE_M if moving else 0.0)
	return float(horn.chord_fraction) if span > step else float(t.elevator_hinge_fraction)


# Horizontal tail section at spanwise s (signed) in the tail frame (origin on the elevator hinge line at hz).
static func _stab_ring(s: float, hz: float, part: String) -> Array[Vector3]:
	var t: Dictionary = D.tail
	var g: float = t.hinge_gap / 2.0
	var plan := _stab_plan(absf(s))
	var le: float = plan[0] - hz
	var c: float = plan[1] - plan[0]
	var thickness: float = t.stab_thickness * c / t.stab_root_chord
	var shrink := _round_factor(t.stab_half_span - absf(s), 0.02)
	var hinge_z: float = plan[0] + _elevator_hinge_fraction(absf(s), part != "fixed") * c - hz
	if part == "fixed":
		return _foil_ring(s, le, c, thickness, 0.0, 0.0, (hinge_z - g - le) / c, false, shrink)
	return _foil_ring(s, le, c, thickness, 0.0, (hinge_z + g - le) / c, 1.0, true, shrink)


static func _tail(root: Node3D, hinges: Dictionary) -> void:
	var t: Dictionary = D.tail
	var hs: float = t.stab_half_span
	var alu := _skin(Finish.PLAIN) # elevators
	# Elevator hinge: straight, parallel to X, at the mean of the measured planform's hinge z over the plain (non-horn)
	# span (the measured hinge line sweeps < 0.3 deg); the horn balance rotates about the same axis.
	var f: float = t.elevator_hinge_fraction
	var p0 := _stab_plan(0.0)
	var p1 := _stab_plan(hs * float(t.elevator_horn.span_from_fraction))
	var hz: float = ((p0[0] + f * (p0[1] - p0[0])) + (p1[0] + f * (p1[1] - p1[0]))) / 2.0
	var frame := Node3D.new()
	frame.name = "tail_frame"
	frame.position = Vector3(0, t.stab_y, hz)
	frame.rotation.x = deg_to_rad(t.stab_incidence_deg)
	root.add_child(frame)
	var horn_s: float = hs * float(t.elevator_horn.span_from_fraction)
	var stations: Array[float] = []
	# The elevator's end station (hs - END_GAP_M) is also a stab station, so both follow the same straight segments of the
	# rounded planform there and the hinge gap stays exact (the rounding is curved between stations).
	for s in [0.0, 0.3 * hs, 0.6 * hs, horn_s - STEP_M, horn_s + STEP_M, hs - 0.09, hs - 0.06, hs - 0.035, hs - 0.018, hs - 0.008, hs - 0.004, hs - END_GAP_M, hs]:
		stations.append(s)
	stations.sort() # the horn cut (86 % of the semi-span) lies among the tip stations: a loft must never fold back
	var rings := []
	for i in range(stations.size() - 1, 0, -1): rings.append(_stab_ring(-stations[i], hz, "fixed"))
	for s in stations: rings.append(_stab_ring(s, hz, "fixed"))
	_instance("stab", _loft(rings, _skin(Finish.TAIL_H)), frame)
	var elevator := _hinge("elevator", frame, hinges)
	for sign in [-1.0, 1.0]:
		var el := []
		var inner: float = t.fin_thickness / 2.0 + 0.006 # clears the rudder that passes down between the elevators
		var horn_e: float = horn_s + HORN_CLEARANCE_M
		var el_stations: Array[float] = []
		for s in [inner, 0.3 * hs, 0.6 * hs, horn_e - STEP_M, horn_e + STEP_M, hs - 0.09, hs - 0.06, hs - 0.035, hs - 0.018, hs - 0.008, hs - END_GAP_M]:
			el_stations.append(s)
		el_stations.sort()
		for s in el_stations:
			el.append(_stab_ring(sign * s, hz, "moving"))
		_instance("elevator_" + ("right" if sign > 0 else "left"), _loft(el, alu), elevator)
	# Fin and rudder in a frame on the rudder hinge line. The lower rudder is the tail cone aft of the hinge; the fixed parts
	# end in a concave cut around its round nose, so any deflection clears.
	var fin_frame := Node3D.new()
	fin_frame.name = "fin_frame"
	fin_frame.position = Vector3(0, 0, t.rudder_hinge_z)
	root.add_child(fin_frame)
	_part(root, fin_frame, "fin")
	var rudder := _hinge("rudder", fin_frame, hinges)
	for label in ["rudder", "rudder_tab", "tail_light"]: _part(root, rudder, label)


# A wheel's pivot (rotation.x spins it) with its tyre and hub.
static func _wheel(root: Node3D, parent: Node3D, label: String, centre: Vector3) -> Node3D:
	var pivot := _pivot(label, parent, centre)
	for part in ["_tire", "_hub"]: _part(root, pivot, label + part)
	return pivot


static func _pivot(label: String, parent: Node3D, position: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = label
	node.position = position
	parent.add_child(node)
	return node


# P51-V16: each door is a patch of the closed airframe skin written in its hinge's frame: the hinge sits where the part does.
static func _door(root: Node3D, hinge_label: String, part_label: String) -> Node3D:
	var place: Transform3D = Visual.parts(_slot_materials())[part_label].transform
	var hinge := _pivot(hinge_label, root, place.origin)
	_part(root, hinge, part_label)
	return hinge


static func _gear(root: Node3D, rig: Dictionary) -> Dictionary:
	var g: Dictionary = D.gear
	var rt: Dictionary = g.retraction
	var gear := {}
	rig.merge({mains = {}, inner_doors = {}, tail_doors = {}})
	for sgn in [-1.0, 1.0]:
		var suffix := "right" if sgn > 0 else "left"
		# P51-11b: the leg hangs from its trunnion (source data, the deployed leg top inside the wing) on a pivot that swings
		# about the inclined hinge axis; the parts are drawn deployed in root coordinates under an offset node.
		var top := Vector3(sgn * float(rt.main_trunnion[0]), float(rt.main_trunnion[1]), float(rt.main_trunnion[2]))
		var pivot := _pivot("main_gear_%s_pivot" % suffix, root, top)
		var parts := _pivot("main_gear_%s_parts" % suffix, pivot, -top)
		var axis := Vector3(float(rt.main_hinge_axis_right[0]), float(rt.main_hinge_axis_right[1]), float(rt.main_hinge_axis_right[2]))
		if sgn < 0.0:
			axis = Vector3(axis.x, -axis.y, -axis.z) # mirror image of the right hinge
		rig.mains[suffix] = {pivot = pivot, axis = axis.normalized()}
		_part(root, parts, "main_strut_" + suffix)
		# The strut door travels with the leg and closes flush over the slot and the outer half of the wheel.
		_part(root, parts, "gear_door_" + suffix)
		gear[suffix] = _wheel(root, parts, "wheel_" + suffix, Vector3(sgn * g.track / 2.0, g.main_axle[1], g.main_axle[0]))
		if sgn < 0.0:
			# P51-V13, V16: the P-51D's landing light swings down from the rear edge of the left strut slot and works only with
			# the gear down.
			var hinge := _pivot("landing_lamp_hinge", root, LAMP_HINGE)
			var lamp := _part(root, hinge, "landing_lamp_left")
			rig["landing_lamp"] = {node = hinge, face = lamp.position + Vector3(0, 0, -LAMP_FACE_M)}
		# The inner door over the inboard half of the wheel, hinged beside the keel: open for the sequenced transit, closed with
		# the gear down and up (CARF: air-cylinder doors).
		rig.inner_doors[suffix] = {pivot = _door(root, "inner_door_%s_hinge" % suffix, "well_door_" + suffix), sign = sgn}
		# Tail-wheel doors (V06, P51-11b): hinged at the well's outer edges, meeting on the centreline.
		rig.tail_doors[suffix] = {pivot = _door(root, "tail_door_%s_hinge" % suffix, "tail_door_" + suffix), sign = sgn}
	# Tail wheel: a retraction pivot above and aft of the steering point (source data) swings the steering unit forward
	# into the tail cone; the steering pivot (about +Y) carries the short strut and the wheel.
	var steer_point := Vector3(0, skin_y(g.tail_axle[0], 0.0, false) + 0.006, g.tail_axle[0])
	var tail_pivot_point := Vector3(0, float(rt.tail_pivot[0]), float(rt.tail_pivot[1]))
	rig.tail = _pivot("tail_gear_pivot", root, tail_pivot_point)
	var steering := _pivot("tail_steering", rig.tail, steer_point - tail_pivot_point)
	_part(root, steering, "tail_strut")
	gear["tail"] = _wheel(root, steering, "wheel_tail", Vector3(0, g.tail_axle[1], g.tail_axle[0]) - steer_point)
	gear["steering"] = steering
	return gear


## P51-11b: the sequenced gear fractions of the session's accepted extension e (0 stowed, 1 down and locked). Doors move
## in the first and last door_phase of the travel, the legs in between; the inner doors are closed at both ends, the
## tail-wheel doors stay open with the gear down. The landing lamp lowers after the legs. The physics contact paths use the same leg fraction.
static func gear_phases(extension: float) -> Dictionary:
	var p: float = float(D.gear.retraction.door_phase)
	var e := clampf(extension, 0.0, 1.0)
	var legs := smoothstep(p, 1.0 - p, e)
	var inner := smoothstep(0.0, p, e) if e <= 0.5 else 1.0 - smoothstep(1.0 - p, 1.0, e)
	return {legs = legs, inner_doors = inner, tail_doors = smoothstep(0.0, p, e), lamp = smoothstep(1.0 - p, 1.0, e)}


## P51-11b: render the session's accepted gear extension. Rendering only; simulation owns deployment and loads.
static func set_gear(airplane: Dictionary, extension: float) -> void:
	if not is_finite(extension):
		return
	var rig: Dictionary = airplane.get("gear_rig", {})
	if rig.is_empty():
		return
	var rt: Dictionary = D.gear.retraction
	var ph := gear_phases(extension)
	var stow: float = 1.0 - float(ph.legs)
	for side in rig.mains:
		var m: Dictionary = rig.mains[side]
		var angle: float = deg_to_rad(float(rt.main_stow_deg)) * stow
		(m.pivot as Node3D).basis = Basis(m.axis, angle)
	(rig.tail as Node3D).rotation = Vector3(deg_to_rad(float(rt.tail_stow_deg)) * stow, 0.0, 0.0)
	(rig.landing_lamp.node as Node3D).rotation.x = PI / 2.0 * (1.0 - float(ph.lamp))
	for side in rig.inner_doors:
		var d: Dictionary = rig.inner_doors[side]
		(d.pivot as Node3D).rotation = Vector3(0, 0, -float(d.sign) * deg_to_rad(float(rt.inner_door_open_deg)) * float(ph.inner_doors))
	for side in rig.tail_doors:
		var t: Dictionary = rig.tail_doors[side]
		(t.pivot as Node3D).rotation = Vector3(0, 0, float(t.sign) * deg_to_rad(float(D.gear.tailwheel_doors.open_deg)) * float(ph.tail_doors))


static func _propeller(root: Node3D) -> Node3D:
	var p: Dictionary = D.propeller
	var s: Dictionary = D.spinner
	var thrust := Node3D.new()
	thrust.name = "thrust_frame"
	thrust.position = Vector3(0, 0, s.back_z)
	# V07: the drawing's down thrust tilts the spinner/propeller axis nose-down (forward -Z dips: negative rotation
	# about +X). Visual only: the physics thrust stays axial until P51-06 records the same angle in the data file.
	thrust.rotation.x = -deg_to_rad(float(p.down_thrust_deg))
	root.add_child(thrust)
	_part(root, thrust, "spinner")
	var propeller := _pivot("propeller", thrust, Vector3(0, 0, p.z - s.back_z))
	for k in int(p.blades): _part(root, propeller, "blade_%d" % k)
	return propeller


## P51-V15: the flown throws (degrees) for the inspector and the clearance checks: the data file's controls.max_throw, so
## the poses checked are the poses flown.
static func manual_throws_deg() -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	var t: Dictionary = (data as Dictionary).controls.max_throw
	return {aileron = float(t.aileron.value), elevator = float(t.elevator.value), rudder = float(t.rudder.value)}


# Trim-tab sleeve (V10): for each station the surface's own section is sampled at the tab's front (half thickness
# there) and at the trailing edge, and a 4-point wedge 1.5 mm proud of it is lofted along the stations. `ring_at`
# returns the section at a station as [[thickness, chord], ...] pairs (thickness axis first), `te` the chord at the TE.
static func _tab_sleeve(stations: Array, sections: Array, tes: Array, chord: float, thick_axis: Vector3, span_axis: Vector3, chord_axis: Vector3) -> ArrayMesh:
	var rings := []
	for i in stations.size():
		var te: float = tes[i]
		var z_f: float = te - chord
		var h_f := 0.0
		for pt in sections[i]:
			if absf(float(pt[1]) - z_f) < chord * 0.35: h_f = maxf(h_f, absf(float(pt[0])))
		h_f = maxf(h_f, 0.002)
		var ring: Array[Vector3] = []
		for corner in [[h_f + 0.0015, z_f], [0.0015, te + 0.001], [-0.0015, te + 0.001], [-(h_f + 0.0015), z_f]]:
			ring.append(span_axis * float(stations[i]) + thick_axis * float(corner[0]) + chord_axis * float(corner[1]))
		rings.append(ring)
	return _loft(rings, material(METAL, 0.45, 0.5))


# V10 details: gun ports, pitot, navigation lights and fuel caps from the Blender scene; the elevator trim tabs are native, so
# they follow the native elevators, and hang from the hinge.
static func _details(root: Node3D, hinges: Dictionary) -> void:
	var t: Dictionary = D.tail
	for sgn in [-1.0, 1.0]:
		var side := "right" if sgn > 0 else "left"
		for i in 3: _part(root, root, "gun_port_%s_%d" % [side, i])
		for label in ["nav_light_", "fuel_cap_"]: _part(root, root, label + side)
		var et: Dictionary = D.details.elevator_tab
		var inner: float = t.fin_thickness / 2.0 + 0.006 + float(et.s0)
		var tail_frame: Node3D = hinges.elevator.get_parent()
		var hz: float = tail_frame.position.z
		var stations := []
		var sections := []
		var tes := []
		for k in 4:
			var sp: float = lerpf(inner, inner + float(et.span), float(k) / 3.0)
			var section := []
			for v in _stab_ring(sgn * sp, hz, "moving"): section.append([v.y, v.z])
			stations.append(sgn * sp)
			sections.append(section)
			tes.append(_stab_plan(sp)[1] - hz)
		_instance("elevator_tab_" + side, _tab_sleeve(stations, sections, tes, float(et.chord), Vector3.UP, Vector3.RIGHT, Vector3.BACK), hinges.elevator)
	for label in ["pitot_mast", "pitot_tube"]: _part(root, root, label)


static func build() -> Dictionary:
	var root := Node3D.new()
	root.name = "airplane"
	root.set_meta("aircraft_id", D.id)
	root.set_meta("visual_revision", VISUAL_REVISION)
	root.set_meta("status", "experimental: visual model from scaled full-size dimensions and drawings")
	root.set_meta("evidence", "assets/aircraft/p51d-mustang-120/geometry.json (DATA.evidence)")
	var hinges := {}
	_airframe(root)
	var flaps := {}
	var frames := _wings(root, hinges, flaps)
	_tail(root, hinges)
	var gear_rig := {}
	var gear := _gear(root, gear_rig)
	set_gear({gear_rig = gear_rig}, 1.0) # the built (rest) pose is down and locked: tail doors open, inner doors closed
	_details(root, hinges)
	_light_anchors(root, hinges, gear_rig)
	var propeller := _propeller(root)
	return {root = root, propeller = propeller, hinges = hinges, gear = gear, frames = frames, flaps = flaps, gear_rig = gear_rig}


## P51-V13: tell the FW-35 night kit where this model's own lenses are, so its lights shine from them: the wing-tip
## lenses (each light just outboard of its lens), the tail light on the rudder (followed as the rudder moves) and the
## landing lamp on the left gear leg, gated on the gear down and locked. Model-local positions, nose −Z.
static func _light_anchors(root: Node3D, hinges: Dictionary, rig: Dictionary) -> void:
	var r: float = float(D.details.nav_lights.radius)
	var anchors := {}
	for side in ["left", "right"]:
		var lens := root.get_node("nav_light_" + side) as Node3D
		anchors["nav_" + side] = {position = lens.position + Vector3((-1.0 if side == "left" else 1.0) * (r + 0.003), 0, 0)}
	var tail := (hinges.rudder as Node3D).get_node("tail_light") as Node3D
	var tail_offset := tail.position + Vector3(0, 0, 0.008 + 0.003)
	anchors["nav_tail"] = {position = _root_point(hinges.rudder, root) * tail_offset, follow = str(root.get_path_to(hinges.rudder)), follow_offset = tail_offset}
	var lamp: Dictionary = rig.landing_lamp
	anchors["landing"] = {position = _root_point(lamp.node, root) * Vector3(lamp.face), follow = str(root.get_path_to(lamp.node)),
		follow_offset = lamp.face, gear_gated = true}
	root.set_meta("light_anchors", anchors)


static func _root_point(node: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## P51-11a: the session's accepted flap angle (degrees, trailing edge down) on both flap hinges. Rendering only.
static func set_flaps(airplane: Dictionary, degrees: float) -> void:
	if not is_finite(degrees):
		return
	for pivot: Node3D in airplane.get("flaps", {}).values():
		pivot.rotation = Vector3(deg_to_rad(clampf(degrees, 0.0, 60.0)), 0.0, 0.0)
