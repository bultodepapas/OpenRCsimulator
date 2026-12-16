# FWU-39, FWU-30/37/25 and FWU-31 on the Avanti S jet (2026-12-16)

The third data adoption of the [fleet plan](../../plans/fixed-wing-physics-unification.md), after the [Turbo Lumber](FWU-30-37-turbo-lumber.md) and the [P-51](FWU-30-37-p51.md). Five mechanisms were qualified alone on scratch copies; four landed as one byte change of `sebart_avanti_s_a200.json`. The fuselage yaw term `body_cn_beta` (FWU-41) was qualified and left out.

## Identity

- Started from `bbf27e171` with the P-51 and Turbo Lumber adoptions uncommitted in the tree. Generator: `research/avanti-s/av06/derive_physics.py` and its `derivation.md`; new wrapper `fit_ground_effect.py` writes `vlm_ground_effect.json` beside it. No input file changed.
- `sebart_avanti_s_a200.json` `77674df1…d220b9` → `cde5e976…345fc3`, CRLF kept. Changed: the values and sources of `Clb`, `Clp`, `Clr`; added four `aero.surfaces` keys and `aero.ground_effect`. Every other byte is unchanged.
- **FWU-39.** The fin's roll arms in `Clb`, `Clp` and `Clr` are built about the flight CG and transferred once to the reference point, 5.2 mm below it: `Cl_ARP = Cl_CG − CY_fin·(z_ARP − z_CG)/b`. `Clb` −0.139170 → −0.140897, `Clp` −0.606879 → −0.607291, `Clr` 0.123898 → 0.124915. `Cldr` takes its height from the reference point, which is 0, so its value is unchanged. The [FWU-39 table](2026-12-16-oracle-moment-references.md) estimated +0.0032 for `Clb` from the dry `plan_cg` height of 9.7 mm. The runtime's datum is the inventory CG with fuel, 5.2 mm, which `test_lateral_regime_consistency` also prints. The correction is therefore 0.0017 (1.2 %).
- **FWU-30 and FWU-37.** `wing_body_cl_beta` is −0.0603805 /rad and `body_cy_beta` is −0.1948773 /rad (`derived`). Each is the exact unrounded residual of the serialized `Clb` or `CYb` minus the loader's fin term, closed in `check_consistency`. Before M1 the dihedral residual was −0.0587. `body_crossflow_area` is 0.368450 m² (`estimated`): 0.65 × 1.4 × 0.404890 m² of side area over the fuselage stations from nose to tail cone. The canopy, intakes, gear and fin are left out. L/h is 8.4.
- **FWU-25.** `body_crossflow_position` [0.031297, 0, 0.012418] m is the centroid of the same side profile, 199 mm *ahead* of the CG and 7 mm above it. The long nose puts it there.
- **FWU-31.** The ground-effect law has induced c 18.809, e 1.1932 (rms 0.004) and tail c 16.813, e 1.3857 (rms 0.019). The fit uses the P51-20 image lattice on the polyline wing (15° quarter-chord sweep, kinked trailing edge, dihedral, strip incidences) and the stabilizer at 65 mm. The P51-20 Trefftz drag reads the wash at bound-vortex midpoints, which is valid only on an unswept bound line. On this wing it gave e 1.76 and negative drag near the ground. The wrapper therefore takes the drag on trailing legs moved to one station: e is 1.01 for a swept and for an unswept trapezoid, and 0.93 for the twisted jet wing. With the ARP 0.236 m above the wheel bottoms (h/b 0.118), the lattice gives a same-CL induced-drag ratio of 0.60.

## Prediction (the lead's, written before the runs)

After M2 and M3 the Clβ ratio is 0.96–1.04 and the CYβ ratio 0.95–1.00. Cnβ is 1.00–1.05 without M3b and higher with it, assuming an aft centroid. The roll helix stays at 1.25. M1 moves the oracle Clb by +2 %, with nothing visible in trim. M4 does nothing away from the ground. In the flare, induced drag falls by about a fifth and the trim needs 2–3° more up-elevator. Touchdown speed and float rise slightly, and the takeoff roll shortens slightly. Rudder rolls the airplane more, the spin entry rolls more, knife-edge sinks less, and full-aileron roll rate falls a few percent.

