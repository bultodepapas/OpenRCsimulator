# FWU-34 on the electric Ugly Stik: propeller normal force, P-factor and tail wake (2026-12-17)

Kind D. The electric Stik had only the aero part of the [Stik family promotion](FWU-stik-family-promotion.md), because its propeller data had no blade section. The blade section is now APC's own table, and the family rule derives all three terms: normal force, P-factor, and the tail wake with swirl 0. One byte change through `research/propulsion/stik-6s/build_aircraft.py`, ideal and pack files. Plan: [FWU](../../plans/fixed-wing-physics-unification.md). Software evidence only; nothing here is measured.

## Blade source and solidity

| Item | Value |
| --- | --- |
| Source | APC `12x8E-PERF.PE0` (v2022-0915, simulation date 2022-09-22), member of `PE0-FILES_WEB-202306.zipx`; Wayback URL `https://web.archive.org/web/20230529130449id_/https://www.apcprop.com/wp-content/uploads/2023/05/PE0-FILES_WEB-202306.zipx` |
| Pins | archive sha256 `69038bdd…e4e2` (1,020,441 bytes); member sha256 `1303b7f0…7661` (9,006 bytes). Fetched 2026-10-20 for [EX-14](../extra-300-realism/EX-14/propeller-sources.json); reused here, no new download and no web request |
| Local copy | `references/rc-propellers-12x6/` (gitignored, reference only); the member is extracted from the archive. The 40 station/chord rows, hub transition 1.1 in, R 6.0 in, 2 blades and the pins are carried in `research/propulsion/stik-6s/installation.json` (`propeller.blade_geometry`) |
| Solidity | σ = B·∫c dr / (πR²), trapezoid over the rows: area 4.0538 in² per blade, **σ 0.07169** (`derived`). The same formula gives 0.0725 for the 12x6E, the [MoonRunner record](FWU-moonrunner-landing.md)'s value. The basic Stik's single-chord rule gives 0.0707 |
| Section | slope 5.5 and cd0 0.022, the Stik family's own values (`estimated`, `app/data/glow/stik_61fx_2t.json`); not the MoonRunner's 0.9·2π and 0.02 |
| Ct(J) | the aircraft's own `ct_table` (APC `PER3_12x8E.dat` rows, computed) |
| Hub | [−0.293276, 0, 0] m: the generator keeps the donor hub and the propeller item at −0.286 m, so it equals the glow Stik's hub |

## One rule

`research/glow-engines/stik_witness.py` `apply()` is the family rule. Its only change: a section may carry its own `solidity` (the glow and basic Stik keep the single-chord formula). `build_aircraft.py` now calls `stik_witness.apply(raw, ct, section, …, mechanisms=('W3','W4'), swirl=0)`. `--terms` and `--swirl` exist for `--draft-dir` scratch variants only. With `--terms none` the generator reproduces B0 byte for byte. Checks: `stik_witness.py --check`, `build_installations.py --check` and the glow unit tests (63) pass. The six other Stik files keep their bytes: basic `9a8c92ae…`, 55AX `0b1434c4…`, 55AX-APC `14aa5e03…`, 61FX `d70f1a95…`, FS64V `f9b42116…`, FS64V-APC `c67ba2e8…` (checked before and after).

## Prediction (written 2026-12-17 16:55 UTC, before any candidate flew) and result

B0 was probed first: Dutch roll ω·b/2V 1.277 at the 25e CL (17.88 m/s), ζ 0.359, spiral τ +16.5 s. Thrust loading is the glow Stik's (36.8 N and 2.600 kg, T/W 1.44; basic 41.2 N and 2.879 kg, 1.46), same disc and wing; tables C_N 0.003078/0.008501 at J 0.3/0.5 against 0.003012/0.008185.

