# FWU-39, FWU-25, FWU-31 and FWU-32 on the Turbo Lumber Evolution (2026-12-16)

The second data adoption of the [fleet plan](../../plans/fixed-wing-physics-unification.md) on this airplane, after [FWU-30/37](FWU-30-37-turbo-lumber.md). Four mechanisms, each qualified alone on a scratch copy, landed as one byte change: M1 FWU-39 oracle moment references ([findings](2026-12-16-oracle-moment-references.md)), M2 FWU-25 crossflow position ([key](FWU-25-crossflow-position.md)), M3 FWU-31 ground effect and M4 FWU-32 Normal rates.

## Identity

- Start `bbf27e171` plus auto-commits. Generator `research/timber/tt07/derive_physics.py` (now imports `research/aero/rate_moments.py`); new `ground_effect_vlm.py` writes `vlm_ground_effect.json`; `derivation.md` updated, `sensitivity.md` regenerated.
- `turbo_lumber_evolution.json` `4bab2845…94e7` → `f60d1364…a39b`; `battery/turbo_lumber_evolution_4s_pack.json` `51900696…bc16` → `6f93586a…99fb` (CRLF, `--check` clean). Changed: six oracle coefficients, `wing_body_cl_beta`; new `aero.surfaces.body_crossflow_position`, `aero.ground_effect`, `controls.rates`. A structural diff shows nothing else.

## Prediction (written before the runs)

M1: oracle dihedral effect about the CG about 10 % weaker, local Clβ ratio 0.96–1.03; adverse yaw in a roll about 9 % less; trim unchanged; spiral slightly faster, slightly less roll from rudder. M2: no change at β 0; more yaw stability at large β, roll following the centroid height; the slope at trim α moves local Cnβ and Clβ. M3: nothing away from the ground; at wheel height induced drag −5–10 %, small nose-down; longer float, shorter takeoff roll; TT-09 unchanged. M4: less travel under Normal; scripted inputs unchanged.

## M1: oracle coefficients that changed

| Coefficient | Before → after | Change | Cause |
| --- | --- | --- | --- |
| Clb | −0.0599295 → −0.0524277 | +0.0075 | Fin roll arm now from the ARP; about the CG the runtime value is −0.0800 → −0.0725 (−9.4 %) |
| Clr | 0.162676 → 0.156325 | −3.9 % | Fin arm from the ARP |
| Cmq | −12.6693 → −12.8123 | −1.1 % | Transferred with `rate_moments.py` |
| Cnp | −0.078125 → −0.071633 | 8.3 % less adverse | Fin added: old/new = 1.09 |
| Cnr | −0.0572716 → −0.0577121 | −0.8 % | Transferred |
| Clp | −0.721427 → −0.721439 | −1.1e-5 | Fin added; its centre is 1 mm above the ARP |

`wing_body_cl_beta` changed from −0.0598413 to −0.0523394. That is −a_wΓ/4 plus the high-wing increment. The loader residual is exactly 0. The force derivatives CLq, CYp and CYr keep their bytes. The extended `test_tail_rate_moments.gd` failed 8 of 8 Lumber cases on the baseline file: pitch damping was 1.1 % low and yaw 0.8 % low. It passes on the landed files.

## Variants

These are the production loader numbers at the 13.10 m/s level trim (α 4.32°). Every variant loaded. Trim elevator: −2.6590° before, −2.6588° with M1.

| Variant | CYβ oracle/local | Clβ oracle/local (ratio) | Cnβ oracle/local (ratio) | Card values moved |
| --- | --- | --- | --- | --- |
| First landing | −0.319/−0.294 (0.92) | −0.0800/−0.0783 (0.98) | 0.0497/0.0501 (1.01) | |
| M1 | 0.92 | −0.0725/−0.0708 (0.98) | 1.01 | 56 |
| M2 | 0.92 | −0.0800/−0.0765 (0.96) | 0.0497/0.0528 (1.06) | 58 |
| M3 | unchanged | unchanged | unchanged | 8 (takeoff, landing) |
| M4 | unchanged | unchanged | unchanged | 0 |
| All (landed) | 0.92 | −0.0725/−0.0690 (0.95) | 0.0497/0.0528 (1.06) | 89 |

The roll helix stays at 0.222/0.289 (1.30) in every variant. Its exception band, 0.33, is kept. Cnβ and Clβ stay inside the 10 % band, so no exception is needed.

## Roll and yaw against sideslip

Values are body Cl and Cn about the CG, from the production law (`Aero.loads`) at 13.10 m/s and trim α with the trim elevator. From β 20° the production law is fully local.

| β | First landing Cl / Cn | M2 only | M1 + M2 (landed) |
| --- | --- | --- | --- |
| 0° | 0 / 0 | 0 / 0 | 0 / 0 |
| 5° | −0.00697 / +0.00434 | −0.00697 / +0.00434 | −0.00632 / +0.00434 |
| 10° | −0.01387 / +0.00875 | −0.01347 / +0.00936 | −0.01218 / +0.00936 |
| 15° | −0.02068 / +0.01289 | −0.01903 / +0.01541 | −0.01716 / +0.01541 |
| 20° | −0.01734 / +0.01470 | −0.01451 / +0.01903 | −0.01331 / +0.01903 |
| 25° | −0.00992 / +0.01676 | −0.00564 / +0.02332 | −0.00564 / +0.02332 |
| 30° | −0.01235 / +0.01987 | −0.00638 / +0.02901 | −0.00638 / +0.02901 |
| 40° | −0.01717 / +0.02561 | −0.00735 / +0.04064 | −0.00735 / +0.04064 |

