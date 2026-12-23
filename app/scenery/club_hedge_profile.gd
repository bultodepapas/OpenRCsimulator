## Club Field's woody hedge envelope in world north/east metres.
## Rendering and soft foliage contacts use the same divisions at every preset.
extends RefCounted

const Palette := preload("res://scenery/palette.gd")

# The circuit's clipped boundary stands beyond the lake bank, which reaches N 145 m. A flight log carries its
# circuit's `club_boundary` revision, so keep the older distances: they rebuild the world that was flown.
const CIRCUIT_PREFIX := "circuit-"
const CIRCUIT_SHIFTS_M := {"clipped-north-v1": 80.0, "clipped-north-v2": 92.0}
# Authored north limits of the wire and planting. Bales inside the moved strip step behind it.
const STRIP_NORTH_MIN_M := 239.5
const STRIP_NORTH_MAX_M := 247.0
const BALE_STEP_M := 12.0
const CLIPPED_HEIGHT_M := 1.5
const MAX_HEIGHT_M := 2.3
const MAX_WIDTH_M := 3.0
const MAX_LENGTH_M := 600.0


## Metres the boundary moves towards the runway; 0 keeps the authored full-height planting.
static func shift(boundary: String) -> float:
	return CIRCUIT_SHIFTS_M.get(boundary, 0.0)


static func bale_north(north: float, shift_m: float) -> float:
	var inside := north > STRIP_NORTH_MIN_M - shift_m and north < STRIP_NORTH_MAX_M - shift_m
	return north + BALE_STEP_M if shift_m > 0.0 and inside else north


static func spans(group_id: String, points: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var clipped := group_id.begins_with(CIRCUIT_PREFIX)
	group_id = group_id.trim_prefix(CIRCUIT_PREFIX)
	var seed := 3959 if group_id == "hedge-north-w" else 4973
	for leg in range(points.size() - 1):
		var start: Vector2 = points[leg]
		var finish: Vector2 = points[leg + 1]
		var length := start.distance_to(finish)
		if length < 0.01:
			continue
		var direction := (finish - start) / length
		var count := maxi(1, roundi(length / 8.0))
		for index in count:
			var a := start.lerp(finish, float(index) / count)
			var b := start.lerp(finish, float(index + 1) / count)
			var east := (a.y + b.y) * 0.5
			var variation := Palette.hash01(seed, result.size(), 71)
			# Leave a low sweep in front of the lake and taper either end of the opening.
			var west := 1.0 - smoothstep(-90.0, -45.0, east)
			var east_return := smoothstep(200.0, 220.0, east) * (1.0 - smoothstep(240.0, 260.0, east))
			var tall := west + east_return
			var height := 1.30 + 0.40 * variation + 0.60 * tall
			if clipped:
				height = lerpf(1.10, CLIPPED_HEIGHT_M, (height - 1.30) / (MAX_HEIGHT_M - 1.30))
			var width := 2.0 + 0.65 * tall + 0.35 * Palette.hash01(seed, result.size(), 83)
			# Keep the full width of the angled end face outside the 14 m break.
			var end_trim := absf(direction.x) * width * 0.5 / maxf(absf(direction.y), 0.001)
			if group_id == "hedge-north-w" and leg == points.size() - 2 and index == count - 1:
				b -= direction * minf(end_trim, length / count * 0.25)
			elif group_id == "hedge-north-e" and leg == 0 and index == 0:
				a += direction * minf(end_trim, length / count * 0.25)
			result.append({start = a, end = b, height = height, width = width,
				variant = mini(3, int(Palette.hash01(seed, result.size(), 17) * 4.0))})
	return result
