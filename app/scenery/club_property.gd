## SC-26: the club's own land: boundary hedges and fences, gates, trees, the lane to the village road and the near fields.
## data/scenery/property.json holds every placement and comes from tools/scenery/property/place.py, which also checks
## the clearances. The drawing (render/property/property_view.gd) and the contacts below read the same records, at every
## graphics quality.
##
## Like the drone race ground, a small versioned record ({version}) travels inside the club installation record
## (club_pits.gd), so a flight log rebuilds the same solids. A layout change that moves a solid needs a new record
## version; keep the old file for its recorded flights.
##
## Precedence: --property=<on|off> after --, then OPENRC_CLUB_PROPERTY, then on for player visits and direct play.
## Traces, captures and tests stay with the old boundary unless they ask.
extends RefCounted

const RcTrackOption := preload("res://scenery/rc_track_option.gd")

const FORMAT := "openrc-club-property v1"
const RECORD_VERSION := 2
const PATHS := {
	1: "res://data/scenery/property.json",
	2: "res://data/scenery/property_v2.json",
}
const PINNED_LAUNCHES: Array[String] = ["trace", "native-qualification", "flight-log-cli"]
const LISTS: Array[String] = ["replaces", "hedges", "outer_hedges", "fences", "gates", "trees", "shrubs", "bales", "poles", "lane", "parcels",
	"tracks", "verges"]
const HEDGE_STYLES: Array[String] = ["clipped", "free"]
const FENCE_STYLES: Array[String] = ["stock", "rail"]
const GATE_STYLES: Array[String] = ["timber", "metal"]
## Longest contact box along a hedge (m): its bounds then stay near the hedge on a diagonal leg.
const HEDGE_BOX_M := 8.0
## The outlying hedges are straight and nobody flies along them: long boxes keep the contact inventory small.
const OUTER_BOX_M := 90.0
## Style in property.json -> recipe in fence_parts.gd ("rail" there is the older two-rail fence of recorded flights).
const CONTACT_STYLE := {"stock": "stock", "rail": "field_rail"}

static var _cache := {}


## Is the property part of this visit's installation? `visit` says that the app root started one.
static func wanted(launch: Dictionary, visit: bool, pinned_mac: bool) -> bool:
	var requested := str(launch.get("property", OS.get_environment("OPENRC_CLUB_PROPERTY"))).strip_edges().to_lower()
	if requested in ["on", "off"]:
		return requested == "on"
	for key: String in PINNED_LAUNCHES:
		if launch.has(key):
			return false
	# The RC circuit already keeps the pinned native inventory out of the flight; without it that inventory stays exact.
	if pinned_mac and RcTrackOption.preference() == "off":
		return false
	return visit or (not OS.get_cmdline_args().has("--script") and RcTrackOption.direct_play(OS.get_cmdline_user_args()))


static func record() -> Dictionary:
	return {version = RECORD_VERSION}


static func valid(value: Variant) -> bool:
	# A flight log's JSON gives the version back as a float.
	return typeof(value) == TYPE_DICTIONARY and value.size() == 1 and typeof(value.get("version")) in [TYPE_INT, TYPE_FLOAT] \
		and value.version == int(value.version) and PATHS.has(int(value.version))


## {ok, errors, property}: the checked layout for a record version.
static func load_version(version: int = RECORD_VERSION) -> Dictionary:
	if not _cache.has(version):
		_cache[version] = _load(str(PATHS.get(version, "")))
	return _cache[version]


