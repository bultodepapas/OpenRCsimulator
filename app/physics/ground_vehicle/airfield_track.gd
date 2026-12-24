## Float64 heightfield for the RC dirt circuit. Shared by contact sampling and rendering.
extends RefCounted

const M := preload("res://physics/math3d.gd")
const PATH := "res://data/ground_vehicle/airfield_track.json"
const EIGHT := "figure_eight_v1"
const FORMAT := "openrc-airfield-track v1"
## The course's dry-pavement reference (airfield_course.gd DRY_PAVEMENT_MU); track.mu is absolute over it.
const DRY_PAVEMENT_MU := 0.85
# Largest hub/hull distance is <0.6 m. Also cover RK stage motion at the supported speeds.
const WALL_QUERY_MARGIN_M := 1.0
const MAX_MOUNDS := 32

static func load_default() -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(PATH)
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY or not valid(parsed):
		return {"ok": false, "errors": PackedStringArray(["Invalid airfield obstacle track definition"])}
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return {"ok": true, "track": parsed, "sha256": hash.finish().hex_encode()}

static func is_eight(track: Dictionary) -> bool:
	return track.get("layout", "") == EIGHT


static func valid(track: Dictionary) -> bool:
	if track.get("format") != FORMAT or str(track.get("id", "")).is_empty(): return false
	for key in ["center_north_m", "center_east_m", "half_straight_m", "radius_m", "lane_width_m", "shoulder_m", "pad_height_m", "bank_height_m", "technical_width_m"]:
		if not _number(track.get(key)): return false
	for key in ["half_straight_m", "radius_m", "lane_width_m", "shoulder_m", "technical_width_m"]:
		if float(track[key]) <= 0.0 or float(track[key]) > 100.0: return false
	if float(track.pad_height_m) < 0.0 or float(track.pad_height_m) > 0.2 or float(track.bank_height_m) < 0.0 or float(track.bank_height_m) > 2.0: return false
	if track.has("layout") and not is_eight(track): return false
	if track.has("east_lip_m") and (not is_eight(track) or not _number(track.east_lip_m) \
			or float(track.east_lip_m) < 0.0 or float(track.east_lip_m) > 1.5): return false
	if is_eight(track):
		# Only the straight tangents may overlap at the crossing. At the
		# symmetry axis the first arc point lies length² / radius from its
		# centre. Keep the whole shoulder clear of the reflected arc there.
		var radius := float(track.radius_m)
		var length := float(track.half_straight_m)
		var margin := float(track.lane_width_m) * 0.5 + float(track.shoulder_m)
		if radius <= margin or radius >= length or radius * (radius + margin) > length * length: return false
	if not surface_factors_are_valid(track): return false
	if typeof(track.get("access")) != TYPE_DICTIONARY: return false
	for key in ["north_min_m", "north_max_m", "east_m", "width_m"]:
		if not _number(track.access.get(key)): return false
	if float(track.access.north_min_m) >= float(track.access.north_max_m) or float(track.access.width_m) <= 0.0: return false
	var ids := {}
	for group in ["ramps", "rollers", "walls", "spawns"]:
		if typeof(track.get(group)) != TYPE_ARRAY or track[group].size() > 16: return false
		for item in track[group]:
			if typeof(item) != TYPE_DICTIONARY or not item.get("id") is String or str(item.id).is_empty() or ids.has(item.id): return false
			ids[item.id] = true
			var keys: Array = ["north_m", "east_m", "height_m", "approach_m", "deck_m", "descent_m", "width_m"]
			if group == "walls": keys = ["north_min_m", "north_max_m", "east_min_m", "east_max_m", "bottom_up_m", "top_up_m", "mu"]
			if group == "spawns": keys = ["north_m", "east_m", "heading_rad", "vehicle_up_m"]
			for key in keys:
				if not _number(item.get(key)): return false
			if group in ["ramps", "rollers"]:
				if is_eight(track) and (not _number(item.get("diagonal")) or absf(float(item.diagonal)) != 1.0): return false
				if float(item.height_m) < 0.0 or float(item.height_m) > 2.0 or float(item.approach_m) <= 0.0 or float(item.descent_m) <= 0.0 or float(item.deck_m) < 0.0 or float(item.width_m) <= 0.0: return false
			elif group == "walls":
				if float(item.north_min_m) >= float(item.north_max_m) or float(item.east_min_m) >= float(item.east_max_m) or float(item.bottom_up_m) >= float(item.top_up_m) or float(item.mu) < 0.0 or float(item.mu) > 2.0: return false
	if track.has("bridge"):
		if not is_eight(track) or typeof(track.bridge) != TYPE_DICTIONARY or track.walls.size() > 5:
			return false
		var span: Dictionary = track.bridge
		for key in ["rise_m", "half_span_m", "thickness_m", "curb_m"]:
			if not _number(span.get(key)) or float(span[key]) <= 0.0: return false
		if span.rise_m > 2.0 or span.rise_m - span.thickness_m < 0.65 or span.curb_m > 0.4: return false
		# Both ends must sit on the plateaus of the authored approach ramps.
		var sine := float(track.radius_m) / float(track.half_straight_m)
		var cosine := sqrt(1.0 - sine * sine)
		var ends := 0
		for ramp: Dictionary in track.ramps:
			var side := -1.0 if ramp.id == "bridge_northwest" else 1.0
			if side > 0.0 and ramp.id != "bridge_southeast": continue
			if ramp.diagonal != -1.0 or ramp.height_m != span.rise_m or ramp.width_m < track.lane_width_m \
					or absf(ramp.north_m - track.center_north_m + side * span.half_span_m * sine) > 1.0e-6 \
					or absf(ramp.east_m - track.center_east_m - side * span.half_span_m * cosine) > 1.0e-6:
				return false
			var toe: float = span.half_span_m - 0.5 * ramp.deck_m - (ramp.descent_m if side < 0.0 else ramp.approach_m)
			if toe * 2.0 * sine * cosine < 0.5 * track.lane_width_m + absf(1.0 - 2.0 * sine * sine) * (ramp.width_m * 0.5 + track.shoulder_m):
				return false
			ends += 1
		if ends != 2: return false
	return _earthworks_are_valid(track) and not track.spawns.is_empty() and track.walls.size() <= 8

