## LU-23 downloaded foreground clumps. Placement comes only from the pinned grass.json rows.
extends RefCounted

const NearGrass := preload("res://render/near_grass.gd")
const GrassMask := preload("res://render/landscape_upgrade/scenery_grass_mask.gd")
const Frames := preload("res://render/frames.gd")
const Palette := preload("res://scenery/palette.gd")
const PlantLibrary := preload("res://scenery/imported_vegetation.gd")
const GrassMaterial := preload("res://scenery/imported_grass_material.gd")
const GrassQuality := preload("res://render/grass_quality.gd")

const ASSET_IDS: Array[String] = [
	"grass_common_short",
	"grass_common_tall",
	"grass_wispy_tall",
]
const SEED := 610708
# The opt-in enhanced profile retains its original height range.
const MIN_HEIGHT_M := 0.12
const MAX_HEIGHT_M := 0.25
const SHORT_MIN_HEIGHT_M := 0.045
const SHORT_MAX_HEIGHT_M := 0.11
const TALL_MIN_HEIGHT_M := 0.10
const TALL_MAX_HEIGHT_M := 0.22
const TALL_MANAGED_CLEARANCE_M := 1.5
const MAX_SOURCE_TRIANGLES := 50000
const QUALITY_LIMITS := {
	"low": {"grass_common_short": 17, "grass_common_tall": 11, "grass_wispy_tall": 10},
	"balanced": {"grass_common_short": 34, "grass_common_tall": 21, "grass_wispy_tall": 21},
	"high": {"grass_common_short": 67, "grass_common_tall": 42, "grass_wispy_tall": 41},
}
## Same clump counts and nested source rows; fewer expensive wispy silhouettes.
const ENHANCED_QUALITY_LIMITS := {
	"low": {
		"grass_common_short": 25,
		"grass_common_tall": 8,
		"grass_wispy_tall": 5,
	},
	"balanced": {
		"grass_common_short": 50,
		"grass_common_tall": 16,
		"grass_wispy_tall": 10,
	},
	"high": {
		"grass_common_short": 100,
		"grass_common_tall": 30,
		"grass_wispy_tall": 20,
	},
}

static var _rows_cache: Array = []
static var _ranked_row_keys_by_asset: Array[PackedInt64Array] = []
static var _ranked_row_count := -1
static var _ranked_row_seed := -1
static var _ranked_row_asset_signature := ""
static var _build_key := PackedByteArray()
static var _build_plants: Array[Dictionary] = []


