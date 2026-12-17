# FWU-31, FWU-25 and FWU-34 on the MoonRunner X99 (2026-12-17)

First data adoption of the [fleet plan](../../plans/fixed-wing-physics-unification.md) on the flying wing. It follows the law step [FWU-24](FWU-24-tailless-ground-effect.md). Three mechanisms were each qualified alone on a scratch copy and landed as one byte change:
- **M1** FWU-31 ground effect, tailless form.
- **M2** FWU-25 crossflow position.
- **M3** FWU-34 propeller normal force and P-factor of the electric pusher.

The wake stays not applicable: the loader refuses a wake behind a pusher, and no surface sits in it.

## Identity

- **Start.** `0ccded945`, then auto-commits up to `bff86afd3`. Generator `research/skywalker-x8/X8-06/derive_physics.py`. The new `fit_ground_effect.py` writes `vlm_ground_effect.json`.
- **Files.** `moonrunner_x99.json` `051b63f3…ba7c` → `5382863e…d376`. `battery/moonrunner_x99_6s_pack.json` `2df4233d…d3c0` → `f711dc1a…8b91`. Both are CRLF and `--check` is clean.
- **Diff.** Each file gains 150 lines. The generator with the three additions removed reproduces both old files byte for byte.

## Prediction (written before the variant runs)

- **Known beforehand.** The FWU-24 known answers already showed a **nose-up** increment at the belly, so the nose-down expectation was withdrawn before Part B.
- **M1.**
  - Nothing changes above two spans; lift rises about 1 % at the 1.9 m launch height.
  - In the last metre, induced drag at equal lift falls 60–80 % and lift at fixed α rises 20–30 %.
  - The float lasts several to tens of metres, and touchdown is 5–15 % slower.
  - Near the ground the trim change is nose-up, worth 3–6° less up-elevon.
- **M2.**
  - The side-area centroid lies 6 cm ahead of the CG, so nothing changes at β 0.
  - At large β, yaw is a few thousandths less stable. Roll is a little more negative.
  - Spin and knife-edge change little.
- **M3.**
  - Yaw stiffness about the CG +10–25 %; pitch stiffness +5–15 %, somewhat larger at launch.
  - Trim changes by tenths of a degree.

## Keys

| Key | Value | Kind and basis |
| --- | --- | --- |
| `aero.ground_effect` | induced c 17.344, e 1.1707 (no downwash pair) | derived: image Weissinger lattice of the author's planform (80 panels, dihedral, washout, swept-wing Trefftz drag from the jet record), fitted over h/b 0.06–1.5 (h ≥ 0.3 mean chord), rms 0.009. Free air e 0.94, lattice area 0.705 m². N_SIDE ×2 and 4 chordwise panels change the ratio by ≤ 0.006 in the fit range |
| `aero.surfaces.body_crossflow_position` | [0.0727, 0, 0.0122] m | derived: side-profile centroid of the drawn centre body (fuselage core and hatch, 0.069 m² in 5 mm bins). It lies 6.3 cm ahead of and 8 mm above the CG; the ARP is 1.0 cm ahead and 2.7 mm above |
| `propeller.normal_force`, `pfactor_moment` | J 0–0.65 in steps of 0.05; C_N 0.0063, C_M 0.0067 at J 0.45 | derived: McCormick/Selig method (Extra, P-51). σ 0.0725 from APC's own 12x6E station/chord table (`12x6E-PERF.PE0`, pinned sha256); a 0.9·2π and C̄d 0.02 are estimated; Ct is the measured UIUC table |

**Lowest valid height.** The belly rests at reference-point h/b 0.026 (0.024–0.039 from level to 8° nose-up, from the drawn model). That is below the fit range. The lattice is planar: its mirror plane is parallel to the body axis, and α enters only the boundary condition. Down to h/b 0.025, the fitted σ lies between the planar lattice (0.245) and a lattice pitched 4° (0.160): σ 0.188. The runtime's σ → 0 limit would apply only below ground contact.

## Variants

These numbers come from the production loader, through `Dynamics.loads` with propulsion. Trim is 12.77 m/s level unless noted.

