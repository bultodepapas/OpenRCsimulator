## XPL-02: loader and validator for `openrc-exploration v1` packs (docs/plans/aircraft-exploration-mode.md).
## A pack names one model's parts, assemblies and measured explode offsets; parts may carry an English `label` and a
## `system` listed in the optional top-level `systems`; an optional `view` {yaw_deg, pitch_deg} is the angle the explorer
## opens on. Invalid packs are refused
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
	# Optional opening view: the angle the explorer first shows the pack from (an engine bench from ahead).
	if pack.has("view"):
		var view: Variant = pack.get("view")
		if not view is Dictionary or not _number_in(view.get("yaw_deg"), -360.0, 360.0) \
				or not _number_in(view.get("pitch_deg"), -85.0, 85.0):
			errors.append("view: yaw_deg in [-360, 360] and pitch_deg in [-85, 85] degrees")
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
		for key in ["added", "section_only", "hidden_in_section", "effect"]:
			if part.has(key) and not part.get(key) is bool:
				errors.append(base + "." + key + ": must be true or false")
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
	var mechanisms: Variant = pack.get("mechanisms", [])
	if not mechanisms is Array:
		errors.append("mechanisms: must be an array")
		mechanisms = []
	for index in mechanisms.size():
		_mechanism(errors, "mechanisms[%d]" % index, mechanisms[index], ids)
	var labs: Variant = pack.get("labs", [])
	if not labs is Array:
		errors.append("labs: must be an array")
		labs = []
	for index in labs.size():
		var lab: Variant = labs[index]
		if not lab is Dictionary or str(lab.get("label", "")).is_empty() or not str(lab.get("script", "")).begins_with("res://"):
			errors.append("labs[%d]: needs an id, a label and a res:// script" % index)
		else:
			_identifier(errors, "labs[%d].id" % index, lab.get("id"))
	var flows: Variant = pack.get("flows", [])
	if not flows is Array:
		errors.append("flows: must be an array")
		flows = []
	for index in flows.size():
		var flow: Variant = flows[index]
		if not flow is Dictionary or not flow.get("parts") is Array or flow.parts.size() < 2 \
				or not flow.parts.all(func(id): return ids.has(id)) or str(flow.get("label", "")).is_empty():
			errors.append("flows[%d]: needs a label and two or more known parts in order" % index)
	return _result(errors, pack if errors.is_empty() else {})


## XPL-06/07: a sampled rig of the source file. Values ascend; every track has one [dx, dy, dz, qx, qy, qz, qw]
## per value with a unit quaternion; visibility tracks hold one 0 or 1 per value. Cyclic values span one turn.
static func _mechanism(errors: PackedStringArray, base: String, mechanism: Variant, ids: Dictionary) -> void:
	if not mechanism is Dictionary:
		errors.append(base + ": must be an object")
		return
	_identifier(errors, base + ".id", mechanism.get("id"))
	if str(mechanism.get("label", "")).is_empty():
		errors.append(base + ".label: required")
	if not mechanism.get("kind") in ["cyclic", "range"]:
		errors.append(base + ".kind: must be cyclic or range")
	var values: Variant = mechanism.get("values")
	if not values is Array or values.size() < 2 or not values.all(func(v): return _number(v)):
		errors.append(base + ".values: needs at least two numbers")
		return
	for k in range(values.size() - 1):
		if float(values[k + 1]) <= float(values[k]):
			errors.append(base + ".values: must ascend")
			return
	var tracks: Variant = mechanism.get("parts", {})
	if not tracks is Dictionary:
		errors.append(base + ".parts: must be an object")
		return
	for id in tracks:
		var track: Variant = tracks[id]
		if not ids.has(id):
			errors.append(base + ".parts." + str(id) + ": not a part")
		elif not track is Array or track.size() != values.size():
			errors.append(base + ".parts." + str(id) + ": needs one sample per value")
		elif not track.all(_sample_ok):
			errors.append(base + ".parts." + str(id) + ": samples are [dx, dy, dz, qx, qy, qz, qw] with a unit quaternion")
	var visibility: Variant = mechanism.get("visibility", {})
	if not visibility is Dictionary:
		errors.append(base + ".visibility: must be an object")
		return
	for id in visibility:
		var shown: Variant = visibility[id]
		if not ids.has(id) or not shown is Array or shown.size() != values.size() or not shown.all(func(v): return _number(v) and (float(v) == 0.0 or float(v) == 1.0)):
			errors.append(base + ".visibility." + str(id) + ": one 0 or 1 per value of a known part")


static func _sample_ok(sample: Variant) -> bool:
	if not sample is Array or sample.size() != 7 or not sample.all(func(v): return _number(v)):
		return false
	return absf(Vector4(sample[3], sample[4], sample[5], sample[6]).length() - 1.0) < 1e-3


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


static func _number_in(value: Variant, low: float, high: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value) >= low and float(value) <= high
