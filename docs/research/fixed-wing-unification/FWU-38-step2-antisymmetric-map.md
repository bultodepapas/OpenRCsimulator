# FWU-38 step 2: antisymmetric strip map (2026-12-17)

Step 2 of [FWU-38](FWU-38-roll-damping.md#repair-q5) in the [fleet plan](../../plans/fixed-wing-physics-unification.md). Loader-only change in `AircraftData._induced_map`; no aircraft data, `aero.gd` or native source changed. Labels: **C** computed here, **F** read from a file.

## Rule

Three equal-area strips per side overstate the map's rolling response by 12–17 % against the same map at 48 strips per side. The loader now stores

`E′ = E(a0)·P_S + (a0_A/a0)·E(a0_A)·P_A`,  `E(a) = (I + a·K)⁻¹`,

where `P_S = (I + J)/2` and `P_A = (I − J)/2`, and J pairs station k with station 5 − k (`station_ys` is mirrored). The runtime multiplies `E′` by the strip angles and then applies the one slope a0. A symmetric angle distribution is therefore lifted by `a0·E(a0)`, and an antisymmetric one by `a0_A·E(a0_A)`.
- a0 is fitted as before.
- `converged_roll_damping` builds the same Weissinger map with 48 equal-area strips per side and refits its own slope to the same target, `CLα` minus the tail share. Mirror symmetry splits the solve into a lift half and a roll half, and Newton iterates on the lift half. The result is the wing `Clp` (lift only, per p̂).
- `antisymmetric_slope` bisects a0_A over [0.1, 50] so that the six-strip `Clp` equals that target.

No key is added: the native decoder accepts only listed envelope keys. Row sums are unchanged because `P_A·1 = 0`, and that holds for any pairing permutation. Mirror pairing is what makes "symmetric" mean physical symmetry. The tailless map is also planar and unswept (`strip_influence`), and twist, elevon coverage and flap coverage are stored mirrored, so the pairing holds there too.

## Proof of properties 1–3 (C)

| Property | Evidence | Result |
| --- | --- | --- |
| 1. Old against new loader, key by key | Scratch harness on 20 loadable files (9,139 leaves) and identical bytes. The baseline is the current file with only the step-2 hunks reverted | Only `induced_map` differs beyond rounding. `wing_polar.slope` and `tangents` differ by ≤ 4.2e-16 relative (EXG, AV) and the X99's `wing_cm_ac` by 2.7e-16, because both read the map's row mean. Bit-identical: `strip_slope`, `strip_cl0`, `strip_row_sum`, `strip_alpha_zero`, `station_chords`, every `horizontal.*` free-tail input, ground-effect data and the tailless `station_x`, `station_shift`, `tau` and `moment_per_rad` |
| 1. Symmetric response, row sums | 100–200 random symmetric vectors per airplane, all 20 files | Response matches E(a0) within ≤ 1.4e-14. Row sums match `strip_row_sum` within ≤ 3.1e-16 |
| 2. Target met | `strip_roll_damping(E′)` against the 48-strip value | Within 1e-10. Six-strip `Clp` at a0_A equals the 48-strip `Clp` to 4 digits on every file |
| 3. Linearity | Random vectors split into P_S and P_A parts | Within ≤ 2.8e-14. The antisymmetric part matches `a0_A·E(a0_A)` within ≤ 3.4e-14 |

The record's "3" and "48" columns reproduce to 3 digits on all nine airframes.

## Per airplane (C)

Wing `Clp` is from the strip map. Local `Clp`, local `Clδa` and the helix ratio are at the start-speed trim about the CG. They use the frozen scratch copies before and after on identical data. The helix ratio is local over oracle, from `test_lateral_regime_consistency`.

| Airplane | a0 → a0_A | Wing `Clp` before / after (= 48-strip) | Local `Clp` | Local `Clδa` factor | Helix ratio |
| --- | --- | --- | --- | --- | --- |
| Stik family | 6.082 → 4.609 | −0.4738 / −0.4100 | −0.485 → −0.422 | 0.861 | 0.93 → 0.92 |
| EXG | 5.406 → 4.475 | −0.4467 / −0.3965 | −0.459 → −0.409 | 0.889 | 1.31 → 1.31 |
| EXE, BG | 5.416 → 4.486 | −0.4502 / −0.3997 | −0.467 → −0.416 | 0.889 | 1.24 → 1.24 |
| GTP | 5.439 → 4.589 | −0.5648 / −0.5042 | −0.583 → −0.523 | 0.890 | 1.26 → 1.26 |
| P51 | 5.141 → 4.396 | −0.4348 / −0.3920 | −0.448 → −0.405 | 0.903 | 1.25 → 1.25 |
| F4U | 4.731 → 4.012 | −0.4033 / −0.3619 | −0.418 → −0.376 | 0.898 | 1.32 → 1.32 |
| AV | 5.581 → 4.620 | −0.4638 / −0.4116 | −0.491 → −0.439 | 0.888 | 1.25 → 1.24 |
| TL | 5.435 → 4.527 | −0.5463 / −0.4854 | −0.561 → −0.500 | 0.886 | 1.30 → 1.29 |
| X99 | 5.831 → 5.172 | −0.4431 / −0.4094 | −0.452 → −0.418 | 0.926 (elevons) | 0.55 → 0.55 |

`Clδa` and `Clp` fall together, so the attached roll helix barely moves. The `test_lateral_regime_consistency` roll exceptions stay needed and unchanged.

Post-stall rolling moment `Cl` at α 16° and p̂ 0.1, local law:
- Stik 0.0367 → 0.0321, EXG −0.0152 → −0.0187, AV −0.0061 → −0.0080, TL 0.0063 → 0.0071.
- At α 25° and β 10° it is unchanged on every airplane, because the strips there are fully separated.

`test_spin` still passes 8/0. Its autorotation gain at the break is 0.740 → 0.700, its sustained rate 1.39 → 1.33 rad/s, and its inventory-asymmetry roll 8° → 2°. `test_extra_post_stall` passes 7/0 in the repository. It reports post-stall `Clp` at 16–18°: −0.162/−0.210/−0.244 → −0.223/−0.261/−0.289.

## Aileron effectiveness owed (C)

`research/aero/aileron_effectiveness.py` now uses `E′` by default; `antisymmetric_fit=False` gives the old value. Roll is linear in τ, so τ_new = τ_old / factor. Until the data follows, local `Clδa` is low against the oracle by:

| Data | τ authored → owed | Local `Clδa` low by | Generator |
| --- | --- | --- | --- |
| Stik, 61FX, 55AX, FS64V, electric 6S | 0.215115 → 0.249700 | 13.9 % | D11-R1, hand-authored |
| Synthetic electric 4S/6S (both pack variants) | 0.144 (provisional) → 0.249700 | 42 % (33 % before) | flight-repair note |
| EXG | 0.467909 → 0.526618 | 11.1 % | `ex05/derive_physics.py` |
| EXE, BG (copy) | 0.535681 → 0.602843 | 11.1 % | `extra-300-electric/build_aircraft.py` |
| GTP | 0.473050 → 0.531305 | 11.1 % | `guaro3d-twin-porter/build_aircraft.py` |
| P51 | 0.277860 → 0.307822 | 9.6 % | `p51-05/derive_physics.py` |
| F4U | 0.276621 → 0.307926 | 10.1 % | `F4U-07/derive_physics.py` |
| AV | 0.380630 → 0.428529 | 11.1 % | `av06/derive_physics.py` |
| TL | 0.305408 → 0.344781 | 11.5 % | `tt07/derive_physics.py` |
| X99 | none: elevon τ is fitted to `CLδe` | local 16 % above the oracle before, 7 % above after | — |

Every generator `--check` above, and the EXG and F4U `test_physics_invariants.py`, now reports stale data. With `antisymmetric_fit=False` patched in, all seven report current, so the staleness is this rule alone.

Ordering estimate (C, linear scaling, not run): once τ is re-derived, local helix ratios rise by 1/factor, to 1.38–1.47. That exceeds every roll exception band (0.27–0.35). FWU-38 step 1, the oracle repair, should land with or before each airplane's τ. The Stik reaches 1.07, inside the default band.

## Tests

- **New and extended:** `test_strip_antisymmetric` 21/0 (new); `test_strip_induced` 67/0, against the Python reference's new lines; `research/aero` unittest 30/0, with `test_aileron_effectiveness` at 9.
- **Passing without changes:**
  - Lift and lateral consistency: `test_aircraft_data` 88, `test_regime_consistency` 143, `test_lateral_regime_consistency` 153, `test_damping_regimes` 20.
  - Handling: `test_handling` 9, `test_rudder_authority` 34, `test_extra_handling` 13, `test_extra_roll_coupling` 17, `test_p51_handling` 19, `test_avanti_handling` 47, `test_timber_handling` 36, `test_moonrunner_x99` 37.
  - Ground effect and the separated offset: `test_tailless_ground_effect` 52, `test_ground_effect` 58, `test_wing_separated_offset` 774.
  - Strip and aero laws: `test_tail_rate_moments`, `test_aero` 23, `test_aero_continuity` 64, `test_aero_flow` 32,501 comparisons, `test_downwash_lag` 26, `test_generator_rate_datums` 281, `test_spatial_aero_continuation` 91, `test_spatial_wind_aerodynamics` 231, `test_spin` 8.
- **`test_induced_integrity` 177/0, after a fix:** a three-strip a0 at its 50 1/rad bound needs a 48-strip slope of several hundred. The converged slope is reference arithmetic, so it is now bounded only by finiteness and 1e4.
- **`test_modes` 42/0, after a re-record:** 10 m/s roll τ 0.07259273 → 0.08317929, dutch roll 0.53017550 → 0.54391808 Hz, spiral 0.25744320 → 0.26987203 1/s.
- **`test_yaw_damping`:** its open R02 gate already failed before this change. Its worst error moved from 7.57 % to 7.88 % (limit 7 %).
- **The Stik's owner-facing roll rates are unchanged:** 145.2 → 145.1 °/s and 189.8 → 189.8 °/s, because they are flown in the attached oracle.

## Golden flights (Stik, not re-recorded)

`glide_15` replays within 7e-15. `roll_15`, `pull_throttle` and `rudder_doublet` fail:
- First state difference: tick 1, at 8e-19.
- First difference above 1e-9: ticks 61, 63 and 121, all with blend weight 0.
- First blend weight above 0: ticks 140, 116 and 142.
- Final error: 0.22–0.25 m.

The early cause is `Aero.wing_wake_velocity`, the tail's wake source in both regimes. It weights each strip's lift by its own plane speed, which varies along the span with roll rate. Antisymmetric strip lift therefore reaches the tail's downwash at second order, before the local law blends in.

## Limits

- Native: no C++ change is needed (`nk_kernel.cpp` decodes `induced_map` as data), and `oracle.gd` parity sees only the data. The package receipt pins `aircraft_data.gd`, whose hash had already changed before this step. A rebuild is still required.
- Loader cost: about +30 ms per airplane load (Stik 22 → 58 ms, measured once). The 240 Hz path is unchanged.
- The target is the converged map, not the lifting-surface value; FWU-38 step 1 owns the oracle side.
- The record's "post-blend only" expectation does not hold for the wake source: see the golden flights above.
