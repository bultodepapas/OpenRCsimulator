## RCV-52: weeds, clover, wildflowers and loose stones that grow around the RC circuit. Render only:
## every plant stands on the sampled physical terrain, and none has a collider or touches the simulation.
## The Runway meadow setting and the Scene detail tier control it, as they do the plants beside the runway.
extends RefCounted

const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const PlantLibrary := preload("res://scenery/imported_vegetation.gd")
const Meadow := preload("res://scenery/runway_meadow.gd")
const SceneDetail := preload("res://render/scene_detail.gd")
const Palette := preload("res://scenery/palette.gd")

const SEED := 520917
const CELL_M := 0.38
const BATCH_CELL_M := 13.0
const PLANT_RANGE_M := 75.0
const STONE_RANGE_M := 38.0
const MAX_TRIANGLES := 230000
## Grass cards per tuft. One card alone reads as a cut-out.
const TUFT := Vector2i(2, 5)
const TUFT_RADIUS_M := 0.15
const QUALITY_FRACTION := {"low": 0.3, "balanced": 0.62, "high": 1.0}
## The wheels may sweep this far from the lane centre without meeting tall plants.
const CLEAR_HALF_WIDTH_M := 1.75
## Costly accents (380-760 source triangles) per build at high quality. The rest become grass cards.
const ACCENT_CAPS := {"clover_1": 60, "polyhaven_flower_empodium_a": 50, "flower_3_group": 16, "fern_1": 24}
const HEIGHTS := {
	"grass_lolipop_small": Vector2(0.07, 0.22),
	"grass_lolipop_tall": Vector2(0.18, 0.50),
	"clover_1": Vector2(0.05, 0.10),
	"polyhaven_flower_empodium_a": Vector2(0.10, 0.22),
	"flower_3_group": Vector2(0.15, 0.27),
	"fern_1": Vector2(0.10, 0.20),
}

static var _cache_key := PackedByteArray()
static var _cache: Dictionary = {}


## Adds the plant and stone batches below `root`. `road` is the view's accepted terrain sampler.
static func add(root: Node3D, track: Dictionary, road: Callable, context: String = "") -> void:
	if not Track.sculpted(track) or not Track.is_eight(track) or Meadow.preference() == "off":
		return
	var quality := str(SceneDetail.profile().scenery_quality)
	var plan := layout(track, road, quality, context)
	var plants := Node3D.new()
	plants.name = "TrackVegetation"
	plants.add_to_group(Meadow.GROUP, true)
	root.add_child(plants)
	var cells := {}
	for plant: Dictionary in plan.plants:
		var cell := "_%d_%d" % [floori(plant.north / BATCH_CELL_M), floori(plant.east / BATCH_CELL_M)]
		if not str(plant.asset_id).begins_with("grass_lolipop_"): cell = ""
		if not cells.has(cell): cells[cell] = {}
		# Lean halfway toward the slope: stems grow up, but their base follows the bank.
		var up: Vector3 = (Vector3.UP + plant.normal * 0.8).normalized()
		var side: Vector3 = up.cross(Vector3.FORWARD).normalized()
		var stance := Basis(side, up, side.cross(up)) * Basis(Vector3.UP, float(plant.yaw))
		var placement := Transform3D(stance, Vector3(plant.east, plant.up - 0.006, -plant.north))
		PlantLibrary.queue(cells[cell], plant.asset_id,
			PlantLibrary.fit_to_height(plant.asset_id, plant.height, placement), plant.seed, "", plant.tint)
	for cell: String in cells:
		var built := PlantLibrary.build(cells[cell], true)
		for child: Node in built.get_children():
			var batch := child as MultiMeshInstance3D
			if batch == null: continue
			built.remove_child(batch)
			batch.name = str(batch.name) + cell
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			batch.visibility_range_end = PLANT_RANGE_M
			batch.visibility_range_end_margin = 6.0
			Meadow._enable_instance_tint(batch)
			plants.add_child(batch)
		built.free()
	plants.set_meta("plants", plan.plants.size())
	plants.set_meta("source_triangles", plan.triangles)
	_add_stones(plants, plan.stones)
	_add_blooms(plants, plan.blooms)


