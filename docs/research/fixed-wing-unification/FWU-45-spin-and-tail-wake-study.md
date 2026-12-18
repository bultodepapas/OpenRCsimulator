# FWU-45 spins and the tail in the wing wake: study against measured spins (2026-12-18)

Design record for step FWU-45 of the [fleet plan](../../plans/fixed-wing-physics-unification.md) ("tail in the wing wake; fin shielding; section moment that fades with separation") and the open D10-R4 spin work ([D10-R4](../flight-dynamics/spin-post-stall-2026-10-19/README.md)). It compares the model's spins with measured RC spins, attributes the gaps with a reduced steady-spin balance and recommends the smallest set of law changes. No file under `app/` or `research/native-kernel/`, no generator, aircraft data or test changed. Godot ran five times read-only (three card runs, two existing `long_spin.gd` probes).

Labels: **F** repository file, **C** computed by a prototype in [`research/fixed-wing-unification/fwu45/`](../../../research/fixed-wing-unification/fwu45/) (script named), **M** measured in a simulator run, **L** literature (report, table or figure), **E** estimate. Signs: body FRD; a right spin has p, r > 0; Ωb/2V uses the total rotation rate unless stated.

## Summary

- **The reference spin is faster and flatter in reduced terms than the repository assumed.** Ragheb & Selig's ω = 0.20 and spin radius use the body yaw rate r as the spin rate (C: their Rs is reproduced exactly by g/(r²·tan(90°+θ)) on all eight rows checked). With the true rate √(p²+r²) = 279–287 °/s, Ωb/2V is 0.34–0.44, not 0.20. Earlier comparisons that matched the model's Ωb/2V ≈ 0.19 against "0.20" compared different quantities.
- **Today the Extra 300S does not spin at all** (M): with full up elevator it holds α 18° and β −20° in a slow spiral, also after 20 s. The Extra 300 EP spirals too. Only the Ugly Stik spins: α 30°, θ −55°, the measured attitude, but at half the Froude-scaled rotation rate and with 35–45 % more sink.
- **Pitch, not yaw, carries the evidence.** At the measured state scaled to the 300S (α 33°, Ωb/2V 0.37), the model has a nose-up surplus of ΔCm ≈ +0.08. Its rotary pitch increment at α 34° is about −0.007 at Ωb/2V 0.3; the FASER rotary balance measures −0.09 (C, L). The yaw residual (+0.01…+0.02) lies inside the uncertainty from the unmeasured sideslip, so the evidence supports no yaw term.
- **The tail in the wing wake is mainly a stall-break and recovery effect, not a spin-attitude effect.** A low or mid stabiliser crosses the separated wing wake near α 7–15°, loses 10–40 % of its dynamic pressure at α 15–20° and lies below the wake at spin α. At spin α it is the upper fin and the rudder that sit in the wing wake and in the stabiliser's wake: about 50 % of the 300S's rudder recovery moment is lost (C).
- **Recommended, in order:** (1) adopt the designed FWU-41 body law (local velocity). (2) Add one upstream-wake factor on tail pieces: the separated wing-wake deficit plus the TP-1009 stabiliser band on the fin. (3) Fade `wing_cm_ac` with separation; no airplane carries it yet. (4) Measure before modelling the rotary nose-down pitch.

## 1. Measured spins (question 1)

**UIUC Aero Testbed, 35 % Extra 260** (L, Ragheb & Selig 2013, AIAA 2013-2806, tables 1, 3, 6, figs. 9–11). 17.01 kg, b 2.667 m, S 1.312 m², Ixx/Iyy/Izz 1.53/4.86/6.06 kg·m², μ 3.97. Low rates: elevator ±14°, rudder ±29°. Forced spins with all controls pro-spin. Recovery: release all controls, then a gentle idle pull-out. Derived columns from [`reference_spins.py`](../../../research/fixed-wing-unification/fwu45/reference_spins.py) (C):

