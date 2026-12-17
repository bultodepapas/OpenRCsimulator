# FWU-39/33 Ugly Stik family, round 2: lateral rule, split camber and D11g values (2026-12-17)

[Plan](../../plans/fixed-wing-physics-unification.md) · [study](FWU-stik-lateral-oracle-study.md) · [promotion (round 1)](FWU-stik-family-promotion.md) · [electric Stik](FWU-34-electric-stik.md) · [D11g](../aero-consistency/D11g/README.md)

Kind D, reference airplane (D2). Candidate **GD** of the [study](FWU-stik-lateral-oracle-study.md#7-decision-material) on the basic Stik, its five glow variants and the electric Stik with its pack. Reference backend, Godot 4.8-beta2. Software evidence only; nothing here is measured.

## Decision

Made by the project lead under the owner's delegation (the decision as stated; the two "why" sentences verbatim):

- Take the fleet's geometry rule for `Clβ`, `Clp`, `Clr`, `Cnr`, `CYp`, `CYr` and the residual `wing_body_cl_beta` that closes the loader identity; KEEP the current `CYβ` (−0.489) and the current `Cnp` (+0.117) and the current `Cnβ`/`body_cn_beta`; add the split elevator camber fraction 0.5 from the Stik's own tail scan (`aero.surfaces.horizontal.elevator_camber_fraction`); write the D11g values (`Cnr` −0.1376 and `CLq` 2.358); propeller swirl stays 0 on the Stik family.
- **Why GD and not H1:** H1 (rule `Cnp` −0.043 with a power-off `Cnβ` 0.039) is the evidence-preferred set and passes every accepted criterion, but it changes what a pilot feels in a roll (rudder-free roll-entry sideslip 12.6° → 23.2°, at the edge of the model's validated range; roll rate −14 % at speed), and no Stik roll entry has been measured. It is recorded as the candidate awaiting the owner's flight judgement. GD moves the airplane onto the fleet rule everywhere the evidence and the accepted criteria agree, without changing the roll feel.

## 1. One rule (`research/glow-engines/stik_witness.py`)

- The study's `fleet_rule()` moved into the witness rule, as the study proposed (§7 iv). `lateral()` writes `Clb`, `Clp`, `Clr`, `CYp`, `CYr` (kind `derived`, sources naming the study) and the exact `wing_body_cl_beta` residual; `camber()` writes `elevator_camber_fraction` 0.5 (`estimated`, as every fleet camber leaf). `basic()` calls both after the aileron gain. `derive_lateral.py` now delegates to it and still writes the study's 13 candidates byte for byte from the old file.
- `Cnr`, `CLq` and `Cmq` belong to D11g (`apply_rate_derivatives.py`), which writes value and source only. `stik_witness.py --check` therefore reproduces every other byte and also fails if the stored `Cnr` leaves the rule by more than 5e-4 (now D11g −0.1376 against rule −0.13781).
- The rule reads the loader's mass and CG as constants and refuses a file whose inventory moved them (> 1e-12).
- Kept leaves (`CYb`, `Cnp`, `Cnb`, `body_cy_beta`, `body_cn_beta`) keep value, kind and source.
- W1 (the unshipped donor re-reference) is superseded; its guard now refuses the landed file by design.

## 2. Files

D11g: `derive_rate_derivatives.gd -- --json` on the rule-written file gave ARP Cmq −8.08188, CLq 2.35802, Cnr −0.13757 (about the CG −0.13352), stored −8.082, **2.358**, **−0.1376**; `--write` moved the three value/source leaves (v3 → v4 law text). The study's −0.13781 is the rule; the D11g value is stored, 0.0002 apart.

| File | sha256 old → new |
| --- | --- |
| `jensen_ugly_stik_60.json` | `9a8c92ae…3d43` → `6fe43754…62f5` |
| `stik_glow_55ax_2t.json` | `0b1434c4…9160` → `0cedc1f8…334a` |
| `stik_glow_55ax_2t_apc_13x6.json` | `14aa5e03…5132` → `4935dc25…1488` |
| `stik_glow_61fx_2t.json` | `d70f1a95…118f` → `6fcd0ffd…3570` |
| `stik_glow_fs64v_4t.json` | `f9b42116…6bfe` → `62472a3c…b929` |
| `stik_glow_fs64v_4t_apc_13x6.json` | `c67ba2e8…4ce1` → `89ba29e3…8aff` |
| `stik_electric_6s.json` | `48e7ea3c…2cb2` → `d71e782f…dcd4` |
| `battery/stik_electric_6s_pack.json` | `4bf77292…3063` → `94401568…1ee2` |

JSON-aware diff, identical in all eight files: `Clb` −0.0545 → −0.06772095632773859, `Clp` −0.4496 → −0.44508313438841857, `Clr` 0.1086 → 0.11105518066262274, `CYp` −0.0375 → −0.024544537500833793, `CYr` 0.15 → 0.24662394742032037 (each `borrowed` → `derived`, new source); `wing_body_cl_beta` −0.05367956930948468 → −0.06690052563722326 (source); `Cnr` −0.136 → −0.1376, `CLq` 2.357 → 2.358, `Cmq` source only; added `horizontal.elevator_camber_fraction` 0.5. Nothing in propulsion or elsewhere. CRLF kept (six added lines each). Against the study's GD scratch file: values equal; only sources, `Clb`'s kind (`estimated` → `derived`, as the brief asks) and `Cnr` (rule → D11g) differ. Checks: `stik_witness.py --check`, `build_installations.py --check`, `build_aircraft.py --check`, `apply_rate_derivatives.py --check`, the glow unit tests (63, OK); the Extra, P-51, F4U, jet and Extra EP generators `--check` unchanged.

## 3. Measured on the landed bytes (reference backend, checked runner `ok`)

D10-R2 (`test_rudder_authority` 34/0) and the card (`ft-card-v5`, 9 tests, the basic Stik, old bytes by `--data` against the landed tree on the same app; 55 values moved, all listed below or unchanged in kind):

| Quantity | Study GD | Landed | Before (A) |
| --- | --- | --- | --- |
| Dutch roll ω·b/2V ratio (0.8–1.2) / ζ (0.264–0.396) | 1.155 / 0.325 | **1.155 / 0.325** (0.752 Hz at 18.82 m/s) | 1.181 / 0.315 |
| Spiral at the 25e CL | stable, τ 20.6 s | **stable, τ 20.77 s** | 46.0 s |
| Doublet decay R/L (≤ 10 %) | 6.2 / 6.0 % | **6.2 / 6.0 %** | 6.5 / 6.4 % |
| Rudder step: bank at 2.75 s R/L; peak p | 210/−226°; 90 °/s | **−149.7/+134.0° (≡ 210.3/−226.0°)**; 90.0/−85.2 °/s | 136.2/−151.3°; 76.6 °/s |
| Hands-off bank at 30 s | 6.9° | **6.9°** (heading 178 → 112°) | 16.4° |
| Roll rate at start R/L; at 1.3 Vs R/L | 181/174 | 180.5/174.2 (−2.5/−3.0 %); 181.8/174.7 °/s | 185.1/179.6; 186.6/180.4 |
| Roll β at 1.3 Vs R/L (adverse yaw) | 15.3/17.7° | 15.3/17.7°; at start speed within card tolerance | 15.6/18.2° |
| Knife-edge sink at 100 % power | 0.3 m/s | 0.30–0.32 m/s (aileron −0.233 → −0.277, rudder 0.263 → 0.234) | 0.29–0.31 |
| Takeoff rudder-free heading in 3 s | 1.2° | 1.2° | 1.3° |
| Stall: bank in first second / height lost | −82.1° / 33.6 m | **−82.1° / 33.6 m** (recovery 3.50 → 3.32 s) | −85.7° / 38.5 m |
| Trim sweep, Vmax, stall speed, pull-up g and q | unchanged | unchanged (no value beyond tolerance) | – |

- The τ 20.77 s against the study's 20.6 s is D11g's `Cnr` (−0.1376 stored, the study flew the rule's −0.13781): the study's linear model gives +0.6 % for that change alone. Every other number equals the study to its printed precision.
- Not in the study's list: `pitch_pull` peak α 23.6 → 28.9° at start speed and 21.9 → 23.7° at 0.8 Vmax, with g and q unchanged. Attributed to the camber (the elevator no longer collapses past the tail stall, as on the P-51 and jet in FWU-33); the pull is symmetric, so the lateral leaves have little to act on. Not separated by a run.
- Regime consistency: the basic Stik reads CYβ 0.93, Clβ 0.97, Cnβ 1.04, roll helix 1.06 (study 0.933/0.974/1.039/1.060); the four other Stiks 0.93, 0.98, 1.02–1.04, 1.06–1.07. No lateral exception (114/0).

## 4. Tests (reference backend, one process at a time, checked runner)

**Re-recorded `test_modes` bands** (built-in physics checks unchanged and passing, 42/0). Old → new, in the order short period Hz, ζ; phugoid Hz, ζ; roll τ; Dutch roll Hz, ζ; spiral λ; lag root:
- **10 m/s:** 0.97554 → 0.97545, 0.78518 → 0.78507, 0.16824 → 0.16825, 0.06876 → 0.06877, 0.08299 → 0.08312, 0.65493 → 0.67048, 0.32872 → 0.31901, **0.28533 → 0.25387**, −10.9619 → −10.9624.
- **15 m/s:** 1.42058 → 1.42054, 0.93447 → 0.93447, 0.11104 → 0.11104, 0.21318 → 0.21317, 0.05137 → 0.05210, 0.64399 → 0.63407, 0.31716 → 0.32551, **−0.00313 → −0.03304**, −14.8550 → −14.8552.
- **25 m/s:** 2.30905 → 2.30897, 0.97630 → 0.97630, 0.07088 → 0.07087, 0.62420 → 0.62422, 0.03059 → 0.03098, 0.98836 → 0.96134, **0.31546 → 0.32685**, **−0.02788 → −0.04942**, −24.1484 → −24.1490.
- Bold: the four that left the ±3 % band, the ones the study named (its GD λ +0.254/−0.033/−0.050).

**Exceptions.** `test_rate_regime_consistency` 330 → 310 checks, 0 failed: Stik-family rows 18 → 8, as the study counted. Removed: `CYp` and `CYr` on all five (local/oracle 0.94–1.02). Kept with new measured pairs (+15 %, rounded up): `Cnp` basic 0.213, 61FX 0.179, 55AX 0.175, FS64V 0.172 → 0.173, electric 0.205; glow `Clr` 61FX 0.052 → 0.060, 55AX 0.057 → 0.065, FS64V 0.060 → 0.068. `test_lateral_regime_consistency` 114/0, no exception added or removed.

**Adopter lists and fixtures.** `test_trace_metadata` gains the five Stiks in `split-camber-v1` (698/0 after the Twin Porter's own camber commit `a6a5f16d4`, which shares the line). The v1-contract fixtures of `test_aircraft_data` (88/0) and `test_intended_hull_support` (174/0) strip the v2-only camber leaf, as they strip the crossflow position (both failed 2 and refused before).

**0 failed:** `test_rudder_authority` 34, `test_modes` 42, `test_handling` 9, `test_damping_regimes` 20, `test_regime_consistency` 153, `test_takeoff_roll` 8, `test_runway_start` 20, `test_wind_flight` 54, `test_dynamics` 7, `test_trim` 14, `test_body_side_force` 60, `test_propeller_wake` 23, `test_slipstream_downwash` 15, `test_slipstream_scalar` 120,001, `test_slipstream_sidewash` 10, `test_tail_rate_moments`, `test_downwash_lag` 26, `test_spin` 8, `test_electric_data` 59, `test_electric_propeller_laws` 58, `test_aircraft_contract` 6,346, `test_aircraft_modules` 97, `test_flight_log` 4,417, `test_half_power_start` 104, `test_workshop_compiler` 455, `test_workshop_virtual_size` 181, `test_workshop_starts` 538, all 12 `test_aircraft_ground_*` (84–384 each), all 31 `test_glow*.gd` (`test_glow_audio_state` 0 checks: stale native library), `test_crash_hull_labels` 349, `test_creator_published_trial` 62, `test_golden` 4 (twice), `test_replay_policy` 50, `test_replay_integrity` 153. Python: the glow unit tests 63, `test_fixed_brake_legacy` 34, economy `test_runtime_data` 38, `test_audit_prices` 12, `test_service_references` 7, `test_compare_prices` 13, `test_cost_profiles` 15 of 16 (the known "14 != 15"), `test_fleet_ledger`.

**Second batch, 46 more scripts that load the Stik; 43 passed with 0 failed**, among them `test_aero` 23, `test_aero_continuity` 64, `test_ground_start_integrity` 286, `test_spatial_wind_start` 15, `test_spatial_wind_aerodynamics` 237, `test_pullup_invariants` 41, `test_wing_body_roll` 17, `test_trim_integrity` 731, `test_launch_trim_cache` 47, `test_rates` 98, `test_stik_electric_6s` 32, `test_workshop_descriptor` 158, `test_workshop_trial` 69, `test_economy_catalog` 186, `test_aircraft_catalog` 144, `test_physical_identity` 467, `test_out_of_trim` 94, `test_pilot_trim` 211, `test_checkpoint` 104, `test_hand_launch` 146, `test_crash_energy` 303.

**Red, not this packet:** `test_yaw_damping` 1 of 19, the open R02 gate at 7.88 % (was 7.879 %); `test_spatial_powered_stage` 2 (Big Gasser); `test_workshop_store` 2; `test_envelope` (script error, §8).

## 5. Golden flights

Each stored golden's command tape replayed per tick on the current tree (reference backend, scratch `golden_probe.gd`). OLD = stored file; OLDB = the old Stik bytes on this tree, which replays every stored checkpoint within 7.1e-15 (so the tree adds nothing); NEW = landed bytes. Separated arms, each the old bytes plus one group: (a) lateral rule leaves, (b) camber, (c) D11g (`CLq`, `Cnr`, `Cmq` source); `CLq` alone also flown. Differences: peak/final position m, attitude °, airspeed m/s; "first" = first tick with any state component > 1e-9.

| Golden | OLDB → NEW (same tape) | Pinned quantity OLD → NEW | (a) lateral | (b) camber | (c) D11g; `CLq` alone |
| --- | --- | --- | --- | --- | --- |
| `roll_15` | 0.515/0.515 m, 5.9/4.1°, 0.107/0.107 m/s; first 0 | p peak 122.8 → 122.6 °/s; time to 90° 1.150 → 1.179 s; bank at 1.25 s 101.7 → 98.0° (study 97.9°) | 0.502 m, 5.7°; bank 98.0° | identical | 0.014 m, 0.24°, first 61; 8.8e-5 m |
| `pull_throttle` | 0.643/0.643 m, 2.2/2.2°, 0.061 m/s; first 0 | q peak 96.0 → 95.8 °/s; height gain 25.50 → 25.58 m; speed change −4.19 → −4.25 m/s; end heading −75.1 → −77.5° (study −77.1°) | 0.643 m, 2.2° | identical | 3.5e-4 m, 0.017°; 1.3e-4 m, 0.0006°, pinned values equal to print |
| `rudder_doublet` | 1.45/1.45 m, 7.6/7.6°, 0.171 m/s; first 0 | r +83.1/−87.8 → +84.4/−86.3 °/s; β +22.6/−24.1 → +23.0/−23.5°; end bank 15.5 → 20.7° | 1.45 m, 7.9° | identical | 0.003 m, 0.20°, first 121; 9e-6 m |
| `glide_15` | ≤ 8e-15 m; none | sink 1.619 m/s, glide −6.20° (equal) | ≤ 5e-15 | identical | ≤ 4e-15 |

- **First tick 0:** the trim moves. The level trim carries a small sideslip (−0.158°), on which the new `Clb` and `wing_body_cl_beta` act: β −0.1576 → −0.1544°, roll stick 0.02080 → 0.02023, yaw stick 0.02131 → 0.02089, pitch 0.145377 → 0.145385, throttle 0.284601 → 0.284571. The stored tape carries the old trim sticks.
- **Mechanisms:** (a) carries every powered golden's difference: the stronger `Clβ` and changed `Clr`/`CYr` raise the roll-due-to-yaw (`rudder_doublet` end bank +5.2°) and the dihedral effect slows the aileron roll at 90° (+29 ms). (b) changes nothing: no golden takes the tail past its 12° limit. (c) is small and lateral (`Cnr`); `CLq`'s 0.04 % moves `pull_throttle` by 0.13 mm, below any printed pinned value, as the study said. No difference is unexplained.
- **Re-recorded** with `tests/record_golden.gd`: `roll_15` `b2075ad4…` → `dc7f1398…`, `pull_throttle` `f4ea79eb…` → `eae390af…`, `rudder_doublet` `47079bf2…` → `9833a5cf…`. Own trim against the same-tape run differs at the end by 0.010, 0.118 and 0.074 m. `glide_15` keeps its bytes `dc1323fb…`: the recorder's rewrite differed only at 1e-15 (trim rounding) and the original was put back.
- **Replay:** `test_golden` in two processes, 4/0 each, identical output; worst 1.4e-14 m, 5.3e-15 m/s, 7.8e-16 (quaternion), 8.0e-16 rad/s, auxiliary and discrete state ok.

## 6. Identities

| Identity | Renewed | Check |
| --- | --- | --- |
| Workshop descriptors (basic, 61FX, 55AX, FS64V, electric) | `build_descriptors.py`; only these five changed | `--check`: 16 current |
| Economy | `aircraft-costing.json` (electric) and `cost-profiles.json` (six Stik pins; the electric pair re-sorted, as `build_profiles` requires) by hand, then `build_catalog`, `build_profiles`, `build_runtime`; `worked-examples.json` follows | all three `--check` current; `build_costing_entry.py --check` current |
| `app/sim/native_macos_domain.gd` | six Stik lines (basic, three glow, electric ideal and pack) | – |
| `fleet_profile.json` | `fleet_ledger.py --write-profile`: CAM present on all seven Stik files | `--check` clean, 0 open gaps |
| D8b-R2 candidates | `make_candidates.gd` regenerated; the diff in all three is this packet only (`CYp` written as −0.02454453750083379, Godot's JSON round trip, one ulp from the file's literal) | `--check`: 3 verified |
| D11g | values and v4 sources written ([D11g note](../aero-consistency/D11g/README.md#2026-12-17-stik-round-2-write-fwu-3933)) | generator `--check`: "data check: compatible"; updater: "D11g values and current or qualified historical provenance match the current-law report." |
| Fixed brake | `STIK_CURRENT` 9a8c92ae… → 6fe43754…; `STIK_FWU_EDITS` gains seven exact blocks (`CYp`+`CYr`; `Clb`+`Clp`+`Clr`; `wing_body_cl_beta`; `CLq`; `Cmq`; `Cnr`; the camber leaf), which take the landed bytes back to 9a8c92ae…; the unit test now expects the camber leaf on all four gate aircraft | `test_fixed_brake_legacy.py` 34 OK |
| Fixed-brake gate | run once, 2026-12-17 20:11 UTC, on a frozen copy of `app/` (`--project`), about 6 min | "Fixed brake candidate: 258 checks, 0 failed"; "Fixed-brake: all 16 beta1 original goldens and beta2 same-host candidate values and digests match"; exit 0. JSON captures kept under `tmp/fixed-brake-evidence/fixed-brake-dxmnjoq1` (local); copy and heavy folders deleted |

- **`tools/ci/source_guards.py` "D11g: OBSERVE" lines:** solver-inventory drift since the v0.6.6 pin (physics sources edited by other work), not the aircraft. Renewing `QUALIFIED_SOLVER_SHA256` is D11g's reconstruction procedure, not a mechanical step, and the Stik no longer needs the historical admission; not renewed. Owner command: `python3 tools/godot/run_checked.py --timeout 120 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --script "$PWD/research/aero/d11g/derive_rate_derivatives.gd" -- --check`.
- **Old-hash grep** (first 12 hex of the eight old hashes, under `app`, `research`, `tools`): only native pins remain, left for the native renewal: `app/native/kernel/build-receipt.json` lines 79, 84–86 (basic, 55AX, 61FX, FS64V; its electric and pack lines 71 and 83 were already stale); the FS64V `f9b42116…` in `research/native-kernel/fleet.gd:141`, `fleet_campaign.py:87`, `test_fleet.gd:28`, `test_fleet_campaign.py:80`, `test_glow_rejection.gd:38`. Rows that need a new proof without a hash: `fleet.gd` `STIK_RUNWAY_REFUSAL` (lines 26–28) and `GLOW_REVERSE_CASES` (lines 137–139).
- **Not touched:** the AI-companion profile and behaviour manifest (another engineer is requalifying them; the profile still pins the Stik `5635e7f7…` of two landings ago), `tools/companions`, `mega_stick.json` and `research/mega-stick` (it copies the donor `Cnp` +0.118 and needs its own rule), the publication fixture (needs a commit and about 13 GB; 9.3 GB free), `research/one-engine/stik/prepare.gd` (native-dependent), card baselines.

## 7. Native kernel: plain data

Read in `research/native-kernel/src/nk_kernel.cpp` and `nk_aero.hpp`: `CYp`, `CYr`, `Clb`, `Clp`, `Clr`, `Cnr`, `CLq`, `Cmq` are decoded by name in the coefficient table (`nk_kernel.cpp` 286–293); the rate terms are applied at `nk_aero.hpp` 730–734; `wing_body_cl_beta` is decoded at `nk_kernel.cpp` 439–440 and applied at `nk_aero.hpp` 985–989; `elevator_camber_fraction` is an allowed horizontal key whose gain is validated as τ × fraction (`nk_kernel.cpp` 209–229, the same path as the F4U, P-51, jet and Extra camber). No key, decoder or law change: a library rebuild with new receipts is all the native side needs.

## 8. Open

- **H1 awaits the owner's flight judgement**: the rule's `Cnp` (−0.043) with a power-off `Cnβ` (0.039) meets every D10-R2 criterion on its evidence but doubles the rudder-free roll-entry sideslip (12.6° → 23.2°) and slows the roll at speed (−14 %); no Stik roll entry has been measured. With H1 the electric Stik's lateral `Cnβ` band binds (1.105 against 1.10, 0.00013 absolute): the oracle lacks the wing's yaw due to sideslip; a documented exception now, the wing term in the loader identity (FWU-41 §9) later. Do not drop the band.
- Still donor or compensating: `CYβ` −0.489 (knife-edge needs a large-β side-force law), `Cnp` +0.117 (8 rate exceptions remain: `Cnp` × 5, glow `Clr` × 3 while the variants inherit one constant at the basic Stik's CL_ref).
- Native: library rebuild and receipts, the fleet rows listed in §6, `oracle.gd`/`stage_oracle.gd` with the mutant control, backend-pinned exact replay. `test_native_*` and `test_glow_audio_state` skip on the stale library.
- Companion requalification (the profile pins the Stik of two landings ago); the publication fixture; card baselines; `.orfl` replay; tick cost.
- `test_envelope` ends in a script error: its linear-oracle loop erases the model's `envelope`, which the tail wake (since the family promotion) reads. The same 8,037 errors with the old Stik bytes on the frozen gate copy, so not this packet; needs its own repair.
- Swirl stays 0 (decision); the study's ME and H1E arms repeat the left takeoff swing.
- Stik bytes final at 2026-12-17 19:24:21 UTC (electric and pack last).
