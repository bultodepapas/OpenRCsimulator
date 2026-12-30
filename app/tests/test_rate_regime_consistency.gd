# FWU-03 (rate half): the damping and cross rate derivatives of the two aerodynamic laws, per catalog airplane. At the
# start-speed level trim the attached empirical oracle (Aero._global_loads) and the local strip/tail/body law
# (Aero._local_loads) are evaluated separately, aerodynamic loads only, controls neutral except the trim elevator, β = 0,
# one body rate at a time, by central differences in the nondimensional rate (p̂ = pb/2V, r̂ = rb/2V, q̂ = qc/2V):
#   p: Clp, Cnp, CYp    r: Clr, Cnr, CYr    q: Cmq, CLq    antisymmetric ailerons, per aileron: Clda, Cnda
# CnRoll = Cnp − Cnda·Clp/Clda is the yaw of a steady aileron roll per p̂, the adverse yaw that a pilot sees. Cnp and Cnda
# trade against each other when the axes change, so a pair can agree badly and still yaw the airplane correctly, or the reverse.
# Both laws are compared about the CG in body axes (the point and axes in which the flight blend interpolates the two loads;
# the oracle's moments about the reference point are transferred by its own r × F). Moments are scaled by q·S·b (c for
# pitch), forces by q·S; CLq is the lift (Fx·sin α − Fz·cos α) along the wind axis. For the local law the derivative is also
# split by contributor (wing strips, horizontal tail, fin, body terms) and printed; the split is a printed diagnosis, its sum
# is only checked to close. Theory columns are the classic wing-alone values in stability axes: Clr = CL/4, Cnp = −CL/8,
# Cnr = −CD0/3. They are not the target: the laws are compared in body axes, turned by α, and −CL/8 leaves out the induced
# drag that gives back about half of it (FWU-48, research/aero/wing_axes.py).
# Already compared elsewhere, so only printed here: Cmq at the trim and at α 0, 4, 8° (test_regime_consistency.gd, 12 %
# band, 15 % MoonRunner exception) and the steady roll helix that follows from Clp (test_lateral_regime_consistency.gd).
# Rate terms in isolation on the tails are pinned by test_tail_rate_moments.gd; the Stik's data against its strips at one
# speed by test_damping_regimes.gd. This test is the fleet comparison of the two laws for every rate derivative.
# Bands: a derivative passes when |local − oracle| ≤ max(rel·|oracle|, floor). Every airplane and derivative outside is a
# named exception below: its allowed |local − oracle| (in the derivative's own units), the measured pair and the cause. An
# excepted value that returns inside the default band fails too (stale exception): a repair must delete its row.
# Step independence: each law's value at half the rate step agrees with the value at the full step within STEP_TOLERANCE.
# Run: godot --headless --path . --script res://tests/test_rate_regime_consistency.gd
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const Air := preload("res://physics/air_data.gd")
const Aero := preload("res://physics/aero.gd")
const Trim := preload("res://physics/trim.gd")
const Fleet := preload("res://tests/regime_aircraft.gd")