| Spin (table 6) | φ (°) | θ (°) | p, r (°/s) | V_z (m/s) | Ω (°/s), s/turn | α = 90°+θ (E) | Ωb/2V (V_z … V from Re) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Baseline left ×3, power off | 0.2–1.0 | −55.8…−57.4 (σ 3–5) | 233–238, 150–159 | 14.8–15.9 | 279–286, 1.26–1.29 | 32.6–34.2 | 0.41–0.44 … 0.34–0.37 |
| Baseline right | −1.3 | −56.7 | 240, 158 | 16.8 | 287, 1.25 | 33.3 | 0.40 … 0.34 |
| High rates (±46°, ±40°) | −11.2 | −48.1 | 135, 119 | 14.2 | 180, 2.00 | 41.9 | 0.29 … 0.14 |
| Power T2 | −12.3 | −59.7 | 264, 153 | 19.6 | 305, 1.18 | 30.3 | 0.36 … 0.30 |
| Pro-spin ailerons | −60.6 | −59.1 | 355, 101 | 25.4 | 369, 0.98 | (bank 61°) | 0.34 … 0.27 |
| Cross ailerons | 13.1 | −46.4 | 187, 175 | 14.0 | 256, 1.41 | 43.6 | 0.43 … 0.39 |

- **Scatter.** Over the four baseline spins: θ ±0.8°, Ω ±1.5 %, V_z 14.8–16.8 m/s (±6 %).
- **Rotation axis.** atan(p/r) equals −θ within 0.4° on every row, so the rotation axis is vertical with the wings level.
- **Not measured.** α and β: the pitot is limited to 20° of flow angle and the plotted IMU α is wind-contaminated with an undefined sign (L, fig. 9). Spin radius: the 2 m printed in the paper is an artefact of using r.
- **α depends on the helix angle (E).** A vertical descent gives α ≈ 33°. With V ≈ 18–20 m/s from the printed Reynolds number, the path is about 30° from vertical and α is uncertain by that much.
- **Recovery** (L, fig. 9, E from the trace). After the controls are released, r falls from 150 °/s to 0 in about 1.5–2 s, roughly 0.5–1 turn. The aggravated spin takes 1–1.5 turns, plus 2.5 turns with T1 power (text, p. 15).
- **FASER Ultra Stick 120** (L, Owens/Denham 2016, table 2): α 30°, β 5°, V 30.5 m/s, Ω 250 °/s, Ωb/2V 0.14. This is a video-corrected estimate with a saturated roll gyro. Its implied vertical-force coefficient is 0.20, which is inconsistent with any stalled-wing drag (E). It is qualitative only. Its own rotary-balance prediction found no equilibrium (L, p. 15).

**Scaling to the fleet (C).** The 300S has the same relative density (μ 4.00 against 3.97). Froude scaling at equal force coefficients gives V × 0.783 and Ω × 1.285 (Stik: × 0.691 and × 1.210). The baseline then becomes 359–369 °/s (0.98–1.00 s/turn) and a sink of 11.6–13.2 m/s for the 300S; 338–347 °/s (1.04–1.06 s/turn) and 10.2–11.6 m/s for the Stik.

**Inertia** does not scale and is not the main difference. From the inventory ([`fwu41/fleet.py`](../../../research/fixed-wing-unification/fwu41/fleet.py)), I/(m·b²) is 0.0167/0.0311/0.0453 for the 300S against 0.0126/0.0402/0.0501 for the 260. The inertial nose-up term (Izz−Ixx)/(m·b²) is 0.029 against 0.037. Transplanting the 260's ratios into the reduced model *raises* the 300S's pitch surplus at the measured state from +0.08 to +0.18 (C, `spin_balance.py --inertia-of-extra260`). Scale alone would make the 300S spin steeper than the 260, not flatter. The card's full throws (elevator 23.9°, rudder 30°) lie between the 260's low and high rates.

## 2. The model's spins today (question 2)

Card `ft-card-v5`, `run.py --only trim_sweep,stall_power_off,spin --diagnostics`, tree at c6f085d7ef/1a4b4ec35b with unrelated airship edits (M). The window is 4.0–6.25 s ([`spin_state.py`](../../../research/flight-test/spin_state.py)). The card flies the GDScript session loop, so these are reference-backend results. "15–20 s" rows come from [`long_spin.gd`](../../../research/flight-dynamics/spin-post-stall/long_spin.gd) with `--hold=20` (right spin).