## RCV-52: grass-covered relief beside the lane. `berm_back_m` is the run of the banked turns' outer
## slope, `mounds` are smooth elliptical earth heaps and `relief_margin_m` is the band outside the
## lane that contains both. `mound_cap_m` bounds overlapping mounds for the contact broadphases.
static func _earthworks_are_valid(track: Dictionary) -> bool:
	if not sculpted(track): return true
	if not is_eight(track): return false
	for key in ["berm_back_m", "relief_margin_m", "mound_cap_m"]:
		if not _number(track.get(key)): return false
	if float(track.berm_back_m) < float(track.shoulder_m) or float(track.berm_back_m) > 6.0 \
			or float(track.relief_margin_m) < float(track.berm_back_m) or float(track.relief_margin_m) > 8.0 \
			or float(track.mound_cap_m) < 0.0 or float(track.mound_cap_m) > 3.0: return false
	if typeof(track.get("mounds")) != TYPE_ARRAY or track.mounds.size() > MAX_MOUNDS: return false
	for mound in track.mounds:
		if typeof(mound) != TYPE_DICTIONARY: return false
		for key in ["north_m", "east_m", "height_m", "along_m", "across_m", "dir_north", "dir_east"]:
			if not _number(mound.get(key)): return false
		if float(mound.height_m) <= 0.0 or float(mound.height_m) > 2.0 \
				or float(mound.across_m) < 0.5 or float(mound.along_m) < float(mound.across_m) or float(mound.along_m) > 8.0 \
				or absf(float(mound.dir_north) * float(mound.dir_north) + float(mound.dir_east) * float(mound.dir_east) - 1.0) > 1.0e-9:
			return false
	var bounds := bounds_ne(track)
	for mound: Dictionary in track.mounds:
		var reach := float(mound.along_m)
		var a_n := reach * float(mound.dir_north)
		var a_e := reach * float(mound.dir_east)
		var b_n := float(mound.across_m) * float(mound.dir_east)
		var b_e := float(mound.across_m) * float(mound.dir_north)
		var reach_n := sqrt(a_n * a_n + b_n * b_n)
		var reach_e := sqrt(a_e * a_e + b_e * b_e)
		if float(mound.north_m) - reach_n < bounds[0] or float(mound.north_m) + reach_n > bounds[1] \
				or float(mound.east_m) - reach_e < bounds[2] or float(mound.east_m) + reach_e > bounds[3]: return false
		var stacked := 0.0
		for other: Dictionary in track.mounds:
			var dn := float(other.north_m) - float(mound.north_m)
			var de := float(other.east_m) - float(mound.east_m)
			if sqrt(dn * dn + de * de) < reach + float(other.along_m): stacked += float(other.height_m)
		if stacked > float(track.mound_cap_m): return false
	return true


static func sculpted(track: Dictionary) -> bool:
	return track.has("berm_back_m") or track.has("mounds") or track.has("relief_margin_m") or track.has("mound_cap_m")


## Added height and its north/east derivatives of every mound: height * (1 - q)^2 inside an ellipse,
## where q is the squared normalized distance. Height and slope are zero on the rim.
static func _mound_sample(track: Dictionary, north: float, east: float) -> PackedFloat64Array:
	var height := 0.0
	var slope_n := 0.0
	var slope_e := 0.0
	for mound: Dictionary in track.mounds:
		var dn := north - float(mound.north_m)
		var de := east - float(mound.east_m)
		var along := float(mound.along_m)
		if absf(dn) >= along or absf(de) >= along: continue
		var across := float(mound.across_m)
		var axis_n := float(mound.dir_north)
		var axis_e := float(mound.dir_east)
		var a := (dn * axis_n + de * axis_e) / along
		var b := (de * axis_n - dn * axis_e) / across
		var q := a * a + b * b
		if q >= 1.0: continue
		var fall := 1.0 - q
		var rise := float(mound.height_m)
		height += rise * fall * fall
		var slope := -4.0 * rise * fall
		slope_n += slope * (a * axis_n / along - b * axis_e / across)
		slope_e += slope * (a * axis_e / along + b * axis_n / across)
	return PackedFloat64Array([height, slope_n, slope_e])


