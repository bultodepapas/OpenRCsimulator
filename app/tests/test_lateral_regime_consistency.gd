# FWU-03: the lateral-directional half of test_regime_consistency.gd. At each catalog airplane's start-speed level trim
# the attached empirical oracle (Aero._global_loads) and the local strip/tail/body law (Aero._local_loads) are evaluated
# separately, aerodynamic loads only (no propulsion or slipstream), aileron and rudder neutral, zero rates:
#   CYβ, Clβ, Cnβ by central differences in sideslip (±0.25°) about the CG; force by q·S, moments by q·S·b, body axes
#   (the axes in which the flight blend interpolates the two loads).
#   Steady roll helix: full right aileron throw (differential and elevon mix as the radio maps it), trim elevator, β = 0,
#   r = 0; p solved by bisection so that each law's own rolling moment is zero; p̂ = p·b/(2V). Clp is printed, not checked.
# Bands are relative to the oracle with an absolute floor for derivatives near zero. Every out-of-band value today is a
# named exception below with its cause and the plan step that closes it: docs/plans/fixed-wing-physics-unification.md.
# A value worse than its exception band fails; an excepted value back inside the default band fails too (stale exception).
#
# Body axes: the oracle's side force includes the drag that turns with the wind (−CD·β); the flat strips see no spanwise
# flow, so the local wing drag stays in the symmetry plane. Hence the body CYβ ratio is (fin + body)/(CYb − CD) and sits at
# 0.92–0.97 on airframes whose fin + body keys equal CYb (0.92 on the Turbo Lumber, whose slow start speed gives
# CD/|CYb| 0.18), and below the data-level ratio where they do not (Stik family
# 0.47 against 0.51). The crossflow term −A·√(v²+w²)·v adds a slope −2A·sin α/S at the trim α: 0.99 on the P-51, whose
# crossflow area is the fleet's largest. The oracle's moments about the CG include its side force carried from the reference point, so a
# missing local side force also moves Clβ (reference point above the CG) and Cnβ (ahead of it).
# Run: godot --headless --path . --script res://tests/test_lateral_regime_consistency.gd
extends SceneTree

