## FLP-04. Calm-water support about the installed aircraft datum. FRD, SI.
extends RefCounted

const Crossing := preload("res://physics/hull_crossing.gd")
const Boat := preload("res://physics/boat/model.gd")
const M := Boat.M
const RB := Boat.RB
const Lake := Boat.Lake
const LAW := "stepped-twin-calm-v1"
const RADIUS := 1.24
const BLADE_END := 0.56
const BLADE_ARM := -0.91
const HARD_ENTRY := 3.5 # m/s normal to the calm surface, gameplay estimate

var cells := PackedFloat64Array()
var keels := PackedFloat64Array()
var origin: PackedFloat64Array
var half_track: float
var native: RefCounted
var evaluator: Callable


func prepare(geometry: Script, cg_le: PackedFloat64Array, native_hull: RefCounted) -> void:
	native = native_hull
	evaluator = Callable(native, "hull_loads") if native != null else Boat.hull_loads
	origin = M.v3(cg_le[0], -cg_le[1], cg_le[2] - 0.13)
	half_track = geometry.FLOAT_TRACK * 0.5
	var sections: Array = geometry.FLOAT_SECTIONS
	for side in [-half_track, half_track]:
		for i in sections.size():
			var a: Array = sections[i]
			keels.append_array(M.add(origin, M.v3(a[0], side, a[2])))
			if i == 0: continue
			var b: Array = sections[i-1]
			var length := float(b[0]) - float(a[0])
			if length == 0.0: continue # vertical step
			var count := ceili(length / 0.09)
			for j in count:
				var t := (j + 0.5) / count
				var x := lerpf(b[0], a[0], t) + origin[0]
				var beam := lerpf(b[1], a[1], t)
				var bottom := lerpf(b[2], a[2], t) + origin[2]
				for strip in [-0.75, -0.25, 0.25, 0.75]:
					var y: float = side + origin[1] + beam * strip
					var z: float = bottom - absf(strip) * beam * geometry.CHINE_RISE_PER_HALF_BEAM
					cells.append_array(PackedFloat64Array([x, y, z, geometry.FLOAT_DECK + origin[2],
							0.5 * beam * length / count]))
		keels.append_array(M.add(origin, M.v3(BLADE_ARM, side, BLADE_END)))


func equilibrium(mass: float, lake: Dictionary, north: float, east: float, heading: float) -> PackedFloat64Array:
	if not lake.waves.is_empty() or Lake.shore_distance_validated(lake, north, east) < 3.0:
		return PackedFloat64Array()
	var solution := Boat._trim(cells, mass, 0.0, -0.31)
	if solution.is_empty() or not is_finite(solution[0]) or absf(solution[1]) > 0.25:
		return PackedFloat64Array()
	var body := PackedFloat64Array([north, east, lake.water_level_down_m + solution[0], 0, 0, 0])
	body.append_array(M.q_from_euler(heading, solution[1], 0))
	body.resize(RB.SIZE)
	return body


func _active_cells(body: PackedFloat64Array, lake: Dictionary) -> PackedFloat64Array:
	var shore := Lake.shore_distance_validated(lake, body[0], body[1])
	if shore > RADIUS: return cells
	if shore < -RADIUS: return PackedFloat64Array()
	var subset := PackedFloat64Array()
	var att := RB._att(body)
	for i in range(0, cells.size(), 5):
		var offset := M.q_rotate(att, cells.slice(i, i+3))
		if Lake._contains(lake.shoreline_ne_m, body[0]+offset[0], body[1]+offset[1]):
			subset.append_array(cells.slice(i, i+5))
	return subset


func water_loads(body: PackedFloat64Array, lake: Dictionary, rudder: float) -> PackedFloat64Array:
	# No height or polygon samples on a clear airborne stage. Keep the
	# independently swept aircraft collision path active even on these ticks.
	if body[2] + RADIUS < float(lake.water_level_down_m):
		return PackedFloat64Array()
	var plane := Boat.water_plane(body, 0, lake)
	var lowest := plane[0] + absf(plane[1])*0.85 + absf(plane[2])*0.36 + absf(plane[3])*0.45
	if lowest < 0: return PackedFloat64Array()
	# Close to the surface the section vertices bound every interior strip.
	# Account for the chine and flat deck at high bank angles.
	var touched := false
	for i in range(0, keels.size(), 3):
		var depth := plane[0] + plane[1]*keels[i] + plane[2]*keels[i+1] + plane[3]*keels[i+2]
		if depth + absf(plane[2])*0.056 + maxf(-plane[3], 0.0)*0.15 >= 0.0:
			touched = true
			break
	if not touched: return PackedFloat64Array()
	var active := _active_cells(body, lake)
	if active.is_empty(): return PackedFloat64Array()
	var loads: PackedFloat64Array = evaluator.call(body, plane, active, 0.0)
	if loads.size() != 6: return PackedFloat64Array([NAN])
	# A blade trails to starboard for right rudder. Resist flow normal to
	# the blade, including yaw rate. At rest it cannot generate a turn.
	var sn := M.sin_(rudder)
	var cs := M.cos_(rudder)
	var x := origin[0] + BLADE_ARM
	var z := origin[2] + BLADE_END - 0.045
	for y: float in [-half_track, half_track]:
		var depth := plane[0] + plane[1]*x + plane[2]*y + plane[3]*z
		var wet := clampf(depth + 0.045, 0.0, 0.09)
		if wet == 0: continue
		var offset := M.q_rotate(RB._att(body), M.v3(x,y,z))
		if Lake.shore_distance_validated(lake, body[0]+offset[0], body[1]+offset[1]) <= 0: continue
		var ax := body[3] + body[11]*z - body[12]*y
		var ay := body[4] + body[12]*x - body[10]*z
		var normal := ax*sn + ay*cs
		var force := -499.0 * wet * 0.045 * normal * sqrt(normal*normal + 2.0*ax*ax)
		loads[0] += force*sn
		loads[1] += force*cs
		loads[3] -= z*force*cs
		loads[4] += z*force*sn
		loads[5] += force*(x*cs - y*sn)
	return loads


