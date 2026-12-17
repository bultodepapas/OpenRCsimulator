# FWU-37/25 and FWU-34 on the finite-glow 61FX Stik witness; FWU-39 qualified, not adopted (2026-12-17)

The witness step of the [fleet plan](../../plans/fixed-wing-physics-unification.md) (decision D2): the fleet baseline lands on the hidden `stik-glow-61fx-2t` before the reference Ugly Stik. Four mechanisms were qualified alone on scratch copies. Three landed as one byte change of `stik_glow_61fx_2t.json`: W2 body side force, W3 propeller terms and W4 tail wake without swirl. W1, the FWU-39 re-reference, was qualified and not adopted. The basic Stik, the other four glow files, both electric Stiks and the goldens keep their bytes. Method as the [Turbo Lumber](FWU-25-31-32-39-turbo-lumber.md) and [jet](FWU-jet-first-landing.md) records.

## Identity

- Generator `research/glow-engines/build_installations.py` calls the new `research/glow-engines/stik_witness.py` for the 61FX only: `SHIPPED = ('W2', 'W3', 'W4')`, `SHIPPED_SWIRL = 0`. W1 stays in the helper as an unshipped variant. `--check` clean; CRLF kept.
- `stik_glow_61fx_2t.json` `a214c7d1…a05350` → `d129cb4d…18ac46f`. Two intermediate landings were renewed and replaced the same day: `97e6732f…` (all four mechanisms, swirl 0.6) and `7f930467…` (all four, swirl 0).
- Unchanged bytes: `jensen_ugly_stik_60.json` `5635e7f7…`, both 55AX and both FS64V files, `stik_electric_6s` and its pack, the synthetic electric files and the five `app/data/glow/*` installations.
- No test asserts that a glow variant's aero equals the basic Stik's; only the electric Stik's lineage guard in `test_regime_consistency.gd` does.
- **Loader.** The numbers in "Promotion qualification", the 61FX card pair and the checks were measured after FWU-38 step 2 (fitted antisymmetric slope in `aircraft_data.gd`), with baseline and candidate on the same frozen app. The W1 tables, the variant table, the sideslip table and the wake table were measured before it.

## Prediction (the lead's, written before the runs)

- **W1:** oracle Clβ about the CG −0.077 → −0.055.
- **W2:** CYβ ratio 0.93–1.00, Clβ 0.97–1.03 and Cnβ 1.00–1.10; far less knife-edge sink.
- **W3:** nose-up and left yaw under power; static margin −1 % c.
- **W4:**
  - force on the tail at rest;
  - several times the elevator and rudder authority at 5–10 m/s;
  - a left swing on the takeoff roll, gone with swirl 0;
  - earlier tail lift.
- **Runway:** W2 removes the crosswind start refusal.

## W1 FWU-39: qualified, not adopted

The donor (OpenFlightSim UltraStick25e @ b020511) gives its moments about its CG: its aero reference lies 4.5 mm from it. Re-referred to the 61FX's ARP, 69.6 mm above and 14.6 mm ahead of the full-tank inventory CG, the set would be:

| Coefficient | Before | After |
| --- | --- | --- |
| Clb | −0.0545 | −0.032171 |
| Clp | −0.4496 | −0.447887 |
| Clr | 0.1086 | 0.101749 |
| Cnp | 0.118 | 0.118360 |
| `wing_body_cl_beta` | −0.053680 | −0.031351 |

The runtime would then return the donor's values about the CG: Clb −0.0788 → −0.0565, which includes the oracle's body-axis drag term −0.0020. Rudder roll would fall by 39 %. The spiral would turn divergent: on the 61FX card it doubled in 7.9 s at 1.3 Vs, and the hands-off bank at 30 s went from 9° to 31°. That breaks the D10-R2 flight-referenced criterion, which requires the spiral to be stable or to double in at least 20 s. W1 stays open with the D10 lateral work, together with the Stik's Cnβ split: the FWU-41 design study gives the fuselage only ΔCnr −0.0024 of the −0.022 W1 would need, and W1 with the flight-identified Cnβ 0.046 is stable everywhere.