| Variant | Cnβ about CG | Cmα about CG | Static margin | Trim elevon / α | Card values moved (16 tests) |
| --- | --- | --- | --- | --- | --- |
| Baseline | 0.01828 | −0.2126 | 4.78 % c | −0.090° / 3.329° | — |
| M1 | same | same | same | same | 0 at zero tolerance |
| M2 | same at ±1° | same | same | same | 13 |
| M3 | 0.01978 (+8.2 %) | −0.2213 (+4.1 %) | 4.97 % | −0.246° / 3.340° | 118 |
| All (landed) | as M3 | as M3 | as M3 | as M3 | 118 |

M3 changes these quantities by the same fraction at 18 and 25 m/s. At launch (9 m/s, α 6°, full throttle, 10,590 rpm), Cnβ rises 8.4 % and Cmα 4.1 %.

**Belly landings.** A scripted RK4 run at 240 Hz used the same script with the module on and off: motor stopped, glide trim at 12 m/s (γ −6.5°), flat ground.

| | Float from 1 m | Touchdown speed | Sink | Pitch | Elevon at touchdown |
| --- | --- | --- | --- | --- | --- |
| Fixed stick, free air | 8.3 m | 12.0 m/s | 1.36 m/s | −2.4° | −1.0° |
| Fixed stick, ground effect | 33.1 m | 9.7 m/s | 1.06 m/s | +0.3° | −1.0° |
| Pitch-hold flare, free air | 29.3 m | 9.9 m/s | 0.30 m/s | 5.5° | −4.3° |
| Pitch-hold flare, ground effect | 56.7 m | 8.0 m/s | 0.06 m/s | 8.5° | +0.4° |

**Large sideslip (M2, aero only).** Cn falls 0.00887 → 0.00840 at β 30° and 0.01149 → 0.01070 at β 40°. Cl changes by less than 1e-4.

## Card (v5, 16 tests, reference backend, frozen app with Part A, `--data`)

The X99 has no gear, so the card skips its runway tests (takeoff, landing, dead-stick, go-around). The belly-landing script above stands in for them. 14 of 16 tests are valid on every arm: turn_60 and glide_turn miss their bank target, as they do on the baseline.

- **M2.** The 1.3 Vs roll rate falls 2 %, and adverse sideslip in rolls grows 1.4–2.4 %. The spin spiral is unchanged in kind, with 0.57 → 0.62 turns in 6 s.
- **M3.**
  - Dutch roll is 3 % faster and short period 1.7 % faster. The spiral time-to-half grows 7–14 %.
  - Sideslip in rolls is 1.6–6.5 % lower. trim_sweep stick pitch rises 0.01–0.02.
  - In power_step at 100 %, the climb path is +6.2° and vertical speed +1.07 m/s. This is the stabilising pitch moment under power.
- **Spin.** On the baseline the entry ends in a spiral that recovers in 0.25 s. With M3, the airplane enters a spin: 2.28 turns in 6 s, maximum α 175°, recovery 11.3 s over 5.2 turns. Normal force alone and P-factor alone each produce a spin as well.

**Spin control experiment.** Changing the propeller's rotating inertia by +1 % or −1 % turns the baseline's recovered spiral into a non-recovery. A +0.0002 change in CD0 does not change the outcome. The rudderless departure is a bifurcation: no command sets its direction (left and right spins fly identical cases). Any small asymmetric moment decides its branch.

The landed M3 result is therefore a symptom of the airplane's weak strip-model yaw damping (local Cnr −0.016 against the flight-identified −0.107, [X8-06 open items](../skywalker-x8/X8-06/README.md#open-items)). It is not evidence that the propeller terms are wrong. It was kept and flagged for pilot review and for the FWU-38 work on the X99.

## Prediction against measurement

