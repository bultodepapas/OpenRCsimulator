## NK-3 wake component oracle; this does not qualify native flight integration.
## Actual catalog tail installations and existing manufactured, validated legacy,
## smooth, swirl and transport fixtures are compared against current GDScript.
extends "oracle.gd"

const Slipstream := preload("res://physics/slipstream.gd")
const Propulsion := preload("res://physics/propulsion.gd")
const WashTransport := preload("res://physics/wash_transport.gd")
const LegacyFixture := preload("res://tests/test_slipstream_downwash.gd")
const SmoothFixture := preload("res://tests/test_wash_profile.gd")
const TransportFixture := preload("res://tests/test_wash_transport.gd")
# MGS: the Mega Stick family's airframe and wheel files.
const MEGA_STICK_SOURCES := ["res://data/aircraft/mega_stick.json", "res://data/ground/mega_stick/wheel_profiles.json", "res://data/aircraft/mega_stick_low_wing.json", "res://data/ground/mega_stick_low_wing/wheel_profiles.json", "res://data/aircraft/mega_stick_forward_sweep.json", "res://data/ground/mega_stick_forward_sweep/wheel_profiles.json", "res://data/aircraft/mega_stick_aft_sweep.json", "res://data/ground/mega_stick_aft_sweep/wheel_profiles.json", "res://data/aircraft/mega_stick_glider.json", "res://data/ground/mega_stick_glider/wheel_profiles.json", "res://data/aircraft/mega_stick_biplane.json", "res://data/ground/mega_stick_biplane/wheel_profiles.json"]


func _source_hashes() -> Dictionary:
	var out: Dictionary = super._source_hashes()
	for path: String in ["res://physics/slipstream.gd", "res://physics/swirl_loads.gd",
			"res://physics/wash_transport.gd", "res://tests/test_slipstream_downwash.gd",
			"res://tests/test_wash_profile.gd", "res://tests/test_wash_transport.gd",
			"res://tests/fixtures/stik_wash_profile.json"] + MEGA_STICK_SOURCES:
		out[path] = FileAccess.get_sha256(path)
	return out


func _checks() -> void:
	_report.format = "openrc-nk3-wake-oracle v1"
	if not _native.has_method("prepare_wake") or not _native.has_method("wake_component"):
		_failures.append("native wake component methods are missing")
		return
	if _states <= 0:
		_failures.append("wake states must be positive")
		return
	var cases: Array[Dictionary] = []
	for id: String in ["gp-extra-300s-60", "p51d-mustang-120", "f4u-corsair-250", "big-gasser-123", "mega-stick", "mega-stick-low-wing", "mega-stick-forward-sweep", "mega-stick-aft-sweep", "mega-stick-glider", "mega-stick-biplane"]:
		var loaded: Dictionary = AircraftData.load_file(Catalog.data_for(id))
		if not loaded.ok or not loaded.model.propulsion.has("slipstream"):
			_failures.append("catalog wake data failed: " + id)
		else:
			cases.append({name = id, model = loaded.model})
	var raw_cases: Array[Dictionary] = [
		{name = "manufactured_legacy", raw = LegacyFixture.combined_raw()},
		{name = "manufactured_smooth", raw = SmoothFixture.combined_raw()},
		{name = "manufactured_transport", raw = TransportFixture.raw_fixture()},
	]
	var swirl: Dictionary = SmoothFixture.combined_raw()
	swirl.propulsion.propeller.slipstream.swirl_factor.value = 0.4
	raw_cases.append({name = "manufactured_smooth_swirl", raw = swirl})
	raw_cases.append_array(_hover_wing_specimens())
	for fixture: Dictionary in raw_cases:
		var loaded: Dictionary = AircraftData.validate_and_derive(fixture.raw)
		if not loaded.ok:
			_failures.append("wake fixture %s failed: %s" % [fixture.name, str(loaded.errors)])
		else:
			cases.append({name = fixture.name, model = loaded.model})
	for case: Dictionary in cases:
		_check_case(case)
	_check_wing_refusals()


static func _q(value: Variant, unit: String, source: String) -> Dictionary:
	return {value = value, unit = unit, kind = "estimated", source = "FWU-22/23 native parity specimen: " + source}


