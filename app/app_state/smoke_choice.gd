## SM-27. The show smoke a pilot adds to one airplane on Home: {} for none, or one id for each of KEYS. It is kept per
## airplane in the [smoke] section of the preferences. Functions return new dictionaries and never change their argument.
## render/smoke/home_profile.gd turns a choice into what the smoke renderer draws.
extends RefCounted

const KEYS: Array[String] = ["outlet", "colors", "size", "duration", "style"]
const OUTLETS: Array[String] = ["all", "tips", "tail", "exhaust", "motor"]
const SIZES: Array[String] = ["small", "medium", "large"]
## How long the smoke lasts, in seconds.
const DURATIONS := {"short": 2.0, "medium": 4.0, "long": 6.0}
const STYLES: Array[String] = ["continuous", "puffs"]
## One color, or several that the outlets share out. A single outlet gives them one after the other.
const COLORS := {
	"tricolor": ["E54646", "FFFFFF", "327DE8"],
	"white": ["FFFFFF"],
	"red": ["E54646"],
	"blue": ["327DE8"],
	"green": ["40B982"],
	"sunset": ["FF5A36", "FFC53D", "E83E8C"],
	"candy": ["E83E8C", "FFFFFF", "9BE7FF"],
	"rainbow": ["E54646", "F7B735", "40B982", "327DE8", "A871D8"],
}
const REGISTRIES := ["res://data/aircraft_customization.json", "res://data/aircraft_customization_overlays"]

static var _outlets_by_family := {}
static var _streams_by_family := {}


static func values(key: String) -> Array:
	match key:
		"outlet": return OUTLETS
		"colors": return COLORS.keys()
		"size": return SIZES
		"duration": return DURATIONS.keys()
		"style": return STYLES
	return []


static func valid(choice: Variant) -> bool:
	if not choice is Dictionary or choice.size() != KEYS.size():
		return false
	for key: String in KEYS:
		if not choice.get(key) is String or not values(key).has(choice[key]):
			return false
	return true


## The choice that one press gives, or {} on an airplane without a smoke outlet.
static func default_choice(family: String) -> Dictionary:
	var offered := outlets(family)
	return {} if offered.is_empty() else {"outlet": offered[0], "colors": "tricolor", "size": "medium",
		"duration": "medium", "style": "continuous"}


## A saved outlet that the airplane no longer has becomes the first one it does have.
static func fitted(choice: Dictionary, family: String) -> Dictionary:
	var offered := outlets(family)
	if offered.is_empty() or not valid(choice):
		return {}
	return choice.duplicate() if offered.has(choice.outlet) else choice.merged({"outlet": offered[0]}, true)


## Where this visual family can make show smoke, in the order Home offers it. Home asks before any model is built, so
## this only reads the authored roles. The flight still checks the whole companion before it draws.
static func outlets(family: String) -> Array[String]:
	if _outlets_by_family.is_empty():
		_read_outlets()
	var found: Array[String] = []
	found.assign(_outlets_by_family.get(family, []))
	return found


## The authored outlets that a choice's outlet id uses, from left to right, or [] when the airplane lacks one. "all" is
## both wingtips and the middle one: the tail, or the motor on an airplane without a tail.
static func picked(outlet: String, slots: Array) -> Array:
	var by_role := {}
	for slot: Dictionary in slots:
		if slot.get("kind", "") == "show":
			by_role.get_or_add(slot.get("role", ""), []).append(slot)
	var tips: Array = [] if not by_role.has_all(["wing_tip_left", "wing_tip_right"]) \
		else [by_role.wing_tip_left[0], by_role.wing_tip_right[0]]
	match outlet:
		"tips": return tips
		"tail": return by_role.get("tail", [])
		"exhaust": return by_role.get("exhaust", []) + by_role.get("tailpipe", [])
		"motor": return by_role.get("motor", [])
		"all":
			var middle: Array = by_role.get("tail", by_role.get("motor", []))
			if tips.size() == 2 and middle.size() == 1:
				return [tips[0], middle[0], tips[1]]
	return []


## How many streams of smoke a choice draws on this airplane.
static func streams(outlet: String, family: String) -> int:
	outlets(family)
	return _streams_by_family.get(family, {}).get(outlet, 1)


## The colors of one stream. More than one means they follow each other in time.
static func stream_colors(colors: String, stream: int, count: int) -> Array:
	var palette: Array = COLORS[colors]
	if palette.size() == 1 or count == 1 or colors == "rainbow":
		return palette
	return [palette[roundi(float(stream) * (palette.size() - 1) / (count - 1))]]


static func _read_outlets() -> void:
	var paths := [REGISTRIES[0]]
	for file: String in DirAccess.get_files_at(REGISTRIES[1]):
		if file.ends_with(".json"):
			paths.append(REGISTRIES[1].path_join(file))
	for path: String in paths:
		var registry: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not registry is Dictionary or not registry.get("families") is Array:
			continue
		for companion: Dictionary in registry.families:
			var found := {}
			for outlet: String in OUTLETS:
				var count := picked(outlet, companion.get("smoke_slots", [])).size()
				if count > 0:
					found[outlet] = count
			_streams_by_family[companion.get("visual_family", "")] = found
			_outlets_by_family[companion.get("visual_family", "")] = found.keys()