## Stable nested quality subsets over the existing, checksum-validated rows.
static func layout(field: Dictionary, quality: String = "high", exclusions: Array = []) -> Array[Dictionary]:
	var rows := _placement_rows()
	var result: Array[Dictionary] = []
	if rows.is_empty() or not field.has("pilot") or not field.has("surfaces"):
		return result
	var triangle_counts: Dictionary = {}
	for asset_id: String in ASSET_IDS:
		var asset := PlantLibrary.get_asset(asset_id)
		triangle_counts[asset_id] = int(asset.get("source_triangles", 0))
	var pilot: Dictionary = field.get("pilot", {})
	var pilot_north := float(pilot.get("north", 0.0))
	var pilot_east := float(pilot.get("east", 0.0))
	var local_exclusions := _nearby_exclusions(pilot_north, pilot_east, exclusions)
	var enhanced := GrassQuality.enhanced()
	var limits: Dictionary = ENHANCED_QUALITY_LIMITS if enhanced else QUALITY_LIMITS
	var quality_limits: Dictionary = limits.get(quality, limits.high)
	var ranked_row_keys := _ranked_row_keys(rows)
	var triangles := 0
	for asset_index: int in range(ASSET_IDS.size()):
		var asset_id: String = ASSET_IDS[asset_index]
		var source_triangles := int(triangle_counts.get(asset_id, 0))
		var keep_count := int(quality_limits.get(asset_id, 0))
		# SC-26: a club that mows its flying ground has no tall tufts there; its hay meadow starts at the edge.
		if asset_index > 0 and field.get("mown", false):
			continue
		if source_triangles <= 0 or keep_count <= 0:
			continue
		var accepted_count := 0
		for ranked_key: int in ranked_row_keys[asset_index]:
			var row_index := ranked_key % rows.size()
			var row: Array = rows[row_index]
			var north := pilot_north + float(row[0]) * 0.001
			var east := pilot_east + float(row[1]) * 0.001
			if not NearGrass.accepts(north, east, field, local_exclusions):
				continue
			var habitat := 0.0
			if not enhanced and asset_index > 0:
				habitat = _tall_habitat(float(row[0]) * 0.001, float(row[1]) * 0.001)
				if habitat <= 0.0 or not _away_from_managed(field, north, east):
					continue
			var yaw_u16 := int(row[2])
			var size_u8 := int(row[3])
			var size := float(size_u8) / 255.0
			var height := lerpf(MIN_HEIGHT_M, MAX_HEIGHT_M, size)
			if not enhanced:
				if asset_index == 0:
					height = lerpf(SHORT_MIN_HEIGHT_M, SHORT_MAX_HEIGHT_M, size)
				else:
					height = lerpf(TALL_MIN_HEIGHT_M, lerpf(0.14, TALL_MAX_HEIGHT_M, habitat), size)
			result.append({
				"asset_id": asset_id,
				"source_triangles": source_triangles,
				"row_index": row_index,
				"rank": _rank_from_key(ranked_key, rows.size()),
				"north": north,
				"east": east,
				"yaw_u16": yaw_u16,
				"yaw_rad": float(yaw_u16) * TAU / 65536.0,
				"size_u8": size_u8,
				"height_m": height,
				"seed": SEED + row_index,
			})
			triangles += source_triangles
			accepted_count += 1
			if accepted_count >= keep_count:
				break
	if triangles > MAX_SOURCE_TRIANGLES:
		push_error("Downloaded near grass exceeds its %d source-triangle budget (%d)" % [MAX_SOURCE_TRIANGLES, triangles])
		return []
	return result


## A smooth, pilot-relative field keeps taller shapes in a few quiet patches.
static func _tall_habitat(north_offset: float, east_offset: float) -> float:
	var pattern := cos(north_offset * 0.31 + east_offset * 0.12 + 0.4) \
		+ cos(east_offset * 0.29 - north_offset * 0.11 - 0.7) \
		+ 0.25 * sin(north_offset * 0.19 - east_offset * 0.35)
	return smoothstep(0.55, 1.3, pattern)


## Keep the full normal exclusion predicate and add a wider edge for tall families.
static func _away_from_managed(field: Dictionary, north: float, east: float) -> bool:
	for surface: Dictionary in field.surfaces:
		if str(surface.get("type", "")) == "rough":
			continue
		if not _outside_tall_margin(north, east, float(surface.center_north), float(surface.center_east),
				float(surface.width_north_south) * 0.5, float(surface.length_east_west) * 0.5):
			return false
	for cue: Dictionary in field.get("flight_cues", []):
		if str(cue.get("type", "")) == "pilot_station" \
				and not _outside_tall_margin(north, east, float(cue.north), float(cue.east),
					float(cue.depth) * 0.5, float(cue.width) * 0.5):
			return false
	return true


static func _outside_tall_margin(north: float, east: float, center_north: float, center_east: float,
		half_north: float, half_east: float) -> bool:
	var dn := maxf(absf(north - center_north) - half_north, 0.0)
	var de := maxf(absf(east - center_east) - half_east, 0.0)
	return dn * dn + de * de >= TALL_MANAGED_CLEARANCE_M * TALL_MANAGED_CLEARANCE_M


