## Physics bridge to the same validated field surfaces and terrain used by the aircraft.
## All coordinates and values stay float64; rendering converts only at its boundary.
extends RefCounted

const FieldLoader := preload("res://data/field_loader.gd")
const GroundSurfaces := preload("res://physics/ground_surfaces.gd")
const GroundTerrain := preload("res://physics/ground_terrain.gd")
const GroundContact := preload("res://physics/ground_contact.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const LakeSurface := preload("res://physics/lake_surface.gd")
const VehicleDynamics := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const SceneryWalls := preload("res://physics/ground_vehicle/scenery_walls.gd")
const WetPhysics := preload("res://physics/ground_vehicle/vehicle_environment.gd")
const M := preload("res://physics/math3d.gd")

const FORMAT := "openrc-airfield-course"
const VERSION := 1
const DEFAULT_SURFACE_TABLE_PATH := "res://data/ground/surface_friction.json"
const DRY_PAVEMENT_MU := 0.85
const RUNWAY_END_MARGIN_M := 2.0
const BOUNDS_KEYS := ["north_min_m", "north_max_m", "east_min_m", "east_max_m"]
static var _has_cached_surface_table := false
static var _cached_surface_table := PackedFloat64Array()
static var _cached_lake_bank := PackedFloat64Array()
static var _cached_lake_bank_bounds := PackedFloat64Array()


## Bridge a FieldLoader result to the ground-vehicle course contract.
## `surface_table_result` is GroundSurfaces.load_table() output; an empty value loads its default table.
## CR-AUD-14: `collision_world` (scenery/collision_world.gd, as the aircraft install it) adds the field's shared
## scenery as car wall boxes (SceneryWalls); {} keeps the course walls only. Its identity enters the course identity.
static func build(field_result: Dictionary, surface_table_result: Dictionary = {}, lake: Dictionary = {},
		collision_world: Dictionary = {}) -> Dictionary:
	var errors := PackedStringArray()
	if not bool(field_result.get("ok", false)):
		return _failure(_errors_from(field_result, "validated airfield did not load"))
	var field_value: Variant = field_result.get("field")
	if typeof(field_value) != TYPE_DICTIONARY or not _field_is_valid(field_value):
		return _failure(PackedStringArray(["airfield result must contain a normalized field with a declared runway"]))
	var field: Dictionary = field_value.duplicate(true)

	var table_result := surface_table_result
	if table_result.is_empty():
		table_result = GroundSurfaces.load_table()
	if not bool(table_result.get("ok", false)):
		return _failure(_errors_from(table_result, "airfield surface table did not load"))
	var table_value: Variant = table_result.get("table")
	if typeof(table_value) != TYPE_DICTIONARY or not _surface_table_is_valid(table_value):
		return _failure(PackedStringArray(["airfield surface table is malformed"]))
	var table: Dictionary = table_value.duplicate(true)

	var lake_copy: Dictionary = lake.duplicate(true)
	if not lake_copy.is_empty():
		if not LakeSurface.is_valid_definition(lake_copy):
			return _failure(PackedStringArray(["airfield lake definition is malformed or unnormalized"]))
		var lake_identity := LakeLoader.identity(lake_copy)
		if lake_copy.has("identity") and str(lake_copy.identity) != lake_identity:
			return _failure(PackedStringArray(["airfield lake identity does not match its normalized terrain definition"]))
		lake_copy["identity"] = lake_identity

	var field_surfaces := GroundSurfaces.build(table, field)
	if not bool(field_surfaces.get("ok", false)):
		return _failure(_errors_from(field_surfaces, "field surfaces could not be mapped"))
	var rects_value: Variant = field_surfaces.get("rects")
	if typeof(rects_value) != TYPE_PACKED_FLOAT64_ARRAY or not GroundTerrain.is_valid_surface_table(rects_value):
		return _failure(PackedStringArray(["field surface lookup table is malformed"]))
	var rects: PackedFloat64Array = rects_value.duplicate()
	var rows := _surface_rows(field, table)
	if rows.size() * GroundTerrain.SURFACE_STRIDE != rects.size():
		return _failure(PackedStringArray(["field surface lookup metadata does not match the ground table"]))

	var runway: Dictionary = _runway(field)
	if runway.is_empty():
		return _failure(PackedStringArray(["selected airfield runway is missing"]))
	var runway_length := float(runway.length_east_west)
	var runway_width := float(runway.width_north_south)
	var is_east_west := runway_length >= runway_width
	var heading := PI * 0.5 if is_east_west else 0.0
	var north := float(runway.center_north)
	var east := float(runway.center_east)
	var end_offset := (runway_length if is_east_west else runway_width) * 0.5 - RUNWAY_END_MARGIN_M
	if end_offset <= 0.0:
		return _failure(PackedStringArray(["runway must exceed a 2 m end safety margin"]))
	var end_north := north if is_east_west else north + end_offset
	var end_east := east + end_offset if is_east_west else east
	var end_heading := heading + PI
	var bounds := _field_bounds(field)
	var course := {
		"format": FORMAT,
		"version": VERSION,
		"id": "airfield-%s" % str(field.id),
		"name": "Existing Airfield",
		"description": "Ground vehicle road sampled from the validated aircraft airfield terrain and surface table.",
		"sampler": FORMAT,
		"field": field,
		"field_id": str(field.id),
		"runway_id": str(runway.id),
		"bounds": bounds,
		"north_min_m": bounds.north_min_m,
		"north_max_m": bounds.north_max_m,
		"east_min_m": bounds.east_min_m,
		"east_max_m": bounds.east_max_m,
		"surface_rects": rects,
		"surface_rows": rows,
		"surface_table": table,
		"lake": lake_copy,
		"wet_bounds": _wet_bounds(lake_copy),
		"spawns": [
			{"id": "start", "north_m": north, "east_m": east, "heading_rad": heading,
				"vehicle_up_m": 0.5},
			{"id": "runway_end", "north_m": end_north, "east_m": end_east, "heading_rad": end_heading,
				"vehicle_up_m": 0.5},
		],
		"checkpoints": [],
	}
	for spawn: Dictionary in course.spawns:
		var sample_result := sample(course, float(spawn.north_m), float(spawn.east_m))
		if not is_finite(float(sample_result.get("height_m", NAN))) \
				or str(sample_result.get("surface_id", "")) != str(runway.id):
			return _failure(PackedStringArray(["runway spawn does not resolve to the selected runway surface"]))
		# A finite seed only; Session's terrain-aware kernel initializer computes the supported CG altitude.
		spawn.vehicle_up_m = float(sample_result.height_m) + 0.5
	var track_digest := ""
	if Track.matches_field(field):
		var track_result := Track.load_default()
		if not track_result.ok: return _failure(track_result.errors)
		course["track"] = track_result.track
		track_digest = track_result.sha256
		course.spawns.append_array(track_result.track.spawns.duplicate(true))
		if not lake_copy.is_empty():
			# Dry flat staging pad north of the default lake, facing its shallow bank.
			var shore := {"id": "lake_shore", "north_m": 145.5, "east_m": 125.0,
				"heading_rad": PI, "vehicle_up_m": 0.5}
			var shore_sample := sample(course, shore.north_m, shore.east_m)
			var entry_sample := sample(course, 138.0, 125.0)
			if float(shore_sample.get("water_depth_m", 0.0)) == 0.0 \
					and float(entry_sample.get("water_depth_m", 0.0)) > 0.0 \
					and float(entry_sample.get("water_depth_m", INF)) < 0.2:
				shore.vehicle_up_m = float(shore_sample.height_m) + 0.5
				course.spawns.append(shore)

	var field_digest := _sha256_text(JSON.stringify(field, "", true, true))
	var scenery_digest := ""
	if not collision_world.is_empty():
		# Reach is judged above the course's own ground (terrain, lake and circuit relief) at each obstacle.
		var ground_up := func(north: float, east: float) -> float:
			return float(sample(course, north, east).get("height_m", NAN))
		var ground_key := "%s|%s|%s" % [field_digest, str(lake_copy.get("identity", "")), track_digest]
		var scenery: Dictionary = SceneryWalls.build(collision_world, course.get("track", {}).get("walls", []),
			ground_up, ground_key)
		course["scenery_walls"] = scenery.walls
		course["scenery_bins"] = scenery.bins
		course["scenery_summary"] = scenery.summary
		scenery_digest = str(scenery.sha256)
	var surface_source_path := str(table_result.get("source_path", DEFAULT_SURFACE_TABLE_PATH))
	var surface_source_digest := str(table_result.get("source_sha256", ""))
	if surface_source_digest.is_empty() and FileAccess.file_exists(surface_source_path):
		surface_source_digest = FileAccess.get_sha256(surface_source_path)
	var lake_digest := str(lake_copy.get("identity", ""))
	var script_artifacts := _script_artifacts()
	if not _script_artifacts_are_valid(script_artifacts):
		return _failure(PackedStringArray(["airfield physics source artifacts could not be identified"]))
	var source_manifest := {
		"policy_version": 1,
		"field_sha256": field_digest,
		"field_source_sha256": str(field_result.get("source_sha256", field_digest)),
		"surface_table": table,
		"surface_source_sha256": surface_source_digest,
		"script_artifacts": script_artifacts,
		"lake_identity": lake_digest,
		"track_sha256": track_digest,
		"scenery_world_identity": str(collision_world.get("identity", "")),
		"scenery_walls_sha256": scenery_digest,
		"scenery_policy_version": SceneryWalls.POLICY_VERSION,
		"dry_pavement_mu": DRY_PAVEMENT_MU,
		"environment_version": WetPhysics.VERSION,
	}
	var digest := _sha256_text(JSON.stringify(source_manifest, "", true, true))
	if not _sha256_is_valid(digest) or not _sha256_is_valid(field_digest):
		return _failure(PackedStringArray(["airfield course source identity could not be computed"]))
	course["source_manifest"] = source_manifest
	var identity := {"format": FORMAT, "version": str(VERSION), "id": str(course.id), "sha256": digest}
	return {"ok": true, "errors": errors, "course": course, "identity": identity}


## Same road callback contract as the practice course; terrain and surface precedence use aircraft physics modules.
static func sample(course: Dictionary, north_m: float, east_m: float) -> Dictionary:
	return _sample(course, north_m, east_m, {})


## Session opt-in: the closure owns an unexposed course copy and a detached native geometry context.
## Public sample() keeps observing its caller's current dictionary, including edits between queries.
static func prepare_road(course: Dictionary) -> Callable:
	var frozen := {}
	for key in ["surface_rects", "surface_rows", "lake", "track", "wet_bounds", "bounds", "scenery_walls", "scenery_bins"]:
		if course.has(key): frozen[key] = _sampler_snapshot(course[key])
	var geometry: Object
	var rects: Variant = frozen.get("surface_rects", PackedFloat64Array())
	var track: Variant = frozen.get("track", {})
	if typeof(track) != TYPE_DICTIONARY or (not track.is_empty() and not Track.surface_factors_are_valid(track)):
		return func(_north: float, _east: float) -> Dictionary: return _invalid_sample()
	if track.has("bridge") and not Track.valid(track):
		return func(_north: float, _east: float) -> Dictionary: return _invalid_sample()
	frozen["bridge_boxes"] = _bridge_boxes(track)
	frozen.make_read_only()
	var wall_bounds := Track.wall_query_bounds(track)
	if wall_bounds.is_empty():
		return func(_north: float, _east: float) -> Dictionary: return _invalid_sample()
	var scenery: Variant = frozen.get("scenery_walls", [])
	var bins: Variant = frozen.get("scenery_bins", {})
	if typeof(scenery) != TYPE_ARRAY or typeof(bins) != TYPE_DICTIONARY:
		return func(_north: float, _east: float) -> Dictionary: return _invalid_sample()
	# Reserve only boxes that could share one query. Counting distant
	# tunnel and bridge walls together would disable every populated bin.
	var room := VehicleDynamics.MAX_WALL_CONTACT_BOXES - _wall_reserve(track, wall_bounds, frozen.bridge_boxes.size())
	var crowded: Variant = SceneryWalls.crowded_bins(scenery, bins, room)
	if crowded == null:
		return func(_north: float, _east: float) -> Dictionary: return _invalid_sample()
	var lake: Variant = frozen.get("lake", {})
	if typeof(rects) == TYPE_PACKED_FLOAT64_ARRAY and typeof(lake) == TYPE_DICTIONARY:
		geometry = VehicleDynamics.prepare_airfield_geometry(rects, track, lake)
	# Only immutable, validated inputs can skip the per-point decoding of the terrain and overlay.
	var wet: Variant = frozen.get("wet_bounds", PackedFloat64Array())
	var rows: Variant = frozen.get("surface_rows")
	var can_sample_surface: bool = geometry != null and geometry.has_method("sample_dry") \
		and typeof(lake) == TYPE_DICTIONARY and typeof(wet) == TYPE_PACKED_FLOAT64_ARRAY \
		and typeof(rows) == TYPE_ARRAY and rows.size() * GroundTerrain.SURFACE_STRIDE == rects.size() \
		and GroundTerrain.is_valid_surface_table(rects)
	if can_sample_surface:
		var can_sample_lake: bool = geometry.has_method("sample_lake")
		var row_count: int = rows.size()
		var track_mu := float(track.get("mu", 0.0))
		var track_rolling := float(track.get("rolling", 0.0))
		var scalar := func(north: float, east: float) -> Dictionary:
			var with_lake: bool = not _outside_wet_bounds(wet, north, east) \
				or (not lake.is_empty() and not _outside_lake_bank(lake, north, east))
			if not with_lake or can_sample_lake:
				var sampled := VehicleDynamics.sample_surface_geometry(geometry, north, east,
					DRY_PAVEMENT_MU, track_mu, track_rolling, row_count, with_lake)
				if not sampled.is_empty():
					var channels: PackedFloat64Array = sampled[0]
					var environment := _wet_sample(frozen, north, east, channels[0], channels[8]) if with_lake else {}
					return _road_result(frozen, north, east, track, int(channels[7]), channels[0], channels.slice(1, 4),
						channels[4], channels[5], channels[6], sampled[1], environment, wall_bounds)
			return _sample(frozen, north, east, VehicleDynamics.sample_airfield_geometry(geometry, north, east))
		if not geometry.has_method("sample_dry_batch") or (not lake.is_empty() and not can_sample_lake):
			return scalar
		for row in rows:
			if typeof(row) != TYPE_DICTIONARY: return scalar
		var contacts := func(xy: PackedFloat64Array) -> Variant:
			# The ordinary batch is side-effect free, including in crowded bins.
			if not crowded.is_empty() and SceneryWalls.batch_may_omit(crowded, xy):
				return PackedFloat64Array()
			return geometry.call(&"sample_dry_batch", xy, DRY_PAVEMENT_MU, track_mu, track_rolling, wet)
		var lake_batch := Callable()
		if not lake.is_empty() and geometry.has_method("sample_lake_batch") and wet.size() == 4:
			lake_batch = func(xy: PackedFloat64Array) -> Variant:
				if not crowded.is_empty() and SceneryWalls.batch_may_omit(crowded, xy):
					return []
				var data: Variant = geometry.call(&"sample_lake_batch", xy, DRY_PAVEMENT_MU, track_mu, track_rolling, wet)
				if typeof(data) != TYPE_PACKED_FLOAT64_ARRAY:
					return null
				return _cell_samples(frozen, xy, data)
		var crowded_batch := Callable()
		if not crowded.is_empty():
			crowded_batch = func(xy: PackedFloat64Array) -> Variant:
				if not SceneryWalls.batch_may_omit(crowded, xy): return PackedFloat64Array()
				var data: Variant = geometry.call(&"sample_dry_batch", xy, DRY_PAVEMENT_MU, track_mu, track_rolling, wet)
				if typeof(data) != TYPE_PACKED_FLOAT64_ARRAY or data.size() != xy.size() * 3:
					return data # Preserve native refusal and malformed-result checks in the caller.
				if not _report_contact_omissions(crowded, xy, track, wall_bounds): return PackedFloat64Array()
				return data
		return VehicleDynamics.ContactRoad.create(scalar, contacts, NAN, NAN, lake_batch, crowded_batch)
	return func(north: float, east: float) -> Dictionary:
		return _sample(frozen, north, east, VehicleDynamics.sample_airfield_geometry(geometry, north, east))


## Dry wheel and hull samples consume no wall metadata. Count the same omitted scenery without
## sorting or copying the walls. Leave cache hits and overlaps with authored walls to the scalar path.
static func _report_contact_omissions(crowded: Dictionary, xy: PackedFloat64Array, track: Dictionary,
		wall_bounds: PackedFloat64Array) -> bool:
	var counts := PackedInt32Array()
	for i in range(0, xy.size(), 2):
		var n := xy[i]
		var e := xy[i + 1]
		var excess := SceneryWalls.excess_at(crowded, n, e, VehicleDynamics.MAX_WALL_CONTACT_BOXES)
		if excess < 0: continue
		if not Track.nearby_walls(track, n, e, wall_bounds).is_empty(): return false
		if track.has("bridge") and absf(n - track.center_north_m) < _bridge_reach(track) \
				and absf(e - track.center_east_m) < _bridge_reach(track):
			return false
		if excess == 0: continue
		for j in range(0, i, 2):
			if xy[j] == n and xy[j + 1] == e: return false
		counts.append(excess)
	# Publish only after accepting the entire batch. The first warning is per point.
	for count in counts: _note_omitted_walls(count)
	return true


## Private evaluation cache entries. The center alone consumes wall and feature metadata.
static func _cell_samples(course: Dictionary, xy: PackedFloat64Array, data: PackedFloat64Array) -> Variant:
	if xy.is_empty() or xy.size() % 2 != 0 or data.size() * 2 != xy.size() * 7: return null
	var results: Array[Dictionary] = []
	var offset := 0
	for i in range(0, xy.size(), 2):
		var x := data[offset + 1]
		var y := data[offset + 2]
		var z := data[offset + 3]
		var height := data[offset]
		if not is_finite(height) or not is_finite(x) or not is_finite(y) or not is_finite(z) \
				or z >= 0.0 or absf(sqrt(x*x + y*y + z*z) - 1.0) > 1.0e-5 or not is_finite(data[offset + 6]):
			return null
		var wet := _wet_sample(course, xy[i], xy[i + 1], height, data[offset + 6])
		var mu := data[offset + 4]
		var rolling := data[offset + 5]
		if not is_finite(mu) or mu <= 0.0 or not is_finite(rolling) or rolling < 0.0: return null
		if not wet.is_empty():
			mu = _mud_friction(mu, wet.mud_fraction)
			rolling = _mud_rolling(rolling, wet.mud_fraction)
		if not is_finite(mu) or mu <= 0.0 or not is_finite(rolling) or rolling < 0.0: return null
		wet["height_m"] = height
		wet["normal_ned"] = data.slice(offset + 1, offset + 4)
		wet["mu"] = mu
		wet["rolling"] = rolling
		results.append(wet)
		offset += 7
	return results


## Container duplication alone must not retain a writable packed leaf from the source course.
static func _sampler_snapshot(value: Variant) -> Variant:
	if typeof(value) == TYPE_DICTIONARY:
		var copy := {}
		for key in value: copy[key] = _sampler_snapshot(value[key])
		copy.make_read_only()
		return copy
	if typeof(value) == TYPE_ARRAY:
		var copy := []
		for item in value: copy.append(_sampler_snapshot(item))
		copy.make_read_only()
		return copy
	if typeof(value) in [TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_INT32_ARRAY,
			TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_STRING_ARRAY]:
		return value.duplicate()
	return value


static func _sample(course: Dictionary, north_m: float, east_m: float, geometry: Dictionary) -> Dictionary:
	var rects_value: Variant = course.get("surface_rects")
	if not is_finite(north_m) or not is_finite(east_m) \
			or typeof(rects_value) != TYPE_PACKED_FLOAT64_ARRAY \
			or not _cached_surface_rects_are_valid(rects_value):
		return _invalid_sample()
	var rects: PackedFloat64Array = rects_value
	var lake_value: Variant = course.get("lake", {})
	if typeof(lake_value) != TYPE_DICTIONARY:
		return _invalid_sample()
	var lake: Dictionary = lake_value
	var track_value: Variant = course.get("track", {})
	if typeof(track_value) != TYPE_DICTIONARY:
		return _invalid_sample()
	var track: Dictionary = track_value
	var terrain: PackedFloat64Array = geometry.get("terrain", PackedFloat64Array())
	var sampled_shore_distance := NAN
	if not lake.is_empty():
		var base := terrain
		if base.is_empty(): base = GroundTerrain.sample_validated(north_m, east_m, rects)
		# Outside the expanded bank stencil, the shared composition is exactly base.
		# Avoid native dictionary validation and shoreline scans on every dry tire query.
		terrain = base if _outside_lake_bank(lake, north_m, east_m) else VehicleDynamics.sample_lake_terrain(lake, north_m, east_m, base)
		if terrain.size() == 4:
			sampled_shore_distance = terrain[3]
			terrain = terrain.slice(0, 3)
	if terrain.is_empty():
		terrain = GroundTerrain.sample_validated(north_m, east_m, rects, lake)
	if terrain.size() != 3 or not is_finite(terrain[0]) or not is_finite(terrain[1]) or not is_finite(terrain[2]):
		return _invalid_sample()
	var overlay: Dictionary = geometry.get("overlay", {})
	if overlay.is_empty(): overlay = Track.sample(track, north_m, east_m)
	terrain[0] += float(overlay.height_m)
	terrain[1] += float(overlay.dn)
	terrain[2] += float(overlay.de)
	var normal := PackedFloat64Array([-terrain[1], -terrain[2], -1.0])
	var magnitude := sqrt(normal[0] * normal[0] + normal[1] * normal[1] + normal[2] * normal[2])
	if not is_finite(magnitude) or magnitude <= 0.0:
		return _invalid_sample()
	for axis in normal.size():
		normal[axis] /= magnitude
	var offset := GroundContact.surface_at(rects, north_m, east_m)
	if offset < 0 or offset + GroundTerrain.SURFACE_STRIDE > rects.size():
		return _invalid_sample()
	var row_index := int(offset / GroundTerrain.SURFACE_STRIDE)
	var mu := DRY_PAVEMENT_MU * rects[offset + 4]
	# The kernel applies model.rolling_resistance_coefficient before this surface multiplier.
	var rolling := rects[offset + 5]
	var coverage := float(overlay.coverage)
	if coverage > 0.0:
		mu = lerpf(mu, float(track.mu), coverage)
		rolling = lerpf(rolling, float(track.rolling), coverage)
	var wet := _wet_sample(course, north_m, east_m, terrain[0], sampled_shore_distance)
	return _road_result(course, north_m, east_m, track, row_index, terrain[0], normal, mu, rolling,
		coverage, str(overlay.feature_id), wet)


static func _mud_friction(mu: float, fraction: float) -> float:
	return lerpf(mu, WetPhysics.MUD_MU, fraction)


static func _mud_rolling(rolling: float, fraction: float) -> float:
	return lerpf(rolling, WetPhysics.MUD_ROLLING, fraction)


static func _bridge_reach(track: Dictionary) -> float:
	return float(track.bridge.half_span_m) + float(track.lane_width_m) * 0.5 + 1.2


## Conservative overlap count for the native batch overflow guard. Ignore
## north and height. A maximum overlap of closed east intervals occurs at
## a left endpoint. At most eight boxes are considered once per preparation.
static func _wall_reserve(track: Dictionary, bounds: PackedFloat64Array, bridge_count: int) -> int:
	var spans := PackedFloat64Array()
	for i in range(6, bounds.size(), 4):
		spans.append(bounds[i])
		spans.append(bounds[i + 1])
	if bridge_count > 0:
		var reach := _bridge_reach(track)
		for i in bridge_count:
			spans.append(track.center_east_m - reach)
			spans.append(track.center_east_m + reach)
	var maximum := 0
	for i in range(0, spans.size(), 2):
		var count := 0
		for j in range(0, spans.size(), 2):
			if spans[j] <= spans[i] and spans[i] <= spans[j + 1]:
				count += 1
		maximum = maxi(maximum, count)
	return maximum


## Unlike a building shell, the deck must support tyres anywhere on its top
## face and leave the air below it empty. Bake its local frame once per road.
static func _bridge_boxes(track: Dictionary) -> Array[Dictionary]:
	var boxes: Array[Dictionary] = []
	for part: Dictionary in Track.bridge_parts(track):
		var yaw := deg_to_rad(float(part.heading_deg))
		var box := {"id": part.id, "mu": track.mu,
			"frame": PackedFloat64Array([part.north, part.east, M.cos_(yaw), M.sin_(yaw)]),
			"north_min_m": -0.5 * part.length, "north_max_m": 0.5 * part.length,
			"east_min_m": -0.5 * part.width, "east_max_m": 0.5 * part.width,
			"bottom_up_m": part.up, "top_up_m": part.up + part.height,
			"driveable": part.part == "bridge_deck"}
		box.make_read_only()
		boxes.append(box)
	return boxes


## Both sampling paths use identical surface metadata, wall queries and overflow accounting.
static func _road_result(course: Dictionary, north_m: float, east_m: float, track: Dictionary, row_index: int,
		height: float, normal: PackedFloat64Array, mu: float, rolling: float, coverage: float,
		feature_id: String, wet: Dictionary, wall_bounds := PackedFloat64Array()) -> Dictionary:
	if not wet.is_empty():
		mu = _mud_friction(mu, wet.mud_fraction)
		rolling = _mud_rolling(rolling, wet.mud_fraction)
	if not is_finite(mu) or mu <= 0.0 or not is_finite(rolling) or rolling < 0.0:
		return _invalid_sample()
	var surface_rows: Variant = course.get("surface_rows", [])
	if typeof(surface_rows) != TYPE_ARRAY or row_index >= surface_rows.size() \
			or typeof(surface_rows[row_index]) != TYPE_DICTIONARY:
		return _invalid_sample()
	var row: Dictionary = surface_rows[row_index]
	var bounds_value: Variant = course.get("bounds", {})
	var in_bounds := false
	if typeof(bounds_value) == TYPE_DICTIONARY:
		in_bounds = north_m >= float(bounds_value.get("north_min_m", INF)) \
			and north_m <= float(bounds_value.get("north_max_m", -INF)) \
			and east_m >= float(bounds_value.get("east_min_m", INF)) \
			and east_m <= float(bounds_value.get("east_max_m", -INF))
	var result := {
		"height_m": height,
		"normal_ned": normal,
		"mu": mu,
		"rolling": rolling,
		"surface_id": "rc_dirt" if coverage >= 0.5 else str(row.get("id", "outside")),
		"in_bounds": in_bounds,
		"feature_id": feature_id,
		"feature_ids": [] if feature_id.is_empty() else [feature_id],
		"track_coverage": coverage,
		"walls": Track.nearby_walls(track, north_m, east_m, wall_bounds),
	}
	if track.has("bridge"):
		var dn := north_m - float(track.center_north_m)
		var de := east_m - float(track.center_east_m)
		var reach := _bridge_reach(track)
		if absf(dn) < reach and absf(de) < reach:
			var boxes: Array = course.bridge_boxes if course.has("bridge_boxes") else _bridge_boxes(track)
			for box: Dictionary in boxes:
				var frame: PackedFloat64Array = box.frame
				var n := north_m - frame[0]
				var e := east_m - frame[1]
				if absf(n * frame[2] + e * frame[3]) <= box.north_max_m + Track.WALL_QUERY_MARGIN_M \
						and absf(e * frame[2] - n * frame[3]) <= box.east_max_m + Track.WALL_QUERY_MARGIN_M:
					result.walls.append(box)
	# CR-AUD-14: the shared scenery near this point, nearest first, within the dynamics' wall budget; what does not fit
	# is counted (walls_omitted) instead of being dropped silently.
	var scenery_value: Variant = course.get("scenery_walls")
	if typeof(scenery_value) == TYPE_ARRAY and not (scenery_value as Array).is_empty():
		var room: int = VehicleDynamics.MAX_WALL_CONTACT_BOXES - (result.walls as Array).size()
		var near: Dictionary = SceneryWalls.nearby(scenery_value, course.get("scenery_bins", {}), north_m, east_m, room)
		if not (near.walls as Array).is_empty():
			var combined: Array = (result.walls as Array).duplicate()
			combined.append_array(near.walls)
			result.walls = combined
		result["walls_omitted"] = int(near.omitted)
		if int(near.omitted) > 0:
			_note_omitted_walls(int(near.omitted))
	if not wet.is_empty():
		result.merge(wet)
		if float(wet.mud_fraction) > 0.5: result.surface_id = "mud"
	return result


## CR-AUD-14: scenery walls beyond the dynamics' per-sample budget, counted for diagnostics (never physics) and
## warned once per process, so a dense scene cannot drop contacts silently.
static var walls_omitted_total := 0


static func _note_omitted_walls(count: int) -> void:
	if walls_omitted_total == 0:
		push_warning("Ground vehicle: %d scenery wall(s) beyond the %d-wall contact budget near one road sample" % [
			count, VehicleDynamics.MAX_WALL_CONTACT_BOXES])
	walls_omitted_total += count


## Content-keyed bounds only; no sampled height or quantized position is cached.
## Packed-array copy-on-write and equality invalidate this on bank edits.
static func _outside_lake_bank(lake: Dictionary, north: float, east: float) -> bool:
	var polygon: Variant = lake.get("bank_ne_m")
	if typeof(polygon) != TYPE_PACKED_FLOAT64_ARRAY or polygon.size() < 16 or polygon.size() % 2 != 0:
		return false
	if polygon != _cached_lake_bank:
		var bounds := PackedFloat64Array([INF, -INF, INF, -INF])
		for index in range(0, polygon.size(), 2):
			if not is_finite(polygon[index]) or not is_finite(polygon[index + 1]): return false
			bounds[0] = minf(bounds[0], polygon[index])
			bounds[1] = maxf(bounds[1], polygon[index])
			bounds[2] = minf(bounds[2], polygon[index + 1])
			bounds[3] = maxf(bounds[3], polygon[index + 1])
		_cached_lake_bank = polygon
		_cached_lake_bank_bounds = bounds
	var margin := LakeSurface.SAMPLE_EPSILON_M
	return north < _cached_lake_bank_bounds[0] - margin or north > _cached_lake_bank_bounds[1] + margin \
		or east < _cached_lake_bank_bounds[2] - margin or east > _cached_lake_bank_bounds[3] + margin


static func _wet_bounds(lake: Dictionary) -> PackedFloat64Array:
	if lake.is_empty(): return PackedFloat64Array()
	var polygon: PackedFloat64Array = lake.shoreline_ne_m
	var bounds := PackedFloat64Array([INF, -INF, INF, -INF])
	for index in range(0, polygon.size(), 2):
		bounds[0] = minf(bounds[0], polygon[index] - WetPhysics.WET_QUERY_MARGIN_M)
		bounds[1] = maxf(bounds[1], polygon[index] + WetPhysics.WET_QUERY_MARGIN_M)
		bounds[2] = minf(bounds[2], polygon[index + 1] - WetPhysics.WET_QUERY_MARGIN_M)
		bounds[3] = maxf(bounds[3], polygon[index + 1] + WetPhysics.WET_QUERY_MARGIN_M)
	return bounds


static func _outside_wet_bounds(bounds: PackedFloat64Array, north: float, east: float) -> bool:
	return bounds.size() != 4 or north < bounds[0] or north > bounds[1] or east < bounds[2] or east > bounds[3]


## The same mean water datum and bed used by lake rendering. Waves are visual only.
static func _wet_sample(course: Dictionary, north: float, east: float, ground_up: float, sampled_distance: float = NAN) -> Dictionary:
	var bounds: PackedFloat64Array = course.get("wet_bounds", PackedFloat64Array())
	if _outside_wet_bounds(bounds, north, east): return {}
	var lake: Dictionary = course.lake
	var distance := sampled_distance if is_finite(sampled_distance) else LakeSurface.shore_distance_validated(lake, north, east)
	if distance < -WetPhysics.WET_QUERY_MARGIN_M: return {}
	var water_up := -float(lake.water_level_down_m)
	var depth := maxf(0.0, water_up - ground_up) if distance > 0.0 else 0.0
	return {"wet_zone": true, "water_height_m": water_up, "water_depth_m": depth,
		"mud_fraction": clampf(1.0 + distance / WetPhysics.MUD_BANK_WIDTH_M, 0.0, 1.0)}


## Reuse validation for an unchanged packed table; equality checks the full float64 contents.
## Changed inputs still take GroundTerrain's complete fail-closed validation path.
static func _cached_surface_rects_are_valid(rects: PackedFloat64Array) -> bool:
	if _has_cached_surface_table and rects == _cached_surface_table:
		return true
	if not GroundTerrain.is_valid_surface_table(rects):
		return false
	_cached_surface_table = rects
	_has_cached_surface_table = true
	return true


static func _field_is_valid(field: Dictionary) -> bool:
	if field.get("format") != FieldLoader.FORMAT or not field.get("id") is String \
			or str(field.id).strip_edges().is_empty() or not field.get("runway") is String \
			or typeof(field.get("surfaces")) != TYPE_ARRAY:
		return false
	var selected_runway := false
	for surface_value in field.surfaces:
		if typeof(surface_value) != TYPE_DICTIONARY:
			return false
		var surface: Dictionary = surface_value
		for key in ["id", "type"]:
			if not surface.get(key) is String or str(surface[key]).is_empty():
				return false
		for key in ["center_north", "center_east", "length_east_west", "width_north_south"]:
			if typeof(surface.get(key)) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(surface[key])):
				return false
		if float(surface.length_east_west) <= 0.0 or float(surface.width_north_south) <= 0.0:
			return false
		if str(surface.id) == str(field.runway) and str(surface.type) == "runway":
			selected_runway = true
	return selected_runway