## Solid ground and hard water entries are separate from ordinary support.
func impact(previous: PackedFloat64Array, body: PackedFloat64Array, lake: Dictionary) -> Dictionary:
	if maxf(previous[2], body[2]) + RADIUS < 0: return {}
	var shore := Lake.shore_distance_validated(lake, body[0], body[1])
	# Away from the rim even the deepest part of the aircraft must clear
	# the bed. Use the nearest possible inset, not the center depth.
	var level := float(lake.water_level_down_m)
	var near_shore := shore <= RADIUS or body[2] + RADIUS >= level + Lake._bed_depth(lake.bed_profile, shore - RADIUS)
	var att := RB._att(body)
	var old_att := RB._att(previous)
	var down := M.q_rotate(M.q_conj(att), M.v3(0, 0, 1))
	var old_down := M.q_rotate(M.q_conj(old_att), M.v3(0, 0, 1))
	# The normalized shortest quaternion arc never rotates a unit vector
	# farther than twice the length of the (sign-aligned) quaternion chord.
	var chord_sq := 0.0
	var dot := 0.0
	for axis in 4: dot += old_att[axis] * att[axis]
	for axis in 4:
		var delta := old_att[axis] - (att[axis] if dot >= 0.0 else -att[axis])
		chord_sq += delta * delta
	var turn := 2.0 * sqrt(chord_sq)
	var v0 := previous.slice(3, 6)
	var v1 := body.slice(3, 6)
	var omega0 := previous.slice(10, 13)
	var omega1 := body.slice(10, 13)
	var max_closing := maxf(M.dot(old_down, v0), M.dot(old_down, v1)) + turn * maxf(M.norm(v0), M.norm(v1))
	max_closing += RADIUS * maxf(M.norm(omega0), M.norm(omega1))
	var check_entry := max_closing >= HARD_ENTRY and maxf(previous[2], body[2]) + RADIUS >= level
	if not near_shore and not check_entry: return {}
	var start := previous.duplicate()
	var end := body.duplicate()
	start[2] -= level
	end[2] -= level
	var best := {}
	var first := INF
	for i in range(0, keels.size(), 3):
		var arm := keels.slice(i, i + 3)
		var z := body[2] + M.dot(down, arm)
		var old := previous[2] + M.dot(old_down, arm)
		# Shift the calm water plane to zero and use the same interpolated
		# pose as the aircraft incident. Check each previously dry probe.
		if check_entry and old < level and maxf(z, old) + RADIUS * turn >= level:
			var crossing := Crossing.reconstruct(start, end, arm)
			if crossing.available and crossing.fraction < first:
				var t := crossing.fraction
				var velocity := M.add(M.scale(v0, 1.0 - t), M.scale(v1, t))
				var rates := M.add(M.scale(omega0, 1.0 - t), M.scale(omega1, t))
				var closing := M.q_rotate(crossing.attitude, M.add(velocity, M.cross(rates, arm)))[2]
				if closing >= HARD_ENTRY and Lake._contains(lake.shoreline_ne_m,
						crossing.point_ned[0], crossing.point_ned[1]):
					best = {index = i/3, rule = "float_overload", fraction = t}
					first = t
		if not near_shore or z < 0.0: continue
		var point := M.add(body.slice(0,3), M.q_rotate(att, arm))
		if z < Lake._terrain_down(lake, point[0], point[1]): continue
		var before := M.add(previous.slice(0,3), M.q_rotate(old_att, arm))
		var lo := 0.0
		var hi := 1.0
		for iteration in 16:
			var t := (lo + hi) * 0.5
			var ground := Lake._terrain_down(lake, lerpf(before[0], point[0], t), lerpf(before[1], point[1], t))
			if lerpf(old, z, t) >= ground: hi = t
			else: lo = t
		if hi < first:
			best = {index = i/3, rule = "float_ground", fraction = hi}
			first = hi
	return best