## Only the authored default field geometry receives this course; custom fields remain untouched.
static func matches_field(field: Dictionary) -> bool:
	if str(field.get("id", "")) != "default": return false
	for surface: Dictionary in field.get("surfaces", []):
		if str(surface.get("id", "")) == str(field.get("runway", "")):
			return float(surface.center_north) == 15.0 and float(surface.center_east) == 0.0 and float(surface.length_east_west) == 100.0 and float(surface.width_north_south) == 12.0
	return false

## RC-TRACK: the circuit's solid dressing as scalar NED boxes for the aircraft collision world.
## Placements repeat vehicles/ground/track_furniture.gd, track_service_detail.gd and the view's tyre stacks;
## test_rc_track_flight.gd checks every rendered node against this list. Sizes are the measured source
## bounds times the render scale (billboardLow 1.0 x 0.69 x 0.476 m at 1.35; utility_box_01 0.52 x 1.12 x
## 0.432 m at 0.6; barrier tape 3.35 x 1.0 x 0.35 m; old tyre 0.6 m across, 0.165 m per layer).
## Each record: {id, part, north, east, up (box base above the datum), width (local x), height, length
## (local z), heading_deg (collision_world.gd box heading), response, damage_profile}.
const TYRE_STACKS := [
	{"east": -17.0, "north": 34.5, "count": 3, "yaw": 0.25},
	{"east": 3.4, "north": 34.9, "count": 2, "yaw": -0.32},
	{"east": -21.8, "north": 45.0, "count": 3, "yaw": 0.68},
]
const EIGHT_TYRES := [
	{"east": -12.0, "north": 42.7, "count": 3, "yaw": 0.25},
	{"east": 12.0, "north": 36.5, "count": 2, "yaw": -0.32},
	{"east": 0.0, "north": 32.8, "count": 3, "yaw": 0.68},
]
const TYRE_DIAMETER_M := 0.6
const TYRE_LAYER_M := 0.165


static func tyre_stacks(track: Dictionary) -> Array:
	return EIGHT_TYRES if is_eight(track) else TYRE_STACKS


## Timing heads straddle the approach, clear of the start grid and access apron.
static func timing_post_ne(track: Dictionary, side: float) -> PackedFloat64Array:
	var offset := side * (float(track.lane_width_m) * 0.5 + 0.72)
	var cn := float(track.center_north_m)
	var ce := float(track.center_east_m)
	var length := float(track.half_straight_m)
	var radius := float(track.radius_m)
	if is_eight(track):
		var sine := radius / length
		var cosine := sqrt(1.0 - sine * sine)
		return PackedFloat64Array([cn - 8.55 * sine + offset * cosine, ce - 8.55 * cosine - offset * sine])
	return PackedFloat64Array([cn - radius + offset, ce - length + 5.9])


## Local X points southeast along the bridge. The slab and wheel stops
## have the same oriented dimensions for display, aircraft and cars.
static func bridge_parts(track: Dictionary) -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	if not track.has("bridge"): return parts
	var b: Dictionary = track.bridge
	var top := float(track.pad_height_m) + float(b.rise_m)
	var half_width := float(track.lane_width_m) * 0.5
	var sine := float(track.radius_m) / float(track.half_straight_m)
	var cosine := sqrt(1.0 - sine * sine)
	var heading := rad_to_deg(M.asin_(sine))
	var span := 2.0 * float(b.half_span_m)
	var curb_width := 0.12
	parts.append(_dressing_box("bridge:deck", "bridge_deck", track.center_north_m, track.center_east_m,
		top - b.thickness_m, span, b.thickness_m, (half_width + curb_width) * 2.0, heading, "hard_terminal", "metal"))
	for side: float in [-1.0, 1.0]:
		var offset := (half_width + curb_width * 0.5) * side
		parts.append(_dressing_box("bridge:" + ("south" if side < 0.0 else "north"), "bridge_curb",
			track.center_north_m + cosine * offset, track.center_east_m + sine * offset,
			top, span, b.curb_m, curb_width, heading, "hard_terminal", "metal"))
	return parts


