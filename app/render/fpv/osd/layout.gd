## Persistent edits are scoped to one profile and screen. All dimensions use
## the same 30 by 16 character grid as the live OSD.
extends RefCounted

const SCHEMA := 2
const GRID := Vector2i(30, 16)
const DEFAULT_MARGIN := 2
const DEFAULT_SCALE := 100
const MIN_SCALE := 75
const MAX_SCALE := 125
const MAX_MARGIN := 12

## The INAV-style default places altitude and voltage at the top and throttle beneath.
## The ArduPilot-style default places voltage at top right, height at mid right, and
## speeds at lower left. ASCII labels preserve the real OpenRC datum and speed kinds.
## A negative column is a right-aligned boundary measured from the grid's right edge.
const POSITIONS := {
	"openrc": {
		"gimbal": Vector2i(1, 6),
		"source": Vector2i(1, 1), "pack_voltage_v": Vector2i(-1, 1),
		"local_alt_m": Vector2i(-1, 4), "eas_mps": Vector2i(1, 4),
		"agl_m": Vector2i(-1, 11), "tas_mps": Vector2i(1, 11),
		"throttle_ratio": Vector2i(-1, 13), "groundspeed_mps": Vector2i(1, 13),
		"sim_time": Vector2i(1, 14)
	},
	"inav": {
		"gimbal": Vector2i(1, 6),
		"agl_m": Vector2i(1, 0), "pack_voltage_v": Vector2i(13, 0),
		"groundspeed_mps": Vector2i(-1, 1), "throttle_ratio": Vector2i(1, 2),
		"tas_mps": Vector2i(-1, 3), "local_alt_m": Vector2i(1, 4),
		"sim_time": Vector2i(1, 14), "source": Vector2i(-1, 14)
	},
	"ardupilot": {
		"last_flight_s": Vector2i(1, 4),
		"gimbal": Vector2i(1, 6),
		"pack_voltage_v": Vector2i(-1, 1), "source": Vector2i(1, 1),
		"agl_m": Vector2i(-1, 7), "local_alt_m": Vector2i(-1, 8),
		"throttle_ratio": Vector2i(-1, 11), "sim_time": Vector2i(-1, 14),
		"tas_mps": Vector2i(2, 12), "eas_mps": Vector2i(2, 13),
		"groundspeed_mps": Vector2i(2, 14)
	},
}

## Positions for instruments added after the original layout schema. All are opt-in.
const OPTIONAL_POSITIONS := {
	"heading_deg": Vector2i(1, 3), "course_deg": Vector2i(-1, 3),
	"climb_mps": Vector2i(1, 5), "pack_current_a": Vector2i(1, 7),
	"pack_power_w": Vector2i(-1, 9), "used_mah": Vector2i(1, 10),
	"instant_mah_km": Vector2i(1, 12),
}

## Each profile keeps four independent page identities. The player selects pages;
## firmware modes, arming events and GPS status are never inferred from page selection.
const SCREENS := {
	"openrc": [
		["source", "tas_mps", "agl_m", "groundspeed_mps", "sim_time"],
		["source", "tas_mps", "eas_mps", "groundspeed_mps", "agl_m", "local_alt_m"],
		["source", "pack_voltage_v", "throttle_ratio", "sim_time"],
		["source", "agl_m", "local_alt_m", "pack_voltage_v", "tas_mps", "groundspeed_mps", "throttle_ratio", "sim_time", "gimbal"],
	],
	"inav": [
		["agl_m", "pack_voltage_v", "throttle_ratio", "sim_time", "source"],
		["agl_m", "tas_mps", "groundspeed_mps", "local_alt_m", "source"],
		["pack_voltage_v", "throttle_ratio", "sim_time", "source"],
		["agl_m", "pack_voltage_v", "tas_mps", "groundspeed_mps", "throttle_ratio", "local_alt_m", "sim_time", "source", "gimbal"],
	],
	"ardupilot": [
		["source", "pack_voltage_v", "agl_m", "throttle_ratio", "groundspeed_mps"],
		["source", "local_alt_m", "eas_mps", "groundspeed_mps", "sim_time"],
		["source", "pack_voltage_v", "throttle_ratio", "sim_time"],
		["source", "pack_voltage_v", "agl_m", "local_alt_m", "throttle_ratio", "tas_mps", "eas_mps", "groundspeed_mps", "sim_time", "gimbal"],
	],
}

## Maximum number of cells emitted by each formatter across all three unit systems.
const WIDTHS := {
	"heading_deg": 11, "course_deg": 11, "climb_mps": 16, "pack_current_a": 12,
	"pack_power_w": 10, "used_mah": 13, "instant_mah_km": 15,
	"gimbal": 28, "last_flight_s": 12,
	"source": 10, "sim_time": 11, "local_alt_m": 11, "agl_m": 11,
	"tas_mps": 13, "eas_mps": 13, "groundspeed_mps": 12,
	"pack_voltage_v": 13, "throttle_ratio": 12,
}

const LABELS := {
	"heading_deg": "Body heading", "course_deg": "Ground track", "climb_mps": "Vertical speed",
	"pack_current_a": "Pack current", "pack_power_w": "Pack power", "used_mah": "Charge used",
	"instant_mah_km": "Instantaneous charge per distance",
	"gimbal": "Gimbal angles", "last_flight_s": "Flight summary",
	"source": "Source", "sim_time": "Simulation time", "local_alt_m": "Local altitude",
	"agl_m": "Height above ground", "tas_mps": "True airspeed", "eas_mps": "Equivalent airspeed",
	"groundspeed_mps": "Ground speed", "pack_voltage_v": "Pack voltage", "throttle_ratio": "Throttle command",
}