## Per-variant lateral derivatives

Local against oracle at the 29 m/s level trim (α 4.0°), from `test_lateral_regime_consistency.gd` on scratch files. The loader accepted every variant.

| Variant | CYβ oracle/local (ratio) | Clβ | Cnβ | p̂ helix |
| --- | --- | --- | --- | --- |
| Baseline | −0.898/−0.662 (0.74) | −0.1368/−0.0789 (0.58) | 0.1916/0.1948 (1.02) | 0.227/0.284 (1.25) |
| M1 | −0.898/−0.662 (0.74) | −0.1385/−0.0789 (0.57) | 0.1916/0.1948 (1.02) | 1.25 |
| M1+M2 | 0.74 | −0.1385/−0.1392 (1.00) | 1.02 | 1.25 |
| M1+M3 | −0.898/−0.893 (0.99) | 0.57 | 0.1916/0.1920 (1.00) | 1.25 |
| M1+M2+M3 | 0.99 | −0.1385/−0.1386 (1.00) | 1.00 | 1.25 |
| + M3b (landed with M4) | 0.99 | −0.1385/−0.1388 (1.00) | 0.1916/0.1888 (0.99) | 1.25 |
| + M5 `body_cn_beta` −0.0449 | 0.99 | 1.00 | 0.1467/0.1440 (0.98) | 1.25 |

Without the crossflow area the local CYβ is −0.8562, which equals the fin plus the body. The crossflow slope at α 4° adds −0.037. M4 changes nothing at 100 m.

## Moments about the CG against sideslip

Production blend at 29 m/s, α 4.0° and trim elevator, with zero rates. qSb is 723.5 N·m, and the blend is fully local from 15°.

| β (°) | 5 | 10 | 15 | 20 | 25 | 30 | 40 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| N, M1 only (N·m) | 12.10 | 24.46 | 33.86 | 28.54 | 26.49 | 31.47 | 40.68 |
| N, crossflow at the ARP | 12.10 | 24.24 | 33.12 | 27.46 | 25.02 | 29.59 | 37.95 |
| N, crossflow at the centroid (landed) | 12.10 | 23.69 | 30.82 | 23.50 | 19.02 | 21.22 | 24.18 |
| L, M1 only (N·m) | −8.75 | −13.69 | −13.72 | −11.57 | −10.74 | −12.75 | −16.49 |
| L, landed | −8.75 | −17.47 | −24.62 | −18.62 | −10.84 | −12.94 | −16.87 |

Directional stability stays positive. The forward centroid lowers it by 9 % at 15°, 28 % at 25° and 41 % at 40°, where Cn falls from 0.0562 to 0.0334. This is the physical sign for a fuselage whose side area lies ahead of the CG. The rolling moment keeps its stabilizing sign at every angle.

## Ground effect

`test_avanti_ground_effect.gd` checks the clean wing, takeoff flaps (20°) and landing flaps (50°) at 22 m/s and α 4°, with the wheels on the ground (ARP h/b 0.118).

| Flap | Lift at the same α | Drag at the same lift | Tail ΔCm (up-elevator) |
| --- | --- | --- | --- |
| 0° | +15.6 % | −8.0 %, α 3.46° | −0.025 (1.5°) |
| 20° | +20.8 % | −13.0 %, α 2.32° | −0.055 (3.3°) |
| 50° | +16.3 % | −5.8 %, α 2.49° | −0.078 (4.7°) |

The clean drag saving is 44 % of the free-air k·CL² drag. The loads are byte-identical to the no-ground loads at 30 m and at the 5.0 m reach height. All loads are finite from two spans down to the wheels and from −12° to 40° α.

On the card, ground effect alone shortens the takeoff roll from 66.7 to 66.3 m (liftoff 26.52 → 26.47 m/s). At touchdown, speed goes from 22.82 to 22.89 m/s, the point from 28.8 to 29.8 m past the threshold, pitch from 6.5° to 5.7° and sink from 0.47 to 0.44 m/s; the rollout shortens from 124.3 to 120.3 m.

