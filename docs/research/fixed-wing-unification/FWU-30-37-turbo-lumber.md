# FWU-30 and FWU-37 on the Turbo Lumber Evolution (2026-12-16)

The first data adoption of the [fleet plan](../../plans/fixed-wing-physics-unification.md). The local law gains the wing-body dihedral couple (`wing_body_cl_beta`) and the fuselage side force (`body_cy_beta`, `body_crossflow_area`). Every oracle coefficient keeps its bytes.

## Identity

- Started from `dc73f2c21`; the owner's auto-commits followed. Generator: `research/timber/tt07/derive_physics.py`, `inputs.json` (new `body_crossflow_eta` 0.65, `body_crossflow_cd` 1.4), `derivation.md`, `sensitivity.md`.
- `turbo_lumber_evolution.json` `3d47e8c4…bc46c` → `4bab2845…94e7`; `battery/turbo_lumber_evolution_4s_pack.json` `63c9fe2d…dcc53` → `51900696…bc16`. Only the three keys were added, in both files.
- Values: `wing_body_cl_beta` −0.0598413 /rad, the exact residual of the oracle Clb minus the loader's fin term about the ARP. `body_cy_beta` −0.15 /rad, the oracle CYb minus the fin. `body_crossflow_area` 0.107572 m², which is 0.65 × 1.4 × 0.118211 m² of side area. All are labelled `estimated`. A Python mirror of the loader rule leaves residuals of exactly 0.

## Prediction (written before the runs)

The Clβ ratio rises to 0.97–1.03 and the CYβ ratio to about 0.93–0.97. The Cnβ ratio stays within 1.00–1.06 and the roll helix does not change. Level trim, the 30 s hands-off hold and the glide do not change. Steady rudder at high α rolls the airplane with the yaw. Knife-edge needs less rudder and sinks less. A spin entry rolls more.

## Per-variant lateral derivatives

Local against oracle at the 13.1 m/s level trim, from `test_lateral_regime_consistency.gd` loading scratch files. The production loader accepted every variant.

| Variant | CYβ oracle/local (ratio) | Clβ | Cnβ | p̂ helix |
| --- | --- | --- | --- | --- |
| Baseline | −0.319/−0.120 (0.38) | −0.0800/−0.0076 (0.10) | 0.0497/0.0508 (1.02) | 0.222/0.289 (1.30) |
| Dihedral only | −0.319/−0.120 (0.38) | −0.0800/−0.0673 (0.84) | 0.0497/0.0508 (1.02) | 1.30 |
| Side force only | −0.319/−0.294 (0.92) | −0.0800/−0.0186 (0.23) | 0.0497/0.0501 (1.01) | 1.30 |
| Both (landed) | −0.319/−0.294 (0.92) | −0.0800/−0.0782 (0.98) | 0.0497/0.0501 (1.01) | 1.30 |

The side force acts at the ARP, 9.8 cm above the CG, which is why it supplies part of Clβ. CYβ stays at 0.92 because the flat strips do not turn their drag with sideslip. CD/|CYb| is 0.18 at this slow start speed.

## Flight card (v5, reference backend, frozen app, `--data`; 9 tests, 111 values moved)

- **aero_sweep:** CY at β 20° goes from −0.036 to −0.123 and the knife-edge side-force margin from 0.26 to 1.06. Cl at β 15° goes from −0.002 to −0.021.
- **knife_edge, right at 100 %:** sink falls from 25.0 to 22.2 m/s and the 10 s height loss from 190 to 173 m. Aileron rises from 0.129 to 0.143. Rudder is saturated in both arms and neither run is sustained.
- **rudder_step:** unchanged; bank after 2.75 s is 46.6° before and 46.7° after. The deflected rudder keeps the blend on the oracle.
- **roll_rate:** peak rate falls 7–15 % (right roll at start speed: 365 → 311 °/s). Diagnostics show adverse sideslip of 17–24° within 0.6 s, so the blend runs fully local.
- **hands_off:** bank at 10 s falls from 37.5° to 25.4° and heading change over 30 s from 878° to 738°. The phugoid period is no longer identified.
- **spin:** both arms are still a spiral without a spin. Left turns in 6 s rise from 0.45 to 0.93, the steady turn time falls from 16.2 to 5.4 s and recovery from 1.93 to 0.25 s.
- **trim_sweep:** a new ×0.70 trim at 9.17 m/s and α 13.1° appears, so the slowest trim falls from 9.82 to 9.17 m/s. Other trims and `vmax` are unchanged.
- On the landed tree, the card matches the candidate with 0 changes at zero tolerance.