## Landed keys

- **`body_cy_beta` −0.2388327 /rad:** CYb −0.4889 minus the fin −0.2500673. It is 6.8 times the slender-body estimate; a consistency residual, not measured.
- **`body_crossflow_area` 0.074035 m²:** 0.65 × 1.4 × 0.081357 m² of side area, from the nine stations, firewall to tail post.
- **`body_crossflow_position` [0.284982, 0, −0.006157] m:** 186 mm aft of and 6.6 mm below the CG.
- **`normal_force`, `pfactor_moment`:** EX-14c McCormick tables on the 61FX surrogate (solidity 0.0706). C_N is 0.00258/0.00609 and C_M 0.00410/0.00407 at J 0.3/0.5.
- **`slipstream`:**
  - Constants: hub [−0.293276, 0, 0]; wash [0.8, 1.8]; swirl 0; drift 0.543; sidewash 1.0.
  - Fin piece: span 0.2098, chords [0.2596, 0.1940], area 0.0484.
  - Two stabilizer halves: span 0.2794, chords [0.1954, 0.1360], area 0.0478 each.
  - The pieces come from the E0b2 footprints. Their linear chords keep each footprint's area and spanwise centroid; the immersed fraction is within 4–5 % of the exact outline.
- **Why swirl 0:** with the fleet's 0.6, `test_glow_dive_support.gd` fails. Its scripted full-throttle dive holds pitch and roll with the rudder free; it yaws off and ends at −59° instead of −79°. Swirl 0.6 also swung the takeoff 19–20° left in 3 s.

## 61FX variants (probe at the 20 m/s trim, before FWU-38 step 2)

| Variant | CYβ o/l (ratio) | Clβ o/l (ratio) | Cnβ o/l (ratio) | p̂ ratio | Trim δe |
| --- | --- | --- | --- | --- | --- |
| Baseline | −0.533/−0.251 (0.47) | −0.0788/−0.0659 (0.84) | 0.0691/0.0724 (1.05) | 0.94 | −2.1469° |
| W2 | −0.533/−0.495 (0.93) | −0.0788/−0.0768 (0.97) | 0.0691/0.0708 (1.02) | 0.94 | −2.1469° |
| W3 | 0.47 | 0.84 | 1.05 | 0.94 | −2.1106° |
| W4, swirl 0 | 0.47 | 0.84 | 1.05 | 0.94 | −2.2840° |

On the current tree the landed file reads 0.93 / 0.97 / 1.02 / 0.93, so the 61FX needs no exception in `test_lateral_regime_consistency.gd`.

Production Cl/Cn about the CG with W2, against the baseline, at 20 m/s:
- β 15°: −0.0164/0.0173 → −0.0191/0.0181.
- β 40°: −0.0041/0.0415 → −0.0092/0.0484.
- CY at 90° goes from −0.126 to −0.286.

Wake at 12,550 rpm (held) and α 0, without and with the wake:
- dMy/dδe: 0 → −7.15 at rest, −1.83 → −18.45 at 5 m/s, −7.32 → −30.74 at 10 m/s.
- dMz/dδr: 0 → −4.04, −0.75 → −9.90, −2.98 → −15.61.
- W3 alone, at 15 m/s and α 8°: ΔMy +0.041 N·m, Mz −0.070 N·m, a static-margin loss of 0.33 % c.

## Crosswind runway start (reference backend, reset probe built as in `fleet.gd`)

The baseline, W2 and the landed set all refuse in `crosswind` and `spatial-crosswind-v1`, with the soft hull on and off. `calm` and `steady` start. The refusal is in the idle stage of the start solver. Its residual grows with W2: side force 0.29 → 0.66 m/s², yaw −1.41 → −1.86 rad/s². It is a start-solver defect, filed with its owner, not an aerodynamic gap.

## 61FX card (v5, 9 tests, reference backend, same frozen app with `--data`; 9/9 valid both)

