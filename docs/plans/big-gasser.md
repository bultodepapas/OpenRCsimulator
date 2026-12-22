# Big Gasser · Experimental 104-inch Extra 300

**OpenRC Simulator · AS-VF / BG-00…10 · 16 December 2026**

**Experimental build.** Select **Big Gasser 123** in Home → Aircraft or run `tools/godtest/godtest run big-gasser-pass --headless`. [Flight instructions and initial measurements](../research/big-gasser/2026-12-16-realism.md) cover the four original finishes, Sport response, gasoline and servo audio, throttle-linked show smoke and native verification. [Research findings](../research/big-gasser/2026-12-16-evidence.md) explain the open questions. [Powered 3D results](../research/big-gasser/2026-12-16-powered-3d.md) cover hover, roll arrest, knife edge and spins. Real powered moments, loaded servo response and pilot acceptance remain open.

Build one original, experimental 3D aerobat around the owner's Extra 300 v19 artwork and a **GP123-class gasoline twin turning a 28×10 two-blade propeller**. Start with a 2.6416 m span and about 13 kg ready for takeoff. Keep the short fuselage and four finishes. Give the aircraft its own mass distribution, controls, propeller tables, sound and smoke. The real aircraft below are references for the design. No manufacturer replica or validated GP123 performance is claimed.

**Pilot outcome.** The pilot should be able to draw a straight fast line with small corrections, stop a roll on a chosen heading, feel the airframe carry through a throttle chop, then use a burst of power to catch the tail below stall. A stationary hover should demand active corrections. A free torque roll, a held hover and an accelerated vertical exit should feel distinctly different. Every effect must be traceable to a control, force, moment or sensory cue.

**First decision.** Use the current surface and linkage limits for the first engineering flight. Test the larger throws separately. Blender found rudder/elevator intersections at ±40°. For simulator-owned rates, select **Pause → Rates → Full** for the high-travel flight cards. On short windows open **More options** first. Sport keeps the elevator at 11° and rudder at 20°. Full opens both to 35°. See [rate ownership and expo](../FIRST-LAUNCH.md).