| Quantity | Glow family | Predicted | Measured | Hit |
| --- | --- | --- | --- | --- |
| Static margin under power (M1, trim throttle, against power off) | −0.33 % c | −0.34 % c | −0.47 % c; with the wake (all) +1.1 % c | miss, 0.13 |
| dMy/dδe at full throttle, rest / 5 / 10 m/s (M2) | ×10 at 5, ×4 at 10 | ×9, ×4 | 0 → −4.56; −1.82 → −14.48 (×8.0); −7.26 → −26.33 (×3.6) N·m/rad | low by 10 % |
| dMz/dδr, 5 / 10 m/s | ×13, ×5 | not given | −0.72 → −7.68 (×10.6); −2.90 → −13.15 (×4.5) | – |
| Takeoff ground roll, liftoff speed (all) | 17.0 → 14.2 m, −8 % | −12 to −18 %, −5 to −9 % | 12.3 → 10.4 m (−15 %); 15.39 → 14.20 m/s (−7.7 %) | hit |
| Knife-edge sink | unchanged | unchanged | 50 %: 13.71 → 13.15 m/s (−4 %); 100 %: −0.25 → −0.23; rudder −13 % | near |
| Dutch roll frequency at 15 m/s | +15–18 % | +12 to +18 % | 0.676 → 0.787 Hz (+16 %) | hit |
| Dutch roll ratio, 25e CL (M1 / M2 / all) | 1.006 / 1.229 / 1.181 | 1.24 / 1.50 / 1.45 | 1.232 / 1.535 / 1.468 | hit |
| Dutch roll ζ (all) | 0.315 | about 0.34 | 0.352 | hit |
| Spiral τ at the 25e CL (all) | +46 s | +30 to +60 s | +32.6 s, stable | hit |
| Spiral λ at 15 m/s (all) | −0.003 | about −0.02 | −0.017 | hit |
| Hands-off bank at 30 s | 3.9° → 16.4° | 10–20° | 1.5° → 9.7° | marginal miss |
| Stall speed on / off, break | unmoved | within 2 % | 8.62 → 8.62, 9.08 → 9.08 m/s; same breaks | hit |
| Spin (both) | same kind | same kind, turns within 20 % | spin, 4.25 → 4.24 turns, recovery 0.23/0.26 → 0.23/0.27 turns | hit |

The card flew 13 tests on the ideal source (trim sweep, both stalls, vmax, modes, hands-off, pull, roll, rudder step, knife-edge, spin, takeoff, power step), the full set also on the pack file (takeoff 11.8 → 10.1 m, liftoff 15.62 → 14.41 m/s, bank 1.9° → 10.0°, Dutch roll 0.676 → 0.787 Hz). Roll rate moved ±3 % (177.6 → 177.8 °/s at start speed). Rudder-free takeoff swing −0.2° → +2.0°. Both `power_step` idle and 25 % climb rates changed (+19 to +42 % less sink); recorded in the card diff.

## D10-R2 criteria (as `test_rudder_authority` and `test_modes` compute them; the test applies them to the basic Stik only)

| Variant | ω·b/2V (0.8–1.2) | ζ (0.264–0.396) | Spiral τ at 25e CL | λ 10/15/25 m/s | Small-bank bank at 40 s (+ / −) | Decay R/L (≤10 %) |
| --- | --- | --- | --- | --- | --- | --- |
| B0 | 1.277 | 0.359 | +16.5 s | +.125/−.057/−.056 | 0.33 / −0.25° | 2.1 / 2.4 % |
| M1 normal force and P-factor | 1.232 | 0.377 | +12.3 s | +.100/−.081/−.071 | 0.21 / −0.16° | 1.8 / 2.3 % |
| M2 wake, swirl 0 | 1.535 | 0.334 | +85.4 s | +.205/+.005/−.022 | 2.86 / −1.98° | 2.5 / 2.8 % |
| **Landed: M1 + M2** | **1.468** | 0.352 | +32.6 s | +.182/−.017/−.036 | 1.38 / −1.02° | 2.1 / 2.6 % |
| M2', swirl 0.6 | 1.527 | 0.336 | +61.5 s | +.204/+.002/−.023 | 2.12 / −1.47° | 2.5 / 2.7 % |

**The ratio is out of the band at B0, and the wake is not the cause.** B0's 1.277 comes from the inventory's yaw inertia, 0.277 kg·m² against the basic Stik's 0.466 (aligned-box estimate; the 247 g balance fixture and the glow engine are gone): Iz/(m·b²) is 0.0459 against 0.0698, a factor √(0.0698/0.0459) = 1.233 on the frequency. The basic Stik's accepted 1.037 × 1.233 = 1.279 (B0), and 1.181 × 1.233 = 1.456 (landed, measured 1.468). The wake's own relative effect is +14.9 % here against +13.9 % on the basic Stik. The brief's rule leaves the wake out unless geometry explains the excess; the inertia does, so the wake lands. Nothing was tuned. The excess is a finding about the unbuilt inventory's inertia: a real conversion would put mass back in the tail and the nose. The other criteria hold.

**Lead decision 2026-12-17: the wake stays.** The 0.8–1.2 band is the basic Stik's flight-referenced criterion, and the electric Stik was outside it before this change for a reason the wake does not touch: its yaw inertia. The wake's relative effect is the same as on the basic Stik (+14.9 % against +13.9 %). What this exposes is the inventory's aligned-box yaw inertia of 0.277 kg·m², 59 % of the glow Stik's; that estimate is the item to check, with the swing test the Stik lateral record already asks for.

## Swirl data point (full set, swirl 0.6, same card)