114 values moved from the baseline bytes to the landed bytes:
- **Hands-off:** bank at 30 s 9.0° → 17.4°.
- **Spiral:** at 1.3 Vs it changes from halving in 75.8 s to doubling in 21.1 s; at the start speed the halving time grows from 18.7 to 42.9 s.
- **Dutch roll:** frequency +14–18 %.
- **Knife-edge:** sink at 50 % power falls from 16.3 to 0.5 m/s.
- **Rudder step:** bank after 2.75 s goes from 157° to 216° (the card reports the wrapped value −144°).
- **Takeoff:** ground roll 18.0 → 15.1 m, liftoff 18.05 → 16.47 m/s.
- **Roll rate:** within ±3.5 %.

## Promotion qualification: W2 + W3 + W4 (swirl 0) on a scratch basic Stik

The candidate is built from the shipped basic Stik bytes in scratch; the tree file is untouched.
- **Shaft:** `thrust_angles` [0, 0]. Its control file changes nothing.
- **W2 and W4:** as on the 61FX.
- **W3:** the EX-14c tables with Ct(J) from the basic Stik's own `ct_table` and the APC 12×6 section (C_N 0.0030/0.0082 at J 0.3/0.5).

Criteria are computed as `test_rudder_authority.gd` and `test_modes.gd` compute them. The small-bank spiral is a 0.3 s aileron pulse of 0.04 at 1 s, then 40 s hands off at 15 m/s.

| Quantity (criterion) | Baseline | W2 | W3 | W4 | All |
| --- | --- | --- | --- | --- | --- |
| Dutch roll ω·b/2V at the 25e CL, ratio (0.8–1.2) | 1.037 ✓ | 1.037 ✓ | 1.006 ✓ | **1.229 ✗** | 1.181 ✓ |
| Dutch roll ζ (0.264–0.396) | 0.323 ✓ | 0.323 ✓ | 0.334 ✓ | 0.303 ✓ | 0.315 ✓ |
| Spiral τ at the 25e CL (stable or doubling ≥ 20 s) | +21.1 s ✓ | +21.1 s ✓ | +16.6 s ✓ | +119 s ✓ | +46.0 s ✓ |
| Spiral λ at 10/15/25 m/s (1/s) | +.270/−.039/−.047 | +.231/−.039/−.047 | +.254/−.054/−.057 | +.339/+.013/−.018 | +.286/−.003/−.028 |
| Dutch roll at 15 m/s (Hz, ζ) | 0.559, 0.324 | 0.559, 0.324 | 0.543, 0.334 | 0.669, 0.306 | 0.644, 0.317 |
| Small-bank bank at 5/20/40 s (+ / − pulse) | 1.07/0.85/0.60, −0.46 at 40 s | same | 1.00/0.71/0.42 | 1.45/2.28/4.32, −2.77 | 1.35/1.76/2.51, −1.73 |
| Doublet decay right/left (≤ 10 %) | 6.4/6.5 % ✓ | 5.5/5.3 % ✓ | 5.6/5.1 % ✓ | 8.0/8.2 % ✓ | 6.5/6.4 % ✓ |

**Mode, not trim drift.**
- With no pulse, the bank stays 0.00° for 40 s in every variant. The trim solves all six accelerations, so propeller torque and P-factor are trimmed out. The growth after the pulse is therefore the spiral mode.
- With `slipstream`, `normal_force` and `pfactor_moment` erased in memory, every root returns to the baseline's. Only W2 still changes the 10 m/s root.
- The mode is therefore propeller-dependent:
  - W4 (fin and tail in the wake at trim thrust) raises the Dutch-roll frequency 18–20 % and destabilizes the spiral (+0.052 1/s at 15 m/s).
  - W3 stabilizes it (−0.015 1/s).
- The full set is near-neutral at 15 m/s: the + pulse grows to 2.5° in 40 s and the − pulse to 1.7°.

