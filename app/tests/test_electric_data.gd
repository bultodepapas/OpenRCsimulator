# EL1b: provenance-complete electric aircraft data without changing legacy glow or turbine loading.
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const FIXTURE_800 := "res://data/aircraft/synthetic_stik_electric_4s.json"
const FIXTURE_400 := "res://data/aircraft/synthetic_stik_electric_6s.json"
const GLOW_FIXTURE := "res://data/aircraft/jensen_ugly_stik_60.json"
const TURBINE_FIXTURE := "res://data/aircraft/sebart_avanti_s_a200.json"
const PROPWASH_DONOR := "res://data/aircraft/f4u_corsair_250.json"

var _failures := 0
var _count := 0


func _check(label: String, ok: bool, detail: String = "") -> void:
	_count += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _raw(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	# EL1b tests legacy diagnostics; AS-01 covers the v2 preflight independently.
	return AD.legacy_v1_input(parsed) if typeof(parsed) == TYPE_DICTIONARY else {}


func _rejects(label: String, path: String, mutate: Callable, needle: String) -> void:
	var raw: Dictionary = _raw(path)
	mutate.call(raw)
	var result: Dictionary = AD.validate_and_derive(raw)
	var hit := false
	for error: String in result.errors:
		hit = hit or needle in error
	_check("rejects: " + label, not result.ok and hit, str(result.errors))


func _initialize() -> void:
	_check_fixture(FIXTURE_800, 800.0, 14.8)
	_check_fixture(FIXTURE_400, 400.0, 22.2)
	var glow: Dictionary = AD.load_file(GLOW_FIXTURE)
	_check("legacy missing-kind glow still loads", glow.ok, str(glow.errors))
	if glow.ok:
		_check("legacy glow has no synthetic electric branch", not glow.model.propulsion.has("kind"))
	var turbine: Dictionary = AD.load_file(TURBINE_FIXTURE)
	_check("explicit turbine still loads", turbine.ok, str(turbine.errors))
	if turbine.ok:
		_check("turbine kind remains explicit", turbine.model.propulsion.kind == "turbine")

	_rejects("unknown electric propulsion field", FIXTURE_800,
		func(data: Dictionary) -> void: data.propulsion.extra_controller = {}, "unsupported field")
	_rejects("mixed glow engine field", FIXTURE_800,
		func(data: Dictionary) -> void: data.propulsion.engine = {}, "unsupported field")
	_rejects("unsupported gear ratio", FIXTURE_800,
		func(data: Dictionary) -> void: data.propulsion.motor.gear_ratio = 2.0, "unsupported field")
	_rejects("unknown motor field", FIXTURE_800,
		func(data: Dictionary) -> void: data.propulsion.motor.phase_resistance = 0.08, "unsupported field")
	_rejects("wrong resistance scope", FIXTURE_800,
		func(data: Dictionary) -> void: data.propulsion.motor.resistance_scope = "motor_plus_esc", "resistance_scope")
	_rejects("unsupported variable-voltage battery", FIXTURE_800,
		func(data: Dictionary) -> void: data.propulsion.battery.kind = "ocv_sag", "battery.kind")
	_rejects("unsupported ESC mapping", FIXTURE_800,
		func(data: Dictionary) -> void: data.propulsion.esc.command_mapping = "receiver_pulse", "command_mapping")
	_rejects("wrong motor unit", FIXTURE_800,
		func(data: Dictionary) -> void: data.propulsion.motor.kv_rpm_per_volt.unit = "V/rpm", "kv_rpm_per_volt")
	_rejects("missing I0 context temperature", FIXTURE_800,
		func(data: Dictionary) -> void: data.propulsion.motor.no_load_context.erase("temperature_c"), "temperature_c")
	_rejects("extra electric quantity field", FIXTURE_800,
		func(data: Dictionary) -> void: data.propulsion.motor.no_load_current_a.instrument = "synthetic", "unsupported field")
	_rejects("zero rotating inertia", FIXTURE_800,
		func(data: Dictionary) -> void: data.propulsion.propeller.rotating_inertia.value = 0.0, "inertia must be positive")
	_rejects("rotor inertia leaves a nonpositive carrier", FIXTURE_800,
		func(data: Dictionary) -> void: _collapse_carrier(data), "nonpositive carrier inertia")
	_rejects("negative static Cp", FIXTURE_800,
		func(data: Dictionary) -> void: data.propulsion.propeller.cp_table.value[0][1] = -0.01, "static Cp")
	_rejects("no-load RPM exceeds its Kv voltage reference", FIXTURE_800,
		func(data: Dictionary) -> void: data.propulsion.motor.no_load_context.rpm.value = 15000.0, "Kv × test voltage")
	_rejects("wrong electric selector does not fall through", FIXTURE_800,
		func(data: Dictionary) -> void: data.propulsion.kind = "electric", "propulsion.kind")
	_check_propeller_terms()

	var nonfinite: Dictionary = _raw(FIXTURE_800)
	nonfinite.propulsion.motor.kv_rpm_per_volt.value = INF
	var inf_result: Dictionary = AD.validate_and_derive(nonfinite)
	_check("in-memory INF rejected", not inf_result.ok and _contains(inf_result.errors, "kv_rpm_per_volt"), str(inf_result.errors))
	nonfinite = _raw(FIXTURE_800)
	nonfinite.propulsion.motor.no_load_current_a.value = NAN
	var nan_result: Dictionary = AD.validate_and_derive(nonfinite)
	_check("in-memory NAN rejected", not nan_result.ok and _contains(nan_result.errors, "no_load_current_a"), str(nan_result.errors))
	nonfinite = _raw(FIXTURE_800)
	nonfinite.propulsion.propeller.thrust_angles = {
		value = [INF, 0.0], unit = "deg", kind = "estimated", source = "EL1b nonfinite control",
	}
	var angle_result: Dictionary = AD.validate_and_derive(nonfinite)
	_check("nonfinite thrust angle rejected before axis derivation",
		not angle_result.ok and _contains(angle_result.errors, "thrust_angles"), str(angle_result.errors))
	_check_serialized_overflow()

	if _failures > 0:
		printerr("EL1b electric aircraft data: %d/%d checks failed" % [_failures, _count])
		quit(1)
	else:
		print("EL1b electric aircraft data: %d checks passed" % _count)
		quit(0)


func _check_fixture(path: String, expected_kv: float, expected_voltage: float) -> void:
	var result: Dictionary = AD.load_file(path)
	_check("synthetic fixture loads: " + path.get_file(), result.ok, str(result.errors))
	if not result.ok:
		return
	var prop: Dictionary = result.model.propulsion
	_check("electric kind normalized", prop.get("kind") == "electric_prop")
	# FUEL-05f: the Stik now flies its prescribed half tank ahead of the Jensen arrow, which it balances with the tank
	# empty. An electric conversion carries no consumable, so it balances at that same arrow with its full inventory.
	var stik_raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GLOW_FIXTURE))
	var demo_raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var arrow: Array = stik_raw.balance.plan_cg.value
	var airframe_same: bool = demo_raw.inventory.size() == stik_raw.inventory.size()
	if airframe_same:
		for i in demo_raw.inventory.size():
			var demo_item: Dictionary = demo_raw.inventory[i]
			var stik_item: Dictionary = stik_raw.inventory[i]
			# Donor stations stand in for the glow hardware; the virtual ballast re-balances them.
			if str(demo_item.name).begins_with("donor mass") or stik_item.get("id") == "item_balance_mass_virtual":
				continue
			airframe_same = (airframe_same and demo_item.name == stik_item.name and demo_item.mass.value == stik_item.mass.value
				and demo_item.position.value == stik_item.position.value
				and demo_item.get("size", {}).get("value") == stik_item.get("size", {}).get("value"))
	_check("synthetic demo is the Stik airframe balanced at the Stik's plan CG (Jensen arrow)",
		airframe_same and absf(result.model.cg_le[0] - float(arrow[0])) < 1e-9 and absf(result.model.cg_le[1] - float(arrow[1])) < 1e-9
		and absf(result.model.cg_le[2] - float(arrow[2])) < 1e-9,
		"demo CG=%s; Stik arrow=%s" % [result.model.cg_le, arrow])
	_check("motor constants normalized", prop.motor.kv_rpm_per_volt == expected_kv
		and prop.motor.resistance_ohm > 0.0 and prop.motor.no_load_current_a >= 0.0, str(prop.motor))
	_check("fixed battery and identity ESC normalized",
		prop.battery.kind == "fixed_voltage" and prop.battery.voltage_v == expected_voltage
		and prop.esc.kind == "ideal_motoring" and prop.esc.command_mapping == "identity")
	_check("Kv voltage product is reference RPM only", absf(prop.max_rpm - expected_kv * expected_voltage) < 1e-9)
	_check("shared propeller fields stay flat", prop.has_all(["diameter", "offset", "rotor_inertia", "ct", "cp", "axis"]))
	_check("positive direct-drive inertia", prop.rotor_inertia > 0.0 and prop.axis == PackedFloat64Array([1.0, 0.0, 0.0]))
	_check("no combustion idle or shaft configuration", not prop.has("idle_rpm") and not prop.has("lag") and not prop.has("shaft"))
	if path == FIXTURE_400:
		_check("signed Cp retains windmilling lower bound", prop.get("cp_min", 0.0) == -0.02, str(prop.get("cp_min")))


