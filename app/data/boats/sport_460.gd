## RCB-01. Synthetic design quantities. No measured performance is implied.
extends RefCounted

const FORMAT := "openrc-boat v1"
const SOURCE := "RCB-01 Sprint 460 design estimate, docs/plans/rc-speedboat.md"
const DATA := {
	format = FORMAT, id = "openrc-speedboat-460",
	mass = {value = 0.70, unit = "kg", kind = "estimate", source = SOURCE},
	ix = {value = 0.0012, unit = "kg*m^2", kind = "estimate", source = SOURCE},
	iy = {value = 0.0095, unit = "kg*m^2", kind = "estimate", source = SOURCE},
	iz = {value = 0.0102, unit = "kg*m^2", kind = "estimate", source = SOURCE},
	capacity = {value = 1.3, unit = "Ah", kind = "estimate", source = SOURCE},
	kv = {value = 2500.0, unit = "rpm/V", kind = "estimate", source = SOURCE},
	diameter = {value = 0.028, unit = "m", kind = "estimate", source = SOURCE},
	length = {value = 0.46, unit = "m", kind = "estimate", source = SOURCE},
	beam = {value = 0.135, unit = "m", kind = "estimate", source = SOURCE},
	cg = {value = 0.1472, unit = "m", kind = "estimate", source = SOURCE},
}


static func valid(data: Dictionary) -> bool:
	if data.get("format") != FORMAT or data.get("id") != "openrc-speedboat-460" or data.size() != DATA.size():
		return false
	for key: String in ["mass", "ix", "iy", "iz", "capacity", "kv", "diameter", "length", "beam", "cg"]:
		var row: Variant = data.get(key)
		if not row is Dictionary or row.get("unit") != DATA[key].unit or row.get("kind") != "estimate" \
				or not row.get("source") is String or row.source.strip_edges().is_empty() \
				or typeof(row.get("value")) not in [TYPE_FLOAT, TYPE_INT] \
				or not is_finite(row.value) or row.value <= 0.0:
			return false
	# Only the designed hull and installed drive are supported by this law.
	for key: String in ["capacity", "kv", "diameter", "length", "beam", "cg"]:
		if data[key].value != DATA[key].value:
			return false
	var x: float = data.ix.value
	var y: float = data.iy.value
	var z: float = data.iz.value
	return x + y > z and y + z > x and z + x > y and data.mass.value >= 0.5 and data.mass.value <= 0.9