static func _surface_table_is_valid(table: Dictionary) -> bool:
	for surface_type in GroundSurfaces.TYPES:
		var row: Variant = table.get(surface_type)
		if typeof(row) != TYPE_DICTIONARY:
			return false
		for key in ["friction_factor", "rolling_factor"]:
			if typeof(row.get(key)) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(row[key])):
				return false
		if float(row.friction_factor) < 0.05 or float(row.friction_factor) > 1.0 \
				or float(row.rolling_factor) < 0.5 or float(row.rolling_factor) > 20.0:
			return false
	return true


static func _surface_rows(field: Dictionary, table: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for surface_type in GroundSurfaces.TYPES:
		for surface_value in field.surfaces:
			var surface: Dictionary = surface_value
			if str(surface.type) != surface_type:
				continue
			var factors: Dictionary = table[surface_type]
			rows.append({"id": str(surface.id), "type": surface_type,
				"friction_factor": float(factors.friction_factor),
				"rolling_factor": float(factors.rolling_factor)})
	var outside: Dictionary = table[GroundSurfaces.OUTSIDE]
	rows.append({"id": "outside", "type": GroundSurfaces.OUTSIDE,
		"friction_factor": float(outside.friction_factor), "rolling_factor": float(outside.rolling_factor)})
	return rows


static func _runway(field: Dictionary) -> Dictionary:
	for surface_value in field.get("surfaces", []):
		var surface: Dictionary = surface_value
		if str(surface.get("id", "")) == str(field.get("runway", "")) \
				and str(surface.get("type", "")) == "runway":
			return surface
	return {}


static func _field_bounds(field: Dictionary) -> Dictionary:
	var bounds := {"north_min_m": INF, "north_max_m": -INF, "east_min_m": INF, "east_max_m": -INF}
	for surface_value in field.get("surfaces", []):
		var surface: Dictionary = surface_value
		var half_n := float(surface.width_north_south) * 0.5
		var half_e := float(surface.length_east_west) * 0.5
		bounds.north_min_m = minf(float(bounds.north_min_m), float(surface.center_north) - half_n)
		bounds.north_max_m = maxf(float(bounds.north_max_m), float(surface.center_north) + half_n)
		bounds.east_min_m = minf(float(bounds.east_min_m), float(surface.center_east) - half_e)
		bounds.east_max_m = maxf(float(bounds.east_max_m), float(surface.center_east) + half_e)
	return bounds


static func _script_artifacts() -> Dictionary:
	var artifacts := {}
	for path in [
		"res://physics/ground_surfaces.gd",
		"res://physics/ground_terrain.gd",
		"res://physics/ground_contact.gd",
		"res://physics/lake_surface.gd",
		"res://physics/ground_vehicle/vehicle_dynamics.gd",
		"res://physics/ground_vehicle/vehicle_environment.gd",
		"res://physics/ground_vehicle/airfield_course.gd",
		"res://physics/ground_vehicle/airfield_track.gd",
		"res://physics/ground_vehicle/scenery_walls.gd",
	]:
		artifacts[path] = VehicleDynamics._reference_implementation_artifact(path)
	return artifacts


static func _script_artifacts_are_valid(artifacts: Dictionary) -> bool:
	for path in [
		"res://physics/ground_surfaces.gd",
		"res://physics/ground_terrain.gd",
		"res://physics/ground_contact.gd",
		"res://physics/lake_surface.gd",
		"res://physics/ground_vehicle/vehicle_dynamics.gd",
		"res://physics/ground_vehicle/vehicle_environment.gd",
		"res://physics/ground_vehicle/airfield_course.gd",
		"res://physics/ground_vehicle/airfield_track.gd",
		"res://physics/ground_vehicle/scenery_walls.gd",
	]:
		var artifact: Variant = artifacts.get(path)
		if typeof(artifact) != TYPE_DICTIONARY \
				or not _sha256_is_valid(str(artifact.get("sha256", ""))) \
				or str(artifact.get("kind", "")).is_empty():
			return false
	return true


static func _errors_from(result: Dictionary, fallback: String) -> PackedStringArray:
	var values: Variant = result.get("errors", [])
	if typeof(values) == TYPE_PACKED_STRING_ARRAY and not values.is_empty():
		return values
	if typeof(values) == TYPE_ARRAY and not values.is_empty():
		return PackedStringArray(values)
	return PackedStringArray([fallback])


static func _invalid_sample() -> Dictionary:
	return {"height_m": NAN, "normal_ned": PackedFloat64Array([NAN, NAN, NAN]),
		"mu": NAN, "rolling": NAN, "surface_id": "", "in_bounds": false,
		"feature_id": "", "feature_ids": []}


static func _failure(errors: PackedStringArray) -> Dictionary:
	return {"ok": false, "errors": errors, "course": {}, "identity": {}}


static func _sha256_text(value: String) -> String:
	var hashing := HashingContext.new()
	if hashing.start(HashingContext.HASH_SHA256) != OK:
		return ""
	hashing.update(value.to_utf8_buffer())
	return hashing.finish().hex_encode()


static func _sha256_is_valid(value: String) -> bool:
	if value.length() != 64 or value.to_lower() != value:
		return false
	for character in value:
		if not str(character) in "0123456789abcdef":
			return false
	return true