const RHO := 1.225
const G := 9.80665
## Nondimensional rate steps (±). p̂ = r̂ = 0.02 is a tip-velocity angle of 1.15° (the lateral test's Clp step); q̂ = 0.01 turns
## the tail's incidence by q̂·2·l_t/c, about 3° on the longest-armed airplane. a is the aileron angle (rad) on each side. The
## half step is run for every value.
const STEP := { p = 0.02, q = 0.01, r = 0.02, a = 0.02 }
## Largest |D(h) − D(h/2)| allowed, relative to max(|D|, STEP_FLOOR): the strips are piecewise smooth, so any larger
## difference would mean a kink inside the step and the comparison would be measuring the step, not the derivative.
const STEP_TOLERANCE := 0.02
const STEP_FLOOR := 0.02
const QUANTITIES := ["Clp", "Cnr", "Cnp", "Clr", "CYp", "CYr", "CLq", "Cnda", "CnRoll"]
const PRINTED := ["Cmq", "Clda"]
## Default relative bands on the oracle's value, taken from the measured distribution (docs/research/fixed-wing-unification/
## FWU-03-rate-derivatives.md): each sits in the gap that separates the conventional cluster from the outliers, with about a
## quarter of margin on both sides so that an unrelated data landing does not flip a row.
## Clp 0.20: the fleet lies at 0.92–0.99, so no exception is needed (the lateral test's helix band is 0.15). Cnr 0.25: 0.78–1.04
## against the MoonRunner's 0.15. Clr 0.28: 0.78–1.01 against 0.55–0.65 (glow Stiks, MoonRunner). CLq 0.30: 0.74–1.26 against
## 0.44–0.59 (EXG, GTP, P-51, F4U, jet). Cnp, CYp and CYr: 0.20 on a value that is often near zero, so the floors below decide.
const BANDS := { Clp = 0.20, Cnr = 0.25, Cnp = 0.20, Clr = 0.28, CYp = 0.20, CYr = 0.20, CLq = 0.30, Cnda = 0.20, CnRoll = 0.20 }
## Absolute floors in the derivative's own units, where the oracle's value can be near zero so a ratio means nothing.
## Cnp 0.02: six conventional airplanes agree within 0.002–0.015 (a third of the fin's own term at most), the rest differ by
## 0.027 or more; at a steady p̂ 0.2 the floor is a yaw coefficient of 0.004. Clr 0.015 (the conventional spread is 0.001–0.028,
## so the relative band decides). CYp 0.01 and CYr 0.04 are fin side forces: at p̂ or r̂ 0.1 they are 0.001 and 0.004 of q·S, under 0.1 %
## of the weight at CL 0.4. Clp and Cnr 0.01 only guard a near-zero oracle. CLq 0.5: at q̂ 0.02, a hard pull, a lift
## coefficient of 0.01.
## Cnda 0.004: the airplanes with FWU-48 differ by 0.0004–0.0025, the old rule by 0.0087 or more. CnRoll 0.022: 0.0001–0.0194
## against 0.0255 or more; at p̂ 0.1 the floor is a yaw coefficient of 0.0022.
const FLOORS := { Clp = 0.01, Cnr = 0.01, Cnp = 0.02, Clr = 0.015, CYp = 0.01, CYr = 0.04, CLq = 0.5, Cnda = 0.004, CnRoll = 0.022 }
## Documented exceptions (aircraft id → { derivative: allowed |local − oracle| in the derivative's own units }), measured at
## each airplane's start speed and trim with a margin of about 15 % (rounded up). The measured pair oracle/local follows each
## group. Where a cause is stated it comes from the record; "not established" means it is not.
## Stik family, Cnda: the identified value goes with its Cnp below; the pair gives the strips' yaw in a steady roll.
## Stik family, Cnp (oracle +0.117, the local wing −0.03…−0.07): the hand-authored oracle keeps the Ultra Stick 25e value, of the
## opposite (proverse) sign, whose moment reference is unverified (2026-12-16-oracle-moment-references.md). The FWU-39/33 round 2
## landing (docs/research/fixed-wing-unification/FWU-stik-round2-landing.md) keeps it on purpose: alone, the rule's Cnp breaks the
## D10-R2 Dutch-roll criterion. With its large Cnda the yaw of a steady roll still agrees with the strips (CnRoll in band).
## Glow Stiks, Clr (oracle 0.122 by the rule's CL_ref/4 + fin at 15 m/s, local 0.063–0.070): the oracle's Clr is one constant; the
## strips follow CL, which is 0.22–0.26 at the 20 m/s start. At 15 m/s (CL 0.39–0.44) the Stik and the electric Stik agree within 0.77–0.85.
## Mega Sticks, Twin Porter and Turbo Lumber (untapered wings), Cnp, Cnda and Clr: the strips are the ones off. They
## charge every strip the airplane's polar about CL_minD, so uneven lift costs too little induced drag: Cnp and Cnda are both too
## negative by amounts that cancel in a steady roll (CnRoll in band). They also give a yawing wing its two-dimensional
## CL/3 instead of the measured CL/4. The gap grows with CL and camber. Correcting it is a law change in both backends (FWU-48).
## MoonRunner (flight-identified oracle in body axes, tailless, winglets only): Cnr −0.106/−0.015 (record: FWU-moonrunner-landing.md, yaw
## damping has no owner), CYp −0.192/−0.011, CYr 0.108/0.039, Clr 0.114/0.074, Cnp −0.021/−0.049; causes not established.
## CLq (oracle 3.6–6.1, strips 2.2–3.2): the strips' tail lift is 3.1–3.7 and the wing, ahead of the CG, subtracts 0.25–1.6;
## the oracle's Cmq about the CG agrees with the strips' (0.93–1.05) while its CLq is up to twice the tail's, so its two pitch-rate
## terms do not share one tail lever arm; cause not established.
const EXCEPTIONS := {
	# FWU-39/33 round 2 (2026-12-17), oracle/local: Cnp 0.1176/−0.0674, 0.1178/−0.0374, 0.1178/−0.0339, 0.1177/−0.0319,
	# 0.1174/−0.0608; glow Clr 0.1223/0.0703, 0.1220/0.0659, 0.1220/0.0632.
	# Cnda 0.0287/−0.0040, 0.0287/−0.0028, 0.0287/−0.0027, 0.0287/−0.0026, 0.0287/−0.0037.
	"jensen-das-ugly-stik-60": { Cnp = 0.213, Cnda = 0.038 },
	"stik-glow-61fx-2t": { Cnp = 0.179, Clr = 0.060, Cnda = 0.037 },
	"stik-glow-55ax-2t": { Cnp = 0.175, Clr = 0.065, Cnda = 0.037 },
	"stik-glow-fs64v-4t": { Cnp = 0.173, Clr = 0.068, Cnda = 0.036 },
	"stik-electric-6s": { Cnp = 0.205, Cnda = 0.038 },
	# Mega Stick and MGS-16 variants, oracle/local: Cnp −0.0444/−0.0683, low wing −0.0442/−0.0685, 5° forward sweep −0.0415/−0.0654,
	# 7.5° aft sweep −0.0487/−0.0735, extended wing −0.0386/−0.0589, biplane −0.0202/−0.0437. Cnda 0.0017…0.0027/−0.0027…−0.0041.
	"mega-stick": { Cnp = 0.028, Cnda = 0.007 },
	"mega-stick-low-wing": { Cnp = 0.028, Cnda = 0.007 },
	"mega-stick-forward-sweep": { Cnp = 0.028, Cnda = 0.007 },
	"mega-stick-aft-sweep": { Cnp = 0.029, Cnda = 0.007 },
	"mega-stick-glider": { Cnp = 0.024 },
	"mega-stick-biplane": { Cnp = 0.027, Cnda = 0.007 },
	# A-10: old wing rule (stability axes, induced drag of the ailerons counted twice). FWU-48 deletes this row when its data is
	# regenerated. Cnda 0.0103/−0.0021, CnRoll −0.0694/−0.0323.
	"a10-thunderbolt": { Cnda = 0.015, CnRoll = 0.043 },
	"gp-extra-300s-60": { CLq = 2.79 },
	# Cnp −0.0634/−0.1081, Cnda −0.0003/−0.0092, Clr 0.1040/0.1449; Turbo Lumber Cnp −0.0708/−0.1092, Cnda 0.0024/−0.0044.
	"guaro3d-twin-porter": { Cnp = 0.052, Cnda = 0.011, Clr = 0.047, CLq = 1.72 },
	"p51d-mustang-120": { CLq = 3.45 },
	"f4u-corsair-250": { CLq = 3.22 },
	"sebart-avanti-s-a200-p100rx": { CLq = 3.69 },
	"turbo-lumber-evolution": { Cnp = 0.044, Cnda = 0.008 },
	# Gliders (2026-12-30), oracle/local: trainer Cnr −0.0856/−0.0559, Cnp −0.0250/−0.0595; Minuet Cnr −0.0700/−0.0237,
	# Cnp −0.0250/−0.0869, CYp −0.0375/−0.0056. research/glider-soaring/soaring_aero.py types these yaw and side-force
	# terms by hand.
	"glider-trainer": { Cnr = 0.035, Cnp = 0.040 },
	"minuet-e": { Cnr = 0.054, Cnp = 0.072, CYp = 0.037 },
	"moonrunner-x99": { Cnr = 0.105, Cnp = 0.032, Clr = 0.046, CYp = 0.209, CYr = 0.08 },
}

