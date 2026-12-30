## FLP-04. Calm-water support about the installed aircraft datum. FRD, SI.
extends RefCounted

const Crossing := preload("res://physics/hull_crossing.gd")
const ShapeSweep := preload("res://physics/lake_shape_sweep.gd")
const Boat := preload("res://physics/boat/model.gd")
const M := Boat.M
const RB := Boat.RB
const Lake := Boat.Lake
const LAW := "stepped-twin-calm-v3"
const RADIUS := 1.24
const BLADE_END := 0.56
const BLADE_ARM := -0.91
const BLADE_HEIGHT := 0.09
const HARD_ENTRY := 3.5 # m/s normal to the calm surface, gameplay estimate

var cells := PackedFloat64Array()
var keels := PackedFloat64Array()
var origin: PackedFloat64Array
var half_track: float
var native: RefCounted
var evaluator: Callable

# A measured interior distance certifies an open disc of water. Only use
# this for containment, never for bed depth, sweep timing or bank blending.
var _shoreline := PackedFloat64Array()
var _clear_north := 0.0
var _clear_east := 0.0
var _clear_radius := 0.0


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
					var rise: float = (float(a[2]) - float(b[2]) \
							- absf(strip) * (float(a[1]) - float(b[1])) * geometry.CHINE_RISE_PER_HALF_BEAM) / length
					cells.append_array(PackedFloat64Array([x, y, z, geometry.FLOAT_DECK + origin[2],
							0.5 * beam * length / count, rise]))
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


func over_open_water(body: PackedFloat64Array, lake: Dictionary) -> bool:
	# Manhattan distance bounds horizontal travel from above. Leave the
	# entire float radius plus the contact tolerance inside the disc.
	return absf(body[0] - _clear_north) + absf(body[1] - _clear_east) < _clear_radius \
			and _shoreline == lake.get("shoreline_ne_m")


## For hull and rudder clipping only. Any value above RADIUS means fully wet
## coverage in plan view. Vertical immersion still uses each stage's pose.
func _support_clearance(body: PackedFloat64Array, lake: Dictionary) -> float:
	if over_open_water(body, lake): return INF
	var shore := Lake.shore_distance_validated(lake, body[0], body[1])
	if shore > RADIUS and is_finite(shore):
		if _shoreline != lake.shoreline_ne_m:
			_shoreline = lake.shoreline_ne_m.duplicate()
		_clear_north = body[0]
		_clear_east = body[1]
		_clear_radius = shore - RADIUS - Lake.CONTACT_EPSILON_M
	return shore


func _active_cells(body: PackedFloat64Array, lake: Dictionary, shore := NAN) -> PackedFloat64Array:
	if is_nan(shore): shore = Lake.shore_distance_validated(lake, body[0], body[1])
	if shore > RADIUS: return cells
	if shore < -RADIUS: return PackedFloat64Array()
	var subset := PackedFloat64Array()
	var att := RB._att(body)
	for i in range(0, cells.size(), Boat.CELL):
		var offset := M.q_rotate(att, cells.slice(i, i+3))
		if Lake._contains(lake.shoreline_ne_m, body[0]+offset[0], body[1]+offset[1]):
			subset.append_array(cells.slice(i, i+Boat.CELL))
	return subset


## Support of an enclosing box of both pontoons and blade tips along a body axis.
static func _projected_reach(x: float, y: float, z: float) -> float:
	return absf(x)*0.85 + absf(y)*0.36 + absf(z)*0.45