static func dressing(track: Dictionary) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	if track.is_empty():
		return items
	items.append_array(bridge_parts(track))
	for wall: Dictionary in track.walls:
		items.append(_dressing_box("wall:" + str(wall.id), "barrier",
			(float(wall.north_min_m) + float(wall.north_max_m)) * 0.5, (float(wall.east_min_m) + float(wall.east_max_m)) * 0.5,
			float(wall.bottom_up_m), float(wall.east_max_m) - float(wall.east_min_m), float(wall.top_up_m) - float(wall.bottom_up_m),
			float(wall.north_max_m) - float(wall.north_min_m), 0.0, "hard_terminal", "masonry"))
	var stacks := tyre_stacks(track)
	for index: int in stacks.size():
		var stack: Dictionary = stacks[index]
		items.append(_dressing_box("tyres:%02d" % index, "tyre_stack", float(stack.north), float(stack.east), 0.0,
			TYRE_DIAMETER_M, TYRE_LAYER_M * float(stack.count), TYRE_DIAMETER_M, 0.0, "frangible_impulse", "none"))
	# Older flight recordings still own the four board contacts.
	if not is_eight(track):
		var access: Dictionary = track.access
		var signs := [
			["access", float(access.east_m) - float(access.width_m) * 0.5 - float(track.shoulder_m) - 1.0, float(access.north_min_m) + 0.6, 0.0],
			["jumps", 1.0, 35.25, -PI * 0.5],
			["slalom", 21.9, 45.0, -PI * 0.5],
			["rollers", 0.0, 55.1, PI * 0.5],
		]
		for sign: Array in signs:
			# A render yaw about +Y turns the board's local x toward NED (sin yaw, cos yaw): box heading -yaw.
			items.append(_dressing_box("sign:" + str(sign[0]), "sign", float(sign[2]), float(sign[1]), 0.0,
				1.35, 0.93, 0.64, rad_to_deg(-float(sign[3])), "hard_terminal", "metal"))
	var ce := float(track.center_east_m)
	var cn := float(track.center_north_m)
	var radius := float(track.radius_m)
	var clear_half := float(track.lane_width_m) * 0.5 + float(track.shoulder_m)
	for side: float in [-1.0, 1.0]:
		var post := timing_post_ne(track, side)
		items.append(_dressing_box("timing_post:%s" % ("south" if side < 0.0 else "north"), "timing_post",
			post[0], post[1], 0.0,
			0.16, 0.61, 0.16, 0.0, "hard_terminal", "metal"))
	items.append(_dressing_box("tape:south", "tape", cn - radius - clear_half - 2.3, ce + 12.0, 0.0,
		3.35, 1.0, 0.35, 0.0, "frangible_impulse", "none"))
	items.append(_dressing_box("tape:north", "tape", cn + radius + clear_half + 2.5, ce - 8.0, 0.0,
		3.35, 1.0, 0.35, 0.0, "frangible_impulse", "none"))
	items.append(_dressing_box("cabinet", "cabinet", cn - radius - clear_half - 1.5, ce - float(track.half_straight_m) + 10.0, 0.0,
		0.312, 0.672, 0.259, 0.0, "hard_terminal", "metal"))
	return items


static func _dressing_box(id: String, part: String, north: float, east: float, up: float, width: float,
		height: float, length: float, heading_deg: float, response: String, damage_profile: String) -> Dictionary:
	return {id = "rc_track:" + id, part = part, north = north, east = east, up = up, width = width, height = height,
		length = length, heading_deg = heading_deg, response = response, damage_profile = damage_profile}


## Conservative [north_min, north_max, east_min, east_max] (m) outside which sample() is exactly zero.
static func bounds_ne(track: Dictionary) -> PackedFloat64Array:
	var shoulder := float(track.shoulder_m)
	var half := float(track.lane_width_m) * 0.5
	var reach := float(track.half_straight_m) + float(track.radius_m) + half + shoulder
	var technical := float(track.technical_width_m) * 0.5 + shoulder
	var extra := maxf(0.0, float(track.get("relief_margin_m", shoulder)) - shoulder)
	reach += extra
	var north_max := maxf(float(track.center_north_m) + float(track.radius_m) + half + shoulder + extra,
		float(track.center_north_m) + technical)
	north_max = maxf(north_max, float(track.access.north_max_m) + shoulder)
	return PackedFloat64Array([float(track.access.north_min_m) - shoulder, north_max,
		float(track.center_east_m) - reach, float(track.center_east_m) + reach])


## Upper bound of the additive elevation (m): the pad, the bank, the mound cap and every ramp and roller stacked.
## Contact broadphases add it to the field's own bound, so it must never be below the true maximum.
static func max_height_m(track: Dictionary) -> float:
	if track.is_empty():
		return 0.0
	var bound := float(track.pad_height_m) + float(track.bank_height_m) + float(track.get("east_lip_m", 0.0)) \
		+ float(track.get("mound_cap_m", 0.0))
	for group in ["ramps", "rollers"]:
		for ramp: Dictionary in track[group]:
			bound += float(ramp.height_m)
	return bound


## A validated field terrain sample [height_up, dh/dn, dh/de] with the circuit added, as a new
## [height_up, dh/dn, dh/de, dirt coverage]. Same arithmetic as AirfieldCourse.sample, so the
## ground-vehicle course, the aircraft wheels and the rendered dirt agree exactly.
static func composed(terrain: PackedFloat64Array, track: Dictionary, north: float, east: float) -> PackedFloat64Array:
	var overlay := sample(track, north, east)
	return PackedFloat64Array([terrain[0] + float(overlay.height_m), terrain[1] + float(overlay.dn),
		terrain[2] + float(overlay.de), float(overlay.coverage)])


static func surface_factors_are_valid(track: Dictionary) -> bool:
	return _number(track.get("mu")) and _number(track.get("rolling")) \
		and float(track.mu) > 0.0 and float(track.mu) <= 2.0 \
		and float(track.rolling) >= 0.0 and float(track.rolling) <= 20.0


