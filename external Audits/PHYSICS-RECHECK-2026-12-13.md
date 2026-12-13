# OpenRC Simulator physics audit · 13 December 2026

**Start with the ION R5 climb, Vantage Jet brakes and P-51D runway start.** From an ordinary takeoff at 30% throttle, the quad delivers 407 J of thrust work in one second from 353 J at the pack. The jet moves 7.15 m in five seconds with full brakes. The Mustang refuses a headwind start that its own equations can support. [Replay these cases plus the X-Cell and mast checks](#fifth-pass-replay).

The [fifth pass](#three-perspectives) brings the audit to **77 distinct entries**. It adds four high-priority issues, three narrower defects, one modeling limitation and one solver question. D1 gains a pilot-driven reproduction and keeps its original ID. The earlier X-Cell startup yaw, ION R5 throttle-cut drift and Extra 300 EP power-off pause remain open.

[Tested code @ cf96238a](https://github.com/bultodepapas/OpenRCsimulator/tree/cf96238a9d9afb250fcde4867e59e952ec1f3464) · [Changes since 1a9c2ea3](https://github.com/bultodepapas/OpenRCsimulator/compare/1a9c2ea3ef9470c8c6e069a1cfc4713e1e917453...cf96238a9d9afb250fcde4867e59e952ec1f3464) · 118 commits, 509 changed paths. The audit covers fixed-wing aircraft, rotorcraft, the airship, ground vehicles and shared simulation code. SUR-01 counts once. [Latest comparison with main and scope](#three-perspectives).

| Disposition | IDs | Decision |
|---|---:|---|
| Fixed¹ | 1 | Close the original CT3 level approaches. Keep the steep-roll geometry question separate. |
| P1 | 21 | Reproducible issues affecting control, continuity, collisions or energy. Use the work order and keep the control cases. |
| P2 | 32 | Reproducible issues with narrower conditions, smaller effects or diagnostic consequences. |
| Model | 16 | Explicit simplifications, legacy behavior or scope decisions. Agree on the expected behavior before changing physics. |
| Validate | 6 | Missing physical measurements, ambiguous specification or an unproven failure. Keep the test open. |
| Perf | 1 | Reduce redundant lake queries and measure the result on target hardware. |
| **Total** | **77** | **53 actionable issues, 22 modeling or validation decisions, one optimization opportunity and one bounded fix.** |

[Repairs and evidence](#what-changed) · [Work order](#work-order) · [Aircraft](#fixed-wing-aircraft-and-radio-controls) · [Helicopter](#x-cell-60-helicopter) · [Quad](#ion-r5-quad) · [Airship](#airship) · [Trucks](#bisonte-mt8-and-monster-car-2) · [Airfield](#shared-airfield-wheels-and-water) · [Weather and propulsion](#weather-propulsion-and-fuel) · [Verification](#verification)

## Three perspectives

**Fifth pass · 9 new entries, including 4 P1 issues.** The strongest new evidence concerns D1, already counted. An ordinary throttle input reaches the energy imbalance. Reproduce it first, then check the jet brakes and headwind start. Correct the isolated X-Cell rotor before touching the controller. Add the mast case to collision tests because it changes which part hits first.

| Review | What failed | Missing check | What to simplify or keep |
|---|---|---|---|
| Theoretical physics | [H7 and H8](#x-cell-60-helicopter) give inconsistent force or wake directions. [FW9](#fixed-wing-aircraft-and-radio-controls) adds lateral drift with no transverse inflow. | Rotate the isolated rotor, reverse tail inflow and align airflow with the propeller shaft. | Resolve the lateral sign convention once. Compute crossflow once per wake source and use it consistently across the pieces. Keep the cyclic and power-off controls. |
| Mathematics | [CT6 and CT7](#collision-and-event-checks) lose real intersections. EV1 can select the third root. | Compare against known geometry and known roots. Refine the interval without changing the physical path. | Use padding to screen candidates. Spend extra work only on uncertain intervals. Smaller tolerances alone cannot recover an unbracketed event. |
| Practical RC behavior | [WH4 and GP4](#runway-checks) affect rollout and runway availability. FW10 measures an existing gap in low-speed control authority. | Compare brake levels tick by tick, solve idle with wind and measure control increments with power on and off. | Keep the moving-wheel friction limit and valid launch refusals. Share one start calculation between preview and launch. Measure physical response before tuning airframes. |

**What changed since the previous report.** I compared [the tested code with main at 79b4c082](https://github.com/bultodepapas/OpenRCsimulator/compare/cf96238a9d9afb250fcde4867e59e952ec1f3464...79b4c0820b36fe3e265a958ff529f91ee9814262). The 18 intervening commits leave `app/physics`, `app/sim`, the audited vehicle and field data, the collision world and the relevant native wheel, wake and helicopter headers unchanged. The ambient scenery and UI work was outside the replay. CT3 remains closed for the original level approaches. No additional closure is supported by this comparison.

[Run the five cases](#fifth-pass-replay) · [Power balance](#climb-power) · [Rotor and propeller checks](#rotor-and-propeller-checks) · [Collision and event checks](#collision-and-event-checks) · [Runway checks](#runway-checks)

## Fourth pass

**Three fourth-pass issues deserve immediate regression tests.** All three reproduced twice with the same standalone script. They expose faults that survive the usual checks of a saved state, a single landing speed or an impact against one obstacle.

| ID | Change only this input | Observed result | A passing correction must show |
|---|---|---|---|
| FL3 · Vantage Jet | Restore 25% fuel into a session previously trimmed at 100%, then reset | Pitch rate at 0.5 s is +8.398°/s versus +0.0029°/s for a direct start. Reversing the fills gives −6.245°/s versus +0.0024°/s. | Identical launch equilibrium for identical selected fuel, regardless of the previous session. |
| D3 · ION R5 | Start a level, unpowered 14.99 m/s descent with 62.49858 or 62.50058 mm foot clearance | The first bounces at tick 1. The second crashes at tick 2. A larger 0.2 mm separation around the same boundary reproduces the split. | Resolve impact at the first touch. The decision should agree for equal physical impacts on either side of a tick. |
| TRK-07 · MONSTER CAR 2 | Rev for 14 ticks with the clutch open during a bumper strike | The same motion produces 4.68% versus 2.43% body damage. Only one run records a scuff. | Identical solid-contact damage and drive reduction for identical body and wall-load histories. |

**Other fourth-pass IDs** — Fixed wing FW6–8, helicopter H6, quad D4–5, airship BL4–5 and trucks TRK-08–10. Each is integrated into its vehicle table. [Reproduce the three priority cases](#reproduce-the-three-priority-cases) · [Controls and timing](#fourth-pass-controls)

## What changed

**¹ CT3 passes the original low, level lake cases.** The [first change](https://github.com/bultodepapas/OpenRCsimulator/commit/a294933d9fe4a9de5df1d029e6a21c83f270662f) and two [follow-up](https://github.com/bultodepapas/OpenRCsimulator/commit/72660d5af0e0fcba49fd147f6475006482633bd2) [revisions](https://github.com/bultodepapas/OpenRCsimulator/commit/500dd05780cc1acfc9935b1e8316bd8cdbce8c6d) replaced the overly broad decision with oriented shape sweeps. At north 110 m, east 125 m, start level with downward velocity 1 m/s and no control input. The lake mean is 0.45 m down in north-east-down coordinates. Run the same 40-tick interval at 240 Hz.

| Vehicle and initial height above mean | Earlier result | Current result |
|---|---|---|
| ION R5 at 0.23 m | Water crash at tick 12, origin about 179 mm above mean | Water crash at tick 39, origin 37 mm above mean. The surface moves and the aircraft extends below its origin. |
| X-Cell at 0.69 m | Stopped after 15 accepted ticks | All 40 ticks accepted with no water refusal. |

The [quad](../app/physics/multirotor/controlled_plant.gd#L1087-L1126) checks a box and four thick discs. A witnessed hit crashes it. An unresolved search refuses the step. The [helicopter](../app/sim/helicopter_flight_session.gd#L469-L489) refuses to publish a hit or unresolved interval. Its interval sweep holds the final flap angles. Keep [shoreline and grazing checks](../app/tests/test_lake_surface.gd#L32-L84), [low passes](../app/tests/test_lake_session.gd#L372-L397) and [banked rotor coverage](../app/tests/test_helicopter_lake_context.gd#L211-L229).

**Residual question.** At the same location, start the quad at 162° roll with zero velocity, zero input and identical current and previous poses. Sweep one tick. At 0.360 m down everything clears. At 0.382 m the box extends 6.41 mm into the wave and triggers a crash while all nine hull and foot points and all four propeller discs clear. At 0.415 m three points and two discs also hit. This proves a difference between collision shapes. Establish physical overlap against the frame geometry before calling it a false crash. Test changing rotor flapping and exhaustion of the [shared 4,096-cell search](../app/physics/lake_shape_sweep.gd#L8-L9) separately.

| Related work worth keeping | Evidence on this build | Remaining boundary |
|---|---|---|
| [Airship wave clock](https://github.com/bultodepapas/OpenRCsimulator/commit/a294933d9fe4a9de5df1d029e6a21c83f270662f) | [Flight-log test](../app/tests/test_airship_flight_log.gd#L207-L229) replayed water impacts exactly from offsets 0, 60, 120 and 960 ticks. All 58 checks passed. | BL3 concerns events between accepted poses. Replay identity cannot establish continuous coverage. |
| [Helicopter radio interlock](https://github.com/bultodepapas/OpenRCsimulator/commit/6325e317bdac36c8693bc0ae5f17a1f589a123fa) and stopped-rotor heading correction | [Session test](../app/tests/test_heli_session.gd#L109-L118) passed 45 checks. The [prior correction](COMPLETED-AUDIT-WORK.md#implemented-corrections) tracks heading for a tick starting at zero shaft speed. | FC3 occurs after rotation begins. H4 already has useful refusal reporting and rollback coverage. |
| [Trim-worker shutdown](https://github.com/bultodepapas/OpenRCsimulator/commit/a1ba433ec13e187d153a8e4c2938609bad1d2807) | [Async launch](../app/tests/test_launch_trim_async.gd) passed 24 checks and [menu preparation](../app/tests/test_menu_trim_prepare.gd) passed 51. | EL1 fails inside the numerical search. Joining the worker leaves the search unchanged. |
| [Controller recovery](https://github.com/bultodepapas/OpenRCsimulator/commit/a86770e8518a24fd0880449db5715a8cdaac120b) | [Edge continuity](../app/tests/test_controller_edge_continuity.gd) passed 49 checks and [verifier loss](../app/tests/test_controller_verifier_loss.gd) passed 18. | RC1 is the simulated training failure. Its auxiliary commands still change. |
| [Native terrain trigonometry](https://github.com/bultodepapas/OpenRCsimulator/commit/8b2868d444acb918cb9e235530281df710e5469c) | The [native relief selector](../research/rc-monster-truck/native/src/airfield_geometry.hpp#L91) still reads the surface setting. | SUR-01 requires independent rolling resistance and relief. |

The older [pending ledger](CONSOLIDATED-AUDITS.md#helicopters) has a separate ID system. Attach FC3 to A15 H01, H4 to H02/A20 and H5 to [WNEW-03/04](CONSOLIDATED-AUDITS.md#wind-weather-and-rotor-continuity). Its completed A15 H03 and H05 concern lake context and rotor terrain coverage. H3 and H5 here concern skid friction and airflow.

## Work order

[Run the five-case replay](#fifth-pass-replay) before tuning. The rows below group all 21 P1 entries by repair area. The D1 power check can run in parallel with control and ground work.

Each row below can start as a failing test. Keep its control case alongside the fix. Record the first differing tick, command, actual actuator state, rejected stage or event, and backend.

| Order | IDs | Acceptance test |
|---|---|---|
| 1 · Control response | FC3, FC1, VD1, H7, WH4 | Recover rotor symmetry and loaded brake response. Remove the yaw discontinuities without weakening airborne heading hold or disarm. Make all documented nitro brake keys agree while accelerating. |
| 2 · Keep sessions running | FW1, WN1, EL1, H4, FL3, GP4 | Accept the supported P-51D start. Match trim after a fuel restore. Finish the stopped-propeller roll, reach water before a weather fault, recover both valid Porter trims and handle the low-speed rotor gap explicitly. Retain rollback outside the supported domain. |
| 3 · Contact order and coverage | H1, H2, GP2, CT1, CT2, D3, CT6 | Identify the first real contact even inside the padding. Resolve first-touch speed before damping. Use the correct closing direction and bounded energy. Resolve lock versus touchdown consistently. Catch intersecting mast passes while preserving clear passes. |
| 4 · Energy consistency | TRK-01, D1, TRK-07 | Separate free revving from crash damage. Bound the passive landing against refined steps. Close the steady climb power balance before changing gains or vehicle feel. |

### Repeat the critical cases

- **FC3** — Start the X-Cell on the ground, arm and release drive hold. With the default throttle, command full right yaw starting at zero-based sample 240 for 501 or 502 samples. Center it until tick 2,880. Heading changes relative to start are −0.10° and −135.79°. Also run 0 and ±503 samples.
- **FC1** — Use the ION R5 pad start and absolute throttle. Arm, hold 40% for 240 ticks, then 24% for 96 ticks. Apply full yaw for 24 ticks at 24%, then center yaw and hold 5% or 5.0001% for 480 ticks. Compare drift in the last 240 ticks. Reverse yaw and repeat with no pulse.
- **VD1** — From rest on a flat road, hold W for 300 ticks, then compare W+S and W+Space over 120 ticks. The audit emulates the scene’s nitro conversion after sampling the keyboard.
- **FW1** — Use the Extra 300 EP finite pack and airborne reset. Zero the inputs except pitch +0.08. At zero shaft speed on tick 1,453, set roll to +1, −1 or 0 for 60 ticks. Left and neutral reach 1,513. Retain the [existing refusal case](../app/tests/test_electric_session.gd#L57-L68) while defining the new stop law.
- **WN1** — Use spatial light breeze and a .61 Stik at 199.9 m with full throttle. Raising the test ceiling from 200 to 400 m admits all 180 steps. Separately put MoonRunner at N110 E125, down −0.30 m and descending 4 m/s. Extending weather below datum from 0.25 to 1 m restores water contact at tick 37. The Stik reaches water at 37 either way. These diagnostic extensions isolate the boundary.
- **EL1** — Use 1,500 m, 35 °C, 50% relative humidity and 50% launch throttle. Retry from 14 m/s. The Porter solves at 15.81127 m/s with the pack and 14.14330 m/s with ideal power, inside 13–32.5 m/s. A jump straight to 15 m/s skips the ideal root.
- **CT1 / CT2** — Use a 70 mm radius, 12 m mast at N−8 E0. Fly the 6S Stik level at 4 m, northbound at 24 m/s with the propeller plane 300 mm short. Offsets 0 and 304.8 mm hit. The 137.16, 457.2 and 609.6 mm passes miss despite overlap. Keep 914.4 mm clear. For nitro, start 65 m back and 67.5 mm left on the uniform road at full throttle.
- **GP2 / TRK-01** — For gear, start level at 20 m/s forward and 1 m/s down with the lowest tire 1 mm clear. For the MT8, raise the settled chassis 0.30 m on a flat road with friction 0.82 and rolling multiplier 1. Compare 1× and 2× damping at 240, 480 and 960 Hz. Preserve physical time to lock and the same initial energy across refinements.

## Vehicle guide

| Home entry | First maneuver to check | Related work |
|---|---|---|
| Ugly Stick .61 | Rudder doublet at 11°, then climb into the weather limit | FW5, FW10, WN1. The base engine prescribes RPM with lag. |
| Ugly Stick 6S | Pass a light mast, skim the lake and apply power near the ground | CT1, CT6–7, FW10, WN2, EL2. Check low-speed tail authority. |
| Great Planes Extra 300S .60 | Powered flare and airborne restart | FW3, FW6–9, FL3, SS1 |
| Extra 300 EP | Roll after the propeller stops | FW1, FW10, EL2, CT6–7 |
| Guaro3d Twin Porter RC | Hot-and-high start with each supply | EL1, EL2. A single effective source cannot provide motor-out asymmetry. |
| P-51D Mustang | Pull through stall, then land just before gear lock | AR1, GP2, GP4, FW2–3, FW8–9, FL3, WH1, WH4 |
| F4U Corsair | Compare powered and idle flare, then fold at rest | FW2–3, GP1, GP4, SS2, FW8–9, FL3, WH1 |
| Vantage Jet (Avanti S) | Brake hold, flap transition, receiver loss and downlock | AR2, RC1, GP2, FL1, FL3, FW8, WH1, WH4 |
| Turbo Lumber Evolution | Timed takeoff and broadside force | AR3, EL2. Check the current flaps-up installation. |
| MoonRunner X99 | Diagonal elevons, windy throw and lake entry | FW4, GP3, EL1–2, WN1 |
| X-Cell .60 Trainer | Spool-up, sideward flight, contact and matched landings | FC3, H1–8, CT3. Keep experimental HX-700 qualification separate. |
| ION R5 (FPV5 x1) | Throttle chop, steep recovery and powered climb | FC1–2, D1–5, EL4, CT3 |
| RC blimp, 5 m | Reverse drift, close approach and depleted restart | BL1–5, CT4, EL3 |
| Bisonte MT8 | Passive drop, crawl to rest and tabletop departure | TRK-01–04, TRK-06, TRK-08–10, VD2–3 |
| MONSTER CAR 2 | Overlapping brake keys and mast impact | VD1–3, TRK-05, TRK-07–08, CT2 |

The tables below give each ID one disposition. Follow the links in the first column to the implementation, data or regression test. “Model” includes intentional limits that are visible to the pilot. “Validate” calls for a specific comparison before changing behavior.

## Fixed-wing aircraft and radio controls

| ID and source | Status | Current behavior | Next check or correction |
|---|---|---|---|
| [FW1](../app/sim/flight_session.gd#L6100-L6115) · [native](../research/native-kernel/src/nk_electric_coupling.hpp#L61-L79) · [test](../app/tests/test_electric_session.gd#L57-L68) | P1 | **Extra 300 EP · stopped propeller.** Full right roll in a power-off glide rejects tick 1,472. The shaft solver refuses reverse motion and rolls back to 1,471. A test explicitly expects refusal. | Model signed spin or a bounded physical brake. Keep rollback for invalid input. Require uninterrupted rolls in both directions and consistent shaft and body momentum. |
| [FW2](../app/physics/propulsion.gd#L585-L619) · [flow](../app/physics/wind_aircraft_flow.gd#L329-L345) · [test](../app/tests/test_spatial_propulsion_flow.gd#L127-L149) | Model | **P-51D and F4U · propeller inflow.** Changing from uniform air to an equivalent spatial field adds rotational velocity at the hub. The legacy rule has a regression test. | Compute one hub velocity for all consumers. Compare both providers at zero and nonzero rates and version any replay change. |
| [FW3](../app/physics/aero.gd#L646-L659) · [dynamics](../app/physics/dynamics.gd#L108-L134) · [slipstream](../app/physics/slipstream.gd#L114-L118) | P2 | **Mustang, Corsair and glow Extra · powered flare.** The baseline tail sees ground-adjusted wing downwash. The propeller-wash increment uses the unscaled source. Prescribed-wake comparisons expose the difference. | Share each stage’s effective downwash without advancing the lag twice. Compare powered and idle passes at 0.2 and 2 spans. |
| [FW4](../app/sim/flight_session.gd#L6942-L6946) · [control surfaces](../app/physics/control_surfaces.gd#L38-L53) · [data](../app/data/aircraft/moonrunner_x99.json#L692-L717) | Validate | **MoonRunner X99 · elevon travel.** Rate limits apply before mixing. A diagonal command reaches 26.76° in 12 ticks. A 75 ms rating per panel would require 18 ticks. | Confirm what the servo rating measures. If per panel, rate-limit mixed targets and test reversals and diagonal stops. |
| [FW5](../app/tests/test_yaw_damping.gd#L147-L165) · [suite](../app/test.sh#L576-L581) | Validate | **Ugly Stick .61 · yaw damping.** At 11° the simplified comparison misses by 7.573% against a 7% limit. The independent derivative of the implemented law converges. The suite exception still applies. | Keep the strict failure visible. Compare matched yaw-decay data and the complete law before changing coefficients or limits. |
| [FW6](../app/physics/trim.gd#L54-L97) · [reset](../app/sim/flight_session.gd#L4949-L4968) · [shaft](../app/physics/glow/flight.gd#L628-L656) | P2 | **Glow Extra · power-off trim.** Calling `trim_at(15.0, "glide")` gives a six-axis residual near 10⁻¹⁴ with the shaft stopped. The first live evaluation accelerates the shaft at 1,313 RPM/s and roll at −17.78°/s². Bank reaches −1.24° in one second. Both stock Stiks stay level in the control. | Windmilling can be physical. Include shaft equilibrium and breakaway in this scripted trim, or label the launch as a transient. Gate the first live derivatives as well as the solver residual. |
| [FW7](../app/physics/slipstream.gd#L59-L64) · [cutoff](../app/physics/propulsion.gd#L23) · [glow](../app/physics/glow/flight.gd#L672-L676) · [native](../research/native-kernel/src/nk_wake.hpp#L486) | P2 | **Glow Extra · wake at 1 RPM.** With the 15 m/s glide state held fixed, the jump in roll acceleration across 1 RPM remains −13.748°/s² as the offset shrinks from 0.01 to 10⁻⁸ RPM. Disabling only the wake reduces the jump to under 2 × 10⁻¹¹°/s². The first tick crosses this threshold. | Check the unlagged wake with the same through-flow loads above and below the cutoff. Blend continuously if zero stopped wake is required. Measure sustained response separately before adjusting handling. |
| [FW8](../app/sim/trace.gd#L25) · [glow](../app/physics/glow/flight.gd#L653-L656) · [liquid fuel](../app/sim/liquid_fuel_flight.gd#L88-L90) | P2 | **Pitch moment in flight logs.** At 25% fuel and trim, the glow Extra reports −0.29244 N·m about the datum. Subtracting the moment of the force about the center of gravity gives zero. The Mustang, Corsair and Vantage Jet already report moments about the live center of gravity under the same column names. | Name the reference point in trace metadata. Verify the conversion with partial fuel and nonzero body rates. Flight derivatives were consistent in the tested cases. |
| [FW9](../app/physics/slipstream.gd#L143-L153) · [immersion](../app/physics/slipstream.gd#L329-L343) · [native](../research/native-kernel/src/nk_wake.hpp#L230-L244) | P2 | **Tilted propeller shafts · double lateral drift.** With flow parallel to the shaft, the wake center follows the shaft and then receives a second lateral shift from body-frame velocity. At 22 m/s this adds 63.49 mm left at the Corsair fin and 27.27 mm at the Mustang fin. | Advance the wake once in a common frame. Isolate transverse flow relative to the shaft. Keep the straight-shaft result, reflect the inclination and check zero extra drift for axial flow. See [isolation tests](#rotor-and-propeller-checks). |
| [FW10](../app/physics/dynamics.gd#L108-L134) · [wake](../app/physics/slipstream.gd#L59-L72) | Model | **Powered tail authority · both Stiks and Extra 300 EP.** At zero airspeed with full steady RPM, the three produce 41.25, 36.83 and 13.24 N of thrust respectively. Separate 30% elevator and rudder deflections each add zero pitch or yaw moment. The installed models omit tail wash. | Measure the moment increment for each control at idle and several RPM values on a restrained airframe. If warranted, parameterize the existing wake path. Retain a clean power-off baseline. |
| [AR1](../app/physics/aero.gd#L324-L340) · [aero](../app/physics/aero.gd#L495-L528) · [L697](../app/physics/aero.gd#L697-L706) | Validate | **P-51D · roll near stall.** At 200 ms after crossing 14.5° incidence, roll rates for right, neutral and left inputs are about +28, +171 and +133°/s. All three roll right. The relative response reverses. | Repeat pulls and recoveries from identical states. Log achieved aileron angles, strip separation and roll acceleration. Compare against flight data. |
| [AR2](../app/physics/aero.gd#L529-L549) · [session](../app/sim/flight_session.gd#L6897-L6904) · [test](../app/tests/test_flap_mix_ownership.gd#L44-L63) | Validate | **Vantage Jet (Avanti S) · flaps.** At 50° flap, adding the prescribed elevator mix shifts the sampled lift peak from 24.5° to 16.3° incidence. This sweep does not establish trimmed stall speed. | Measure trim, actual surface travel and first local lift loss in clean, takeoff and landing configurations. |
| [AR3](../app/physics/aero.gd#L681-L694) · [aero](../app/physics/aero.gd#L571-L589) · [test](../app/tests/test_body_side_force.gd#L1-L5) | Model | **Both stock Stiks, Mustang, Vantage Jet and Turbo Lumber · side force.** In a pure broadside flow at zero rates, these installations omit the optional body term and rely on vertical surfaces. | Measure side area, force center and yaw decay in both directions before fitting fuselage coefficients. |
| [RC1](../app/failures/runtime.gd#L152-L160) · [session](../app/sim/flight_session.gd#L6897-L6911) · [L6979](../app/sim/flight_session.gd#L6979-L6987) · [L5791](../app/sim/flight_session.gd#L5791-L5795) | P2 | **Vantage Jet · simulated receiver loss.** Failure overrides four channels. With seed 9 and radio loss only, new flap and gear commands get through. Brake demand is also live. The airborne trial cannot measure braking force. | Specify hold or failsafe targets for every channel. Record raw inputs separately. Test deployment, touchdown and recovery. |
| [GP1](../app/physics/aircraft_contact_contract.gd#L167-L173) · [prop break](../app/render/crash/prop_break.gd#L1-L4) · [session](../app/sim/flight_session.gd#L3516-L3525) | Model | **Mustang, Corsair and MoonRunner · propeller strike.** Three post-strike traces matched an intact timed engine cut for 50 steps. Broken blades are visual and the shaft keeps its original properties. | Disclose intact coast-down. If modeling damage, compare residual thrust, imbalance, inertia and subsequent contacts. |
| [GP2](../app/sim/flight_session.gd#L6979-L6985) · [step](../app/sim/simulation.gd#L34-L37) · [retractable gear](../app/physics/retractable_gear.gd#L44-L63) | P1 | **Mustang and Vantage Jet · downlock.** With 1 mm of clearance and 4.167 ms left to lock, both continue at 240 Hz and crash at 480 and 960 Hz. The actuator publishes its end pose for the whole step. | Order first touch and lock within the tick. Test earlier, later and simultaneous arrival across step sizes. |
| [GP3](../app/sim/flight_session.gd#L5014-L5032) · [test](../app/tests/test_hand_launch.gd#L109-L126) | P2 | **MoonRunner · hand launch.** The uniform-wind launch solve uses ground velocity for initial shaft speed. At 15 m/s wind the finite pack starts about 57 RPM low. Speed differs by just 0.005 m/s after 0.1 s. | Keep the intended 6.5 m/s ground-relative throw. Initialize torque from hub airspeed and test both supplies with reversed wind. |
| [GP4](../app/sim/flight_session.gd#L5073-L5085) · [preview](../app/sim/flight_session.gd#L3234-L3239) · [pose](../app/physics/ground_start.gd#L184-L205) · [shaft](../app/physics/propulsion.gd#L488-L535) | P1 | **P-51D · false runway refusal.** An eastbound start in 12 m/s wind from 090° fails the idle support solve. The initial RPM uses zero inflow. Solving pose and shaft speed together finds a supported equilibrium at 1,658.787 RPM. This is separate from the hand launch in GP3. | Use one bounded pose and shaft solve for preview and actual start. Require both residuals to converge and verify the first idle tick. Keep rollback on infeasible starts. [Controls](#runway-checks) |
| [SS1](../app/main.gd#L2409-L2418) · [session](../app/sim/flight_session.gd#L422-L459) · [test](../app/tests/test_glow_lifecycle.gd#L91-L94) | Model | **Glow Extra and experimental Stiks · starter.** The session always supplies an external starter. On the Extra at 48.6 m, a restart request raises RPM from about 1,697 to 2,200. | Declare installed starter hardware. Separate ground cranking, onboard starts and windmill relight. Test both sides of minimum RPM. |
| [SS2](../app/main.gd#L592-L595) · [main](../app/main.gd#L2244-L2275) · [session](../app/sim/flight_session.gd#L5353-L5362) | Model | **F4U · wing fold.** Folding is a presentation feature with a throttle hold. Comparing that hold with matched idle gives identical dynamics at 0, 5 and 10 m/s. The comparison isolates the hold only. | Label the boundary. Test the actual fold command through relock before deciding whether folded geometry needs separate loads or collision shapes. |

## X-Cell .60 helicopter

| ID and source | Status | Current behavior | Next check or correction |
|---|---|---|---|
| [FC3](../app/sim/helicopter_flight_session.gd#L316-L329) · [electronics](../app/physics/rotorcraft/electronics.gd#L212-L217) · [skids](../app/sim/helicopter_flight_session.gd#L726-L730) | P1 | **Heading during spool-up.** One extra right-yaw sample leads to a 135.69° change left at 12 s. Skid contact freezes the integral while the heading target continues to accumulate and wrap. | Bound heading error while tail authority is low. Blend into free heading hold. Repeat the adjacent pulses, their mirrors and an airborne control. |
| [H1](../app/physics/rotorcraft_data.gd#L91) · [contact](../app/physics/rotorcraft/impact_detector.gd#L677-L685) · [L918](../app/physics/rotorcraft/impact_detector.gd#L918-L927) | P1 | **Blade strike direction.** Using the upward disc normal in place of the signed shaft axis reverses lateral tip motion at the forward tip in the 167 rad/s case. | Separate the axes. Check closing and separating normals at four azimuths on each rotor, preserving the tail’s distinct convention. |
| [H2](../app/physics/rotorcraft/flight_dynamics.gd#L93-L115) · [contact](../app/physics/rotorcraft/impact_detector.gd#L687-L705) · [test](../app/tests/test_heli_impact_detector.gd#L97) | P1 | **Impact severity.** A stationary-body example reports 3,254 J against 1,113 J available. A coupled reference calculation gives 1,052 J of normal impact energy. The detector asks for a discarded shaft list and gets zero shaft mobility. Speed still decides whether a strike occurred. | Use the prepared reflected inertia and coupling. Bound reported energy against available kinetic energy for both rotors. |
| [H3](../app/sim/helicopter_flight_session.gd#L716-L730) · [skid contact](../app/physics/rotorcraft/skid_contact.gd#L74-L80) · [native](../research/native-kernel/src/nk_helicopter_stage.hpp#L199-L203) | P2 | **Skid friction after an air start.** At 2 mm compression, 80 N support and 0.02 m/s slip, ground-start skids give −15.20 N and air-start skids −5.33 N. Only ground starts carry eight friction states. | Use one contact state layout, version checkpoints and compare matched touchdowns through slip, stick and release. |
| [H4](../app/physics/rotorcraft/main_rotor.gd#L125-L150) · [rotor](../app/physics/rotorcraft/main_rotor.gd#L216-L224) · [test](../app/tests/test_heli_rotor_refusal.gd#L122) | P1 | **Low rotor speed in wind.** At 20 m/s hub flow, 16.701 and 18.2 rad/s fall outside the regular rotor law while the blend still requests it. The gust test expects refusal after 740 accepted ticks. | Keep the diagnostic and rollback. Cover the gap with a bounded valid law or screen unsupported starts. Sweep speed up and down across both blend edges. |
| [H5](../app/physics/rotorcraft/main_rotor.gd#L181-L187) · [tail rotor](../app/physics/rotorcraft/tail_rotor.gd#L68-L77) · [native](../research/native-kernel/src/nk_helicopter_main_rotor.hpp#L169-L174) · [L115](../research/native-kernel/src/nk_helicopter_tail_rotor.hpp#L115-L121) | Model | **Sideflow and tail wake.** The main flap term switches sign across pure sideflow. At 5 m/s induced speed, increasing descent from 4.99999999 to 5 m/s removes 7.5 m/s of wake and moves tail thrust from 3.603 to 3.703 N. | Use continuous flow direction and wake overlap. Sweep azimuth and the equality boundary on both implementations. |
| [H6](../app/sim/helicopter_flight_session.gd#L1040-L1058) · [input](../app/sim/helicopter_flight_session.gd#L798-L831) · [test](../app/tests/test_heli_mode_confirmation.gd#L239-L265) | P2 | **X-Cell · stale collective at arming.** Synthetic TX16S input moves from 0.99° to 1.01° across the 1° limit. Arming before the next physics sample succeeds. Sampling first rejects the identical live input. Full roll reproduces it. Drive hold stays engaged, so no uncommanded rotor start was observed. | Evaluate the arming request against a single current, conditioned radio sample. Avoid integrating rate input twice. Permute the arm and sample events with centered and threshold controls. |
| [H7](../app/physics/rotorcraft/main_rotor.gd#L159-L190) · [native](../research/native-kernel/src/nk_helicopter_main_rotor.hpp#L147-L175) · [sign test](../app/tests/test_heli_main_rotor.gd#L100-L105) | P1 | **Main rotor · sideward flapback.** At 18 m/s with zero climb and neutral cyclic, the settled rotor opposes forward travel by 0.943 N but assists sideward travel by 0.943 N. Isolated C++ and GDScript agree. H5’s axial term vanishes here. | Reconcile the lateral forcing, disc normal and hub moment in the same axes. Test rotational symmetry of the isolated rotor before retuning the controller. Preserve commanded right cyclic and roll damping. |
| [H8](../app/physics/rotorcraft/tail_rotor.gd#L124-L143) · [fin](../app/physics/rotorcraft/aerodynamic_stage.gd#L121-L127) · [native](../research/native-kernel/src/nk_helicopter_tail_rotor.hpp#L170-L180) · [test](../app/tests/test_heli_tail_rotor.gd#L69-L84) | P2 | **Tail rotor · wake reverses on the powered branch.** With neutral controls and lateral velocity −6 m/s, reported thrust is +1.745 N and induced speed is −1.054 m/s. The fin receives −0.211 m/s. The main wake is absent. | Bound the linear approximation or solve for thrust and inflow together. Recompute torque and fin wash from the same state. Require consistent signs through zero on this branch and test reverse inputs separately. |

## ION R5 quad

| ID and source | Status | Current behavior | Next check or correction |
|---|---|---|---|
| [FC1](../app/physics/multirotor/flight_controller.gd#L365-L396) · [test](../app/tests/test_mr_controlled_plant.gd#L223-L255) | P1 | **Yaw after throttle cut.** At 5% throttle, stored yaw torque remains applied while its correction freezes. Between one and two seconds after release the quad turns another 28.09°. At 5.0001% the change is −0.042°. | Allow the bias to unwind when armed and authority drops. Preserve disarm handling. Gate both yaw signs and no-pulse controls. |
| [FC2](../app/physics/multirotor/flight_controller.gd#L450-L453) | Model | **Angle-mode limit.** The configured 55° scales roll and pitch separately. Full diagonals command 70.79° total tilt before transient overshoot. | Choose a total tilt cone or display the per-axis interpretation. Test all four diagonals and log requested and achieved tilt separately. |
| [D1](../app/physics/multirotor/controlled_plant.gd#L441-L467) · [plant](../app/physics/multirotor/controlled_plant.gd#L383-L388) | P1 | **Climb power.** [From the pad at 30% throttle](#climb-power), the third second yields 407 J of thrust work from 353 J at the pack. At 30 m/s steady climb in a component test, thrust times speed is 491 W versus 277 W at the shafts and 381 W at the pack. Healthy propeller coefficients omit inflow dependence. | Fit thrust and torque together over axial inflow and density. Gate steady useful power against shaft power before tuning control gains. |
| [D2](../app/physics/multirotor/flight_controller.gd#L450-L475) · [test](../app/tests/test_mr_controlled_plant.gd#L193-L207) | P2 | **Steep recovery.** At 90° bank, crossing the 0.2 horizontal nose projection changes the heading estimate by 90°. The rate command jumps even for a tiny pitch step. | Use continuous thrust-direction recovery and define the inverted case. Cross both ways at multiple bank angles and compare requested rates. |
| [D3](../app/physics/multirotor/controlled_plant.gd#L1377-L1417) · [substeps](../app/physics/multirotor/controlled_plant.gd#L706) · [bounce](../app/physics/multirotor/controlled_plant.gd#L1534-L1547) | P1 | **Graded touchdown · crash or bounce.** A 2 μm change in initial foot clearance changes which tick sees first contact. At 14.99 m/s the first trial rebounds to 483.7 mm and the second ends in a hard-impact crash. At 12 m/s the two rebound speeds are 2.381 and 0.946 m/s. | Estimate incident speed at the first crossing before spring deceleration. Grade the contact once, apply one response and integrate the remainder. Sweep arrival time across a full tick and require continuous rebound and consistent crash classification. |
| [D4](../app/physics/multirotor/controlled_plant.gd#L1369-L1390) · [damage](../app/physics/multirotor/controlled_plant.gd#L1404-L1407) · [chip](../app/physics/multirotor/controlled_plant.gd#L1611-L1618) | P2 | **Simultaneous feet · arbitrary rotor damage.** With spinning rotors, a level 8 or 12 m/s pad impact reduces rotor 0 to 85% health. Reversing only the contact-point array moves the penalty to rotor 3 with unchanged impact speed and rebound. Neither order damages a rotor at 4 m/s. | Resolve tied contacts from the whole contact patch. A propeller should be penalized at most once per impact. Permute the points and compare event location, health and subsequent thrust. |
| [D5](../app/physics/multirotor/controlled_plant.gd#L1226-L1229) · [energy](../app/physics/multirotor/controlled_plant.gd#L1497-L1503) · [response](../app/physics/multirotor/controlled_plant.gd#L1534-L1547) | P2 | **Off-center frame strike · energy gain.** In a staged endpoint transition at 0.2 m/s a 4 mm block at lateral offset −66 mm removes 6.245 mJ from the body but adds 12.108 mJ to the body and rotors combined. Set shaft rates to 1,100 + 500 × spin sign rad/s. Equal rates lose 6.245 mJ. Mirroring the block reverses the vulnerable sign. | Account for the shaft response to body yaw. Compare the [coupled impulse path](../app/physics/multirotor/controlled_plant.gd#L540-L552) and require nonpositive total work in both mirrors. This check isolates the impact without a powered step. |
| [EL4](../app/physics/multirotor/controlled_plant.gd#L478-L487) · [plant](../app/physics/multirotor/controlled_plant.gd#L784-L790) · [electric battery step](../app/physics/electric_battery_step.gd#L80-L96) | P2 | **Final battery tick.** A staged near-empty pack supplies 10.567 J against 9.013 J available. The subsequent cutoff latch works. | Limit the powered fraction of the last tick and verify the electrical energy ledger and passive coast at several residual charges. |

## Airship

| ID and source | Status | Current behavior | Next check or correction |
|---|---|---|---|
| [BL1](../app/physics/airship/airship_dynamics.gd#L158-L174) · [test](../app/tests/test_airship_dynamics.gd#L284-L299) | P2 | **Passive fins in reverse.** Neutral fins contribute +0.711 W while total aerodynamics dissipate 4.605 W. Whole-body coast-down masks this local sign error. | Resolve each fin against local flow. Require nonpositive passive work over a complete incidence sweep. |
| [BL2](../app/sim/airship/session.gd#L148-L175) · [forces](../app/physics/airship/airship_dynamics.gd#L81-L97) | Model | **Altitude response.** The session takes one release density and one wind vector. Buoyancy stays tied to the original density. The altitude comparison is a sensitivity test. | Document the short-flight assumption or update buoyancy, drag and added mass together while conserving gas and ballast. |
| [BL3](../app/sim/airship/session.gd#L313-L329) · [session](../app/sim/airship/session.gd#L356-L385) · [test](../app/tests/test_airship_flight_log.gd#L207-L229) | Validate | **Contact between endpoints.** Restoring the wave clock works. Ground and water decisions still use accepted endpoints. The review found no demonstrated missed impact here. | Vary contact phase and propeller vector angle against a fine-step reference. Add a sweep only if the discrepancy warrants one. |
| [BL4](../app/sim/airship/session.gd#L359-L385) · [ground](../app/physics/airship/airship_dynamics.gd#L403-L436) · [profile](../app/data/airships/rc-blimp-5m.json#L53) · [propeller](../app/data/airships/rc-blimp-5m.json#L862) | P2 | **Rolled airship · spaces between contact points.** A point on the authored envelope is 75.17 mm below a wave while the closest declared witness remains 1.07 mm clear. In a separate 45° roll, a point on the spinning disc is 17.60 mm below flat ground before any contact registers. These are spatial misses at accepted poses, independent of BL3’s unresolved time-sampling question. | Compare the envelope profile and vectored discs against local terrain and waves. Check cylindrical symmetry, both roll directions and clear controls. Avoid reusing the conservative mast margin in CT4 as an exact surface. |
| [BL5](../app/sim/airship/session.gd#L357-L375) · [propeller work](../app/physics/airship/airship_dynamics.gd#L438-L451) | Perf | **Runway · unnecessary lake queries.** The altitude gate alone admits the ground start at N15 E0. It prepares and tests 43 hull points, 16 propeller points and two wheels even though the shoreline starts at N81 E80. A scratch horizontal bounds check skipped all 480 calls with identical body, continuous and crash states. | Cache shoreline bounds per lake. Expand for every reachable point, including vector travel. Keep the existing narrow phase for uncertain cases. Recheck the bounds after model or field changes. See the timing and coverage controls below. |
| [CT4](../app/sim/airship/session.gd#L443-L449) · [session](../app/sim/airship/session.gd#L467-L508) | Model | **Nose clearance near a mast.** Conservative axial spheres register a strike with a stationary 110 mm gap and clear at 120 mm. | Confirm candidates against the local profile if close passes matter. Retain 50, 110, 120 and 200 mm gap tests. |
| [EL3](../app/data/airships/rc-blimp-5m.json#L1099-L1122) · [forces](../app/physics/airship/airship_dynamics.gd#L187-L211) · [L221](../app/physics/airship/airship_dynamics.gd#L221) | P2 | **Custom battery restart.** The stock 3.3 V cutoff protects this case. An accepted 3.2 V variant restarts at negative state of charge and delivers about 4.60 W. | Enforce depletion independently of voltage relaxation. Test coast, rest, rearm and checkpoint restore on both packs. |

## Bisonte MT8 and MONSTER CAR 2

| ID and source | Status | Current behavior | Next check or correction |
|---|---|---|---|
| [TRK-01](../app/physics/ground_vehicle/vehicle_data.gd#L306) · [normal](../app/physics/ground_vehicle/vehicle_dynamics.gd#L552) · [test](../app/tests/test_rcv_vehicle_dynamics.gd#L697) | P1 | **MT8 · passive landing.** A 0.30 m drop with allowed 2× damping starts 16.18 J above equilibrium, peaks at 133.86 J and retains 74.58 J at one second. At 480 and 960 Hz it ends below 0.002 J. Stock damping stays stable in this test. | Keep 240 Hz externally. Subdivide stiff contact internally or use a stable solve. Compare accepted energy, rebound and penetration at several arrival phases. |
| [TRK-02](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1408) · [native](../research/rc-monster-truck/native/src/ground_vehicle_kernel.hpp#L957) · [test](../app/tests/test_rcv_passivity.gd#L86) | P2 | **MT8 · near-rest motion.** With friction fixed at 0.595, resistance multiplier 7.5 raises peak energy from 3.06 to 78.18 µJ and reverses spin with brakes on or off. With zero resistance and no brakes, energy stays at 3.06 µJ. | Include rolling loss in the bounded near-zero solve. Test both directions, brake states and a clutch-open nitro control. Measure accepted steps as well as force signs. |
| [TRK-03](../app/vehicles/ground/ground_dashboard.gd#L283) · [vehicle data](../app/physics/ground_vehicle/vehicle_data.gd#L267) · [normal](../app/physics/ground_vehicle/vehicle_dynamics.gd#L512) · [L2250](../app/physics/ground_vehicle/vehicle_dynamics.gd#L2250) | P2 | **Lab settings · initialization.** The interface offers 0.01–0.09 g while validation rejects this interval. At 2 g and half springs, the MT8 requests 52.30 mm against a strict 50 mm limit. | Constrain the selector and solve compliant stops consistently. Check both trucks across gravity, spring and ballast corners before reset. |
| [TRK-04](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1339) · [native](../research/rc-monster-truck/native/src/ground_vehicle_kernel.hpp#L889) · [normal](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1354) | P2 | **Vertical poses and slip.** An exactly vertical unloaded vehicle can reject a tick as its projected forward direction vanishes. At 90° roll, the slip display can report full slip despite minimal patch motion. | Handle unloaded wheels before projection. Preserve spin and report undefined side-contact slip explicitly. Sweep around ±90° with and without load. |
| [TRK-05](../app/physics/ground_vehicle/nitro_dynamics.gd#L105) · [nitro dynamics](../app/physics/ground_vehicle/nitro_dynamics.gd#L125) · [data](../app/data/vehicles/ground/monster_car_2.json#L424) | Model | **Nitro · engine and fuel mass.** Flywheel energy is tracked without its full angular momentum in the chassis solve. Fuel limits combustion while body mass properties remain fixed. The dry mass split is uncertain. | Establish dry mass, tank location and shaft orientation. Test airborne clutch-open momentum and full versus empty corner weights. |
| [TRK-06](../app/data/vehicles/ground/mt8_bisonte.json#L208) · [normal](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1242) · [L1406](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1406) | Model | **MT8 · electric drive.** The profile says equal torque. Each wheel’s absolute speed scales its request separately. Reverse drive is scaled to 60% and contributes zero at +120 rad/s. Service braking is separate. | Define axle coupling and reverse policy. Test split grip, a lifted wheel and reversal through cutoff before claiming motor power. |
| [TRK-07](../app/physics/ground_vehicle/vehicle_damage.gd#L448-L463) · [flywheel](../app/physics/ground_vehicle/nitro_dynamics.gd#L173-L182) · [derating](../app/physics/ground_vehicle/vehicle_damage.gd#L278-L287) | P1 | **MONSTER CAR 2 · damage depends on free revving.** A 2.5 m/s bumper strike gives 10.425 J estimated loss at idle and 6.377 J under throttle while the clutch stays open. The two runs have byte-identical motion and identical wall loads over 40 ticks. Only idle records a scuff. | Exclude uncoupled flywheel energy and actuator work from solid-impact loss. Require equal damage events, body health and drive derating when the contact history matches. This is separate from the missing momentum coupling in TRK-05. |
| [TRK-08](../app/physics/ground_vehicle/vehicle_dynamics.gd#L793-L814) · [wall](../app/physics/ground_vehicle/vehicle_dynamics.gd#L960-L973) · [tires](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1494-L1510) | P2 | **Wall loads bypass the tire and brake solve.** Hold the stationary MT8 under full brake with friction 0.85, zero rolling loss and a 20 N frictionless bumper contact. The wall path produces essentially zero traction and −3.560 m/s². The same −20 N and −1.23 N·m through the generalized force input produce 14.014 N of traction and −1.150 m/s². | Include wall forces before solving friction. Compare both load paths under brake and at release. The nitro body also shows the mismatch. No wall crossing is needed. |
| [TRK-09](../app/physics/ground_vehicle/vehicle_dynamics.gd#L2204-L2216) · [shortcut](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1250) · [native](../research/rc-monster-truck/native/src/ground_vehicle_kernel.hpp#L413) | P2 | **MT8 · heading-dependent suspension response.** Lower the supported vehicle by 3 mm without changing suspension travel on flat ground, friction 0.85, zero controls and velocities. Rotating only yaw from 0 to 0.01 rad changes initial down acceleration from −0.116 to −1.884 m/s². First accepted down speeds are −0.02352 and −0.02462 m/s. | Skip friction only at verified equilibrium. Rotate the same pose through 90°. Zero friction and the undisturbed rest pose each remove the difference. Check 240, 480 and 960 Hz. |
| [TRK-10](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1856-L1928) · [projection](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1935-L1955) · [native](../research/rc-monster-truck/native/src/ground_vehicle_kernel.hpp#L644-L700) | P2 | **MT8 · straight-line drift and solver effort.** From rest, drive for 10 s at 20% throttle with zero steering, flat friction 0.85 and rolling 0.025. GDScript and standalone C++ move 97.841 m north and 78.47 mm east. Swapping only paired left/right contact order in a scratch C++ build moves it 55.29 mm west. | Compare mirrored contact sets and residuals. Of 2,400 sampled tick starts, 1,186 hit 128 sweeps. The count alone cannot diagnose convergence. At 480 and 960 Hz the original order drifts 32.56 and 39.95 mm west. Establish symmetry and error bounds before reducing iteration cost. |
| [VD1](../app/vehicles/ground/ground_dashboard.gd#L321) · [keys](../app/input/ground_vehicle_input.gd#L74) · [scene](../app/vehicles/ground/ground_scene.gd#L625) | P1 | **Nitro · keyboard braking.** The help lists S and Space as equivalent brakes. With W held, S cancels drive before conversion to brake. The input and dynamics test traveled 0.722 m farther in 0.50 s with W+S than W+Space. | Resolve nitro brake priority first. Test all press and release orders in the scene. Preserve MT8 reverse and controller priority. |
| [VD2](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1303) · [native](../research/rc-monster-truck/native/src/ground_vehicle_kernel.hpp#L860) · [airfield track](../app/physics/ground_vehicle/airfield_track.gd#L264) | P2 | **Tabletop ramp · tire work.** On the curved approach, the derivative of the moving tangent gap differs from the normal speed used for damping. The local work discrepancy persists with refinement. Whole-jump benefit is unknown. | Use consistent closest-point separation, normal and velocity. Compare integrated work and exit speed on curved and tangent controls in both directions. |
| [VD3](../app/sim/ground_vehicle/session.gd#L1490) · [scene](../app/vehicles/ground/ground_scene.gd#L1351) · [session](../app/sim/ground_vehicle/session.gd#L2150) | P2 | **Braking distance.** Horizontal travel is gated by body-forward speed and release. Sideways slides lose 0.353 and 0.282 m from the first events. Early release looks like a completed stop. | Use horizontal world speed at both gates. Distinguish release from stop, version event keys and replay straight, sliding, reverse and tap cases. |
| [CT2](../app/physics/ground_vehicle/vehicle_dynamics.gd#L889-L916) · [normal](../app/physics/ground_vehicle/vehicle_dynamics.gd#L1045-L1062) | P1 | **Both trucks · solid mast.** Finite springs can switch to the far face after the center is crossed. Full-power nitro reached 21.38 m/s at contact and passed through on a uniform road. The MT8 20 m/s case is an overspeed stress test. | Retain entry-side contact until separation or model explicit breakaway. Verify collision and damage together in the live session. |
| [CT5](../app/physics/ground_vehicle/airfield_course.gd#L371-L381) · [vehicle environment](../app/physics/ground_vehicle/vehicle_environment.gd#L65-L96) | Model | **Both trucks · immersion.** The road query uses mean water height. Drag assumes still water and volume clips at the bed. Fixed-position wave comparisons are sensitivity estimates. | Keep a calm control. If adding waves, sample water height and velocity at each stage and compare entry, shallow running and exit. |

## Shared airfield, wheels and water

| ID and source | Status | Current behavior | Next check or correction |
|---|---|---|---|
| [CT3](../app/physics/multirotor/controlled_plant.gd#L1087-L1105) · [skids](../app/sim/helicopter_flight_session.gd#L703-L713) · [plant](../app/physics/multirotor/controlled_plant.gd#L769-L774) | Fixed¹ | **ION R5 and X-Cell · level lake approaches.** Oriented sweeps removed both original premature stops. The quad now contacts at tick 39 and the helicopter accepts the full 40-tick interval. See the geometry qualification above. | Keep both descents. Check the rolled frame, changing rotor flapping and search exhaustion separately. Preserve refusal on unresolved queries. |
| [CT1](../app/sim/flight_session.gd#L4331-L4334) · [scenery collision](../app/sim/scenery_collision.gd#L127-L164) | P1 | **6S Stik · light mast.** The scenery path sweeps sparse hull points. A mast can cross the propeller disc or wing between those points. The lake path has different coverage. | Sweep panels, fuselage, landing gear and running propeller against scenery. Verify one earliest event and a clean outboard pass. |
| [CT6](../app/sim/scenery_collision.gd#L127-L165) · [capsule](../app/sim/scenery_collision.gd#L532-L555) · [box](../app/sim/scenery_collision.gd#L474-L490) · [padding](../app/sim/scenery_collision.gd#L696-L699) | P1 | **Extra 300 EP and 6S Stik · an existing nose probe misses a mast.** Changing start position by 11.1 µm turns the Extra’s 77.11 J terminal nose strike into a 16.40 J nonterminal event on another point. The Stik advances 58.54 mm inside the pole. This is independent of CT1’s missing probes. | Distinguish real initial overlap from overlap only with the inflated shape. Refine a possible entry on the actual swept path. Retain grazing, receding, clear and purely rotating controls. [Geometry](#collision-and-event-checks) |
| [CT7](../app/sim/flight_session.gd#L4200-L4211) · [point sweep](../app/sim/lake_collision.gd#L186-L207) · [sampling](../app/physics/lake_surface.gd#L245-L267) · [resolution](../app/physics/lake_surface.gd#L536-L550) | P2 | **Fixed-wing tips · crest between samples.** A 15 cm path can be dry at both ends and wet in the middle. A banked 6S Stik and Extra 300 EP miss at 240 Hz and hit at four finer rates. This is a narrow numerical case, separate from CT3. | Exclude safely dry intervals by bounding wave curvature. Split uncertain intervals in time order. Include attitude, shoreline fade and bank boundaries when applying the bound to an actual path. |
| [EV1](../app/physics/event_step.gd#L44-L67) · [locator](../app/physics/event_step.gd#L93-L110) · [kernel](../app/sim/simulation.gd#L911-L933) · [contract](../app/sim/vehicle_model.gd#L79-L87) | Validate | **Shared zero-event solver · wrong crossing.** A manufactured smooth model freezes a timer at 0.35 of a tick instead of 0.10. Changing only the number of substeps restores the first crossing. No stock vehicle trigger was established. | Declare and verify a single-crossing condition per segment or isolate the earliest crossing before refining it. Search stock stop and depletion traces before assigning player impact. |
| [SUR-01](../app/physics/ground_surfaces.gd#L64) · [terrain](../app/physics/ground_terrain.gd#L266) · [wheels](../app/physics/ground_wheels.gd#L110) · [course](../app/physics/ground_vehicle/airfield_course.gd#L278) · [L75](../app/physics/ground_terrain.gd#L75) | P2 | **Airfield · surface coefficients.** A rotorpad setting of 0.5 both flattens relief and scales rolling resistance on the aircraft and truck paths. The rough-to-pad ratio of 15 measures a coefficient, not stopping distance. | Use independent relief and resistance fields. The profiled sampler already exists. Compare coast-down and yaw at each boundary and preserve surface precedence. |
| [WH1](../app/physics/ground_wheels.gd#L147) · [wheels](../app/physics/ground_wheels.gd#L165) · [native](../research/native-kernel/src/nk_wheels.hpp#L212) · [test](../app/tests/test_wheel_coupling.gd#L254) | P2 | **Warbirds and Vantage Jet · wheel brakes.** Unloaded wheels lose brake action in the session even with demand present. A separate coupled test covers free-axle braking. | Confirm any airborne interlock. Otherwise test dissipative spin-down with zero external tire force through liftoff and recontact on both implementations. |
| [WH2](../app/sim/flight_session.gd#L7041) · [ground effect](../app/physics/ground_effect.gd#L72) · [test](../app/tests/test_ground_effect.gd#L280) | Model | **Ground effect across slopes.** Wing strips account for bank but share one terrain elevation under the aircraft. The handling impact across a track edge is unmeasured. | Compare strip-local heights and roll moments with a flat control and a level wing over an edge. Preserve inactivity at altitude. |
| [WH3](../app/sim/flight_session.gd#L7394) · [data](../app/data/ground/wheel_profiles.json#L104) · [L138](../app/data/ground/wheel_profiles.json#L138) · [session](../app/sim/flight_session.gd#L7262) | P2 | **Wheel metadata.** Trace text calls retractable taildraggers nose-steered tricycles. A synthetic braked fixed-gear profile can retain a brakes-off description. This affects interpretation of logs. | Generate text from wheel roles and compare against structured fields for the two warbirds, jet and fixed-gear controls. Check frozen hashes. |
| [WH4](../app/physics/ground_wheels.gd#L165-L187) · [brake data](../app/data/ground/wheel_profiles.json#L111-L126) · [native](../research/native-kernel/src/nk_wheels.hpp#L228-L238) | P1 | **Loaded brakes · Vantage Jet and P-51D.** At 20% throttle the jet travels 7.146 m east in five seconds. Full and 10% braking give identical motion every tick. WH1 concerns wheels off the ground. | Add a bounded static brake reaction within available tire friction and axle torque. Test holding, release, weak braking, lateral demand and rolling stops without adding energy. Keep the unloaded-wheel case separate. |

## Weather, propulsion and fuel

| ID and source | Status | Current behavior | Next check or correction |
|---|---|---|---|
| [WN1](../app/physics/wind_spatial_presets.gd#L157-L164) · [flow](../app/physics/wind_aircraft_flow.gd#L319-L328) · [data](../app/data/fields/lake.json#L1-L8) | P1 | **Spatial weather · domain boundaries.** A Stik climb rejects step 71 with the origin at 199.912 m. MoonRunner stops after 35 steps over the lake before water contact. The preset only extends 0.25 m below datum. Mean lake level is 0.45 m down. | Cover the field, vehicle offsets and trial stages. Warn before unsupported weather limits. Keep invalid-sample rollback. Check high climbs and shoreline approaches. |
| [WN2](../app/physics/aero.gd#L892-L920) · [aero](../app/physics/aero.gd#L1178-L1187) · [native](../research/native-kernel/src/nk_wake_spatial_aero.hpp#L137-L142) | Model | **Wake lag in shear.** At 0.65 m, 30° bank and 4° pitch in strong spatial wind, the Stik lag source is 5.8390 m/s versus a 5.7319 m/s strip estimate. The wake uses datum air. | Measure pitch sensitivity with a strip-based source and compare both implementations. Retain exact uniform-flow behavior. |
| [WN3](../app/physics/wind_spatial_field.gd#L202-L204) · [thermal](../app/physics/wind_thermal_field.gd#L250-L255) · [L282](../app/physics/wind_thermal_field.gd#L282-L306) | P2 | **Thermal at the wall.** Velocity is continuous. The radial component’s measured slope changes from zero below the wall to −0.004445 s⁻¹ above it despite a zero-slope contract. | Smooth the vertical envelope or narrow the contract. Verify both one-sided gradients and preserve the 1.2 m/s central updraft. |
| [EL1](../app/physics/cruise_trim.gd#L43-L69) · [search](../app/physics/cruise_trim.gd#L119-L132) · [data](../app/data/aircraft/battery/guaro3d_twin_porter_pack.json#L53-L59) | P1 | **Hot-and-high launch trim.** At half throttle the Twin Porter’s 13 m/s seed gives 8.0231°, just outside 8°. Search exits although the 14 m/s seed finds two valid in-range solutions. MoonRunner’s ideal solution falls below its approved interval. | Bracket from the lowest valid candidate and refine within bounds. Keep the MoonRunner interval explicit until its lower limit is validated. |
| [EL2](../app/physics/propulsion.gd#L18-L20) · [pack ecm](../app/physics/battery/pack_ecm.gd#L55-L70) · [launch trim cache](../app/sim/launch_trim_cache.gd#L43-L57) | P2 | **Electric trim temperature.** The trim pack uses 15 °C while the flight pack starts at ambient. Across matched installations, torque differences span −2.88% to +4.38% at 5 and 35 °C. | Pass the same initial pack state through trim, cache identity and flight. Compare the first live shaft torque after cold and warm cache starts. |
| [FL1](../app/sim/liquid_fuel_flight.gd#L66-L91) · [turbine](../app/physics/turbine.gd#L186-L190) · [L166](../app/physics/turbine.gd#L166-L190) | Model | **Vantage Jet · turbine cutoff.** Nine accelerated liquid-fuel cases completed. In the jet case, captured air falls to zero at cutoff tick 115 while the spool is still near 109,757 RPM. | Keep exact fuel exhaustion. If windmilling matters, measure unpowered inlet drag and rotor coast before adding residual mass flow. |
| [FL2](../app/physics/glow/fuel_feed.gd#L37-L47) · [fuel feed](../app/physics/glow/fuel_feed.gd#L112-L140) · [native](../research/native-kernel/src/nk_glow_feed.hpp#L31-L56) | P2 | **Experimental 55AX Stik · tilted tank.** At 10% fill and 22.23° tilt the modeled surface encloses about 2% of tank volume. Estimated pressure bias is 90.38 Pa. Stored fuel mass remains correct. | Solve the free surface for conserved volume. Check upright, tilted and inverted pressure and pickup wetting in both implementations. |
| [FL3](../app/sim/flight_session.gd#L8034-L8035) · [setter](../app/sim/flight_session.gd#L322-L337) · [refit](../app/sim/flight_session.gd#L1092-L1113) · [contract](../docs/FUEL-SYSTEM.md#L43) | P1 | **Fuel selection after restoring a checkpoint.** Restore a quarter-tank flight into a full-tank session. The immediate kernel snapshots match exactly. On reset the jet loads 10.790438 kg in both cases but retains 4.505° trim instead of 3.756°. The same selection restored through the normal setter removes the error. | Invalidate the [cached trim](../app/sim/flight_session.gd#L4871-L4885) when a changed inventory is committed. Preserve the in-flight state and failed-restore rollback. Extend [the selection test](../app/tests/test_fuel_start_fill.gd#L88-L122) through a second reset and 120 hands-off ticks in both directions. |

## Verification

[Latest five-case replay](#fifth-pass-replay) · [Climb](#climb-power) · [Rotors](#rotor-and-propeller-checks) · [Contact and events](#collision-and-event-checks) · [Runway](#runway-checks) · [Earlier baseline](#earlier-verification-baseline)

### Fourth-pass controls

- **FL3** — A quarter-tank checkpoint restored into a full-tank destination also produced pitch rates of +2.99°/s for the Mustang, +1.82°/s for the Corsair, +3.91°/s for the glow Extra and +8.74°/s for the experimental 61FX Stik at 0.5 s. Explicitly selecting the same fill again removed the mismatch in all five aircraft. The earlier 10% study was an API case. The 25% and 100% cases are selectable in Home.
- **D3** — With stopped rotors, mass 0.545 kg, vertical drag area 0.020 m² and density 1.225 kg/m³, an independent constant-density drag calculation puts both contact speeds at approximately 15.00979 m/s, above the 15 m/s threshold. For downward travel $h$, use $k=\rho A/(2m)$ and $v^2=g/k+(v_0^2-g/k)\exp(-2kh)$. At 12 m/s, 50.055988 and 50.057988 mm clearances produced peak heights of 323.37 and 81.79 mm. Changing the gaps by ±1 mm around the boundary preserved the discrepancy. These are deliberately staged tests of touchdown timing.
- **TRK-07** — On a flat road with friction 0.85 and rolling multiplier 0.025, set 7,100 RPM and wheel speeds for rolling at 2.5 m/s. Use a 140 mm wide wall 2 mm ahead. Both runs peak at 662.83 N. All 31 body and wheel values and the normal load match at each of 40 ticks. Engine speed stays below clutch engagement. Drive multipliers end at 0.97192 and 0.98541. The scuff split also occurs with initial gaps of 0.5 and 4 mm.
- **BL4** — Start at N110 E125 with 1 m/s downward world velocity, no angular velocity, side motor speeds 0.45 normalized, vector angles zero, throttle 0.45 and other sticks centered. At 130° roll and down −0.066 m on the default lake, a profile point is wet by tick 4. The session records water at tick 24. At 45° roll and down −0.635 m over a flat dry plane, a starboard disc point crosses at tick 4 while all sampled points remain clear through tick 8. The 90° dry control at down −0.685 m detects both at tick 4. The comparison establishes overlap with the authored geometry, independent of rendered mesh detail.
- **BL5** — A test subclass added a shoreline bounding rectangle with the stock 2.564 m radius plus 0.4 m of padding. The gate matched all 1,200 sampled classifications, including 173 hits, at down −0.22 m. The full ground-start comparison also matched all 480 consecutive state pairs. Twelve alternating batches per path, 360 session ticks each, gave median times of **1.013 ms stock and 0.853 ms with the gate**. An earlier six-batch run per path gave 0.950 and 0.858 ms. The timing ranges overlap. Treat this as a profiling lead on a shared Linux host. Repeat on a quiet target with moving and vectored poses before adopting the optimization or projecting a frame-rate gain.

**Focused regression results.** All 11 selected project scripts passed, totaling 699 checks. Some overlap the earlier 101-script run. The final runs include the required model assets and localization. The new probes exercised conditions beyond those assertions.

| Area | Passed checks by project script |
|---|---|
| Fuel | [Start fill](../app/tests/test_fuel_start_fill.gd) 68 · [Liquid fuel session](../app/tests/test_liquid_fuel_session.gd) 48 |
| Rotorcraft | [Graded crashes](../app/tests/test_mr_graded_crashes.gd) 56 · [Plant](../app/tests/test_mr_controlled_plant.gd) 63 · [Pack charge](../app/tests/test_mr_pack_charge.gd) 9 · [Helicopter mode](../app/tests/test_heli_mode_confirmation.gd) 81 |
| Trucks | [Damage](../app/tests/test_rcv_damage.gd) 187 · [Passivity](../app/tests/test_rcv_passivity.gd) 30 |
| Airship | [Session](../app/tests/test_airship_session.gd) 49 · [Flight log](../app/tests/test_airship_flight_log.gd) 58 · [Dynamics](../app/tests/test_airship_dynamics.gd) 50 |

### Reproduce the three priority cases

The following command extracts the embedded GDScript to a temporary directory. Run it from the repository root with the imported app and the pinned Godot editor. Use a reference-only build. The script relies on editor assertions, internal test fixtures and the current state layout. Read the printed pairs to see the discrepancies. A clean runner exit means that the observations completed.

```bash
probe_dir=$(mktemp -d)
awk '/^```gdscript$/ {emit=1; next} emit && /^```$/ {exit} emit' \
    'external Audits/PHYSICS-RECHECK-2026-12-13.md' > "$probe_dir/reproduce.gd"
python3 tools/godot/run_checked.py --label regression4 --timeout 120 -- \
    "$GODOT" --headless --path app --audio-driver Dummy --script "$probe_dir/reproduce.gd"
```

<details>
<summary>Checked GDScript for FL3, D3 and TRK-07</summary>

```gdscript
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
	for gap in [62.4985799263, 62.5005799263]:
		touchdown(gap)
	var history := []
	truck_impact(0.0, history)
	truck_impact(1.0, history)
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
		f.sim.set_paused(false)
		for i in 120:
			f.sim.step()
		assert(f.sim.tick == 120 and f.sim.fault_reason.is_empty())
		print("FL3 fill=", fill, " restored=", f == b, " pitch_deg_s=", rad_to_deg(f.sim.state[11]))
	a.free()
	b.free()

func touchdown(gap_mm):
	var q = Quad.new()
	root.add_child(q)
	assert(q.prepare({}, {crash_model="graded", start="air", altitude_m=0.15}))
	var save = q.checkpoint()
	var body = save.kernel.state.duplicate()
	var ground = q.environment.ground(body[0], body[1])[0]
	body[2] = -ground - q.data.contacts.feet_frd[0][2] - gap_mm / 1000.0
	body[5] = 14.99
	for i in 4:
		save.kernel.continuous[i] = 0.0
	save.kernel.state = body
	save.kernel.previous = body.duplicate()
	assert(q.restore_checkpoint(save))
	q.resume()
	var peak = 0.0
	for i in 92:
		assert(q.tick_once(FC.neutral_input()))
		if not q.crash.is_empty():
			break
		peak = maxf(peak, -q.sim.state[2])
	print("D3 gap_mm=", gap_mm, " crash=", q.crash, " highest_origin_m=", peak)
	q.free()

func road(_n, _e):
	var wall = {id="front", north_min_m=wall_north, north_max_m=wall_north + 0.5,
		east_min_m=-0.07, east_max_m=0.07, bottom_up_m=0.0, top_up_m=1.0, mu=0.5}
	return {height_m=0.0, normal_ned=PackedFloat64Array([0,0,-1]),
		mu=0.85, rolling=0.025, surface_id="asphalt", walls=[wall]}

func truck_impact(throttle, history):
	var s = Ground.new()
	assert(s.prepare_default({}, "monster-car-2"))
	var m = s.model_snapshot()
	wall_north = m.hull_probe_centers_frd_m[0] + m.hull_probe_radii_m[0] + 0.002
	var state = Nitro.initialize(m, road).state
	state[3] = 2.5
	state[31] = 7100.0 / Nitro.RPM_PER_RAD_S
	for i in 4:
		state[21 + i] = state[3] / m.tire_radius_m
	var u = {throttle=0.0, steering=0.0, brake=0.0, reverse=false, armed=true, source="keyboard"}
	s._road = road
	assert(s._restore_kernel_state(state, 0))
	s._last_telemetry = Nitro.telemetry(state, m, road, u)
	s._last_telemetry.damage = s._damage.visual_state()
	assert(s.tick_once(u) and s.resume())
	var peak = 0.0
	for i in 40:
		u.throttle = throttle if i < 14 else 0.0
		assert(s.tick_once(u))
		var t = s.last_telemetry
		assert(t.nitro.clutch_engagement == 0.0)
		var frame = [Nitro._body_state(s.state_snapshot()).to_byte_array(), t.wall_normal_load_n]
		if throttle == 0.0:
			history.append(frame)
		else:
			assert(frame == history[i])
		peak = maxf(peak, s._damage.snapshot()[13])
	print("TRK-07 throttle=", throttle, " loss_J=", peak, " damage=", s.last_telemetry.damage.body_damage)
	s.free()
```

</details>

### Climb power

**D1 now reproduces in a pilot-driven session.** Use the stock [ION R5](../app/sim/multirotor/session.gd#L125-L130), flat pad, calm air, graded crash mode and absolute throttle. Send one disarmed tick, one armed tick at zero and 720 ticks at 30% with all other sticks centered. Integrate samples 480–720 after the throttle change using the trapezoidal rule at 240 Hz. No pose, motor speed or duty was injected.

| Quantity over the third second | Result | Independent check |
|---|---:|---|
| Upward thrust work | 407.124 J | Sum each rotor’s thrust times upward body-axis velocity over time. |
| Change in translational and gravitational energy | +184.397 J | Height rises from 28.148 to 54.414 m. Upward body speed rises from 24.409 to 27.520 m/s. |
| Axial airframe drag loss | 222.727 J | Integrate [the drag law](../app/physics/multirotor/airframe.gd#L8-L14) using the recorded speeds. Added to the body gain, this gives 407.124 J independently of the thrust coefficients. |
| Aerodynamic shaft work | 255.662 J | Sum torque times angular speed over all four rotors. |
| Battery terminal output | 352.726 J | Difference of the [integrated terminal energy](../app/physics/multirotor/controlled_plant.gd#L482-L486), including auxiliary demand. Stored rotor energy falls by only 0.040 J. |

The airframe receives **54.40 J more than the entire terminal output** before counting motor losses. Decimating the same trajectory to 120 and 60 samples/s changes the thrust-work estimate by less than 0.002 J. At 24% demand the work already exceeds the modeled shaft supply (206.22 vs 159.14 J), while remaining below pack output (229.00 J). Checking only the battery misses that case.

**Why it begins early.** The [static fits](../app/data/multirotors/openrc-fpv5-x1.json#L825-L837) give thrust and torque proportional to squared speed. Hold each rotor’s share of hover thrust fixed, let climb speed be V in m/s, and balance weight W = 5.344624 N and drag B·V² with B = 0.01225 kg/m. At this instantaneous mechanical equilibrium, total thrust T = W + B·V² and shaft power is 51.7630 × (T/W)^1.5 watts. The first positive solution of T·V = shaft power is **10.931 m/s**. This threshold applies to the fitted law at equilibrium. A transient flight can cross at another speed.

| Steady axial speed | Useful T·V | Model shaft | Ideal disc estimate | Pack terminal |
|---:|---:|---:|---:|---:|
| 0 m/s | 0.00 W | 51.76 W | 34.38 W | 92.42 W |
| 6 m/s | 34.71 W | 58.30 W | 59.79 W | 100.79 W |
| 10 m/s | 65.70 W | 70.54 W | 90.07 W | 116.41 W |
| 11 m/s | 75.10 W | 74.73 W | 99.78 W | 121.74 W |
| 20 m/s | 204.89 W | 137.37 W | 239.63 W | 201.33 W |
| 30 m/s | 491.09 W | 277.46 W | 552.55 W | 380.97 W |

For the 17-point component sweep, prescribe rotor speeds from the thrust split, solve the motor voltage and common bus at initial charge, then check the stock plant. All frames passed validation, moments were below 10⁻⁹ N·m and shaft accelerations below 10⁻⁸ rad/s². The ideal column uses ½T(V + √(V² + 2T/(ρA))) with ρ = 1.225 kg/m³ and four [129.54 mm discs](../app/data/multirotors/openrc-fpv5-x1.json#L850-L855) totaling 0.052718 m². Uniform, independent axial discs are a screening assumption. The simpler steady useful-power inequality and the pilot replay stand independently.

**Repair and acceptance.** On a calm powered climb, require thrust work to stay within shaft work and account for changes in stored rotor energy when comparing against the battery. Fit thrust and torque together against advance ratio, inflow and density. Constrain the powered climb branch and handle windmilling separately. Retain the static calibration points, verify hover current and replay the four throttle levels 24%, 30%, 40% and 50%. Log voltage, current, RPM and vertical airspeed together before drawing conclusions about flight time. [MIT flight power notes](https://web.mit.edu/16.unified/www/archives%202007-2008/spring%20temps/psets/systems/airpowernotes.pdf) define useful power. [MIT propeller notes](https://web.mit.edu/13.012/www/handouts/propellers_reading.pdf#page=13) give the ideal-disc comparison. The [UIUC wind-tunnel database](https://m-selig.ae.illinois.edu/props/volume-1/propDB-volume-1.html) illustrates the measurement format. Its other propellers cannot establish this installation’s coefficients.

### Rotor and propeller checks

- **H7 · quarter turn.** Use the isolated X-Cell main stage at 167 rad/s, 0.1 rad collective, zero body rates, zero cyclic, no ground and no axial flow. Solve the induced-speed fixed point and settle the two linear flap states. At 18 m/s, inflow is 1.68650 m/s and advance ratio is 0.1391. For azimuths 0°, 45°, 90°, 180° and 270°, the component of rotor power along horizontal travel is −16.98, 0, +16.98, −16.98 and +16.98 W. Thrust stays at 140.954 N and shaft power at 986.31 W. At 10 m/s the sign change persists. At rest it vanishes. The inconsistency is directional. A powered rotor can do positive work.
- **H7 · what to change.** The [Gavrilets, Mettler and Feron report](https://users.encs.concordia.ca/~bwgordon/mit_heli_report.pdf#page=12) describes symmetric flapping away from incident flow. Combining the printed signs of equations 17 and 26 produces the positive term that the [current test requires](../app/tests/test_heli_main_rotor.gd#L103-L104). Trace the body axes, flap coordinates and hub spring signs before changing that test. Require the isolated force to rotate with the input. The complete helicopter includes a tail, fin and asymmetric body, so do not impose this symmetry on it.
- **H8 · signed tail wake.** Use [normal mode and neutral sticks](../app/physics/rotorcraft/flight_dynamics.gd#L154-L186), 167 rad/s main shaft, main induced speed 4 m/s and zero body rates. Moving left at 6 m/s in still air gives the same loads as holding still in rightward air. At −4 m/s, tail thrust and induced speed are both positive. At −6 m/s the linear thrust law still yields +1.745 N but reconstructs −1.054 m/s induced flow. Compact and diagnostic paths agree. With zero in-plane flow on the powered branch, equating the original momentum and blade relations gives 2ηλ(λ−μz) = (aσ/2)(θ/3 + (μz−λ)/2). Here η is wake efficiency, λ is normalized induced speed, μz is signed normal flow ratio, aσ is lift slope times solidity and θ is collective. The positive root gives +0.452 m/s and +0.284 N after blockage. Use that as a consistency comparison only. [Section 4.6](https://users.encs.concordia.ca/~bwgordon/mit_heli_report.pdf#page=16) explains the local approximation.
- **FW9 · aligned inflow.** Set air velocity to 22 m/s along the thrust axis, neutral controls, full-power steady RPM, zero rates, zero downwash and ρ = 1.225 kg/m³. Crossflow and modeled sidewash vanish. Sum the unaltered pieces to reproduce the production result, then cancel only the extra lateral shift for each piece. Yaw increments in N·m change from −2.337 to −3.582 on the F4U, −20.861 to −23.272 on the P-51D and −0.241 to −0.738 on the glow Extra. Static results match. These differences quantify sensitivity. Keep the vertical downwash model separate. [NACA TM 696](https://ntrs.nasa.gov/citations/19930094720) relates wake deviation to relative propeller inclination.
- **FW10 · low-speed control.** Hold body state fixed and subtract neutral moment at the same RPM. At 2 m/s the .61 Stik’s 6° elevator and 7.5° rudder increments are +0.03067 and +0.01540 N·m both stopped and powered. At rest the glow Extra’s modeled wash produces +0.476 and +0.423 N·m at 30% travel versus zero stopped. Its different geometry makes it a control for the presence of wash. Do not copy its gains.

### Collision and event checks

**CT6 · mast.** Start the Extra 300 EP at N −10.186422351657 m, E −0.00846481767971 m, down −4 m with identity attitude, 14 m/s forward, zero rates and roll input +1. Use the stock mast at N −8 E 0, radius 70 mm. At tick 32 the nose is 89.827 µm outside. The [rotational allowance](../app/sim/scenery_collision.gd#L696-L699) grows from 86.128 to 93.526 µm. For a point at radius r with R < r < R + padding, the inflated cylinder’s quadratic has negative constant term. The positive root is an exit. The entry-only filter discards it even though the real surface is still ahead.

| Initial north position | Tick 33 | Consequence |
|---:|---|---|
| −10.186422351657 m | Probe 7 at fraction 0.775866, 9.186 m/s normal speed | 16.404 J, nose 37.48 mm inside, eventual crash at tick 43 |
| −10.1864334475668 m | Probe 2 at fraction 0.000127, 13.966 m/s normal speed | 77.106 J, immediate crash |

The 6S Stik at N −10.3762289758754 E +0.00745886025055 confirms the mechanism with another hull. The alignment is deliberately narrow. A wider padded radius can make this worse. Add analytic shell cases for both poles and boxes alongside the [copied collision reference](../app/tests/fixtures/scenery_collision_reference.gd#L389-L417), which repeats the capsule test.

**CT7 · wave crest.** Center the rightmost hull point’s nominal path at N 108.85964186545735 E 119.3626442461484 down 0.39504 m at t = 1/480 s. Use roll 90°, pitch 0, yaw π + 1 radians, body velocity (36, −0.020426, 0) m/s and zero initial rates. Subtract the rotated point offset and half a tick of forward motion to obtain the initial CG. On the original straight 15 cm chord, the two end gaps are +42.15 µm while the midpoint is 40 µm underwater. Halving the same path finds contact at 0.151125 of the original interval. With live dynamics, the Stik and Extra interpolated midpoints are 31.48 and 38.81 µm underwater.

| Model | 240 Hz | 480 Hz | 960 Hz | 1,920 Hz | 3,840 Hz |
|---|---|---:|---:|---:|---:|
| 6S Stik · probe 11 | Miss | 0.830 ms | 0.947 ms | 0.953 ms | 0.956 ms |
| Extra 300 EP · probe 1 | Miss | 0.789 ms | 0.915 ms | 0.925 ms | 0.929 ms |

Repeat at down coordinates 0.39496 m and 0.39512 m. Both controls classify consistently at all rates, dry and immediately wet respectively. For a linear chord in fully developed waves, the maximum deviation from the endpoint line is bounded by Σ Aᵢ(Δφᵢ)²/8 over the interval, with wave amplitudes Aᵢ and phase changes Δφᵢ. If both gaps exceed that bound plus tolerance, skip refinement. Otherwise split left first. Add separate bounds for nonlinear attitude paths and changing shore fade. The micrometers describe synthetic test inputs, without implying that a real wingtip position is known to that accuracy.

**EV1 · exact solver counterexample.** Let h = 1/240 s and u = t/h. Before a zero event, use x = −(u−0.10)(u−0.15)(u−0.35). Set x and an enable flag to zero on contact, freezing a timer that had advanced at 1/h. The pre-event derivative is quadratic in time, so RK4 integrates it exactly in real arithmetic. The normalized slopes at 0, ½ and 1 are all negative. Between samples the slope changes sign. The actual simulation kernel selects 0.35h with one or two substeps and 0.10h with four, eight or sixteen. The error is 1.042 ms despite a 1 ps localization tolerance. Replacing the last two roots with 2 and 3 gives 0.10h at every resolution.

[The existing refinement fixture](../app/tests/test_sf_event_refinement.gd#L141-L155) remains useful for monotone stops. Add the three-root case. Partition a cubic interpolant at its derivative roots when available and search from the left. For a general smooth law, require bounds or a model-specific policy before claiming first contact. [SciPy’s event documentation](https://docs.scipy.org/doc/scipy/reference/generated/scipy.integrate.solve_ivp.html) describes the multiple-crossing limitation. [Wolfram’s event detection guide](https://reference.wolfram.com/language/tutorial/NDSolveWhenEvents.html) distinguishes finding an event from refining its location.

### Runway checks

**GP4 · repeatable false refusal.** Use the default eastbound threshold, standard trims, idle throttle, uniform headwind and sea-level density. Both warbirds match their own idle calculation in calm air. At 10 m/s the P-51D starts at 1,400 RPM with 9.767 m/s axial inflow. Its own steady law gives 1,558.81 RPM. Holding pose fixed changes computed thrust from 4.87 to 8.44 N. The running session reaches 1,514.56 RPM one second later with untouched controls. The F4U starts at 900 versus 957.81 RPM.

At 12 m/s the P-51D rejects the idle pose. For a diagnostic starting guess only, use 0.972 times wind speed as axial inflow. Alternate the existing support solve and the shaft solve using the rotated wind projected on the shaft at each pose. Four iterations yield 11.72856 m/s, a reported pose residual of 2.37 × 10⁻¹² and successive RPM difference of 6.35 × 10⁻⁹. The same approach recovers 11.6 and 11.8 m/s. The F4U still refuses at 12 m/s. Do not hard-code the initial guess or relax contact feasibility. Verify against measured idle RPM versus axial wind before treating either aircraft’s calibration as established.

**WH4 · loaded brakes.** At the eastbound threshold in calm air, start with gear down, centered sticks and brakes already applied. Hold 20% throttle for 1,200 ticks. Body, auxiliary and continuous states match byte for byte at 10% and full brake. Zero brake travels 7.707 m east instead of 7.146 m. Full brake still leaves 4.3795 m/s forward speed. At idle the displacement is under 3 µm.

At five seconds the jet’s left and right brakes deliver 0.09304 and 0.09305 N·m. Their estimated maximum is 1 N·m each. With 43.38 mm wheels this corresponds to 46.1 N total at the rims. The two main wheels carry 104.80 N, giving roughly 67 N of combined friction capacity at μ = 0.64 before lateral demand. Turbine thrust is 30.14 N. In the implemented relaxation law, the torque slope is limited by wheel inertia divided by radius and time constant. The limit is 0.04269 N·m per m/s of rim speed for both commands. At rest the extra brake torque is zero and the longitudinal anchor is capped by ordinary rolling resistance.

The P-51D also travels the same 17.063 m east at 25% and full brake with 10% throttle. Its brake curves separate at 20% throttle. Test a slow force ramp through breakaway, followed by release and a rolling stop. Compare engine-off pull measurements at several brake settings. Use the estimated torque and grip to test internal consistency until measurements are available.

### Fifth-pass replay

**Scope.** All 13 selected repository scripts passed with the pinned Godot 4.8-beta2 Linux editor in an isolated headless reference project. The [main rotor](../app/tests/test_heli_main_rotor.gd), [main stage](../app/tests/test_heli_main_rotor_stage.gd), [tail rotor](../app/tests/test_heli_tail_rotor.gd), [sidewash](../app/tests/test_slipstream_sidewash.gd), [scalar wake](../app/tests/test_slipstream_scalar.gd), [wheel session](../app/tests/test_wheel_session.gd), [wheel coupling](../app/tests/test_wheel_coupling.gd), [scenery damage](../app/tests/test_scenery_damage_session.gd), [quad plant](../app/tests/test_mr_controlled_plant.gd), [event protocol](../app/tests/test_sf_event_protocol.gd), [refinement](../app/tests/test_sf_event_refinement.gd), [electric localization](../app/tests/test_electric_event_localization.gd) and [lake surface](../app/tests/test_lake_surface.gd) tests overlap earlier runs. Do not add them to the earlier distinct-script total. The prior strict FW5 failure remains open.

I repeated 13 targeted reviewer probes and matched their output after excluding banners and blank lines. A standalone C++17 harness with floating-point contraction disabled reproduced H7 using the native header and the same settled inflow. The other native references identify corresponding source paths. A packaged native session, radio hardware, flight telemetry and real brake forces remain untested.

**Run H7, CT6, GP4, WH4 and D1 together.** From the repository root, use an imported reference build with the pinned editor in `GODOT`. The script uses editor assertions to execute the setup. It prints observations so a developer can compare both sides of a repair. The expected crash message and provisional polar warnings do not indicate runner failure. Each case uses the current internal state layout.

```bash
probe_dir=$(mktemp -d)
awk '/^### Fifth-pass replay$/ {ready=1}
     ready && /^```gdscript$/ {emit=1; next}
     emit && /^```$/ {exit}
     emit' 'external Audits/PHYSICS-RECHECK-2026-12-13.md' > "$probe_dir/replay.gd"
python3 tools/godot/run_checked.py --label physics-five --timeout 410 -- \
    "$GODOT" --headless --path app --audio-driver Dummy --script "$probe_dir/replay.gd"
```

<details>
<summary>Checked GDScript for the five cases</summary>

```gdscript
extends SceneTree
const M = preload("res://physics/math3d.gd")
const Prop = preload("res://physics/propulsion.gd")
const Wind = preload("res://physics/wind_config.gd")
const H = preload("res://physics/rotorcraft_data.gd")
const Rotor = preload("res://physics/rotorcraft/main_rotor.gd")
const Flight = preload("res://sim/flight_session.gd")
const World = preload("res://scenery/collision_world.gd")
const Field = preload("res://data/field_loader.gd")
const Ground = preload("res://physics/ground_start.gd")
const Quad = preload("res://sim/multirotor/session.gd")
const FC = preload("res://physics/multirotor/flight_controller.gd")

func _initialize():
    Engine.physics_ticks_per_second = 240
    run.call_deferred()

func run():
    var model = H.load_file("res://data/aircraft/xcell_60_research.json").context.main_model
    var zero = PackedFloat64Array([0,0,0])
    for i in 2:
        var v = zero.duplicate()
        v[i] = 18
        var vi = 1.68650164126988
        var a = Rotor.evaluate(model,167,vi,v,zero,.1,0,0,0,0)
        var tau = a.effective_flap_time_constant_s
        var b = Rotor.evaluate(model,167,vi,v,zero,.1,0,0,
            tau*a.flap_rate_a1_rad_s,tau*a.flap_rate_b1_rad_s)
        print("H7 axis ",i," projected N ",b.loads[i])
    var lamp = JSON.parse_string(FileAccess.get_file_as_string("res://data/fields/lights.json")).installations[0]
    var proxies: Array[Dictionary] = []
    World._add_lights(proxies,{installations=[{id=lamp.id,type=lamp.type,
        north=lamp.north.value,east=lamp.east.value,height=lamp.height.value,
        collision_radius=lamp.collision_radius.value}]})
    var world = World._index_proxies(proxies).world
    var f = airplane("battery/extra_300_electric_pack")
    assert(f.set_collision_world(world))
    for n in [-10.186422351657,-10.1864334475668]:
        f.reset()
        f.sim.state = PackedFloat64Array([n,-.00846481767971,-4,14,0,0,1,0,0,0,0,0,0])
        f.sim.inputs[0] = 1
        f.sim.set_paused(false)
        for tick in 44:
            f.sim.step()
            assert(f.sim.fault_reason.is_empty())
            var hit = f._last_scenery_event
            if hit != null:
                print("CT6 tick ",f.sim.tick," point ",hit.point_index,
                    " J ",hit.impact_energy_j," terminal ",hit.terminal)
                break
    f.free()
    var field = Field.load_from().field
    var spot = Ground.threshold(field)
    var mustang = Flight.new()
    mustang.setup_stage_backend("gdscript_reference")
    var wind = Wind.defaults()
    wind.speed_mps = 12.
    wind.from_deg = 90.
    assert(mustang.setup_weather(wind))
    mustang.setup("res://data/aircraft/p51d_mustang_120.json")
    root.add_child(mustang)
    assert(mustang.set_field(field))
    var m = mustang._trim_model(mustang.aircraft.model)
    var prop = m.propulsion
    var rho = mustang.air_density()
    var charge = mustang.engine_charge_ratio()
    var rpm = Prop.steady_rpm(0.,0.,prop,rho,charge)
    var t = mustang.trims
    var d = mustang._deflections(PackedFloat64Array([rpm,t.roll,t.pitch,t.yaw]))
    var air = mustang._initial_wind()
    print("GP4 start ",mustang.try_runway_start(spot.north,spot.east,spot.heading).ok)
    rpm = Prop.steady_rpm(0.,.972*12.,prop,rho,charge)
    for k in 4:
        var pose = Ground.solve(m,mustang.ground_surfaces,spot.north,spot.east,spot.heading,
            d,t.yaw,rpm,rho,mustang.sim.gravity,air,true)
        assert(pose.ok)
        var v = M.scale(M.q_rotate(M.q_conj(pose.state.slice(6,10)),air),-1.)
        var target = Prop.steady_rpm(0.,M.dot(v,Prop.axis(prop)),prop,rho,charge)
        print("GP4 RPM ",rpm," delta ",target-rpm," pose ",pose.residual)
        rpm = target
    mustang.free()
    var full = []
    for brake in [1.,.1,0.]:
        var s = airplane("sebart_avanti_s_a200")
        s.input_enabled = true
        assert(s.set_field(field))
        assert(s.reset_on_runway(spot.north,spot.east,spot.heading))
        var sim = s.sim
        sim.set_paused(false)
        assert(s.set_wheel_brake(brake))
        s.commands.throttle = .2
        sim.inputs = s._inputs()
        s.input_enabled = false
        var east = sim.state[1]
        var same = true
        for tick in 1200:
            assert(s._session_after_input())
            sim.step()
            assert(sim.fault_reason.is_empty())
            var sample = var_to_bytes([sim.state,sim.aux,sim.continuous])
            if brake == 1.: full.append(sample)
            elif sample != full[tick]: same = false
        print("WH4 brake ",brake," east m ",sim.state[1]-east," matches full ",same)
        s.free()
    var q = Quad.new()
    root.add_child(q)
    assert(q.prepare({}, {start="pad",throttle_policy="absolute",crash_model="graded"}))
    assert(q.resume())
    var p = FC.neutral_input()
    assert(q.tick_once(p))
    p[FC.IN_ARM] = 1
    assert(q.tick_once(p))
    p[FC.IN_THROTTLE] = .3
    var thrust_work = 0.
    var shaft_work = 0.
    var drag = 0.
    var initial = []
    for n in range(1,721):
        assert(q.tick_once(p) and q.crash.is_empty() and q.fault_reason.is_empty())
        if n < 480: continue
        var x = q.sim.state
        var y = q.sim.continuous
        var dt = (.5 if n in [480,720] else 1.)/240.
        var spin = 0.
        for j in 4:
            spin += .5*q.plant._rotor_inertia[j]*y[j]**2
            thrust_work += dt*q.plant._k_t*y[j]**2*(-x[5])
            shaft_work += dt*q.plant._k_q*y[j]**3
        drag += dt*.5*1.225*.02*absf(x[5])**3
        var body = .545*(.5*(x[3]**2+x[4]**2+x[5]**2)-9.80665*x[2])
        if n == 480: initial = [y[5],body,spin]
        if n == 720:
            print("D1 J thrust ",thrust_work," shaft ",shaft_work," terminal ",y[5]-initial[0],
                " body gain ",body-initial[1]," axial drag ",drag," spin change ",spin-initial[2])
    q.free()
    quit()

func airplane(id):
    var s = Flight.new()
    s.setup_stage_backend("gdscript_reference")
    s.input_enabled = false
    s.setup("res://data/aircraft/"+id+".json")
    root.add_child(s)
    return s
```

</details>

### Earlier verification baseline

**100 of 101 distinct repository test scripts passed. The only strict failure was FW5.** In strict mode the [Ugly Stick yaw comparison](../app/tests/test_yaw_damping.gd#L147-L169) reported 19 checks, one failed. With `-- --allow-known-r02-yaw-alpha11` it reported zero failed and one pending. Keep FW5 visible. A passing test can also encode a known refusal, as with [rotor startup](../app/tests/test_heli_rotor_refusal.gd#L122) and [electric coupling](../app/tests/test_electric_session.gd#L57-L68).

- **Earlier evidence** — Verified all 218 checksum entries in the supplied physics audit kit. Re-ran all 44 earlier GDScript probes. Of these, 42 matched after excluding engine banners, blank lines, runner footers and transient object identifiers. Only the two lake probes changed. All 44 completed, including probes deliberately exercising refusals. The steep-roll check was additional.
- **Ground control added here** — At 240 Hz, start the unpowered MT8 at 0.001 m/s and integrate for 0.25 s. Hold friction at 0.595. Compare rolling multipliers 0 and 7.5, brake released and held. With 7.5 and the brake released the minimum wheel rate was −0.0705 rad/s. The old zero-rolling control also changed friction. This new comparison isolates one variable and shows that braking is unnecessary for the energy increase.
- **Runtime** — Linux x86-64, project-pinned Godot 4.8-beta2, headless, GDScript reference, 240 Hz unless specified. Earlier direct runs used 4.7.2. Isolated projects used the reviewed scripts, project fixtures and required imported assets. The application configuration was reduced for headless checks. Missing assets and test fixtures were restored from the reviewed revision before counting final runs. Each repository script counts once. The original 76 are included. The added electric-session check also passed, including its expected refusal. This selection does not cover the whole release suite or optional external oracles.
- **Native scope** — Nine comparison outputs from the standalone C++ and Python checks matched the earlier logs byte for byte. The rotor harness supplied an empty lake context to the revised skid API. No production source was edited. These checks do not qualify the packaged native extension, a rendered build, real controllers or flight realism against measured RC data.

### Run the most useful project checks

From the repository root, after importing the app with the pinned editor, set `GODOT` to that executable. The loop uses the [checked runner](../tools/godot/run_checked.py). It returns failure when a script fails, including the open yaw comparison. The maneuver recipes above specify the additional cases to turn into regressions. The original external kit is separate. Both replay scripts are embedded above.

```bash
status=0
for name in lake_surface lake_session helicopter_lake_context airship_flight_log \
            mr_controlled_plant heli_session heli_rotor_refusal electric_session \
            launch_trim_async retractable_gear_ground rcv_vehicle_dynamics yaw_damping
do
  python3 tools/godot/run_checked.py --label "physics-$name" --timeout 410 -- \
    "$GODOT" --headless --path app --audio-driver Dummy \
    --script "res://tests/test_${name}.gd" || status=1
done
exit "$status"
```

**Close an issue when** the failing maneuver and its controls pass on the intended backend, the replay or checkpoint preserves the corrected event, and any changed model assumptions are explicit. For calibration questions, retain the matched physical measurement and uncertainty with the result.

<details>
<summary>All 101 repository scripts in the verification count</summary>

Each name below expands to <code>app/tests/test_NAME.gd</code>.

```text
aero aero_continuity air_data air_density aircraft_data aircraft_ground_dynamics
aircraft_ground_impulse aircraft_ground_stage aircraft_ground_traction
aircraft_ground_unloaded airship_dynamics airship_flight_log airship_session atmosphere
atmosphere_column battery_pack_ecm control_surfaces controller_edge_continuity
controller_pause_recovery controller_recovery_focus controller_verifier_loss electric_motor
electric_session electric_stop failure_session fuel_properties gear_damage ground_contact
ground_effect ground_surfaces ground_traction hand_launch heli_aerodynamic_stage heli_airframe
heli_coupling heli_disc_normal_audit heli_drive heli_dynamic_inflow heli_electronics
heli_flight heli_impact_detector heli_inflow heli_main_rotor heli_rotor_domain
heli_rotor_refusal heli_session heli_skid_bristles heli_state_audit heli_swash heli_tail_rotor
helicopter_lake_context integrator lake_collision lake_ground_contact lake_session
lake_surface launch_trim_async mass_inventory menu_trim_prepare mr_allocator
mr_controlled_plant mr_data mr_electric_bus mr_frame_obstacle_contact mr_graded_crashes
mr_input mr_pack_charge mr_rates mr_rotor_strike_slope mr_sample_rate mr_session mr_turtle
nitro_dynamics prop_strike prop_strike_coasting propulsion rcv_input rcv_obstacle_contacts
rcv_passivity rcv_suspension rcv_vehicle_dynamics retractable_gear retractable_gear_ground
rigid_body rudder_authority spatial_propulsion_flow strip_induced swirl_torque
traction_capacity turbine wash_profile water_checkpoint wheel_coupling
wheel_coupling_transport wheel_geometry wind_aircraft_flow wind_field wind_turbulence
wing_polar wing_reverse_flow yaw_damping
```

</details>