[Delivery and Blender evidence](../research/big-gasser/2026-12-16-delivery.md) · [Roadmap and acceptance](../../ROADMAP.md) · [Aircraft contract](../AIRCRAFT_CONTRACT.md) · [Track owners](../TRACKS.md) · [One-engine review rule](one-engine.md#decision)

[BG-09 fleet contact measurements](../research/ground-physics/GP-04/2026-12-22-fleet-touchdown.md) compare full and half fuel, landing loads, propeller strikes and gear limits. [BG-02c runway samples](../research/ground-physics/GP-04/2026-12-22-fleet-touchdown.md#windows-runway-clearance) cover straight rolls and a forced nose-over. Braking, crosswind, rough grass, flare, go-around and reserve drop still need separate clearance checks.

[BG-03 and BG-09 follow-up](../research/big-gasser/2026-12-16-hub-sources.md) covers hub damping, spin recovery and the remaining high-angle pitch deficit.

[BG-05d elevator and inverted harrier](../research/big-gasser/2026-12-16-elevator.md) separates the elevator lift increment from the stall shift. Measure tail flow and pitch moment before revising upright high-angle trim or increasing travel.

## BG-05e · Flight and integration audit

The [audit results and next measurements](../research/big-gasser/2026-12-16-flight-audit.md) cover the five steps below.

The [earlier comparison](../research/big-gasser/2026-12-16-3d-audit.md) predates the powered wing. Use the [powered tests](../research/big-gasser/2026-12-16-powered-3d.md) and [split elevator results](../research/big-gasser/2026-12-16-elevator.md) for the current starting point. Keep the Stik reference, mechanical stops, 240 Hz step, fuel, balance, audio and smoke unchanged.

1. **BG-06 / BG-09 baseline.** Freeze the stock Gasser and electric Extra. Record small pitch and yaw reversals from trim, verify complete native and reference logs and run matched trim, stall, speed and roll cards. Compare one regenerated aircraft at a time with its original command tape and solver. Use the existing hover, torque-roll, inverted harrier and spin tests to guard the separated regime.
2. **BG-05e damping.** The original generators stored CG pitch and yaw damping directly as reference-point moments. The runtime then added a second moment from the rate forces. The solver expects a moment about the aerodynamic reference point. Share the [Twin Porter conversion](../../research/guaro3d-twin-porter/build_aircraft.py), keeping the force slopes and residual body yaw term. Check positive and negative rate perturbations against the physical tail force times its CG arm, with the Porter as a control. Require unchanged Porter bytes, zero-rate trim and exact native/reference agreement. Rebuild dependent identities.
3. **BG-04 flight controls.** A Home start pairs Sport and Normal. Neither supplies the pitch and yaw travel of the 3D cards. Expose an explicit Normal, Sport or Full choice in Pause for simulator-owned rates. Preserve the current default, two-position pairing, device expo, trims, log events and ownership of a bound radio switch. Test both the Gasser and Stik, including unavailable profiles, real tick sampling and reversal.
4. **BG-07 presentation and cost.** Inspect mixed meshes on every delivered finish. Exclude identifiable enclosed cockpit and structure triangles from contact-mark acceleration structures at preparation time. Preserve the exterior, moving controls, canopy, skin overrides and collision geometry. Count the triangles actually submitted, check hits and cache invalidation. Follow the Timber builder's failure handling for a missing Diamond engine. Check another paint family.
5. **BG-03 / BG-09 limits.** Check the interpolated propeller power budget and make upright high-angle elevator saturation visible in regression results. Require a bounded pitch residual and measured wake coverage before considering more travel. Keep the estimated wake radius and engine curve until matched measurements can distinguish them. Compare loaded servo movement, snap release timing, spin descent, ground steering, device latency, mixed audio and rendered cost separately under the gates below.

## 3D improvement sequence

1. **BG-05b / BG-06** · Preserve a native flight tape. Fit ground effect to this planform and compare separated force positions against the same signed loads, stall and snap entries. Require exact native and reference state agreement near the ground and at high incidence.
2. **BG-05c / BG-09** · Separate thrust support from roll balance at 0, 3, 6 and 9 m/s. Retain the tail-only control as a test and check sensitivity to the radial wake profile at the measured hinge.
3. **BG-07** · Reduce contact preparation across all finishes. Preserve visible skin, moving controls and inverted canopy contact.
4. **BG-09** · Prioritize loaded servo travel, powered roll balance and paired left/right snap and harrier traces. Then repeat pilot and target-device checks.

The [3D audit and candidate comparison](../research/big-gasser/2026-12-16-3d-audit.md) records the first three steps and limits of the current estimate.

## Delivery sequence

| Phase | Output | Dependency and exit |
| --- | --- | --- |
| [BG-00](../research/big-gasser/2026-12-16-delivery.md) | Verified local sources and Blender measurements | Owner confirmed public repository use of all four variants and their LOD2 sources |
| [BG-01](#bg-01--choose-the-reference-aircraft-and-equipment) | Reference installation and evidence register | Select one prop, fuel state, linkage hypothesis and calibration set |
| [BG-02](#bg-02--derive-the-airframe-and-mass-model) | Scale, balance, inertia, contact and prop clearance | Close the inventory and verify geometry before fitting forces |
| [BG-03](#bg-03--build-the-gasoline-installation) | Finite gasoline shaft and thrust | Match available operating points and identify extrapolation |
| [BG-04](#bg-04--control-response-and-servo-dynamics) | Servo, linkage, input and throttle response | Run alongside BG-03. Verify command-to-surface timing |
| [BG-05](#bg-05--predict-airspeed-and-low-speed-control-authority) | Aerodynamics and speed envelope | Combine BG-02…04. Separate power, drag, control authority and damping |
| [BG-06](#bg-06--integrate-through-the-existing-c-and-reference-paths) | First native engineering flight | Reproducible private configuration, trim, runway, replay and parity |
| [BG-07](#bg-07--use-the-existing-artwork) | Four liveries and achieved motion | Start from BG-02. Require BG-04 for travel and BG-06 for flight |
| [BG-08](#bg-08--sound-and-smoke) | Gasoline sound and switchable smoke | Use the accepted installation and outlet transforms |
| [BG-09](#bg-09--qualify-the-flight-feel) | Instrumented flight cards and pilot evaluation | Begin initial checks at BG-06. Repeat with final motion, sound and smoke |
| [BG-10](#bg-10--decide-whether-to-expose-the-experiment) | Experimental catalog and package decision | Publish coverage and outstanding limitations before enabling selection |

Land each subphase as a reviewable change. **First useful build** means a private base-livery flight through BG-06 and BG-07a/b, with the existing gasoline audio fallback clearly identified. **Feature complete** also needs all four finishes, show smoke, audible and visible control response, BG-09 evidence and BG-10. A failed high-rate or hover gate leaves the aircraft in development. The Ugly Stik remains the reference flight.

## BG-01 · Choose the reference aircraft and equipment

### 01a · Choose the airframe class

| English-language reference | Span / length | Published area / weight | Useful evidence |
| --- | --- | --- | --- |
| [Extreme Flight 104 Extra NG, data sheet p. 1](https://extremeflightrc.com/cdn/shop/files/DATASHEET_104_Extra_NG_3cb0eca5-c117-4b60-9b65-5979bd3358b4.pdf?v=7463632038284693398) | 104 / 101.5 in | 1,900 in² / 27–29 lb | GP123 option, 34 fl oz tank, 3° right thrust, seven surface servos and a throttle servo, travel and expo |
| [Skywing 104 Extra NG, factory test setup](https://www.skywing-rc.com/product_72034.html) | 104 / 102.6 in | 1,920.5 in² / 28.22 lb | GP123 and 28×10, six CLI380s plus CLI520 rudder and CLI130 throttle, twin 2S packs |
| [Hangar 9 35% Extra 300, pp. 2 and 37](https://www.horizonhobby.com/on/demandware.static/Sites-horizon-us-Site/Sites-horizon-master/default/Manuals/HAN1055-Manual.pdf#page=37) | 105 / 98 in | 2,003 in² / 27–30 lb | Independent throw comparison, ±40° aileron, ±50° elevator and ±45° rudder on high |
| [Pilot-RC Extra 330LX](https://pilot-rc.com/extra-330lx-103/) | 103 / 101 in | 2,156 in² / 27.8 lb | Larger wing at similar mass. Include a lower-loading sensitivity case |

The quoted weights do not consistently specify fuel, installed equipment or measurement method. They suggest roughly 12.2–13.6 kg and 9.1–10.7 kg/m² across these examples. Never average their CG dimensions. Extreme Flight gives 187–212 mm back from the **root** LE. Hangar 9 gives 4–4¾ in from the **tip** LE. Neither defines this tapered wing's neutral point.

### 01b · Set the evidence rules

Use the Skywing power combination and the Extreme Flight servo class as an explicit fictional combination. Identify the prop make, series, pitch, blade count, mass and exhaust in every comparison. Maintain a per-quantity ledger with units, origin, reference frame, aircraft, test state, uncertainty, revision and whether used for fitting or held out. Keep a ledger of rejected analogies too. A catalog speed is a shaft specification. A video without synchronized controls and airspeed can guide maneuver choice only.

Give the project a proposed configuration and family ID `big-gasser-123`. Reserve `research/big-gasser/` for authoring and reducers, `assets/aircraft/big-gasser-123/` for approved inputs and bindings, and `app/data/aircraft/big_gasser_123.json` for generated v2 data. Keep `extra-300-electric` and `gp-extra-300s-60` independent. Never rescale a Workshop save into a new stock aircraft. Record one dry airframe, one baseline load, one normal rate setup and one candidate 3D setup. Vary one physical cause at a time.

**Exit.** A second developer can reconstruct the assumptions, identify what is measured on the donor and list which values still need bench or flight evidence. No installation-specific source acquisition may block an explicitly labeled analytical prototype.

## BG-02 · Derive the airframe and mass model

### 02a · Scale around the correct datum

Use the [Blender measurements](../research/big-gasser/2026-12-16-delivery.md#datum-and-articulation) and repeat the station extraction in the new generator. Uniform geometric scale `s = 2.6416/1.029 = 2.567153`. Scale points, pivots, gear and camera anchors once. Recompute areas with s². Mass, stiffness, hinge coefficients, drag and servo speed require their own estimates.

| Quantity | Proposed reference | Method |
| --- | ---: | --- |
| Span, length, tail span | 2.6416, 2.2190, 1.0885 m | Uniform donor geometry |
| Root and tip chord | 0.62167, 0.32898 m | Straight projected leading and trailing edges, carry-through included |
| Wing area, aspect ratio | 1.25563 m², 5.557 | Trapezoid integral, b²/S |
| Coefficient chord, mean aerodynamic chord (MAC) | 0.47533, 0.49035 m | S/b for solver coefficients. Trapezoidal MAC for balance |
| MAC leading edge | 0.01280 m aft of centreline LE | Sweep at the MAC station |
| Spanwise start/end of aileron | 0.2965 / 1.3182 m each side | Film bounds. Reconstruct hinge line and gaps |
| Wing plane below nominal axis | 87.7 mm | Scale donor offset. Revisit if thrust line moves |

For taper λ = tip/root, compute MAC as `2 c_root (1+λ+λ²)/(3(1+λ))`, its span station as `b (1+2λ)/(6(1+λ))` and LE setback as 0.0216 times that station. The scaled fuselage is about **0.36 m shorter** than the published Extreme Flight length. Keep the silhouette and derive actual horizontal and vertical tail planforms, aerodynamic centres, moment arms, volume ratios and damping. Preserve the difference in pitch and yaw response. Reject an invisible fuselage stretch or an unexplained change in control gain.

### 02b · Close a candidate balance sheet

This is a **worked estimate** for the first generator and a sensitivity study. Positions are millimetres in the authored LE frame, aft/right/up. Paired entries give combined mass, split equally at ±y. A grouped coordinate is a centroid approximation. Split wing and tail panels, actuators, shell, wiring and spinning parts into real stations before release. The fuselage centroid is a design choice to reach about 30% MAC. It is a priority measurement.

| Group | kg | x | y | z |
| --- | ---: | ---: | ---: | ---: |
| Engine | 2.300 | −273 | 0 | 0 |
| Twin mufflers | 0.330 | −180 | ±130 | −135 |
| Ignition | 0.202 | −100 | 0 | −60 |
| Propeller and spinner | 0.250 | −386 | 0 | 0 |
| Mount and cowl | 0.430 | −215 | 0 | 0 |
| Wings, tube and ailerons | 2.420 | 200 | ±630 | −88 |
| Fuselage structure | 2.950 | 255 | 0 | −5 |
| Tail surfaces | 0.660 | 1470 | 0 | 80 |
| Main gear and wheels | 0.800 | 20 | ±245 | −304 |
| Tailwheel assembly | 0.075 | 1600 | 0 | −128 |
| Four aileron servos | 0.324 | 291 | ±750 | −100 |
| Two elevator servos | 0.162 | 1360 | ±80 | 36 |
| Rudder servo | 0.081 | 390 | 0 | −30 |
| Throttle servo | 0.062 | −142 | 0 | −30 |
| Receiver/ignition packs | 0.410 | −120 | ±85 | −60 |
| Tank shell, plumbing and mounts | 0.140 | 178 | 0 | −40 |
| Pilot and canopy | 0.374 | 417 | 0 | 132 |
| Receiver, switches, wiring and linkages | 0.330 | 144 | 0 | −40 |
| Gasoline premix, 0.90 L full | 0.6731 | 178 | 0 | −40 |

The [GP manual, page 3](https://www.gpengine.world/archive/news/item/GP%20Engine_Instruction%20Manual_updated%202023.6.28.pdf#page=3) lists the GP123 V2 at 2,300 g net with ignition and mufflers listed separately. Count each once. Confirm the actual installed mass including plugs and fasteners on a scale. Servo masses use the hardware below. All other group masses and all stations are estimates. Smoke starts as a visual effect with no extra consumable.

Use the [fuel registry](../../app/data/fuels/openrc-fuel-registry.json) `gasoline_premix_40_1`, estimated 0.74785 kg/L at 288.15 K. The 0.90 L capacity is a choice within the [GP manual's tank class](https://www.gpengine.world/archive/news/item/GP%20Engine_Instruction%20Manual_updated%202023.6.28.pdf). Fit and measure the actual box volume, unusable remainder and feed. Dry is a balance case. Flight at exhaustion still carries unusable liquid.

| Geometric balance case | Mass | x CG | % MAC | Loading |
| --- | ---: | ---: | ---: | ---: |
| Dry | 12.300 kg | 159.56 mm | 29.93 | 9.80 kg/m² |
| 0.45 L | 12.637 kg | 160.05 mm | 30.03 | 10.06 kg/m² |
| 0.90 L | 12.973 kg | 160.52 mm | 30.12 | 10.33 kg/m² |

Confirm Σm, Σmr/Σm and the full inertia tensor independently. As a check on signs and units, treating the listed dry groups as **points** gives CG (159.56, 0, −41.40) mm and FRD inertia `[1.297, 2.354, 3.458, 0, −0.120, 0]` kg·m² in contract order. These omit the intrinsic inertias. Add distributed panel and body dimensions, avoid double-counting rotating mass and measure rotor inertia separately for the shaft and gyroscopic terms. Require a positive definite tensor and eigenvalue triangle inequalities. Confirm with a component weigh-in, level balance about two supports and bifilar measurements or comparable measured inertias.

Sweep dry mass ±5%, nominal CG at 27/30/33% MAC (145/160/175 mm), roll and pitch inertia separately ±20%, and full/half/residual fuel. Move real items in the inventory and recalculate the tensor. Keep a fixed reference datum O and transfer each stage's forces to the live CG once. Report trim, stick force proxy, static margin `(x_NP−x_CG)/MAC`, damping and recovery. Require a stable initial precision trim and recoverability before admitting any aft setup. A static margin needs derivatives measured at the same condition and coefficient reference.

### 02c · Check ground behavior before enlarging the prop

At this scale the original 9-inch prop would be only 0.587 m in diameter. Use a separate 0.7112 m disk and update every prop probe, blur radius and inertia. The donor main track scales to 507 mm, wheel diameter to 135 mm. For level, uncompressed mains and an axial prop the hub height is about 440 mm, giving **84 mm** ideal tip clearance. A 5° nose-down change over the roughly 392 mm hub-to-main longitudinal arm alone costs about 34 mm. Treat compression, grass, bounce, steering, roll, thrust angle and runway slope explicitly.

Derive tire profile, static loads, spring/damper travel, rolling resistance, side force, breakaway, linked tailwheel and hull from this installation. Test three-point rest, tail-up acceleration, braking, crosswind weathervaning, rough grass, one-wheel touchdown, flare, go-around and reserve drop. Log minimum swept disk and cowl clearance, wheel compression, contact impulses and pitch at first strike. Require no false strikes in the declared normal envelope, real strikes in controlled negative fixtures and aligned visual/contact landmarks. Resolve a failure by revisiting gear or prop selection, preserving accurate contact geometry.

## BG-03 · Build the gasoline installation

### 03a · Distinguish ratings from observed operating points

| Evidence | Use in the model |
| --- | --- |
| [GP specifications](https://www.gpengine.world/product/17/25) and [June 2023 manual p. 6](https://www.gpengine.world/archive/news/item/GP%20Engine_Instruction%20Manual_updated%202023.6.28.pdf#page=6) | Two cylinders, 123 cc, catalog 12 hp (about 8.95 kW assuming mechanical hp), 1,500–8,900 rpm. Manual recommends at most 7,300 rpm on the ground. Do not impose 8.95 kW at every speed or use the upper rating as static trim |
| [Falcon prop field observations](https://aerobatx.co.uk/shop/index.php?post_id=2&route=extension%2Fd_blog_module%2Fpost) | GP123, stock mufflers, 28×10 at 6,950 rpm at 3,300 ft and 6,700 at 5,000 ft. Other trials include 27×11 at 6,930 and 29×9 at 6,750 at 3,300 ft. Atmosphere and engine condition incompletely specified |
| [DA-120 test, RC Sport Flyer Dec 2010 p. 5 of PDF](https://rcflyernews.com/wp-content/uploads/2012/01/DA120_Engine_Test.pdf#page=5) and [tester’s carbon-prop record](https://www.youtube.com/watch?v=-T0ZzQ9g2Is) | Indexed review gives 55.1 lbf ≈245 N at 6,800 rpm on a Mejzlik 28×10. Direct PDF access was unreliable. Different twin and prop, useful only for scale. 245 N / 127.2 N ≈1.93 static thrust/weight |
| [Zanzottera and Mejzlik 28×10 EVO performance tables](https://www.zanzotteraengines.com/wp-content/uploads/2025/08/0127_Zanzottera-motor-101HS_Mejzlik-28x10-2B-EVO-rev02.pdf#page=2) | Simulated advancing prop performance for a different engine. Use to challenge the shape and extrapolation of a table. Do not pool it with measured Falcon or DA points |

Take a Falcon 28×10 carbon two-blade as the baseline identity. Record exact series before claiming a match. A second prop is a controlled investigation after baseline closure. Catalog pitch × RPM gives **29.42 m/s** at 6,950 rpm. Pitch speed neither caps airspeed nor predicts the level pass. Find the zero of excess thrust with trim, airframe drag and in-flight unloading solved together.

### 03b · Fit the first shaft model

1. Follow the [P-51 finite gasoline layout](../../app/data/aircraft/p51d_mustang_120.json) and [shaft contract](../PROPULSION-CORE-PLAN.md). Use conventional controls, `fixed_taildragger`, `single_tractor`, `glow_prop` as the existing combustion solver tag, positive rotor inertia, an explicit shaft, `finite_liquid_fuel`, bound tank and `gasoline_bsfc_v1`. Use coupled RK4. The P-51's four blades, drag, wake geometry and power curve stay on the P-51.
2. Obtain a prop-specific geometry or manufacturer map, or derive a labeled blade-element estimate following [P51-05](../../research/p51/p51-05/). Fit paired Ct and Cp against advance ratio `J=V_axial/(nD)` with n in rev/s. Check `T=Ct ρ n² D⁴`, `P=Cp ρ n³ D⁵`, `Q=P/(2πn)` and propulsive efficiency in driven forward flight. Bound interpolation explicitly. Test startup, zero rotation, negative inflow, unloading and braking domains separately. A static thrust observation cannot identify both curves.
3. Identify brake power vs rpm, friction, idle and partial admission, rotor inertia and engine charge correction. Verify `I dω/dt = Q_engine − Q_prop` over a transient and account for body reaction and rotor momentum once. Check energy over a step, including friction, and record the residual. Compare an axial trial to the class 3° right/0° down choice with the **same compatible wake model**. Smooth slipstream currently requires an axial shaft. Keep the first visual and shaft coaxial until the tilted installation passes both geometry and load tests.
4. Fit consumption from timed idle and loaded burn. [P-51 estimates](../../app/data/aircraft/p51d_mustang_120.json) of 0.50 kg/kWh and 0.00008 kg/s idle may seed a sensitivity case. Integrate idle plus BSFC on excess shaft power according to the installed law. Verify usable mass, residual, source latch and repeatable cutoff. Do not assume gasoline models simulate clunk motion, slosh, mixture faults, restart or full windmilling behavior. [Liquid fuel limits](../FUEL-SYSTEM.md)

**Map and inflow limits.** The inherited [gasoline propeller path](../../app/physics/propulsion.gd) clamps negative axial advance to J = 0 and returns zero table thrust and torque below `STOPPED_RPM`. Positive-J braking can still be modeled with suitable data. A tailslide, reverse inflow or stopped-disc drag needs a separate signed-flow/low-speed law before a realism claim. Flag excursions in BG-09.

Ordinary gasoline stages use datum air. [Explicit spatial flow](../WIND-ATMOSPHERE-REFERENCE.md) supplies complete hub velocity including ω × r even for a uniform field. With the hub roughly 0.546 m forward of CG, 2 rad/s in pitch or yaw changes crossflow by about 1.1 m/s. Compare both paths in matched uniform air at zero and nonzero rates, including [native stage selection](../../research/native-kernel/src/nk_stage.hpp). Never add the rotation twice. Quantify the resulting incidence, P-factor and wake differences. If material, qualify a common opt-in hub law on this plane and the P-51 before attributing the effect to CG.

### 03c · Measure the throttle the pilot feels

For each known installation capture throttle command, actual carb position if observable, tachometer, thrust, torque, fuel mass, density, prop and exhaust identity. Use steady points at idle and 10% increments, extra points around weight support, and repeated 10→40, 40→70, 70→100, 100→30% steps. Run both directions, short pulses and a re-open after prolonged idle. Measure onset, t10/t50/t90, overshoot, decay, thrust gradient per 5% command, and differences between spool-up and spool-down. Retain a separate sequence for validation.

The existing [gasoline law](../../app/physics/propulsion.gd) admits power using throttle. Check near-hover resolution before adding anything. If a measured carb delay or linkage nonlinearity remains after matching prop inertia and torque, add a separate installed throttle actuator through the shared model. Never hide it in pitch smoothing, audio lag or a second RPM time constant. Locate the actual throttle for vertical force equilibrium including airframe losses and torque balance. Report insufficient authority, dead zones or an abrupt crossing. Do not impose hover at half stick.

**Exit.** Show torque closure, stable equilibria, fuel and event checks, a bounded RPM/thrust-vs-speed plot and a documented transient comparison. Flag every band outside measurement coverage.

## BG-04 · Control response and servo dynamics

### 04a · Define travel before tuning feel

Numbers below are **candidate software settings**. A/E/R means aileron, elevator and rudder. Degrees refer to surface deflection from neutral. The [Extreme Flight sheet](https://extremeflightrc.com/cdn/shop/files/DATASHEET_104_Extra_NG_3cb0eca5-c117-4b60-9b65-5979bd3358b4.pdf?v=7463632038284693398) supports low settings around 20/10–12/20° and high around 38 up, 37 down / 50–55 / 45° or more. It uses substantially more expo on high. These values assume its own linkages and transmitter.

| Configuration | A / E / R travel | Expo A / E / R | Meaning |
| --- | --- | --- | --- |
| Donor-limited precision | 20 / 11 / 20° | 20 / 20 / 55% | Author Normal fractions 20/30, 11/35, 20/35 for the first engineering flight |
| Donor-limited full | 30 / 35 / 35° | 0 / 0 / 0% in simulator Full | Establish maximum **existing** geometry response. Test high expo separately on an identified transmitter |
| Proposed 3D hardware | 38 up, 37 down / 50 / 45° | 55 / 55 / 65% starting comparison | Conditional on new linkage, clearance, authority and profile tests. Explore 55° elevator separately |
| Precision on revised hardware | 20 up, about 19.5 down / 11 / 20° | 20 / 20 / 55% | Recompute normal fractions as 20/38, 11/50, 20/45. Differential persists |

Keep the donor limits until the real rig can follow the new geometry. An offline sensitivity run with higher travel must identify any visual mismatch. For a playable 3D branch, make the minimum necessary clearance and linkage changes in a generated working copy or choose a lower, demonstrated envelope. Never allow the mesh to stop at 35° while the solver uses 50°. Defer cosmetic remodeling. The [current validator](../../app/physics/aircraft_data.gd) caps ordinary maximum deflections at 60°. There is no initial tumbling override.

### 04b · Separate the pilot, the actuator and the airframe

Trace device sample → calibrated axis → selected owner of travel/expo → trim and saturation → tick command → failure policy → actual servo position → achieved surface deflection → aerodynamic moment → body rate → accepted visual and audio state. Give each channel a timestamp or tick. For roll, positive command raises the right aileron. Verify elevator-up and rudder-right against [surface conversion](../../app/physics/control_surfaces.gd) and FRD signs.

- [Commands](../../app/input/commands.gd) uses `u = travel × ((1−e)x + e x³)`. With precision aileron and 20% expo, half stick commands 8.5°. With 38° and 55% expo, it commands 11.16° up. Centre slopes are 16 and 17.1° per unit stick respectively. This gives similar fine roll control while allowing a much faster last third. On pitch the equivalent slopes are **8.8 vs 22.5**. Evaluate that difference explicitly during hover corrections. Test 60% and 70% pitch expo as controlled alternatives. Do not make every axis feel alike.
- [FlightSession](../../app/sim/flight_session.gd) applies Normal, Sport or Full. Sport opens roll travel and leaves pitch/yaw reduced. The stock Big Gasser uses the optional `controls.rates.sport.aileron_expo` value of 46.67% to match Normal roll slope at centre for simulator-shaped linear inputs. Omitting the override preserves the Normal roll expo. Full omits aircraft expo. A transmitter-owned profile supplies shaped commands. A simulator-owned radio sends linear axes. A gamepad already has device expo. Preserve external-driver semantics and add trims after rates. Record which mode actually ran.
- For the first comparison use a calibrated physical radio with documented output curves and no simulator reshaping. For equivalent selectable 3D behavior on other devices, propose an **optional shared** high-rate profile through D6 and AS, with explicit ownership, UI, switch pairing, descriptor validation and backward-compatible Normal/Sport/Full. Keep a device-specific curve single-applied. Do not invent unsupported fields in this aircraft JSON.
- Verify both directions at 0, 5, 10, 25, 50, 75 and 100% stick, trim extremes, reversals, mid-stick rate changes, off-centre reconnect, loss of focus, polarity, endpoints, AUX conflicts and recovery. Check requested vs flown travel on keyboard, short-stick gamepad, calibrated joystick and representative physical radio. No attitude assist, speed-dependent input attenuation or automatic hover stabilization.

### 04c · Quantify the first actuator approximation

Choose a **7.4 V comparison point**. [Team Savox SB-2290SG](https://www.teamsavox.com/product/sb-2290sg/) lists 81 g, 0.13 s/60° and 55 kgf·cm (5.39 N·m). [SB-2262SG](https://www.teamsavox.com/product/sb-2262sg/) lists 62 g, 0.08 s/60° and 25 kgf·cm (2.45 N·m). Use two servos per aileron, one per elevator half, one rudder and one throttle for the physical inventory. This totals 629 g. The donor visually represents four driven channels. Describe it as a simplified linkage until the extra hardware is modeled. The comparator uses catalog ratings under unspecified installation load.

At 0.13 s/60°, nominal shaft speed is 461.5°/s. The donor's 45–47° shaft excursions imply about 98–102 ms neutral to endpoint before load, frame delay or settling. Start the **common** `controls.servo_full_throw_time` at 0.100 s and compare 0.080 / 0.125 / 0.160 s. [ControlActuators](../../app/physics/control_actuators.gd) slews in normalized units. At 240 Hz the baseline step is 1/24 of maximum, about 24 ticks to full and 48 for reversal, 1.25°/tick roll and 1.46°/tick pitch/yaw. Test floating-point endpoint tolerance. A 20° step on a 30° surface should take about 16 ticks. Reduced travel must not slow the shaft. The common time omits product-specific acceleration, holding error, loading and bus sag.

For higher travel, solve the new geometry. For a simple parallel linkage `sin δ ≈ (r_servo/r_horn) sin θ`. A 1.5-inch servo arm and assumed 1.75-inch horn give 37.3° surface at 45° shaft, or 97.5 ms at the catalog speed. A longer horn reduces torque demand but needs more shaft travel. Verify the four-bar or cable path, offsets, end stops, over-centre limits, opposite-direction error and clearance. Recompute the time from shaft angle for each revised installation.

### 04d · Qualify load-dependent response where it changes flight

Coordinate [D6-SAV](savox-servos.md) and [D6-SRV](servo-dynamics.md) in their existing order, including the Stik and P-51 comparison installations. This aircraft supplies a high-deflection case. Current ordinary flight has one shared normalized rate. The opt-in electric interval adapter does not provide a gasoline servo model.

1. Compute local hinge load as `H = ½ ρ V_local² S_f c_f C_h` with the same local angles, propwash, sideslip and rotation used for aero. Derive moving area, chord, balance, seal and hinge axis. The donor audit's half-wetted-area proxy scales to 0.104 m² and 0.092 m chord per aileron. For an illustrative `|Ch|=0.6×20π/180` at zero incidence, H is 0.49 N·m at 20 m/s and 1.97 at 40 m/s. This fourfold change is the test signal. Replace the proxy with projected areas and measured coefficients. Never extend this linear example through 50° or stalled flow.
2. Transfer opposing torque using virtual work `|T_servo| = |H dδ/dθ|/η`. Check paired-servo alignment and current sharing, unequal centering, stiffness, binding and a single weak servo. Do not double nameplate torque by assumption. Do not apply hinge torque again to the rigid body. Keep assisting load, backdrive, stall and holding droop distinct.
3. Request synchronized shaft/surface angle, pulse width, supply voltage, current and applied torque traces. Run small steps, full strokes, reversals and holds in both directions at multiple voltages and loads. Separate delay, dead band, slew, overshoot and recovery. [KST's X20 comparison](https://www.kstsz.com/kstsz_Product_2063920722.html) lists 0.13 s unloaded and 0.22 s rated per 60° at 7.4 V. The precise rated-load pairing needs confirmation. A line between speed and stall torque is a sensitivity model only.
4. If the common slew misses repeatable data, add installed per-axis dynamics through the shared law. Model frame phase explicitly when needed, including non-integer periods. A PWM frequency above 240 Hz cannot be simulated by one pulse per tick. Hold supply voltage fixed for the first load experiment. Receiver supply, brownout, thermal limits and damage need separate evidence and capability gates. A paired installation must reduce to the actual four surfaces deterministically. Split-elevator asymmetry requires a new surface contract.

**Exit.** Compare command, shaft, surface and airframe step plots side by side. Attribute late response to the correct layer. Keep a baseline result labeled common-slew if loaded measurements are missing. A precision pass cannot qualify loaded full-rate reversals.

## BG-05 · Predict airspeed and low-speed control authority

### 05a · Identify the speed envelope

At 12.973 kg, S = 1.25563 m² and ρ = 1.225 kg/m³, weight loading is 101.3 N/m². The steady, wings-level, power-off estimate `Vs = sqrt(2W/(ρ S CLmax))` gives **10.87–12.86 m/s (39–46 km/h)** for an assumed CLmax of 1.4…1.0. This spans hypotheses for a clean airframe. Compare the measured break, sustained minimum speed, stall warning and departure separately. A powered harrier can be slower. In a coordinated level 60° bank the quasi-steady stall-speed factor is √2 before power or dynamic effects.

| Test regime | Initial request, sea-level still air | What to determine |
| --- | --- | --- |
| Stall, glide and landing | Start at 20 m/s, decelerate through break. Approach from 1.3× the measured reference stall speed | Sink, float, idle thrust, flare margin, touchdown and powered/unpowered difference |
| Precision and response | Trim at 18, 24, 30 m/s where feasible | Throttle, elevator trim, roll/pitch/yaw gain, stop accuracy and drag |
| Fast pass | Solve trim and torque from 20 to 50 m/s in 2 m/s increments, refine near crossings | Stable maximum level true airspeed, loaded rpm, time and distance to accelerate, control load versus speed |
| Vertical | Matched 22 and 30 m/s entries if reachable, then pull vertical | Energy loss through pull, climb at 1/2/3 s, speed decay, sustained climb, prop unload |
| Hover and harrier | Vertical body at near-zero translation, then 0/3/6/9 m/s inflow cases | Equilibrium, torque margin, tail authority, sink and wing rock. Treat reverse flow separately |

These speeds specify experiments. Reject unreachable trims, guard overspeed and report the edge of supported prop and aero data. The [AOPA account of a fast 104-inch Extra](https://www.aopa.org/news-and-media/all-news/2015/may/14/triple-tree-joe-nall-week) lacks a measured level-flight condition. No matched GP123 airspeed or roll trace was identified. **Do not tune to a headline top speed**, the EP's 767°/s simulation result or a full-scale Extra specification.

Build the level-speed curve from simultaneous zero longitudinal acceleration, zero pitching moment, vertical balance and shaft equilibrium. Verify by accelerating from below and decelerating from above with an altitude-holding test pilot. Flag hidden dives, throttle saturation and loss of trim. Log true airspeed, ground velocity, height change, density, RPM, J, Ct, Cp, thrust, drag and net power. Use reciprocal headings and measured wind for field comparisons. Separate still-air level speed, downwind groundspeed, downline peak and nominal pitch speed.

### 05b · Fit attached and separated flow in order

1. Derive planform stations, incidence, section thickness, surface spans and control fractions. Sample actual profiles before selecting a symmetric section proxy. At mean chord and ν ≈ 1.5×10⁻⁵ m²/s, Re spans about 0.38–1.27 million between 12 and 40 m/s. Include lower tip and local tail Reynolds numbers. Record roughness and transition uncertainty.
2. Start from the existing local wing strips, horizontal/vertical tail, induced flow, damping, low-speed safeguards and ground effect where admitted. Derive dimensional moments about the actual CG. Fit upright/inverted trim slopes and low-angle control derivatives first. Use measured glide or deceleration to separate airframe drag from prop braking. Estimate parasite, induced, large-control and side-area drag independently. Compare oracle vs local loads and sideslip response.
3. Test lift, drag, side force and moments over signed α, β, rates and deflections, including ±90°, wraparound and near-zero speed. Compare left/right symmetry with power off, mirrored upright/inverted behavior where geometry permits, and the powered asymmetry when torque, P-factor and swirl return. At zero relative flow report local vectors and load limits. Do not infer α from attitude alone.
4. A knife edge exposes missing fuselage side force and coupling. A snap exposes asymmetric stall onset and recovery. A harrier exposes separated-flow history. Compare slow and fast entries at identical instantaneous α and rates. [Dantsker and Selig, 2.6 m Sukhoi, §§IV–V](https://m-selig.ae.illinois.edu/pubs/DantskerSelig-2015-AIAA-2015-2568-HighAngleFlight.pdf#page=9) measured stalls and descending harriers at 100 Hz and found hysteresis. Use their measurement method and distinguish a windmilling descent from a powered harrier. Do not transplant the reported oscillation frequency. Add dynamic separation or a new side-force law only after a reproducible residual and independent holdout.

### 05c · Determine whether the pilot can arrest a torque roll

[Slipstream](../../app/physics/slipstream.gd) now adds a low-speed wing increment for the Gasser alongside the existing tail increment. The [sensitivity comparison](../research/big-gasser/2026-12-16-powered-3d.md) brackets the unmeasured wake width. Fuselage scrubbing and feedback of the powered wing load into tail downwash remain open.

- At ideal static thrust equal to weight, disk induction `sqrt(T/(2ρA))` is about 11.4 m/s. The inboard aileron reference is 0.309 m radially from the shaft, about 0.854 m (1.20 prop diameters) aft of the hub at the inboard hinge. Projecting the full disk onto the wing gives only 48 mm of potential overlap per side. An ideal contracted far wake of radius 0.251 m misses the aileron. Neither approximation determines the finite-distance velocity field.
- [Deters, Ananda and Selig](https://commons.erau.edu/publication/957/) measured a wing splitting a small propeller wake. [Ol et al., Edge 540 tunnel tests, figs. 10–11](https://www.researchgate.net/publication/268468073_Wind_Tunnel_Evaluation_of_Powered_Static_Aerodynamics_of_an_Aerobatic_UAV) found much stronger powered pitch/yaw benefits than roll. [Selig's aerobatic simulation study](https://m-selig.ae.illinois.edu/pubs/Selig-2014-JofAC-FlightSim-FINAL.pdf) motivates local-flow treatment. These sources inform test design. The donor's actual powered moments remain unknown.
- Hold attitude, air velocity and zero body rates fixed in a load evaluator. At idle, near support and full power sweep ±5/15/30° aileron with neutral tail. Extract `[Mx(+δ)−Mx(−δ)]/2` and the neutral moment separately. Repeat for elevator and rudder. Vary forward speed, crossflow and vertical descent. Record wing, each tail half, fin, shaft, gyro and offset contributions. Then release the body. Solve for simultaneous thrust, pitch, yaw and roll balance and plot remaining control travel both ways.
- Check the wing increment against measured axial and swirl velocities across the hinge and signed rolling moments. Measure the tail response before adding wing-induced downwash to the powered increment. Exercise cut, restart, side drift and reverse flow. Qualify each additional tractor independently.

**Exit.** Report separately whether the aircraft can hover with continuous torque roll, arrest that roll, reverse it and accelerate vertically. If a held hover requires saturated controls or unsupported physics, retain the limitation. Revisit the true inboard control area or balancing geometry in the next model revision instead of masking it with expo.

## BG-06 · Integrate through the existing C++ and reference paths

### 06a · Data and admission

- Generate `openrc-aircraft v2` with `openrc-le-frd-v1`, units and `{value, unit, kind, source}`. Declare `physical_identity_version: 1`, stable IDs for inventory, surface roles, installation, contacts and hull, explicit gasoline energy source, tank shell/liquid bindings, start trim and initial fill. Reject duplicate IDs, inconsistent loading/CG, nonphysical inertia, unsupported combinations, missing wheel data, invalid tables and unknown quantities. Keep the accepted flight intact on rejection.
- Run the data-only route of the [flight battery](../../research/flight-test/README.md) with the new record before catalog inclusion. Use a private technical fixture until the base model and dependent records are ready. Keep the flight path identical to normal fixed-wing sessions. No dedicated simulator, per-ID kernel branches or render-derived state.
- Keep generator logic in the owning Python pipeline, specification and transactions in GDScript, repeated numerical evaluation in the qualified C++ GDExtension. The existing gasoline evaluator should be the first implementation. Extend a shared law only for a demonstrated gap.

### 06b · Assign the implementation boundaries

| Change | Reference and data owner | Native boundary and proof |
| --- | --- | --- |
| Gas torque, prop inflow, acceleration and cutoff | [Propulsion](../../app/physics/propulsion.gd), [liquid adapter](../../app/sim/liquid_fuel_flight.gd), [fuel](../FUEL-SYSTEM.md) | [Liquid propulsion](../../research/native-kernel/src/nk_liquid_propulsion.hpp), [stage](../../research/native-kernel/src/nk_liquid_stage.hpp) and [prop](../../research/native-kernel/src/nk_prop.hpp). Match shaft torque, consumption and terminal event tick |
| Local force and moment, tail and wing wash | [Aero](../../app/physics/aero.gd), [slipstream](../../app/physics/slipstream.gd), [body loads](../../app/physics/dynamics.gd) | [Aero](../../research/native-kernel/src/nk_aero.hpp) and [wake](../../research/native-kernel/src/nk_wake.hpp). Compare each contribution at identical trial state and flow |
| Surface and throttle state | [FlightSession](../../app/sim/flight_session.gd), [actuator law](../../app/physics/control_actuators.gd), [control surfaces](../../app/physics/control_surfaces.gd) | Keep sampled command preparation in its owner. A new integrated law needs prepared immutable data, native layout/decoder, stage evaluation, state/version guards and parity before production |
| Model, camera, effects and audio | [Package bindings](../aircraft/model-packages.md), [presentation](../../app/render/airplane.gd), [audio](../AUDIO-PLAN.md) | Consume accepted detached values. No change to force calculation, physics clocks, seeds or command sampling |

For any new physical capability extend registry, structural specification, schemas, validator, compiler, normalized model, state/reset, native admission, metadata, checkpoint and replay together. Use float64 throughout. Preserve reduction order, accepted floating-point flags and failure handling. Avoid hot-path allocation, string lookup or mesh queries. The fixed 240 Hz kernel owns publication and rollback. Never advance persistent state from an RK trial callback.

### 06c · Prove behavior before judging feel

Follow [numerical checks](../tools/physics.md#numerical-change-checks) and [backend policy](../STACK.md#native-backend-policy). Compare independent component oracles, zero-input limits, left/right mirrors and integrated force, moment and energy balances. For sensitive changes refine 240/480/960 Hz **offline**, keeping physical input times and sample policy fixed. Compare common-time states, peak rates, crossings, phase delay and event order. Keep production at 240 Hz.

Use [native selection and receipts](../../research/native-kernel/README.md#normal-flight-backend-selection). Assert actual stage/backend and native work on airborne, contact and depleted-fuel cases. Match every accepted state and event byte for byte to reference on the qualified build. Exercise pause/reset, restart, restore around a reversal and depletion, failed trial, invalid reload, replay and forced reference fallback. Test a refused checkpoint on changed law or layout. A fallback pass supplies no native timing or handling evidence.

Start from `test_servo.gd`, `test_propulsion.gd`, `test_liquid_fuel_session.gd`, `test_native_liquid_store.gd`, `test_native_liquid_terminal.gd`, `test_slipstream_scalar.gd` and `test_extra_300_native_flight.gd` in [app/tests](../../app/tests/). Add the new installation to affected conformance and refusal cases. Keep the Stik as flight reference, EP as articulation regression, P-51 and Corsair as gasoline consumers. Exercise a second affected family for shared controller, fuel, contact, presentation or audio changes. Follow the [checked runner and scope](../tools/shared.md#verification-scope).

## BG-07 · Use the existing artwork

### 07a · First import

Take the optimized Base scene as the editable source and v19 game exports as comparison assets. Use a pinned offline generator on working copies. Attempt all required glTF extensions through the actual pinned importer and an exported package. If unsupported, regenerate uncompressed GLBs from the optimized scenes or decode offline with pinned tools, preserving vertices, tangents, mirrored winding, alpha, normal maps, UVs, shape-key weights and pivots. Verify against the supplier's images and a decoded inspection. Preserve the original files. Audit script dependencies and paths before executing any supplier pipeline.

Follow the [version 2 imported model contract](../aircraft/model-packages.md#import-an-articulated-scene). Generate a common rest hierarchy for all four liveries with unique files, import sidecars and hashes. Map `Extra300_root` to `airplane`, `Pivote_Helice` to the rotor frame and `propeller`, and the four surface pivots to signed local +X `*_hinge` wrappers. Rebase the vertical rudder axis correctly. Bind main and tail spin, and steering separately so the rudder parent does not steer the tailwheel twice. Generate `extras.openrc_section` for each required mesh/pivot before merging compatible surfaces. Preserve section identity across impact.

### 07b · Minimal gas conversion and movement

Use the delivered fuselage, wing, covering, pilot and canopy. Suppress the LiPo, ESC, motor bell, electric markings and rotor internals in the generated model where visible. Reuse the existing blades as an explicitly visual interim proxy sized around the hub to the **physical diameter**, with spinner fit checked separately. Never infer the gas prop map from that blade shape. Keep the assembly light. Defer new engine art, detailed exhaust and extra servo meshes. Temporary installed landmarks must locate the shaft, prop plane, exhaust and collision disk even where hardware is simplified.

Use achieved surface angles individually, including trim, differential, rate limiting and faults. Sample the donor linkage clip per channel only after verifying rest transforms and coverage against each optimized scene. Reuse the [EP linkage approach](../../research/extra-300-electric/README.md#presentation) where applicable. Never play the entire animation as a canned maneuver. If the generic importer cannot articulate a linkage, add a reusable binding with neutral and endpoint checks or leave unverified internals hidden. Inspect tail relief, cable and rod paths through combined poses and continuous sweeps. Re-run after changing horns or travel. In a crash retain the last accepted pose and release only tagged parts.

### 07c · Four finishes and distance detail

Make Base, Transparent, Hot Rod and Delirio liveries of one aircraft. Preserve the different visible structure, transparency, material groups and painted surfaces. Check alternate selection, saved preference, fallback on invalid data, previews, simultaneous instances, Workshop and wreck. Compare a complete identical control tape across all finishes and graphics settings for equal physical states.

The [v19 export counts](../research/big-gasser/2026-12-16-delivery.md#game-export-inventory) drop sharply at LOD4. The donor's 0.37/1.5/5.6/15/47 m distances scale to about 0.95/3.85/14.4/38.5/121 m **only at equal viewing geometry**. Compare Godot mesh LODs on a single generated GLB per livery first. If explicit distant proxies improve measured cost and visibility, add a shared screen-coverage switch with hysteresis, preserving control poses and the rotating prop. Avoid loading 24 GLBs at once. Do not let absent distant wheel pivots change physical state.

Inspect neutral, full combined deflections, inverted contrast and rapid passes through each transition. Check transparent sorting, cockpit, shadows, reflected normals, blur direction and wingtip readability. Capture pilot, chase and inspection views at 1920×1080 first, higher resolutions next, 720p last. On Apple Silicon Retina use the [native-pixel policy](apple-silicon-performance.md). Measure draw calls, primitives, memory, frame percentiles and transition spikes by quality level on real target devices. No performance conclusion follows from Blender counts alone.

## BG-08 · Sound and smoke

### 08a · Make the pilot hear the load change

Use [PowertrainAudio](../../app/audio/powertrain_audio.gd) with the gasoline family, two blades and the existing gasoline bank as a labeled placeholder. Resolve the installation from equipment metadata. Avoid another hard-coded aircraft exception. Obtain permission-cleared GP123 recordings with the same prop and mufflers, synchronized tachometer, mic distance, angle, gain and atmosphere. Capture idle irregularity, several steady loads, throttle jabs, slow opening, unloading, pass-by, rapid chop, coast and cutoff. Isolate ambient noise. Preserve takes and license/credit records.

Separate combustion/exhaust, intake, propeller and mechanical layers only where the recordings allow separation. Avoid doubling a prop tone already in a loop. Estimate firing orders from synchronized spectra before assigning cylinder phase. At 6,950 rpm shaft frequency is 115.8 Hz and two-blade passage 231.7 Hz. Generate/resample at audio rate from accepted RPM and load. Pulses at the 240 Hz simulation rate would alias the blade tone. Crossfade matched bands with phase and level checks, vary load at equal RPM, and preserve the exhaust bark and delayed spin-down. Reuse propagation, Doppler, distance, occlusion and camera filtering once. Avoid baking a moving flyby's Doppler into stationary loops.

Trigger [servo mechanics](../servo-retract-audio-implementation.md) from achieved motion. Expect brief gear noise in close checks and masking during a pass. No continuous buzz from a held stick without evidence. A subtle visual vibration may follow engine order in close-ups only. Keep it away from the physics, apparent control response and distant silhouette. Validate pause, reset, cutoff, camera change, clipping, seams, propagation delay and headroom in the actual mix. Compare blinded recordings at matched loudness and RPM with sound off/on to separate perception from acceleration.

### 08b · Include pilot-operated white smoke

Follow [SMOKE](../SMOKE.md) and [stock profiles](../../app/render/smoke/stock_profile.gd). Author `source_exhaust` and `show_exhaust` at a documented provisional muffler exit beneath the cowl. Confirm its local position, direction and clearance on every finish. Use one identified combined outlet for the first build. Two independent plumes need two verified exit locations and explicit profile support. Avoid a source in the spinner or at the aircraft origin.

Keep natural gasoline exhaust faint. Start show smoke off. Support H without a connected radio and assigned smoke AUX with OFF-before-rearm, including pause, disconnect and reconnect. Gate new engine-fed smoke on accepted running state. Retain old puffs as they drift. Test a vertical line, stationary hover in crosswind, rolling circle, pass, throttle chop, empty tank, crash, restart and Workshop disable. Inspect outlet tracking, gaps, density at low speed, wind and propwash appearance, sun contrast and bounded pool cost. Confirm disabled work is skipped and off/on produces the same physical tape. Smoke fluid burn, pump current and changing mass require a separate future installation. No invisible loss of gasoline for show smoke.

## BG-09 · Qualify the flight feel

### 09a · Establish the protocol

Start in still air, level runway, documented density, full fuel, no assistance, a fixed pilot location and fixed camera FOV. Record engine version, aircraft and solver hashes, actual backend, prop, mass, CG, tensor, atmosphere, tick, trim, input device, rates owner, expo, display cadence and latency. Repeat at half and near-residual fuel, on grass, then with steady crosswind and seeded gusts. Use the [existing FT card](../../research/flight-test/README.md) first. Add only missing tests and reducers. Require a fresh trim or controlled initial state for each closed-loop question.

Synchronize the physical reference where available. Capture calibrated true airspeed or wind-corrected reciprocal tracks, GNSS, attitude/body rates, actual surfaces, transmitter channels, tachometer, fuel state and a common time marker. Use high-frame-rate footage of known dimensions to corroborate timing. Record synchronization error and sensor limits. Near hover a conventional pitot can be outside its valid angle range. Use independent motion tracking and local wind. Do not infer airspeed from image size or a single downwind pass.

### 09b · Fly the cards in order

| Card | Repeatable action | Principal outputs and failure signature |
| --- | --- | --- |
| BG-FT1 · Power and runway | Stabilize idle, perform the BG-03c steps, taxi, accelerate to tail lift, rotate, climb and go around | Command→RPM→thrust→speed delay, yaw correction, distance, clearance, acceleration and initial climb. A strong top end cannot compensate for a dead midrange |
| BG-FT2 · Speed and energy | Trim at three speeds, fly reciprocal full-power passes, chop to idle, repeat with power off, then constant entry downlines | TAS vs groundspeed, altitude drift, time 18→24 and 24→30 m/s, time and distance back to 18, sink, idle vs off drag, shaft rpm and unloading. Record unreachable points |
| BG-FT3 · Precision | At 18 and 24 m/s use signed 5/10/25% doublets on each axis. Repeat at a higher reachable speed. Start with 0.25 s each way | Centre slope, latency, acceleration per degree, cross-axis response, damping and return. Compare equal stick **and** equal achieved deflection |
| BG-FT4 · Roll and stop | At matched speed and power step 25/50/100% left and right, release after 90° and 360° body-axis rotation, then reverse. Repeat Normal and high | Initial angular acceleration, p(t), peak and plateau, time to 90/360°, release-to-stop, overshoot, roll reversal, heading and height loss. Treat a missing plateau as such |
| BG-FT5 · Pitch and yaw | Short elevator and rudder steps at equal dynamic pressure, then loops, inverted lines, knife edge both ways and stall turns | q/r response, normal acceleration, radius, inverted trim, rudder demand, pitch/roll coupling and stop. Do not fit away legitimate coupling with an automatic mix |
| BG-FT6 · Stall and snap | Slow and rapid entries, upright and inverted, neutral and crossed controls, both snap directions, release and recover | Break speed/α, wing drop, rotation onset, snap vs axial roll, residual turns, height loss and recovery authority. Reject spontaneous spin lock or scripted rotation |
| BG-FT7 · Harrier | Hold 25/40/55° angle-of-attack bins where observable, vary power through sink/level/climb, repeat inverted and in a rolling harrier | Speed, sink, elevator reserve, wing-rock amplitude/spectrum, correction cadence, phase lag and coupling. Retain failed holds |
| BG-FT8 · Hover and torque roll | Enter vertically, attempt 5 s in a one-span position box. Release roll, then oppose it. Repeat with ±5% throttle pulses and a vertical exit | Neutral roll tendency, counter-aileron margin, rudder/elevator corrections, height drift, torque-roll rate, time to arrest and first 2 s of climb. A box score measures pilot plus aircraft |
| BG-FT9 · Landing and perception | Repeat approaches, flare, bounce and aborted landing, then matched fast and slow passes with smoke and audio independently toggled | Float, touchdown speed, sink recovery, rollout, smoke lag, attitude readability and audible throttle cues. Compare physics identities and states in every presentation condition |

Implement timed and angular stop rules in the test pilot, never in free flight. Bound each card by duration, input, flight envelope and recovery height. A timeout, crash or failed trim is a result. Use quaternion-derived attitude and body rates through vertical flight. Bank-angle derivatives alone are singular there.

### 09c · Measure and diagnose response

Record tick-aligned command changes, achieved deflections, angular accelerations, p/q/r, thrust, load contributions and speed. Where those channels are absent, extend a detached diagnostic recorder. Use a common event origin and instrument device-to-tick, tick-to-surface, surface-to-rate, rate-to-displayed-frame and sound separately. For a step, report the first sustained motion above the measured noise floor, t10/50/90 of the achieved change, peak and steady value. For stops, define a rate threshold and dwell before the run, integrate residual rotation and report reversals separately. Report both deg/s and `pb/(2V)` only where airspeed is meaningful.

| Symptom | Isolate first | Avoid |
| --- | --- | --- |
| Fast stick, late surface | Channel ownership, frame phase, slew, linkage, load and supply | Increasing aero effectiveness |
| Surface correct, slow roll entry but acceptable plateau | Roll inertia and transient lift | Boosting maximum throw |
| Entry correct, excessive plateau or long coast | Roll damping, speed and actual neutral return | A scripted rate cap |
| Strong vertical pull but implausible straight-line speed | Advancing Ct/Cp, in-flight rpm, trim and parasite drag | Tuning static thrust twice |
| Good cruise, no tail catch | Throttle transient, local tail velocity and tail stall | A global pitch multiplier |
| Tail works but torque roll cannot be arrested | BG-05c differential moment and neutral shaft reaction | Invisible stabilization or widening ailerons in data only |
| Correct traces, aircraft feels small or delayed | Pilot-eye distance, FOV, frame pacing, input latency, sound propagation and pitch | Retuning inertia from a camera complaint |

### 09d · Decide what the evidence supports

- Reserve independent flights before fitting. Fit steady thrust, glide, precision trim, small steps and one roll direction first. Hold out throttle reversals, another speed and fuel state, opposite rolls, powered recovery, hover and aerobatic sequences. Use at least three repeats per condition to expose variability. Fit uncertainty bands with more trials if needed. Preserve unsuccessful attempts.
- Proposed engineering comparison thresholds, pending actual instrument accuracy and repeatability, are 5% for steady rpm and level TAS, 10% for static thrust, rate plateaus and maneuver times, and 20 ms for servo t90. For near-zero channels use absolute residuals. Predeclare windows and uncertainty. If uncertainty exceeds the intended tolerance or intervals straddle the boundary, mark inconclusive and improve the measurement. Surrogate comparisons cannot pass a GP123-specific gate. Set rock, snap and recovery bands from repeated independent observations.
- Use [fixed-wing ORFL](../FLIGHT-LOGGING.md) to preserve the unchanged reference and a complete baseline for each new installation. Verify exact replay on its matching engine, source, backend and library. Compare one compatible change on the same starting tick and post-conditioning command tape. Record `solver_changed`, completeness, marker intervals, first divergence and endpoint effects. Refuse incompatible state layouts. Use equivalent new recordings for changed integration semantics. A recovered prefix is diagnostic only. Never replace a golden to hide an unexplained delta.
- Conduct randomized A/B sessions with at least two experienced giant-scale 3D pilots if available. Keep the same transmitter, pilot view, latency, field and setup. Include a repeated hidden baseline. Score centre precision, tracking, roll entry/stop, pitch bite, rudder authority, throttle resolution, hover workload, momentum, sound and landing on a 1–5 scale with maneuver-specific notes. Ask which correction felt wrong and at what speed. Proposed acceptance is at least 4/5 on speed, response, servo feel and 3D control from both pilots with no unresolved loss of control. Keep disagreements visible. Replay cannot test a changed transmitter curve or pilot adaptation.

## BG-10 · Decide whether to expose the experiment

1. **Data and packaging.** Regenerate model, customization, skin, wheel, Workshop and [damage/cost](../aircraft/damage-cost-dossiers.md) records through their owners. Register one experimental entry in [AircraftCatalog](../../app/app_state/aircraft_catalog.gd). Check selection filters, model hashes, saved variants, controller profiles, skin persistence, Home → flight → Home, direct launch, restart, crash, missing files and package imports. Test each offered combination and explicitly reject unsupported edits. Preserve existing stock IDs and saves.
2. **Runtime proof.** Run generator freshness, fleet conformance, affected consumers, numerical checks, native/reference parity, complete replay, physical-device and rendered checks. Run required CI on the stable candidate. Verify actual backend and package by platform, including the supported reference route. Measure real target hardware separately under the [host rules](../tools/test-hosts.md). No broad verification claim from a focused test.
3. **Decision record.** Keep the revision, source manifest, fit/holdout split, accepted flight logs, plots, pilot notes, screenshots, mixed sound, frame distributions, known limits and rollback ID with the evidence. Separate software correctness, physical agreement, pilot acceptance, visual/audio acceptance, asset rights and device performance. Keep `EXPERIMENTAL` visible. Missing physical measurements must remain explicit even after a successful pilot trial.
4. **Rollback.** Hide the catalog entry if it cannot load, misstates high-rate travel or suffers an unresolved control failure. Preserve old recordings and experimental saves by identity. Gate new shared capabilities independently so the Stik, EP, gasoline warbirds and other vehicles can continue on their qualified laws. Return unresolved shape or equipment changes to the next art revision.

**Highest-value evidence.** Acquire a matched GP123/28×10 torque and throttle-step series, actual dry/wet weight and inertia, loaded surface motion on the chosen linkage, and synchronized airspeed, stick and body-rate traces from a comparable 104-inch 3D aircraft. These answer different questions. Collecting only more flyby footage will not separate them.