## FWU-20/21: normal force, P-factor and the segmented wake are opt-in with authored thrust_angles; the
## combustion-only smooth/transported wake stays refused; sub-objects stay closed. FWU-22/23 admitted the hub force
## (it still needs normal force) and the wing stations (they still need the segmented sidewash wake).
func _check_propeller_terms() -> void:
	var donor: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROPWASH_DONOR)).propulsion.propeller
	var axial := {value = [0.0, 0.0], unit = "deg", kind = "estimated", source = "FWU-20 axial shaft"}
	for key: String in ["normal_force", "pfactor_moment", "slipstream"]:
		var raw: Dictionary = _raw(FIXTURE_800)
		raw.propulsion.propeller[key] = donor[key].duplicate(true)
		var refused: Dictionary = AD.validate_and_derive(raw)
		_check("electric %s refused without authored thrust_angles" % key,
			not refused.ok and _contains(refused.errors, key + ": needs thrust_angles"), str(refused.errors))
		raw.propulsion.propeller.thrust_angles = axial.duplicate(true)
		var accepted: Dictionary = AD.validate_and_derive(raw)
		_check("electric %s accepted with thrust_angles" % key, accepted.ok and accepted.model.propulsion.has(key),
			str(accepted.errors))
	var mutations := {
		"hub in-plane force without normal force": [func(p: Dictionary) -> void:
			p.erase("normal_force")
			p.hover_h_force = {value = 0.01, unit = "1", kind = "estimated", source = "FWU-22"},
			"hover_h_force: requires normal_force"],
		"unknown hub force field": [func(p: Dictionary) -> void: p.hover_h_force = {value = 0.01, unit = "1", kind = "estimated", source = "FWU-22", instrument = "synthetic"},
			"hover_h_force: unsupported field"],
		"wing stations without the segmented wake": [func(p: Dictionary) -> void:
			p.slipstream.erase("propeller_sidewash")
			p.slipstream.wing_stations = {value = [0.1, 0.3, 0.6, 0.2], unit = "m", kind = "estimated", source = "FWU-23"},
			"wing_stations: requires"],
		"smooth edge": [func(p: Dictionary) -> void: p.slipstream.edge_fraction = {value = 0.1, unit = "1", kind = "estimated", source = "FWU-21"},
			"edge_fraction: electric_prop admits the segmented (legacy) wake only"],
		"reverse fade": [func(p: Dictionary) -> void: p.slipstream.reverse_fade = {value = [0.1, 0.2], unit = "1", kind = "estimated", source = "FWU-21"},
			"reverse_fade: electric_prop admits the segmented (legacy) wake only"],
		"transported wake": [func(p: Dictionary) -> void: p.slipstream.transport_speed_floor = {value = 0.5, unit = "m/s", kind = "estimated", source = "FWU-21"},
			"transport_speed_floor: electric_prop admits the segmented (legacy) wake only"],
		"unknown table field": [func(p: Dictionary) -> void: p.normal_force.instrument = "synthetic", "normal_force: unsupported field"],
		"unknown wake field": [func(p: Dictionary) -> void: p.slipstream.wake_model = "free", "slipstream: unsupported field"],
		"unknown wake quantity field": [func(p: Dictionary) -> void: p.slipstream.hub.instrument = "synthetic", "slipstream.hub: unsupported field"],
		"unknown piece field": [func(p: Dictionary) -> void: p.slipstream.pieces[0].twist = 0.0, "pieces[0]: unsupported field"],
		"piece ahead of the hub": [func(p: Dictionary) -> void: p.slipstream.hub.value[0] = 1.5, "must be behind hub"],
	}
	for label: String in mutations:
		var raw: Dictionary = _raw(FIXTURE_800)
		var prop: Dictionary = raw.propulsion.propeller
		prop.thrust_angles = axial.duplicate(true)
		for key: String in ["normal_force", "pfactor_moment", "slipstream"]:
			prop[key] = donor[key].duplicate(true)
		mutations[label][0].call(prop)
		var result: Dictionary = AD.validate_and_derive(raw)
		_check("electric propeller refuses " + label, not result.ok and _contains(result.errors, mutations[label][1]),
			str(result.errors))


func _contains(messages: PackedStringArray, needle: String) -> bool:
	for message: String in messages:
		if needle in message:
			return true
	return false


func _collapse_carrier(data: Dictionary) -> void:
	for part: Dictionary in data.inventory:
		part.position.value = [0.1209, 0.0, 0.0]
		part.size = {value = [0.01, 0.01, 0.01], unit = "m", kind = "estimated", source = "EL1b synthetic carrier test"}


func _check_serialized_overflow() -> void:
	var path := "user://electric-data-overflow-%d.json" % OS.get_process_id()
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check("create overflow fixture", false, str(FileAccess.get_open_error()))
		return
	file.store_string("{\"format\":\"openrc-aircraft v1\",\"propulsion\":{\"kind\":\"electric_prop\",\"motor\":{\"kv_rpm_per_volt\":{\"value\":1e999,\"unit\":\"rpm/V\",\"kind\":\"estimated\",\"source\":\"EL1b overflow control\"}}}}")
	file.close()
	var result: Dictionary = AD.load_file(path)
	_check("serialized numeric overflow refused by loader", not result.ok and _contains(result.errors, "kv_rpm_per_volt"), str(result.errors))
	_check("remove overflow fixture", DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)
