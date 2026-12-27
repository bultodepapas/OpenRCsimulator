## SC-26: hedges and shrubs of the club property, in three layers. The solid low-poly body shows at every quality and
## distance and is the only one that casts shadows. Its ragged leafy top reaches a middle distance. Separate leaf sprays
## and rough grass at the foot stand near the camera. The quality sets how far the last two reach.
## The modules are built once here and placed as MultiMeshes in local cells, so distance culling works per cell.
extends RefCounted

const Property := preload("res://scenery/club_property.gd")
const Palette := preload("res://scenery/palette.gd")
const SHADER := preload("res://render/property/hedge.gdshader")
const BODY_SHADER := preload("res://render/property/hedge_body.gdshader")
const ASSETS := "res://assets/scenery/property/"

## Cells of sprays.png (tools/scenery/property/bake_foliage.py) as UV rectangles.
const SHEET := Vector2(2048, 1024)
const CELLS := {
	"ilex_a": Rect2(0, 0, 512, 512), "ilex_b": Rect2(512, 0, 512, 512), "prunus_a": Rect2(1024, 0, 400, 512),
	"prunus_b": Rect2(1424, 0, 312, 512), "parsley": Rect2(1736, 0, 312, 512),
	"top_clipped": Rect2(0, 512, 1024, 256), "top_free": Rect2(0, 768, 1024, 256),
	"grass_a": Rect2(1024, 512, 512, 512), "grass_b": Rect2(1536, 512, 512, 512),
}
const NODE := "PropertyHedges"
const MODULE_M := 4.0
const OUTER_MODULE_M := 12.0
const BODY_CELL_M := 192.0
const OUTER_CELL_M := 512.0
const NEAR_CELL_M := 32.0
enum Layer { BODY, TOP, SPRAYS }
const LAYER_NAMES: Array[String] = ["Body", "Top", "Sprays"]
## Sprays per 4 m on each side and on top, grass tufts per side and the reach of both from the camera (m). `top_m` is
## the reach of the ragged tops: at 450 m their last 30 cm are less than a pixel. `relief` lights single leaves.
const TIERS := {
	"low": {range_m = 18.0, side = 9, top = 6, tufts = 5, top_m = 130.0, relief = 0.0},
	"balanced": {range_m = 48.0, side = 17, top = 10, tufts = 10, top_m = 260.0, relief = 0.9},
	"high": {range_m = 85.0, side = 30, top = 18, tufts = 17, top_m = 450.0, relief = 0.9},
}
## Authored size of each module; a placement scales it to the size in property.json.
const SIZE := {"clipped": Vector2(1.7, 1.35), "free": Vector2(2.3, 2.5), "shrub": Vector2(1.3, 1.2), "outer": Vector2(2.3, 2.5)}

var root := Node3D.new()
var stats := {modules = 0, body_triangles = 0, near_triangles_each = {}}
var _tier: Dictionary
var _placed := {} # [kind, cell, layer] -> Array[Transform3D]
var _body := ShaderMaterial.new()
var _top := ShaderMaterial.new()
var _near: ShaderMaterial


func _init(quality: String) -> void:
	root.name = NODE
	_tier = TIERS.get(quality, TIERS.high)
	_body.shader = BODY_SHADER
	_body.set_shader_parameter("wall", load(ASSETS + "hedge_wall.png"))
	_body.set_shader_parameter("wall_normal", load(ASSETS + "hedge_wall_n.png"))
	_body.set_shader_parameter("relief", _tier.relief)
	_top.shader = SHADER
	_top.set_shader_parameter("sprays", load(ASSETS + "sprays.png"))
	_top.set_shader_parameter("card_range", _tier.top_m)
	_near = _top.duplicate() as ShaderMaterial
	_near.set_shader_parameter("card_range", _tier.range_m)


## `points`: [north, east]. Modules overlap a little; a shrub of the same size rounds each end and fills each bend.
func add_hedge(hedge: Dictionary) -> void:
	var size := Vector2(hedge.width_m, hedge.height_m)
	var points: PackedVector2Array = hedge.points
	for i in points.size():
		_place("shrub", points[i], 0.0 if i == 0 else (points[i] - points[i - 1]).angle(), Vector3(size.x * 1.02, size.y * 0.97, size.x * 1.02))
	for i in points.size() - 1:
		var leg := points[i + 1] - points[i]
		var count := maxi(1, roundi(leg.length() / MODULE_M))
		for at in count:
			var middle := points[i] + leg * ((at + 0.5) / count)
			var turned := PI if Palette.hash01(roundi(middle.x * 10.0), roundi(middle.y * 10.0), 3) < 0.5 else 0.0
			_place(hedge.style, middle, leg.angle() + turned, Vector3(leg.length() / count * 1.04, size.y, size.x))
			stats.modules += 1


