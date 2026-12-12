## Folded ridge pieces for the clubhouse. Local face corners are ordered from the
## downhill lap towards the ridge. The standalone prefab and fitted slate share them.
extends RefCounted

const Palette := preload("res://scenery/palette.gd")


static func build(seed: int, quad: Callable, bedding := false) -> void:
	# Each folded ridge cap laps over the next course toward the eaves.
	var ridge_half := 5.0 - 3.5 * 0.98
	var ridge := Vector3(ridge_half, 4.668, 0.0)
	_course(quad, Vector3(-ridge_half, ridge.y, 0), ridge, 0.115, seed, bedding)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var eave := Vector3(sx * 5.0, 2.868, sz * 3.5)
			var hip_top := Vector3(sx * ridge_half, ridge.y, 0)
			# Set the end tile back a hand's width to seat both wings on the roof.
			_course(quad, eave.lerp(hip_top, 0.021), hip_top, 0.098, seed + int(3 * sx + sz), bedding)


## Cap sections have a crowned joint, two wings seated on the slate, and a raised downhill lap.
static func _course(quad: Callable, start: Vector3, end: Vector3, half_width: float, seed: int, bedding: bool) -> void:
	# The structural cell retains a continuous ridge underneath the stone. Its two
	# faces cast the ridge shadow and stay clear of the separately mapped outer skin.
	if bedding:
		start.y -= 0.012
		end.y -= 0.012
		half_width *= 0.90
	var axis := end - start
	var lateral := axis.cross(Vector3.UP).normalized() * half_width
	# Offset each wing to the lower of the two slopes at the shared arris.
	var drop := Vector3.DOWN * (absf(lateral.z) * (1.8 / 3.5) - 0.002)
	var courses := 1 if bedding else ceili(axis.length() / 0.55)
	for i in courses:
		var a := start.lerp(end, float(i) / courses)
		var b := start.lerp(end, float(i + 1) / courses)
		if i > 0:
			a -= axis.normalized() * 0.026
			a.y += 0.008
		var crown_a := a + Vector3.UP * 0.047
		var crown_b := b + Vector3.UP * 0.047
		var left_a := a + lateral + drop
		var left_b := b + lateral + drop
		var right_a := a - lateral + drop
		var right_b := b - lateral + drop
		var variation := Palette.hash01(seed, i, 7)
		quad.call(left_a, left_b, crown_b, crown_a, variation, 0)
		quad.call(crown_a, crown_b, right_b, right_a, variation, 1)
