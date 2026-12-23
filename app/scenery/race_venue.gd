## DR-42: the club's drone race ground, front right of the pilot station, as permanent field scenery.
## One record per visit ({version, gates}) travels inside the club installation record (club_pits.gd), so the
## collision inventory, the drawn field and every flight log rebuild the same place without a second channel.
## `gates` is false for the FPV quad: its session adds the selected course's gates as race solids itself.
##
## data/race/venue.json names the course and places the props. A prop's solid boxes are listed here in its own frame
## and follow tools/scenery/race_venue/build_props.py. A layout change that moves a solid needs a new record version;
## keep the old file for its recorded flights.
##
## Precedence: --race_venue=<on|off> after --, then OPENRC_RACE_VENUE, then on for player visits and direct play.
## Traces, captures and tests stay without it unless asked explicitly.
extends RefCounted

const Track := preload("res://sim/race/track.gd")
const GroundSurfaces := preload("res://physics/ground_surfaces.gd")
const GroundTerrain := preload("res://physics/ground_terrain.gd")
const RcTrackOption := preload("res://scenery/rc_track_option.gd")

const FORMAT := "openrc-race-venue v1"
const RECORD_VERSION := 1
const PATHS := {1: "res://data/race/venue.json"}
const PINNED_LAUNCHES: Array[String] = ["trace", "native-qualification", "flight-log-cli"]
const PROP_KEYS: Array[String] = ["id", "kind", "north_m", "east_m", "heading_deg"]

const HARD := "hard_terminal"
const FRAME := "frangible_impulse"
const LIGHT := "light_airframe_impulse"
const SOFT := "soft_foliage_impulse"

## kind -> [[part, centre x, centre up, centre z, size x, size up, size z, response class, damage profile]].
## Prop frame: x right, z backward (the heading looks along -z), origin on the ground.
const SOLIDS := {
	"start_arch": [
		["tower_left", -3.35, 2.61, 0.0, 0.40, 5.22, 0.42, HARD, "metal"],
		["tower_right", 3.35, 2.61, 0.0, 0.40, 5.22, 0.42, HARD, "metal"],
		["base_left", -3.35, 0.13, 0.0, 0.95, 0.26, 0.95, HARD, "none"],
		["base_right", 3.35, 0.13, 0.0, 0.95, 0.26, 0.95, HARD, "none"],
		["beam", 0.0, 5.05, 0.0, 7.05, 0.40, 0.42, HARD, "metal"],
		["banner", 0.0, 4.46, 0.0, 5.50, 0.72, 0.08, LIGHT, "none"],
		["lamp_left", -1.9, 5.13, 0.0, 0.40, 0.32, 0.84, FRAME, "metal"],
		["lamp_right", 1.9, 5.13, 0.0, 0.40, 0.32, 0.84, FRAME, "metal"],
	],
	"turn_pylon_a": [
		["lower", 0.0, 0.43, 0.0, 0.94, 0.86, 0.94, LIGHT, "none"],
		["middle", 0.0, 1.29, 0.0, 0.76, 0.86, 0.76, LIGHT, "none"],
		["upper", 0.0, 2.15, 0.0, 0.40, 0.86, 0.40, LIGHT, "none"],
		["blower", 0.62, 0.13, 0.0, 0.24, 0.26, 0.30, FRAME, "none"],
	],
	"race_tent": [
		["leg_nw", -1.46, 1.05, -1.46, 0.06, 2.10, 0.06, FRAME, "metal"],
		["leg_ne", 1.46, 1.05, -1.46, 0.06, 2.10, 0.06, FRAME, "metal"],
		["leg_sw", -1.46, 1.05, 1.46, 0.06, 2.10, 0.06, FRAME, "metal"],
		["leg_se", 1.46, 1.05, 1.46, 0.06, 2.10, 0.06, FRAME, "metal"],
		["canopy_eave", 0.0, 2.15, 0.0, 3.12, 0.60, 3.12, LIGHT, "none"],
		["canopy_peak", 0.0, 2.70, 0.0, 1.50, 0.50, 1.50, LIGHT, "none"],
		["desk", 0.0, 0.60, -0.78, 2.02, 1.20, 0.72, FRAME, "none"],
		["receiver_mast", 1.30, 1.70, -1.30, 0.14, 3.40, 0.16, FRAME, "metal"],
	],
	"pilot_row": [
		["chairs", 0.0, 0.45, 0.0, 3.90, 0.90, 0.60, LIGHT, "none"],
		["case", 2.35, 0.29, -0.1, 0.64, 0.58, 0.44, FRAME, "none"],
	],
	"course_board": [
		["frame_left", -1.62, 1.48, 0.0, 0.26, 2.96, 0.26, HARD, "metal"],
		["frame_right", 1.62, 1.48, 0.0, 0.26, 2.96, 0.26, HARD, "metal"],
		["screen", 0.0, 2.02, 0.0, 2.96, 1.74, 0.18, HARD, "metal"],
		["foot_left", -1.62, 0.12, 0.25, 0.55, 0.24, 1.55, FRAME, "none"],
		["foot_right", 1.62, 0.12, 0.25, 0.55, 0.24, 1.55, FRAME, "none"],
	],
	"light_mast": [
		["pole", 0.0, 3.2, 0.0, 0.14, 6.40, 0.14, HARD, "metal"],
		["heads", 0.0, 6.50, -0.08, 1.76, 0.38, 0.32, FRAME, "metal"],
		["tripod", 0.0, 0.30, 0.0, 1.20, 0.60, 1.20, FRAME, "metal"],
	],
	"feather_flag_a": [
		["pole", 0.0, 1.50, 0.0, 0.05, 3.00, 0.05, LIGHT, "none"],
		["sail", 0.35, 1.80, 0.0, 0.68, 2.70, 0.10, SOFT, "none"],
		["base", 0.0, 0.05, 0.0, 0.48, 0.10, 0.48, FRAME, "none"],
	],
	"net_bay": [
		["post_left", -2.5, 1.35, 0.0, 0.06, 2.70, 0.06, FRAME, "metal"],
		["post_right", 2.5, 1.35, 0.0, 0.06, 2.70, 0.06, FRAME, "metal"],
		["net", 0.0, 1.36, 0.0, 5.00, 2.58, 0.04, LIGHT, "none"],
	],
	"power_set": [
		["generator", 0.0, 0.31, 0.0, 0.58, 0.62, 0.48, HARD, "none"],
		["cases", 1.04, 0.42, 0.0, 0.80, 0.84, 0.52, FRAME, "none"],
	],
	"launch_block": [["block", 0.0, 0.10, 0.0, 0.50, 0.21, 0.50, FRAME, "none"]],
	"cone": [["cone", 0.0, 0.20, 0.0, 0.22, 0.40, 0.22, SOFT, "none"]],
}
## Props that differ only in colour share their solids.
const SAME_SOLIDS := {"turn_pylon_b": "turn_pylon_a", "feather_flag_b": "feather_flag_a"}

