# FWU-41b side force at large sideslip with the wing and tail attached: design study (2026-12-17)

Design record extending [FWU-41](FWU-41-slender-body-design.md) (fuselage alone) for step FWU-41 of the [fleet plan](../../plans/fixed-wing-physics-unification.md). Question: what side force, yaw and roll a real fuselage produces with its wing and tail attached from 0 to 90° of sideslip, whether that explains aerobatic knife-edge, and which single law every airplane should use. No file under `app/` or `research/native-kernel/`, no generator, aircraft data or test changed; Godot did not run. Prototypes are pure Python ([Reproduction](#reproduction)).

Labels: **F** repository file (cited), **C** computed by a prototype (named), **L** literature (report and figure; "(from memory)" when not re-read), **E** estimate. Signs as FWU-41 §1: β > 0 is wind from the right; a knife-edge needs body side force Fy < 0 for β > 0.

## 1. Decomposition and what the code carries

| Contribution | Physics | Carried today (F) | FWU-41 adds | Still missing |
| --- | --- | --- | --- | --- |
| (a) body potential + afterbody loss | Munk/slender-body load −ρu·∂(A_y v)/∂ξ, lost on the contracting afterbody | as a lumped slope `body_cy_beta` at the ARP, no fade ([aero.gd:728-747](../../../app/physics/aero.gd)); yaw only as the faded couple `body_cn_beta` ([aero.gd:713-715](../../../app/physics/aero.gd)) | per-station load with local velocity, Jorgensen fade, afterbody ramp | – |
| (b) body viscous crossflow | Allen–Perkins η·c_d·h·|v|v per station | `body_crossflow_area` at the ARP or `body_crossflow_position` ([aero.gd:729-747](../../../app/physics/aero.gd)) | distributed, local velocity, pitch plane | c_d by section shape and Reynolds number (§3) |
| (c) slab side as a low-AR lifting surface | side-edge (vortex) lift of a sharp-cornered box | only through a larger c_d | – | **yes**: corner radius sets c_d 0.95–2.0 (§3) |
| (d) wing-body interference | a high or low wing is a reflection plane at the body's top or bottom edge | only where a generator folded DATCOM K_i into `body_cy_beta` (EXG, F4U: FWU-41 §1) | – | **yes**: no law, no large-β form (§2) |
| (e) fin, rudder, sidewash | lifting surface with its own stall | local fin strip and plate law ([aero.gd:415-416](../../../app/physics/aero.gd), limits `tail_local_limit`/`tail_stall_end`); fin efficiency hidden in the Stik's `body_cn_beta` (FWU-41 §1) | – | sidewash as a fin property (D10) |
| (f) wing drag, dihedral in the side axis | small; dihedral couple | `wing_body_cl_beta` couple, faded ([aero.gd:719-721](../../../app/physics/aero.gd)) | – | – |
| (g) propeller normal force; slipstream on fin | disc "fin effect" ahead of the CG; axial slipstream lowers the fin's angle | `normal_force` table ([propulsion.gd:627-629](../../../app/physics/propulsion.gd)); slipstream with `propeller_sidewash` ([aircraft_contract.gd:309-319](../../../app/physics/aircraft_contract.gd)) | – | slipstream on the forebody stations (FWU-41 §9) |
| (h) canopy, cowl, gear, wheel pants | extra side area, mostly ahead of the CG | not in any side area (Extra: [derivation.md:73](../../../research/extra-300/ex05/derivation.md)) | stations exclude them | **yes** (E: +15–35 % of side area on aerobats) |

The oracle carries all of these only as linear derivatives: the loader closes `CYb = −fin + body_cy_beta` and `Cnb = fin·arm/b + body_cn_beta` ([aircraft_data.gd:3012-3025](../../../app/physics/aircraft_data.gd)); the global/local blend hands over by `sideslip_weight` (smoothstep over the envelope's b1→b2, 15→25° on all three study airplanes, [aero.gd:55-56, 860](../../../app/physics/aero.gd), F). The native mirror of the body block is [nk_aero.hpp:981-1005](../../../research/native-kernel/src/nk_aero.hpp) with fields at lines 102-106; the decoder accepts the four keys at [nk_kernel.cpp:263-264, 438-456](../../../research/native-kernel/src/nk_kernel.cpp).

## 2. Measured magnitudes: the wing on the body

**Letko & Williams, NACA TN 3551** (L, read from figs. 18a and 19a at α 0, ±0.0002/deg; CY per deg on wing area 324 in²; **mid wing only**, sideslip ±5° for the derivatives, ±20° for complete models, figs. 14-17):

| Body (TN 3551 fig. 2) | Fuselage alone CYβ | Wing W1 + fuselage CYβ | Ratio | Linear range (complete model, α 0, text p. 10) |
| --- | --- | --- | --- | --- |
| F1 circular | −0.0028 | −0.0025 | 0.9 | CY, Cl beyond ±10°; Cn ±10° |
| F2 square, corner r = R/3 | −0.0016 | −0.0023 | 1.45 | same |
| F3 deep rectangle | −0.0038 | −0.0040 | 1.05 | same |
| F4 shallow rectangle | −0.0016 | −0.0018 | 1.15 | same |

The wing alone contributes about 0 (TR 705 fig. 13, below). With the wing, |CYβ| grows with α on the non-circular bodies (F3 −0.022/deg at α 30°, fig. 18a): crossflow, not interference.

**Wing height.** House & Wallace, NACA Report 705 (L, fig. 10 and fig. 15, α 0, ±0.0003-0.0004/deg; CY′ψ on S 4.101 ft², yaw ψ = −β), Recant & Wallace, NACA TN 825 (L, fig. 14, same circular body) and DATCOM 5.2.1.1 fig. 7 as coded in Digital DATCOM routine SUBLAT (L, source lines 29024-29031):

| Wing position | TR 705 circular (alone 0.0009) | TR 705 elliptical (alone 0.0021) | TN 825 circular | DATCOM K_i |
| --- | --- | --- | --- | --- |
| high (z/(d/2) −1) | +0.0013 → ratio 2.4 | +0.0029 → 2.4 | +0.0006…0.0012 → 1.7-2.3 | 1.85 |
| mid (0) | +0.0004 → 1.4 | ≈0 → 1.0 | −0.0002…−0.0001 → 0.8-0.9 | 1.00 |
| low (+1) | +0.0017 → 2.9 | +0.0027 → 2.3 | +0.0006…0.0010 → 1.7-2.1 | 1.49 |

Verdict: "roughly doubles with a mid wing" ([D10-R2 §7](../flight-dynamics/stik-lateral-directional-2026-10-18/README.md)) is not supported: a mid wing changes the body's side force by 0.8-1.45 (Letko, TR 705, TN 825). A high or low wing multiplies it by 1.7-2.9. Slender-body theory explains both. A mid wing lies on the stagnation plane of the lateral crossflow and carries no load. A wing at the body's top or bottom edge reflects it, doubling the lateral apparent mass π/4·h² of that section (E, Spreiter/Bryson (from memory)). DATCOM's 1 + 0.85|z| (high) / 1 + 0.49 z (low) sits in the measured band, low for round bodies. All of this is |β| ≤ 5-20° and Re 0.3-0.7·10⁶ per wing chord; **no wing-on body data exists here beyond β 20°**.

The study airplanes' wing heights (C, geometry.json fuselage stations against the wing chord plane): Ugly Stik z/(d/2) ≈ −1.0 (wing on the fuselage top: K_i 1.85); Extra 300S +0.41 (the station tops exclude the canopy: K_i 1.20, 1.3 if the canopy counts, E); P-51 +0.80 (K_i 1.39).

## 3. Large angles

| Source (L) | Body | Normal or side force against angle |
| --- | --- | --- |
| Letko & Williams fig. 8a (D10-R2 reading) | F2 alone, per side area | CN 0.047, 0.089, 0.127, 0.164, 0.199 at 16, 20, 24, 28, 32°: ≈ 0.75 sin²α |
| NACA TN 785 fig. 5 (1940; same circular body as TR 705) | alone, CY′ on V^(2/3), ±0.01 | 0.03, 0.06, 0.15, 0.285, 0.37, 0.43, 0.42 at ψ 5, 10, 20, 30, 40, 50, 60°: steepens above 10°, peaks at 50°. Whether CY′ is wind- or body-axis is not stated legibly (E: per side area ≈ ×0.50: 0.075 at 20°, 0.21 at 50°) |
| Selig AIAA 2010-7635 fig. 14 (simulation input, no data source) | ShowTime 50 segment, "side force lift coefficient" | 0.07, 0.20, 0.50, 0.75, 0.79 (peak 43°), 0.55, 0.28, 0 at 10, 20, 30, 40, 43, 60, 75, 90° (±0.03) |
| Ortiz, Rival & Wood 2015 fig. 4c; Winter NACA TM 798 fig. 3 | flat rectangular plates AR 0.4 (and 0.35-0.5) | CN 0.67 (25°), 1.03 (35°), 1.17 (45°), 1.20 (50°), 1.05 (60-90°); Winter up to 1.5-1.7 at 40-45°, ±0.1 |

Physical reading. Lift-like curves that peak near 45° and fall to zero at 90° (Selig) are a normal force times cos β, so the normal force itself must stay finite at 90°. A rounded body (Letko F2) gives about 0.15-0.2 of a sharp-edged plate's normal force at 20-30°. The difference is side-edge (vortex) separation, which the crossflow c_d captures. **Polhamus, NASA TR R-29 fig. 9a** (L) gives the subcritical face-on c_d of square sections against corner radius r/b: 2.0 (0.021), 1.55 (0.080), 1.25 (0.167), 1.10 (0.245), 0.95 (0.333); the circle gives 1.2 (fig. 9b). Transition occurs at Re·(r/b)^1.31 ≈ 6·10⁴ (fig. 9a lower), that is Re_crit ≈ 3·10⁶ at r/b 0.05, 6·10⁵ at 0.2 and about 4·10⁵ for the circle. An RC fuselage 0.1-0.35 m deep in 5-20 m/s of crossflow has Re 3·10⁴-5·10⁵ (E), so **every RC fuselage is subcritical, and c_d is set by corner radius, not speed** (the jet's and P-51's spin crossflow approaches the circle's transition, E). Letko's Re at 20° is about 1.4·10⁵ (E; 145 ft/s, F2 width 0.2 m): the same regime, which makes it a valid known answer.

**Large-angle form (recommended).** Keep FWU-41's per-station form, which is continuous over ±180° in sideslip and angle of attack: potential ∝ u·v·cos(θ/2), zero at 90° with finite slope; crossflow η·c_d·h·|c|·v, which at 90° equals η·c_d per side area with zero slope. Calibrated η·c_d at RC Reynolds number: η 0.5 (Letko F2 with the FWU-41 ramp: Cc 0.6 for c_d 1.25, C `letko_validate.py`), c_d = Polhamus(r/b). Selig's segment curve implies CN ≈ 0.24 at 20° and 0.58 at 30° with plate drag (C `knife_edge.py`). That is 2.7× Letko F2 at 20° and in line with a sharp box (η·c_d 1.0 gives 0.12 + potential). Nothing in the library supports a "stall" of a body near 65°: plates and bodies keep their normal force (Ortiz, TN 785); Selig's stall is the lift component.

## 4. Knife-edge reality check

Reduced model (C `knife_edge.py`; not the simulator). Vertical plane, wings vertical, α 0, no rates. Today's blend: oracle (1 − w), local w, with w = smoothstep((|β|−15°)/10°). The fin uses the [aero.gd:415-416](../../../app/physics/aero.gd) law, with 60 % of its area in a momentum-theory slipstream (E). Thrust and disc normal force come from the authored Ct(J) and `normal_force` tables at static rpm (50 % power: rpm ×0.79, E); drag is airplane CD0. Model A: today's keys. B: FWU-41 with residuals. C: §6 law with the oracle rebuilt (no residual, kind D). D: Selig's segment curve with plate drag 1.2 sin² (E), local only. Against the flight card's model A it is rough. The Extra's full-rudder sideslip is 23.0° at 33 m/s and 29.5° at 22 m/s, against the card's 20.9° ([FWU-extra-300s-landing](FWU-extra-300s-landing.md)). Read its rows as comparisons between models, not as sink predictions.

Full rudder held (the card's test): sideslip reached and lift/weight (of which thrust·sin β):

| Airplane, speed | Power | A | B | C | D |
| --- | --- | --- | --- | --- | --- |
| Extra 300S, 22 m/s | 100 % | 29.5°, 0.81 (0.40) | 31.3°, 0.71 | 32.5°, 0.71 | 24.5°, 0.66 |
| Extra 300S, 33 m/s | 100 % / 50 % | 23.0°, 0.84 / 0.56 | 26.0°, 0.75 / 0.53 | 27.0°, 0.75 / 0.54 | 19.8°, 0.60 / 0.43 |
| Ugly Stik, 22 m/s | 100 % | 21.8°, 0.88 | 22.5°, 0.87 | 15.5°, 0.35 | 18.0°, 0.41 |
| Ugly Stik, 33 m/s | 100 % / 50 % | 20.8°, **1.33** / 1.17 | 21.0°, 1.29 / 1.15 | 15.2°, 0.29 / 0.18 | 14.3°, 0.27 / 0.14 |
| P-51D, 30 m/s | 100 % | 22.0°, 0.59 | 27.0°, 0.70 | 22.5°, 0.60 | 16.0°, 0.35 |
| P-51D, 40 m/s | 100 % / 50 % | 21.8°, 0.79 / 0.65 | 25.8°, 0.88 / 0.70 | 21.0°, 0.71 / 0.56 | 14.3°, 0.37 / 0.24 |

Level knife-edge (lift = weight) needs, at full power: Extra 33 m/s β 26° and 33.5° of rudder (A), 37.5° and 43° (C), with thrust short by 0.24-0.33 W; Stik 33 m/s β 14.5° and 13.5° of rudder (A), not reachable in C (best L/W 0.82 at 38°); P-51 40 m/s not reachable in A (0.98), 29° and 45° of rudder in C (C).

Findings:
- **The yaw balance sets the sideslip, and the side force at that sideslip sets the sink.** With full rudder the fuselage reaches about τ·δr_max plus whatever the forebody and disc destabilise: 14-33°. That range brackets Selig's simulated ShowTime 50 knife-edge, which holds near level at β ≈ 30° with 40° of rudder at 18-20 m/s and ≈10 500 rpm (L, AIAA 2010-7635 fig. 20; J. Aircraft 2014 fig. 21). The owners' "10-20° of fuselage angle" is consistent with this, but **no measured knife-edge trim (sideslip, rudder, speed, power) for any full-size or RC aerobat was found** (§9).
- **Today's Stik knife-edge comes from the oracle, not from physics.** At β 20° the blend is still half oracle, and the borrowed CYb −0.489 extrapolated linearly supplies L/W 1.33. Every physical law (C, and Selig's D) gives 0.27-0.41. The FWU-stik oracle study's geometric-CYβ result (sink 0.3 → 9.6 m/s) is the same fact.
- **For the Extra, C ≈ B ≈ A within 0.1 W.** A Letko-faithful body with the K_i interference and a forebody Munk couple reaches 3-4° more sideslip, which compensates its smaller side force per degree. Selig's D is worst: a force distributed by side area acts behind the CG, like the rejected M2. The Extra lacks about 0.25 W at 33 m/s (≈0.08 per side area) and about 0.3 W at 22 m/s (≈0.2 per side area). The canopy, gear and wheel pants (missing (h)) and a sharper section can close the first. Nothing measured here closes the second.
- **The round-bodied P-51 is not easier than the Extra in C** (0.71 against 0.75 at its knife-edge speeds) and gets no easier than A. That meets the requirement that knife-edge be hard for it.

## 5. Centre of pressure, rates and coupling

Law C body alone at α 0, 20 m/s (C `knife_edge.py cp`): CY per side area and centre of pressure ahead of the CG (m):

| β | 5° | 10° | 20° | 30° | 45° | 60° | 90° |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Extra 300S | 0.047, +0.06 | 0.055, +0.37 | 0.090, +0.52 | 0.175, +0.29 | 0.326, +0.09 | 0.469, −0.04 | 0.593, −0.20 |
| Ugly Stik | 0.036, +0.15 | 0.049, +0.28 | 0.109, +0.20 | 0.228, +0.06 | 0.451, −0.04 | 0.672, −0.10 | 0.889, −0.17 |
| P-51D (round) | 0.038, +0.40 | 0.085, +0.33 | 0.194, +0.20 | 0.313, +0.11 | 0.480, −0.02 | 0.596, −0.12 | 0.600, −0.33 |

At small β the body force is mostly the Munk couple: its CP lies far forward and is ill-defined at 5°. It moves aft through the CG near 45-55° to the side-area centroid at 90°. That travel is the destabilising-then-stabilising yaw that sets knife-edge sideslip, and it is why a single point (ARP or centroid) for the force fails: the ARP gives too little β, the centroid (M2) even less. Letko F2 (fig. 19a) confirms the small-angle couple: Cnβ/CYβ·b ≈ 0.9 b ahead of the moment centre, ahead of the nose (L). Roll: the body's height above the CG gives |Clβ| ≤ 0.0015 (C, FWU-41 §3), negligible against the wing-body interference dihedral, which `wing_body_cl_beta` keeps.

Small-angle closure (C): geometric body about the CG at α 0 (without K_i) is CYβ −0.149/−0.033/−0.131, Cnβ −0.0072/−0.0067/−0.0294, Cnr −0.0104/−0.0014/−0.0076 (Extra/Stik/P-51). With K_i the rebuilt oracle CYb is −0.534/−0.312/−0.467 against the authored −0.479/−0.489/−0.421. For the Stik that agrees with the fleet rule's −0.336 and the 25e's flight-identified −0.35 ([FWU-stik-lateral-oracle-study](FWU-stik-lateral-oracle-study.md)). Rebuilt Cnb +0.159/+0.120/+0.111 against +0.167/+0.074/+0.057: the Stik's and P-51's authored values carry fin efficiency or a calibration (`body_cn_beta` −0.053, −0.083) that is not body geometry. The law must therefore keep a residual for them (§6). The interference term adds no rate derivative (it acts at one station).
