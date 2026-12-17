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

## 6. Recommended law (`slender-body-v2`)

FWU-41's `slender-body-v1` (§2 there: per-station potential with local velocity, Jorgensen fade, afterbody recovery; Allen–Perkins crossflow in both planes; residuals in today's forms), with three changes:

```
Ay_k  = K_i(z_w)·π/4·h_k²  for stations inside the wing-root chord [x_LE, x_TE], else π/4·h_k²
K_i   = 1 + 0.49·z (z ≥ 0, low wing),  1 − 0.85·z (z < 0, high wing);  z = z_w/(d/2) at the root, clamped to ±1
Cc    = η·c_d(r/b),  η = 0.5,  c_d = Polhamus table (r/b 0.021, 0.08, 0.167, 0.245, 0.333 → 2.0, 1.55, 1.25, 1.10, 0.95;
        r/b ≥ 0.4: circle 1.2), linear between nodes;  section class "round" (η1 0.15) for r/b ≥ 0.4, else "box" (η1 1)
Fy_a  = −½ρ·c_d,a·A_a·|v_a|·v_a  at each appendage point a (canopy, gear legs, wheel pants; viscous only, local velocity)
```

The first line is slender-body reflection: the section's lateral apparent area grows by K_i inside the root chord, so the station differences place a jump +ΔA at the leading edge and a return, reduced by the afterbody factor e, at the trailing edge. That gives the interference its own centre of pressure and rate terms with no new code path. At z 0 it reduces exactly to v1. The prototype `knife_edge.py` uses the lumped DATCOM form, (K_i − 1) times the whole potential force at the root leading edge, which gives an increment about 25 % larger on the Stik (E). The implementer's known-answer test fixes the station form. Constants (η, the c_d table, the K_i fit, ramp 4-14°, η0 0.15) belong to the law version, not to airplanes.

**Authored data** under `aero.surfaces.body` (`{value, unit, kind, source}` leaves):

| Key | Unit | Kind | Source |
| --- | --- | --- | --- |
| `law` | – | – | `"slender-body-v2"` |
| `stations` [[x_aft, z_up, height, width] …], 3-16 rows, canopy included in height | m | derived | generator station tables (exist for Stik, Extra, P-51, F4U, jet, TL; FWU-41 §5) |
| `corner_ratio` r/b | 1 | measured or estimated | drawing or kit; replaces FWU-41's `section` |
| `wing_height` z_w/(d/2) | 1 | derived | generator: wing chord plane against the station at the root |
| `appendages` [[x, z, area, c_d] …] (optional) | m, m², 1 | derived/estimated | gear, wheel pants; c_d 1.2 round, 2.0 flat (Polhamus) |
| `crossflow_coefficient` (optional override) | 1 | measured only | a tunnel or flight value for this body |
| `residual_cy_beta`, `residual_cn_beta` | 1/rad | derived | as FWU-41 §7 |

**Migration (kind "admission").** Absent `body` = today's code path byte for byte; with it, the loader refuses `body_cy_beta`, `body_cn_beta`, `body_crossflow_area` and `body_crossflow_position`, keeping `wing_body_cl_beta`. An adopter's residuals are `body_cy_beta − CYβ_geom(ARP)` and `body_cn_beta − Cnβ_geom(ARP)` with K_i inside the geometric part (closed forms of FWU-41 §3; the K_i stations only change Δ(Ay)), so the authored small-angle CYb and Cnb close exactly. Unlike FWU-41's mapping, Cc is **not** back-solved from `body_crossflow_area`: it comes from r/b (EXG lineage 0.91 → 0.59 at r/b 0.2; Stik 0.90 → 0.89). That is a large-angle change and is stated per adopter. A residual that is positive, or that carries fin efficiency (Stik −0.047, P-51 −0.056, FWU-41 §5), is reported. Generators should instead rebuild the oracle from fin + body (kind D, FWU-41 §8).

**Independent gate answers.** (1) Letko F2 body alone, CN per side area at 16-32° (§3 table) within ±12 % with Cc 0.60 (r/b 0.19), and F1 small-angle CYβ within ±10 % (FWU-41 §4); (2) mid wing (z 0) gives the body-alone forces exactly; (3) a TR 705-like circular body with a high and a low wing gives a CYβ ratio within the measured 1.7-2.9 band; (4) at β 90° and α 0 the force equals −Cc·½ρV²·S_side plus appendages, within 1e-12; (5) loads are continuous over β and α in ±180° and finite at zero speed (FWU-41 §9).