static func _load(path: String) -> Dictionary:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(raw) != TYPE_DICTIONARY or raw.get("format") != FORMAT or typeof(raw.get("quantities")) != TYPE_DICTIONARY \
			or typeof(raw.get("sign")) != TYPE_DICTIONARY or typeof(raw.get("meadow")) != TYPE_DICTIONARY or not LISTS.all(func(key: String) -> bool: return raw.get(key) is Array):
		return {ok = false, errors = PackedStringArray(["%s: not an %s document" % [path, FORMAT]]), property = {}}
	var errors := PackedStringArray()
	for list: String in ["hedges", "outer_hedges", "fences", "gates", "parcels"]:
		var ids := {}
		for item: Dictionary in raw[list]:
			if ids.has(item.id):
				errors.append("%s: %s id '%s' repeats" % [path, list, item.id])
			ids[item.id] = true
	for hedge: Dictionary in raw.hedges + raw.outer_hedges:
		if not hedge.get("style", "free") in HEDGE_STYLES or not _positive(hedge, ["height_m", "width_m"]):
			errors.append("%s: hedge '%s' has an unknown style or size" % [path, hedge.id])
		hedge.points = _line(hedge.points, errors, path)
	for fence: Dictionary in raw.fences:
		if not fence.style in FENCE_STYLES:
			errors.append("%s: fence '%s' has an unknown style" % [path, fence.id])
		fence.points = _line(fence.points, errors, path)
	for gate: Dictionary in raw.gates:
		if not gate.style in GATE_STYLES or not _positive(gate, ["width_m"]) or not _finite(gate, ["north_m", "east_m", "heading_deg", "open_deg"]):
			errors.append("%s: gate '%s' is not valid" % [path, gate.id])
	for item: Dictionary in raw.trees + raw.shrubs:
		if not _positive(item, ["height_m"]) or not _finite(item, ["north_m", "east_m", "heading_deg"]):
			errors.append("%s: a tree or shrub is not valid" % path)
	for parcel: Dictionary in raw.parcels:
		parcel.left = _line(parcel.left, errors, path)
		parcel.right = _line(parcel.right, errors, path)
	raw.poles = _line(raw.poles, errors, path)
	for verge: Dictionary in raw.verges:
		verge.points = _line(verge.points, errors, path)
	raw.meadow.edge = Array(raw.meadow.edge).map(func(points: Array) -> PackedVector2Array: return _line(points, errors, path))
	for row: Array in raw.bales + raw.lane + raw.tracks + raw.meadow.distance_dm:
		if not row.all(func(value: Variant) -> bool: return value is float and is_finite(value)):
			errors.append("%s: a bale, lane station, track or meadow distance is not numeric" % path)
	if not errors.is_empty():
		return {ok = false, errors = errors, property = {}}
	return {ok = true, errors = errors, property = raw}


static func _line(points: Array, errors: PackedStringArray, path: String) -> PackedVector2Array:
	var line := PackedVector2Array()
	for point: Variant in points:
		if not point is Array or point.size() != 2 or not point[0] is float or not point[1] is float \
				or not is_finite(point[0]) or not is_finite(point[1]):
			errors.append("%s: a point is [north, east]" % path)
			continue
		line.append(Vector2(point[0], point[1]))
	if line.size() < 2:
		errors.append("%s: a line needs two points" % path)
	return line


static func _finite(item: Dictionary, keys: Array) -> bool:
	return keys.all(func(key: String) -> bool: return item.get(key) is float and is_finite(item[key]))


static func _positive(item: Dictionary, keys: Array) -> bool:
	return _finite(item, keys) and keys.all(func(key: String) -> bool: return item[key] > 0.0)


## The scenery with the old boundary taken out and the parts that the scenery builder draws put in: trees and bales.
static func apply(scenery: Dictionary, installed: Dictionary) -> Dictionary:
	var loaded := load_version(int(installed.version))
	if not loaded.ok:
		push_warning("Club property not used: " + "; ".join(loaded.errors))
		return scenery
	var property: Dictionary = loaded.property
	var result := scenery.duplicate()
	var groups: Array = scenery.groups.filter(func(group: Dictionary) -> bool: return not property.replaces.has(group.id))
	groups.append_array(drawn_groups(property))
	result.groups = groups
	result.property = {version = int(installed.version)}
	return result


## Trees of one kind and height share a group, because a group carries one tree variant. `property` names their batch.
static func drawn_groups(property: Dictionary) -> Array[Dictionary]:
	var trees := {}
	for tree: Dictionary in property.trees:
		var key := ["outer" if tree.get("outer", false) else "near", "%s@%.1f" % [tree.asset, tree.height_m]]
		if not trees.has(key):
			trees[key] = []
		trees[key].append(_placement("shade_tree", tree.north_m, tree.east_m, tree.heading_deg))
	var groups: Array[Dictionary] = []
	for key: Array in trees:
		groups.append({id = "property-%s-%s" % ["tree" if key[0] == "near" else "far-tree", key[1]], type = "instances",
			tree_variant = key[1], placements = trees[key], property = key[0]})
	var bales: Array[Dictionary] = []
	for bale: Array in property.bales:
		bales.append(_placement("round_bale", bale[0], bale[1], bale[2]))
	groups.append({id = "property-bales", type = "instances", placements = bales, property = "near"})
	return groups


