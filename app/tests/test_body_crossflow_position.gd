# FWU-25: optional aero.surfaces.body_crossflow_position, where the body crossflow force acts. The attached side-force
# slope stays at the ARP; only the crossflow part −½ρ·A·√(v²+w²)·v moves. Known answers on an in-memory P-51 variant
# (the file is not edited): absent and at-ARP equivalence, the exact moment transfer and its signs, zero sideslip, the
# small-angle derivatives and the loader's refusals. Body axes forward/right/down; β > 0 is wind from the right (v > 0).
# This verifies the implementation, not the position of any aircraft.
# Run: godot --headless --path . --script res://tests/test_body_crossflow_position.gd
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const Air := preload("res://physics/air_data.gd")
const Aero := preload("res://physics/aero.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")

const P51 := "res://data/aircraft/p51d_mustang_120.json"
const RHO := 1.225
const KEY := "body_crossflow_position"
const NEUTRAL := {elevator = 0.0, aileron_right = 0.0, aileron_left = 0.0, rudder = 0.0}

var _failures := 0
var _count := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	print(("ok   " if ok else "FAIL ") + label + "  " + detail)
	if not ok:
		_failures += 1


func _state(speed: float, alpha_deg: float, beta_deg: float, rates := PackedFloat64Array([0.0, 0.0, 0.0])) -> PackedFloat64Array:
	var a := deg_to_rad(alpha_deg)
	var b := deg_to_rad(beta_deg)
	var v := M.v3(speed * cos(a) * cos(b), speed * sin(b), speed * sin(a) * cos(b))
	return RB.make_state(M.v3(0.0, 0.0, -300.0), v, M.q_from_euler(0.0, 0.0, 0.0), rates)


func _local(model: Dictionary, s: PackedFloat64Array) -> PackedFloat64Array:
	return Aero._local_loads(s, Air.compute(s, M.v3(0.0, 0.0, 0.0), RHO), NEUTRAL, model, RHO)


## The P-51 with the key authored at an LE-frame point; empty on a loader refusal.
func _with_position(raw: Dictionary, position: Array) -> Dictionary:
	var edited: Dictionary = raw.duplicate(true)
	edited.aero.surfaces[KEY] = {value = position, unit = "m", kind = "estimated", source = "FWU-25 test position"}
	var loaded: Dictionary = AD.validate_and_derive(edited)
	_check("loads with %s %s" % [KEY, str(position)], loaded.get("ok", false), str(loaded.get("errors", [])))
	return loaded.model if loaded.get("ok", false) else {}


func _refused(edited: Dictionary, label: String, needle: String) -> void:
	var loaded: Dictionary = AD.validate_and_derive(edited)
	_check("refused: " + label, not loaded.get("ok", true) and needle in str(loaded.get("errors", [])),
		str(loaded.get("errors", [])))