func water_loads(body: PackedFloat64Array, lake: Dictionary, rudder: float) -> PackedFloat64Array:
	# No height or polygon samples on a clear airborne stage. Keep the
	# independently swept aircraft collision path active even on these ticks.
	if body[2] + RADIUS < float(lake.water_level_down_m):
		return PackedFloat64Array()
	var plane := Boat.water_plane(body, 0, lake)
	var lowest := plane[0] + _projected_reach(plane[1], plane[2], plane[3])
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
	var shore := _support_clearance(body, lake)
	if shore < -RADIUS: return PackedFloat64Array()
	var active := _active_cells(body, lake, shore)
	var loads := PackedFloat64Array()
	if not active.is_empty():
		loads = evaluator.call(body, plane, active, 0.0)
		if loads.size() != 6: return PackedFloat64Array([NAN])
	# A blade trails to starboard for right rudder. Resist flow normal to
	# the blade, including yaw rate. At rest it cannot generate a turn.
	var sn := M.sin_(rudder)
	var cs := M.cos_(rudder)
	var x := origin[0] + BLADE_ARM
	var tip := origin[2] + BLADE_END
	for side in 2:
		var y := origin[1] + (-half_track if side == 0 else half_track)
		# Clip along the blade axis. The wet end can be the root when inverted.
		var bottom := plane[0] + plane[1]*x + plane[2]*y + plane[3]*tip
		var top := bottom - plane[3]*BLADE_HEIGHT
		if maxf(bottom, top) <= 0.0: continue
		var wet := BLADE_HEIGHT
		if minf(bottom, top) < 0.0:
			wet = maxf(bottom, top) / absf(plane[3])
		var z := tip - 0.5*wet if plane[3] >= 0.0 else tip - BLADE_HEIGHT + 0.5*wet
		if shore <= RADIUS:
			var offset := M.q_rotate(RB._att(body), M.v3(x,y,z))
			if not Lake._contains(lake.shoreline_ne_m, body[0]+offset[0], body[1]+offset[1]): continue
		if loads.is_empty(): loads.resize(6)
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


## Search earliest first along the same shortest nlerp as the contact pose.
## Signed distance to each polygon changes by at most the horizontal travel.
## Thus the smallest bank inset and largest shore gap bound the bank blend,
## and the smallest shore inset bounds the monotone bed profile.
static func _solid_entry(sweep: ShapeSweep, arm: PackedFloat64Array, travel_ne: float,
		travel_down: float, budget: Dictionary, lo: float, hi: float) -> float:
	budget.left -= 1
	if budget.left < 0: return NAN
	var mid := 0.5 * (lo + hi)
	var half := 0.5 * (hi - lo)
	var q := sweep.qa.duplicate()
	for axis in 4: q[axis] = lerpf(q[axis], sweep.qb[axis], mid)
	var offset := M.q_rotate(M.q_normalized(q), arm)
	var down := lerpf(sweep.start[2], sweep.finish[2], mid) + offset[2]
	var deepest := down + travel_down * half
	if deepest < 0.0: return INF
	var n := lerpf(sweep.start[0], sweep.finish[0], mid) + offset[0]
	var e := lerpf(sweep.start[1], sweep.finish[1], mid) + offset[1]
	var terrain := Lake._terrain_point_state(sweep.lake, n, e)
	var radius := travel_ne * half
	var shore := terrain[2] if terrain[0] > 0.5 else -terrain[2]
	var level := float(sweep.lake.water_level_down_m)
	if shore > radius:
		if deepest < level + Lake._bed_depth(sweep.lake.bed_profile, shore - radius): return INF
	elif terrain[1] > 0.5 and terrain[3] > radius:
		var bank := terrain[3] - radius
		if deepest < level * Lake._smoothstep(bank / (bank + radius - shore)): return INF
	if half < 1.0e-7 and down >= terrain[6] - Lake.CONTACT_EPSILON_M: return mid
	if half <= 1.0 / (1 << Lake.TOI_ITERATIONS): return NAN
	var first := _solid_entry(sweep, arm, travel_ne, travel_down, budget, lo, mid)
	if first != INF: return first
	return _solid_entry(sweep, arm, travel_ne, travel_down, budget, mid, hi)


