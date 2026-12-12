## L10c-R4: shaped timber, fastened galvanized saddles and formed post caps.
## Every fitting stays inside its parent's damage range and the original cue envelope.
extends RefCounted
const Palette = preload("res://scenery/palette.gd")
const MeshKit = preload("res://scenery/mesh_kit.gd")

# The low green channel tags newly fitted zinc hardware in the shared shader.
const STEEL := Color(0.25, 0.15, 0.40)
const STEEL_EDGE := Color(0.33, 0.15, 0.48)
const BOLT := Color(0.43, 0.15, 0.56)


static func append(kit: MeshKit, part: Dictionary, index: int) -> void:
	var size: Vector3 = part.size
	var centre: Vector3 = part.base + Vector3.UP * size.y * 0.5
	if part.profile == "wood":
		# Each rail retains its saw cut and exposure when another piece is removed.
		var seed := str(part.id).hash()
		# Broken pieces also use these channels directly as their display colour.
		var timber := Color(0.54 + 0.22 * Palette.hash01(seed, 11), 0.37 + 0.16 * Palette.hash01(seed, 23), 0.28)
		var saved := kit.xf
		kit.xf = Transform3D(Basis(Vector3.BACK, -PI * 0.5), centre)
		_timber(kit, Vector3(size.y, size.x - 0.092, size.z), timber, index)
		kit.xf = saved
		for end: float in [-1.0, 1.0]:
			_rail_saddle(kit, centre, size, end)
	elif size.y <= 0.03 and part.base.y > 0.1:
		_post_cap(kit, centre, size, part.color)
	else:
		# The buried shoe is full width; the steel tube fits just inside its lip.
		if size.y > 0.03:
			size.x -= 0.006
			size.z -= 0.006
		_prism(kit, size, centre, 0.003, part.color)


## A timber has eight actual bevel faces and a slight, deterministic bow between its cut ends.
## The 6 mm end clearance exposes the cut and gives the saddle a plausible bearing gap.
static func _timber(kit: MeshKit, size: Vector3, color: Color, index: int) -> void:
	var h := size * 0.5
	var bevel := lerpf(0.0015, 0.004, Palette.hash01(index, 4))
	var section := _section(h.x, h.z, bevel)
	# On a few boards one dressed edge runs out into a shallow wane midway along the span.
	var wane := maxf(0.0, Palette.hash01(index, 6) - 0.55) * 0.018
	var bow_x := (float((index * 17) % 11) - 5.0) * 0.0009
	var bow_z := (float((index * 23) % 13) - 6.0) * 0.0008
	var twist := (float((index * 19) % 9) - 4.0) * 0.004
	var rings: Array[PackedVector3Array] = []
	for station: int in 3:
		var t := float(station) / 2.0
		var crown := sin(t * PI)
		var ring := PackedVector3Array()
		for p: Vector2 in section:
			var edge := p
			if edge.x < -h.x * 0.7 and edge.y > 0.0:
				edge.x += wane * crown
			var shaped := edge.rotated(twist * crown)
			ring.append(Vector3(shaped.x + bow_x * crown, lerpf(-h.y, h.y, t), shaped.y + bow_z * crown))
		rings.append(ring)
	for station: int in 2:
		for side: int in 8:
			var next := (side + 1) % 8
			kit.quad(rings[station][side], rings[station + 1][side],
				rings[station + 1][next], rings[station][next], color)
	kit.poly(rings[0], color)
	var far_end := rings[2].duplicate()
	far_end.reverse()
	kit.poly(far_end, color)


