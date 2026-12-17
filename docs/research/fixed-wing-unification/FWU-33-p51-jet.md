# FWU-33 on the P-51D and the Sebart Avanti S jet (2026-12-17)

Split elevator camber (`aero.surfaces.horizontal.elevator_camber_fraction`, "split-camber-v1") from each tail's own scan, kind D of the [fleet plan](../../plans/fixed-wing-physics-unification.md), after the [Extra 300S](FWU-extra-300s-landing.md), [F4U](FWU-f4u-landing.md) and [Turbo Lumber](FWU-33-34-turbo-lumber.md). One byte change per airplane through `research/p51/p51-05/derive_physics.py` and `research/avanti-s/av06/derive_physics.py`; no loader change (both load with flaps, retractable gear and the jet's polar). Both landed.

## Scan and fraction

`tail_camber_scan.gd` on each airplane's own loaded tail at its own throw (P-51 15°, jet 30°, both up and down; the loaded free slope, τ, 12°/24° limits, CD90 1.2).

| | Free slope /rad | τ | Min dCN/dδ at 0, f = 0 / 0.4 / 0.5 / 0.6 / 0.7 (/rad) | Peak CN gain at the throw, f = 0 / 0.6 |
| --- | --- | --- | --- | --- |
| P-51D | 3.286 | 0.5653 | −1.680 / −0.285 / **+0.063** / **+0.410** / +0.756 | 0.001 / 0.306 |
| Jet | 3.404 | 0.5511 | −1.764 / −0.330 / **+0.028** / **+0.385** / +0.741 | −0.014 / 0.614 |

The rule (first tenth with positive small-signal authority) gives 0.5 on both, with a thin margin. The scan covers the up side only. The installed count below adds the down side, as the F4U record did, and 0.5 still leaves reversals there, so **0.6 is chosen for both** (`estimated`, margin +0.410 and +0.385; 0.5 was not flown). Fractions do not transfer: the Extra's and the Gasser's 0.5, the F4U's 0.6 were each scanned on their own tail.

## Installed reversals

`Dynamics.loads` pitch moment about the CG against elevator in 1° steps across ±throw, steady downwash, zero rates and sideslip. 48 states: speed (start speed, 1.05 Vs) × α 4, 10, 16, 20, 25, 30° × flap (0, landing) × power (stopped, full-throttle steady rpm). A reversal is an extra degree that lowers the response. The probe is a scratch script, not in the repository.

| Variant | P-51D up / down | Jet up / down |
| --- | --- | --- |
| B0 | 19 / 23 (worst −3.57 / −5.00 N·m/°) | 24 / 40 (worst −1.91 / −2.11) |
| 0.4 | 12 / 15 | 12 / 24 |
| 0.5 | 0 / 2 (worst −0.08) | 0 / 16 (worst −0.19) |
| **0.6** | **0 / 0** | **0 / 0** |

Deep-stall up-elevator slope at α 20 / 25 / 30° (start speed, flaps 0, power off, N·m/°): P-51 −2.18 / −3.57 / −3.40 → +1.42 / +0.87 / +2.06; jet −0.64 / −1.91 / −1.83 → +0.97 / +0.44 / +0.50.

## Prediction (written before the flight cards) against the card

Card v5, reference backend, frozen app, `--data` (17 tests: `trim_sweep`, `stall_power_off/on`, `vmax`, `modes`, `aero_sweep`, `hands_off`, `roll_rate`, `pitch_pull`, `loop`, `rudder_step`, `spin`, `takeoff`, `landing`, `stall_held`, `snap_roll`, `go_around`); 17/17 valid in all four arms. Zero tolerance: the P-51 moved 55 values, the jet 62. The static counts above were taken while choosing the fraction; everything else was predicted first.

| Predicted | Measured | |
| --- | --- | --- |
| Small stick, trim, modes, roll, yaw, ground handling: no value moves (below the 12° local limit the camber part carries the same slope as the incidence part) | P-51: 13 of 17 tests identical. Jet: 10 of 17 identical, landing rollout 122.0 → 121.6 m. `trim_sweep`, `modes`, `aero_sweep`, `vmax`, `roll_rate`, `rudder_step`, `loop`, `takeoff`, `go_around` unchanged on both | hit |
| Stall speed and break set by the wing (within 0.2 m/s) | P-51 stall tests unchanged. Jet 13.95 → 13.96 m/s; `stall_power_on` α +0.9° | hit |
| Max α after the break a few degrees higher at full up | P-51 `pitch_pull` α 20.3 → 20.6° (+0.3); jet 31.2 → 58.0° and 30.7 → 56.7° at 0.8 Vmax, peak load 11.55 → 10.12 g | P-51 small, jet **+26°, far above** |
| Spin entry flatter, slower rotation; P-51 still recovers | P-51 turns in 6 s 2.05 → 1.69 (left), 2.76 → 2.08 (right), both still spins | hit |
| Forward stick recovers at least as well | P-51 left 0.94 → 2.22 turns (1.42 → 2.51 s), right 0.39 → 0.51 turns; both recover | **miss** |
| Jet spin is the doubtful case | Both entries become spirals (no spin), α 44 → 63°, recovery 0.60 → 0.18 turns and 0.39 → 0.17: no regression in kind | miss (better) |
| Flare with full flap unchanged (P-51), more rotation authority (jet) | P-51 landing identical; jet landing −0.3 % | hit |
| Deep-stall authority turns positive | Probe rows above | hit |
| Not predicted | Snap roll: the P-51's autorotation now ends 109° (left) and 56° (right) short of the finish, where B0 rotated on to 865° and 799° before the stop; the jet's max α 43 → 98° and height lost 49 → 119 m. `stall_held` (neutral) P-51 max rotation 116 → 95 °/s | new |