## Solid ground and hard water entries are separate from ordinary support.
## An empty result is clear. An unresolved crossing refuses the candidate.
func impact(previous: PackedFloat64Array, body: PackedFloat64Array, lake: Dictionary) -> Dictionary:
	var deepest := maxf(previous[2], body[2]) + RADIUS
	if deepest < 0: return {}
	var att := RB._att(body)
	var old_att := RB._att(previous)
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
	var projected := _projected_reach(old_down[0], old_down[1], old_down[2])
	deepest = minf(deepest, maxf(previous[2], body[2]) + projected + RADIUS * turn)
	if deepest < 0.0: return {}
	var shore := Lake.shore_distance_validated(lake, body[0], body[1])
	var dn := body[0] - previous[0]
	var de := body[1] - previous[1]
	var travel := sqrt(dn*dn + de*de)
	var extent := RADIUS + travel
	var level := float(lake.water_level_down_m)
	var near_shore := shore <= extent or deepest >= level + Lake._bed_depth(lake.bed_profile, shore - extent)
	var flat := shore < -extent and Lake._signed_polygon_distance(lake.bank_ne_m, body[0], body[1]) < -extent
	var v0 := previous.slice(3, 6)
	var v1 := body.slice(3, 6)
	var omega0 := previous.slice(10, 13)
	var omega1 := body.slice(10, 13)
	var max_closing := maxf(M.dot(old_down, v0), M.dot(old_down, v1)) + turn * maxf(M.norm(v0), M.norm(v1))
	max_closing += RADIUS * maxf(M.norm(omega0), M.norm(omega1))
	var check_entry := max_closing >= HARD_ENTRY and deepest >= level and shore >= -extent
	if not near_shore and not check_entry: return {}
	var start: PackedFloat64Array
	var end: PackedFloat64Array
	if check_entry:
		start = previous.duplicate()
		end = body.duplicate()
		start[2] -= level
		end[2] -= level
	var sweep: ShapeSweep
	var down := M.q_rotate(M.q_conj(att), M.v3(0, 0, 1))
	var budget := {left = ShapeSweep.MAX_CELLS}
	var best := {}
	var first := INF
	for i in range(0, keels.size(), 3):
		var arm := keels.slice(i, i + 3)
		var z := body[2] + M.dot(down, arm)
		var old := previous[2] + M.dot(old_down, arm)
		var bound := maxf(z, old) + RADIUS * turn
		if bound < 0.0: continue
		# Shift the calm water plane to zero and use the same interpolated
		# pose as the aircraft incident. Check each previously dry probe.
		if check_entry and old < level and bound >= level:
			var crossing := Crossing.reconstruct(start, end, arm)
			if not crossing.available and crossing.reason != "no_crossing": return {ok = false}
			if crossing.available and crossing.fraction < first:
				var t := crossing.fraction
				var velocity := M.add(M.scale(v0, 1.0 - t), M.scale(v1, t))
				var rates := M.add(M.scale(omega0, 1.0 - t), M.scale(omega1, t))
				var closing := M.q_rotate(crossing.attitude, M.add(velocity, M.cross(rates, arm)))[2]
				if closing >= HARD_ENTRY and Lake._contains(lake.shoreline_ne_m,
						crossing.point_ned[0], crossing.point_ned[1]):
					best = {index = i/3, rule = "float_overload", fraction = t}
					first = t
		if not near_shore: continue
		var ground := INF
		if flat:
			if old >= 0.0:
				ground = 0.0
			else:
				var crossing := Crossing.reconstruct(previous, body, arm)
				if crossing.available: ground = crossing.fraction
				elif crossing.reason != "no_crossing": return {ok = false}
		else:
			if sweep == null: sweep = ShapeSweep.new(lake, previous, body, 0.0, 0.0)
			var rotation := sweep.angular_motion * M.norm(arm)
			ground = _solid_entry(sweep, arm, travel + rotation, absf(body[2] - previous[2]) + rotation,
					budget, 0.0, minf(first, 1.0))
			if is_nan(ground): return {ok = false}
		if ground < first:
			best = {index = i/3, rule = "float_ground", fraction = ground}
			first = ground
	return best