## Mown width of the racing line and the worn walkway (m).
const LINE_WIDTH_M := 3.4
const TRAIL_WIDTH_M := 1.6
const LINE_SEGMENTS := 6

static var _cache := {}


## Is the venue part of this visit's installation? `visit` says that the app root started one.
static func wanted(launch: Dictionary, visit: bool, pinned_mac: bool) -> bool:
	var requested := str(launch.get("race_venue", OS.get_environment("OPENRC_RACE_VENUE"))).strip_edges().to_lower()
	if requested in ["on", "off"]:
		return requested == "on"
	for key: String in PINNED_LAUNCHES:
		if launch.has(key):
			return false
	# The RC circuit already keeps the pinned native inventory out of the flight; without it that inventory stays exact.
	if pinned_mac and RcTrackOption.preference() == "off":
		return false
	return visit or (not OS.get_cmdline_args().has("--script") and RcTrackOption.direct_play(OS.get_cmdline_user_args()))


static func record(gates := true) -> Dictionary:
	return {version = RECORD_VERSION, gates = gates}


static func valid(value: Variant) -> bool:
	# A flight log's JSON gives the version back as a float.
	return typeof(value) == TYPE_DICTIONARY and value.size() == 2 and typeof(value.get("gates")) == TYPE_BOOL \
		and typeof(value.get("version")) in [TYPE_INT, TYPE_FLOAT] and value.version == int(value.version) \
		and PATHS.has(int(value.version))


## {ok, errors, venue}: the checked layout for a record version. `venue.track` is the loaded course.
static func load_version(version: int = RECORD_VERSION) -> Dictionary:
	if _cache.has(version):
		return _cache[version]
	var result := _load(str(PATHS.get(version, "")))
	if result.ok:
		_cache[version] = result
	return result


static func _load(path: String) -> Dictionary:
	var errors := PackedStringArray()
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(raw) != TYPE_DICTIONARY or raw.get("format") != FORMAT or typeof(raw.get("props")) != TYPE_ARRAY \
			or typeof(raw.get("course")) != TYPE_STRING or typeof(raw.get("trail")) != TYPE_ARRAY:
		return {ok = false, errors = PackedStringArray(["%s: not an %s document" % [path, FORMAT]]), venue = {}}
	var ids := {}
	for prop: Variant in raw.props:
		if typeof(prop) != TYPE_DICTIONARY or not prop.has_all(PROP_KEYS) or prop.size() != PROP_KEYS.size():
			errors.append("%s: a prop needs exactly %s" % [path, ", ".join(PROP_KEYS)])
			continue
		if ids.has(prop.id) or parts(str(prop.kind)).is_empty():
			errors.append("%s: prop '%s' repeats an id or has an unknown kind" % [path, str(prop.id)])
		for key: String in ["north_m", "east_m", "heading_deg"]:
			if typeof(prop[key]) != TYPE_FLOAT or not is_finite(prop[key]):
				errors.append("%s: prop '%s' has no finite %s" % [path, str(prop.id), key])
		ids[prop.id] = true
	for point: Variant in raw.trail:
		if typeof(point) != TYPE_ARRAY or point.size() != 2 or typeof(point[0]) != TYPE_FLOAT or typeof(point[1]) != TYPE_FLOAT:
			errors.append("%s: a trail point is [north, east]" % path)
	var track: Dictionary = Track.load_file(str(raw.course))
	errors.append_array(track.errors)
	if not errors.is_empty():
		return {ok = false, errors = errors, venue = {}}
	return {ok = true, errors = errors, venue = {id = str(raw.id), props = raw.props, trail = raw.trail, track = track.track}}