## Tyre friction and rolling factors on the dirt, in the field surface table's units (ground_surfaces.gd).
## The course uses mu absolutely over dry pavement; the aircraft table scales its gear's own coefficients.
static func surface_factors(track: Dictionary) -> PackedFloat64Array:
	return PackedFloat64Array([float(track.mu) / DRY_PAVEMENT_MU, float(track.rolling)])


## Session identity of an installed circuit: its id and the SHA-256 of its normalized definition.
static func identity(track: Dictionary) -> String:
	if track.is_empty():
		return ""
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(var_to_bytes(track))
	return "%s:%s" % [str(track.id), hash.finish().hex_encode()]


## Returns additive elevation and its exact partial derivatives, plus the dirt coverage mask.
static func sample(track: Dictionary, north: float, east: float) -> Dictionary:
	if track.is_empty():
		return {"height_m": 0.0, "dn": 0.0, "de": 0.0, "coverage": 0.0, "feature_id": ""}
	var n := north - float(track.center_north_m)
	var e := east - float(track.center_east_m)
	var length := float(track.half_straight_m)
	var radius := float(track.radius_m)
	var half := float(track.lane_width_m) * 0.5
	var shoulder := float(track.shoulder_m)
	# Grassed relief can reach beyond the dirt shoulder. Coverage still ends there.
	var skirt := maxf(shoulder, float(track.get("relief_margin_m", 0.0)))
	if absf(e) > length + radius + half + skirt or north < float(track.access.north_min_m) - shoulder or absf(n) > radius + half + skirt and north > float(track.center_north_m):
		return {"height_m": 0.0, "dn": 0.0, "de": 0.0, "coverage": 0.0, "feature_id": ""}
	# Reflect the two lobes into one quadrant. The two diagonals are the
	# internal common tangents of the end circles. Distance and its gradient
	# agree exactly where a tangent meets the banked arc.
	var eight := is_eight(track)
	var sine := radius / length if eight else 0.0
	var cosine := sqrt(1.0 - sine * sine) if eight else 1.0
	var lateral: float
	var radial_n: float
	var radial_e: float
	if eight and absf(e) * cosine + absf(n) * sine < length * cosine:
		lateral = absf(n) * cosine - absf(e) * sine
		radial_n = signf(n) * cosine
		radial_e = -signf(e) * sine
	else:
		var excess_e := absf(e) - length if eight else e - clampf(e, -length, length)
		var distance := sqrt(n * n + excess_e * excess_e)
		radial_n = n / distance if distance > 1e-12 else 0.0
		radial_e = excess_e / distance if distance > 1e-12 else 0.0
		if eight: radial_e *= signf(e)
		lateral = distance - radius
	var strip := _band(lateral, half, shoulder)
	var coverage := strip[0]
	var cn := strip[1] * radial_n
	var ce := strip[1] * radial_e
	var feature := "dirt_loop" if coverage > 0.0 else ""
	# Coverage masks are bounded by one and only a strict increase wins.
	# Preserve tie precedence and slopes without evaluating losing masks.
	if eight and coverage < 1.0:
		# Union at grade, with no double pad or sharp ridge between shoulders.
		var other := _band(absf(n) * cosine + absf(e) * sine, half, shoulder)
		if other[0] > 0.0:
			cn = cn * (1.0 - other[0]) + (1.0 - coverage) * other[1] * cosine * signf(n)
			ce = ce * (1.0 - other[0]) + (1.0 - coverage) * other[1] * sine * signf(e)
			coverage += (1.0 - coverage) * other[0]
			feature = "dirt_loop"
	elif coverage < 1.0:
		var technical_n := _band(n, float(track.technical_width_m) * 0.5, shoulder)
		var technical_e := _band(e, length + radius, shoulder)
		var technical := technical_n[0] * technical_e[0]
		if technical > coverage:
			coverage = technical
			cn = technical_n[1] * technical_e[0]
			ce = technical_n[0] * technical_e[1]
			feature = "wall_slalom"
	if coverage < 1.0:
		var access: Dictionary = track.access
		var access_n := _band(north - (float(access.north_min_m) + float(access.north_max_m)) * 0.5, (float(access.north_max_m) - float(access.north_min_m)) * 0.5, shoulder)
		var access_e := _band(east - float(access.east_m), float(access.width_m) * 0.5, shoulder)
		var access_mask := access_n[0] * access_e[0]
		if access_mask > coverage:
			coverage = access_mask
			cn = access_n[1] * access_e[0]
			ce = access_n[0] * access_e[1]
			feature = "access"
	var height := float(track.pad_height_m) * coverage
	var dn := float(track.pad_height_m) * cn
	var de := float(track.pad_height_m) * ce
	var turn_t := (absf(e) - (length - 2.0)) / 3.5
	var turn_value := 0.0
	var turn_slope := 0.0
	if turn_t <= 0.0:
		turn_value = 0.0
		turn_slope = 0.0
	elif turn_t >= 1.0:
		turn_value = 1.0
		turn_slope = 0.0
	else:
		turn_value = turn_t * turn_t * (3.0 - 2.0 * turn_t)
		turn_slope = 6.0 * turn_t * (1.0 - turn_t)
	var turn_e := turn_slope * signf(e) / 3.5
	var across := clampf((lateral + half) / (2.0 * half), 0.0, 1.0)
	var across_d := 1.0 / (2.0 * half) if lateral > -half and lateral < half else 0.0
	var bank_slope := 0.0
	var bank_shape_value := 0.0
	if across <= 0.0:
		bank_shape_value = 0.0
		bank_slope = 0.0
	elif across >= 1.0:
		bank_shape_value = 1.0
		bank_slope = 0.0
	else:
		bank_shape_value = across * across * (3.0 - 2.0 * across)
		bank_slope = 6.0 * across * (1.0 - across)
	var bank := float(track.bank_height_m) * bank_shape_value
	var bank_d := float(track.bank_height_m) * bank_slope * across_d
	# The east berm rises sharply outside the centreline. Zero slope at
	# both joins leaves the original inside line and shoulder falloff intact.
	if e > 0.0 and across > 0.5 and track.has("east_lip_m"):
		var lip := 2.0 * across - 1.0
		var rise := float(track.east_lip_m)
		bank += rise * lip * lip * (3.0 - 2.0 * lip)
		bank_d += rise * 12.0 * lip * (1.0 - lip) * across_d
	# The outer embankment settles over its own, longer run than the dirt feather.
	var back := strip
	if lateral > half and track.has("berm_back_m"):
		back = _band(lateral, half, float(track.berm_back_m))
	height += bank * turn_value * back[0]
	dn += turn_value * (bank_d * back[0] + bank * back[1]) * radial_n
	de += turn_value * (bank_d * back[0] + bank * back[1]) * radial_e + bank * turn_e * back[0]
	if turn_value * strip[0] > 0.05: feature = "banked_turn"
	for group in ["ramps", "rollers"]:
		for ramp: Dictionary in track[group]:
			# Same _ramp arithmetic, without a temporary packed array for every
			# distant obstacle. Keep the exact zero test before cross-band work.
			var delta_e := east - float(ramp.east_m)
			var delta_n := north - float(ramp.north_m)
			var slope := float(ramp.diagonal) * sine if eight else 0.0
			var offset := delta_e * cosine + delta_n * slope if eight else delta_e
			var deck := float(ramp.deck_m)
			var along_value := 0.0
			var along_slope := 0.0
			if offset < -deck * 0.5:
				var approach := float(ramp.approach_m)
				var t := (offset + deck * 0.5 + approach) / approach
				if t <= 0.0: continue
				if t >= 1.0:
					along_value = 1.0
				else:
					along_value = t * t * (3.0 - 2.0 * t)
					along_slope = 6.0 * t * (1.0 - t) / approach
			else:
				var descent := float(ramp.descent_m)
				var t := (offset - deck * 0.5) / descent
				var down_slope := 0.0
				if t >= 1.0: continue
				if t <= 0.0:
					along_value = 1.0
				else:
					along_value = 1.0 - t * t * (3.0 - 2.0 * t)
					down_slope = 6.0 * t * (1.0 - t)
				# Negate the runtime value to preserve the original signed zero.
				along_slope = -down_slope / descent
			if along_value == 0.0: continue
			var cross := _band(delta_n * cosine - delta_e * slope if eight else delta_n, float(ramp.width_m) * 0.5, shoulder)
			var h := float(ramp.height_m)
			height += h * along_value * cross[0]
			var along_n := h * along_slope * cross[0]
			var across_n := h * along_value * cross[1]
			dn += along_n * slope + across_n * cosine if eight else across_n
			de += along_n * cosine - across_n * slope if eight else along_n
			if cross[0] > 0.0: feature = str(ramp.id)
	if track.has("mounds"):
		var mound := _mound_sample(track, north, east)
		height += mound[0]
		dn += mound[1]
		de += mound[2]
	return {"height_m": height, "dn": dn, "de": de, "coverage": coverage, "feature_id": feature}