## Per-asset order depends only on the validated row indices and the fixed seed/species list.
## The composite key sorts by rank then row index, matching the former candidate sort exactly.
## Field acceptance stays live in layout(), so translated fields and new masks cannot stale this cache.
static func _ranked_row_keys(rows: Array) -> Array[PackedInt64Array]:
	var asset_signature := str(ASSET_IDS)
	if _ranked_row_count == rows.size() and _ranked_row_seed == SEED \
		and _ranked_row_asset_signature == asset_signature \
		and _ranked_row_keys_by_asset.size() == ASSET_IDS.size():
		return _ranked_row_keys_by_asset
	var ranked: Array = []
	for _asset_id: String in ASSET_IDS:
		ranked.append([])
	for row_index: int in range(rows.size()):
		var asset_index := mini(int(Palette.hash01(SEED, row_index, 101) * float(ASSET_IDS.size())), ASSET_IDS.size() - 1)
		var rank := int(Palette.hash01(SEED, row_index, 202) * 65536.0)
		(ranked[asset_index] as Array).append(rank * rows.size() + row_index)
	var packed_ranked: Array[PackedInt64Array] = []
	for asset_keys_value: Variant in ranked:
		var asset_keys: Array = asset_keys_value
		asset_keys.sort()
		packed_ranked.append(PackedInt64Array(asset_keys))
	_ranked_row_count = rows.size()
	_ranked_row_seed = SEED
	_ranked_row_asset_signature = asset_signature
	_ranked_row_keys_by_asset = packed_ranked
	return _ranked_row_keys_by_asset


static func _rank_from_key(ranked_key: int, row_count: int) -> int:
	@warning_ignore("integer_division")
	return ranked_key / row_count


## Validated placement rows stay inside the pilot's 30 m square. Remove only
## masks whose expanded bounds cannot contain any candidate, keeping edge equality.
## The per-point polygon/clearance predicate and original selection order stay intact.
static func _nearby_exclusions(pilot_north: float, pilot_east: float, exclusions: Array) -> Array:
	var result: Array = []
	for value: Variant in exclusions:
		if not value is Dictionary:
			continue
		var footprint: Dictionary = value
		var min_n := float(footprint.get("north_min", INF)) - GrassMask.CLEARANCE_M
		var max_n := float(footprint.get("north_max", -INF)) + GrassMask.CLEARANCE_M
		var min_e := float(footprint.get("east_min", INF)) - GrassMask.CLEARANCE_M
		var max_e := float(footprint.get("east_max", -INF)) + GrassMask.CLEARANCE_M
		if pilot_north + NearGrass.RADIUS_M < min_n or pilot_north - NearGrass.RADIUS_M > max_n \
			or pilot_east + NearGrass.RADIUS_M < min_e or pilot_east - NearGrass.RADIUS_M > max_e:
			continue
		result.append(footprint)
	return result


