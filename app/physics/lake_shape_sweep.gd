## Rigid body contact with the moving water surface. A shape is a point, a box
## or a disc with optional axial thickness. Only an in-shore witness can hit.
extends RefCounted

const M := preload("res://physics/math3d.gd")
const Lake := preload("res://physics/lake_surface.gd")

enum Result { CLEAR, HIT, UNRESOLVED }
const MAX_CELLS := 4096 # Shared across every part in one sweep.

var lake: Dictionary
var start: PackedFloat64Array
var finish: PackedFloat64Array
var qa: PackedFloat64Array
var qb: PackedFloat64Array
var time_a: float
var time_b: float
var angular_motion: float
var wave_slope := 0.0
var wave_speed := 0.0
var highest: float
var _down_at_start: PackedFloat64Array
var _vertical_clearance: float
var _remaining_cells := MAX_CELLS

func _init(definition: Dictionary, previous: PackedFloat64Array, current: PackedFloat64Array,
		start_time: float, end_time: float) -> void:
	lake = definition
	start = previous.slice(0, 3)
	finish = current.slice(0, 3)
	qa = M.q_normalized(previous.slice(6, 10))
	qb = M.q_normalized(current.slice(6, 10))
	var dot := 0.0
	for i in 4:
		dot += qa[i] * qb[i]
	var difference_sq := 0.0
	for i in 4:
		if dot < 0.0:
			qb[i] = -qb[i]
		difference_sq += (qb[i] - qa[i]) * (qb[i] - qa[i])
	# Shortest normalized linear interpolation has pre-normalization length >= sqrt(1/2).
	angular_motion = 2.0 * sqrt(2.0 * difference_sq)
	time_a = start_time
	time_b = end_time
	highest = float(lake.water_level_down_m)
	_down_at_start = M.q_rotate(M.q_conj(qa), M.v3(0, 0, 1))
	for wave: Dictionary in lake.waves:
		highest -= float(wave.amplitude_m)
		# The shore fade is smoothstep(distance/fade), whose largest slope is 1.5/fade.
		wave_slope += wave.amplitude_m * (TAU / wave.wavelength_m + 1.5 / lake.wave_bounds.shore_fade_m)
		wave_speed += wave.amplitude_m * TAU / wave.period_s
	_vertical_clearance = highest - Lake.CONTACT_EPSILON_M - maxf(start[2], finish[2])

static func clear_of_lake(definition: Dictionary, previous: PackedFloat64Array, current: PackedFloat64Array,
		reach: float) -> bool:
	var margin := reach + Lake.CONTACT_EPSILON_M
	if maxf(previous[2], current[2]) + margin < float(definition.water_level_down_m) - float(definition.wave_bounds.max_amplitude_m):
		return true
	var n := (previous[0] + current[0]) * 0.5
	var e := (previous[1] + current[1]) * 0.5
	var dn := current[0] - previous[0]
	var de := current[1] - previous[1]
	return Lake.shore_distance_validated(definition, n, e) < -(margin + 0.5 * sqrt(dn * dn + de * de))

func point(arm: PackedFloat64Array) -> Result:
	return _search(arm, [], false)

func box(center: PackedFloat64Array, half: PackedFloat64Array) -> Result:
	return _search(center, [M.v3(half[0], 0, 0), M.v3(0, half[1], 0), M.v3(0, 0, half[2])], false)

func disc(hub: PackedFloat64Array, axis: PackedFloat64Array, radius: float, thickness := 0.0) -> Result:
	var normal := M.scale(axis, 1.0 / M.norm(axis))
	var reference := M.v3(1, 0, 0) if absf(normal[0]) < 0.9 else M.v3(0, 1, 0)
	var u := M.cross(normal, reference)
	u = M.scale(u, radius / M.norm(u))
	var axes: Array = [u, M.cross(normal, u)]
	if thickness > 0.0:
		axes.append(M.scale(normal, thickness))
	return _search(hub, axes, true)