| Airplane (side) | Card verdict | α (°) | \|β\| (°) | Ω (°/s), s/turn | θ (°) | Sink (m/s) | Recovery turns (card) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Extra 300S (R / L) | spiral, no spin | 18.0 / 17.8 | 21.6 / 21.3 | 76 / 79; 7.9 / 5.9 | +12 / +5 | 2.4 / 5.1 | 0.07 / 0.06 |
| Extra 300S, 15–20 s | steady spiral | 18.2 | 20.4 | 28 | −12 | 12.7 | – |
| Extra 300 EP (R / L) | spiral, max α 71–77 | 24.7 / 42.3 | 28 / 26 | 56 / 79 | −7 / −10 | 9.2 / 8.2 | 0.22 / 0.19 |
| Ugly Stik (R / L) | spin | 32.5 / 30.1 | 14.5 / 12.9 | 172 / 188; 2.19 / 2.05 | −54 / −57 | 15.1 / 14.9 | 0.17 / 0.24 |
| Ugly Stik, 15–20 s | steady spin | 29.8 | 14.3 | 183 (p 158, r 93), 1.97 | −55 | 15.1 | – |
| 260 baseline scaled to each | spin | ≈ 33 (E) | – | 300S 359–369; Stik 338–347 | −56…−57 | 300S 11.6–13.2; Stik 10.2–11.6 | 0.5–1 (neutral) |

- **Extra 300S.** Full up elevator holds α at only 18–19°. That is the full-up trim α: the reduced model's static Cm with full up crosses zero at α ≈ 21° (C). The snap entry (p 112 °/s at 1 s) dies out. The card records that rudder sideslip alone (fin angle ≈ 0 at β −20°) keeps a slipping spiral.
- **Stik.** Its spin has the measured attitude but rotates at half the scaled rate. Its Ωb/2V is 0.16, against 0.34–0.44.
- **Card recovery** (opposite rudder, half forward stick) takes 0.06–0.24 turns on every airplane, against 0.5–1 turn measured with neutral controls. Today's rudder and elevator are too powerful at spin α (§5).

## 3. What the code carries (F)

| Behaviour | Where | State |
| --- | --- | --- |
| Wing: 3 equal-area strips per side, flow v + ω×r at the ARP chord point | [aero.gd:20](../../../app/physics/aero.gd), [aero.gd:525-536](../../../app/physics/aero.gd), [aircraft_data.gd:873](../../../app/physics/aircraft_data.gd) | α varies along the span with p·y and r·y; no spanwise flow |
| Post-stall section | `wing_polar` [aero.gd:565-569](../../../app/physics/aero.gd), [wing_polar.gd:86-107](../../../app/physics/wing_polar.gd); legacy flat-plate blend [aero.gd:563-564](../../../app/physics/aero.gd); `spanwise_progression` [aircraft_data.gd:2703-2719](../../../app/physics/aircraft_data.gd) | quasi-steady, no separation lag (D8b-R2d) |
| Separated force point | `wing_separated_force_offset` [aero.gd:641-648](../../../app/physics/aero.gd) (300S 0.25, Gasser) | pitch only |
| Section moment | `wing_cm_ac` [aero.gd:638-640](../../../app/physics/aero.gd) | **does not fade with separation**; no airplane carries it |
| Horizontal tail | free tail [aero.gd:813-817](../../../app/physics/aero.gd), downwash `atan2(k·wake, V)` [aero.gd:304-305](../../../app/physics/aero.gd), wake = mean(Vp·CL) [aero.gd:612, 687-689](../../../app/physics/aero.gd), split camber [aero.gd:413-420, 822](../../../app/physics/aero.gd) | single point; flow is free stream + ω×r + downwash |
| Fin | legacy surface [aero.gd:819-826](../../../app/physics/aero.gd), loads [aero.gd:282-299](../../../app/physics/aero.gd) | single point, full dynamic pressure |
| **Wake q-loss, shielding, sidewash at the tail** | – | **absent**: no factor on q anywhere in the tail loop [aero.gd:690-706](../../../app/physics/aero.gd). Confirmed. |
| Body | couples and side force from the ARP velocity [aero.gd:713-747](../../../app/physics/aero.gd) | no rotation in the body velocity, so no body yaw damping in a spin |
| Propeller gyroscopics | rotor inertia inside the rigid body ([aircraft_data.gd:2243-2285](../../../app/physics/aircraft_data.gd)) | present |
| Cruise tail q ratio | folded into generated slopes, e.g. η_h 0.9 ([derive_physics.py:200-202](../../../research/extra-300/ex05/derive_physics.py)) | a runtime factor must not repeat it |

