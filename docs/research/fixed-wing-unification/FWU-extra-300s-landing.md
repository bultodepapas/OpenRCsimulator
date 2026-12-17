# FWU-33 on the Extra 300S, FWU-25 qualified and not adopted (2026-12-17)

The first split-camber adoption after the Big Gasser's [BG-05d](../big-gasser/2026-12-16-elevator.md). Two mechanisms were qualified alone on scratch copies: M1, the split elevator camber (FWU-33), and M2, the [body crossflow position](FWU-25-crossflow-position.md) (FWU-25). Both landed first; the lead then removed M2 the same day, so the landed file is the M1 arm byte for byte. The FWU-39 moment references of `ex05` were re-read and are correct as [recorded](2026-12-16-oracle-moment-references.md): every rate moment is built about the reference CG and transferred once (`derive_physics.py` `Clp`…`Cmq` lines). Nothing there changed.

## Identity

- Started from `0ccded945` with `app/` clean; other aircraft work was uncommitted elsewhere in the tree. Generator `research/extra-300/ex05/derive_physics.py` and its `derivation.md`; no input file changed. The report now names the output by file name, so `OPENRC_AIRCRAFT_OUTPUT_DIR` can write outside the repository; default output is unchanged.
- `gp_extra_300s_60.json` `0f182494…2edf` → `2914f842…58d5ce`, CRLF kept; the interim M1+M2 file was `aa3b3443…163a`. Exactly one block was added: removing it gives the old bytes, so the unrounded EX-14h polar rows are untouched.
- `horizontal.elevator_camber_fraction` 0.5 (`estimated`), chosen by the scan below.
- **Not adopted:** `body_crossflow_position` [0.296133, 0, −0.00789] m, the centroid of the same 0.172243 m² side profile (spinner tip, station top and bottom lines) that gives `body_crossflow_area`. It lies 199 mm aft of and 16 mm above the flight CG, 45 mm above the ARP. The generator still computes it and records it in `derivation.md` for FWU-41.
- **Why not.** This airplane carries no fuselage yaw couple (`body_cn_beta`). Moving the crossflow force to the aft centroid therefore adds only the stabilising half of the slender-body yaw and none of the destabilising forebody (Munk) half. Full-power knife-edge sink went from 12.8 to 18.2 m/s, away from owners' reports that the real airplane holds knife-edge. The body law (FWU-41) supplies both halves together.
- **Lineage (rule 4).** The Extra 300 EP generator deep-copies this file and drops listed donor keys; it rebuilds `horizontal` from scratch, so the camber fraction cannot pass, but the crossflow position would. It now drops `body_crossflow_position` with a comment, a guard for when the donor authors one; the Big Gasser and Twin Porter read only the EP. All three `--check` runs pass and the EP, its pack, the Gasser, the Twin Porter and its pack keep their bytes (`e2503860…`, `e7341095…`, `c06c3003…`, `6da16ad4…`, `ef1159f3…`). They take FWU-33 in their own round.

## Prediction (written before the runs)

The lead's prediction is in the brief. Additions (scratch `prediction.md`): reversals at α 25–35° between neutral and about −10° elevator, none at α ≤ 16°, fewer with wash; fraction 0.5 (0.4 possible); Cnβ ratio 1.01–1.02, Clβ 1.02–1.03; +2.4 N·m yaw and −0.6 N·m roll at β 30°; knife-edge sideslip −1…−2°, sink +1…+2 m/s.

## The defect and the tail scan (M1)

Installed pitching moment about the CG (N·m, + nose up), `Dynamics.evaluate`, quasi-static downwash, zero rates and sideslip, 22 m/s, propeller stopped. Elevator in degrees, + trailing edge down; full throw ±23.9°.