## Flight card (v5, reference backend, frozen app, `--data`; 13 tests)

- **Attribution.** M1 alone moves 10 values (knife-edge pitch, rudder-step bank +2.6 %). M1+M2+M3 against M1 moves 96 values, and M3b adds 57 more.
- **Spin.** Baseline: both arms are a spiral with no spin. After M2+M3, both are spins with 2.31 turns in 6 s. With M3b they reach 2.58 turns and α 45°, recovered in 0.75 turns.
- **Rudder step.** Right-arm bank after 2.75 s goes from 94.1° to 116.2°, and peak roll rate from 63 to 94 °/s.
- **Snap roll.** Mean roll rate falls from 149 to 108 °/s, and the rotation stops after −6° to −8° instead of 135–143°.
- **Aerodynamic sweep and knife-edge.** CY at β 20° goes from −0.134 to −0.259, and the knife-edge side-force margin from 2.08 to 4.77. Full-rudder knife-edge sink falls from 8.01 to 7.76 m/s; the rudder stays saturated.
- **Roll rate.** It changes from −3.4 % (1.3 Vs) to +1.4 % (0.8 Vmax).
- **Other tests.** In the power-off stall, bank in the first second rises from 22.9° to 24.9°. Trim, `vmax`, `modes` and `hands_off` stay within about 1.6 %.
- **Landed tree.** Live app, no `--data`: 0 changes at zero tolerance against the candidate.

## M5 `body_cn_beta` (FWU-41), qualified and left out

The DATCOM fuselage couple, −0.0449 /rad, lowers the oracle Cnβ by 23 %. The Dutch roll is not less damped: card `modes` ζ rises from 0.176 to 0.199 at the start speed (+13 %) as the frequency falls from 1.145 to 1.010 Hz, and in the release cases of `test_avanti_yaw_flight` the log-decrement ζ is equal or higher. Peak β rises by 25–30 %, late β doubles to 0.071° at 45 m/s, and the full-stick release rebound reaches −37.1 °/s against the test's 38 °/s bound.

It fails on other grounds. `test_avanti_handling`'s commanded stall-rotation recovery fails, ending at α 76° and 5.0 rad/s. Neither card spin recovers (15 turns at α 85°). The rudder step rolls the wrong way, right rudder ending at −122° bank, because β reaches 25°, past the 15–25° dihedral fade. `derivation.md` keeps the estimate as "omitted" with this reason.

## Prediction against measurement

These came in as predicted: Clβ 1.00, CYβ 0.99, Cnβ 1.00 without M3b, the roll helix at 1.25, M4 with no change away from the ground, a longer float and a slightly shorter takeoff roll, more roll from rudder, a more roll-coupled spin entry, less knife-edge sink and roll rate within a few percent.

These missed. M1 moved Clb by 1.2 %, not 2 %, because of the CG height (see Identity). With M3b, Cnβ fell to 0.99 instead of rising, because the centroid is ahead of the CG. Induced drag fell by about 40 % at wheel height, matching the lattice, not by a fifth. The clean flare needs 1.5° of up-elevator; the 2–3° prediction fits the takeoff-flap case (3.3°), and landing flaps need 4.7°. Touchdown speed rose by only 0.3 %, and the unpredicted rollout shortened by 3 %.

## Checks run

- **Godot, landed tree, 0 failures each:**
  - `test_lateral_regime_consistency` 156: the jet's CYb and Clb exceptions were removed and roll 0.27 was kept.
  - `test_body_side_force` 46: the jet joined the reverse-flow loop.
  - `test_avanti_ground_effect` 23 (new).
  - Jet: `test_avanti_smoke` 29, `test_avanti_handling` 47, `test_avanti_gamepad_flight` 22, `test_avanti_yaw_flight` 28, `test_avanti_rudder` 33, `test_avanti_pitch_reference` 21.
  - Flaps and gear: `test_flap_aero` 28, `test_retractable_gear` 77.
  - Body and ground effect: `test_wing_body_roll` 16, `test_body_crossflow_position` 26, `test_ground_effect` 58.
  - Economy and data: `test_economy_catalog` 180, `test_cost_profiles` 83, `test_aircraft_modules` 95.
  - macOS domain: `test_native_macos_domain_world` 9 and `test_macos_fleet_domain.gd` 1978.
  - The same eight jet tests passed on the baseline. `test_native_macos_start_guard` exits 0 but SKIPS, because the installed library is stale.