The native mirror has the same blocks: tail law [nk_aero.hpp:467-518](../../../research/native-kernel/src/nk_aero.hpp), strip loop and `wing_cm_ac` and offset at [nk_aero.hpp:776-950](../../../research/native-kernel/src/nk_aero.hpp) (lines 920–928), and the tail loop [nk_aero.hpp:952-975](../../../research/native-kernel/src/nk_aero.hpp).

## 4. Attribution with the reduced steady-spin balance (question 3)

[`spin_model.py`](../../../research/fixed-wing-unification/fwu45/spin_model.py) mirrors `_local_loads` for one airplane file. It uses the file's polar rows, the free tail with camber, the fin and today's body keys. Its rotation is about the velocity vector (zero helix), and the residual is aero − ω×(Iω).

Validation against the runtime's own steady Stik spin (α 29.8°, Ωb/2V 0.158, β −14.3°): residual Cm +0.002 and Cn +0.003, so pitch and yaw balance (C, `measured_state.py jensen_ugly_stik_60 30 0.155 -14.3`). Its limits:
- roll is unbalanced by −0.021 (the runtime spin oscillates, q 120 °/s peak to peak);
- the vertical force is 0.35 against the runtime's 0.44;
- without the induced map, Clp at α ≤ 10° is about 40 % high.

Residuals at the measured state scaled to the 300S (α 33°, Ωb/2V 0.37, β −14°, full card throws; [`measured_state.py`](../../../research/fixed-wing-unification/fwu45/measured_state.py), C). Equilibrium needs all three moment residuals at zero:

| Terms | Cl | Cm | Cn | C_vert → sink (m/s) | q at fin | ΔCn, rudder reversed | ΔCm, stick to ½ forward |
| --- | --- | --- | --- | --- | --- | --- | --- |
| today | −0.003 | **+0.083** | +0.014 | 0.43 → 17.2 | 1.00 | −0.025 | −0.180 |
| (c) FWU-41 body law | −0.001 | +0.065 | +0.012 | 0.46 → 16.7 | 1.00 | −0.025 | −0.180 |
| (a) wing wake on tail pieces | −0.003 | +0.083 | +0.016 | 0.43 | 0.79 | −0.020 | −0.180 |
| (b) stabiliser band on fin (TP-1009 geometry) | −0.004 | +0.084 | +0.017 | 0.43 | 0.64 | −0.016 | −0.180 |
| (a)+(b) | −0.004 | +0.084 | +0.018 | 0.43 | 0.50 | **−0.013** | −0.180 |
| (e) propeller gyro, idle 2800 rpm, right spin | −0.003 | +0.064 | +0.013 | 0.43 | 1.00 | −0.025 | −0.180 |
| FASER rotary ΔCm (probe, not a law) | −0.003 | −0.043 | +0.014 | 0.43 | 1.00 | −0.025 | −0.180 |
| needed for equilibrium | 0 | 0 | 0 | 0.6–0.85 (measured) | – | – | – |

- **Pitch.** A ΔCm of −0.06…−0.10 is needed at Ωb/2V 0.33–0.43, whichever sideslip balances roll (C). The body law supplies −0.018 and the gyro ±0.019, which changes sign with spin direction (term (d), inertia, is exact in the model). The model's whole rotary pitch increment at α 34° is −0.007 (300S) and −0.006 (Stik) at Ωb/2V 0.3; FASER measures −0.09, and −0.20 at 0.5 (L, 2016 fig. 25; C, [`rotary.py`](../../../research/fixed-wing-unification/fwu45/rotary.py)). With that increment added, pitch balances at α 30–34° for Ωb/2V 0.36–0.45 (C), which brackets the measured 0.34–0.44.
- **The rotary-pitch mechanism is not identified (E).** Rough estimates of three candidates each give at most −0.015: body crossflow with rotation (C, FWU-41 law), the stalled stabiliser's spanwise nonlinearity, and the shift of wing normal force between the inner and outer panels.
- **Yaw.** The residual Cn changes by −0.0015 per degree of β (C). The measured spins did not record β, so ±10° of sideslip spans the gap. The terms that are physically certain at spin α, (a) and (b), are pro-spin: they remove fin damping. The evidence supports no added yaw damping (§6).
- **Vertical force.** At α 33° the model gives C_vert 0.43–0.46, against 0.6–0.85 implied by the measured sink at V between V_z and V_Re. Either α is nearer 40–45° than 33°, or the stalled wing's drag is low. The polar's profile CD at 30–36° is 0.35–0.46. Sheldahl & Klimas's NACA 0012 at Re 0.7·10⁶, scaled by the polar's own CD90 ratio 1.24/1.8, gives 0.39–0.51 (L, SAND80-2114 table 2; C). That is 10–15 % above the polar: a small gap, not a factor of two.
- **Model equilibria** ([`spin_balance.py`](../../../research/fixed-wing-unification/fwu45/spin_balance.py), C, full throws; stable modes):
  - today: α 53–67° at 0.94–1.13 s/turn, never reached in flight (§2);
  - FWU-41 body law: **α 34.5°, Ωb/2V 0.325, 0.94 s/turn, 16.7 m/s**, plus α 45° at 1.27 s/turn;
  - body law + FASER rotary pitch: α 37.8° at 0.80 s/turn;
  - adding (a) and (b): α 63° (flatter).
  - These modes move by 20–30° with single terms: spin modes are as sensitive here as the MoonRunner's 1 % flip.
