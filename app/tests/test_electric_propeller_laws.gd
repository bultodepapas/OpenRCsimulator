# FWU-20/21: an electric propeller admits the combustion normal force, P-factor and segmented tail/fin wake.
# Known answers follow each law's definition (propulsion.gd _tilted_loads, slipstream.gd wake); absent keys add nothing.
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Air := preload("res://physics/air_data.gd")
const Propulsion := preload("res://physics/propulsion.gd")
const Slipstream := preload("res://physics/slipstream.gd")
const Dynamics := preload("res://physics/dynamics.gd")
const NativeStage := preload("res://sim/native_stage.gd")

const TRACTOR := "res://data/aircraft/stik_electric_6s.json"
const PUSHER := "res://data/aircraft/moonrunner_x99.json"
const DONOR := "res://data/aircraft/f4u_corsair_250.json"
const RHO := 1.225
const RPM := 9000.0
const SPEED := 15.0
const ALPHA := 0.2
const TERMS := ["normal_force", "pfactor_moment", "slipstream"]

var _count := 0
var _failures := 0


## FWU-20/21: the native stage admits electric models with or without the terms; no term-specific refusal remains.
func _native_term_admission() -> bool:
	var stage: Script = load("res://sim/native_stage.gd")
	for method: Dictionary in stage.get_script_method_list():
		if str(method.name) == "electric_propeller_refusal":
			return false
	return not "lacks native parity evidence" in stage.source_code


func _check(label: String, ok: bool, detail: String = "") -> void:
	_count += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _json(path: String) -> Dictionary:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	if path == PUSHER:
		# FWU-34: the shipped pusher carries its own normal force and P-factor; the specimens start without them.
		raw.propulsion.propeller.erase("normal_force")
		raw.propulsion.propeller.erase("pfactor_moment")
	if path == TRACTOR:
		# FWU-34 (docs/research/fixed-wing-unification/FWU-34-electric-stik.md): the shipped electric Stik carries all
		# three terms; the specimens start without them.
		for key: String in TERMS:
			raw.propulsion.propeller.erase(key)
	return raw


func _q(value: Variant, unit: String) -> Dictionary:
	return {value = value, unit = unit, kind = "estimated", source = "FWU-20/21 in-memory specimen"}


## A legacy (segmented) wake sized for the specimen: hub at the propeller disc, tail pieces 1 m behind it.
func _wake(model: Dictionary, hub_shift := 0.0) -> Dictionary:
	var cg: PackedFloat64Array = model.cg_le
	var offset: PackedFloat64Array = model.propulsion.offset
	var hub := [cg[0] + offset[0], cg[1] + offset[1], cg[2] + offset[2]]
	var root := [hub[0] + 1.0 + hub_shift, hub[1], hub[2]]
	var pieces := []
	for side: Array in [[0.0, 1.0, 0.0], [0.0, -1.0, 0.0]]:
		pieces.append({surface = "horizontal", area = _q(0.04, "m2"), root = _q(root, "m"), span_dir = _q(side, "1"),
			span = _q(0.3, "m"), chords = _q([0.15, 0.12], "m")})
	pieces.append({surface = "vertical", area = _q(0.035, "m2"), root = _q(root, "m"), span_dir = _q([0.0, 0.0, 1.0], "1"),
		span = _q(0.25, "m"), chords = _q([0.18, 0.1], "m")})
	return {hub = _q(hub, "m"), wash_factor = _q([0.8, 1.8], "1"), swirl_factor = _q(0.6, "1"),
		vertical_drift = _q(0.6, "1"), pieces = pieces}


func _validated(raw: Dictionary, label: String) -> Dictionary:
	var result: Dictionary = AD.validate_and_derive(raw)
	_check(label + " validates", result.ok, str(result.errors))
	return result.model if result.ok else {}


func _refused(raw: Dictionary, label: String, needle: String) -> void:
	var result: Dictionary = AD.validate_and_derive(raw)
	var hit := false
	for error: String in result.errors:
		hit = hit or needle in error
	_check("refuses " + label, not result.ok and hit, str(result.errors))