## A hedge of the outlying fields: the same leaves on a simpler and longer module, with no separate sprays.
func add_outer(hedge: Dictionary) -> void:
	for i in hedge.points.size() - 1:
		var from: Vector2 = hedge.points[i]
		var leg: Vector2 = hedge.points[i + 1] - from
		var count := maxi(1, roundi(leg.length() / OUTER_MODULE_M))
		for at in count:
			_place("outer", from + leg * ((at + 0.5) / count), leg.angle(), Vector3(leg.length() / count * 1.02, hedge.height_m, hedge.width_m))


func add_shrub(shrub: Dictionary) -> void:
	_place("shrub", Vector2(shrub.north_m, shrub.east_m), deg_to_rad(shrub.heading_deg), Vector3(shrub.width_m, shrub.height_m, shrub.width_m))


## Rough grass with flowers along a line that has no hedge, such as the foot of a rail fence.
func add_verge(points: PackedVector2Array) -> void:
	for i in points.size() - 1:
		var leg := points[i + 1] - points[i]
		var count := maxi(1, roundi(leg.length() / MODULE_M))
		for at in count:
			_place("verge", points[i] + leg * ((at + 0.5) / count), leg.angle(), Vector3(leg.length() / count, 1.0, 1.0))


func _place(kind: String, at: Vector2, heading: float, size: Vector3) -> void:
	var authored: Vector2 = SIZE.get(kind, Vector2.ONE)
	var length: float = {"shrub": authored.x, "outer": OUTER_MODULE_M}.get(kind, MODULE_M)
	var along := Vector3(sin(heading), 0.0, -cos(heading))
	var basis := Basis(along * (size.x / length), Vector3.UP * (size.y / authored.y), along.cross(Vector3.UP) * (size.z / authored.x))
	var placement := Transform3D(basis, Vector3(at.y, 0.0, -at.x))
	for layer: Layer in {"outer": [Layer.BODY, Layer.TOP], "verge": [Layer.SPRAYS]}.get(kind, [Layer.BODY, Layer.TOP, Layer.SPRAYS]):
		var cell := (at / _cell_m(kind, layer)).floor()
		var key := [kind, cell, layer]
		if not _placed.has(key):
			_placed[key] = []
		_placed[key].append(placement)


static func _cell_m(kind: String, layer: Layer) -> float:
	if layer == Layer.SPRAYS:
		return NEAR_CELL_M
	var body := OUTER_CELL_M if kind == "outer" else BODY_CELL_M
	return body if layer == Layer.BODY else 0.5 * body


func finish() -> Node3D:
	var meshes := {}
	for key: Array in _placed:
		var kind: String = key[0]
		var layer: Layer = key[2]
		var shape := [kind, layer]
		if not meshes.has(shape):
			match layer:
				Layer.BODY: meshes[shape] = _body_mesh(kind)
				Layer.TOP: meshes[shape] = _top_mesh(kind)
				Layer.SPRAYS: meshes[shape] = _near_mesh(kind)
		var mesh: ArrayMesh = meshes[shape]
		if layer == Layer.SPRAYS:
			stats.near_triangles_each[kind] = _triangles(mesh)
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh
		multimesh.instance_count = _placed[key].size()
		for i in _placed[key].size():
			multimesh.set_instance_transform(i, _placed[key][i])
		var node := MultiMeshInstance3D.new()
		node.name = "%s_%s_%d_%d" % [LAYER_NAMES[layer], kind, key[1].x, key[1].y]
		node.multimesh = multimesh
		node.extra_cull_margin = 0.6 # the shader's swell and wind
		if layer == Layer.BODY:
			stats.body_triangles += _placed[key].size() * _triangles(mesh)
		else:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# The shader has already shrunk every cut-out to nothing here; the range is measured to the cell's centre.
			node.visibility_range_end = (_tier.range_m if layer == Layer.SPRAYS else _tier.top_m) + 0.75 * _cell_m(kind, layer)
		root.add_child(node)
	_placed.clear()
	return root