- **Python:**
  - Jet generators: `derive_physics.py --check`, `fit_ground_effect.py --check`, `av14/test_geometry_inventory.py`.
  - Aircraft standardization: `test_modules`, `test_schema_v2`, `test_physical_identity_sources`, `test_migrate`.
  - `research/aircraft-data/schema/test_contract.py` (5 tests). Its v1 view now omits the v2-only crossflow position (`cases.py`); 67 cases failed before that fix.
  - `fleet_ledger.py --check` (clean; only the jet entry changed) and `test_fleet_ledger.py`.
  - Identities: `build_descriptors.py --check`, the three crash-economics generators `--check`, `test_fixed_brake_legacy.py` (26) and `tools/ci/check-sources.sh`.

## Identities

- **Renewed:**
  - The Workshop descriptor, written alone.
  - Economy pins, by hand, then the three generators. Only the jet's hash and whole-file hashes moved.
  - The `native_macos_domain.gd` pin and `fleet_profile.json`.
  - `tools/godot/fixed_brake_legacy.py`: `AVANTI_PRIOR` is now `77674df1…` and `AVANTI_CURRENT` is the new hash. The exact FWU blocks recover the prior bytes, and the AV-17-R4 Cmq step remains chained to `AVANTI_R4_PRIOR` `048305d4…`.
- **Open:**
  - The fixed-brake gate (`tools/godot/fixed_brake_legacy.py`) was run on the Linux pins after this landing. Its matched reference first refused the jet: `/aero/surfaces/body_crossflow_position: unknown field`. The gate now admits the field as it admits `wing_separated_force_offset`: the contract overlay adds it to the conventional surfaces rule, and the candidate's exact decoder joins the historical normalized model. The historical evaluator still applies the crossflow force at the ARP. On the re-run, all 16 beta1 goldens passed. The jet's checkpoint, full checkpoint value (including the configuration hash) and three-tick digest equal the candidate's. Its launch is symmetric level flight at 30 m with side velocity, Fy, Mx and Mz exactly 0, above the ground-effect reach. A third run also admits the P-51 FWU data (exact blocks back to the reference's own pinned P-51) and the two trace declarations `elevator_model` and `propeller_h_force` from `b3e343110` and `826e6a16a`, which state the old owner's own laws. The Extra, Stik and jet then match on every field, and the P-51 matches on checkpoint, metadata and three-tick state. A fourth run also gives the reference the full-precision header encoding of `fuel_capacity_kg` and `fuel_unusable_kg` from `431dedf8d`, which changes only how those two values are written. That run passed: `Fixed brake candidate: 258 checks, 0 failed` and `Fixed-brake: all 16 beta1 original goldens and beta2 same-host candidate values and digests match`. All four aircraft are identical on every digest and full value (Linux, reference engine path; not physical validation).
  - The native library and receipts (`app/native/kernel/*` still pins `77674df1…`) and the jet rows in `research/native-kernel/fleet.gd` and `fleet_campaign.py`, left to the native rebuild step.
  - Done on 2026-12-16 ([native renewal](2026-12-16-native-renewal.md)): the jet's crosswind runway start is no longer refused. Both backends start it, with identical pairs. The body lateral terms make it feasible, not ground effect, and its boundary row was removed.
  - Exact `.orfl` replay, tick cost and the conformance baseline.
- **Deliberately unchanged:** trailer shot plans r5–r7, `docs/media` and records under `docs/research`.

## Limits

Every new value rests on estimated inputs. There is no flight identification and no physical validation. η 0.65 is the Extra's value at L/h 6.7, and c_d 1.4 is for a rounded rectangle; a round section gives about 1.2. The lattice has no fuselage and no flaps. The local dihedral couple still fades over 15–25° of sideslip, which is what turns `body_cn_beta` into a roll reversal.
