# FWU-25, FWU-32 and FWU-33 on the F4U-1D Corsair (2026-12-17)

The first data adoption of the [fleet plan](../../plans/fixed-wing-physics-unification.md) on the Corsair, the P-51's sibling ([FWU-25/39](FWU-25-39-p51.md)). Three mechanisms were qualified alone on scratch copies and landed as one byte change: M1 the [body crossflow position](FWU-25-crossflow-position.md) (FWU-25), M2 the CARF aileron differential (FWU-32) and M3 the [split-camber elevator](../big-gasser/2026-12-16-elevator.md) (FWU-33).

## Identity

- Started from `0ccded945` with other helpers' Extra, Stik 61FX and MoonRunner work uncommitted in the tree. Generator `research/f4u-corsair/F4U-07/derive_physics.py` and its `derivation.md`; no input file changed. It already honours `OPENRC_AIRCRAFT_OUTPUT_DIR`.
- `f4u_corsair_250.json` `52ec0667…5f10` → `eeddcb47…6b53`, CRLF kept. Changed: `controls.max_throw.aileron` value and three throw sources; added `max_throw.aileron_down`, `horizontal.elevator_camber_fraction` and `surfaces.body_crossflow_position`. The landed bytes equal the baseline plus exactly these three edits.
- FWU-39 needs nothing here: the generator forms Clp, Clr, Cnp, Cnr and Cmq about the half-tank CG and transfers each once to the ARP (`:599-615`), and the fin's Clβ, Cnβ arms are taken from the ARP as the loader rule expects. The oracle bytes are unchanged.

## Values

- **M1** `body_crossflow_position` [0.558420, 0, 0.035022] m (`derived`): the centroid of the closed side profile through the station top and bottom lines, the same 0.611031 m² that gives `body_crossflow_area` (asserted equal to 1e-12). It lies 404 mm aft of and 97 mm above the flight CG, 478 mm aft of and 131 mm above the ARP.
- **M2** `aileron` 15.507° up, `aileron_down` 11.591° (`derived`): CARF's 20 mm up and 15 mm down on the 0.093 m aileron chord (the manual gives millimetres, not degrees), each divided by the unchanged normal fraction 0.798. The Normal rate therefore moves each aileron exactly the manual's 12.4°/9.3°. The old symmetric 13.544° was the mean in millimetres; the new antisymmetric mean is 13.549°. The `pb/2V` check now uses the mean of the two throws (0.0779).
- **M3** `elevator_camber_fraction` 0.6 (`estimated`), chosen by the scan below; the loader's gain is 0.6 × τ 0.5931 = 0.3558.
- **Body-yaw overlap (reported, not changed).** `body_cn_beta` −0.02918 /rad is DATCOM's whole-body K_N yaw. The runtime also carries `body_cy_beta` −0.19318 from the ARP, 74 mm ahead of the CG, which adds Cnβ −0.00517 /rad: 18 % of `body_cn_beta` and 13 % of the oracle's Cnβ about the CG (0.0411). The generator now prints this term; FWU-41 owns it.

## Prediction (the lead's, written before the runs)

M1 changes nothing at zero sideslip; with an aft centroid, large-sideslip yaw becomes more stabilising and the Cnβ ratio rises several percent; roll follows the centroid's height. M2 keeps full-stick roll within a few percent, slightly lowers adverse yaw and keeps the helix near 1.32. M3 leaves attached flight unchanged and makes the post-stall up-elevator response monotonic. My addition before the first probe: the crossflow slope A·sin α/S times the 0.478 m arm change gives ΔCnβ ≈ +0.006 (+0.012 if the slope were 2A·sin α/S), beyond the 10 % band either way.

## Variants (lateral test quantities, 23 m/s, α 3.55°; every variant loads)

| Variant | CYβ o/l (ratio) | Clβ o/l (ratio) | Cnβ o/l (ratio) | p̂ ratio |
| --- | --- | --- | --- | --- |
| Baseline | −0.408/−0.394 (0.96) | −0.1237/−0.1238 (1.00) | 0.0411/0.0418 (1.02) | 1.322 |
| M1 | same | −0.1237/−0.1249 (1.01) | 0.0411/0.0459 (1.12) | 1.322 |
| M2 | same | 1.00 | 1.02 | 1.324 |
| M3 | same | 1.00 | 1.02 | 1.322 |
| All (landed) | same | 1.01 | 1.12 | 1.324 |

