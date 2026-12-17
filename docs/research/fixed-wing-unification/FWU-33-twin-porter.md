# FWU-33 on the Guaro3d Twin Porter (2026-12-17)

Split elevator camber (`aero.surfaces.horizontal.elevator_camber_fraction`, "split-camber-v1") from this tail's own scan, kind D of the [fleet plan](../../plans/fixed-wing-physics-unification.md), imitating the [P-51 and jet record](FWU-33-p51-jet.md). One byte change through `research/guaro3d-twin-porter/build_aircraft.py` (`CAM` mechanism); no loader change. Geometry read, not assumed: a conventional low-set stabiliser (source Y 44.7) on the fuselage, 0.049 m under the wing plane, fin above it; no flaps (`not_simulated`), so the grid has no flap dimension.

## B0 and scan
B0 = tree at `cf1160216`, `build_aircraft.py --check` current, sha256 aircraft `5af60648…c78b`, pack `c818dbf5…1ec9` (verified). `tail_camber_scan.gd` reproduces the Big Gasser (`big_gasser_123.json 30`: +0.107 at 0.5). Porter at its own throw 22°: free slope 2.796 /rad, τ 0.5653, limits 12°/24°, CD90 1.2.

| f | 0 | 0.3 | 0.4 | **0.5** | 0.6 | 0.7 |
| --- | --- | --- | --- | --- | --- | --- |
| Min dCN/dδ at 0 (/rad) | −1.145 | −0.335 | −0.065 | **+0.204** | +0.473 | +0.741 |
| Peak CN gain at 22° | −0.005 | 0.186 | 0.250 | 0.316 | 0.381 | 0.447 |

The rule gives **0.5** (`estimated`, margin +0.204; 0.4 is −0.065). The minimum over the whole up-throw equals the one at δ = 0 up to f 0.7.
**Taper sensitivity: none.** The stabiliser taper 0.6 (assumed) enters the generator only in the tail's roll damping (`Clp`). The scan reads free slope (span 0.5264 m and area, no taper), τ (35 % chord elevator), the Stik-borrowed limits and CD90. A scratch build with taper 1.0 changed `Clp` −0.5273 → −0.5276 and the aileron rate 0.9335 → 0.9341, and left the scan's free slope, τ and every scan row identical.

