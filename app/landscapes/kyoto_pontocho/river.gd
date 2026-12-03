## The modeled Kamo reach uses the same surveyed-image outline for water and ground contact.
extends RefCounted

const LAKE_PATH := "res://landscapes/kyoto_pontocho/kyoto_river.json"
const WaterShader := preload("res://landscapes/kyoto_pontocho/kyoto_water.gdshader")
const Assets := preload("res://render/tree_assets.gd")
const SceneDetail := preload("res://render/scene_detail.gd")
const NearGrass := preload("res://render/near_grass.gd")
const GRAVEL := "res://assets/landscape/rc-ground/dirt-albedo.jpg"
const RIVER_STONES := "res://assets/landscape/airfield_detail/river_small_rocks/river_small_rocks_Diffuse_2k.jpg"
const CONCRETE := "res://assets/landscape/pilot-station/Concrete034_1K-JPG_Color.jpg"
const APPROACH_LENGTH_M := 14
const RAIL_HEIGHTS := [0.38, 0.73, 1.13]

# West/east bridge ends in geographic north/east metres (Godot x/z). Width and
# grade are design estimates. The two outer crossings cover the ends of the cut.
const CROSSINGS := [
	{id = "Donguri", west = [-307.0, -161.0], east = [-341.0, -64.0], width = 8.0, deck = 2.2},
	{id = "Shijo", west = [-148.0, -94.0], east = [-145.0, -10.0], width = 23.0, deck = 2.5},
	{id = "Sanjo", west = [427.0, -83.0], east = [443.0, -4.0], width = 15.4, deck = 2.4},
	{id = "Oike", west = [656.0, -88.0], east = [656.0, -8.0], width = 30.0, deck = 2.8},
]
const COLORS := {
	"Fascia": "#665f56", "Asphalt": "#484843", "Granite": "#b5ada1", "Line": "#ddd7c0",
	"Pier": "#938e81", "Bronze": "#45544d", "Timber": "#986c46", "Cap": "#586c62",
	"Lantern": "#e2d9ba", "Stripe": "#cfad63",
}