- **What the split camber did** (C). At the 300S state, up elevator now adds nose-up and keeps α up. Half-forward stick then gives ΔCm −0.18; without the camber the change is −0.07. At the Stik's spin, the camber-free tail gives +0.009, a reversed elevator: forward stick raised the nose. FWU-33 restored the measured sense (more up elevator gives a flatter spin: the 260's high rates reach α 42° against 33°). It also gave the forward stick its recovery power.

## 5. Tail blanketing in numbers (question 4)

**Best-supported wake law** (L, Silverstein & Katzoff, NACA TR 648, eqs. 5–7, p. 22, re-read). Half-width ζ/c = 0.68·√(c_d0·(x/c + 0.15)); centre loss Δq₀/q = 2.42·√c_d0 / (x/c + 0.3); profile Δq/q = Δq₀·cos²(πz/2ζ). The centre follows the trailing vortex sheet, displaced by the downwash.
- **Validity.** Attached wings only, "about 3° to 4° below the stall" (p. 23). The profile integrates to ≈ 0.9·c_d0·c at x/c 3, which is consistent with momentum.
- **No stalled-wing tail survey was obtained.** Extending the law with c_d0 → separated section drag (CD − CD0) and an initial half-width c·sin α/2 is momentum-consistent but unvalidated (E). Expected error ±30 % in depth, ±50 % in width.
- **Fin shielding** (L, Burk et al., NASA TP-1009, app. A and fig. 18, after Neihouse et al., TN 1045). The stabiliser wake is a ±15° band about the relative wind: 30–60° for α' 45° (TDR < 0.019) and 15–45° for α' 30°. It is drawn from the stabiliser's leading edge (upper line) and trailing edge (lower line).
- **Measured pressures** (L, Bowman et al., NASA TP-2939, 1989, pp. 3–5; α 50°, Ωb/2V 0.4). The fin above the stabiliser is *propelling*. Removing the stabiliser raises yaw damping markedly, and the wing makes the tail pressures less favourable. At α 20° the stabiliser has no effect. A q-loss law captures the loss of damping but cannot produce propelling suction.
- **Other models.** Selig's flow-shadow map is semi-empirical, with η_s ≈ 1 below α ≈ 45° and ≈ 0 near 90° for flow from beneath (L, J. Aircraft 51(6) 2014, eqs. 21–22, fig. 14, read from the figure). Ananda & Selig 2016 leave shielding out (L, AIAA 2016-3541, p. 6).

The fleet in these coordinates ([`fleet_tails.py`](../../../research/fixed-wing-unification/fwu45/fleet_tails.py), C). Straight flow, controls neutral, wing source at the root mid-chord; q_fin is the area mean over the generator's fin pieces. Columns:
- **Arm and height** of the stabiliser from the wing's root mid-chord, in root chords;
- **Crosses at** the α where the separated wake centre passes through the stabiliser, before downwash is added;
- **Band** the TP-1009 stabiliser band's share of the fin (`shadow_fraction`) at α 30 / 45 / 60.