**Pinned Stik bands that would move (each test on the candidate; baseline failures in brackets):**
- **`test_modes`: 16 of 42 fail** [2 on the baseline: 10 m/s roll τ 0.0832 against 0.0726 and spiral λ 0.2699 against 0.2574, both from FWU-38 step 2].
  - All are ±3 % recorded bands. Examples: Dutch roll 15 m/s 0.559 → 0.644 Hz; short period 15 m/s 1.332 → 1.421 Hz; phugoid 25 m/s ζ 0.764 → 0.624; spiral 15 m/s −0.0388 → −0.0031.
  - The physics checks in the test (damped modes, short-period ζ window, lag root) still pass. Re-record.
- **`test_lateral_regime_consistency`:** the Stik's CYb and Clb exceptions go stale (ratios 0.93 and 0.97). Remove them.
- **`test_regime_consistency`: 3 fail.**
  - The electric Stik lineage guard (2): its aero must follow the donor under rule 4.
  - The electric Stik's Cmδe (−0.998 against −0.841), because its 30 % band applies only while the lineage holds.
  - Promotion must carry the electric Stik along or update the guard.
- **`test_takeoff_roll`: 1 fails,** the recorded "wash is OFF" statement. The physics checks pass: liftoff 34.5 → 27.9 m and 24.05 → 22.27 m/s; lateral drift −0.18 → −1.01 m.
- **`test_runway_start`: 2 fail,** the exact force balances. Σ horizontal: thrust 2.602 N against ground 2.595 N. Vertical support: 28.333 N against 28.327 N. The test's identity omits the idle wake's own loads, so the identity must add them. These are physics identities, not recorded values.
- **`test_body_side_force` and `test_propeller_wake`: 1 each,** the Stik opt-out statements. Re-record.
- **Pass on the candidate:** `test_handling` 9, `test_rudder_authority` 34 (both doublet screens included) and `test_damping_regimes` 20.

**Basic-Stik card (9 tests, same app):**
- 113 values moved.
- Hands-off bank at 30 s 3.9° → 16.4°.
- Spiral at 1.3 Vs: halving in 30.1 s → doubling in 25.3 s.
- Knife-edge sink: 10.4 → 0.3 m/s at full power and 25.5 → 13.6 m/s at half.
- Takeoff roll 17.0 → 14.2 m.
- Rudder-step bank +30–34 %.
- Roll rate −2 to −4 % (+2.5 % at 0.8 Vmax).
- Baseline roll rates on this loader, right/left: 186.4/175.9 °/s at 1.3 Vs (12.6 m/s), 186.3/175.6 at 15 m/s and 224.9/221.6 at 26.2 m/s. The lateral test's steady roll helix p̂ is 0.127 oracle against 0.117 local, with local Clp −0.422.

**Verdict.**
- The set meets every D10-R2 flight-referenced criterion on the basic Stik: Dutch-roll frequency and damping, spiral at the 25e CL, and doublet decay both ways.
- The Dutch-roll frequency margin is thin (1.181 against 1.2), and W4 alone fails it (1.229).
- The small-bank spiral at 15 m/s turns from convergent to slowly divergent. The criterion's speed is 18.8 m/s, where it holds, so this is a degradation inside the bands, not a failure.
- **Smallest principled change (analysis only):**
  - D10-R2's fin efficiency is DATCOM's power-off η_v(1 + dσ/dβ). It was checked against the 25e Dutch roll, which was identified in powered cruise.
  - W4 adds the full wake increment on top at trim thrust, worth about +40 % effective Cnβ at the 25e CL ((1.229/1.037)²). That is likely double counting, or an overestimate from the forward wash factor 1.8 and an unblocked circular wake on a fin behind a high wing.
  - Before tuning anything, compare the model's fin dynamic-pressure ratio at the 25e trim thrust with power-on η_v data for tractor singles at that thrust coefficient.
- Nothing was promoted.

## Checks run (landed 61FX, current tree)

