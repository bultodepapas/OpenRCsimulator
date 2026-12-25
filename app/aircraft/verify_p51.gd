# P5-02 contract checks for the P-51D visual model (headless; no physics). Every expectation is derived from the
# generated geometry (p51d_geometry.gd), never hard-coded, so a rescaled geometry.json keeps the checks valid.
# Run: godot --headless --path app --script res://aircraft/verify_p51.gd   (exit 0 = all checks pass)
# Mutation self-checks (each run on the builder with the original backed up, then restored byte-identical, 2026-10-06):
#   A. wing_frame rotation.z = 0 (no dihedral): "dihedral at the tip" failed (-0.0007 m vs 0.1234 m) and "span"
#      failed (2.8308 m: the panel coordinate is span / cos(dihedral), so the projected span only matches with it).
#   B. aileron mesh parented to the static aileron_frame instead of the hinge: "aileron_* trailing edge down" and
#      "aileron_* sign matches the Stik" failed with zero travel.
#   C. fin/rudder axis map mirrored in z (TE toward the nose): "rudder trailing edge right" failed with x = -0.0004,
#      "rudder sign matches the Stik" and "length" failed.
extends SceneTree

const P51 := preload("res://aircraft/p51d_model.gd")
const Stik := preload("res://aircraft/ugly_stik_model.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")
const Commands := preload("res://input/commands.gd")
const Clearance := preload("res://aircraft/extra_clearance.gd") # generic mesh-pair clearance checker (EX-04), by mesh name
const D: Dictionary = preload("res://aircraft/p51d_geometry.gd").DATA

const SURFACE_NAMES := ["aileron_left", "aileron_right", "elevator", "rudder"]
const SPAN_TOLERANCE_M := 0.01
const LENGTH_TOLERANCE := 0.01
const TEST_ANGLE := 0.3 # rad applied to each hinge

var _checks := 0
var _failures := 0


func _check(label: String, passed: bool, detail := "") -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D: out.append(node)
	for child in node.get_children(): _meshes(child, out)


# Root-frame vertices of a mesh.
## P51-V14: side-view (z, y) area aft of z = 0 covered by the meshes under a hinge node, in the hinge's frame.
static func _side_area_aft(hinge: Node3D) -> float:
	var tris := []
	var box := Rect2()
	var first := true
	for m in hinge.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var to_hinge := Transform3D.IDENTITY
		var n: Node = mi
		while n != hinge:
			to_hinge = (n as Node3D).transform * to_hinge
			n = n.get_parent()
		var faces := mi.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var tri := PackedVector2Array()
			for k in 3:
				var v := to_hinge * faces[i + k]
				tri.append(Vector2(v.z, v.y))
				box = Rect2(tri[k], Vector2.ZERO) if first else box.expand(tri[k])
				first = false
			tris.append(tri)
	var cell := 0.001
	var nz := ceili(box.size.x / cell) + 1
	var ny := ceili(box.size.y / cell) + 1
	var covered := PackedByteArray()
	covered.resize(nz * ny)
	for tri: PackedVector2Array in tris:
		var lo := Vector2(minf(tri[0].x, minf(tri[1].x, tri[2].x)), minf(tri[0].y, minf(tri[1].y, tri[2].y)))
		var hi := Vector2(maxf(tri[0].x, maxf(tri[1].x, tri[2].x)), maxf(tri[0].y, maxf(tri[1].y, tri[2].y)))
		for iz in range(floori((lo.x - box.position.x) / cell), ceili((hi.x - box.position.x) / cell) + 1):
			for iy in range(floori((lo.y - box.position.y) / cell), ceili((hi.y - box.position.y) / cell) + 1):
				if iz < 0 or iy < 0 or iz >= nz or iy >= ny: continue
				var c := box.position + Vector2(iz + 0.5, iy + 0.5) * cell
				if c.x >= 0.0 and Geometry2D.point_is_inside_triangle(c, tri[0], tri[1], tri[2]):
					covered[iz * ny + iy] = 1
	var count := 0
	for b in covered: count += b
	return count * cell * cell