## Specimen raw v2 data with the donor's tables and (optionally) the sized wake.
func _specimen(path: String, keys: Array, base: Dictionary) -> Dictionary:
	var raw := _json(path)
	var donor: Dictionary = _json(DONOR).propulsion.propeller
	for key: String in keys:
		raw.propulsion.propeller[key] = _wake(base) if key == "slipstream" else donor[key].duplicate(true)
	return raw


## Independent piecewise-linear lookup inside the table (J never leaves the authored range here).
func _lookup(table: Array, J: float) -> float:
	for i in range(1, table.size()):
		if J <= float(table[i][0]):
			var j0 := float(table[i - 1][0])
			var j1 := float(table[i][0])
			return float(table[i - 1][1]) + (float(table[i][1]) - float(table[i - 1][1])) * (J - j0) / (j1 - j0)
	return NAN


## Crossflow law: X = -C(J)·ρ·n²·D^p·c/|V|, c = v − a(a·v); returns [X, at × X] for X a force, or [0, X] for a moment.
func _expected(v: PackedFloat64Array, prop: Dictionary, table: Array, power: int) -> PackedFloat64Array:
	var a: PackedFloat64Array = prop.axis
	var along := v[0] * a[0] + v[1] * a[1] + v[2] * a[2]
	var c := PackedFloat64Array([v[0] - a[0] * along, v[1] - a[1] * along, v[2] - a[2] * along])
	var n := RPM / 60.0
	var D: float = prop.diameter
	var speed := sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
	var k := -_lookup(table, along / (n * D)) * RHO * n * n * pow(D, power) / speed
	var x := PackedFloat64Array([c[0] * k, c[1] * k, c[2] * k])
	if power == 5:
		return PackedFloat64Array([0.0, 0.0, 0.0, x[0], x[1], x[2]])
	var r: PackedFloat64Array = prop.offset
	var at := M.v3(-r[0], r[1], -r[2])
	var m := M.cross(at, x)
	return PackedFloat64Array([x[0], x[1], x[2], m[0], m[1], m[2]])


func _close(actual: PackedFloat64Array, expected: PackedFloat64Array) -> bool:
	var scale := 0.0
	for value: float in expected:
		scale = maxf(scale, absf(value))
	for i in expected.size():
		if not is_finite(actual[i]) or absf(actual[i] - expected[i]) > 1e-12 * maxf(scale, 1e-30):
			return false
	return true