## Conservative height envelope over a north/east square. Interval extrema of
## the nonnegative factors bound their products even when their maxima differ.
## Flat decks stay exact; a global slope bound becomes costly near grazing.
## Footprint clipping can only reduce this uncut sum, including custom features.
static func height_upper_bound(track: Dictionary, north: float, east: float, reach: float) -> float:
	if track.is_empty(): return 0.0
	var n: float = north - float(track.center_north_m)
	var e: float = east - float(track.center_east_m)
	var length: float = float(track.half_straight_m)
	var radius: float = float(track.radius_m)
	var half: float = float(track.lane_width_m) * 0.5
	var shoulder: float = float(track.shoulder_m)
	var skirt: float = maxf(shoulder, float(track.get("relief_margin_m", 0.0)))
	if absf(e) - reach > length + radius + half + skirt \
			or north + reach < float(track.access.north_min_m) - shoulder \
			or n - reach > radius + half + skirt:
		return 0.0
	if is_eight(track):
		return _eight_upper(track, north, east, reach, n, e, length, radius, half, shoulder)
	var minimum_n: float = maxf(0.0, absf(n) - reach)
	var minimum_e: float = maxf(0.0, absf(e) - reach - length)
	var maximum_n: float = absf(n) + reach
	var maximum_e: float = maxf(0.0, absf(e) + reach - length)
	var distance_low: float = sqrt(minimum_n * minimum_n + minimum_e * minimum_e)
	var distance_high: float = sqrt(maximum_n * maximum_n + maximum_e * maximum_e)
	var lateral_distance: float = maxf(0.0, maxf(distance_low - radius, radius - distance_high))
	var strip: float = _band(lateral_distance, half, shoulder)[0]
	var technical: float = _band(maxf(0.0, absf(n) - reach), float(track.technical_width_m) * 0.5, shoulder)[0] \
		* _band(maxf(0.0, absf(e) - reach), length + radius, shoulder)[0]
	var access: Dictionary = track.access
	var access_n: float = north - (float(access.north_min_m) + float(access.north_max_m)) * 0.5
	var access_e: float = east - float(access.east_m)
	var access_upper: float = _band(maxf(0.0, absf(access_n) - reach), (float(access.north_max_m) - float(access.north_min_m)) * 0.5, shoulder)[0] \
		* _band(maxf(0.0, absf(access_e) - reach), float(access.width_m) * 0.5, shoulder)[0]
	var height: float = float(track.pad_height_m) * maxf(strip, maxf(technical, access_upper))
	var across: float = clampf((distance_high - radius + half) / (2.0 * half), 0.0, 1.0)
	var turn: float = clampf((absf(e) + reach - (length - 2.0)) / 3.5, 0.0, 1.0)
	height += float(track.bank_height_m) * (across * across * (3.0 - 2.0 * across)) \
		* (turn * turn * (3.0 - 2.0 * turn)) * strip
	for group in ["ramps", "rollers"]:
		for ramp: Dictionary in track[group]:
			var offset: float = east - float(ramp.east_m)
			var nearest: float = signf(offset) * maxf(0.0, absf(offset) - reach)
			var along: float = _ramp(nearest, float(ramp.approach_m), float(ramp.deck_m), float(ramp.descent_m))[0]
			if along == 0.0: continue
			var cross: float = _band(maxf(0.0, absf(north - float(ramp.north_m)) - reach), float(ramp.width_m) * 0.5, shoulder)[0]
			height += float(ramp.height_m) * along * cross
	return height


