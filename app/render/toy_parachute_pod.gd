extends RefCounted
## Rigid parts shared by the Workshop and the flight presenter. Profiles are
## in millimetres. MeshKit bakes them into one metre-scale surface per part.
const MeshKit := preload("res://scenery/mesh_kit.gd")
const IVORY := Color("eff3ed")
const INK := Color("21354c")
const RIM := Color("49647c")
const AMBER := Color("ffa735")
const MM := Vector3.ONE * 0.001


static func _ring(profile: Array[Vector2], z: float, factor := 1.0) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for p in profile:
		ring.append(Vector3(p.x * factor, p.y * factor, z))
	return ring


# Profiles wind counterclockwise as seen from aft (+Z). The same winding
# works for both end caps because MeshKit honours the mirrored transform.
static func _join(kit: MeshKit, a: PackedVector3Array, b: PackedVector3Array, color: Color) -> void:
	for i in a.size():
		kit.quad(a[i - 1], a[i], b[i], b[i - 1], color)


static func _cap(kit: MeshKit) -> void:
	var outline: Array[Vector2] = [
		Vector2(-46, -35), Vector2(46, -35), Vector2(51, -33), Vector2(54, -27),
		Vector2(54, 19), Vector2(51, 27), Vector2(44, 32), Vector2(36, 35),
		Vector2(-36, 35), Vector2(-44, 32), Vector2(-51, 27), Vector2(-54, 19),
		Vector2(-54, -27), Vector2(-51, -33)]
	var inside := _ring(outline, 92.5)
	var lip := _ring(outline, 96)
	var shoulder := _ring(outline, 103, 0.91)
	var face := _ring(outline, 107, 0.73)
	_join(kit, inside, lip, RIM)
	_join(kit, lip, shoulder, IVORY)
	_join(kit, shoulder, face, IVORY)
	inside.reverse()
	kit.poly(inside, INK)
	kit.poly(face, INK)
	# A small two-tone parachute badge, readable from the tail.
	var apex := Vector3(0, 4, 107.5)
	for i in 8:
		var a := PI * i / 8
		var b := PI * (i + 1) / 8
		kit.tri(apex, apex + Vector3(17 * cos(a), 13 * sin(a), 0),
				apex + Vector3(17 * cos(b), 13 * sin(b), 0), AMBER if i in [0, 1, 6, 7] else IVORY)
	for sign_x: float in [-1, 1]:
		kit.quad(Vector3(3 * sign_x - 1, -10, 107.5), Vector3(3 * sign_x + 1, -10, 107.5),
				Vector3(14 * sign_x + 1, 2, 107.5), Vector3(14 * sign_x - 1, 2, 107.5), IVORY)
	kit.quad(Vector3(-4, -17, 107.5), Vector3(4, -17, 107.5),
			Vector3(4, -10, 107.5), Vector3(-4, -10, 107.5), AMBER)


static func shell() -> ArrayMesh:
	var kit := MeshKit.new()
	var roof: Array[Vector2] = [
		Vector2(-46, 14), Vector2(-41, 27), Vector2(41, 27), Vector2(46, 14),
		Vector2(54, 14), Vector2(54, 19), Vector2(51, 27), Vector2(44, 32),
		Vector2(36, 35), Vector2(-36, 35), Vector2(-44, 32), Vector2(-51, 27),
		Vector2(-54, 19), Vector2(-54, 14)]
	var rail: Array[Vector2] = [
		Vector2(43, -30), Vector2(49.6, -30), Vector2(49.6, -33.5), Vector2(51, -33),
		Vector2(54, -27), Vector2(54, -20), Vector2(51, -17), Vector2(45, -17)]
	kit.xf.basis = Basis.from_scale(MM)
	_join(kit, _ring(roof, -92.5), _ring(roof, 92.5), IVORY)
	for side: float in [-1, 1]:
		kit.xf.basis = Basis.from_scale(MM * Vector3(1, 1, side))
		_cap(kit)
		kit.xf.basis = Basis.from_scale(MM * Vector3(side, 1, 1))
		_join(kit, _ring(rail, -92.5), _ring(rail, 92.5), INK)
		# Leave an open inspection window onto the actual rolled fabric.
		for end: float in [-1, 1]:
			kit.box(Vector3(8, 33, 10), Vector3(49, -1.5, end * 87.5), RIM, true)
			kit.box(Vector3(1, 16, 6), Vector3(53.5, -1.5, end * 87.5), AMBER, true)
	return kit.to_mesh(null)


static func shutter(center: bool) -> ArrayMesh:
	var kit := MeshKit.new()
	kit.xf.basis = Basis.from_scale(MM)
	var profile: Array[Vector2] = [
		Vector2(-6.2, -0.1), Vector2(-5.4, -0.375), Vector2(5.4, -0.375),
		Vector2(6.2, -0.1), Vector2(6.2, 0.375), Vector2(-6.2, 0.375)]
	var a := _ring(profile, -92)
	var b := _ring(profile, 92)
	for i in a.size():
		if i == 2 and center:
			# Inlay each chevron in the underside, flush with the lowest face.
			var tip := Vector3(5.4, -0.375, 0)
			var notch := Vector3(0, -0.375, 0)
			var outer_a := Vector3(-5.4, -0.375, -17)
			var outer_b := Vector3(-5.4, -0.375, 17)
			var inner_a := Vector3(-5.4, -0.375, -9)
			var inner_b := Vector3(-5.4, -0.375, 9)
			kit.quad(a[1], a[2], tip, outer_a, INK)
			kit.quad(outer_a, tip, notch, inner_a, AMBER)
			kit.tri(inner_a, notch, inner_b, INK)
			kit.quad(inner_b, notch, tip, outer_b, AMBER)
			kit.quad(outer_b, tip, b[2], b[1], INK)
		else:
			kit.quad(a[i - 1], a[i], b[i], b[i - 1], INK if center else IVORY)
	a.reverse()
	kit.poly(a, RIM)
	kit.poly(b, RIM)
	return kit.to_mesh(null)


static func roll(primary: Color, secondary: Color) -> ArrayMesh:
	var kit := MeshKit.new()
	# Two fabric straps and tapered ends. Both ends carry the slot colour.
	# Local cylinder +Y points across the bay, with the fabric squeezed in Z.
	for side: float in [-1, 1]:
		kit.xf.basis = Basis(Vector3.UP * 1.2, Vector3.RIGHT * side, Vector3.BACK).scaled(MM)
		kit.cylinder(22, 22, 12, 12, Vector3.ZERO, primary, false)
		kit.cylinder(22, 22, 7, 12, Vector3.UP * 12, secondary, false)
		kit.cylinder(22, 22, 9, 12, Vector3.UP * 19, primary, false)
		kit.cylinder(22, 17, 7, 12, Vector3.UP * 28, primary)
	return kit.to_mesh(null)
