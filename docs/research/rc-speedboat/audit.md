# Club boat audit · 28 December 2026

[Controls and design](../../plans/rc-speedboat.md) · [Native build and capture](../../../research/rc-speedboat/README.md) · [God Test](../../../tools/godtest/README.md#sprint-460)

## Manta propulsion and endurance

**RCB-04, RCB-06 and RCB-08 · 28 December 2026.** The [oval driver](../../../research/rc-speedboat/oval.gd) held 88% throttle and used the same feedback controller on each boat. Ángela ran the pinned Godot 4.8 beta 2 headless with the native hull at 240 Hz and default pack or tank. Time starts at the first crossing. Remaining energy includes the approach.

| Model | Calm, three laps | Waves, three laps | Calm, 30 laps | Supply at 30 laps |
| --- | ---: | ---: | ---: | ---: |
| Sprint 460 | 51.416 s | 52.018 s | Unchecked | — |
| Manta 720 Electric | 40.548 s | 40.940 s | 405.545 s | 88.24% of 5 Ah |
| Manta 720 Electric, light pack | — | — | 396.518 s | 84.21% of 3.5 Ah |
| Manta 720 Nitro | 31.023 s | 31.148 s | 280.209 s | 181.84 mL of 300 mL |
| Manta 720 Nitro, half tank | — | — | 275.209 s | 34.62 mL of 150 mL |
| Manta 720 Nitro, quarter tank | — | — | Stopped producing power on lap 21 | Empty at 197.288 s |

The reduced supplies used the [same controller and course](../../../research/rc-speedboat/README.md#exercise). The 75 mL run disarmed at tick 47,959 with 20 completed laps and no result on the leaderboard. With this input, 150 mL finished 5.00 s ahead of the full tank. Its remaining margin was only 4.62 mL above the 30 mL reserve warning. The lighter electric pack saved 9.03 s.

The short Sprint runs matched the previous accepted lap times and charge at reported precision. In a separate open-water run with a 1.6/s throttle ramp, Electric reached 3.34 m/s after one second and 8.44 m/s after three. Nitro reached 0.90 and 7.92 m/s respectively. Its clutch and warm-up delay the initial response. The first three laps do not predict a constant rate through the rest of the race.

The two Manta models reproduced the same final body, energy and thermal states on replay. Retrieval from playback retained live energy and heat. A near-empty start exercised the accepted depletion boundary and neutral rearm lockout. Matched 480-tick turns on Club waves agreed between the native and reference hulls to 12 decimal places. The [drive tests](../../../app/tests/test_manta_drive.gd) compare 240, 480 and 960 Hz on a stationary propeller. These results characterize synthetic vehicle data, not measured range, speed, component temperatures or human control quality.

### Manta startup and exhaust

The four Manta God Test cases completed selection, three gates and return to Home on Uranio with the native hull, 1920×1080 Vulkan Forward+, RTX 3060 Ti, chase camera, VSync off and a 60 FPS cap. These were single short screens before the exhaust warm-up change. Startup took 49.3–56.9 s and loading took 4.2–15.1 s. All four exceeded the loading targets. The engine reported no errors and one exit warning in each case except Electric on calm water.

Electric recorded no active stalls. Its waves run had two short stutters. Nitro had a 1,304.5 ms interval on calm water and a 1,290.0 ms interval on waves, each with over 1,180 ms in the render block. The covered draw had requested propeller speed with zero engine speed, leaving the exhaust material and instance buffer for the first live ignition. The [visual](../../../app/vehicles/boat/visual.gd) now samples the engine too, then clears the exhaust before releasing control. The [activity test](../../../app/tests/test_manta_activity.gd) checks the covered draw, unchanged supply and disabled effect.

For a focused comparison on the same GPU, launch Nitro directly with Club waves, native hull, High scenery, audio disabled, the same display settings and separate fresh user and NVIDIA cache directories. Hold the disarmed scene for 30 callbacks, run the covered draw, then wait 45 callbacks before arming. Advance four ticks per callback with the oval controller at 88% throttle. Both runs completed 1,440 ticks and filled all 18 exhaust slots. The comparison skipped only the exhaust during the covered draw. No screenshots were taken during timing.

| Exhaust during loading | Covered wait | Worst active callback interval over 360 frames | Additional draw and specialization pipelines |
| --- | ---: | ---: | ---: |
| Enabled | 2,766.8 ms | 36.2 ms | 24 |
| Skipped | 2,308.3 ms | 1,259.3 ms | 25 |

This pair moved first-use work into loading at the cost of a longer covered wait. With an existing cache the same comparison peaked at 26.4 and 38.3 ms respectively. These are single samples of ignition in a direct scene. Repeat the full Home campaign to assess total startup, sustained frame pacing and the exit warnings.

## Open-water control review and Manta 720 study

**RCB-06 · 28 December 2026.** The [handling driver](../../../research/rc-speedboat/handling.gd) starts Sprint 460 at N 110 m, E 105 m facing east with a fresh pack. Throttle rises at 1.6/s. After three seconds it holds each manoeuvre for two seconds, then centres the helm for one second. The reversing cases switch direction halfway through the hold. Reported turns start at the end of the initial run. Positive means starboard. Coast distances are horizontal path lengths to half entry speed, not stopping distances.

On Ángela (Apple M1, pinned Godot 4.8 beta 2, headless), all 13 cases completed in calm water and Club waves on both the native and reference hulls (`rcb-strip-v4`). All 3,120 paired 20 Hz samples and 52 paired summaries agreed at printed precision. The simulation ran at 240 Hz. The [exercise guide](../../../research/rc-speedboat/README.md#open-water-handling) describes the controls and diagnostics. The test injects commands into the session. It excludes physical device latency, frame pacing and human judgement. Each wave run uses one starting phase.

| Sprint measure | Calm | Club waves |
| --- | ---: | ---: |
| Entry speed after 3 s | 25.39 km/h | 25.85 km/h |
| Full port / starboard heading change in 2 s | −128.37° / +127.48° | −130.54° / +128.79° |
| Peak heel magnitude during port / starboard holds | 10.91° / 12.59° | 11.43° / 14.98° |
| 35% starboard heading change in 2 s | +54.56° | +54.53° |
| Full starboard with instant power cut in 2 s | +94.57° | +99.12° |
| Straight coast to half speed, instant cut | 14.34 m in 2.73 s | 13.32 m in 2.45 s |
| Straight coast to half speed, keyboard release | 14.37 m in 2.74 s | 13.35 m in 2.45 s |
| Time to 90% servo travel, direct / keyboard | 142 / 363 ms | 142 / 363 ms |
| Time until yaw changes sign after reversal, direct / keyboard | 121 / 379 ms | 117 / 379 ms |
| Extra turn in 1 s after releasing right, direct / keyboard | 2.30° / 12.39° | 3.34° / 13.17° |
| Extra turn with experimental faster key return | 6.84° | 7.39° |

**Steering.** At release the [keyboard](../../../app/vehicles/boat/boat_scene.gd) takes a third of a second to centre before allowing for servo lag. Doubling only its return rate to 6/s reduced the extra turn by about 45% without changing the powered entry. This experiment leaves a direct reversal untouched. Compare missed slalom gates, corrections and pilot preference with both mappings before changing a default. Keep transmitter response separate from the [servo and hydrodynamic forces](../../../app/physics/boat/model.gd).

**Straight running.** In six seconds at neutral helm in calm water the boat travelled 35.27 m east and 3.45 m north, ending 9.53° to port with 2.69° of port heel. Cancelling the drive reaction and rotor momentum together, with the original thrust law, removed the drift in calm water. This isolates their combined effect without validating its magnitude. A constant +2% helm command from launch reduced heading error to 1.80° and cross-track error to 1.18 m, but increased final heel to 3.72°. Test user trim over the speed range before recommending a setting. The bow also settled 1.50° down at 7.98 m/s. Compare attitude and wetted length with side-on footage before tuning planing lift.

### What should make Manta different?

The [Manta 720](../../../tools/boat/README.md#manta-720-design-study) is a twin-sponson Blender design. At the time of this initial screen only Sprint had a playable model. See the subsequent integration results above. The [static screen](../../../research/rc-speedboat/manta_float.py) clips both closed sponsons of the export against still water at 998 kg/m³. At each imposed heel it solves displacement and longitudinal moment balance about a hypothetical CG. It excludes the outboard and bridge from displacement, all dynamic pressure, waves and tunnel airflow. A cube at eight waterlines checked the volume and first moments. Mirroring the heel swapped the float shares within 0.01 percentage point.

| Assumption | Port / starboard displacement | Shaft depth | Lowest bridge point within ±85 mm of centre |
| --- | ---: | ---: | ---: |
| 1.4 kg, level roll, CG at origin | 50 / 50% | 33.0 mm | +15.2 mm |
| 1.8 kg, level roll, CG at origin | 50 / 50% | 39.6 mm | +9.2 mm |
| 2.2 kg, level roll, CG at origin | 50 / 50% | 46.1 mm | +3.3 mm |
| 1.8 kg, 4° starboard down | 28 / 72% | 40.0 mm | +3.0 mm |
| 1.8 kg, 6° starboard down | 18 / 82% | 40.6 mm | −0.3 mm |

At 1.8 kg, moving the assumed CG from 20 mm forward to 20 mm aft changes shaft depth from 33.5 to 45.9 mm and pitch from −0.32° to +1.49°. The inner bridge reaches the water in the 6° case, so a floats-only model misses contact there. The central strip excludes the joints with the sponsons. Water can contact other surfaces earlier. These are geometry sensitivities, not measured mass, free-running heel, top speed or a capsize threshold.

| Source in OpenRC | Manta handling proposal | Check |
| --- | --- | --- |
| [Aircraft rates](../../../app/input/airplane_rates.gd) and [actuators](../../../app/physics/control_actuators.gd) | Store steering trim and travel by boat and device. Retain the physical outboard servo limit. | Repeat the straight run and release on keyboard, pad and radio. Check replay after profile changes. |
| [Truck contact loads](../../../app/physics/ground_vehicle/vehicle_dynamics.gd) | Resolve each sponson independently and sample the bridge on re-entry. Feed accepted wet fractions to separate trails. | Mirror turns and cross a crest diagonally. A dry float should lose support and stop generating fresh spray. |
| [Multirotor rates](../../../app/physics/multirotor/rates.gd) | Keep centre sensitivity independent of maximum travel. Let the boat respond to water forces without commanding a fixed yaw rate. | Sweep 10%, 35% and full helm at matched entry speeds. Check response and saturation through reversal. |
| [Airship vectored thrust](../../../app/physics/airship/airship_dynamics.gd) | Rotate the outboard axis and hub about the actual hinge. Compute local inflow and moments there. Model submerged leg drag separately. | Compare powered turns, coast and rest. Check the sign of yaw and residual steering with no thrust. |

Prioritise loaded mass, CG, inertia and measured thrust versus shaft speed. Then compare both boats at equal speed and at equal transmitter travel on the same lake. Include half-speed distance, yaw reversal delay, heel, tunnel clearance, propeller immersion and gate errors. Test each exposed bow against a buoy, the open gap between them and the protruding drive against a bank. A single Sprint capsule would hide these distinctions. Run native and reference replays before pilot trials.

## Shore, buoy and capsize review

**RCB-05 to RCB-08, 28 December 2026.** The earlier build froze the boat on contact. In `rcb-strip-v4` the session cuts power immediately and allows another 360 physics ticks before pausing for inspection. It keeps timing, damage, position, velocity and contact information in the accepted frame. Only the first tick emits the event. Inspect that tick or the saved contact fields instead of expecting an event at the final pause.

### From the Hangar

On Ángela, Apple M1, Godot 4.8 beta 2, Mobile/Metal at 1920 × 1080, Medium, Spanish HUD and native hull, select Sprint 460, Latón Remachado and Club waves. Launch at neutral, arm with Space and apply a straight throttle ramp of 1.6 per second without turning. Repeat with S and T. An input driver exercised the ordinary game loop. The audio driver was Dummy.

| Run | First contact | Inspection pause | Result |
| --- | --- | --- | --- |
| Practice | 1,065 at 28.2 km/h | 1,425 | Shallow contact and a slide onto the bank |
| Slalom | 1,761 at 29.6 km/h | 2,121 | Gate 3 was next. The hull hit the second buoy at gate 6 and deflected. |
| Oval | 1,805 at 29.1 km/h | 2,165 | Grounding after two gates invalidated the attempt. |

Practice and oval replayed with F. Slalom replayed with L. The final tick and body matched exactly in each recording. R returned disarmed with live charge. An independent inverted start triggered the capsize at tick 145 after 0.604 s. U restored the hull at the same station in one second. No steering-induced capsize was demonstrated. The Mobile run reported its existing Forward+ transmittance warning. Screenshots and readbacks are unsuitable for frame timing.

### Matched inputs and limits

The neutral wait after loading can vary by a few ticks between interactive launches. The direct 240 Hz driver removes that wait. Before and after the change, calm straight and turning approaches reached the bank at ticks 1,054 and 724. The first travelled 2.18 m horizontally after contact, the second 0.66 m. Both reached less than 0.001 m/s at inspection. With waves the straight and turning contacts were at ticks 1,064 and 715. The wave slalom hit at tick 1,761. The calm slalom cleared the markers through tick 1,900. Clean native three-lap times and remaining charge matched the earlier runs at 51.416191 s and 97.4831% in calm water, 52.017989 s and 97.4364% in waves.

The [activity checks](../../../app/tests/test_boat_activity.gd) cover head-on rebound, the actual struck float, calm practice contact, invalid damage rollback, replay, recovery, disarming and retained wear. The [numerical checks](../../../app/tests/test_boat_dynamics.gd) exercise both slide solvers including sub-tick stops, as well as damaged steering and thrust. These checks passed with the native hull and the activity also passed with the reference forced. All four golden flights passed.

A close practice approach on waves exposed a second contact. The shaft coasted after the first rebound and carried the bow through the returning buoy. Starting 2.6 m west of the north return float at 5.5 m/s reproduced it at tick 102 and 17.3 km/h. The solver now projects the capsule clear of that moving float and cancels inward relative velocity without awarding another hit. The independent render-space distance check over the following 360 ticks measured a minimum gap of −0.000003 m within its 0.00003 m tolerance on Linux x86-64 and Apple Silicon. The corrected footage shows the bow and float separating.

The [contact law](../../../app/physics/boat/impact.gd) uses a planar impulse with yaw leverage and estimates the buoy's effective mass at 1.65 kg including entrained water. Float motion follows a damped spring after the impulse. Ground resistance combines constant and speed-dependent deceleration. Closing energy sets initial damage and sliding distance adds wear on contacting parts. The coefficients are estimates without instrumented RC impact trials. Bank contact is sampled at tick endpoints. The buoy sweep uses horizontal discs. The response covers the first impact, without a chain of secondary collisions, flooding, fractured parts or arbitrary scenery. The pause is for inspection and can catch a drifting boat still moving.

## Replay and frame pacing

**RCB-05, RCB-07 and RCB-08, 28 December 2026.** From Home, select Sprint 460 with Latón Remachado, launch with waves, switch to calm and back, and start the oval. Use the [God Test pilot](../../../research/performance/godtest/activity_pilot.gd) at 88% power through the ordinary engine tick. After the third lap, leave the finish paused for 12 draws, press F and compare the last accepted state. Return to Home after exercising the replay, retrieval, course, battery and wave controls. Keep screenshot readbacks out of this run.

The [activity checks](../../../app/tests/test_boat_activity.gd) initially reproduced six failures. An empty replay request disarmed live controls, F could not restart a completed or active replay, P resumed into an empty tick, and an immediate resume could rewind the interpolated pose and clear the wake. The gate label also disappeared and reappeared on every update. Restarting playback now preserves the original recording and the live pack charge for retrieval. The renderer holds the already presented endpoint until physics advances. The guide follows language changes, the status label receives one finished string, and steady gates stay visible. Each preparation owns at most two lake configurations and their practice, oval and slalom models. Switching conditions clears the run and reuses the selected backend. Unchanged conditions skip plant and water rebinding.

### Measured passes

Ángela, Apple M1, Godot 4.8 beta 2, 1920 × 1080 Mobile/Metal, Medium, chase view, native hull and dummy audio driver with the activity audio nodes enabled. The app reported VSync enabled and no FPS cap after applying its settings. The checked Home probe logged intervals through `frame_post_draw` in memory. The first interval includes the launch or playback request. The [God Test timing reducer](../../../tools/godtest/frame_pacing.py) calculated the 1% low and tail statistics. These measurements include the actual Home world and normal scheduler. They are separate from the short fixed-tick runs below. This was a focused checked run, not the full God Test campaign.

| State | Frames | FPS | 1% low | p99 ms | Peak ms | Over 33.33 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Before, live | 2,705 | 50.18 | 42.14 | 23.158 | 28.597 | 0 |
| Before, replay | 2,708 | 50.26 | 41.08 | 23.188 | 34.230 | 1 |
| Revised, live | 2,645 | 49.08 | 41.17 | 23.762 | 25.419 | 0 |
| Revised, replay | 2,645 | 49.09 | 41.30 | 23.539 | 36.041 | 1 |
| Revised, effects off, live | 2,675 | 49.63 | 42.44 | 23.255 | 24.192 | 0 |

Each pass crossed 22 gates and ended at tick 12,931 with a time of 52.017989 s. Both complete replays matched all final rigid-body and continuous values exactly. The visual clock advanced monotonically. No interval exceeded 50 ms. A peak near 40.66 s appeared in both original traces but did not recur in the revised pair. The six timestamp changes per pass showed no consistent spike. The app had 1,757 steady nodes in the first pair and 1,724 in the second. With a single sample per configuration and differing scene populations, neither the roughly 2% lower mean nor the lower live peak establishes a causal change. The two warm K handlers took 8.28 and 6.39 ms before, then 1.07 and 1.41 ms after. These are synchronous key costs only.

**Remaining hitch.** Replay from a paused finish crossed 33.33 ms in both pairs. Even with boat effects off, F took 36.53 ms to reach the next draw callback. A separate alternating test restarted the same recording six times from pause and six times while playing. The median to the next draw was 33.55 ms from pause and 17.95 ms in motion. The median synchronous replay reset was 3.82 versus 1.19 ms. Resetting wake and lake bindings took 0.082 versus 0.028 ms. Between that reset and the next process signal the median interval was 15.85 versus 4.98 ms, including engine scheduling and a median of five versus four physics ticks. These intervals cannot isolate GPU completion, power management or the OS scheduler. Measure the first resumed ticks and engine scheduling before reducing water quality.

The native calm and waves three-lap checks retained the times below. Linux and M1 passed the activity checks. M1 also passed rendered Low and Medium, headless reference playback and the 15 focused scripts covering boat, lake, water, blur, roster, offline multiplayer Home and golden flights. The Home probe still emits the Mobile cloud warning and an expected loopback update error. Long recordings at the 30-minute limit, physical display latency and other GPUs remain unmeasured.

## Turns and water-relative flow

**RCB-06 and RCB-07, second pass.** The [29 water investigations](water.md) informed three changes. The previous observer treated both sides alike in a turn. Fine bubbles stayed fixed to the lake, and the rudder and propeller used CG advance even in pitch.

1. **Inflow.** Model `rcb-strip-v3` uses the rigid-body velocity at each appendage minus local water particle velocity. Both centres are 46 mm below the CG. A pitch rate of 2 rad/s adds 0.092 m/s to advance. A compensating translation cancels the change. A second test cancels a wave's vertical velocity on a tilted hull. Both run through the shared stage with either hull evaluator.
2. **Contact.** The C++ and reference observers clip each half of the 18° stern against the accepted tangent plane. In the native waves run the wet fractions were 69.65% port and 65.92% starboard at tick 960. At tick 1,200 in the bend they were 37.53% and 80.52%. When only the outer chine touches, its spray starts at that edge. The rate of increase in immersion controls extra spray. The two spans and entry cue use instance colour in the same bounded MultiMesh. The cost is an extra colour per slot and a write per deposit.
3. **Appearance.** Large eddies retain the turn. Fine bubbles drift aft in the jet and outward at the shoulders. A thinner second crest separates from each expanding band. Droplets elongate along the projected ballistic velocity. Inactive quads collapse before rasterization. The lake still supplies the two physical waves. Bubble shading, trajectory sizes and crest separation are visual estimates. There is no volumetric bubble solver or force from crossing a previous wake.

### Physics and replay

For the same 480 native ticks at full throttle and steering −0.45 from tick 242, the final v2 to v3 position differences were 0.152 mm in calm water and 0.913 mm in waves. The separate native three-lap oval at 88% throttle finished in 51.416191 s instead of 51.423853 s on calm water and 52.017989 s instead of 52.021105 s on waves. Both finishes moved one accepted tick earlier, to 12,795 and 12,931. Finish times interpolate the crossing. This small trajectory change comes from the inflow law. All four runs were valid.

Linux and Apple M1 checks reported zero native versus reference trajectory difference to twelve decimal places on the 480-tick wave case. Tests cover mirrored cuts, dry keel, rising water, replay at 30 and 60 Hz, slot reuse, Low and disabled effects. The M1 activity, Home, dynamics, water effects, lake surface and four golden flights passed. Home still logged the Mobile cloud transmittance warning and a failed update check.

### Rendered comparison

Ángela, Apple M1, Godot 4.8 beta 2, windowed 1920 × 1080 Mobile/Metal, Medium, native hull, chase camera, VSync and audio off. The checked probe used the God Test oval pilot at 88% throttle. Each repeat advanced four accepted ticks per draw, warmed up for 120 draws and timed 360 more using `frame_post_draw`. Values are medians of three repeats. Every repeat reached gate index 3 at tick 1,920, with identical positions within each configuration. Capture runs were separate.

| Lake | Model | Draws/s | p50 ms | p95 ms | p99 ms | Calls |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| calm | v2 | 65.96 | 15.010 | 16.538 | 17.379 | 97 |
| calm | v3 | 66.00 | 15.008 | 16.501 | 17.355 | 97 |
| waves | v2 | 65.31 | 15.138 | 16.687 | 17.399 | 97 |
| waves | v3 | 65.43 | 15.101 | 16.647 | 17.440 | 97 |

These short runs measure callback throughput, not sustained GPU performance or input latency. They show no additional draw calls. The full God Test snapshot did not fit on this host. Visual review used three cameras at rest, on the straight and in the bend on both surfaces, plus a 96-frame oblique view. No measured RC spray calibration or Windows comparison was available for this revision.

## Water and wake revision

**RCB-06 and RCB-07, 28 December 2026.** The first version gated spray at the centre of gravity, counted vertical bobbing as wake speed and took wash directly from throttle. Its coarse noise cells and uniformly round drops were visible from chase view. The two authored wave slopes can change the immersion by about 5.6 mm over the 147.2 mm stern offset. That matters at the waterline of a 460 mm boat.

1. **Contact first.** The [v2 model](../../../app/physics/boat/model.gd) projects the local free-surface gradient onto the propeller disc. A circular segment gives the wet fraction. The drive still estimates load in proportion to wet area, a simplifying assumption also discussed in the [planing vehicle assessment](https://foils.org/wp-content/uploads/2017/12/Advanced-Naval-Vehicles-Concepts-Evaluation-Planing-Vehicle-Technical-Assessment71230.pdf#page=164). Disc coverage cannot predict ventilation or cavitation. The [independent strip integral](../../../app/tests/test_boat_dynamics.gd) checks a partial cut. Other cases cover roll, horizontal discs, symmetry and complete emergence.
2. **Separate the sources.** The [native observer](../../../research/rc-speedboat/boat.cpp) and [reference](../../../app/vehicles/boat/visual.gd) use the horizontal component of transom velocity including angular motion. Keel contact controls the paired crests. Shaft coast-down can leave bubbles without chine spray. The [US Naval Academy spray notes](https://www.usna.edu/NAOE/_files/documents/Courses/EN486/07_-_Spray.pdf) distinguish thin outboard spray from the larger sheet. [Rabaud and Moisy](https://www.fast.u-psud.fr/~moisy/papers/2014_rabaud_oe.pdf) describe the narrowing of fast wakes. The transverse speed cap of 0.76 m/s and trajectories here are visual estimates. The [optical wake study](https://journals.ametsoc.org/view/journals/atot/35/8/jtech-d-18-0021.1.xml) motivated separate fading and breakup for the near-surface bubbles. No full-size persistence value was transferred to the RC hull.
3. **Resolve the surface.** The lake's original two physical waves, plant heights and buoy heights stay synchronized. The [generated slope and foam map](../../../tools/boat/README.md#water-detail) replaces regular wave bands and square noise cells. Advection near 0.50 and 0.338 m/s approximates the [gravity-capillary phase speeds](https://farside.ph.utexas.edu/teaching/336L/Fluidhtml/node157.html) for 16 cm and 7.2 cm waves in deep water. Mipmaps attenuate distant detail. The Sprint uses a lighter blue-green deep tint. Only its material enables the short waves. Low omits fine surface movement and airborne spray. The effects switch also prevents wake allocation.
4. **Bound the cost.** Indexing reduces the wake mesh from six vertices to four per quad. A full 192-deposit trail now references 6,912 vertices instead of 10,368, with the same 3,456 triangles. Expired quads collapse before rasterization. A stable seed keeps the spray path unchanged at the eight-second timestamp rebase. Foam ages independently from ballistic flight. These limits follow the [Godot fill-rate guidance](https://docs.godotengine.org/en/4.4/tutorials/performance/gpu_optimization.html).

The matched native oval finished at the same ticks and charge before and after, 12,796 on calm water and 12,932 on waves. This route did not exercise a measurable partial-disc change. The native/reference wave comparison again printed a zero peak difference to twelve decimal places. The revised Home, activity, dynamics, lake surface, water effects, lake world, probe, helicopter lake and four golden flight checks passed on Ángela. The Home check used Metal with the lake visible and repeated headless on Low and with effects off. The shared Mobile cloud transmittance warning and loopback update error remain unrelated to the wake.

### Matched short runs

The God Test snapshot exceeded free space on Ángela, so a separate checked probe used the God Test oval pilot in isolated projects. Setup waited 30 draws for focus before launch. Two earlier candidate runs paused at tick 8 and were excluded. Each timed repeat advanced four accepted ticks per draw, discarded 120 warm-up draws and timed the next 360 through `frame_post_draw`. The values are medians of three repeats with identical final positions and three gates at tick 1,920. No frame readbacks occurred in the timing probe. Godot 4.8 beta 2 used native hulls, medium scene detail, chase view, 1920 × 1080 windowed Mobile/Metal on Apple M1, VSync off and no frame cap. The revised build ran first in this pair.

| Water | Version | Draw callbacks/s | p50 ms | p95 ms | p99 ms | Draw calls |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| calm | baseline | 65.75 | 15.06 | 16.64 | 17.45 | 97 |
| calm | revised | 65.91 | 15.03 | 16.57 | 17.27 | 97 |
| waves | baseline | 65.10 | 15.18 | 16.73 | 17.68 | 97 |
| waves | revised | 65.44 | 15.11 | 16.57 | 17.40 | 97 |

The differences are small relative to run-to-run variation. An earlier baseline without the focus settling delay gave 66.77 callbacks/s on calm water and 66.39 on waves. These are short scripted frame rates with audio disabled. They cannot establish sustained FPS, GPU completion or input latency. The separate visual run covered rest, straight and bend from all three cameras on both surfaces.

**Limits.** The air pockets are filtered surface shading. There is no simulated bubble volume, force from crossing the trail, measured spray calibration or new wake interaction between boats. Near the bank, wake height uses the shore fade at its source and clips expansion conservatively. Geometry interpolation can still differ from the analytic wave at a trough. Compare more light angles, low-end GPUs and sustained runs before selecting a wider graphics default.

## Original logic and cost

- **RCB-08.** The original 0.47 m radius around the CG rejected a 0.40 m lateral pass with roughly 0.18 m of clearance. Oval and slalom v2 sweep nine overlapping discs along the projected hull. Each disc follows the chord between accepted orientations. The markers share their 0.15 m base radius with the model. The test distinguishes broadside clearance from bow contact at the same CG position. This capsule approximates a tapered V hull. It uses the full beam at the bow and does not resolve vertical separation, fins or impact impulses.
- **RCB-07.** The scene reuses the accepted water plane for splash and wake. Calm course markers update when the gate or course changes. Wave markers retain shoreline distances and use the loaded lake's validated height query. The wake keeps the absolute wave clock separate from small relative emission times, rebased every eight seconds. A CPU mirror avoids a GPU readback. Tests span the rebase and 1,799 s. Low detail draws 64 deposits of three quads, other tiers up to 192 of nine. That caps submitted geometry at 384 or 3,456 triangles per trail. Disabling the trail skips its allocation and observation.
- **Limits.** Wave fading under a spreading crest uses the emission point's distance to shore. Near a sloping bank this can misalign foam with the surface. The drive and drag laws, water entry sound and RC handling are estimates. The native extension covers hull loads and stern sampling in a source build. Packaged builds select the reference implementation.

## Numerical checks

The Linux source run compared 480 powered ticks on waves including a port turn. Peak absolute difference in body or continuous state printed as 0.000000000000. The heave check refined the integrator at 1, 2 and 4 substeps. Static heel cases from 0° through 180° mirrored the roll moment and agreed to 0.0003460 N·m between 16 and 64 longitudinal stations with the CG at mean water level. Both used four samples across the beam. Near 90° a column can switch from dry to fully immersed as water crosses its center. This check cannot establish transverse convergence or capsize realism. Four unchanged golden flights passed.

The matched Linux native three-lap pilot still finished at 51.423853 s on calm water (tick 12,796) and 52.021105 s on waves (tick 12,932). These are simulated course times. The gate changes did not alter either finish. The focused activity test also rejected a checkpoint with a future start or finish without changing the current frame.

## Original rendered runs

Godot 4.8.beta2.official.cafc17a19, source checkout based on `aa8d15383` with uncommitted changes. The timing snapshot predates the final checkpoint guard for future timestamps and the capture-script settling delay. God Test used the medium scene, chase view, eight seconds of commanded movement, a flying start and three gates. The camera, display and loaded backend were checked in the receipts. The active callback rate excludes transition intervals, menus and loads. Frame percentiles use the phase summary. Sim/wall is elapsed simulation time divided by phase wall time. The rates describe Godot callbacks and do not certify physical screen presentation, GPU completion or input latency. One pass per cell cannot establish a sustained hardware rating.

| Host | Window | Water | Hull | Trail | FPS | 1% low | p50 / p95 / p99 ms | Max ms | Sim/wall |
| --- | --- | --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| Ángela | 1920×1080 | calm | native | on | 65.53 | 40.29 | 15.3 / 16.8 / 17.4 | 50.7 | 1.000 |
| Ángela | 1920×1080 | waves | native | on | 65.34 | 41.11 | 15.4 / 16.8 / 17.4 | 51.2 | 1.000 |
| Ángela | 1920×1080 | waves | native | off | 65.45 | 43.75 | 15.3 / 16.8 / 17.5 | 42.7 | 1.000 |
| Ángela | 1920×1080 | waves | reference | on | 65.18 | 40.53 | 15.4 / 16.9 / 17.6 | 52.2 | 1.000 |
| Ángela | 2880×1800 | waves | native | on | 28.19 | 1.76 | 31.2 / 33.6 / 66.5 | 613.2 | 0.885 |
| Uranio | 1920×1080 | calm | native | on | 50.42 | 2.54 | 16.7 / 18.6 / 30.7 | 1472.3 | 0.850 |
| Uranio | 1920×1080 | waves | native | on | 49.83 | 2.29 | 16.7 / 17.8 / 20.4 | 1641.9 | 0.835 |

[Compact measurements and report hashes](screen.json) · [Scenario and controls](../../../tools/godtest/README.md#sprint-460)

### Ángela

The fanless 8 GB M1 MacBook Air ran Mobile on Metal, on AC power. The verified signed engine ran in isolated profiles. An APFS copy reused cached content. The full import timed out on an aircraft paint. An isolated import supplied the 12 missing resources. The source manifest verified 9,089 files with no mismatches and the snapshot included the arm64 hull and receipt. The physical panel is 2560×1600. Two initial borderless requests for 1920×1080 were correctly rejected because macOS returned 2880×1800. The table uses windowed 1080p and a separate explicit desktop request. VSync was disabled and the cap was zero. No thermal warning was reported. Godot logged one Mobile transmittance warning from the shared cloud shading path. The reference measurement is a source build and cannot certify the packaged app.

At 1080p the three wave runs were within 0.3 callbacks/s of one another. On frames fully inside the maneuver, summed physics-block time per recorded tick was 1.13 ms native and 1.20 ms reference. This includes the rest of the engine's physics work. Median draw counts were 187 with the wake and 186 without it. The wake-off peak interval fell to 42.7 ms from 51.2 ms. The single comparison cannot isolate causality. At the desktop size the window and nominal 3D estimate were 2880×1800 at 100% render scale, the logical viewport was 1920×1200 and the worst render block lasted 594 ms. All measured phases had zero reported focus losses.

### Uranio

The Linux guest ran Forward+ on Vulkan with a GeForce RTX 3060 Ti under a private Weston desktop. The lab used a 60 FPS cap and VSync off. An unrelated graphics job overlapped initial launch. No other GPU process was observed during the measured legs. Peak GPU temperature was 57 °C. The two machines used different renderers, caps and window modes. Compare water conditions within each host.

**First draw is the main risk.** The severe intervals began 36.6 and 65.3 ms into driving. The render blocks lasted 1,459 and 1,628 ms while the physics blocks were about 11 and 12 ms. Draw calls rose from 334 to 336 and the pipeline specialization counter increased by two in each interval. After the first two seconds both runs averaged 60 callbacks/s and the worst intervals were 19.7 and 21.1 ms. The complete runs still lost simulation time. The traces do not isolate the material or prove shader compilation was responsible. Repeat with the trail off on Uranio, then compare covered first draws for the propeller blur and trail. Check loading time as well as the first two seconds before keeping a warm-up change.

### Other machines

Megatrón ran focused functional checks only. The Windows coordinator reported no pool configuration and DEVIL did not expose the designated F drive. This blocked the Windows campaign and managed Primis coverage. Ángel is the owner's workstation. The authorized Mac here was Ángela. No performance is inferred for the untested targets.

## Original visual review

The separate [inspection script](../../../research/rc-speedboat/capture.gd) produced 18 M1 Mobile/Metal JPEGs at 1920×1080. The first readback after switching to onboard view showed a pale hull silhouette ahead of the bow. Waiting 20 draws per view removed that artifact on both passes. This is a capture correction. A transient during live camera changes remains possible. Silent stills also avoid the dummy audio driver's outstanding stream references seen in the initial capture.

At rest the boat sits between clearly visible buoy pairs without a trail. The chase view shows two divergent crests, prop wash and separate droplets as speed rises. The onboard view retains the foredeck and shows bank in the turn. The shore view makes the small hull hard to follow against the dark water. Close water still looks nearly black in both conditions, and individual spray quads look like regularly spaced beads. Review water radiance at low viewing angles with another lake user before tuning the shared material. Review spray breakup at the same speed and camera distance. These stills do not establish temporal smoothness or real spray scale.

## Home and Club integration

The [Home test](../../../app/tests/test_boat_home.gd) launched from the filtered Hangar on Ángela (Apple M1, Metal Mobile, 1920×1080 requested) and headless. The rendered run reported ten covered draws, a prepared propeller and no visible startup wake. K switched waves off and on for the hull, water and floating plants. Esc returned to Home with the boat selected. The first pass caught an input event consumed after scene removal. Consuming Esc before removal cleared the script error. Mobile still warns about transmittance in the shared cloud shading path. The update check uses an intentionally unavailable loopback address.

The FPS runs above predate the new covered draws. They cannot quantify their effect. Controller tests used synthetic devices. The [offline lobby test](../../../app/tests/test_mp_home.gd) checks that a boat cannot silently open an airplane session. No network session was exercised.

The headless GodTest sprint-waves run used the native hull with effects enabled. Selection, loading, the opening oval segment and return to Home completed with no activity evidence errors.
