# Visual model of a 1/4-scale P-51D Mustang (120 cc class, span 2.82 m). P51-V16: every mesh comes from Blender (p51d_visual.gd,
# generator in assets/aircraft/p51d-mustang-120/blender/). The frames, hinge lines and gear rig are built here from the generated
# p51d_geometry.gd (see its DATA.evidence), so each surface turns about the hinge line the physics uses. Interface as the
# Stik/Extra builders: build() -> {root, propeller, hinges, gear}; hinge nodes carry only the commanded deflection, their static
# parent frames carry dihedral, incidence and sweep:
#   wing (incidence about +X, pivot at the root LE on the chord plane) > wing_frame_<side> (dihedral about +Z)
#   > aileron_frame_<side> (hinge sweep about +Y; local +X along the hinge toward +X, +Y up, +Z aft) > <key>_hinge.
#   tail_frame (stab incidence about +X, on the mean elevator hinge) > elevator_hinge;  fin_frame > rudder_hinge.
# Positive hinge rotation.x moves the trailing edge DOWN (ailerons, elevator); positive rotation.y moves the rudder
# trailing edge RIGHT (+X): the sense input/commands.gd hinge_rotations() produces, same as the Stik and the Extra.
# Finish: p51d_finish.gd, one material per skin part; the liveries replace it (render/vehicle_paint.gd).
extends RefCounted

const Geometry := preload("res://aircraft/p51d_geometry.gd")
const D: Dictionary = Geometry.DATA
const Finish := preload("res://aircraft/p51d_finish.gd")
const Visual := preload("res://aircraft/p51d_visual.gd")
const Linkage := preload("res://aircraft/p51d_linkage.gd")
const VISUAL_REVISION := "p51d-mustang-120-v2"
const RED := Color("b8232c")
const YELLOW := Color("e9c227")
const GLASS := Color("1c2733")
const GLASS_ALPHA := 0.16
const METAL := Color("8b9299")
const TIRE := Color("1a1c20")
const PROP := Color("24262b")
## P51-V12: estimated canister outlet radius (an MTW 110-class outlet, about 16 mm bore) and its height above the door edge;
## the open door runs from its hinge to its trailing edge along these [y, z] points (blender/parts_body.py exit_door).
const EXHAUST_OUTLET_RADIUS_M := 0.008
const EXHAUST_LIP_M := 0.005
const EXIT_DOOR_HINGE := [-0.2179, 0.8483]
const EXIT_DOOR_EDGE := [-0.1719, 1.0082]
## P51-V16: Blender parts fixed to the airplane frame.
const AIRFRAME_PARTS := ["fuselage", "cowl_band", "cowl_screws", "anti_glare", "carb_intake", "carb_throat", "exhaust_shroud", "scoop", "scoop_throat", "scoop_outlet",
	"scoop_exit_door", "windscreen", "windscreen_frame", "canopy", "canopy_frame", "hood_rail_left", "hood_rail_right", "hood_slot", "cockpit_tub", "gunsight",
	"gunsight_glass", "armour_plate", "root_fillet_left", "root_fillet_right", "tail_well", "stab_fillet_left", "stab_fillet_right", "tail_seals", "antenna_mast"]
const PILOT_PARTS := ["pilot_torso", "pilot_kit", "pilot_neck", "pilot_head", "pilot_helmet", "pilot_goggles"]
const EXHAUSTS_PER_SIDE := 6
## P51-V15: the physics data file (flown throws for the inspector and clearance checks).
const DATA_PATH := "res://data/aircraft/p51d_mustang_120.json"
const LAMP_FACE_M := 0.0040 # landing-lamp lens ahead of the lamp's origin (blender/parts_wing.py landing_lamp)
const LAMP_HINGE := Vector3(-0.342, -0.163, 0.137) # rear edge of the left strut slot (blender/parts_wing.py LAMP_PIN)
## Doors are drawn open in the built pose; paint is laid out on the closed aircraft.
const DOORS := ["gear_door_left", "gear_door_right", "well_door_left", "well_door_right", "tail_door_left", "tail_door_right"]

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