| α (°) | law | +23.9 | +14.4 | 0 | −4.8 | −9.6 | −14.4 | −19.1 | −23.9 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 4 | old | −16.0 | −12.6 | −1.6 | 2.0 | 5.7 | 9.3 | 13.0 | 16.5 |
| 4 | M1 | −19.9 | −12.6 | −1.6 | 2.0 | 5.7 | 9.3 | 13.0 | 16.7 |
| 10 | old | −12.4 | −15.2 | −4.6 | −0.9 | 2.7 | 6.3 | 9.9 | 13.5 |
| 10 | M1 | −23.3 | −15.8 | −4.6 | −0.9 | 2.7 | 6.3 | 9.9 | 13.5 |
| 16 | old | −9.9 | −13.7 | −11.6 | −7.9 | −4.2 | −0.6 | 3.0 | 6.5 |
| 16 | M1 | −24.5 | −21.8 | −11.6 | −7.9 | −4.2 | −0.6 | 3.0 | 6.5 |
| 20 | old | −12.5 | −11.1 | −16.7 | −13.6 | −9.8 | −6.2 | −2.6 | 0.9 |
| 20 | M1 | −21.1 | −21.1 | −16.7 | −13.5 | −9.8 | −6.2 | −2.6 | 0.9 |
| 25 | old | −15.3 | −13.2 | −14.9 | −17.3 | −16.9 | −13.5 | −9.8 | −6.3 |
| 25 | M1 | −20.8 | −16.6 | −14.9 | −14.5 | −13.6 | −11.9 | −9.5 | −6.3 |
| 30 | old | −17.8 | −15.9 | −12.4 | −13.2 | −16.2 | −17.8 | −16.4 | −12.8 |
| 30 | M1 | −23.1 | −19.0 | −12.4 | −10.7 | −9.9 | −9.5 | −9.1 | −8.4 |
| 35 | old | −20.3 | −18.6 | −15.3 | −14.1 | −12.8 | −14.4 | −17.1 | −18.0 |
| 35 | M1 | −25.2 | −21.5 | −15.3 | −13.1 | −10.9 | −8.7 | −6.5 | −5.2 |

**Where more up (or less down) elevator gave less nose-up moment, old law, 4.8° steps.** The same cells at 12 and 22 m/s, without wash and at the full-throttle operating point (9,400–10,600 rpm):
- up side, identical in all four conditions: α 25° 0→−4.8; α 30° 0→−14.4; α 35° −9.6→−23.9;
- down side (down-elevator authority lost, tail stalled positive): α 10° +23.9→+14.4 (+23.9→+19.1 with wash); α 16° +23.9→+9.6 (to +14.4 at 12 m/s with wash); α 20° +14.4→0 (+23.9→+4.8 at 12 m/s with wash).

With M1 one cell remains in all four conditions: α 20°, +23.9→+19.1, by 0.03–0.10 N·m. Wash moved only down-side cells.

**Scan.** BG-05d's isolated tail normal-force scan, run by `research/fixed-wing-unification/tail_camber_scan.gd` with this tail's free slope 3.266/rad, τ 0.613, 12–24° blend and CD90 1.2. The tool reproduces the Gasser table exactly (−1.722, −0.258, +0.107, +0.472; peak 0.419, 0.533, 0.648).

| Fraction | Min dCN/dδ at δ 0 (/rad) | Min over the up throw | CN peak gain at 23.9° |
| ---: | ---: | ---: | ---: |
| 0 | −1.798 | −1.798 | −0.009 |
| 0.4 | −0.300 | −0.300 | 0.343 |
| **0.5** | **+0.074** | **+0.074** | **0.433** |
| 0.6 | +0.448 | +0.448 | 0.524 |

0.5 is the first tenth with positive authority, as on the Gasser, by a thinner margin (+0.074 against +0.107). Its 0.43 peak gain is slightly above the 0.35–0.4 quoted there for other NACA hinge arrangements.

## Variants (lateral row, 22 m/s, α 3.62°, every variant loads)

| Variant | CYβ o/l | Clβ o/l (ratio) | Cnβ o/l (ratio) | p̂ ratio |
| --- | --- | --- | --- | --- |
| Baseline | −0.515/−0.500 (0.97) | −0.0258/−0.0261 (1.01) | 0.1633/0.1637 (1.00) | 1.31 |
| M1 | same | same | same | 1.31 |
| M2, both (not landed) | same | −0.0258/−0.0266 (1.03) | 0.1633/0.1663 (1.02) | 1.31 |

The landed file is M1: the lateral row is the baseline's.

Trim is identical in every variant (α 3.6223°, elevator −1.9707°).

## Moments about the CG against sideslip (M2, evidence for FWU-41)

Production `Aero.loads`, 22 m/s, trim α and elevator, zero rates; N·m. Below 10° the blend is all oracle, so nothing moves.

| β (°) | 5 | 10 | 15 | 20 | 25 | 30 | 35 | 40 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| N, baseline | 3.30 | 6.61 | 8.93 | 6.85 | 5.78 | 6.86 | 7.88 | 8.83 |
| N, M2 | 3.30 | 6.77 | 9.60 | 8.00 | 7.54 | 9.30 | 11.09 | 12.86 |
| L, baseline | −0.52 | −1.04 | −1.34 | −0.91 | −0.75 | −0.85 | −0.94 | −1.02 |
| L, M2 | −0.52 | −1.07 | −1.48 | −1.16 | −1.13 | −1.38 | −1.63 | −1.88 |

The baseline's yaw moment falls by a third from 15° to 25° as the fin stalls; M2 makes that dip a third smaller. Roll keeps its stabilising sign and grows with the 45 mm height above the ARP.

