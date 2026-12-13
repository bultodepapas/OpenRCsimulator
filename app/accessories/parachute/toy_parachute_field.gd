## TPD-03c / 06a. Read-only access to one installed field. The session owns
## the turbulence interval and supplies absolute simulation times within it.
extends RefCounted

const Terrain := preload("res://physics/ground_terrain.gd")
const Lake := preload("res://physics/lake_surface.gd")

const MAX_SPLITS := 32
const FRACTION_TOLERANCE := 1.0 / 4096.0
const ROUND_OFF_M := 1.0e-10

var _environment: RefCounted
var _surfaces := PackedFloat64Array()
var _lake := {}
var _slope_bound := 0.0
var _highest_down := 0.0


func configure(environment: Variant) -> bool:
	_environment = null
	if not environment is RefCounted or not environment.has_method("wind_world") \
			or not environment.has_method("air_world") or not environment.get("road") is Callable \
			or environment.road.is_valid() or not environment.get("terrain_overlay") is Dictionary \
			or not environment.terrain_overlay.is_empty():
		return false
	if not environment.get("surfaces") is PackedFloat64Array or not Terrain.is_valid_surface_table(environment.surfaces) \
			or not environment.get("lake") is Dictionary:
		return false
	if not environment.lake.is_empty() and (not Lake.is_valid_definition(environment.lake) \
			or not Lake.has_valid_waves(environment.lake)):
		return false
	_surfaces = environment.surfaces.duplicate()
	_lake = environment.lake.duplicate(true)
	_slope_bound = _relief_slope_bound(_surfaces)
	_highest_down = -Terrain.max_height_validated(_surfaces)
	if not _lake.is_empty():
		_highest_down = minf(_highest_down, float(_lake.water_level_down_m) \
			- float(_lake.wave_bounds.max_amplitude_m) - Lake.CONTACT_EPSILON_M)
	_environment = environment
	return true


func air(pos_ned: PackedFloat64Array, time_s: float) -> PackedFloat64Array:
	if _environment == null or not _finite3(pos_ned) or not is_finite(time_s) or time_s < 0.0:
		return PackedFloat64Array()
	# wind_world already composes the owner's stochastic sample exactly once.
	var wind: Variant = _environment.call("wind_world", pos_ned, time_s)
	if not wind is PackedFloat64Array or not _finite3(wind):
		return PackedFloat64Array()
	var state: Variant = _environment.call("air_world", pos_ned)
	if not state is Dictionary or not state.get("ok") is bool or not state.ok \
			or typeof(state.get("rho_kgm3")) not in [TYPE_FLOAT, TYPE_INT]:
		return PackedFloat64Array()
	var density := float(state.rho_kgm3)
	if not is_finite(density) or density <= 0.0:
		return PackedFloat64Array()
	return PackedFloat64Array([wind[0], wind[1], wind[2], density])


func support(prev_probe_ned: PackedFloat64Array, next_probe_ned: PackedFloat64Array,
		start_time_s: float, end_time_s: float) -> Dictionary:
	if _environment == null or not _finite3(prev_probe_ned) or not _finite3(next_probe_ned) \
			or not is_finite(start_time_s) or not is_finite(end_time_s) \
			or start_time_s < 0.0 or end_time_s < start_time_s:
		return {ok = false, hit = false}
	if _environment.surfaces != _surfaces or _environment.lake != _lake \
			or _environment.road.is_valid() or not _environment.terrain_overlay.is_empty():
		return {ok = false, hit = false}
	if maxf(prev_probe_ned[2], next_probe_ned[2]) < _highest_down:
		return {ok = true, hit = false}
	var delta := PackedFloat64Array()
	for axis: int in 3:
		delta.append(next_probe_ned[axis] - prev_probe_ned[axis])
	if not _finite3(delta):
		return {ok = false, hit = false}
	var event := {ok = true, hit = false}
	var cuts: Array[float] = [0.0, 1.0]
	if not _lake.is_empty():
		var wet := Lake.sweep_probe(_lake, prev_probe_ned, next_probe_ned, start_time_s, end_time_s)
		if not wet.ok:
			return {ok = false, hit = false}
		if wet.hit:
			event = {ok = true, hit = true, fraction = wet.fraction,
				surface_down_m = wet.surface_down_m, material = wet.material}
		# Reuse the sweep's exact polygon cuts and edge tolerance. LakeSurface
		# owns both bank and water, so never test the bed as dry pavement.
		Lake._add_polygon_crossings(cuts, _lake.bank_ne_m, prev_probe_ned[0], prev_probe_ned[1],
			delta[0], delta[1])
		cuts.sort()
	var budget: Array[int] = [MAX_SPLITS]
	for i: int in range(1, cuts.size()):
		var lo := cuts[i - 1]
		var hi := cuts[i]
		if event.hit:
			hi = minf(hi, event.fraction)
		if lo > hi:
			break
		if not _lake.is_empty():
			var mid := (lo + hi) * 0.5
			if Lake.sample_covered_terrain_validated(_lake, prev_probe_ned[0] + delta[0] * mid,
					prev_probe_ned[1] + delta[1] * mid).covered:
				continue
		var dry := _dry_support(prev_probe_ned, delta, lo, hi, budget)
		if not dry.ok or dry.hit:
			return dry
	return event