## Merge normalized building/gravel footprints, every scenery path, and a normalized lake bank polygon.
static func exclusions_for(scenery: Dictionary = {}, lake: Dictionary = {}) -> Array[Dictionary]:
	var result := GrassMask.footprints(scenery)
	var groups_value: Variant = scenery.get("groups", [])
	if groups_value is Array:
		for group_value: Variant in groups_value:
			if not group_value is Dictionary:
				continue
			var group: Dictionary = group_value
			if str(group.get("type", "")) != "track" or str(group.get("surface", "")) == "gravel":
				continue
			var path_points := _points(group.get("points", []))
			if path_points.size() < 2:
				continue
			var half_width := maxf(float(group.get("width", 0.0)) * 0.5, 0.0)
			for polygon: PackedVector2Array in Geometry2D.offset_polyline(
				path_points, half_width, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
				var footprint := GrassMask._record(str(group.get("id", "path")), "path", polygon)
				if not footprint.is_empty():
					result.append(footprint)
	var bank: Variant = lake.get("bank_ne_m", PackedFloat64Array())
	if bank is PackedFloat64Array and bank.size() >= 6 and bank.size() % 2 == 0:
		var bank_points := PackedVector2Array()
		for index: int in range(0, bank.size(), 2):
			bank_points.append(Vector2(bank[index], bank[index + 1]))
		var bank_footprint := GrassMask._record("lake:%s" % str(lake.get("id", "")), "lake_bank", bank_points)
		if not bank_footprint.is_empty():
			result.append(bank_footprint)
	return result


## Retain one accepted layout (at most 150 clumps) across Home, flight and return.
## The source rows and species are pinned. Scene metadata gets private, writable copies.
static func _plants_for_build(field: Dictionary, quality: String, exclusions: Array) -> Array[Dictionary]:
	if not field.has("pilot") or not field.has("surfaces"):
		return []
	var triangles := PackedInt32Array()
	for id: String in ASSET_IDS:
		var count := int(PlantLibrary.get_asset(id).get("source_triangles", 0))
		if count <= 0:
			return layout(field, quality, exclusions)
		triangles.append(count)
	var key := var_to_bytes([field.pilot, field.surfaces, field.get("flight_cues", []), field.get("mown", false),
		quality, GrassQuality.enhanced(), exclusions, triangles])
	if key.is_empty() or key.size() > 256 * 1024:
		return layout(field, quality, exclusions)
	if key == _build_key:
		return _build_plants
	var plants := layout(field, quality, exclusions)
	if not plants.is_empty():
		for plant: Dictionary in plants:
			plant.make_read_only()
		plants.make_read_only()
		_build_plants = plants
		_build_key = key
	return plants


## Build one source-material MultiMesh batch per downloaded grass asset; there are no authored plant meshes here.
static func build(field: Dictionary, quality: String = "high", exclusions: Array = []) -> Node3D:
	var plants := _plants_for_build(field, quality, exclusions)
	var batches: Dictionary = {}
	var cpu_placements: Array[Dictionary] = []
	var group_stats: Dictionary = {}
	var triangles := 0
	for plant: Dictionary in plants:
		var asset_id := str(plant.get("asset_id", ""))
		var source_triangles := int(plant.get("source_triangles", 0))
		var origin := Frames.ned_to_render([float(plant.north), float(plant.east), 0.0])
		var placement := Transform3D(Basis(Vector3.UP, float(plant.yaw_rad)), origin)
		placement = PlantLibrary.fit_to_height(asset_id, float(plant.height_m), placement)
		var queued_id := PlantLibrary.queue(batches, asset_id, placement, int(plant.seed))
		if queued_id.is_empty():
			continue
		var batch_records: Array = batches[queued_id]
		var queued_record: Dictionary = batch_records[batch_records.size() - 1]
		var committed := plant.duplicate(true)
		committed["asset_id"] = queued_id
		committed["transform"] = queued_record.get("transform", placement)
		cpu_placements.append(committed)
		triangles += source_triangles
		var group_record: Dictionary = group_stats.get(queued_id, {"plants": 0, "triangles": 0})
		group_record["plants"] = int(group_record.plants) + 1
		group_record["triangles"] = int(group_record.triangles) + source_triangles
		group_stats[queued_id] = group_record

	var root := PlantLibrary.build(batches, false)
	if GrassQuality.enhanced() and root.get_child_count() > 0:
		GrassMaterial.apply(root)
	root.name = "NearGrass"
	for child: Node in root.get_children():
		if child is MultiMeshInstance3D:
			(child as MultiMeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.set_meta("imported", true)
	root.set_meta("clumps", cpu_placements.size())
	root.set_meta("placements", cpu_placements)
	root.set_meta("cpu_placements", cpu_placements)
	root.set_meta("source_triangles", triangles)
	root.set_meta("triangles", triangles)
	root.set_meta("triangle_budget", MAX_SOURCE_TRIANGLES)
	root.set_meta("batches", batches.size())
	root.set_meta("asset_batches", batches.size())
	root.set_meta("groups", group_stats)
	root.set_meta("quality", quality)
	root.set_meta("source_assets", batches.keys())
	return root


static func _placement_rows() -> Array:
	if not _rows_cache.is_empty():
		return _rows_cache.duplicate(false)
	var file := FileAccess.open(NearGrass.DATA_PATH, FileAccess.READ)
	if file == null:
		push_warning("Downloaded near grass placement data is missing; foreground grass is empty")
		return []
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	_rows_cache = NearGrass.validated_rows(parsed)
	if _rows_cache.is_empty():
		push_warning("Downloaded near grass placement data failed validation; foreground grass is empty")
	return _rows_cache.duplicate(false)


static func _points(value: Variant) -> PackedVector2Array:
	if value is PackedVector2Array:
		return value
	var result := PackedVector2Array()
	if not value is Array:
		return result
	for item: Variant in value:
		if item is Vector2:
			result.append(item)
		elif item is Array and item.size() == 2 \
			and (item[0] is int or item[0] is float) and (item[1] is int or item[1] is float):
			result.append(Vector2(float(item[0]), float(item[1])))
	return result
