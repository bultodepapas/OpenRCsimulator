## XPL-02: loader and validator for `openrc-exploration v1` packs (docs/plans/aircraft-exploration-mode.md).
## A pack names one model's parts, assemblies and measured explode offsets; parts may carry an English `label` and a
## `system` listed in the optional top-level `systems`. Invalid packs are refused
## with a JSON-style path and message; nothing here touches simulation state.
extends RefCounted

const FORMAT := "openrc-exploration v1"
const ID_PATTERN := "^[a-z0-9][a-z0-9_-]{0,79}$"
const MASS_KINDS := ["manual", "measured", "estimated", "as_modelled"]


## Returns {ok, errors: PackedStringArray, pack: Dictionary}.
static func load_file(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return _result(PackedStringArray(["cannot read %s (error %d)" % [path, FileAccess.get_open_error()]]), {})
	var json := JSON.new()
	if json.parse(text) != OK:
		return _result(PackedStringArray(["%s: JSON error at line %d: %s" % [path, json.get_error_line(), json.get_error_message()]]), {})
	return validate(json.data)


static func validate(data: Variant) -> Dictionary:
	var errors := PackedStringArray()
	if not data is Dictionary:
		return _result(PackedStringArray(["pack: top level must be an object"]), {})
	var pack: Dictionary = data
	if pack.get("format") != FORMAT:
		errors.append("format: expected '%s'" % FORMAT)
	_identifier(errors, "id", pack.get("id"))
	var asset: Variant = pack.get("asset")
	if not asset is Dictionary or not str(asset.get("path", "")).begins_with("res://") or str(asset.get("root_node", "")).is_empty():
		errors.append("asset: requires a res:// path and a root_node")
	if pack.get("units") != "m":
		errors.append("units: must be 'm'")
	var assemblies: Variant = pack.get("assemblies")
	if not assemblies is Array or assemblies.is_empty():
		errors.append("assemblies: must be a nonempty array")
		assemblies = []
	var parts: Variant = pack.get("parts")
	if not parts is Array or parts.is_empty():
		errors.append("parts: must be a nonempty array")
		parts = []
	var systems: Variant = pack.get("systems", [])
	if not systems is Array or not systems.all(func(v): return v is String and not v.is_empty()):
		errors.append("systems: must be an array of names")
		systems = []
	var ids := {}
	for index in parts.size():
		var base := "parts[%d]" % index
		var part: Variant = parts[index]
		if not part is Dictionary:
			errors.append(base + ": must be an object")
			continue
		var id: Variant = part.get("id")
		_identifier(errors, base + ".id", id)
		if ids.has(id):
			errors.append(base + ".id: duplicate '%s'" % id)
		ids[id] = true
		if str(part.get("node", "")).is_empty():
			errors.append(base + ".node: required")
		if not assemblies.has(part.get("assembly")):
			errors.append(base + ".assembly: not listed in assemblies")
		if part.has("label") and not (part.label is String and not part.label.is_empty()):
			errors.append(base + ".label: must be a nonempty string")
		if part.has("system") and not systems.has(part.get("system")):
			errors.append(base + ".system: not listed in systems")
		for key in ["seat", "explode"]:
			if not _vector(part.get(key)):
				errors.append(base + "." + key + ": must be three finite numbers")
		var mass: Variant = part.get("mass")
		if mass != null:
			if not mass is Dictionary or not _number(mass.get("value")) or float(mass.get("value")) < 0.0 \
					or mass.get("unit") not in ["g", "kg"] or not MASS_KINDS.has(mass.get("kind")) \
					or str(mass.get("source", "")).is_empty():
				errors.append(base + ".mass: requires value >= 0, unit g or kg, a kind and a source")
	for assembly in assemblies:
		if not parts.any(func(p): return p is Dictionary and p.get("assembly") == assembly):
			errors.append("assemblies: '%s' has no parts" % str(assembly))
	return _result(errors, pack if errors.is_empty() else {})


static func _identifier(errors: PackedStringArray, path: String, value: Variant) -> void:
	var regex := RegEx.create_from_string(ID_PATTERN)
	if not value is String or regex.search(value) == null:
		errors.append(path + ": must match " + ID_PATTERN)


static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


static func _vector(value: Variant) -> bool:
	return value is Array and value.size() == 3 and value.all(func(v): return _number(v))


static func _result(errors: PackedStringArray, pack: Dictionary) -> Dictionary:
	return {"ok": errors.is_empty(), "errors": errors, "pack": pack}