| Quantity | Swirl 0 (landed) | Swirl 0.6 |
| --- | --- | --- |
| Rudder-free takeoff swing in 3 s | +2.0° | −24.5° (the card's signed value) |
| Takeoff max heading error under rudder | 0.2° | 2.8° |
| Hands-off bank / heading change at 30 s | 9.7° / 132° | 13.6° / 196° |
| Ground roll, liftoff | 10.4 m, 14.20 m/s | 10.3 m, 14.11 m/s |
| Dutch roll ratio (M2 alone) | 1.535 | 1.527 |

It repeats the glow finding (a 19–20° swing at 0.6): the electric Stik follows its family at swirl 0. `test_glow_dive_support` is glow-only and was not run.

## Changed leaves and hashes

Added to `propulsion.propeller` in both files, nothing else: `normal_force`, `pfactor_moment` (22 rows, J 0–1.05) and `slipstream` (hub, wash [0.8, 1.8], swirl 0, drift 0.543, sidewash 1, fin piece and two stabiliser halves of the basic Stik's footprints). `thrust_angles` was already authored.

| File | sha256 old → new |
| --- | --- |
| `stik_electric_6s.json` | `b4f2a044…` → `48e7ea3c829cfefb58810d236b5703562271c540e3920f9580531e4a079e2cb2` |
| `battery/stik_electric_6s_pack.json` | `95606097…` → `4bf772929255013f8f3055a0a02be65e304c73ae6ea812577a6ac0ba18d43063` |

The aero block stays byte-equal to the basic Stik's (`test_regime_consistency`). Reference-backend runway starts, ideal and pack: calm, steady and `spatial-crosswind-v1` start and stay parked 10 s (0 mm drift, no fault); `crosswind` still refuses in the start solver's idle stage, as before ([record](FWU-runway-idle-stage.md)).

## Tests (reference backend, one process at a time, `run_checked` `ok`)

- **Passed, 0 failed:** `test_electric_propeller_laws` 58, `test_electric_data` 59, `test_regime_consistency` 153, `test_lateral_regime_consistency` 114, `test_propeller_wake` 23, `test_slipstream_scalar` 120,001, `test_body_side_force` 60, `test_damping_regimes` 20, `test_aircraft_data` 88, `test_aircraft_contract` 6,284, `test_aircraft_modules` 97, `test_trace_metadata` 698, `test_runway_start` 20, `test_takeoff_roll` 8, `test_half_power_start` 104, `test_wind_flight` 54, `test_modes` 42, `test_rudder_authority` 34, `test_handling` 9, `test_trim` 14, `test_golden` 4, `test_flight_log` 4,417, `test_spatial_wind_start` 15, `test_aircraft_ground_*` (12 files, 84–384 each), the electric, battery and Stik-electric suites, the economy and cost suites, `test_workshop_descriptor` 158, `test_workshop_trial` 69. 83 of the 85 scripts that name the airplane passed.
- **Repaired, two expectations that named the old state:** `test_electric_propeller_laws` (the stock Stik is no longer the term-free control; its specimens strip the three keys in memory, and it joins the adopters) and `test_trace_metadata` (propwash named `tail-slipstream-increment-v1`). No physics criterion was loosened.
- **Red, not this work:** `test_engine_sound` (1, `mega-stick`), `test_skin_fleet` (2, `mega-stick` and `big-gasser-123` kits), `research/crash-economics` `test_cost_profiles.py` (14 ≠ 15 routes, the Mega Stick). 11 `test_native_*` scripts skipped with 0 checks (no installed native library). Python: fleet ledger 19, standardisation 75, aircraft editor 8, glow 63.

## Identities

Renewed and `--check` clean: Workshop descriptor `app/data/workshop/stik-electric-6s.json`; `aircraft-costing.json` pin and `cost-profiles.json` source hashes by hand, then `build_runtime`, `build_catalog`, `build_profiles`, `build_costing_entry` (all `--check` current); `app/sim/native_macos_domain.gd` (ideal and pack); `fleet_profile.json` (`fleet_ledger.py --write-profile`, then `--check`: NF, PF, SS closed; 0 open gaps fleet-wide with the other two landings). Old-hash grep (first 12 hex) under app, research and tools finds only the native receipt. The shared files (macOS domain, economy, fleet profile and the two test expectations) were edited alongside the Extra EP and Turbo Lumber landings; the Turbo Lumber commit `85f9630ac` already carries my hunks in them, so this commit holds the data, generators, descriptor and records.

## Open

- **Native rows:** `app/native/kernel/build-receipt.json` mirrors both files by hash (lines 71 and 83), so the library needs a rebuild; the electric Stik rows of `research/native-kernel/fleet.gd` (`STIK_RUNWAY_REFUSAL`) and `fleet_campaign.py`; the oracle specimens `stik-el-*` use their own fixtures. Platform receipts and the electric propeller-terms oracle need a pass on the new bytes.
- Companion profile and card baselines are not renewed; no `.orfl` replay was run. The wake, swirl and rotation sense have no electric measurement. The yaw inertia estimate sets the Dutch-roll level.
