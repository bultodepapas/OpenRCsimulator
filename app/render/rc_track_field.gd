## RC-TRACK: the RC car circuit inside the airplane field. Render only: the same float64 surface the aircraft
## wheels roll on (sim/flight_session.gd, physics/ground_vehicle/airfield_track.gd) is sampled once into a
## cached mesh with the car activity's view in its "flight" profile. No collision or simulation state here.
extends RefCounted

const FieldDetail := preload("res://render/field_detail_preferences.gd")
const GroundSurfaces := preload("res://physics/ground_surfaces.gd")
const GroundTerrain := preload("res://physics/ground_terrain.gd")
const LakeSurface := preload("res://physics/lake_surface.gd")
const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const VehicleDynamics := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const GrassMask := preload("res://render/landscape_upgrade/scenery_grass_mask.gd")
const Atmosphere := preload("res://render/atmosphere.gd")

## Grass, meadow plants and near-grass clumps stay off the lane and the inner 60 % of its shoulder,
## where the dirt coverage exceeds about one third; the outer shoulder keeps a worn grass edge.
const GRASS_SHOULDER_FRACTION := 0.6
const TURN_SEGMENTS := 12
const MOUND_SEGMENTS := 10


## The circuit node for `field`, or null when the field's surfaces cannot be mapped (the flight then shows none).
## `lake` is the field's resolved lake; `ground_material` the field's ground ShaderMaterial (left unmodified).
static func build(field: Dictionary, track: Dictionary, lake: Dictionary, ground_material: ShaderMaterial) -> Node3D:
	if track.is_empty():
		return null
	var track_view: Script = load("res://vehicles/ground/airfield_track_view.gd")
	var table := GroundSurfaces.load_table()
	if not bool(table.get("ok", false)):
		return null
	var mapped := GroundSurfaces.build(table.table, field)
	if not bool(mapped.get("ok", false)):
		return null
	var rects: PackedFloat64Array = mapped.rects
	# Reuse the drive view's prepared geometry for dry points. Windows uses
	# reference terrain in both views because the extension can differ there.
	var geometry := VehicleDynamics.prepare_airfield_geometry(rects, track) if OS.get_name() != "Windows" else null
	var road := _road_sampler(rects, track, lake, geometry)
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(var_to_bytes([Track.identity(track), rects, str(lake.get("identity", "")),
		track_view.FLIGHT_GRID_STEP_M, geometry != null]))
	var view: Node3D = track_view.build({"track": track}, road, ground_material,
		{profile = "flight", track_bands = true, cache_key = hashing.finish().hex_encode()})
	view.name = "RcTrack"
	view.set_meta("rc_track_identity", Track.identity(track))
	var surface := view.get_node_or_null("DirtLoopSurface") as MeshInstance3D
	if surface != null and surface.material_override is ShaderMaterial:
		# TrackView already made a private surface copy. Bind dirt only on that material.
		if ground_material != null:
			FieldDetail.register_flight_track(surface)
			Atmosphere.track_shadow_material_copy(surface.material_override as ShaderMaterial, ground_material)
		view.set_meta("lighting_material", surface.material_override)
	return view


static func _road_sampler(rects: PackedFloat64Array, track: Dictionary, lake: Dictionary, geometry: Object) -> Callable:
	# The stock bank is well clear of the circuit. Reject disjoint samples
	# before the shared lake cache lock, retaining the full stencil at shore.
	var bank := PackedFloat64Array()
	if not lake.is_empty():
		bank = LakeSurface._polygon_aabb(lake.bank_ne_m)
		for i in [0, 2]:
			bank[i] -= LakeSurface.SAMPLE_EPSILON_M
			bank[i + 1] += LakeSurface.SAMPLE_EPSILON_M
	var dry := {}
	return func(north: float, east: float) -> Dictionary:
		var near_bank := not bank.is_empty() and north >= bank[0] and north <= bank[1] \
			and east >= bank[2] and east <= bank[3]
		if geometry != null and not near_bank:
			var sample := VehicleDynamics.sample_airfield_geometry(geometry, north, east)
			if not sample.is_empty():
				var base: PackedFloat64Array = sample.terrain
				var overlay: Dictionary = sample.overlay
				return {height_m = base[0] + float(overlay.height_m),
					normal_ned = GroundTerrain.normal_from_up_slopes(base[1] + float(overlay.dn), base[2] + float(overlay.de)),
					track_coverage = float(overlay.coverage)}
		var terrain := Track.composed(GroundTerrain.sample_validated(north, east, rects, lake if near_bank else dry),
			track, north, east)
		return {height_m = terrain[0], normal_ned = GroundTerrain.normal_from_up_slopes(terrain[1], terrain[2]),
			track_coverage = terrain[3]}


