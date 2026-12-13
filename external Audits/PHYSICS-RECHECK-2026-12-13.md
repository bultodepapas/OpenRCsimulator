# OpenRC Simulator physics audit · 13 December 2026

**Fourteen additional findings bring the audit to 68.** The [fourth pass](#fourth-pass) adds three priority regressions, ten narrower defects and one measured optimization opportunity. Keep the earlier X-Cell startup yaw, ION R5 throttle-cut drift and Extra 300 EP power-off pause at the front of the repair queue.

[Tested code @ cf96238a](https://github.com/bultodepapas/OpenRCsimulator/tree/cf96238a9d9afb250fcde4867e59e952ec1f3464) · [Changes since 1a9c2ea3](https://github.com/bultodepapas/OpenRCsimulator/compare/1a9c2ea3ef9470c8c6e069a1cfc4713e1e917453...cf96238a9d9afb250fcde4867e59e952ec1f3464) · 118 commits, 509 changed paths. Three independent reviewers traced aircraft, ground vehicles and rotorcraft through their active code paths. SUR-01 appeared in two chapters and counts once. The fourth pass used the same vehicle code on [the report branch](https://github.com/bultodepapas/OpenRCsimulator/commit/e734815ab5753610a6355efa11ff7b3e252cb459). A [comparison with main at 07cbecdc](https://github.com/bultodepapas/OpenRCsimulator/compare/cf96238a9d9afb250fcde4867e59e952ec1f3464...07cbecdc7e269ed7c1dcccd781448ae8af24b5a6) found six later commits with no changes under `app/physics` or `app/sim`. This check covers the vehicle paths in this report. The newer scenery changes were outside the test build.

| Disposition | IDs | Decision |
|---|---:|---|
| Fixed¹ | 1 | Close the original CT3 level approaches. Keep the steep-roll geometry question separate. |
| P1 | 17 | Reproducible issues affecting control, continuity, collisions or energy. Address in the order below. |
| P2 | 29 | Reproducible issues with narrower conditions, smaller effects or diagnostic consequences. |
| Model | 15 | Explicit simplifications, legacy behavior or scope decisions. Agree on the expected behavior before changing physics. |
| Validate | 5 | Missing physical measurements, ambiguous specification or an unproven failure. Keep the test open. |
| Perf | 1 | Reduce redundant lake queries and measure the result on target hardware. |
| **Total** | **68** | **46 actionable issues, 20 modeling or validation decisions, one optimization opportunity and one bounded fix.** |

[Repairs and evidence](#what-changed) · [Work order](#work-order) · [Aircraft](#fixed-wing-aircraft-and-radio-controls) · [Helicopter](#x-cell-60-helicopter) · [Quad](#ion-r5-quad) · [Airship](#airship) · [Trucks](#bisonte-mt8-and-monster-car-2) · [Airfield](#shared-airfield-wheels-and-water) · [Weather and propulsion](#weather-propulsion-and-fuel) · [Verification](#verification)

## Fourth pass

**Three new issues deserve immediate regression tests.** All three reproduced twice with the same standalone script. They expose faults that survive the usual checks of a saved state, a single landing speed or an impact against one obstacle.

| ID | Change only this input | Observed result | A passing correction must show |
|---|---|---|---|
| FL3 · Vantage Jet | Restore 25% fuel into a session previously trimmed at 100%, then reset | Pitch rate at 0.5 s is +8.398°/s versus +0.0029°/s for a direct start. Reversing the fills gives −6.245°/s versus +0.0024°/s. | Identical launch equilibrium for identical selected fuel, regardless of the previous session. |
| D3 · ION R5 | Start a level, unpowered 14.99 m/s descent with 62.49858 or 62.50058 mm foot clearance | The first bounces at tick 1. The second crashes at tick 2. A larger 0.2 mm separation around the same boundary reproduces the split. | Resolve impact at the first touch. The decision should agree for equal physical impacts on either side of a tick. |
| TRK-07 · MONSTER CAR 2 | Rev for 14 ticks with the clutch open during a bumper strike | The same motion produces 4.68% versus 2.43% body damage. Only one run records a scuff. | Identical solid-contact damage and drive reduction for identical body and wall-load histories. |

**Other new IDs** — Fixed wing FW6–8, helicopter H6, quad D4–5, airship BL4–5 and trucks TRK-08–10. Each is integrated into its vehicle table. [Reproduce the three priority cases](#reproduce-the-three-priority-cases) · [Controls and timing](#fourth-pass-controls)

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

Each row below can start as a failing test. Keep its control case alongside the fix. Record the first differing tick, command, actual actuator state, rejected stage or event, and backend.

| Order | IDs | Acceptance test |
|---|---|---|
| 1 · Control response | FC3, FC1, VD1 | Remove the yaw discontinuities without weakening airborne heading hold or disarm. Make all documented nitro brake keys agree while accelerating. |
| 2 · Keep sessions running | FW1, WN1, EL1, H4, FL3 | Match trim after a fuel restore. Finish the stopped-propeller roll, reach water before a weather fault, recover both valid Porter trims and handle the low-speed rotor gap explicitly. Retain rollback outside the supported domain. |
| 3 · Contact order and coverage | H1, H2, GP2, CT1, CT2, D3 | Resolve first-touch speed before damping. Use the correct closing direction and bounded energy. Resolve lock versus touchdown consistently. Catch intersecting mast passes while preserving clear passes. |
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
| Ugly Stick .61 | Rudder doublet at 11°, then climb into the weather limit | FW5, WN1. The base engine prescribes RPM with lag. |
| Ugly Stick 6S | Pass a light mast, then apply power near the ground | CT1, WN2, EL2. Check low-speed tail authority. |
| Great Planes Extra 300S .60 | Powered flare and airborne restart | FW3, FW6–8, FL3, SS1 |
| Extra 300 EP | Roll after the propeller stops | FW1, EL2 |
| Guaro3d Twin Porter RC | Hot-and-high start with each supply | EL1, EL2. A single effective source cannot provide motor-out asymmetry. |
| P-51D Mustang | Pull through stall, then land just before gear lock | AR1, GP2, FW2–3, FW8, FL3, WH1 |
| F4U Corsair | Compare powered and idle flare, then fold at rest | FW2–3, GP1, SS2, FW8, FL3, WH1 |
| Vantage Jet (Avanti S) | Flap transition, receiver loss and downlock | AR2, RC1, GP2, FL1, FL3, FW8 |
| Turbo Lumber Evolution | Timed takeoff and broadside force | AR3, EL2. Check the current flaps-up installation. |
| MoonRunner X99 | Diagonal elevons, windy throw and lake entry | FW4, GP3, EL1–2, WN1 |
| X-Cell .60 Trainer | Spool-up on skids, rotor contact and matched landings | FC3, H1–6, CT3. Keep experimental HX-700 qualification separate. |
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
| [AR1](../app/physics/aero.gd#L324-L340) · [aero](../app/physics/aero.gd#L495-L528) · [L697](../app/physics/aero.gd#L697-L706) | Validate | **P-51D · roll near stall.** At 200 ms after crossing 14.5° incidence, roll rates for right, neutral and left inputs are about +28, +171 and +133°/s. All three roll right. The relative response reverses. | Repeat pulls and recoveries from identical states. Log achieved aileron angles, strip separation and roll acceleration. Compare against flight data. |
| [AR2](../app/physics/aero.gd#L529-L549) · [session](../app/sim/flight_session.gd#L6897-L6904) · [test](../app/tests/test_flap_mix_ownership.gd#L44-L63) | Validate | **Vantage Jet (Avanti S) · flaps.** At 50° flap, adding the prescribed elevator mix shifts the sampled lift peak from 24.5° to 16.3° incidence. This sweep does not establish trimmed stall speed. | Measure trim, actual surface travel and first local lift loss in clean, takeoff and landing configurations. |
| [AR3](../app/physics/aero.gd#L681-L694) · [aero](../app/physics/aero.gd#L571-L589) · [test](../app/tests/test_body_side_force.gd#L1-L5) | Model | **Both stock Stiks, Mustang, Vantage Jet and Turbo Lumber · side force.** In a pure broadside flow at zero rates, these installations omit the optional body term and rely on vertical surfaces. | Measure side area, force center and yaw decay in both directions before fitting fuselage coefficients. |
| [RC1](../app/failures/runtime.gd#L152-L160) · [session](../app/sim/flight_session.gd#L6897-L6911) · [L6979](../app/sim/flight_session.gd#L6979-L6987) · [L5791](../app/sim/flight_session.gd#L5791-L5795) | P2 | **Vantage Jet · simulated receiver loss.** Failure overrides four channels. With seed 9 and radio loss only, new flap and gear commands get through. Brake demand is also live. The airborne trial cannot measure braking force. | Specify hold or failsafe targets for every channel. Record raw inputs separately. Test deployment, touchdown and recovery. |
| [GP1](../app/physics/aircraft_contact_contract.gd#L167-L173) · [prop break](../app/render/crash/prop_break.gd#L1-L4) · [session](../app/sim/flight_session.gd#L3516-L3525) | Model | **Mustang, Corsair and MoonRunner · propeller strike.** Three post-strike traces matched an intact timed engine cut for 50 steps. Broken blades are visual and the shaft keeps its original properties. | Disclose intact coast-down. If modeling damage, compare residual thrust, imbalance, inertia and subsequent contacts. |
| [GP2](../app/sim/flight_session.gd#L6979-L6985) · [step](../app/sim/simulation.gd#L34-L37) · [retractable gear](../app/physics/retractable_gear.gd#L44-L63) | P1 | **Mustang and Vantage Jet · downlock.** With 1 mm of clearance and 4.167 ms left to lock, both continue at 240 Hz and crash at 480 and 960 Hz. The actuator publishes its end pose for the whole step. | Order first touch and lock within the tick. Test earlier, later and simultaneous arrival across step sizes. |
| [GP3](../app/sim/flight_session.gd#L5014-L5032) · [test](../app/tests/test_hand_launch.gd#L109-L126) | P2 | **MoonRunner · hand launch.** The uniform-wind launch solve uses ground velocity for initial shaft speed. At 15 m/s wind the finite pack starts about 57 RPM low. Speed differs by just 0.005 m/s after 0.1 s. | Keep the intended 6.5 m/s ground-relative throw. Initialize torque from hub airspeed and test both supplies with reversed wind. |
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

## ION R5 quad

| ID and source | Status | Current behavior | Next check or correction |
|---|---|---|---|
| [FC1](../app/physics/multirotor/flight_controller.gd#L365-L396) · [test](../app/tests/test_mr_controlled_plant.gd#L223-L255) | P1 | **Yaw after throttle cut.** At 5% throttle, stored yaw torque remains applied while its correction freezes. Between one and two seconds after release the quad turns another 28.09°. At 5.0001% the change is −0.042°. | Allow the bias to unwind when armed and authority drops. Preserve disarm handling. Gate both yaw signs and no-pulse controls. |
| [FC2](../app/physics/multirotor/flight_controller.gd#L450-L453) | Model | **Angle-mode limit.** The configured 55° scales roll and pitch separately. Full diagonals command 70.79° total tilt before transient overshoot. | Choose a total tilt cone or display the per-axis interpretation. Test all four diagonals and log requested and achieved tilt separately. |
| [D1](../app/physics/multirotor/controlled_plant.gd#L441-L467) · [plant](../app/physics/multirotor/controlled_plant.gd#L383-L388) | P1 | **Climb power.** At 30 m/s steady climb in a component test, thrust times speed is 491 W versus 277 W at the shafts and 381 W at the pack. Healthy propeller coefficients omit inflow dependence. | Fit thrust and torque together over axial inflow and density. Gate steady useful power against shaft power before tuning control gains. |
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
| [SUR-01](../app/physics/ground_surfaces.gd#L64) · [terrain](../app/physics/ground_terrain.gd#L266) · [wheels](../app/physics/ground_wheels.gd#L110) · [course](../app/physics/ground_vehicle/airfield_course.gd#L278) · [L75](../app/physics/ground_terrain.gd#L75) | P2 | **Airfield · surface coefficients.** A rotorpad setting of 0.5 both flattens relief and scales rolling resistance on the aircraft and truck paths. The rough-to-pad ratio of 15 measures a coefficient, not stopping distance. | Use independent relief and resistance fields. The profiled sampler already exists. Compare coast-down and yaw at each boundary and preserve surface precedence. |
| [WH1](../app/physics/ground_wheels.gd#L147) · [wheels](../app/physics/ground_wheels.gd#L165) · [native](../research/native-kernel/src/nk_wheels.hpp#L212) · [test](../app/tests/test_wheel_coupling.gd#L254) | P2 | **Warbirds and Vantage Jet · wheel brakes.** Unloaded wheels lose brake action in the session even with demand present. A separate coupled test covers free-axle braking. | Confirm any airborne interlock. Otherwise test dissipative spin-down with zero external tire force through liftoff and recontact on both implementations. |
| [WH2](../app/sim/flight_session.gd#L7041) · [ground effect](../app/physics/ground_effect.gd#L72) · [test](../app/tests/test_ground_effect.gd#L280) | Model | **Ground effect across slopes.** Wing strips account for bank but share one terrain elevation under the aircraft. The handling impact across a track edge is unmeasured. | Compare strip-local heights and roll moments with a flat control and a level wing over an edge. Preserve inactivity at altitude. |
| [WH3](../app/sim/flight_session.gd#L7394) · [data](../app/data/ground/wheel_profiles.json#L104) · [L138](../app/data/ground/wheel_profiles.json#L138) · [session](../app/sim/flight_session.gd#L7262) | P2 | **Wheel metadata.** Trace text calls retractable taildraggers nose-steered tricycles. A synthetic braked fixed-gear profile can retain a brakes-off description. This affects interpretation of logs. | Generate text from wheel roles and compare against structured fields for the two warbirds, jet and fixed-gear controls. Check frozen hashes. |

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

### Earlier verification baseline

**100 of 101 distinct repository test scripts passed. The only strict failure was FW5.** In strict mode the [Ugly Stick yaw comparison](../app/tests/test_yaw_damping.gd#L147-L169) reported 19 checks, one failed. With `-- --allow-known-r02-yaw-alpha11` it reported zero failed and one pending. Keep FW5 visible. A passing test can also encode a known refusal, as with [rotor startup](../app/tests/test_heli_rotor_refusal.gd#L122) and [electric coupling](../app/tests/test_electric_session.gd#L57-L68).

- **Earlier evidence** — Verified all 218 checksum entries in the supplied physics audit kit. Re-ran all 44 earlier GDScript probes. Of these, 42 matched after excluding engine banners, blank lines, runner footers and transient object identifiers. Only the two lake probes changed. All 44 completed, including probes deliberately exercising refusals. The steep-roll check was additional.
- **Ground control added here** — At 240 Hz, start the unpowered MT8 at 0.001 m/s and integrate for 0.25 s. Hold friction at 0.595. Compare rolling multipliers 0 and 7.5, brake released and held. With 7.5 and the brake released the minimum wheel rate was −0.0705 rad/s. The old zero-rolling control also changed friction. This new comparison isolates one variable and shows that braking is unnecessary for the energy increase.
- **Runtime** — Linux x86-64, project-pinned Godot 4.8-beta2, headless, GDScript reference, 240 Hz unless specified. Earlier direct runs used 4.7.2. Isolated projects used the reviewed scripts, project fixtures and required imported assets. The application configuration was reduced for headless checks. Missing assets and test fixtures were restored from the reviewed revision before counting final runs. Each repository script counts once. The original 76 are included. The added electric-session check also passed, including its expected refusal. This selection does not cover the whole release suite or optional external oracles.
- **Native scope** — Nine comparison outputs from the standalone C++ and Python checks matched the earlier logs byte for byte. The rotor harness supplied an empty lake context to the revised skid API. No production source was edited. These checks do not qualify the packaged native extension, a rendered build, real controllers or flight realism against measured RC data.

### Run the most useful project checks

From the repository root, after importing the app with the pinned editor, set `GODOT` to that executable. The loop uses the [checked runner](../tools/godot/run_checked.py). It returns failure when a script fails, including the open yaw comparison. The maneuver recipes above specify the additional cases to turn into regressions. The original external kit is separate. The three new priority cases are embedded above.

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