## P51-V16: the project material for each material slot of p51d_visual.glb. A number is a skin part of p51d_finish.gd.
static func _slot_materials() -> Dictionary:
	if _slots.is_empty():
		var lens := func(color: String) -> StandardMaterial3D:
			return material(Color(color), 0.15)
		_slots = {
			skin_fuselage = Finish.FUSELAGE, skin_nose = Finish.FUSELAGE, skin_wing = Finish.WING, skin_tail_h = Finish.TAIL_H, skin_tail_v = Finish.TAIL_V,
			skin_plain = Finish.PLAIN, skin_ctrl = Finish.CONTROL, skin_elev = Finish.ELEVATOR, skin_rudder = Finish.RUDDER, skin_spinner = Finish.SPINNER,
			skin_glare = Finish.GLARE, red = material(RED, 0.35), yellow = material(YELLOW, 0.4),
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


static func _thickness_ratio(span: float) -> float:
	var w: Dictionary = D.wing
	return lerpf(w.root_thickness_ratio, w.tip_thickness_ratio, span / (w.span / 2.0))


# Wing stations are projected (plan-view) spans; the dihedral frame's X runs along the tilted panel, so the panel
# coordinate is span / cos(dihedral) and the projected span of the model stays exactly D.wing.span.
static func _panel_x(x_projected: float) -> float:
	return x_projected / cos(deg_to_rad(D.wing.dihedral_deg))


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
	var wing := Node3D.new()
	wing.name = "wing"
	wing.position = Vector3(0, w.chord_plane_y, w.le_z_root)
	wing.rotation.x = deg_to_rad(w.incidence_deg) # positive: trailing edge down = nose up
	root.add_child(wing)
	var frames := {}
	for sign in [-1.0, 1.0]:
		var suffix := "right" if sign > 0 else "left"
		var frame := Node3D.new()
		frame.name = "wing_frame_" + suffix
		frame.rotation.z = sign * deg_to_rad(w.dihedral_deg)
		wing.add_child(frame)
		frames[suffix] = wing.transform * frame.transform
		for label in ["wing_%s_root", "wing_%s_ahead_of_flap", "wing_%s_between", "wing_%s_ahead_of_aileron", "wing_%s_tip", "wing_%s_fittings", "wheel_well_%s"]:
			_part(root, frame, label % suffix)
		# P51-11a: the plain flap on its own hinge (constant chord fraction on the camber line, like the aileron), driven by
		# set_flaps(); positive rotation.x lowers the trailing edge.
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
		for label in ["flap_", "horn_flap_"]: _part(root, flap_pivot, label + suffix)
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
		for label in ["aileron_", "horn_aileron_"]: _part(root, pivot, label + suffix)
	return frames


# V01: stab planform from the measured AN 01-60-3 plan view (clamped outside the samples), rounded in plan over the last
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


static func _tail(root: Node3D, hinges: Dictionary) -> void:
	var t: Dictionary = D.tail
	var hs: float = t.stab_half_span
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
	for label in ["stab", "stab_fittings"]: _part(root, frame, label)
	var elevator := _hinge("elevator", frame, hinges)
	for label in ["elevator_left", "elevator_right", "elevator_tab_left", "elevator_tab_right", "horn_elevator"]: _part(root, elevator, label)
	# Fin and rudder in a frame on the rudder hinge line. The lower rudder is the tail cone aft of the hinge; the fixed parts
	# end in a concave cut around its round nose, so any deflection clears.
	var fin_frame := Node3D.new()
	fin_frame.name = "fin_frame"
	fin_frame.position = Vector3(0, 0, t.rudder_hinge_z)
	root.add_child(fin_frame)
	_part(root, fin_frame, "fin")
	var rudder := _hinge("rudder", fin_frame, hinges)
	for label in ["rudder", "rudder_tab", "horn_rudder", "tail_light"]: _part(root, rudder, label)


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


# V10 details: gun ports, pitot, navigation lights and fuel caps.
static func _details(root: Node3D) -> void:
	for sgn in [-1.0, 1.0]:
		var side := "right" if sgn > 0 else "left"
		for i in 3: _part(root, root, "gun_port_%s_%d" % [side, i])
		for label in ["nav_light_", "fuel_cap_"]: _part(root, root, label + side)
	for label in ["pitot_mast", "pitot_tube"]: _part(root, root, label)


# P51-V16: pushrods, servo arms and rudder cables. The GLB holds each rod at its horn's pin, and the other pins as points.
static func _linkages(root: Node3D, hinges: Dictionary, flaps: Dictionary) -> Array[Dictionary]:
	var links: Array[Dictionary] = []
	for side: String in ["left", "right"]:
		for key: String in ["aileron_" + side, "flap_" + side]:
			var hinge: Node3D = hinges[key] if hinges.has(key) else flaps[side]
			var frame := hinge.get_parent() as Node3D
			var rod := _part(root, frame, "rod_" + key)
			links.append(Linkage.rod(hinge, rod, rod.position, _pin(root, frame, "arm_" + key), _pin(root, frame, "servo_" + key)))
		var fin := (hinges.rudder as Node3D).get_parent() as Node3D
		links.append(Linkage.cable(hinges.rudder, _part(root, fin, "rudder_cable_" + side), _pin(root, fin, "cable_post_" + side)))
	var tail := (hinges.elevator as Node3D).get_parent() as Node3D
	var both := _part(root, tail, "rod_elevator")
	var arms := _part(root, tail, "arm_elevator")
	links.append(Linkage.rod(hinges.elevator, both, both.position, _pin(root, tail, "pin_elevator"), arms.position, arms))
	return links


static func _pin(root: Node3D, frame: Node3D, label: String) -> Vector3:
	return _root_point(frame, root).affine_inverse() * Visual.point(label)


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
	set_gear({gear_rig = gear_rig}, 0.0)
	for label: String in DOORS:
		var door := root.find_child(label, true, false) as MeshInstance3D
		Finish.lay_out(door.mesh, _root_point(door, root))
	set_gear({gear_rig = gear_rig}, 1.0) # the built (rest) pose is down and locked: tail doors open, inner doors closed
	_details(root)
	var links := _linkages(root, hinges, flaps)
	_light_anchors(root, hinges, gear_rig)
	var propeller := _propeller(root)
	return {root = root, propeller = propeller, hinges = hinges, gear = gear, frames = frames, flaps = flaps, gear_rig = gear_rig, p51_linkage = links}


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
	Linkage.apply(airplane)