static func _triangles(mesh: ArrayMesh) -> int:
	@warning_ignore("integer_division")
	return mesh.surface_get_array_index_len(0) / 3


## Collects triangles for one surface and shares equal corners. Every corner keeps the point its card shrinks to.
class Cards:
	extends RefCounted
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var colors := PackedColorArray()
	var centres := PackedFloat32Array()
	var indices := PackedInt32Array()
	var _known := {}
	var around := false # a bush or the end of a row, whose leaves follow UV.x and not the row

	func corner(at: Vector3, normal: Vector3, texture: Vector2, part: float, height: float, tone: float, centre: Vector3) -> void:
		var key := [at, normal, texture, part, tone]
		if _known.has(key):
			indices.append(_known[key])
			return
		_known[key] = positions.size()
		indices.append(positions.size())
		positions.append(at)
		normals.append(normal)
		uv.append(texture)
		uv2.append(Vector2(part, clampf(height, 0.0, 1.0)))
		colors.append(Color(tone, tone, tone, 0.0 if around else 1.0))
		centres.append_array([centre.x, centre.y, centre.z])

	## A cut-out card standing on `foot`, `across` wide and `up` tall. It shrinks to its foot, or with `sinks` straight down.
	func card(foot: Vector3, across: Vector3, up: Vector3, normal: Vector3, cell: String, part: float, tone: float, tall: float, sinks := false) -> void:
		var rect := Rect2(CELLS[cell].position / SHEET, CELLS[cell].size / SHEET).grow(-1.0 / 2048.0)
		var corners := [foot - across * 0.5, foot + across * 0.5, foot + across * 0.5 + up, foot - across * 0.5 + up]
		var texture := [Vector2(rect.position.x, rect.end.y), rect.end, Vector2(rect.end.x, rect.position.y), rect.position]
		for i: int in [0, 2, 1, 0, 3, 2]:
			corner(corners[i], normal, texture[i], part, (corners[i].y - foot.y) / tall if part > 1.5 else corners[i].y / tall, tone,
				corners[i] - up * (1.0 if i > 1 else 0.0) if sinks else foot)

	func mesh(material: Material, shrinks := true) -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = positions
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		if shrinks:
			arrays[Mesh.ARRAY_CUSTOM0] = centres
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT if shrinks else 0)
		result.surface_set_material(0, material)
		return result


## Cross-section of a body, from the foot of one side over the top to the other: [across, up] as shares of the size.
const SECTION := {
	"clipped": [Vector2(-0.40, 0.0), Vector2(-0.45, 0.30), Vector2(-0.42, 0.78), Vector2(-0.24, 0.93), Vector2(0.24, 0.93),
		Vector2(0.42, 0.78), Vector2(0.45, 0.30), Vector2(0.40, 0.0)],
	"free": [Vector2(-0.33, 0.0), Vector2(-0.45, 0.34), Vector2(-0.38, 0.66), Vector2(-0.17, 0.88), Vector2(0.17, 0.88),
		Vector2(0.38, 0.66), Vector2(0.45, 0.34), Vector2(0.33, 0.0)],
	"outer": [Vector2(-0.36, 0.0), Vector2(-0.42, 0.50), Vector2(0.0, 0.92), Vector2(0.42, 0.50), Vector2(0.36, 0.0)],
}