## Deterministic {plants, stones, blooms, triangles}. The latest result is kept because Home and a flight build the same circuit.
static func layout(track: Dictionary, road: Callable, quality: String, context: String = "") -> Dictionary:
	var key := var_to_bytes([Track.identity(track), quality, context])
	if not context.is_empty() and key == _cache_key: return _cache
	var result := _compute(track, road, float(QUALITY_FRACTION.get(quality, 1.0)))
	if not context.is_empty():
		_cache_key = key
		_cache = result
	return result


static func _compute(track: Dictionary, road: Callable, fraction: float) -> Dictionary:
	var plants: Array[Dictionary] = []
	var stones: Array[Dictionary] = []
	var blooms: Array[Dictionary] = []
	var costs := {}
	for id: String in HEIGHTS:
		costs[id] = int(PlantLibrary.get_asset(id).get("source_triangles", 0))
	var remaining := {}
	for id: String in ACCENT_CAPS:
		remaining[id] = ceili(ACCENT_CAPS[id] * fraction)
	var props := _props(track)
	var triangles := 0
	var bounds := Track.bounds_ne(track)
	var row := 0
	var north := bounds[0] - 1.0
	while north < bounds[1] + 1.5:
		var column := 0
		var east := bounds[2] - 1.5
		while east < bounds[3] + 1.5:
			var id := row * 1009 + column
			var n := north + (Palette.hash01(SEED, id, 1) - 0.5) * CELL_M * 1.25
			var e := east + (Palette.hash01(SEED, id, 2) - 0.5) * CELL_M * 1.25
			column += 1
			east += CELL_M
			var site := _site(track, road, props, n, e)
			if site.is_empty(): continue
			var draw := Palette.hash01(SEED, id, 3)
			# Independent of the plants, so a lower tier keeps a subset of the same stones.
			if draw > 1.0 - site.stones * fraction:
				stones.append({north = n, east = e, up = site.up, normal = site.normal, seed = id,
					size = lerpf(0.012, 0.05, pow(Palette.hash01(SEED, id, 9), 3.0))})
			if site.density > 0.0 and Palette.hash01(SEED, id, 17) < 0.36 * site.bloom * fraction:
				for flower in 1 + int(Palette.hash01(SEED, id, 18) * 4.0):
					var dn := (Palette.hash01(SEED + flower, id, 19) - 0.5) * 0.34
					var de := (Palette.hash01(SEED + flower, id, 20) - 0.5) * 0.34
					var rise: float = (site.normal.z * dn - site.normal.x * de) / maxf(site.normal.y, 0.3)
					blooms.append({north = n + dn, east = e + de, up = site.up + rise, seed = id * 8 + flower, kind = site.kind})
			if draw >= site.density * fraction: continue
			var asset := _species(site, Palette.hash01(SEED, id, 4))
			if remaining.has(asset):
				if remaining[asset] <= 0: asset = "grass_lolipop_small"
				else: remaining[asset] -= 1
			var span: Vector2 = HEIGHTS[asset]
			var size: float = pow(Palette.hash01(SEED, id, 5), 1.5) * site.vigour
			var dry := clampf(site.dry + (Palette.hash01(SEED, id, 6) - 0.5) * 0.5, 0.0, 1.0)
			var cards := 1
			if asset.begins_with("grass_"):
				cards = TUFT.x + int(Palette.hash01(SEED, id, 8) * float(TUFT.y - TUFT.x + 1))
			for card in cards:
				# Outer blades are shorter and follow the plane of the bank.
				var angle := TAU * Palette.hash01(SEED + card, id, 15)
				var reach := 0.0 if card == 0 else TUFT_RADIUS_M * lerpf(0.35, 1.0, Palette.hash01(SEED + card, id, 16))
				var dn := reach * sin(angle)
				var de := reach * cos(angle)
				var rise: float = (site.normal.z * dn - site.normal.x * de) / maxf(site.normal.y, 0.3)
				plants.append({asset_id = asset, north = n + dn, east = e + de, up = site.up + rise, normal = site.normal,
					height = lerpf(span.x, span.y, clampf(size, 0.0, 1.0)) * lerpf(1.0, 0.62, reach / TUFT_RADIUS_M),
					yaw = TAU * Palette.hash01(SEED + card, id, 7), seed = SEED + id * 8 + card,
					tint = Color(0.84, 0.92, 0.78).lerp(Color(1.12, 1.0, 0.70), dry)})
			triangles += costs[asset] * cards
			if triangles >= MAX_TRIANGLES:
				push_warning("Track vegetation reached its triangle budget")
				return {plants = plants, stones = stones, blooms = blooms, triangles = triangles}
		row += 1
		north += CELL_M
	return {plants = plants, stones = stones, blooms = blooms, triangles = triangles}


