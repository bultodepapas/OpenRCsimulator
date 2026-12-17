# FWU-38 roll damping: oracle against local (2026-12-17)

Step FWU-38 of the [fleet plan](../../plans/fixed-wing-physics-unification.md). The [fleet audit](2026-12-16-fleet-audit.md#measured-lateral-consistency) measured the local strip law's roll damping `Clp` at 0.76–0.81 of the oracle's on eight generated airplanes. This record checks both laws against independent theory. Scripts and full output are in the session scratchpad (`clp/vlm.py`, `fleet.py`, `final2.py`, `final3.py`, `anti.py`, `outputs.txt`). They are not kept in the repository. Labels: **C** computed here, **F** read from a file, **L** literature.

## Verdict

Neither law is right, but the local law is much closer. The generators apply 2-D strip theory to the finite-wing lift slope (Nelson's textbook form). That overstates the wing term by 37–47 %, because antisymmetric loading induces more downwash than the symmetric loading that sets `CLα`. The oracle exceeds the best estimates by 34–43 %, and the local law exceeds them by 4–12 %. The local law's bias comes from its three strips per side, not from its physics. Refined to 48 strips, the same induced map converges to within 1–6 % of the lifting-surface value. The MoonRunner's identified −0.213 is half of every theoretical value.

## Methods and validation (C)

- **(a) Vortex lattice.** Horseshoe vortices on straight-tapered planforms with quarter-chord sweep and 3-D dihedral; sine spacing; antisymmetric onset flow `p·y` (and `−p·z`); Kutta–Joukowski loads. Two variants: 4–8 chordwise panels at a0 = 2π, and a single panel with its control point at (¼ + κ/2)·c, which gives section slope 2πκ (κ-Weissinger).
- **(b) Prandtl lifting line.** Glauert collocation, 40–60 terms, unswept.
- Closed forms. Lifting line on an elliptic wing gives `Clp = −(a0/8)·πA/(πA + 2a0)`, which is `−πA/(4(A+4))` at 2π. The brief's `−a0·A/(4(A+4))` is twice this and misses the strip limit −a0/8. The strip limit is `−a0(1+3λ)/(12(1+λ))`.
- Results:
  - Lifting line reproduces the elliptic closed form to 5 digits at AR 5, 6, 8 and 20, for a0 = 2π and 0.9·2π. At AR 5, 2π: −0.43633 against −0.43633.
  - At AR 2000 both codes reach the strip limit within 0.7 %. At λ 0.5: VLM −0.8689, lifting line −0.8691, closed form −0.8727. The residual is the 1/A effect.
  - Lifting surface: the VLM gives a "circular" wing (elliptic chord, straight quarter-chord line) `CLα` 1.793. Kinner's exact circular-wing value is 1.790 (L, from memory).
  - The elliptic AR 5 wing gives 4.124 / −0.3700 from the VLM against 4.488 / −0.4363 from lifting line, which neglects chordwise loading.
- Convergence, Extra 300S planform, κ 0.9:
  - Single panel at 20 / 40 / 80 / 160 per side: `Clp/CLα` −0.09765 / −0.09729 / −0.09709 / −0.09699.
  - At 2π with 4 or 8 chordwise panels: −0.09540 / −0.09543.
  - Rectangular AR 5, 10 → 160 per side: −0.404 → −0.387, moving less than 0.4 % per doubling at the end.
- **(c) Handbook.** I did not retrieve or reproduce the DATCOM roll-damping chart (§7.1.2.2) or Roskam's chart. Their low-speed basis is a κ-scaled lifting-surface method, which (a) implements directly. The generators' formula is the strip form `−(CLα,w/12)(1+3λ)/(1+λ)` (Nelson, *Flight Stability and Automatic Control*, L, from memory).

**Best estimate.** Wing term = the generator's own wing term × f3D. `f3D` is the κ-Weissinger `Clp/CLα` divided by the strip `Clp/CLα`, on the same planform: 0.68–0.73, and 0.77 for the X99. This keeps each airplane's own lift slope, and through it the F4U's measured chord. Band: direct κ-VLM (lower) to lifting line at κ (upper; it neglects chordwise loading). Additions:
- The horizontal tail term, corrected the same way.
- The local law's non-map terms, measured below.

**Reference point.** Antisymmetric wing lift is a pure couple, so the wing term does not depend on the point. Every oracle and local value here is the FWU-03 measurement about the CG, in body axes.

## How each generator computes `Clp` today (F)

All use strip theory with the Helmbold finite-wing `CLα,w`:
- `ex05/derive_physics.py:384`, `p51-05/derive_physics.py:506`: wing with the taper factor, the stabiliser strip and the fin term `2·CYβ,v(z_v/b)²`.
- `av06/derive_physics.py:575` and `F4U-07/derive_physics.py:573`: as above, but the stabiliser uses no taper factor. The F4U integrates the measured chord.
- `tt07/derive_physics.py:166`: `−aw/6` plus the fin.
- `extra-300-electric/build_aircraft.py:262` and `guaro3d-twin-porter/build_aircraft.py:271`: the wing term only, with no tail and no fin. The Big Gasser copies the EXE value (`big-gasser/build_aircraft.py:83-131`).

## The local law (F, C)

`_induced_map` (`aircraft_data.gd:913-1011`):
- Weissinger influence between three equal-area strips per side.
- `E = (I + a0·K)⁻¹`, with a0 bisected so that the strips' `CLα` equals `CLα` minus the tail share.

My reproduction gives the Stik a0 6.081756 and a wing `Clp` of −0.4738, identical to `research/aero/d11d/output.txt`.

A Godot probe of `Aero._local_loads` explains the rest of the measured local value (EXG / Stik / AV):

| Measured local `Clp` | EXG | Stik | AV |
| --- | --- | --- | --- |
| Full | −0.4592 | −0.4854 | −0.4915 |
| Without wing drag | −0.4574 | −0.4772 | −0.4886 |
| Without drag and fin | −0.4514 | −0.4760 | −0.4698 |

So the non-map remainder is:
- strip drag turning with the local flow: −0.002 to −0.008;
- fin: −0.001 to −0.019;
- a residual of −0.002 to −0.006, which I attribute without checking to the local dynamic pressure `f0² + f2²` at the trim α.

All three are physical. The oracle has only the fin term, and the EXE, Big Gasser and Twin Porter oracles not even that.

**Strip-count convergence.** Local wing `Clp` with a0 refitted to the same `CLα` target at each count. The last column extrapolates the 12/24/48 sequence:

| Airplane | 3 | 6 | 12 | 24 | 48 | → ∞ |
| --- | --- | --- | --- | --- | --- | --- |
| Stik | −0.474 | −0.446 | −0.427 | −0.416 | −0.410 | −0.404 |
| EXG | −0.447 | −0.434 | −0.416 | −0.403 | −0.397 | −0.388 |
| EXE / BG | −0.450 | −0.437 | −0.419 | −0.407 | −0.400 | −0.391 |
| GTP | −0.565 | −0.542 | −0.523 | −0.511 | −0.504 | −0.497 |
| P51 | −0.435 | −0.427 | −0.411 | −0.399 | −0.392 | −0.382 |
| F4U | −0.403 | −0.394 | −0.379 | −0.368 | −0.362 | −0.353 |
| AV | −0.464 | −0.450 | −0.432 | −0.419 | −0.412 | −0.402 |
| TL | −0.546 | −0.523 | −0.503 | −0.492 | −0.485 | −0.478 |
| X99 | −0.443 | −0.445 | −0.431 | −0.418 | −0.409 | −0.394 |

Three strips overstate the converged map by 12–17 %, and by 12 % on the X99. The map is not converged at three strips.

## Per-airplane result (wing values C; oracle and local F, FWU-03 run of 2026-12-16)

| Airplane | AR / λ / Λ¼ | Oracle | Local | Generator wing | Lifting surface κ | Lifting line κ | Best [band] | Oracle / best | Local / best |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Ugly Stik | 5.00 / 1 / 0° | −0.451 | −0.485 | borrowed | −0.374 | −0.454 | −0.440 [−0.39, −0.47] | 1.02 | 1.10 |
| Extra 300S | 5.51 / .52 / −0.6° | −0.597 | −0.459 | −0.576 | −0.380 | −0.444 | −0.419 [−0.40, −0.47] | 1.42 | 1.09 |
| Extra 300 EP, Big Gasser | 5.56 / .53 / 0° | −0.579 | −0.467 | −0.579 | −0.383 | −0.446 | −0.417 [−0.40, −0.46] | 1.39 | 1.12 |
| Twin Porter | 8.01 / .98 / 0° | −0.733 | −0.583 | −0.733 | −0.481 | −0.544 | −0.529 [−0.50, −0.56] | 1.39 | 1.10 |
| P-51D | 5.79 / .46 / 0° | −0.557 | −0.448 | −0.541 | −0.384 | −0.434 | −0.415 [−0.40, −0.45] | 1.34 | 1.08 |
| F4U | 5.36 / .49 / 0° | −0.551 | −0.418 | −0.535 | −0.361 | −0.417 | −0.402 [−0.39, −0.46] | 1.37 | 1.04 |
| Jet (Avanti) | 5.70 / .53 / 14.9° | −0.606 | −0.491 | −0.576 | −0.394 | −0.465 | −0.438 [−0.42, −0.49] | 1.38 | 1.12 |
| Turbo Lumber | 7.39 / 1 / 0° | −0.722 | −0.561 | −0.721 | −0.469 | −0.538 | −0.504 [−0.48, −0.55] | 1.43 | 1.11 |
| MoonRunner | 5.88 / .31 / 21.6° | −0.213 | −0.452 | identified | −0.369 | −0.427 | −0.423 [−0.38, −0.44] | 0.50 | 1.07 |

Notes on the table:
- The two theory columns are the wing alone.
- "Best" adds the corrected stabiliser term (−0.007 to −0.014) and the measured local non-map remainder.
- The stabiliser taper (0.6) is assumed.
- κ comes from each generator: 0.9; P-51 0.86; F4U 0.835; Avanti 0.95; Twin Porter 0.877.
- Sweep for the X99 is taken from its strip stations.

## Anchors (Q4)

**Ultra Stick 25e "Thor" (AR 5.2, rectangular).** Dorobantu 2013 (`references/rc-aero-data/dorobantu-2013-umn-phd-test-platforms.pdf`) identified Lp′ = −12.47 s⁻¹ (eq. 3.26), with Ix 0.089 kg·m² (Table 3.1). At the dashboard's 19 m/s, S 0.31 m² and b 1.27 m this gives `Clp` ≈ −0.38 (C).
- That is close to the direct lifting-surface value (−0.374 at AR 5) and 16 % below the Stik's borrowed −0.451. The flight value includes the propeller and fuselage.
- The dashboard's dimensionless roll-pole ratios (2.07× and 2.37×) scale as ρSb³|`Clp`|/(8Ix). `Clp` explains only 1.18 of the 2.37; the rest is inertia and normalisation.

**MoonRunner (X8).** This computation gives −0.42. Other sources ([X8-01](../skywalker-x8/X8-01/README.md), F):
- XFLR5 −0.40 (S01) and CFD −0.40 to −0.41 (S06);
- KhAI identification −0.47 (S08);
- NTNU flight identification −0.31 (2024–25) and −0.21 (2026, S05).

The 2026 value is the outlier. Winglets add about −0.009 through their side force. Elevon span does not enter `Clp`. Sweep and low taper lower `Clp/CLα` (f3D 0.77) but cannot halve it. The likely cause is identification: `Clp` and `Clδa` are correlated, and the same set's `Clδa` (0.0865) is also low.

## Repair (Q5)

**1. Oracle (all eight generated airplanes; changes attached flight).**
- Add a shared `research/aero/roll_damping.py`: `wing_clp = CLα,w · R_κ(span, area, λ, Λ¼)`. `R_κ` comes from the κ-Weissinger: one chordwise panel, at least 80 sine-spaced panels per side, tested against both closed forms. Add the same correction for the stabiliser, with η·(Sh/S)(bh/b)².
- Keep the fin term and add it where it is missing (EXE, BG, GTP). Add the strip drag term `−CD_ref(1+3λ)/(12(1+λ))`.
- Call sites: the eight lines above. The F4U multiplies its measured-chord integral by f3D. Values: the Best column.

Full-aileron steady roll at the start speed, single axis, scaling the FWU-03 helix (C). Values are p̂ and deg/s.

| Airplane | Oracle today | Local today | After repair |
| --- | --- | --- | --- |
| EXG | 0.175 / 271 | 0.229 / 355 | 0.249 / 386 |
| EXE | 0.354 / 552 | 0.440 / 686 | 0.492 / 767 |
| BG | 0.354 / 338 | 0.440 / 420 | 0.492 / 469 |
| GTP | 0.183 / 170 | 0.231 / 215 | 0.254 / 236 |
| P51 | 0.111 / 113 | 0.139 / 141 | 0.149 / 151 |
| F4U | 0.078 / 74 | 0.103 / 98 | 0.107 / 101 |
| AV | 0.227 / 377 | 0.284 / 472 | 0.314 / 522 |
| TL | 0.222 / 214 | 0.289 / 279 | 0.318 / 307 |

**2. Local law (all airplanes, the Stik included; changes the post-blend regime only).** Add an antisymmetric strip slope a0_A to `_induced_map`. Store `E′ = a0·E(a0)·P_S + a0_A·E(a0_A)·P_A`, folded into `induced_map`, with P_S and P_A the mirror projectors. Fit a0_A so that the three-strip antisymmetric response equals the same map converged at 48 strips. This is a geometry rule, like the a0 fit, and needs no new data. Fitted to the best wing values, a0 → a0_A is:

| Airplane | a0 → a0_A |
| --- | --- |
| Stik | 6.08 → 5.01 |
| EXG | 5.41 → 4.50 |
| EXE / BG | 5.42 → 4.49 |
| GTP | 5.44 → 4.68 |
| P51 | 5.14 → 4.45 |
| F4U | 4.73 → 4.27 |
| AV | 5.58 → 4.37 |
| TL | 5.44 → 4.59 |
| X99 | 5.83 → 5.26 |

What changes:
- **Unchanged:** `CLα`, `CL0`, symmetric loading, row sums, ground effect, induced drag (`k_induced`), the stall weights (geometric angles) and the runtime and native code paths (the map is data).
- **Changed:** antisymmetric aileron power through the map falls to 0.86–0.94 of today. Re-derive `wing_aileron_effectiveness` (Stik D11-R1, `research/aero/aileron_effectiveness.py`) and check the others, or the local roll rate barely moves. The attached part of asymmetric-stall roll moments falls by the same factor.
- **Rejected:** twelve or more strips per side (16× map size, 4× strips per tick, new native parity, new stall granularity and calibrations).

**Order.** Step 1 per airplane, as an explained oracle change, before step 2. The roll exceptions in `test_lateral_regime_consistency.gd` then tighten. After step 2 they should vanish: the residual local/oracle gap is the converged-map against lifting-surface difference of 1–6 %.

**Regression exposure:**
- Roll-rate expectations derived from the data: `test_extra_handling.gd:66-73`, `test_p51_handling.gd:65-72`, `test_avanti_handling.gd:97-107`.
- The Stik's fixed 144 and 192 °/s (`test_handling.gd:42-48`) and `test_modes.gd`: step 2 only.
- `test_damping_regimes.gd` (Stik ±15 %), `test_strip_induced.gd` (pins the three-strip map) and `test_extra_post_stall.gd`.
- `research/extra-300/ex05/test_physics_invariants.py` and `F4U-07/test_physics_invariants.py`.
- The golden flights of each regenerated airplane.

**MoonRunner.** This is an owner decision, not a formula fix. Theory and the computed sets support about −0.40. (Correction 2026-12-17: an earlier wording counted "three of the four published sets"; the flight identifications actually scatter from −0.16 to −0.47, with the NTNU ones at −0.21 to −0.32 — see the [MoonRunner record](FWU-38-step1-moonrunner.md).) Replacing the identified −0.213 would roughly halve its oracle roll rate, to the local law's 0.08–0.09 p̂ (about 60 °/s). Keeping it means the local law must fade out of roll at large rates.

Landed 2026-12-17 as the fleet rule (project lead's decision under the owner's delegation): `Clp` −0.2124 → −0.4208, helix 0.55 → 1.08. The sources re-read: "three of four" holds only in count (the flight sets scatter from −0.16 to −0.47) and `Clδa` stays as authored: [FWU-38-step1-moonrunner.md](FWU-38-step1-moonrunner.md).

## Shared tool and corrections (2026-12-17)

[`research/aero/roll_damping.py`](../../../research/aero/roll_damping.py) implements the oracle repair: `surface_roll_damping`, `roll_damping_factor` (f3D), `refer_to_wing` and a measured-chord option. It matches the prototype lattice to 1e-11 and the convergence anchors above to five digits. Generators pass their own κ; fitting κ to the Helmbold slope moves the wing term 1.0–1.9 % toward less damping.

Two wing values in the table above change when computed consistently:
- **Jet:** the table mixed the generator's strip taper (0.4609) with an f3D taken at taper 0.53. At one taper f3D is 0.7050 and the wing term −0.4059, not −0.3969.
- **F4U:** with the measured chord distribution f3D is 0.6939 and the wing term −0.3717, not −0.3772.

The other airplanes agree within 0.5 %.

## Limits

There is no flight or tunnel roll data for any of these installations. Thor is a related airframe.
- The lift-slope question (Helmbold against an inviscid VLM 5–9 % lower) is outside this step. The ratio method inherits each generator's `CLα,w`.
- Not modelled: fuselage blanking, propwash on the inboard wing, gull geometry in the VLM (F4U), stabiliser taper (assumed 0.6) and section nonlinearity at RC Reynolds numbers.
- The roll rates assume a linear oracle and unchanged `Clδa`.