## Grass exclusion polygons (GrassMask records, north/east points) covering the circuit's dirt band.
static func grass_exclusions(track: Dictionary) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	if track.is_empty():
		return records
	var cn := float(track.center_north_m)
	var ce := float(track.center_east_m)
	var length := float(track.half_straight_m)
	var radius := float(track.radius_m)
	var reach := float(track.lane_width_m) * 0.5 + float(track.shoulder_m) * GRASS_SHOULDER_FRACTION
	var eight := Track.is_eight(track)
	# RCV-52: field plants stand at the flat datum. Keep them out of the raised banks and mounds,
	# where the circuit's own vegetation follows the relief.
	var sculpted := eight and Track.sculpted(track)
	var back := float(track.lane_width_m) * 0.5 + float(track.berm_back_m) * 0.9 if sculpted else 0.0
	if sculpted:
		var index := 0
		for mound: Dictionary in track.mounds:
			var points := PackedVector2Array()
			for corner in MOUND_SEGMENTS:
				var turn := TAU * float(corner) / MOUND_SEGMENTS
				var a := 0.92 * float(mound.along_m) * cos(turn)
				var b := 0.92 * float(mound.across_m) * sin(turn)
				points.append(Vector2(mound.north_m + a * mound.dir_north - b * mound.dir_east,
					mound.east_m + a * mound.dir_east + b * mound.dir_north))
			records.append(GrassMask._record("rc-track-mound-%02d" % index, "dirt_track", points))
			index += 1
	var angle := asin(radius / length) if eight else 0.0
	# A pair of full tangent strips through the level crossing, or the
	# parallel lanes of a legacy recording. NE coordinates for GrassMask.
	for side: float in [-1.0, 1.0]:
		if eight:
			var axis := Vector2(side * sin(angle), cos(angle))
			var delta := axis * (length * cos(angle))
			var edge := Vector2(axis.y, -axis.x) * reach
			var center := Vector2(cn, ce)
			records.append(GrassMask._record("rc-track-diagonal-%d" % int(side), "dirt_track",
				PackedVector2Array([center - delta - edge, center - delta + edge,
					center + delta + edge, center + delta - edge])))
		else:
			var lane := cn + side * radius
			records.append(_rect("rc-track-straight-%s" % ("south" if side < 0.0 else "north"),
				lane - reach, lane + reach, ce - length, ce + length))
	var sweep := PI + 2.0 * angle
	var segments := ceili(TURN_SEGMENTS * sweep / PI)
	# Turns: annular sectors around each end, as short quads.
	for end: float in [-1.0, 1.0]:
		var turn_east := ce + end * length
		for segment in range(segments):
			var a0 := -sweep * 0.5 + sweep * float(segment) / segments
			var a1 := -sweep * 0.5 + sweep * float(segment + 1) / segments
			var inner := radius - reach
			var outer := (radius + maxf(reach, back)) / cos(sweep * 0.5 / segments) # chords enclose the outer arc
			var points := PackedVector2Array()
			for corner: Array in [[inner, a0], [outer, a0], [outer, a1], [inner, a1]]:
				points.append(Vector2(cn + float(corner[0]) * sin(float(corner[1])),
					turn_east + end * float(corner[0]) * cos(float(corner[1]))))
			records.append(GrassMask._record("rc-track-turn-%d-%02d" % [int(end), segment], "dirt_track", points))
	if not eight:
		var technical := float(track.technical_width_m) * 0.5 + float(track.shoulder_m) * GRASS_SHOULDER_FRACTION
		records.append(_rect("rc-track-technical", cn - technical, cn + technical, ce - length - radius, ce + length + radius))
	var access: Dictionary = track.access
	var access_reach := float(access.width_m) * 0.5 + float(track.shoulder_m) * GRASS_SHOULDER_FRACTION
	records.append(_rect("rc-track-access", float(access.north_min_m) - float(track.shoulder_m) * GRASS_SHOULDER_FRACTION,
		float(access.north_max_m), float(access.east_m) - access_reach, float(access.east_m) + access_reach))
	return records


static func _rect(id: String, north_min: float, north_max: float, east_min: float, east_max: float) -> Dictionary:
	return GrassMask._record(id, "dirt_track", PackedVector2Array([Vector2(north_min, east_min),
		Vector2(north_max, east_min), Vector2(north_max, east_max), Vector2(north_min, east_max)]))