| Airplane | Arm, height | Crosses at | q_stab, q_fin at 15° | at 20° | at 30° | at 45° | Band at 30 / 45 / 60 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Ugly Stik, 61FX Stik | 2.26, −0.38 | never (high wing) | 1.00, 0.90 | 1.00, 1.00 | 1.00, 1.00 | 1.00, 1.00 | 0.54 / 0.75 / 0.90 |
| Mega Stick | 1.77, −0.12 | never | 1.00, 0.76 | 1.00, 0.90 | 1.00, 0.98 | 1.00, 1.00 | 0.64 / 0.84 / 1.00 |
| Extra 300S | 1.66, +0.20 | 7° | 0.60, 0.82 | 0.78, 0.71 | 0.98, 0.66 | 1.00, 0.92 | 0.38 / 0.56 / 0.78 |
| Extra 300 EP, Big Gasser | 1.80, +0.26 | 8° | 0.61, 0.83 | 0.89, 0.76 | 1.00, 0.80 | 1.00, 0.97 | 0.51–0.54 / 0.66–0.68 / 0.75–0.79 |
| P-51D | 1.59, +0.38 | 14° | 0.73, 0.96 | 0.58, 0.64 | 0.81, 0.57 | 1.00, 0.90 | 0.69 / 0.96 / 0.94 |
| F4U | 1.74, +0.28 | 9° | 0.60, 0.95 | 0.86, 0.62 | 0.99, 0.43 | 1.00, 0.75 | 0.06 / 0.07 / 0.16 |
| Avanti S (jet) | 1.61, +0.14 | 5° | 0.88, 0.90 | 0.79, 0.54 | 0.94, 0.21 | 1.00, 0.62 | – (no fin pieces) |
| Twin Porter, Turbo Lumber | 2.6–2.8, −0.24…−0.61 | never | 1.00, 0.84–0.96 | 1.00, 0.91–0.98 | 1.00, 0.99–1.00 | 1.00 | Porter –; Lumber 0.50 / 0.86 / 0.95 |

- **Low-wing aerobats** lose 10–40 % of stabiliser dynamic pressure at the stall break (α 15–20°), where entry is decided, but none at spin α. **High wings** never put the stabiliser in the wing wake.
- **At spin α the fin is the blanketed surface:** 20–80 % of its area lies in the wing wake on the low-wing airplanes, and 40–90 % lies in the stabiliser band.
- **The low-wing results vary most** with the wake origin and the downwash, so their uncertainty is largest.

## 6. Yaw and roll damping at spin α (question 5)

FASER oscillatory derivatives (L, Hoe, Owens & Denham, AIAA 2012-4645, figs. 14 and 20, read from the figures; Clp + Clβ̇·sin α and Cnr − Cnβ̇·cos α at k 0.12–0.26) against the reduced model's quasi-steady rates ([`damping.py`](../../../research/fixed-wing-unification/fwu45/damping.py), C):

| α (°) | FASER Clp̄ | Stik Clp | 300S Clp | FASER Cnr̄ | Stik Cnr (with FWU-41 body) | 300S Cnr (with body) |
| --- | --- | --- | --- | --- | --- | --- |
| 0–10 | −0.40 | −0.75 (no induced map; runtime per FWU-38) | −0.52…−0.57 | −0.12 | −0.14 (−0.14) | −0.15…−0.16 (−0.16…−0.17) |
| 15 | −0.42 | **+0.49** | −0.15 | −0.06 (k-dependent) | −0.10 | −0.14 |
| 20 | 0.00 | +0.21 | +0.02 | −0.13 | −0.11 | −0.10 (−0.11) |
| 25–35 | +0.08…+0.17 | −0.24…−0.27 | −0.11…−0.18 | −0.08…−0.11 | −0.11…−0.12 | −0.09…−0.10 (−0.11) |

Rotary balance at α 34° (L, Owens/Denham 2016, figs. 20, 23; C):
- **Roll.** Measured ΔCl is about 0 up to Ωb/2V 0.3 and −0.035 at 0.5. The model gives −0.050 (Stik) and −0.009 (300S) at 0.3.
- **Yaw.** Measured ΔCn is about 0 with neutral controls and −0.008 at 0.3 with pro-spin controls. The model gives −0.016 and −0.007.