## Growing conditions at one point, or {} on the driven line and other places kept clear.
static func _site(track: Dictionary, road: Callable, props: Array[Vector3], n: float, e: float) -> Dictionary:
	var lane := lane_distance(track, n, e)
	if lane < rc_clear(track): return _verge_stones(road, n, e, lane)
	var sample: Dictionary = road.call(n, e)
	var coverage := float(sample.get("track_coverage", sample.get("coverage", 0.0)))
	var ned: Variant = sample.normal_ned
	var normal := Vector3(float(ned[1]), -float(ned[2]), -float(ned[0])).normalized()
	var up := float(sample.height_m)
	var near_prop := 0.0
	for prop: Vector3 in props:
		var away := Vector2(n - prop.x, e - prop.y).length() - prop.z
		if away < -0.06: return {}
		near_prop = maxf(near_prop, 1.0 - smoothstep(0.05, 0.42, away))
	# The slalom through the east infield and the parked start stay open.
	if _trail_distance(track, n, e) < 0.62: return {}
	for spawn: Dictionary in track.spawns:
		if Vector2(n - spawn.north_m, e - spawn.east_m).length() < 0.9: return {}
	var patch := _noise(n * 0.55 + 3.0, e * 0.55 - 9.0)
	var broad := _noise(n * 0.19 - 40.0, e * 0.19 + 12.0)
	var raised := smoothstep(0.03, 0.22, up)
	var verge := smoothstep(0.015, 0.12, coverage) * (1.0 - smoothstep(0.42, 0.70, coverage))
	var outside := _outside_distance(track, n, e)
	var fade := 1.0 - smoothstep(-2.2, 1.6, outside)
	var colony := smoothstep(0.38, 0.72, patch)
	var density := (0.10 + 0.42 * colony) * fade
	density = maxf(density, raised * (0.22 + 0.72 * colony))
	density = maxf(density, verge * (0.18 + 0.82 * smoothstep(0.30, 0.62, patch)))
	density = maxf(density, near_prop * 0.9)
	density *= 1.0 - smoothstep(0.45, 0.72, coverage)
	return {up = up, normal = normal, density = density, stones = 0.14 * verge,
		vigour = clampf(0.20 + 0.75 * colony * (1.0 - verge * 0.75) + 0.5 * near_prop + 0.2 * raised, 0.0, 1.0),
		dry = clampf(0.15 + 0.55 * verge + 0.5 * (broad - 0.4), 0.0, 1.0),
		kind = _noise(n * 0.31 + 90.0, e * 0.31 - 15.0),
		bloom = smoothstep(0.42, 0.62, broad) * (1.0 - verge * 0.6), verge = verge, raised = raised}


static func rc_clear(track: Dictionary) -> float:
	return maxf(CLEAR_HALF_WIDTH_M, float(track.lane_width_m) * 0.5 + 0.15)


## Kicked-up stones collect at both sides of the driven line, where tyres no longer sweep them.
static func _verge_stones(road: Callable, n: float, e: float, lane: float) -> Dictionary:
	if lane < 1.15: return {}
	var sample: Dictionary = road.call(n, e)
	var ned: Variant = sample.normal_ned
	return {up = float(sample.height_m), normal = Vector3(float(ned[1]), -float(ned[2]), -float(ned[0])).normalized(),
		density = 0.0, stones = 0.42 * smoothstep(1.15, 1.6, lane)}


static func _species(site: Dictionary, draw: float) -> String:
	if draw < 0.075 * site.bloom: return "polyhaven_flower_empodium_a"
	if draw < 0.10 * site.bloom: return "flower_3_group"
	if draw > 0.985 and site.verge < 0.5: return "fern_1"
	if draw > 0.95: return "clover_1"
	if draw > 0.30 + 0.5 * site.vigour: return "grass_lolipop_small"
	return "grass_lolipop_tall"


