## Two real stopped glow propellers that the airframe tries to turn backwards: they must hold still, and the
## native kernel must agree with the reference byte for byte. The verified installed library is required; no
## fallback is accepted. The trials are gusty runway samples and a controlled 61FX velocity change. Until
## 2026-12-30 both stages were refused here, which ended the flight.
extends SceneTree

const Session := preload("res://sim/flight_session.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const GlowAdapter := preload("res://sim/native/glow_stage_adapter.gd")
const Glow := preload("res://physics/glow/flight.gd")
const Propulsion := preload("res://physics/propulsion.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const WindConfig := preload("res://physics/wind_config.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")

const AIRCRAFT := "stik-glow-61fx-2t"
const TRIAL_TIME := 3.6416666666666666
const TICK_TIME := 873.0 * (1.0 / 240.0)
const TRIAL_BODY := [15.00018658360478, -46.99345852420144, -0.23058795293583081,
	0.005059075209472748, -0.00007854796513037385, -0.0022652909870471607,
	0.7067939419427115, 0.01871457760784292, -0.020933506222868832, 0.7068619925666132,
	-0.00031754830948633263, -0.018325934780416386, -0.00014507207548599148]
const TRIAL_AUX := [0.0, 0.017460267118981534, 0.10734315145241612, 0.015740651481846415,
	15.179377496096636, -47.12431220216347, 1.0, 14.81937859654821, -47.12429746475896, 1.0,
	14.999371515393248, -46.77311629659676, 1.0, -1.805834203496064]
const TRIAL_INPUTS := [0.017460267118981534, 0.10734315145241612, 0.015740651481846415, 0.0]
const TRIAL_VALUES := [0.0, 0.299922, 384.8666308211922, 0.0, 0.015047755417653411, 0.0,
	0.0, 0.0, 2.0, 0.0, 0.0, 0.0, 1.15, 0.0, 0.0, -0.7002099621611043, 0.0, 0.0, 1.0,
	0.0006194857881414969, 0.0007114703649769596, 0.00036840290282689206]

## Captured FS64V gusty runway midpoint (paired 2026-12-17, renewal 2): identical for soft-hull on and off.
## Variant bytes avoid GDScript decimal-literal rounding of the original float64 state.
const FOUR_STROKE_AIRCRAFT := "stik-glow-fs64v-4t"
const FOUR_STROKE_TICK_TIME := 805.0 * (1.0 / 240.0)
const FOUR_STROKE_TRIAL_TIME := FOUR_STROKE_TICK_TIME + (1.0 / 240.0) / 2.0
const FOUR_STROKE_TRIAL_SHA256 := "d1384a493fc108a408ff1e86edc7f8122d541f5e27988d615327754c04ecd830"
const FOUR_STROKE_CONTEXT_SHA256 := "4383d90b7569f3d8da4c0a7f16d58bb2ced5aa8a5260a5be0e181990d2de5b38"
const FOUR_STROKE_TRIAL_BYTES := \
	"1c00000003000000210000000d00000058dce17c1c002e403f14b49d617f47c0b8190ac25e28cebf86209560f460773f" \
	+ "879f7bc724b42abf3cdc5a19a21d68bfa751ac064d9fe63fa15b9e10c37f893f489317f6f4a08ebfdcc9cf29be9fe63f" \
	+ "53061db9ac8c4abf456453f6829c94bf003b328765412fbf210000001600000000000000000000007e1e48838021c83f" \
	+ "897d2f86f81f784000000000000000003a5cfdb1bb74983f000000000000000000000000000000000000000000000000" \
	+ "0000000000000040000000000000000000000000000000000000000000000000666666666666f23f0000000000000000" \
	+ "0000000000000000d01e6543ade2ecbf00000000000000000000000000000000000000000000f03fe24e7ba72437463f" \
	+ "2149e129287c4a3f85f5c316a309423f030001009999999999d90a40"
const FOUR_STROKE_CONTEXT_BYTES := \
	"1c00000008000000210000000e000000000000000000000031c3be5351c09a3fe08ff3177db8b43fff2a9b65ad1b983f" \
	+ "91b0dc04cd5b2e409bed2dd4ce8e47c0000000000000f03fa3752f477ba32d40a181a176ce8e47c0000000000000f03f" \
	+ "4b1a63dea3ff2d40dd8bec9ad86147c0000000000000f03ffdb81ec591a8f5bf210000000400000031c3be5351c09a3f" \
	+ "e08ff3177db8b43fff2a9b65ad1b983f00000000000000002100000005000000fc88dd9e76ee9cbf4ae5891507ad82bf" \
	+ "4ae5891507ad823f0a0115f3cd0985bf0000000000000000030001005555555555d50a40030000000000000003000000" \
	+ "0000000001000000000000000100000000000000"

var _checks := 0
var _failures := 0
var _fixture_name := ""


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL ", _fixture_name, " ", label)


func _initialize() -> void:
	_run.call_deferred()


func _session(aircraft: String, aux: Variant, inputs: Variant) -> Node:
	var session: Node = Session.new()
	session.input_enabled = true
	session.physics_enabled = true
	session.crash_auto_restart = false
	session.soft_hull_contacts = true
	session.setup(Catalog.data_for(aircraft), aircraft)
	var field: Dictionary = FieldLoader.load_from()
	var lake: Dictionary = LakeLoader.load_from(LakeLoader.DEFAULT_PATH)
	if not session.is_flyable() or not session.glow_is_active() or not field.get("ok", false) \
			or not lake.get("ok", false) or not session.setup_weather(WindConfig.preset("gusty")) \
			or not session.set_field(field.field) or not session.set_lake_context(lake.lake):
		printerr("FAIL cannot prepare the reference glow session")
		session.free()
		return null
	session.start_choice = Session.START_RUNWAY
	session.reset()
	if session.sim.paused or not session.sim.fault_reason.is_empty() or not session.crash.is_empty():
		printerr("FAIL reference runway reset: ", session.pause_reason)
		session.free()
		return null
	session.sim.aux = PackedFloat64Array(aux)
	session.sim.inputs = PackedFloat64Array(inputs)
	session.engine_running = false
	return session


func _reference_detail(session: Node, body: PackedFloat64Array, values: PackedFloat64Array, trial_time: float) -> Dictionary:
	var prop: Dictionary = session.aircraft.model.propulsion
	var install: Dictionary = prop.glow
	var state: Dictionary = Glow.unpack(values, install)
	var air: Dictionary = session.air_data(body, trial_time)
	var ambient: Dictionary = Glow._environment(session, body)
	var hub: Dictionary = Propulsion.stage_air_velocity(body, air, prop)
	if state.is_empty() or not hub.get("ok", false) or not ambient.get("ok", false): return {}
	var hub_air: PackedFloat64Array = hub.velocity_body
	var rpm: float = maxf(0.0, values[0])
	var blade: Dictionary = Glow.Blade.evaluate_prepared(session.get_meta(Glow.PROPELLER_EVALUATOR_META, null),
		rpm, M.dot(hub_air, prop.axis), ambient.rho_kgm3)
	var mass_context: Dictionary = Glow._stage_mass_context(session, values)
	if not blade.get("ok", false) or not mass_context.get("ok", false): return {}
	var mass: Dictionary = mass_context.properties
	var frame: Dictionary = Glow._airframe(session, body, values, air, hub_air, rpm, blade, ambient.rho_kgm3)
	var coast: Dictionary = Glow.Source.evaluate(install.profile, 0.001,
		Glow.admission_at(install, state.air_fraction, 0.001), values[12],
		1.225 * float(ambient.engine_charge_ratio), false)
	if frame.is_empty() or not coast.get("ok", false): return {}
	var force: PackedFloat64Array = frame.external.slice(0, 3)
	var torque: PackedFloat64Array = M.sub(frame.external.slice(3, 6), M.cross(mass.cg_body_m, force))
	var omega: PackedFloat64Array = body.slice(RB.RATE, RB.RATE + 3)
	var alpha: PackedFloat64Array = RB.inertia_mul(mass.inverse,
		M.sub(torque, M.cross(omega, RB.inertia_mul(mass.inertia, omega))))
	var axial: float = M.dot(prop.axis, alpha)
	var load: float = blade.torque_nm
	var inertia: float = prop.rotor_inertia
	return {rpm = values[0], demand_nm = -load - inertia * axial, friction_nm = -float(coast.shaft_torque_nm),
		prop_load_torque_nm = load, axial_acceleration_rad_s2 = axial, rotor_inertia_kg_m2 = inertia}


func _context(session: Node, native: Object, tick_time: float) -> bool:
	return GlowAdapter.set_context(session, native, session.sim.aux, session.sim.inputs, tick_time)


func _sha256(value: Variant) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes(value))
	return digest.finish().hex_encode()


func _held(result: Dictionary) -> bool:
	return not result.is_empty() and float(result.derivative[0]) == 0.0


func _run() -> void:
	_run_fixture(AIRCRAFT, "glow_2t", TRIAL_BODY, TRIAL_VALUES, TRIAL_AUX, TRIAL_INPUTS, TICK_TIME, TRIAL_TIME)
	_fixture_name = FOUR_STROKE_AIRCRAFT
	var four_trial: Variant = bytes_to_var(FOUR_STROKE_TRIAL_BYTES.hex_decode())
	var four_context: Variant = bytes_to_var(FOUR_STROKE_CONTEXT_BYTES.hex_decode())
	var fixture_valid: bool = four_trial is Array and four_trial.size() == 3 \
		and four_trial[0] is PackedFloat64Array and four_trial[1] is PackedFloat64Array \
		and four_context is Array and four_context.size() == 8 \
		and four_context[0] is PackedFloat64Array and four_context[1] is PackedFloat64Array \
		and _sha256(four_trial) == FOUR_STROKE_TRIAL_SHA256 and _sha256(four_context) == FOUR_STROKE_CONTEXT_SHA256
	_check("four-stroke captured trial and context decode exactly", fixture_valid)
	if fixture_valid:
		_run_fixture(FOUR_STROKE_AIRCRAFT, "glow_4t", four_trial[0], four_trial[1], \
			four_context[0], four_context[1], FOUR_STROKE_TICK_TIME, FOUR_STROKE_TRIAL_TIME)
	print("NK3_GLOW_REST checks=%d failures=%d" % [_checks, _failures])
	if _failures == 0:
		print("NK3_GLOW_REST_NATIVE verdict=pass")
	quit(0 if _failures == 0 else 1)


func _run_fixture(aircraft: String, family: String, body_data: Variant, values_data: Variant,
		aux: Variant, inputs: Variant, tick_time: float, trial_time: float) -> void:
	_fixture_name = aircraft
	var failures_before := _failures
	var session := _session(aircraft, aux, inputs)
	if session == null:
		_check("reference session prepares", false)
		return
	_check("catalog installation has the expected explicit glow family",
		session.aircraft.model.propulsion.glow.profile.family == family)
	var body := PackedFloat64Array(body_data)
	var values := PackedFloat64Array(values_data)
	if family == "glow_2t":
		# Static friction alone holds the captured 61FX sample. One more metre per second of
		# reverse inflow exceeds it with margin.
		body[RB.VEL] -= 1.0
	var expected := _reference_detail(session, body, values, trial_time)
	_check("the airframe drives the stopped rotor backwards past its bearing friction", not expected.is_empty() \
		and expected.rpm == 0.0 and is_finite(expected.demand_nm) and is_finite(expected.friction_nm) \
		and expected.friction_nm >= 0.0 and expected.demand_nm < -expected.friction_nm)
	var native := _native(session, tick_time)
	if native == null:
		session.free()
		return
	var direct := values.duplicate()
	direct[18] = 0.0
	var signed_zero := values.duplicate()
	signed_zero[0] = PackedByteArray([0, 0, 0, 0, 0, 0, 0, 128]).decode_double(0)
	var captured := PackedFloat64Array(body_data)
	for sample: Array in [["stopped", body, values], ["engine source off", body, direct],
			["negative zero", body, signed_zero], ["captured body", captured, values]]:
		var reference: Dictionary = Glow.evaluate(sample[1], sample[2], trial_time, session)
		_check(sample[0] + ": the reference holds the rotor still", _held(reference))
		_check(sample[0] + ": the native stage is byte-identical",
			var_to_bytes(native.stage(sample[1], sample[2], trial_time)) == var_to_bytes(reference))
	for sample: Array in [["turning rotor", 500.0], ["trial just below zero", -0.001]]:
		var moving := values.duplicate()
		moving[0] = sample[1]
		var reference: Dictionary = Glow.evaluate(body, moving, trial_time, session)
		_check(sample[0] + ": the reference slows or speeds the rotor", not reference.is_empty() and not _held(reference))
		_check(sample[0] + ": the native stage is byte-identical",
			var_to_bytes(native.stage(body, moving, trial_time)) == var_to_bytes(reference))

	# Holding the rotor must not hide bad input.
	var nonfinite := values.duplicate()
	nonfinite[2] = NAN
	var shortened := values.duplicate()
	shortened.resize(shortened.size() - 1)
	for sample: Array in [["short body", body.slice(0, 12), values], ["nonfinite state", body, nonfinite],
			["short state", body, shortened]]:
		_check("the native stage refuses a " + sample[0], native.stage(sample[1], sample[2], trial_time).is_empty())
	_check("a stopped rotor is held again after refused input", _held(native.stage(body, values, trial_time)))
	var d: Dictionary = session._deflections(session.sim.aux)
	var deflections := PackedFloat64Array([d.elevator, d.aileron_right, d.aileron_left, d.rudder, d.get("flap", 0.0)])
	_check("an empty tick context is refused",
		not native.set_tick_context(PackedFloat64Array(), session.sim.inputs, deflections, tick_time))
	_check("an empty helicopter context is refused", not native.set_heli_tick_context({}))
	session.free()
	if _failures == failures_before:
		print("NK3_GLOW_REST_FIXTURE family=%s verdict=pass" % family)


func _native(session: Node, tick_time: float) -> Object:
	var status: Dictionary = NativeStage.library_status()
	_check("canonical installed library passes receipt verification", status.get("ok", false))
	if not status.get("ok", false):
		printerr("FAIL native library: ", status.get("reason", "unknown"))
		return null
	var native: Object = ClassDB.instantiate(NativeStage.NATIVE_CLASS)
	var prepared: Dictionary = native.prepare_stage(GlowAdapter.config_for(session)) if native != null else {}
	_check("actual native glow stage prepares", prepared.get("ok", false))
	if not prepared.get("ok", false):
		printerr("FAIL native stage prepare: ", prepared.get("error", "unknown"))
		return null
	_check("tick context installs", _context(session, native, tick_time))
	return native
