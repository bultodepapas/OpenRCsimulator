# AI aerotow for the Soaring Trainer and Minuet 42

**Proposal · SG-07–10, SG-12–15 and SG-17 · 27 December 2026.** The player flies the glider from the first tick. The game flies the tug. A single press opens the glider release. Both aircraft keep flying. This chapter specifies the first mission and the experiments needed to offer it. The [master milestones](../glider-soaring.md#milestones-and-dependencies) and [acceptance matrix](04-acceptance-and-delivery.md#12-select-gates-for-the-declared-milestone-and-claim) still govern delivery.

## 1. What the pilot experiences

Add **4 · AI aerotow** alongside the [three solo lessons](README.md#fly-the-trainer) in the paused trainer scene. Show availability and a specific reason for any refusal. Keep the last powered start and solo lessons independent. Offer the same activity in the Minuet research launcher only after its own pair passes. List only qualified combinations of glider, tug, installation, field and weather. The first public label is **Airborne tow · experimental**. Add **Runway tow** separately after SG-12.

| Phase | Player sees and hears | Accepted behavior |
| --- | --- | --- |
| Briefing | Glider and tug names, wind arrow, release binding, intended altitude, circuit direction, recovery area and assistance setting | A prepared pair is paused. Check neutral sticks, release OFF, valid input and clear routes. Space starts or pauses. R rebuilds the entire pair from its recorded start. |
| Tow | The ground camera frames both aircraft. A small pennant marks the glider end. The tug calls “Climbing” and announces each turn before banking. | Follow the path with small corrections. Avoid cutting inside the tug. The AI cannot fly the player's glider. |
| Climb and turn | A compact cue shows relative height, lateral error and “Loaded”, “Slack” or “Taking up”. A separate prompt shows the release binding even during a warning. | The tug eases its climb if speed margin falls. A target-height cue offers release. The pilot can release much earlier, including in a turn or on a slack line. |
| Release | One press of **J** (proposed default) or the assigned transmitter/gamepad control. A short latch sound, “Free flight” and a receding tug follow accepted opening. | No confirmation dialog. No transfer of controls. The player feels the loss of pull, manages pitch and trades tow speed for glide. |
| Recovery | The camera smoothly favors the glider without moving the RC pilot. The tug announces its departure side and enters a visible offset circuit. | The glider has landing priority. The tug stays clear until the glider stops or the exercise ends. Its motor remains audible at its actual distance. |
| Debrief | Release height, TAS, reason, peak line load, slack duration, flight time after release, return and landing result | Show tow, release and landing as separate outcomes. A voluntary early release can be followed by a good landing. |

Keep the regular display readable at 1920×1080 against grass and sky. Provide subtitles, shape plus text, reduced camera motion and a separate inspection view. In assisted practice show an optional position band and projected turn side, never an invisible stabilizer. A clean view hides coaching while retaining status and release access. Confirm that the pilot can distinguish a loaded line, slack and actual separation with sound muted. Use simulation time for line, pennant, latch and sound cues. Derive both endpoints from the same interpolated accepted frame and split interpolation at release.

## 2. Evidence that changes the design

These English-language sources describe different installations. Use the procedure and failure observations as design inputs. The linked video times identify sampled preview frames, without continuous footage or audio analysis. Do not infer tension, acceleration or clearances from the images.

| Source | Design consequence |
| --- | --- |
| [MULTIPLEX EasyGlider 4 manual, English p. 24](https://www.multiplex-rc.de/userdata/filegallery/original/4934_214332-bedienungsanleitung-easyglider-4--de-en-fr-it-es.pdf#page=24) and [aircraft dossier](03-aircraft-and-weather.md#1-first-aircraft-and-tow-pair) | Use a nose release and approximately 20 m as the first trainer line-length hypothesis. The manual names a FunCub pairing. Its numbers do not certify the OpenRC tug or the larger glider. |
| [VARMS guide, tow phase](https://varms.org.au/Members_Area/Doc/VARMS%20Aerotow%20Guide%20Revision%20Date%202023_12_15_v1.03.pdf#page=3) and [Model Airplane News](https://www.modelairplanenews.com/hangar-talk/aerotowing-an-introduction-to-an-rc-team-sport/) | Brief the route, check both releases, take up slack gently, call turns ahead and leave the soaring area after confirmed release. |
| [Model Aviation, Mentor and Cularis](https://library.modelaviation.com/article/aerotowing-made-easy-200910) and [Model Flying New Zealand](https://mfnz.org/members-pilots/special-interest-groups/soaring/aerotow-sig-soaring/) | The first describes a lower tow position. The second describes flying above the prop wash. Sweep relative height, line angle, hook moments and tail clearance for each pair. Avoid teaching a universal vertical offset. |
| [RC Universe pilot discussion](https://www.rcuniverse.com/forum/rc-gliders-sailplanes-slope-soaring-112/6215152-aero-towing.html) and [RCM&E release discussion](https://forums.modelflying.co.uk/index.php?%2Ftopic%2F49636-tug-tow-release%2F=) | Test climbing too steeply into a turn, cutting inside, abrupt reload, a caught wingtip and a release under load. Treat these reports as failure hypotheses. |
| ScaleMeDown [electric foam tow, around 2:55–3:30](https://www.youtube.com/watch?v=Quh3l46X9Fs&t=175s) and [release installation, 1:40–2:12](https://www.youtube.com/watch?v=jAKv4Mnu5B0&t=100s) | The bright marker at the nose makes separation easier to read. Close views of the loop and latch inform the Blender inspection pose. |
| Canberra Model Aircraft Club [ASK-21 onboard sequence, opening minute](https://www.youtube.com/watch?v=R82cn1NREbI&t=5s) and [club description](https://www.cmac.org.au/pix_videos.htm) | Use the runway, wing and horizon to review bank readability and the transition to climb on a large model. Keep the ground view as default. |

## 3. Qualify two installations

Keep the [documented pairing](03-aircraft-and-weather.md#1-first-aircraft-and-tow-pair) as the physical reference. Screen these existing OpenRC aircraft as **estimated engineering candidates**. No stock aircraft gains a tow capability automatically.

| Glider | First tug to screen | Initial search, calm at 1.225 kg/m³ |
| --- | --- | --- |
| [Trainer](../../../app/data/aircraft/glider/glider_trainer.json), 1.80 m, 0.90 kg, no propulsion | [Turbo Lumber](../../../app/data/aircraft/turbo_lumber_evolution.json), 2.19 kg, flaps up, fixed 4S bus | 18, 20 and 22 m line. Test 12–14 m/s in 1 m/s steps. Begin with 13 m/s. |
| [Minuet](../../../app/data/aircraft/glider/minuet_e.json), 4.20 m, 5.50 kg | [Stik Electric 6S](../../../app/data/aircraft/stik_electric_6s.json), 2.60 kg, fixed bus. Require extra scrutiny of acceleration, tow upset and recovery with the heavier follower. | Test 20, 25 and 30 m, 13–16 m/s in 1 m/s steps. Begin with 15 m/s. Screen a larger dedicated high-wing tug if the overlap is inadequate. |

The [six-aircraft comparison](../../../research/glider-soaring/calibration/2026-12-27-soaring.md#fleet-controls) reports 22.06 and 36.83 N static thrust for those tugs. Evaluate actual thrust at tow speed, loaded shaft response, torque, servo travel/rate, voltage model and drag. A fixed bus cannot establish endurance. Bound mission duration explicitly. The [Jensen pilot](../../../app/ai/companions/circuit_controller.gd) supplies a control reference. Its airframe qualification does not transfer. A finite-fuel Mega Stick would also require changing mass and datum calculations.

For a first screening calculation use `Vs = sqrt(2mg / (rho S CLmax))`. The clean, isolated inputs give roughly 6.03 and 8.19 m/s for Trainer and Turbo, 8.00 and 9.03 for Minuet and Stik. At 20° bank a provisional `1.3 Vs / sqrt(cos(bank))` screen gives pair floors of 10.98 and 12.10 m/s. This heuristic omits line-induced loading, wake, asymmetry and control limits. Replace it with the intersection of both installed envelopes. Sweep straight and climbing trims, 0/10/20° bank both ways, 0/1/1.5/2 m/s climb, both hook-height signs, mass/CG uncertainty and throttle reserve. Include release transients. Require a reachable return to glide with actual trim and stick travel. Exclude any point needing unavailable thrust or saturated steady control.

For each point solve both force and moment balances with shared progression, zero steady extension rate, consistent initial line strain and aircraft-specific inflow. Check excess propulsive power against drag work, climb of both masses, changes in kinetic energy and line losses. In a turn each hook follows its own radius. Recheck the fitted controls with free time integration and perturbations. Reject a pair without a connected path from start through turn, release and recovery. Retain failed cases.

### Aircraft and Blender work

Create separate versioned v2 installation data with hook positions in the aircraft datum, local exit cones, moving latch travel, receiver/servo assumptions, mass, CG, inertia and installation identity. A tug fitting on the dorsal centreline near and aft of the CG must clear the fin and tailplane throughout the sweep. Check the trainer nose fitting against the skid and landing contact geometry.

The Minuet spinner occupies the normal nose position. Prototype a reinforced forward belly fitting behind the folded blade envelope or a dedicated pure tow nose. Check the complete cable cone, propeller disk, parked blades, wheel, skid and line path. Use the powered variant only with the shaft stopped, indexed and inhibited for the whole lesson, including after release. Preserve auxiliary battery discharge. Refuse a failed interlock or ambiguous clearance. A pure nose requires a separate inventory and trim. The current [airborne Minuet study](README.md#fly-the-experimental-minuet-42) also needs supported landing geometry and stop detection before M2b.

Use [WP-16 and SC-21](09-blender-modeling.md#4-exit-and-later-installations) for every fitted asset. Bind named towing and receiving sockets to authoritative physical coordinates. Check both sides, plan, belly, aft and close views under pitch, roll and a moving latch. Retain existing control names, paints and quality tiers. An absent socket disables this installation.

## 4. First mission and AI

**First playable target.** Start with both aircraft already in a stable climbing tow in the flat field, clear of the pilot line. Use a design seed of 40 m glider AGL, 80 m release prompt and 1.5 m/s climb. This gives about 27 s to practice. At 13 m/s and 20° bank, the ideal level-turn radius is 47 m and a half turn takes 11.4 s. At 15 m/s the corresponding values are 63 m and 13.2 s. These estimates show why copying one ground path fails. Allow extra room for roll-in, the trailing glider, wind and separation.

Try an outbound leg across the pilot's view, one broad turn away from the pilot, a reciprocal climbing leg and a straight release window. For the trainer, test about 100 m of straight flight on either side of the turn. Fit the full path and protected return volume to the actual field before launch. Announce the turn about two seconds ahead. A missed prompt leads to a bounded extension with a reminder if there is room. Before the last recoverable boundary the tug calls and executes an independent abort release. Do not wait indefinitely for the player.

### Flight controller

Build a dedicated tow profile using [companion observation utilities](../../../app/ai/companions/observation_airdata.gd). The [fleet manager](../../../app/ai/companions/manager.gd) operates separate sessions and rejects spatial weather. Its ordinary circuit controller's nominal 30 m player separation would conflict with close tow. Keep those checks intact. The tug is a member of the coupled model with its own qualified route, clearance and guidance.

- **Guidance.** From the preceding accepted pair, choose a feasible ground track and climb target. Use lookahead, bank-rate limits and wind correction. Protect local TAS and control authority before altitude tracking. Roll out or reduce climb before increasing bank near the lower limit.
- **Control.** Begin at the joint trim settings. Use coordinated rudder, bank and rate feedback, throttle for total energy and pitch to trade speed against climb. Apply the actual control and propulsion dynamics. Limit integrators during saturation. Carry achieved surfaces and engine speed across release, removing tow feed-forward without a step to a new attitude.
- **Tow supervision.** Observe local TAS margins, line angle, length rate, load, relative height, cross-track error, clearance, time and power reserves. With slack, stop tightening the turn and bound the relative speed before reloading. With excess pull or an out-of-position glider, unload gently inside the reachable envelope. Never command a burst of throttle just to straighten a slack rope.
- **Abort.** Evaluate every simulation tick, including ticks between guidance updates. Predict the time to a limit against measured control and release response plus margin. Use warning and recovery bands with hysteresis. An imminent violation preempts timers. If a safe tow cannot continue, open the tug end, announce the reason and preserve glider control. If no admitted continuation exists, record the fault and hold both. Freeze limits per installation from sweeps before judging holdouts.

### After release

1. Keep initial separation increasing, subject to stall and terrain margins. Evaluate straight, left and right departure corridors against the glider's swept reachable volume, wind, pilot exclusion, runway and remaining field. Choose the best clear option with deterministic tie breaking. Re-evaluate if the player turns toward the tug.
2. Reduce tow power smoothly and fly a descending departure only with positive clearance. Enter an offset racetrack outside the glider approach and likely thermal area. Recheck time, power, separation and field coverage on each leg. A glider crossing can trigger a qualified extension or alternate hold. A persistent conflict ends the attempt under the incident policy. Keep the tug visible and simulated.
3. M2b ends on the player's supported stop or a declared terminal outcome. Preserve both final states. Autonomous tug landing follows a separate qualification for line disposal, runway occupancy, go-around, power reserve, rollout and exit. Give the glider priority. [AFC runway trials](../../research/ai-companions/README.md#ground-and-airborne-trials) document unresolved exit and wind cases.

## 5. Mechanics, line and controls

Use the [pair experiment](../../../research/glider-soaring/tow/README.md) as a regression oracle. It currently has synthetic bodies without gravity or external loads and a bounded in-memory tape. Its four-tick interlock is a test device. A player release must not depend on a tug permit.

**Line identification.** Use [the installation evidence kit](08-data-and-evidence-kit.md) to capture unloaded length, force versus extension, rate, unloading hysteresis and latch response under load. For a synthetic sweep, choose test extensions at the joint trim load and derive stiffness from that load divided by extension. Vary damping independently with the rotational hook effective mass. Compare peak re-tension, energy and event timing at common times under timestep refinement. Reject numerically unresolved lines at the fixed production cadence. A 20 m length alone supplies no stiffness or damping.

**Native implementation sequence.** Extend the C++ experiment with a pure per-aircraft stage adapter and a selectable GDScript reference. Require detached same-input parity with the existing solo evaluators before connecting the line. Test the continuous-tail layout first. Both actors must receive full stage validation, normalized rotations, endpoint projections, propulsion and energy state, contact substeps, event handling and rollback. If the secondary actor cannot meet these obligations, move the missing generic operations into [Simulation](../../../app/sim/simulation.gd) and [VehicleModel](../../../app/sim/vehicle_model.gd) before adopting a production layout. Do not install two independent sessions joined by a force from the previous frame.

At every common RK stage, evaluate gravity, aerodynamic and propulsion loads and the [tension-only spring and damper](02-physics-and-tow.md#5-massless-line-attachments-and-energy). Use the moving hook velocities, equal and opposite forces and both moment arms. Use inertial geometry for extension and local wind for aircraft loads. A loaded cable pulls, an unloaded one cannot push. Record extension and transmitted load separately because damping can clip force to zero even while stretched. A release removes the force and accounts for detached stored energy without a velocity impulse. No fabricated breaking strength or rebound boost.

**Rope scope.** For the first experimental activity explicitly declare an ideal massless connector that leaves the model on opening either end. Show the opening and retire the connector only on that accepted boundary. Both aircraft remain. This omits trailing cable and is unsuitable for teaching cable disposal. While attached, test swept airframe proxies and the rope including the interval just before release. For slack with a proved length bound B, candidate points P satisfy `distance(P, hook A) + distance(P, hook B) ≤ B`. Sweep this enclosure through time with endpoint motion bounds and specific fitting exemptions. An overlap requires refinement or an unknown-clearance outcome. A stylized sag curve cannot prove clearance. Only confirmed impact is labelled collision. Never score uncertain passage as safe.

A later real-line exercise retains the free end on the correct aircraft, tracks its swept volume and drag, and models drop over a designated clear area before landing. It needs a separately validated flexible-line and terrain model. Until then omit entanglement, physical snapping and wake claims. A scripted abort must be labelled as such.

### One button, one outcome

Add a scoped `tow_release` action to [input resolution](../../../app/input/controller_actions.gd), independent of payload release, throttle, flaps and pause. Resolve duplicates before launch and expose a keyboard fallback. Require OFF then a fresh edge after attachment, reset, resume or reconnect. Ignore key repeat. Pause on focus or assigned-device loss. Never replay a stale press on resume. Preserve a sampled but uncommitted request for an explicit same-generation retry.

Use [the proposed action timeline](06-interface-contracts.md#6-timing-events-and-failure-boundaries). Sample at 240 Hz and start guidance at 60 Hz. At boundary n, process the human glider edge and independent tug abort with actor, generation and sequence IDs. If simultaneous, record both openings and reasons in fixed actor order with one separation and one energy transfer. An accepted opening acts before k1 even when guidance is held. Publish the outcome once at n+1. Refused attempts retain their reason. A failed candidate rolls back both actors, controller memory, pending requests and weather. Later presses cannot reconnect the line. A writer failure after acceptance holds the new state.

For source loss or engine failure, evaluate both vehicles and the line at the earliest supported event boundary. Separate under the tested emergency policy while the player still owns the glider. The tug uses a reachable power-off escape only if that profile has been qualified. For coincident resource exhaustion, release and contact, require deterministic event precedence and a re-evaluation of the remaining interval. Unsupported intersections reject the whole candidate before publication.

Use one joint record with identities, resolved field and weather epoch, both inputs and achieved states, clock phases, AI memory, line parameters, action results, event order, both bodies and resource states. Require [decision and solver replays](06-interface-contracts.md#7-checkpoint-tapes-and-replay) through the glider stop. A reset creates a new generation. A saved pair resumes from one complete checkpoint without reading a live device or re-emitting earlier cues.

## 6. Wind and runway progression

Use one [spatial field](../../../app/physics/wind_spatial_field.gd), clock and epoch at the same physical stage time. Sample each aircraft at its actual aerodynamic stations including active propulsion points. Wind relative velocity affects loads. Ground track determines runway, terrain and pilot clearance. Never give each actor an independent gust or use a single wind sample for the pair.

| Test order | Proposed cases | Discriminating result |
| --- | --- | --- |
| 1 | [Spatial Calm trim](03-aircraft-and-weather.md#5-weather-recipes-and-admission), both turn directions | Joint steady start, intervention and recovery. This is the initial selectable scope. |
| 2 | Uniform ±1 and ±2 m/s along and across the first leg, then quartering | In an unrestricted translated straight-run test, add the same constant velocity to both aircraft and the air. Relative hook rates, TAS and line loads must agree. Ground drift changes. Fixed-waypoint guidance must compensate. |
| 3 | A shared horizontal gust during turn entry, maximum bank and release. Repeat with shear and the glider above and below. | Compare loading, saturation, predicted clearance, heading and recovery against matched calm controls. Test differential inflow with a spatial gradient. |
| 4 | [Wide first lift](../../../app/vehicles/glider/thermal.gd) and matched cell-off control, then a release upwind of the moving core | Advance weather during tow. Check remaining lifetime, predicted intercept and upwind return height. Do not reset the cell on release. The tug must stay out of the intercept area. |
| 5 | Later coherent turbulence, adverse weather and domain exhaustion | Pin seed, epoch and field identity. Pause freezes both actors and weather. Reject unsupported recipes, expired domains and unreachable returns. |

For the thermal extension, estimate return cost from the glider polar at the chosen TAS, projected groundspeed toward home, turns and a landing reserve. If headwind removes forward progress, mark the return unreachable. Show an estimate only inside its validated range. Admit each weather row independently.

**SG-12 runway tow.** After M2c and T14, align into the admitted runway wind sector. Place both models on their real supports and check the whole strip plus abort corridors. Test release at both ends, take up slack slowly, call ready, spool up, track centreline and let each aircraft lift when its own contact loads vanish. A glider may fly first. Keep it low with a visible height cue until the tug is airborne. No scripted liftoff timer or forced rotation. Separately test a dragged wingtip, yaw divergence, rejected takeoff, glider airborne with tug on wheels, early disconnect, power loss, runway overrun and crosswind. Prefer a proven straight-ahead landing area at low height. Never demand an automatic turn back.

## 7. Work order and exit tests

Use the [existing packets](05-implementation-packets.md) and [independent oracles](07-acceptance-scenarios.md). The rows below specialize them for this mission.

| Delivery | Owner and work | Required evidence before moving on |
| --- | --- | --- |
| WP-04/05/06 · M2a | SF, NK, FL. First change adds two detached fixed-wing stages, shared gravity and spatial calm to the fixture. Then attach the calibrated or explicitly synthetic connector. | SC-05–10, SC-13 and SC-22. Prove both solo limits, rotational work, numerical refinement, event intersection refusal, k3 rollback, accepted writer fault, restart and replay. Record the actual native backend. |
| WP-09 · SG-09 | Aircraft, Blender, GP/CR. Build the trainer installation first. Repeat the full gate for Minuet. | SC-07/14/17/21. Joint trim and route map, control reserves, hook/prop clearance, slack bounds, between-tick crossings, binding negatives and unsupported-pair refusal. |
| WP-10 · M2b | AFC, input, session, UI. Straight climb, turn, release, departure, circuit and glider landing. | SC-03/08–10/13/14/17/19. Pass nominal, early, late, slack and simultaneous opening, both turn directions, player crossing, loss of input, tug failure, bounded recovery timeout and exact replays. |
| SG-06/10/13/15/17 | Weather, presentation, flight logs and QA. Expand one condition at a time. | SC-15/16/19/20. Check the real controller and keyboard, full pair plus recording at 1080p, variable rendering cadence, pause/restore and matched no-cell flights. |
| WP-11 then WP-12 · M2c/M3 | Retain the planned manual role gate separately. Add ground contact and aborts. | SC-11/12/18 and T14. Qualify both takeoff orders and every supported ground interruption. Tug landing needs its own runway receipt. |

**Release regression.** For each guidance phase 0–3, press once at constant load, zero load and during reload. Repeat with held input, a stale ID, a rejected tick, restore immediately before and after, and zero or several ticks per render. Require exactly one accepted disconnect, no line work afterwards, continuous poses and velocities, unchanged player ownership and identical event order on replay. No denied or repeated action may later open a new generation.

Record both TAS histories, minimum stall and terrain margins, peak load and reload rate, angular errors, control saturation duration, release latency by tick, tug separation and reserve at glider landing. Freeze tolerances, training and holdout runs in the [evidence kit](08-data-and-evidence-kit.md) before evaluation. Pilot review must include an uncoached early release and a missed prompt. Passing the fixture alone establishes neither operational towing nor pilot acceptance.
