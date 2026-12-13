# OpenRC physics solutions · 13 December 2026

**Start with the fuel restore and the Twin Porter launch.** Both have a small code change, a failing stock maneuver and a successful isolated trial. In parallel, record the quad power balance and the X-Cell symmetry case before tuning either controller. These two tests expose errors that a pilot can otherwise compensate for with stick input.

This is the engineering companion to the [77-entry physics audit](PHYSICS-RECHECK-2026-12-13.md). It recommends one path per ID, identifies alternatives and states what would count as a fix. **No implementation has shipped from this document.** A prototype result supports a choice. A production change still needs the tests below.

[Work order](#work-order) · [Prototype results](#candidate-evidence) · [Airplanes](#airplanes-and-radio) · [Helicopter](#helicopter) · [Quad](#quad) · [Airship](#airship) · [Trucks](#trucks) · [Field and wheels](#field-and-wheels) · [Weather and energy](#weather-and-energy) · [Implementation notes](#implementation-notes) · [Runnable checks](#executable-checks) · [Replay the prototypes](#prototype-replay) · [Sources](#sources)

| Existing disposition | Entries | Decision rule |
|---|---:|---|
| P1 | 21 | First fix control, contact, energy, startup or continuity errors. Keep the control that originally passed. |
| P2 | 32 | Correct the narrower behavior with its owning component. Keep its evidence separate from nearby P1 work. |
| Model | 16 | Pick an explicit scope or qualify a higher-fidelity law. Leave unsupported coefficients provisional. |
| Validate | 6 | Reproduce or measure the discrepancy before changing a force law. |
| Perf | 1 | Require identical accepted states and measure the saving on representative hardware. |
| Fixed¹ | 1 | CT3 stays closed for the original two approaches. Keep its tests. |
| **Total** | **77** | **53 corrections, 22 modeling or validation decisions, one optimization and one regression guard.** |

**Baseline.** [Audit revision 4b01d987](https://github.com/bultodepapas/OpenRCsimulator/commit/4b01d98736304be258413ad1a9ca626170657c1b) contains the simulator code from [cf96238a](https://github.com/bultodepapas/OpenRCsimulator/tree/cf96238a9d9afb250fcde4867e59e952ec1f3464). A [comparison with main at 53a607fa](https://github.com/bultodepapas/OpenRCsimulator/compare/cf96238a9d9afb250fcde4867e59e952ec1f3464...53a607fad64c40b96eb9060af324f570dcf45ad4) found no changes under `app/physics`, `app/sim` or the aircraft, airship, ground, field, multirotor and vehicle data directories. Later ambient scenery and presentation changes were outside the test build.

## Work order

Keep each change independently revertible. The sequence below assigns **every P1 once**. Run independent tracks in parallel after capturing the baseline. Each ID in the decision tables links to the relevant implementation. The audit link above each table leads to its measured symptoms, secondary paths and tests.

| Order and owner | P1 IDs | First implementation and exit check |
|---|---|---|
| 1. Launch and controls | [FL3](#case-fl3), [EL1](#case-el1), [VD1](#case-vd1), [WN1](#case-wn1) | Invalidate stale launch state, recover a legal trim bracket, unify nitro brake intent and validate weather coverage. Four independent patches. Protect rejection of genuinely invalid inputs. |
| 2. Runway | [GP4](#case-gp4), [WH4](#case-wh4) | Bring the shaft into the idle pose solve, then qualify the aircraft brake rows. Verify equilibrium first with brakes released. Run the brake pull and release test separately. |
| 3. Flight dynamics | [H4](#case-h4), [H7](#case-h7), [D1](#case-d1) | Remove the startup singular interval, fix rotor direction and enforce a measured or explicitly provisional thrust/torque relation. Freeze the control gains through these tests. |
| 4. Control memory | [FC3](#case-fc3), [FC1](#case-fc1) | Preserve yaw authority while bounding stored heading and integral error. Replay the same tapes before and after the plant changes in step 3. |
| 5. Contact timing | [CT6](#case-ct6), [CT1](#case-ct1), [GP2](#case-gp2), [D3](#case-d3) | Correct first entry for existing probes before adding shapes. Share time ordering with touchdown, lock and depletion. Grade incidents using the state before support forces act. |
| 6. Impact mechanics | [H1](#case-h1), [H2](#case-h2), [CT2](#case-ct2), [TRK-07](#case-trk-07) | Fix the signed blade velocity before severity. Prevent mast traversal before attributing vehicle damage. Book energy once per incident. |
| 7. Integration and power-off flight | [TRK-01](#case-trk-01), [FW1](#case-fw1) | Start the stiffness study and reverse-propeller measurements early. Release only after refinement and signed-shaft checks. The two owners can work independently. |

**Cross-cutting dependencies.** Establish EL1 test results before changing pack temperature in EL2. For the quad, plan D3 and EL4 in the same integration policy. For the trucks, put wall forces into the coupled solve before measuring TRK-10 order sensitivity. For the airship, establish BL4 shape truth before attributing misses to BL3. Re-run the BL5 cost comparison after any geometry change. Keep gains, mass, controller state and rendering choices fixed when isolating the cause.

**Selection criteria.** Prefer the smallest change that restores a physical invariant and retains previously valid cases. Choose a new state variable only when history is physically necessary. A more detailed model needs an observable parameter, an identification method and an independent check. Numerical gates suggested here, including 1° or 2° controller limits, 1 mm hold drift and energy tolerances, are proposed regression targets. Installation measurements take precedence.

## Candidate evidence

Seven isolated changes were evaluated on the reference implementation. Run the [five original maneuvers](PHYSICS-RECHECK-2026-12-13.md#fifth-pass-replay) and the [fuel, landing and damage replay](PHYSICS-RECHECK-2026-12-13.md#reproduce-the-three-priority-cases) first. For D1, replace the old static-coefficient reconstruction in the measurement code with the actual stage thrust or the force balance described below.

| ID and trial | Measured before → candidate | Decision |
|---|---|---|
| FL3 · invalidate at successful restore | Restored jet pitch rate after 0.5 s at 25% fuel went from +8.39820 to +0.00290°/s. At 100% it went from −6.24508 to +0.00242°/s. Both matched direct starts after two resets. Immediate checkpoint bytes also matched. | Land the narrow invalidation with rollback and same-fill controls. Extend the identity explicitly as the trim request evolves. |
| EL1 · try an interior point on angle failure | The original solver rejected both 13 m/s starting points. An interior trial at 14 m/s recovered 14.143302 and 15.811266 m/s at the original 8° limit. The other eight aircraft/supply combinations in the five-airframe probe kept their logged results. | Keep the current refinement. Ship typed rejection reasons and a bounded search. A 14 m/s constant is specific to this example. |
| BL1 · compare two laws | In 4,320 neutral-fin samples the original had 1,071 positive local powers. Both candidates had zero above 10⁻¹⁰ W. At (−4, 1, 0) m/s, combined fin power went from +0.7114 W to −0.4930 W using perpendicular lift or −1.6974 W using reflected normal force. | Select the reflected term. At (+4, 1, 0) it retains −1.6974 W, while perpendicular lift changes it to −0.4930 W. Check reverse handling against measurements. |
| WN3 · 2% taper at both ends | At 1 mm height, radial velocity divided by height went from −0.004445 to −0.0000050 s⁻¹. The 100 m center updraft remained 1.2 m/s. | Use the product rule. Confirm the cap and the full circulation for the revised weather identity. |
| CT6 · retry the true capsule when only the padding overlaps | The Extra’s first hit changed from probe 7, 16.404 J, nonterminal, to probe 2, 77.106 J, terminal. The Stik again hit probe 25 at tick 33. | Reject this shortcut for release. The [follow-up](#why-the-second-mast-test-changes-the-recommendation) found early hits and tested a better method. |
| H7 · change only lateral flow forcing | At 18 m/s, sideways force changed from +0.94333 N to −0.94333 N. Forward force was unchanged. GDScript and a standalone C++17 header test agreed. The 45° work-rate residual against the axial case was about 0.000063 W. | Correct the sign. The existing literal-sign assertion goes red. Verify cyclic, spring and damping first. Use a shared tilt normal for exact rotation symmetry. |
| D1 · provisional axial inflow | At 30% throttle the third-second thrust work fell from 407.124 to 137.972 J. Modeled shaft work was 255.659 J. Speed along the upward body axis after 3 s changed from 27.52 to 15.96 m/s. | This large change makes flight calibration essential. Use the bounded law as a comparison fixture. Obtain paired thrust and torque data before selecting a default. |

### Why the second mast test changes the recommendation

The CT6 retry fixes the middle approach while accepting **early contact on both neighboring approaches**. On the Extra it grades the closest start on tick 32, with 86.13 µm of clearance, and the farthest at fraction 0.000127 of tick 33, with 93.53 µm of clearance. That makes the farther case occur before the middle one. The same ordering defect appears on the Stik.

For a timing reference, translate the unobstructed trajectory to each starting position and use [the simulator’s interpolated pose](../app/sim/scenery_collision.gd#L702-L718). Transform the forward point, check that the true cylinder gap changes sign between ticks 32 and 33, then bisect that gap 50 times. This is an independent contact search on a known approach, with the same interpolation as the engine. It measures timing against the model’s prescribed path.

| Aircraft and nose index | Gap at tick 32, µm | Reference fraction of tick 33 | Revised trial |
|---|---:|---:|---:|
| 6S Stik · 25 | 3.2841 | 0.00005608778 | 0.00005608775 |
| 6S Stik · 25 | 3.7770 | 0.00006450529 | 0.00006450525 |
| 6S Stik · 25 | 4.2698 | 0.00007292280 | 0.00007292276 |
| Extra 300 EP · 2 | 78.7311 | 0.00135324707 | 0.00135324704 |
| Extra 300 EP · 2 | 89.8270 | 0.00154396607 | 0.00154396602 |
| Extra 300 EP · 2 | 100.9229 | 0.00173468507 | 0.00173468502 |

**Selected path.** Use the exact unpadded segment query when attitude stays constant. For a rotating point against a static capsule, advance by a conservative fraction of true separation divided by a bound on point speed [G5](#g5). Use the closest point on the finite axis so the cap and middle share one distance. The trial uses 0.95 of the safe advance and a 10⁻¹¹ m comparison tolerance. Those values target this numerical experiment.

For shortest-arc unit quaternion endpoints with $q_0^Tq_1\geq 0$, the unnormalized interpolation reaches minimum length $\sqrt{(1+q_0^Tq_1)/2}$. Differentiating a normalized vector projects its derivative onto the tangent plane and divides by that length. Angular speed is twice the unit-quaternion derivative norm. For a rigid body point at radius r the speed bound in **meters per unit tick fraction** is therefore

```math
L=\lVert p_1-p_0\rVert+2r\lVert q_1-q_0\rVert\sqrt{\frac{2}{1+q_0^Tq_1}}.
```

The first advancing trial exhausted 64 iterations on the [fast straight graze](../app/tests/test_landscape_collision.gd#L141-L146) and fell back to the old query. This is why a green suite alone was insufficient. The straight-motion branch eliminated that exhaustion. The revised trial placed all six hits correctly within 5 × 10⁻¹¹ of a tick of the reference and passed 52 landscape collision, 17 tie-order and 51 scenery damage checks with no budget warnings. These 120 checks overlap the earlier suite and are reported separately.

**Remaining limit.** The trial retains the old handling of initial overlap, exhausted searches and boxes. Production should pass unresolved curved grazes to earliest-interval subdivision, guard roundoff at the supported world scale, refine near-zero separation before accepting a hit and return unresolved if the budget runs out. Keep a rejection case with a positive minimum gap. The six cases test existing nose points. Missing geometry in CT1 remains a separate problem. The [replay appendix](#second-mast-trial) includes the replacement.

### Quad energy comparison

Stock ION R5, calm pad, healthy rotors, reference density, absolute throttle, disarm then arm at zero. Integrate the third second of 720 powered samples at 240 Hz. All values are joules for the same time window on each run. Each throttle is held from the pad.

| Demand | Current thrust work | Trial thrust work | Trial shaft work | Trial terminal energy | Independent body gain + axial drag |
|---:|---:|---:|---:|---:|---:|
| 24% | 206.224 | 77.284 | 159.137 | 229.001 | 77.283 |
| 30% | 407.124 | 137.972 | 255.659 | 352.722 | 137.971 |
| 40% | 856.275 | 268.394 | 468.133 | 630.474 | 268.393 |
| 50% | 1,422.925 | 431.012 | 734.906 | 988.618 | 431.010 |

The trial used the positive-climb estimate in the rotor notes with 32 bisections per powered, climbing rotor and unchanged static torque. The prototype used the stock 129.54 mm diameter and 1.225 kg/m³. Production must read actual diameter, density and health, define reverse and descent branches and avoid this cost in every force evaluation. Prefer an offline table with bounded interpolation. Log its identity and cost before enabling a native path.

For this nearly axial replay, recover total thrust from the [stage’s body force](../app/physics/multirotor/controlled_plant.gd#L442-L468) after removing the axial airframe drag. With positive body z down and body-axis velocity w, use T = −Fz − ½ρS w abs(w). Integrate −Tw, separately integrate ΣQΩ and difference the pack terminal-energy state. Independently compute Δ(mgh + mV²/2) + ∫½ρS abs(w)³ dt. The discrepancy stayed below 0.002 J in the four trial windows. General flight also requires rotational power, wind, lateral drag and contact work. The static torque law precludes an independent prediction of unloading.

### What the tests establish

The combined isolated candidate ran on the pinned Godot 4.8-beta2 Linux editor with the GDScript reference backend. **12 of 13 focused repository scripts passed, 651 of 652 checks.** The D1 comparison caught a mismatch between implementations. The H7 comparison exposed a conflict with the existing sign test.

- **D1.** Changing the inlined electrical stage alone broke [the 300-state equivalence test](../app/tests/test_mr_controlled_plant.gd#L301-L361). Matching the provisional equation in the [reference rotor](../app/physics/multirotor/rotor.gd#L16-L32) reduced the reported worst discrepancy from 1.111 to 3.33 × 10⁻¹⁶. All 63 plant checks then passed without editing the test. In production, share one prepared law and retain an independent physical oracle.
- **H7.** The sole remaining failure is [the positive lateral forcing assertion](../app/tests/test_heli_main_rotor.gd#L103-L104). It passes on the old code. Keep it visible until the changed convention and the independent rotation fixture are reviewed together. The stage suite passed all 25 checks. A source-level C++ experiment reproduced the sign change with floating-point contraction disabled. No packaged native flight was run.
- **BL1.** The 4,320 observations cover three fins, two principal planes, two body-rate sets and 360 one-degree directions at 4 m/s. The rate sets in rad/s were (0,0,0) and (0.60,−0.15,0.18). For each fin compute force dotted with local velocity, including body rotation. Check neutral and commanded fin behavior separately.

<details>
<summary>Focused script list and check counts</summary>

Use the [repository runner instructions](PHYSICS-RECHECK-2026-12-13.md#run-the-most-useful-project-checks) with these names in place of its list. Each name expands to `app/tests/test_NAME.gd`. Counts describe the isolated trial. The main audit’s separate FW5 yaw discrepancy remains open.

| Area | Scripts and checks |
|---|---|
| Launch and inventory | `cruise_trim` 22 · `launch_trim_cache` 47 · `fuel_start_fill` 68 · `liquid_fuel_session` 48 |
| Airship and weather | `airship_dynamics` 50 · `airship_session` 49 · `airship_flight_log` 58 · `balanced_thermal_field` 73 · `spatial_thermal_response` 33 |
| Rotorcraft and obstacles | `heli_main_rotor` 65 including the failure · `heli_main_rotor_stage` 25 · `mr_controlled_plant` 63 · `scenery_damage_session` 51 |

</details>

## Airplanes and radio

[Audit evidence](PHYSICS-RECHECK-2026-12-13.md#fixed-wing-aircraft-and-radio-controls) · [Implementation details](#wing-notes) · [Work order](#work-order)

| ID and code | Options and trade-offs | Recommended implementation | How to verify |
|---|---|---|---|
| <a name="case-fw1"></a>[FW1](../app/sim/flight_session.gd#L6100-L6115) · P1 | **Extra 300 EP power-off roll.** A finite brake is cheap if its holding torque is known. Signed spin covers breakaway in either direction but needs reverse propeller and motor behavior. | Choose signed relative speed. At rest compare drive minus aerodynamic and carrier torque against static friction. Outside that band restart integration on the moving branch with opposing friction. Retain invalid-state rejection [W1](#w1). | Fly both roll directions past tick 1,472, then restore power. Check angular impulse and bearing dissipation. Inject a nonfinite torque and require exact rollback. |
| <a name="case-fw2"></a>[FW2](../app/physics/propulsion.gd#L585-L619) · Model | **Warbird hub inflow.** Sampling the datum everywhere preserves old uniform flights but discards rotational velocity. Sampling the hub preserves the point kinematics with a replay change. | Version `Propulsion.stage_air_velocity` for both warbirds. Add ω × r once to uniform datum air. Use explicit spatial hub air as supplied. Feed the same point to shaft torque, disc loads and the wake thrust calculation [W2](#w2). | Match P-51D and F4U loads and RPM rates across equivalent providers at zero and signed body rates. A known wind gradient must retain the predicted hub difference. |
| <a name="case-fw3"></a>[FW3](../app/physics/aero.gd#L646-L659) · P2 | **Powered flare.** Recomputing downwash inside each tail pass saves an interface change but risks different heights or lag states. Pass one resolved value instead. | Pass the stage’s effective downwash in m/s from `Aero` through `Dynamics` to `Slipstream.stage_loads`. Use it in both halves of the immersed load difference. Keep the lag update in `_pre_step` [W3](#w3). | Compare prescribed wash at 0.2 and 2 spans on both warbirds and the glow Extra. Reconstruct pitch moment from identical free and washed pieces. Zero wash must cancel at either height. |
| <a name="case-fw4"></a>[FW4](../app/sim/flight_session.gd#L6942-L6946) · Validate | **MoonRunner diagonal input.** Axis limits preserve radio timing. Per-panel limits represent physical servos but need independent position state after mixing. | Verify whether 75 ms means center to stop at the installed linkage. If confirmed, clip pitch ± roll in `elevon_deflections_deg`, then slew each panel by at most 26.76°/18 per tick. Recover elevator and differential from achieved positions for flight and display. | With that rating, a neutral-to-stop diagonal takes 18 ticks and full reversal takes 36. Check both diagonal signs, pure-axis endpoints and zero response to yaw. |
| <a name="case-fw5"></a>[FW5](../app/tests/test_yaw_damping.gd#L147-L165) · Validate | **Stik yaw decay.** Retuning the fin can force agreement with the approximation while corrupting other derivatives. Separating numerical and flight comparisons keeps both discrepancies visible. | Keep the strict 7% comparison open. In `test_yaw_damping.gd` retain the complete derivative including lift projection and induced drag. Fit coupled yaw and roll decay from independent rudder and aileron excitations [W5](#w5). | From 0–11°, require absolute derivative error below 0.000002 at step 0.0125 rad/s and improvement over 0.05. Reject a fit that misses held-out decay or spoils zero-incidence agreement. |
| <a name="case-fw6"></a>[FW6](../app/physics/trim.gd#L54-L97) · P2 | **Glow Extra glide.** A labeled stopped-shaft release is reproducible but transient. A windmilling trim costs an extra equilibrium search and supports a steady launch. | Choose equilibrium for `trim_at`. Attempt static hold using the live breakaway law, then find a stable nonfiring torque root if released. Return the selected RPM through `_result` and reset. Zero thrust alone is insufficient [W6](#w6). | At 15 m/s compare all six accelerations and shaft acceleration immediately after reset against trim tolerances. Record one-second bank drift. Both stock Stiks must retain their stopped glides. |
| <a name="case-fw7"></a>[FW7](../app/physics/slipstream.gd#L59-L64) · P2 | **Glow Extra near 1 RPM.** A smooth RPM taper removes the jump but introduces an arbitrary width. A load-driven wake uses the through-flow forces already evaluated at the hub. | For unlagged glow, use the supplied thrust and torque through zero speed where the flow model is valid. Bypass both the early exit and any RPM-based reverse fade on that branch. Preserve transported wake decay [W3](#w3). | At 15 m/s shrink offsets from 0.01 to 0.00000001 RPM. Require convergence of both roll-acceleration limits. Repeat with wake disabled and verify zero increment at zero flow and zero spin. |
| <a name="case-fw8"></a>[FW8](../app/sim/trace.gd#L25) · P2 | **Pitch-moment logs.** Relabeling the datum preserves old exports but leaves comparisons manual. A versioned mass-center export makes cross-aircraft comparisons direct. | Convert glow moments only at export using $M_G=M_O-r_{OG}\times F$, with load-stage fuel and body axes. Identify the point, time and included shaft reaction in metadata. Keep legacy decoding and integration unchanged [W2](#w2). | At 25% fuel recover zero trim pitch moment from −0.29244 N·m. At nonzero rates match the stage’s `moment_cm` in all axes. Already shifted liquid-fuel traces must remain unchanged. |
| <a name="case-fw9"></a>[FW9](../app/physics/slipstream.gd#L143-L153) · P2 | **Tilted-shaft wake drift.** A free-wake solver can track curved flow at substantial cost. A shaft-relative drift correction preserves the current straight-shaft model. | In both `immersion` and its inlined loop, intersect the shaft with the piece station once. Drift only with the transverse component v − a(a·v) in body axes. Apply the existing vertical attenuation separately and mirror the native path [W7](#w7). | At 22 m/s parallel inflow require zero extra drift. Reflect shaft and flow together and check reflected centers. An untilted shaft with sideslip must still drift. |
| <a name="case-fw10"></a>[FW10](../app/physics/dynamics.gd#L108-L134) · Model | **Static tail authority.** An RPM-to-moment curve fits a bench run cheaply but misses changing immersion. Existing wake pieces can also represent crosswind and forward flight. | Measure neutral-subtracted elevator and rudder moments separately. If resolved above uncertainty, derive tail geometry and fit wash attenuation per installation via `prop.slipstream`. Use local dynamic pressure and hold out an RPM and airspeed [W3](#w3) [W4](#w4). | On both Stiks and the EP, test ±30% travel at rest and 2 m/s, stopped, idle and powered. Require held-out increments within measurement uncertainty and unchanged stopped loads. |
| <a name="case-ar1"></a>[AR1](../app/physics/aero.gd#L324-L340) · Validate | **Mustang stall roll.** A global aileron gain is simple but also changes attached flight. Local separation changes can preserve cruise behavior if the affected strips are identified. | First branch identical states at 14.5° into right, neutral and left pulls. Pair frozen-state roll-moment differences with free responses. Record achieved angles, `wing_strip_loads` stall weights and total roll acceleration [W8](#w8). | Compare neutral-subtracted response at 200 ms and during recovery against independent flight data. Require repeatable reversal before fitting and preserve the 0° and 4° authority checks within 1%. |
| <a name="case-ar2"></a>[AR2](../app/physics/aero.gd#L529-L549) · Validate | **Vantage Jet landing flaps.** A fixed-incidence sweep isolates the polar cheaply. A speed continuation with retrim exposes control saturation and the actual level-flight limit. | Choose retrim at fixed weight, density and gear setting. Advance `Flaps` to each detent, apply compensation once through `_flap_mix_owner`, and solve for achieved controls. Report first strip lift loss separately from maximum total lift and loss of trim [W9](#w9). | Bracket clean, takeoff and 50° landing limits with decreasing speed steps. Equivalent transmitter and simulator mixes must agree. A deliberately duplicated mix must change the achieved elevator. |
| <a name="case-ar3"></a>[AR3](../app/physics/aero.gd#L681-L694) · Model | **Broadside fuselage load.** Body strips can resolve a moving pressure center but need distributed data. The optional resultant needs only a slope, effective area and a defensible arm. | Start with `body_cy_beta` from small sideslip and `body_crossflow_area` from the residual after removing fin loads. Check whether the existing reference point predicts measured yaw moment before enabling either per aircraft [W5](#w5). | At ±90° demand opposite force signs and quadratic speed scaling for the body increment. Test held-out yaw decay in both directions. Removing the optional fields must restore the baseline. |
| <a name="case-rc1"></a>[RC1](../app/failures/runtime.gd#L152-L160) · P2 | **Vantage Jet radio loss.** All-channel presets can command unwanted deployment. Holding the last received demands preserves switch positions and allows actuators already moving to finish [W10](#w10). | Default to last accepted demands with throttle at zero. Resolve the installed channel vector before `Flaps.advance` and mix once. Route effective brake demand into `_ground_evaluation`. Record raw commands separately. Version held state for rollback. | With seed 9, toggle flap, gear and brake after loss. Compare deployment and wheel torque after touchdown with frozen commands. Verify rollback at onset and restored control after reset. |
| <a name="case-gp1"></a>[GP1](../app/physics/aircraft_contact_contract.gd#L167-L173) · Model | **Propeller strike.** A timed power cut preserves known shaft dynamics. Modeling missing blades would require a new mass distribution, imbalance and repeated-contact law. | Retain `_check_prop_strike` as a latched cut and label the visible break as cosmetic. Require measured residual thrust, inertia and fragment momentum accounting before adding a mechanical damage state. | Compare Mustang, Corsair and MoonRunner against matched timed cuts for 50 steps. Require identical coast-down and loads, one strike record and power held off until reset. A clear disc must leave power available. |
| <a name="case-gp2"></a>[GP2](../app/sim/flight_session.gd#L6979-L6985) · P1 | **Touchdown near downlock.** Finer fixed steps shrink the timing error but leave a step-dependent decision. Locating touch and lock within each tick preserves the declared support rule. | Evaluate `RetractableGear.path_point` along the actuator trajectory. Locate earliest wheel contact relative to extension reaching one. Earlier unlocked touch is terminal. Give confirmed simultaneous arrival to lock as an explicit convention [W11](#w11). | Repeat the 1 mm case on both aircraft at 240, 480 and 960 Hz. Require matching decisions for early, tied and late contact, converging event times and zero pre-lock support. |
| <a name="case-gp3"></a>[GP3](../app/sim/flight_session.gd#L5014-L5032) · P2 | **MoonRunner hand release.** Adding wind to the throw preserves airspeed but changes the launcher’s ground speed. Correcting just the shaft solve retains the launch contract. | In `_hand_launch_rpm`, sample release air for either provider before projecting hub velocity onto the axis. Pass this speed and local density to `steady_operating_point` using the reset supply state [W2](#w2). | Test calm and reversed 15 m/s winds on both supplies. Require 6.5 m/s over ground, a stable torque root and matching zero-gradient spatial RPM. Invalid samples must refuse release. |
| <a name="case-gp4"></a>[GP4](../app/sim/flight_session.gd#L5073-L5085) · P1 | **Mustang runway idle.** An outer pose/RPM iteration is easy to prototype but may fail on its first guessed RPM. Nesting a bracketed torque solve in the pose residual avoids that dependency. | Use the same pure `GroundStart.solve` path for preview and reset. Recompute `steady_rpm` at each trial’s hub inflow, density and charge ratio. Commit the returned RPM with pose and anchors. | At 12 m/s from 090° require supported idle near 1,658.787 RPM under the audited laws. Check both residuals and first tick. Preserve calm starts and reject infeasible support without mutation. |
| <a name="case-ss1"></a>[SS1](../app/main.gd#L2409-L2418) · Model | **Glow restart aloft.** Restricting every start to the ground is simple but excludes real relight capability. Installation-specific modes separate external cranking, onboard drive and windmill ignition. | Default undeclared equipment to ground service only. Extend `Life.request_start` with an explicit relight path requiring ignition capability, suitable temperature, fuel and actual RPM. Reserve added crank impulse and starter energy for modeled hardware. | The unaided 1,697 RPM case must never jump to 2,200. Test just below, at and above minimum RPM, plus hot and starved cases. Refusal must preserve fuel and momentum. |
| <a name="case-ss2"></a>[SS2](../app/main.gd#L592-L595) · Model | **Corsair wing fold.** Moving aerodynamic panels and collision shapes could support folded taxi but need validated geometry. A parked display mode matches the existing command scope. | Keep the fold visual and disclose unchanged loads and clearance. Enforce the stopped-on-wheels check in `_toggle_wing_fold` and retain the named throttle hold through full spread. Keep rendering outside the dynamics. | Exercise the actual fold, reversal and relock at rest, then reject requests moving at 0.5 m/s or airborne. Compare against matched idle in 0, 5 and 10 m/s winds. Other throttle holds must survive relock. |

## Helicopter

[Audit evidence](PHYSICS-RECHECK-2026-12-13.md#x-cell-60-helicopter) · [Implementation details](#rotor-notes) · [Work order](#work-order)

| ID and code | Options and trade-offs | Recommended implementation | How to verify |
|---|---|---|---|
| <a name="case-fc3"></a>[FC3](../app/sim/helicopter_flight_session.gd#L316-L329) · P1 | **Yaw during spool-up.** Resetting the target at liftoff discards the backlog too late. Tracking actual heading under load prevents it building while preserving direct rate commands. | For the trainer, use skid support and available tail moment to bound the heading reference and track the integral through release [R1](#r1). Replace the zero-speed-only reset and start-choice gate together. | At tick 2,880 compare both signs of 501–503 samples against no pulse. Require adjacent final headings within 2° and no reversed turn on release. Check airborne hold and the separate body-rate law. |
| <a name="case-h1"></a>[H1](../app/physics/rotorcraft_data.gd#L91) · P1 | **Blade strike.** Negating every disc normal fixes a level main rotor but reverses the tail. Separate swept geometry from signed phase motion. | Orient the phase basis toward +Z for the main disc and +Y for the tail in forward-right-down axes. Apply rotation sense once through signed speed. Use the same phase derivative for terrain, scenery and H2. | At 167 rad/s the level forward main tip moves right at 129.425 m/s. Check four azimuths, both spins and flapped poses against finite phase differences. Opposite normals swap closing and separating. Stopped blades add zero speed. |
| <a name="case-h2"></a>[H2](../app/physics/rotorcraft/flight_dynamics.gd#L93-L115) · P1 | **Strike severity.** Restoring the shaft list adds reflected inertia but misses coupling. Projecting the prepared mass matrix captures both without reconstructing gearing. | Replace `_rotor_shaft_inverse_mobility` with the coupled normal mobility below [R2](#r2). Use the same signed point Jacobian as H1. Refuse degenerate inertia. Keep speed-based strike classification. | The stationary-body forward-tip case must give 1,051.91 J within 0.01 J. Compare both rotors and moving-body cases against a direct mass-matrix solve. Separating contacts report zero, and normal energy never exceeds total kinetic energy. |
| <a name="case-h3"></a>[H3](../app/sim/helicopter_flight_session.gd#L716-L730) · P2 | **Matched skid landings.** Stateless friction simplifies replay but removes pad stiction. Give both starts the existing four north/east bristle pairs. | Append eight zeros to the hover solution at reset. Declare 14 continuous values, preserve the six-value flight-stage slice and version the saved layout. Retain off-pad decay and use actual support for FC3 on both backends. | Match pose, rates, commands, trim and bristles. At 2 mm compression, 80 N support and 0.02 m/s slip require equal pad force near −15.20 N. Compare breakaway, release and restored trajectories. Retain slope fallback. |
| <a name="case-h4"></a>[H4](../app/physics/rotorcraft/main_rotor.gd#L125-L150) · P1 | **Wind during startup.** Screening the initial wind misses later gusts. Moving the blend with hub flow keeps the regular law away from its pole. | Raise the lower edge to `max(old lower edge, crossflow / (R × μsafe))`, with margin below μ = √2. Preserve positive blend width. Evaluate only active members. Bound the extension of the startup estimate and retain refusal outside it. | Sweep 20 m/s through 16.701 and 18.2 rad/s and both revised edges in both directions. Require continuous loads and flap rates. Replay the gust. Force a separate invalid stage and verify diagnostics and exact rollback. |
| <a name="case-h5"></a>[H5](../app/physics/rotorcraft/main_rotor.gd#L181-L187) · Model | **Sideflow and wake overlap.** Smoothing the sign alone leaves an arbitrary fore-aft preference. A vector flap correction and finite wake transition address both boundaries. | With H7, project the unsigned axial flap amplitude along horizontal flow. Fade the tail overlap smoothly to zero as `main_vi − w` approaches zero from above. Treat the width as an estimate and retain the outer geometry [R3](#r3). | Sweep azimuth with nonzero axial flow. Halve perturbations around 5 m/s descent at 5 m/s inflow until the wake and thrust jumps vanish. Check backward flow, established immersion and native parity. |
| <a name="case-h6"></a>[H6](../app/sim/helicopter_flight_session.gd#L1040-L1058) · P2 | **Arming after a stick move.** Queuing arming until the next sample adds latency. The existing mode preview already reads live conditioned controls without advancing them. | Share its finite snapshot helper. Evaluate all three centering limits and the active collective curve from one `radio.sticks()` result, with the keyboard fallback. Reject invalid input, preserve immediate disarm and leave rate integration to the tick. | Swap sample and arm order at 0.99°, 1° and 1.01°, then repeat with full roll. Decisions must agree, hold must stay engaged and one rate-input tick must advance collective exactly once. |
| <a name="case-h7"></a>[H7](../app/physics/rotorcraft/main_rotor.gd#L159-L190) · P1 | **Quarter-turn flapback.** Reversing all lateral outputs would invert right cyclic. Correct the flow forcing in the existing flap coordinates [R3](#r3). | Change the lateral translation term to `−flapback × mu_y`. Preserve cyclic, roll damping and spring signs. Use one disc normal in loads and collision geometry. Replace the literal sign assertion with a rotation test before retuning. | Settle the isolated rotor at 167 rad/s and 0.1 rad collective. At 18 m/s require about −16.98 W projected power at every tested azimuth, invariant thrust and shaft power. Repeat at 10 m/s and rest. |
| <a name="case-h8"></a>[H8](../app/physics/rotorcraft/tail_rotor.gd#L124-L143) · P2 | **Powered tail wake.** Clipping negative induced speed masks the inconsistent thrust. Solving blade and momentum equations together costs iterations but closes both loads [R3](#r3). | Bracket the admissible powered root at actual pitch and normal flow. Limit aerodynamic thrust within the solve. Apply blockage to force only and use the same inflow for torque and fin wash. Qualify reverse flow separately. | In the −6 m/s case compare against the independent axial root near +0.452 m/s and +0.284 N. Require a coefficient residual below 10⁻⁹, correct fin sign, reflected pitch/flow symmetry, zero stopped loads and compact-path agreement. |

## Quad

[Audit evidence](PHYSICS-RECHECK-2026-12-13.md#ion-r5-quad) · [Implementation details](#rotor-notes) · [Work order](#work-order)

| ID and code | Options and trade-offs | Recommended implementation | How to verify |
|---|---|---|---|
| <a name="case-fc1"></a>[FC1](../app/physics/multirotor/flight_controller.gd#L365-L396) · P1 | **Yaw after throttle cut.** Zeroing memory at 5% creates a torque step. Continuous anti-windup preserves the bias needed during a maneuver [R1](#r1). | Keep `throttle_low` for arming. Allow armed rate-error integration and back-calculation from allocated versus unclipped torque through idle. Airmode can still produce yaw there. Limit each integral and retain disarm and turtle resets. | Repeat the 24-tick yaw pulse with both signs and none at 5% and 5.0001%. Require under 1° absolute drift in the last 240 ticks of 480, plus retained zero-throttle roll authority and zero disarmed commands. |
| <a name="case-fc2"></a>[FC2](../app/physics/multirotor/flight_controller.gd#L450-L453) · Model | **Diagonal Angle commands.** Labeling the existing per-axis limit preserves familiar diagonals but allows 70.79° total tilt. A circular limit gives 55° the same meaning in every direction. | Prefer a total cone. Normalize roll/pitch stick vectors only outside the unit circle and multiply by `angle_max_tilt` to form a horizontal rotation vector. Feed D2 and version this control change. | Full axes and all four corners must request 55°, half-axis 27.5°, centered zero. Sweep the unit circle for continuity. Log actual overshoot separately. Acro rates and yaw-stick mapping must remain unchanged. |
| <a name="case-d1"></a>[D1](../app/physics/multirotor/controlled_plant.gd#L441-L467) · P1 | **Powered climb.** A thrust ceiling based on available shaft power limits impossible work but misses RPM unloading. Joint thrust and torque curves also predict current [R4](#r4). | Fit both coefficients against local axial advance ratio and RPM with a power constraint throughout interpolation. Use the bounded disc estimate below pending data. Feed the same loads to the electrical stage and telemetry. | Repeat 24%, 30%, 40% and 50% pad climbs and the steady sweep. Require useful work within shaft supply, then balance pack energy independently. Preserve the hover fit. Test reverse drive outside the powered-climb branch. |
| <a name="case-d2"></a>[D2](../app/physics/multirotor/flight_controller.gd#L450-L475) · P2 | **Steep Angle recovery.** Blending nose and roof headings can cancel opposing vectors. Controlling tilt directly removes the heading switch from the loop [R5](#r5). | In `_angle_rate_target`, use the roll and pitch components of the shortest rotation from desired to measured body-frame down. At exact opposition choose a deterministic horizontal recovery axis. Keep yaw as a rate command. | Cross 0.2 nose projection both ways at 0°, 45° and 90° bank. Rate differences must shrink with perturbation. Check identical commands for opposite quaternion signs and recovery from inverted within the existing 480-tick test. |
| <a name="case-d3"></a>[D3](../app/physics/multirotor/controlled_plant.gd#L1377-L1417) · P1 | **Graded touchdown.** More substeps shrink timing error but still let the springs change the incident speed. Locate the first foot crossing before loading that foot. | Predict the free approach, solve the signed gap, grade the incident point speed once, then apply restitution or begin compliant support and integrate the remainder. Share the step policy with EL4 [R6](#r6). | Sweep a full tick including 62.49858 and 62.50058 mm at 14.99 m/s. Grade against 15 m/s at contact. At 12 m/s incident speed require 2.4 m/s immediate rebound for a centered patch. Resting feet must never generate a new touchdown. |
| <a name="case-d4"></a>[D4](../app/physics/multirotor/controlled_plant.gd#L1369-L1390) · P2 | **Simultaneous feet.** Sorting picks a repeatable but arbitrary corner. Group coincident contacts and evaluate every qualifying footprint. | Use overlapping onset brackets and a stable geometric order. Report the patch centroid, grade by maximum incident speed and union eligible rotor IDs before calling `_set_health` once per rotor. Keep direct blade wear separate. | Permute all four feet at 8 and 12 m/s. Demand identical location, per-rotor health, rebound and next-tick thrust. At 4 m/s require no chips. Tilt to a single-foot arrival and check damage stays local. |
| <a name="case-d5"></a>[D5](../app/physics/multirotor/controlled_plant.gd#L1226-L1229) · P2 | **Off-center frame strike.** Scaling a body-only bounce to an energy cap can erase restitution. Solving with free shafts preserves the intended response [R2](#r2). | Give normal and friction impulses the same reduced inertia. Apply the net yaw change to all four relative shaft speeds and validate `_coupled_energy` on the detached candidate. Preserve the existing slip and separation bounds. | Mirror the 4 mm block at ±66 mm, approach at 0.2 m/s and swap unequal shaft biases. Require nonincreasing coupled energy, unchanged absolute shaft spins and separating normal speed. Repeat equal speeds and a separating approach. |
| <a name="case-el4"></a>[EL4](../app/physics/multirotor/controlled_plant.gd#L478-L487) · P2 | **Last powered fraction.** Clamping negative charge keeps a plausible display but pays for excess thrust. Locate exhaustion inside the joint step. | Find the first zero of `C_CHARGE`, stop terminal and loss integration there and coast the remaining interval with drive disconnected. Report the located time once. Retain signed regeneration and charge acceptance on the connected branch. | Sweep residual charge around the 9.013 J case. Terminal work plus pack loss must equal integrated open-circuit energy within refinement error. Check one depletion event, zero remaining charge, passive coast, a braking case and an unbroken full-pack tick. |

## Airship

[Audit evidence](PHYSICS-RECHECK-2026-12-13.md#airship) · [Implementation details](#lead-notes) · [Work order](#work-order)

| ID and code | Options and trade-offs | Recommended implementation | How to verify |
|---|---|---|---|
| <a name="case-bl1"></a>[BL1](../app/physics/airship/airship_dynamics.gd#L158-L174) · P2 | **Reverse drift.** Projecting lift perpendicular to local flow fixes positive work but alters forward resistance. Reflecting just the chordwise factor keeps the fitted front half unchanged. | Retain the normal-force model. Replace cos(αₑ) with abs(cos(αₑ)) in its lift-slope term for this provisional installation. Apply the load at the same centroid. Qualify aft-flow control separately [C1](#c1). | Neutral fin power at its moving centroid must stay nonpositive. Sweep through ±90° and reverse, then check forward yaw decay. Compare against the [two prototypes](#candidate-evidence). |
| <a name="case-bl2"></a>[BL2](../app/sim/airship/session.gd#L148-L175) · Model | **Climb in a blimp.** A uniform atmosphere is consistent for a short exercise. Changing only buoyancy leaves drag, inertia and the gas state inconsistent. | Keep an explicit release-atmosphere mode. For a separate altitude model specify envelope volume versus pressure, gas inventory and ballast first. Sample air at each stage. Derive buoyancy, drag and added momentum from one environment [C2](#c2). | Replay an unchanged release. At 0, 100 and 200 m compare ρgV and its moment against the chosen volume law. Audit the rate of change of added momentum and conservation of helium mass. |
| <a name="case-bl3"></a>[BL3](../app/sim/airship/session.gd#L313-L329) · Validate | **Between-tick water and ground contacts.** Endpoint checks are cheap. A full temporal sweep is justified only if a phase shift changes classification for identical geometry. | First fix the spatial coverage in BL4. Vary initial wave phase and vector angle with that shape frozen. If the reference finds a miss, add a bounded left-first sweep using absolute flight time [C3](#c3). | Compare 240, 480, 960 and 1,920 Hz at the same physical times. Include two clear endpoints with an interior strike. Verify restored tapes from tick offsets 0, 60, 120 and 960. |
| <a name="case-bl4"></a>[BL4](../app/sim/airship/session.gd#L359-L385) · P2 | **Fabric and vectored props.** More points leave angular holes. A continuous profile and moving discs cover roll without inflating the entire hull. | Use the authored radius profile as a surface of revolution. Bound its axial intervals, then refine actual clearance. Rotate each disc about the live vector pivot. Keep wheel contact separate. Reuse this geometry for CT4 [C4](#c4). | Recover the 75.17 mm wave immersion and 17.60 mm ground-disc intrusion in both roll directions. Translate to a known dry pose and check invariance when rotating the envelope alone around its symmetry axis. |
| <a name="case-bl5"></a>[BL5](../app/sim/airship/session.gd#L357-L375) · Perf | **Runway lake work.** A fixed center-distance cutoff can miss a narrow shore. Expanded horizontal bounds can prove the entire aircraft is outside. | Cache the water polygon bounds per field. Expand query reach for hull, wheels, vector pivots, disc rims, tolerance and interval travel. If any bound is unavailable, run the original query. Rebuild on data changes [C4](#c4). | Skip all 480 clear runway calls. Match states and the 1,200 reference classifications, including 173 hits. Profile lake calls and p95 step time on both target CPUs. Repeat after BL4 changes reach. |
| <a name="case-ct4"></a>[CT4](../app/sim/airship/session.gd#L443-L449) · Model | **Mast clearance.** The sampled spheres are cheap and conservative. Treating them as final hits penalizes close passes. | Keep the spheres as a rejection test. For candidates, minimize distance to the finite mast over each actual axial frustum, including end caps. Confirm contact at a real pose. Use branch bounds for nonlinear profile intervals [C4](#c4). | With all other parts clear, the 50, 110, 120 and 200 mm positive gaps stay clear. A known 1 mm penetration and a rotating tangency must still register under the selected touch rule. |
| <a name="case-el3"></a>[EL3](../app/data/airships/rc-blimp-5m.json#L1099-L1122) · P2 | **Restart on empty.** Raising the cutoff masks the 3.2 V variant. A zero-charge event works independently of relaxed voltage. | Locate exhaustion, commit zero usable charge, set bus delivery and drive to zero, then coast the rotors. Preserve charge state through checkpoint and rearm. Separate requested motor power from actual bus delivery in telemetry [C5](#c5). | Repeat stock 3.3 V and custom 3.2 V pulse, rest and rearm. After depletion require zero delivered current and power, no SOC undershoot and no restart until replenished. Allow residual rotor speed. |

## Trucks

[Audit evidence](PHYSICS-RECHECK-2026-12-13.md#bisonte-mt8-and-monster-car-2) · [Implementation details](#ground-notes) · [Work order](#work-order)

| ID and code | Options and trade-offs | Recommended implementation | How to verify |
|---|---|---|---|
| <a name="case-trk-01"></a>[TRK-01](../app/physics/ground_vehicle/vehicle_data.gd#L306) · P1 | **Drop the MT8 onto its stops.** An implicit damper handles stiffness but changes rebound. Bounded subdivision keeps the existing force law at extra cost during contact. | Extend `begin_tick` to cover predicted tire, bump and droop engagement. Start the 2× damping case at four internal pieces per public tick, then refine on energy and motion errors [G4](#g4). | Offset the 0.30 m drop by quarter ticks. Require peak energy within 1% of launch energy or lower, under 0.01 J excess at 1 s, and converging penetration and rebound. Repeat at stock damping. |
| <a name="case-trk-02"></a>[TRK-02](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1408) · P2 | **Creep to rest.** Broadening the spin smoothing band changes drag throughout the crawl. A bounded rolling moment can reach rest without overshoot. | Replace the explicit `rolling_torque` term with a loaded external couple opposing absolute wheel rotation, bounded by Crr × surface multiplier × normal load × radius. Solve it jointly with patch friction and internal braking [G1](#g1). | At ±0.001 m/s for 60 ticks, fix μ at 0.595 and vary rolling between 0 and 7.5. Require no passive energy gain beyond numerical error or reverse oscillation, brakes on and off. Repeat with the nitro clutch open. |
| <a name="case-trk-03"></a>[TRK-03](../app/vehicles/ground/ground_dashboard.gd#L283) · P2 | **Reset with soft springs.** Hiding all settings that exceed nominal travel would discard viable support on compliant stops. Solving the actual stop law retains that range. | Offer zero or 0.10–2.00 g. Remove the zero-preload shortcut in `_static_travel`. Use the same load balance and qualified deflection limits in both initializers, including the zero-gravity branch. | At 2 g and half springs expect 50.233 mm for the unballasted MT8 on level ground. Check both trucks at ballast and spring extremes. Refuse unsupported patches before replacing session state. |
| <a name="case-trk-04"></a>[TRK-04](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1339) · P2 | **Pitch vertical and land sideways.** Reusing the previous heading keeps the display continuous but makes loads history-dependent. A local axle frame exposes the singular pose. | Skip tire rows on unloaded wheels while retaining motor, brake and rotor terms. For loaded spheres use axle × normal and the projected patch spin velocity. Near parallel axes use isotropic tangent friction and flag the rolling ratio unavailable. | Sweep pitch and roll through ±90° with and without support. Require finite accepted states, zero unloaded tire force, passive side contact and unchanged upright free rolling. |
| <a name="case-trk-05"></a>[TRK-05](../app/physics/ground_vehicle/nitro_dynamics.gd#L105) · Model | **Rev the airborne nitro truck.** A prescribed reaction torque approximates spin-up but misses gyroscopic transport. A coupled rotor accounts for both at the cost of a larger mass solve. | After measuring shaft axis and dry inventory, generalize `_add_rotor_inertia` for the flywheel and its transport bias [G10](#g10). Locate fuel relative to the chassis datum. Update mass, center and inertia once, accounting for outgoing fuel momentum. | Freeze fuel and open the clutch in free flight. World angular momentum must remain constant as RPM rises. Weigh full and empty corners separately. Never add the estimated 100 g twice. |
| <a name="case-trk-06"></a>[TRK-06](../app/data/vehicles/ground/mt8_bisonte.json#L208) · Model | **Lift one driven wheel.** Independent torque curves resemble four motors. Ideal open differentials preserve the profile’s equal split but let an unloaded wheel limit drive. | Evaluate one fade curve at the mean signed wheel speed for equal gearing [G1](#g1). Use a declared brake-to-zero policy before 60% reverse, keeping service braking separate. Verify actual controller behavior before specifying sequencing [G9](#g9). | On split grip and a lifted wheel, require equal drive torque and summed power equal to input torque times mean speed. Sweep through +120 rad/s under reverse demand. Neutral must coast. |
| <a name="case-trk-07"></a>[TRK-07](../app/physics/ground_vehicle/vehicle_damage.gd#L448-L463) · P1 | **Rev during a bumper strike.** Removing flywheel energy alone fixes this comparison but leaves drive and brake work in the estimate. Local normal dissipation isolates the impact. | Feed accepted contact work by probe and episode into `VehicleDamage.advance`. Preserve the threshold, cap and wall ownership. Keep shear work separate. A short impact entirely within a tick must survive publication. | Repeat the 2.5 m/s strike at 0.5, 2 and 4 mm gaps. Matched motion and normal histories must yield identical loss, damage events, health and drive scale. Free revving without contact must produce no damage. |
| <a name="case-trk-08"></a>[TRK-08](../app/physics/ground_vehicle/vehicle_dynamics.gd#L793-L814) · P2 | **Brake against a bumper load.** A second friction pass can respond to the wall but risks applying the first reaction twice. Assembling wall loads first uses one solve. | Split `_apply_wall_contacts` into force assembly and reporting. Merge wheel and hull contributions with wet, caller and nitro loads in `external_generalized_force` before backend dispatch. Remove the later acceleration addition. | On both trucks compare the wall with its equivalent generalized force under brake and release. For the MT8 use −20 N and −1.23 N·m. Require matching tire reactions and acceleration. Remove the wall and recover baseline. |
| <a name="case-trk-09"></a>[TRK-09](../app/physics/ground_vehicle/vehicle_dynamics.gd#L2204-L2216) · P2 | **Compress the suspension at different headings.** A yaw-independent level check removes one asymmetry but still confuses zero velocity with equilibrium. Evaluating all loaded rows costs more and preserves transient forces. | Disable `_is_quiescent_level_state` as a friction bypass in both implementations. Reintroduce it only after proving zero free tangent acceleration, including suspension motion, contact bias and wall loads. | Lower the MT8 3 mm and rotate yaw through 0, 0.01 and π/2 radians at 240, 480 and 960 Hz. Require equal body acceleration and first accepted vertical speed at each rate. Repeat undisturbed and frictionless. |
| <a name="case-trk-10"></a>[TRK-10](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1856-L1928) · P2 | **Drive a straight line.** Alternating sweep order can cancel some bias while masking unresolved constraints. A full constrained solve exposes residuals at higher cost. | Compare `_solve_tangent_friction` against an independent solution of its present force objective, preserving the slip half-plane. Check every group after the final sweep. Benchmark the impulse alternative separately [G3](#g3). | At 20% throttle over 10 s, require under 1 mm lateral drift and order sensitivity on the symmetric fixture at all three rates. A mirrored split-grip run must still turn oppositely. Reject unconverged results. |
| <a name="case-vd1"></a>[VD1](../app/vehicles/ground/ground_dashboard.gd#L321) · P1 | **Brake with W held.** Recovering S after the throttle mixer cannot distinguish opposing keys from neutral. Mapping brake intent before mixing preserves the original key state. | In `_read_controls`, map S or Down to the same raw brake flag as Space for nitro only, then clear keyboard reverse before `driver.sample`. Preserve focus gates, controller priority and the gamepad adapter. | Press and release W, S and Space in every order. Equivalent inputs must yield identical commands and distance over 120 ticks. Repeat with arrows, focus loss and a connected pad. MT8 reverse must remain available. |
| <a name="case-vd2"></a>[VD2](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1303) · P2 | **Cross the tabletop lip.** Differentiating the vertical projection cheaply repairs a scalar rate but also requires changing the force direction. A closest point gives a consistent normal and gap. | Solve the sphere’s normal projection on the composed terrain. Use that footpoint for signed distance, surface selection, damping and tire load in both kernels [G6](#g6). Check adjacent features at seams. | Traverse both directions. Compare gap rate with centered differences and integrate normal work against spring storage and damping. Require residuals to shrink under refinement and exact agreement on the tangent plane. Record exit speed separately. |
| <a name="case-vd3"></a>[VD3](../app/sim/ground_vehicle/session.gd#L1490) · P2 | **Brake in a sideways slide.** Body-forward distance describes longitudinal deceleration but misses lateral travel. Horizontal path length reports how much ground the truck actually covers. | In `_observe_events` rotate body velocity into world coordinates. Gate at 0.5 and 0.2 m/s using horizontal speed. Close release at the last braked endpoint. Version exact event keys and display separate stop and release outcomes. | Recompute the sum of horizontal segment lengths for straight, reverse and sideways runs. Require matching distance and endpoint tick after replay. A short tap above the stop threshold must report release. |
| <a name="case-ct2"></a>[CT2](../app/physics/ground_vehicle/vehicle_dynamics.gd#L889-L916) · P1 | **Hit a solid mast.** Increasing penalty stiffness worsens step sensitivity and still permits crossing. A sweep plus unilateral constraint adds geometry work but protects the entry face [G5](#g5). | Sweep wheel and hull spheres against each box. Split at entry and enforce a hard limit before the nearest face can flip. Release at separation or a verified edge transition. | Repeat the 21.38 m/s nitro hit and 20 m/s MT8 stress case across tick phases. Require no through-pass and one damage episode per continuous hit. A near miss must stay clear. |
| <a name="case-ct5"></a>[CT5](../app/physics/ground_vehicle/airfield_course.gd#L371-L381) · Model | **Drive through shallow water.** Mean water gives a repeatable baseline. Moving water can alter entry and drag but requires a velocity field consistent with surface motion. | Keep calm water as default. Prototype stage-timed height and velocity per cell, retaining bed clipping. Key cached samples by time too. Separate vehicle work from relative drag dissipation in `telemetry_is_valid` [G11](#g11). | Vary wave phase through entry, shallows and exit. Compare immersion, impulse and speed. Require zero translational drag in co-moving flow and exact calm recovery at zero amplitude. |

## Field and wheels

[Audit evidence](PHYSICS-RECHECK-2026-12-13.md#shared-airfield-wheels-and-water) · [Implementation details](#ground-notes) · [Work order](#work-order)

| ID and code | Options and trade-offs | Recommended implementation | How to verify |
|---|---|---|---|
| <a name="case-ct3"></a>[CT3](../app/physics/multirotor/controlled_plant.gd#L1087-L1105) · Fixed¹ | **Keep the repaired lake approaches.** Restoring point tests loses disc coverage. Relaxing the search budget can hide an unresolved interval. | Keep both oriented sweeps and the existing vehicle-specific response. For the 162° roll case, compare against the actual frame before changing the box. Bound any within-tick change in rotor flapping. | Preserve the quad hit at tick 39 and all 40 helicopter steps. Repeat at 0.360, 0.382 and 0.415 m down. Force budget exhaustion and confirm an explicit unresolved result without advancing a suspect state. |
| <a name="case-ct1"></a>[CT1](../app/sim/flight_session.gd#L4331-L4334) · P1 | **Mast between probes.** Increasing point density ties accuracy to pole size. Swept panel and disc geometry provides coverage with a bounded cost per candidate. | Bake local wing sections, fuselage pieces, deployed gear and propeller reach at load time. Query their swept bounds, then refine each surviving shape against the obstacle. Use stopped blade geometry where phase is known. Share earliest-event arbitration with GP2 [C3](#c3). | At 24 m/s, test mast offsets 0, 137.16, 304.8, 457.2 and 609.6 mm for hits. Keep 914.4 mm clear. Check one first event, correct normal, point velocity and component. |
| <a name="case-ct6"></a>[CT6](../app/sim/scenery_collision.gd#L127-L165) · P1 | **Probe starts within rotational padding.** More padding widens the blind interval. Zero padding can lose rotational grazes. | Treat inflated overlap as a candidate. Test true start separation, then refine the uninflated trajectory in time order. Include capsule caps and box faces. Preserve the policy for an object already inside and receding [C3](#c3). | All three Extra starts must hit probe 2 on tick 33 near 77.11 J. All three Stik starts must hit probe 25 on 33. Verify the [six ordered times](#why-the-second-mast-test-changes-the-recommendation). Include a pure rotation with a clear chord and a true near miss. |
| <a name="case-ct7"></a>[CT7](../app/sim/flight_session.gd#L4200-L4211) · P2 | **A wingtip clips a wave crest.** Always doubling point samples can still miss a narrow crest. A local curvature bound gives a reason to skip safe spans. | Apply the interpolation error bound only to straight, constant-fade spans. Split at the shore and refine ambiguous intervals of the actual path. Find the earliest wet witness before bisection [C3](#c3). | Recover the straight-chord crossing near fraction 0.15113. Both 240 Hz flight cases must report contact. Compare onset under refinement to the 0.956 and 0.929 ms references. Keep dry and initially wet controls. |
| <a name="case-ev1"></a>[EV1](../app/physics/event_step.gd#L44-L67) · Validate | **Third root selected first.** A tighter root tolerance improves precision inside the wrong bracket. Full subdivision is expensive and still needs assumptions. | Give each event a documented monotonicity bound or a model-specific interval search. For a cubic interpolant partition at stationary points and validate the earliest bracket with the actual trial law. Keep unsupported cases explicit [C6](#c6). | In the manufactured fixture locate 0.10h for 1, 2, 4, 8 and 16 substeps. Verify the frozen timer, single-root and grazing controls. Keep stock impact unconfirmed until a real trace reproduces it. |
| <a name="case-sur-01"></a>[SUR-01](../app/physics/ground_surfaces.gd#L64) · P2 | **Coast across a rotorpad edge.** Mapping surface names to fixed amplitudes is cheap but prevents independent tuning. Explicit relief per row preserves local variation. | Bind `prepare_explicit` and `sample_profiled` to the same ordered stride-six records across aircraft, trucks, native geometry, bounds and rendering. Retain the existing radius correction, track blend and wet precedence. | Change rolling alone and require identical height and normals. Change relief alone and require identical raw resistance coefficients. Compare coast-down distance and yaw on mirrored crossings. Retain overlapping pad, runway and outside controls. |
| <a name="case-wh1"></a>[WH1](../app/physics/ground_wheels.gd#L147) · P2 | **Brake after liftoff.** A load interlock preserves free spin but requires installation evidence. An internal axle brake accounts for spin-down and reaction torque even in air. | Keep demanded hardware rows across the altitude shortcut and zero-load branch of `evaluate` and `wheels_evaluate`. Use the physical axle, independent of a projected ground heading. Suppress tire and rolling rows when unloaded [G2](#g2). | On both warbirds and the jet, lift off spinning, brake, release and recontact. Require zero external tire impulse in air, conserved isolated angular momentum and dissipative braking. Unbraked wheels must coast. |
| <a name="case-wh2"></a>[WH2](../app/sim/flight_session.gd#L7041) · Model | **Flare across a track edge.** One tangent plane captures uniform slope cheaply but misses a ridge under one wing. Sampling each strip resolves the height change at extra cost. | Prototype local terrain at each transformed aerodynamic station in `GroundEffect.factors`. Preserve the mean height ratio for tail downwash and the altitude bypass. Treat this as a sensitivity study [G7](#g7). | On a symmetric level wing, mirroring the ridge must reverse the incremental roll moment. Compare against the existing flat, banked and high-altitude cases. Require unchanged loads above reach. Measure edge response before adoption. |
| <a name="case-wh3"></a>[WH3](../app/sim/flight_session.gd#L7394) · P2 | **Read a rollout trace.** Per-aircraft descriptions are easy to patch but become stale after configuration changes. Generating text from resolved contacts handles custom gear. | Build `metadata.ground` after resolving contact roles, steering travel, gear type and `wheel_brake_available()`. Describe unknown roles conservatively. Keep installed hardware distinct from instantaneous demand. | Compare text with structured fields for P-51D and F4U tail steering, jet nose steering, and fixed gear with and without brakes. Frozen aircraft and wheel profile hashes and all motion samples must match the original. |
| <a name="case-wh4"></a>[WH4](../app/physics/ground_wheels.gd#L165-L187) · P1 | **Hold against thrust.** Raising the anchor cap offers a quick parked hold but bypasses wheel torque balance. A coupled brake and tire solve also distinguishes a locked skid from a rolling wheel. | Use bounded relative brake torque and a shared friction disk for both tire directions. Advance position consistently with the constrained motion. Keep torque estimates provisional [G8](#g8). | Repeat the jet’s five-second 20% throttle run and the P-51D’s 10% run. Require hold under feasible full braking and motion above weak capacity. Repeat with lateral loading, release and an unpowered rolling stop. |

## Weather and energy

[Audit evidence](PHYSICS-RECHECK-2026-12-13.md#weather-propulsion-and-fuel) · [Implementation details](#lead-notes) · [Work order](#work-order)

| ID and code | Options and trade-offs | Recommended implementation | How to verify |
|---|---|---|---|
| <a name="case-wn1"></a>[WN1](../app/physics/wind_spatial_presets.gd#L157-L164) · P1 | **Air samples beyond the field.** Per-point clamping distorts gradients. Uniformly enlarging the preset can move the same fault higher. | Publish separate playable and sample bounds. Pad the sample domain by the installation’s maximum sampling reach and trial motion. Validate atmosphere, base wind and thermal limits together. For uncovered states, warn early and retain transactional refusal. | Replay the Stik’s 180-step climb and MoonRunner’s water hit at tick 37. Rotate extremities across every boundary. Admit no invalid sample. A genuinely unsupported position must leave the prior state intact. |
| <a name="case-wn2"></a>[WN2](../app/physics/aero.gd#L892-L920) · Model | **Wake source in shear.** A datum proxy is cheap and repeatable. Area-weighted local strip contributions reflect asymmetric exposure but can change pitch response. | Instrument both in one aerodynamic pass. Accumulate the existing dimensional VₚCₗ proxy from the same strips, weights and local air used for loads. Adopt it in spatial mode only if measured response warrants it. Keep the lag state continuous. | At 0.65 m, 30° bank and 4° pitch reproduce 5.8390 versus 5.7319 m/s. Compare tail moment and pitch history. Require uniform-flow equivalence, scalar/native parity and no extra wind queries. |
| <a name="case-wn3"></a>[WN3](../app/physics/wind_spatial_field.gd#L202-L204) · P2 | **Thermal boundary slope.** A global sin⁴ profile changes the whole climb. A short smooth end taper preserves the measured interior of the simulator’s profile. | Taper the vertical streamfunction amplitude at both ends and differentiate the product for radial flow. Give the new law a version. Check the speed bound and keep deterministic cell scheduling [C7](#c7). | At radius R/√2 reduce height by decades. Radial speed divided by height must tend to zero at both boundaries. Preserve 1.2 m/s at the center, integrated flux balance and the far-field profile. |
| <a name="case-el1"></a>[EL1](../app/physics/cruise_trim.gd#L43-L69) · P1 | **Hot-and-high Twin Porter.** Raising the 8° angle limit admits unqualified states. A single 2 m/s jump skips the ideal-power root. | Classify failed candidates. Only a finite, converged angle-limit rejection triggers a bounded entry search. Start the existing Illinois solver from a valid attached bracket and retain the published interval [C8](#c8). | At 1,500 m, 35 °C, 50% humidity and half throttle recover 14.14330 m/s ideal and 15.81127 m/s pack under the original thermal convention. Keep out-of-range MoonRunner refused. Rebaseline explicitly after EL2. |
| <a name="case-el2"></a>[EL2](../app/physics/propulsion.gd#L18-L20) · P2 | **Battery temperature at launch.** Forcing live batteries to 15 °C hides the difference. A shared immutable initialization removes the mismatch and stale warm-cache hits. | Prepare one rested battery block using the selected ambient temperature, pack and controller state. Include it in trim requests, cache serialization, worker transfer and the live initial state. Keep ideal and fuel engines unaffected [C5](#c5). | At 5, 15 and 35 °C, hold the same RPM, pose and command. Compare first-stage torque, voltage and current with cold, hot, asynchronous and uncached trim. Change temperature alone and require a different cache key. |
| <a name="case-fl1"></a>[FL1](../app/sim/liquid_fuel_flight.gd#L66-L91) · Model | **Turbine after cutoff.** Instant cutoff preserves the fuel boundary. Extending the powered thrust map during coast invents combustion. | Preserve the cutoff and label the current unpowered approximation. Qualify a separate passive flow and spool-decay map from coast tests. Apply intake and exhaust momentum once at their own arms and account for stored spool energy [C9](#c9). | Repeat the nine accelerated cases including tick 115 near 109,757 RPM. Require no fuel below residue, no combustion after cutoff and a passive total energy balance. Compare drag and spool decay to coast data before enabling. |
| <a name="case-fl2"></a>[FL2](../app/physics/glow/fuel_feed.gd#L37-L47) · P2 | **Tilted rectangular tank.** Linear projected depth conserves volume only in special orientations. Voxel integration is noisy and costly inside the feed solve. | Invert the clipped box volume in apparent gravity. Use one plane for pickup wetting, pressure, scalar closure and C++ evaluation. Cache geometry independent of the acceleration candidate [C10](#c10) [C11](#c11). | For the 55AX at 22.2296° and 10% fill, recover 19.457 mm depth and a +90.38 Pa head adjustment. Check empty, half-full, inverted, near-axis, near-zero gravity and unusable residue. Keep mass unchanged. |
| <a name="case-fl3"></a>[FL3](../app/sim/flight_session.gd#L8034-L8035) · P1 | **Fuel selection after restore.** Calling the public setter can reenter reset or violate the guarded flight policy. Invalidating launch trim on committed change leaves the current flight untouched. | On the successful restore path compare both fill and known-state flag. Mark the next launch stale before assigning them. Extend trim identity to include inventory. Preserve pilot trim, failed-restore rollback and immediate snapshot equality. | Restore 25% into 100% and back. On the second reset compare 120 untouched ticks with direct launches, then repeat same-fill and failed restores. Verify both jet and glow paths. |

## Implementation notes

[Fixed wing](#wing-notes) · [Rotorcraft](#rotor-notes) · [Ground vehicles](#ground-notes) · [Events, launch, weather and fuel](#lead-notes)

<a name="wing-notes"></a>

### FW1 · A stopped shaft on a rolling airframe

Use the [locked-inertia equations](../app/physics/rotor_coupling.gd#L1-L4) with unit axis a, locked tensor J, rotor inertia I and relative speed Ω in rad/s. Let $H=J\omega+I\Omega a$ and $\alpha_0=J^{-1}(M_{\mathrm{ext}}-\omega\times H)$. The external moment already includes propeller torque. Eliminate body acceleration to obtain

```math
\begin{aligned}
D &= 1-Ia^T J^{-1}a > 0, & b &= Q_{\mathrm{motor}}-Q_{\mathrm{prop}}-Ia^T\alpha_0,\\
\dot\Omega &= \frac{b-Q_f}{ID}, & \dot\omega &= \alpha_0-IJ^{-1}a\dot\Omega .
\end{aligned}
```

At rest hold if $\lvert b\rvert$ is within static friction. Otherwise use kinetic resistance signed by b at release and by Ω in motion. Check that $Q_f\Omega\geq 0$. The [motor](../app/physics/electric_motor.gd#L27-L55) already subtracts running losses. Use electromagnetic torque in the equation and account for bearing loss once in $Q_f$. A disconnected motor draws zero. Reapplying power during reverse rotation needs a declared controller response and current and heat checks.

Version the [signed state and momentum](../app/sim/flight_session.gd#L6012-L6049), [native coupling](../research/native-kernel/src/nk_electric_coupling.hpp#L40-L85) and [battery event composition](../app/physics/electric_battery_step.gd#L19-L35) together. Locate zero from either direction before changing friction, retaining rotor-first ties with charge depletion. For a propeller of radius R at axial airspeed u, tabulate dimensionless thrust and torque against atan2(u, 0.7RΩ). Scale by ½ρA and ρAR respectively, each times speed squared u² + (0.7RΩ)², with A = πR² [W1](#w1). Return zero at zero combined speed. Require installation data or qualify an estimated blade model. Never mirror the forward table. Replace the [refusal assertion](../app/tests/test_electric_session.gd#L57-L68) with both signed accelerations. With external moments disabled, inertial H must converge to a constant under refinement.

### FW2, FW3, FW7 and FW9 · Two distinct velocities at the tail

The [spatial stage](../app/physics/wind_aircraft_flow.gd#L329-L354) supplies complete hub air for thrust and torque. [Wake convection](../app/physics/slipstream.gd#L269-L280) uses ambient air at the source in the datum frame. Keep that distinction when unifying providers. Route the same hub loads through [dynamics](../app/physics/dynamics.gd#L109-L134) and [transport](../app/physics/wash_transport.gd#L47-L71). For lateral drift, use −t(vᵧ − aᵧ a·v), where t is the existing bounded convection time. This gives zero for axial flow even with right thrust. Apply the vertical drift factor to the corresponding vertical residual after the axis conversion [W7](#w7).

Expose the value after [tail ground scaling](../app/physics/aero.gd#L646-L659) as a stage result. For each immersed piece use ΔL = L(v + Δv, w) − L(v, w), with w the same dimensional downwash in both evaluations. Preserve the [single sampled lag](../app/sim/flight_session.gd#L6954-L6978). Extend the [manufactured pieces](../app/tests/test_slipstream_downwash.gd#L27-L46) to banked near-ground cases. For glow, compare the [blade forces](../app/physics/glow/propeller.gd#L67-L95) at 0 and 1 RPM before changing [native wake admission](../research/native-kernel/src/nk_wake.hpp#L484-L509). A continuous load does not establish the accuracy of an actuator disc in braking flow. Flag a negative momentum radicand for separate validation.

### FW6 and GP4 · Solve the shaft at the trial pose

Keep [engine-off anchors](../app/physics/ground_start.gd#L156-L174) fixed during the idle solve. Add a pure operating-point callback to the [idle residual](../app/physics/ground_start.gd#L174-L209) for running combustion shafts. Project the current hub air onto the thrust axis and call [steady_rpm](../app/physics/propulsion.gd#L509-L559) with local density and charge ratio. Re-evaluate the accepted pose because the last Jacobian probe may be elsewhere. Return RPM and torque residual alongside the pose. Keep both pose limits (raw 10⁻¹¹ and scaled 10⁻⁹), the existing scaled torque tolerance and the anchor check. Share this result between [preview](../app/sim/flight_session.gd#L3234-L3240) and [installation](../app/sim/flight_session.gd#L5070-L5089). The audited RPM is a regression point to revisit if the wake changes.

For glow glide, freeze the selected fuel, mixture and initial thermal state. Test [static crank hold](../app/physics/glow/flight.gd#L628-L654) at the stopped trim. If it releases forward, solve the six body residuals and nonfiring torque balance together, requiring a negative net torque slope at the moving root. Bypass [cached zero glide RPM](../app/physics/trim.gd#L70-L87). On reset check the live six-axis norm against 10⁻⁸ and the shaft’s unbalanced torque IΩ̇ against a proposed tolerance of 10⁻¹⁰ times the larger of 1 N·m and the absolute propeller torque. Report unresolved equilibrium or offer a transient release explicitly.

### GP2 · A moving wheel can touch before the actuator locks

Extend the existing [gear trajectory](../app/physics/retractable_gear.gd#L18-L64) with elapsed time τ measured from the committed extension e₀. During extension use e(τ) = min(1, e₀ + τ/T) and τ_lock = (1 − e₀)T. Split at path knots and lock. Search each wheel’s signed terrain gap along the moving body and gear path, earliest interval first [W11](#w11). Check interior minima when endpoints are clear. A flat, constant-speed fixture gives the independent root g₀/(sink speed + downward gear speed) within one linear segment.

Use the unlocked force law through the left limit and resume with wheel support only after lock. Route earlier strikes into [terminal event ordering](../app/sim/flight_session.gd#L4212-L4244), preserving the first contact pose. Refine overlapping time brackets before calling a tie. Keep one input sample and one commit. The [existing event locator](../app/physics/event_step.gd#L1-L14) watches a state coordinate, so a terrain gap needs its own evaluator. Extend [gear ground tests](../app/tests/test_retractable_gear_ground.gd#L37-L58) with touchdown just before, at and after lock, a grazing pass and a retraction blocked by weight on wheels.

<a name="rotor-notes"></a>

### D1 · Predict thrust and load together

The [electrical stage](../app/physics/multirotor/controlled_plant.gd#L441-L480) already uses hub velocity for sideways drag. Pass its axial component `V = −(v_air + ω_body × hub)z`, density and relative shaft speed Ω into one rotor evaluator. Return thrust T and resisting torque Q together for the force, yaw moment, motor acceleration and telemetry. The [allocator](../app/physics/multirotor/controlled_plant.gd#L186-L213) assumes a fixed Q/T. Keep that as a documented hover approximation until measured off-design slopes justify a new allocation map.

**Target model.** For positive rotation and powered axial climb define $n=\Omega/(2\pi)$ in revolutions/s and $J=V/(nD)$. Fit $C_T$ and the nonnegative margin $L=C_P-JC_T$ together against thrust and torque [R4](#r4). Interpolate both with nonnegative weights. Reconstruct $T=\rho n^2D^4C_T$ and $Q=\rho n^2D^5(JC_T+L)/(2\pi)$. Then $Q\Omega-TV=\rho n^3D^5L$ throughout a cell. Explicitly branch before division at zero speed. Keep reverse drive, windmilling and damaged props separate. Validate at withheld speeds and densities.

**Interim estimate.** The [fit](../app/data/multirotors/openrc-fpv5-x1.json#L798-L837) uses two vendor bench rows [R7](#r7). At fixed RPM take static $T_0,Q_0$ scaled by density relative to an assumed 1.225 kg/m³. For disc area A hold $Q=Q_0$. As an estimate, let the ideal disc retain its static fraction of available shaft power [R8](#r8). Bisect on $[0,T_0]$ to solve

```math
\frac{T}{2}\left(V+\sqrt{V^2+\frac{2T}{\rho A}}\right)=T_0\sqrt{\frac{T_0}{2\rho A}}.
```

The left side increases with T for $V\geq0$. Reject a static fit whose right side exceeds $Q_0\Omega$. At 1,500 rad/s, 20 m/s and reference density, this gives **1.624 N** per healthy rotor, 32.48 W useful and 54.42 W shaft. The static law gives 3.481 N and 69.63 W useful. This computed example demonstrates the bound. Fixed torque cannot predict unloading. For the calm straight [third-second replay](PHYSICS-RECHECK-2026-12-13.md#climb-power), check thrust work against shaft work and independently against body energy gain plus drag. Balance terminal energy against shaft work, rotor storage change, electrical and friction losses and auxiliary demand.

### H1, H2 and D5 · One contact velocity, one mass matrix

Use body coordinates and a unit outward normal $n$. Let $r$ run from CG to contact, $u$ from hub to contact and $a$ be the phase axis, oriented down for the main rotor and right for the tail at zero flap. Use the [signed phase increment](../app/sim/helicopter_flight_session.gd#L330-L334) consistently in the [terrain](../app/physics/rotorcraft/impact_detector.gd#L488-L554) and [scenery](../app/physics/rotorcraft/impact_detector.gd#L911-L950) bases. At fixed flap define $l=r\times n$ and $h=sg\,n\cdot(a\times u)$, with rotation sense s and positive gear ratio g. Then $v_n=n\cdot v+l\cdot \omega+h\Omega$, where Ω is the unsigned main speed. Apply s only once.

For locked inertia I, [prepared coupling b and reflected inertia D](../app/physics/rotorcraft/flight_dynamics.gd#L93-L107), eliminate the shaft coordinate from the [geared system](../app/physics/rotorcraft/geared_coupling.gd#L63-L76). The single-contact projection [R2](#r2) gives

```math
S=D-b^T I^{-1}b>0,\quad
\beta=1/m+l^T I^{-1}l+\frac{(h-b^T I^{-1}l)^2}{S},\quad
E_n=\frac{\max(0,-v_n)^2}{2\beta}.
```

For the [stock inertias](../app/data/aircraft/xcell_60_research.json#L280-L357), $r=(0.775,0,-0.235)$ m and $n=(0,-1,0)$, the free-shaft calculation gives $\beta=7.962124$ kg⁻¹ and 1,051.907 J at 167 rad/s. The available energy is 1,112.771 J. This is a severity estimate for a rigid, geared, spinning assembly. A unilateral shaft stop requires its own constraint.

On the quad a frame impulse leaves each inertial axial spin fixed. Use $I_e=I-\sum_i J_i e_z e_z^T$ for rotor inertias $J_i$ in [both impulse calculations](../app/physics/multirotor/controlled_plant.gd#L1534-L1591). Return body **and** continuous state with $\Delta \Omega_i=s_i\Delta \omega_z$ as in the [foliage path](../app/physics/multirotor/controlled_plant.gd#L540-L553). Check total energy after each impulse. A direct blade strike can transfer shaft impulse and needs a different Jacobian.

### D3, D4 and EL4 · Order events before committing the tick

Replace [electric plant substep registration](../app/physics/multirotor/controlled_plant.gd#L307-L325) with a framed `step_policy` that performs the existing near-pad subdivisions internally. [Simulation refuses competing subdivisions](../app/sim/simulation.gd#L567-L598). Preserve one controller sample. Carry a provisional active-foot mask and bus mode in the detached integration state. Version any new fields, give them zero derivatives and write them only at transitions. Leave the live model untouched.

1. Bracket the earliest closing foot gap or charge zero. Evaluate approach stages with new foot springs off and existing support active. Keep the bus on its connected branch during charge localization. Subdivide ambiguous stages, including possible discharge followed by regeneration. Refuse unresolved order.
2. Advance to the first root. For coincident feet on a flat pad use equal centroid weights because all depths are zero. Classify before damping. Apply one bounce above 3 m/s unless terminal. The current [response class](../app/physics/multirotor/controlled_plant.gd#L1047-L1051) uses [0.20 restitution](../app/sim/scenery_collision.gd#L22-L25). A symmetric 12 m/s incident patch therefore rebounds at 2.4 m/s immediately. Avoid importing the [1 cm scenery separation](../app/sim/scenery_collision.gd#L346-L349) into a located ground impact.
3. At depletion set charge exactly to zero, disconnect, and advance all four coasting shafts. Recompute later roots after each transition. For simultaneous crash and depletion retain crash priority and zero supply. Pass accepted times and contact points through the [integration receipt](../app/sim/vehicle_model.gd#L68-L78). Remove duplicate endpoint grading. Check $\Delta E_{\rm terminal}+\Delta E_{\rm pack\ loss}=\int_{q_f}^{q_i} V_{\rm oc}(q)\,dq$ by splitting at open-circuit voltage knots. The [single-shaft locator](../app/physics/electric_battery_step.gd#L60-L96) illustrates refinement but assumes monotone discharge.

### H5, H7, H8 and the controllers · Fix the rotor axes before tuning

**Isolated rotor.** Let $d=(-a_1,b_1)$ be horizontal tilt and $\mu=(\mu_x,\mu_y)$. The [existing forcing](../app/physics/rotorcraft/main_rotor.gd#L159-L190) gives opposite signs in these coordinates. For neutral cyclic and zero rates use $d_*=-F\mu-A\mu_z \mu/\Vert \mu\Vert$, with F the existing flapback factor and A the Eq. 27 amplitude without its sign. Set the axial contribution to zero at zero horizontal flow [R3](#r3). For exact rotational symmetry use $n=(d\sin \theta/\theta,-\cos \theta)$ with $\theta=\Vert d\Vert$ and the continuous limit at zero. Keep the horizontal spring moment $K(b_1,a_1)$. Share the normal with [startup](../app/physics/rotorcraft/main_rotor.gd#L317-L340), [water](../app/sim/helicopter_flight_session.gd#L481-L487), contact and [native loads](../research/native-kernel/src/nk_helicopter_main_rotor.hpp#L147-L175). Test rotations of both force and spring moment with the [existing cyclic checks](../app/tests/test_heli_main_rotor.gd#L81-L105).

**Why change the lateral sign?** The [published equations 17–18 and 26](https://users.encs.concordia.ca/~bwgordon/mit_heli_report.pdf#page=10) explain the positive sign in the existing test. Combining their literal translation terms with OpenRC’s force axes gives the small-tilt response $F\,\operatorname{diag}(-1,+1)\mu$ at zero axial flow. This matrix fails to commute with a quarter turn. An isolated rotor with in-plane rotational symmetry permits a response of the form $cI+dR_{90}$, including a possible transverse component. Keeping the implemented forward coefficient and the existing zero cross-coupling gives $-FI$. The proposed change is an explicit model decision. A powered rotor can do positive work. The evidence here is broken rotational symmetry at fixed inputs. Check it at the hub before adding fuselage lever arms, tail loads or cyclic commands. Document the deviation beside the formula in both backends if adopted.

**Tail.** In the regular powered regime equate $2\eta \lambda\sqrt{\mu^2+(\lambda-\mu_z)^2}$ to the capped blade coefficient $\frac{a\sigma}{2}[\theta(1/3+\mu^2/2)+(\mu_z-\lambda)/2]$, now using tail pitch θ and scalar in-plane ratio μ. In the −6 m/s case $\mu_z<0$. On $\lambda\geq0$ momentum rises and blade thrust falls or stays capped. Start at zero and double a positive upper bound until the residual changes sign, with a finite iteration limit. Do not extend it through ambiguous descent roots. Check the [independent bisection](../app/tests/test_heli_tail_rotor.gd#L110-L139), revise the local linear anchors explicitly and verify [fin wash](../app/physics/rotorcraft/aerodynamic_stage.gd#L121-L127) before recomputing hover trim.

**Memory.** At [1.5 rad/s](../app/data/aircraft/xcell_60_research.json#L438-L449), 502 samples request 3.1375 rad before body motion, within one sample of π. On loaded skids track measured heading and admit only a bounded lead below π as tail authority returns. Estimate authority from available yaw moment against rotor reaction and skid resistance. Fade tracking out at release. Use a bounded reference relative to the current heading before adding each incremental command, so even a held command cannot cross the wrap boundary while constrained. Apply the same rule to the [native derivatives](../research/native-kernel/src/nk_helicopter_stage.hpp#L316-L320). On the quad keep [one integral update](../app/physics/multirotor/flight_controller.gd#L365-L396) per armed sample, $I^+=\operatorname{clip}(I+\Delta t[K_i e+K_{aw}(\tau_{\rm allocated}-\tau_{\rm raw})])$. Allocation feedback alone vanishes whenever the stale torque is achievable. The rate-error term must still unwind it.

**Angle mode.** From the [current attitude](../app/physics/multirotor/flight_controller.gd#L450-L475) form body-frame down $d=R^T e_z$. For FC2's bounded roll/pitch rotation vector u use $d_* = \exp(-[u]_{\times}) e_z$. Set $c=d_*\times d$. Scale its horizontal components by $\operatorname{atan2}(\Vert c\Vert,d_*\cdot d)/\Vert c\Vert$ before the existing gain and rate limits. The order follows $\dot d=d\times \omega$. At alignment return zero. At exact opposition choose the positive body roll axis for a centered stick and test both sides of the tie. No unique shortest rotation exists there.

<a name="ground-notes"></a>

### Choose the internal step from the stiffest reachable suspension state

**TRK-01 and TRK-03.** The [lab multiplier](../app/physics/ground_vehicle/vehicle_data.gd#L301-L309) doubles suspension and stop damping together. The [stop damper](../app/physics/ground_vehicle/vehicle_dynamics.gd#L2024-L2037) acts only on compression into that stop. To estimate stiffness, freeze the MT8 on its loaded, compressing bump branch. Ignore arm sweep, pitch, roll and tangential motion. For sprung and wheel vertical displacements use $M=\operatorname{diag}(1.20,0.18)$ kg and

```math
B(a,b)=\begin{bmatrix}a&-a\\-a&a+b\end{bmatrix},\qquad
M\ddot x+B(250,28)\dot x+B(8900,6500)x=0.
```

The [profile](../app/data/vehicles/ground/mt8_bisonte.json#L138-L190) gives $250=2(45+80)$ N·s/m and $8900=900+8000$ N/m. The fastest root of $\det(\lambda^2 M+\lambda C+K)=0$ is about −1,681 s⁻¹. For classical RK4, $R(z)=1+z+z^2/2+z^3/6+z^4/24$ [G4](#g4). Substituting $z=\lambda h$ gives amplification **61.57, 2.74 and 0.279** at 240, 480 and 960 Hz. A short visit to this branch can still yield a passing 480 Hz drop. This calculation only estimates the frozen linear response.

Use four pieces as the initial 2× candidate in [the shared step policy](../app/physics/ground_vehicle/vehicle_dynamics.gd#L531-L565). Combine with existing wet and wall requirements by maximum. Check contact transitions within the interval and compare against eight pieces. Track peak compression, rebound and total energy above static equilibrium at accepted endpoints. Refine from the same checkpoint on failure. The [existing test](../app/tests/test_rcv_vehicle_dynamics.gd#L690-L707) checks bounded motion and restoring force, which leave the energy question open.

For a level symmetric reset, balance the corner load $W=m_sg/4$ against preload $P$, spring and stop. On the bump branch $x=(W-P+k_b x_b)/(k_s+k_b)$. At 2 g, half springs and zero ballast, $(23.53596+4000\times0.05)/4450=0.0502328$ m. Admit that extra 0.233 mm only after checking travel geometry and tire support. Reuse the [preload branch](../app/physics/ground_vehicle/vehicle_dynamics.gd#L2245-L2264) for zero preload. Do not apply the [nitro preload](../app/physics/ground_vehicle/nitro_dynamics.gd#L243-L257) twice.

### Solve tire grip, rolling resistance and axle braking together

**TRK-02, TRK-10, WH1 and WH4.** The [live session](../app/sim/flight_session.gd#L5826-L5849) passes rim speed in m/s to a [finite-slope law](../app/physics/ground_wheels.gd#L145-L190). The separate [GP-12 rows](../app/physics/aircraft_ground_traction.gd#L112-L146) already distinguish external rolling moments from internal braking. Use them and [the existing quadratic solver](../app/physics/ground_traction.gd#L1-L28) as the reference. Adapt the truck’s 14-coordinate matrix separately. The [fixed-hub integrator](../app/physics/aircraft_ground_step.gd#L35-L57) has narrower assumptions about geometry and source events than the live vehicles.

For each accepted interval $h$, freeze geometry and predict generalized velocity $u^*$ with normal, actuator and other applied loads. Remove the old tangential, anchor, rolling and brake terms on this path. Convert aircraft rim speed to relative spin once. With contact Jacobian $J$, prescribed velocity bias $b$ and impulse vector $p$, solve [G2](#g2) [G3](#g3)

```math
\min_p\quad (Ju^*+b)^T p+\tfrac12 p^T J M^{-1}J^T p,
\qquad u^+=u^*+M^{-1}J^T p .
```

Use factored mass solves. For each wheel set $P_n=\int N\,dt$ over the loaded portion. Bound the tire pair by $\sqrt{p_x^2+p_y^2}\le\mu P_n$, the external rolling couple by $C_{rr}RP_n$ and the internal brake impulse by $h d T_{max}$ for held demand $d$. Rolling acts on absolute wheel rotation and braking on relative spin. Only the last bound survives liftoff. Split at lock, load or demand changes. Record prescribed motion work as in [the impulse adapter](../app/physics/aircraft_ground_impulse.gd#L109-L125). Zero impulse is feasible, so an isolated stationary-support solve cannot increase kinetic energy. Check complete accepted steps independently.

**A stationary wheel alone cannot prove a hold.** An endpoint impulse after free translation leaves $ah^2/2$ creep per step under constant acceleration $a$. For the hold branch solve before drifting and use the constrained velocity for translation and rotation. Recheck static balance with changing normal loads. In a level equal-load test with zero rolling and side force, the [jet estimates](../app/data/ground/wheel_profiles.json#L111-L126) give $F_{max}=\min(2d/0.04338,\,0.64\times104.80)$ N. A 30.14 N pull requires about **65.4%** demand. Test 10% and full demand on either side, then add lateral load. Recompute per-wheel margins in flight. This is a controlled fixture, since the audit’s thrust and loads came from a moving aircraft. Measure pull force versus brake command before calibrating [G8](#g8).

For the truck, use the [current relaxation targets](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1863-L1910) when isolating order bias. Freeze the stage and minimize $f^T Wf/2+f^T(Ja_{free}+\dot J u+s/\tau)$ with $W=JM^{-1}J^T$, current slip $s$ and the [existing passive half-planes](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1931-L1955). Compare projected optimality residuals on the final iterate, body response and work after permutation. Redundant rows can have different individual reactions. Switching to finite impulses changes the law and needs a separate handling comparison.

### Preserve entry geometry and charge only irreversible normal work

**CT2, TRK-08 and TRK-07.** At 21.38 m/s the nitro truck travels 89 mm per tick before rotational or suspension motion. Even perfect entry detection leaves a [nearest-face switch](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1045-L1062) possible later. Use a conservative speed bound including body rotation, hub travel and acceleration to bracket entry [G5](#g5). Confirm exact sphere-to-box distance at edges. Keep the entry feature in the candidate checkpoint. Preserve the compliant law up to a defined compression limit, then enforce a unilateral normal reaction. For a gap $g$ to that limit, require $0\le p_n\perp g+h v_n^+\ge0$ on a frozen plane with initial $g\ge0$. Recheck the curved path and split when the active feature changes. Simultaneous hard contacts require updating the tangential solution with the normal impulses.

Move the [wall force assembly](../app/physics/ground_vehicle/vehicle_dynamics.gd#L889-L950) ahead of backend dispatch, following the [wet-force merge](../app/physics/ground_vehicle/vehicle_dynamics.gd#L781-L804). For penetration $\delta$ positive in compression and stored energy $U=k\delta^2/2$, the instantaneous power lost to the compliant normal law is $(N-k\delta)\dot\delta$. The wall’s compression-only damper gives $c\max(\dot\delta,0)^2$. For the [unilateral hull law](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1462-L1476), use the actual clipped load in the general expression.

Accumulate this power with accepted integration weights only. For a separate instantaneous impact, book its normal loss once using $-p_n(v_n^-+v_n^+)/2$ with separating velocity positive. Discard failed attempts. Carry probe identity, contact onset and release through [episode processing](../app/physics/ground_vehicle/vehicle_damage.gd#L109-L160), even when both endpoints are clear. Repeat the clutch-open comparison and a purely elastic, frictionless bounce with zero damage work. After rotor coupling changes, compare identical prescribed contact histories if free revving legitimately changes the trajectory.

### Make ramp force consistent with spring energy

**VD2.** The [current gap](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1295-L1317) samples vertically below the hub. For a stationary smooth terrain patch $S(q)$ and hub $H$, find the nearest point satisfying $(H-S)\cdot S_{q_i}=0$ in both surface directions [G6](#g6). Then $g=(H-S)\cdot n-R$ has $\dot g=\dot H\cdot n$ because the footpoint moves tangentially and the unit normal’s derivative is perpendicular to it. Use $\delta=\max(0,-g)$ for force and potential. With no damping the integral of normal power plus the change in spring energy must vanish.

Use the [tabletop slopes](../app/physics/ground_vehicle/airfield_track.gd#L252-L283) and check interior and boundary candidates on both sides of each seam. The [existing ring helper](../app/physics/wheel_geometry.gd#L41-L63) illustrates search bounds but assumes different geometry and terrain. Compare the integrated residual at 240, 480 and 960 Hz before attributing any jump-distance change to this correction.

<a name="lead-notes"></a>

### Make the earliest event a shared contract

**CT1, CT6, CT7, BL3, BL4, GP2, D3 and EV1.** Give each vehicle a pure path evaluator for the current trial interval. The common search owns the clock and candidate ordering. Geometry, source availability, damage and controller state stay with the vehicle. A useful return value contains a status (clear, hit, unresolved), a time interval in seconds, a stable feature ID, the actual point, outward normal, incident point velocity, residual and work count.

1. Freeze the accepted start and sample the radio once. Bound the trial path, including rotation, gear travel, prop orientation and wave motion. Query candidate obstacles once per conservative region. Reject an interval only if a lower bound proves separation.
2. Evaluate actual signed separation at the start. Apply the existing policy for genuine intersection, separating touch or persistent support. A start inside padding but outside the object remains eligible for entry. Compare distance to a finite capsule using the nearest point on its axis segment. Compare a box in its local frame.
3. Search the earliest unresolved interval first. With a bound L on how fast a gap can close, g(start) > L·Δt + ε proves that interval clear. Include relative translation, angular speed times reach, shape actuation and surface motion. For normalized quaternion interpolation bound its actual nonuniform speed. A midpoint or a short chord by itself cannot exclude a rotational graze.
4. Refine competing intervals until ordered or within a declared tie tolerance. For simultaneous supports, solve the patch together. For gear lock, compare the lock and touchdown times before allowing support. For contact plus source exhaustion, settle both transitions once and reevaluate later candidates under the new dynamics. Never apply an impulse and then grade the reduced incident speed.
5. Advance only to the winning time. Recompute the point and normal on the real shape, commit one event, and integrate the remainder if allowed. On an exhausted search with possible earlier contact, return unresolved and restore the pretrial state. Accumulate damage, audio, logs and controller memory only on acceptance. Version the event stream for replay.

**Cheap wave test.** The [two authored components](../app/data/fields/lake.json#L58-L68) use [linear phase along a straight path](../app/physics/lake_surface.gd#L462-L476). Let g be water down-coordinate minus point down-coordinate. For normalized interval t in [0,1], linear position, linear time and full constant amplitude, the error of linearly interpolating g is at most

```math
B=\frac{1}{8}\sum_i A_i(\Delta\phi_i)^2,\qquad
\Delta\phi_i=2\pi\left(\frac{e_i\cdot\Delta x}{L_i}-\frac{\Delta t}{P_i}\right).
```

Here A is amplitude, e the horizontal unit direction, L wavelength and P period. The bound follows by taking the maximum second derivative and using the linear interpolation remainder. If min(g₀,g₁) exceeds B plus tolerance, discard the span. Otherwise subdivide. The 15 cm audit chord gives B = 82.177 µm with both ends 42.146 µm clear. The middle is 40 µm under. The continuous straight-path zero is at 0.151129 of the tick. The [existing bisection](../app/physics/lake_surface.gd#L574-L590) on the half-path reports approximately 0.151125 of the full tick. Keep a separate interval bound when shore fade, a rotating tip or a changing normal contributes curvature.

**Root identity.** For EV1 the exact derivative of the audit cubic changes sign at 0.123624 and 0.276376 of the tick. Search the three monotone intervals from the left. The first zero is at 0.10. This argument applies to that polynomial. For general interpolated states, estimate interpolation error, check the original trial, handle a grazing minimum explicitly and retain a bounded failure route. A generic time tolerance does not establish the absence of earlier events.

### Launch equilibrium and transactional state

**EL1, EL2, GP3, GP4 and FL3.** Keep the solver request immutable. Include the model and solver version, mass and inventory selection, propulsion type, environment, gravity, requested controls, launch policy, approved interval and initial pack block where relevant. Serialize the effective values through [the trim cache](../app/sim/launch_trim_cache.gd#L43-L57). Changing a temperature with no effect on an ideal supply should not invalidate the ideal trim. Reject late worker results if their identity no longer matches the selected launch.

- **Search.** Add a typed failure reason to [candidate evaluation](../app/physics/cruise_trim.gd#L119-L136). Check finite state, residual, admissible throttle and model limits before marking a rejection as angle-only. From an angle-only lower endpoint, try the next interior speed at half the existing 2 m/s spacing. If still angle-limited, advance within the approved interval under a small evaluation budget. If the first admissible point is already above target throttle, bisect the angle boundary backwards before declaring failure. Never carry a bracket through a failed interior solve. Keep monotonicity checks, warm starts, original interval metadata and the current [Illinois refinement](../app/physics/cruise_trim.gd#L66-L97). Report invalid-domain, unbracketed and exhausted cases separately.
- **Pack initialization.** Build the [initial block](../app/physics/battery/pack_ecm.gd#L55-L70) once from the intended ambient or explicitly stored pack temperature, charge and supervisor state. Propagate it through the operating-point and trim calls. Keep the [ISA default](../app/physics/propulsion.gd#L127-L155) only for explicitly defined reference comparisons. Run the original EL1 fixture before changing its temperature assumption, then recompute its expected speed independently.
- **Restore.** In the [committed restore](../app/sim/flight_session.gd#L8022-L8043) branch compare both old selection fields with the validated incoming pair. If either changed, invalidate the launch equilibrium, then write the pair. The minimal trial used the existing `_trim_density = NAN` path. The durable implementation should compare an explicit launch identity. Avoid calling a public setter during reset callbacks. Preserve the live checkpoint exactly and refit only when a future launch requires it. Refused restores and same-inventory restores must leave reusable work intact.

### Thermal flow and weather coverage

**WN1.** Derive the sampled volume from the allowed origin region expanded by the farthest transformed sensor, panel or hub and the maximum trial displacement. Include the actual field datum and low-water extreme. Validate horizontal, vertical and time coverage when preparing a scenario. The [current schema](../app/physics/wind_spatial_config.gd#L193-L201) caps the below-datum extension at 1 m. The 1 m and 400 m experiments demonstrate the specific failures. They do not cover every possible model or trajectory. If the required margin exceeds the schema, version the schema and all participating fields or narrow the advertised operating region. The [zero extension below datum](../app/physics/wind_spatial_field.gd#L196-L205) is a numerical continuation for trial points. A lake over which the air is still physically above water needs a separately validated surface reference.

**WN3.** The existing circulation law uses a vertical envelope B(z) = peak × sin²(πz/H). Its radial component is proportional to B′. A continuous radial slope into the zero exterior requires B″ to vanish at the edges too. In a band of width b at either end take x = min(z,H−z)/b and q = 1−(1−x)³ for 0 ≤ x < 1, otherwise q = 1. Use Bq in the vertical term and B′q+Bq′ in the radial term. Change the derivative sign at the upper end. Both joins are twice continuously differentiable because q′ and q″ reach zero at x = 1. The new envelope is cubic or higher at each exterior boundary. The 2% band in the trial is a numerical choice. Test 1%, 2% and 5%, including drift, ground transition, top edge and the [speed bound](../app/physics/wind_thermal_field.gd#L200-L211). Keep the old weather identity readable on old replays.

### Tank volume and airship force checks

**FL2.** Normalize apparent gravity to the downward unit vector d. Sort the three projected side lengths abs(dᵢ)Lᵢ into a ≤ b ≤ c. Let h be liquid depth measured from the deepest corner. The bottom-side volume fraction is the distribution function of the sum of three independent uniforms on those spans [C10](#c10). For positive spans set $a_1=a$, $a_2=b$ and $a_3=c$. An independent reference is

```math
F(h)=\frac{1}{6abc}\sum_{S\subseteq\{1,2,3\}}(-1)^{\#S}
\left(h-\sum_{j\in S}a_j\right)_+^3 .
```

Treat the three spans as **indexed** even when equal. For zero spans reduce the dimension and the factorial. The direct sum can lose digits on nearly axial orientations. The [executable checks](#executable-checks) instead integrate a trapezoidal two-uniform distribution over the longest span. Use symmetry around half fill, handle empty and full exactly and bisect the lower half. Use the same surface coordinate d·center + (a+b+c)/2 − h for both [head and pickup](../app/physics/glow/fuel_feed.gd#L34-L66) and the [native implementation](../research/native-kernel/src/nk_glow_feed.hpp#L31-L56). Keep the existing undefined-surface rule below minimum apparent gravity. This is a quasi-static model. It cannot resolve transient slosh or feed-line dynamics.

At 22.2296° the 55AX has two equal nonzero spans. The linear rule places h at 0.2 times one span and encloses 2%. Inverting the volume gives h = 19.4568 mm for 10% fill. At 856.92 kg/m³ and 9.80665 m/s² the pressure adjustment is +90.3836 Pa. The reference checks 256 directions including axes and nearly degenerate spans at 11 fill levels. The maximum absolute fraction discrepancy against a 60-digit calculation was below 10⁻¹². Use a cheaper bounded solve in flight after profiling the repeated closure evaluations. Compare the pickup state around the wet/dry transition before reducing iterations.

**BL1.** At a fin use its air-relative point velocity v = v₀ + ω × r. The existing sign convention gives aₙ = −v·n. With neutral controls, sin α has the sign of aₙ. Replacing sin α cos α by sin α abs(cos α) makes the normal coefficient share that sign for nonnegative slopes and crossflow coefficients. Then the normal contribution to local power is −qS Cₙ aₙ ≤ 0. The profile drag term also dissipates. This proof concerns a neutral passive surface. The absolute value has a kink at broadside. If a continuous derivative is required, compare a narrow, sign-preserving smooth blend to the same sweep before adopting it.

**BL4, CT4 and BL5.** Use three geometric levels. First reject by a world-space bound on the entire swept aircraft. For a vectored rotor, a safe local reach is the distance to the pivot plus pivot-to-hub distance plus disc radius. Then bound each profile interval and transformed disc. Finally confirm the actual contact location. For a straight profile segment with linearly varying radius, the envelope section is a capped frustum. A capsule can be checked against its solid by minimizing distance from the mast segment to the frustum, accounting for cap ends. Rolling over waves additionally needs a bound on water height over each projected footprint. Keep conservative profile margins in the rejection tests. Recompute the cache after hull, vector, field or contact data change.

### Acceptance before changing defaults

1. Keep one recorded input sample per 240 Hz tick. Repeat it across internal subdivisions, then compare against 480 and 960 Hz integration at the same physical times. For the truck stop case extend to 1,920 Hz. Hold the controller clock, seeds, mass, weather and geometry fixed. Report peak error and event timing separately from endpoint error.
2. Pair each reproducer with a nearby case that already passes. Record the last accepted state, the first divergent force or event and the accepted checkpoint. Test reversal, a rejected trial and replay from that checkpoint. Distinguish model energy changes from electrical losses, drag, contact, moving surfaces and commanded work.
3. Implement the selected law once per backend. Compare the reference and native C++ outputs at the force, event and accepted-state boundaries. Check normal and fallback dispatch. Reuse prepared immutable data. Profile hot loops with representative flight and contact traces before adding caches or increasing the global tick rate.
4. For a changed state or sign convention, version the saved state and replay schema. Keep one older fixture and require an explicit migration or clean refusal. Report both the original and updated tests when an expectation changes.
5. For measured models, record hardware, setup, units, density, instrument uncertainty and sample rate. Reserve complete maneuvers or operating points for independent validation. Set tolerances before fitting. A numerical invariant can reject a candidate. Demonstrating handling realism also requires agreed flight or driving targets.

## Executable checks

Save the Python block as `physics_checks.py` and run `python3 physics_checks.py` with Python 3.10 or later and assertions enabled. It reads no project files. It tests six mathematical examples independently of Godot. The simulation trials in [Candidate evidence](#candidate-evidence) require the corresponding engine changes.

| Case | Expected output, rounded | Interpretation |
|---|---|---|
| FL2 | Maximum fraction error < 10⁻¹², 19.4568 mm, +90.3836 Pa | The tilted tank contains the requested volume. |
| CT7 | +42.146, −40.000, +42.146 µm. Bound 82.177 µm. First zero 0.151129. | Checking only the endpoints misses a crossing. |
| EV1 | Turning points 0.123624 and 0.276376. First zero 0.10. | A bracket containing multiple zeros needs ordering. |
| D1 | 1.62401 N and 54.4248 W per rotor | The provisional axial example respects shaft power. |
| TRK-01 | −1,681.21 s⁻¹ and gains 61.57, 2.74, 0.279 | The frozen bump branch motivates a four-piece trial. |
| WH4 | 4.6104 N, 0.653737 demand, 46.1042 N | In this equal-load fixture, 10% slips and full command holds. |

<details>
<summary>Run the six independent calculations</summary>

```python
from itertools import combinations
from math import cos, sin, hypot, pi, prod, factorial, sqrt
from random import Random
from decimal import Decimal as D, getcontext
getcontext().prec = 60

def fraction(h, widths):
    a, b, c = sorted(widths)
    assert c > 0
    def G(x):
        if x <= 0: return 0.
        if x > b: return (x-(a+b)/2) + G(a+b-x)
        if x < a: return x*(x/a)*(x/b)/6
        return (3*x*(x-a)+a*a)/(6*b)
    return (G(h)-G(h-c))/c

def depth(f, widths):
    total = sum(widths)
    if f > .5: return total-depth(1-f, widths)
    if f == 0 or f == .5: return f*total
    lo, hi = 0., total/2
    for _ in range(54):
        h = (lo+hi)/2
        if fraction(h, widths) < f: lo = h
        else: hi = h
    return (lo+hi)/2

def independent(h, widths):
    w = [D(str(x)) for x in widths if x > 0]
    n = len(w)
    return float(sum((-1)**k*max(D(0), D(str(h))-sum(s))**n
                     for k in range(n+1) for s in combinations(w, k))
                 /(factorial(n)*prod(w)))

rng = Random(77)
axes = [(1,0,0), (0,1,0), (0,0,1), (.047,0,.115),
        (1,1,1), (1,1e-10,1e-12)]
axes += [tuple(rng.uniform(-1,1) for _ in range(3)) for _ in range(250)]
err = 0.
for u in axes:
    spans = [abs(x)*L/hypot(*u) for x,L in zip(u,(.115,.065,.047))]
    for f in (0,1e-5,.01,.1,.25,.5,.75,.9,.99,.99999,1):
        err = max(err, abs(independent(depth(f,spans),spans)-f))
assert err < 1e-12
a = .115*.047/hypot(.115,.047)
h = depth(.1,[a,0,a])
print("FL2", err, "h_mm", h*1000, "delta_Pa", (h-.2*a)*856.92*9.80665)

# Straight 15 cm chord at full wave amplitude, centered under both crests.
waves = [(.03,12.,4.,.25,0.),(.025,7.,2.,1.15,2.1)]
def gap(t):
    n = 108.85964186545735 + .15*(t-.5)*cos(pi+1)
    e = 119.3626442461484 + .15*(t-.5)*sin(pi+1)
    return .45-.39504-sum(A*sin(2*pi*((n*cos(q)+e*sin(q))/L-t/(240*T))+p)
                            for A,L,T,q,p in waves)
B = sum(A*(2*pi*(.15*cos(pi+1-q)/L-1/(240*T)))**2
        for A,L,T,q,p in waves)/8
assert gap(0)>0 and gap(1)>0 and gap(.5)<0 and min(gap(0),gap(1))<=B
def first_bracket(fn,lo,hi):
    assert fn(lo)>0>=fn(hi)
    for _ in range(50):
        mid=(lo+hi)/2
        if fn(mid)>0: lo=mid
        else: hi=mid
    return hi
print("CT7", [x*1e6 for x in (gap(0),gap(.5),gap(1),B)],
      "contact", first_bracket(gap,0,.5))

# The event polynomial is exact for this fixture.
def event(t):
    return -((t-.1)*(t-.15)*(t-.35))
s,p = .6,.1025
cuts = [0,(s-sqrt(s*s-3*p))/3,(s+sqrt(s*s-3*p))/3,1]
root = next(first_bracket(event,x,y) for x,y in zip(cuts,cuts[1:])
            if event(x)>0>=event(y))
assert abs(root-.1)<1e-12
print("EV1", cuts, root)

def motor_T(V, omega):
    rho, A = 1.225, pi*.06477**2
    static = 1.5472992026085058e-6*omega**2
    cap = static*sqrt(static/(2*rho*A))
    shaft = 1.6125874623200525e-8*omega**3
    assert 0 <= cap <= shaft and V >= 0
    if V == 0: return static, shaft
    T = first_bracket(lambda t: cap-t*(V+sqrt(V*V+2*t/(rho*A)))/2,
                      0., static)
    assert T*V <= shaft + 1e-9
    return T, shaft

for speed in (0,6,10,11,20,30,50):
    for omega in (200,900,1500,2500):
        motor_T(speed, omega)
print("D1", motor_T(20.,1500.))

def det(z):
    a,b = 250*z+8900, 28*z+6500
    return (1.2*z*z+a)*(.18*z*z+a+b)-a*a
lam = first_bracket(det,-1800.,-1600.)
def rk4(z):
    return 1+z+z*z/2+z**3/6+z**4/24
print("TRK-01", lam, [abs(rk4(lam/hz)) for hz in (240,480,960)])
assert abs(rk4(lam/480))>1>abs(rk4(lam/960))
def support(d):
    return min(2*d/.04338,.64*104.8)
assert support(.1)<30.14<support(1)
print("WH4",support(.1),30.14*.04338/2,support(1))
```

</details>

## Prototype replay

These eight file edits reproduce the seven GDScript trials together. The paired D1 edits include the second calculation path. BL1 uses the selected reflected law. The earlier perpendicular-lift experiment and standalone native H7 experiment are separate comparisons. The code below is for a disposable checkout. It includes an intentionally narrow EL1 search, a partial CT6 path, fixed D1 constants and an H7 sign that conflicts with one existing assertion.

Use a clean, disposable checkout of this documentation commit with the pinned editor and imported project. Keep the reference backend active. From the repository root set `GODOT` to the editor executable. Inspect the patch and probes, then run the Bash block. It creates seven local probe files and applies the trial only after recording the baseline. It leaves the working copy changed so the two states can be inspected. Keep all generated files out of commits. The original audit provides the [test runner and setup](PHYSICS-RECHECK-2026-12-13.md#run-the-most-useful-project-checks).

In the patch block, `=` marks unchanged context to preserve tabs in Markdown. The extraction step restores the ordinary space. Each probe starts with its target name in a comment.

```bash
set -euo pipefail
: "${GODOT:?Set GODOT to the pinned editor}"
doc='external Audits/PHYSICS-SOLUTIONS-2026-12-13.md'
test -z "$(git status --porcelain)"
git diff --quiet 4b01d98736304be258413ad1a9ca626170657c1b HEAD -- app
tmp=$(mktemp -d)
awk '/^```diff$/ {p=1;next} p && /^```$/ {exit} p {sub(/^=/," ");print}' "$doc" > "$tmp/trial.diff"
git apply --check "$tmp/trial.diff"
names=(fuel trim fin thermal mast rot pad)
for name in "${names[@]}"; do
  path="app/audit_${name}.gd"
  test ! -e "$path"
  awk -v tag="# probe $name" '$0==tag {p=1;next} p && /^```$/ {exit} p' "$doc" > "$path"
  test -s "$path"
done
for version in baseline trial; do
  if [ "$version" = trial ]; then git apply "$tmp/trial.diff"; fi
  for name in "${names[@]}"; do
    python3 tools/godot/run_checked.py --label "physics-$version-$name" --timeout 410 -- \
      "$GODOT" --headless --path app --audio-driver Dummy --script "res://audit_${name}.gd"
  done
done
```

<details>
<summary>Experimental changes to eight GDScript files</summary>

```diff
--- a/app/sim/flight_session.gd
+++ b/app/sim/flight_session.gd
@@ -8031,6 +8031,8 @@
=			_gear_request_inhibited = false
=		_wheel_brake_demand = snapshot.inputs[wheel_brake_input_index()] if wheel_brake_input_index() >= 0 else 0.0
=		_flap_requested = snapshot.inputs[flap_input_index()] if flaps_available() else 0.0
+		if fuel_start_fill != restored_fuel_fill or _fuel_start_fill_known != restored_fuel_fill_known:
+			_trim_density = NAN
=		fuel_start_fill = restored_fuel_fill
=		_fuel_start_fill_known = restored_fuel_fill_known
=		_failures = restored_failures
--- a/app/physics/cruise_trim.gd
+++ b/app/physics/cruise_trim.gd
@@ -43,6 +43,24 @@
=	var search_iterations := 0
=	var low := _solve_candidate(reference_speed_mps, model, g, throws, rho, engine_charge_ratio, max_alpha_rad)
=	search_iterations += 1
+	if not low.ok and low.get("reason", "") == "alpha":
+		var bad := reference_speed_mps
+		var good := minf(max_speed_mps, bad + 0.5 * BRACKET_STEP_MPS)
+		for j in 16:
+			if good-bad <= 1.e-6: break
+			var trial := _solve_candidate(good,model,g,throws,rho,engine_charge_ratio,max_alpha_rad)
+			search_iterations += 1
+			if trial.ok:
+				if trial.throttle <= target_throttle+THROTTLE_TOLERANCE:
+					low = trial
+					break
+				good = (good+bad)*.5
+			elif trial.get("reason","") == "alpha":
+				if j == 0: break
+				var next := good + .5*(good-bad)
+				bad = good
+				good = next
+			else: break
=	if not low.ok:
=		return _failure(low.message, reference_speed_mps, target_throttle, max_speed_mps, search_iterations)
=	if low.throttle > target_throttle + THROTTLE_TOLERANCE:
@@ -51,7 +69,7 @@
=		return _success(low, reference_speed_mps, target_throttle, max_speed_mps, search_iterations)
=
=	var high: Dictionary = {}
-	var speed := reference_speed_mps
+	var speed := float(low.V)
=	while speed < max_speed_mps:
=		var next_speed := minf(max_speed_mps, speed + BRACKET_STEP_MPS)
=		var candidate := _solve_candidate(next_speed, model, g, throws, rho, engine_charge_ratio, max_alpha_rad, _guess(low))
@@ -126,7 +144,7 @@
=	if result.throttle < 0.0 or result.throttle > 1.0:
=		return { ok = false, message = "level trim throttle is outside 0..1 at %.2f m/s" % speed_mps }
=	if absf(result.alpha) > max_alpha_rad:
-		return { ok = false, message = "level trim exceeds the attached-flow angle limit at %.2f m/s" % speed_mps }
+		return { ok = false, reason = "alpha", message = "level trim exceeds the attached-flow angle limit at %.2f m/s" % speed_mps }
=	if result.residual > 1.0e-8:
=		return { ok = false, message = "level trim residual is too large at %.2f m/s" % speed_mps }
=	return result
--- a/app/physics/airship/airship_dynamics.gd
+++ b/app/physics/airship/airship_dynamics.gd
@@ -164,7 +164,7 @@
=		var alpha_e: float = alpha - float(fin.flap_tau) * delta * float(fin.te_sign)
=		var sa := M.sin_(alpha_e)
=		var ca := M.cos_(alpha_e)
-		var cn: float = float(fin.lift_slope) * sa * ca + float(fin.crossflow_drag) * sa * absf(sa)
+		var cn: float = float(fin.lift_slope) * sa * absf(ca) + float(fin.crossflow_drag) * sa * absf(sa)
=		var air_speed := sqrt(vfx * vfx + vfy * vfy + vfz * vfz)
=		var drag_k := half_rho * area * float(fin.drag) * air_speed
=		var normal_force := q_area * cn
--- a/app/physics/wind_thermal_field.gd
+++ b/app/physics/wind_thermal_field.gd
@@ -286,6 +286,14 @@
=	var vertical_sine := M.sin_(vertical_wave)
=	var vertical_value := peak * vertical_sine * vertical_sine
=	var vertical_derivative := peak * 3.1415926535897932384626433832795 / top * M.sin_(2.0 * vertical_wave)
+	var band := top * 0.02
+	var distance := minf(height_agl, top - height_agl)
+	if distance < band:
+		var y := 1.0 - distance/band
+		var phi := 1.0 - y*y*y
+		var dphi := (1.0 if height_agl < top * 0.5 else -1.0) * 3.0*y*y/band
+		vertical_derivative = vertical_derivative * phi + vertical_value * dphi
+		vertical_value *= phi
=	var exponential := M.exp_(-radial_squared / radius_squared)
=	var radial_velocity := -0.5 * lifecycle * vertical_derivative * radial_distance * exponential * taper
=	var vertical_up_velocity := 0.0
--- a/app/sim/scenery_collision.gd
+++ b/app/sim/scenery_collision.gd
@@ -532,6 +532,11 @@
=	var radius := float(proxy.radius) + padding
=	var half_length := float(proxy.half_length)
=	var candidates: Array[float] = []
+	var dz0 := maxf(absf(z0) - half_length, 0.)
+	var start_d2 := x0*x0 + y0*y0 + dz0*dz0
+	if padding > 0. and start_d2 > float(proxy.radius)*float(proxy.radius) and start_d2 <= radius*radius:
+		var clear_entry := _segment_capsule(start,finish,proxy,0.0)
+		if clear_entry.get("hit",false): return clear_entry
=	var horizontal_a := dx * dx + dy * dy
=	var horizontal_b := 2.0 * (x0 * dx + y0 * dy)
=	var horizontal_c := x0 * x0 + y0 * y0 - radius * radius
--- a/app/physics/rotorcraft/main_rotor.gd
+++ b/app/physics/rotorcraft/main_rotor.gd
@@ -186,7 +186,7 @@
=	var a_rate: float = -body_rates[1] + (-a1 + flapback * mu_x + axial_flap * mu_z \
=		- model.cyclic_longitudinal_gain_nominal_rad_per_rad * gain_scale * cyclic_forward) / tau
=	# Eqs. 17 and 26 together give PLUS flapback*mu_y (the initial plan had minus).
-	var b_rate: float = -body_rates[0] + (-b1 + flapback * mu_y \
+	var b_rate: float = -body_rates[0] + (-b1 - flapback * mu_y \
=		+ model.cyclic_lateral_gain_nominal_rad_per_rad * gain_scale * cyclic_right) / tau
=	if not _finite([ct_ideal, ct, thrust, cq, torque, tau, a_rate, b_rate, fx, fy, fz, mx, my, mz]) or tau <= 0.0:
=		return {"ok": false}
--- a/app/physics/multirotor/controlled_plant.gd
+++ b/app/physics/multirotor/controlled_plant.gd
@@ -450,6 +450,19 @@
=		var load: float = maxf(health, BROKEN_PROP_LOAD)
=		var thrust: float = _k_t * motoring * motoring * health
=		var torque: float = _k_q * motoring * motoring * load
+		var axial_v := -(v_air[2] + rates[0] * hy - rates[1] * hx)
+		if axial_v > 0. and thrust > 0. and health == 1.:
+			var da := density * PI * 0.06477 * 0.06477
+			var budget := thrust * sqrt(thrust / (2. * da))
+			var tl := 0.
+			var th := thrust
+			for tick_ in 32:
+				var trial_t := .5 * (tl + th)
+				if .5*trial_t*(axial_v + sqrt(axial_v*axial_v + 2.*trial_t/da)) <= budget:
+					tl=trial_t
+				else:
+					th=trial_t
+			thrust=tl
=		if omega < 0.0:
=			# DR-19e: a prop spinning backwards (turtle mode) pushes the other way at a fraction of its efficiency; its
=			# drag torque opposes the reversed rotation.
--- a/app/physics/multirotor/rotor.gd
+++ b/app/physics/multirotor/rotor.gd
@@ -23,6 +23,17 @@
=	var torque: float = c_q * omega * omega
=	# Air velocity at the hub: the CG air velocity plus the rotation sweep.
=	var v_hub: PackedFloat64Array = M.add(v_air, M.cross(rates, hub))
+	if v_hub[2] < 0. and thrust>0.:
+		var da := 1.225 * PI * 0.06477 * 0.06477
+		var cap := thrust * sqrt(thrust / (2. * da))
+		var low := 0.
+		var high := thrust
+		for j in 32:
+			var t := (low+high)*.5
+			var vi := .5*(v_hub[2]+sqrt(v_hub[2]**2+2.*t/da))
+			if t*(vi-v_hub[2]) > cap: high=t
+			else: low=t
+		thrust=low
=	var force: PackedFloat64Array = M.v3(-k_h * omega * v_hub[0], -k_h * omega * v_hub[1], -thrust)
=	var moment: PackedFloat64Array = M.cross(hub, force)
=	# Reaction of the aerodynamic torque and of the rotor's inertial acceleration, both about a = [0, 0, −1].
```

</details>

<details>
<summary>FL3 · restored fuel</summary>

```gdscript
# probe fuel
extends SceneTree

const Flight = preload("res://sim/flight_session.gd")
const Quad = preload("res://sim/multirotor/session.gd")
const FC = preload("res://physics/multirotor/flight_controller.gd")
const Ground = preload("res://sim/ground_vehicle/session.gd")
const Nitro = preload("res://physics/ground_vehicle/nitro_dynamics.gd")
var wall_north: float

func _initialize():
	Engine.physics_ticks_per_second = 240
	run.call_deferred()

func run():
	fuel_reset(0.25, 1.0)
	fuel_reset(1.0, 0.25)
	quit()

func jet(fill):
	var f = Flight.new()
	f.setup_stage_backend("gdscript_reference")
	f.input_enabled = false
	f.setup("res://data/aircraft/sebart_avanti_s_a200.json")
	assert(f.set_fuel_start_fill(fill))
	f.reset()
	return f

func fuel_reset(fill, destination):
	var a = jet(fill)
	var b = jet(destination)
	assert(b.restore_checkpoint_json(a.checkpoint_json()))
	assert(var_to_bytes(a.sim.checkpoint()) == var_to_bytes(b.sim.checkpoint()))
	for f in [a, b]:
		f.reset()
		f.reset()
		f.sim.set_paused(false)
		for i in 120:
			f.sim.step()
		assert(f.sim.tick == 120 and f.sim.fault_reason.is_empty())
		print("FL3 fill=", fill, " restored=", f == b, " pitch_deg_s=", rad_to_deg(f.sim.state[11]))
	a.free()
	b.free()
```

</details>

<details>
<summary>EL1 · hot-and-high launch</summary>

```gdscript
# probe trim
extends SceneTree
const Flight := preload("res://sim/flight_session.gd")
const Weather := preload("res://physics/wind_config.gd")
const Cruise := preload("res://physics/cruise_trim.gd")
const Trim := preload("res://physics/trim.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
func _initialize():
	for id in ["guaro3d-twin-porter","moonrunner-x99","extra-300-electric","stik-electric-6s","turbo-lumber-evolution"]:
		for mode in ["ideal","pack"]:
			var path=Catalog.data_for(id,mode)
			var s=Flight.new()
			s.setup_stage_backend("gdscript_reference")
			s.trim_throttle=Flight.CRUISE_TRIM_THROTTLE
			s.setup(path,id)
			if not s.setup_weather(Weather.preset("hot-high")):
				print("weather failure ",s.weather_error)
				quit(1)
				return
			root.add_child(s)
			s.input_enabled=false
			s.reset()
			print(id," ",mode," player=",Catalog.can_fly(id)," path=",path," is_flyable=",s.is_flyable()," start_error=",s.start_error)
			if s.aircraft.ok:
				var args=s._selected_airborne_trim_request(s.aircraft.model).arguments
				var seed=Trim.solve("level",args[0],args[3],args[4],args[5],args[6],args[7])
				print("seed ",args[0]," angle_deg=",rad_to_deg(seed.alpha)," duty=",seed.throttle," limit_deg=",rad_to_deg(args[8])," density=",args[6]," ceiling=",args[2])
				for delta in [0.]:
					var test=Cruise.solve_level_at_throttle(args[0]+delta,args[1],args[2],args[3],args[4],args[5],args[6],args[7],args[8])
					print("seed ",args[0]+delta," ok=",test.ok," V=",test.V," angle_deg=",rad_to_deg(test.alpha)," duty=",test.throttle," residual=",test.residual)
			s.free()
	print("DONE")
	quit()
```

</details>

<details>
<summary>BL1 · passive fin sweep</summary>

```gdscript
# probe fin
extends SceneTree
const Blimp = preload("res://physics/airship/airship_data.gd")
const Dyn = preload("res://physics/airship/airship_dynamics.gd")
const M = preload("res://physics/math3d.gd")
func _initialize():
	var b = Blimp.load_file("res://data/airships/rc-blimp-5m.json")
	var model = Blimp.derive(b.data,1.225,9.80665,b.data.ballast.default_heaviness).model
	var c = PackedFloat64Array()
	c.resize(Blimp.CONTINUOUS_SIZE)
	c[Blimp.SOC] = 1.0
	var wind = PackedFloat64Array([0,0,0])
	var u = PackedFloat64Array([0,0,0,0])
	var s = PackedFloat64Array([0,0,-6,0,0,0,1,0,0,0,0,0,0])
	for vx in [-4.0,4.0]:
		s[3]=vx
		s[4]=1.
		var r=Dyn.evaluate(model,s,c,u,wind,Callable(),true)
		var power=0.
		for f in r.info.fins:
			power+=vx*f.force[0]+f.force[1]
		print("vx ",vx," P ",power," all ",vx*r.loads[0]+r.loads[1])
	var count=0
	var peak=-INF
	var positive=0
	for axis in [0,1]:
		for omega in [0.,.6]:
			s[10]=omega
			s[11]=-omega*.25
			s[12]=omega*.3
			for a in range(-180,180):
				s[3]=4.*cos(deg_to_rad(a))
				s[4]=4.*sin(deg_to_rad(a)) if axis==0 else 0.
				s[5]=4.*sin(deg_to_rad(a)) if axis==1 else 0.
				var r=Dyn.evaluate(model,s,c,u,wind,Callable(),true)
				for j in 3:
					var v=M.add(s.slice(3,6),M.cross(s.slice(10,13),model.fins[j].centroid))
					var p=M.dot(v,r.info.fins[j].force)
					peak=maxf(peak,p)
					count+=1
					if p>1.e-10: positive+=1
	print("n ",count," positive ",positive," peak ",peak)
	quit()
```

</details>

<details>
<summary>WN3 · thermal slope</summary>

```gdscript
# probe thermal
extends SceneTree
const Flight=preload("res://sim/flight_session.gd")
const Config=preload("res://physics/wind_config.gd")
const Field=preload("res://physics/wind_field.gd")
const Aero=preload("res://physics/aero.gd")
const M=preload("res://physics/math3d.gd")
func _initialize():
	var cfg=Config.preset("spatial-thermal-soaring-v2")
	var field=Field.build(cfg).field
	var cell=cfg.spatial_wind.thermal_field.cells[0]
	var t=cell.birth_s+0.5*cell.duration_s
	var n=cell.center_ne_m[0]+0.5*cell.duration_s*cell.drift_ne_mps[0]
	var e=cell.center_ne_m[1]+0.5*cell.duration_s*cell.drift_ne_mps[1]
	var r=cell.radius_m/sqrt(2.)
	print("thermal at midpoint t=",t," n=",n," e=",e)
	for h in [-0.1,0.0,0.1,0.01,0.001,100.0,200.0]:
		var center=field.sample_world(PackedFloat64Array([n,e,-h]),t)
		var ring=field.sample_world(PackedFloat64Array([n+r,e,-h]),t)
		var remote=field.sample_world(PackedFloat64Array([n+300.0,e,-h]),t)
		print("h=",h," center=",center," sample minus remote north=",ring[0]-remote[0]," slope=", (ring[0]-remote[0])/h if h!=0 else NAN)
	quit()
```

</details>

<details>
<summary>CT6 · mast entry</summary>

```gdscript
# probe mast
extends SceneTree
const World=preload("res://scenery/collision_world.gd")
const Flight=preload("res://sim/flight_session.gd")
const Scenery=preload("res://sim/scenery_collision.gd")
const M=preload("res://physics/math3d.gd")
func _initialize():
 Engine.physics_ticks_per_second=240
 run.call_deferred()

func run():
 var raw=JSON.parse_string(FileAccess.get_file_as_string("res://data/fields/lights.json")).installations[0]
 var proxies:Array[Dictionary]=[]
 World._add_lights(proxies,{installations=[{id=raw.id,type=raw.type,north=raw.north.value,east=raw.east.value,height=raw.height.value,collision_radius=raw.collision_radius.value}]})
 var world=World._index_proxies(proxies).world
 for name in ["stik_electric_6s","extra_300_electric"]:
  var s=Flight.new()
  s.setup_stage_backend("gdscript_reference")
  s.input_enabled=false
  s.setup("res://data/aircraft/battery/"+name+"_pack.json")
  root.add_child(s)
  assert(s.set_collision_world(world))
  var hull=s.aircraft.model.crash_hull
  var p=PackedFloat64Array([-INF,0,0])
  var radius=0.0
  for i in range(0,hull.size(),3):
   var b=hull.slice(i,i+3)
   radius=maxf(radius,M.norm(b))
   if p[0]<b[0]: p=b
  print(name," R=",radius," p=",p)
  var a=PackedFloat64Array([0,0,-4.0,14.0,0.0,0.0,1,0,0,0,0,0,0])
  var traj=[a]
  var pads=[0.0]
  s.reset()
  s.sim.state=a
  s.sim.inputs[0]=1.0
  s.sim.set_paused(false)
  for i in 45:
   s.sim.step()
   var b=s.sim.state.duplicate()
   traj.append(b)
   pads.append(Scenery._rotational_chord_padding(traj[i].slice(6,10),b.slice(6,10),radius))
  var j=1
  for k in range(1,33):
   if pads[k+1]-pads[k]>pads[j+1]-pads[j]: j=k
  print("max delta ",j," rate=",traj[j][10]," pads µm=",pads[j]*1e6,",",pads[j+1]*1e6)
  var pt=M.add(traj[j].slice(0,3),M.q_rotate(traj[j].slice(6,10),p))
  for weight in [-1.0,0.5,2.0]:
   var gap=lerpf(pads[j],pads[j+1],weight)
   s.reset()
   var start=a.duplicate()
   start[0]=-8.07-pt[0]-gap
   start[1]=-pt[1]
   # Independent crossing time for this isolated cylinder and known approach.
   # Translate the unobstructed path to the requested starting position.
   var left=traj[j].duplicate()
   var right=traj[j+1].duplicate()
   for axis in 2:
    left[axis]+=start[axis]
    right[axis]+=start[axis]
   var lo=0.
   var hi=1.
   for cut in 52:
    var fraction=0. if cut==0 else (1. if cut==1 else (lo+hi)*.5)
    var trial=Scenery.state_at_fraction(left,right,fraction)
    var nose=M.add(trial.slice(0,3),M.q_rotate(trial.slice(6,10),p))
    var d2=(nose[0]+8.)**2+nose[1]**2
    if cut==0: assert(d2>.07**2)
    if cut==1: assert(d2<.07**2)
    if d2>.07**2: lo=fraction
    else: hi=fraction
   print("gap_um=",gap*1.e6," free_nose_tick=",j+1," fraction=",hi)
   s.sim.state=start
   s.sim.inputs[0]=1.0
   s.sim.set_paused(false)
   print("start=",start.slice(0,3)," gap_um=",gap*1e6)
   for i in j+20:
    s.sim.step()
    assert(s.sim.fault_reason.is_empty())
    var b=s.sim.state
    var c=M.add(b.slice(0,3),M.q_rotate(b.slice(6,10),p))
    if i>=j-2:
     print("tick=",s.sim.tick," hit=",s._last_scenery_event!=null," gap_mm=",1000.0*(sqrt((c[0]+8)**2+c[1]**2)-0.07)," index=",s._last_scenery_event.point_index if s._last_scenery_event!=null else -1)
    if s._last_scenery_event!=null:
     var h=s._last_scenery_event
     print("event fraction=",h.time_fraction," terminal=",h.terminal," normal_mps=",h.normal_speed_mps," J=",h.impact_energy_j," damage=",s._scenery_damage)
     if h.terminal: break
  s.free()
 quit()
```

</details>

<details>
<summary>H7 · rotated flow</summary>

```gdscript
# probe rot
extends SceneTree
const H=preload("res://physics/rotorcraft_data.gd")
const Stage=preload("res://physics/rotorcraft/main_rotor_stage.gd")
const M=preload("res://physics/math3d.gd")
# Isolate the stock main-rotor stage in level hub flow. A 90-degree rotation
# preserves shaft direction, thrust and force projected along the flow.
func _initialize():
 var rotor=H.load_file("res://data/aircraft/xcell_60_research.json").context.main_model
 var z=M.v3(0,0,0)
 for u in [0.,10.,18.]:
  for angle in [0.,45.,90.,180.,270.]:
   var v=M.v3(u*cos(deg_to_rad(angle)),u*sin(deg_to_rad(angle)),0)
   var s=M.v3(0,0,0)
   var start=Stage.evaluate(rotor,s,167.,v,z,.1,0,0,.1,-1,1,0,true)
   # Solve the monotone induction fixed point, then solve the two
   # uncoupled linear flap ODEs exactly for their constant-input targets.
   var lo=0.
   var hi=12.
   for i in 56:
    s[2]=(lo+hi)/2.
    var cell=Stage.evaluate(rotor,s,167.,v,z,.1,0,0,.1,-1,1,0,true)
    if cell.inflow.target>s[2]: lo=s[2]
    else: hi=s[2]
   var base=Stage.evaluate(rotor,s,167.,v,z,.1,0,0,.1,-1,1,0,true)
   s[0]=base.derivative[0]*base.rotor.effective_flap_time_constant_s
   s[1]=base.derivative[1]*base.rotor.effective_flap_time_constant_s
   var end=Stage.evaluate(rotor,s,167.,v,z,.1,0,0,.1,-1,1,0,true)
   var compact=Stage.evaluate(rotor,s,167.,v,z,.1,0,0,.1,-1,1,0,false)
   var power=M.dot(v,end.loads.slice(0,3))
   print("mps=",u," az_deg=",angle," mu=",end.rotor.mu," initial flap rate=",start.derivative.slice(0,2)," eq [a1,b1,vi]=",s," residual=",M.norm(end.derivative)," T_N=",end.rotor.thrust_n," F=",end.loads.slice(0,3)," OmegaQ_W=",end.rotor.torque_nm*167," FdotV_W=",power," compact=",end.loads==compact.loads)
 quit()
```

</details>

<details>
<summary>D1 · energy window</summary>

```gdscript
# probe pad
extends SceneTree
const Session = preload("res://sim/multirotor/session.gd")
const FC = preload("res://physics/multirotor/flight_controller.gd")
func _initialize():
 Engine.physics_ticks_per_second=240
 run.call_deferred()

func run():
 for throttle in [0.24,0.3,0.4,0.5]:
  var s=Session.new()
  root.add_child(s)
  assert(s.prepare({}, {start="pad", throttle_policy="absolute", crash_model="graded"}))
  assert(s.resume())
  var p=FC.neutral_input()
  assert(s.tick_once(p))
  p[FC.IN_ARM]=1
  assert(s.tick_once(p))
  p[FC.IN_THROTTLE]=throttle
  var work=0.
  var shaft=0.
  var loss=0.
  var pack=0.
  var E0=0.
  var q=s.plant
  print("model ",q.rho," kT ",q._k_t," kQ ",q._k_q," env ",q.environment)
  for i in 720:
   assert(s.tick_once(p) and s.crash.is_empty() and s.fault_reason.is_empty())
   if i<479: continue
   var x=s.sim.state
   var y=s.sim.continuous
   var w=0.5 if i in [479,719] else 1.
   var E=.545*(.5*(x[3]**2+x[4]**2+x[5]**2)-9.80665*x[2])
   if i==479:E0=E
   var r=q._evaluate(x,y,s.sim.time(),s.sim.aux,s.sim.modes)
   var thrust=-r.loads[2]-.5*q.rho*.02*x[5]*absf(x[5])
   work+=w*thrust*(-x[5])/240.
   for j in 4:
    shaft+=w*q._k_q*y[j]*y[j]*y[j]/240.
   loss+=w*.5*q.rho*.02*pow(absf(x[5]),3)/240.
   if i in [479,719]:
    var spin=0.
    for j in 4: spin+=.5*q._rotor_inertia[j]*y[j]**2
    print("throttle=",throttle," n=",i+1," h=",-x[2]," uvw=",x.slice(3,6)," pqr=",x.slice(10)," pack=",y[5]," rotor_J=",spin)
    if i==479: pack=y[5]
    else: print("Tdx=",work," Qωdt=",shaft," pack_J=",y[5]-pack," drag_z=",loss," body+drag=",E-E0+loss)
  s.free()
 quit()
```

</details>

### Second mast trial

Continue in the same disposable checkout and Bash session after the first trial. The mast probe also reports the independent nose crossing fraction. Compare every hit and inspect the logs for `CT6 budget exhausted`. Any occurrence means that query used the fallback. The proof and timing targets are [above](#why-the-second-mast-test-changes-the-recommendation).

```bash
awk '/^```patch$/ {p=1;next} p && /^```$/ {exit} p {sub(/^=/," ");print}' "$doc" > "$tmp/second.diff"
git apply --check "$tmp/second.diff"
git apply "$tmp/second.diff"
for scene in audit_mast tests/test_landscape_collision tests/test_collision_tie_order tests/test_scenery_damage_session; do
  python3 tools/godot/run_checked.py --label "second-${scene##*/}" --timeout 410 -- \
    "$GODOT" --headless --path app --audio-driver Dummy --script "res://$scene.gd"
done
```

<details>
<summary>Replace the first CT6 trial with the mixed straight and rotating search</summary>

```patch
--- a/app/sim/scenery_collision.gd
+++ b/app/sim/scenery_collision.gd
@@ -156,7 +156,11 @@
=				var proxy: Dictionary = world.proxies[proxy_index]
=				if not _aabb_overlap(proxy, min_n, max_n, min_e, max_e, min_d, max_d):
=					continue
-				var local_hit: Dictionary = _segment_proxy(probe_a, probe_b, proxy, padding)
+				var local_hit: Dictionary = {}
+				if str(proxy.shape) != "box":
+					local_hit = _advance_probe(p0,p1,q_start,q_end,body_point,proxy,fraction0,fraction1)
+				if local_hit.is_empty():
+					local_hit = _segment_proxy(probe_a, probe_b, proxy, padding)
=				if not local_hit.get("hit", false):
=					continue
=				var tick_fraction := fraction0 + (fraction1 - fraction0) * float(local_hit.fraction)
@@ -532,11 +536,6 @@
=	var radius := float(proxy.radius) + padding
=	var half_length := float(proxy.half_length)
=	var candidates: Array[float] = []
-	var dz0 := maxf(absf(z0) - half_length, 0.)
-	var start_d2 := x0*x0 + y0*y0 + dz0*dz0
-	if padding > 0. and start_d2 > float(proxy.radius)*float(proxy.radius) and start_d2 <= radius*radius:
-		var clear_entry := _segment_capsule(start,finish,proxy,0.0)
-		if clear_entry.get("hit",false): return clear_entry
=	var horizontal_a := dx * dx + dy * dy
=	var horizontal_b := 2.0 * (x0 * dx + y0 * dy)
=	var horizontal_c := x0 * x0 + y0 * y0 - radius * radius
@@ -760,3 +759,32 @@
=
=static func _negate4(q: PackedFloat64Array) -> PackedFloat64Array:
=	return PackedFloat64Array([-q[0], -q[1], -q[2], -q[3]])
+
+
+# Comparison experiment for an initially separated point and a static capsule.
+static func _advance_probe(p0: PackedFloat64Array,p1: PackedFloat64Array,
+		q0: PackedFloat64Array,q1: PackedFloat64Array,arm: PackedFloat64Array,
+		proxy: Dictionary,a: float,b: float) -> Dictionary:
+	var dq2 := 0.0
+	for j in 4:
+		dq2 += (q1[j]-q0[j])*(q1[j]-q0[j])
+	if dq2 == 0.0:
+		var offset := M.q_rotate(q0,arm)
+		return _segment_capsule(M.add(_lerp3(p0,p1,a),offset),M.add(_lerp3(p0,p1,b),offset),proxy,0.0)
+	var speed := M.norm(M.sub(p1,p0)) + 2.0*M.norm(arm)*sqrt(2.0*dq2/(1.0+_dot4(q0,q1)))
+	var t := a
+	for iteration in 64:
+		var pos := M.add(_lerp3(p0,p1,t),M.q_rotate(_attitude_at(q0,q1,t),arm))
+		var z := pos[2]-float(proxy.down)
+		var h := float(proxy.half_length)
+		var n := M.v3(pos[0]-float(proxy.north),pos[1]-float(proxy.east),z-clampf(z,-h,h))
+		var gap := M.norm(n)-float(proxy.radius)
+		if iteration == 0 and gap <= 0.0:
+			return {}
+		if gap <= 1.e-11:
+			return {hit=true, fraction=(t-a)/(b-a), normal=n}
+		if gap > speed*(b-t)+1.e-11:
+			return {hit=false}
+		t=minf(b,t+0.95*gap/speed)
+	print("CT6 budget exhausted")
+	return {}
```

</details>

## Sources

These books, papers, data sets and technical references support the methods. The installation values, proposed limits and prototype measurements belong to this audit. Each reference identifies the part that transfers to OpenRC.

### Airplane aerodynamics and controls

- <a name="w1"></a> **W1** [Ø. N. Smogeli, *Control of Marine Propellers*, NTNU (2006), §2.1.2, equations 2.29–2.33](https://assor.folk.ntnu.no/PhD%20Thesis/Smogeli_PhD_Thesis.pdf#page=34). An angle and combined speed remain useful through zero shaft speed. Only the coordinates transfer to air. Marine thrust and torque data do not.
- <a name="w2"></a> **W2** [R. C. Nelson, *Flight Stability and Automatic Control*, 2nd ed. (1998), §3.2, pp. 97–100](https://home.engineering.iastate.edu/~shermanp/AERE355/lectures/Flight_Stability_and_Automatic_Control_N.pdf#page=110). Rigid point velocities and angular momentum about the mass center. Apply these at a frozen mass state for the load comparison.
- <a name="w3"></a> **W3** [M. S. Selig, *Modeling Propeller Aerodynamics and Slipstream Effects on Small UAVs in Realtime*, AIAA 2010-7938, §IV.A, equation 21](https://m-selig.ae.illinois.edu/pubs/Selig-2010-AIAA-2010-7638-PropAeroSim.pdf). Local velocity and propeller wash combine before evaluating an immersed surface. Its example aircraft cannot establish Stik gains.
- <a name="w4"></a> **W4** [S. Katzoff, *Longitudinal Stability and Control with Special Reference to Slipstream Effects*, NACA TR 690 (1940)](https://ntrs.nasa.gov/citations/19930091767). Tail flow direction, dynamic pressure and pitching moments were measured under different power and tail settings. This motivates separating the wash increment from the free tail.
- <a name="w5"></a> **W5** [E. A. Morelli, *Practical Aspects of Multiple-Input Design for Aircraft System Identification Flight Tests* (2021)](https://ntrs.nasa.gov/citations/20210018115). Input independence, actual actuator response and uncertainty when identifying coupled derivatives from flight data.
- <a name="w6"></a> **W6** [T. Sinnige et al., *Aerodynamic Performance of a Wingtip-Mounted Tractor Propeller Configuration in Windmilling and Energy-Harvesting Conditions*, AIAA 2019-3033, p. 6](https://pure.tudelft.nl/ws/portalfiles/portal/55589130/windmillingTipMounted_SinnigeEtAl_repository.pdf#page=6). Thrust and power change sign at different advance ratios in this study. A force zero alone cannot identify an unloaded shaft.
- <a name="w7"></a> **W7** [F. Misztal, *The Problem of the Propeller in Yaw with Special Reference to Airplane Stability*, NACA TM 696 (1933)](https://ntrs.nasa.gov/citations/19930094720). Wake deviation depends on shaft inclination relative to flow. The bounded drift approximation here remains a model choice.
- <a name="w8"></a> **W8** [D. B. Owens, E. M. Bryant and J. B. Barlow, *Free-to-Roll Investigation of the Pre-Production F/A-18E Powered Approach Wing Drop* (2005)](https://ntrs.nasa.gov/citations/20050177128). The authors combined static and free-roll tests to diagnose asymmetric separation. Use that comparison method without transferring onset angles to the Mustang.
- <a name="w9"></a> **W9** [J. F. Marchman III, *Aerodynamics and Aircraft Performance*, 3rd ed. (2021), §§4.2–4.3](https://pressbooks.lib.vt.edu/aerodynamics/chapter/chapter-4/). The familiar stall-speed expression assumes lift equals weight. A trim limit or the first strip to separate can occur earlier.
- <a name="w10"></a> **W10** [Spektrum, *AR8020T Receiver Manual*, pp. 6–7, Failsafe](https://www.spektrumrc.com/on/demandware.static/-/Sites-horizon-master/default/dwb388cafa/Manuals/SPMAR8020T-Manual-EN.pdf#page=6). Documents low throttle with other channels held, plus configurable presets. This is a real receiver example. The simulated installation still needs an explicit policy.
- <a name="w11"></a> **W11** [L. F. Shampine and S. Thompson, *Event Location for Ordinary Differential Equations* (2000), pp. 43–54](https://www.sciencedirect.com/science/article/pii/S0898122100000456). Locating a root and restarting integration when the differential law changes. Tangencies and coincident events need additional handling.

### Rotorcraft and feedback

- <a name="r1"></a> **R1** [Åström and Murray, *Feedback Systems*, chapter 10, Fig. 10.11 and §10.5](https://www.cds.caltech.edu/~murray/books/AM05/pdf/am08-pid_19Jul11.pdf#page=16). Tracking the difference between requested and realizable input limits integral windup. The simulator still needs its own authority and release tests.
- <a name="r2"></a> **R2** [Mirtich, *Hybrid Simulation Combining Constraints and Impulses* (1995), §4.1](https://graphics.stanford.edu/courses/cs468-03-winter/Papers/hybridImpulse.pdf#page=5). Relates contact velocity change to impulse through the constrained mass matrix. The geared and free-shaft reductions here use OpenRC's coordinates.
- <a name="r3"></a> **R3** [Gavrilets, Mettler and Feron, *Dynamic Model for a Miniature Aerobatic Helicopter* (2003), pp. 11–12 and §4.6](https://users.encs.concordia.ca/~bwgordon/mit_heli_report.pdf#page=12). Explains flap symmetry, the local tail approximation, wake geometry and blockage. The report's Eq. 26 and the simulator's flap convention need an explicit sign check.
- <a name="r4"></a> **R4** [Brandt and Selig, *Propeller Performance Data at Low Reynolds Numbers* (2011), Eqs. 1 and 4–7](https://m-selig.ae.illinois.edu/pubs/BrandtSelig-2011-AIAA-2011-1255-LRN-Propellers.pdf#page=7). Defines the thrust, power and advance coefficients. The [UIUC measurements](https://m-selig.ae.illinois.edu/props/volume-1/propDB-volume-1.html) illustrate paired static and wind-tunnel sweeps for other propellers.
- <a name="r5"></a> **R5** [Brescianini and D’Andrea, *Tilt-Prioritized Quadrocopter Attitude Control* (2020), pp. 376–387](https://brescianini.info/wp-content/uploads/publications/breTCST18.pdf). Separates thrust-direction and yaw errors. Its convergence result applies to the published controller. The proposed stick mapping and inversion rule need separate tests.
- <a name="r6"></a> **R6** [Tedrake, *Underactuated Robotics* (2024), chapter 17](https://underactuated.mit.edu/contact.html). Treats contact as a transition with a guard, a velocity reset and subsequent constrained motion. The fracture thresholds and restitution values remain game parameters.
- <a name="r7"></a> **R7** [T-HOBBY, F50 2150 KV test table with the TM-HOBBY F5146](https://www.ligpower.com/product/f50-5inch-racing-drone-motor.html). Manufacturer bench data confirm the two source rows at 22,194 and 35,042 RPM. The table supplies no axial airspeed sweep.
- <a name="r8"></a> **R8** [Johnson, *Rotorcraft Aeromechanics* (2013), chapter 7 summary](https://www.cambridge.org/core/books/abs/rotorcraft-aeromechanics/performance/F4B6B977D1A6CD90B9E3CD8BFF11CA94). Separates climb, induced, profile and parasite power. [Techet, *Marine Propellers* (2004), pp. 12–13](https://web.mit.edu/13.012/www/handouts/propellers_reading.pdf#page=12) gives the uniform-flow efficiency comparison. The temporary disc approximation is an engineering estimate.

### Tires, suspensions and collisions

- <a name="g1"></a> **G1** [B. Jacobson et al., Vehicle Dynamics Compendium (Chalmers, 2019), Eqs. 2.8 and 2.56](https://research.chalmers.se/publication/513850/file/513850_Fulltext.pdf). The textbook distinguishes rolling loss from driveline losses and derives the open differential’s torque and speed relations. RC coefficients need separate measurements.
- <a name="g2"></a> **G2** [D. Stewart and J. C. Trinkle, An Implicit Time-Stepping Scheme for Rigid Body Dynamics with Coulomb Friction (2000), Eqs. 8–12](https://www.cse.lehigh.edu/~trink/Papers/STicra00.pdf). Impulse balance handles simultaneous contacts and allows static reactions inside a friction bound. Their linearized cone differs from OpenRC’s friction disk.
- <a name="g3"></a> **G3** [A. Castro, F. Permenter and X. Han, An Unconstrained Convex Formulation of Compliant Contact (2022 revision), Eq. 22](https://arxiv.org/pdf/2110.10107). Gives the contact mobility and regularized dual objective. The fixed normal loads and unregularized tangential problem here are narrower assumptions.
- <a name="g4"></a> **G4** [X. Jiao, Foundations of Numerical Methods, lecture 17, slides 26–28](https://www.ams.sunysb.edu/~jiao/teaching/ams527/lectures/17_RungeKutta.pdf). Defines the stability function and absolute stability test used for the frozen suspension calculation.
- <a name="g5"></a> **G5** [M. Tang, D. Manocha and Y. J. Kim, Hierarchical and Controlled Advancement for Continuous Collision Detection of Rigid and Articulated Models (2013), Eqs. 2 and 5](https://graphics.ewha.ac.kr/projects/details/c2a/TVCG13.pdf). Relates separation and motion bounds to conservative advancement. Collision response still needs its own law.
- <a name="g6"></a> **G6** [R. A. Sauer, Local finite element enrichment strategies for 2D contact computations and a corresponding post-processing scheme, Eqs. 7–9](https://www.sd.rub.de/downloads/publications/Sauer12_CMp.pdf). Defines normal gap at a closest projection. The truck’s three-dimensional terrain search needs independent checks for competing minima.
- <a name="g7"></a> **G7** [J. Xie et al., Parameter study on lateral moments of banked wings in ground effect (2022)](https://www.sciopen.com/article/10.1016/j.cja.2021.03.024). Rectangular-wing simulations show sensitivity to angle of attack and clearance, including changes in roll sign. The paper supplies no RC track-edge calibration.
- <a name="g8"></a> **G8** [SebArt, Avanti S Jet 2.2 m ARF manual, p. 2](https://www.sebart.it/download/AVANTI%20S%20JET%202.2m-Manual%20Intro.pdf). Lists pneumatic wheel brake actuation. The simulator estimates installed torque and its relationship to command.
- <a name="g9"></a> **G9** [Hobbywing, QuicRun WP 1080 G2 manual, Running Mode, options 1–4](https://www.hobbywing.com/en/uploads/file/20221206/8b87f6b7ce53b31e7b5fbd3a4c6c149c.pdf). Demonstrates that reverse sequencing is a controller choice. The MT8 profile identifies no such installation.
- <a name="g10"></a> **G10** [University of Colorado AVS Laboratory, Basilisk ReactionWheelStateEffector, §§1.1 and 6.1](https://lasp.github.io/basilisk/_downloads/17eeb82a3f1a8e0b8617c8b8284303ed/Basilisk-REACTIONWHEELSTATEEFFECTOR-20170816.pdf). Provides a balanced rotor and rigid carrier conservation test. Only that mechanical analogy transfers to the nitro flywheel.
- <a name="g11"></a> **G11** [Orcina, OrcaFlex theory manual, Morison’s equation for a moving body](https://www.orcina.com/webhelp/OrcaFlex/Content/html/Morison%27sequation.htm). The drag term depends on relative fluid velocity. The truck’s submerged area, drag coefficient and simplified buoyancy model require their own evidence.

### Shared physics and numerical methods

- <a name="c1"></a> **C1** [NASA, *Aerodynamic Forces*](https://www.nasa.gov/aeronautics/aeronautics-stem/bga/aerodynamic-forces/). Force decomposition relative to the flow motivates checking power at the moving surface. The reflected coefficient in BL1 is a project approximation.
- <a name="c2"></a> **C2** [G. A. Khoury, ed., *Airship Technology*, 2nd ed., chapters 3, 4 and 8, publisher’s contents](https://assets.cambridge.org/97811070/19706/toc/9781107019706_toc.pdf). Reading guide for aerodynamics, stability and aerostatics. A measured pressure–volume relation for this blimp is still required.
- <a name="c3"></a> **C3** [Wang et al., *A Large Scale Benchmark and an Inclusion-Based Algorithm for Continuous Collision Detection* (2021)](https://continuous-collision-detection.github.io/tight_inclusion/). Interval exclusion, minimum separation and error budgets. The project needs separate bounds for rotations, changing gear and waves.
- <a name="c4"></a> **C4** [Christer Ericson, *Real-Time Collision Detection*, chapters 4–6](https://realtimecollisiondetection.net/books/rtcd/toc/). Bounding volumes, primitive queries and hierarchies. Use broad bounds to reject distant shapes and geometric witnesses to accept hits.
- <a name="c5"></a> **C5** [MathWorks, *Battery Equivalent Circuit*](https://www.mathworks.com/help/simscape-battery/ref/batteryequivalentcircuit.html). State-dependent impedance and thermal initialization. The existing pack implementation and the installation’s measured data determine the numerical values.
- <a name="c6"></a> **C6** [SciPy, event handling in solve_ivp](https://docs.scipy.org/doc/scipy/reference/generated/scipy.integrate.solve_ivp.html) and [Wolfram, *Events and Discontinuities in Differential Equations*](https://reference.wolfram.com/language/tutorial/NDSolveWhenEvents.html). Multiple roots can fall inside one step. Interpolation can identify candidates before localization. The cubic fixture here exercises OpenRC directly.
- <a name="c7"></a> **C7** [M. J. Allen, *Updraft Model for Development of Autonomous Soaring Uninhabited Air Vehicles*, NASA (2006)](https://ntrs.nasa.gov/citations/20060004052). Thermal size, peak and profile should be checked together. The proposed endpoint taper follows OpenRC’s zero-slope contract.
- <a name="c8"></a> **C8** [R. P. Brent, *Algorithms for Minimization Without Derivatives*](https://maths-people.anu.edu.au/~brent/pub/pub011.html) and [SciPy’s bracket conditions](https://docs.scipy.org/doc/scipy/reference/generated/scipy.optimize.brentq.html). A continuous sign-changing interval is the prerequisite. The existing guarded Illinois refinement can remain.
- <a name="c9"></a> **C9** [NASA, *Turbojet Thrust*](https://www.nasa.gov/aeronautics/aeronautics-stem/bga/turbojet-thrust/). Gross exit thrust and incoming momentum must use consistent flow accounting. A stopped-combustion map needs independent measurements.
- <a name="c10"></a> **C10** [J.-L. Marichal and M. J. Mossinghoff, *Slices, slabs, and sections of the unit hypercube*](https://arxiv.org/abs/math/0607715). Half-space volume provides an independent inclusion–exclusion check on the tilted rectangular tank.
- <a name="c11"></a> **C11** [M. Lehmann and S. Gekle, *Analytic Solution to the Piecewise Linear Interface Construction Problem*](https://arxiv.org/abs/2006.12838). Inversion of box volume fraction and plane position. Compare analytic and bounded iterative paths for numerical stability and cost.