## Bisect time and body coordinates only where bounds overlap both water and
## shoreline. Clipping a disc uses u²+v² <= 1, including during subdivision.
func _search(center: PackedFloat64Array, axes: Array, circular: bool) -> Result:
	var reach := M.norm(center)
	# The support of the enclosing box bounds the disc too. Any point's further
	# descent due to rotation is at most its distance from the origin times the
	# bounded angular path. Level overflights can discard every part here.
	var down_support := M.dot(_down_at_start, center)
	for axis: PackedFloat64Array in axes:
		reach += M.norm(axis)
		down_support += absf(M.dot(_down_at_start, axis))
	if down_support + angular_motion * reach < _vertical_clearance:
		return Result.CLEAR
	# Check the lowest oriented point at each end before searching grazing boundaries.
	if _deepest_wet(start, qa, time_a, center, axes, circular) or _deepest_wet(finish, qb, time_b, center, axes, circular):
		return Result.HIT
	var delta := M.sub(finish, start)
	var travel_ne := sqrt(delta[0] * delta[0] + delta[1] * delta[1]) + angular_motion * reach
	var travel_d := absf(delta[2]) + angular_motion * reach
	var cell := PackedFloat64Array([0.0, 1.0])
	for i in axes.size():
		cell.append_array(PackedFloat64Array([-1.0, 1.0]))
	var stack: Array[PackedFloat64Array] = [cell]
	while not stack.is_empty():
		_remaining_cells -= 1
		if _remaining_cells < 0: return Result.UNRESOLVED
		cell = stack.pop_back()
		if circular and _outside_disc(cell): continue
		var f := 0.5 * (cell[0] + cell[1])
		var width := 0.5 * (cell[1] - cell[0])
		var q := qa.duplicate()
		for i in 4:
			q[i] = lerpf(qa[i], qb[i], f)
		q = M.q_normalized(q)
		var position := M.add(start, M.scale(delta, f))
		var t := lerpf(time_a, time_b, f)
		if circular and _deepest_wet(position, q, t, center, axes, true): return Result.HIT
		var world_center := M.add(position, M.q_rotate(q, center))
		var world := world_center
		var ne_radius := travel_ne * width
		var down_radius := travel_d * width
		var wave_travel := wave_speed * absf(time_b - time_a) * width
		var scores := PackedFloat64Array([down_radius + wave_slope * ne_radius + wave_travel])
		var horizontal := PackedFloat64Array([ne_radius])
		for i in axes.size():
			var col := 2 + 2 * i
			var mid := (cell[col] + cell[col + 1]) * 0.5
			var half := (cell[col + 1] - cell[col]) * 0.5
			var axis := M.q_rotate(q, axes[i])
			world = M.add(world, M.scale(axis, mid))
			var h := sqrt(axis[0] * axis[0] + axis[1] * axis[1]) * half
			var d := absf(axis[2]) * half
			ne_radius += h
			down_radius += d
			horizontal.append(h)
			scores.append(d + wave_slope * h)
		if world[2] + down_radius < highest - Lake.CONTACT_EPSILON_M: continue
		var shore := Lake.shore_distance_validated(lake, world[0], world[1])
		if shore < -ne_radius - Lake.EDGE_EPSILON_M: continue
		# Continue the bounded height function outside the water at its mean datum.
		var water := Lake.contact_height_down_validated(lake, world, t, shore)
		if world[2] + down_radius + wave_slope * ne_radius + wave_travel < water - Lake.CONTACT_EPSILON_M: continue
		if shore >= 0.0 and world[2] >= water - Lake.CONTACT_EPSILON_M:
			if not circular or _disc_midpoint_inside(cell):
				return Result.HIT
		if circular and shore - ne_radius > float(lake.wave_bounds.shore_fade_m):
			var tangent := _disc_tangent_bound(world_center, world, q, axes, cell, t, water,
				ne_radius, travel_ne * width, travel_d * width, absf(time_b - time_a) * width)
			if tangent == Result.HIT: return Result.HIT
			if tangent == Result.CLEAR: continue
		var split := 0
		for i in scores.size():
			if absf(shore) <= ne_radius + Lake.EDGE_EPSILON_M:
				scores[i] += horizontal[i]
			if scores[i] > scores[split]: split = i
		split *= 2
		var middle := (cell[split] + cell[split + 1]) * 0.5
		if middle == cell[split] or middle == cell[split + 1]: return Result.UNRESOLVED
		var other := cell.duplicate()
		other[split + 1] = middle
		cell[split] = middle
		stack.append(other)
		stack.append(cell)
	return Result.CLEAR