static func element_ids(profile: String) -> Array:
	return POSITIONS[profile].keys() + OPTIONAL_POSITIONS.keys()


static func anchor_for(profile: String, id: String) -> Vector2i:
	return POSITIONS[profile].get(id, OPTIONAL_POSITIONS.get(id))


static func supported_version(version: Variant) -> bool:
	return version is int and version >= 1 and version <= SCHEMA


static func _required_version(pages: Dictionary) -> int:
	for config: Dictionary in pages.values():
		for id: String in config.get("items", {}):
			if OPTIONAL_POSITIONS.has(id):
				return 2
	return 1


static func page_key(profile: String, screen: int) -> String:
	return "%s/%d" % [profile, screen]


static func page(layouts: Dictionary, profile: String, screen: int) -> Dictionary:
	return layouts.get("pages", {}).get(page_key(profile, screen), {})


## Returns a detached player setting. An empty page restores the shipped defaults.
static func with_page(layouts: Dictionary, profile: String, screen: int, replacement: Dictionary) -> Dictionary:
	var next := layouts.duplicate(true)
	var pages: Dictionary = next.get("pages", {})
	var key := page_key(profile, screen)
	if replacement.is_empty():
		pages.erase(key)
	else:
		pages[key] = replacement.duplicate(true)
	if pages.is_empty():
		return {}
	return {"version": _required_version(pages), "pages": pages}


static func _integer(value: Variant, low: int, high: int) -> bool:
	return typeof(value) == TYPE_INT and value >= low and value <= high


static func _known_keys(value: Dictionary, allowed: Array) -> bool:
	if value.size() > allowed.size():
		return false
	for key: Variant in value:
		# Lua-style GDScript literals and named assignments produce StringName
		# keys. Config files can also supply plain String keys.
		if typeof(key) not in [TYPE_STRING, TYPE_STRING_NAME] or String(key) not in allowed:
			return false
	return true


static func valid_page(profile: String, value: Variant) -> bool:
	if not POSITIONS.has(profile) or typeof(value) != TYPE_DICTIONARY or not _known_keys(value, ["margin", "scale", "items"]):
		return false
	if not _integer(value.get("margin", DEFAULT_MARGIN), 0, MAX_MARGIN) \
			or not _integer(value.get("scale", DEFAULT_SCALE), MIN_SCALE, MAX_SCALE):
		return false
	var items: Variant = value.get("items", {})
	if typeof(items) != TYPE_DICTIONARY or not _known_keys(items, element_ids(profile)):
		return false
	for item: Variant in items.values():
		if typeof(item) != TYPE_DICTIONARY or not _known_keys(item, ["x", "y", "visible"]):
			return false
		if not _integer(item.get("x", 0), 0, GRID.x - 1) or not _integer(item.get("y", 0), 0, GRID.y - 1) \
				or typeof(item.get("visible", true)) != TYPE_BOOL:
			return false
	return true


## Reject unknown versions, instruments and fields without rewriting user data.
static func valid(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	if value.is_empty():
		return true
	if not _known_keys(value, ["version", "pages"]) or not supported_version(value.get("version")):
		return false
	var pages: Variant = value.get("pages")
	if typeof(pages) != TYPE_DICTIONARY or pages.size() > POSITIONS.size() * 4:
		return false
	for key: Variant in pages:
		if typeof(key) not in [TYPE_STRING, TYPE_STRING_NAME]:
			return false
		var parts := String(key).split("/")
		if parts.size() != 2 or parts[1] not in ["1", "2", "3", "4"] or not valid_page(parts[0], pages[key]):
			return false
		if not problems(parts[0], parts[1].to_int(), pages[key]).is_empty():
			return false
	return value.version >= _required_version(pages)


static func visible_ids(profile: String, screen: int, config: Dictionary) -> Array:
	var defaults: Array = SCREENS[profile][screen - 1]
	if config.is_empty():
		return defaults
	var ids: Array = defaults.duplicate()
	for id: String in config.get("items", {}):
		var item: Dictionary = config.items[id]
		if item.get("visible", id in defaults):
			if id not in ids:
				ids.append(id)
		else:
			ids.erase(id)
	return ids


static func footprint(profile: String, id: String, config: Dictionary, chars: int) -> Rect2i:
	var scale := float(config.get("scale", DEFAULT_SCALE)) / 100.0
	var extent := Vector2i(ceili(chars * scale), ceili(scale))
	var anchor := anchor_for(profile, id)
	var item: Dictionary = config.get("items", {}).get(id, {})
	var x := int(item.get("x", GRID.x + anchor.x - extent.x if anchor.x < 0 else anchor.x))
	return Rect2i(Vector2i(x, int(item.get("y", anchor.y))), extent)


static func problems(profile: String, screen: int, config: Dictionary) -> PackedStringArray:
	var messages := PackedStringArray()
	var bounds := Rect2i(Vector2i.ZERO, GRID)
	var occupied := {}
	for id: String in visible_ids(profile, screen, config):
		var rect := footprint(profile, id, config, WIDTHS[id])
		if not bounds.encloses(rect):
			messages.append(TranslationServer.translate("%s exceeds grid") % TranslationServer.translate(LABELS[id]))
		for other: String in occupied:
			if rect.intersects(occupied[other]):
				messages.append(TranslationServer.translate("%s overlaps %s") % [TranslationServer.translate(LABELS[id]), TranslationServer.translate(LABELS[other])])
		occupied[id] = rect
	return messages