## Changed leaves

| File | sha256 old → new | Change |
| --- | --- | --- |
| `p51d_mustang_120.json` | `2f6673d8…5a17` → `d8229469…cbc1b` | one added leaf `elevator_camber_fraction` 0.6 (`estimated`); CRLF kept; JSON-aware diff: nothing else |
| `sebart_avanti_s_a200.json` | `1096be89…028c` → `46520f12…e829` | the same leaf, nothing else |

Each generator's `derivation.md` gains the note row. `derive_physics.py --check` is clean for both. The leaf is read by the loader into `elevator_camber_gain` = 0.6 τ (P-51 0.339, jet 0.331).

## Checks run (one Godot process at a time; checked runner, `ok` true unless stated)

- **P-51:** `test_p51_envelope` 17, `_flaps` 12, `_ground` 14, `_handling` 19, `_lights` 13, `_retracts` 14, 0 failed.
- **Jet:** `test_avanti_gamepad` 29, `_gamepad_flight` 22, `_ground_effect` 23, `_handling` 47, `_pitch_reference` 21, `_rudder` 33, `_smoke` 29, `_yaw_flight` 28, 0 failed. `test_avanti_keyboard` 39 checks, 1 failed ("sustained endpoint reaches deep model separation before release"), the same line on the frozen B0 app.
- **Shared (both airplanes landed):** `test_trace_metadata` 698 (both ids added to its `split-camber-v1` list), `test_downwash_lag` 26, `test_tail_rate_moments` 0 failed, `test_regime_consistency` 153, `test_lateral_regime_consistency` 114 (no exception changes), `test_damping_regimes` 20, `test_aircraft_data` 88, `test_aircraft_contract` 6,340, `test_aircraft_modules` 97, `test_ground_effect` 59, `test_half_power_start` 104, `test_runway_start` 20, `test_wind_flight` 54. All ran on the P-51-only tree first (same counts; contract 6,339).
- **Python:** both generators `--check`; `test_fixed_brake_legacy` 34; `test_runtime_data` 38, `test_audit_prices` 12, `test_service_references` 7, `test_cost_profiles` 15 of 16 (the known "14 != 15"); `test_fleet_ledger` 19; `test_physical_identity_sources` 7, `test_modules` 7, `test_migrate` 12, `test_contract` 5, `test_schema_v2`, `build_schema --check`.
- **Fixed-brake gate** (frozen app copy, run once after both landings): "Fixed brake candidate: 258 checks, 0 failed" and "Fixed-brake: all 16 beta1 original goldens and beta2 same-host candidate values and digests match" (exit 0; the four gate aircraft, with the P-51 and jet chains extended by one exact block each). Evidence JSON kept under `tmp/fixed-brake-evidence/fixed-brake-5n_i9nae`; copy and heavy subdirectories deleted.
- Not run: `test_yaw_damping`, `test_workshop_store`, `test_spatial_powered_stage` (known reds), `test_native_*` (the installed library predates these bytes), exact `.orfl` replay, tick cost, conformance baseline, flaps in flight beyond the card's landing, 0.5 on the card.

## Identities

Workshop descriptors (each airplane alone; `--check` 16 current); `aircraft-costing.json` and `cost-profiles.json` pins by hand, then `build_catalog`, `build_profiles`, `build_runtime` (`--check` clean; `worked-examples.json` follows the costing hash); both pins in `app/sim/native_macos_domain.gd`; `fleet_profile.json` (CAM now present on both, `--check` clean, 0 open gaps); the fixed-brake chains `P51_FWU_EDITS`, `AVANTI_FWU_EDITS` (one exact block each, as the Extra's) and `P51_CURRENT`, `AVANTI_CURRENT`. Old-hash grep: only `research/native-kernel/**` and `app/native/**` remain, untouched.

## Open

- **Native rows to renew** (not touched): `research/native-kernel/fleet.gd` (P-51 `aircraft_sha256` line 50 and its rows 62, 79, 97, 114; jet rows 65, 82, 100), `fleet_campaign.py` (P-51, line 60), `app/native/kernel/build-receipt.json` lines 81 and 82, the library and its receipts.
- The camber margin at 0.5 is thin, at 0.6 it is large; no measured tail polar for either airplane. The tail limits 12°/24° are the Stik's provisional values.
- The jet's pull-up now reaches α 58° in one second of full up elevator: a pilot's view of that, and of the P-51's slower left-spin recovery (2.2 turns), is open. The snap roll's autorotation ends early on the P-51; its FAI-style execution is a judgement for the owner.
- Flaps with the camber in the wing wake, hinge loads and the real hinge limit: FWU-42/43, D6-SRV.
