## FWU-12. Protect drive-specific admission and the typed shape used by checkpoints.
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const DATA := "res://data/aircraft/"
const STIK := "jensen_ugly_stik_60"
const SHAFT := "p51d_mustang_120"
const GLOW := "gp_extra_300s_60"
const ELECTRIC := "extra_300_electric"
const TERMS := ["normal_force", "hover_h_force", "pfactor_moment", "slipstream"]

var checks := 0
var failures := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _input(name: String) -> Dictionary:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA + name + ".json"))
	return AD.legacy_v1_input(raw).propulsion


func _parse(input: Dictionary, label: String, refusal := "", domain := {}) -> Dictionary:
	var errors := PackedStringArray()
	var prop := AD._propulsion(errors, input, domain)
	var ok := errors.is_empty() if refusal.is_empty() else refusal in " ".join(errors)
	_check(ok, "%s expected '%s', got %s" % [label, refusal, errors])
	return prop


func _shape(name: String, expected: Array) -> void:
	var loaded := AD.load_file(DATA + name + ".json")
	_check(loaded.ok, name + " public loader")
	if not loaded.ok:
		return
	var keys := []
	for key in loaded.model.propulsion:
		if String(key) in TERMS:
			keys.append(key)
	# A String and a StringName can look up the same field and serialize differently.
	_check(var_to_bytes(keys) == var_to_bytes(expected), name + " optional key order and types")


func _drive(name: String) -> void:
	var input := _input(name)
	var prop: Dictionary = input.propeller
	for key: String in TERMS:
		prop.erase(key)
	prop.erase("thrust_angles")
	var electric := name == ELECTRIC
	var base := _parse(input, name + " bare")
	_check(base.has("axis") == electric, name + " default axis presence")
	if electric:
		_check(base.axis == PackedFloat64Array([1.0, 0.0, 0.0]), name + " default axis value")

	var donor: Dictionary = _input(GLOW).propeller
	for key: String in ["normal_force", "pfactor_moment", "slipstream"]:
		prop[key] = donor[key]
		_parse(input, name + " " + key, key + ": needs thrust_angles")
		prop.erase(key)
	prop.thrust_angles = donor.thrust_angles
	prop.normal_force = donor.normal_force
	prop.hover_h_force = donor.hover_h_force
	_parse(input, name + " hover", "requires shaft dynamics" if name == STIK else "")
	prop.erase("normal_force")
	_parse(input, name + " hover alone", "hover_h_force: requires")
	prop.erase("hover_h_force")

	for row: Array in prop.cp_table.value:
		row[1] = 0.05
	var positive := _parse(input, name + " positive Cp")
	_check(positive.has("cp_min") == (name == SHAFT), name + " zero lower bound presence")
	if name == SHAFT:
		_check(positive.cp_min == 0.0, name + " zero lower bound value")
	prop.cp_table.value[-1][1] = -0.01
	var windmill := name == SHAFT or electric
	var negative := _parse(input, name + " negative Cp", "" if windmill else "propulsion.propeller.cp_table")
	if windmill:
		_check(negative.cp_min == -0.01, name + " minimum Cp")
	prop.cp_table.value = []
	_parse(input, name + " truncated Cp", "needs at least 2 rows")


func _initialize() -> void:
	_shape(GLOW, [&"normal_force", &"hover_h_force", &"pfactor_moment", &"slipstream"])
	_shape(ELECTRIC, ["normal_force", "pfactor_moment", "slipstream"])
	for name: String in [STIK, SHAFT, GLOW, ELECTRIC]:
		_drive(name)
	var domain := {"propulsion.propeller.diameter": 2.0}
	for name: String in [STIK, ELECTRIC]:
		var input := _input(name)
		input.propeller.diameter.value = 2.5
		_parse(input, name + " stock limits", "diameter")
		_parse(input, name + " virtual limits", "diameter" if name == ELECTRIC else "", domain)
	print("FWU-12 propeller parsing: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
