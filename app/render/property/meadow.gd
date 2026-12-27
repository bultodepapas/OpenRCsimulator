## SC-26: the hay meadow around the ground that the club mows: its colour on the ground, a line of tall grass where the
## mower turns, which shows from the pilot's place, and standing grass near the camera. Render only: the ground is the
## same rough grass for the physics. place.py bakes the distances, so nothing here searches the layout.
extends RefCounted

const HedgeKit := preload("res://render/property/hedge_kit.gd")
const Property := preload("res://scenery/club_property.gd")
const GROUND_SHADER := preload("res://render/property/meadow_ground.gdshader")
const EDGE_SHADER := preload("res://render/property/meadow_edge.gdshader")
const CARD_SHADER := preload("res://render/property/hedge.gdshader")
const STRIPS := "res://assets/scenery/property/meadow.png"

const LIFT_M := 0.018
const SOLID_M := 1.4 # squares this far inside the meadow are solid; the edge shader is opaque by then
const CELL_M := 32.0
const EDGE_CELL_M := 96.0
const CARD := Vector2(4.0, 0.5)
const CLUMP_M := 4.0
## Reach of the standing grass and of the line at the edge (m), and the plants in each clump of 4 x 4 m.
const TIERS := {
	"low": {range_m = 0.0, edge_m = 130.0, plants = 0},
	"balanced": {range_m = 40.0, edge_m = 220.0, plants = 26},
	"high": {range_m = 70.0, edge_m = 380.0, plants = 42},
}


static func build(meadow: Dictionary, quality: String, soil: Texture2D, grass: Texture2D) -> Node3D:
	var root := Node3D.new()
	root.name = "Meadow"
	root.add_child(_ground(meadow, soil, grass))
	var tier: Dictionary = TIERS.get(quality, TIERS.high)
	var stats := {edge = 0, standing = 0}
	var placed := {}
	for line: PackedVector2Array in meadow.edge:
		for i in line.size() - 1:
			var middle := (line[i] + line[i + 1]) * 0.5
			var along := line[i + 1] - line[i]
			var out := along.normalized().orthogonal()
			if distance(meadow, middle + out) < distance(meadow, middle - out):
				out = -out
			for row in 2:
				var at := middle + out * (0.25 + 1.0 * row)
				_place(placed, EDGE_CELL_M, at, along.angle(), along.length() / CARD.x * 1.03, 0.85 + 0.20 * row, ripeness(at) > 0.0)
				stats.edge += 1
	_draw(root, placed, "Edge", EDGE_CELL_M, tier.edge_m, 0)
	if tier.range_m > 0.0:
		placed = {}
		stats.standing = _standing(placed, meadow)
		_draw(root, placed, "Standing", CELL_M, tier.range_m, tier.plants)
	root.set_meta("stats", stats)
	return root


## Metres from the nearest edge of the meadow at [north, east], positive inside it.
static func distance(meadow: Dictionary, at: Vector2) -> float:
	var rows: Array = meadow.distance_dm
	var n: float = (at.x - meadow.north_m) / meadow.step_m
	var e: float = (at.y - meadow.east_m) / meadow.step_m
	var i := int(n)
	var j := int(e)
	if n < 0.0 or e < 0.0 or i >= rows.size() - 1 or j >= rows[0].size() - 1:
		return -6.0
	var low: Array = rows[i]
	var high: Array = rows[i + 1]
	return 0.1 * lerpf(lerpf(low[j], low[j + 1], e - j), lerpf(high[j], high[j + 1], e - j), n - i)


## -1 to 1 over [north, east]: greener or riper grass. meadow_ground.gdshader repeats it.
static func ripeness(at: Vector2) -> float:
	return sin(at.x * 0.061 + 2.0 * sin(at.y * 0.043)) * 0.65 + sin(at.y * 0.107 + 1.7 * sin(at.x * 0.083)) * 0.35


## Clumps on a loose grid, turned at random.
static func _standing(placed: Dictionary, meadow: Dictionary) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2626
	var count := 0
	for i in floori((meadow.distance_dm.size() - 1) * float(meadow.step_m) / CLUMP_M):
		for j in floori((meadow.distance_dm[0].size() - 1) * float(meadow.step_m) / CLUMP_M):
			var at := Vector2(meadow.north_m + (i + rng.randf_range(0.3, 0.7)) * CLUMP_M, meadow.east_m + (j + rng.randf_range(0.3, 0.7)) * CLUMP_M)
			if distance(meadow, at) > 0.5 * CLUMP_M:
				_place(placed, CELL_M, at, rng.randf() * TAU, 1.0, rng.randf_range(0.75, 1.15), ripeness(at) + rng.randf_range(-0.4, 0.4) > 0.0)
				count += 1
	return count