**Reading.**
- **Yaw damping.** At spin α the model's yaw damping is within the FASER scatter or above it. The weak yaw damping found on the MoonRunner (strip −0.015 against −0.106 identified) and the Stik is a low-α problem, owned by FWU-38, not FWU-45.
- **Roll damping.** The model over-damps roll from 25° to 40°: the airframe is neutral to mildly propelling, the strips damp. At 15° the legacy blend is far too propelling. This is the D8b-R2d separated-flow lag, not a tail term.

## 7. Recommendations, in priority order

Each item uses one law for every airplane. Absent keys leave every airplane's bytes unchanged, and adoption is per airplane.

| # | Term (equation) | Data per airplane; generator | Independent parity answer | Cost per tick |
| --- | --- | --- | --- | --- |
| 1 | FWU-41 body law (designed: [FWU-41](FWU-41-slender-body-design.md) §5, [FWU-41b](FWU-41b-large-sideslip-side-force.md)): per-station crossflow with v + ω×r | stations from the geometry the generators already hold | FWU-41's Letko table; here the reduced spin equilibrium α 34.5° for the 300S | per FWU-41 (≈ 20 stations × 30 flops) |
| 2 | **Upstream-wake factor on tail pieces.** η = (1 − Δq_w)(1 − s_band); Δq_w from TR 648 with c_d0 → max(0, CD_root − CD0), centre along the root strips' air direction turned by the downwash; s_band = gate(stabiliser stall) × the TP-1009 band share; multiply that tail's whole load by η (lift and drag ∝ q at a fixed angle) | key `tail_wake: true` plus fin and stabiliser piece geometry (the slipstream `pieces` the generators already write); the band share is tabulated at load time over the stabiliser flow angle 0–90° | the TR 648 equations; TP-1009 band shares (§5 table); the reduced-model rudder-reversal loss of 50 % at the 300S state | wing wake ≈ 30 flops + 1 sqrt + 1 cos per tail; band = 1 table lookup; skipped unless a root strip is separated or the stabiliser is past `tail_local_limit` |
| 3 | `wing_cm_ac` fades with separation: q·S_i·c_i·Cm_ac·(1 − w_i) | none new | analytic: zero couple at w = 1 | 1 multiply per strip |
| 4 | Rotary nose-down pitch: **measure, do not model yet** | obtain component rotary data (Bihrle & Bowman 1981 rotational-flow component build-up; NASA GA rotary-balance reports) | FASER fig. 25 against the reduced model | – |

**Native first.**
- **Kernel.** Term 2 goes into `local_loads` in [nk_aero.hpp:952-975](../../../research/native-kernel/src/nk_aero.hpp). Carry the inboard strips' CD and flow out of the strip loop (lines 816–950), compute η before `tail_surface_from_flow`, and scale its `Loads`. Term 3 is one factor at lines 920–921.
- **Decoder.** `decode_tail` ([nk_kernel.cpp:203-236](../../../research/native-kernel/src/nk_kernel.cpp)) and the surfaces key list (262–265, 430–448) accept the new key, its piece geometry and the tabulated band.
- **Oracle gap.** `_aero_inputs` ([oracle.gd:883-948](../../../research/native-kernel/oracle.gd)) reaches α > 30° only through random directions. Their rates are uncorrelated: ±3 rad/s (70 %) or ±30 rad/s (30 %). The polar sweep at lines 1080–1097 uses rates (0.37, −0.08, 0.12) rad/s, and the cases at 952–959 carry no polar + offset + camber + tail-wake variant. The oracle therefore never samples a spin state. Add a spin-manifold mode with α 20–70°, β ±20°, ω = Ωb/2V·(2V/b)·v̂ for Ωb/2V 0.1–0.6 and pro-spin deflections, on a variant carrying the new keys.
- **GDScript mirror.** The tail loop [aero.gd:690-706](../../../app/physics/aero.gd) and the couple at 638–640. `local_flow_weight` is unaffected, because q changes no angle.

**Written predictions for the first adopter, the Extra 300S.** All are E, from the reduced model, at full card throws; the card measures them.

| Step | Spin entered? | α (°) | Turns/s (s/turn) | Sink (m/s) | Recovery turns (card) |
| --- | --- | --- | --- | --- | --- |
| Measured, scaled | yes | ≈ 33 | 1.00–1.02 (0.98–1.00) | 11.6–13.2 | 0.5–1 (neutral controls) |
| Today (M) | no, spiral | 18 | 0.13–0.17 | – | 0.06–0.07 |
| + term 1 | probably still no: entry is decided at α 18–22, where term 1 changes little | 34–35 if entered | ≈ 1.06 (0.94) | 16–17 | 0.1–0.3 |
| + term 2 | entry unchanged; a developed spin flattens by 5–20° | 35–50 | 0.9–1.1 | 13–16 | ≥ 2× today: rudder power −50 %, elevator power unchanged |
| + 3 | no effect on the 300S (no `wing_cm_ac`) | – | – | – | – |