## The smooth rectangular masks have no jumps at seams. In each axis a
## product of opposing smoothsteps has derivative at most 1.5 / blend.
## Each blending row adds at most this times the amplitude range. The
## remaining term bounds the weighted sine derivatives of GP-01.
static func _relief_slope_bound(surfaces: PackedFloat64Array) -> float:
	if surfaces.is_empty():
		return 0.0
	var terms := (float(surfaces.size()) / Terrain.SURFACE_STRIDE - 1.0) * 1.5 / Terrain.EDGE_BLEND_M
	for wave: Array in Terrain.WAVES:
		terms += absf(wave[0]) * Terrain.TAU * maxf(absf(wave[2]), absf(wave[3])) / float(wave[1])
	return Terrain.RELIEF_ROUGH_M * terms


func _dry_gap(p: PackedFloat64Array, d: PackedFloat64Array, f: float) -> float:
	var height := Terrain.sample_validated(p[0] + d[0] * f, p[1] + d[1] * f, _surfaces)
	return -(p[2] + d[2] * f) - height[0]


## Left-first subdivision. A witness proves existence, while the slope
## bound proves clearance of earlier intervals. Exhaustion is never a miss.
func _dry_support(p: PackedFloat64Array, d: PackedFloat64Array, lo: float, hi: float,
		budget: Array[int]) -> Dictionary:
	var first := _dry_gap(p, d, lo)
	var last := _dry_gap(p, d, hi)
	if not is_finite(first) or not is_finite(last):
		return {ok = false, hit = false}
	if first <= 0.0:
		return _dry_hit(p, d, lo)
	var variation := _slope_bound * (absf(d[0]) + absf(d[1]))
	if variation == 0.0:
		if last > 0.0:
			return {ok = true, hit = false}
		return _dry_hit(p, d, lo + (hi - lo) * (first / (first - last)))
	if d[2] <= -variation or (d[2] >= variation and last > 0.0):
		return {ok = true, hit = false}
	var witness := hi if last <= 0.0 else INF
	var pending: Array[float] = [hi]
	while not pending.is_empty():
		if witness - lo <= FRACTION_TOLERANCE:
			return _dry_hit(p, d, witness)
		hi = pending.back()
		var mid := 0.5 * (lo + hi)
		var gap := _dry_gap(p, d, mid)
		if not is_finite(gap):
			return {ok = false, hit = false}
		if gap > (variation + absf(d[2])) * (hi - lo) * 0.5 + ROUND_OFF_M:
			lo = pending.pop_back()
			continue
		if budget[0] <= 0:
			return {ok = false, hit = false}
		if d[2] >= variation and gap > 0.0:
			# Downward probe speed exceeds all possible terrain rates.
			lo = mid
		else:
			if gap <= 0.0:
				witness = mid
			pending.append(mid)
		budget[0] -= 1
	return {ok = true, hit = false}


func _dry_hit(p: PackedFloat64Array, d: PackedFloat64Array, fraction: float) -> Dictionary:
	var height := Terrain.sample_validated(p[0] + d[0] * fraction, p[1] + d[1] * fraction, _surfaces)
	if not _finite3(height):
		return {ok = false, hit = false}
	return {ok = true, hit = true, fraction = fraction, surface_down_m = -height[0], material = "ground"}


static func _finite3(value: PackedFloat64Array) -> bool:
	return value.size() == 3 and is_finite(value[0]) and is_finite(value[1]) and is_finite(value[2])