var _failures := 0
var _count := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	print(("ok   " if ok else "FAIL ") + label + ("" if detail.is_empty() else "  " + detail))
	if not ok:
		_failures += 1


func _initialize() -> void:
	var visited := PackedStringArray()
	for entry in Fleet.entries():
		if String(entry.data).is_empty():
			continue
		var loaded: Dictionary = AD.load_file(entry.data)
		_check("%s: aircraft data loads" % entry.id, loaded.ok, str(loaded.get("errors", [])))
		if loaded.ok:
			visited.append(entry.id)
			_aircraft(entry.id, loaded.model)
	for id: String in EXCEPTIONS:
		_check("exception %s names a fleet airplane" % id, visited.has(id))
		for quantity: String in EXCEPTIONS[id]:
			_check("exception %s.%s names a checked quantity" % [id, quantity], QUANTITIES.has(quantity))
	print("%d checks, %d failed" % [_count, _failures])
	quit(1 if _failures > 0 else 0)


func _aircraft(id: String, model: Dictionary) -> void:
	var V: float = model.start_speed
	var t := Trim.solve(Fleet.trim_mode(model), V, model, G, model.controls.throw_rad)
	_check("%s: steady trim at %.0f m/s" % [id, V], t.ok, t.message)
	if not t.ok:
		return
	var o := _derivatives(model, V, t.alpha, t.elevator, "oracle", 1.0)
	var oh := _derivatives(model, V, t.alpha, t.elevator, "oracle", 0.5)
	var l := _derivatives(model, V, t.alpha, t.elevator, "local", 1.0)
	var lh := _derivatives(model, V, t.alpha, t.elevator, "local", 0.5)
	var cl_o := _state_cl(model, V, t.alpha, t.elevator, "oracle")
	var cl_l := _state_cl(model, V, t.alpha, t.elevator, "local")
	var cd0: float = model.aero.CD0
	var theory := { Clr = cl_o / 4.0, Cnp = -cl_o / 8.0, Cnr = -cd0 / 3.0 }
	print("%s at %.0f m/s, α %.2f°: CL %.3f/%.3f (oracle/local), CD0 %.4f" % [id, V, rad_to_deg(t.alpha), cl_o, cl_l, cd0])
	for key: String in QUANTITIES + PRINTED:
		var parts: Array = l[key].parts
		var row := "ROW %s %s oracle %.4f local %.4f ratio %.3f theory %s theory+fin %s | wing %.4f ht %.4f fin %.4f body %.4f" % [id, key, o[key].value, l[key].value,
			l[key].value / o[key].value if absf(o[key].value) > 1e-9 else NAN, "%.4f" % theory[key] if theory.has(key) else "-",
			"%.4f" % (theory[key] + parts[2]) if theory.has(key) else "-", parts[0], parts[1], parts[2], parts[3]]
		print(row)
	_check("%s: local contributors (wing, tail, fin, body) sum to the local law's derivatives" % id, l.closure < 1e-6, "residual " + str(l.closure))
	var excepted: Dictionary = EXCEPTIONS.get(id, {})
	for key: String in QUANTITIES:
		var oracle: float = o[key].value
		var local: float = l[key].value
		var error := absf(local - oracle)
		_check("%s: %s step-independent (oracle %.4f/%.4f, local %.4f/%.4f at the full/half step)" % [id, key, oracle, oh[key].value, local, lh[key].value],
			absf(oracle - oh[key].value) <= STEP_TOLERANCE * maxf(absf(oracle), STEP_FLOOR)
			and absf(local - lh[key].value) <= STEP_TOLERANCE * maxf(absf(local), STEP_FLOOR))
		var default_tolerance := maxf(float(BANDS[key]) * absf(oracle), float(FLOORS[key]))
		if excepted.has(key):
			var band: float = excepted[key]
			_check("%s: local %s %.4f within the exception band ±%.4f of the oracle's %.4f" % [id, key, local, band, oracle], error <= band)
			_check("%s: %s still outside the default band ±%.4f (remove the exception once fixed)" % [id, key, default_tolerance],
				error > default_tolerance, "local/oracle %.3f" % (local / oracle))
		else:
			_check("%s: local %s %.4f within ±%.4f (%.0f %%, floor %.3f) of the oracle's %.4f" % [id, key, local, default_tolerance,
				100.0 * float(BANDS[key]), float(FLOORS[key]), oracle], error <= default_tolerance)


