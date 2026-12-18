# FWU-22/23 hover hub force and blown wing beyond the Big Gasser (2026-12-17)

Steps FWU-22 and FWU-23 of the [fleet plan](../../plans/fixed-wing-physics-unification.md): kind A (admission), C++ first,
then kind D on the Extra 300S. Linux x86-64; implementation evidence, not physical validation.

## The laws as implemented

| Law | GDScript | C++ | Equation |
| --- | --- | --- | --- |
| `propeller.hub_h_force.v1` | `propulsion.gd` 649–666, 741–742 | `nk_prop.hpp` 135–142, 164–165, 209 | Near hover the normal-force scale per m/s becomes `−K = −½ρA(ΩR)k₄` (Gill and D'Andrea), returned to the table by `t²(3−2t)`, `t² = (V²+8U²)/(0.3ΩR)²`; needs only n, D, ρ, the crossflow and the table; samples the hub (`propulsion.gd` 612, `nk_prop.hpp` 82) |
| `propeller.slipstream.hover_wing.v1` | `slipstream.gd` 287–392 | `nk_wake.hpp` 490–590 | Static jet √2·w over the inboard strips, occupancy `smoothstep(clamp(1.5 − r²/R²))`, swirl Γ/r, faded by `speed/1.5w` and reverse `0.35w` |

FWU-22 needed no law change: every shaft-dynamics route uses the same load function (`glow/flight.gd` 672,
`nk_glow_stage.hpp` 151, `dynamics.gd` 120–127, `nk_stage.hpp` 359–365).

**FWU-23 is a generalisation (kind L inside the admission), not a guard removal.** BG-05c put the jet centreline on
the hub's body-x line and the jet along body x; removing the guard alone would have put an axial jet on a tilted shaft,
unlike the tail law, which follows the shaft (`slipstream.gd` 143–152). The new branch moves the centreline at the hinge
plane by `run·a` (run = (hinge x − hub x)/a₀; 10 mm for the Extra's 2° right thrust), measures occupancy by the distance
perpendicular to a (`|ρ|² = dy²+dz²−(a₁dy+a₂dz)²`, a quadratic in dy for the reach), adds `√2w·a` and the swirl
`Γ(a×ρ)/max(r²,core²)`. The fade and drift direction keep body axes, the drift time runs along the shaft, the strips
ignore spanwise flow (second order). An exactly axial shaft takes the old branch: `[1, 0, 0]` keeps the BG-05c bytes.

## Refusals found and verdicts

| Refusal (before) | Where | Verdict |
| --- | --- | --- |
| Hub force requires `engine.shaft` (glow installation, electric refused) | `aircraft_data.gd` 1527, 1661; `aircraft_contract.gd` 299; schema | **Lifted** (caution): glow and electric already sample the hub and use the same load function |
| Hub force requires `normal_force` (so thrust angles) | same | **Kept**, structural: the law rescales that table |
| Hub force on the prescribed-RPM lag route (basic Stik) | loader; now also `nk_kernel.cpp` 873–876 | **Kept**, scope: rotors with shaft dynamics only; no adopter (the Stik keeps its route by decision) |
| Hub force with the transported wake | contract 304; now also `nk_kernel.cpp` 877 | **Kept**, consistency: the transported wash target samples the datum; aligning it changes a continuous state's derivative (stop condition) |
| Wing stations require an exactly axial shaft | `aircraft_data.gd` 567, `nk_wake_binding.hpp` 146 | **Lifted** with the generalisation |
| Wing stations require `kind == glow_prop` | `aircraft_data.gd` 566, 1684 | **Lifted** (caution): the law needs thrust, torque, diameter and the hub |
| Wing stations behind a pusher hub (hub x ≥ ARP x) | both | **Kept**, physics: the jet does not cross the wing |
| No segmented sidewash wake; strip incidence; tailless; flaps | both | **Kept**: the law is written on the segmented wake and an untwisted conventional strip set; flaps in the jet are FWU-42. The loader's flap test could not fire on v2 files (the v1 input drops `flaps`): now refused in the v2 branch (`aircraft_data.gd` 264–266); no file affected |
| Turbine: no propeller laws | registry | Physics |

## Independent answers

- **Hub force** ([`hub_force_check.py`](../../../research/fixed-wing-unification/fwu22_23/hub_force_check.py), no OpenRC
  code): `K = ½ρA(ΩR)k₄` reproduces the Big Gasser's **0.5067 N·s/m** (record 0.507). A rigid two-blade element sum
  with uniform momentum inflow gives the same sign (the force opposes the motion) and 0.152–0.168 N·s/m for the Gasser,
  0.033–0.043 for the Extra at 9,000–11,000 rpm: the fitted measurements are 3–4 times that estimate (no inflow skew or
  blade flexibility in it). The law uses the measured fit.
- **Wing jet** ([`wing_tube_check.py`](../../../research/fixed-wing-unification/fwu22_23/wing_tube_check.py)): a tube
  about the shaft line, distance by cross product, 4,000-panel Gauss per part; axial with ±0.3 rad ailerons, the
  Extra's 0.5°/2°, and −3°/−4° with swirl 0.8 m²/s.
- [`test_hover_admission.gd`](../../../app/tests/test_hover_admission.gd) (23 checks): the law matches the three cases
  within 9e-11, 1e-11 and 3.8e-7 N (loads 0.61, 0.47, 5.98 N); the tilted branch is continuous with the axial one; the
  Gill slope along the disc-plane crossflow, dissipative, on a glow installation and an electric motor, also through
  `Dynamics.evaluate`; admissions (Extra glow, EP electric tilted, Big Gasser right thrust) and the kept refusals.

**Byte identity.** HEAD's `aircraft_data.gd`, `aircraft_contract.gd` and `slipstream.gd` against the edited ones: 26
files (589 model keys) and `Slipstream.stage_loads` on 17 wake models (600 random states each, 4,000 for the Big Gasser,
a third nose-up): **14,271 comparisons, 0 differences**; the Gasser's wing increment active in 3,031 states.

## Gates (admission build 2026-12-17, 22:52–23:09 UTC; installed)

`build.py --jobs 4`, `--mutant`, every gate with its `ORACLE_ARGUMENTS`, the component oracle: **all 20 gates identical
(the rest at unchanged counts), component 657,048, mutant 120,544 of 140,729.** Binary `6f694a8e…`, sources `f3e6256e…`.

| Gate | Compared | New coverage |
| --- | ---: | --- |
| electric_propeller_terms | 101,665 → 118,637 | `extra-ep-hover` (stock EP, 0.5°/2°, k₄ 0.021) and `extra-ep-wing` (wing stations): 720-point grid each, loads differ from the control at 290 / 180 points (60 / 120 at rest); 5 weathers × 200 states; tape and rotor stop/restart |
| glow_stage | 79,988 → 85,648 | Extra with both keys against a key-free control, calm and hot-high, 500 states each; loads differ in 330 / 325 |
| wake | 21,245 → 27,245 | Extra tilted, Big Gasser 0°/2.5°, EP 1°/2.5°, 1,000 states each; wing increment active in 296, 125, 474 (stock Gasser 136); kept refusals on both backends: hub behind the ARP, no sidewash |
| stage_oracle | 140,729 | `prop_hover_without_shaft_dynamics`: native `hover H-force requires a rotor with shaft dynamics`; the loader refuses the file |
| prescribed_stage | 49,678 → 49,680 | `hover_transport` on both transported modes: native `hover H-force requires the quasi-static wake`; contract `transported slipstream does not support local shaft inflow` |

`build.py` validators changed only for these specimens (`test_verification_families.py` 7 OK, `test_verification.py`
37 OK; Mega Stick untouched). Admission tests: `test_electric_propeller_laws` 59, `test_electric_data` 60,
`test_propeller_wake` 23, `test_propulsion_scalar` 49,243, `test_spatial_aero_continuation` 91, `test_schema_v2.py` 190
cases (electric refusals became admissions and narrower refusals). A Good Enemy review found signs, operation order
and the axial identity sound.

## Extra 300S adoption (kind D)

**Derivation** (`research/extra-300/ex05/derive_physics.py`, the Gasser's method on this airplane's data): k₄ 0.021,
the Gill and D'Andrea APC Electric 12×6 row (P/D 0.5 like the 12×6 Sport; the Gasser took its nearest row, GRC 10×4);
`wing_stations` [0.075819, 0.262, 0.8042, 0.288622] m: fuselage side at the root quarter chord, aileron ends, hinge x.

**Prediction (written before any run, committed in `310e3cf60`).** Static full throttle near 11,100 rpm, 37.7 N against
37.5 N: the Extra barely hangs. K ≈ 0.165 N·s/m; jet reach 0.187 m. (1) No aileron authority from the wing law in a
hover: the ailerons start at 0.262 m. (2) The swirl over the fixed inboard wing opposes the reaction torque: neutral
roll moment at rest 40–70 % smaller, torque roll slower alike. (3) Hub force: hover drift 3–10 % smaller; in a 45°
harrier at 6–9 m/s about 0.5 N more normal force ahead of the CG, nose-up. (4) No change above about 1.3 Vs: the wing
law is exactly zero above 1.5 w; the hub force is the table alone where `V²+8U² ≥ (0.3ΩR)²`, with at most about 10 %
hover weight of ≤ 0.2 N just above 1.3 Vs at full power; power-on stall and takeoff may move.

**Measured** ([`hover_check.gd`](../../../research/fixed-wing-unification/fwu22_23/hover_check.gd), reference backend,
variants differing only in the keys; repeated on the landed file, every printed value identical):

| Quantity | Base | Hub | Wing | Both | Against the prediction |
| --- | ---: | ---: | ---: | ---: | --- |
| Full-power static thrust / weight | 32.1 / 37.5 N at 10,288 rpm | = | = | = | **Miss:** the installation's steady rpm is below the surrogate's static point; T/W 0.86, no hover: the hover runs became uplines |
| Roll moment nose up at rest, aileron L / N / R (N·m) | −0.539 ×3 | = | −0.210 ×3 | = wing | **Hit:** no aileron authority; neutral 61 % smaller |
| Same climbing 3 / 6 / 9 m/s, neutral | −0.433 / −0.316 / −0.224 | = | −0.062 / −0.036 / −0.139 | = wing | Authority from the free stream only (R−L 0.90 / 3.59 / 8.09 N·m in all four) |
| Upline from 10 m/s, full power, neutral: roll 1 / 2 s; at the hang (°/s, turn) | −21 / −45; −112, −177° | −21 / −45; −114, −181° | −8 / −11; −24, −40° | −8 / −11; −29, −44° | **Larger than predicted:** 74–78 % slower at the hang |
| Same, full right aileron: roll 1 / 2 s; at the hang | +89 / +17; −90 | +89 / +16; −88 | +103 / +53; −27 | = wing | The aileron holds about 1 s longer; torque wins as speed goes |
| Upline in 1.5 m/s crosswind: drift at the hang (m) | 5.15 | 5.28 | 4.22 | 4.34 | **Miss:** hub force ±2–3 % |
| 45° harrier frozen at 6 / 8 / 11 m/s: Fz (N); My (N·m) | −11.84 / −21.25 / −40.39; −2.35 / −3.51 / −5.91 | −12.29 / −21.73 / −40.80; −2.18 / −3.34 / −5.76 | = base | = hub | **Hit:** 0.41–0.48 N more lift, 0.15–0.17 N·m nose-up (2.5–7 %). No glow trim root at 45° (T/W < 1) |

**Card v5** (trim sweep, stalls, Vmax, modes, roll rate, spin, takeoff, power steps): both keys against base, at zero
tolerance only `stall_power_on` (8 values) and `takeoff` (4) move; everything above about 1.3 Vs is identical
(prediction 4: **hit**). Beyond 1 %: power-on stall height lost 19.1 → 19.3 m, first-second bank −32.1 → −32.6°,
takeoff swing −12.0 → −11.7°. Alone: the hub force moves the stall and one takeoff value, the wing the takeoff.
Spins recover; no regression in kind.

**Landed** as one byte change, `gp_extra_300s_60.json` `0fd49750…` → `5a80e98d…`: the two keys plus the other track's
EX-14h polar refit that the same regeneration picks up (`a2e4bffc2`: last digits of 15 polar values, two RMS figures in
a source string). EP, Big Gasser and Twin Porter build their own propeller blocks: all `--check` pass unregenerated.

## Identities (Extra 300S)

Workshop descriptor (`base_sha256` only); `aircraft-costing.json` and research `cost-profiles.json`, then
`build_catalog.py`, `build_runtime.py`, `build_profiles.py` (Extra route and whole-file hashes; `--check` current);
`native_macos_domain.gd`; `fleet_profile.json` by `--write-profile` (`HH`, `WS` for the Extra; `--check` clean). No
native fleet row pins the Extra. **Fixed-brake gate:** `EXTRA_CURRENT` renewed; `EXTRA_FWU_EDITS` gains the FWU-22/23
and refit blocks (recovering `0fd49750…`). The historical reference decodes neither key, so the candidate's exact
decoder bytes are backported (`FWU22_23_DECODER_EDITS`), the contract overlay admits both keys, a new module-registry
overlay registers them (the historical registry refused the field) and the session overlay gains the `propwash_model`
declaration. `test_fixed_brake_legacy.py` 34 OK; the gate on a frozen copy of the landed app: `258 checks, 0 failed`,
all 16 beta1 goldens and candidate digests match; copy and evidence bulk deleted.

## Final build, installation and tests (2026-12-18)

The Extra is a mirrored source: rebuilt (binary unchanged), every gate rerun, installed. One harness repair:
`electric_propeller_terms_oracle.gd` moved the GP Extra's tail wake to the EP and now also carried its wing stations;
it drops them. All 20 gates identical with the admission counts (component 657,048; mutant 120,544 of 140,729); the
stock Extra exercises both keys in `glow_stage`, `wake` (wing increment in 304 of 1,000 states), `wake_spatial`.
**Receipt:** binary `6f694a8ee1a3…`, sources `f3e6256ebf8c…`, lock `f84581d9b037…`, ABI 2, 4.8-beta2, head `48cf25704`.

Tests (`ok` unless noted): `test_hover_admission` 23, `test_slipstream_scalar` 120,001, `test_tail_rate_moments`,
`test_big_gasser` 605, `test_spatial_powered_stage` 437 with its 2 known Big Gasser failures (failing before this work
per the brief; not rerun on the old tree), the eleven `test_extra*` (1,628 / 2 / 111 / 319 / 18 / 13 / 7 / 144 / 17 /
18 / 240), `test_aircraft_data` 88, `test_aircraft_contract` 6,348, `test_aircraft_modules` 97, the three regime
consistency tests 153 / 114 / 310, `test_golden` 4 flights 0 failed, `test_runway_start` 20, `test_wind_flight` 54,
`test_workshop_compiler` 455, `test_workshop_virtual_size` 181, `test_economy_catalog` 186, `test_cost_profiles` 87,
`test_glow_installation` 370, `test_native_macos_domain_world` 9. Updated for the new law set: `test_extra_installation`
(its wrench oracle gains the hub blend) 17/0, `test_trace_metadata` (`wing-hover-and-tail-v1`) 698/0.
All 59 `test_native*.gd` pass (6 on the admission install, 53 on this one; same binary). `check-sources.sh` exit 0.

## Open

- **Extra 300 EP, next adopter.** It can hover (T/W 1.68); Gasser-like stations put the jet over its aileron roots
  (reach 0.14 m, aileron from 0.1155 m). Needed in `research/extra-300-electric/build_aircraft.py`: k₄ for its 9×6E
  (nearest row, APC Electric 12×6, 0.021), stations from its own fuselage and ailerons, a prediction, its card; then
  the Big Gasser and Twin Porter `--check`.
- Big Gasser right thrust is admitted (its generator owns the value). The hub coefficient is an isolated-propeller fit;
  nothing is measured on the airframe. Not run: Windows and macOS libraries, fleet campaign, tick cost, `.orfl` replay.