func _vertices(root: Node3D, m: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var t := root.global_transform.affine_inverse() * m.global_transform
	for v in m.mesh.get_faces(): out.append(t * v)
	return out


## Place of a part in the frame of one of its ancestors.
static func _relative(ancestor: Node3D, part: Node3D) -> Transform3D:
	return ancestor.global_transform.affine_inverse() * part.global_transform


## Fore-and-aft extent of a mesh near one spanwise station.
func _chord_at(root: Node3D, m: MeshInstance3D, station: float, half_width: float) -> float:
	var front := INF
	var back := -INF
	for v in _vertices(root, m):
		if absf(absf(v.x) - station) > half_width: continue
		front = minf(front, v.z)
		back = maxf(back, v.z)
	return maxf(back - front, 0.0)


func _bounds(root: Node3D, meshes: Array[MeshInstance3D]) -> AABB:
	var box := AABB()
	var first := true
	for m in meshes:
		for v in _vertices(root, m):
			if first:
				box = AABB(v, Vector3.ZERO)
				first = false
			else:
				box = box.expand(v)
	return box


func _hash(root: Node3D) -> int:
	var meshes: Array[MeshInstance3D] = []
	_meshes(root, meshes)
	var all := PackedVector3Array()
	for m in meshes: all.append_array(_vertices(root, m))
	return hash(all.to_byte_array())


# Trailing-edge travel of the meshes under a hinge for a rotation vector; returns [travel, others_moved].
func _travel(root: Node3D, airplane: Dictionary, key: String, rotation: Vector3, all_meshes: Array[MeshInstance3D]) -> Array:
	var under: Array[MeshInstance3D] = []
	_meshes(airplane.hinges[key], under)
	var before := {}
	for m in all_meshes: before[m] = _vertices(root, m)
	airplane.hinges[key].rotation = rotation
	var moved := 0
	var travel := Vector3.ZERO
	var aft_z := -INF
	for m in all_meshes:
		var after := _vertices(root, m)
		var b: PackedVector3Array = before[m]
		if under.has(m):
			# Displacement of the point farthest aft in the whole subtree (the trailing edge, not a control horn).
			for i in b.size():
				if b[i].z > aft_z:
					aft_z = b[i].z
					travel = after[i] - b[i]
		elif after != b:
			moved += 1
	airplane.hinges[key].rotation = Vector3.ZERO
	return [travel, moved]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var airplane := P51.build()
	var root: Node3D = airplane.root
	get_root().add_child(root)
	var w: Dictionary = D.wing
	var t: Dictionary = D.tail
	var g: Dictionary = D.gear
	var half: float = w.span / 2.0

	_check("root name", root.name == "airplane")
	_check("propeller node", airplane.propeller is Node3D and airplane.propeller.name == "propeller")
	_check("hinge keys", airplane.hinges.keys().size() == 4 and SURFACE_NAMES.all(func(k): return airplane.hinges.has(k)), str(airplane.hinges.keys()))
	for k in SURFACE_NAMES:
		_check("%s node name" % k, airplane.hinges[k].name == k + "_hinge")
		_check("%s rest pose" % k, airplane.hinges[k].transform.is_equal_approx(Transform3D.IDENTITY))
	for k in ["left", "right", "tail", "steering"]:
		_check("gear %s" % k, airplane.gear.has(k) and airplane.gear[k] is Node3D)
	for k in ["left", "right", "tail"]:
		_check("wheel node name %s" % k, airplane.gear.has(k) and airplane.gear[k].name == "wheel_" + k)
	_check("metadata", root.get_meta("aircraft_id", "") == D.id and String(root.get_meta("visual_revision", "")) == P51.VISUAL_REVISION
		and String(root.get_meta("status", "")).begins_with("experimental"))
	_check("manual throws", P51.manual_throws_deg().keys().size() == 3 and P51.manual_throws_deg().aileron > 0.0)

	var meshes: Array[MeshInstance3D] = []
	_meshes(root, meshes)
	var triangles := 0
	var finite := true
	for m in meshes:
		var faces := m.mesh.get_faces()
		triangles += faces.size() / 3
		_check("mesh %s has faces" % m.name, faces.size() > 0)
		for v in faces:
			if not v.is_finite(): finite = false
		if not m.global_transform.origin.is_finite(): finite = false
	_check("every vertex finite", finite)

	var box := _bounds(root, meshes)
	_check("span", absf(box.size.x - float(w.span)) <= SPAN_TOLERANCE_M, "%.4f m vs %.4f m" % [box.size.x, w.span])
	_check("symmetric", absf(box.position.x + box.end.x) < 0.001, str(box))
	var expected_length: float = absf(float(D.spinner.tip_z)) + float(t.rudder_te_bottom[0])
	_check("length spinner tip to rudder TE", absf(box.size.z / expected_length - 1.0) <= LENGTH_TOLERANCE, "%.4f m vs %.4f m" % [box.size.z, expected_length])
	_check("nose at the spinner tip", absf(box.position.z - float(D.spinner.tip_z)) < 0.003, "%.4f" % box.position.z)

	# Dihedral: mean height of the tip ring versus the root ring of the right wing.
	var tip_sum := Vector3.ZERO
	var tip_n := 0
	var root_sum := Vector3.ZERO
	var root_n := 0
	for m in meshes:
		if m.name == "wing_right_tip":
			for v in _vertices(root, m):
				if v.x > half - 0.0015:
					tip_sum += v
					tip_n += 1
		if m.name == "wing_right_root":
			for v in _vertices(root, m):
				if absf(v.x) < 0.0015:
					root_sum += v
					root_n += 1
	var rise := (tip_sum / maxi(tip_n, 1)).y - (root_sum / maxi(root_n, 1)).y
	var expected_rise := half * tan(deg_to_rad(float(w.dihedral_deg)))
	_check("dihedral at the tip", tip_n > 0 and root_n > 0 and absf(rise / expected_rise - 1.0) <= 0.10, "%.4f m vs %.4f m" % [rise, expected_rise])

	# Aileron hinge axes: swept with the constant-fraction hinge line, pointing toward +X on both sides.
	var hf: float = 1.0 - float(w.aileron_chord_fraction)
	var hz_inner: float = lerpf(w.le_z_root, w.le_z_tip, w.aileron_inner / half) + hf * lerpf(w.root_chord, w.tip_chord, w.aileron_inner / half)
	var hz_outer: float = lerpf(w.le_z_root, w.le_z_tip, w.aileron_outer / half) + hf * lerpf(w.root_chord, w.tip_chord, w.aileron_outer / half)
	var slope: float = (hz_outer - hz_inner) / (w.aileron_outer - w.aileron_inner)
	for side in [["aileron_right", 1.0], ["aileron_left", -1.0]]:
		var axis: Vector3 = (root.global_transform.affine_inverse() * airplane.hinges[side[0]].global_transform).basis.x.normalized()
		_check("%s axis along the swept hinge" % side[0], axis.x > 0.98 and absf(axis.z / axis.x - side[1] * slope) < 0.01 and signf(axis.y) == side[1],
			"%s, expected dz/dx %.4f" % [axis, side[1] * slope])
	var el_axis: Vector3 = (root.global_transform.affine_inverse() * airplane.hinges.elevator.global_transform).basis.x
	# The stab incidence rotates the tail frame about X, which leaves the hinge axis on X.
	_check("elevator axis parallel to X", absf(el_axis.z) < 1e-6 and absf(el_axis.y) < 1e-6, str(el_axis))
	var rud_axis: Vector3 = (root.global_transform.affine_inverse() * airplane.hinges.rudder.global_transform).basis.y
	_check("rudder axis vertical", rud_axis.is_equal_approx(Vector3.UP), str(rud_axis))

	# Motion: +TEST_ANGLE about the hinge's x moves the trailing edge down (ailerons, elevator); about y moves the rudder
	# trailing edge right (+X), as input/commands.gd produces. Nothing outside the hinge subtree may move.
	for k in SURFACE_NAMES:
		var rot := Vector3(0, TEST_ANGLE, 0) if k == "rudder" else Vector3(TEST_ANGLE, 0, 0)
		var result := _travel(root, airplane, k, rot, meshes)
		var travel: Vector3 = result[0]
		if k == "rudder":
			_check("rudder trailing edge right", travel.x > 0.01 and absf(travel.y) < 0.002, str(travel))
		else:
			_check("%s trailing edge down" % k, travel.y < -0.01 and absf(travel.x) < 0.005, str(travel))
		_check("%s moves nothing else" % k, result[1] == 0, "%d other meshes moved" % result[1])
	# Same sense as the Stik for the same hinge rotation.
	var stik := Stik.build()
	get_root().add_child(stik.root)
	var stik_meshes: Array[MeshInstance3D] = []
	_meshes(stik.root, stik_meshes)
	for k in SURFACE_NAMES:
		var rot := Vector3(0, TEST_ANGLE, 0) if k == "rudder" else Vector3(TEST_ANGLE, 0, 0)
		var mine: Vector3 = _travel(root, airplane, k, rot, meshes)[0]
		var theirs: Vector3 = _travel(stik.root, stik, k, rot, stik_meshes)[0]
		var component := "x" if k == "rudder" else "y"
		_check("%s sign matches the Stik" % k, signf(mine[component]) == signf(theirs[component]) and absf(theirs[component]) > 0.003, "p51 %s stik %s" % [mine, theirs])
	stik.root.free()

	# Propeller: data blade count, each blade a mesh, all turning with the propeller node, tip-to-tip = diameter.
	var blades: Array[MeshInstance3D] = []
	for child in airplane.propeller.get_children():
		if child is MeshInstance3D and String(child.name).begins_with("blade_"): blades.append(child)
	_check("blade meshes", blades.size() == int(D.propeller.blades), "%d" % blades.size())
	var prop_box := _bounds(airplane.propeller, blades)
	_check("propeller diameter", absf(prop_box.size.x - float(D.propeller.diameter)) < 0.002 and absf(prop_box.size.y - float(D.propeller.diameter)) < 0.002, str(prop_box.size))
	var before_spin := PackedVector3Array()
	for b in blades: before_spin.append_array(_vertices(root, b))
	airplane.propeller.rotation.z = 0.7
	var after_spin := PackedVector3Array()
	for b in blades: after_spin.append_array(_vertices(root, b))
	airplane.propeller.rotation.z = 0.0
	var spun := before_spin.size() == after_spin.size() and before_spin.size() > 0
	if spun:
		var max_move := 0.0
		for i in before_spin.size(): max_move = maxf(max_move, (after_spin[i] - before_spin[i]).length())
		spun = max_move > 0.1
	_check("blades turn with the propeller node", spun)
	var spinner_min_z := INF
	for m in meshes:
		if m.name == "spinner":
			for v in _vertices(root, m): spinner_min_z = minf(spinner_min_z, v.z)
	_check("spinner tip", absf(spinner_min_z - float(D.spinner.tip_z)) < 0.002, "%.4f" % spinner_min_z)

	# Gear: wheel bottoms at axle - radius, track from the data, nothing but wheels below the main wheels.
	var wheel_bottom: float = float(g.main_axle[1]) - float(g.main_wheel_diameter) / 2.0
	var lowest_other := INF
	var lowest_wheel := INF
	for m in meshes:
		var is_wheel := String(m.name).begins_with("wheel_")
		for v in _vertices(root, m):
			if is_wheel: lowest_wheel = minf(lowest_wheel, v.y)
			else: lowest_other = minf(lowest_other, v.y)
	_check("main wheels touch the lowest point", absf(lowest_wheel - wheel_bottom) < 0.002, "%.4f vs %.4f" % [lowest_wheel, wheel_bottom])
	_check("nothing below the wheels", lowest_other > wheel_bottom, "%.4f" % lowest_other)
	var track: float = airplane.gear.right.position.x - airplane.gear.left.position.x
	_check("track", absf(track - float(g.track)) < 0.002, "%.4f" % track)
	# V06, V16: the leg rakes forward by the data angle and joins trunnion and axle, the wheels have the data's size, the
	# tail-wheel doors hang below the tail cone; stowed, the strut door is part of the lower wing skin.
	for suffix in ["left", "right"]:
		var axle: Vector3 = airplane.gear[suffix].position
		var sgn := 1.0 if suffix == "right" else -1.0
		var trunnion := Vector3(sgn * float(g.retraction.main_trunnion[0]), float(g.retraction.main_trunnion[1]), float(g.retraction.main_trunnion[2]))
		var rake := rad_to_deg(atan2(trunnion.z - axle.z, trunnion.y - axle.y))
		_check("leg rake %s" % suffix, absf(rake - float(g.rake_deg)) < 0.5, "%.2f deg" % rake)
		var leg := _vertices(root, meshes.filter(func(m): return m.name == "main_strut_" + suffix)[0])
		var to_axle := INF
		var to_trunnion := INF
		for v in leg:
			to_axle = minf(to_axle, Vector2(v.y - axle.y, v.z - axle.z).length())
			to_trunnion = minf(to_trunnion, v.distance_to(trunnion))
		_check("the leg joins trunnion and axle %s" % suffix, to_axle < 0.002 and to_trunnion < 0.02, "%.4f %.4f" % [to_axle, to_trunnion])
		var tyre := _bounds(airplane.gear[suffix], [meshes.filter(func(m): return m.name == "wheel_%s_tire" % suffix)[0]] as Array[MeshInstance3D])
		_check("tyre size %s" % suffix, absf(tyre.size.y - float(g.main_wheel_diameter)) < 0.001 and absf(tyre.size.x - float(g.main_wheel_width)) < 0.001, str(tyre.size))
		P51.set_gear(airplane, 0.0)
		var frame: Transform3D = airplane.frames[suffix]
		var worst_gap := 0.0
		for v in _vertices(root, meshes.filter(func(m): return m.name == "gear_door_" + suffix)[0]):
			var q := frame.affine_inverse() * v
			var station := absf(q.x) * cos(deg_to_rad(float(w.dihedral_deg)))
			if station < 0.16: continue # there the belly is the lower skin
			var le: float = P51._le_z(station) - float(w.le_z_root)
			var skin := P51._wing_skin_point(sgn * station, (q.z - le) / P51._chord(station), false, true)
			if q.y < skin.y: worst_gap = maxf(worst_gap, skin.y - q.y)
		_check("stowed strut door flush with the lower wing skin %s" % suffix, worst_gap < 0.002, "%.4f m below it" % worst_gap)
		P51.set_gear(airplane, 1.0)
		var tail_door := meshes.filter(func(m): return m.name == "tail_door_" + suffix)
		var door_low := INF
		var hinge_y := 0.0
		if tail_door.size() == 1:
			hinge_y = P51._root_point(tail_door[0].get_parent() as Node3D, root).origin.y
			for v in _vertices(root, tail_door[0]): door_low = minf(door_low, v.y)
		_check("tail-wheel door hangs open %s" % suffix, tail_door.size() == 1 and door_low < hinge_y - 0.020, "%.4f below its hinge" % (hinge_y - door_low))
	airplane.gear.steering.rotation.y = 0.4
	_check("tail wheel steers with the pivot", not (root.global_transform.affine_inverse() * airplane.gear.tail.global_transform).basis.x.is_equal_approx(Vector3.RIGHT))
	airplane.gear.steering.rotation.y = 0.0

	# Shapes: scoop depth, fin height, stab span, canopy crown and the pilot under it.
	var lows := {}
	var highs := {}
	for m in meshes:
		var lo := INF
		var hi := -INF
		for v in _vertices(root, m):
			lo = minf(lo, v.y)
			hi = maxf(hi, v.y)
		lows[String(m.name)] = lo
		highs[String(m.name)] = hi
	var scoop_bottom := INF
	for row in D.scoop_stations: scoop_bottom = minf(scoop_bottom, row[2])
	# V16: the housing follows the North American lines; the three-view stations are drawn about 8 mm deeper.
	_check("scoop depth", absf(lows.scoop - scoop_bottom) < 0.010, "%.4f vs %.4f" % [lows.scoop, scoop_bottom])
	_check("fin height", absf(highs.fin - float(t.fin_top_y)) < 0.005 and absf(highs.rudder - float(t.fin_top_y)) < 0.01, "%.4f / %.4f" % [highs.fin, highs.rudder])
	var stab_box := _bounds(root, [meshes.filter(func(m): return m.name == "stab")[0]] as Array[MeshInstance3D])
	_check("stab span", absf(stab_box.size.x - 2.0 * float(t.stab_half_span)) < 0.005, "%.4f" % stab_box.size.x)
	# V04: faceted windscreen under the measured canopy line, opaque frames, hood rails, gunsight; the hood keeps the crown.
	var ws_mesh := meshes.filter(func(m): return m.name == "windscreen")
	_check("windscreen present", ws_mesh.size() == 1)
	var ws_over := 0.0
	for vtx in _vertices(root, ws_mesh[0]):
		ws_over = maxf(ws_over, vtx.y - P51.monotone(D.canopy.top, vtx.z))
	_check("windscreen never above the measured canopy line", ws_over <= 0.003, "%.4f" % ws_over)
	for name in ["windscreen_frame", "canopy_frame", "hood_rail_left", "hood_rail_right", "gunsight"]:
		var found := meshes.filter(func(m): return m.name == name)
		var opaque: bool = found.size() == 1 and range(found[0].mesh.get_surface_count()).all(func(k: int) -> bool:
			var mat: Material = found[0].mesh.surface_get_material(k)
			return mat is ShaderMaterial or (mat as StandardMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)
		_check("%s present and opaque" % name, opaque)
	# V10: gun ports on the leading edge, pitot under the right wing, antenna mast above the deck, trim tabs and tail
	# light on the moving surfaces, navigation lights at the tips.
	var de: Dictionary = D.details
	for side in ["left", "right"]:
		var sgn := 1.0 if side == "right" else -1.0
		for i in 3:
			var port := root.find_child("gun_port_%s_%d" % [side, i], true, false) as MeshInstance3D
			var x: float = sgn * float(de.gun_ports.x[i])
			var le_z: float = (airplane.frames[side] * P51._wing_skin_point(x, 0.0, true, true)).z
			_check("gun port %s %d sits on the leading edge" % [side, i], port != null and absf(port.position.z - le_z) < 0.005 and absf(port.position.x - x) < 0.002, "%s vs %.4f" % [port.position, le_z])
		var tab := root.find_child("elevator_tab_" + side, true, false)
		_check("elevator tab %s hangs from the elevator hinge" % side, tab != null and tab.get_parent().name == "elevator_hinge")
		var nav := root.find_child("nav_light_" + side, true, false) as MeshInstance3D
		_check("nav light %s at the tip" % side, nav != null and absf(nav.position.x) > float(D.wing.span) / 2.0 - 0.03, "%.4f" % (nav.position.x if nav else 0.0))
	var pitot := root.find_child("pitot_tube", true, false) as MeshInstance3D
	var wing_low: float = (airplane.frames["right"] * P51._wing_skin_point(float(de.pitot.x), float(de.pitot.chord_fraction), false)).y
	_check("pitot under the right wing", pitot != null and _bounds(root, [pitot]).position.x > 0.0 and _bounds(root, [pitot]).end.y < wing_low - 0.02, "%.4f < %.4f" % [_bounds(root, [pitot]).end.y if pitot else 0.0, wing_low])
	var mast := _bounds(root, [root.find_child("antenna_mast", true, false)] as Array[MeshInstance3D])
	_check("antenna mast rises above the deck", mast.end.y > P51.profile(mast.get_center().z, 2) + 0.08, "%.4f" % mast.end.y)
	var rtab := root.find_child("rudder_tab", true, false)
	_check("rudder tab hangs from the rudder hinge", rtab != null and rtab.get_parent().name == "rudder_hinge")
	var tl := root.find_child("tail_light", true, false)
	_check("tail light on the rudder", tl != null and tl.get_parent().name == "rudder_hinge")
	# V05: six exhaust stacks a side stay short: no vertex further than length + 3 mm outboard of the cowl beside them.
	# V07: cuffed blades (max chord 0.18-0.26 r) and the thrust frame dips by the drawing's down thrust.
	var ex: Dictionary = D.exhausts
	var stacks: Array[MeshInstance3D] = []
	for m in meshes:
		if String(m.name).begins_with("exhaust_") and m.name != "exhaust_shroud": stacks.append(m)
	var stack_box := _bounds(root, stacks)
	var cowl_half := 0.0
	for v in _vertices(root, meshes.filter(func(m): return m.name == "fuselage")[0]):
		if v.z > stack_box.position.z and v.z < stack_box.end.z and v.y > stack_box.position.y and v.y < stack_box.end.y: cowl_half = maxf(cowl_half, absf(v.x))
	_check("exhaust stacks protrude at most their length", stacks.size() == 2 * int(ex.count) and stack_box.end.x - cowl_half <= float(ex.length) + 0.003,
		"%d stacks, %.4f vs %.4f" % [stacks.size(), stack_box.end.x - cowl_half, ex.length])
	var chord_max := 0.0
	for row in D.propeller.blade.chord_fraction_of_radius: chord_max = maxf(chord_max, row[1])
	_check("cuffed paddle blade: max chord between 0.18 and 0.26 of the radius", chord_max >= 0.18 and chord_max <= 0.26, str(chord_max))
	var thrust_node: Node3D = root.find_child("thrust_frame", true, false)
	var forward: Vector3 = thrust_node.transform.basis * Vector3(0, 0, -1)
	_check("thrust axis dips by the drawing's down thrust", absf(forward.y + sin(deg_to_rad(float(D.propeller.down_thrust_deg)))) < 1e-4, str(forward))
	# V03, V16: the radiator duct is open at the front, its boundary-layer gutter clears the wing's lower skin, the exit door is
	# present, and the carburettor intake is the chin opening under the spinner.
	var mouth_top := -INF
	var mouth_z := INF
	for m in meshes:
		if m.name == "scoop":
			for vtx in _vertices(root, m): mouth_z = minf(mouth_z, vtx.z)
			for vtx in _vertices(root, m):
				if vtx.z < mouth_z + 0.006 and absf(vtx.x) < 0.03: mouth_top = maxf(mouth_top, vtx.y)
	var wing_under: Vector3 = airplane.frames["right"] * P51._wing_skin_point(0.03, mouth_z / P51._chord(0.03), false)
	_check("boundary-layer gutter between the scoop lip and the wing", wing_under.y - mouth_top > 0.012 and wing_under.y - mouth_top < 0.04, "%.4f" % (wing_under.y - mouth_top))
	_check("scoop exit door present", meshes.any(func(m): return m.name == "scoop_exit_door"))
	var intake := _bounds(root, [meshes.filter(func(m): return m.name == "carb_intake")[0]] as Array[MeshInstance3D])
	_check("carburettor intake under the spinner", intake.end.y < -0.05 and absf(intake.position.z - float(D.spinner.back_z)) < 0.01, str(intake))
	# V02: root leading-edge extension (measured), hinge lines untouched by it, tip rounded in plan, root fillets present.
	var root_mesh: MeshInstance3D = meshes.filter(func(m): return m.name == "wing_right_root")[0]
	var root_min_z := INF
	for v in _vertices(root, root_mesh): root_min_z = minf(root_min_z, v.z)
	var ext0: float = D.wing.root_extension[0][1]
	_check("root leading edge extended forward by the measured kink", absf(root_min_z - (float(D.wing.le_z_root) - ext0)) < 0.004, "%.4f vs %.4f" % [root_min_z, float(D.wing.le_z_root) - ext0])
	_check("extension ends inboard of the aileron (hinges untouched)", P51._root_ext(float(D.wing.aileron_inner)) == 0.0 and P51._root_ext(float(D.wing.flap_outer)) == 0.0)
	# V16: the shapes of the tips are measured on the drawn meshes, which the Blender generator lofts from the drawings.
	var tip_mesh: MeshInstance3D = meshes.filter(func(m): return m.name == "wing_right_tip")[0]
	var outermost := _bounds(root, [tip_mesh] as Array[MeshInstance3D]).end.x
	var tip_chord := _chord_at(root, tip_mesh, outermost - 0.002, 0.0025)
	_check("wing tip rounded in plan", tip_chord > 0.0 and tip_chord < 0.4 * float(w.tip_chord), "%.4f" % tip_chord)
	for side in ["left", "right"]:
		var fillet := meshes.filter(func(m): return m.name == "root_fillet_" + side)
		_check("root fillet %s present with faces" % side, fillet.size() == 1 and fillet[0].mesh.get_surface_count() > 0)
	# V01: tail shapes from the measured outlines. Fin LE monotone (no loops), stab tip rounded in plan, elevator horn
	# balance ahead of the hinge at the tip, and clearances of rudder/elevators against their neighbours at the flown
	# throws and at 45 deg (same checker as the Extra, tail pairs only).
	var fin_mesh: MeshInstance3D = meshes.filter(func(m): return m.name == "fin")[0]
	var le_ok := true
	var prev_z := -INF
	for y_step in 12:
		var y := lerpf(lows.fin + 0.01, highs.fin - 0.02, float(y_step) / 11.0)
		var z_min := INF
		for v in _vertices(root, fin_mesh):
			if absf(v.y - y) < 0.004: z_min = minf(z_min, v.z)
		if z_min < prev_z - 0.002: le_ok = false
		if z_min < INF: prev_z = z_min
	_check("fin leading edge sweeps aft monotonically with height", le_ok)
	# The tailplane's outline is North American drawing 73-21001. The elevator's balance ahead of the hinge sits in a cut-out of
	# the fixed surface, inboard of the tip.
	var stab_mesh: MeshInstance3D = meshes.filter(func(m): return m.name == "stab")[0]
	var tail_meshes: Array[MeshInstance3D] = [stab_mesh]
	for label in ["elevator_left", "elevator_right"]: tail_meshes.append(meshes.filter(func(m): return m.name == label)[0])
	var stab_end := _bounds(root, tail_meshes)
	_check("tailplane span", absf(stab_end.size.x - 2.0 * float(t.stab_half_span)) < 0.004, "%.4f vs %.4f" % [stab_end.size.x, 2.0 * float(t.stab_half_span)])
	var tail_tip := _chord_at(root, stab_mesh, float(t.stab_half_span) - 0.001, 0.0015)
	_check("stab tip rounded in plan (tip chord < 40 % of the fixed chord inboard)", tail_tip < 0.4 * _chord_at(root, stab_mesh, 0.30, 0.02), "%.4f" % tail_tip)
	var balance := Vector2(INF, -INF)
	var hinge_frame: Node3D = root.find_child("elevator_hinge", true, false)
	for m in meshes:
		if m.name != "elevator_right": continue
		var to_hinge := _relative(hinge_frame, m)
		for v in m.mesh.get_faces():
			var q := to_hinge * v
			if q.z < -0.030: balance = Vector2(minf(balance.x, absf(q.x)), maxf(balance.y, absf(q.x)))
	var inch: float = 0.0254 * float(D.scale.factor)
	_check("elevator balance sits in the drawing's cut-out (63.3 to 70.1 in)", balance.x > 63.3 * inch and balance.y < 70.1 * inch and balance.y - balance.x > 0.03, str(balance))
	# Hinge clearances live in verify_p51_clearance.gd (the Extra's checker needs ~5 s per pose and pair on these lofts).
	var fus_max_z := -INF
	for m in meshes:
		if m.name == "fuselage":
			for v in _vertices(root, m): fus_max_z = maxf(fus_max_z, v.z)
	_check("tail cone ends ahead of the rudder hinge", fus_max_z < float(t.rudder_hinge_z) - 0.002, "%.4f vs hinge %.4f" % [fus_max_z, t.rudder_hinge_z])
	# P51-V14: the visual rudder is the physics rudder. Its side area aft of the hinge (rudder and tab, in the hinge's own
	# frame, rasterized at 1 mm) is the NACA production rudder area, 10.41 ft2 at the model scale (P51-24), within 5 %.
	var rudder_hinge: Node3D = root.find_child("rudder_hinge", true, false)
	var rudder_area := _side_area_aft(rudder_hinge)
	var naca_area: float = 10.41 * pow(12.0 * 0.0254, 2) * pow(float(D.scale.factor), 2)
	_check("visual rudder side area is the NACA production rudder area (within 5 %)", absf(rudder_area / naca_area - 1.0) < 0.05,
		"%.4f vs %.4f m2" % [rudder_area, naca_area])
	# P51-V15: the drawn flap is the physics flap. The drawn hinge line lies at the data file's flap hinge fraction (left wing
	# frame, straight-LE chord at each station) and the fixed upper skin ends there within the cove. V16: the flap's nose is
	# round about that hinge, so it reaches ahead of it by the wing's half thickness.
	var physics: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(P51.DATA_PATH))
	var flap_hinge := float(physics.flaps.hinge_fraction.value)
	var wing_frame: Node3D = root.find_child("wing_frame_left", true, false)
	var cos_dihedral := cos(deg_to_rad(float(D.wing.dihedral_deg)))
	var fraction := func(q: Vector3) -> float:
		var station := absf(q.x) * cos_dihedral
		return (q.z - (P51._le_z(station) - float(D.wing.le_z_root))) / P51._chord(station)
	var flap_nose := INF
	var fixed_te := -INF
	for part in ["flap_left", "wing_left_ahead_of_flap"]:
		var mi: MeshInstance3D = root.find_child(part, true, false)
		var to_frame := _relative(wing_frame, mi)
		for v in mi.mesh.get_faces():
			var frac: float = fraction.call(to_frame * v)
			if part == "flap_left": flap_nose = minf(flap_nose, frac)
			else: fixed_te = maxf(fixed_te, frac)
	var hinge_place := _relative(wing_frame, root.find_child("flap_left_hinge", true, false) as Node3D)
	var hinge_error := 0.0
	for along in [-0.25, 0.0, 0.25]: hinge_error = maxf(hinge_error, absf(fraction.call(hinge_place * Vector3(along, 0, 0)) - flap_hinge))
	_check("visual flap is the physics flap (hinge line and fixed trailing edge at the hinge fraction)", hinge_error < 0.004 and absf(fixed_te - flap_hinge) < 0.012
		and flap_nose < flap_hinge and flap_hinge - flap_nose < 0.04, "hinge off by %.4f, nose %.4f, fixed TE %.4f, physics hinge %.4f" % [hinge_error, flap_nose, fixed_te, flap_hinge])
	var crown := -INF
	for p in D.canopy.top: crown = maxf(crown, p[1])
	# V16: the hood follows North American drawing R185, whose crown is 8 mm above the three-view line.
	_check("canopy crown", highs.canopy > crown - 0.001 and highs.canopy - crown < 0.010, "%.4f vs %.4f" % [highs.canopy, crown])
	var pilot_node: Node3D = root.find_child("pilot", false, false)
	var outside := 0
	var pilot_vertices := 0
	if pilot_node != null:
		var pilot_meshes: Array[MeshInstance3D] = []
		_meshes(pilot_node, pilot_meshes)
		for m in pilot_meshes:
			for v in _vertices(root, m):
				pilot_vertices += 1
				if v.y > P51.monotone(D.canopy.top, v.z) - 0.001 or absf(v.x) > P51.profile(v.z, 1): outside += 1
	_check("pilot inside the canopy", pilot_vertices > 0 and outside == 0, "%d of %d vertices outside" % [outside, pilot_vertices])
	var glass: Material = (root.find_child("canopy", false, false) as MeshInstance3D).mesh.surface_get_material(0)
	_check("canopy transparent", glass is StandardMaterial3D and glass.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and is_equal_approx(glass.albedo_color.a, P51.GLASS_ALPHA))
	var skin: Material = (root.find_child("fuselage", false, false) as MeshInstance3D).mesh.surface_get_material(0)
	_check("natural-metal fuselage", P51.Finish.metallic_of(skin) >= 0.6, "%.2f" % P51.Finish.metallic_of(skin))
	# V08: the finish shader draws every fixed skin (fuselage, wing skins, stab, fin) with its own part; it never reads TIME.
	var finish_parts := {"fuselage": P51.Finish.FUSELAGE, "wing_left_root": P51.Finish.WING, "wing_right_ahead_of_aileron": P51.Finish.WING, "stab": P51.Finish.TAIL_H, "fin": P51.Finish.TAIL_V, "elevator_left": P51.Finish.ELEVATOR, "aileron_right": P51.Finish.CONTROL,
		"flap_left": P51.Finish.CONTROL, "rudder": P51.Finish.RUDDER, "rudder_tab": P51.Finish.RUDDER, "anti_glare": P51.Finish.GLARE, "root_fillet_left": P51.Finish.PLAIN}
	for label in finish_parts:
		var mesh := root.find_child(label, true, false) as MeshInstance3D
		var mat: Material = mesh.mesh.surface_get_material(0) if mesh else null
		var ok: bool = mat is ShaderMaterial and int((mat as ShaderMaterial).get_shader_parameter("part")) == finish_parts[label]
		_check("finish part on %s" % label, ok)
	var reads_time := RegEx.create_from_string("(?m)^\\s*[^/\\s].*\\bTIME\\b")
	for source in ["p51d_skin.gdshaderinc", "p51d_skin_surface.gdshaderinc", "p51d_factory.gdshader"]:
		_check("%s never reads TIME" % source, reads_time.search(FileAccess.get_file_as_string("res://aircraft/" + source)) == null)
	# procedural_skin.gd edits these two lines as text for a player's own sheet.
	for line in ["vec3 c = base;", "SPECULAR = 0.5;"]: _check("one '%s' for the player's sheet" % line, P51.Finish.SHADER.code.count(line) == 1)
	# Each part's paint frame is its place in the airplane, so that artwork crosses the joints in one piece. The gear doors count
	# when they are shut.
	var out_of_place := []
	P51.set_gear(airplane, 0.0)
	for m in meshes:
		for s in m.mesh.get_surface_count():
			var paint := m.mesh.surface_get_material(s) as ShaderMaterial
			if paint == null or paint.shader != P51.Finish.SHADER: continue
			var frame: Projection = paint.get_shader_parameter("paint_to_model")
			var place := Projection(_relative(root, m))
			for c in 4:
				if not frame[c].is_equal_approx(place[c]) and (frame[c] - place[c]).length() > 1e-4: out_of_place.append(m.name)
	P51.set_gear(airplane, 1.0)
	_check("paint frames match the parts' places", out_of_place.is_empty(), str(out_of_place))

	# Deterministic: a second build hashes identically.
	var again := P51.build()
	get_root().add_child(again.root)
	_check("deterministic build", _hash(root) == _hash(again.root))
	again.root.free()

	print("p51 preview: %d meshes, %d triangles, extent %.3f x %.3f x %.3f m" % [meshes.size(), triangles, box.size.x, box.size.y, box.size.z])
	print("verify_p51: %d checks, %d failed%s" % [_checks, _failures, "" if _failures == 0 else " FAIL"])
	root.free()
	quit(1 if _failures > 0 else 0)