## A folded U saddle bears the timber's underside and cheeks, then meets the post face.
## The runway face gets a domed carriage-bolt head; the back carries its washer and nut.
static func _rail_saddle(kit: MeshKit, centre: Vector3, size: Vector3, end: float) -> void:
	var cut_x := centre.x + end * (size.x * 0.5 - 0.046)
	var cheek_x := cut_x - end * 0.055
	var post_face_x := cut_x + end * 0.006
	var cheek_z := size.z * 0.5 + 0.001
	var cheek_height := maxf(0.025, size.y - 0.01)
	kit.box(Vector3(0.002, size.y + 0.002, size.z + 0.006),
		Vector3(post_face_x, centre.y, 0.0), STEEL, true)
	kit.box(Vector3(0.12, 0.002, size.z + 0.004),
		Vector3(cheek_x, centre.y - size.y * 0.5 - 0.001, 0.0), STEEL_EDGE, true)
	for side: float in [-1.0, 1.0]:
		var saved := kit.xf
		kit.xf = Transform3D(Basis.from_scale(Vector3(-end, 1, side)),
			Vector3(post_face_x, centre.y, side * cheek_z))
		_saddle_cheek(kit, cheek_height)
		var bolt_x := cut_x - end * 0.070
		kit.xf = Transform3D(Basis(Vector3.RIGHT, side * PI * 0.5),
			Vector3(bolt_x, centre.y, side * (cheek_z + 0.001)))
		kit.cylinder(0.009, 0.009, 0.0013, 8, Vector3.ZERO, STEEL_EDGE)
		if side > 0.0:
			kit.cylinder(0.0072, 0.0025, 0.0034, 8, Vector3(0, 0.0013, 0), BOLT)
		else:
			kit.cylinder(0.0065, 0.0065, 0.0034, 6, Vector3(0, 0.0013, 0), BOLT)
		kit.xf = saved
		# The saddle returns across the visible tube face; a low-profile rivet fixes it to steel.
		var flange_x := post_face_x + end * 0.016
		var flange_z := side * 0.03815
		kit.box(Vector3(0.028, cheek_height, 0.0023),
			Vector3(flange_x, centre.y, flange_z), STEEL, true)
		kit.xf = Transform3D(Basis(Vector3.RIGHT, side * PI * 0.5),
			Vector3(flange_x, centre.y, side * 0.0393))
		kit.cylinder(0.004, 0.0036, 0.0006, 6, Vector3.ZERO, BOLT)
		kit.xf = saved


## The stamped cheek narrows towards its free end. The folded edge catches a fine highlight.
static func _saddle_cheek(kit: MeshKit, height: float) -> void:
	var h := height * 0.5
	var face := PackedVector3Array([
		Vector3(0, -h, 0.001), Vector3(0.061, -h, 0.001),
		Vector3(0.105, -h * 0.62, 0.001), Vector3(0.115, -h * 0.32, 0.001),
		Vector3(0.115, h * 0.32, 0.001), Vector3(0.105, h * 0.62, 0.001),
		Vector3(0.061, h, 0.001), Vector3(0, h, 0.001)])
	kit.poly(face, STEEL)
	var fold := Vector3(0, 0, -0.002)
	for i in face.size():
		var a := face[i]
		var b := face[(i + 1) % face.size()]
		kit.quad(a, a + fold, b + fold, b, STEEL_EDGE)


## Pressed galvanized cap: 12 mm skirt, narrow gasket seam and a shallow four-way crown.
## The complete cap retains the nominal 80 mm footprint and 20 mm height.
static func _post_cap(kit: MeshKit, centre: Vector3, size: Vector3, color: Color) -> void:
	var bottom := centre.y - size.y * 0.5
	kit.box(Vector3(size.x, 0.0015, size.z), Vector3(centre.x, bottom + 0.00075, centre.z),
		Color("#424b4b"), true)
	_prism(kit, Vector3(size.x, 0.011, size.z),
		Vector3(centre.x, bottom + 0.007, centre.z), 0.0015, color)
	var lower := PackedVector3Array()
	var upper := PackedVector3Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		lower.append(Vector3(centre.x + corner.x * size.x * 0.5, bottom + 0.0125,
			centre.z + corner.y * size.z * 0.5))
		upper.append(Vector3(centre.x + corner.x * (size.x * 0.5 - 0.008), bottom + size.y,
			centre.z + corner.y * (size.z * 0.5 - 0.008)))
	kit.quad(lower[3], lower[2], upper[2], upper[3], color.lightened(0.035))
	kit.quad(lower[1], lower[0], upper[0], upper[1], color.darkened(0.03))
	kit.quad(lower[2], lower[1], upper[1], upper[2], color)
	kit.quad(lower[0], lower[3], upper[3], upper[0], color)
	kit.quad(upper[3], upper[2], upper[1], upper[0], color.lightened(0.08))


static func _section(half_x: float, half_z: float, bevel: float) -> PackedVector2Array:
	var b := minf(bevel, minf(half_x, half_z) * 0.4)
	return PackedVector2Array([
		Vector2(half_x - b, -half_z), Vector2(half_x, -half_z + b),
		Vector2(half_x, half_z - b), Vector2(half_x - b, half_z),
		Vector2(-half_x + b, half_z), Vector2(-half_x, half_z - b),
		Vector2(-half_x, -half_z + b), Vector2(-half_x + b, -half_z)])


static func _prism(kit: MeshKit, size: Vector3, centre: Vector3, bevel: float, color: Color) -> void:
	var h := size * 0.5
	var section := _section(h.x, h.z, bevel)
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for p: Vector2 in section:
		low.append(centre + Vector3(p.x, -h.y, p.y))
		high.append(centre + Vector3(p.x, h.y, p.y))
	for i in 8:
		var j := (i + 1) % 8
		kit.quad(low[i], high[i], high[j], low[j], color)
	kit.poly(low, color)
	high.reverse()
	kit.poly(high, color)
