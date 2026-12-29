# RCV-53 · Névé 360 Trail driving audit

29 December 2026 · Linux · Experimental RC vehicles

## Second independent review

Three reviewers worked in separate fresh contexts on the playable Névé. Each report preserves the findings and pairs them with an engineering response and checks. H04 and E4 cover the same recovery defect from different perspectives.

| Review | Findings | Main changes |
| --- | --- | --- |
| [Handling and gameplay](handling.md) | H01–H06 | Pivot timing, box approach, Bridge restart, assistance, independent tracks and reversing in FPV |
| [Development and recording](engineering.md) | E1–E4 | Damaged drive, control release, scoring and run continuity |
| [Optimization](optimization.md) | O1–O7 | Parked tracks, bridge sampling, sound, damaged mesh detail, session snapshots, prints and meter redraws |

The [automated Bridge driver](../../../../research/rc-monster-truck/rcv53/route.gd) finished in 12.225 s with four clean crossings, a 52 mm stop error and no recoveries. Replay reproduced the final state byte for byte. This check uses feedback from the simulated vehicle. It does not measure how quickly a person learns the course.

The follow-up ran on Linux with Godot `4.8.beta2.official.cafc17a19` and native ground dynamics. The 26 checked scripts covered the tracked vehicle, shared ground sessions, controls, terrain, effects, damage and sound. They included the Sendero, nitro and MT8 regressions and four golden flight replays. The follow-up used the solver files from `57745577d`. Later floatplane development was outside this comparison.

The shared ground session change also required an [AI companion solver comparison](../../ai-companions/AFC-02/rebinds/2026-12-29-cf62bc17-to-525f9273.json). All nine retained Ugly Stik tapes produced byte-identical CSV files against the accepted baseline, with 2,881 rows each. The receipt covers the committed solver tree at `57745577d`.

**Separate companion admission issue.** The profile test accepted that solver identity but rejected the independent behavior manifest for `app_root.gd` and `main.gd` at the same revision. Substituting only those two files from `d0b99ff92` in the temporary test copy passed 95 profile checks and 39 behavior manifest checks. No behavior pins were changed. The companion feature on the combined revision still needs validation of its VR and floatplane entry changes.

## Follow-up after the driving changes

