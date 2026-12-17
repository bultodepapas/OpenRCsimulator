# FWU-33 and FWU-34 on the Turbo Lumber Evolution (2026-12-17)

Fourth data adoption of the [fleet plan](../../plans/fixed-wing-physics-unification.md) on this airplane, after [FWU-30/37](FWU-30-37-turbo-lumber.md), [FWU-25/31/32/39](FWU-25-31-32-39-turbo-lumber.md) and [FWU-38 step 1](FWU-38-step1-f4u-turbo-lumber.md). Kind D, landed as one byte change through `research/timber/tt07/derive_physics.py`. M1 propeller normal force and P-factor, M2 tail wake, M3 split elevator camber. Each was measured alone on a scratch copy (`derive(terms=, swirl=, camber=)`, no loader change was needed). Landed: M1, M2 with swirl 0, M3. Qualified and not landed: swirl 0.6.

## Derivations

| Item | Value | Source and kind |
| --- | --- | --- |
| Solidity σ | 0.0761 (2 blades, blade area over disc area) | UIUC Vol. 1 APC Sport 11x7 `apcsp_11x7_geom.txt` (r/R, c/R), sha256 `8aa96682…c0fb0`, read 2026-12-17; the table's own propeller. The EFL5962 11x7.3 three-blade has no published planform: **estimated**. ×1.5 would raise C_N 34–41 % and C_M 19–32 % |
| `normal_force`, `pfactor_moment` | J 0–0.85 step 0.05; C_N 0.0078/0.0151, C_M 0.0097/0.0117 at J 0.45/0.65 | McCormick blade element (Selig AIAA 2010-7938, the EX-14c/X8-06 method) from this propeller's `ct_table`; slope 0.9·2π, c̄d 0.02 as the Extra. Trim J is 0.64 (4,400 rpm, 13.1 m/s). **estimated** |
| `slipstream` hub, drift | [−0.2515, 0, 0] m; 0.627 | geometry thrust origin; 1 − dε/dα of the stabiliser |
| wash, sidewash, swirl | [0.8, 1.8]; 1.0; **0** | fleet constants (Selig; Ribner); swirl below |
| Stabiliser pieces ×2 | root [0.6598, 0, −0.032], span 0.298, chords 0.1475/0.1066, area 0.0379 each | `geometry.json` tail planform; the aero surface's own area |
| Fin piece | root [0.7182, 0, 0.030], span 0.148, chords 0.2165/0.1192, area 0.02485 | `geometry.json` fin above the fuselage; equals the aero area |
| `elevator_camber_fraction` | 0.5 (**estimated**) | `tail_camber_scan.gd` on this tail: free slope 3.363, τ 0.6198, limits 12°/24°, CD90 1.243, throw 17.89° |

Scan check: the tool reproduces the Big Gasser's 0.5 (`big_gasser_123.json 30`). On this tail the minimum small-signal authority is −1.861 /rad at fraction 0, −0.304 at 0.4, **+0.084 at 0.5**, +0.472 at 0.6. The margin at 0.5 is thin; 0.6 was not flown. The Lumber has `thrust_angles` [2, 2]° authored, the prerequisite. The flap law is absent (`flaps: not_simulated`), so there was no slow-flight flapped test; flaps inside the wake stay open (FWU-42/43, AS-15).

## Prediction (written before the flights) against measurement

| # | Predicted | Measured | |
| --- | --- | --- | --- |
| M1 | Static margin −0.6 % c; Cnβ −7 % | −0.64 % c (0.3394 → 0.3330); Cnβ 0.04967 → 0.04627 (−6.9 %) | hit |
| M1 | Trim change of tenths of a degree | 0.07° of elevator (Cm +0.0017 at fixed elevator); card stick −2 % | small |
| M1 | Roll helix unchanged | not testable alone (the lateral test flies the aero law only); landed-set card peak roll −1.1 % | hit |
| M1 | not predicted | Dutch roll −2.3 %, spiral slower (5.2 → 5.7 s to double), rudder-free swing 17.8° → 24.5° right, knife-edge sink −23.0 → −19.5 m/s | miss |
| M2 | Elevator authority ~1 N·m/rad at rest; ×3–4 at 5 m/s; ×1.6–2.0 at 10 m/s | 1.67; ×4.6; ×2.4 (swirl has no effect) | high |
| M2 | Rudder ×3–5 at 5 m/s | ×9.7 (0.271 → 2.62 N·m/rad); 0.80 at rest | miss |
| M2 | Takeoff roll −0–5 %, liftoff within 2 % | 10.5 → 10.0 m (−4.8 %); 12.30 → 12.06 m/s (−2.0 %) | hit |
| M2 | Dutch roll +3–8 %; spiral less stable | start +3.3 % (with M1), 1.3 Vs +4.5 %, 0.8 Vmax +1.4 %; wake alone +4.9–7.7 %; spiral 17.3 → 15.4 s at 0.8 Vmax | hit |
| M2 | Swirl 0.6 adds 3–8° of left swing | swing flips side: −15.5° left (all terms) against +15.3° right with swirl 0 | miss |
| M3 | Fraction 0.5–0.7, attached flight unchanged, spirals stay spirals | 0.5; card 0 values moved at zero tolerance; reversal cases 16 of 24 → 0 | hit |