func _initialize() -> void:
	var tractor_none := _validated(_json(TRACTOR), "tractor without the keys")
	var pusher_none := _validated(_json(PUSHER), "pusher without the keys")
	if tractor_none.is_empty() or pusher_none.is_empty():
		_finish()
		return
	var donor: Dictionary = _json(DONOR).propulsion.propeller
	var nf_table: Array = donor.normal_force.value
	var pf_table: Array = donor.pfactor_moment.value
	var v := M.v3(SPEED * cos(ALPHA), 0.0, SPEED * sin(ALPHA))

	# Normal force: tractor hub ahead of the CG pitches nose-up at positive α; a pusher's pitches nose-down.
	var tractor_nf := _validated(_specimen(TRACTOR, ["normal_force"], tractor_none), "tractor with normal_force")
	var pusher_nf := _validated(_specimen(PUSHER, ["normal_force"], pusher_none), "pusher with normal_force")
	if not tractor_nf.is_empty() and not pusher_nf.is_empty():
		var t_loads := Propulsion.loads_from_thrust_torque(v, RPM, tractor_nf.propulsion, RHO, 0.0, 0.0)
		var p_loads := Propulsion.loads_from_thrust_torque(v, RPM, pusher_nf.propulsion, RHO, 0.0, 0.0)
		_check("tractor normal force matches -C_N ρ n² D⁴ c/V at the hub", _close(t_loads, _expected(v, tractor_nf.propulsion, nf_table, 4)), str(t_loads))
		_check("pusher normal force matches -C_N ρ n² D⁴ c/V at the hub", _close(p_loads, _expected(v, pusher_nf.propulsion, nf_table, 4)), str(p_loads))
		_check("normal force opposes the crossflow (upward at positive α)", t_loads[2] < 0.0 and p_loads[2] < 0.0)
		_check("tractor normal force is destabilising (nose-up at positive α)", t_loads[4] > 0.0, str(t_loads[4]))
		_check("pusher normal force is stabilising (nose-down at positive α)", p_loads[4] < 0.0, str(p_loads[4]))
		var none_loads := Propulsion.loads_from_thrust_torque(v, RPM, tractor_none.propulsion, RHO, 0.0, 0.0)
		_check("without normal_force a thrustless hub carries no load", none_loads == PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0]))

	# P-factor: a pure moment with D⁵; a clockwise (from behind) propeller yaws left at positive α.
	var tractor_pf := _validated(_specimen(TRACTOR, ["pfactor_moment"], tractor_none), "tractor with pfactor_moment")
	if not tractor_pf.is_empty():
		var loads := Propulsion.loads_from_thrust_torque(v, RPM, tractor_pf.propulsion, RHO, 0.0, 0.0)
		_check("P-factor matches -C_P ρ n² D⁵ c/V", _close(loads, _expected(v, tractor_pf.propulsion, pf_table, 5)), str(loads))
		_check("P-factor adds no force", loads[0] == 0.0 and loads[1] == 0.0 and loads[2] == 0.0)
		_check("P-factor yaws left at positive α", loads[5] < 0.0, str(loads[5]))

	# Segmented wake: at V = 0 the momentum-theory wake still washes the tail.
	var tractor_ss := _validated(_specimen(TRACTOR, ["slipstream"], tractor_none), "tractor with slipstream")
	if not tractor_ss.is_empty():
		var prop: Dictionary = tractor_ss.propulsion
		var still := RB.make_state(M.v3(0.0, 0.0, -50.0), M.v3(0.0, 0.0, 0.0), M.q_from_euler(0.0, 0.0, 0.0), M.v3(0.0, 0.0, 0.0))
		var zero := M.v3(0.0, 0.0, 0.0)
		var tq := Propulsion.thrust_torque(zero, RPM, prop, RHO)
		var w := Slipstream.wake(zero, tq[0], tq[1], prop, RHO)
		var area: float = PI * 0.25 * prop.diameter * prop.diameter
		var induced := sqrt(tq[0] / (2.0 * RHO * area))
		_check("static wake: w = sqrt(T/(2ρA)) and Δv = wash_factor[0]·w", tq[0] > 0.0
			and absf(w.w - induced) <= 1e-12 * induced and absf(w.dv - 0.8 * induced) <= 1e-12 * induced, "%s vs %s" % [w, induced])
		var d := {elevator = 0.0, aileron_right = 0.0, aileron_left = 0.0, rudder = 0.0}
		var air := Air.compute(still, zero, RHO)
		var washed := Slipstream.loads(still, air, d, tractor_ss, RPM, RHO)
		var dry := Slipstream.loads(still, air, d, tractor_none, RPM, RHO)
		var any_load := false
		for value: float in washed:
			any_load = any_load or (is_finite(value) and value != 0.0)
		_check("static tail wash load is nonzero with the key", any_load, str(washed))
		_check("static tail wash load is exactly zero without it", dry == PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0]))
		var with_wake := Dynamics.loads(still, tractor_ss, d, RPM, RHO, zero)
		var without := Dynamics.loads(still, tractor_none, d, RPM, RHO, zero)
		var increment := PackedFloat64Array()
		for i in 6:
			increment.append(with_wake[i] - without[i])
		_check("Dynamics adds the wake increment on the electric route", _close(increment, washed), "%s vs %s" % [increment, washed])

	# All three together; the keys are the only model difference. FWU-20/21 native stage parity is recorded, so
	# native admission has no electric-propeller-term refusal.
	var all := _validated(_specimen(TRACTOR, TERMS, tractor_none), "tractor with all three terms")
	if not all.is_empty():
		var stripped: Dictionary = all.propulsion.duplicate(true)
		for key: String in TERMS:
			stripped.erase(key)
		_check("the three keys are the only propulsion difference", var_to_bytes(stripped) == var_to_bytes(tractor_none.propulsion))
		_check("native admission has no refusal for the electric terms", _native_term_admission())
	var flight := RB.make_state(M.v3(0.0, 0.0, -50.0), v, M.q_from_euler(0.0, ALPHA, 0.0), M.v3(0.05, -0.02, 0.03))
	var controls := {elevator = -0.03, aileron_right = 0.02, aileron_left = -0.02, rudder = 0.01}
	var explicit: Dictionary = tractor_none.duplicate(true)
	for key: String in TERMS:
		explicit.propulsion.erase(key)
	_check("absent keys: Dynamics loads equal the loads with the keys explicitly absent",
		Dynamics.loads(flight, tractor_none, controls, RPM, RHO, M.v3(1.0, -0.5, 0.2)).to_byte_array()
		== Dynamics.loads(flight, explicit, controls, RPM, RHO, M.v3(1.0, -0.5, 0.2)).to_byte_array())

	# Every installed electric aircraft carries exactly its adopted terms and keeps its native admission path.
	var electric_files := 0
	for path: String in _aircraft_files("res://data/aircraft"):
		if not "\"electric_prop\"" in FileAccess.get_file_as_string(path):
			continue
		var loaded: Dictionary = AD.load_file(path)
		_check("loads: " + path, loaded.ok, str(loaded.get("errors")))
		if not loaded.ok:
			continue
		electric_files += 1
		var prop: Dictionary = loaded.model.propulsion
		# FWU-34 adopters carry the normal force and P-factor; the Extra 300 EP (both files, 2026-12-17) also carries the
		# first electric tail wake (docs/research/fixed-wing-unification/FWU-31-34-extra-ep-lineage.md).
		var washed := path.get_file().begins_with("extra_300_electric") or path.get_file().begins_with("stik_electric_6s") \
			or path.get_file().begins_with("turbo_lumber_evolution") \
			or path.get_file().begins_with("impulso_xl") # FWU-33/34 Turbo Lumber and Impulso XL, both files each
		var adopter := path.get_file().begins_with("moonrunner_x99") or washed
		_check(("the FWU-34 terms: " if adopter else "no electric propeller terms: ") + path,
			prop.has("normal_force") == adopter and prop.has("pfactor_moment") == adopter and prop.has("slipstream") == washed)
	_check("installed electric aircraft found", electric_files >= 10, str(electric_files))
	_check("installed electric aircraft keep the same native admission path", _native_term_admission())

	# v2 refusals: tractor-only wake, pieces behind the hub, the combustion-only options and authored thrust_angles.
	var pusher_wake := _specimen(PUSHER, ["slipstream"], pusher_none)
	_refused(pusher_wake, "a wake behind a pusher", "tractor only")
	var ahead := _specimen(TRACTOR, [], tractor_none)
	ahead.propulsion.propeller.slipstream = _wake(tractor_none, -1.5)
	_refused(ahead, "a wake piece ahead of the hub", "must be behind hub")
	var no_angles := _specimen(TRACTOR, TERMS, tractor_none)
	no_angles.propulsion.propeller.erase("thrust_angles")
	_refused(no_angles, "the terms without authored thrust_angles", "thrust_angles")
	var smooth := _specimen(TRACTOR, ["slipstream"], tractor_none)
	smooth.propulsion.propeller.slipstream.transport_speed_floor = _q(0.5, "m/s")
	_refused(smooth, "a transported wake", "transport_speed_floor")
	# FWU-22: the hub in-plane force is admitted with the normal-force table it replaces near hover, never without it.
	var hover := _specimen(TRACTOR, [], tractor_none)
	hover.propulsion.propeller.hover_h_force = _q(0.01, "1")
	_refused(hover, "a hub in-plane force without normal force", "normal_force")
	var hover_nf := _specimen(TRACTOR, ["normal_force"], tractor_none)
	hover_nf.propulsion.propeller.hover_h_force = _q(0.01, "1")
	var admitted: Dictionary = AD.validate_and_derive(hover_nf)
	_check("admits a hub in-plane force with normal force", admitted.ok and admitted.model.propulsion.get("hover_h_force") == 0.01,
		str(admitted.errors))
	_finish()


func _aircraft_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	var access := DirAccess.open(dir)
	for file: String in access.get_files():
		if file.ends_with(".json"):
			out.append(dir.path_join(file))
	for sub: String in access.get_directories():
		out.append_array(_aircraft_files(dir.path_join(sub)))
	return out


func _finish() -> void:
	if _failures > 0:
		printerr("FWU-20/21 electric propeller laws: %d/%d checks failed" % [_failures, _count])
		quit(1)
	else:
		print("FWU-20/21 electric propeller laws: %d checks passed" % _count)
		quit(0)
