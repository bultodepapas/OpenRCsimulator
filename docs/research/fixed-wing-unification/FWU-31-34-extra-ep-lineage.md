# FWU-31/32/33/34 on the Extra 300 EP, then the Big Gasser and the Twin Porter (2026-12-17)

Kind D adoptions of the [fleet plan](../../plans/fixed-wing-physics-unification.md) on the Extra 300 EP (EXE): **M1** ground effect (FWU-31), **M2** Normal rates (FWU-32), **M3** split elevator camber (FWU-33), **M4** propeller normal force and P-factor and **M5** tail wake (FWU-34). Then the lineage (rule 4) and the Twin Porter's (GTP) own M1 and M2. Method of the [predecessor record](FWU-38-39-extra-ep-gasser-porter.md): each mechanism built alone through its generator into scratch, flown with `--data` against the live app (no app copy, disk 96 % full). **C** computed, **M** measured. Nothing here is physical validation.

## B0 (C)

All three generators and `research/big-gasser/fit_ground_effect.py` `--check` current before any edit. sha256: EXE `22f404d2…3cce`, EXE pack `0595b517…7a30`, BG `089de693…2f8a`, BG wheels `ea7d6f88…1c29`, GTP `a6d5f77c…e332`, GTP pack `5df00fd0…e7b0`. Ledger: EXE lacks GE, RT, NF, PF, SS; GTP lacks GE, RT (NF, PF, SS as gaps).

## Derivations (C)

