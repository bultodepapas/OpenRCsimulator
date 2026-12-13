# OpenRC Simulator physics audit · 13 December 2026

**Start with the two yaw defects and the Extra’s power-off pause.** One extra tick of right rudder can send the X-Cell left during spool-up. The ION R5 keeps turning with the stick centered after a throttle cut. The Extra 300 EP can pause when the pilot rolls with a stopped propeller. All three reproduced on the reviewed build.

[Reviewed main @ cf96238a](https://github.com/bultodepapas/OpenRCsimulator/tree/cf96238a9d9afb250fcde4867e59e952ec1f3464) · [Changes since 1a9c2ea3](https://github.com/bultodepapas/OpenRCsimulator/compare/1a9c2ea3ef9470c8c6e069a1cfc4713e1e917453...cf96238a9d9afb250fcde4867e59e952ec1f3464) · 118 commits, 509 changed paths. Three independent reviewers traced aircraft, ground vehicles and rotorcraft through their active code paths. The results below combine all three earlier physics rounds. SUR-01 appeared in two chapters and counts once.

| Disposition | IDs | Decision |
|---|---:|---|
| Fixed¹ | 1 | Close the original CT3 level approaches. Keep the steep-roll geometry question separate. |
| P1 | 14 | Reproducible issues affecting control, continuity, collisions or energy. Address in the order below. |
| P2 | 19 | Reproducible issues with narrower conditions, smaller effects or diagnostic consequences. |
| Model | 15 | Explicit simplifications, legacy behavior or scope decisions. Agree on the expected behavior before changing physics. |
| Validate | 5 | Missing physical measurements, ambiguous specification or an unproven failure. Keep the test open. |
| **Total** | **54** | **33 actionable issues, 20 modeling or validation decisions and one bounded fix.** |

[Repairs and evidence](#what-changed) · [Work order](#work-order) · [Aircraft](#fixed-wing-aircraft-and-radio-controls) · [Helicopter](#x-cell-60-helicopter) · [Quad](#ion-r5-quad) · [Airship](#airship) · [Trucks](#bisonte-mt8-and-monster-car-2) · [Airfield](#shared-airfield-wheels-and-water) · [Weather and propulsion](#weather-propulsion-and-fuel) · [Verification](#verification)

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
| 2 · Keep sessions running | FW1, WN1, EL1, H4 | Finish the stopped-propeller roll, reach water before a weather fault, recover both valid Porter trims and handle the low-speed rotor gap explicitly. Retain rollback outside the supported domain. |
| 3 · Contact order and coverage | H1, H2, GP2, CT1, CT2 | Use the correct closing direction and bounded energy. Resolve lock versus touchdown consistently. Catch intersecting mast passes while preserving clear passes. |
| 4 · Energy consistency | TRK-01, D1 | Bound the passive landing against refined steps. Close the steady climb power balance before changing gains or vehicle feel. |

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
| Great Planes Extra 300S .60 | Powered flare and airborne restart | FW3, SS1 |
| Extra 300 EP | Roll after the propeller stops | FW1, EL2 |
| Guaro3d Twin Porter RC | Hot-and-high start with each supply | EL1, EL2. A single effective source cannot provide motor-out asymmetry. |
| P-51D Mustang | Pull through stall, then land just before gear lock | AR1, GP2, FW2–3, WH1 |
| F4U Corsair | Compare powered and idle flare, then fold at rest | FW2–3, GP1, SS2, WH1 |
| Vantage Jet (Avanti S) | Flap transition, receiver loss and downlock | AR2, RC1, GP2, FL1 |
| Turbo Lumber Evolution | Timed takeoff and broadside force | AR3, EL2. Check the current flaps-up installation. |
| MoonRunner X99 | Diagonal elevons, windy throw and lake entry | FW4, GP3, EL1–2, WN1 |
| X-Cell .60 Trainer | Spool-up on skids, rotor contact and matched landings | FC3, H1–5, CT3. Keep experimental HX-700 qualification separate. |
| ION R5 (FPV5 x1) | Throttle chop, steep recovery and powered climb | FC1–2, D1–2, EL4, CT3 |
| RC blimp, 5 m | Reverse drift, close approach and depleted restart | BL1–3, CT4, EL3 |
| Bisonte MT8 | Passive drop, crawl to rest and tabletop departure | TRK-01–04, TRK-06, VD2–3 |
| MONSTER CAR 2 | Overlapping brake keys and mast impact | VD1–3, TRK-05, CT2 |

The tables below give each ID one disposition. Follow the links in the first column to the implementation, data or regression test. “Model” includes intentional limits that are visible to the pilot. “Validate” calls for a specific comparison before changing behavior.

## Fixed-wing aircraft and radio controls

| ID and source | Status | Current behavior | Next check or correction |
|---|---|---|---|
| [FW1](../app/sim/flight_session.gd#L6100-L6115) · [native](../research/native-kernel/src/nk_electric_coupling.hpp#L61-L79) · [test](../app/tests/test_electric_session.gd#L57-L68) | P1 | **Extra 300 EP · stopped propeller.** Full right roll in a power-off glide rejects tick 1,472. The shaft solver refuses reverse motion and rolls back to 1,471. A test explicitly expects refusal. | Model signed spin or a bounded physical brake. Keep rollback for invalid input. Require uninterrupted rolls in both directions and consistent shaft and body momentum. |
| [FW2](../app/physics/propulsion.gd#L585-L619) · [flow](../app/physics/wind_aircraft_flow.gd#L329-L345) · [test](../app/tests/test_spatial_propulsion_flow.gd#L127-L149) | Model | **P-51D and F4U · propeller inflow.** Changing from uniform air to an equivalent spatial field adds rotational velocity at the hub. The legacy rule has a regression test. | Compute one hub velocity for all consumers. Compare both providers at zero and nonzero rates and version any replay change. |
| [FW3](../app/physics/aero.gd#L646-L659) · [dynamics](../app/physics/dynamics.gd#L108-L134) · [slipstream](../app/physics/slipstream.gd#L114-L118) | P2 | **Mustang, Corsair and glow Extra · powered flare.** The baseline tail sees ground-adjusted wing downwash. The propeller-wash increment uses the unscaled source. Prescribed-wake comparisons expose the difference. | Share each stage’s effective downwash without advancing the lag twice. Compare powered and idle passes at 0.2 and 2 spans. |
| [FW4](../app/sim/flight_session.gd#L6942-L6946) · [control surfaces](../app/physics/control_surfaces.gd#L38-L53) · [data](../app/data/aircraft/moonrunner_x99.json#L692-L717) | Validate | **MoonRunner X99 · elevon travel.** Rate limits apply before mixing. A diagonal command reaches 26.76° in 12 ticks. A 75 ms rating per panel would require 18 ticks. | Confirm what the servo rating measures. If per panel, rate-limit mixed targets and test reversals and diagonal stops. |
| [FW5](../app/tests/test_yaw_damping.gd#L147-L165) · [suite](../app/test.sh#L576-L581) | Validate | **Ugly Stick .61 · yaw damping.** At 11° the simplified comparison misses by 7.573% against a 7% limit. The independent derivative of the implemented law converges. The suite exception still applies. | Keep the strict failure visible. Compare matched yaw-decay data and the complete law before changing coefficients or limits. |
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

## ION R5 quad

| ID and source | Status | Current behavior | Next check or correction |
|---|---|---|---|
| [FC1](../app/physics/multirotor/flight_controller.gd#L365-L396) · [test](../app/tests/test_mr_controlled_plant.gd#L223-L255) | P1 | **Yaw after throttle cut.** At 5% throttle, stored yaw torque remains applied while its correction freezes. Between one and two seconds after release the quad turns another 28.09°. At 5.0001% the change is −0.042°. | Allow the bias to unwind when armed and authority drops. Preserve disarm handling. Gate both yaw signs and no-pulse controls. |
| [FC2](../app/physics/multirotor/flight_controller.gd#L450-L453) | Model | **Angle-mode limit.** The configured 55° scales roll and pitch separately. Full diagonals command 70.79° total tilt before transient overshoot. | Choose a total tilt cone or display the per-axis interpretation. Test all four diagonals and log requested and achieved tilt separately. |
| [D1](../app/physics/multirotor/controlled_plant.gd#L441-L467) · [plant](../app/physics/multirotor/controlled_plant.gd#L383-L388) | P1 | **Climb power.** At 30 m/s steady climb in a component test, thrust times speed is 491 W versus 277 W at the shafts and 381 W at the pack. Healthy propeller coefficients omit inflow dependence. | Fit thrust and torque together over axial inflow and density. Gate steady useful power against shaft power before tuning control gains. |
| [D2](../app/physics/multirotor/flight_controller.gd#L450-L475) · [test](../app/tests/test_mr_controlled_plant.gd#L193-L207) | P2 | **Steep recovery.** At 90° bank, crossing the 0.2 horizontal nose projection changes the heading estimate by 90°. The rate command jumps even for a tiny pitch step. | Use continuous thrust-direction recovery and define the inverted case. Cross both ways at multiple bank angles and compare requested rates. |
| [EL4](../app/physics/multirotor/controlled_plant.gd#L478-L487) · [plant](../app/physics/multirotor/controlled_plant.gd#L784-L790) · [electric battery step](../app/physics/electric_battery_step.gd#L80-L96) | P2 | **Final battery tick.** A staged near-empty pack supplies 10.567 J against 9.013 J available. The subsequent cutoff latch works. | Limit the powered fraction of the last tick and verify the electrical energy ledger and passive coast at several residual charges. |

## Airship

| ID and source | Status | Current behavior | Next check or correction |
|---|---|---|---|
| [BL1](../app/physics/airship/airship_dynamics.gd#L158-L174) · [test](../app/tests/test_airship_dynamics.gd#L284-L299) | P2 | **Passive fins in reverse.** Neutral fins contribute +0.711 W while total aerodynamics dissipate 4.605 W. Whole-body coast-down masks this local sign error. | Resolve each fin against local flow. Require nonpositive passive work over a complete incidence sweep. |
| [BL2](../app/sim/airship/session.gd#L148-L175) · [forces](../app/physics/airship/airship_dynamics.gd#L81-L97) | Model | **Altitude response.** The session takes one release density and one wind vector. Buoyancy stays tied to the original density. The altitude comparison is a sensitivity test. | Document the short-flight assumption or update buoyancy, drag and added mass together while conserving gas and ballast. |
| [BL3](../app/sim/airship/session.gd#L313-L329) · [session](../app/sim/airship/session.gd#L356-L385) · [test](../app/tests/test_airship_flight_log.gd#L207-L229) | Validate | **Contact between endpoints.** Restoring the wave clock works. Ground and water decisions still use accepted endpoints. The review found no demonstrated missed impact here. | Vary contact phase and propeller vector angle against a fine-step reference. Add a sweep only if the discrepancy warrants one. |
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

## Verification

**100 of 101 distinct repository test scripts passed. The only strict failure was FW5.** In strict mode the [Ugly Stick yaw comparison](../app/tests/test_yaw_damping.gd#L147-L169) reported 19 checks, one failed. With `-- --allow-known-r02-yaw-alpha11` it reported zero failed and one pending. Keep FW5 visible. A passing test can also encode a known refusal, as with [rotor startup](../app/tests/test_heli_rotor_refusal.gd#L122) and [electric coupling](../app/tests/test_electric_session.gd#L57-L68).

- **Earlier evidence** — Verified all 218 checksum entries in the supplied physics audit kit. Re-ran all 44 earlier GDScript probes. Of these, 42 matched after excluding engine banners, blank lines, runner footers and transient object identifiers. Only the two lake probes changed. All 44 completed, including probes deliberately exercising refusals. The steep-roll check was additional.
- **Ground control added here** — At 240 Hz, start the unpowered MT8 at 0.001 m/s and integrate for 0.25 s. Hold friction at 0.595. Compare rolling multipliers 0 and 7.5, brake released and held. With 7.5 and the brake released the minimum wheel rate was −0.0705 rad/s. The old zero-rolling control also changed friction. This new comparison isolates one variable and shows that braking is unnecessary for the energy increase.
- **Runtime** — Linux x86-64, project-pinned Godot 4.8-beta2, headless, GDScript reference, 240 Hz unless specified. Earlier direct runs used 4.7.2. Isolated projects used the reviewed scripts, project fixtures and required imported assets. The application configuration was reduced for headless checks. Missing assets and test fixtures were restored from the reviewed revision before counting final runs. Each repository script counts once. The original 76 are included. The added electric-session check also passed, including its expected refusal. This selection does not cover the whole release suite or optional external oracles.
- **Native scope** — Nine comparison outputs from the standalone C++ and Python checks matched the earlier logs byte for byte. The rotor harness supplied an empty lake context to the revised skid API. No production source was edited. These checks do not qualify the packaged native extension, a rendered build, real controllers or flight realism against measured RC data.

### Run the most useful project checks

From the repository root, after importing the app with the pinned editor, set `GODOT` to that executable. The loop uses the [checked runner](../tools/godot/run_checked.py). It returns failure when a script fails, including the open yaw comparison. The maneuver recipes above specify the additional cases to turn into regressions. The external probe harnesses are outside this documentation-only change.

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
