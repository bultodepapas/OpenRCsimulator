## NC-P1 / SC-02 isolated experiment. No production source is changed.
## Source-order bounds are rebuilt for every validate() call. No persistent cache.
extends RefCounted

const BLOCK := 32
const MIN_POINTS := 64


static func build(trees: PackedVector2Array) -> Dictionary:
	if trees.size() < MIN_POINTS:
		return {eligible = false}
	var lower := PackedVector2Array()
	var upper := PackedVector2Array()
	for start: int in range(0, trees.size(), BLOCK):
		var lo := trees[start]
		var hi := trees[start]
		for i: int in range(start, mini(start + BLOCK, trees.size())):
			var point := trees[i]
			if not point.is_finite():
				return {eligible = false}
			lo = Vector2(minf(lo.x, point.x), minf(lo.y, point.y))
			hi = Vector2(maxf(hi.x, point.x), maxf(hi.y, point.y))
		lower.append(lo)
		upper.append(hi)
	return {eligible = true, lower = lower, upper = upper}


static func clash(n: float, e: float, radius: float, trees: PackedVector2Array,
		clearance: float, bounds: Dictionary) -> bool:
	var p := Vector2(n, e)
	var r: float = radius + clearance
	if not p.is_finite() or not is_finite(r) or not bounds.eligible:
		return linear(n, e, radius, trees, clearance)
	var lower: PackedVector2Array = bounds.lower
	var upper: PackedVector2Array = bounds.upper
	for block: int in range(lower.size()):
		# Use the original native Vector2 precision, including its subtraction
		# and squared-distance rounding. A binary64 scalar bound is NOT equivalent.
		var nearest := p.clamp(lower[block], upper[block])
		if p.distance_squared_to(nearest) >= r * r:
			continue
		var start := block * BLOCK
		for i: int in range(start, mini(start + BLOCK, trees.size())):
			if p.distance_squared_to(trees[i]) < r * r:
				return true
	return false


static func linear(n: float, e: float, radius: float, trees: PackedVector2Array, clearance: float) -> bool:
	var p := Vector2(n, e)
	var r: float = radius + clearance
	for t: Vector2 in trees:
		if p.distance_squared_to(t) < r * r:
			return true
	return false
