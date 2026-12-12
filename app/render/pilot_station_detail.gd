## L10b-R1: fitted joinery; dimensions are visual estimates inside the original footprint.
extends RefCounted
const MeshKit = preload("res://scenery/mesh_kit.gd")
const SupportSurfaces = preload("res://scenery/support_surfaces.gd")
const FRAME := Color(0.08, 0.16, 0.20)
const INOX := Color(0.8, 0.8, 0.8)
const RUBBER := Color(0.01, 0.01, 0.01)
const CONCRETE := Color(0, 0, 1)
const SEDGE_TIPS := [
	Vector3(0.064, 0.064, 0.009), Vector3(0.006, 0.078, 0.041), Vector3(0.034, 0.093, 0.006),
	Vector3(0.008, 0.059, 0.057), Vector3(0.042, 0.072, 0.009), Vector3(0.005, 0.10, 0.026)]

static func build(width: float, depth: float, height: float) -> MeshKit:
	var kit := MeshKit.new()
	# The slab keeps the full original envelope; every anchor plate is inset.
	var slab_height := SupportSurfaces.STATION_SLAB_TOP_M
	_box(kit, Vector3(width, slab_height, depth), Vector3.UP * (slab_height * 0.5), 0.004, CONCRETE)
	var x := width * 0.5 - 0.035
	var z := depth * 0.5 - 0.035
	var corners := [Vector3(-x, 0, z), Vector3(-x, 0, -z), Vector3(x, 0, -z), Vector3(x, 0, z)]
	for p: Vector3 in corners:
		_box(kit, Vector3(0.066, 0.006, 0.066), p + Vector3.UP * 0.028, 0.003, FRAME)
		_box(kit, Vector3(0.04, height - 0.043, 0.04), p + Vector3.UP * ((height + 0.019) * 0.5), 0.003, FRAME)
		_box(kit, Vector3(0.043, 0.012, 0.043), p + Vector3.UP * (height - 0.006), 0.003, RUBBER)
		for dx: float in [-0.025, 0.025]:
			for dz: float in [-0.025, 0.025]:
				_bolt(kit, p + Vector3(dx, 0.031, dz), Vector3.UP, 0.004)
	for side in 3:
		var a: Vector3 = corners[side]
		var b: Vector3 = corners[side + 1]
		var front := side == 1
		var direction := (b - a).normalized()
		var length := a.distance_to(b) - 0.04
		# Work along X on every span. Local +Z always faces the pilot.
		var span := Transform3D(Basis(direction, Vector3.UP, direction.cross(Vector3.UP)), (a + b) * 0.5)
		kit.xf = span
		_box(kit, Vector3(length, 0.04, 0.04), Vector3.UP * (height - 0.032), 0.004, FRAME)
		for row in 4:
			var y := lerpf(0.13, height - 0.13, float(row) / 3.0)
			# Red selects a saw cut, blue carries its grain axis, alpha identifies its row.
			var color := Color(0.62 + float((row * 7 + side * 3) % 11) * 0.018, 0.40,
				0.12 if front else 0.28, float(row) / 3.0)
			_box(kit, Vector3(length - 0.008, 0.07, 0.018), Vector3.UP * y, 0.0025, color)
			for end: float in [-1.0, 1.0]:
				kit.xf = span * Transform3D(Basis.from_scale(Vector3(-end, 1, 1)), Vector3(end * length * 0.5, y, 0))
				_board_saddle(kit)
			kit.xf = span
		kit.xf = Transform3D.IDENTITY
		# Two restrained reflective bands mark the rear entrance posts.
		if side != 1:
			var rear: Vector3 = a if side == 0 else b
			var strip := Vector3(0.001, 0.035, 0.025)
			_box(kit, strip, rear - span.basis.z * 0.0203 + Vector3.UP * (height - 0.09), 0.0001, INOX)
	# A low ribbed anti-slip entrance strip, not a rail across the rear opening.
	for rib in 4:
		_box(kit, Vector3(width - 0.18, 0.002, 0.006), Vector3(0, 0.026, depth * 0.5 - 0.07 - rib * 0.009), 0.0005, RUBBER)
	# Roots rise through the chamfer clear of the concrete, then bend over the foot plates.
	for corner in 3:
		var inward := Vector3(1 if corner < 2 else -1, 1, -1 if corner == 0 else 1)
		var base := Vector3(-width * 0.5 + 0.0015, 0, -depth * 0.5 + 0.0015) * inward
		for i: int in [3, 6, 4][corner]:
			var index := (i + corner * 2) % SEDGE_TIPS.size()
			var blade_tip: Vector3 = SEDGE_TIPS[index] * inward
			var color := Color(0.27, 0.32, 0.14, 0.2).lerp(Color(0.44, 0.42, 0.21, 0.2), index / 5.0)
			_sedge_blade(kit, base, blade_tip, slab_height, color)
	return kit