- **Godot, checked runner, 0 failures:** `test_lateral_regime_consistency` 153, `test_propeller_wake` 22, `test_glow_dive_support` 10, `test_body_side_force` 53.
- **Earlier session, before the W1 removal, 0 failures:** `test_regime_consistency` 143; the glow tests `installation` 362, `connected_trial` 159, `operating_reuse` 114, `equilibrium` 196, `session` 152, `hub_inflow` 168; `test_takeoff_roll` 8; `test_runway_start` 18; `test_flight_log` 4,417; `test_native_macos_domain_world` 9; `test_economy_catalog` 180; `test_cost_profiles` 83; `test_aircraft_modules` 95; `test_slipstream_scalar` 50,001; `test_propulsion_scalar` 45,933. Two failures there were not this work: `test_spatial_powered_stage`, the same 2 Big Gasser rows before and after; and `test_glow_audio_state`, which skips while the native library is stale.
- **Python:** `build_installations.py --check`; glow unit tests (16); `build_descriptors.py --check`; the three crash-economics generators `--check`; `fleet_ledger.py --check` (clean; the presence set did not change with W1); the aircraft-standardization and schema contract tests.

## Identities

- **Renewed for `d129cb4d…`:**
  - the `native_macos_domain.gd` 61FX pin;
  - the 61FX Workshop descriptor;
  - the research `cost-profiles.json` hash and the regenerated economy outputs, where only this hash and whole-file hashes moved;
  - in `fleet_profile.json`, the 61FX now lists BCY, NF, PF, SS and XF as present.
- **Guards:** `test_lateral_regime_consistency.gd` no longer lists the 61FX; `test_propeller_wake.gd` checks the witness wake and the other Stiks' opt-out; `test_body_side_force.gd` puts the 61FX in the reverse-flow loop.
- **Open (native step):**
  - The library receipt (`app/native/kernel/*` still pins the old bytes).
  - In `research/native-kernel/fleet.gd`: the 61FX `GLOW_REVERSE_CASES` row (tick 873) needs a new proof. The 61FX stays in `STIK_RUNWAY_REFUSAL_AIRCRAFT`, and its pins need renewal.
  - The 61FX rows in `fleet_campaign.py`.
  - Exact `.orfl` replay and tick cost.

## Limits

Every new value rests on estimates or borrowed data; nothing is measured or flight-identified. The crossflow centroid assumes uniform loading. η 0.65 is for L/h 6.7, not 11. The wake constants have no Stik measurement. This is not physical validation or pilot acceptance.

## What promoting this to the basic Stik would change

- **Goldens:** all four re-record (`roll_15`, `pull_throttle`, `rudder_doublet`, `glide_15`).
- **Tests:** the bands listed above. The `test_runway_start` identity needs the wake loads, and the electric Stik must follow the donor.
- **Identities:** the Workshop, economy, macOS-domain, fleet-ledger and native pins and rows.
- **Lead's decisions (2026-12-17), recorded verbatim in substance:**
  - **Promoted:** W2, W3, W4 with swirl 0. All D10-R2 flight-referenced criteria hold on the basic Stik (Dutch roll ratio 1.181 in 0.8–1.2, ζ 0.315, spiral stable at the 25e CL, decay 6.5 %). The [promotion record](FWU-stik-family-promotion.md) reports the landing; it stopped before the goldens (see there).
  - **Open, owned by the D10 lateral work**, not by FWU-41. The [FWU-41 design study](FWU-41-slender-body-design.md) shows the fuselage supplies ΔCnr −0.0024 against the −0.022 W1 needs; W1 with the flight-identified Cnβ 0.046 is stable everywhere.
    1. W1, the lateral re-reference, together with the Stik's Cnβ split.
    2. The fin in the propeller wake at trim thrust raises the Dutch-roll frequency 18–20 %. D10-R2's fin efficiency was a power-off value checked against a powered Dutch roll, so one of the two now counts the slipstream twice. The margin to the 1.2 limit is 0.019 and must be re-derived from power-on fin dynamic-pressure data before anyone touches the wash constants.
    3. The oracle's borrowed CYβ −0.489 (the 25e identified −0.35; a DATCOM estimate gives −0.26) now also sets the local side force through the W2 closure. Knife-edge needs a pilot's acceptance.
    4. Swirl 0.6 against 0 (takeoff swing, dive test): pilot acceptance.