## Prediction against measurement

Clβ, Cnβ and the roll helix fell inside their predicted bands. CYβ came in at 0.92, slightly below the predicted band because of the slow-speed drag term. The trimmed hold and the glide are unchanged in TT-09, but the card added a slower trim point. Knife-edge sinks less, as predicted; the rudder was saturated, so its change could not be measured. Spin entries rotate faster. No run tested rudder at high α directly.

The prediction did not cover the flown roll rate and the disturbed hands-off spiral. Both leave the attached regime. TT-09's 0.35-stick roll pulse measures ±1.45 → ±0.90 rad/s at 0.5 s; its check covers only the sign.

## Checks run

- **Godot, 0 failures each:**
  - `test_lateral_regime_consistency`: 166 → 162 checks; the TL CYb and Clb exceptions were removed and the roll exception was kept.
  - Timber: `test_timber_data` 10, `test_timber_handling` 36.
  - Body, wind and roll: `test_body_side_force` 32 (TL added to the reverse-flow loop), `test_spatial_wind_aerodynamics` 231, `test_wing_body_roll` 16, `test_aero_flow`.
  - Aircraft data, battery and economy: `test_native_wheel_rows` 75, `test_electric_propeller_laws` 71, `test_battery_session` 43, `test_aircraft_modules` 95, `test_economy_catalog` 180, `test_cost_profiles` 83.
  - macOS native: `test_native_macos_domain_world` 9, `test_native_macos_start_guard` (native verdict pass), `research/native-kernel/test_macos_fleet_domain.gd` 1978.
  - Native fleet policy: `research/native-kernel/test_fleet.gd` 631.
- **Python:**
  - Timber generator: `derive_physics.py --check`, `sensitivity.py --check`, `test_derive.py`.
  - Fleet ledger: `fleet_ledger.py --check` (clean), `test_fleet_ledger.py`.
  - Identities: `build_descriptors.py --check`, the three crash-economics generators `--check`, `test_fleet_campaign.py`.
  - `tools/ci/check-sources.sh`.
- **Scoped native fleet:** TL on crosswind (`run.py --script fleet.gd --app-library`, warmup 60, samples 120) gives 257/257 identical, with 8 flight pairs and 4 paired runway refusals.

## Identities

- **Renewed:**
  - Workshop descriptor.
  - Economy pins (`aircraft-costing.json`, both `cost-profiles.json`, `worked-examples.json`, `app/data/economy/catalog.json`).
  - The `native_macos_domain.gd` pins.
  - `fleet_profile.json`.
  - The four crosswind runway-boundary rows in `fleet.gd` and `fleet_campaign.py`, taken from the paired reference and native observation. The refusal is unchanged and so are the frames. Earlier values, as 12-character prefixes:
    - pack: outcome `469d10021d52`; config on/off `8880fb3b68a8`/`a09fd32a2840`; live V9 on/off `b54f487dbd6f`/`5820208cdcb4`.
    - ideal: outcome `b936ff0ac048`; config `6c91ea8e73d8`/`7504b456498a`; live V9 `161435a33668`/`902846c9db99`.
- **Open:**
  - A full native fleet campaign on the target hosts, and the macOS receipts.
  - Exact replay of a preserved baseline `.orfl` and the tick cost, required by plan rule 1 (D); neither was run.
  - The conformance baseline.
- **Deliberately unchanged:** `tools/trailer/preproduction/shot-plan-r5…r7.json`, which pin game revision `57abea02` by design, and the capture receipt `docs/media/readme-captures.json`.

## Limits

Every new value rests on estimated inputs. This record contains no flight identification and no physical validation.

The oracle Clb takes the fin's roll arm from the CG, while the runtime also carries the oracle's side force from the ARP. Clβ therefore holds −0.0075 /rad of fin roll twice. The residual copies that into the local law. Correcting it would change the oracle bytes and needs its own D step.

The crossflow η comes from the Extra's fineness ratio; this fuselage has L/h of about 5.4.
