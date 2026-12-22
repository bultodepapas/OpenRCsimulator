# FPV flight dynamics and research specification

**Status:** the specification behind the quad physics code, written 2026-11-11. The code cites §1, §2, §5, §6 and §8, so the numbers stay. Current model and open work: [drone racing plan](../docs/plans/drone-racing.md). Numbers called *computed* are calculations on stated assumptions, not hardware tests. The 20 reference cases live in [DR-03](../research/drone-racing/DR-03/README.md).

## 1. Versioned Actual-rate contract (DR-08)

**Implemented** in [rates.gd](../app/physics/multirotor/rates.gd).

**Source pin:** Betaflight **4.5.2**, commit [`024f8e13d4e642eb6a380308685b9ea3aa3ef1a2`](https://github.com/betaflight/betaflight/commit/024f8e13d4e642eb6a380308685b9ea3aa3ef1a2): [`rc.c`](https://github.com/betaflight/betaflight/blob/024f8e13d4e642eb6a380308685b9ea3aa3ef1a2/src/main/fc/rc.c), [`controlrate_profile.c`](https://github.com/betaflight/betaflight/blob/024f8e13d4e642eb6a380308685b9ea3aa3ef1a2/src/main/fc/controlrate_profile.c), [`controlrate_profile.h`](https://github.com/betaflight/betaflight/blob/024f8e13d4e642eb6a380308685b9ea3aa3ef1a2/src/main/fc/controlrate_profile.h), [`settings.c`](https://github.com/betaflight/betaflight/blob/024f8e13d4e642eb6a380308685b9ea3aa3ef1a2/src/main/cli/settings.c), [`config.c`](https://github.com/betaflight/betaflight/blob/024f8e13d4e642eb6a380308685b9ea3aa3ef1a2/src/main/config/config.c). This is one version, not all releases. The firmware is GPL: use an independent mathematical specification, and settle the obligations before any source port.

For a calibrated, already deadbanded deflection `x ∈ [-1,1]`, set `C = 10*rc_rate` deg/s, `M = 10*srate` deg/s, `e = expo/100` and `L = rate_limit` deg/s:

```text
a = max(0, M - C)
curve_dps = C*x + a * abs(x) * (e*x^5 + (1-e)*x)
setpoint_rad_s = clamp(curve_dps, -L, L) * pi/180
```

`C` is the center slope. `M` is the full-stick rate only if `M >= C` and the cap does not bind; when `M < C` the uncapped full-stick rate is `C`. **`expo=0` is not linear**, because the second term is `a*x*abs(x)`. The firmware uses single precision, so compare within a tolerance. The Actual limits are 200 for `rc_rate` and `srate` and 100 for expo. Refuse malformed values; do not clamp them silently.

The fields are `<axis>_rc_rate`, `<axis>_srate`, `<axis>_expo` and `<axis>_rate_limit` for roll, pitch and yaw. `rates_type` decides their meaning. A `diff` can omit version-specific defaults. Never apply fields from another `rateprofile`. Applying deadband twice changes the center curve.

**Computed reference vectors** for `C=200`, `M=670` deg/s, `e=0.58`, `L >= 670`:

| x | −1 | −0.75 | −0.5 | −0.25 | 0 | 0.25 | 0.5 | 0.75 | 1 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| deg/s | −670 | −309.554443359 | −153.609375 | −62.404052734 | 0 | 62.404052734 | 153.609375 | 309.554443359 | 670 |

Other cases: `C=200,M=670,e=0,x=.5` gives `217.5 deg/s`, not 335. `C=200,M=100,x=.5` gives `100 deg/s`. `L=500` clips a 670 deg/s endpoint to 500. These prove the mapping only, not firmware feel.

### Second supported family: the pinned Betaflight curve

Let `r=rc_rate/100`, `s=srate/100`, `e=expo/100`, raw input `x` and `b=abs(x)`:

```text
r_eff = r + 14.54*(r-2) if r > 2, else r
x_expo = x*b^3*e + x*(1-e)
curve_dps = 200*r_eff*x_expo / clamp(1-b*s, 0.01, 1)
setpoint_rad_s = clamp(curve_dps, -rate_limit, rate_limit) * pi/180
```

The denominator uses the original `b`, not the shaped input. For `r=1,s=0.7,e=0`, stick 0.25/0.5/0.75/1 gives about 60.606061/153.846154/315.789474/666.666667 deg/s before the cap. Actual and Betaflight fields have different meanings, so importing one as the other is an error.

A rates import does not copy receiver smoothing, camera-angle mixing, PID, feed-forward, throttle law, motor limits or ESC behavior.

## 2. Controller and bounded allocation (DR-07, DR-21)

**Implemented** in [flight_controller.gd](../app/physics/multirotor/flight_controller.gd) and [allocator.gd](../app/physics/multirotor/allocator.gd). Mode semantics: Betaflight [Modes](https://betaflight.com/docs/wiki/guides/current/Modes), [Mixer](https://betaflight.com/docs/wiki/guides/current/Mixer), [Rate Calculator](https://betaflight.com/docs/wiki/guides/current/Rate-Calculator) (2026-11-11, mutable pages).

Acro commands body rate, so centered sticks ask for zero rate. Angle controls roll and pitch attitude and keeps yaw as a rate. Airmode is a mixing policy while armed, not an arming method. None of this claims Betaflight PID or filter equivalence.

The torque request is `Kp*e + I - Kd*filtered(d omega/dt) + FF` in SI units. Derivative on measurement avoids a setpoint kick. Update once per controller sample, never per RK stage.

For fixed parallel rotors, the steady allocation model is:

```text
f_i = T_i = k_T,i * Omega_i^2 >= 0 ; k_T,i > 0
Q_i = k_Q,i * Omega_i^2 ; kappa_i = k_Q,i/k_T,i   [m]
r_i = (x_i, y_i, 0)  [m] ; s_i in {-1,+1}
w = [sum(T), tau_roll, tau_pitch, tau_yaw]^T
B[:,i] = [1, -y_i, x_i, s_i*kappa_i]^T
w ≈ B f
```

`B f` is a target, not a force sensor. Real yaw also contains rotor acceleration, and the thrust range depends on the shared bus.

The allocator solves `min ||W(Bf-w_req)||²` inside per-motor bounds. Normalize rows by declared scales, so a change of units cannot change priorities. Enumerating the 3^4 = 81 active sets is the independent reference. A weighted objective permits tradeoffs; it is not a strict priority order.

**Computed sign oracle:** hubs `(-.1,+.1)`, `(+.1,+.1)`, `(-.1,-.1)`, `(+.1,-.1)` m, spins `[-1,+1,+1,-1]`, common `kappa=.01 m`. The target `w=[4,.08,.04,.008]` is produced exactly by `[.5,1.1,1.3,1.1]` N.

**Airmode example:** corrections `[-.2,-.2,+.2,+.2]`, `u_min=.05`, `u_max=1`, collective `.02`. The nearest feasible collective is `.25`, giving `[.05,.05,.45,.45]`. If the spread exceeds the motor range, no shift alone works, and the bounded priority rule decides. Disarm forces zero drive regardless of the idle floor.

Anti-windup is per-axis back calculation:

```text
tau_req,k = P_k + I_k + D_k + FF_k
f_alloc,k = bounded_allocate(tau_req,k, collective_k, bounds_k)
tau_alloc,k = moment_rows(B*f_alloc,k)
I_(k+1) = clamp(I_k + T_s*(Ki*e_k + Kaw*(tau_alloc,k-tau_req,k)), -Imax, Imax)
```

`tau_alloc` is the limited *command*. Do not use measured motor torque here: ordinary motor lag would look like saturation and change the loop.

## 3. Sampling is a quantitative hypothesis (DR-09, DR-21)

At 240 Hz the Nyquist frequency is 120 Hz. Computed effects of the zero-order hold alone:

| Hz | Hold phase | Hold magnitude | Extra one-tick delay phase |
| --- | --- | --- | --- |
| 20 | −15° | −0.10 dB | −30° |
| 40 | −30° | −0.40 dB | −60° |
| 60 | −45° | −0.91 dB | −90° |
| 80 | −60° | −1.65 dB | −120° |

A full-tick delay strongly changes a fast loop, so do not call it a filter. The low-pass `alpha=1-exp(-2*pi*f_c*T_s)` maps the continuous pole exactly, but its discrete −3 dB point is not exactly `f_c`. Never copy a firmware cutoff above Nyquist.

Run two separate comparisons. **Plant:** hold the same samples and refine only integration (1/240, 1/480, 1/960 s). **Closed loop:** compare 240 Hz with 960 and 1920 Hz using a fresh state at every sample. Repeating control on a stale 240 Hz sample is not a faster loop. The [240 Hz screen passed](../docs/plans/drone-racing.md#47-controller-and-timestep) with yaw feed-forward off. If a later screen fails, design a generic sampled-event scheduler with the kernel owner.

The 39.1 ms motor response in [Foehn et al., 2022](https://rpg.ifi.uzh.ch/docs/ScienceRobotics22_Foehn.pdf) fits one load-cell setup. It is not a universal constant, and must not be added again as latency.

## 4. Coupled body/rotor momentum and work (DR-06)

**Implemented** for the electrical law in [controlled_plant.gd](../app/physics/multirotor/controlled_plant.gd). The laboratory fixture keeps its first-order speed law under its own identity.

`I_L` is the locked-rotor inertia about the CG. `Omega_i >= 0` is rotor speed relative to the body, and `s_i=+1` is CCW from above. `h=Σ s_i J_i Omega_i a_i`. The air's shaft reaction `−s_i Q_aero,i a_i` enters `tau_ext` **once**.

```text
I_L alpha = tau_ext - omega × (I_L omega + h) - Σ s_i J_i dot(Omega_i) a_i
J_i dot(Omega_i) = Q_motor,i - Q_aero,i - s_i J_i (a_i · alpha)

I_effective = I_L - Σ J_i a_i a_i^T
I_effective alpha = tau_ext - omega × (I_L omega + h)
                    - Σ s_i (Q_motor,i - Q_aero,i) a_i
dot(Omega_i) = (Q_motor,i - Q_aero,i)/J_i - s_i (a_i · alpha)

E_rot = 0.5*omega^T I_L omega + omega · h + 0.5*Σ J_i Omega_i^2
P_motor_mech = Σ Q_motor,i Omega_i
```

Require `I_effective` positive definite. Give the rigid-body solver `tau_ext - Σ s_i J_i dot(Omega_i) a_i`, and do not add the acceleration moment twice.

Rotor speed relative to still air is `Omega_i + s_i*(a_i · omega_body)`. Using relative speed alone is a small-body-rate approximation, and it needs a defined domain near rotor stop.

**Computed oracle:** one rotor, `a=(0,0,-1)`, `s=+1`, `I_L,zz=.002 kg m²`, `J=.00001 kg m²`, `Omega=1000 rad/s`, `omega=0`, `Q_motor=.1 N m`, no other torque. Then `alpha_z=+50.2512562814 rad/s²`, `dot(Omega)=10050.2512563 rad/s²`, and energy rises at exactly 100 W. Leaving out `omega·h` adds a false 0.5025 W. A test that uses the same algebra on both sides is not enough.

## 5. Four ESC loads on one pack (DR-05)

**Implemented** as the one-quadrant law of [electric_bus.gd](../app/physics/multirotor/electric_bus.gd). The product build uses a damped bridge instead, with regeneration limited by charge acceptance (`BUS_DAMPED` in [controlled_plant.gd](../app/physics/multirotor/controlled_plant.gd)). The equations below are the one-quadrant base.

```text
E_i = Omega_i / Kvi_rad_per_s_per_V   ;   Kti = 1/Kvi_rad_per_s_per_V
I_i = max(0, (d_i*Vbus-E_i)/R_i)       for d_i > 0 and enabled, else 0
Ipack = Iaux + Σ d_i*I_i
Vbus = Voc(SOC) - Rp*Ipack
dSOC/dt = -Ipack/(3600*C_Ah)

S = {i | enabled && d_i*Vbus > E_i}
Vbus = (Voc - Rp*Iaux + Rp*Σ_(i in S) d_i*E_i/R_i)
       / (1 + Rp*Σ_(i in S) d_i^2/R_i)
```

`I_i` is an equivalent motor-side current, not phase RMS or pack current. `d_i` is an effective bridge duty, not a throttle percentage or a DShot number. The bridge is lossless; an ESC loss needs its own law. Check the active set against the same `Vbus`, with a fixed rule for equality. Sixteen sets can be tested exhaustively.

Energy: `-dEchem/dt = Voc*Ipack = Vbus*Ipack + Rp*Ipack^2`. Each bridge input equals conversion plus copper loss. Terminal energy is not chemical energy, and pack loss is not ESC heat.

**Computed four-load oracle** (invented values, not a battery): `Voc=24 V`, `Rp=.05 ohm`, `Iaux=.2 A`, four loads with `d=.5`, `E=8 V`, `R=.1 ohm`.

| Quantity | Value |
| --- | --- |
| `Vbus` | 21.3266666667 V |
| each `I_i` | 26.6333333333 A |
| `Ipack` | 53.4666666667 A |
| OCV power, `I²R` loss, terminal power | 1283.2, 142.9342222, 1140.2657778 W |
| Auxiliary, each bridge | 4.2653333, 284.0001111 W |
| Bridge split: conversion, copper | 213.0666667, 70.9334444 W |
| `Vbus` with one load only | 23.1022222222 V |

The last row shows why four single-load solves are wrong. Also test mixed active and coasting loads, zero duty, unequal R and KV, zero Rp and branch continuity.

## 6. Real datasets and what they do and do not identify (DR-02, DR-05, DR-38/40)

The manufacturer's [F50 2150 KV/F5146 static table](https://www.ligpower.com/product/f50-5inch-racing-drone-motor.html) (2026-11-11):

| Reported command | Voltage | Current | RPM | Thrust | Displayed torque |
| --- | --- | --- | --- | --- | --- |
| 50% | 23.88 V | 10.97 A | 22,194 | 824 g | 0.08 N·m |
| 100% | 23.28 V | 52.52 A | 35,042 | 2,136 g | 0.22 N·m |

With standard gravity the thrusts are 8.0806796 and 20.9470044 N, and `T/Omega²` is about `1.4959583e-6` and `1.5555605e-6`. The torque display is coarse. These are vendor numbers without independent instrumentation. They cannot identify rotor inertia, braking, installed drag or propwash.

The [F5146 specification](https://www.t-hobby.com/products/t-motor-f5146-drone-propeller) states **5.1 inch** (129.54 mm) diameter and 4.6 inch pitch, and recommends motors below 2100 KV. That conflicts with the tested 2150 KV pairing. The product build keeps the pairing and records it as an estimate; DR-40 measurements decide.

| Dataset | Use and limit |
| --- | --- |
| [UIUC Propeller Database, volume 2](https://m-selig.ae.illinois.edu/props/volume-2/propDB-volume-2.html) | Thrust and power against advance ratio and static RPM. Uses true diameters. Its 5-inch props are not this prop's high-RPM range. |
| [NeuroBEM](https://rpg.ifi.uzh.ch/neuro_bem/Readme.html) | 400 Hz kinematics, motor speeds and voltage on its own aircraft, body FLU, world z-up. Does not validate the F50 build. |
| [Agilicious paper](https://rpg.ifi.uzh.ch/docs/ScienceRobotics22_Foehn.pdf) | A complete research system, again another aircraft |

Keep publisher version, date, hashes, units and redistribution terms before bundling. For NeuroBEM use `C_FRD_FLU=diag(1,-1,-1)` on body vectors. "Z-up" does not say where north is. Split by whole flights before fitting, because neighboring samples leak. Freeze parameters before looking at held-out results, and report residuals by speed, attitude, voltage and descent.

## 7. Remaining decisions

Open for DR-40: exact rotor and airframe inertias, ESC law, pack resistance and current limits, and allocation behavior under real bus sag. Keep computed, vendor-reported, borrowed, estimated and physically validated evidence apart.

## 8. Geometry and asset intake

### Fixture clearance calculation

The square-X laboratory fixture has 152 mm diagonal spacing, so adjacent hubs are `152/sqrt(2)=107.4802307404 mm` apart.

| Nominal prop | Diameter | Adjacent clearance in the fixture | Zero-gap square-X diagonal |
| --- | --- | --- | --- |
| 5.0 inch | 127.00 mm | −19.5197692596 mm | 179.6051224214 mm |
| 5.1 inch | 129.54 mm | −22.0597692596 mm | 183.1972248698 mm |

Negative means the props overlap. The last column has no margin. With margin `g`, a square X needs `L_diag >= sqrt(2)*(D+g)`; other layouts need their full geometric check.

### Download-first asset candidate

OpenRacer is pinned at [`15477b200a569dad9d4107e77fdb7cac5acfffd9`](https://github.com/OpenRacer/OpenRacer/tree/15477b200a569dad9d4107e77fdb7cac5acfffd9) ([README](https://github.com/OpenRacer/OpenRacer/blob/15477b200a569dad9d4107e77fdb7cac5acfffd9/README.md), [LICENSE](https://github.com/OpenRacer/OpenRacer/blob/15477b200a569dad9d4107e77fdb7cac5acfffd9/LICENSE): GPL version 3, blob `f288702d2fa16d3cdf0035b15a9fcbc552cd88e7`). The intake is done and has its own [notice](../app/assets/multirotors/openrc-fpv5/NOTICE.md). A frame design is not a complete measured aircraft. Do not combine variants of different scale.

A new visual needs this receipt: source URL, author, commit, file hashes, license and changes; converter versions, scale and axes; four hub and spin mappings with missing parts listed; and agreement of mesh, hull, CG and camera. Physical parameters come from an inventory or measurements, never from mesh volume or color.

## 9. First product law and later ones

The shipped law is deliberately plain: fixed-axis static prop loads, coupled shafts, four motors on one pack, admitted contact and simulator-owned control. Do not tune speed, thrust ratio or flight time to a guess and call it measured.

Advanced prop loads need their own law identity, an independent comparison that shows a benefit, and domain checks. A helicopter mean-inflow law does not reproduce multirotor propwash. Do not add a second ground-effect multiplier or invented shake.