func _initialize() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(P51))
	# The P-51 authors the key since its FWU-25 adoption (2026-12-16); the known answers start from the absent-key model.
	var shipped: Dictionary = AD.validate_and_derive(raw.duplicate(true))
	_check("the shipped P-51 loads with its authored crossflow point", shipped.get("ok", false) and shipped.model.surfaces.has(KEY),
		str(shipped.get("errors", [])))
	raw.aero.surfaces.erase(KEY)
	var loaded: Dictionary = AD.validate_and_derive(raw.duplicate(true))
	_check("P-51 loads without the key", loaded.get("ok", false) and not loaded.model.surfaces.has(KEY), str(loaded.get("errors", [])))
	if not loaded.get("ok", false):
		_finish()
		return
	var base: Dictionary = loaded.model
	var area: float = base.surfaces.get("body_crossflow_area", 0.0)
	_check("P-51 declares a crossflow area and an attached slope", area > 0.0 and float(base.surfaces.get("body_cy_beta", 0.0)) < 0.0)
	var cg: PackedFloat64Array = base.cg_le
	var arp: PackedFloat64Array = base.reference.arp_le
	var at_arp := _with_position(raw, [arp[0], 0.0, arp[2]])
	var aft := _with_position(raw, [cg[0] + 0.32, 0.0, cg[2] + 0.06])
	if at_arp.is_empty() or aft.is_empty():
		_finish()
		return
	_check("the loader stores the LE-frame point", var_to_bytes(aft.surfaces[KEY]) == var_to_bytes(PackedFloat64Array([cg[0] + 0.32, 0.0, cg[2] + 0.06])))
	var stripped: Dictionary = aft.duplicate(true)
	stripped.surfaces.erase(KEY)
	stripped.erase("data_sha256") # identity of the authored bytes, which do differ
	var plain: Dictionary = base.duplicate(true)
	plain.erase("data_sha256")
	_check("the key changes nothing else in the model", var_to_bytes(stripped) == var_to_bytes(plain))
	var ax: float = -(arp[0] - cg[0])
	var az: float = -(arp[2] - cg[2])
	var cx: float = -0.32
	var cz: float = -0.06

	var cases := 0
	var worst_arp := 0.0
	var worst_transfer := 0.0
	var untouched := true
	var stabilising := true
	var dihedral_like := true
	var side_force_kept := true
	for speed in [10.0, 25.0, 40.0]:
		for alpha in [-10.0, 0.0, 8.0, 25.0]:
			for beta in [-60.0, -30.0, -5.0, 5.0, 20.0, 30.0, 60.0]:
				var s := _state(speed, alpha, beta, PackedFloat64Array([0.3, -0.2, 0.25]))
				var air := Air.compute(s, M.v3(0.0, 0.0, 0.0), RHO)
				var v: PackedFloat64Array = air.v_air
				var crossflow: float = -0.5 * RHO * area * sqrt(v[1] * v[1] + v[2] * v[2]) * v[1]
				var reference := _local(base, s)
				var same_point := _local(at_arp, s)
				var moved := _local(aft, s)
				var scale := 1.0
				for k in 6:
					scale = maxf(scale, absf(reference[k]))
					worst_arp = maxf(worst_arp, absf(same_point[k] - reference[k]) / scale)
				# (c) fx, fz and pitch are untouched; side force unchanged; roll/yaw change by the arm difference.
				untouched = untouched and moved[0] == reference[0] and moved[2] == reference[2] and moved[4] == reference[4]
				side_force_kept = side_force_kept and absf(moved[1] - reference[1]) <= 1e-12 * scale
				var d_roll := moved[3] - reference[3]
				var d_yaw := moved[5] - reference[5]
				worst_transfer = maxf(worst_transfer, absf(d_roll - (-(cz - az) * crossflow)) / scale)
				worst_transfer = maxf(worst_transfer, absf(d_yaw - (cx - ax) * crossflow) / scale)
				# β > 0 (wind from the right): the aft point yaws the nose right (into the wind) and the high point
				# rolls left (right wing up), like dihedral.
				stabilising = stabilising and signf(d_yaw) == signf(beta)
				dihedral_like = dihedral_like and signf(d_roll) == -signf(beta)
				cases += 1
	_check("(b) at the ARP: every load within 1e-12 of the absent key, relative to the largest load", worst_arp <= 1e-12,
		"%d cases, worst %s" % [cases, _e(worst_arp)])
	_check("(c) fx, fz and pitching moment are bit-identical when the point moves", untouched)
	_check("(c) side force unchanged within 1e-12 relative", side_force_kept)
	_check("(c) roll and yaw change by exactly crossflow × arm difference", worst_transfer <= 1e-12, "worst " + _e(worst_transfer))
	_check("(c) aft of the CG is directionally stabilising: ΔN has the sign of β", stabilising)
	_check("(c) above the CG rolls away from the sideslip: ΔL has the sign of −β", dihedral_like)

	# (d) Zero sideslip and zero yaw/roll rate: no side velocity at the body, no change.
	var zero_ok := true
	for speed in [0.0, 12.0, 35.0]:
		for alpha in [-15.0, 0.0, 10.0, 40.0]:
			var s := _state(speed, alpha, 0.0, PackedFloat64Array([0.0, 0.4, 0.0]))
			var reference := _local(base, s)
			var moved := _local(aft, s)
			for k in 6:
				zero_ok = zero_ok and moved[k] == reference[k]
	_check("(d) zero sideslip: loads equal with and without the key", zero_ok)

	# (e) Small-angle derivatives (test_lateral_regime_consistency's central difference). The crossflow is |v|·v at
	# α = 0, so moving it changes Cnβ and Clβ only by an O(h) truncation that halves with h. At α ≠ 0 its slope is
	# −½ρ·A·|w|·V per rad, already in today's local CYβ; moving the point moves that slope's moment exactly.
	var b: float = base.reference.b
	var S: float = base.reference.S
	var V := 25.0
	var qsb := 0.5 * RHO * V * V * S * b
	var steps := [deg_to_rad(0.25), deg_to_rad(0.125)]
	var zero_alpha := []
	for h: float in steps:
		zero_alpha.append(_derivative_change(base, aft, V, 0.0, h, qsb))
	_check("(e) α = 0: CYβ unchanged", absf(zero_alpha[0].CYb) <= 1e-9, _e(zero_alpha[0].CYb))
	_check("(e) α = 0: ΔCnβ, ΔClβ are an O(h) truncation (≤ 1e-3 and halving with h)",
		absf(zero_alpha[0].Cnb) <= 1e-3 and absf(zero_alpha[0].Clb) <= 1e-3
		and absf(zero_alpha[1].Cnb / zero_alpha[0].Cnb - 0.5) < 0.02 and absf(zero_alpha[1].Clb / zero_alpha[0].Clb - 0.5) < 0.02,
		"ΔCnβ %s → %s, ΔClβ %s → %s" % [_e(zero_alpha[0].Cnb), _e(zero_alpha[1].Cnb), _e(zero_alpha[0].Clb), _e(zero_alpha[1].Clb)])
	var alpha6 := deg_to_rad(6.0)
	var slope := -0.5 * RHO * area * absf(V * sin(alpha6)) * V
	var six: Dictionary = _derivative_change(base, aft, V, 6.0, steps[1], qsb)
	var expected_cn := (cx - ax) * slope / qsb
	var expected_cl := -(cz - az) * slope / qsb
	_check("(e) α = 6°: CYβ unchanged", absf(six.CYb) <= 1e-9, _e(six.CYb))
	_check("(e) α = 6°: ΔCnβ and ΔClβ equal the crossflow slope × arm difference within 2 %",
		absf(six.Cnb - expected_cn) <= 0.02 * absf(expected_cn) and absf(six.Clb - expected_cl) <= 0.02 * absf(expected_cl),
		"ΔCnβ %.5f (expected %.5f), ΔClβ %.5f (expected %.5f)" % [six.Cnb, expected_cn, six.Clb, expected_cl])

	# Worked number: 30° sideslip at 25 m/s, α = 0, no rates.
	var s30 := _state(25.0, 0.0, 30.0)
	var air30 := Air.compute(s30, M.v3(0.0, 0.0, 0.0), RHO)
	var v30: PackedFloat64Array = air30.v_air
	var f30: float = -0.5 * RHO * area * sqrt(v30[1] * v30[1] + v30[2] * v30[2]) * v30[1]
	var r30 := _local(base, s30)
	var m30 := _local(aft, s30)
	print("P-51 β 30°, 25 m/s, α 0: crossflow force %.3f N; its moments about the CG at the ARP: roll %.3f N·m, yaw %.3f N·m; at 0.32 m aft / 0.06 m above the CG: roll %.3f N·m, yaw %.3f N·m. Local totals roll %.3f → %.3f, yaw %.3f → %.3f N·m" % [
		f30, -az * f30, ax * f30, -cz * f30, cx * f30, r30[3], m30[3], r30[5], m30[5]])

	# (f) Loader refusals.
	var point := {value = [cg[0] + 0.32, 0.0, cg[2] + 0.06], unit = "m", kind = "estimated", source = "FWU-25 test"}
	var orphan: Dictionary = raw.duplicate(true)
	orphan.aero.surfaces.erase("body_crossflow_area")
	orphan.aero.surfaces[KEY] = point.duplicate(true)
	_refused(orphan, "without a crossflow area", "requires a positive")
	var zero_area: Dictionary = raw.duplicate(true)
	zero_area.aero.surfaces.body_crossflow_area.value = 0.0
	zero_area.aero.surfaces[KEY] = point.duplicate(true)
	_refused(zero_area, "with a zero crossflow area", "requires a positive")
	for field: String in ["off-centre", "too far aft", "too low", "two numbers", "wrong unit", "no source"]:
		var bad: Dictionary = raw.duplicate(true)
		var q: Dictionary = point.duplicate(true)
		match field:
			"off-centre": q.value = [0.5, 0.01, 0.0]
			"too far aft": q.value = [5.5, 0.0, 0.0]
			"too low": q.value = [0.5, 0.0, -6.0]
			"two numbers": q.value = [0.5, 0.0]
			"wrong unit": q.unit = "mm"
			"no source": q.erase("source")
		bad.aero.surfaces[KEY] = q
		_refused(bad, field, KEY)
	_finish()


## Change of the sideslip derivatives (key present minus absent), central difference ±h about β = 0, no rates.
func _derivative_change(base: Dictionary, moved: Dictionary, V: float, alpha_deg: float, h: float, qsb: float) -> Dictionary:
	var out := {}
	var deltas := []
	for model: Dictionary in [base, moved]:
		var plus := _local(model, _state(V, alpha_deg, rad_to_deg(h)))
		var minus := _local(model, _state(V, alpha_deg, -rad_to_deg(h)))
		deltas.append([(plus[1] - minus[1]) / (2.0 * h), (plus[3] - minus[3]) / (2.0 * h), (plus[5] - minus[5]) / (2.0 * h)])
	var b: float = base.reference.b
	out.CYb = (deltas[1][0] - deltas[0][0]) * b / qsb
	out.Clb = (deltas[1][1] - deltas[0][1]) / qsb
	out.Cnb = (deltas[1][2] - deltas[0][2]) / qsb
	return out


func _e(x: float) -> String:
	return String.num_scientific(x)


func _finish() -> void:
	print("FWU-25 body crossflow position: %d checks, %d failed" % [_count, _failures])
	quit(1 if _failures > 0 else 0)