- **M1.** New `research/extra-300-electric/fit_ground_effect.py`: the Big Gasser's tool (`research/p51/p51-20/ground_effect_vlm.py`, 80 panels, α 4°, x = ARP height/span, fit over x 0.06–1.5) on the unscaled geometry. The lattice is scale-free: induced c 17.34414, e 1.17743 (rms 0.0067); downwash c 18.43175, e 1.32135 (rms 0.0122), bit-equal to the Gasser's fit; rows agree to 3.5e-15. ARP on its wheels h/b 0.134 level, 0.123 three-point: σ 0.62, σ_tail 0.56.
- **M2.** No manual for this airframe; the delivery gives only mechanical stops (±30/35/35°). Normal travel = the GP Extra 300S manual's low rate (EXT6P03 p43, in `gp_extra_300s_60.json`) transferred through each airplane's own linear oracle: equal p̂ = 2Clδa·δa/|Clp|, equal static Δα = Cmδe·δe/Cmα and equal β = Cnδr·δr/Cnβ (moments about each inventory CG). EXG Normal: p̂ 0.0983, Δα 19.6°, β 12.0°. EXE full throw: p̂ 0.479, Δα 70.5°, β 28.6°. Fractions 0.2054, 0.2783, 0.4190 (6.2°, 9.7°, 14.7°); expo 0 (the manual lists none). GTP: the Turbo Lumber's manual low rate (EFL105250B p.14; a high-wing electric utility airplane) the same way, frozen from `turbo_lumber_evolution.json` `06c47dce…`: p̂ 0.2372, Δα 14.71°, β 8.51° → 0.9335, 0.4002, 0.4686 of its ±18/22/25° throws.
- **M3.** `tail_camber_scan.gd -- extra_300_electric.json 35`: the EXE's own tail (free slope 3.168/rad, τ 0.628, 12–24°, CD90 1.2). Min dCN/dδ at δ 0: −1.722 (f 0), −0.258 (0.4), **+0.107 (0.5)**, +0.472 (0.6); the same at every up deflection; peak gain at 35° 0.615 for 0.5. It reproduces the Gasser's reference at 30° (0.419/0.533/0.648). Fraction 0.5.
- **M4.** McCormick/Selig blade-element tables (`stik_witness.py` and X8-06 form) from the EXE's own UIUC `ct_table`, J 0.05–0.80; σ 0.08682 = blade area/disc area of APC's 9x6E station/chord table (`9x6E-PERF.PE0` v2022-0915, sha256 `9d675139…22ea4`, member of APC's `PE0-FILES_WEB-202306.zipx`, sha256 `69038bdd…e4e2`, retrieved 2026-10-20 via the Wayback Machine and manifested in [EX-14 sources](../extra-300-realism/EX-14/propeller-sources.json)); section slope 0.9·2π and C̄d 0.02 estimated as P-51 and X8. C_N 0.0138 and C_M 0.0108 at J 0.60.
- **M5.** Segmented quasi-static wake behind the hub `le(878, 0, −1.75)`: fin and rudder as one piece from the rudder bottom (Z −22.5 mm, span 0.201 m), two stabiliser halves (span 0.212 m), each with the aero surface's area and a linear chord fitted to its own plan polygon's area and centroid; wash [0.8, 1.8], drift 1 − dε/dα = 0.5289, sidewash 1.0; swirl 0.6 (fleet) or 0.

## Predictions (written 2026-12-17 before any flight measurement)

B0 linear numbers from a scratch probe (production `Trim`, `Dynamics.loads`): start 14 m/s, α 4.57°, elevator −2.58°, throttle 0.48, 6085 rpm; static margin 13.4 % c; Cnβ 0.154 (about the CG); full-throttle tail authority dMy/dδe 0, −0.72, −2.89, −6.50 N·m/rad at 0/5/10/15 m/s. Up-elevator reversal cells (35° in fifths, α 4–35°, 14 m/s): 8 up and 7 down, prop stopped or full.

| | Prediction |
| --- | --- |
| M1 | Nothing above two spans. On the runway (CG 0.155 m) wing lift +9–10 % at equal α; tail downwash −44 %: nose-down ΔCm −0.03 at α 4°, −0.06…−0.08 at α 8–10° (1.3–3° of up elevator). Liftoff speed and ground roll within ±3 % (the Lumber's moved +0.5 %); landing float longer, touchdown sink lower, more flare elevator; dead-stick and go-around touchdown points move by metres |
| M2 | Normal full stick: p̂ 0.098 (≈ 153 °/s at 14 m/s against ≈ 745 °/s at full throw), Δα 19.6°, β 12° (linear). The card flies the Full profile: 0 card values move |
| M3 | Reversal cells at α 20–35° up and α 4–20° down disappear except a few at full throw; trim and attached elevator power unchanged; full-throw moment at low α up 10–25 %; spin α +1–3°, right spin still recovers; left-spin fault unchanged |
| M4 | Static margin −0.6 % c (ΔCmα +0.026/rad); Cnβ −3 %; P-factor yaw −0.007 N·m at trim, −0.015 at full throttle (≈ 0.25° rudder); trim change under power nose-up by < 0.01 N·m; card changes small (< 2 % on trim, stall, modes) |
| M5 | Tail authority at full throttle: rest 0 → about −1 N·m/rad; 5 m/s ×3–6; 10 m/s ×2–2.5; 15 m/s ×1.4–1.7. Power-on pitch stiffness up a few % c. Takeoff roll −10…−20 %, liftoff speed −5…−10 % (Stik 61FX: −16 %, −9 %). Dutch roll +10–20 % at start; spiral (doubling 4.3 s) faster; hands-off bank larger. Swirl 0.6: left swing 10–30° in the rudder-free takeoff segment and a heading drift in power_step at high power; swirl 0: swing < 5° |
| GTP M1 | Own fit (`research/guaro3d-twin-porter/fit_ground_effect.py`, same solver): induced c 16.476, e 1.181 (rms 0.0057); downwash c 30.065, e 1.961 (rms 0.0042). The stabilizer sits 0.049 m below the wing chord plane, so the tail ratio falls faster than the EXE's. On its wheels (ARP h/b 0.162): σ 0.67, σ_tail 0.47, lift +6–9 % at equal α, nose-down ΔCm larger than the EXE's per unit lift. As on the high-wing Lumber: liftoff speed and ground roll within ±3 % (sign open), touchdown pitch −0.5…−1.5°, longer float and rollout |
| GTP M2 | Normal p̂ 0.237, Δα 14.7°, β 8.5° (linear); 0 card values move |

## Extra 300 EP: measured (M)

Linear numbers: the scratch probe on each variant file. Card v5, 18 tests (`trim_sweep, stall_power_off, vmax, modes, hands_off, roll_rate, pitch_pull, rudder_step, knife_edge, spin, stall_held, snap_roll, loop, power_step, takeoff, landing, dead_stick_landing, go_around`), reference backend, `--data` per variant, live app; 18/18 valid in every run. Changes are `compare.py` at its default tolerance (1 %, 0.01) against B0.

**M1 ground effect** (16 leaves). Probe, CG 0.155 m above the ground, 10 m/s, prop stopped: lift +13.7 % at α 4–10°; ΔCm −0.021, −0.041, −0.050 at α 4, 8, 10° (0.9, 1.7, 2.2° of up elevator); 0 at 30 m. Card: 13 changes, all on the runway. Landing: touchdown sink 0.52 → 0.47 m/s, pitch 6.2 → 5.7°, 0.5 m further, rollout 38.5 → 42.3 m; dead-stick: sink 0.54 → 0.52, pitch 4.9 → 4.4°, rollout 49.3 → 53.8 m; takeoff roll 6.8 → 6.7 m, liftoff 12.0 m/s. **Hits:** only ground tests move; float longer, sink lower, nose-down trim change (less touchdown pitch for the same flare law), takeoff within ±3 %. **Misses:** lift +13.7 % against +9–10 %; ΔCm about 0.7 times the prediction (the tail law's own downwash is smaller than 2a/(πAR)·α). **Landed.**

**M2 Normal rates** (24 leaves): 0.2054/0.2783/0.4190, expo 0. Card: 0 changes at zero tolerance (it flies the Full profile; this run also shows the live app did not drift between the B0 and variant runs). Normal full stick: p̂ 0.098, Δα 19.6°, β 12° (linear oracle). **Hit. Landed.**

**M3 split camber** (4 leaves, fraction 0.5). Reversal cells 8 up / 7 down → 0 / 1 (α 16°, +21° → +28°), prop stopped and full throttle; trim and attached elevator power unchanged. Card: 65 changes in five tests:

| | B0 | M3 |
| --- | --- | --- |
| Pitch pull, peak α at start / 0.8 Vmax | 33.1 / 31.3° | 58.8 / 55.1° (same load factor and pitch rate) |
| Spin R: turns in 6 s, peak α, recovery | 0.49, 37.5°, 0.73 s | 0.82, 68.5°, 0.73 s |
| Spin L | 0.73, 38.3°, **simulation fault** | 0.93, 75.1°, recovers in 0.84 s |
| Held stall, neutral / wings level | wing drop, 2.35 s, 47 m / mush, 2.93 s, 64 m | mush at α 44°, 7.78 s, 227 m / mush, 7.53 s, 217 m |
| Snap R / L stop error | −7.0 / −9.6° | −81.7 / −14.8° (autorotation ends 92° / 30° short) |

The held stall still recovers: α falls from 44° to 0 within 0.3 s of the push, then the card's wings-level loop thrashes in the −55…−80° dive it starts from (roll ±85°), which is the extra time. With ±35° of elevator the tail now holds a harrier-like α 44° at full up instead of 26°. **Hits:** reversals removed, trim unchanged, both spins still recover. **Misses:** spin and pull α +31…+37° (predicted +1–3°); the left-spin fault disappears (predicted unchanged); held-stall recovery 3.3× longer (pilot loop in a steep dive, not a lost recovery). No regression in kind. **Landed.**

**M4 normal force and P-factor** (40 leaves). Probe: power-on static margin 13.39 → 12.80 % c, Cnβ 0.1536 → 0.1490 (−3.0 %), full-throttle P-factor yaw −0.0147 N·m at the start α, trim rudder −0.18 → −0.44°, trim α −0.03°; power off unchanged. Card: 134 changes, all small: trim α ≤ 0.02°, Dutch roll −1.1 %, spiral doubling 4.3 → 4.4 s, short period +0.8 %; rudder-free takeoff heading change in 3 s 0.4 → 2.9°; rudder-step bank after 2.75 s −23.0 → −18.6° (right), 5.6 → 12.4° (left); knife-edge rudder −0.679 → −0.615; left spin fault unchanged. **Hits:** every probe number within 0.1 % c, 0.1 % Cnβ or 0.001 N·m of the prediction. **Miss:** the card moved more tests than "< 2 %" suggested, through the P-factor's yaw asymmetry (rudder step, takeoff). **Landed.**

**M5 tail wake** (83 leaves). Pieces: fin and rudder from Z −22.5 mm, chords 0.1210/0.1182 m (footprint 0.02404 m², centroid 0.100 m up); each stabiliser half 0.1237/0.1081 m (0.02457 m², 0.104 m out). Probe and card, swirl 0.6 | swirl 0:

| | B0 | 0.6 | 0 |
| --- | --- | --- | --- |
| Full-throttle dMy/dδe at 0/5/10/15 m/s (N·m/rad) | 0, −0.72, −2.89, −6.50 | −0.94, −3.72, −7.29, −11.38 | −0.91, −3.66, −7.23, −11.32 |
| Full-throttle yaw moment, rudder neutral, at rest / 15 m/s (N·m) | 0 / 0 | −0.093 / −0.380 | 0 / 0 |
| Static margin power on at trim; Cnβ | 13.4 % c; 0.154 | 16.2 % c; 0.175 | 16.2 % c; 0.175 |
| Takeoff roll, liftoff; heading change rudder-free 3 s | 6.8 m, 12.0 m/s; +0.4° | 6.7 m, 11.97 m/s; **−15.0°** | 6.8 m, 12.0 m/s; −0.7° |
| Dutch roll at start; spiral ×2 (1.3 Vs/start/0.8 Vmax) | 1.497 Hz; 2.6/4.3/8.6 s | 1.596; 2.5/4.2/8.5 | 1.594; 2.5/4.2/8.5 |
| Hands-off bank 10/30 s, heading 30 s, height 30 s | 52/53°, 893°, −212 m | 44/44°, 763°, −127 m | 54/53°, 929°, −203 m |
| Power-off stall: height lost, recovery (full power) | 30.2 m, 3.63 s | 45.5 m, 5.09 s | 43.7 m, 4.86 s |
| Power step 100 %: inverted at (elevator at trim) | 6.88 s | 6.03 s | 6.03 s |
| Card changes against B0 | – | 215 | 175 |

Left spin fault unchanged in both. **Hits:** tail authority at rest −0.94 (≈ −1), ×5.1 at 5 m/s, ×2.5 at 10 m/s; power-on pitch stiffness up (+2.8 % c); Dutch roll up; spiral slightly faster; swirl 0.6 swings the rudder-free takeoff left 15° (10–30°), swirl 0 < 1°. **Misses:** ×1.75 at 15 m/s (predicted 1.4–1.7); Dutch roll +6.5 % (10–20 %); takeoff roll −1.5 % and liftoff −0.3 % (predicted −10…−20 % and −5…−10 %): at T/W 1.7 the 6.8 m roll is already thrust-limited, not rotation-limited; hands-off bank falls with 0.6 (predicted larger). The power-off stall's powered recovery loses 14 m more with either swirl: the wake's nose-up pitch at full power delays the unload.

**Swirl decision: 0.6.** No card segment departs with it: hands-off flight diverges less than with 0 (bank 44 against 54°), the power step is the same, the rudder-held takeoff holds heading within 1.4° (0.10 stick), and the 15° rudder-free swing is the left swing a pilot holds with right rudder. The Stik's reason for 0 (its scripted full-throttle dive test) has no EP counterpart. **Landed** (with the test outcome below).

**Landed set M1–M5 (swirl 0.6)**, bytes equal to the installed file; 253 card changes against B0, 18/18 valid. Takeoff roll 6.8 → 5.9 m and liftoff 12.0 → 11.09 m/s (the combination reaches M5's predicted size; no single mechanism did); rudder-free swing −11.8°; landing sink 0.52 → 0.47 m/s, pitch 6.2 → 5.6°; Dutch roll 1.497 → 1.561 Hz, ζ 0.272 → 0.283; spiral doubling at start 4.3 → 4.4 s; hands-off bank 52 → 43°; both spins recover (α 71/77°, 0.72/0.85 s; the left-spin fault is gone); pull α 60°; held stall recovers in 8.7/7.7 s (M3's pilot-loop dive); power-off stall loses 46 m (M5). No recovery lost, no mode turned divergent, no control reversal, every start succeeds.

## Leaves and identity (C)

| File | sha256 old → new | Leaves |
| --- | --- | --- |
| `extra_300_electric.json` | `22f404d2…3cce` → `b17dd156…46af` | 167 new: `aero.ground_effect` (4 quantities), `controls.rates.normal` (6), `horizontal.elevator_camber_fraction`, `propeller.normal_force` and `pfactor_moment` (J 0–0.80), `propeller.slipstream` (hub, three pieces, wash, swirl 0.6, drift, sidewash); nothing else |
| `battery/extra_300_electric_pack.json` (CRLF) | `0595b517…7a30` → `c1bb8d2e…3554` | the same (deep copy) |

## Big Gasser (rule 4: regenerated, inherits nothing)

No generator edit (`git status` and `git log` on its files: last data commit `2c6912836`, no uncommitted hunks). Regenerated from the landed EXE (and with each scratch variant): `big_gasser_123.json` stays `089de693…2f8a`, wheels `ea7d6f88…1c29`; `fit_ground_effect.py --check` current. Every EXE addition reaching its deep copy is replaced by its own value in place:

| EXE leaf | What the Gasser keeps | Why |
| --- | --- | --- |
| `aero.ground_effect` | its BG-05b fit (same four numbers: the lattice is scale-free), its own sources | equal by similarity; nothing to inherit |
| `horizontal.elevator_camber_fraction` 0.5 | its BG-05d 0.5 | the same tail; the EXE scan reproduces BG-05d |
| `controls.rates` | its BG-04 precision travel 0.667/0.314/0.571 with expo | its own builder's setting for its weight and Reynolds number |
| propeller terms and wake | its BEM 28x10 tables, hub force and BG-05 wake (wing stations, swirl 0.6) | its own propeller, engine and scale |

## Twin Porter (landed: M1 + M2; NF, PF, SS waived)

The EXE template contributes only conventions: the GTP generator replaces controls, aero and propulsion and pops `aero.ground_effect`, so its output from the landed EXE equals its output from B0 (checked byte for byte). Its own mechanisms:

| | Measured | Prediction |
| --- | --- | --- |
| M1 probe (CG 0.204 m, 10 m/s) | lift +9.5 %; ΔCm −0.029/−0.051/−0.062 at α 4/8/10° (1.6/2.8/3.4° of elevator); 0 at 30 m | lift +6–9 % (miss, slightly larger); larger nose-down ΔCm per unit lift than the EXE (hit) |
| M1 card (14 changes, all on the runway) | landing sink 0.58 → 0.41 m/s, pitch 5.5 → 4.7°, rollout 25.4 → 27.1 m; dead-stick sink 0.52 → 0.37, pitch 4.4 → 3.7°; takeoff 9.1 m, liftoff 13.84 → 13.83 m/s | hit |
| M2 | 0.9335/0.4002/0.4686, expo 0; card 0 changes at zero tolerance | hit |

- **Identity.** `guaro3d_twin_porter.json` `a6d5f77c…e332` → `5af60648…c78b`; `battery/guaro3d_twin_porter_pack.json` `5df00fd0…e7b0` → `c818dbf5…1ec9` (CRLF); 40 leaves each: `aero.ground_effect` (16) and `controls.rates.normal` (24), nothing else.
- **Waived** in `fleet_profile.json`: NF, PF, SS, "two discs and two rotors" (GTP-03 centreline drive; FWU-43, GTP-10/11, AS-16).

## Identities

- **Renewed:** Workshop descriptors `extra-300-electric` `a2ff188b…` → `aedf2efc…` and `guaro3d-twin-porter` `801d7045…` → `a402a293…`, each written alone (`build_descriptors.py --check`: 16 current); the four pins in `aircraft-costing.json` and the research `cost-profiles.json` by hand (sorted), then `build_catalog`, `build_runtime`, `build_profiles` on the live tree, each `--check` current (only these routes' lines and the whole-file hashes moved); `fleet_profile.json` (EXE: GE, RT, NF, PF, SS and CAM present, no waivers; GTP: GE, RT present; NF, PF, SS `waived`), `fleet_ledger.py --check` clean (after the other engineers' Turbo Lumber and electric Stik edits: 0 open gaps fleet-wide). These shared-file hunks (economy, fleet profile, plan, `test_electric_propeller_laws`, `test_trace_metadata`) were committed with the Turbo Lumber's `85f9630ac`, which took those files whole. `native_macos_domain.gd` pins neither airplane; the Big Gasser's pin is unchanged with its bytes.
- **Old hashes** (first 12 hex) under `app`, `research`, `tools`: only `app/native/kernel/build-receipt.json` (mirrored-source list). **Native:** the EXE and GTP have no fleet rows in `research/native-kernel/fleet.gd` or `fleet_campaign.py`; the Big Gasser's rows stay valid (bytes unchanged). The four changed files are mirrored sources, so the installed Linux library (`dccd2a026`) is stale for them until the next rebuild renews the receipt.

## Tests (landed tree, one Godot process at a time; real counts)

65 suites (every test naming these airplanes plus the requested physics, contract, start and Workshop suites): 63 `ok`, five of them skips, and 2 known reds.

- **Pass, 0 failed, including:** `test_electric_propeller_laws` 58, `test_electric_data` 59, `test_ground_effect` 59, `test_rates` 98, `test_controller_rates` 68, `test_propeller_wake` 23, `test_slipstream_scalar` 120,001 comparisons (12 aircraft), `test_regime_consistency` 153, `test_lateral_regime_consistency` 114 (no exception needed), `test_damping_regimes` 20, `test_aircraft_data` 88, `test_aircraft_contract` 6338, `test_aircraft_modules` 97, `test_tail_rate_moments`, `test_trace_metadata` 698, `test_runway_start` 20, `test_half_power_start` 104, `test_wind_flight` 54, `test_workshop_compiler` 455, `test_workshop_virtual_size` 181, `test_big_gasser` 605, `test_extra_300_electric_linkage` 1628, `test_extra_300_premium_sections` 319, `test_extra_300_wheel_profile` 18, `test_extra_300_gear_envelope` 2, `test_guaro3d_twin_porter_launch` 16, `_model` 74, `_physics` 75, `test_aircraft_catalog` 144, `test_aircraft_customization` 260, `test_aircraft_package_proofs` 350, `test_aircraft_flight_shell` 62, `test_economy_catalog` 186, `test_crash_energy` 303, `test_crash_cost_common_coverage` 1866, `test_fuel_system_contract` 44, `test_workshop_descriptor` 158, `test_workshop_trial` 69, `test_vehicle_paint` 2476, `test_propeller_blur` 193, `test_rt_engine_scene` 299; the Home, UI, audio, landing and catalog suites `ok`.
- **Adapted, no criterion loosened** (`test_ground_effect` and `test_rates` failed once before this, on the session's file-identity check; rerun after): `test_rates`, `test_controller_rates` and `test_ground_effect` used the Twin Porter as their airplane without rates or ground effect; every catalog airplane now has both, so each flies the Twin Porter's own file with the key removed (in memory, no file identity), and `test_rates` checks the two derived profiles. `test_electric_propeller_laws` and `test_trace_metadata` name the EXE among the term, wake and split-camber adopters (both files also carry the other engineers' Lumber and electric Stik lines). No recorded number moved.
- **Known reds, not this work:** `test_spatial_powered_stage` 437 checks, the same 2 Big Gasser fallback checks fail (its bytes did not change); `test_engine_sound` 31, 1 failed: the blade-count list lacks `mega-stick`. **Skip** (stale native library for the four changed files): `test_extra_300_native_flight`, `test_guaro3d_twin_porter_native_flight`, `test_native_macos_start_guard`, `test_native_electric_plan`, `test_native_soundscape_core`.
- **Python:** the three `build_aircraft.py --check`, the three `fit_ground_effect.py --check`; `research/aero` tests; `test_modules`, `test_physical_identity_sources`, `test_schema_v2`, `test_models`, `test_conformance`; `test_fleet_ledger` 19; crash-economics `test_runtime_data`, `test_audit_prices`, `test_compare_prices` OK, `test_cost_profiles` 1 of 16 fails (expects 14 routes, the Mega Stick made 15); `tools/ci/check-sources.sh` rc 0.

## Open

- Native: rebuild the Linux library for the four changed mirrored files and renew the receipt; Windows and macOS libraries. Exact replay of a preserved `.orfl` and tick cost (rule 1 D) were not run.
- The EXE spiral stays divergent (doubling 4.4 s at start); FWU-41 and the dihedral estimate. The power-off stall's powered recovery loses 46 m against 30 m (the wake's nose-up at full power). The card pilot's wings-level loop thrashes in near-vertical dives (held-stall recovery 8.7 s).
- GTP: FWU-33 by its own scan; NF, PF, SS with two discs (FWU-43). Rates for both airplanes are derived, not a builder's setting; the Lumber reference is frozen at `06c47dce…`.
- Nothing here is physical validation or pilot acceptance.
