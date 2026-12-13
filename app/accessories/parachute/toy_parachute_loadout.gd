## TPD-02. A trial's optional toy load is separate from its compiled airplane.
## Keep the preset, preview, HUD and flight roster in the same order.
extends RefCounted

const SIZES := {"small": 0.35, "medium": 0.55, "large": 0.80}
const ORDER := ["small", "medium", "large", "medium"]
const COLORS := ["f65a49", "4244a5", "00af9b", "f7b329"]
const KITS := ["firefly", "lantern", "twin", "lantern"]


static func valid(value: Variant) -> bool:
	return value is Dictionary and value.size() == 2 and value.get("count") is int \
		and value.count >= 1 and value.count <= ORDER.size() and value.get("batch") is bool


static func size_list(count: int) -> String:
	return ",".join(ORDER.slice(0, count))


static func slots(names: String, lights: String = "auto") -> Array[Dictionary]:
	var sizes := names.split(",", true)
	if sizes.is_empty() or sizes.size() > ORDER.size():
		return []
	var result: Array[Dictionary] = []
	for i: int in sizes.size():
		if not SIZES.has(sizes[i]):
			return []
		result.append({diameter = SIZES[sizes[i]], primary = Color(COLORS[i]), secondary = Color("fff0cc"),
			light = KITS[i] if lights != "off" else "off"})
	return result