## Folded tangent/arc distance is continuous with unit gradient on each
## piece. Enclose a query square by its circumcircle. The two ramp axes
## instead use the exact projection of the square onto each diagonal.
static func _eight_upper(track: Dictionary, north: float, east: float, reach: float,
		n: float, e: float, length: float, radius: float, half: float, shoulder: float) -> float:
	var sine := radius / length
	var cosine := sqrt(1.0 - sine * sine)
	var lateral := absf(n) * cosine - absf(e) * sine
	if absf(e) * cosine + absf(n) * sine >= length * cosine:
		var excess := absf(e) - length
		lateral = sqrt(n * n + excess * excess) - radius
	var buffer := sqrt(2.0) * reach
	var strip := _band(maxf(0.0, absf(lateral) - buffer), half, shoulder)[0]
	var projected := (sine + cosine) * reach
	var other := _band(maxf(0.0, absf(n) * cosine + absf(e) * sine - projected), half, shoulder)[0]
	var access: Dictionary = track.access
	var an := north - (float(access.north_min_m) + float(access.north_max_m)) * 0.5
	var access_upper := _band(maxf(0.0, absf(an) - reach), (float(access.north_max_m) - float(access.north_min_m)) * 0.5, shoulder)[0] \
		* _band(maxf(0.0, absf(east - float(access.east_m)) - reach), float(access.width_m) * 0.5, shoulder)[0]
	var height := float(track.pad_height_m) * maxf(strip + (1.0 - strip) * other, access_upper)
	var across := clampf((lateral + buffer + half) / (2.0 * half), 0.0, 1.0)
	var turn := clampf((absf(e) + reach - (length - 2.0)) / 3.5, 0.0, 1.0)
	var bank := float(track.bank_height_m) * (across * across * (3.0 - 2.0 * across))
	if e + reach > 0.0 and across > 0.5:
		var lip := 2.0 * across - 1.0
		bank += float(track.get("east_lip_m", 0.0)) * lip * lip * (3.0 - 2.0 * lip)
	var back := strip
	if track.has("berm_back_m"):
		back = _band(maxf(0.0, absf(lateral) - buffer), half, float(track.berm_back_m))[0]
	height += bank * (turn * turn * (3.0 - 2.0 * turn)) * back
	for mound: Dictionary in track.get("mounds", []):
		# Project the square's circumcircle onto the ellipse axes.
		var mn := north - float(mound.north_m)
		var me := east - float(mound.east_m)
		var a := maxf(0.0, absf(mn * float(mound.dir_north) + me * float(mound.dir_east)) - buffer) / float(mound.along_m)
		var b := maxf(0.0, absf(me * float(mound.dir_north) - mn * float(mound.dir_east)) - buffer) / float(mound.across_m)
		var fall := maxf(0.0, 1.0 - a * a - b * b)
		height += float(mound.height_m) * fall * fall
	for group in ["ramps", "rollers"]:
		for ramp: Dictionary in track[group]:
			var slope := float(ramp.diagonal) * sine
			var delta_n := north - float(ramp.north_m)
			var delta_e := east - float(ramp.east_m)
			var offset := delta_e * cosine + delta_n * slope
			var nearest := signf(offset) * maxf(0.0, absf(offset) - projected)
			var along := _ramp(nearest, float(ramp.approach_m), float(ramp.deck_m), float(ramp.descent_m))[0]
			if along == 0.0: continue
			var lateral_offset := delta_n * cosine - delta_e * slope
			var cross := _band(maxf(0.0, absf(lateral_offset) - projected), float(ramp.width_m) * 0.5, shoulder)[0]
			height += float(ramp.height_m) * along * cross
	return height


