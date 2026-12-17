# FWU-24: ground effect on the tailless strip law (aero.ground_effect with the induced pair only). An in-memory MoonRunner
# X99 carrying its image-VLM fit: loader and contract refusals, swept strip heights, the tail factor fixed at 1, exact
# inactivity at and above two spans, the lift gain, the drag at equal lift, the oracle's lift and pitch increments
# against the strips' own lift increments at their swept arms, oracle/strip agreement in the bands the conventional
# airplanes meet (test_ground_effect.gd), the banked sign and the session path. Software verification of the
# implemented law, not physical validation of the flying wing's landing.
# Run: godot --headless --path . --script res://tests/test_tailless_ground_effect.gd
extends SceneTree

const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Air := preload("res://physics/air_data.gd")
const Aero := preload("res://physics/aero.gd")
const GroundEffect := preload("res://physics/ground_effect.gd")
const AD := preload("res://physics/aircraft_data.gd")
const Contract := preload("res://physics/aircraft_contract.gd")
const Trim := preload("res://physics/trim.gd")

const X99 := "res://data/aircraft/moonrunner_x99.json"
const RHO := 1.225
# research/skywalker-x8/X8-06/vlm_ground_effect.json (fit over h/b 0.06-1.5).
const INDUCED_C := 17.344
const INDUCED_E := 1.1707

var _count := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	print(("ok   " if ok else "FAIL ") + label + ("" if detail.is_empty() else "  " + detail))
	if not ok:
		_failures += 1


func _quantity(value: float) -> Dictionary:
	return {value = value, unit = "1", kind = "derived", source = "FWU-24 test specimen"}


func _raw() -> Dictionary:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(X99))
	raw.aero.ground_effect = {induced_coefficient = _quantity(INDUCED_C), induced_exponent = _quantity(INDUCED_E)}
	return raw


func _mentions(errors: Variant, text: String) -> bool:
	for e in errors:
		if String(e).contains(text):
			return true
	return false


func _wind(loads: PackedFloat64Array, alpha: float) -> Dictionary:
	return {L = -loads[2] * cos(alpha) + loads[0] * sin(alpha), D = -loads[0] * cos(alpha) - loads[2] * sin(alpha),
		Mx = loads[3], My = loads[4]}


## Angle of attack alpha (body-axis air velocity) at CG height h; pitch attitude alpha + extra, bank in radians.
func _state(V: float, alpha: float, h: float, extra_pitch := 0.0, bank := 0.0) -> PackedFloat64Array:
	return RB.make_state(M.v3(0.0, 0.0, -h), M.v3(V * cos(alpha), 0.0, V * sin(alpha)),
		M.q_from_euler(0.0, alpha + extra_pitch, bank), M.v3(0.0, 0.0, 0.0))


func _initialize() -> void:
	var loaded: Dictionary = AD.validate_and_derive(_raw())
	_check("the tailless X99 with the induced pair loads", loaded.ok, str(loaded.get("errors")))
	if not loaded.ok:
		quit(1)
		return
	var model: Dictionary = loaded.model
	_contract()
	_factors(model)
	_increments(model)
	_absent()
	print("%d checks, %d failed" % [_count, _failures])
	quit(1 if _failures > 0 else 0)


func _contract() -> void:
	var raw := _raw()
	_check("the structural contract accepts the tailless induced pair", Contract.validate(raw).is_empty(), str(Contract.validate(raw)))
	var with_tail := _raw()
	with_tail.aero.ground_effect.downwash_coefficient = _quantity(20.0)
	var r: Dictionary = AD.validate_and_derive(with_tail)
	_check("a downwash constant on the tailless law is refused by the loader", not r.ok
		and _mentions(r.errors, "downwash_coefficient"), str(r.errors))
	# The loader's own law check behind the contract (the contract refuses first on a whole file).
	var errors := PackedStringArray()
	var block: Dictionary = with_tail.aero.ground_effect
	AD._ground_effect(errors, block, {induced_map = PackedFloat64Array([1.0])}, {tailless = {}})
	_check("… and by its ground-effect law check", _mentions(errors, "no horizontal tail whose downwash"), str(errors))
	var issues: PackedStringArray = Contract.validate(with_tail)
	_check("… and by the structural contract", _mentions(issues, "/aero/ground_effect/downwash_coefficient"), str(issues))
	var no_exponent := _raw()
	no_exponent.aero.ground_effect.erase("induced_exponent")
	_check("a missing induced constant is refused", not AD.validate_and_derive(no_exponent).ok and not Contract.validate(no_exponent).is_empty())
	var out_of_range := _raw()
	out_of_range.aero.ground_effect.induced_coefficient.value = 2000.0
	_check("an out-of-range coefficient is refused", not AD.validate_and_derive(out_of_range).ok)
	var stik: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/aircraft/jensen_ugly_stik_60.json"))
	stik.aero.ground_effect.erase("downwash_coefficient")
	_check("a conventional wing still requires the downwash pair", not AD.validate_and_derive(stik).ok
		and _mentions(Contract.validate(stik), "downwash_coefficient"))