Full right stick at trim, p = 0 (N·m, about the CG): rolling moment 55.70 → 55.72 (oracle) and 55.76 → 55.76 (local); yaw −7.55 → −7.55 (oracle, linear in the antisymmetric deflection) and +0.77 → +1.08 (local). At the local helix rate the local yaw falls from −4.28 to −3.64 (−15 %); the production blend there is oracle-weighted and stays −12.3. M3 leaves `test_regime_consistency`'s Cmδe at −1.022 against the oracle's −1.018, and every other pitch derivative, byte for byte.

## Moments about the CG against sideslip

Production `Aero.loads` at 23 m/s, α 3.55°, trim elevator, zero rates. qSb is 1296.6 N·m; the blend is fully local from 15°.

| β (°) | 2 | 5 | 10 | 15 | 17.5 | 20 | 25 | 30 | 35 | 40 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| N, baseline | 1.86 | 4.66 | 9.38 | 12.07 | 11.26 | 11.42 | 15.44 | 17.98 | 20.34 | 22.50 |
| N, M1 (landed) | 1.86 | 4.66 | 10.78 | 18.00 | 19.20 | 21.65 | 30.97 | 39.66 | 48.82 | 58.22 |
| L, baseline | −5.60 | −14.00 | −27.73 | −39.55 | −38.07 | −26.32 | −4.25 | −4.88 | −5.46 | −5.98 |
| L, M1 (landed) | −5.60 | −14.00 | −28.11 | −41.17 | −40.24 | −29.11 | −8.49 | −10.80 | −13.24 | −15.73 |

M2 and M3 leave both rows unchanged. The baseline's yaw plateau at 15–20° disappears and the stabilising roll at 40° rises 2.6-fold.

## M3: installed pitch moment against elevator

`Dynamics.evaluate` pitching moment about the CG, zero rates and sideslip, steady downwash, elevator in 1° steps across ±12° (the throw is 11.2°), α 4–30°, at 23 m/s and 1.05 Vs (15.1 m/s), flaps 0° and 30°, propeller stopped and at full-throttle steady rpm: 48 cases. The baseline has a reversal (more up elevator, less nose-up moment) in 31 of them: every case at α ≥ 16° except 15.1 m/s, flaps 30°, full power, α 16°. None at α 4° or 10°.

23 m/s, flaps up, power off (N·m; elevator in degrees up; min slope in N·m per degree of extra up elevator inside ±12°):

| α | −10 | 0 | +5 | +10 | +11 | Baseline min slope | With 0.6 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 4° | −46.6 | −3.5 | 18.0 | 39.5 | 43.8 | +4.28 | +4.28 (same row) |
| 10° | −59.4 | −15.5 | 6.2 | 27.8 | 32.1 | +3.08 | +4.31 (same row) |
| 16° | −57.2 → −105.1 | −78.9 | −60.6 → −60.2 | −38.5 | −34.1 | −4.56 | +1.68 |
| 20° | −45.9 → −77.4 | −70.3 | −85.6 → −65.1 | −81.5 → −57.5 | −77.9 → −55.6 | −4.47 | +0.66 |
| 25° | −52.7 → −68.4 | −41.4 | −55.3 → −32.7 | −75.3 → −27.0 | −78.1 → −26.1 | −4.31 | +0.91 |
| 30° | −59.4 → −74.3 | −47.8 | −41.4 → −34.2 | −41.9 → −20.3 | −44.9 → −17.5 | −3.58 | +2.55 |

Tail normal-force scan (BG-05d method) with this tail's τ 0.5931, free slope 3.579 /rad (AR 5.0), limits 12°/24° and CD90 1.2: incidence 0–33° every 0.1°, central difference ±0.001 rad on CN = CL cos i + CD sin i, at neutral and at 21 deflections across ± the throw.

| Fraction | Min dCN/dδ at neutral (/rad) | Min across the throw | Installed reversals (of 48) |
| --- | --- | --- | --- |
| 0 | −2.10 (19.7°) | −2.20 | 31 (worst −6.33 N·m/°) |
| 0.4 | −0.44 | −0.54 | – |
| 0.5 | −0.023 (19.9°) | −0.110 | 6 (worst −0.20) |
| 0.6 | +0.391 | +0.325 | 0 (least +0.28) |

The Big Gasser's 0.5 does not transfer: this tail needs 0.6. The peak CN increment at full throw rises only from 0.422 to 0.428.