## Where the field's sounds start (audio/field_site_audio.gd): cyclists on the lane, and the gates.
static func sound_groups(installed: Dictionary) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	if installed.is_empty():
		return groups
	var property: Dictionary = load_version(int(installed.version)).property
	groups.append({id = "access-track", points = property.lane.filter(func(row: Array) -> bool: return row[2] < 2.5)})
	for gate: Dictionary in property.gates:
		groups.append({id = "property-gate-" + gate.id, placements = [{north = gate.north_m, east = gate.east_m}]})
	return groups


## Groups for the contact inventory only (collision_setup.gd). The property view draws these parts.
static func contact_groups(installed: Dictionary) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	var property: Dictionary = load_version(int(installed.version)).property
	for hedge: Dictionary in property.hedges:
		groups.append({id = "property-hedge-" + hedge.id, type = "hedge", height = hedge.height_m, width = hedge.width_m,
			points = Array(divided(hedge.points, HEDGE_BOX_M))})
	for hedge: Dictionary in property.outer_hedges:
		groups.append({id = "property-outer-" + hedge.id, type = "hedge", height = hedge.height_m, width = hedge.width_m,
			points = Array(divided(hedge.points, OUTER_BOX_M))})
	for index: int in property.shrubs.size():
		var shrub: Dictionary = property.shrubs[index]
		var half := Vector2.from_angle(deg_to_rad(shrub.heading_deg)) * 0.5 * float(shrub.width_m)
		var at := Vector2(shrub.north_m, shrub.east_m)
		groups.append({id = "property-shrub-%03d" % index, type = "hedge", height = shrub.height_m, width = shrub.width_m,
			points = [at - half, at + half]})
	for fence: Dictionary in property.fences:
		groups.append({id = "property-fence-" + fence.id, type = "fence", style = CONTACT_STYLE[fence.style], seed = seed_of(fence.id), points = Array(fence.points)})
	for gate: Dictionary in property.gates:
		groups.append({id = "property-gate-" + gate.id, type = "fence", style = "gate_" + str(gate.style), seed = 0,
			points = Array(gate_line(gate))})
	groups.append({id = "property-line", type = "fence", style = "power", seed = 0, points = Array(property.poles)})
	var poles: Array[Dictionary] = []
	for at: Vector2 in property.poles:
		poles.append(_placement("flagpole", at.x, at.y, 0.0))
	groups.append({id = "property-poles", type = "instances", placements = poles})
	groups.append({id = "property-sign", type = "instances", placements = [
		_placement("club_sign", property.sign.north_m, property.sign.east_m, property.sign.heading_deg)]})
	return groups


static func _placement(prefab: String, north: float, east: float, heading: float) -> Dictionary:
	return {prefab = prefab, north = north, east = east, heading = heading, seed = hash([roundi(north * 100.0), roundi(east * 100.0)]) & 0x7fffffff}


static func seed_of(id: String) -> int:
	return id.sha256_text().left(6).hex_to_int()


## Hinge and free end of the leaf as [north, east]. The leaf hangs at the start of the opening, seen along its
## heading, and swings to the right of it.
static func gate_line(gate: Dictionary) -> PackedVector2Array:
	var across := Vector2.from_angle(deg_to_rad(gate.heading_deg))
	var hinge := Vector2(gate.north_m, gate.east_m) - across * 0.5 * float(gate.width_m)
	return PackedVector2Array([hinge, hinge + across.rotated(deg_to_rad(gate.open_deg)) * float(gate.width_m)])


## The same line with no leg longer than `step`.
static func divided(points: PackedVector2Array, step: float) -> PackedVector2Array:
	var line := PackedVector2Array([points[0]])
	for i in points.size() - 1:
		var count := maxi(1, ceili(points[i].distance_to(points[i + 1]) / step))
		for at in count:
			line.append(points[i].lerp(points[i + 1], float(at + 1) / count))
	return line
