## TPD-14. The choices that Home and the Workshop share for one toy load. A load is {} for none, or a dictionary that
## toy_parachute_loadout.gd accepts. Functions return new dictionaries and never change their argument.
extends RefCounted

const Loadout := preload("res://accessories/parachute/toy_parachute_loadout.gd")
const Mount := preload("res://accessories/parachute/toy_parachute_mount.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const MAX_TOYS := Loadout.Law.MAX_TOYS
const SIZES: Array[String] = ["tiny", "small", "medium", "large", "extra_large", "giant"]
const SIZE_LABELS := {"tiny": "Tiny", "small": "Small", "medium": "Medium", "large": "Large", "extra_large": "Extra large", "giant": "Huge"}
const LIGHT_LABELS := {"auto": "Auto", "on": "Always on", "off": "Always off"}
const BEACON_LABELS := {"rainbow": "Rainbow", "white": "White", "red": "Red", "amber": "Amber", "green": "Green", "blue": "Blue", "off": "Off"}
const BLINK_LABELS := {"slow": "Slow", "fast": "Fast", "double": "Double flash", "pulse": "Pulse"}
## Two fabrics that alternate from toy to toy. "bright" is the default: one strong colour per toy with cream panels.
const PALETTES := {
	"bright": ["Bright"],
	"sunset": ["Sunset", "ff5a36", "ffc53d"],
	"ocean": ["Ocean", "1f6fd6", "9be7ff"],
	"forest": ["Forest", "2f9e44", "ffe066"],
	"candy": ["Candy", "e83e8c", "ffffff"],
}

static var _mass_by_id := {}


static func default_load() -> Dictionary:
	return make(palette_slots("bright", 3, "medium"))


## Optional keys appear only when they differ from their default, so equal choices are equal dictionaries.
## `options` may hold batch, realism and the shared choices of toy_parachute_loadout.gd. Its other keys are ignored.
static func make(slots: Array, options := {}) -> Dictionary:
	var toys := {count = slots.size(), batch = options.get("batch", false) and slots.size() > 1, slots = slots.duplicate(true)}
	for key: String in Loadout.SHARED:
		if options.has(key) and options[key] != Loadout.SHARED[key][0]:
			toys[key] = options[key]
	if options.get("realism", false):
		toys.realism = true
	return toys


## A choice that all toys share: lights, beacon or blink.
static func shared(toys: Dictionary, key: String) -> String:
	return toys.get(key, Loadout.SHARED[key][0])


## Does this load blink at all?
static func blinks(toys: Dictionary) -> bool:
	return shared(toys, "lights") != "off" and shared(toys, "beacon") != "off"


static func slots_of(toys: Dictionary) -> Array:
	return (toys.slots as Array).duplicate(true) if toys.has("slots") else Loadout.default_slots(int(toys.get("count", 0)))


static func with_slots(toys: Dictionary, slots: Array) -> Dictionary:
	return make(slots, toys)


static func with_option(toys: Dictionary, key: String, value: Variant) -> Dictionary:
	return make(slots_of(toys), toys.merged({key: value}, true))


static func palette_slots(id: String, count: int, size: String) -> Array:
	var slots := []
	for i in count:
		var fabrics: Array = PALETTES[id]
		slots.append({size = size, primary = Loadout.COLORS[i % Loadout.COLORS.size()] if id == "bright" else fabrics[1 + i % 2],
			secondary = Loadout.CREAM if id == "bright" else fabrics[2 - i % 2]})
	return slots


## The preset that gives these colours, or "" when the Workshop set them toy by toy.
static func palette_of(toys: Dictionary) -> String:
	var slots := slots_of(toys)
	for id: String in PALETTES:
		if slots.map(_fabrics) == palette_slots(id, slots.size(), "medium").map(_fabrics):
			return id
	return ""


static func _fabrics(slot: Dictionary) -> String:
	return slot.primary + slot.secondary


## The size of every toy, or "" when they differ.
static func size_of(toys: Dictionary) -> String:
	var slots := slots_of(toys)
	for slot: Dictionary in slots:
		if slot["size"] != slots[0]["size"]:
			return ""
	return slots[0]["size"] if not slots.is_empty() else ""


static func with_size(toys: Dictionary, size: String) -> Dictionary:
	var slots := slots_of(toys)
	for slot: Dictionary in slots:
		slot["size"] = size
	return with_slots(toys, slots)


static func with_palette(toys: Dictionary, id: String) -> Dictionary:
	var slots := slots_of(toys)
	var fabrics := palette_slots(id, slots.size(), "medium")
	for i in slots.size():
		slots[i].primary = fabrics[i].primary
		slots[i].secondary = fabrics[i].secondary
	return with_slots(toys, slots)


## A new toy follows the current preset and size. The toys already packed keep theirs.
static func with_count(toys: Dictionary, count: int) -> Dictionary:
	var slots := slots_of(toys)
	var size := size_of(toys)
	var palette := palette_of(toys)
	var extra := palette_slots("bright" if palette.is_empty() else palette, MAX_TOYS, "medium" if size.is_empty() else size)
	count = clampi(count, 1, MAX_TOYS)
	while slots.size() < count:
		slots.append(extra[slots.size()])
	return with_slots(toys, slots.slice(0, count))


static func grams(toys: Dictionary) -> int:
	return roundi(1000.0 * (Mount.Law.POD_MASS_KG + Mount.Law.MASS_KG * int(toys.get("count", 0))))


static func too_heavy(toys: Dictionary, airplane_kg: float) -> bool:
	var follower: Script = load("res://accessories/parachute/toy_drop.gd") if not toys.is_empty() else null
	return follower != null and airplane_kg > 0.0 and follower.load_share(toys, airplane_kg) > follower.MAX_LOAD_SHARE


## Loaded mass of a stock airplane, read once and only when Realism needs it. 0 when unknown.
static func airplane_kg(id: String) -> float:
	if not _mass_by_id.has(id):
		var data: Script = load("res://physics/aircraft_data.gd")
		var checked: Dictionary = data.load_file(Catalog.data_for(id, Catalog.default_battery_mode(id)))
		_mass_by_id[id] = float(checked.model.mass_kg) if checked.get("ok", false) else 0.0
	return _mass_by_id[id]


## Why this airplane cannot carry the pod (an English source string), or "" when it can.
static func refusal(id: String, scale := 1.0) -> String:
	if not Mount.resolve(id, scale).is_empty():
		return ""
	if not Mount.resolve(id).is_empty():
		return "Increase the aircraft size to fit the parachute pod."
	match id:
		"extra-300-electric", "guaro3d-twin-porter": return "Too little ground clearance for the pod"
		"moonrunner-x99": return "This airplane lands on its belly"
	return "No place measured for the pod yet" if Catalog.has(id) else "Imported aircraft cannot carry it"