## Flight card (v5, reference backend, frozen app, `--data`; 13 tests)

The tests were `trim_sweep`, `stall_power_off`, `vmax`, `modes`, `aero_sweep`, `hands_off`, `roll_rate`, `pitch_pull`, `rudder_step`, `knife_edge`, `spin`, `takeoff` and `landing`; 13/13 valid in every arm. A repeat of the baseline gave 0 changes at zero tolerance. Changes beyond tolerance against the baseline: M1 77, M2 50, M3 14, all 99. `trim_sweep`, `vmax`, `pitch_pull` and `modes` (except the 1.3 Vs spiral, −1.2 %) did not move.

- **Spin (M3, then all).** The baseline left spin never recovers (9.4 turns to the floor); M1 alone does not change that (11.1). M3 alone turns the left entry into a spiral that recovers in 5.0 turns. All three: left recovers in 0.36 turns and 0.83 s, losing 161 m instead of 331 m; right recovers in 0.89 turns (was 1.05) and 0.91 s (was 1.70).
- **Rudder step (M1).** Bank after 2.75 s 85.0° → 102.6° right and −87.7° → −121.3° left; peak β 30.3° → 26.5°.
- **Knife-edge (M1).** Full-power cases still hold with less sink. Right at 50 % now saturates the rudder (0.49 → 1.0 stick) and sinks 1.67 m/s instead of climbing 0.22, so it is no longer sustained.
- **Aero sweep (M1).** Cn at β 45/90° 0.019/0.027 → 0.052/0.093; Cl at 90° −0.007 → −0.025.
- **Roll rate (M2).** Peak rate +1 to +4 % (start speed left 62.8 → 65.5 °/s); peak sideslip falls 4–20 % with M1.
- **Hands off (M2).** After the small pulses the heading at 30 s is −20.5° instead of +7.9° and the bank −3.0° instead of +1.0°: the asymmetric pulse excites a near-neutral spiral (time to half 73 s at 1.3 Vs).
- **Landed tree:** live app, no `--data`; 0 changes from the `all` candidate at zero tolerance.

## Prediction against measurement

**Hits:** nothing changed at zero sideslip; yaw at large sideslip is far more stabilising and roll follows the centroid above the CG; full-stick roll moved 0.04 %; the helix stayed at 1.32; attached pitch is unchanged and the post-stall response is monotonic.

**Misses:**
- **Cnβ ratio 1.117, not "several percent".** The centroid is 0.40 m aft and the arm change from the ARP is 0.48 m (P-51: 0.39 m); the measured ΔCnβ +0.0041 equals A·sin α/S × Δx/b. A named exception `Cnb = 0.14` with this cause was added, as for the P-51 (1.108).
- **Adverse yaw** falls only in the local law (−15 % at the helix). The production law at trim is the linear oracle, whose Cnδa sees only the antisymmetric deflection, so attached-flight adverse yaw is unchanged.
- **Not predicted:** M3 fixed the left spin that never recovered, and M2 moved the hands-off heading.

## Checks run

