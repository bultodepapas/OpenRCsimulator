extends SceneTree
## SG-01/02A. The experimental Home activity remains separate from the stock aircraft catalog.
const Data := preload("res://physics/aircraft_data.gd")
const Modules := preload("res://physics/aircraft_modules.gd")
const Contacts := preload("res://physics/aircraft_contact_contract.gd")
const Compiler := preload("res://workshop/compiler.gd")
const Role := preload("res://physics/intended_hull_support.gd")
const M := preload("res://physics/math3d.gd")
const FIXTURE := "res://data/aircraft/glider/glider_trainer.json"
var failures := 0


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	var loaded := Data.load_file(FIXTURE)
	check(loaded.ok, str(loaded.errors))
	if loaded.ok:
		var model: Dictionary = loaded.model
		check(model.propulsion == {"kind": "absent"}, "no synthetic engine")
		check(model.glide_speed == 10.0 and model.start_speed == 10.0, "explicit glide speed")
		check(is_equal_approx(model.mass_kg, 0.9) and is_equal_approx(model.cg_le[0], 0.08), "balanced receiver pack")
		var contacts := Contacts.describe(model, true)
		check(contacts.ok, str(contacts.errors))
		if contacts.ok:
			check(contacts.rotor_disc.is_empty() and contacts.rotor_id == "" and contacts.propulsion_id == "", "no rotor")
		_check_support(model.intended_hull_support)
		var classified := Modules.classify(raw)
		check("propulsion.absent.v1" in classified.modules, "classified absence")
		for field: String in ["propulsion_id", "rotor_id", "receiver_id"]:
			var forged := model.duplicate(true)
			forged.physical_identity[field] = "forged"
			check(not Contacts.describe(forged, true).ok, "reject forged " + field)
		var compiled := Compiler.compile(raw, Compiler.defaults())
		check(compiled.ok and compiled.summary.propulsion_family == "absent", "Workshop read")
		for edit: String in ["scale", "power_multiplier", "weight_multiplier", "control_multiplier", "tank_capacity_multiplier"]:
			var recipe := Compiler.defaults()
			recipe[edit] = 1.1
			check(not Compiler.compile(raw, recipe).ok, "refuse unsupported edit " + edit)
		var legacy := Data.legacy_v1_input(raw)
		check(not Data.validate_and_derive(legacy).ok, "no legacy bypass")
	for change: Dictionary in [{propulsion = {}}, {propulsion = {kind = null}}, {propulsion = {kind = "unknown"}},
			{propulsion = {kind = "absent", id = "fake"}}, {propulsion = {kind = "absent", engine = {}}},
			{receiver_supply = {inventory_id = "unknown"}}, {start = {}},
			{start = {level_speed = raw.start.glide_speed, glide_speed = raw.start.glide_speed}}]:
		var invalid := raw.duplicate(true)
		invalid.merge(change, true)
		check(not Data.validate_and_derive(invalid).ok, "reject " + str(change.keys()))
	for key: String in ["receiver_supply", "physical_identity_version", "intended_hull_support", "propulsion"]:
		var invalid := raw.duplicate(true)
		invalid.erase(key)
		check(not Data.validate_and_derive(invalid).ok, "missing " + key)
	print("SG-01/02A trainer data failures = ", failures)
	quit(1 if failures else 0)


func _check_support(support: Dictionary) -> void:
	var probes := PackedStringArray(support.allowed_contact_ids)
	var normal := PackedFloat64Array([0, 0, -1])
	var rate := PackedFloat64Array([0, 0, 0])
	var upright := M.q_from_euler(0, 0, 0)
	var observation := Role.evaluate(support, probes, upright, normal, rate, support.required_hull_law)
	check(observation.ok and observation.controlled and observation.stop_support, "belly supported at rest")
	observation = Role.evaluate(support, probes, M.q_from_euler(0, 0, PI), normal, rate, support.required_hull_law)
	check(observation.ok and not observation.intended_support, "inverted belly contact")
	probes.append("wing_left")
	observation = Role.evaluate(support, probes, upright, normal, rate, support.required_hull_law)
	check(observation.ok and not observation.intended_support, "a wing strike is incidental")
