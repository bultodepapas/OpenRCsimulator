extends SceneTree

const AircraftData := preload("res://physics/aircraft_data.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Compiler := preload("res://workshop/compiler.gd")
const Parameters := preload("res://workshop/parameters.gd")
const Propulsion := preload("res://physics/propulsion.gd")
const Session := preload("res://sim/flight_session.gd")
const Trial := preload("res://workshop/trial.gd")
const Store := preload("res://workshop/store.gd")
const Bundle := preload("res://workshop/bundle.gd")
const STIK_PATH := "res://data/aircraft/jensen_ugly_stik_60.json"
const ELECTRIC_PATH := "res://data/aircraft/turbo_lumber_evolution.json"
const GLOW_PATH := "res://data/aircraft/gp_extra_300s_60.json"
const SIMILARITY_FLEET := {
	"Extra 300S": GLOW_PATH,
	"P-51D": "res://data/aircraft/p51d_mustang_120.json",
	"Big Gasser (hub force)": "res://data/aircraft/big_gasser_123.json",
	"MoonRunner X99": "res://data/aircraft/moonrunner_x99.json",
}
const RHO := 1.225
const DOMAIN_TAG := "_workshop_quantity_domain"

var _checks := 0
var _failures := 0


func _check(label: String, condition: bool, detail := "") -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	var bytes := FileAccess.get_file_as_bytes(STIK_PATH)
	var parser := JSON.new()
	var parse_error := parser.parse(bytes.get_string_from_utf8())
	_check("authentic stock Stik source parses", parse_error == OK and parser.data is Dictionary)
	if parse_error != OK or not parser.data is Dictionary:
		_finish()
		return
	var base: Dictionary = parser.data
	var snapshot: Dictionary = base.duplicate(true)
	var checked: Dictionary = AircraftData.validate_and_derive(base)
	_check("stock source passes the ordinary strict aircraft validator", bool(checked.get("ok", false)), str(checked.get("errors", [])))
	if not checked.get("ok", false):
		_finish()
		return
	var baseline: Dictionary = Compiler.compile(base, {})
	_check("default recipe is an exact successful no-op", bool(baseline.get("ok", false)) and baseline.get("raw", {}) == base,
		str(baseline.get("errors", [])))
	_check("old recipes retain the legacy compiler identity",
		Compiler.version_for_recipe({}) == Compiler.COMPILER_VERSION
			and Compiler.version_for_recipe({"scale": 0.35}) == Compiler.COMPILER_VERSION
			and Compiler.version_for_recipe({"scale": 2.25}) == Compiler.COMPILER_VERSION)
	_check("virtual endpoints select an explicitly versioned compiler",
		Compiler.version_for_recipe({"scale": Parameters.MIN_SCALE}) == Compiler.VIRTUAL_SIZE_COMPILER_VERSION
			and Compiler.version_for_recipe({"scale": Parameters.MAX_SCALE}) == Compiler.VIRTUAL_SIZE_COMPILER_VERSION)
	var explicit_model: Dictionary = Parameters.validate({"size_model": Parameters.VIRTUAL_SIZE_MODEL})
	_check("supported explicit size model is accepted and versioned",
		bool(explicit_model.get("ok", false))
			and Compiler.version_for_recipe(explicit_model.get("values", {})) == Compiler.VIRTUAL_SIZE_COMPILER_VERSION)

	_test_endpoint_matrix(base, bytes, baseline.data.model)
	_test_persistence(bytes)
	_test_strict_rejections(base)
	_test_invalid_bases(base)
	_test_domain_rejections(base)
	_test_control_limit(base)
	_test_module_refusals()
	_test_normal_force_similarity(base)
	_test_normal_force_law_fleet()
	_check("all compile/freeze paths leave the authentic source untouched", base == snapshot)
	print("Workshop virtual size: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_endpoint_matrix(base: Dictionary, base_bytes: PackedByteArray, base_model: Dictionary) -> void:
	for scale_value: float in [Parameters.MIN_SCALE, Parameters.MAX_SCALE]:
		for mass_policy: String in Parameters.MASS_POLICIES:
			var recipe := {"scale": scale_value, "mass_policy": mass_policy}
			var compiled: Dictionary = Compiler.compile(base, recipe)
			var label := "%.0f%% %s" % [scale_value * 100.0, mass_policy]
			_check(label + " compiles through the virtual dimensional domain", bool(compiled.get("ok", false)),
				str(compiled.get("errors", [])))
			if not compiled.get("ok", false):
				continue
			var model: Dictionary = compiled.data.model
			var mass_ratio := pow(scale_value, 2.0 if mass_policy == "constant_wing_loading" else 3.0)
			var base_liquid_mass := _liquid_kg(base_model)
			var expected_mass := (float(base_model.mass_kg) - base_liquid_mass) * mass_ratio \
				+ base_liquid_mass * pow(scale_value, 3.0)
			_check(label + " derives actual geometry and inventory mass at the requested scale",
				is_equal_approx(float(model.reference.b), float(base_model.reference.b) * scale_value)
					and is_equal_approx(float(model.reference.S), float(base_model.reference.S) * pow(scale_value, 2.0))
					and is_equal_approx(float(model.mass_kg), expected_mass)
					and is_equal_approx(_liquid_kg(model), base_liquid_mass * pow(scale_value, 3.0)),
				"derived span/area/mass=%s/%s/%s" % [model.reference.b, model.reference.S, model.mass_kg])
			var strict_raw: Dictionary = AircraftData.validate_and_derive(compiled.raw)
			_check(label + " raw candidate still fails the ordinary stock-unit validator",
				not bool(strict_raw.get("ok", false)), str(strict_raw.get("errors", [])))
			_check(label + " compiler strips all private quantity-domain tags",
				not _contains_key(compiled.raw, DOMAIN_TAG))
			var throws: Dictionary = compiled.raw.get("controls", {}).get("max_throw", {})
			var bounded_throws: bool = not throws.is_empty() and throws == base.controls.max_throw
			for throw_key: String in throws:
				var throw: Dictionary = throws[throw_key]
				bounded_throws = bounded_throws and typeof(throw.get("value")) in [TYPE_INT, TYPE_FLOAT] \
					and float(throw.value) >= 1.0 and float(throw.value) <= 60.0
			_check(label + " leaves control maximum travel inside the ordinary 1–60° bound", bounded_throws)

			var frozen: Dictionary = Trial.freeze({"base_id": str(base.id), "base_bytes": base_bytes, "recipe": recipe})
			_check(label + " freezes with the endpoint's compiler identity",
				bool(frozen.get("ok", false))
					and frozen.get("identity", {}).get("compiler", "") == Compiler.version_for_recipe(recipe)
					and float(frozen.get("scale", -1.0)) == scale_value,
				str(frozen.get("errors", [])))
			if not frozen.get("ok", false):
				continue
			_check(label + " frozen data retains the compiled physical model",
				_physical_projection(frozen.data.model) == _physical_projection(model))
			var session: Node = Session.new()
			session.physics_enabled = false
			session.setup("", str(frozen.data.model.id), frozen.data)
			_check(label + " frozen aircraft passes session startup and trim",
				bool(session.aircraft.get("ok", false)) and bool(session.start.get("ok", false)) and session.is_flyable(),
				str(session.get("pause_reason")))
			session.free()


func _test_persistence(base_bytes: PackedByteArray) -> void:
	var storage_root := "user://workshop_virtual_size_test_%d_%d" % [int(Time.get_unix_time_from_system()), Time.get_ticks_usec()]
	for invalid_model: Variant in [true, "virtual_similarity_v2"]:
		var invalid_recipe: Dictionary = Parameters.defaults()
		invalid_recipe["size_model"] = invalid_model
		var refused: Dictionary = Store.save_variant("Invalid size model", Catalog.DEFAULT_ID, base_bytes, invalid_recipe, "", storage_root)
		_check("storage refuses malformed or future size models", not refused.get("ok", false))
	for scale_value: float in [Parameters.MIN_SCALE, 1.0, Parameters.MAX_SCALE]:
		var recipe: Dictionary = Parameters.defaults()
		recipe.scale = scale_value
		recipe["size_model"] = Parameters.VIRTUAL_SIZE_MODEL
		var saved: Dictionary = Store.save_variant("Virtual size persistence", Catalog.DEFAULT_ID, base_bytes, recipe, "", storage_root)
		_check("explicit virtual size saves at %s" % scale_value, saved.get("ok", false), str(saved.get("errors", [])))
		if not saved.get("ok", false): continue
		var loaded: Dictionary = Store.load_variant(saved.variant.id, storage_root)
		_check("disk reload retains exact recipe and virtual compiler", loaded.get("ok", false)
			and loaded.get("variant", {}).get("recipe", {}) == recipe
			and loaded.get("variant", {}).get("compiler_version", "") == Compiler.VIRTUAL_SIZE_COMPILER_VERSION,
			str(loaded.get("errors", [])))
		if not loaded.get("ok", false): continue
		var exported: Dictionary = Bundle.export_variant(loaded.variant)
		_check("virtual build exports as a source-plus-recipe bundle", exported.get("ok", false), str(exported.get("errors", [])))
		if not exported.get("ok", false): continue
		var decoded: Dictionary = Bundle.decode(exported.bytes)
		_check("virtual bundle decodes with its exact source and recipe", decoded.get("ok", false)
			and decoded.get("payload", {}).get("base_bytes", PackedByteArray()) == base_bytes
			and decoded.get("payload", {}).get("recipe", {}) == recipe, str(decoded.get("errors", [])))
		if not decoded.get("ok", false): continue
		var restored: Dictionary = Trial.freeze(decoded.payload)
		var original: Dictionary = Trial.freeze({"base_id": Catalog.DEFAULT_ID, "base_bytes": base_bytes, "recipe": recipe})
		_check("portable virtual build restores the exact physical trial", restored.get("ok", false) and original.get("ok", false)
			and restored.get("raw_bytes", PackedByteArray()) == original.get("raw_bytes", PackedByteArray())
			and restored.get("data", {}) == original.get("data", {}), str(restored.get("errors", [])))


func _test_strict_rejections(base: Dictionary) -> void:
	for invalid_recipe: Dictionary in [
		{"scale": Parameters.MIN_SCALE, "size_model": "virtual_similarity_v2"},
		{"scale": Parameters.MIN_SCALE, "size_model": true},
		{"scale": Parameters.MAX_SCALE, "size_model": ""},
	]:
		var checked: Dictionary = Parameters.validate(invalid_recipe)
		var compiled: Dictionary = Compiler.compile(base, invalid_recipe)
		_check("invalid optional size_model is rejected before compilation",
			not bool(checked.get("ok", false)) and not bool(compiled.get("ok", false)), str(checked.get("errors", [])))
	for malformed: Dictionary in _malformed_sources(base):
		var compiled: Dictionary = Compiler.compile(malformed, {"scale": Parameters.MIN_SCALE})
		_check("malformed source, evidence, boolean, or nonfinite input cannot enter virtual scaling",
			not bool(compiled.get("ok", false)), str(compiled.get("errors", [])))


func _malformed_sources(base: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var empty_source: Dictionary = base.duplicate(true)
	empty_source.reference.wing_span.source = "  "
	out.append(empty_source)
	var boolean_quantity: Dictionary = base.duplicate(true)
	boolean_quantity.reference.wing_span.value = true
	out.append(boolean_quantity)
	var nonfinite_quantity: Dictionary = base.duplicate(true)
	nonfinite_quantity.reference.wing_span.value = NAN
	out.append(nonfinite_quantity)
	var unknown_field: Dictionary = base.duplicate(true)
	unknown_field["unrecognized_source_field"] = true
	out.append(unknown_field)
	return out


func _test_invalid_bases(base: Dictionary) -> void:
	var area_mismatch: Dictionary = base.duplicate(true)
	area_mismatch.reference.wing_area.value *= 1.1
	var cg_mismatch: Dictionary = base.duplicate(true)
	cg_mismatch.balance.plan_cg.value[0] += 0.1
	var inventory_mismatch: Dictionary = base.duplicate(true)
	inventory_mismatch.inventory[0].mass.value *= 4.0
	for entry: Array in [
		["area", area_mismatch], ["CG", cg_mismatch], ["inventory", inventory_mismatch],
	]:
		var invalid_base: Dictionary = entry[1]
		var checked: Dictionary = AircraftData.validate_and_derive(invalid_base)
		var compiled: Dictionary = Compiler.compile(invalid_base, {"scale": Parameters.MIN_SCALE})
		_check("base with inconsistent %s is refused before scaling" % str(entry[0]),
			not bool(checked.get("ok", false)) and not bool(compiled.get("ok", false)),
			"validator=%s compiler=%s" % [checked.get("errors", []), compiled.get("errors", [])])


func _test_domain_rejections(base: Dictionary) -> void:
	for domain: Dictionary in [
		{"aero.coefficients.CLa": 10.0},
		{"controls.max_throw.aileron": 10.0},
		{"not.a.transformed.quantity": 2.0},
		{"reference.wing_span": NAN},
	]:
		var checked: Dictionary = AircraftData.validate_virtual_scale(base, domain)
		_check("virtual validation rejects forged coefficient/control/unknown/nonfinite domains",
			not bool(checked.get("ok", false)), str(checked.get("errors", [])))


func _test_control_limit(base: Dictionary) -> void:
	var recipe := {"scale": Parameters.MIN_SCALE, "control_multiplier": Parameters.MAX_CONTROL_MULTIPLIER}
	var compiled: Dictionary = Compiler.compile(base, recipe)
	_check("explicit control travel transform remains within standard stock bounds",
		bool(compiled.get("ok", false)), str(compiled.get("errors", [])))
	if not compiled.get("ok", false):
		return
	for key: String in compiled.raw.controls.max_throw:
		var angle: float = float(compiled.raw.controls.max_throw[key].value)
		_check("control travel %s is still ≤ 60 degrees" % key, angle <= 60.0, str(angle))


func _test_module_refusals() -> void:
	for source_path: String in [ELECTRIC_PATH, GLOW_PATH]:
		var base := _read(source_path)
		var label := "electric" if source_path == ELECTRIC_PATH else "finite-glow"
		var checked: Dictionary = AircraftData.validate_and_derive(base)
		_check(label + " source remains strictly valid", bool(checked.get("ok", false)), str(checked.get("errors", [])))
		if not checked.get("ok", false):
			continue
		var refused: Dictionary = Compiler.compile(base, {"scale": Parameters.MIN_SCALE})
		_check(label + " unsupported virtual size transform is refused", not bool(refused.get("ok", false))
			and str(refused.get("errors", [])).contains("scale"), str(refused.get("errors", [])))


## WS-NF: the propeller normal force F = -C_N(J) rho n^2 D^4 v_c/V and the P-factor moment M = -C_M(J) rho n^2 D^5 v_c/V
## (physics/propulsion.gd, _crossflow) are nondimensional in the same sense as thrust T = C_T(J) rho n^2 D^4. A compiled
## candidate at the same advance ratio J = V/(nD) and incidence must therefore load F by (n'/n)^2 (D'/D)^4, M by
## (n'/n)^2 (D'/D)^5, and leave the nondimensional moment contribution about the CG unchanged. The RPM and diameter
## ratios are read from the compiled model, not recomputed from the recipe.
func _test_normal_force_similarity(base: Dictionary) -> void:
	var base_data: Dictionary = AircraftData.validate_and_derive(base)
	var base_prop: Dictionary = base_data.model.propulsion
	_check("stock Stik authors the propeller normal-force and P-factor tables",
		base_prop.has("normal_force") and base_prop.has("pfactor_moment"))
	var recipes := [
		{"label": "80% geometric", "recipe": {"scale": 0.8, "mass_policy": "geometric"}, "froude": true},
		{"label": "125% geometric", "recipe": {"scale": 1.25, "mass_policy": "geometric"}, "froude": true},
		{"label": "80% constant wing loading", "recipe": {"scale": 0.8}, "froude": false},
		{"label": "125% constant wing loading, weight 1.5", "recipe": {"scale": 1.25, "weight_multiplier": 1.5}, "froude": false},
		{"label": "125% geometric, power 1.5", "recipe": {"scale": 1.25, "mass_policy": "geometric", "power_multiplier": 1.5}, "froude": false},
		{"label": "weight 0.7 and power 0.6 at full size", "recipe": {"weight_multiplier": 0.7, "power_multiplier": 0.6}, "froude": false},
	]
	for entry: Dictionary in recipes:
		var label: String = entry.label
		var compiled: Dictionary = Compiler.compile(base, entry.recipe)
		_check(label + " compiles for the normal-force Stik", bool(compiled.get("ok", false)), str(compiled.get("errors", [])))
		if not compiled.get("ok", false):
			continue
		var prop: Dictionary = compiled.data.model.propulsion
		_check(label + " leaves the normal-force and P-factor tables bit-identical (as ct and cp)",
			prop.normal_force == base_prop.normal_force and prop.pfactor_moment == base_prop.pfactor_moment
				and prop.ct == base_prop.ct and prop.cp == base_prop.cp)
		var rpm_ratio: float = float(prop.max_rpm) / float(base_prop.max_rpm)
		var diameter_ratio: float = float(prop.diameter) / float(base_prop.diameter)
		var scale_value: float = float(entry.recipe.get("scale", 1.0))
		_check(label + " scales the diameter by s", absf(diameter_ratio / scale_value - 1.0) < 1.0e-12)
		var errors := _similarity_errors(base_data.model, compiled.data.model, rpm_ratio, diameter_ratio, rpm_ratio * diameter_ratio)
		_check(label + " same-J normal force follows n^2 D^4 (max relative error %s)" % String.num_scientific(errors.force), errors.force < 1.0e-9)
		_check(label + " same-J P-factor moment follows n^2 D^5 (max relative error %s)" % String.num_scientific(errors.moment), errors.moment < 1.0e-9)
		_check(label + " same-J thrust follows n^2 D^4 (max relative error %s)" % String.num_scientific(errors.thrust), errors.thrust < 1.0e-9)
		_check(label + " normal-force coupling keeps its thrust ratio (max relative error %s)" % String.num_scientific(errors.coupling), errors.coupling < 1.0e-9)
		_check(label + " nondimensional moment contribution about the CG is unchanged (max relative error %s)" % String.num_scientific(errors.stability),
			errors.stability < 1.0e-9)
		if bool(entry.froude):
			# Froude similarity at the reference trim: n' = n/sqrt(s), V' = V sqrt(s) under m ~ s^3, so F scales as s^3 and M as s^4.
			var exact_s: float = scale_value
			_check(label + " Froude: RPM ratio is 1/sqrt(s)", absf(rpm_ratio * sqrt(exact_s) - 1.0) < 1.0e-12)
			var froude := _similarity_errors(base_data.model, compiled.data.model, 1.0 / sqrt(exact_s), exact_s, sqrt(exact_s),
				pow(exact_s, 3.0), pow(exact_s, 4.0))
			_check(label + " Froude: normal force scales as s^3 (max relative error %s)" % String.num_scientific(froude.force), froude.force < 1.0e-9)
			_check(label + " Froude: P-factor moment scales as s^4 (max relative error %s)" % String.num_scientific(froude.moment), froude.moment < 1.0e-9)
		# The reference speed follows the total mass ratio and the RPM the dry-build ratio (compiler.gd), so the reference advance
		# ratio moves by sqrt(total/dry) and by p^(-1/3): exactly 1 for the geometric policy, where liquid and dry build coincide.
		var power: float = float(entry.recipe.get("power_multiplier", 1.0))
		var j_base: float = float(base.start.level_speed.value) / (float(base_prop.max_rpm) / 60.0 * float(base_prop.diameter))
		var j_cand: float = float(compiled.raw.start.level_speed.value) / (float(prop.max_rpm) / 60.0 * float(prop.diameter))
		var total_over_dry: float = (float(compiled.data.model.mass_kg) / float(base_data.model.mass_kg)) / float(compiled.summary.mass_ratio)
		_check(label + " reference advance ratio moves only by sqrt(total/dry mass) and p^(-1/3) (%s -> %s)" % [j_base, j_cand],
			absf(j_cand * pow(power, 1.0 / 3.0) / j_base - sqrt(total_over_dry)) < 1.0e-12)
		if bool(entry.froude):
			_check(label + " Froude: the reference advance ratio is unchanged at p = 1", absf(j_cand * pow(power, 1.0 / 3.0) / j_base - 1.0) < 1.0e-12)


## Max relative errors (over crossflow directions, speeds and rpm) between candidate loads and the same-J, same-incidence
## prediction. Candidate speed = base speed x speed_ratio; candidate rpm = base rpm x rpm_ratio. force_power/moment_power
## override the expected factors (n^2 D^4 and n^2 D^5 by default).
func _similarity_errors(base_model: Dictionary, model: Dictionary, rpm_ratio: float, diameter_ratio: float,
		speed_ratio: float, force_factor := -1.0, moment_factor := -1.0) -> Dictionary:
	var base_prop: Dictionary = base_model.propulsion
	var prop: Dictionary = model.propulsion
	var expected_force: float = rpm_ratio * rpm_ratio * pow(diameter_ratio, 4.0) if force_factor < 0.0 else force_factor
	var expected_moment: float = rpm_ratio * rpm_ratio * pow(diameter_ratio, 5.0) if moment_factor < 0.0 else moment_factor
	var glow: bool = Propulsion.is_glow(base_prop)
	var base_hub: PackedFloat64Array = base_prop.offset
	var similar_hub := {"offset": PackedFloat64Array([base_hub[0] * diameter_ratio, base_hub[1] * diameter_ratio, base_hub[2] * diameter_ratio])}
	var result := {"force": 0.0, "moment": 0.0, "thrust": 0.0, "coupling": 0.0, "stability": 0.0}
	var directions := [
		PackedFloat64Array([0.96, 0.10, 0.25]),
		PackedFloat64Array([0.10, 0.30, 0.90]),
		PackedFloat64Array([0.98, -0.20, 0.05]),
	]
	for direction: PackedFloat64Array in directions:
		var norm := sqrt(direction[0] * direction[0] + direction[1] * direction[1] + direction[2] * direction[2])
		for rpm: float in [4500.0, 9000.0, 12000.0]:
			for speed: float in [1.5, 8.0, 15.0, 30.0, 60.0, 90.0]:
				var v_base := PackedFloat64Array([direction[0] / norm * speed, direction[1] / norm * speed, direction[2] / norm * speed])
				var v_cand := PackedFloat64Array([v_base[0] * speed_ratio, v_base[1] * speed_ratio, v_base[2] * speed_ratio])
				var force_base: PackedFloat64Array = Propulsion.normal_force(v_base, rpm, base_prop, RHO)
				var force_cand: PackedFloat64Array = Propulsion.normal_force(v_cand, rpm * rpm_ratio, prop, RHO)
				var moment_base: PackedFloat64Array = Propulsion.pfactor_moment(v_base, rpm, base_prop, RHO)
				var moment_cand: PackedFloat64Array = Propulsion.pfactor_moment(v_cand, rpm * rpm_ratio, prop, RHO)
				# A Glow-surrogate installation (is_glow) evaluates thrust from its own propeller block, not ct_table.
				var thrust_base: float = 0.0 if glow else Propulsion.thrust_torque(v_base, rpm, base_prop, RHO)[0]
				var thrust_cand: float = 0.0 if glow else Propulsion.thrust_torque(v_cand, rpm * rpm_ratio, prop, RHO)[0]
				result.force = maxf(result.force, _relative_error(force_cand, _scaled(force_base, expected_force)))
				result.moment = maxf(result.moment, _relative_error(moment_cand, _scaled(moment_base, expected_moment)))
				if not glow:
					result.thrust = maxf(result.thrust, absf(thrust_cand - thrust_base * rpm_ratio * rpm_ratio * pow(diameter_ratio, 4.0))
						/ maxf(absf(thrust_base) * rpm_ratio * rpm_ratio * pow(diameter_ratio, 4.0), 1.0e-300))
					# The coupling N/T is a function of J and incidence only (compared at the same J, so under any recipe).
					if thrust_base > 1.0e-3:
						result.coupling = maxf(result.coupling, _relative_error(
							_scaled(force_cand, 1.0 / thrust_cand), _scaled(force_base, 1.0 / thrust_base)))
				var moment_total_base := _total_moment(base_prop, force_base, moment_base)
				# The hub arm scales by s exactly; the compiler re-references a fixed structural hub to the compiled inventory CG
				# when dry and liquid masses scale differently, a geometry shift that is not part of the propeller law.
				var moment_total_cand := _total_moment(similar_hub, force_cand, moment_cand)
				var q_base := 0.5 * RHO * speed * speed * float(base_model.reference.S) * float(base_model.reference.b)
				var q_cand := 0.5 * RHO * speed * speed * speed_ratio * speed_ratio * float(model.reference.S) * float(model.reference.b)
				result.stability = maxf(result.stability, _relative_error(
					_scaled(moment_total_cand, 1.0 / q_cand), _scaled(moment_total_base, 1.0 / q_base)))
	return result


func _total_moment(prop: Dictionary, force: PackedFloat64Array, pfactor: PackedFloat64Array) -> PackedFloat64Array:
	var r: PackedFloat64Array = prop.offset
	var at := PackedFloat64Array([-r[0], r[1], -r[2]])
	return PackedFloat64Array([
		at[1] * force[2] - at[2] * force[1] + pfactor[0],
		at[2] * force[0] - at[0] * force[2] + pfactor[1],
		at[0] * force[1] - at[1] * force[0] + pfactor[2],
	])


func _scaled(values: PackedFloat64Array, factor: float) -> PackedFloat64Array:
	var result := PackedFloat64Array()
	for value: float in values:
		result.append(value * factor)
	return result


func _relative_error(actual: PackedFloat64Array, expected: PackedFloat64Array) -> float:
	var largest := 0.0
	var worst := 0.0
	for index in expected.size():
		largest = maxf(largest, absf(expected[index]))
		worst = maxf(worst, absf(actual[index] - expected[index]))
	return worst / maxf(largest, 1.0e-300)


## The compiler still refuses the other normal-force airplanes (shaft, finite-glow installation, electric family), so the
## runtime law is checked on their own tables, including a hub in-plane force (Big Gasser), by scaling diameter and hub
## position by s and applying Froude similarity (n' = n/sqrt(s), V' = V sqrt(s)): F x s^3, M x s^4, same J.
func _test_normal_force_law_fleet() -> void:
	for label: String in SIMILARITY_FLEET:
		var base := _read(SIMILARITY_FLEET[label])
		var checked: Dictionary = AircraftData.validate_and_derive(base)
		_check(label + " source remains strictly valid for the law check", bool(checked.get("ok", false)), str(checked.get("errors", [])))
		if not checked.get("ok", false):
			continue
		var prop: Dictionary = checked.model.propulsion
		_check(label + " authors normal-force and P-factor tables", prop.has("normal_force") and prop.has("pfactor_moment"))
		if not prop.has("normal_force") or not prop.has("pfactor_moment"):
			continue
		for scale_value: float in [0.8, 1.25]:
			var scaled_model: Dictionary = checked.model.duplicate(true)
			var scaled_prop: Dictionary = scaled_model.propulsion
			scaled_prop.diameter = float(prop.diameter) * scale_value
			var offset: PackedFloat64Array = prop.offset
			scaled_prop.offset = PackedFloat64Array([offset[0] * scale_value, offset[1] * scale_value, offset[2] * scale_value])
			scaled_model.reference.S = float(checked.model.reference.S) * scale_value * scale_value
			scaled_model.reference.b = float(checked.model.reference.b) * scale_value
			var rpm_ratio := 1.0 / sqrt(scale_value)
			var errors := _similarity_errors(checked.model, scaled_model, rpm_ratio, scale_value, sqrt(scale_value),
				pow(scale_value, 3.0), pow(scale_value, 4.0))
			var tag := "%s at s=%.2f" % [label, scale_value]
			_check(tag + ": normal force scales as s^3 (max relative error %s)" % String.num_scientific(errors.force), errors.force < 1.0e-9)
			_check(tag + ": P-factor moment scales as s^4 (max relative error %s)" % String.num_scientific(errors.moment), errors.moment < 1.0e-9)
			_check(tag + ": thrust scales as s^3 (max relative error %s)" % String.num_scientific(errors.thrust), errors.thrust < 1.0e-9)
			_check(tag + ": nondimensional moment contribution unchanged (max relative error %s)" % String.num_scientific(errors.stability),
				errors.stability < 1.0e-9)


func _read(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _liquid_kg(model: Dictionary) -> float:
	var total := 0.0
	for tank: Dictionary in model.get("fuel_system", {}).get("tanks", []):
		total += float(tank.liquid_mass_kg)
	return total


func _contains_key(value: Variant, key: String) -> bool:
	if value is Dictionary:
		if value.has(key):
			return true
		for child: Variant in value.values():
			if _contains_key(child, key):
				return true
	elif value is Array:
		for child: Variant in value:
			if _contains_key(child, key):
				return true
	return false


func _physical_projection(value: Variant) -> Variant:
	if value is Dictionary:
		var result: Dictionary = {}
		for key: Variant in value.keys():
			var name := str(key)
			if name == "id" or name == "data_sha256" or name == "wheel_profile" or name.ends_with("_provenance"):
				continue
			result[key] = _physical_projection(value[key])
		return result
	if value is Array:
		var result: Array = []
		for element: Variant in value:
			result.append(_physical_projection(element))
		return result
	return value


func _finish() -> void:
	print("Workshop virtual size: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
