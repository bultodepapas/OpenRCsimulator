# FWU-25 body crossflow position (2026-12-16)

Step FWU-25 of the [fleet plan](../../plans/fixed-wing-physics-unification.md), kind A (admission). The [P-51 adoption](FWU-30-37-p51.md) showed why it is needed. The P-51's body side force acts at the aerodynamic reference point (ARP), 58 mm ahead of and 97 mm below the CG. Its side-area centroid is 0.32 m aft of and 0.06 m above the CG.

## The key

`aero.surfaces.body_crossflow_position` is an optional LE-frame `[x_aft, y_right, z_up]` length quantity. It needs a positive `body_crossflow_area`, and y must be 0 within 1e-9 m, because the body is on the centreline. The range is ±5 m. Only v2 files may author it. No aircraft authors it yet.

With the key present, `Aero._local_loads` splits the body side force:
- The attached slope `½ρ·S·CYβ_B·max(u,0)·v` stays at the ARP, because the oracle's `CYb` puts it there. The loader identities for `CYb`, `Clb` and `Cnb` do not change.
- The crossflow term `−½ρ·A·√(v²+w²)·v` acts at the authored point. Its arms are measured from the live CG, as the ARP arms are: `(−(x−x_cg), −(z−z_cg))` in body axes.
- With the key absent, the code takes the unchanged single-force branch.

The native kernel (`nk_aero.hpp`, `nk_kernel.cpp`) mirrors both branches in the same operation order. It refuses a position that has no positive area. The schema adds the field (with `dependentRequired` on the area), and the contract allows it in both surface branches. The Workshop virtual scale multiplies the position by s.

## Sign convention (verified)

Body axes point forward, right and down. Positive β is wind from the right (v > 0). For β > 0 the crossflow force is negative, pointing to the left.
- A point aft of the CG gives a positive yawing moment: the nose turns into the wind. This is stabilising.
- A point above the CG gives a negative rolling moment: the right wing rises, away from the sideslip, like dihedral.
- The test checks these signs at 84 states (3 speeds × 4 α × 7 β, with body rates).

## Known answers (`app/tests/test_body_crossflow_position.gd`, P-51 in memory, 25/25 checks)

- **Key at the ARP:** every load is within 2.3e-16 of the absent key, relative to the largest load. The split adds only rounding.
- **Key 0.32 m aft of and 0.06 m above the CG:**
fx, fz and the pitching moment are bit-identical; the side force agrees to 1e-12; the change in roll and yaw equals the crossflow force × the arm difference to 1.1e-16 relative.
- **Zero sideslip:** the loads are equal at 12 states, including pitch rate.
- **Small-angle derivatives** (±0.25° central difference): CYβ is unchanged. Cnβ and Clβ are not always unchanged; see below.
- **Worked number:** β 30°, 25 m/s, α 0. The crossflow force is −61.21 N.

  | Crossflow acting at | Roll about CG (N·m) | Yaw about CG (N·m) |
  | --- | --- | --- |
  | ARP | +5.96 | −3.56 |
  | Authored point | −3.67 | +19.59 |

  At the ARP, the force rolls the airplane into the sideslip and is directionally destabilising. With the authored point, the local-law totals change from roll +0.42 to −9.21 N·m and from yaw 36.89 to 60.04 N·m.
- **Loader:** it refuses the key when the area is absent or zero, when the point is off-centre, out of range or has two numbers, when the unit is wrong and when the source is missing.

**Correction to the plan's premise.** The crossflow slope at β = 0 is zero only when w = 0 (α = 0). At incidence, `√(v²+w²)·v ≈ |w|·v`, so the term has a slope of `−½ρ·A·|w|·V` per radian. Today's local CYβ already contains this slope, and the key moves its moment.
- At α = 0, ΔCnβ and ΔClβ are an O(h) truncation: 2.7e-4 and −1.1e-4, which halve exactly when h halves.
- At α = 6°, ΔCnβ = +0.00653 and ΔClβ = −0.00272. Both equal the analytic slope × arm difference within 2 %.
- The loader identities still hold, because they never include crossflow. But once a position is adopted, the local-law Cnβ and Clβ ratios in `test_lateral_regime_consistency.gd` will move at trim α.

## Absent-path identity

A scratch harness loaded HEAD's `aero.gd` alongside the edited one. It compared `Aero.loads` (free air and in ground effect) and `Aero._local_loads` across all 12 stock files with a crossflow area: 4 speeds × 6 α × 7 β, with rates, wind and controls. Result: 6,048 comparisons, 0 byte differences.
## Native status

The local Linux library was rebuilt from this source. The component oracle (`run.py`, `oracle.gd`) gained a key-present variant: the twist/body-side variant plus a crossflow point 0.32 m aft of and 0.06 m above the CG, over 1,500 states. It also gained a refusal for a position without an area. All 15 catalog aircraft ran with the key absent. Result: pass, 636,048 of 636,048 comparisons identical; the refusal reports its exact reason.

The complete documented sequence then ran on this VM between 22:13 and 22:27 UTC: `build.py --jobs 4` (75 s) and the `--mutant` build; all 20 `VERIFICATIONS` gates in sequence; then `build.py --install-app`. The new `electric_propeller_terms` gate passed with 93,215 of 93,215 comparisons identical, and the 18 other gates passed with every comparison identical. The mutant stage control failed as required: 112,466 of 140,771 comparisons identical.

The installed library has binary `1cd060f1…84f738dd`, sources `232cbbd5…cb2bc64`, ABI 2 and `openrc-native-kernel-stage-v2`. It was built on top of `bbf27e171` with uncommitted changes. Afterwards, `test_native_macos_start_guard.gd` (13,715 checks) and `test_native_stage.gd` (104 checks, `NK3_NATIVE_STAGE_NATIVE verdict=pass`) passed. This is Linux x86-64 only. Windows and macOS libraries need their own oracle passes.

## Limits

- No aircraft authors the key. Each generator must derive the position from its side-area centroid in one renewal (plan row FWU-25), and then check the lateral bands again.
- The crossflow area is still not scaled by s² in the Workshop virtual scale. This gap predates this step.
- This is implementation evidence, not physical validation of any position or area.