- **M1 hit.** Above two spans nothing changed: the card is identical at zero tolerance, and lift at the launch height rises 1.2 %. At the belly, lift rises 27.7 % (predicted 20–30 %). The float grows from 8 to 33 m with the stick fixed and from 29 to 57 m in the flare, and touchdown is 19–20 % slower. Predicted was 5–15 %: a miss in size, because the nose-up trim change raises the attitude.
- **M1 drag partly missed.** The equal-lift total drag is −17 %; with σ_mean 0.197, the induced part is −80 %, the top of the predicted range.
- **M1 pitch hit (nose-up), measured** as ΔCm +0.020. In the flare the elevon moved 4.7° toward trailing edge down, inside the predicted 3–6°.
- **M2 hit in sign, small in size.** Yaw at β 30–40° fell 5–7 %, a few 1e-4 rather than 1e-3. The spin change was bounded by the bifurcation.
- **M3 missed in size.** Yaw stiffness rose 8.2 % (predicted 10–25 %; the audit estimate was 19 %). Pitch stiffness rose 4.1 % (predicted 5–15 %; audit 11 %). At launch the effect is no larger, because McCormick's C_N falls toward zero as J → 0. The near-static ram-drag normal force is excluded, as on the Extra and the P-51. Trim moved 0.16° of elevon and 0.011° of α: a hit.
- **M3 spin not predicted.** See above.

## Checks run (landed tree, checked runner, 0 failures unless noted)

**Godot:**
- **Ground effect and tailless law.** `test_tailless_ground_effect` 52, `test_ground_effect` 58, `test_moonrunner_x99` 37, `test_hand_launch` 144, `test_tailless_spatial_session` 77, `test_tailless_spatial_wind` 121, `test_elevon_model_contract` 25.
- **Hull support.** `test_intended_hull_support` 174, `test_intended_hull_support_session` 53.
- **Regime and body terms.** `test_regime_consistency` 143. `test_lateral_regime_consistency` 153; X99 Cnβ local/oracle 1.01, Clβ 1.00, its CYβ and roll exceptions unchanged. `test_body_side_force` 54, `test_body_crossflow_position` 26, `test_wing_body_roll` 16, `test_body_directional` 14, `test_tail_rate_moments`.
- **Contract and identity.** `test_aircraft_contract` 5767, `test_aircraft_modules` 95, `test_moonrunner_identity` 14.
- **Economy and native.** `test_economy_catalog` 180, `test_cost_profiles` 83, `test_native_macos_domain_world` 9, `test_native_stage` 90.
- **Repaired, not loosened:**
  - `test_electric_propeller_laws` 58 (3 failed before): its keyless pusher specimen now strips the shipped terms, and the installed-file check allows the FWU-34 pair on the X99 only.
  - `test_moonrunner_overlay` 55 (2 failed before): its historical descriptor is bound to the current aircraft bytes, while the presentation pins stay historical.
- **Skipped.** `test_native_macos_start_guard` skips: the installed library predates these bytes.

**Python:** `derive_physics.py --check`, `fit_ground_effect.py --check`, `build_schema.py --check`, `test_schema_v2.py` (187 cases), `parameter_register.py --check`, `build_descriptors.py --check`, the three crash-economics generators `--check` and their unit tests, and `fleet_ledger.py --check`. The ledger is clean: X99 GE, NF and PF closed, SS not applicable.

## Identities

- **Renewed.** The Workshop descriptor (this aircraft only); `aircraft-costing.json` and both `cost-profiles.json` (hashes in sorted order); `worked-examples.json`; `app/data/economy/catalog.json`; both pins in `native_macos_domain.gd`; the current-hash case in `test_native_stage.gd`; `fleet_profile.json`.
- **Open.**
  - The native library installation.
  - Fleet rows; the X99 has none in `fleet.gd` or `fleet_campaign.py`.
  - Windows and macOS receipts.
  - A preserved `.orfl` exact replay and the tick cost (plan rule 1 D).
  - Pilot review of the spin and the flare.

## Native

- **Built, not installed.** A library built from this source passed `oracle.gd` with 646,548 of 646,548 comparisons identical, on the landed X99 bytes. The catalog X99 had 751 ground-effect-active states. The FWU-24 variant passed as well.
- **Electric propeller terms gate.** `electric_propeller_terms_oracle.gd` compared 3,169,187 values, all identical, but the runner rejected the run: `gp_extra_300s_60.json` changed during it. It is not gate evidence.
- **Why not installed.** The installed library was left as it was, because the F4U, Extra 300S and glow-Stik files were changing in parallel at the time.

## Limits

Every value is a model estimate. The lattice has no centre body or winglets, and below h/b 0.06 its rows are extrapolation. The propeller's rotation sense follows the loader's single convention, not the real pusher. This is not physical validation.
