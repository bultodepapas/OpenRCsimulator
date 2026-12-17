# FWU-41 slender-body fuselage law: design study (2026-12-17)

Design record for step FWU-41 of the [fleet plan](../../plans/fixed-wing-physics-unification.md). It proposes one fuselage law for both regimes, checks it against fuselage-alone wind-tunnel data and predicts what it does on the four blocked adopters. No file under `app/`, no generator and no aircraft data changed; nothing ran in Godot. Prototypes are pure Python (see [Reproduction](#reproduction)).

Labels: **F** repository file (cited), **C** computed by a prototype (named), **L** literature (cited; "(from memory)" when not re-read), **E** estimate.

## 1. Today's fuselage terms

Sign conventions (F, [aero.gd:263-272](../../../app/physics/aero.gd), [FWU-25 record](FWU-25-crossflow-position.md#sign-convention-verified)): body axes forward/right/down; `v_air` = (u, v, w) is the airplane's velocity through the air, so β > 0 means v > 0 (wind from the right); LE-frame points [x_aft, y_right, z_up] become CG arms `(−(x−x_cg), y, −(z−z_cg))`. Moments are about the live CG.

| Term (local law, [aero.gd:709-748](../../../app/physics/aero.gd)) | Form | Velocity | Fade | In the oracle |
| --- | --- | --- | --- | --- |
| `body_cn_beta` | yaw couple `½ρSb·Cnβ_B·u·v` | CG `v_air` (lines 456-459): no ω×r | `1 − sideslip_weight(β)`, smoothstep over b1→b2 ([aero.gd:55-56](../../../app/physics/aero.gd)) | inside `Cnb`; identity `Cnb = fin + body_cn_beta` always ([aircraft_data.gd:3015-3016](../../../app/physics/aircraft_data.gd)) |
| `wing_body_cl_beta` | roll couple, same form | CG | same fade | inside `Clb` (line 3017-3018) |
| `body_cy_beta` | `½ρS·CYβ_B·max(u,0)·v` at the ARP | CG | none | `CYb = −fin + body_cy_beta` when present (line 3019-3020) |
| `body_crossflow_area` A | `−½ρA·√(v²+w²)·v`, at the ARP or at `body_crossflow_position` | CG | none | not in any identity; slope `−½ρA·|w|·V` at α ≠ 0 |

Consequences (F): no body term sees ω×r, so the body has no CYr, Cnr, Cmq; nothing acts in the pitch plane (the local law's pitch-plane fuselage effect is only the ARP placement, i.e. the wing-body aerodynamic centre, e.g. `x_arp = x_ac_w − dx_f` in `research/extra-300/ex05/derive_physics.py:210`); the blend `lerp(global, local, w)` ([aero.gd:1046-1058](../../../app/physics/aero.gd)) hands the body terms over only through `local_flow_weight`, which includes `sideslip_weight` ([aero.gd:860](../../../app/physics/aero.gd)). The native mirror is [nk_aero.hpp:981-1005](../../../research/native-kernel/src/nk_aero.hpp). Other readers of the keys: Creator packages ([packages.gd:203, 404-463](../../../app/workshop/creator/packages.gd)) and the Workshop scale ([compiler.gd:291](../../../app/workshop/compiler.gd)).

What the authored keys contain (F unless marked):

| Aircraft | `body_cy_beta` | `body_cn_beta` | Meaning |
| --- | --- | --- | --- |
| Stik 61FX | −0.2388 | −0.0532 | CY: residual of the borrowed CYb (6.8× slender-body, [witness](FWU-stik-61fx-witness.md)); Cn: (0.684 − 1)·0.1274 fin efficiency **−0.040** + Raymer body −0.013 ([D10-R2 §5](../flight-dynamics/stik-lateral-directional-2026-10-18/README.md)) |
| Basic Stik and other Stiks | – | −0.0532 | as above |
| EXG; EXE, BG, GTP | −0.124; −0.183, −0.183, −0.164 | – | DATCOM −2·K_i·S0/S (EXG); EXE lineage residuals |
| P-51 | −0.136 | −0.0829 | Cn calibrated to rudder per sideslip ([audit](2026-12-16-fleet-audit.md)) |
| F4U | −0.193 | −0.0292 | DATCOM body, "NOT calibrated" (`F4U-07/derive_physics.py:587`) |
| Jet, TL, X99 | −0.195, −0.150, −0.154 | – (jet: −0.0449 qualified, [left out](FWU-jet-first-landing.md#m5-body_cn_beta-fwu-41-qualified-and-left-out)) | residuals / estimates |

So today's keys are not one quantity: some are body physics, some are closure residuals of borrowed oracles, one carries a fin efficiency. The law below keeps that distinction explicit.

## 2. The law (`slender-body-v1`)

Fuselage = stations k = 0…N (nose first, LE frame: x_k, z_k, height h_k, width d_k), N segments. Per segment i (k → k+1) with arm r_i, local velocity V_i = v_air + ω×r_i = (u_i, v_i, w_i), station velocities v_k, w_k likewise, c_i = √(v_i² + w_i²), s_i = c_i/|V_i|:

```
Ay_k = π/4·h_k²,  Az_k = π/4·d_k²                         (apparent-mass areas; lateral uses height)
g_i  = √((1 + |u_i|/|V_i|)/2)  = cos(θ_i/2)                 (Jorgensen; g = 1 at |V_i| = 0)
e_i  = 1 if the section grows in the flow direction, else η(s_i) = η0 + (η1 − η0)·smoothstep((s_i − sin4°)/(sin14° − sin4°))
Fy_i = −ρ·u_i·e_i·g_i·(Ay_{k+1}v_{k+1} − Ay_k v_k)   −  ½ρ·Cc·h̄_i·Δx_i·c_i·v_i
Fz_i = −½ρ·Cc·d̄_i·Δx_i·c_i·w_i·X_i                    (X_i = 0 inside the wing root chord; pitch potential off)
M    = Σ r_i × F_i ,   η0 = 0.15, η1 = 1 (box section) or 0.15 (round section), Cc = η·c_d authored
+ residual (today's forms, at the ARP): ½ρS·CYβ_res·max(u,0)·v  and  ½ρSb·Cnβ_res·u·v·(1 − sideslip_weight(β))
```

Physics: the first Fy term is slender-body (Munk/Jones) loading, `−ρu·∂(A·v_local)/∂ξ`, evaluated as an exact station difference so a yaw rate (v_local = v + r·x) gives its rate terms; e_i is the viscous afterbody (DATCOM's x0 idea, L (from memory)) that recovers toward Jorgensen's full distribution once crossflow separates (Jorgensen NASA TR R-474, L (from memory)); the second term is Allen–Perkins crossflow drag with the **local** velocity, which carries knife-edge, Cnr, CYr and Cmq at incidence and the spin damping. The pitch-plane potential stays off because the ARP already places the wing-body aerodynamic centre (double count otherwise); pitch crossflow acts only on planform outside the wing root chord, which the strips' flat plate already covers.

## 3. Small-angle derivatives (closed form, any reference point; C: matches finite differences to 1e-5 in `fleet.py`)

With x̄_i, h̄z_i the segment arms (x forward, height up) from the reference, Δ(A)_i = A_{k+1} − A_k, Δ(Ax)_i = A_{k+1}x_{k+1} − A_k x_k, e_i at θ = 0 (η0), Σ_h = Σ h̄_i Δx_i x̄_i^n, Σ_d likewise on exposed segments:

| Derivative | Potential part | Viscous part (zero at α = 0) |
| --- | --- | --- |
| CYβ | −(2/S)·Σ e_i Δ(Ay)_i | −Cc·|sin α|·S_side/S |
| Cnβ | −(2/(Sb))·Σ e_i Δ(Ay)_i x̄_i | −Cc·|sin α|·Σ_h(n=1)/(Sb) |
| Clβ | −(2/(Sb))·Σ e_i Δ(Ay)_i h̄z_i | −Cc·|sin α|·Σ h̄ Δx h̄z/(Sb) |
| CYr | −(4/(Sb))·Σ e_i Δ(Ay·x)_i | −(2Cc·|sin α|/(Sb))·Σ_h(n=1) |
| Cnr | −(4/(Sb²))·Σ e_i Δ(Ay·x)_i x̄_i | −(2Cc·|sin α|/(Sb²))·Σ_h(n=2) |
| CLα, Cmα, Cmq (pitch) | 0 (potential off; the ARP carries it) | 2Cc·|sin α|·S_plan,exp/S; −2Cc·|sin α|·Σ_d(n=1)/(Sc); −(4Cc·|sin α|/(Sc²))·Σ_d(n=2) |

Closed-body check: with e ≡ 1 and A_0 = A_N = 0 the potential force vanishes and the couple is Munk's −2·Vol_y/(Sb) (L). The rate potential terms vanish about the apparent-volume centroid, so at α = 0 the body's Cnr comes only from the afterbody loss (e < 1).

## 4. Validation against fuselage-alone data (Letko & Williams, NACA TN 3551)

Bodies F1 circular, F2 square round-cornered, F3 deep, F4 shallow; 45 in long, 823 in³, S 324 in², b 36 in, c̄ 9.19 in, moment centre 23.98 in from the nose (tables I-II, fig. 5; [source list](../flight-dynamics/rc-aero-data-sources.md)). Measured values read by me from fig. 19a (α 0) and fig. 8a (±0.0002/deg and ±0.01, E). Law: η0 0.15, ramp 4→14°, Cc 0.6, pitch potential **on** (body alone). C: `letko_validate.py`.

| Body | CYβ /deg meas → law | Cnβ /deg meas → law | Cmα /deg meas → law |
| --- | --- | --- | --- |
| F1 circle | −0.0028 → −0.0027 (−4 %) | −0.0013 → −0.0014 (+8 %) | 0.0065 → 0.0056 (−14 %) |
| F2 square | −0.0015 → −0.0022 (+47 %) | −0.0014 → −0.0012 (−14 %) | 0.0070 → 0.0045 (−36 %) |
| F3 deep | −0.0037 → −0.0040 (+8 %) | −0.0026 → −0.0021 (−19 %) | 0.0045 → 0.0025 (−44 %) |
| F4 shallow | −0.0015 → −0.0012 (−20 %) | −0.0009 → −0.0006 (−33 %) | 0.0110 → 0.0082 (−25 %) |

Large angle, F2 per side area (the D10-R2 numbers, F), and Cm (S·c̄):

| α | 16° | 20° | 24° | 28° | 32° |
| --- | --- | --- | --- | --- | --- |
| CN meas | 0.047 | 0.089 | 0.127 | 0.164 | 0.199 |
| law, Cc 0.6 / Cc 0.91 (fleet value) | 0.062 / 0.085 | 0.090 / 0.126 | 0.122 / 0.173 | 0.157 / 0.226 | 0.195 / 0.282 |
| law without the ramp (η 0.15 throughout), Cc 0.6 | 0.103 | 0.139 | 0.179 | 0.220 | 0.263 |
| F2 Cm meas / law (ramp) | 0.100 / 0.097 | 0.120 / 0.117 | 0.145 / 0.135 | 0.165 / 0.150 | 0.180 / 0.162 |
| F1 Cm meas / law (ramp) / law (no ramp) | 0.090 / 0.120 / 0.085 | 0.100 / 0.145 / 0.103 | 0.110 / 0.167 / 0.119 | 0.130 / 0.185 / 0.132 | 0.145 / 0.200 / 0.143 |

Misfit, stated plainly: small-angle derivatives within −33…+47 % (deep/shallow h² scaling confirmed in sign and order); the square body's CN at 20-32° within 5 % only with the ramp and Cc 0.6; the fleet's Cc 0.91 (0.65 × 1.4) is 42-81 % high against this body at its Reynolds number (crossflow Re ≈ 1-2·10⁵, E). The circle's moment at large α fits only **without** the ramp (−1…+3 %; ramp +38 %), the square's only **with** it (−10 %). One afterbody law does not fit both sections; hence η1 by section class. Pitch-plane Cmα is low by 14-44 %, another reason to leave the pitch potential to the ARP. No body-alone rate (Cnr, Cmq) data is in the local library; damping is unvalidated.

## 5. Fleet numbers (C: `fleet.py`, `analysis.py`; real inventory CG, e.g. 61FX [0.0990, 0, 0.0004] m as the witness record)

Station tables exist for the Stik, Extra 300S, P-51, F4U, jet and Turbo Lumber (`assets/aircraft/*/geometry*.json`); each was shifted rigidly onto its generator's side-area centroid. Side areas match the generators exactly (Extra, jet, TL) or within 1.2 % (Stik 0.0822 against 0.0814 m² with a zero-area station 20 mm ahead of the firewall; F4U with one at the cowl front); the P-51 table lacks the belly scoop (−8.6 %), so its η·c_d is set to 1.00 to keep the authored crossflow area. EXE, BG, GTP and X99 have only an area (and X99 a centroid): their rows use an estimated box of L/h 6.7 (X99: 0.79 × 0.10 m) and are **E**.

| Aircraft | CYβ geom / key | Cnβ geom (CG, α 0) / key | Residual CYβ, Cnβ (ARP) | Body Cnr α 0 / α 8° | Oracle Cnr | Body Cmq α 8° / oracle |
| --- | --- | --- | --- | --- | --- | --- |
| Stik 61FX | −0.034 / −0.239 | −0.0065 / −0.0532 | −0.205, −0.047 | −0.0013 / −0.0024 | −0.136 | −0.11 / −8.08 |
| Extra 300S | −0.149 / −0.124 | −0.0072 / – | +0.025, +0.006 | −0.0104 / −0.0110 | −0.183 | −0.17 / −9.56 |
| EXE, BG (E) | −0.078 / −0.183 | −0.031 / – | −0.105, +0.029 | −0.009 / −0.010 | −0.194, −0.198 | −0.18 / −11.6, −11.8 |
| GTP (E) | −0.086 / −0.164 | −0.029 / – | −0.078, +0.028 | −0.007 / −0.008 | −0.088 | −0.30 / −11.1 |
| P-51 | −0.131 / −0.136 | −0.029 / −0.083 | −0.005, −0.056 | −0.0076 / −0.0077 | −0.159 | −0.25 / −9.04 |
| F4U | −0.186 / −0.193 | −0.019 / −0.029 | −0.008, −0.015 | −0.0090 / −0.0061 | −0.098 | −0.24 / −10.96 |
| Jet | −0.135 / −0.195 | −0.072 / – | −0.060, +0.071 | −0.037 / −0.046 | −0.144 | −0.80 / −8.17 |
| Turbo Lumber | −0.159 / −0.150 | −0.017 / – | +0.009, +0.017 | −0.0017 / −0.0010 | −0.058 | −0.19 / −12.81 |
| MoonRunner (E) | −0.018 / −0.154 | −0.004 / – | −0.137, +0.004 | −0.0007 / −0.0009 | −0.107 | −0.01 / −0.82 |

Findings: where a key came from DATCOM-type body geometry (EXG, P-51, F4U, TL) the station law reproduces CYβ within −4…+20 %. Where it is a residual (Stik, jet, X99, EXE lineage) the physical body is 1.4-9 times smaller. The body's yaw damping is small everywhere except the long-nosed jet (25-32 % of its oracle Cnr); body Cmq is ≤ 3 % except the jet (10 %).

Body side force and yaw about the CG against sideslip (α 0, 20 m/s, CY/(qS), Cn/(qSb)), today's law → proposed law (box class; geometric part + residual in today's forms):

| Aircraft | CY β 10° | CY β 20° | CY β 40° | CY β 60° | CY β 90° | Cn β 20° | Cn β 40° |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Stik 61FX | −0.046 → −0.042 | −0.095 → −0.085 | −0.183 → −0.168 | −0.223 → −0.209 | −0.159 (=) | −0.0070 → −0.0105 | +0.0069 → +0.0003 |
| Extra 300S | −0.031 → −0.017 | −0.078 → −0.036 | −0.196 → −0.131 | −0.299 → −0.241 | −0.327 (=) | −0.0005 → −0.0076 | −0.0013 → −0.0029 |
| EXE / BG (E) | −0.042 → −0.033 | −0.101 → −0.076 | −0.238 → −0.199 | −0.347 → −0.313 | −0.357 (=) | −0.002 → −0.012 | −0.005 → −0.028 |
| P-51 | −0.037 → −0.023 | −0.098 → −0.058 (round: −0.098) | −0.260 → −0.198 | −0.408 → −0.354 | −0.466 (=) | −0.0079 → −0.0264 | +0.0209 → −0.0123 |
| F4U | −0.045 → −0.024 | −0.107 → −0.048 (round: −0.106) | −0.255 → −0.164 | −0.373 → −0.294 | −0.386 (=) | +0.0002 → −0.0199 | +0.0207 → −0.0124 |
| Jet | −0.049 → −0.036 | −0.124 → −0.085 (round: −0.123) | −0.313 → −0.253 | −0.478 → −0.425 | −0.525 (=) | −0.0069 → −0.0227 | −0.0227 → −0.0624 |
| Turbo Lumber | −0.036 → −0.018 | −0.087 → −0.036 | −0.210 → −0.132 | −0.312 → −0.243 | −0.329 (=) | +0.0039 → −0.0091 | +0.0141 → −0.0088 |
| MoonRunner (E) | −0.029 → −0.027 | −0.059 → −0.053 | −0.107 → −0.099 | −0.124 → −0.116 | −0.076 (=) | −0.0005 → −0.0018 | −0.0013 → −0.0043 |

At 90° the two laws are identical by construction. In between, the proposed law has less side force (Letko: a body alone does not extrapolate its small-angle slope) and keeps the destabilising Munk couple to large β where today's couple has faded at 25°.

## 6. The four adopters

**Ugly Stik (spiral).** Linear 4×4 lateral modes, oracle derivatives transferred to the CG exactly as [aero.gd:263-272](../../../app/physics/aero.gd) does, full-tank inventory m 3.029 kg, Ixx 0.116, Izz 0.473, Ixz −0.0075 kg·m² (C: `spiral.py`). The linear model reproduces the shipped start-speed spiral (halves in 19.6 s against the card's 18.7 s, F witness).

| Case (Clβ, Cnr about the CG) | 1.3 Vs, 12.7 m/s | start, 20 m/s | 0.8 Vmax, 30.4 m/s (E) |
| --- | --- | --- | --- |
| Shipped (−0.079, −0.135) | halves 208 s | halves 19.6 s | halves 20.3 s |
| W1 (−0.0565) | **doubles 10.4 s** | doubles 54.6 s | halves 815 s |
| Card, W1 with W2-W4 (F witness record) | doubles 7.9 s | doubles 29.4 s | doubles 119 s |
| W1 + this law's body damping (ΔCnr −0.0024) | doubles 11.0 s | doubles 67.2 s | halves 280 s |
| W1 + ΔCnr −0.022 (Cnr −0.157): criterion met | doubles 20 s | stable | stable |
| W1 + Cnr −0.17 (25e identified, unscaled; tail volumes differ, E) | doubles 37.7 s | halves 33.7 s | halves 29.5 s |
| W1 + Cnβ 0.046 (25e identified) | halves 16.4 s | halves 11.2 s | halves 13.2 s |

Verdict: the fuselage supplies about a tenth of the yaw damping W1 needs; the slender body cannot fix the Stik spiral. The gap is the oracle's directional pair: Cnβ 0.069 against 0.046 identified, of which the body is −0.0065 and the authored "body" couple already carries −0.040 of fin efficiency. It belongs to the D10 fin/Cnβ work (fin sidewash and efficiency as a fin property), not to FWU-41. W1 should keep waiting for that, not for this law.

**Extra 300S (knife-edge).** Body loads about the CG at 22 m/s, β 20°, α 0 (C: `analysis.py`; `old` reproduces the record's +1.14 N·m from M2):

| Variant | Body Fy (N) | Body N (N·m) |
| --- | --- | --- |
| Baseline (crossflow at the ARP) | −11.1 | −0.12 |
| M2 (crossflow at the centroid; made sink 12.8 → 18.2 m/s, F) | −11.1 | +1.02 |
| Complete law, box class (potential −3.09, viscous +1.08) | −5.2 | −1.76 |
| Complete law without the ramp (round class) | −11.0 | +0.80 |

The complete law removes M2's nose-down yaw (opposite sign) but, with the Letko-fitted ramp, halves the body side force at 20°. Prediction: knife-edge sideslip +1-3° at the same saturated rudder and attitude more nose-up than M2; sink not better than the baseline's 12.8 m/s and possibly worse. The owners' sustained knife-edge is not explained by a fuselage alone: Letko's fig. 18 shows the wing roughly doubling the body's side-force slope at α 0 (D10-R2 §7, F), and Selig (2010) models the fuselage as side-lifting segments (L). That interference lift needs its own large-β law (open, §9). **Do not adopt on the Extra before it exists.**

**Jet (spin).** Flat spin at α 76°, descent 14.7 m/s (C: CN 1.2 on the wing, E), N about the CG (N·m) for β −10/0/+10°:

| Yaw rate | Old: M5 couple −0.0449 + crossflow at centroid | Proposed law |
| --- | --- | --- |
| r 0 | +2.01 / 0 / −2.01 | +2.17 / 0 / −2.17 |
| r 2.5 rad/s | +2.01 / 0 / −2.01 | −0.69 / −2.84 / −5.15 |
| r 5.0 rad/s | +2.01 / 0 / −2.01 | −3.60 / −5.84 / −8.38 |

The potential couple is not defeated by the fade: at α 76-85° it is as large as M5's (u·v is small already; cos(θ/2) only ×0.75). What changes is the new anti-spin yaw damping of the long forebody, −5.8 N·m at 5 rad/s (Cnr-equivalent ≈ −0.09, C), 2.7 times the couple at 10° sideslip. Round class gives the same within 5 %. But the jet's geometric Cnβ is −0.072 (C), larger than DATCOM's −0.0449 that broke M5; adopting it in the oracle lowers Cnb 0.202 → about 0.130. The rudder-step roll reversal of M5 came from `wing_body_cl_beta` fading over 15-25° (F), which this law does not touch. Whether spins recover is not established here.

**MoonRunner.** Pod Cnr −0.0007 against the gap −0.091 (strip −0.016 vs flight −0.107, [X8-06](../skywalker-x8/X8-06/README.md)): under 1 %. Its strip Cnr already matches XFLR5/CFD (F), so the gap is not a resolved-geometry term at all (winglets in sidewash, pusher, identification). FWU-41 does not own it; no plan step owns it yet (the X8-06 open item; FWU-40 and FWU-38 are the nearest).

## 7. Data schema and migration

Recommended: a station table, not a lumped form. Lumped forms (area, centroid, gyration radius, one apparent volume) cannot place the potential load: resampling the tables to N equal segments moved Cnβ by −68 % (Stik, N 3) to +94 % (Extra, N 8) and Cnr by up to −50 % (C: `converge.py`); the generators already own the tables.

```
aero.surfaces.body = {
  "law": "slender-body-v1",
  "stations": {value: [[x_aft, z_up, height, width], ...]  (LE frame, nose first, 3-16 rows, y = 0), unit m, kind, source},
  "section": "box" | "round",                                 (selects η1; Letko F2 / F1)
  "crossflow_coefficient": {value: η·c_d, unit "1", kind, source},
  "residual_cy_beta", "residual_cn_beta": {value, unit "1/rad", kind "derived", source}   (range ±1, ±0.5)
}
```

Law constants (η0 0.15, ramp 4-14°, κ 1, pitch potential off) belong to the law version, not to aircraft. With `body` present the loader refuses `body_cy_beta`, `body_cn_beta`, `body_crossflow_area` and `body_crossflow_position`; `wing_body_cl_beta` stays (a wing term). Exact mapping of an existing airplane: `crossflow_coefficient = body_crossflow_area / S_side(stations)`; `residual_cy_beta = body_cy_beta − CYβ_geom(ARP)`; `residual_cn_beta = body_cn_beta − Cnβ_geom(ARP)` (closed forms of §3 at α 0). Small-angle CYβ and Cnβ at α 0 are then equal by construction. The crossflow resultant equals today's force; its point equals the authored centroid only if each segment's force acts at its trapezoid centroid (midpoint rule: 3.4 mm off on the Stik, C). New behaviour: rate derivatives, the distributed crossflow slope at trim α, the large-β potential couple, pitch-plane normal force on the exposed planform, reverse flow. Absent `body` = today's code path byte for byte.

## 8. Closure with the oracle

- **Static.** The identities become `CYb = −fin + CYβ_geom + residual_cy_beta` and `Cnb = fin·arm/b + Cnβ_geom + residual_cn_beta`, geometric parts computed by the loader from the stations (deterministic sums, §3). Generators compute the same sums in their consistency check from serialised values (closure pattern) and never overwrite a borrowed oracle value. A **positive** residual (jet, TL, EXE lineage) means the oracle omits the body: the generator should rebuild `Cnb` as fin + body instead (kind D, oracle change), not author an unphysical stabilising couple.
- **Rates.** No hard identity: oracle Cnr, Cmq may be borrowed or flight-identified (Stik donor, X8). Generators that build their own rate derivatives add the body's α-0 closed forms; others record the difference. `test_regime_consistency`'s Cmq ratios move by ≤ 3 % (10 % on the jet against its 12 % band). `test_lateral_regime_consistency` ratios (CYβ, Clβ, Cnβ at trim α below 4° total incidence) stay within ±0.005 of today's, because the ramp has not started and the crossflow slope keeps its resultant; it should gain a report-only Cnr row.

## 9. Edge cases, cost and interactions

- **Zero airspeed / pure rotation:** potential ∝ u_i, zero when u_i = 0; viscous gives −½ρCc·h·Δx·|r x|·r x (passive, finite); g guarded at |V_i| = 0; no atan2, one division by |V_i| inside g and s, both guarded. **Reverse flow:** e_i swaps ends with sign(u); force continuous, slope jumps at u = 0 (C0); viscous term C1; smoothstep ramp C1. **Station at the CG:** zero arm, no special case. **Large ω:** loads ∝ ω², no clamp; the viscous part is dissipative (F·V_local ≤ 0).
- **Cost (E):** per segment about 60 flops, 3 √, 2 ÷, plus N+1 station velocities. N = 12: about 0.9 kflop; native well under 2 µs, GDScript reference about 30-80 µs per local evaluation. Recommend N ≤ 12 non-uniform stations chosen by the generator with a check that CYβ, Cnβ, Cnr, S_side and centroid stay within 2 % of the full table.
- **Interactions:** fin sidewash/efficiency is a fin property (the Stik's −0.040 sits in `body_cn_beta` today; move it to the fin in its own step); `wing_body_cl_beta` unchanged; propeller normal force acts at the disc, stations start behind the spinner, no overlap; slipstream on the forebody ignored (cruise q ratio ≈ 1.2-1.5, but up to ×10 at 5 m/s, E: a hover/torque-roll limitation owned by the wake steps); ground effect none; crash/contact system none.

## 10. Decision material

**Law** (§2, ≤ 15 lines): station-integrated slender-body loading with local velocity and Jorgensen fade, afterbody recovery η0 0.15 → η1 by section over 4-14° crossflow angle, Allen–Perkins crossflow in both planes with local velocity (pitch on exposed planform only), plus residual derivatives in today's forms. **Schema:** §7.

**Implementation steps**

| Step | Kind | Content | Must pass |
| --- | --- | --- | --- |
| FWU-41a | S | One body helper for today's terms in GDScript and C++, same operation order | same-backend bytes, native oracle bytes, goldens, card at zero tolerance, tick cost (Stik, P-51) |
| FWU-41b | L + A | `slender-body-v1` behind `aero.surfaces.body`: loader precompute, identities, refusals (mixed keys, < 3 stations, x not increasing, negative size, y ≠ 0), schema/contract/registry, native mirror, Workshop scale (stations × s; Cc unchanged), Creator mapping | absent block byte-identical on 15 files × states (FWU-25 harness); known answers: Letko F2 CN table above ±1e-9, closed forms = finite differences, zero-speed rotation finite and dissipative; 240/480/960 Hz refinement; native oracle; `test_body_side_force`, `test_body_directional`, `test_body_crossflow_position`, both regime tests; new `test_slender_body.gd` |
| FWU-41c… | D | one airplane per packet, order below, written prediction first | plan rule 1 D: exact replay of the preserved baseline, candidate on the same tape, card A/B, identities, tick cost |

**Migration order and written predictions** (donor first; the 61FX is the witness):

1. **Stik 61FX** (structure proof): ratios unchanged ±0.005; spiral (shipped, no W1) and roll within 2 %; knife-edge sink at 50 % power 0.4 → 0.5-2 m/s; body spin damping 0.1-0.2 N·m (C), spin turns and recovery within ±0.1 turn; Cmq ratio within 1 %.
2. **Turbo Lumber** (generator rebuilds Cnb, residual ≈ 0): Cnb −0.017 (−33 %, oracle change); Dutch roll frequency −15…−20 %; knife-edge sink up; rudder-step β peak +20-30 %.
3. **P-51** (keeps its calibrated −0.056 residual): small-angle unchanged; large-β yaw stiffness lower (Cn β 40° +0.021 → −0.012): rudder-step β peak +10-20 %; knife-edge side force at 20° −40 % (box) or unchanged (round; its section is closer to round).
4. **F4U:** as the P-51; generator decides box/round from its sections.
5. **Jet** (oracle Cnb rebuilt to about 0.130, Cnr += −0.037): Dutch roll slower and better damped; spin recovery improved by the body damping (predict recovery in ≤ 1.5 turns); risk of M5's rudder-step reversal until the dihedral fade is reviewed.
6. **Extra 300S and its lineage:** only after the interference side force (risk 1).
7. **MoonRunner:** pod only, no visible change (Cnr −0.0007).
8. **Basic Stik and the other Stiks** with goldens, after the fin-efficiency split.

**Risks.** (1) Knife-edge: a Letko-faithful body loses 10-55 % of today's side force at β 10-60° (box class), contrary to owner reports for aerobatic airplanes; the wing-body interference side lift has no law or data here. (2) Section dependence: the afterbody recovery fits a rounded square or a circle, not both (moment misfit up to +38 %); RC fuselages fall between. (3) Oracle changes: making body Cnβ physical lowers Cnb by 0.017-0.072 on TL and the jet, the change that already broke M5; the new damping and the unchanged dihedral fade decide the outcome, and only a flight card can show it.

**Not established.** Body-alone rate damping data (no Cnr or Cmq measurement in the library; Polhamus NASA CR-3809 warns that rounded sections can be pro-spin at some Reynolds numbers, L (from memory)); crossflow c_d at RC Reynolds numbers (Letko implies η·c_d 0.6 at about 10⁵, the fleet uses 0.91); station tables for EXE, BG, GTP and the X99 pod; Vmax of the 61FX (30.4 m/s assumed); whether the jet recovers from spins; the Stik's Cnβ split between fin efficiency and body beyond the D10-R2 estimate.

## Reproduction

Prototypes (stdlib; numpy only for the eigenvalues in `spiral.py`) are kept in [`research/fixed-wing-unification/fwu41/`](../../../research/fixed-wing-unification/fwu41/). From the repository root:

```sh
D=research/fixed-wing-unification/fwu41
python3 $D/fleet.py          # stations, geometric derivatives, residuals (sections 5, 7)
python3 $D/analysis.py       # knife-edge table, trim-α rates, jet spin, Extra variants (sections 5-6)
python3 $D/spiral.py         # Stik lateral modes (section 6)
python3 $D/converge.py       # segment-count convergence (section 7)
python3 $D/letko_validate.py 0.15 0.6 4 14   # Letko & Williams (section 4); body_law.py holds the law
```
