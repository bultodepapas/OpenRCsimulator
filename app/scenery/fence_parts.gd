## CR-17a: one fence recipe for visual beams, collision envelopes and local damage IDs.
extends RefCounted
const Palette := preload("res://scenery/palette.gd")

## SC-26 styles of the club property. The property view (render/property/) draws these pieces in more detail.
## Heights and sizes in metres. A strainer is a stout post at each end, corner and STRAINER_SPACING_M.
const FARM := {
	"stock": {spacing = 3.5, post_h = 1.28, post_w = 0.095, strainer_w = 0.17, part = "wire", levels = [0.46, 1.10], bar_w = 0.012},
	"field_rail": {spacing = 2.7, post_h = 1.24, post_w = 0.13, strainer_w = 0.15, part = "rail", levels = [0.38, 0.74, 1.10], bar_w = 0.09},
}
const STRAINER_SPACING_M := 70.0
## Bars of a gate leaf: heights and thickness.
const GATES := {
	"gate_timber": {levels = [0.25, 0.47, 0.69, 0.92, 1.18], bar_w = 0.055, profile = "wood"},
	"gate_metal": {levels = [0.22, 0.36, 0.51, 0.67, 0.85, 1.06], bar_w = 0.045, profile = "metal"},
}
## Two conductors of the village power line, hung from crossarms. The poles themselves are flagpole contacts.
const LINE := {arm = 7.1, offset = 0.55, sag = 0.55, steps = 4}


## Points are render X/Z. Each post and each rail/wire bay can fail independently.
static func build(points: PackedVector2Array, style: String, seed: int) -> Array[Dictionary]:
	if FARM.has(style):
		return _farm(points, FARM[style], seed)
	if GATES.has(style):
		return _gate(points, GATES[style])
	if style == "power":
		return _power(points)
	var result: Array[Dictionary] = []
	var spacing := 3.0 if style == "wire" else 2.5
	var post := Palette.col("wood_grey") if style == "wire" else Palette.col("wood")
	for segment: int in points.size() - 1:
		var a := points[segment]
		var b := points[segment + 1]
		var length := a.distance_to(b)
		if length <= 1.0e-6:
			continue
		var bays := maxi(1, roundi(length / spacing))
		for at: int in bays + (1 if segment == points.size() - 2 else 0):
			var p := a.lerp(b, float(at) / bays)
			var lean := (Palette.hash01(seed, segment * 1000 + at) - 0.5) * 0.06
			result.append({id = "%02d:post:%02d" % [segment, at], part = "post", profile = "wood",
				a = Vector3(p.x, 0, p.y), b = Vector3(p.x + lean, 1.25 if style == "wire" else 1.15, p.y),
				width = 0.10 if style == "wire" else 0.13, color = post.darkened(0.15 * Palette.hash01(seed, at, segment))})
		var levels: Array = [0.55, 0.85, 1.12] if style == "wire" else [0.45, 0.95]
		for bay: int in bays:
			var start := a.lerp(b, float(bay) / bays)
			var finish := a.lerp(b, float(bay + 1) / bays)
			for level: int in levels.size():
				var height: float = levels[level]
				result.append({id = "%02d:bay:%02d:%d" % [segment, bay, level], part = style,
					profile = "wire" if style == "wire" else "wood", a = Vector3(start.x, height, start.y),
					b = Vector3(finish.x, height, finish.y), width = 0.012 if style == "wire" else 0.08,
					color = Palette.col("steel") if style == "wire" else post.lightened(0.05)})
	return result


