# FWU-38 step 1 on the MoonRunner X99 (2026-12-17)

Step 1 of [FWU-38](FWU-38-roll-damping.md#repair-q5) for the flying wing, after the [antisymmetric map](FWU-38-step2-antisymmetric-map.md) and the [FWU-24/31/25/34 landing](FWU-moonrunner-landing.md). Labels: **F** read from a PDF table in `references/` (all opened), **C** computed, **M** measured. Not flight validated.

## Evidence (F) and decision

Every published `Clp` for the X8 found in the repository's sources and the local library (S02 gives none). δa convention: S03/S04/S05 (δel−δer)/2; S01 and S08 conventions unverified.

| Source | Method | `Clp` | `Clδa` | `Clβ` | `Cnr` |
| --- | --- | --- | --- | --- | --- |
| S05 Løw-Hansen 2026, Table 12 (this model's set) | flight id, 18 m/s | −0.2124 | 0.0865 | −0.0644 | −0.1069 |
| S03 Løw-Hansen 2024, Table 6 | flight id | −0.316 | 0.101 | −0.106 | −0.060 |
| S04 Løw-Hansen 2025, Table 8 (same campaign as S03, overlap not verified) | flight id | −0.313 | 0.102 | −0.108 | −0.050 |
| S08 KhAI 2018, Table 5 (4.5 kg airframe) | flight id, analytic start values or bounds | −0.467 / −0.472 | 0.141 / 0.036 | −0.099 / −0.007 | −0.122 / −0.023 |
| S08, Table 6 | flight id, measured-signal bounds | −0.238 / −0.159 | 0.026 / 0.018 | −0.008 / −0.005 | −0.030 / −0.033 |
| S01 Gryte 2018, Table V | XFLR5 (tunnel: no `Clp`) | −0.404 | 0.202 (tunnel 0.12) | −0.075 (−0.085) | −0.012 |
| S11 Gryte 2015, App. C at 15.1 / 11.0 m/s | XFLR5 | −0.402 / −0.396 | (Table 6.4 tuned 0.2987) | −0.107 / −0.133 | −0.0125 (tuned ×10) |
| S06 Winter 2019, Table 10 (S07 copies it) | CFD | −0.409 | none | −0.101 | −0.022 |
| S02 Reinhardt 2022 | tunnel refit + SINDy damping | none | 0.0943 | −0.0645 | not convertible |
| This record | κ-Weissinger lattice, 80 panels | −0.4142 wing alone | | | |

- **The record's "three of four" holds in count and needs two qualifications.** XFLR5 (twice), CFD and the lifting-surface computation sit at −0.40 to −0.42. The one flight value there (KhAI −0.47) comes from a fit pulled to its analytic start; the same paper says `Clp` drifts upward through its collinearity with the aileron, and its measured-bound fits give −0.24 and −0.16.
- **The flight sets do not agree.** NTNU's three, −0.21, −0.31, −0.32, differ by 50 % and none lies within 0.08 of theory. The flight evidence scatters over −0.16 to −0.47, so it does not support −0.2. S02 says its roll-damping fit overfits. The Stik anchor (flight −0.38, lifting surface −0.374, from the FWU-38 record, not re-opened) is the one flight check of the theory.
- **Not a clean contradiction.** The two-independent-flight-identifications-at-−0.2 stop condition is not met: NTNU 2024/25 and KhAI's first fits lie between. **Decision (project lead, under the owner's delegation): adopt the fleet rule.** The `Clδa` 0.0865 is not low against the tunnel (S02 0.094); it is low against XFLR5 and Gryte's tuned set.

## Derivation (C; `derive_physics.py`, nothing else in the generator moves)

- **Wing.** `surface_roll_damping(4.3993, 2.10, 0.75, λ 0.31234, Λ¼ 21.494°, Γ 1.5°, kappa=0.9)` = −0.41422. The X99 states no section slope; κ 0.9 is the record's and the Extra's. The record's table row (21.612°, −0.41426) is reproduced to 0.01 %. The sweep is now the generator's own: the author's quarter-chord line from the wing joint (236 mm) to the tip (935 mm); sweep moves the term by 2e-4 per degree. κ 0.85–1.0 gives −0.419 to −0.406; a fitted κ (lattice `CLα` = 4.3993) gives −0.4007.
- **Winglets.** The generator's one centreline vertical element: `CYβ,v` = −1.2774·0.06786/0.75 = −0.11558, `z_v` = 0.0937 m above the ARP; `2·CYβ,v·(z_v/b)²` = −0.00046. The record's "about −0.009" is not this term. A tip-mounted canted winglet also sees the vertical flow `p·y` (about −0.006 by a hand estimate), which neither the generator nor the local law models: open.
- **Strip drag.** `CD_ref` = `CD0` 0.038716 + k 0.063687·`CL_ref`² (0.41016 at 12.77 m/s, mass 3.1316 kg) = 0.049430; term −`CD_ref`(1+3λ)/(12(1+λ)) = −0.00608.
- **No stabiliser.** The generator has no CG-to-reference-point transfer for `Clp` (siblings add `dz·CYp/b`); the coefficients are authored at the ARP and stay so (the 2.7 mm offset would move `Clp` by 2e-4).

## Prediction (written 2026-12-17 before any generator edit or Godot run)

- **`Clp`** −0.2124 → **−0.42076** (wing −0.41422, fin −0.00046, drag −0.00608). Source string rewritten to name FWU-38, the superseded −0.2124 and this table.
- **Helix** `Clδa·δa/|Clp|`: oracle 0.165 → 0.0833, local 0.090 unchanged, so local/oracle 0.55 → **1.08**. Full-elevon steady rate at 12.77 m/s (the test's trim): oracle 115 → **59 °/s**, local 63; at 18 m/s 162 → 82 against 88. The oracle rate is the lowest of any published pairing (S03 0.130, S01 tunnel/XFLR5 0.121, Gryte 0.302); no published X8 roll-rate or bank-response figure exists in these sources (S05's roll pole −11.8 s⁻¹ is its own model's). **The mixed set is not coherent:** the NTNU sets pair `Clδa`/`Clp` at 0.32–0.41, this one at 0.21; a coherent set with −0.42 would carry `Clδa` ≈ 0.13–0.17 (open).
- **Roll mode** pole −Clp·qSb²/(2V·Ixx): 8.3 → 16.5 s⁻¹ at 12.77 m/s (τ 0.12 → 0.060 s); 11.7 → 23 s⁻¹ at 18 m/s.
- **Spiral** λ ≈ (g/V)(ClβCnr−CnβClr)/(ClβCnp−CnβClp): stays stable, slower (0.46 → 0.26 s⁻¹ at 18 m/s). Dutch roll: ζ slightly up.
- **Card.** Attached roll rate −49 %; the full-stick card blends into the unchanged local law, so I expect −20 to −35 %.
- **Hand launch.** The test is hands-off and symmetric: no roll authority is checked. Moment authority is unchanged; at 9 m/s the steady rate halves (about 45 °/s).
- **Spin.** The departure is a bifurcation decided by the local law's weak yaw damping (`Cnr` −0.016), which this change leaves alone. More attached roll damping only softens the entry: no systematic change, a flip in either direction is possible.
- **No change:** trim, pitch, yaw, `Clδa`, `Clβ`, `Clr`, `Cnp`, ground effect, belly landing.

## Changed leaves (C, JSON-aware diff; both files CRLF, `--check` current)

- Per file three leaves, 6 lines: `aero.coefficients.Clp.value` −0.2124 → −0.42076110449, `.kind` borrowed → derived, `.source`. The pack embeds the aircraft; no other leaf moved (1061 and 1115 leaves compared).
- `moonrunner_x99.json` `5382863e…d376` → `98d7a0d0…2854`; `battery/moonrunner_x99_6s_pack.json` `f711dc1a…8b91` → `ee71a47d…a7bf`. Generator: import, `quarter_chord_sweep_deg()`, one block in `build()`, the `Clp` entry.

## Measured (M)

- **Prediction hit:** `Clp` −0.42076 (oracle about the CG −0.421); helix 0.165/0.090 (0.55) → **0.083/0.090 (1.08)**; the `roll` exception was removed.
- **Card** (`ft-card-v5`, nine tests, frozen app, `--data` old against new, both 9 valid before, 8 after): start-speed peak roll 147/160 → **83/91 °/s (−44 %)**; 0.8 Vmax 177/182 → 103/105; 1.3 Vs 129/155 → 77/84. Time to 360° at start speed 4.0/3.8 s → not reached in the 5 s window; 0.8 Vmax 2.6 → 4.3 s. **Miss:** I predicted −20 to −35 %; the card's peak follows the attached oracle (−49 % predicted), the sag into the local law comes later. Roll τ 0.117 → 0.061 s (hit); spiral half-time 1.6 → 2.8 s, still stable (hit); Dutch roll ζ 0.42 → 0.52, frequency −6 %. Hands-off: bank at 10 s 0.5 → 0.9°, after the aileron pulse 4.6 → 3.0°. `stall_power_off` bank −5.1 → −4.6°.
- **Spin: kind changed, for the better.** Both directions flew a never-recovering spiral dive (16.5 turns, 340 m, α 110°) and now a spin of 2.3 turns in 6 s (α 166°) that recovers in 6.5 s over 2.28 turns, 191 m. A bifurcation, as predicted; the direction is a gain.
- **STOP candidate, judged not one (lead to confirm).** `snap_roll` (my addition; a full-stick pull-roll-yaw zoom to 54° at 14 m/s, wing not stalled) is valid → invalid: the right case still levels (1.0 → 4.5 s); the left case, which already took 5.1 s of the 6 s window, now loses control at 6.5 m/s (tumble to α −170°, 51 m lost, exit bank −55°). Old data with `Clp` −0.22/−0.23/−0.24 recovers (time to level 5.1/5.2/5.3 s); −0.26, −0.36 and −0.42 depart; −0.31 reports recovery only at the 6 s limit, 10.5° banked. Old data with `Cnr` −0.115 levels in 1.5 s. A cliff of one closed-loop card case on the slower roll, not a lost mode. Plain restore: revert the `derive_physics.py` hunks, rerun it, reverse the hash pins below.
- **Lead decision 2026-12-17: the landing stays.** Reasons, in order of weight:
  - The landed pair is coherent in its own evidence class: the authored `Clδa` 0.0865 matches the tunnel's static 0.094, and −0.42 is the lifting-surface value that every computed set also gives. The local strip law already flew exactly this pair, so before today the airplane rolled at the flight-identified rate at small stick and sagged to this one as the rate built.
  - Half the theoretical roll damping on an aspect-ratio 5.9 wing has no physical explanation. Flight identification fixes the ratio `Clδa`/`Clp` far better than either term, and the flight sets scatter from −0.16 to −0.47.
  - The spin case improved in kind (a dive that never recovered now recovers in 6.5 s). The `snap_roll` left case is one closed-loop card case on a cliff that a 8 % change in `Cnr` moves; the airplane's weak strip yaw damping is the open item behind both.
  - **What this does not settle:** the flight sets imply a steady roll rate 1.5 to 2 times higher than the tunnel and theory pair (ratio 0.32–0.41 against 0.21). The model now sits at the low end. A measured roll rate of a real airframe at a known elevon throw would decide it; until then this is the item to revisit first if a pilot finds the MoonRunner too slow in roll.
- **Hand launch** passes (146 checks); the calm, wind and crosswind launches differ by up to 0.09 m of height after 4 s, minimum heights and speeds equal. Belly landing: no scripted landing survived the earlier record; not re-run. `test_tailless_ground_effect` (52 checks) and the belly hull tests print identically before and after.

## Tests (checked runner, same tree, baseline run before the change)

Baseline and landed are equal in count unless noted. 0 failures: `test_moonrunner_x99` 37, `test_hand_launch` 146, `test_tailless_spatial_session` 77, `_wind` 121, `test_tailless_ground_effect` 52, `test_elevon_model_contract` 25, `test_intended_hull_support` 174, `_session` 53, `test_moonrunner_identity` 14, `test_moonrunner_overlay` 55, `test_native_stage` 90, `test_electric_propeller_laws` 58, `test_damping_regimes` 20, `test_aircraft_data` 88, `test_aircraft_contract` 6128, `test_ground_effect` 58, `test_strip_induced` 71, `test_strip_antisymmetric` 21, `test_lateral_regime_consistency` 116 → 114 (the exception check is gone). `test_regime_consistency` 153, 1 failed before and after: `mega-stick` static Cm, another team's airplane. Also 0 failures: `test_economy_catalog` 186, `test_cost_profiles` 87, `test_aircraft_modules` 97, `test_native_macos_domain_world` 9, `test_workshop_profile_transfer` 23. Python: `derive_physics.py` and `fit_ground_effect.py --check`, `build_schema.py`, `parameter_register.py`, `build_descriptors.py` (16), `build_catalog`/`build_profiles`/`build_runtime --check` current, `test_roll_damping` and `test_aileron_effectiveness` (30), `test_schema_v2` (188 cases), `test_contract`, `test_runtime_data` 38, `test_audit_prices` 12, `test_service_references` 7, `test_fleet_ledger` 19. `test_cost_profiles.py` fails 1 of 16 on a hard-coded 14 routes (15 with the Mega Stick), not this change.

## Identities

Renewed: the Workshop descriptor (`0e226bc7…2c14`); `aircraft-costing.json` and `cost-profiles.json` by hand, then the three crash-economics outputs; both pins in `native_macos_domain.gd`; the current-hash case in `test_native_stage.gd`. `test_moonrunner_overlay` binds the historical descriptor to the live bytes and needed nothing. `fleet_profile.json`: `--write-profile` to scratch is byte-identical, `--check` clean (no mechanism changed). Old hashes (12 hex) remain nowhere under `app`, `research`, `tools`.

## Open

- Native step (not touched): `research/native-kernel/**` and `app/native/**` are stale; the library needs a rebuild, the verified-source receipt and the macOS domain hash pins renewed with these bytes. Not run: native oracle, exact `.orfl` replay, tick cost, fixed-brake gate (no gear), Windows and macOS receipts, the other 15 card tests, physical roll-rate validation.
- Elevon roll power (`Clδa`) re-derived from flight logs in [X8-13](../skywalker-x8/X8-13/README.md): the roll is now 144–149 °/s at the same speed. Still open: pilot review; the winglets' tip lift in roll (about −0.006); a pilot-loop-robust `snap_roll` left case.