static func parts(kind: String) -> Array:
	return SOLIDS.get(SAME_SOLIDS.get(kind, kind), [])


## {ok, errors, course}: the venue's course resolved on `field` exactly as a race session resolves it.
static func course(venue: Dictionary, field: Dictionary) -> Dictionary:
	var ground := ground_height(field)
	if not ground.is_valid():
		return {ok = false, errors = PackedStringArray(["race venue: the field surfaces cannot be mapped"]), course = {}}
	return Track.prepare(venue.track, field, ground)


## ground(north, east) -> [height up, slope north, slope east], or an invalid Callable.
static func ground_height(field: Dictionary) -> Callable:
	var table := GroundSurfaces.load_table()
	var mapped: Dictionary = GroundSurfaces.build(table.table, field) if table.ok else {ok = false}
	if not mapped.ok:
		return Callable()
	var rects: PackedFloat64Array = mapped.rects
	return func(north: float, east: float) -> PackedFloat64Array:
		return GroundTerrain.sample_validated(north, east, rects)


## The course's closed racing line as [north, east, height above ground] points: `per_gate` steps on a Hermite curve
## between consecutive gates. tools/scenery/race_venue/bake_ground.py paints the same curve.
static func racing_line(track: Dictionary, per_gate: int) -> Array[PackedFloat64Array]:
	var points: Array[PackedFloat64Array] = []
	var gates: Array = track.gates
	for index in gates.size():
		var a: Dictionary = gates[index]
		var b: Dictionary = gates[(index + 1) % gates.size()]
		var na := Track.heading_normal(a.heading_deg)
		var nb := Track.heading_normal(b.heading_deg)
		var from := PackedFloat64Array([a.north_m, a.east_m, a.center_height_m])
		var to := PackedFloat64Array([b.north_m, b.east_m, b.center_height_m])
		var span := sqrt((to[0] - from[0]) ** 2 + (to[1] - from[1]) ** 2) * 0.9
		for step in per_gate:
			var t := float(step) / per_gate
			var t2 := t * t
			var t3 := t2 * t
			var h0 := 2.0 * t3 - 3.0 * t2 + 1.0
			var h1 := t3 - 2.0 * t2 + t
			var h2 := 3.0 * t2 - 2.0 * t3
			var h3 := t3 - t2
			points.append(PackedFloat64Array([
				h0 * from[0] + h1 * na[0] * span + h2 * to[0] + h3 * nb[0] * span,
				h0 * from[1] + h1 * na[1] * span + h2 * to[1] + h3 * nb[1] * span,
				h0 * from[2] + h2 * to[2]]))
	return points


## Mown strips of the meadow as [id, polygon of (north, east)]: the racing line, the walkway and the prop footprints.
static func mown_polygons(venue: Dictionary) -> Array:
	var result: Array = []
	var line: Array = racing_line(venue.track, LINE_SEGMENTS)
	for i in line.size():
		result.append(["race-line-%03d" % i, _strip(line[i], line[(i + 1) % line.size()], LINE_WIDTH_M)])
	for i in venue.trail.size() - 1:
		result.append(["race-trail-%02d" % i, _strip(venue.trail[i], venue.trail[i + 1], TRAIL_WIDTH_M)])
	var pad: Dictionary = venue.track.pad
	result.append(["race-pad", _strip([pad.north_m, pad.east_m - 1.8], [pad.north_m, pad.east_m + 3.0], 7.0)])
	for prop: Dictionary in venue.props:
		var box := Rect2()
		for part: Array in parts(str(prop.kind)):
			if float(part[2]) - 0.5 * float(part[5]) < 0.5:
				var rect := Rect2(part[1] - 0.5 * part[4], part[3] - 0.5 * part[6], part[4], part[6])
				box = rect if not box.has_area() else box.merge(rect)
		var points := PackedVector2Array()
		for corner: Vector2 in [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]:
			var angle := deg_to_rad(float(prop.heading_deg))
			points.append(Vector2(prop.north_m - sin(angle) * corner.x - cos(angle) * corner.y,
				prop.east_m + cos(angle) * corner.x - sin(angle) * corner.y))
		result.append(["race-prop-" + str(prop.id), points])
	return result


## The strip overlaps its neighbours by half its width, so bends leave no wedge of tall grass.
static func _strip(a: Variant, b: Variant, width: float) -> PackedVector2Array:
	var from := Vector2(a[0], a[1])
	var to := Vector2(b[0], b[1])
	var along := (to - from).normalized() * width * 0.25
	var side := along.orthogonal() * 2.0
	return PackedVector2Array([from - along - side, from - along + side, to + along + side, to + along - side])
