## TPD-02. Keep the aircraft recipe separate from the optional load. Slot order is release order.
extends RefCounted

const Law := preload("res://accessories/parachute/toy_parachute.gd")
const SIZES := {"tiny": 0.25, "small": 0.35, "medium": 0.55, "large": 0.80, "extra_large": 1.10, "giant": 1.50}
# These three repeat along the load.
const ORDER := ["small", "medium", "large", "medium"]
const COLORS := ["f65a49", "4244a5", "00af9b", "f7b329", "e83e8c", "2f9e44", "3aa7e8", "8e44ad"]
const KITS := ["firefly", "lantern", "twin", "lantern"]
const CREAM := "fff0cc"
## Choices that every toy of a load shares, each with its default first.
const SHARED := {"lights": ["auto", "on", "off"], "beacon": ["rainbow", "white", "red", "amber", "green", "blue", "off"],
	"blink": ["slow", "fast", "double", "pulse"]}
## Colours of a beacon, one after the other.
const BEACONS := {"rainbow": ["ff3020", "ffa010", "30ff50", "20d8ff", "3860ff", "ff38d0"], "white": ["ffffff"], "red": ["ff2818"],
	"amber": ["ff9a10"], "green": ["28ff48"], "blue": ["2868ff"], "off": []}


static func default_slots(count: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if count in range(1, Law.MAX_TOYS + 1):
		for i in count:
			result.append({size = ORDER[i % ORDER.size()], primary = COLORS[i % COLORS.size()], secondary = CREAM})
	return result


static func _rgb(value: Variant) -> bool:
	if not value is String or value.length() != 6:
		return false
	for digit: String in value:
		if not "0123456789abcdef".contains(digit):
			return false
	return true


## The compact two-key load from the first Workshop build remains valid. Never
## substitute defaults for an explicitly supplied but malformed slot or lamp.
static func valid(value: Variant) -> bool:
	if not value is Dictionary or not value.get("count") is int or not value.get("batch") is bool \
			or value.count < 1 or value.count > Law.MAX_TOYS:
		return false
	var known := 2 + int(value.has("slots")) + int(value.has("realism"))
	for key: String in SHARED:
		known += int(value.has(key))
	if value.size() != known:
		return false
	if value.has("realism") and not value.realism is bool:
		return false
	for key: String in SHARED:
		if value.has(key) and (not value[key] is String or value[key] not in SHARED[key]):
			return false
	if not value.has("slots"):
		return true
	if not value.slots is Array or value.slots.size() != value.count:
		return false
	for slot: Variant in value.slots:
		if not slot is Dictionary or slot.size() != 3 or not slot.get("size") is String \
				or not SIZES.has(slot["size"]) or not _rgb(slot.get("primary")) or not _rgb(slot.get("secondary")):
			return false
	return true


static func recipes(config: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not valid(config):
		return result
	var lit: bool = config.get("lights", "auto") != "off"
	var beacon: Array = BEACONS[config.get("beacon", "rainbow")] if lit else []
	var slots_in_order: Array = config.slots if config.has("slots") else default_slots(config.count)
	for i: int in slots_in_order.size():
		var spec: Dictionary = slots_in_order[i]
		result.append({diameter = SIZES[spec["size"]], primary = Color(spec.primary), secondary = Color(spec.secondary),
			light = KITS[i % KITS.size()] if lit else "off", beacon = beacon.map(func(hex: String) -> Color: return Color(hex)),
			blink = config.get("blink", "slow")})
	return result


## --toy-parachutes[=small,medium,large] [--toy-batch] [--toy-lights=auto|on|off] [--toy-beacon=rainbow|white|red|…|off]
## [--toy-blink=slow|fast|double|pulse] [--toy-realism]. A mistake gives a load that valid() refuses, so the flight says so instead of guessing.
static func from_arguments(args: Dictionary) -> Dictionary:
	var names: Variant = args.get("toy-parachutes")
	var chosen := default_slots(3)
	if names is String:
		var sizes: PackedStringArray = names.split(",", true)
		chosen = default_slots(sizes.size())
		for i in chosen.size():
			chosen[i]["size"] = sizes[i]
	return {count = chosen.size(), batch = args.has("toy-batch"), slots = chosen, lights = str(args.get("toy-lights", "auto")),
		beacon = str(args.get("toy-beacon", "rainbow")), blink = str(args.get("toy-blink", "slow")), realism = args.has("toy-realism")}
