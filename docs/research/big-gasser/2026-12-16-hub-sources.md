# Big Gasser 123 · Propeller loads in oblique flow

16 December 2026 · BG-03 / BG-05c / BG-09 · [Plan](../../plans/big-gasser.md) · [Powered-wing baseline](2026-12-16-powered-3d.md) · [Maneuver evidence](2026-12-16-powered-3d-sources.md)

**Use airspeed at the hub.** A pitching or yawing aircraft can sweep its propeller sideways through still air while its center of gravity remains stationary. The resulting in-plane force can damp the motion. A vertical attitude by itself tells us neither the incidence of the propeller nor the force. The force scale for this particular 28×10 remains unmeasured.

## Local velocity and moments

[Simmons, System Identification for Propellers at High Incidence Angles, eqs. 37–42](https://ntrs.nasa.gov/api/citations/20205010582/downloads/Simmons_Propeller_SID_v2.pdf#page=20) evaluates velocity at the disk center before transforming to propeller axes. In forward/right/down body coordinates with hub arm **r**, angular velocity **ω**, aircraft velocity **V** relative to uniform air and unit shaft axis **a**, the fixed-shaft case gives

```text
Vh = V + ω × r
U  = Vh · a
W  = Vh − U a
M  = Mhub + r × F
```

A spatial air sample that already includes hub rotation supplies **Vh** directly. In the [30d1b4494 source](../../../app/physics/propulsion.gd), the uniform-air fallback applied this correction to glow and electric props. The gasoline path could instead receive velocity at the datum. The [Big Gasser generator](../../../research/big-gasser/build_aircraft.py) sets the normal-force and P-factor coefficients to zero at zero axial advance. Correcting the sampling point alone still gives zero for pure transverse motion at that table entry.

**Sign and power checks.** For an isolated drag term `F = −K W`, with `K ≥ 0`, the work rate in uniform air must satisfy `F · V + (r × F) · ω = F · Vh = −K |W|²`. This follows by the scalar triple product. It applies to the drag term alone. For an axial shaft and a forward arm x, pure pitch q contributes `−K x² q` in pitch and pure yaw r contributes `−K x² r` in yaw at zero translation. A vertical hub offset also couples roll and yaw. Use the full vector arm and retain rotor angular momentum separately.

## What the measurements constrain

- [Simmons and Hatke, NASA/TM–20210014010, figs. 14–29 and 46–56](https://ntrs.nasa.gov/api/citations/20210014010/downloads/NASA-TM-20210014010.pdf) measured isolated folding 16×8 three-blade propellers in both rotation senses. In a pitch-plane sweep toward 90° the normal force generally grew in magnitude with the same sign for both senses. The initial P-factor yaw moments had opposite signs. They also measured an intrinsic pitching moment, and axial thrust became more nonlinear beyond about 60°. Both axial and transverse advance matter at large angles. Different blade manufacture and possible support interference near reverse flow limit transfer.
- [Gill and D’Andrea, Drones 3(4), 77, eqs. 6–8, 16 and 99–102, table A5](https://www.mdpi.com/2504-446X/3/4/77) fitted oblique-flow wind-tunnel data. Their H-force acts in the disk plane along the projected flow. At zero axial velocity their second-order model gives `K = ½ ρ A ΩR k₄`, where ΩR is tip speed. They fit the intrinsic moments separately and report poorer prediction of pitching moment than H-force. The coefficients use disk area and tip speed, unlike the OpenRC thrust tables.
- [Selig, AIAA 2010-7638, figs. 3–4 and eqs. 10–16](https://m-selig.ae.illinois.edu/pubs/Selig-2010-AIAA-2010-7638-PropAeroSim.pdf#page=4) distinguishes damping from differential blade incidence across the rotating disk and the moment of momentum drag at the hub. His aerobatic RC simulation uses `K = kⱼ ρ A vi`, `vi = √(T / (2ρA))` for positive thrust near hover. It blends the normal force with its forward-flight counterpart to avoid counting the same force twice. The streamlined-cowl estimate `kⱼ ≈ 0.8` describes an installed model.

## Sensitivity and flight checks

In Gill and D’Andrea’s normalization, `T = ½ ρ A (ΩR)² CFT,static`. Equating the two expressions for K gives `kⱼ = k₄ / √CFT,static`. The fitted APC Electric 12×6 row gives `0.021 / √0.022 ≈ 0.142`. The GRC 10×4 row gives `0.012 / √0.016 ≈ 0.095`. These smaller, isolated propellers give useful sensitivity cases. The data do not establish an installed Gasser coefficient.

At the [static weight-support point](2026-12-16-3d-audit.md) of 127.2 N, diameter 0.7112 m and density 1.225 kg/m³, disk induction is 11.43 m/s. The [full-tank hub arm](../../../app/data/aircraft/big_gasser_123.json) in body coordinates is (0.5460, 0, −0.0413) m for aircraft SHA-256 prefix `94c861904b04`. Applying dimensionless sensitivity cases to this thrust gives the following estimates, before any blending.

| Assumed kⱼ | K (N·s/m) | Magnitude of pitch damping at 1 rad/s (N·m) |
| ---: | ---: | ---: |
| 0.095 | 0.53 | 0.16 |
| 0.142 | 0.79 | 0.24 |
| 0.800 | 4.45 | 1.33 |

For BG-09, compare disturbed hover and torque-roll arrest under the same inputs. Verify zero drag at zero **W**, symmetry on velocity reversal, and smooth behavior through zero axial speed, power loss and the return to forward flight. Record hub velocity, force, intrinsic moment and arm moment independently. Repeat both knife-edge directions and upright/inverted spin entries, including release. A near-hover damping estimate cannot establish broadside torque, reverse-flow thrust, spin recovery or pilot acceptance. A useful physical reference would measure six-axis loads at matched rpm in positive and negative crossflow, with isolated and installed configurations distinguished.

## BG-03 · Installed hypothesis

Only the Big Gasser selects the [new law](../../../app/physics/propulsion.gd). Use k₄ = 0.012 directly from the GRC row because its pitch ratio 0.40 is close to 10/28. At 4,660 rpm this yields 0.507 N·s/m. The table above instead holds thrust fixed and transfers kⱼ. Neither scaling accounts for the actual cowl, blade shape or Reynolds number. Independent [oblique inflow tests, fig. 9 and conclusions](https://www.mdpi.com/2226-4310/11/4/274) found that both inflow angle and speed affected side force.

With tip speed c, set t² = (|W|² + 9 U²)/(0.3 c)². Interpolate from the hover coefficient per unit velocity to the original table coefficient with weight t²(3 − 2t) for t < 1. Use the original table thereafter. The axial and transverse cutoffs are engineering estimates. P-factor remains a separate table. Both tables see local hub velocity. Thrust, shaft torque and wake share a single stage evaluation where available. Ambient flow still determines wake drift. Sound and smoke retain their presentation estimates.

## BG-09 · Results with local hub flow

[Free-flight check and protocol](2026-12-16-powered-3d.md#bg-09--maneuver-evidence). Same prepared starts, feedback pilot and disturbances across variants. Commands can diverge in response to the aircraft. The hub-only control kept local velocity and returned the table scale at all speeds. The APC case changed only k₄. Both were disposable reference runs.

| Variant | Hover drift m | Height error m | Reverse °/s | Torque roll at 13 s | Arrest s |
| --- | ---: | ---: | ---: | ---: | ---: |
| Previous | 0.314 | 0.383 | 25.10 | −365.28° | 4.56 |
| Hub only | 0.314 | 0.383 | 25.09 | −365.29° | 4.58 |
| Hub and GRC estimate | 0.294 | 0.408 | 25.42 | −364.87° | 4.57 |
| Hub and APC estimate | 0.282 | 0.418 | 25.54 | −364.66° | 4.56 |

Increasing the coefficient reduced peak drift but increased height error. Retain the estimate chosen from geometry. In the selected run, release of right aileron gave −75.7°/s before braking. Roll rate reached +1.57°/s at 13 s. Two seconds of 75% throttle gave 9.24 m/s climb. Hover still requires active corrections.

**Knife edge and snaps.** Both full-power holds passed the standard card with about 18° sideslip and 61–62% opposite rudder. Loss over 10 s including entry was 15.9 / 16.0 m right / left. Neither half-power hold passed. The right and left snaps stopped at 196° and 284°. The standard full-control spin entries still produced spirals.

### Spin recovery

The [instrumented Extra comparison](2026-12-16-powered-3d-sources.md#spin-comparison-with-a-105-inch-extra) motivated a second entry with 14° elevator and 29° rudder. The [research pilot](../../../research/big-gasser/check_3d.gd) repeats each spin with two pullout targets, 50% and 80% of the modeled stall onset angle. Commands are identical through the first rotation stop. Loss is cumulative from entry. Peak specific force after stop comes from differencing earth velocities at the fixed datum, subtracting gravity and dividing the magnitude by g.

| Entry and rudder | Turns | Late descent m/s | Mean nose | Loss at release / stop m | Total loss 50 / 80% m | Peak g 50 / 80% |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Upright left | −2.92 | 22.6 | −57° | 93 / 107 | 206 / 167 | 2.62 / 3.18 |
| Upright right | +2.85 | 23.4 | −61° | 95 / 107 | 201 / 168 | 2.69 / 3.27 |
| Inverted left | +2.84 | 24.8 | −65° | 101 / 107 | 179 / 156 | 2.68 / 3.44 |
| Inverted right | −2.84 | 23.8 | −63° | 97 / 104 | 177 / 153 | 2.59 / 3.30 |

The stronger pullout saved 24–39 m at higher load. Neither pilot explains why the sustained upright left spin descends at 22.6 m/s versus 14.8–15.9 m/s on the different electric Extra. Check post-stall pitching moment, tail shielding and windmilling before fitting drag. The Gasser propeller was still at 2,988 rpm on release.

### Harrier limit

[Selig](https://m-selig.ae.illinois.edu/pubs/Selig-2014-JofAC-FlightSim-FINAL.pdf#page=2) describes a level harrier near 45° incidence. Start the static solver at 45° with 25° up elevator, 25% power, zero sideslip and neutral lateral controls. At each speed inspect that root without retrying the attached branch. Clamp elevator to the rig limit at the same state and measure the remaining nose-up moment and horizontal tail coverage. Out-of-range roots are extrapolations. This search does not establish uniqueness or dynamic stability.

| Speed m/s | α | Required up elevator | Tail in jet | Pitch after limiting N·m |
| ---: | ---: | ---: | ---: | ---: |
| 12 | 43.0° | 65.4° | 0% | −26.12 |
| 14 | 34.1° | 50.1° | 0% | −23.53 |
| 16 | 27.2° | 39.0° | 0% | −8.32 |
| 16.5 | 25.7° | 35.6° | 9.5% | −1.45 |
| 17 | 24.4° | 32.4° | 25.4% | 0.00 |
| 18 | 20.6° | 26.3° | 43.8% | 0.00 |

At 12 m/s and 35° elevator, the airframe contributed −23.93 N·m, the propeller −2.47 and the wash +0.28. Removing the separated-wing offset alone gave −23.40 total. Halving vertical drift from 0.56 to 0.28 alone gave −23.80 at 12 m/s and +6.01 at 16 m/s. These sensitivity runs held the other states and controls fixed. Retain the linkage limits and measure tail inflow and pitch moment through 25–45° before changing the tail law.

## Verification

Linux x86-64, Godot 4.8-beta2, 240 Hz, isolated snapshots. Aircraft input 94c861904b04 → bdebfedbd750, solver c4c7a5ad04bd → 0d410c185276, native binary 5d242594cef0 → 11e5e60a5a2f (SHA-256 prefixes). All 19 native qualification gates passed, including rejection of the mutant. The ten [free-flight tapes](../../../research/big-gasser/check_3d.gd) matched across native and reference over 24,942 ticks. Each run checked backend ownership. Run the [same commands as the baseline](2026-12-16-powered-3d.md#reproduction-and-limits).

Both versions replayed their complete 361-row native and reference recordings exactly. On the same post-conditioning reference commands, the old aircraft on the new solver reproduced the original cruise CSV byte for byte with `solver_changed=true`. On the new solver the previous aircraft diverged from the current one by at most 2.46 mm in position with `solver_changed=false`. The short tape exercises ordinary flight. The reference snapshots completed all 12 v5 cards. Nine reported values crossed the standard comparison tolerance, including a 0.8° larger left snap stop error. No target-device performance or pilot qualification is implied.

The [installation tests](../../../app/tests/test_big_gasser.gd) passed 549 native and 493 reference checks without recording. All four golden flights passed unchanged. Native headless starts completed 720 trim ticks per aircraft with exact input hashes. Only the Big Gasser trace selected the hub law. The P-51 and Ugly Stik retained their previous selection. The schema and loader suite passed 168 cases including four P-51 hub fixtures.
