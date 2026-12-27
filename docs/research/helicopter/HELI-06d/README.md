# HELI-06d · Rotor flow in sideslip and descent

2026-12-27. [Helicopter guide](../../../HELICOPTER.md#physics-and-state) · [Remaining work](../../../plans/helicopter.md#low-speed-wake-and-descent)

The X-Cell's pitch moment used to jump by 0.783 N·m across a change of 2 × 10⁻¹² m/s in vertical speed. The new wake estimate clears the tail before that crossing. Projecting the main rotor response onto both horizontal axes also removes a pitch transient at zero forward speed. These are numerical comparisons against `07927ce2c`. Neither aircraft has independent flight validation here. The HX-700 remains a bench model.

## What the data support

[Gavrilets, Mettler and Feron](https://users.encs.concordia.ca/~bwgordon/mit_heli_report.pdf#page=12) describe an instrumented X-Cell. Table 1 and the identified model agree with the [trainer](../../../../app/data/aircraft/xcell_60_research.json) on mass 8.2 kg, main and tail radii 0.775 and 0.13 m, nominal speed 167 rad/s, tail arm 0.91 m and tail height 0.08 m above the center of gravity. The main tip speed computed from those inputs is 129.425 m/s. The paper estimates the flybar flapback factor at 0.2. This change keeps those parameters, control gains and shaft dynamics.

The [X-Cell 60 kit review](https://miniatureaeronautics.com/Dave_Day/xl60.htm) reports 4.43 kg and a 1.455 m main diameter on a different build. At g = 9.81 m/s² and ρ = 1.225 kg/m³ the two installations imply different disc loadings and ideal hover velocities. Substituting the kit mass would change the operating point of the identified rotor.

| Configuration | Disc loading, N/m² | Ideal hover vi, m/s |
| --- | ---: | ---: |
| Instrumented trainer | 42.63 | 4.17 |
| Reviewed kit | 26.14 | 3.27 |

These are momentum-theory checks using `vi = sqrt(mg / (2ρπR²))`. They exclude ground effect and installation losses.

### Direction of flapping

The literal double negative in Eqs. 17 and 26 conflicts with the symmetry argument on page 12 when the disc force convention is `(−T a1, T b1, −T)` at small angles. [Seddon, §8.3.4](https://www.aerostudents.com/courses/rotorcraft-mechanics-and-design/SeddonBasicHelicopterAerodynamics.pdf#page=73) also describes the rolling response to sideslip. OpenRC uses the direction of the longitudinal response for both axes. This is an interpretation of the source. It changes roll throughout sideflow.

For hub velocity divided by tip speed `(μx, μy, μz)`, let `μ = hypot(μx, μy)` and `λ = vi/(ΩR)`. Project Eqs. 25 and 27 along the in-plane velocity. Cancel the common μ before evaluation so hover needs no azimuth or sign branch.

```text
G = 2 Kμ (4 θ75 / 3 − λ) + 16 Kμ μ μz / [(1 − μ²/2)(8 μ + a σ)]
flow contribution to the (a1, b1) targets = (G μx, −G μy)
```

Pure longitudinal flow retains the old analytic response in either direction. With positive gain the horizontal thrust tilts against travel. The cyclic, body rate and lag terms remain separate. The [independent generator](../../../../research/helicopter/reference/make_main_rotor_oracle.py) rotates by azimuth to check the [production law](../../../../app/physics/rotorcraft/main_rotor.gd).

### Tail hub and wake

The shared point velocity at arm `(−L, 0, −h)` gives `(u − hq, v − Lr + hp, w + Lq)` before wake. The previous in-plane speed omitted `−hq`. Here `(u, v, w)` is the air-relative velocity at the center of gravity. Only the hub velocity uses the rate correction. The [wake estimate](../../../../app/physics/rotorcraft/tail_rotor.gd) uses translation at the center of gravity.

The [original interference model](https://users.encs.concordia.ca/~bwgordon/mit_heli_report.pdf#page=16) gives a forward entry ramp and peak factor 1.5. The [ZHAW wake model](https://digitalcollection.zhaw.ch/server/api/core/bitstreams/7d1e6e6b-a8e5-44dc-8e41-8a7f437b6476/content#page=2) motivates checking which parts of the aircraft a moving wake covers. OpenRC estimates coverage with one distance and a linear transition across the tail diameter. Use the original effective offset h. The actual separation of the two hubs differs.

```text
d = vi − w
K = 0                                                     if d ≤ 0
e = hypot(L − h u / d, h v / d)                           otherwise
coverage = clamp((R + Rt − e) / (2 Rt), 0, 1)
reach = min(1, R d / (h |vi|))                            use 1 when vi = 0
K = 1.5 coverage reach
tail downwash = K vi
```

The implementation multiplies distances by d before comparing them. With full reach and zero lateral flow, the near edge reproduces the source ramp. The far edge allows exit. Reach estimates the fraction of h traversed during one radius of induced travel. It limits the magnitude of the downwash to `1.5 R d / h` as d falls to zero. At zero induced speed the product vanishes even when K depends on the approach direction.

This estimate also affects centered flow. At `(u, v, w, vi) = (2.275, 0, 3.8, 4)` m/s the X-Cell factor falls from 1.5 to 0.727. The tail rotor, fin and stabilizer still share a proxy. Flight data must establish the actual wetted areas, transport delay, swirl and behavior in recirculating or inverted flow.

## Matched checks

Godot 4.8.beta2.official.cafc17a19, Linux x86-64. Use each aircraft's nominal speed with zero body rates, flap and cyclic, both collective pitches at 0.1 rad, and vi = 4 m/s. Evaluate the [joint stage](../../../../app/physics/rotorcraft/aerodynamic_stage.gd) with diagnostics. Each gap is the absolute difference across ±10⁻¹² m/s at the indicated boundary.

| Input and output | X-Cell before → after | HX-700 before → after |
| --- | ---: | ---: |
| (u, 5, 3) at u = 0, gap in da1/dt, rad/s | 0.003240 → 5.93 × 10⁻¹⁵ | 0.008289 → 2.10 × 10⁻¹⁴ |
| (0, 5, 3), db1/dt, rad/s | +0.01322 → −0.01484 | +0.04831 → −0.05245 |
| (10, 0, w) at w = 4, gap in pitch moment, N·m | 0.782879 → 6.96 × 10⁻¹⁴ | 0.599832 → 1.45 × 10⁻¹³ |

On the lower side of w = 4 the X-Cell stabilizer pitch moment changed from +0.27832 to −0.50446 N·m. Tail rotor yaw changed from +3.26697 to +3.32696 N·m and fin yaw from −0.08850 to −0.09160 N·m. The upper side stayed unchanged.

At `(10, 0, 0)` m/s with vi = 0 and q = −3, 0, +3 rad/s, X-Cell tail thrust changed from 3.6094, 3.5674, 3.6094 N to 3.6361, 3.5674, 3.5828 N. The [fixed-hub check](../../../../app/tests/test_heli_tail_rotor.gd) also cancels translation against rotation about the hub.

The [crossing test](../../../../app/tests/test_heli_flow_crossings.gd) prescribes both sweeps in both directions. Over 100 ms at u = 10 m/s and w = 2 to 4.2 m/s, stabilizer pitch impulse at 240, 480 and 960 Hz was 0.01573980, 0.01581552 and 0.01579131 N·m·s. Piecewise quadrature gives 0.01579172 N·m·s. The live session stays at 240 Hz. It restores and repeats four accepted ticks at the center and both sides of each crossing.

## Player controls

The reference X-Cell at calm hover produced the same body and continuous state after 120 ticks with the solved controls. Changing only initial body velocity to (0, 5, 3) m/s changed the final roll rate from −0.00420 to −0.00872 rad/s. With (10, 0, 4) m/s, pitch rate changed from +0.01180 to +0.03135 rad/s.

Run the [crosswind card](../../../../research/helicopter/audit/crosswind_pulse.gd) through the [checked runner](../../../tools/shared.md#one-godot-script). It starts in hover, holds collective and commands 12% right cyclic from 0.50 to 0.75 s. A 4 m/s gust starts at 0.25 s and lasts 2 s. Each row covers four seconds in Normal with the GDScript reference. Roll is the maximum absolute change from trim, yaw the maximum absolute heading and drift the final eastward displacement.

| Wind from | Cyclic | Roll, ° before → after | Yaw, ° before → after | Drift, m before → after |
| --- | --- | ---: | ---: | ---: |
| East | Trainer | 0.67 → 0.60 | 11.39 → 11.36 | −0.48 → −0.59 |
| East | Direct | 1.55 → 1.26 | 11.75 → 11.68 | +0.43 → +0.22 |
| West | Trainer | 0.64 → 0.71 | 12.61 → 12.55 | +1.15 → +1.25 |
| West | Direct | 1.25 → 1.56 | 12.14 → 12.06 | +2.00 → +2.23 |

The stick direction stays fixed as the wind changes. The results show the interaction with assistance and do not establish a preferred roll response.

## Backend checks

On Uranio, the rebuilt Linux C++ library matched the reference in all 50,491 [component comparisons](../../../../research/native-kernel/helicopter_oracle.gd) and 61,646 [session stage comparisons](../../../../research/native-kernel/helicopter_stage_oracle.gd). These include the two crossings, the centered low through-flow case, 14 start and weather combinations, 15 trajectories and four replay cases. The two hot-high combinations use labeled seeds after trim refusal. Airplane stage and trajectory runs matched on 140,732 and 21,881 comparisons. The local editor already fell back to reference before this work. These checks apply to the research build and carry no real-time performance or installed-package claim.

The [kernel verifier](../../../../research/helicopter/verify_kernels.py) passed all 74 checks in its Godot group. Each of 15 deliberately broken copies failed by assertion with no parse errors. The independent Python reference passed 67 tests. Four airplane golden flights replayed within tolerance and the 480-tick state matched at 30, 60 and 144 frames/s. The quad rotor, kernel and controlled-plant tests also passed. The [crossing test](../../../../app/tests/test_heli_flow_crossings.gd) passed separately after expanding it to cover both aircraft.

All nine [companion tapes](../../../../tools/companions/README.md) produced identical replay CSVs. The profile admission test failed on both the starting revision and this change. The solver fingerprint and the separately checked sources `app_root.gd` and `main.gd` had already diverged from their accepted versions. The tape comparison alone cannot qualify the changed application sources.