## Level-attitude state at (V, α), β = 0, with one body rate set (axis 0 p, 1 q, 2 r; 3 is the ailerons and leaves the rates at zero).
func _state(V: float, alpha: float, axis: int, rate: float) -> PackedFloat64Array:
	var s := PackedFloat64Array([0, 0, -100, V * cos(alpha), 0, V * sin(alpha), 1, 0, 0, 0, 0, 0, 0])
	if axis >= 0 and axis < 3:
		s[10 + axis] = rate
	return s


func _neutral(de: float) -> Dictionary:
	return { elevator = de, aileron_right = 0.0, aileron_left = 0.0, rudder = 0.0 }


## Body loads about the CG [Fx, Fy, Fz, Mx, My, Mz] of one law, and for the local law its contributors:
## { total, wing, ht, fin, body } (PackedFloat64Array of 6 each; the oracle has only total).
func _loads(model: Dictionary, V: float, alpha: float, axis: int, rate: float, de: float, which: String) -> Dictionary:
	var s := _state(V, alpha, axis, rate)
	var air := Air.compute(s, PackedFloat64Array([0, 0, 0]), RHO)
	var d := _neutral(de)
	if axis == 3:
		d.aileron_right = rate
		d.aileron_left = -rate
	if which == "oracle":
		return { total = Aero._global_loads(s, air, d, model, RHO) }
	var rows: Array = []
	var total := Aero._local_loads(s, air, d, model, RHO)
	var no_body := Aero._local_loads(s, air, d, model, RHO, NAN, rows, PackedFloat64Array(), PackedFloat64Array(), false)
	var wing := PackedFloat64Array([0, 0, 0, 0, 0, 0])
	var lift_velocity := 0.0
	for row: Dictionary in rows:
		for axis_index in 3:
			wing[axis_index] += row.force_body_n[axis_index]
			wing[3 + axis_index] += row.moment_body_nm[axis_index]
		lift_velocity += float(row.lift_velocity_mps) / rows.size()
	var rates := PackedFloat64Array([0, 0, 0])
	if axis >= 0 and axis < 3:
		rates[axis] = rate
	var none := PackedFloat64Array([0, 0, 0])
	var fin := Aero.tail_surface_load(air.v_air, rates, d, model, "vertical", float(model.surfaces.vertical.area), none, none, RHO, 0.0)
	var ht := PackedFloat64Array([0, 0, 0, 0, 0, 0])
	if model.surfaces.has("horizontal"):
		ht = Aero.tail_surface_load(air.v_air, rates, d, model, "horizontal", float(model.surfaces.horizontal.area), none, none, RHO, lift_velocity)
	var body := PackedFloat64Array([0, 0, 0, 0, 0, 0])
	for k in 6:
		body[k] = total[k] - no_body[k]
	return { total = total, wing = wing, ht = ht, fin = fin, body = body }