## Flight card (v5, reference backend, frozen app, `--data`; 11 tests)

`trim_sweep`, `stall_power_off`, `stall_held`, `aero_sweep`, `hands_off`, `roll_rate`, `rudder_step`, `knife_edge`, `spin`, `snap_roll`, `loop`; 11/11 valid in every arm. Changes beyond the default tolerance: M1 29 (only `snap_roll`, `spin`, `stall_held`), M2 71, both 78. Trim, loop height, roll rate, hands-off and the power-off stall did not move.

- **Knife-edge (M2; the reason it was not adopted).** Full rudder and power: sink 12.8 → 18.2 m/s right and 11.2 → 16.3 m/s left; sideslip 20.9° → 20.0°; pitch attitude +2.7° → −4.7° and +4.5° → −2.6°; the rudder stays saturated. Half power: 19.5 → 23.9 and 18.9 → 23.0 m/s.
- **Spin (both).** Still a spiral in both directions. Right: 0.90 → 0.92 turns in 6 s, peak α 29.3° → 29.7°; left: 1.06 → 1.05 turns, α 29.5° → 30.8°. M1 alone: α 30.3° and 31.8°, turns 0.89 and 1.03. Recovery stays 0.03 turns.
- **Snap (both).** Peak α +0.9–1.0°; mean roll rate 199.7 → 189.1 °/s right and 207.1 → 185.4 °/s left; stop error −2.5° → −3.5° and +0.6° → −2.2°.
- **Rudder step (M2).** Peak sideslip 30.1° → 28.4° and 29.3° → 27.7°; peak roll rate +18 % right, +11 % left; bank after 2.75 s unchanged within 0.6°.
- **Held stall.** Outcomes unchanged (wing drop hands-off, mush wings level); recovery 3.40 → 3.24 s.
- **Landed tree (M1 only):** the same 11 tests on a frozen copy of the landed app, no `--data`: 0 changes from the M1-only arm at zero tolerance; knife-edge sink is back at the baseline's 12.79/11.21 m/s (full power) and 19.51/18.93 m/s (half).

## Prediction against measurement

**Hits:** fraction 0.5; up-elevator reversals at α 25–35° only, all removed; attached elevator power and trim unchanged; Cnβ 1.02 and Clβ 1.03; +2.45 N·m yaw and −0.52 N·m roll at β 30°; nothing at zero sideslip; knife-edge needs the same saturated rudder for about 1° less sideslip and sinks more; spin α rises.

**Misses:**
- **Down-elevator reversals** at α 10–20° were not predicted; M1 removes them too, because the law is symmetric.
- **Full throw at low α changes.** At α 4° full down gives −19.9 instead of −16.0 N·m, and full up at full throttle 23.4 instead of 21.2 N·m (+10 %). τ·23.9° = 14.7° passes the 12° blend onset on its own, so the tail stalled at full throw even in level flight. The card manoeuvres at moderate α did not move.
- **Wash** removed no up-side reversal; at full throttle the moments moved by under 1 N·m at α ≥ 25°.
- **Knife-edge sink is 2–3 times the predicted size** (+5.4 m/s). The crossflow lift now acts 0.2 m aft of the CG, so in knife-edge it yaws the nose down, by 7°; thrust then points below the horizon. The slender-body part, which acts on the forebody and would oppose this (EX-14 open finding 3), still sits at the ARP until FWU-41. Owners hold altitude at full rudder and power, so this step moved the knife-edge further from them; M2 was removed for that reason.
- **The spin did not become a spin**, and α rose by only 0.4–2.3°, against the Extra 260's 34°. The snap became slower, not more abrupt: the extra nose-up authority holds more α, and the roll rate falls 5–10 %.

## Checks run

