extends RefCounted
class_name AircraftContract

const SPEC_PATH := "res://data/schema/aircraft-contract-v2.json"
const Modules := preload("res://physics/aircraft_modules.gd")
const PhysicalIdentity := preload("res://physics/physical_identity.gd")
const EVIDENCE_FIELDS := ["value", "unit", "kind", "source"]
const EVIDENCE_KINDS := ["manual", "measured", "borrowed", "estimated", "derived"]
static var _rules_by_depth: Dictionary = {}
static var _path_class_cache: Dictionary = {}

static func validate(raw: Variant) -> PackedStringArray:
	var issues := PackedStringArray()
	var rules := _load_rules()
	if rules.is_empty():
		issues.append("Aircraft v2 contract: cannot read %s" % SPEC_PATH)
		return issues
	if not raw is Dictionary:
		issues.append("/: root must be an object")
		return issues
	var root: Dictionary = raw
	_visit(root, "/", rules, root, issues)
	if not issues.is_empty():
		return issues
	# AS-07/14: flight and Workshop share capability/law selection. Classification
	# is validation only: it must not add metadata to the normalized physical model.
	var classification: Dictionary = Modules.classify(root)
	if not classification.ok:
		for diagnostic: Dictionary in classification.diagnostics:
			_issue(issues, "/" + str(diagnostic.path).replace(".", "/"), str(diagnostic.message))
		return issues
	_validate_relations(root, issues)
	issues.append_array(PhysicalIdentity.validate(root))
	return issues