## Installed reversals
`Dynamics.loads` pitch moment against elevator in 1° steps across ±22° (script `reversal_probe.gd` in the session scratch, not in the repository), steady downwash, zero rates and sideslip. 24 states: speed (13.0 m/s start, 1.05 Vs = 9.70 m/s) × α 4, 10, 16, 20, 25, 30° × power (stopped, full-throttle rpm). Power changes nothing here (no wake model: the Porter's `slipstream` is waived), so 12 distinct states. A reversal is an extra degree that lowers the response. A finer grid (α 2…40° every 1°, 156 states) checks it between the cells.

| Variant | 24 states up / down | 156 states up / down (worst N·m/°) |
| --- | --- | --- |
| B0 | 12 / 12 (worst −0.081 / +0.089) | 84 / 80 (−0.085 / +0.093) |
| 0.4 | 4 / 8 | 20 / 32 (−0.004 / +0.013) |
| **0.5** | **0 / 0** | **0 / 0** |
| 0.6 | 0 / 0 | 0 / 0 |

Weakest remaining slope at 0.5: up-elevator +0.020 N·m/° (α 20°, start speed) against +0.039 at 0.6. 0.5 already clears both directions, so unlike the P-51 and the jet the grid does not raise the choice: **0.5, 0.6 not flown** (neighbouring tenths are the rows above).

## Prediction (written 2026-12-17 before any flight measurement)
| Item | Prediction |
| --- | --- |
| Reversal cases | the 12 + 12 above disappear (grid, 0 / 0) |
| Trim, small stick, modes, roll, yaw, ground handling, twin's thrust effects | unchanged at zero tolerance: below the 12° local tail limit the camber part carries the same slope as the incidence part, and trim and the start sit at α 4–5° with elevator below 4° |
| Stall speed and break | wing-set, within 0.2 m/s; the break itself unchanged (the tail is not stalled at the break) |
| Full-up pull (22° throw) | max α after the break higher than B0 by 5–25° (the Extra's ±35° gave +26°, the P-51's 15° +0.3°) |
| Spin | entry flatter and slower, rotation turns in 6 s lower; both still recover; a spiral stays a spiral |
| Landing flare in ground effect | touchdown speed and sink within 1 %: the flare is attached (α under 12° at the tail) |
| Not predicted | snap roll and held stall, where the tail operates past its stall |

## Card against the prediction
Card v5, 17 tests (`trim_sweep`, `stall_power_off/on`, `vmax`, `modes`, `aero_sweep`, `hands_off`, `roll_rate`, `pitch_pull`, `loop`, `rudder_step`, `spin`, `takeoff`, `landing`, `stall_held`, `snap_roll`, `go_around`), reference backend, live app, `--data` scratch 0.5 against B0, 17/17 valid in both arms. Zero tolerance: 29 values moved in five tests, 12 tests identical.

| Predicted | Measured | |
| --- | --- | --- |
| Trim, modes, roll, yaw, takeoff, ground handling: no value moves | `trim_sweep` (26 points), `modes`, `aero_sweep`, `vmax`, `hands_off`, `roll_rate`, `loop`, `rudder_step`, `takeoff`, `go_around`, `snap_roll` identical (the roll and modes controls); the start α is 5.75°, not the 4–5° written above, with no effect | hit |
| Stall speed within 0.2 m/s | stall speed 9.34 m/s and α 19.4° unchanged | hit |
| Landing flare within 1 % | `landing` identical (sink 0.41 m/s, pitch 4.7°, rollout 27.1 m) | hit |
| Max α after the break +5…+25° at full up | `pitch_pull` α 21.8 → 22.1° at start speed, 20.6 → 20.8° at 0.8 Vmax; load factor and pitch rate unchanged | **miss** (+0.3°: a 1 s pull at 22° throw does not reach the tail's stall) |
| Spin entry flatter, slower; both recover | turns in 6 s 4.31 → 2.84 (right), 4.16 → 2.69 (left); max α 31.9 → 45.4°, 32.4 → 43.9°; both still `spin`, both recover (turns 0.38 → 0.21, 0.40 → 0.18; time 0.34 → 0.25 s right, 0.35 → 0.74 s left) | hit |
| Not predicted | `stall_power_off` height lost 19.3 → 13.1 m (recovery 1.91 → 1.92 s), `stall_power_on` −0.2 m and bank ±0.5°; `stall_held` neutral heading change −0.4 %, recovery 1.83 s both; snap roll unchanged (it never stalls the wing here) | new, small |
No regression in kind: no spin lost its recovery, no mode changed, no start failed.

## Changed leaves
| File | sha256 old → new | Change |
| --- | --- | --- |
| `guaro3d_twin_porter.json` | `5af60648…c78b` → `5d0cafd8…55fa` | one added leaf `aero.surfaces.horizontal.elevator_camber_fraction` 0.5 (`estimated`, source = scan and grid); JSON-aware diff against `HEAD`: nothing else; CRLF kept |
| `battery/guaro3d_twin_porter_pack.json` | `c818dbf5…1ec9` → `acf819f3…68fd` | the same leaf, nothing else |

`build_aircraft.py` (`CAM` in `MECHANISMS`, `CAMBER_FRACTION`, `RECORD2`) `--check` clean. The loader derives `elevator_camber_gain` = 0.5 τ = 0.2827. A landed-tree card (same 17 tests, no `--data`) equals the scratch candidate at zero tolerance (0 changes, 17/17 valid).

## Checks run (one Godot process at a time, checked runner, `ok` true)
- **Porter:** `test_guaro3d_twin_porter_launch` 16, `_model` 74, `_physics` 75, 0 failed; `_native_flight` skips (`GTP_NATIVE_SKIP`: the installed library's mirrored sources differ from the aircraft bytes, as expected).
- **Shared:** `test_trace_metadata` 698 (the Porter added to its `split-camber-v1` list), `test_downwash_lag` 26, `test_tail_rate_moments` 0 failed, `test_regime_consistency` 153, `test_lateral_regime_consistency` 114, `test_rate_regime_consistency` 310 (no row flipped, no exception moved), `test_damping_regimes` 20, `test_aircraft_data` 88, `test_aircraft_contract` 6,346, `test_aircraft_modules` 97, `test_ground_effect` 59, `test_rates` 98, `test_electric_data` 59, `test_electric_propeller_laws` 58, `test_half_power_start` 104, `test_runway_start` 20, `test_wind_flight` 54; 0 failed each.
- **Not this change:** the first `test_aircraft_data` run failed 2 checks (v1 fixture of the Stik with the other engineer's new camber leaf, before their fixture edit landed); it passes 88/88 after. No test needed a recorded number or tolerance changed.
- **Python:** `build_aircraft.py` and `fit_ground_effect.py` `--check`, `build_descriptors.py --check` (16 current), `build_catalog`, `build_profiles`, `build_runtime` `--check`, `fleet_ledger.py --check` (21 aircraft, 0 open gaps), `test_fleet_ledger` 19, `test_runtime_data` 38, `test_audit_prices` 12, `test_service_references` 7, `test_cost_profiles` 15 of 16 (the known "14 != 15"), `tools/ci/check-sources.sh` rc 0.
- **Identities:** Workshop descriptor (this airplane alone, `base_sha256`); `aircraft-costing.json` (`expected_source_sha256`) and `cost-profiles.json` (`source_hashes`) by hand, then the three crash-economics builders (`worked-examples.json`, app `catalog.json` and `cost-profiles.json` follow); `fleet_profile.json` (CAM present). `native_macos_domain.gd` has no Porter line. Old-hash grep (12 hex) under `app`, `research`, `tools`: no hits.

## Open
- **Native:** the Porter has no rows in `research/native-kernel/fleet.gd` or `fleet_campaign.py`; the library and receipt predate these bytes (not touched).
- The Porter's tail limits 12°/24° are the Stik's provisional values; no measured tail polar. The 1 s card pull never reaches the stalled tail (+0.3°), so deep-stall authority rests on the probe rows, not on a flown pull. Exact `.orfl` replay, tick cost and 0.4/0.6 on the card were not run.