**The revised Névé turns under power and completed all six hill restarts.** The [driving guide](../../../plans/rc-tracked-groomer.md#precision-trail) explains the new practice course and controls. The original review below records the earlier build. Its faults, line numbers and measurements describe that baseline.

### Handling

I repeated the [four-vehicle inputs](../../../../research/rc-monster-truck/rcv53/compare.gd) on Uranio with the pinned Linux build, native ground dynamics and the same 240 Hz clock. Right turns are positive. A launch starts at rest with full steering and throttle. A rolling pulse starts at 1.5 m/s.

| Measurement | Original | Revised |
| --- | ---: | ---: |
| Right launch, heading change at 0.50 s | +0.021° | +18.815° |
| Left launch, heading change at 0.50 s | +0.021° | −18.652° |
| First 10° on a right launch | 219 ticks | 93 ticks |
| Rolling right pulse, heading change at 0.25 s | +1.111° | +9.591° |
| Right pivot at zero throttle, heading change at 0.50 s | +87.868° | +88.663° |
| Straight speed at full trigger after 2 s | 8.21 km/h | 8.21 km/h |
| Distance at 10% raw trigger in 2 s | 12.3 cm | 3.8 cm |
| Full brake from 2 m/s, maximum travel | 31.9 cm | 29.9 cm |
| Centred restarts reaching the plateau | 0 of 6 | 6 of 6 |
| 72% trigger, 20 cm rise, heading change from brake request to 1 s after release | +100.7° | −5.4° |

The [calibration](../../../../app/data/vehicles/ground/neve_360.json) reduces the two speed controllers' gain from 6 to 2.7 and increases differential steering from 0.26 to 0.47. The inside drive now backs off earlier. The cost is a slower crawl with a light trigger. The contact stations move from ±56 to ±76 mm, inside the outer rollers at ±82 mm. This is an estimated effective support length. The visible beam pivots stay at ±56 mm. Gearing, motor limits and surface friction are unchanged. The [drive tests](../../../../app/tests/test_rcv_neve_drive.gd) cover mirrored launches, rolling pulses and integration step refinement.

All 14 comparison tapes reproduced their final simulation state byte for byte on this build. The logged comparison results for Sendero, Bisonte and Monster Car 2 were unchanged. A checkpoint made with the earlier vehicle data was rejected on restore. **Start a new Névé run after updating.** Keep an earlier build if you need to resume its checkpoints.

### What a driver can now see and do

- **Precision trail · Bridge** starts with a pivot and reverse, then two offset gates, a timed uphill stop and the crest. The raised camera keeps its compass heading. The [route probe](../../../../research/rc-monster-truck/rcv53/route.gd) steered from live state and finished in 2,934 ticks (12.225 s) with four clean gates, 5.2 cm stop error and no recoveries. Its control tape replayed exactly. This is a reachability check. Driver times and learning rates remain unknown.
- **Controls and instruments.** Hold Shift for finer keyboard inputs. Brake authority stays at 100%. The dashboard shows signed belt speeds, braking, loss of support at either end, slip on loaded stations and four bogies on a two-second simulation timeline. The heading arrow and tips are optional. Restart keeps the chosen location. The [dashboard checks](../../../../app/tests/test_rcv_dashboard.gd) cover English and Spanish at 720p and 1080p across tracked, electric and nitro vehicles.
- **Terrain and bodywork.** Rockers follow local grade, the idler and shoe path move with the rollers, and loaded belts leave temporary marks during scrub. The Khepri has brighter nose cues. Home identifies the seven bodies and eight finishes as cosmetic. [Geometry checks](../../../../app/tests/test_rcv_neve_terrain.gd) measured visible roofs from 187.5 to 285.4 mm against a common 215 mm collision roof. Tall accessories can pass through overhead objects and the low shell can hit early.
- **Sound.** The two sides respond separately to loss of load, braking and drag. The local viewer offers a randomized comparison using the same ten seconds of telemetry. The mono samples have matched RMS levels. A separate continuous five-minute test alternated pavement and dirt sound profiles every ten seconds with friction fixed. All 6,615,000 samples stayed below full scale, peaking at 7,890 of 32,768. Each of the 300 one-second PCM blocks was distinct. Perceived loudness, fatigue and identification of individual cues still need listeners.

### Where the model stops working

The [support probe](../../../../research/rc-monster-truck/rcv53/support.gd) compares native and reference trajectories over an 8 mm block under one belt, a diagonal ridge and a sharp slot. Positions agreed at every sampled tick. Minimum roller clearance, excluding shoe thickness, was +3.05 mm on the block and +2.38 mm on the ridge. **The 30 mm wide, 25 mm deep slot exposed a limit.** One roller sank 8.39 mm below the adjacent ground and a station peaked at 105.76 N. Two support points per belt can fall into a gap the belt should bridge. A finite contact area needs a separate solver check against measured belt behaviour. The animation retains this discrepancy.

On uniform dirt the Névé restarted on 8°, 15°, 25° and 35° grades with less than 3.1 mm of lateral travel. Banking the 15° grade by ±3° produced 12.6 and 12.8 cm of movement toward the low side after the half-second brake hold and one second of driving. These are simulated responses with estimated parameters. Physical validation, driver trials and a dedicated frame-time and memory benchmark remain open. Three alternating headless garage and drive cycles per vehicle released both Névé and Sendero scenes with zero orphans at return.

### Reproduce the follow-up

Use the checked command under [Verification and evidence limits](#verification-and-evidence-limits) with `compare.gd`, `route.gd` and `support.gd` in turn. The local folder `rcv53-neve360-precision-nc9lmfcI` under `OpenRC-evidence` holds the revised viewer, paired 1080p captures, hill traces, audio, scripts and logs outside Git. Match hill frames by brake request and release. The vehicle reaches the same height at tick 455 in the baseline and 461 in the revision.

## Original audit

**Keep the pivot. Fix turning under power before adding another body.** The best moment here is one no other car can deliver. A quarter-second of steering from rest turns the cab 41° including coast, with less than 2 mm of net movement. Add full throttle from rest and the same steering input barely turns the vehicle for half a second. A new player pressing W and D together gets a very poor introduction to differential steering.

I would keep the Névé available as an experiment. My bar for recommending it as a precision trail vehicle is being able to choose a line, stop on it and set off again. The Sendero is the better choice today for the steep tabletop. Give the Névé a small course that rewards tight positioning, then decide how much suspension and ground detail the player can actually use.

**Roadmap.** P1 covers steering, hill restarts and the instruments needed to diagnose them. P2 covers the first driving lesson and how the tracks interact with terrain. The suggested handling targets are proposals for playtesting.

## What I tested

I ran a [four-vehicle comparison](../../../../research/rc-monster-truck/rcv53/compare.gd) on Uranio with the pinned Godot 4.8 beta 2 (`cafc17a19`), headless, dummy audio, 240 Hz. All four sessions reported the native ground backend. The isolated build used `d0b99ff92` with the drivetrain and sound work from `85b583921` and the local seven-body, eight-finish collection. Unrelated VR and ray tracing edits were excluded.

The probe loads the default field through the [ground session](../../../../app/sim/ground_vehicle/session.gd), without optional lake or scenery collision overrides. It samples synthetic gamepad axes through the [production input code](../../../../app/input/ground_vehicle_input.gd), including neutral arming, the 12% steering and 4% trigger dead zones, and brake-before-reverse. Percentages below are raw inputs. Full axes match the corresponding keyboard demands. I did not test a physical controller or judge feel from the driver's seat. All times in the driving results are simulation time.

## Four cars, same runway

Each column starts from a fresh reset. The steering test applies full right for 0.25 s. At rest it measures the total heading change including 0.5 s of neutral. The rolling test starts at the first sample at or above 1.5 m/s, keeps full throttle and measures heading **at release**. The braking tests start at 2.000–2.010 m/s and report maximum horizontal displacement over the next two seconds.

| Vehicle | Turn at rest | Rolling turn | Time to 2 m/s | Full brake | Release both controls |
| --- | ---: | ---: | ---: | ---: | ---: |
| Névé 360 Trail | 40.56° | 1.11° | 0.93 s | 0.32 m | 0.68 m |
| Sendero 318 | 0.03° | 16.88° | 0.47 s | 0.28 m | 0.29 m |
| Bisonte MT8 | −0.02° | 14.28° | 0.33 s | 0.57 m | 3.92 m, still moving |
| Monster Car 2 | −0.02° | 12.93° | 0.93 s | 0.36 m | 2.54 m, still moving |

- **Sendero** is the precision benchmark. Its drag brake makes releasing the trigger almost equivalent to braking here. Both crawlers can inch forward. At 10% trigger over two seconds Névé moved 12 cm and Sendero 11 cm.
- **Bisonte** has the strongest launch and carries speed on release. Keep it as the momentum and jump car. Use it to teach braking distance before a corner.
- **Monster Car 2** took as long as the Névé to reach 2 m/s, then coasted much farther. Its dedicated fuel and clutch readout is a good example of making a different drivetrain legible. Keep its explicit no-reverse guidance.
- **Névé** rewards an intentional brake input. It also turns its nose right in reverse under a right command (+0.93° during the rolling pulse), where Sendero and Bisonte turn left (−17.68° and −9.81°). This is coherent for signed differential commands. Teach it during the first reverse manoeuvre.

At full trigger from rest the Névé reached **8.21 km/h** after two seconds, compared with **8.38 km/h** for the Sendero. These are timed samples. Neither run establishes top speed. I would leave the current gearing alone while testing steering.

## P1 · Give the driver steering authority on launch

**Measured.** From runway centre, hold full right and full throttle. Heading changed 0.02° in 0.50 s while the vehicle moved 44 cm. At the 0.25 and 0.50 s samples, full left and full right produced the same small rightward changes to the logged precision (0.022° and 0.021°). It took 219 ticks to reach 10° right and 220 to reach 10° left, about 0.91 s and 1.15 m either way. Holding right reached 14.55° after one second and 43.46° after 1.5 s. At a 1.5 m/s entry, only 1.11° of the 8.17° short turn happened before the driver released both controls. This delay makes a quick correction look ineffective and invites a second, excessive correction.

| Full right for 0.5 s | No throttle | 40% trigger | 70% trigger | Full trigger |
| --- | ---: | ---: | ---: | ---: |
| From rest | 87.9° | 54.6° | 6.6° | 0.02° |
| Entering at 1.5 m/s | 80.5° | 74.8° | 39.7° | 12.2° |
| Entering at 2.2 m/s | 85.7° | 36.2° | 55.4° | 29.7° |

**Likely cause from code.** At full demand the [native controller](../../../../research/rc-monster-truck/native/src/ground_vehicle_kernel.hpp#L1029) and [reference](../../../../app/physics/ground_vehicle/vehicle_dynamics.gd#L1910) request different speeds, yet both motors can hit the same torque limit. With the [stock calibration](../../../../app/data/vehicles/ground/neve_360.json), the inside target at full lock is (1 − 0.26) / (1 + 0.26) ≈ 59% of free speed. For forward spin, the inside command saturates while 6 × (0.587 − speed fraction) exceeds 1 − speed fraction. This lasts to about 50% of no-load spin or 1.55 m/s at the belt. At tick 120 the left and right sprockets turned at 56.78 and 56.70 rad/s, just below that threshold. Longitudinal forces totalled 2.697 and 2.699 N per side for **either steering direction**. By tick 180, holding right gave +1.67 and −0.15 N. These are contact forces. Telemetry does not report motor torque directly.

**Try next.** Reserve some differential torque by reducing inside drive during saturation. Compare against a simpler reduced-throttle steering mix. Keep existing motor limits, straight acceleration, brake priority and the ability to pivot. Avoid adding a direct yaw impulse. As a first design target, test both directions for at least 5° of correctly signed heading change within 0.5 s from rest at full demand. Repeat the table on dirt, check that steering remains predictable on lift, and compare keyboard and pad drivers' missed gates.

**Preserve finesse.** Full steering alone for 0.5 s adds another 16.7° after release. A 100 ms tap ends at 4.5°, a 150 ms tap at 14.3° and a 200 ms tap at 27.1°. At 25% stick for 0.5 s the final change is just 4.6°. A/B test a keyboard precision modifier before slowing the pivot for everyone.

## P1 · A stop on the tabletop turns into a downhill departure

**Reproduction.** Start at Circuit · Ramps (`track_start`) with centred steering. Apply 72% trigger until the sprung centre of gravity rises 20 cm from spawn. Hold full brake for two seconds. Release the brake and restore the same trigger for four seconds without steering. Reset explicitly to the circuit for each run.

| Observation | Névé | Sendero |
| --- | ---: | ---: |
| Speed when braking starts | 1.25 m/s | 1.27 m/s |
| Height above spawn after the hold | 16.8 cm | 24.0 cm |
| Heading change from brake request to one second after release | +100.7° | +3.2° |
| Maximum height during restart | 18.8 cm | 48.0 cm |
| Northing relative to spawn four seconds later | −1.85 m | +5.34 m |

At the brake command, the local grade under the chassis centre was 35.8° and the Névé faced 60.2° clockwise from north. Its heading reached 74.6° under braking and 160.9° one second after restarting. It drove across the slope and back downhill. It stayed upright and intact. At 0.4 s under brake both front patches were unloaded. At the end of the hold, brake torque was 0.193 N·m left and 0.253 N·m right. At 0.2 s after reapplying power the front right was unloaded and the right belt ran about twice as fast as the left, with zero brake torque. The tape contains no brake commands during the 960 restart ticks. The direction interlock is an unlikely explanation.

The Névé missed the crest in all six straight restarts. Each cell gives the heading one second after brake release and the highest position above spawn during the four seconds of renewed power. The plateau is about 48 cm above the approach.

| Rise at brake request | 72% trigger | 100% trigger |
| --- | ---: | ---: |
| 10 cm | 155.0° / 16.9 cm | 159.3° / 17.5 cm |
| 20 cm | 160.9° / 18.8 cm | 166.0° / 18.1 cm |
| 30 cm | 163.8° / 25.0 cm | 169.0° / 26.4 cm |

At 72% trigger and 20 cm rise, steering halfway left through the first 0.5 s of the restart still produced 160.9° at one second. That suggests testing the motor limits here too. Releasing both controls at 20 cm instead of braking let the Névé roll all the way down. With room for another run-up it then reached 49.2 cm. Sendero held and crested in either version.

**Interpretation and next check.** This is a failed driving task on a demanding [ramp](../../../../app/data/ground_vehicle/airfield_track.json), with no evidence yet of a numerical fault. Its [smooth approach](../../../../app/physics/ground_vehicle/airfield_track.gd#L469) rises 48 cm in one metre with a peak slope near 36°. Repeat on symmetric 8°, 15°, 25° and 35° grades and mirror the cross-slope. Log patch loads, lateral slip, heading and travel at 240 Hz, with finer integration for comparison. Require a straight, controllable restart on the lower grades and a visible explanation of grip loss on the steep one. Retain the possibility of sliding. Check load transfer and lateral resistance before raising friction or fitting a stronger brake.

## P1 · Show what the tracks are doing

**Observed in the 1080p captures.** At Circuit · Bridge, enable Contacts. The plot partially obscures the lower-left speed and time readout. The diagnostic panel labels four wheels and the plot devotes 120 mm of vertical range to a machine with 13 mm of nominal travel. The difference between the displayed front and rear bogies (−1.0 to +1.9 mm) spans about two pixels. At 5.1 km/h the HUD still says the vehicle is ready to drive.

The [dashboard](../../../../app/vehicles/ground/ground_dashboard.gd#L630) uses the magnitude of chassis velocity. The runway pivot at tick 132 reads 0.0 km/h despite a body yaw rate of 4.372 rad/s, about 251°/s. Both numbers make sense, but speed alone hides the manoeuvre. The [plot](../../../../app/vehicles/ground/telemetry_plot.gd) gives the last 240 samples equal spacing even if [render updates](../../../../app/vehicles/ground/ground_scene.gd#L996) skipped different numbers of simulation ticks.

**Fix and check.** Reserve space above the footer based on its actual height. Use a labelled bogie scale with the model's stops marked, and plot by accepted tick. Keep the four diagnostic loads. Offer two small signed belt-speed bars and a brake indicator during training. Test a pivot, reverse, coast and uphill slip. Opposing bars should be visible even at zero chassis speed. Verify equal time spans at 30 and 60 fps, legibility in English and Spanish, and no overlap with gamepad help, damage or recording at 1080p and 720p. Run Sendero and the taller nitro HUD through the same layout check.

**Two shared behaviours to check on the trucks**

- At 9.2 km/h on the bridge the Spanish HUD printed `bridge_deck`. The [solver](../../../../app/physics/ground_vehicle/vehicle_dynamics.gd#L1463) supplies that surface ID and [the title lookup](../../../../app/vehicles/ground/ground_dashboard.gd#L616) passes unknown IDs straight through. Add a translated title and scan every driveable surface in each locale.
- The captured sequence went from Bridge to runway centre after Restart. [Restart](../../../../app/vehicles/ground/ground_scene.gd#L1178) passes no start point, so [the session](../../../../app/sim/ground_vehicle/session.gd#L1563) picks its default. Recovery uses the current start, repairs damage and flags assistance. A driver practising the bridge reasonably expects Restart to retry it. Preserve the active location or name the destination on the button. Test both actions with a pending location change and a recording in progress.

## P2 · Make the first drive teach one useful manoeuvre

The garage presents the machine well. The visible rollers, raised cab, exposed shoes and deck make its scale readable. The [control prompts](../../../../app/vehicles/ground/ground_dashboard.gd#L334) still explain steering like any other electric car. A first-time driver has to discover the pivot, the effect of reducing throttle and the fact that braking cancels steering. Replace the persistent ready message with a short, dismissible lesson. Keep the neutral check on resume.

1. Ask for a 90° pivot inside a painted box. Show the belts counter-rotating. Then back through a gate and turn the nose on command.
2. Hold a line around two offset markers and brake inside a loading bay. Show distance past the line on a miss.
3. Add a gentle side slope and a stop on the way up. End with an optional steep tabletop. Score clean gates, position and recoveries first, elapsed time second. Save a ghost only once replay covers the course and recovery events.

Start with the existing infield and distinguish it from free drive and the physics lab. In a first playtest, give five new drivers one minute each to discover the pivot without coaching. Record success, corrections and resets on both keyboard and pad. Then ask experienced RC drivers to repeat with prompts off. Compare missed gates and overshoot to the same task in Sendero. Real transmitter support deserves a separate trial. The [ground activity](../../../../app/vehicles/ground/ground_scene.gd#L753) currently selects recognized gamepads or keyboard.

**Camera review.** Chase frames both belts well on approach. Orbit gives the best side view of the hardware. Pilot reduces the RC to roughly 40 pixels across and overview to roughly a dozen in the bridge shots. Both help orient the driver, but overview needs an optional heading marker to find the vehicle quickly. The [bumper camera](../../../../app/vehicles/ground/ground_camera.gd) gives a clear approach with no body reference for width. Try a high, close three-quarter view that holds its world heading through a pivot. Test whether drivers can call the next gate and both belt edges over a blind crest. Check motion comfort separately with live play.

## P2 · Make terrain explain grip

**Code review.** The [rig](../../../../app/vehicles/ground/neve_360_model.gd#L178) deserves credit. It places 52 shoes per side, takes up slack at the idler and moves each supported pair of rollers together. The [model](../../../plans/rc-tracked-groomer.md) uses just two linked contact stations per belt. In the six steep restarts, travel stayed between −4.48 and +6.20 mm, within the visual envelope of −5 to +10 mm. Each walking beam stays level relative to the chassis. A rock under one roller cannot rock that beam independently. The game also uses one roller per station for [ground effects](../../../../app/vehicles/ground/ground_effects.gd#L229). The belt instances themselves are absent from that wheel grime list.

Before simulating separate links, drive one belt up a low block, bridge a narrow gap, and cross a diagonal ridge at crawl speed. Capture a side view with contact normals, load, compression and belt speed. Check for early lift, buried shoes, loss of support and travel beyond the visual limits. Prototype a longer contact footprint if the current four stations miss obstacles that look load-bearing. Validate the same route against a filmed model before calling it physically accurate.

The circuit's [mud, tyre grooves and puddles](../RCV-52/README.md) are visual cues. A dark rut alone does not imply less grip. Try two short-lived disturbed strips with crossed scrub arcs during pivots, using real contact, slip and substrate. Leave no marks in the air. Keep the front clear of a blade. Defer deformable snow, thrown belts and towing until a convincing precision course exists.

## Collection and sound

**Art judgment.** Lead with the utility cab. It gives the clearest front and rear cues and makes the load deck meaningful. Titán 900 sells weight, the long blue Veloce GT coupé makes a playful contrast with the tracks, and I would test a stronger nose cue on the dark Khepri shell at pilot distance. Apex 86, Páramo and Selene read as distinct silhouettes. Vermilion and Glacier share geometry. Keep all eight finishes, label them as cosmetic, and make the body choice obvious in Home. The shared mass and collision envelope cannot promise different stability or functional accessories. Check roof and side contact on the tallest and lowest shells before advertising obstacle clearance.

**Signal analysis only.** The [voice](../../../../app/vehicles/ground/neve_360_voice.gd) generates two independent shafts, gear mesh and shoe strikes, mixed into one spatial emitter. In the existing ten-second, 22,050 Hz mono comparison, the revised pivot segment (6.3–7.1 s) measured −29.8 dBFS RMS versus −33.3 in the earlier file. The straight segment (3.3–4.0 s) measured −28.3 versus −27.8. That is useful differentiation before spatial mixing. It says little about fatigue or what survives at pilot distance. Run a loudness-matched listening test with the picture hidden. Ask listeners to identify pivot, one unloaded belt, braking and rolling on dirt versus pavement. Check for tiring high tones and repeated impacts over a continuous five-minute run.

## Verification and evidence limits

Run from the repository root on an [admitted test host](../../../tools/test-hosts.md) with the project imported and the native ground extension available.

```sh
OPENRC_TELEMETRY_DISABLE=1 python3 tools/godot/run_checked.py --timeout 240 -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/rc-monster-truck/rcv53/compare.gd"
```

Check for four `backend native body native` lines, 14 successful replays and `Comparison complete with 0 errors`. These checks establish that the probe ran and replayed its inputs. The handling findings still require reading the measurements.

The local evidence folder `rcv53-neve360-audit-8syam2FV` is kept outside Git. Its `index.html` pairs the two hill runs at brake request, release and one, two and four seconds later. It includes 30 captures, two 240 Hz CSV traces and the comparison log. The rendered Sendero run reached 48.0 cm at one second while the Névé had dropped to 11.0 cm. The local and remote copies of the 137 files in `records/vehicle.sha256` matched. This check covered the selected vehicle files and native binary, without asserting identical checkouts.

- **Replay.** All 14 control tapes reproduced the final vehicle state byte for byte, including the four rolling right turns and ten hill runs. Six of those exact replays reproduce the missed climbs without correction. This covers same-build session state. Audio phase, image matching, replay across platforms, saved file restoration and long runs remain separate tests. The garage offers [telemetry recording and checkpoints](../../../../app/vehicles/ground/ground_dashboard.gd#L265). A watchable slow-motion run with a side camera and belt speeds would make repeated failures useful for practice.
- **Images.** The separate Uranio capture used Vulkan Forward+ on an RTX 3060 Ti at 1920 × 1080. Review `neve-360-garage.jpg`, `neve-360-diagnostics.jpg` and the chase, pilot, orbit, overview and FPV shots from the Bridge start. The five camera views share the state after 120 ticks at 48% normalized throttle. The corresponding chase shots for all three trucks still show the ready message while driving. Compare `neve-360-rollers2.jpg`, `neve-360-pivot-diagnostics.jpg` and `neve-360-recovery.jpg`. The separate rendered Névé climb reproduced brake onset at tick 455 and headings of 74.56° at release and 160.88° one second later. Compare `neve-360-hill-entry.jpg` and `neve-360-hill-{0,240,480,960}.jpg` against the matching `sendero-318-hill-*` shots and each vehicle's hill CSV.
- **Earlier evidence.** The earlier collection's `Checks/high.jpg` covers all finishes. The signal analysis used the retained ride comparison's `Neve360.wav`, `Original.wav` and `demo.csv`, without a listening session.
- **Performance.** The first combined capture process was killed after Névé and Sendero. The 12 GiB guest recorded an out-of-memory kill and shared memory with temporary files and other work. Separate per-vehicle captures completed. This warrants a memory check and establishes neither a game leak nor frame pacing. Profile three cold and three warm Home → garage → drive → Home loops against Sendero with identical settings. Compare peak memory and retained memory at Home, time to first input, 99th-percentile frame and physics tick costs, actual simulation pace and audio underruns. Include sustained pivots and shore contact. The [existing performance work](../../../plans/rc-car-performance.md) on other trucks cannot establish a budget for this rig.