static func _place(placed: Dictionary, cell_m: float, at: Vector2, heading: float, long: float, tall: float, ripe: bool) -> void:
	var key := Vector2i((at / cell_m).floor())
	if not placed.has(key):
		placed[key] = []
	var along := Vector3(sin(heading), 0.0, -cos(heading))
	placed[key].append([Transform3D(Basis(along * long, Vector3.UP * tall, along.cross(Vector3.UP)), Vector3(at.y, -0.02, -at.x)), Color(1, 1, 1, float(ripe))])


static func _draw(root: Node3D, placed: Dictionary, label: String, cell_m: float, reach: float, plants: int) -> void:
	var material := ShaderMaterial.new()
	material.shader = CARD_SHADER
	material.set_shader_parameter("sprays", load(STRIPS))
	material.set_shader_parameter("card_range", reach)
	var mesh := _clump(material, plants)
	for key: Vector2i in placed:
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true # alpha 1: riper grass
		multimesh.mesh = mesh
		multimesh.instance_count = placed[key].size()
		for i in placed[key].size():
			multimesh.set_instance_transform(i, placed[key][i][0])
			multimesh.set_instance_color(i, placed[key][i][1])
		var node := MultiMeshInstance3D.new()
		node.name = "%s_%d_%d" % [label, key.x, key.y]
		node.multimesh = multimesh
		node.extra_cull_margin = 0.4 # the shader's wind
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = reach + 0.75 * cell_m
		root.add_child(node)


## Two strips of meadow.png for the edge (`plants` 0), or a clump of leaning tussocks.
static func _clump(material: Material, plants: int) -> ArrayMesh:
	var cards := HedgeKit.Cards.new()
	if plants == 0:
		for side: float in [-1.0, 1.0]: # one is mirrored, so that the pattern repeats less
			_card(cards, Vector3.RIGHT * side * 0.25 * CARD.x, Vector3.RIGHT * -side * 0.5 * CARD.x, Vector3.UP * CARD.y, Vector2(0.001, 0.499))
	var rng := RandomNumberGenerator.new()
	rng.seed = 26
	for i in plants:
		var cell := 0.5 if i % 2 == 0 else 0.75
		var across := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(0.8, 1.35)
		var lean := across.cross(Vector3.UP) * rng.randf_range(-0.22, 0.22)
		var at := Vector3((posmod(i * 5, plants) + rng.randf()) / plants - 0.5, 0.0, (i + rng.randf()) / plants - 0.5) * (CLUMP_M + 0.6)
		_card(cards, at, across, Vector3.UP * CARD.y * rng.randf_range(0.7, 1.1) + lean, Vector2(cell + 0.002, cell + 0.248))
	return cards.mesh(material)


## Every corner sinks straight down at the end of its reach. The texture's lower half holds the riper grass.
static func _card(cards: HedgeKit.Cards, at: Vector3, across: Vector3, up: Vector3, share: Vector2) -> void:
	for i: int in [0, 2, 1, 0, 3, 2]:
		var right := i == 1 or i == 2
		var foot := at + across * (0.5 if right else -0.5)
		cards.corner(foot + (up if i > 1 else Vector3.ZERO), Vector3.UP, Vector2(share.y if right else share.x, 0.004 if i > 1 else 0.496),
			3.0, 1.0 if i > 1 else 0.0, 1.0, foot)


static func _ground(meadow: Dictionary, soil: Texture2D, grass: Texture2D) -> MeshInstance3D:
	var rows: Array = meadow.distance_dm
	var wide: int = rows[0].size()
	var vertices := PackedVector3Array()
	var uv2 := PackedVector2Array()
	var solid := PackedInt32Array()
	var edge := PackedInt32Array()
	for i in rows.size():
		for j in wide:
			vertices.append(Vector3(meadow.east_m + j * meadow.step_m, LIFT_M, -(meadow.north_m + i * meadow.step_m)))
			uv2.append(Vector2(0.1 * float(rows[i][j]), 0.0))
			if i == 0 or j == 0:
				continue
			var corners: Array = [rows[i][j], rows[i - 1][j], rows[i][j - 1], rows[i - 1][j - 1]]
			var v := i * wide + j
			var square := PackedInt32Array([v - wide - 1, v - 1, v, v - wide - 1, v, v - wide])
			if corners.min() >= 10.0 * SOLID_M:
				solid.append_array(square)
			elif corners.max() > -5.0: # some meadow, or the shade beside it
				edge.append_array(square)
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	var mesh := ArrayMesh.new()
	for part: Array in [[solid, GROUND_SHADER], [edge, EDGE_SHADER]]:
		arrays[Mesh.ARRAY_INDEX] = part[0]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var material := ShaderMaterial.new()
		material.shader = part[1]
		material.set_shader_parameter("soil_tex", soil)
		material.set_shader_parameter("grass_tex", grass)
		material.render_priority = -5 # the middle before the turf below it, the edge below the hedge margins and the lane
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	var node := MeshInstance3D.new()
	node.name = "Ground"
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