- **Godot, one at a time, frozen baseline then landed tree.** 28 of 29 core tests passed on both, including `test_lateral_regime_consistency` (156 → 153 checks; counts also moved with other helpers' edits), `test_body_side_force` (F4U reverse-flow rows), `test_body_crossflow_position` 26, `test_regime_consistency` 143, `test_flap_offset` 102, `test_retractable_gear`, `test_propeller_table_continuity` 49, `test_rates` 96, `test_controller_rates` 67, `test_control_surface_observation` 89, `verify_f4u.gd` 113 (rendered throws inside the ±25° hinge ranges), `test_wing_body_roll`, `test_generator_rate_datums` 281, `test_flap_aero`, `test_ground_effect`, `test_envelope_integrity`, `test_induced_integrity`, `test_body_directional`, `test_tail_rate_moments`, `test_crash_energy` 290, `test_spatial_wind_aerodynamics` 231, `test_workshop_descriptor` 150, `test_cost_profiles` 83, `test_economy_catalog` 180 and `test_native_macos_domain_world` 9.
  - `test_fuel_system_contract` fails identically on both (11 fuelled files, the F4U among them): pre-existing.
  - On the landed tree `test_body_side_force` (2) and `test_downwash_lag` (2) fail only on the GP Extra, whose adoption another helper was landing.
  - `test_native_macos_start_guard` exits 0 but SKIPS: the installed library mirrors the old F4U bytes. `test_native_frozen_configuration` and `test_native_wake_admission` also SKIP.
- **Landed tree only:** 17 more tests that name the F4U passed (catalog, aircraft data, modules, render contract, electric data and laws, elevon contract, crash-cost coverage 1699, economy inspection, telemetry contract, published compressions, reach bounds, gear pose cache, statistics detector, powertrain audio, input memo, UI aircraft). `test_trace_metadata` pins which airplanes report `split-camber-v1`; the F4U was added (654 checks, 0 failed). The other 46 tests that name the F4U, mostly native and UI, were not run.
- **Failure found and repaired: `test_rc_track_crossing`** ("production RK tick accepts interior stock-hull contact"). It passes on the frozen baseline and with a no-op byte change, and fails with M1, M2 or M3 alone. The stock Corsair starts 0.2 mm below the track peak at 24 m/s sideways; any change in its first-tick loads moves the RK endpoint, `_rc_track_hit` then returns `ok = false` (no crossing resolved), the contact filter returns an empty state and the tick is refused. The fault is the crossing search's sensitivity (CF-05), not this data; it was not loosened.
  - **Resolved 2026-12-17 as a product defect.** The search's `1e-12·|p|` rounding allowance leaves a band of about `2·ROUNDING·|p| / (depth rate)` that no refinement can prove clear. Below about 0.4 m/s normal approach at 51 m that band exceeds the 2^-24-tick acceptance, so the tick was refused (budget exhaustion in 38 of 39 cases). Real ticks across the crest at −5…+5 mm and 12/24/36 m/s were refused in 10/123 (old F4U bytes), 11/123 (new) and 18/123 (Ugly Stik) cases, with penetrations of 3 µm to 4.1 mm. On the old bytes, −0.25 mm and 0 mm were refused while −0.2 mm passed. A kinematic point with no loads was refused in 58 of 240 crest crossings. `rc_track_crossing.gd` keeps the 2^-24 pass unchanged and adds a second pass that runs only after it refuses. That pass accepts the same proven penetration once the point's travel across the unresolved window is at most `POSE_RESOLUTION_M` (1 µm), and reports the window as uncertainty for arbitration. In those runs, all 515 previously accepted sweeps were byte-identical in fraction, index and uncertainty, and all 94 refused sweeps resolved. The test now has 96 checks (constructed slow entries checked against the monotone-root oracle; real ticks at five offsets for the Corsair and the Stik). An emulation of the old search fails 8 of them. The native kernel has no mirror; that file is not a native mirrored source. The [CF-05 record](../aero-consistency/audit-corrections-2026-11-08.md) carries the amendment.
- **Python:** `derive_physics.py --check`, `test_generated_identity.py`, `test_physics_invariants.py`; `test_modules`, `test_schema_v2`, `test_physical_identity_sources`, `test_migrate`, `build_schema.py --check`; `research/aircraft-data/schema/test_contract.py` (5); `build_descriptors.py --check`, the three crash-economics `--check`; `fleet_ledger.py --check` (clean) and `test_fleet_ledger.py`. `tools/ci/check-sources.sh` passed every step up to the MoonRunner generator, which another helper was changing.

## Identities

- **Renewed:** the Workshop descriptor (written alone through `expected_descriptors()`); `aircraft-costing.json` and the research `cost-profiles.json` by hand, then the three crash-economics generators (only F4U and whole-file hashes moved besides other helpers' pending pins); the `native_macos_domain.gd` pin; the F4U entry of `fleet_profile.json` (CAM added; `--write-profile` changed no other line).
- **Open:** the native library (its ignored receipt pins `52ec0667…`), so native is refused for this checkout until it is rebuilt; `research/native-kernel/fleet.gd` and `fleet_campaign.py` have no F4U rows. The F4U-12 `.orfl` baseline, exact replay and tick cost were not run. The `source.json` note "enters as its mean" is now stale; it was left because `app/captures/vq01b` pins that file's hash. `docs/research/f4u-corsair/F4U-07/README.md` still describes the mean.
- **Deliberately unchanged:** trailer shot plans r5–r7 and records under `docs/research`.

## Limits

Every value is an estimate; none is flight identified and nothing is physically validated. The tail limits 12°/24° are the Stik's provisional values, so the fraction inherits them. The crossflow force uses the airplane's own air velocity, so the aft centroid adds static yaw stiffness but no yaw damping.