func _factors(model: Dictionary) -> void:
	var n: int = model.envelope.station_ys.size()
	var b: float = model.reference.b
	var ge: Dictionary = model.envelope.ground_effect
	_check("the derived block holds the induced pair only", ge.size() == 2 and ge.has("induced_coefficient") and ge.has("induced_exponent"))
	var level := _state(12.0, 0.0, 0.3)
	var f := GroundEffect.factors(level, model, 0.0)
	_check("factors: one per strip, the mean and a tail factor of exactly 1", f.size() == n + 2 and f[n + 1] == 1.0, str(f))
	var symmetric := true
	for i in n / 2:
		symmetric = symmetric and f[i] == f[n - 1 - i]
	_check("level wings: mirrored strips share their factor", symmetric)
	# Strips act at their own swept stations (root ahead of the CG, tip aft): 10° nose-up lowers the tips.
	var x: PackedFloat64Array = model.surfaces.tailless.station_x
	var pitched := GroundEffect.factors(_state(12.0, 0.0, 0.3, deg_to_rad(10.0)), model, 0.0)
	var cg_x: float = model.cg_le[0]
	var arp: PackedFloat64Array = model.reference.arp_le
	var tip_drop: float = (x[0] - x[n / 2 - 1]) * sin(deg_to_rad(10.0))
	_check("10° nose-up: the aft tip strips sit lower and keep less of their induced angle than the root strips",
		pitched[0] < pitched[n / 2 - 1] and pitched[n - 1] < pitched[n / 2], "tip σ %.4f, root σ %.4f, tip %.1f mm lower" % [pitched[0], pitched[n / 2 - 1], 1000.0 * tip_drop])
	# Level attitude (pitch 0): every strip sits at the reference point's height, 0.3 m + (z_ref − z_cg).
	var root_height: float = 0.3 + (arp[2] - model.cg_le[2])
	var expected_root := GroundEffect.law(root_height / b, INDUCED_C, INDUCED_E)
	_check("level: each strip's factor is the law at its own height (reference-point z, swept x)", absf(f[n / 2 - 1] - expected_root) < 1e-12,
		"%.12f vs %.12f (root height %.4f m)" % [f[n / 2 - 1], expected_root, root_height])
	var reach := GroundEffect.reach(model)
	var far_x := 0.0
	for xi in x:
		far_x = maxf(far_x, absf(xi - cg_x))
	_check("reach bounds two spans plus the farthest swept strip", reach >= 2.0 * b + 0.5 * b and reach >= 2.0 * b + far_x, "reach %.4f m" % reach)
	var trim: Dictionary = Trim.solve("level", float(model.start_speed), model, 9.80665, model.controls.throw_rad)
	var d := {elevator = float(trim.elevator), aileron_right = 0.0, aileron_left = 0.0, rudder = 0.0}
	var exact := true
	for h: float in [reach + 0.001, reach + 1.0, 30.0]:
		for pitch_deg: float in [0.0, 15.0, -10.0]:
			var s := _state(float(model.start_speed), float(trim.alpha), h, deg_to_rad(pitch_deg), deg_to_rad(20.0))
			var air := Air.compute(s, M.v3(0.0, 0.0, 0.0), RHO)
			exact = exact and GroundEffect.factors(s, model, 0.0).is_empty() \
				and Aero.loads(s, air, d, model, RHO, NAN, 0.0).to_byte_array() == Aero.loads(s, air, d, model, RHO).to_byte_array()
	_check("at and above reach (two spans): no factors and loads byte-identical to the no-ground loads", exact)