## Absolute distance (m) to the nearest lane centreline, including the crossing and the access lane.
static func lane_distance(track: Dictionary, north: float, east: float) -> float:
	var n := absf(north - float(track.center_north_m))
	var e := absf(east - float(track.center_east_m))
	var length := float(track.half_straight_m)
	var radius := float(track.radius_m)
	var sine := radius / length
	var cosine := sqrt(1.0 - sine * sine)
	var distance: float
	if e * cosine + n * sine < length * cosine:
		distance = absf(n * cosine - e * sine)
	else:
		distance = absf(Vector2(n, e - length).length() - radius)
	var access: Dictionary = track.access
	if north < float(access.north_max_m) and north > float(access.north_min_m) - 0.6:
		distance = minf(distance, maxf(0.0, absf(east - float(access.east_m)) - float(access.width_m) * 0.5 + 1.6))
	return distance


## Signed distance (m) beyond the outer edge of the relief; negative inside the circuit's footprint.
static func _outside_distance(track: Dictionary, north: float, east: float) -> float:
	var length := float(track.half_straight_m)
	var e := maxf(0.0, absf(east - float(track.center_east_m)) - length)
	return Vector2(north - float(track.center_north_m), e).length() - float(track.radius_m) \
		- float(track.lane_width_m) * 0.5 - float(track.berm_back_m)


## Same worn S-shaped slalom as the view's dirt mesh.
static func _trail_distance(track: Dictionary, north: float, east: float) -> float:
	if track.get("infield_line") != "grass_slalom": return INF
	var n := north - float(track.center_north_m)
	if absf(n) >= float(track.radius_m): return INF
	var phase := (n + 1.1) * 0.55
	var centre := float(track.center_east_m) + float(track.half_straight_m) - 0.10 + 2.2 * sin(phase)
	var slope := 1.21 * cos(phase)
	return absf(east - centre) / sqrt(1.0 + slope * slope)


## Footings as (north, east, radius): grass is never trimmed right beside them.
static func _props(track: Dictionary) -> Array[Vector3]:
	var props: Array[Vector3] = []
	for item: Dictionary in Track.dressing(track):
		if item.part in ["bridge_deck", "bridge_curb"] or str(item.id).ends_with("quarry_roof"): continue
		var half := 0.5 * minf(item.width, item.length)
		var run := 0.5 * maxf(item.width, item.length) - half
		var steps := maxi(1, ceili(run / maxf(half, 0.12)))
		for i in range(-steps, steps + 1):
			var offset := run * float(i) / steps
			props.append(Vector3(item.north + (offset if item.length > item.width else 0.0),
				item.east + (0.0 if item.length > item.width else offset), half))
	return props


static func _noise(x: float, y: float) -> float:
	var ix := floori(x)
	var iy := floori(y)
	var u := smoothstep(0.0, 1.0, x - ix)
	var v := smoothstep(0.0, 1.0, y - iy)
	return lerpf(lerpf(Palette.hash01(ix, iy, 71), Palette.hash01(ix + 1, iy, 71), u),
		lerpf(Palette.hash01(ix, iy + 1, 71), Palette.hash01(ix + 1, iy + 1, 71), u), v)


static func _add_stones(root: Node3D, stones: Array) -> void:
	if stones.is_empty(): return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _stone_mesh()
	multimesh.instance_count = stones.size()
	for i in stones.size():
		var stone: Dictionary = stones[i]
		var turn := Basis.from_euler(Vector3(Palette.hash01(SEED, stone.seed, 11) * TAU,
			Palette.hash01(SEED, stone.seed, 12) * TAU, 0.0))
		var size := float(stone.size)
		var flat := Basis.from_scale(Vector3(size, size * 0.62, size * lerpf(0.7, 1.0, Palette.hash01(SEED, stone.seed, 13))))
		multimesh.set_instance_transform(i, Transform3D(flat * turn,
			Vector3(stone.east, stone.up + size * 0.16, -stone.north)))
		var shade := lerpf(0.75, 1.15, Palette.hash01(SEED, stone.seed, 14))
		multimesh.set_instance_color(i, Color(0.47, 0.40, 0.32) * shade)
	var batch := MultiMeshInstance3D.new()
	batch.name = "TrackStones"
	batch.multimesh = multimesh
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.95
	batch.material_override = material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.visibility_range_end = STONE_RANGE_M
	batch.visibility_range_end_margin = 3.0
	root.add_child(batch)