## Within the fully developed waves, bound the distance to the tangent plane
## over both the cell and the actual disc. For each sinusoid the Taylor
## remainder is at most amplitude * phase_radius²/2. This resolves shallow
## rim contacts without searching squares outside the physical rotor.
func _disc_tangent_bound(hub: PackedFloat64Array, world: PackedFloat64Array, q: PackedFloat64Array,
		axes: Array, cell: PackedFloat64Array, t: float, water: float, ne_radius: float,
		time_ne: float, time_down: float, time_radius: float) -> Result:
	var normal := M.v3(0.0, 0.0, 1.0)
	var time_slope := 0.0
	var error := 0.0
	for wave: Dictionary in lake.waves:
		var n := M.cos_(wave.heading_rad)
		var e := M.sin_(wave.heading_rad)
		var k: float = TAU / wave.wavelength_m
		var omega: float = TAU / wave.period_s
		var phase: float = TAU * (n * world[0] + e * world[1]) / wave.wavelength_m - TAU * t / wave.period_s + wave.phase_rad
		var slope: float = wave.amplitude_m * M.cos_(phase)
		normal[0] += slope * k * n
		normal[1] += slope * k * e
		time_slope -= slope * omega
		var phase_radius := k * ne_radius + omega * time_radius
		error += 0.5 * wave.amplitude_m * phase_radius * phase_radius
	var body_normal := M.q_rotate(M.q_conj(q), normal)
	var u := M.dot(body_normal, axes[0])
	var v := M.dot(body_normal, axes[1])
	var rim := sqrt(u * u + v * v)
	var disc_bound := M.dot(normal, M.sub(hub, world)) + rim
	var cell_bound := 0.0
	var witness := hub
	for i in axes.size():
		var projection := M.dot(body_normal, axes[i])
		var half := (cell[3 + 2*i] - cell[2 + 2*i]) * 0.5
		cell_bound += absf(projection) * half
		var coefficient := signf(projection)
		if i < 2:
			coefficient = projection / rim if rim > 0.0 else 0.0
		else:
			disc_bound += absf(projection)
		witness = M.add(witness, M.q_rotate(q, M.scale(axes[i], coefficient)))
	var motion := time_down + sqrt(normal[0]*normal[0] + normal[1]*normal[1]) * time_ne + absf(time_slope) * time_radius
	if world[2] + minf(disc_bound, cell_bound) + motion + error < water - Lake.CONTACT_EPSILON_M:
		return Result.CLEAR
	var shore := Lake.shore_distance_validated(lake, witness[0], witness[1])
	if shore >= 0.0 and witness[2] >= Lake.contact_height_down_validated(lake,witness,t,shore) - Lake.CONTACT_EPSILON_M:
		return Result.HIT
	return Result.UNRESOLVED

func _deepest_wet(position: PackedFloat64Array, q: PackedFloat64Array, t: float,
		center: PackedFloat64Array, axes: Array, circular: bool) -> bool:
	var world := M.add(position, M.q_rotate(q, center))
	var down := M.q_rotate(M.q_conj(q), M.v3(0, 0, 1))
	var circle_support := 0.0
	if circular:
		var u := M.dot(down, axes[0])
		var v := M.dot(down, axes[1])
		circle_support = sqrt(u * u + v * v)
	for i in axes.size():
		var projection := M.dot(down, axes[i])
		var coefficient := signf(projection)
		if circular and i < 2:
			coefficient = projection / circle_support if circle_support > 0.0 else 0.0
		world = M.add(world, M.q_rotate(q, M.scale(axes[i], coefficient)))
	if world[2] < highest - Lake.CONTACT_EPSILON_M: return false
	var shore := Lake.shore_distance_validated(lake, world[0], world[1])
	return shore >= 0.0 and world[2] >= Lake.contact_height_down_validated(lake, world, t, shore) - Lake.CONTACT_EPSILON_M


static func _outside_disc(cell: PackedFloat64Array) -> bool:
	var u := clampf(0.0, cell[2], cell[3])
	var v := clampf(0.0, cell[4], cell[5])
	return u * u + v * v > 1.0

static func _disc_midpoint_inside(cell: PackedFloat64Array) -> bool:
	var u := (cell[2] + cell[3]) * 0.5
	var v := (cell[4] + cell[5]) * 0.5
	return u * u + v * v <= 1.0