static func _load_rules() -> Dictionary:
	if not _rules_by_depth.is_empty():
		return _rules_by_depth
	if not FileAccess.file_exists(SPEC_PATH):
		return {}
	var file := FileAccess.open(SPEC_PATH, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		_rules_by_depth = _index_rules(parsed)
	return _rules_by_depth

# A wildcard consumes exactly one decoded segment. Group by depth without
# changing declaration order within a family (selectors and first matches).
static func _index_rules(spec: Dictionary) -> Dictionary:
	var by_depth := {}
	for family: String in ["object_rules", "array_rules", "quantity_paths", "string_rules", "enum_paths", "literal_paths"]:
		for rule in spec.get(family, []):
			var pattern := String(rule) if family == "quantity_paths" else String(rule.get("path", ""))
			var parts := _pointer_parts(pattern)
			var bucket: Dictionary = by_depth.get_or_add(parts.size(), {})
			var entries: Array = bucket.get_or_add(family, [])
			entries.append({parts = parts, rule = rule})
	return by_depth

static func _visit(value: Variant, path: String, rules: Dictionary, root: Dictionary, issues: PackedStringArray) -> void:
	if value == null:
		_issue(issues, path, "null values are not supported")
		return

	var classification := _classify_path(path, rules)
	if classification["enum_path"]:
		var allowed: Array = classification["enum_values"]
		if not allowed.has(value):
			_issue(issues, path, "must be one of %s" % str(allowed))
			return
		return
	if classification["string_path"]:
		if not value is String:
			_issue(issues, path, "must be a string")
			return
		if classification["string_nonempty"] and String(value).strip_edges().is_empty():
			_issue(issues, path, "must not be empty")
		return
	if classification["literal_path"]:
		var literal: Variant = classification["literal_value"]
		if not _matches_literal(value, literal):
			_issue(issues, path, "must equal %s" % str(literal))
		return

	if value is Dictionary:
		var object_rules: Array = classification["object_rules"]
		if not object_rules.is_empty():
			var rule := _select_object_rule(object_rules, root)
			if rule.is_empty():
				_issue(issues, path, "has no supported object branch for its selector")
				return
			var prior_issue_count := issues.size()
			_validate_object_shape(value, path, rule, issues)
			if issues.size() > prior_issue_count:
				return
			for key in value.keys():
				_visit(value[key], _append_path(path, String(key)), rules, root, issues)
			return
		if classification["quantity_path"]:
			_validate_quantity(value, path, issues)
			return
		_issue(issues, path, "object is not declared by the v2 contract")
		return

	if value is Array:
		var array_rule: Dictionary = classification["array_rule"]
		if array_rule.is_empty():
			_issue(issues, path, "array is not declared by the v2 contract")
			return
		var minimum := int(array_rule.get("min_items", 0))
		if value.size() < minimum:
			_issue(issues, path, "must contain at least %d item(s)" % minimum)
		for index in value.size():
			_visit(value[index], _append_path(path, str(index)), rules, root, issues)
		return

	# Wrong primitive types at object, array or quantity paths need a useful
	# structural error here instead of relying only on the offline schema.
	if not classification["object_rules"].is_empty():
		_issue(issues, path, "must be an object")
	elif not classification["array_rule"].is_empty():
		_issue(issues, path, "must be an array")
	elif classification["quantity_path"]:
		_issue(issues, path, "must be a quantity object")

static func _validate_object_shape(value: Dictionary, path: String, rule: Dictionary, issues: PackedStringArray) -> void:
	var allowed: Array = rule.get("allowed", [])
	var required: Array = rule.get("required", [])
	for key in required:
		if not value.has(key):
			_issue(issues, path, "missing required field '%s'" % str(key))
	for key in value.keys():
		if not allowed.has(key):
			_issue(issues, _append_path(path, String(key)), "unknown field")

static func _validate_quantity(value: Dictionary, path: String, issues: PackedStringArray) -> void:
	for key in EVIDENCE_FIELDS:
		if not value.has(key):
			_issue(issues, path, "quantity is missing '%s'" % key)
	for key in value.keys():
		if not EVIDENCE_FIELDS.has(key):
			_issue(issues, _append_path(path, String(key)), "unknown quantity field")
	if value.has("value") and value["value"] == null:
		_issue(issues, _append_path(path, "value"), "null quantity values are not supported")
	if value.has("unit") and (not value["unit"] is String or String(value["unit"]).strip_edges().is_empty()):
		_issue(issues, _append_path(path, "unit"), "must be a nonempty string")
	if value.has("source") and (not value["source"] is String or String(value["source"]).strip_edges().is_empty()):
		_issue(issues, _append_path(path, "source"), "must be a nonempty string")
	if value.has("kind") and (not value["kind"] is String or not EVIDENCE_KINDS.has(value["kind"])):
		_issue(issues, _append_path(path, "kind"), "must be a supported evidence kind")

# Coupled physical constraints after registry admission: control/airframe coupling,
# fuel bindings, support topology, inertia and wake dependencies. Numerical ranges
# remain with AircraftData; capability and installed-law choices live in Modules.
static func _validate_relations(root: Dictionary, issues: PackedStringArray) -> void:
	var capabilities: Variant = root.get("capabilities", {})
	var propulsion: Variant = root.get("propulsion", {})
	if not capabilities is Dictionary or not propulsion is Dictionary:
		return
	var gear_kind := String(capabilities.get("gear", ""))
	var propulsion_kind := String(propulsion.get("kind", ""))
	# SG-01: missing propulsion data never implies an unpowered installation.
	var absent := propulsion_kind == "absent"
	if root.start.has("glide_speed") != absent or root.start.has("level_speed") == absent:
		_issue(issues, "/start", "expected only glide_speed for an unpowered aircraft and only level_speed otherwise")
	if root.balance.has("firewall") == absent:
		_issue(issues, "/balance/firewall", "required exactly for powered installations")
	if root.has("receiver_supply") != absent:
		_issue(issues, "/receiver_supply", "required exactly for an unpowered installation")
	if absent:
		if root.balance.has("fuel_state") or root.has("fuel_system"):
			_issue(issues, "/balance", "unpowered installations cannot carry fuel bindings")
		for component in root.get("crash_hull_components", []):
			if component in ["engine", "propeller", "spinner"]:
				_issue(issues, "/crash_hull_components", "unpowered installation names a powertrain component")
	# X8-03/04: elevons exist only on the tailless law, whose pitch control they are; neither stands alone.
	var tailless: bool = capabilities.get("airframe_layout", "") == "tailless"
	if (capabilities.get("controls", "") == "elevon") != tailless:
		_issue(issues, "/capabilities/controls", "elevon controls require airframe_layout tailless, and tailless requires elevons")
	# FWU-24: the tailless law has no horizontal tail, so its ground-effect block carries the induced pair only; every
	# conventional wing keeps the downwash pair for its tail.
	var aero_root: Variant = root.get("aero", {})
	if aero_root is Dictionary and aero_root.get("ground_effect", null) is Dictionary:
		var ground_effect: Dictionary = aero_root.ground_effect
		for key: String in ["downwash_coefficient", "downwash_exponent"]:
			if tailless and ground_effect.has(key):
				_issue(issues, "/aero/ground_effect/" + key, "is not part of the tailless airframe law (no horizontal tail)")
			elif not tailless and not ground_effect.has(key):
				_issue(issues, "/aero/ground_effect", "missing required field '%s'" % key)
	var fuel_consumption: Variant = propulsion.get("fuel_consumption", null)
	var has_liquid_adapter: bool = fuel_consumption is Dictionary
	if has_liquid_adapter:
		var law := String(fuel_consumption.get("law", ""))
		if not root.has("fuel_system"):
			_issue(issues, "/propulsion/fuel_consumption", "requires fuel_system tank bindings")
		if law == "gasoline_bsfc_v1":
			var gasoline_engine: Variant = propulsion.get("engine", {})
			if propulsion_kind != "glow_prop":
				_issue(issues, "/propulsion/fuel_consumption/law", "gasoline_bsfc_v1 requires glow_prop propulsion")
			if gasoline_engine is Dictionary:
				if not gasoline_engine.has("shaft"):
					_issue(issues, "/propulsion/fuel_consumption/law", "gasoline_bsfc_v1 requires the legacy shaft power model")
				if gasoline_engine.has("glow_installation"):
					_issue(issues, "/propulsion/fuel_consumption/law", "cannot be combined with glow_installation")
		elif law == "turbine_map_v1":
			if propulsion_kind != "turbine":
				_issue(issues, "/propulsion/fuel_consumption/law", "turbine_map_v1 requires turbine propulsion")
		else:
			_issue(issues, "/propulsion/fuel_consumption/law", "has no supported finite-liquid law")
	if propulsion_kind == "glow_prop" and propulsion.get("engine", {}).has("glow_installation"):
		if has_liquid_adapter:
			_issue(issues, "/propulsion/fuel_consumption", "cannot be combined with glow_installation")
		if propulsion.engine.has("shaft"):
			_issue(issues, "/propulsion/engine", "glow_installation and legacy shaft are mutually exclusive")

	_validate_gear_relations(root, gear_kind, issues)
	_validate_intended_hull_support_relations(root, issues)

	_validate_inertia_reference(root, issues)
	_validate_slipstream_relations(propulsion, issues)


static func _validate_intended_hull_support_relations(root: Dictionary, issues: PackedStringArray) -> void:
	var has_module := root.has("intended_hull_support")
	var has_capability: bool = root.capabilities.has("landing_support")
	if has_module != has_capability:
		_issue(issues, "/intended_hull_support", "module and capabilities.landing_support must be declared together")
	if not has_module:
		return
	if root.capabilities.get("gear") != "locked_up" or root.has("landing_gear") or root.has("ground"):
		_issue(issues, "/intended_hull_support", "initial intended hull support requires gearless locked_up with no wheel ground module")
	if not root.has("physical_identity_version") or not root.has("crash_hull_ids"):
		_issue(issues, "/intended_hull_support", "complete authored physical hull identity is required")

static func _validate_gear_relations(root: Dictionary, gear_kind: String, issues: PackedStringArray) -> void:
	# Presence and retraction selection were checked by the shared registry.
	if gear_kind == "locked_up":
		return
	var gear: Variant = root.get("landing_gear")
	if not gear is Dictionary:
		return
	var retractable := gear_kind in ["retractable_tricycle", "retractable_taildragger"]
	var contacts: Variant = gear.get("contacts", [])
	if not contacts is Array:
		return
	var balance: Variant = root.get("balance", {})
	if not balance is Dictionary:
		return
	var plan_cg: Variant = balance.get("plan_cg", {})
	if not plan_cg is Dictionary or not plan_cg.get("value", null) is Array:
		return
	var cg_value: Array = plan_cg["value"]
	if cg_value.is_empty() or not _is_number(cg_value[0]):
		return
	var cg_x := float(cg_value[0])
	var names := {}
	var ahead_count := 0
	var aft_count := 0
	for index in contacts.size():
		var contact: Variant = contacts[index]
		if not contact is Dictionary:
			continue
		if retractable != contact.has("retraction_path"):
			_issue(issues, "/landing_gear/contacts/%d/retraction_path" % index, "must be present exactly for retractable gear")
		var name_value: Variant = contact.get("name", null)
		if name_value is String:
			var contact_name := String(name_value).strip_edges()
			if names.has(contact_name):
				_issue(issues, "/landing_gear/contacts/%d/name" % index, "contact names must be unique")
			names[contact_name] = true
		var steering: Variant = contact.get("max_steering", {})
		var position: Variant = contact.get("position", {})
		if not steering is Dictionary or not position is Dictionary:
			continue
		var steering_value: Variant = steering.get("value", null)
		var position_value: Variant = position.get("value", null)
		if not _is_number(steering_value) or not position_value is Array or position_value.is_empty() or not _is_number(position_value[0]):
			continue
		var steering_angle := float(steering_value)
		var contact_x := float(position_value[0])
		if contact_x < cg_x:
			ahead_count += 1
		elif contact_x > cg_x:
			aft_count += 1
		if absf(steering_angle) <= 0.000001:
			continue
		if gear_kind in ["fixed_tricycle", "retractable_tricycle"]:
			if contact_x >= cg_x or steering_angle <= 0.0:
				_issue(issues, "/landing_gear/contacts/%d" % index, "fixed_tricycle steering contact must be ahead of plan CG with positive steering")
		else:
			if contact_x <= cg_x or steering_angle >= 0.0:
				_issue(issues, "/landing_gear/contacts/%d" % index, "taildragger steering contact must be aft of plan CG with negative steering")
	if gear_kind in ["fixed_tricycle", "retractable_tricycle"]:
		if ahead_count < 1 or aft_count < 2:
			_issue(issues, "/landing_gear/contacts", "fixed_tricycle requires at least one contact ahead and two aft of plan CG")
	else:
		if ahead_count < 2 or aft_count < 1:
			_issue(issues, "/landing_gear/contacts", "taildragger requires at least two contacts ahead and one aft of plan CG")

static func _validate_inertia_reference(root: Dictionary, issues: PackedStringArray) -> void:
	var plausibility: Variant = root.get("plausibility", {})
	if not plausibility is Dictionary:
		return
	var inertia: Variant = plausibility.get("inertia_reference", {})
	if not inertia is Dictionary:
		return
	var inertia_value: Variant = inertia.get("value", null)
	if inertia_value is Array:
		for index in inertia_value.size():
			if _is_number(inertia_value[index]) and float(inertia_value[index]) <= 0.0:
				_issue(issues, "/plausibility/inertia_reference/value/%d" % index, "must be greater than zero")

static func _validate_slipstream_relations(propulsion: Dictionary, issues: PackedStringArray) -> void:
	var propeller: Variant = propulsion.get("propeller", {})
	if not propeller is Dictionary:
		return
	if propeller.has("hover_h_force"):
		# FWU-22: a rotor with shaft dynamics: legacy shaft, glow installation or electric motor.
		var engine: Variant = propulsion.get("engine", {})
		var dynamics: bool = propulsion.get("kind") == "electric_prop" \
			or (engine is Dictionary and (engine.has("shaft") or engine.has("glow_installation")))
		if not dynamics or not propeller.has("normal_force") or not propeller.has("thrust_angles"):
			_issue(issues, "/propulsion/propeller/hover_h_force", "requires shaft dynamics (shaft, glow installation or electric motor), normal_force and thrust_angles")
	var slipstream: Variant = propeller.get("slipstream", null)
	if not slipstream is Dictionary:
		return
	if propeller.has("hover_h_force") and slipstream.has("transport_speed_floor"):
		_issue(issues, "/propulsion/propeller/hover_h_force", "transported slipstream does not support local shaft inflow")
	if slipstream.has("wing_stations") and not slipstream.has("propeller_sidewash"):
		_issue(issues, "/propulsion/propeller/slipstream/wing_stations", "requires propeller_sidewash")
	var edge_active: bool = slipstream.has("edge_fraction")
	if slipstream.has("transport_speed_floor") and not edge_active:
		_issue(issues, "/propulsion/propeller/slipstream/transport_speed_floor", "requires edge_fraction")
	if edge_active and not slipstream.has("reverse_fade"):
		_issue(issues, "/propulsion/propeller/slipstream/reverse_fade", "is required when edge_fraction is present")
	if not edge_active and slipstream.has("reverse_fade"):
		_issue(issues, "/propulsion/propeller/slipstream/reverse_fade", "requires edge_fraction")
	if slipstream.has("propeller_sidewash") and (edge_active or slipstream.has("transport_speed_floor")):
		_issue(issues, "/propulsion/propeller/slipstream/propeller_sidewash", "requires the legacy slipstream (no edge_fraction or transport_speed_floor)")
	var pieces: Variant = slipstream.get("pieces", [])
	if not pieces is Array:
		return
	for index in pieces.size():
		var piece: Variant = pieces[index]
		if not piece is Dictionary:
			continue
		var item_path := "/propulsion/propeller/slipstream/pieces/%d" % index
		if edge_active:
			if not piece.has("profile"):
				_issue(issues, item_path + "/profile", "is required for an edge_fraction profile")
			if piece.has("chords"):
				_issue(issues, item_path + "/chords", "must be absent when profile is used")
		else:
			if not piece.has("chords"):
				_issue(issues, item_path + "/chords", "is required for the legacy piece model")
			if piece.has("profile"):
				_issue(issues, item_path + "/profile", "requires edge_fraction")

static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT

static func _matches_literal(value: Variant, expected: Variant) -> bool:
	if _is_number(value) and _is_number(expected):
		return float(value) == float(expected)
	if typeof(value) != typeof(expected):
		return false
	return value == expected

static func _classify_path(path: String, rules: Dictionary) -> Dictionary:
	if _path_class_cache.has(path):
		return _path_class_cache[path]
	var actual := _pointer_parts(path)
	var bucket: Dictionary = rules.get(actual.size(), {})
	var classification := {
		"object_rules": [],
		"array_rule": {},
		"quantity_path": false,
		"string_path": false,
		"string_nonempty": false,
		"enum_path": false,
		"enum_values": [],
		"literal_path": false,
		"literal_value": null,
	}
	for entry: Dictionary in bucket.get("object_rules", []):
		if _path_matches(entry.parts, actual):
			classification["object_rules"].append(entry.rule)
	for entry: Dictionary in bucket.get("array_rules", []):
		if _path_matches(entry.parts, actual):
			classification["array_rule"] = entry.rule
			break
	for entry: Dictionary in bucket.get("quantity_paths", []):
		if _path_matches(entry.parts, actual):
			classification["quantity_path"] = true
			break
	for entry: Dictionary in bucket.get("string_rules", []):
		if _path_matches(entry.parts, actual):
			classification["string_path"] = true
			classification["string_nonempty"] = classification["string_nonempty"] or bool(entry.rule.get("nonempty", false))
	for entry: Dictionary in bucket.get("enum_paths", []):
		if _path_matches(entry.parts, actual):
			classification["enum_path"] = true
			classification["enum_values"] = entry.rule.get("values", [])
			break
	for entry: Dictionary in bucket.get("literal_paths", []):
		if _path_matches(entry.parts, actual):
			classification["literal_path"] = true
			classification["literal_value"] = entry.rule.get("value", null)
			break
	_path_class_cache[path] = classification
	return classification

static func _select_object_rule(rules: Array, root: Dictionary) -> Dictionary:
	for rule in rules:
		var selector: Variant = rule.get("when", null)
		if selector is Dictionary:
			var found := _lookup_pointer(root, String(selector.get("path", "")))
			if not found[0] or not _matches_literal(found[1], selector.get("equals", null)):
				continue
		return rule
	return {}

static func _path_matches(wanted: PackedStringArray, actual: PackedStringArray) -> bool:
	if wanted.size() != actual.size():
		return false
	for index in wanted.size():
		if wanted[index] != "*" and wanted[index] != actual[index]:
			return false
	return true

static func _pointer_parts(pointer: String) -> PackedStringArray:
	if pointer.is_empty() or pointer == "/":
		return PackedStringArray()
	var raw_parts := pointer.trim_prefix("/").split("/", false)
	var result := PackedStringArray()
	for part in raw_parts:
		result.append(String(part).replace("~1", "/").replace("~0", "~"))
	return result

static func _append_path(path: String, key: String) -> String:
	var escaped := key.replace("~", "~0").replace("/", "~1")
	return ("" if path == "/" else path) + "/" + escaped

static func _lookup_pointer(root: Dictionary, pointer: String) -> Array:
	var current: Variant = root
	for segment in _pointer_parts(pointer):
		if not current is Dictionary or not current.has(segment):
			return [false, null]
		current = current[segment]
	return [true, current]

static func _issue(issues: PackedStringArray, path: String, message: String) -> void:
	issues.append("%s: %s" % [path, message])