## One load vector → the coefficient that the derivative `key` differentiates (before the division by the rate step).
func _coefficient(key: String, load: PackedFloat64Array, alpha: float, qbar: float, ref: Dictionary) -> float:
	match key:
		"Clp", "Clr", "Clda":
			return load[3] / (qbar * float(ref.S) * float(ref.b))
		"Cnp", "Cnr", "Cnda":
			return load[5] / (qbar * float(ref.S) * float(ref.b))
		"CYp", "CYr":
			return load[1] / (qbar * float(ref.S))
		"Cmq":
			return load[4] / (qbar * float(ref.S) * float(ref.c))
		_: # CLq
			return (load[0] * sin(alpha) - load[2] * cos(alpha)) / (qbar * float(ref.S))


## { key: { value, parts: [wing, ht, fin, body] } } plus `closure`, the largest relative residual between the local law and
## its contributors. `scale` multiplies the rate steps (1 full, 0.5 half).
func _derivatives(model: Dictionary, V: float, alpha: float, de: float, which: String, scale: float) -> Dictionary:
	var ref: Dictionary = model.reference
	var qbar := 0.5 * RHO * V * V
	var out := { closure = 0.0 }
	var specs := { Clp = [0, "p"], Cnp = [0, "p"], CYp = [0, "p"], Clr = [2, "r"], Cnr = [2, "r"], CYr = [2, "r"], Cmq = [1, "q"], CLq = [1, "q"],
		Clda = [3, "a"], Cnda = [3, "a"] }
	var loads := {}
	for key: String in specs:
		var axis: int = specs[key][0]
		if not loads.has(axis):
			var hat: float = float(STEP[specs[key][1]]) * scale
			var length: float = float(ref.c) if axis == 1 else float(ref.b)
			var rate := hat if axis == 3 else hat * 2.0 * V / length
			loads[axis] = { plus = _loads(model, V, alpha, axis, rate, de, which), minus = _loads(model, V, alpha, axis, -rate, de, which),
				hat = 2.0 * hat if axis == 3 else hat } # two ailerons: the derivative is per aileron
		var pair: Dictionary = loads[axis]
		var value := (_coefficient(key, pair.plus.total, alpha, qbar, ref) - _coefficient(key, pair.minus.total, alpha, qbar, ref)) / (2.0 * float(pair.hat))
		var parts := []
		if which == "local":
			var sum := 0.0
			for name: String in ["wing", "ht", "fin", "body"]:
				var part := (_coefficient(key, pair.plus[name], alpha, qbar, ref) - _coefficient(key, pair.minus[name], alpha, qbar, ref)) / (2.0 * float(pair.hat))
				parts.append(part)
				sum += part
			out.closure = maxf(out.closure, absf(sum - value) / maxf(absf(value), 0.01))
		out[key] = { value = value, parts = parts }
	out.CnRoll = { value = out.Cnp.value - out.Cnda.value * out.Clp.value / out.Clda.value, parts = [NAN, NAN, NAN, NAN] if which == "local" else [] }
	return out


## Wind-axis lift coefficient of one law at zero rates.
func _state_cl(model: Dictionary, V: float, alpha: float, de: float, which: String) -> float:
	var load: PackedFloat64Array = _loads(model, V, alpha, -1, 0.0, de, which).total
	return _coefficient("CLq", load, alpha, 0.5 * RHO * V * V, model.reference)