The arms change. The crossflow centroid is [0.224524, 0, −0.016475] m: 0.1645 m aft of and 0.0143 m below the CG. The ARP is 0.0068 m ahead of and 0.0976 m above the CG. Yaw stiffness at 40° rises 59 %. Most of the roll from the crossflow disappears, because its point of action moves from 9.8 cm above the CG to 1.4 cm below it.

## Ground effect (M3)

The VLM was solved at 4° and fitted over h/b 0.12–1.5. The stabilizer meets the ground plane at h/b 0.084, so rows below that point are negative and were left out.

Induced fit c 18.4317, e 1.18158 (rms 0.004); tail fit c 37.2224, e 2.41846 (rms 0.014).

At trim α 4.32° with the CG at wheel height 0.254 m (ARP h/b 0.226): σ_mean 0.769 (induced drag at equal lift −23 %), σ_tail 0.523; lift +9.0 %; total drag at the same lift −3.5 % (α 3.70°); ΔCm −0.054, worth 2.2° of up elevator. At 0.5 m the lift gain is 4.5 %, and 0.3 m below two spans it is 0.018 %. Above `reach` (3.894 m) and at the 30 m start, the loads are byte-identical to the loads without a ground.

## Rates (M4)

EFL105250B manual p.14 low/high throws (`assets/aircraft/turbo-lumber-evolution/manual.json` `throws_mm`) as hinge angles at the TT-02 station: 
aileron 25.946/34.475° = 0.7526, elevator 13.396/17.893° = 0.7487, rudder 12.214/18.364° = 0.6651.

The fractions are kind `derived`, like `max_throw`. The committed notes give no expo, so all three expo values are 0 (`estimated`), which keeps the earlier linear response. Replays consume conditioned commands, so replay cannot test this. The checks are `test_rates`, `test_controller_rates` and `test_edgetx_rates`.

## Card (v5, 12 tests, reference backend, frozen app with `--data`)

First landing → landed: rudder_step bank after 2.75 s 46.7° → 43.8° (M1); hands_off bank at 10 s 25.4° → 29.1°, heading over 30 s 738° → 787° (M1, M2); roll_rate peak at start speed 311 → 326 °/s, adverse sideslip 24.6° → 23.0° (M2); left spin turns in 6 s 0.93 → 0.63, recovery 0.25 → 0.56 s (M2 weathercocks it); knife-edge right 100 % aileron 0.143 → 0.124, height loss 173 → 182 m; aero_sweep β 90° Cn 0.039 → 0.075 (M2); landing touchdown past threshold 13.0 → 13.3 m, rollout 63.0 → 65.5 m, touchdown pitch 5.5° → 4.5°; takeoff ground roll 10.4 → 10.5 m, liftoff 12.24 → 12.30 m/s (M3). trim_sweep, vmax, the glide and go_around kept their values within tolerance. M4 moved 0 values. On the landed tree (live app, no `--data`) the card matches the scratch candidate with 0 changes at zero tolerance.

## Prediction against measurement

- **M1 hit:** Clβ about the CG −9.4 %, ratio 0.98; Cnp 8.3 %; trim moved 0.0002°; spiral faster; rudder roll −6 %.
- **M2 hit:** at trim ΔCnβ +0.0027, ΔClβ +0.0018, ratios 1.06 and 0.95, in band. Roll changed more than yaw because the point of action fell 11 cm.
- **M3 partly missed:** induced drag fell 23 %, not 5–10 %; that range fits the total drag at equal lift (−3.5 %). The takeoff roll lengthened 0.1 m and liftoff speed rose 0.06 m/s instead of shortening: on this taildragger the nose-down tail increment lowers the attitude the pilot reaches (touchdown pitch −1°). TT-09 unchanged.
- **M4 hit.**

## Checks run

**Godot, landed tree, 0 failures each:** `test_timber_data` 10, `test_timber_handling` 36, `test_lateral_regime_consistency` 156 (other airplanes changed in parallel), `test_body_side_force` 46 (reverse-flow arm now at the authored point), `test_body_crossflow_position` 25, `test_regime_consistency` 143, `test_rates` 96 (was 92), `test_battery_session` 43, `test_ground_effect` 58 (was 51; no-module control moved to the Twin Porter), `test_controller_rates` 67, `test_tail_rate_moments` (Lumber added), `test_aircraft_contract` 5730, `test_aircraft_modules` 95, `test_gear_reserve_energy` 27, `test_atmosphere_column_session` 114, `test_native_macos_domain_world` 9, `test_economy_catalog` 180, `test_cost_profiles` 83, `test_edgetx_rates` 34, `test_e2e_radio`, `test_e2e_input`.

`test_native_macos_start_guard` skips: the installed native library predates these bytes.

**Python:** `derive_physics.py --check`, `sensitivity.py --check`, `test_derive`, `ground_effect_vlm.py --check`; `fleet_ledger.py --check` clean (GE and RT closed), `test_fleet_ledger`; `build_descriptors.py --check`; the three crash-economics generators `--check` and their unit tests; `tools/ci/check-sources.sh`.

## Identities

- **Renewed:** the Workshop descriptor (this aircraft only); `aircraft-costing.json` and both `cost-profiles.json` (hashes in sorted order), `worked-examples.json`, `app/data/economy/catalog.json`; the two pins in `native_macos_domain.gd`; `fleet_profile.json`.
- **Open:** the native library rebuild and the Lumber rows in `research/native-kernel/fleet.gd` and `fleet_campaign.py`, which still name `4bab2845…`/`51900696…`; macOS receipts; exact replay of a preserved `.orfl` and the tick cost (plan rule 1 D); the conformance baseline.

## Limits

Every value is a model estimate. The VLM has no fuselage. The centroid assumes uniform crossflow loading. Expo is not sourced. This is not physical validation.
