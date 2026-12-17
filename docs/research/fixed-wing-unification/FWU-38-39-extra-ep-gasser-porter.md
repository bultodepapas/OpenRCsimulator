# FWU-38 step 1 and FWU-39 on the Extra 300 EP, Big Gasser and Twin Porter (2026-12-17)

Two oracle repairs of the [fleet plan](../../plans/fixed-wing-physics-unification.md), qualified separately and landed as one byte change per airplane: **M1** [FWU-38 step 1](FWU-38-roll-damping.md#repair-q5) (roll damping) and **M2** [FWU-39](2026-12-16-oracle-moment-references.md) (the fin in `Clr` and `Cnp`, moments about the ARP). Houses: [F4U and Lumber](FWU-38-step1-f4u-turbo-lumber.md), [Lumber FWU-39](FWU-25-31-32-39-turbo-lumber.md). Labels: **C** computed, **M** measured. Scratch: generators run with `--draft-dir` (EXE, GTP) or a driver that sets the Big Gasser's `DATA` (it has no draft option); flights use `--data` against the live app. No app copy was made (disk 90 % full). Nothing here is physical validation.

## B0: staleness before any edit (C)

Each generator, unedited, writes exactly one changed leaf (both pack files the same): `wing_aileron_effectiveness`, from the [step-2 map](FWU-38-step2-antisymmetric-map.md). EXE and BG 0.535681 → 0.602843, GTP 0.473050 → 0.531305. The Extra 300S re-landing (`0fd497505711…`) changes nothing in the EXE output: the EXE overwrites every derivative it inherits. The Big Gasser reads the EXE file from the tree; GTP reads it only for units and conventions.

## Derivation (C)

Same form as [ex05 `:405-417`](../../../research/extra-300/ex05/derive_physics.py): fin moments about the CG with CG arms (they set the fin's rate incidence), then transferred once to the ARP; `app/physics/aero.gd:263-272` moves the wrench back. Wing and drag terms are couples. `CYp`, `CYr`, `Cnr`, `Clb`, `Cnb`, `CYb` and every longitudinal value keep their bytes; the record lists no other defect for these generators.

- `Clp` = wing `surface_roll_damping(aw, b, S, λ, 0°, 0°, κ)` + stabiliser `refer_to_wing(surface_roll_damping(ah, bh, …, κ_h), η 0.9)` + strip drag `−CD_ref(1+3λ)/(12(1+λ))`, `CD_ref = CD0 + k(CL_ref − CL_minD)²` + fin `2CYβ,v(z_v/b)²` + transfer `Δz·CYp/b`.
- `Clr` = `CL_ref/4 − 2CYβ,v l_v z_v/b²` + `Δz·CYr/b`; `Cnp` = `−CL_ref/8 − 2CYβ,v l_v z_v/b²` − `Δx·CYp/b` (Δ = ARP − CG in body FRD).

| | Extra 300 EP | Big Gasser | Twin Porter |
| --- | --- | --- | --- |
| Old lines | `build_aircraft.py:264,269` | `:124-127` (Clp copied from EXE) | `:271,275` |
| aw, λ, κ (wing) | 4.11252, 0.52919, 0.9 | by similarity | 4.41249, 0.98036, 0.9·0.975 |
| Wing term | −0.40057 (f3D 0.6908; test table −0.39995, +0.16 %) | = EXE | −0.51004 (test −0.51090, −0.17 %) |
| Stabiliser | ah 3.5203, bh 0.424, measured polygon chords: −0.01281 | = EXE | ah 3.1072, bh 0.5264, taper 0.6 assumed, κ 0.774: −0.00634 (taper 1: −0.00668) |
| CD_ref, drag term | 0.06065, −0.00757 | own CL 0.3418: −0.00757 | 0.07413, −0.00921 |
| CYβ,v; l_v, z_v from CG | −0.31811; 0.51226, 0.10343 m | −0.31811; 1.34338, 0.26403 m | −0.26556; 0.51438, 0.12172 m |
| Fin `Clp` (CG) + transfer | −0.00643 − 0.00109 | −0.00636 − 0.00112 | −0.00307 + 0.00141 |
| Fin `l_v z_v` term (`Clr`, `Cnp`) | +0.03183 | +0.03234 | +0.01299 |

The wing term ignores the −1.9° (EXE) and +0.7° (GTP) quarter-chord sweep of the linear edges: 0.05 % on the EXE. The record's EXE wing number (−0.4006) reproduces to 0.01 %.

**Big Gasser.** [BG-02](../big-gasser/2026-12-16-delivery.md): the Extra 300 EP's geometry scaled by 2.6416/1.029 = 2.567 (wing, tails, ARP, hull), with its own inventory, CG, 22 m/s reference and propulsion. The fin's arms are not similar: l_v/b 0.5085 against 0.4978, z_v/b 0.0999 against 0.1005, ARP 46 mm below the CG against 17 mm. So the generator keeps the donor's wing and stabiliser roll damping (shape ratios), subtracts the donor's strip-drag and fin terms computed from the donor file, and adds its own; `Clr` and `Cnp` use its own arms.

## Predictions (written 2026-12-17 before any Godot run)

Oracle values about the CG (runtime), from the variant files with a 4×4 linear model (`tools/modes.py` in scratch, after `fwu41/spiral.py`; inventory inertia, level trim, x = v, p, r, φ).

| | EXE | BG | GTP |
| --- | --- | --- | --- |
| `Clp` ARP | −0.57991 → −0.42847 | −0.57991 → −0.42841 | −0.73177 → −0.52725 |
| `Clr` ARP (M2) | 0.08598 → 0.12319 (+43 %) | 0.08545 → 0.12346 (+44 %) | 0.13073 → 0.13777 (+5.4 %) |
| `Cnp` ARP (M2) | −0.04299 → −0.00986 (old/new 4.4) | −0.04272 → −0.00978 (4.4) | −0.06536 → −0.05173 (1.26) |
| Oracle full-aileron p̂, °/s at start (M1) | 0.354 → 0.480, 552 → 748 | 0.354 → 0.480, 338 → 458 | 0.183 → 0.253, 170 → 236 |
| Helix ratio local/oracle: TREE, B0, M1 | 1.24, 1.39, 1.03 | 1.24, 1.39, 1.03 | 1.26, 1.42, 1.02 |
| Roll time constant at start (M1) | 0.032 → 0.043 s | 0.052 → 0.071 s | 0.053 → 0.074 s |
| Yaw moment in a steady full roll (ail + Cnp·p̂) | −0.0368 → M2 −0.0251, M12 −0.0265 | −0.0364 → −0.0247, −0.0260 | −0.0331 → −0.0306, −0.0343 |
| Sideslip that balances it | 13.8° → M12 9.9° | 13.1° → 9.3° | 23.2° → 24.0° |
| Dutch roll ωn, ζ at start | 9.42, 0.269 → 9.41, 0.271 | 6.15, 0.281 → 6.14, 0.283 | 4.49, 0.230 → 4.55, 0.230 |
| Spiral, time to double at start (B0 → M1, M2, M12) | 7.9 → 7.0, 5.3, 4.4 s | 12.5 → 11.0, 8.3, 6.9 s | 4.7 → 4.0, 4.5, 3.8 s |

- **M1:** the helix exceptions become stale and go; flown full-aileron rate rises; in the card the roll flies partly in the local regime, so the peak rises less than ×1.35–1.38 (Lumber +9 %, F4U +41 %, Extra 300S +40 %). Adverse sideslip in the roll grows with p̂.
- **M2:** less adverse yaw in a roll (EXE/BG about −30 %, GTP −8 %); more roll from rudder (`rudder_step` induced roll up, EXE/BG most); the spiral, already divergent at B0, diverges faster (hands-off bank at 10 s larger, about ×1.5–2 on EXE/BG). Dutch roll within 1 %.
- **No change:** trim, pitch, stall speed and break, vmax, ground handling, propulsion (no coefficient they read changes). Spins are mostly local: entry and recovery should keep their outcome, turns within about 10 %.

## Measurement method (M)

Ratios and the oracle and local `Clr`/`Cnp` about the CG come from a scratch probe that reuses the functions of `test_lateral_regime_consistency.gd` on any file (one Godot process for all 15 variant files). Card v5, `--only trim_sweep,stall_power_off,vmax,modes,roll_rate,rudder_step,hands_off,spin`, reference backend, `--data` per variant, valid 8/8 in every run; TREE is the live file.

## Extra 300 EP (landed: M1 + M2)

- **Identity.** `extra_300_electric.json` `e2503860…62d7` → `22f404d2…3cce`; `battery/extra_300_electric_pack.json` `e7341095…744e` → `0595b517…7a30` (CRLF). The pack deep-copies the airframe, so it moves by the same leaves. `--check` passes; the landed bytes equal the scratch M1+M2 file.
- **Leaves** (JSON diff against TREE, 8): B0 staleness `wing_aileron_effectiveness` 0.535681 → 0.602843; mechanisms `Clp` −0.579906 → −0.428465, `Clr` 0.085980 → 0.123193, `Cnp` −0.042990 → −0.009864 (all as predicted); four source strings.

| Variant | Helix p̂ oracle/local (ratio) | Oracle `Clp`/`Clr`/`Cnp` at CG | Local `Clr`/`Cnp` | Card modes at start: DR Hz, ζ; roll τ; spiral ×2 at 1.3Vs/start/0.8Vmax | Roll peak start R/L °/s | Rudder R: peak roll °/s | Hands-off bank 10/30 s, heading 30 s |
| --- | --- | --- | --- | --- | --- | --- | --- |
| TREE | 0.354/0.440 (1.24) | −0.579/0.081/−0.044 | 0.092/−0.026 | 1.499, 0.269; 0.032; 4.0/7.7/19.4 s | 766/771 | 22.9 | 37.3/43.7°, 674° |
| B0 | 0.354/0.497 (1.40) | same | same | same | 845/853 | 23.5 | 37.6/43.7°, 678° |
| M1 | 0.480/0.497 (1.04) | −0.427/0.081/−0.044 | same | 1.509, 0.268; 0.043; 3.7/6.8/15.9 s | 845/853 | 23.7 | 46.9/49.6°, 808° |
| M2 | 0.354/0.497 (1.40) | −0.579/0.118/−0.011 | same | 1.490, 0.272; 0.032; 3.0/5.2/11.0 s | 845/853 | 24.8 | 42.9/47.1°, 753° |
| Landed | 0.480/0.497 (1.04) | −0.427/0.118/−0.011 | same | 1.497, 0.272; 0.043; 2.6/4.3/8.6 s | 845/853 | 25.2 | 52.3/52.7°, 893° |

CYβ 0.954, Clβ 1.012, Cnβ 1.005 in every variant (no sideslip term changed). Trim, stall (8.08 m/s, left drop 46°), vmax, spin outcome (right recovers in 0.73 s; left 0.73 turns) unchanged within 1–2 %.

- **Hits:** every derivative; helix ratio 1.04 (predicted 1.03); B0 1.40 (1.39); Dutch roll and ζ (9.41 rad/s, 0.272 against 9.41, 0.271); roll τ 0.043 s; spiral doubling at start 4.3 s (4.4).
- **Misses:** the card's full-aileron peak did not move with M1 (845 → 845 °/s; predicted a rise). At p̂ 0.48 the tip incidence is about 27°, so the full-stick roll flies wholly in the local law, which reads neither `Clp` nor `Cnp`; its +10 % against TREE is the B0 aileron effectiveness. Rudder-step roll rose 7 %, not 43 % like `Clr`: the step reaches 39° of sideslip, also local. Hands-off bank at 10 s rose ×1.39 (predicted ×1.5–2).
- **Spiral:** divergent in TREE at all three speeds and faster after landing (start 7.7 → 4.3 s). Not a stable-to-divergent change, so not a STOP; the cause is the fin's `Clr`, which the record says was missing. The weak dihedral estimate (`−0.034·CL`) and the missing body yaw term (FWU-41) are the levers.
- **Pre-existing, unchanged by either mechanism:** the left spin ends in a simulation fault ("RK joint stage evaluation is nonfinite or malformed") in TREE, B0 and every variant; the local law's `Cnp` (−0.026) and `Clr` (0.092) differ from the oracle in both directions before and after (no test checks them).

## Big Gasser (landed: M1 + M2)

- **Coordination.** Before editing: no uncommitted Big Gasser generator or data edits (`git status`), last commits `89de17a92`, `b3e343110`, `fc79165bb`; the generator equalled HEAD. Two additive hunks (a `roll_terms` helper and the `Clp`/`Clr`/`Cnp` lines) plus source notes; nothing of BG-05e/BG-09 touched.
- **Identity.** `big_gasser_123.json` `c06c3003…4053` → `089de693…2f8a` (CRLF); `ground/big_gasser_123/wheel_profiles.json` unchanged. `--check` passes; bytes equal the scratch M1+M2 file. With the EXE landed and no Gasser edit the generator would copy the EXE's new `Clp` (−0.428465): that inherited value is replaced by its own.
- **Leaves** (8): B0 staleness `wing_aileron_effectiveness` 0.535681 → 0.602843 (copied); `Clp` −0.579906 → −0.428408 (kind borrowed → derived), `Clr` 0.085446 → 0.123460, `Cnp` −0.042723 → −0.009781 (as predicted); three source strings.

| Variant | Helix (ratio) | Oracle `Clp`/`Clr`/`Cnp` at CG | Card modes at start: DR Hz, ζ; roll τ; spiral ×2 1.3Vs/start/0.8Vmax | Roll peak start R/L | Rudder R peak roll | Hands-off bank 10/30 s, heading 30 s |
| --- | --- | --- | --- | --- | --- | --- |
| TREE | 0.354/0.440 (1.24) | −0.579/0.080/−0.043 | 1.014, 0.291; 0.052; 6.4/12.4/32.2 s | 455/460 | 13.3 | 25.4/35.7°, 359° |
| B0 | 0.354/0.497 (1.40) | same | same | 506/511 | 13.5 | 25.4/35.7°, 359° |
| M1 | 0.480/0.497 (1.04) | −0.427/0.080/−0.043 | 1.020, 0.289; 0.070; 5.9/11.0/26.6 s | 506/511 | 13.5 | 29.7/40.2°, 419° |
| M2 | 0.354/0.497 (1.40) | −0.579/0.118/−0.010 | 1.008, 0.294; 0.052; 4.8/8.3/17.7 s | 506/511 | 14.3 | 28.8/41.4°, 411° |
| Landed | 0.480/0.497 (1.04) | −0.427/0.118/−0.010 | 1.013, 0.294; 0.071; 4.1/6.9/13.9 s | 506/511 | 14.5 | 33.2/46.3°, 480° |

CYβ 0.954, Clβ 1.012, Cnβ 1.003 throughout. Both card spins recover in every variant (0.88/0.91 s); stall 12.72 m/s, vmax and trim unchanged.

- **Hits:** derivatives, helix 1.04 (1.03), roll τ 0.052 → 0.071 s (0.071), spiral at start 12.4 → 6.9 s (12.5 → 6.9), ζ +0.003 (+0.002). **Misses:** as on the EXE, the full-aileron peak and rudder-step roll fly in the local law (peak unchanged, rudder roll +7 %); hands-off bank at 10 s ×1.31 (predicted ×1.5–2).
- **`test_spatial_powered_stage`:** 437 checks, the same 2 Big Gasser failures before and after ("no-key propulsion fallback retains direct local-point arithmetic", "no-field Dynamics preserves exact historical fallback"); not repaired.

## Twin Porter (landed: M1 + M2)

- **Identity.** `guaro3d_twin_porter.json` `6da16ad4…7522` → `a6d5f77c…e332`; `battery/guaro3d_twin_porter_pack.json` `ef1159f3…e858` → `5df00fd0…e7b0` (CRLF; deep copy, same leaves). `--check` passes; bytes equal the scratch M1+M2 file. The EXE template contributes only units and conventions: GTP's B0 output is the same before and after the EXE landing.
- **Leaves** (8): B0 staleness `wing_aileron_effectiveness` 0.473050 → 0.531305; `Clp` −0.731768 → −0.527251, `Clr` 0.130725 → 0.137772, `Cnp` −0.065363 → −0.051726 (as predicted); four source strings.

| Variant | Helix (ratio) | Oracle `Clp`/`Clr`/`Cnp` at CG | Card modes at start: DR Hz, ζ; roll τ; spiral ×2 1.3Vs/start/0.8Vmax | Roll peak start R/L, adverse β | Rudder R peak roll, bank 2.75 s | Hands-off bank 10/30 s, heading 30 s |
| --- | --- | --- | --- | --- | --- | --- |
| TREE | 0.183/0.230 (1.26) | −0.733/0.137/−0.066 | 0.714, 0.231; 0.053; 4.0/4.6/11.9 s | 280/275, 15.9° | 22.2, 29.9° | 30.1/49.4°, 834° |
| B0 | 0.183/0.257 (1.41) | same | same | 301/294, 15.3° | 22.4, 30.1° | 30.1/49.4°, 834° |
| M1 | 0.253/0.257 (1.02) | −0.529/0.137/−0.066 | 0.729, 0.231; 0.074; 3.4/3.9/9.1 s | 314/304, 15.4° | 26.4, 37.5° | 42.7/53.3°, 1021° |
| M2 | 0.183/0.257 (1.41) | −0.733/0.144/−0.052 | 0.710, 0.231; 0.053; 3.8/4.4/11.1 s | 301/294, 15.3° | 22.8, 30.6° | 31.6/49.9°, 858° |
| Landed | 0.253/0.257 (1.02) | −0.529/0.144/−0.052 | 0.724, 0.232; 0.074; 3.3/3.7/8.4 s | 314/304, 15.3° | 27.0, 38.3° | 44.6/53.7°, 1047° |

CYβ 0.956, Clβ 0.982, Cnβ 1.005 throughout. Both spins (4.3 and 4.2 turns in 6 s) recover in 0.34–0.35 s in every variant; stall 9.34 m/s, vmax and trim unchanged.

- **Hits:** derivatives, helix 1.02 (1.02), B0 1.41 (1.42), DR frequency +1.4 % (+1.3 %), ζ unchanged, roll τ 0.053 → 0.074 s, spiral at start 4.6 → 3.7 s (4.7 → 3.8). At p̂ 0.25 the roll is partly attached: peak +4 % against the oracle's +38 %.
- **Misses:** M2's adverse-yaw cut (predicted −8 % of the yaw moment) is invisible in the card's adverse sideslip (15.3° in every variant), and M1 raises rudder roll +18 %, more than M2 (+2 %): the rudder step's roll rate is limited by roll damping. Hands-off bank at 10 s ×1.48 (×1.5–2).

## Tests (landed tree, one Godot process at a time; real counts)

- **Pass, 0 failed:** `test_damping_regimes` 20, `test_aircraft_data` 88, `test_aircraft_contract` 6128 (a run during other sessions' edits showed 9 "v2-only model refused by the legacy adapter" on Stik, P-51, jet, Lumber and Mega Stick files; the rerun passed), `test_electric_data` 59, `test_electric_propeller_laws` 58, `test_strip_induced` 71, `test_strip_antisymmetric` 21, `test_tail_rate_moments` (pitch and yaw rate only), `test_big_gasser` 605, `test_extra_300_electric_linkage` 1628, `test_extra_300_gear_envelope` 2, `test_extra_300_premium_sections` 319, `test_extra_300_wheel_profile` 18, `test_guaro3d_twin_porter_launch` 16, `_model` 74, `_physics` 75, `test_ground_effect` 58, `test_rates` 96, `test_controller_rates` 67, `test_native_macos_domain_world` 9, `test_landing_practice`, `test_slipstream_scalar` (90,001 comparisons), `test_aircraft_flight_shell` 62, `test_wing_body_roll` 17, `test_aircraft_catalog` 144, `test_body_side_force` 60, `test_generator_rate_datums` 281, `test_induced_integrity` 177.
- **`test_lateral_regime_consistency`:** 122 → 119 → 116 checks as the three exceptions went, 0 failed after each landing. A last run failed only on the P-51 and F4U Cnβ exceptions (local/oracle 1.011 and 1.016), which another session's edits made stale; their entries were left.
- **No recorded number needed re-recording;** no physics criterion changed.
- **Skip (stale native library, "mirrored source differs … aircraft_catalog.gd"):** `test_extra_300_native_flight`, `test_guaro3d_twin_porter_native_flight`, `test_native_macos_start_guard`, `test_native_electric_plan` (exit 0).
- **`test_spatial_powered_stage`:** 437 checks, 2 failed before and after the Big Gasser landing (the same two Big Gasser fallback checks).
- **Failing on the Mega Stick only** (each failing line names `mega-stick` or `mega_stick.json`): `test_regime_consistency` (153, 1), `test_trace_metadata` (697, 2), `test_workshop_descriptor` (152, 2), `test_economy_catalog` (36, 23: route coverage), `test_crash_energy` (302, 2), `test_fuel_system_contract` (44, 1), `test_telemetry_contract` (1). `test_workshop_trial` fails twice on the default Stik (a scaled recipe does not freeze, then a script error); it touches none of these airplanes and was not run on a baseline.
- **Python:** the three `build_aircraft.py --check`; `research/aero` and `test_fleet_ledger` unittests; Big Gasser `test_review_roll` 3, `test_visual` 1; Twin Porter `test_inspect_source` 7 (EXE `test_visual` cannot import `zlib_ng` in this environment); crash-economics `test_cost_profiles` 16, `test_runtime_data` 38, `test_audit_prices` 12, `test_service_references` 7 (scratch root), `test_compare_prices` 13 (live).

## Identities

- **Renewed:** the three Workshop descriptors, each written alone (`build_descriptors.py --check` reports only the missing `mega-stick.json`); `aircraft-costing.json` and the research `cost-profiles.json` by hand (sorted hashes); `build_catalog`, `build_runtime`, `build_profiles` on a scratch root without the hidden Mega Stick catalog entry (they stop on "coverage drift: mega-stick" in the live tree), all `--check` current, outputs copied (only these routes' and the whole-file hashes moved); the Big Gasser pin in `app/sim/native_macos_domain.gd` (EXE and GTP have none); `fleet_profile.json` via `--write-profile` (byte-identical: no optional law changed), `--check` clean.
- **Left on purpose:** `app/native/kernel/build-receipt.json` and `package.json`, `research/native-kernel/fleet.gd` and `fleet_campaign.py` (Big Gasser `c06c3003…`): the native library rebuild renews them. History: `docs/research/big-gasser/2026-12-16-flight-audit.md`, `research/guaro3d-twin-porter/evidence/rate-moments-2026-12-10/`.

## Open (not this round)

- **Lead decision 2026-12-17:** the faster spiral is accepted with the landing. The fin's `Clr` is a real term that the donor generator already carries, and the spiral was divergent before. What is doubtful is the other side of the balance: a high-wing Twin Porter that doubles its bank in 3.7 s points at its roll-due-to-sideslip estimate, and that belongs to its own track.

- Ground effect and Normal rates for the Extra 300 EP and the Twin Porter (FWU-31, FWU-32); electric wake and propeller terms (FWU-34); crossflow position (FWU-25).
- Spiral divergence on all three (start-speed doubling 4.3, 6.9, 3.7 s): the dihedral estimate `−0.034·CL_ref` and the body yaw term (FWU-41). The Twin Porter freezes its CL-dependent cross terms at 14 m/s, not its 13 m/s start speed (not listed by FWU-39; not changed).
- The EXE left spin ends in a simulation fault in every variant, TREE included. The local law's `Clr`/`Cnp` differ from the oracle (EXE local −0.026 against −0.011 `Cnp`; GTP −0.108 against −0.052); no test compares them. The Twin Porter's stabiliser taper is assumed.
- The FWU-39 guard (`test_tail_rate_moments` for roll rate and sideslip) was not extended. Native library rebuild, exact replay of a preserved `.orfl`, the rest of the card, physical validation.