- **Baseline, frozen app (`0ccded945`), one at a time:** `test_extra_handling` 13, `test_extra_runway` 18, `test_extra_installation` 17, `test_extra_roll_coupling` 17, `test_wing_separated_offset` 774, `test_body_side_force` 46, `test_body_crossflow_position` 26, `test_ground_effect` 58, `test_downwash_lag` 26, `test_regime_consistency` 143, `test_lateral_regime_consistency` 156, `test_glow_installation` 362, `test_tail_rate_moments`, all 0 failed. `test_extra_post_stall` failed 1 of 7 there only because the frozen copy cannot reach `research/` for its fit file; on the live tree it passed 7/7.
- **Landed tree (M1 only), live app, 0 failures:** `test_extra_handling` 13, `test_extra_runway` 18, `test_extra_installation` 17, `test_extra_post_stall` 7, `test_extra_roll_coupling` 17, `test_wing_separated_offset` 774, `test_body_side_force` 53, `test_body_crossflow_position` 26, `test_ground_effect` 58, `test_downwash_lag` 26, `test_regime_consistency` 143 (the Extra's Cmδe −1.043 against −1.038, unchanged), `test_lateral_regime_consistency` 153 (other helpers changed the count; the Extra's row is the baseline's), `test_glow_installation` 362, `test_tail_rate_moments`, `test_trace_metadata` 654, `test_aircraft_modules` 95, `test_economy_catalog` 180, `test_cost_profiles` 83, `test_native_macos_domain_world` 9, `test_aircraft_data` 88. With M1+M2 landed, `test_native_macos_start_guard` exited 0 but SKIPPED (stale library) and `test_wing_body_roll` passed 16.
- **Tests adapted for M1, none loosened:** `test_trace_metadata` (the Extra declares `split-camber-v1`) and `test_downwash_lag` (the gradient-free candidate also drops the camber fraction, which the loader refuses first). The M2 isolations in `test_body_side_force` and `test_extra_roll_coupling` were undone with M2. With M2, the point moved local Clβ at 25 m/s by −0.0002, −0.0013, −0.0019 and −0.0031 at α 0, 8, 12 and 20°, which broke EX-14j's 80 % gap check at 8° and 12°.
- **`research/native-kernel/test_macos_fleet_domain.gd`:** 5, then 201 failures, all MoonRunner rows from that helper's work in progress; no Extra row fails.
- **Fixed-brake gate,** run as `app/test.sh` does, on a frozen copy of the landed M1 app: `Fixed brake candidate: 258 checks, 0 failed` and `Fixed-brake: all 16 beta1 original goldens and beta2 same-host candidate values and digests match`. The M1+M2 file had passed the same way; both captures declare `split-camber-v1` for the Extra. A first run on the live app compared equal but stopped at `candidate inputs changed during the comparison`, because other helpers edited `app/` meanwhile. `test_fixed_brake_legacy.py`: 32 tests OK.
- **Python:** `derive_physics.py --check`, `ex05/test_physics_invariants.py`; the three descendant `--check` runs; `test_modules`, `test_physical_identity_sources`, `test_migrate`, `build_schema.py --check`, `test_schema_v2.py` (187 cases) and `research/aircraft-data/schema/test_contract.py` (5 tests; its v1 view now also drops the camber fraction, `cases.py`); `build_descriptors.py --check`; the three crash-economics `--check` runs; `fleet_ledger.py --check` (clean) and `test_fleet_ledger.py`. `tools/ci/check-sources.sh` passes every line before its last, which fails on the MoonRunner files another helper is regenerating.

## Identities

- **Renewed, twice (M1+M2, then M1):** the Workshop descriptor, written alone; `aircraft-costing.json` and the research `cost-profiles.json` by hand, then `build_catalog.py`, `build_runtime.py` and `build_profiles.py` (only the Extra's and whole-file hashes moved); the `native_macos_domain.gd` pin; `fleet_profile.json` by hand (`CAM` added; the ledger has no code for the position; `--write-profile` would reset curated reasons); `tools/godot/fixed_brake_legacy.py`, see below.
- **Fixed-brake gate.** `EXTRA_CURRENT` is the new hash, `EXTRA_FWU_PRIOR` the old one; the exact `EXTRA_FWU_EDITS` camber block recovers it, and the EX-14i/j additions then recover `EXTRA_PRIOR`. The historical owner does not know `elevator_camber_fraction`: the contract overlay adds it to the horizontal rule, and the decoder overlay adds the candidate's decoder and its derived gain. The historical tail law never reads them. The captured launch is the 22 m/s trim (α 3.6°, elevator −2.0°), where both tail angles stay a few degrees from zero, far below the 12° onset, so the two laws are the same arithmetic; the equal digests confirm it.
- **Open:** native library and receipts (`app/native/kernel/package.json` and `build-receipt.json` pin `0f182494…`; `research/native-kernel/build.py` lists the file in `REFERENCE_SOURCES`), so the installed library is stale for the whole fleet. `research/native-kernel/fleet.gd` and `fleet_campaign.py` name no Extra row; the Extra flies there through the catalog loop and the glow, gear and legacy-ground oracles. Exact `.orfl` replay, tick cost and the conformance baseline. The descendants' own FWU-33 round. The Extra's crossflow position, with FWU-41.
- **Deliberately unchanged:** trailer shot plans r5–r7 and dated records under `docs/research`.

## Limits

The fraction rests on a scan of an estimated tail polar; the unadopted position on uniform loading over a side profile that omits canopy, gear and wheel pants. There is no flight identification and no physical validation.
