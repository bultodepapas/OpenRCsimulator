# FWU-22/23 hover hub force and blown wing beyond the Big Gasser (2026-12-17)

Steps FWU-22 and FWU-23 of the [fleet plan](../../plans/fixed-wing-physics-unification.md): kind A (admission), C++ first,
then kind D on the Extra 300S. Linux x86-64; implementation evidence, not physical validation.

## The laws as implemented

| Law | GDScript | C++ | Equation |
| --- | --- | --- | --- |
| `propeller.hub_h_force.v1` | `propulsion.gd` 649–666, 741–742 | `nk_prop.hpp` 135–142, 164–165, 209 | Near hover the normal-force scale per m/s becomes `−K = −½ρA(ΩR)k₄` (Gill and D'Andrea), blended back to the table by `t²(3−2t)`, `t² = (V²+8U²)/(0.3ΩR)²`. Uses only n, D, ρ, the crossflow and the normal-force table. Selects hub inflow (`propulsion.gd` 612, `nk_prop.hpp` 82) |
| `propeller.slipstream.hover_wing.v1` | `slipstream.gd` 287–392 | `nk_wake.hpp` 490–590 | Static jet √2·w over the inboard strips, occupancy `smoothstep(clamp(1.5 − r²/R²))`, swirl Γ/r, faded by `speed/1.5w` and reverse `0.35w` |

The hub law needs a rotor speed and the normal-force table; every route that has shaft dynamics computes its propeller
loads through the same `_tilted_loads`/`prop_loads_from_thrust_torque` (glow: `glow/flight.gd` 672, `nk_glow_stage.hpp`
151; electric and gas: `dynamics.gd` 120–127, `nk_stage.hpp` 359–365). Neither backend needed a law change for FWU-22.

**FWU-23 is a generalisation (kind L inside the admission), not a guard removal.** The BG-05c wing law put the jet
centreline on the hub's body-x line and the jet velocity along body x. A tilted shaft moves the centreline at the hinge
plane by `run·a` (run = hinge x − hub x over a₀; 10 mm for the Extra's 2° right thrust), tilts the jet velocity by the
thrust angles and turns the swirl about a. Removing the guard alone would have put an axial jet on a tilted shaft,
inconsistent with the tail law, which already follows the shaft (`slipstream.gd` 143–152). The new branch measures
occupancy by the distance perpendicular to a (`|ρ|² = dy²+dz²−(a₁dy+a₂dz)²`, a quadratic in dy for the reach),
adds `√2w·a` and the swirl `Γ(a×ρ)/max(r²,core²)`; the fade and the drift keep their body-axis definitions (second
order in the tilt). An exactly axial shaft takes the old branch, so `[1, 0, 0]` keeps the BG-05c bytes.

## Refusals found and verdicts

| Refusal (before) | Where | Verdict |
| --- | --- | --- |
| Hub force requires `engine.shaft` (glow installation and electric refused) | `aircraft_data.gd` 1527, 1661; `aircraft_contract.gd` 299; schema | **Lifted** (caution): the law needs only n, D, ρ and the table; glow and electric already sample the hub and evaluate the same load function |
| Hub force requires `normal_force` (and so thrust angles) | same | **Kept**, structural: the law modifies that table's scale near hover |
| Hub force on the prescribed-RPM lag route (basic Stik) | loader (shaft dynamics), now also `nk_kernel.cpp` 873–876 | **Kept**, scope: the plan admits rotors with shaft dynamics; no adopter (the Stik keeps its route by decision) |
| Hub force with the transported wake | contract 304; now also `nk_kernel.cpp` 877 | **Kept**, consistency: the transported wash target samples the datum, the hub law the hub; aligning them changes a continuous state's derivative (stop condition) |
| Wing stations require an exactly axial shaft | `aircraft_data.gd` 567, `nk_wake_binding.hpp` 146 | **Lifted** with the generalisation above |
| Wing stations require `kind == glow_prop` (electric refused) | `aircraft_data.gd` 566, 1684 | **Lifted** (caution): the law needs thrust, torque, diameter and the hub |
| Wing stations behind a pusher hub (hub x ≥ ARP x) | both | **Kept**, physics: the jet does not cross the wing |
| Wing stations without the segmented sidewash wake; with strip incidence, tailless or flaps | both | **Kept**: the law is written on the segmented wake and an untwisted conventional strip set; flaps in the jet are FWU-42. The loader's flap test never fired for v2 files (the v1 input drops `flaps`); now refused in the v2 branch (`aircraft_data.gd` 264–266). No file was affected: every flapped airplane also has strip incidence |
| Turbine: no propeller laws | registry | Physics |

## Independent answers

- **Hub force** ([`hub_force_check.py`](../../../research/fixed-wing-unification/fwu22_23/hub_force_check.py), no OpenRC code).
  Gill and D'Andrea's `K = ½ρA(ΩR)k₄` reproduces the Big Gasser's **0.5067 N·s/m** (record: 0.507). A rigid two-blade
  element sum with uniform momentum inflow gives the same sign (the force opposes the motion) and **0.152–0.168 N·s/m**
  for the Gasser, 0.033–0.043 for the Extra's surrogate at 9,000–11,000 rpm: the fitted measurements are 3–4 times the
  rigid uniform-inflow estimate (inflow skew and blade flexibility are absent from it). The law uses the measured fit.
- **Wing jet** ([`wing_tube_check.py`](../../../research/fixed-wing-unification/fwu22_23/wing_tube_check.py)): a tube
  about the shaft line, distance by cross product, composite Gauss with 4,000 panels per part, static jet, three cases
  (axial with ±0.3 rad ailerons; the Extra's 0.5°/2°; −3°/−4° with swirl 0.8 m²/s).
- **Tests** ([`test_hover_admission.gd`](../../../app/tests/test_hover_admission.gd), 23 checks): the law with 256
  subdivisions matches the three cases within 9e-11, 1e-11 and 3.8e-7 (relative to 0.61, 0.47 and 5.98 N); the tilted
  branch is continuous with the axial one (first order in the tilt); the Gill slope on a glow installation and an
  electric motor, with the force along the disc-plane crossflow and dissipative; the stage force through
  `Dynamics.evaluate`; admissions (Extra glow with both keys, EP electric tilted with both, Big Gasser right thrust)
  and the kept refusals above.

## Byte identity (old loader, contract and slipstream against the new)

A scratch harness loaded HEAD's `aircraft_data.gd`, `aircraft_contract.gd` and `slipstream.gd` beside the edited ones:
all 26 loadable files under `app/data/aircraft`, 589 model keys, and `Slipstream.stage_loads` on 17 wake models (600
random states each, 4,000 for the Big Gasser with a third nose-up hover attitudes, 1 and 4 subdivisions): **14,271
comparisons, 0 differences**. The Big Gasser's wing increment was active in 3,031 of its 4,000 states.

## Gates (admission build, 22:52–23:09 UTC)

`build.py --jobs 4`, `--mutant`, every `VERIFICATIONS` gate in sequence with its `ORACLE_ARGUMENTS`, then the
component oracle. **All 20 gates identical; component 657,048 of 657,048; mutant failed as required (120,544 of
140,729).** Binary `6f694a8e…`, sources `f3e6256e…`, head `fafb04020`; installed with `--install-app`.

| Gate | Compared | Change | New coverage |
| --- | ---: | --- | --- |
| electric_propeller_terms | 118,637 | 101,665 → | `extra-ep-hover` (stock EP, 0.5°/2° axis, k₄ 0.021) and `extra-ep-wing` (same axis, wing stations): grid 720 each, loads differ from the EP control at 290 and 180 points (60 and 120 at zero speed); 5 weathers × 200 states (185–192 finite); turbulent tape and rotor stop/restart, 64 ticks |
| glow_stage | 85,648 | 79,988 → | `gp-extra-300s-60-hover-wing` (both keys, own angles) against a key-free control, calm and hot-high, 500 states each: 463/467 finite, loads differ in 330/325 |
| wake | 27,245 | 21,245 → | `extra-300s-wing-tilted`, `big-gasser-right-thrust` (0°/2.5°), `extra-ep-wing-tilted` (1°/2.5°), 1,000 states each; wing increment active in 296, 125 and 474 (stock Big Gasser 136); kept refusals on both backends: hub behind the ARP, no segmented sidewash |
| stage_oracle | 140,729 | = | D6 refusal `prop_hover_without_shaft_dynamics` (Stik): native `hover H-force requires a rotor with shaft dynamics`; reference loader refuses the same file |
| prescribed_stage | 49,680 | 49,678 → | `hover_transport` on both transported shaft modes: native `hover H-force requires the quasi-static wake`; contract `transported slipstream does not support local shaft inflow` |
| Others | unchanged counts | | stage_oracle, trajectory 21,878, propeller 83,861, electric 43,659, electric_stage 100,638, liquid 21,414, liquid_stage 85,613, glow 49,713, helicopter 50,443, helicopter_stage 61,589, weather 21,809, weather_stage 59,612, wake_spatial 20,792, gear 39,611, legacy_ground 14,913 |

`build.py` validators changed only for the new specimens: the wake gate's case set gains the three specimens and
requires their (and the stock Gasser's) wing increment and the two refusals; the electric terms gate requires one hub
and one wing specimen; the glow stage gate requires the two specimen cases with active keys and their comparison
counts; the prescribed gate expects `hover_transport` on the two transported modes. `test_verification_families.py`
fixtures follow (7 tests OK); `test_verification.py` 37 OK. The Mega Stick stays in the propeller set unchanged.

**Admission tests (installed library, one process at a time, `ok: true` unless noted):** `test_hover_admission` 23,
`test_electric_propeller_laws` 59, `test_electric_data` 60 (both now admit the two keys and keep the narrower
refusals), `test_propeller_wake` 23, `test_slipstream_scalar` 120,001 comparisons, `test_propulsion_scalar` 49,243,
`test_spatial_aero_continuation` 91, `test_big_gasser` 605, `test_tail_rate_moments` 0 failed,
`test_spatial_powered_stage` 437 with the 2 known Big Gasser failures (`no-key propulsion fallback`, `no-field
Dynamics`; reported failing before this work, not rerun on the old tree); first six `test_native*` scripts pass (the
rest run on the final tree, same binary). Python: `test_schema_v2.py` 190 cases 0 failures (the two electric refusal
cases became two admissions and two narrower refusals), `test_models`, `test_modules`, `test_migrate`,
`test_conformance`, `test_customization`, `test_physical_identity_sources`, `research/aircraft-data/schema/test_contract.py`
5, `build_schema.py --check`, `fleet_ledger.py --check` clean. A Good Enemy review found the signs, the operation
order of both backends and the axial identity sound; it noted that the drift time follows the shaft (`run/(u+w)`), not
body x as one comment said (second order; the comment is corrected with the adoption).

## Extra 300S adoption (kind D)

**Derivation** (`research/extra-300/ex05/derive_physics.py`, Big Gasser method, this airplane's data):
`hover_h_force` k₄ 0.021, the Gill and D'Andrea APC Electric 12×6 row (P/D 0.5, the 12×6 Sport's pitch ratio and size;
the Gasser took its nearest row, GRC 10×4); `wing_stations` [0.075819, 0.262, 0.8042, 0.288622] m: fuselage side at
the root quarter chord, aileron inner and outer ends, inboard hinge x aft of the root LE. Nothing else changes.

**Prediction (written 2026-12-17 before any run).** Static full throttle near 11,100 rpm gives about 37.7 N on the
installation's surrogate (`calibration_report.py`), against 37.5 N weight full: the Extra barely hangs. K ≈ 0.165 N·s/m
at 11,000 rpm (Gasser 0.507 on 13 kg: similar per kilogram). Jet induced w ≈ 14.5 m/s, reach √1.5·R = 0.187 m.
1. **Aileron authority in a hover: none from the wing law.** The jet reaches 0.187 m from its centre; the ailerons
   start at 0.262 m. The wing increment acts on the fixed inboard wing only, so a torque roll cannot be arrested by
   aileron at zero airspeed (the Gasser's full-span film can).
2. **Torque roll slower.** The swirl over the fixed inboard wing opposes the reaction torque (about 0.8 N·m): predicted
   neutral-aileron roll moment at rest 40–70 % smaller than tail-only (Gasser: 60 %), so the free torque-roll rate falls
   by a similar fraction.
3. **Hub force.** Hover drift after a disturbance and in a 1–2 m/s crosswind 3–10 % smaller; pitch and yaw rate damping
   about the CG −K·x² ≈ −0.022 N·m per rad/s. In a 45° harrier at 6–9 m/s about 0.5 N more normal force at the hub,
   ahead of the CG: slightly less up elevator, or a slow nose-up drift at fixed controls.
4. **Ordinary flight above about 1.3 Vs (14.3 m/s): no change from the wing** (speed > 1.5 w at any power: the law is
   exactly zero); the hub force is the table alone wherever `V²+8U² ≥ (0.3ΩR)²`, at 14.3 m/s below about 9,000 rpm and
   at any rpm above about 17.6 m/s; full power just above 1.3 Vs keeps at most about 10 % hover weight of a force of
   K × crossflow (≤ 0.2 N). Card tests at the 22 m/s start speed: unchanged within noise; power-on stall, takeoff and
   low-speed segments may move slightly.

(measurement below)