static func attach(field: Node3D, lake: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "KamoRiver"
	var streams := {}
	for label: String in ["Water", "Revetments", "RiversideWalks"]:
		var stream := SurfaceTool.new()
		stream.begin(Mesh.PRIMITIVE_TRIANGLES)
		streams[label] = stream
	var shore: PackedFloat64Array = lake.shoreline_ne_m
	var bank: PackedFloat64Array = lake.bank_ne_m
	var half := shore.size() / 4
	var level := -float(lake.water_level_down_m)
	for i in half - 1:
		var west0 := _point(shore, i, level)
		var west1 := _point(shore, i + 1, level)
		var east0 := _point(shore, 2 * half - 1 - i, level)
		var east1 := _point(shore, 2 * half - 2 - i, level)
		_water_section(streams.Water, west0, west1, east0, east1)
		_bank_section(streams, west0, west1, _point(bank, i, 0.0), _point(bank, i + 1, 0.0), -1.0)
		_bank_section(streams, east0, east1, _point(bank, 2 * half - 1 - i, 0.0),
			_point(bank, 2 * half - 2 - i, 0.0), 1.0)
	# Close the excavated short ends underneath the outer bridges.
	for i: int in [0, half - 1]:
		var other := 2 * half - 1 - i
		_quad(streams.Revetments, _point(shore, i, level), _point(shore, other, level),
			_point(bank, i, 0.0), _point(bank, other, 0.0))
	var water := ShaderMaterial.new()
	water.shader = WaterShader
	water.set_shader_parameter("gravel", load(RIVER_STONES))
	var detailed := SceneDetail.level() != "low"
	water.set_shader_parameter("fine_ripples", detailed)
	_finish_mesh(root, "Water", streams.Water, water)
	_finish_mesh(root, "Revetments", streams.Revetments, _photo(RIVER_STONES, Color("#c9c6b6"), 0.39))
	_finish_mesh(root, "RiversideWalks", streams.RiversideWalks, _photo(GRAVEL, Color("#c6bcaa"), 0.29))
	if detailed:
		_gravel_verge(root, bank, shore, level)
	for spec: Dictionary in CROSSINGS:
		_draw_bridge(root, spec)
	_draw_trees(root, lake)
	field.add_child(root)
	field.set_meta("lake_context", lake.duplicate(true))
	field.set_meta("lake_identity", lake.identity)
	return root


static func _point(ring: PackedFloat64Array, i: int, y: float) -> Vector3:
	return Vector3(ring[2 * i + 1], y, -ring[2 * i])


## Small cobbles and volunteer grasses break up the silty margins of the flying terrace.
static func _gravel_verge(root: Node3D, bank: PackedFloat64Array, shore: PackedFloat64Array, level: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3500515
	var stones := []
	var grasses := []
	var half := bank.size() / 4
	for i in half - 1:
		var j := half * 2 - 1 - i
		var a := _point(bank, j, 0.0)
		var b := _point(bank, j - 1, 0.0)
		if b.x < -133.0 or a.x > 138.0:
			continue
		for k in ceili(a.distance_to(b) * 1.8):
			var t := rng.randf()
			var margin := a.lerp(b, t)
			var waterline := _point(shore, j, level).lerp(_point(shore, j - 1, level), t)
			var pebble := waterline.lerp(margin, rng.randf_range(0.06, 1.0))
			var size := rng.randf_range(0.09, 0.32)
			var turn := Basis(Vector3.UP, TAU * rng.randf())
			stones.append(Transform3D(turn * Basis.from_scale(Vector3(size, size * 0.36, size * 0.75)), pebble))
			margin.z += rng.randf_range(0.2, 4.7)
			if margin.z < -22.0:
				var scale_m := rng.randf_range(0.8, 2.2)
				grasses.append(Transform3D(turn * Basis.from_scale(Vector3.ONE * scale_m), margin))
	var stone := SphereMesh.new()
	stone.radial_segments = 7
	stone.rings = 3
	stone.material = _photo(RIVER_STONES, Color("#cebfa8"), 1.0)
	_instances(root, "RiverCobbles", stone, stones)
	var growth := NearGrass.clump_mesh()
	var straw := StandardMaterial3D.new()
	straw.cull_mode = BaseMaterial3D.CULL_DISABLED
	straw.albedo_color = Color("#a89f77")
	straw.metallic_specular = 0.0
	growth.surface_set_material(0, straw)
	_instances(root, "VergeGrass", growth, grasses)


static func _water_section(mesh: SurfaceTool, west0: Vector3, west1: Vector3,
		east0: Vector3, east1: Vector3) -> void:
	# A cross-stream coordinate in metres makes the submerged bank visible through shallows.
	for j in 8:
		var u := j / 8.0
		var v := (j + 1) / 8.0
		var corners := [west0.lerp(east0, u), west1.lerp(east1, u), west0.lerp(east0, v), west1.lerp(east1, v)]
		var edge := [minf(u, 1.0-u) * west0.distance_to(east0), minf(u, 1.0-u) * west1.distance_to(east1),
			minf(v, 1.0-v) * west0.distance_to(east0), minf(v, 1.0-v) * west1.distance_to(east1)]
		for k: int in [0, 1, 2, 1, 3, 2]:
			mesh.set_normal(Vector3.UP)
			mesh.set_uv(Vector2(edge[k], 0.0))
			mesh.add_vertex(corners[k])


static func _bank_section(streams: Dictionary, shore0: Vector3, shore1: Vector3,
		bank0: Vector3, bank1: Vector3, side: float) -> void:
	_quad(streams.Revetments, shore0, shore1, bank0, bank1)
	# Narrow accesses follow the low banks. Leave the graded launch area clear on the east bank.
	if side > 0.0 and bank1.x >= -91.0 and bank0.x <= 90.0:
		return
	var edge0 := bank0 + Vector3.UP * 0.015
	var edge1 := bank1 + Vector3.UP * 0.015
	var width := 5.1 if side < 0.0 else 2.5
	_quad(streams.RiversideWalks, edge0, edge1, edge0 + Vector3.BACK * side * width,
		edge1 + Vector3.BACK * side * width)


static func _quad(mesh: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var corners := [a, b, c, b, d, c]
	if normal.y < 0:
		normal = -normal
		corners = [a, c, b, b, c, d]
	for point: Vector3 in corners:
		mesh.set_normal(normal)
		mesh.set_uv(Vector2(point.x, point.z))
		mesh.add_vertex(point)


static func _finish_mesh(root: Node3D, label: String, builder: SurfaceTool, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = builder.commit()
	node.material_override = material
	root.add_child(node)


static func _photo(path: String, color: Color, scale: float) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.albedo_texture = load(path)
	result.uv1_scale = Vector3(scale, scale, scale)
	result.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	result.roughness = 0.94
	return result


# Shared by the renderer and the flight contact world at every graphics preset.
static func _structure(spec: Dictionary, span: float) -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	var road: float = spec.width
	var top: float = spec.deck
	var walk := minf(3.8, road * 0.155)
	var timber: bool = spec.id == "Sanjo"
	var rail := "Timber" if timber else "Bronze"
	var bays := ceili(span / 2.7)
	parts.append(_part("Deck", "Asphalt", 0, top - 0.37, 0, road, 0.74, span))
	for side: int in [-1, 1]:
		var x := side * (road * 0.5 - 0.18)
		parts.append(_part("Walk%d" % side, "Granite", side * (road - walk) * 0.5, top + 0.085, 0, walk, 0.17, span))
		parts.append(_part("Fascia%d" % side, "Fascia", x, top - 0.47, 0, 0.48, 1.10, span))
		# The pier runs from its buried footing up to the underside of the slab.
		var pier_height := top - 0.74 + 2.8
		parts.append(_part("Pier%d" % side, "Pier", 0, -2.8 + pier_height * 0.5, side * span * 0.21,
			road * 0.81, pier_height, 1.25))
		for j in RAIL_HEIGHTS.size():
			parts.append(_part("Rail%d_%d" % [side, j], rail, x, top + RAIL_HEIGHTS[j], 0, 0.14, 0.105, span))
		for j in bays + 1:
			var z := span * (j / float(bays) - 0.5)
			var pillar := 0.26 if j % 3 == 0 else 0.14
			parts.append(_part("Post%d_%d" % [side, j], rail, x, top + 0.68, z, pillar, 1.18, pillar))
			if timber and j % 3 == 0:
				parts.append(_part("PostCap%d_%d" % [side, j], "Cap", x, top + 1.35, z, 0.28, 0.22, 0.28))
			elif spec.id == "Shijo" and j % 8 == 0:
				parts.append(_part("LampShaft%d_%d" % [side, j], "Bronze", x, top + 1.91, z, 0.15, 3.54, 0.15))
				parts.append(_part("Lantern%d_%d" % [side, j], "Lantern", x, top + 3.81, z, 0.47, 0.55, 0.47))
				parts.append(_part("LampCap%d_%d" % [side, j], "Bronze", x, top + 4.14, z, 0.60, 0.13, 0.60))
	return parts


# The collision kernel accepts upright boxes. A one-metre tread centred on the
# road grade approximates its surface to about 10 cm vertically.
static func _approach_contacts(spec: Dictionary, span: float) -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	var road: float = spec.width
	var walk := minf(3.8, road * 0.155)
	for side: int in [-1, 1]:
		for j in APPROACH_LENGTH_M:
			var along := j + 0.5
			var z := side * (span * 0.5 + along)
			var y := lerpf(spec.deck, 0.08, along / APPROACH_LENGTH_M)
			parts.append(_part("Approach%d_%d" % [side, j], "", 0, y * 0.5, z, road, y, 1.0))
			for edge: int in [-1, 1]:
				parts.append(_part("ApproachWalk%d_%d_%d" % [side, j, edge], "", edge * (road - walk) * 0.5,
					y + 0.0825, z, walk, 0.165, 1.0))
	return parts


static func _part(id: String, material: String, x: float, y: float, z: float,
		w: float, h: float, length: float) -> Dictionary:
	return {id=id, material=material, x=x, y=y, z=z, w=w, h=h, l=length}


static func bridge_boxes() -> Array[Dictionary]:
	var boxes: Array[Dictionary] = []
	for spec: Dictionary in CROSSINGS:
		var dx: float = spec.east[0] - spec.west[0]
		var dz: float = spec.east[1] - spec.west[1]
		var span := sqrt(dx * dx + dz * dz)
		var sin_a := dx / span
		var cos_a := dz / span
		var parts := _structure(spec, span)
		parts.append_array(_approach_contacts(spec, span))
		for part: Dictionary in parts:
			var x: float = (spec.west[0] + spec.east[0]) * 0.5 + part.x * cos_a + part.z * sin_a
			var z: float = (spec.west[1] + spec.east[1]) * 0.5 - part.x * sin_a + part.z * cos_a
			boxes.append({id = "bridge:" + spec.id + ":" + part.id, kind = "bridge", part = part.id, north = -z,
				east = x, down = -part.y, width = part.w, height = part.h, length = part.l,
				heading = -rad_to_deg(atan2(dx, dz))})
	return boxes


static func _draw_bridge(parent: Node3D, spec: Dictionary) -> void:
	var west := Vector3(spec.west[0], 0, spec.west[1])
	var east := Vector3(spec.east[0], 0, spec.east[1])
	var span := west.distance_to(east)
	var width: float = spec.width
	var top: float = spec.deck
	var node := Node3D.new()
	node.name = spec.id
	node.position = (east + west) * 0.5
	node.rotation.y = atan2(east.x - west.x, east.z - west.z)
	parent.add_child(node)
	var batches := {}
	for part: Dictionary in _structure(spec, span):
		_box(batches, part.material, Vector3(part.x, part.y, part.z), Vector3(part.w, part.h, part.l))
	var walk := minf(3.8, width * 0.155)
	for side: int in [-1, 1]:
		var slope := atan2(top - 0.08, APPROACH_LENGTH_M)
		var length := sqrt(APPROACH_LENGTH_M * APPROACH_LENGTH_M + pow(top - 0.08, 2.0))
		var z := side * (span + APPROACH_LENGTH_M) * 0.5
		_box(batches, "Asphalt", Vector3(0, (top + 0.08) * 0.5 - 0.18, z),
			Vector3(width, 0.36, length), side * slope)
		for edge: int in [-1, 1]:
			_box(batches, "Granite", Vector3(edge * (width * 0.5 - walk * 0.5), (top + 0.08) * 0.5 + 0.08, z),
				Vector3(walk, 0.17, length), side * slope)
	if width > 10.0:
		_box(batches, "Stripe", Vector3(0, top + 0.012, 0), Vector3(0.13, 0.012, span - 1.0))
		if width > 20.0:
			for j in floori(span / 8.0):
				for side: int in [-1, 1]:
					_box(batches, "Line", Vector3(side * width * 0.16, top + 0.012, -span * 0.5 + j * 8.0 + 3.0), Vector3(0.12, 0.012, 3.0))
	for key: String in batches:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(COLORS[key])
		material.roughness = 0.83
		if key in ["Granite", "Pier", "Fascia", "Asphalt"]:
			material.albedo_texture = load(CONCRETE)
			material.uv1_triplanar = true
			material.uv1_world_triplanar = true
			material.uv1_scale = Vector3.ONE * 0.41
		var cube := BoxMesh.new()
		cube.size = Vector3.ONE
		cube.material = material
		_instances(node, key, cube, batches[key])


static func _box(batches: Dictionary, key: String, center: Vector3, size: Vector3, pitch := 0.0) -> void:
	if not batches.has(key):
		batches[key] = []
	batches[key].append(Transform3D(Basis(Vector3.RIGHT, pitch) * Basis.from_scale(size), center))


static func _instances(root: Node3D, label: String, mesh: Mesh, placements: Array) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = placements.size()
	for i in placements.size():
		batch.set_instance_transform(i, placements[i])
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = batch
	root.add_child(node)


## Riversides are dotted with trees by the access paths. The core west-bank terraces
## face the water directly and the graded strip occupies the central east bank.
static func tree_sites(lake: Dictionary) -> Array[Dictionary]:
	var sites: Array[Dictionary] = []
	var bank: PackedFloat64Array = lake.bank_ne_m
	var half := bank.size() / 4
	for side: int in [-1, 1]:
		var cursor := -303.0 + 7.0 * side
		for i in half - 1:
			var idx0 := i if side < 0 else 2 * half - 1 - i
			var idx1 := i + 1 if side < 0 else 2 * half - 2 - i
			var x0 := bank[2 * idx0 + 1]
			var x1 := bank[2 * idx1 + 1]
			while cursor < x1:
				var x := cursor
				cursor += 12.8 + 9.0 * (0.5 + 0.5 * sin(x * 5.13))
				if (side > 0 and x > -115 and x < 103) or (side < 0 and x > -126 and x < 112):
					continue
				var z := -lerpf(bank[2 * idx0], bank[2 * idx1], (x - x0) / (x1 - x0)) + side * (6.8 if side < 0 else 4.5)
				var on_crossing := false
				for crossing: Dictionary in CROSSINGS:
					var bridge_x := lerpf(crossing.west[0], crossing.east[0], inverse_lerp(crossing.west[1], crossing.east[1], z))
					if absf(x - bridge_x) < crossing.width * 0.5 + 7.0:
						on_crossing = true
						break
				if not on_crossing and (side > 0 or sin(x * 0.021) > 0.15):
					var height := 4.9 + 2.0 * sin(x * 0.81) + 0.9 * cos(x * 3.4)
					sites.append({north = -z, east = x, height = height, species = sites.size() % 2})
	return sites


static func _draw_trees(root: Node3D, lake: Dictionary) -> void:
	var placements := [[], []]
	for site: Dictionary in tree_sites(lake):
		var basis := Basis(Vector3.UP, fmod(site.east, TAU)) * Basis.from_scale(Vector3.ONE * site.height)
		placements[site.species].append(Transform3D(basis, Vector3(site.east, 0, -site.north)))
	for i in 2:
		var tree := Assets.card_mesh("CommonTree_1" if i == 0 else "CommonTree_3")
		if tree != null:
			# These low-cost silhouettes mark physical obstacles, including on the runway approaches.
			_instances(root, "BankTrees%d" % i, tree, placements[i])