func _body_mesh(kind: String) -> ArrayMesh:
	var cards := Cards.new()
	var size: Vector2 = SIZE[kind]
	if kind == "shrub":
		_dome(cards, size)
		return cards.mesh(_body, false)
	var section: Array = SECTION[kind]
	var long := OUTER_MODULE_M if kind == "outer" else MODULE_M
	var parts := 4 if kind == "outer" else 3
	var run := 0.0
	for i in section.size() - 1:
		var a := Vector2(section[i]) * size
		var b := Vector2(section[i + 1]) * size
		var step := a.distance_to(b)
		var na := _section_normal(section, i, size)
		var nb := _section_normal(section, i + 1, size)
		for part in parts:
			var x0 := long * (float(part) / parts - 0.5)
			var x1 := long * (float(part + 1) / parts - 0.5)
			var quad := [[x0, a, na, run], [x0, b, nb, run + step], [x1, b, nb, run + step], [x1, a, na, run]]
			for at: int in [0, 2, 1, 0, 3, 2]:
				var p: Array = quad[at]
				cards.corner(Vector3(p[0], p[1].y, p[1].x), p[2], Vector2(0.0, p[3]), 0.0, p[1].y / size.y, 1.0, Vector3.ZERO)
		run += step
	if kind == "outer":
		# Both ends are closed: an outlying hedge has no bush to round them. Their leaves run across the row.
		cards.around = true
		for end: float in [-1.0, 1.0]:
			for i in [1, 2, 3]:
				var fan := [Vector2(section[0]) * size, Vector2(section[i]) * size, Vector2(section[i + 1]) * size]
				for point: Vector2 in (fan if end < 0.0 else [fan[0], fan[2], fan[1]]):
					cards.corner(Vector3(end * long * 0.5, point.y, point.x), Vector3(end, 0.3, 0.0).normalized(), point, 0.0, point.y / size.y, 1.0, Vector3.ZERO)
	return cards.mesh(_body, false)


## The ragged top: strips whose leaf line (0.62 of their height) lies on top of the body, or loose twigs on a bush.
func _top_mesh(kind: String) -> ArrayMesh:
	var cards := Cards.new()
	var size: Vector2 = SIZE[kind]
	if kind == "shrub":
		for i in 5:
			var angle := TAU * i / 5.0
			var out := Vector3(cos(angle), 0, sin(angle))
			cards.card(out * size.x * 0.20 + Vector3.UP * size.y * 0.34, out.cross(Vector3.UP) * size.x * 0.62,
				Vector3.UP * size.y * 0.72 + out * 0.12, (out + Vector3.UP * 0.9).normalized(),
				"ilex_a" if i % 2 == 0 else "ilex_b", 1.0, 0.96, size.y, true)
	elif kind == "outer":
		for part in 3:
			var foot := Vector3(MODULE_M * (part - 1), size.y * 0.96 - 0.62 * 1.4, 0.0)
			cards.card(foot, Vector3(MODULE_M, 0, 0), Vector3(0, 1.4, 0), Vector3.UP, "top_free", 1.0, 0.98, size.y, true)
	else:
		var tall := 0.85 if kind == "clipped" else 1.25
		for side: float in [-1.0, 1.0]:
			var foot := Vector3(0.0, size.y * 0.985 - 0.62 * tall, side * size.x * (0.36 if kind == "clipped" else 0.27))
			var up := Vector3(0.0, tall, -side * 0.10 * tall)
			cards.card(foot, Vector3(MODULE_M * side, 0, 0), up, Vector3(0, 0.75, side * 0.66), "top_" + kind, 1.0, 0.98, size.y, true)
	return cards.mesh(_top)


static func _section_normal(section: Array, i: int, size: Vector2) -> Vector3:
	var a := Vector2(section[maxi(i - 1, 0)]) * size
	var b := Vector2(section[mini(i + 1, section.size() - 1)]) * size
	var along := (b - a).normalized()
	return Vector3(0.0, maxf(along.x, 0.12), -along.y).normalized()


## An uneven dome: the end of a hedge or a bush of its own.
func _dome(cards: Cards, size: Vector2) -> void:
	const AROUND := 9
	cards.around = true
	var rings := [Vector2(0.40, 0.0), Vector2(0.47, 0.32), Vector2(0.39, 0.70), Vector2(0.17, 0.93), Vector2(0.0, 0.97)]
	for ring in rings.size() - 1:
		for i in AROUND:
			var quad := []
			var angle_of := func(step: int) -> float: return TAU * step / AROUND
			for at: Array in [[ring, i], [ring + 1, i], [ring + 1, i + 1], [ring, i + 1]]:
				var angle: float = TAU * (at[1] % AROUND) / AROUND
				var lump := 0.90 + 0.22 * Palette.hash01(at[1] % AROUND, at[0], 91)
				var r: float = rings[at[0]].x * size.x * lump
				var p := Vector3(cos(angle) * r, rings[at[0]].y * size.y, sin(angle) * r)
				quad.append([p, angle_of.call(at[1]) * 0.42 * size.x, Vector3(cos(angle), 0.25 + 1.6 * rings[at[0]].y ** 3, sin(angle)).normalized(), rings[at[0]].y * size.y])
			for at: int in [0, 2, 1, 0, 3, 2]:
				cards.corner(quad[at][0], quad[at][2], Vector2(quad[at][1], quad[at][3]), 0.0, quad[at][0].y / size.y, 1.0, Vector3.ZERO)