const AD := preload("res://physics/aircraft_data.gd")
const Air := preload("res://physics/air_data.gd")
const Aero := preload("res://physics/aero.gd")
const Trim := preload("res://physics/trim.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Surfaces := preload("res://physics/control_surfaces.gd")

const RHO := 1.225
const G := 9.80665
const BETA_STEP_DEG := 0.25
const ROLL_BRACKET_PHAT := 0.8 # upper end of the roll-rate bisection, p·b/(2V); the Impulso XL reaches 0.6 at full 3D throw
const ROLL_ITERATIONS := 60
const QUANTITIES := ["CYb", "Clb", "Cnb", "roll"]
## Default relative bands on the oracle's value.
const BANDS := { CYb = 0.10, Clb = 0.10, Cnb = 0.10, roll = 0.15 }
## Absolute floors (per rad). At 10° of sideslip 0.002 is a moment coefficient of 0.00035: under 0.6° of rudder on the
## weakest rudder in the fleet (Turbo Lumber, Cnδr −0.035) and 0.5° of aileron on the weakest roll control (MoonRunner,
## per-elevon Clδa 0.071). 0.01 for side force is 0.0017·q·S at 10°, about 0.4 % of the weight at CL 0.4.
const FLOORS := { CYb = 0.01, Clb = 0.002, Cnb = 0.002, roll = 0.0 }
## Documented exceptions (aircraft id → { quantity: relative band }), measured 2026-12-16 with a 0.02–0.03 margin.
## Side force (FWU-37 with FWU-25): the Stik family adopted the body side force on 2026-12-17 (61FX witness, then the
## basic Stik, its glow variants and the electric Stik's aero: docs/research/fixed-wing-unification/FWU-stik-family-promotion.md).
## With the side force present the family sits at CYβ 0.93, Clβ 0.97–0.98 and Cnβ 1.02–1.04 (the electric Stik's former
## Cnβ step, 1.12, came from the same missing force ahead of its CG), so no Stik needs an exception.
## Dihedral (FWU-30; audit F4): the Turbo Lumber, the P-51 and the jet adopted FWU-30 and FWU-37 on 2026-12-16; the jet
## also authors its crossflow at the side-area centroid (FWU-25), 0.20 m ahead of its CG, which leaves its Cnβ at 0.99.
## P-51 Cnβ (FWU-25, 2026-12-16): its crossflow acts at the side-area centroid 0.33 m aft of the CG. At the 4.1° trim α the
## crossflow's slope −½ρ·A·|w|·V, which the linear oracle lacks, then yaws the nose into the wind: local/oracle 1.108.
## F4U Cnβ (FWU-25, 2026-12-17): the same cause with the centroid 0.40 m aft of and 0.10 m above the CG, at the 3.5° trim
## α: local/oracle 1.117 (Clβ 1.009): docs/research/fixed-wing-unification/FWU-f4u-landing.md.
## F4U roll (FWU-38 step 1, 2026-12-17): the wing Clp is the κ-Weissinger value on the measured chord plus stabiliser and strip drag (−0.552 → −0.394) and the
## aileron effectiveness follows the antisymmetric map: helix 0.078/0.103 (1.32) → 0.109/0.115 (1.05); exception removed.
## F4U-22 (2026-12-24): aileron power and gull dihedral take the antisymmetric lattice factor, body side force and yaw follow full-size sideslips:
## helix 0.074/0.078 (1.05), Clβ 1.02, Cnβ 1.11 (exception kept): docs/research/f4u-corsair/F4U-22/README.md.
## Turbo Lumber (FWU-39 and FWU-25, 2026-12-16): the oracle Clβ about the CG is 10 % weaker once the fin's roll arm is
## taken from the ARP, and the local law follows through its residual. Its crossflow acts 0.165 m aft of and 0.014 m below
## the CG instead of 0.098 m above it, so at the 4.3° trim α the slope puts Cnβ at 1.06 and Clβ at 0.95, inside the bands.
## Turbo Lumber roll (FWU-38 step 1, 2026-12-17): the generator's wing Clp is now the κ-Weissinger value plus stabiliser and strip drag
## (−0.722 → −0.510) and its aileron effectiveness follows the antisymmetric map: helix 0.222/0.287 (1.29) → 0.315/0.325 (1.03); exception removed.
## Extra 300S roll (FWU-38 step 1, 2026-12-17): the generator's wing Clp is now the κ-Weissinger value plus stabiliser and strip drag
## (−0.598 → −0.419) and its aileron effectiveness follows the antisymmetric map: helix 0.175/0.228 (1.31) → 0.250/0.257 (1.03); exception removed.
## P-51D roll (FWU-38 step 1, 2026-12-17): the generator's wing Clp is now the κ-Weissinger value (5° dihedral) plus stabiliser and strip drag
## (−0.561 → −0.416) and its aileron effectiveness follows the antisymmetric map: helix 0.111/0.139 (1.25) → 0.150/0.154 (1.03); roll exception removed, Cnβ kept.
## Jet roll (FWU-38 step 1, 2026-12-17): the generator's wing Clp is now the κ-Weissinger value on one taper (0.461) plus the tapered stabiliser and strip drag
## (−0.607 → −0.444) and its aileron effectiveness follows the antisymmetric map: helix 0.227/0.282 (1.24) → 0.310/0.318 (1.03); exception removed.
## Extra 300 EP roll (FWU-38 step 1 with FWU-39, 2026-12-17): κ-Weissinger wing and stabiliser, strip drag and fin (−0.580 → −0.428) and the
## antisymmetric-map aileron effectiveness: helix 0.354/0.440 (1.24) → 0.480/0.497 (1.04); exception removed.
## Big Gasser roll (same steps, 2026-12-17): the EP's wing and stabiliser terms by similarity, its own strip drag and fin (−0.580 → −0.428):
## helix 0.354/0.440 (1.24) → 0.480/0.497 (1.04); exception removed.
## Twin Porter roll (same steps, 2026-12-17): κ-Weissinger wing and stabiliser (taper 0.6 assumed), strip drag and fin (−0.732 → −0.527):
## helix 0.183/0.230 (1.26) → 0.253/0.257 (1.02); exception removed.
## Roll helix (FWU-40 is the nearest step; no step owns Clp yet): the local strips' roll damping is 76–81 % of the
## oracle's Clp on every conventional airplane except the Stiks (1.07), while full-throw aileron power at p = 0 matches
## the oracle on EXG, P51, F4U and TL. The full-span aileron of audit F8 is therefore not the main cause here.
## MoonRunner roll (FWU-38 step 1, 2026-12-17): the oracle Clp is the κ-Weissinger wing term plus winglet and strip drag (−0.2124 → −0.4208), no longer the
## flight-identified value; Clδa stays as authored: helix 0.165/0.090 (0.55) → 0.083/0.090 (1.08); roll exception removed: docs/research/fixed-wing-unification/FWU-38-step1-moonrunner.md.
## FWU-48 (2026-12-30): the ailerons' adverse yaw is smaller, so matching the real rudder per sideslip needs less Cnβ on the P-51 and
## the F4U. The gap between the laws stays the same (P-51 0.0051, F4U 0.0048) but is a larger share: local/oracle 1.131 and 1.122. P-51 band 13 → 14 %.
## X8-13 (2026-12-24): Clδa 0.0865 → 0.1426 from the roll helix in NTNU's raw flight logs and the elevon span from the wing's 3-D scan: 0.138/0.117 (0.85), just inside
## the band; the strips under-predict the measured roll power: docs/research/skywalker-x8/X8-13/README.md.
## MoonRunner CYβ (not in the audit): its fin + body keys equal CYb, but CD/|CYb| is, with the Turbo Lumber's, the fleet's largest (0.18), so the
## wing drag missing from the local side force (see above) puts it 14 % low. FWU-40 tests this offline.
## Mega Stick glider and biplane CYβ (MGS-16, 2026-12-18), oracle/local −0.2793/−0.2393 and −0.2030/−0.1773 (13–14 % low):
## the same missing −CD·β wing drag; the glider's long wing and the biplane's two wings carry the largest CD/|CYb| of the
## Mega Stick variants. FWU-40 tests both alongside the MoonRunner.
const EXCEPTIONS := {
	"mega-stick-glider": { CYb = 0.15 },
	"mega-stick-biplane": { CYb = 0.15 },
	"p51d-mustang-120": { Cnb = 0.14 },
	"f4u-corsair-250": { Cnb = 0.14 },
	"moonrunner-x99": { CYb = 0.16 },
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
	for entry in Catalog.airplane_flyable_entries():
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
	var t := Trim.solve("level", V, model, G, model.controls.throw_rad)
	_check("%s: level trim at %.0f m/s" % [id, V], t.ok, t.message)
	if not t.ok:
		return
	var o := _derivatives(model, V, t.alpha, t.elevator, "oracle")
	var l := _derivatives(model, V, t.alpha, t.elevator, "local")
	o.roll = _roll_helix(model, V, t.alpha, t.elevator, "oracle")
	l.roll = _roll_helix(model, V, t.alpha, t.elevator, "local")
	print("%-28s CYβ %.3f/%.3f %.2f | Clβ %.4f/%.4f %.2f | Cnβ %.4f/%.4f %.2f | p̂ %.3f/%.3f %.2f (Clp %.3f/%.3f)" % [id,
		o.CYb, l.CYb, l.CYb / o.CYb, o.Clb, l.Clb, l.Clb / o.Clb, o.Cnb, l.Cnb, l.Cnb / o.Cnb,
		o.roll, l.roll, l.roll / o.roll, o.Clp, l.Clp])
	_check("%s: roll helix bracketed for both laws" % id, is_finite(o.roll) and is_finite(l.roll))
	if not (is_finite(o.roll) and is_finite(l.roll)):
		return
	var excepted: Dictionary = EXCEPTIONS.get(id, {})
	for quantity: String in QUANTITIES:
		var oracle: float = o[quantity]
		var local: float = l[quantity]
		var error := absf(local - oracle)
		var default_tolerance := maxf(float(BANDS[quantity]) * absf(oracle), float(FLOORS[quantity]))
		if excepted.has(quantity):
			var band: float = excepted[quantity]
			_check("%s: local %s %.4f within its %.0f %% exception band of the oracle's %.4f" % [id, quantity, local, 100.0 * band, oracle],
				error <= maxf(band * absf(oracle), float(FLOORS[quantity])))
			_check("%s: %s still outside the %.0f %% default band (remove the exception once fixed)" % [id, quantity, 100.0 * float(BANDS[quantity])],
				error > default_tolerance, "local/oracle %.3f" % (local / oracle))
		else:
			_check("%s: local %s %.4f within %.0f %% of the oracle's %.4f" % [id, quantity, local, 100.0 * float(BANDS[quantity]), oracle],
				error <= default_tolerance)


func _state(V: float, alpha: float, beta: float, p: float) -> PackedFloat64Array:
	return PackedFloat64Array([0, 0, -100, V * cos(alpha) * cos(beta), V * sin(beta), V * sin(alpha) * cos(beta), 1, 0, 0, 0, p, 0, 0])


func _loads(model: Dictionary, V: float, alpha: float, beta: float, p: float, d: Dictionary, which: String) -> PackedFloat64Array:
	var s := _state(V, alpha, beta, p)
	var air := Air.compute(s, PackedFloat64Array([0, 0, 0]), RHO)
	if which == "oracle":
		return Aero._global_loads(s, air, d, model, RHO)
	return Aero._local_loads(s, air, d, model, RHO)


## Sideslip derivatives and roll damping about the CG at (V, α, δe), aileron and rudder neutral.
func _derivatives(model: Dictionary, V: float, alpha: float, de: float, which: String) -> Dictionary:
	var S: float = model.reference.S
	var b: float = model.reference.b
	var qbar := 0.5 * RHO * V * V
	var h := deg_to_rad(BETA_STEP_DEG)
	var hp := 0.02 # p̂ step
	var d := { elevator = de, aileron_right = 0.0, aileron_left = 0.0, rudder = 0.0 }
	var bp := _loads(model, V, alpha, h, 0.0, d, which)
	var bm := _loads(model, V, alpha, -h, 0.0, d, which)
	var pp := _loads(model, V, alpha, 0.0, hp * 2.0 * V / b, d, which)
	var pm := _loads(model, V, alpha, 0.0, -hp * 2.0 * V / b, d, which)
	return {
		CYb = (bp[1] - bm[1]) / (2.0 * h) / (qbar * S),
		Clb = (bp[3] - bm[3]) / (2.0 * h) / (qbar * S * b),
		Cnb = (bp[5] - bm[5]) / (2.0 * h) / (qbar * S * b),
		Clp = (pp[3] - pm[3]) / (2.0 * hp) / (qbar * S * b),
	}


## Steady roll rate p̂ at full right aileron where this law's rolling moment vanishes; NAN when not bracketed.
func _roll_helix(model: Dictionary, V: float, alpha: float, de: float, which: String) -> float:
	var b: float = model.reference.b
	var d := Surfaces.deflections_from_surfaces(
		Surfaces.surface_deflections_deg({ roll = 1.0, pitch = 0.0, yaw = 0.0 }, model.controls.throw_deg))
	d.elevator = de
	d.rudder = 0.0
	var lo := 0.0
	var hi := ROLL_BRACKET_PHAT * 2.0 * V / b
	if not (_loads(model, V, alpha, 0.0, lo, d, which)[3] > 0.0 and _loads(model, V, alpha, 0.0, hi, d, which)[3] < 0.0):
		return NAN
	for i in ROLL_ITERATIONS:
		var mid := 0.5 * (lo + hi)
		if _loads(model, V, alpha, 0.0, mid, d, which)[3] > 0.0:
			lo = mid
		else:
			hi = mid
	return 0.5 * (lo + hi) * b / (2.0 * V)