The 300S's missing spin entry belongs to the post-stall polar and the full-up trim α of 21° (EX-14h "CP-shift mush"), not to FWU-45. A second adopter crossing the family is the Ugly Stik (high wing, band only). Its card spin should keep α 30° and θ −55°, with recovery rising from 0.2 to about 0.4 turns (E).

## 8. Risks, unsupported claims and pilot observations

- **Double counting.**
  - Generated tail slopes already hold a cruise η_h (0.9 on the Extra). Term 2 must use only the separated drag (CD − CD0) and the stall-gated band.
  - The split camber sets elevator authority at spin α. Term 2 must not reduce the stabiliser's q there, because at spin α the stabiliser is below the wing wake.
  - `wing_separated_force_offset` and `spanwise_progression` set the pitch and the stall order of the strips, not the tail flow.
- **Mode sensitivity.** Single terms move the reduced equilibria by 20–30°. Expect the MoonRunner-type flips; check left and right spins and a ±1 % perturbation on every adopter.
- **Reference mismatch.** The 35 % Extra 260 differs from every fleet airplane in Reynolds number (0.6·10⁶ against about 0.2·10⁶), tail layout and inertia. FASER's spin estimate is not self-consistent.
- **Not supported by the evidence.**
  - A yaw-damping term at spin α.
  - Any particular mechanism for the rotary nose-down pitch.
  - A q-loss law reproducing TP-2939's propelling fin.
  - A measured α or β for the reference spins.
  - A measured spin radius.
- **Pilot observations that decide.**
  - Nose-down attitude in the steady spin, 55–57° on the reference. It separates a steeper spin, if the rotary pitch is real, from a flatter one.
  - Seconds per turn after 3 turns, 0.98–1.0 s scaled for a 300S.
  - Turns to stop after neutralising all controls, 0.5–1 turn on the reference. It is the direct test of term 2.

## Reproduction

From the repository root. The prototypes are pure Python and read `app/data/aircraft/`.

```sh
python3 -I research/fixed-wing-unification/fwu45/reference_spins.py [stem]
python3 -I research/fixed-wing-unification/fwu45/measured_state.py [stem alpha omega_hat beta]
python3 -I research/fixed-wing-unification/fwu45/spin_balance.py [stem] [--opts body41,wake_q,shadow,gyro,rotpitch] [--elev DEG] [--inertia-of-extra260]
python3 -I research/fixed-wing-unification/fwu45/fleet_tails.py
python3 -I research/fixed-wing-unification/fwu45/damping.py [stem ...]
python3 -I research/fixed-wing-unification/fwu45/rotary.py [stem ...]
python3 research/flight-test/run.py --out <new dir> --aircraft gp-extra-300s-60 --only trim_sweep,stall_power_off,spin --jobs 1
```

**Downloads,** kept in scratch, not redistributed. Accessed 2026-12-18:
- NACA TR 648, <https://www.pdas.com/refs/rep648.pdf>, sha256 `987f2dc43cc6bcea4f84af7697a27af993abce2b147b66f2657db1cd58d0303a`;
- Bowman, Hultberg & Martin, NASA TP-2939, <https://ntrs.nasa.gov/api/citations/19900001513/downloads/19900001513.pdf>, sha256 `540ecab7b7657ebd342848533a204b3fe83f92ae4dacbe3ce3d5b31a1cf55ffb`;
- Ananda & Selig, AIAA 2016-3541, <https://m-selig.web.engr.illinois.edu/pubs/AnandaSelig-2016-AIAA-Paper-2016-3541-GA-PostStallModeling.pdf>, sha256 `d7c7a2229444b36a2ce1fcc8aac1912f59327f51569dbb5edbdfa1bdcb5639fc`.

The other sources are in the [local library](../flight-dynamics/rc-aero-data-sources.md). TN 1045 and TN D-6575 are cited through TP-1009 and Ragheb & Selig (not re-read).