func _near_mesh(kind: String) -> ArrayMesh:
	var cards := Cards.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2600 + kind.length()
	var size: Vector2 = SIZE.get(kind, Vector2(0.3, 1.0))
	if kind == "shrub":
		var count: int = _tier.side
		for i in count:
			var angle: float = TAU * (i + rng.randf()) / count
			var out := Vector3(cos(angle), 0, sin(angle))
			var height := rng.randf_range(0.0, 0.72)
			var reach := size.x * lerpf(0.42, 0.16, height * height)
			_spray(cards, rng, out * reach + Vector3.UP * height * size.y, out, size.y, 0.62)
		for i in _tier.tufts:
			var angle := rng.randf() * TAU
			_tuft(cards, rng, Vector3(cos(angle), 0, sin(angle)) * size.x * rng.randf_range(0.42, 0.72))
		return cards.mesh(_near)
	if kind != "verge":
		for side: float in [-1.0, 1.0]:
			for i in _tier.side:
				var height := rng.randf_range(0.02, 0.80)
				var x: float = MODULE_M * ((i + rng.randf()) / _tier.side - 0.5)
				var half := size.x * (0.44 if kind == "clipped" else lerpf(0.45, 0.24, height))
				_spray(cards, rng, Vector3(x, height * size.y, side * half), Vector3(0, 0, side), size.y, 0.55 if kind == "clipped" else 0.80)
		for i in _tier.top:
			var x: float = MODULE_M * ((i + rng.randf()) / _tier.top - 0.5)
			_spray(cards, rng, Vector3(x, size.y * rng.randf_range(0.74, 0.90), rng.randf_range(-0.30, 0.30) * size.x), Vector3(0, 1, 0), size.y,
				0.40 if kind == "clipped" else 0.75)
	for side: float in [-1.0, 1.0]:
		for i in _tier.tufts:
			var x: float = MODULE_M * ((i + rng.randf()) / _tier.tufts - 0.5)
			_tuft(cards, rng, Vector3(x, 0, side * (size.x * 0.40 + 0.95 * rng.randf() ** 1.5)))
	return cards.mesh(_near)


## A leafy twig that grows out of the hedge face and up.
static func _spray(cards: Cards, rng: RandomNumberGenerator, foot: Vector3, out: Vector3, tall: float, scale: float) -> void:
	var cell: String = ["ilex_a", "ilex_b", "ilex_a", "ilex_b", "prunus_a", "prunus_b"][rng.randi() % 6]
	var rect: Rect2 = CELLS[cell]
	var up := (Vector3.UP + out * rng.randf_range(0.05, 0.55) + Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.2, 0.2))).normalized()
	var face := out if out.y < 0.5 else Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
	var across := up.cross(face.rotated(Vector3.UP, rng.randf_range(-0.8, 0.8))).normalized()
	var height := scale * rng.randf_range(0.75, 1.25)
	var normal := (out + Vector3.UP * 0.55 + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.2, 0.3), rng.randf_range(-0.3, 0.3))).normalized()
	cards.card(foot - up * height * 0.35, across * height * rect.size.x / rect.size.y, up * height, normal, cell, 1.0,
		rng.randf_range(0.90, 1.0), tall)


static func _tuft(cards: Cards, rng: RandomNumberGenerator, foot: Vector3) -> void:
	var flower := rng.randf() < 0.10
	var height := rng.randf_range(0.60, 0.95) if flower else rng.randf_range(0.32, 0.72)
	var angle := rng.randf() * PI
	var across := Vector3(cos(angle), 0, sin(angle)) * (height * 0.62 if flower else rng.randf_range(0.7, 1.1))
	cards.card(foot - Vector3.UP * 0.03, across, Vector3(rng.randf_range(-0.12, 0.12), 1, rng.randf_range(-0.12, 0.12)) * height,
		Vector3.UP, "parsley" if flower else ("grass_a" if rng.randf() < 0.55 else "grass_b"), 2.0, rng.randf_range(0.82, 1.0), height)