## Daisies, buttercups and a few mauve heads, each patch mostly of one kind. 16 triangles a flower.
static func _add_blooms(root: Node3D, blooms: Array) -> void:
	if blooms.is_empty(): return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _bloom_mesh()
	multimesh.instance_count = blooms.size()
	for i in blooms.size():
		var bloom: Dictionary = blooms[i]
		var id: int = bloom.seed
		var height := lerpf(0.055, 0.135, Palette.hash01(SEED, id, 31))
		var width := height * lerpf(0.75, 1.15, Palette.hash01(SEED, id, 32))
		var lean := Vector3(Palette.hash01(SEED, id, 33) - 0.5, 2.2, Palette.hash01(SEED, id, 34) - 0.5).normalized()
		var side := lean.cross(Vector3.FORWARD).normalized()
		var stance := Basis(side * width, lean * height, side.cross(lean) * width) * Basis(Vector3.UP, TAU * Palette.hash01(SEED, id, 35))
		multimesh.set_instance_transform(i, Transform3D(stance, Vector3(bloom.east, bloom.up, -bloom.north)))
		var pick: float = bloom.kind + (Palette.hash01(SEED, id, 36) - 0.5) * 0.24
		var petals := Color(0.93, 0.92, 0.86)
		if pick > 0.52: petals = Color(0.93, 0.74, 0.12)
		elif pick < 0.30: petals = Color(0.62, 0.44, 0.70)
		multimesh.set_instance_color(i, petals * lerpf(0.86, 1.0, Palette.hash01(SEED, id, 37)))
	var batch := MultiMeshInstance3D.new()
	batch.name = "TrackBlooms"
	batch.multimesh = multimesh
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	batch.material_override = material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.visibility_range_end = STONE_RANGE_M
	batch.visibility_range_end_margin = 3.0
	root.add_child(batch)


## One unit-high flower: two crossed stem blades, seven petals and a darker eye.
static func _bloom_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	tool.set_color(Color(0.36, 0.50, 0.20))
	for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		tool.add_vertex(axis * -0.02)
		tool.add_vertex(axis * 0.02)
		tool.add_vertex(Vector3.UP * 0.97)
	const PETALS := 7
	for i in PETALS:
		var turn := TAU * i / PETALS
		var a := Vector3(cos(turn - 0.36), 0.0, sin(turn - 0.36)) * 0.19
		var b := Vector3(cos(turn + 0.36), 0.0, sin(turn + 0.36)) * 0.19
		tool.set_color(Color.WHITE)
		tool.add_vertex(Vector3(0.0, 0.95, 0.0))
		tool.add_vertex(a + Vector3.UP * 1.02)
		tool.add_vertex(b + Vector3.UP * 1.02)
		tool.set_color(Color(0.86, 0.60, 0.16))
		tool.add_vertex(Vector3(0.0, 1.03, 0.0))
		tool.add_vertex(a * 0.34 + Vector3.UP * 1.005)
		tool.add_vertex(b * 0.34 + Vector3.UP * 1.005)
	return tool.commit()


## One lumpy 20-face stone of unit radius with flat facets.
static func _stone_mesh() -> ArrayMesh:
	var golden := (1.0 + sqrt(5.0)) * 0.5
	var corners: Array[Vector3] = []
	for pair: Vector2 in [Vector2(-1, golden), Vector2(1, golden), Vector2(-1, -golden), Vector2(1, -golden)]:
		corners.append(Vector3(pair.x, pair.y, 0.0))
	for pair: Vector2 in [Vector2(-1, golden), Vector2(1, golden), Vector2(-1, -golden), Vector2(1, -golden)]:
		corners.append(Vector3(0.0, pair.x, pair.y))
	for pair: Vector2 in [Vector2(-1, golden), Vector2(1, golden), Vector2(-1, -golden), Vector2(1, -golden)]:
		corners.append(Vector3(pair.y, 0.0, pair.x))
	for i in corners.size():
		corners[i] = corners[i].normalized() * lerpf(0.74, 1.12, Palette.hash01(SEED, i, 21))
	var faces := PackedInt32Array([0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2,
		10, 7, 6, 7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, faces.size(), 3):
		var a := corners[faces[i]]
		var b := corners[faces[i + 1]]
		var c := corners[faces[i + 2]]
		var outward := (b - a).cross(c - a).normalized()
		if outward.dot(a + b + c) < 0.0:
			var swap := b
			b = c
			c = swap
			outward = -outward
		tool.set_normal(outward)
		# Godot front faces wind clockwise.
		for corner: Vector3 in [a, c, b]:
			tool.add_vertex(corner)
	return tool.commit()