static func _stock(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## FWU-23: the propeller jet over the wing with a tilted shaft on a glow installation (the Extra 300S's own angles and
## stations), right thrust on the Big Gasser, and an electric tractor (Extra 300 EP, the Big Gasser's unscaled stations).
static func _hover_wing_specimens() -> Array[Dictionary]:
	var extra := _stock("res://data/aircraft/gp_extra_300s_60.json")
	extra.propulsion.propeller.slipstream.wing_stations = _q([0.0758, 0.262, 0.8042, 0.2886], "m", "Extra 300S body side, aileron ends, hinge")
	var gasser := _stock("res://data/aircraft/big_gasser_123.json")
	gasser.propulsion.propeller.thrust_angles = _q([0.0, 2.5], "deg", "right thrust")
	var ep := _stock("res://data/aircraft/extra_300_electric.json")
	ep.propulsion.propeller.thrust_angles = _q([1.0, 2.5], "deg", "down and right thrust")
	ep.propulsion.propeller.slipstream.wing_stations = _q([0.0384, 0.1155, 0.5135, 0.18237], "m", "the Big Gasser's unscaled stations")
	return [{name = "extra-300s-wing-tilted", raw = extra}, {name = "big-gasser-right-thrust", raw = gasser},
		{name = "extra-ep-wing-tilted", raw = ep}]


## Kept FWU-23 refusals on both backends: a hub behind the reference point (pusher geometry) and a wing increment
## without the segmented sidewash wake. The loader refuses the file; the decoder refuses the prepared wake.
func _check_wing_refusals() -> void:
	_report.wing_refusals = {}
	var base: Dictionary = _hover_wing_specimens()[0].raw
	var model: Dictionary = AircraftData.validate_and_derive(base).get("model", {})
	if model.is_empty() or not _native.prepare_aero(model).ok or not _native.prepare_propeller(_prop_geometry(model.propulsion)).ok:
		_failures.append("wing refusal base failed to prepare")
		return
	var arp: PackedFloat64Array = model.reference.arp_le
	var aft := base.duplicate(true)
	aft.propulsion.propeller.slipstream.hub.value[0] = arp[0] + 0.01
	var aft_ss: Dictionary = model.propulsion.slipstream.duplicate(true)
	aft_ss.hub[0] = arp[0] + 0.01
	var bare := base.duplicate(true)
	bare.propulsion.propeller.slipstream.erase("propeller_sidewash")
	var bare_ss: Dictionary = model.propulsion.slipstream.duplicate(true)
	bare_ss.erase("propeller_sidewash")
	for row: Array in [["hub_behind_reference_point", aft, aft_ss], ["no_segmented_sidewash", bare, bare_ss]]:
		var loaded: Dictionary = AircraftData.validate_and_derive(row[1])
		var prepared: Dictionary = _native.prepare_wake(row[2])
		_report.wing_refusals[row[0]] = {reference_refused = not loaded.ok, reference_error = str(loaded.get("errors", [])),
			native_refused = not prepared.ok, native_error = str(prepared.get("error", ""))}
		_tally("wake_wing_refusals", row[0])
		if loaded.ok or prepared.ok:
			_failures.append("wing increment refusal not kept on both backends: " + row[0])


func _prop_geometry(prop: Dictionary) -> Dictionary:
	var out := {}
	for key: String in ["diameter", "offset", "ct", "cp", "rotor_inertia", "cp_min", "axis", "normal_force", "pfactor_moment", "hover_h_force", "stopped_drag"]:
		if prop.has(key):
			out[key] = prop[key]
	return out


func _check_case(case: Dictionary) -> void:
	var model: Dictionary = case.model
	var prop: Dictionary = model.propulsion
	var ss: Dictionary = prop.slipstream
	var label := str(case.name)
	var aero_prepared: Dictionary = _native.prepare_aero(model)
	var prop_prepared: Dictionary = _native.prepare_propeller(_prop_geometry(prop))
	if not aero_prepared.ok or not prop_prepared.ok:
		_failures.append("%s aero/prop prepare failed: %s / %s" % [label, aero_prepared.error, prop_prepared.error])
		return
	var prepared: Dictionary = _native.prepare_wake(ss)
	if not prepared.ok:
		_failures.append("%s wake prepare failed: %s" % [label, prepared.error])
		return
	var group := "wake_" + label
	# FWU-23 activity: states whose loads change when the wing stations are removed.
	var no_wing: Dictionary = {}
	if ss.has("wing_stations"):
		no_wing = model.duplicate(true)
		no_wing.propulsion.slipstream.erase("wing_stations")
	for i in _states:
		var body := PackedFloat64Array([_rng.randf_range(-100.0, 100.0), _rng.randf_range(-100.0, 100.0),
			-_rng.randf_range(1.0, 100.0), _rng.randf_range(-15.0, 40.0), _rng.randf_range(-5.0, 5.0),
			_rng.randf_range(-8.0, 8.0), 1.0, 0.0, 0.0, 0.0,
			_rng.randf_range(-2.0, 2.0), _rng.randf_range(-2.0, 2.0), _rng.randf_range(-2.0, 2.0)])
		if i % 17 == 0:
			body[3] = 0.0
			body[4] = 0.0
			body[5] = 0.0
		var attitude: PackedFloat64Array = _random_unit_quaternion()
		for axis in 4:
			body[6 + axis] = attitude[axis]
		var wind := PackedFloat64Array([_rng.randf_range(-3.0, 3.0), _rng.randf_range(-3.0, 3.0), _rng.randf_range(-1.0, 1.0)])
		var rho := _rng.randf_range(0.9, 1.3)
		# FWU red tests Case 3: the vacuum limit and a near-vacuum density (zero-denominator swirl and jet term).
		if i % 46 == 5: rho = 0.0
		elif i % 46 == 28: rho = 1e-9
		var air: Dictionary = Air.compute(body, wind, rho)
		var source_delta := PackedFloat64Array()
		if i % 3 == 0:
			source_delta = PackedFloat64Array([_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)])
			air.wake_source_delta_body = source_delta
		var source: PackedFloat64Array = Slipstream.source_air(air)
		var d := {elevator = _rng.randf_range(-0.35, 0.35), aileron_right = _rng.randf_range(-0.25, 0.25),
			aileron_left = _rng.randf_range(-0.25, 0.25), rudder = _rng.randf_range(-0.35, 0.35), flap = 0.0}
		if model.get("capabilities", {}).get("flaps", "") == "simulated":
			d.flap = _rng.randf_range(0.0, deg_to_rad(float(model.flaps.max_angle_deg)))
		var packed_d := _deflection_array(d)
		var downwash: float = NAN if i % 2 == 0 else _rng.randf_range(-5.0, 30.0)
		var rpm: float = _rng.randf_range(300.0, maxf(float(prop.max_rpm), 400.0))
		if i % 11 == 0:
			rpm = 0.0
		elif i % 19 == 0:
			rpm = 1.0
		var tq := PackedFloat64Array([_rng.randf_range(-10.0, 120.0), _rng.randf_range(-1.0, 3.0)])
		if rho < 1e-6: tq = PackedFloat64Array([tq[0] * rho / 1.225, tq[1] * rho / 1.225]) # T and Q scale with density
		var lagged := PackedFloat64Array()
		if WashTransport.enabled(prop):
			for _piece: Variant in ss.pieces:
				lagged.append(_rng.randf_range(-1.0, 10.0))
		var arguments := [label, i, body, wind, rho, packed_d, rpm, tq, downwash, lagged, source_delta]
		var reference: PackedFloat64Array = Slipstream.stage_loads(body, air, d, model, rpm, rho, downwash, lagged, 1, tq)
		var native: PackedFloat64Array = _native.wake_component(0, body, wind, rho, packed_d, rpm, tq, downwash, lagged, source_delta)
		_compare("wake_loads", reference, native, arguments)
		var w: Dictionary = Slipstream.wake(source, tq[0], tq[1], prop, rho)
		_compare("wake_state", PackedFloat64Array([w.u, w.w, w.vs, w.dv, w.rs, w.swirl, w.core]),
			_native.wake_component(1, body, wind, rho, packed_d, rpm, tq, downwash, lagged, source_delta), arguments)
		if ss.has("edge_fraction"):
			_compare("wake_reverse_weight", PackedFloat64Array([Slipstream.reverse_weight(source, rpm, prop)]),
				_native.wake_component(4, body, wind, rho, packed_d, rpm, tq, downwash, lagged, source_delta), arguments)
		if WashTransport.enabled(prop):
			var transport_tq: PackedFloat64Array = Propulsion.thrust_torque(source, rpm, prop, rho).slice(0, 2)
			_compare("wash_target", WashTransport.target(source, rpm, prop, rho),
				_native.wake_component(2, body, wind, rho, packed_d, rpm, transport_tq, downwash, lagged, source_delta), arguments)
			_compare("wash_derivative", WashTransport.derivative(source, rpm, prop, rho, lagged),
				_native.wake_component(3, body, wind, rho, packed_d, rpm, transport_tq, downwash, lagged, source_delta), arguments)
		_tally(group, "states")
		if rpm < 1.0: _tally(group, "stopped")
		if source[0] < 0.0: _tally(group, "reverse_flow")
		if not source_delta.is_empty(): _tally(group, "hub_delta")
		if not is_nan(downwash): _tally(group, "held_wake")
		if not lagged.is_empty(): _tally(group, "transport")
		if rho < 1e-6: _tally(group, "zero_density" if rho == 0.0 else "near_zero_density")
		if reference != PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0]): _tally(group, "nonzero_load")
		if not no_wing.is_empty() and Slipstream.stage_loads(body, air, d, no_wing, rpm, rho, downwash, lagged, 1, tq) != reference:
			_tally(group, "wing_increment")
	var invalid: Dictionary = ss.duplicate(true)
	invalid.unsupported_future_law = 1.0
	if _native.prepare_wake(invalid).ok:
		_failures.append(label + " accepted unknown wake law")
	if not _native.wake_component(0,
			PackedFloat64Array([0.0, 0.0, -10.0, 10.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]),
			PackedFloat64Array([0.0, 0.0, 0.0]), 1.225, PackedFloat64Array([0.0, 0.0, 0.0, 0.0]), 5000.0,
			PackedFloat64Array([1.0, 0.1]), NAN, PackedFloat64Array(), PackedFloat64Array()).is_empty():
		_failures.append(label + " retained usable wake after failed prepare")