## 7. Written predictions for first adopters

Card `knife_edge` (full rudder and power), A/B on the preserved tape:

| Adopter | Prediction (from `knife_edge.py`, E where noted) |
| --- | --- |
| Ugly Stik / 61FX witness, law + oracle closed to geometry (CYb −0.31) | knife-edge **no longer sustained**: full-rudder sideslip 20-21° → 15° and lift 1.3 W → 0.3 W at 33 m/s; card sink 0.3 → 8-14 m/s at full power (FWU-stik-lateral-oracle-study's B: 9.6). With residuals kept (CYb −0.489): unchanged ±1 m/s. |
| Extra 300S | full-rudder sideslip +3-4° (21 → 24-25° on the card); lift within ±0.1 W of today; card sink 12.8 ± 3 m/s at full power, 19.5 ± 3 m/s at half. Not "holds knife-edge". |
| Extra 300S + `appendages` (canopy, gear, pants; +25 % side area, mostly ahead of the CG, E) | sideslip +1-3° more; sink −2…−5 m/s at full power. Still not level at half power. |
| P-51D | full-rudder sideslip −1…+5° (round class keeps the potential to large β); lift −0.1…+0.1 W; knife-edge no easier; it sinks at 50 % power at every speed. |
| All | trim, roll, loop and power-off stall unchanged; spin turns ±0.1 (the interference acts on lateral potential within the root chord only); FWU-41's damping predictions stand. |

## 8. Native-first implementation outline

1. **Kernel** ([nk_aero.hpp](../../../research/native-kernel/src/nk_aero.hpp)): a `BodyLaw` block in the model (n ≤ 16 stations, precomputed Ay with K_i, Az, segment heights, widths and lengths, exposure, class, Cc, residuals, appendages ≤ 4). In the body block at lines 981-1005, branch `if (m.has_body_law)` before today's code, with the same operation order as the GDScript mirror. Cost: N 12 about 1 kflop, under 2 µs (FWU-41 §9).
2. **Decoder** ([nk_kernel.cpp:263-264, 438-456](../../../research/native-kernel/src/nk_kernel.cpp)): accept `body` in the surfaces key list; decode rows, ranges and refusals (mixing with the four old keys, fewer than 3 stations, x not increasing, negative sizes, |z_w| > 1.5, r/b outside [0, 0.5]).
3. **Parity oracles.** [oracle.gd:913-918](../../../research/native-kernel/oracle.gd) already samples |β| > 30°: 20 % of cases at α, β ∈ ±0.6 rad and 20 % at uniformly random flow directions, with rates up to ±30 rad/s. Only two body variants exist (lines 955-956, built at 1110-1119), so add `variant_body_law` (Extra and Stik stations, a high and a low wing, one appendage). [wake_spatial_oracle.gd:68-71](../../../research/native-kernel/wake_spatial_oracle.gd) draws u −25…40, v ±4 and w ±6 m/s: large β only near u ≈ 0. It needs no body variant, but it is not large-sideslip evidence.
4. **GDScript mirror and loader:** [aero.gd:728-747](../../../app/physics/aero.gd) (same branch), [aircraft_data.gd:2926-2958](../../../app/physics/aircraft_data.gd) (block, refusals) and the identities at 3012-3025 (geometric parts plus residuals); schema, contract and registry; Workshop scale (stations × s; r/b, z_w, Cc unchanged).
5. **Tests:** a new `test_slender_body.gd` with the §6 known answers; `test_body_side_force`, `test_body_crossflow_position` and both regime tests (the lateral one samples a few degrees of β, [test_lateral_regime_consistency.gd:146-164](../../../app/tests/test_lateral_regime_consistency.gd): closure only). `test_body_side_force.gd` samples β to ±60° and asserts a knife-edge capability (fuselage plus fin |CY| > W/(qS) at β 25° and 0.8 Vmax, controls neutral, [lines 67, 108-112](../../../app/tests/test_body_side_force.gd)). That is a design threshold that a physical Stik may fail (§7), and it must be revisited, not tuned to pass. The **gate gap**: no test checks loads at |β| > 20° against measured answers; the native oracle checks parity there, not physics.

## 9. Risks and what is not established

**Risks.**
1. **The law does not produce the owners' knife-edge, and must not be tuned until it does.** The evidence puts the missing 0.1-0.3 W in rudder throw and authority, appendage side area and section c_d, not in an unmeasured interference force. Today's Stik knife-edge rides on the oracle's borrowed linear CYb in the 15-25° blend, the band where knife-edge lives. A physical law in the local model alone changes little until the oracle is closed to it. Authored rudder throws (Stik 25°, estimated; Extra 30°, manual high rate) cap the sideslip at about τ·δr_max; 3D throws of 40-45° are common (E) and would change every row of §4.
2. **Double counting.** EXG and F4U `body_cy_beta` already contain DATCOM K_i (FWU-41 §1), so their residual must be computed with K_i inside the geometry. The Stik's `body_cn_beta` carries fin efficiency (−0.040). Stations must start behind the spinner: the disc's normal force is the propeller's. Appendages must not duplicate station heights.
3. **Section judgement and Reynolds number.** c_d spans 0.95-2.0 with r/b. Between a box and a round section (Extra turtle deck, cowl) the class is a judgement, and the afterbody law fits Letko F2 or F1, not both (FWU-41 §4: moments +38 %). Large round bodies in spins (P-51, jet) approach the circle's transition at 4·10⁵, where c_d falls to about 0.3.

**Not established.**
- No wing-on body data beyond β 20°, and none at RC Reynolds numbers with a high or low wing above 5°.
- No measured level knife-edge trim (sideslip, rudder, speed, power) for any full-size or RC aerobat. Selig's ShowTime 50 numbers are simulation; his drag curve and segment reference area are not published.
- Whether TN 785's CY′ is wind- or body-axis.
- The printed DATCOM figure: K_i comes from the Digital DATCOM code.
- Hoerner, *Fluid-Dynamic Lift*, was not obtained.
- The real rudder throws flown in knife-edge.
- The reduced model's drag and slipstream (E), which is why §4 gives lift fractions, not sink rates.

## Sources

Local library ([registry](../flight-dynamics/rc-aero-data-sources.md), `references/rc-aero-data/`): Letko & Williams NACA TN 3551 (1955); Polhamus NASA TR R-29 (1959); Polhamus NASA CR-3809 (1984, Reynolds effects, not used numerically); Selig AIAA 2010-7635; Selig J. Aircraft 2014. Retrieved 2026-12-17 into scratch only. The registry's manifest is maintained with the library, so these files are not added there:

| Source | URL | sha256 |
| --- | --- | --- |
| House & Wallace, NACA Report 705 (1941), wing-fuselage interference on lateral stability | pdas.com/refs/rep705.pdf | d403371f3a101f6a32ef82943ef30c967a56e134ca41335de3c139a5de4b7ead |
| Recant & Wallace, NACA TN 825 (1941), wing position on a circular fuselage | ntrs.nasa.gov citation 19930081537 | 92c49e81954fb872e27f524fac86e23e6e497032f6c3b861b3b92bafe6e9d0e3 |
| NACA TN 785 (1940), fuselage stability in yaw, ψ −10…60° | ntrs.nasa.gov citation 19930081581 | 79e13d6df5287be29c8011424bd02fb2ea3096e8cd1b61a4c9e07a0a9e9b928e |
| Winter, NACA TM 798 (1936), plates of short span | ntrs.nasa.gov citation 19930094619 | 4e34ec9a717768e915974959b0287db61c454a93523c15dfee905ac669be4eb3 |
| Ortiz, Rival & Wood, Energies 8:2438 (2015), small-AR flat plates to 90° | mdpi.com (Energies 2015, 8(4), 2438) | b3f9f9880e6047589f039366c4e78df452d033b84f35d6c3756391f60c3067e8 |
| Digital DATCOM source (SUBLAT, K_i fit) | pdas.com/packages/datcom.zip | 32c4a87fe5b1311b8136cccca33d17f692878503b1f42be116389cb3912a7042 |
| Selig, J. Aircraft 2014 (copy of the registered file) | m-selig.web.engr.illinois.edu | bc07a5fba447ccab8b28962983046210fa211c29611a9f8c81ece954c5c7ecf7 |

## Reproduction

From the repository root (stdlib; ~60 s):

```sh
D=research/fixed-wing-unification/fwu41
python3 $D/knife_edge.py      # section 4: models A-D, full rudder and level trim
python3 $D/knife_edge.py cp   # section 5: law C side force, centre of pressure, small-angle closure
python3 $D/letko_validate.py 0.15 0.6 4 14   # FWU-41 section 4 (Letko F2 known answer)
```