static func _sedge_blade(kit: MeshKit, base: Vector3, tip: Vector3, slab_height: float, color: Color) -> void:
	var lean := Vector3(tip.x, 0, tip.z)
	var ridge := lean.normalized()
	var side := ridge.cross(Vector3.UP)
	var collar := base + Vector3.UP * (slab_height + 0.003)
	var bend := base + lean * 0.32 + Vector3.UP * (tip.y * 0.82)
	# A shallow triangular section gives each blade a midrib and two visible faces.
	var section := [side, -side, ridge * 0.48]
	for j in 3:
		var a: Vector3 = section[j]
		var b: Vector3 = section[(j + 1) % 3]
		kit.quad(base + a * 0.0008, collar + a * 0.0013, collar + b * 0.0013, base + b * 0.0008, color)
		kit.quad(collar + a * 0.0013, bend + a * 0.002, bend + b * 0.002, collar + b * 0.0013, color)
		kit.tri(bend + a * 0.002, base + tip, bend + b * 0.002, color)


## A folded steel seat bears the board with 4 mm clearance to the post.
## The tapered cheeks clamp it with a domed carriage bolt and an inside nut.
static func _board_saddle(kit: MeshKit) -> void:
	kit.box(Vector3(0.002, 0.060, 0.024), Vector3(0.001, -0.006, 0), FRAME, true)
	kit.box(Vector3(0.049, 0.002, 0.024), Vector3(0.0265, -0.036, 0), FRAME, true)
	var profile := PackedVector3Array([
		Vector3(0.002, -0.035, 0.012), Vector3(0.051, -0.035, 0.012),
		Vector3(0.061, -0.009, 0.012), Vector3(0.061, 0.005, 0.012),
		Vector3(0.052, 0.014, 0.012), Vector3(0.017, 0.024, 0.012),
		Vector3(0.002, 0.024, 0.012)])
	var saved := kit.xf
	for face: float in [-1.0, 1.0]:
		kit.xf = saved * Transform3D(Basis.from_scale(Vector3(1, 1, face)), Vector3.ZERO)
		kit.poly(profile, FRAME)
		var inner := profile.duplicate()
		var fold := Vector3.FORWARD * 0.0025
		for i in profile.size():
			var j := (i + 1) % profile.size()
			inner[i] = profile[i] + fold
			kit.quad(profile[i], inner[i], profile[j] + fold, profile[j], FRAME)
		inner.reverse()
		kit.poly(inner, FRAME)
		_bolt(kit, Vector3(0.043, -0.002, 0.012), Vector3.BACK, 0.006, face < 0.0)
	kit.xf = saved


static func _bolt(kit: MeshKit, origin: Vector3, normal: Vector3, radius: float, domed := false) -> void:
	var axis := Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.FORWARD
	var tangent := normal.cross(axis).normalized()
	var saved := kit.xf
	kit.xf = saved * Transform3D(Basis(tangent, normal, tangent.cross(normal)), origin)
	kit.cylinder(radius * 1.35, radius * 1.35, 0.001, 8, Vector3.ZERO, INOX)
	if domed:
		kit.cylinder(radius, radius * 0.77, 0.0018, 8, Vector3.UP * 0.001, INOX, false)
		kit.cylinder(radius * 0.77, radius * 0.35, 0.001, 8, Vector3.UP * 0.0028, INOX)
	else:
		kit.cylinder(radius, radius, 0.003, 6, Vector3.UP * 0.001, INOX)
		kit.cylinder(radius * 0.52, radius * 0.45, 0.001, 6, Vector3.UP * 0.004, INOX)
	kit.xf = saved


## Four octagonal rings round all twelve edges; flat end faces close the mesh.
static func _box(kit: MeshKit, size: Vector3, centre: Vector3, bevel: float, color: Color) -> void:
	var h := size * 0.5
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.4)
	var rings: Array[PackedVector3Array] = []
	for r in 4:
		var inset := b if r == 0 or r == 3 else 0.0
		var hx := h.x - inset
		var hz := h.z - inset
		var edge := minf(b, minf(hx, hz) * 0.4)
		var y: float = [-h.y, -h.y + b, h.y - b, h.y][r]
		var ring := PackedVector3Array()
		for p: Vector2 in [Vector2(hx-edge,-hz),Vector2(hx,-hz+edge),Vector2(hx,hz-edge),Vector2(hx-edge,hz),Vector2(-hx+edge,hz),Vector2(-hx,hz-edge),Vector2(-hx,-hz+edge),Vector2(-hx+edge,-hz)]:
			ring.append(centre + Vector3(p.x, y, p.y))
		rings.append(ring)
	for r in 3:
		for i in 8:
			var j := (i + 1) % 8
			kit.quad(rings[r][i], rings[r+1][i], rings[r+1][j], rings[r][j], color)
	kit.poly(rings[0], color)
	var top := rings[3]
	top.reverse()
	kit.poly(top, color)