## The first four values enclose all expanded walls. Each following group of four
## holds one wall's exact inclusive limits in the frozen course's authored order.
static func wall_query_bounds(track: Dictionary) -> PackedFloat64Array:
	var bounds := PackedFloat64Array([INF, -INF, INF, -INF])
	var walls: Variant = track.get("walls", [])
	if typeof(walls) != TYPE_ARRAY: return PackedFloat64Array()
	for wall in walls:
		if typeof(wall) != TYPE_DICTIONARY: return PackedFloat64Array()
		for key in ["north_min_m", "north_max_m", "east_min_m", "east_max_m"]:
			if not _number(wall.get(key)): return PackedFloat64Array()
		var lo_n := float(wall.north_min_m) - WALL_QUERY_MARGIN_M
		var hi_n := float(wall.north_max_m) + WALL_QUERY_MARGIN_M
		var lo_e := float(wall.east_min_m) - WALL_QUERY_MARGIN_M
		var hi_e := float(wall.east_max_m) + WALL_QUERY_MARGIN_M
		bounds[0] = minf(bounds[0], lo_n)
		bounds[1] = maxf(bounds[1], hi_n)
		bounds[2] = minf(bounds[2], lo_e)
		bounds[3] = maxf(bounds[3], hi_e)
		bounds.append_array(PackedFloat64Array([lo_n, hi_n, lo_e, hi_e]))
	return bounds


static func nearby_walls(track: Dictionary, north: float, east: float,
		bounds := PackedFloat64Array()) -> Array:
	var result: Array = []
	if not bounds.is_empty():
		if north < bounds[0] or north > bounds[1] or east < bounds[2] or east > bounds[3]:
			return result
		for i in range(4, bounds.size(), 4):
			if north >= bounds[i] and north <= bounds[i + 1] and east >= bounds[i + 2] and east <= bounds[i + 3]:
				result.append(track.walls[(i >> 2) - 1])
		return result
	for wall: Dictionary in track.get("walls", []):
		if north >= float(wall.north_min_m) - WALL_QUERY_MARGIN_M and north <= float(wall.north_max_m) + WALL_QUERY_MARGIN_M \
				and east >= float(wall.east_min_m) - WALL_QUERY_MARGIN_M and east <= float(wall.east_max_m) + WALL_QUERY_MARGIN_M:
			result.append(wall)
	return result

static func _band(offset: float, half: float, shoulder: float) -> PackedFloat64Array:
	var edge_t := (absf(offset) - half) / shoulder
	var edge_value := 0.0
	var edge_slope := 0.0
	if edge_t <= 0.0:
		edge_value = 0.0
		edge_slope = 0.0
	elif edge_t >= 1.0:
		edge_value = 1.0
		edge_slope = 0.0
	else:
		edge_value = edge_t * edge_t * (3.0 - 2.0 * edge_t)
		edge_slope = 6.0 * edge_t * (1.0 - edge_t)
	return PackedFloat64Array([1.0 - edge_value, -edge_slope * signf(offset) / shoulder])

static func _ramp(offset: float, approach: float, deck: float, descent: float) -> PackedFloat64Array:
	if offset < -deck * 0.5:
		var up_t := (offset + deck * 0.5 + approach) / approach
		var up_value := 0.0
		var up_slope := 0.0
		if up_t <= 0.0:
			up_value = 0.0
			up_slope = 0.0
		elif up_t >= 1.0:
			up_value = 1.0
			up_slope = 0.0
		else:
			up_value = up_t * up_t * (3.0 - 2.0 * up_t)
			up_slope = 6.0 * up_t * (1.0 - up_t)
		return PackedFloat64Array([up_value, up_slope / approach])
	var down_t := (offset - deck * 0.5) / descent
	var down_value := 0.0
	var down_slope := 0.0
	if down_t <= 0.0:
		down_value = 0.0
		down_slope = 0.0
	elif down_t >= 1.0:
		down_value = 1.0
		down_slope = 0.0
	else:
		down_value = down_t * down_t * (3.0 - 2.0 * down_t)
		down_slope = 6.0 * down_t * (1.0 - down_t)
	return PackedFloat64Array([1.0 - down_value, -down_slope / descent])

static func _number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))