static func _farm(points: PackedVector2Array, spec: Dictionary, seed: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for segment: int in points.size() - 1:
		var a := points[segment]
		var b := points[segment + 1]
		var length := a.distance_to(b)
		if length <= 1.0e-6:
			continue
		var bays := maxi(1, roundi(length / spec.spacing))
		var every := maxi(1, roundi(STRAINER_SPACING_M / spec.spacing))
		var along := (b - a) / length
		for at: int in bays + (1 if segment == points.size() - 2 else 0):
			var p := a.lerp(b, float(at) / bays)
			var key := segment * 1000 + at
			var strainer := at == 0 or at == bays or at % every == 0
			var height: float = spec.post_h + (0.16 if strainer else 0.12 * (Palette.hash01(seed, key, 5) - 0.5))
			var lean := Vector2.ZERO if strainer else Vector2(Palette.hash01(seed, key, 7) - 0.5, Palette.hash01(seed, key, 11) - 0.5) * 0.09
			var post := {id = "%02d:post:%03d" % [segment, at], part = "post", profile = "wood",
				a = Vector3(p.x, 0, p.y), b = Vector3(p.x + lean.x, height, p.y + lean.y),
				width = spec.strainer_w if strainer else spec.post_w * (0.86 + 0.3 * Palette.hash01(seed, key, 13)),
				color = Palette.col("wood_grey").darkened(0.24 * Palette.hash01(seed, key, 17)), strainer = strainer}
			if strainer and spec.part == "wire":
				# The strut that holds the wire's pull; it stands inside the fence line, away from the end.
				post.strut = along * (1.0 if at < bays else -1.0)
			result.append(post)
		for bay: int in bays:
			var start := a.lerp(b, float(bay) / bays)
			var finish := a.lerp(b, float(bay + 1) / bays)
			for level: int in spec.levels.size():
				var y: float = spec.levels[level]
				var key := segment * 1000 + bay
				result.append({id = "%02d:bay:%03d:%d" % [segment, bay, level], part = spec.part, level = level,
					profile = "wire" if spec.part == "wire" else "wood", a = Vector3(start.x, y, start.y), b = Vector3(finish.x, y, finish.y),
					width = spec.bar_w, color = Palette.col("steel") if spec.part == "wire"
						else Palette.col("wood_grey").darkened(0.05 + 0.24 * Palette.hash01(seed, key, 23 + level))})
	return result


## points: hinge and free end of the leaf (club_property.gd). It hangs between the end posts of the fences beside it.
static func _gate(points: PackedVector2Array, spec: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var color := Palette.col("wood_grey").darkened(0.08) if spec.profile == "wood" else Palette.col("steel")
	for level: int in spec.levels.size():
		var y: float = spec.levels[level]
		result.append({id = "leaf:%d" % level, part = "gate", profile = spec.profile, level = level, a = Vector3(points[0].x, y, points[0].y),
			b = Vector3(points[1].x, y, points[1].y), width = spec.bar_w, color = color})
	return result


## Straight steps stand in for the sagging wire.
static func _power(points: PackedVector2Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for span: int in points.size() - 1:
		for side: int in 2:
			var ends := [conductor(points, span, side), conductor(points, span + 1, side)]
			for step: int in LINE.steps:
				var t0 := float(step) / LINE.steps
				var t1 := float(step + 1) / LINE.steps
				var middle := (t0 + t1) * 0.5
				var y := _wire_y(middle)
				var a: Vector2 = ends[0].lerp(ends[1], t0)
				var b: Vector2 = ends[0].lerp(ends[1], t1)
				result.append({id = "span:%02d:%d:%d" % [span, side, step], part = "wire", profile = "wire", span = span, side = side, step = step,
					a = Vector3(a.x, y, a.y), b = Vector3(b.x, y, b.y), width = 0.016, color = Palette.col("steel_dark"),
					hangs = Vector2(_wire_y(t0), _wire_y(t1))})
	return result


static func _wire_y(share: float) -> float:
	return LINE.arm + 0.12 - 4.0 * LINE.sag * share * (1.0 - share)


## Where a conductor leaves pole `at`: across the mean direction of the line.
static func conductor(points: PackedVector2Array, at: int, side: int) -> Vector2:
	var along := (points[mini(at + 1, points.size() - 1)] - points[maxi(at - 1, 0)]).normalized()
	return points[at] + along.orthogonal() * float(LINE.offset) * (1.0 if side == 0 else -1.0)
