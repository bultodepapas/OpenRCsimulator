## LGT-11/12: every lamp's light output (data/lighting/lamps.json) and the one limit that all light pools share.
##
## A lamp is described by its intensity in candela and an inverse-square falloff. At night the eye adapts so far that a
## lamp half a metre above the turf would burn out to white. A hard cap per lamp hid that, but it also made a 5 cd stake
## and a 600 cd work light equally bright. The shared limit bends instead: a pool never outshines sunlit ground at noon,
## a dim lamp keeps its true brightness, and of two pools the brighter one always stays the brighter one.
extends RefCounted

const Exposure := preload("res://render/world/exposure.gd")
const PATH := "res://data/lighting/lamps.json"
const FORMAT := "openrc-lamps v1"
const KINDS := ["measured", "derived", "borrowed", "estimated"]
## Lux per unit of light energy (the scene convention: noon sun = 1).
const LUX_PER_UNIT := 100000.0
## Exposed illuminance of ground in full sun at the fixed Day.
const POOL_LIMIT := Exposure.DAY
const INVERSE_SQUARE := 2.0


class Lamp:
	var id := ""
	## Energy at full output; NAN when the caller brings the intensity (field data).
	var base := NAN
	var falloff := INVERSE_SQUARE
	## Metres to the surface that shows the lamp's pool; 0 = not limited.
	var pool_m := 0.0

	func candela() -> float:
		return base * LUX_PER_UNIT

	## Light energy at `gain` of full output, limited for the current eye.
	func energy(exposure: float, gain := 1.0) -> float:
		return limited(base * gain, exposure)

	## The same for a caller that brings its own intensity.
	func energy_of(candela: float, exposure: float, gain := 1.0) -> float:
		return limited(candela / LUX_PER_UNIT * gain, exposure)

	func limited(wanted: float, exposure: float) -> float:
		if pool_m <= 0.0 or wanted <= 0.0:
			return maxf(wanted, 0.0)
		return wanted / (1.0 + wanted * maxf(exposure, 0.0) / (pool_m * pool_m * POOL_LIMIT))

	func apply_falloff(light: Light3D) -> void:
		light.set_meta(&"lamp", id)
		if light is SpotLight3D:
			(light as SpotLight3D).spot_attenuation = falloff
		else:
			(light as OmniLight3D).omni_attenuation = falloff


static var _lamps := {}


## The lamp called `id`. An unknown name is a mistake in the code: it is reported and gives a dark lamp.
static func lamp(id: String) -> Lamp:
	if _lamps.is_empty():
		var loaded := parse(FileAccess.get_file_as_string(PATH))
		for error: String in loaded.errors:
			push_error("%s: %s" % [PATH, error])
		_lamps = loaded.lamps
	if not _lamps.has(id):
		push_error("Lamp '%s' is missing or invalid in %s" % [id, PATH])
		var dark := Lamp.new()
		dark.id = id
		dark.base = 0.0
		_lamps[id] = dark
	return _lamps[id]


## {lamps: {id: Lamp}, errors: [String]}. An invalid lamp is left out and named in `errors`.
static func parse(text: String) -> Dictionary:
	var out := {lamps = {}, errors = []}
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary or data.get("format") != FORMAT or not data.get("lamps") is Dictionary:
		out.errors.append("not an %s file" % FORMAT)
		return out
	for id: String in data.lamps:
		var record: Variant = data.lamps[id]
		var before: int = out.errors.size()
		var made := Lamp.new()
		made.id = id
		if not record is Dictionary:
			out.errors.append("%s is not a record" % id)
			continue
		if record.get("intensity_from") != "caller":
			made.base = _quantity(record.get("intensity"), "cd", "%s intensity" % id, out.errors) / LUX_PER_UNIT
		elif record.has("intensity"):
			out.errors.append("%s has an intensity and also takes one from its caller" % id)
		if record.has("falloff"):
			made.falloff = float(record.falloff) if record.falloff is float else NAN
			if not is_finite(made.falloff) or made.falloff < 0.0 or str(record.get("falloff_reason", "")).is_empty():
				out.errors.append("%s falloff needs a number and a reason" % id)
		if record.has("pool_distance"):
			made.pool_m = _quantity(record.pool_distance, "m", "%s pool distance" % id, out.errors)
		elif str(record.get("unlimited_reason", "")).is_empty():
			out.errors.append("%s needs a pool distance, or a reason to have no limit" % id)
		if out.errors.size() == before:
			out.lamps[id] = made
	return out


static func _quantity(record: Variant, unit: String, what: String, errors: Array) -> float:
	if record is Dictionary and record.get("value") is float and is_finite(record.value) and record.value > 0.0 \
			and record.get("unit") == unit and record.get("kind") in KINDS and not str(record.get("source", "")).is_empty():
		return record.value
	errors.append("%s needs a positive value in %s, a kind and a source" % [what, unit])
	return NAN