Reversal count: `Dynamics.loads` pitch moment against elevator (−17…+17°, 1° steps) at α 4, 10, 16, 20, 25, 30° × 13.1 m/s and 1.05 Vs × power off and 9,800 rpm held. The baseline reverses in 16 of 24 cases (worst −0.150 N·m/°, at 13.1 m/s, α 20°, power off). Wake alone and normal force alone leave all 16.

## Swirl decision

| Variant | Rudder-free swing, 3 s | Rudder used on the roll | TT-09 (36 checks) | Hands-off 30 s bank/heading |
| --- | --- | --- | --- | --- |
| Baseline | +17.8° (right) | 0.70 | pass | 58.3°/970° |
| Landed set, swirl 0 | +15.3° | 0.19 | **0 failed** | 57.9°/934° |
| Same, swirl 0.6 | −15.5° (left) | 0.12 | **1 failed**: source-off 514.8 rpm against < 100 | 58.5°/965° |
| Wake only, swirl 0.6 | −18.2° | 0.14 | 1 failed (580.0 rpm) | |

Swirl 0.6 turns the swing to the left, the direction of the real propeller torque; the baseline swings right because nothing yaws it left against the 2° right thrust. No hands-off card segment departs with 0.6 (the baseline's spiral is already divergent and unchanged). But `test_timber_handling`'s source-off check fails with it: the 3 s full-power climb ends in a different attitude, higher speed (11.8 against 9.8 m/s after 1 s) and the propeller windmills on. The rule says to land 0 when a physics criterion fails, so 0 is landed. Normal force and P-factor alone and swirl 0 pass. Revisit with pilot input; the check depends on a near-vertical zoom climb.

## Landed set against the baseline

Production `Dynamics.loads` at 13.1 m/s, α 4.32°, trim rpm 4,405: static margin 0.3394 → 0.3458 c; Cnβ 0.0497 → 0.0539 (+8.5 %); Clβ −0.0724 → −0.0733; CYβ −0.319 → −0.355; Cm at fixed elevator −0.0003 → +0.0004. Full-power (9,800 rpm held) Cnβ 0.0497 → 0.1056, which is not a flight state. Authority at 0/5/10/13.1 m/s, N·m per rad: elevator 0/−1.45/−5.80/−9.95 → −1.67/−6.68/−13.88/−19.18; rudder 0/−0.27/−1.08/−1.86 → −0.80/−2.62/−4.56/−5.75.

Flight card (19 tests: `trim_sweep`, `stall_power_off/on`, `vmax`, `modes`, `aero_sweep`, `throttle_response`, `hands_off`, `roll_rate`, `pitch_pull`, `rudder_step`, `knife_edge`, `spin`, `takeoff`, `landing`, `power_step`, `stall_held`, `snap_roll`, `go_around`; reference backend, frozen app, `--data`; 19/19 valid every arm; 203 values moved): Dutch roll +3.3 % at start; spiral unchanged in kind; rudder step bank at 2.75 s 56.9° → 62.0°; peak roll rate −1 %; takeoff ground roll 10.5 → 10.0 m with 0.19 rudder instead of 0.70 and heading error 10.8° → 2.6°; trim stick −2 %; both spins still spirals that recover in 0.25 s (left turns in 6 s 0.75 → 0.84); `power_step` 100 % still ends inverted at 4.7 s; landing unchanged (touchdown 10.95 m/s, rollout 65.4 m), `vmax` 30.13 → 29.99 m/s. Flaps were not flown (none). The Lumber's crosswind runway start succeeds on the reference backend in `calm`, `steady`, `crosswind` and `spatial-crosswind-v1`, for the baseline, swirl 0.6 and the landed set; the `crosswind` start parks 10 s with 0.000000000 m drift (baseline and swirl 0.6).

## Identity

- `turbo_lumber_evolution.json` `06c47dce…e7cb` → `14c2c438…965f`; `battery/turbo_lumber_evolution_4s_pack.json` `1b4be425…35a8` → `d8533603…0c05` (CRLF kept, `--check` clean). Only additions, 95 leaves each: `normal_force`, `pfactor_moment`, `slipstream`, `elevator_camber_fraction`; nothing changed or removed.
- Generator `derive_physics.py` (`ALL_TERMS`, `LANDED_*`, `blade_solidity`, `mccormick_tables`) and `derivation.md`; `sensitivity.md` unchanged.

## Checks run

**Godot, landed tree, checked runner, one process at a time, 0 failed each:**
- Timber: `test_timber_data` 10, `_detail_sampling` 9, `_detail_textures` 23, `_ground` 23, `_handling` 36, `_paint_grid` 157, `_visual_lods` 138.
- Propeller and wake: `test_electric_propeller_laws` 58, `test_electric_data` 59, `test_propeller_wake` 23, `test_slipstream_scalar` 120,001 comparisons over 12 aircraft.
- Regime and data: `test_regime_consistency` 153, `test_lateral_regime_consistency` 114 (the Lumber row is unchanged: aero only), `test_damping_regimes` 20, `test_aircraft_data` 88, `test_aircraft_contract` 6,338, `test_aircraft_modules` 97, `test_tail_rate_moments`, `test_ground_effect` 59, `test_rates` 98, `test_body_side_force` 60, `test_body_crossflow_position` 26.
- Flight and start: `test_trace_metadata` 698, `test_runway_start` 20, `test_half_power_start` 104, `test_wind_flight` 54, `test_battery_session` 43, `test_workshop_compiler` 455, `test_workshop_descriptor` 158.
- Identity: `test_economy_catalog` 186, `test_cost_profiles` 87, `test_native_macos_domain_world` 9.
- `test_native_wheel_rows` reports 0 checks. Not run: `test_yaw_damping`, `test_workshop_store`, `test_spatial_powered_stage` (known reds).
- First runs that failed and were not this change: `test_ground_effect` (engine error) and `test_rates` (1) because the Twin Porter control file was mid-regeneration by another engineer; `test_trace_metadata` (2, electric Stik) for the same reason. They passed on rerun.
- Test edits, none loosened: `test_electric_propeller_laws` (the Lumber carries all three terms), `test_trace_metadata` (the Lumber declares `split-camber-v1`; an electric airplane's propwash is named as declared).
- Scratch copies of `test_timber_handling` and `test_timber_ground` with the data path swapped were flown on the scratch candidates for the swirl decision.
- **Landed card:** the same 19 tests on the live tree without `--data`: 0 changes at zero tolerance against the scratch candidate (19/19 valid).

**Python:** `derive_physics.py --check`, `sensitivity.py --check`, `test_derive` 6, `fleet_ledger.py --check` clean and `test_fleet_ledger` 19, `build_descriptors.py --check` (16 current), the three crash-economics generators `--check`, `test_runtime_data` 38, `test_audit_prices` 12, `test_service_references` 7, `tools/ci/check-sources.sh`. `test_cost_profiles.py` fails 1 of 16 ("14 != 15"): the Mega Stick route, not this change.

## Identities renewed

Workshop descriptor (this airplane alone); `aircraft-costing.json` and `cost-profiles.json` by hand, then `build_catalog`, `build_profiles`, `build_runtime` (all `--check` clean); both pins in `app/sim/native_macos_domain.gd`; `fleet_profile.json` (CAM, NF, PF, SS now present, three waivers dropped; `--check` clean). Old-hash grep: only `build-receipt.json` (native, untouched) and a frozen-source comment in `research/guaro3d-twin-porter/build_aircraft.py` remain, both intended.

## Open

- **Native.** The Lumber rows in `research/native-kernel/fleet.gd` (lines 70, 101, 118, 136, 150) and `fleet_campaign.py` (line 74) and the library receipt name the old bytes; the electric-propeller-terms oracle and a scoped fleet run on the new file were not run. Windows and macOS receipts.
- Exact `.orfl` replay of a preserved baseline, tick cost and the conformance baseline were not run (plan rule 1, D).
- Wing wake and flaps inside the wake: FWU-42/43, AS-15. Not admitted for electric propellers.
- Propeller blade planform is borrowed from the two-blade APC Sport; swirl 0.6 awaits a pilot's view and a test that does not hinge on a zoom climb. The camber margin at 0.5 is +0.084 /rad.
- Every value is an estimate; nothing here is measured or pilot-validated.