func _strip_cl(s: PackedFloat64Array, air: Dictionary, d: Dictionary, model: Dictionary, ground: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for row: Dictionary in Aero.wing_strip_loads(s, air, d, model, RHO, NAN, ground):
		out.append(float(row.cl))
	return out


func _increments(model: Dictionary) -> void:
	var trim: Dictionary = Trim.solve("level", float(model.start_speed), model, 9.80665, model.controls.throw_rad)
	_check("the specimen trims level (trim stays out of ground effect)", trim.ok)
	var V: float = model.start_speed
	var alpha: float = trim.alpha
	var d := {elevator = float(trim.elevator), aileron_right = 0.0, aileron_left = 0.0, rudder = 0.0}
	var S: float = model.reference.S
	var c: float = model.reference.c
	var n: int = model.envelope.station_ys.size()
	var x: PackedFloat64Array = model.surfaces.tailless.station_x
	var arp: PackedFloat64Array = model.reference.arp_le
	var cg: PackedFloat64Array = model.cg_le
	var belly := -INF # CG height with the lowest hull point on the ground, level
	for i in range(0, model.crash_hull.size(), 3):
		belly = maxf(belly, float(model.crash_hull[i + 2]))
	var s_free := _state(V, alpha, 30.0)
	var air := Air.compute(s_free, M.v3(0.0, 0.0, 0.0), RHO)
	var free := _wind(Aero.loads(s_free, air, d, model, RHO), alpha)
	var previous: float = free.L
	var monotone := true
	for h: float in [4.0, 3.0, 2.0, 1.5, 1.0, 0.5, 0.3, 0.15, 0.1, belly]:
		var w := _wind(Aero.loads(_state(V, alpha, h), air, d, model, RHO, NAN, 0.0), alpha)
		monotone = monotone and w.L >= previous - 1e-9
		previous = w.L
	_check("fixed α: lift rises monotonically toward the ground", monotone)
	var s_low := _state(V, alpha, belly)
	var ge := GroundEffect.factors(s_low, model, 0.0)
	var low := _wind(Aero.loads(s_low, air, d, model, RHO, NAN, 0.0), alpha)
	var hb: float = (belly + (arp[2] - cg[2])) / float(model.reference.b)
	_check("resting height (reference-point h/b %.3f): 15–45 %% more lift at the same α" % hb, low.L / free.L > 1.15 and low.L / free.L < 1.45,
		"L/L∞ %.4f, σ_mean %.4f" % [low.L / free.L, ge[n]])
	var launch := _wind(Aero.loads(_state(V, alpha, 1.9), air, d, model, RHO, NAN, 0.0), alpha)
	_check("hand-launch height 1.9 m: under 3 % more lift", launch.L / free.L < 1.03, "L/L∞ %.4f" % (launch.L / free.L))
	# Equal lift at resting height: bisect α down until the lift equals the free-air lift; the drag must be lower.
	var lo := alpha - deg_to_rad(8.0)
	var hi := alpha
	var same := {}
	for i in 60:
		var a := 0.5 * (lo + hi)
		var s := _state(V, a, belly)
		var w := _wind(Aero.loads(s, Air.compute(s, M.v3(0.0, 0.0, 0.0), RHO), d, model, RHO, NAN, 0.0), a)
		if w.L > free.L:
			hi = a
		else:
			lo = a
		same = {L = w.L, D = w.D, alpha = a}
	var induced_free: float = free.D - 0.5 * RHO * V * V * S * float(model.aero.CD0)
	_check("equal lift at resting height: the drag is lower", absf(same.L - free.L) < 1e-6 * free.L and same.D < free.D,
		"D/D∞ %.4f at α %.2f° instead of %.2f° (lift-dependent drag in free air %.3f N of %.3f N)"
		% [same.D / free.D, rad_to_deg(same.alpha), rad_to_deg(alpha), induced_free, free.D])
	# The oracle's increments against the strips' own: ΔCL is the strips' mean Δcl, ΔCm about the reference point is
	# −Σ Δcl_i·(x_i − x_ref)/(n·c) at their swept stations (attached, uniform flow, no rates).
	var dcl := _strip_cl(s_low, air, d, model, 0.0)
	var cl0 := _strip_cl(s_low, air, d, model, NAN)
	var mean := 0.0
	var cm := 0.0
	for i in n:
		mean += (dcl[i] - cl0[i]) / n
		cm -= (dcl[i] - cl0[i]) * (x[i] - arp[0]) / n / c
	var og := Aero._global_loads(s_low, air, d, model, RHO, NAN, ge)
	var of := Aero._global_loads(s_low, air, d, model, RHO)
	var qbar: float = air.qbar
	var dl: float = _wind(og, alpha).L - _wind(of, alpha).L
	var rx: float = -(arp[0] - cg[0])
	var rz: float = -(arp[2] - cg[2])
	var dmy_expected: float = cm * qbar * S * c + rz * (og[0] - of[0]) - rx * (og[2] - of[2])
	_check("oracle ΔCL equals the strips' mean lift increment", absf(dl - mean * qbar * S) < 1e-9 * absf(dl), "ΔL %.6f N vs %.6f N" % [dl, mean * qbar * S])
	_check("oracle ΔMy equals the strip increments × their swept arms", absf((og[4] - of[4]) - dmy_expected) < 1e-9 * absf(dmy_expected),
		"%.9f vs %.9f N·m" % [og[4] - of[4], dmy_expected])
	var centroid: float = arp[0] - cm * c / mean
	_check("the increment acts ahead of the CG on this wing (inner strips gain most): nose-up", og[4] - of[4] > 0.0 and centroid < cg[0],
		"ΔCm %+.4f about the reference point, increment centroid x %.4f m, CG %.4f m" % [cm, centroid, cg[0]])
	# The two regimes carry the same increments (bands of test_ground_effect.gd) at trim, 6° and 8° α.
	for a_deg: float in [rad_to_deg(alpha), 6.0, 8.0]:
		var a := deg_to_rad(a_deg)
		for h: float in [belly, 0.3, 1.0]:
			var s := _state(V, a, h)
			var air_a := Air.compute(s, M.v3(0.0, 0.0, 0.0), RHO)
			var f := GroundEffect.factors(s, model, 0.0)
			var o := _wind(Aero._global_loads(s, air_a, d, model, RHO, NAN, f), a)
			var o0 := _wind(Aero._global_loads(s, air_a, d, model, RHO), a)
			var l := _wind(Aero._local_loads(s, air_a, d, model, RHO, NAN, null, f), a)
			var l0 := _wind(Aero._local_loads(s, air_a, d, model, RHO), a)
			var tag := "α %.1f° CG %.3f m" % [a_deg, h]
			_check(tag + ": oracle and strips carry the same lift increment within 5 %", absf((o.L - o0.L) - (l.L - l0.L)) < 0.05 * absf(o.L - o0.L),
				"%.4f vs %.4f N" % [o.L - o0.L, l.L - l0.L])
			_check(tag + ": … the same drag increment within 15 % or 1 % of the free-air drag",
				absf((o.D - o0.D) - (l.D - l0.D)) < maxf(0.15 * absf(o.D - o0.D), 0.01 * absf(o0.D)), "%.4f vs %.4f N" % [o.D - o0.D, l.D - l0.D])
			_check(tag + ": … the same pitch increment within 15 %", absf((o.My - o0.My) - (l.My - l0.My)) < 0.15 * absf(o.My - o0.My),
				"%.5f vs %.5f N·m" % [o.My - o0.My, l.My - l0.My])
	var roll := {}
	for bank: float in [10.0, -10.0]:
		var s := _state(V, alpha, 0.4, 0.0, deg_to_rad(bank))
		var air_b := Air.compute(s, M.v3(0.0, 0.0, 0.0), RHO)
		roll[bank] = Aero.loads(s, air_b, d, model, RHO, NAN, 0.0)[3] - Aero.loads(s, air_b, d, model, RHO)[3]
	_check("banked 10° right at 0.4 m: the lower right wing gains more lift (roll to the left), mirrored within 1 %", roll[10.0] < 0.0
		and absf(roll[10.0] + roll[-10.0]) < 0.01 * absf(roll[10.0]), "ΔMx %.4f / %.4f N·m" % [roll[10.0], roll[-10.0]])


## The shipped X99 without the key: no factors, loads byte-identical with a ground on its belly.
func _absent() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(X99))
	raw.aero.erase("ground_effect")
	var r: Dictionary = AD.validate_and_derive(raw)
	var model: Dictionary = r.model
	var s := _state(12.0, deg_to_rad(5.0), 0.06)
	var air := Air.compute(s, M.v3(0.0, 0.0, 0.0), RHO)
	var d := {elevator = -0.05, aileron_right = 0.02, aileron_left = -0.02, rudder = 0.0}
	_check("key absent: no factors, reach 0 and byte-identical loads on the belly", r.ok and GroundEffect.factors(s, model, 0.0).is_empty()
		and GroundEffect.reach(model) == 0.0
		and Aero.loads(s, air, d, model, RHO, NAN, 0.0).to_byte_array() == Aero.loads(s, air, d, model, RHO).to_byte_array())
