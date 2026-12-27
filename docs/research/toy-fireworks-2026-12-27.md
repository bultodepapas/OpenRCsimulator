# Toy rocket flight trials | 27 December 2026

## Implementation follow-up

**27 December 2026, later build.** Losing sight of a distant toy is expected in RC flight. The [pilot decision](../decisions/presentation.md#keep-rc-toy-tracking-under-pilot-control) supersedes the initial suggestion of a marker. The [updated plan](../plans/toy-fireworks.md) separates implemented behavior from further experiments. The [original study](#original-study) records the earlier build.

### Flight and contact checks

- On Uranio the direct Stik observer on Vulkan Mobile at 1920×1080 saw a night High salvo finish with six ground contacts, two launch photos and two impact photos. One clean run delayed image workers by 3.87 to 6.38 seconds and still produced the four distinct JPEGs. The final repeat produced them on draws 11, 12, 102 and 108. An intervening run wrote the photos and timed out after the last game marker. That run failed the checked runner and is excluded. The shared GPU also had other workloads, so these runs establish functionality only.
- A separate scripted **M**, then **6** on the Stik followed a single rocket during afternoon and night flights, including coast and the beginning of the burst. The rig returned to pilot view. The camera remained on the airplane in the normal salvo. All six impact origins were outside the pilot frustum. The new motion gave about 2.604 s to ground for the rocket and 2.428 s for the bomb in that scenario. The aircraft used the installed native stage. Its older library lacked the new toy class, so the display used the GDScript reference.
- On Ángela, headless God Test through Home on the reference backend passed the Standard Stik salvo (6/6, cleanup by tick 1363) and Corsair pair (2/2, tick 1530). Each reported zero engine errors and warnings. An initial Corsair copy lacked alternate paint imports. Its failed load was discarded and all thirteen model imports were supplied for the repeat. Sound was muted throughout.
- The [motion test](../../app/tests/test_toy_firework_motion.gd) passed 402 checks on Uranio with the research kernel and on Ángela with an isolated build of the same C++ class. It compares position and velocity with the selectable reference every tick for five seconds for each type. A second matrix uses five bank angles, three winds, 20, 30, 60, 120 and 240 Hz draws, plus one-second catch-up. The largest level Stik mesh-to-floor gap was **2.536 mm**. Contact times agreed within 20 µs. First-frame twist relative to shortest-arc transport rounded to 0.0000°. These are software and fit checks, with estimated drag and thrust.
- The [crossing test](../../app/tests/test_toy_aircraft_contacts.gd) passed 58 checks. A scripted Stik crossing the rocket path at 12 m/s triggered a local pop at all five normal rates. A one-metre vertical offset gave five ground contacts. The fixture uses the companion interface and coarse visual boxes. There was no live network encounter. The [camera test](../../app/tests/test_firework_camera.gd) covers airplane, helicopter and blimp inputs, zoom, obstruction, pause, reset and return. The equipment, camera route, history, controls reference, overlay, replica and asynchronous capture checks passed. The full app suite and physical transmitter tests remain open.

### Four-rocket cost after the change

Same M1, Metal Mobile, 1920×1080, scale 1, High, four Radioactive rockets, no scene or capture. The harness checks foreground focus and uses VSync. The CPU timer covers the display call. The GPU timer covers the viewport. These timings cannot establish frame rates for a complete flight. The new path and framing differ physically from the old arc. Compare equal ages in the same framing rig. Each row pools three warm rounds after discarding the first. Ages 0.125–0.3375 s include 54 samples, 0.900–1.025 s include 30, and 1.475–2.3375 s include 210.

| Sample window | Toy implementation | CPU p50 / p95, µs | GPU p50 / p95, ms | Draws |
| --- | --- | ---: | ---: | ---: |
| Early flight | Previous | 196 / 203 | 1.628 / 2.190 | 8 |
| Early flight | New reference, repeat | 219 / 229 | 1.290 / 1.448 | 8 |
| Early flight | New C++ | 193 / 203 | 1.286 / 1.432 | 8 |
| Coast | Previous | 194 / 205 | 1.473 / 1.979 | 8 |
| Coast | New reference, repeat | 207 / 216 | 0.882 / 0.930 | 4 |
| Coast | New C++ | 174 / 181 | 0.856 / 0.926 | 4 |
| Burst | Previous | 90 / 119 | 0.818 / 1.003 | 4 |
| Burst | New reference, repeat | 101 / 114 | 0.831 / 1.001 | 4 |
| Burst | New C++ | 102 / 110 | 0.823 / 0.873 | 4 |

The first new reference run had 1.327 ms early GPU median and a 1.067 ms CPU p95 outlier. Its repeat had a 2.852 ms Standard burst GPU p95. At 2560×1600 the High early GPU median changed from 3.793 to 3.071 ms on the reference, with 1.386 ms during coast. Standard early CPU p95 hit 2.868 ms on that run. In a further 1080p reference control after the final lifecycle change, the High early median was 210 µs CPU and 1.320 ms GPU, with 2.465 ms CPU p95. The 2560×1600 native High repeat measured 195 µs CPU and 3.048 ms GPU early, then 177 µs and 1.359 ms in coast. Background system activity varied. The shorter burn removes four trail draws during coast, while the extra contact and orientation work increases reference CPU cost. The burst shows no clear GPU improvement. No change to the native aircraft admission or installation policy was made. The native timing used only the new binding in a disposable ARM64 extension with a runtime class assertion.

## Original study

The camera followed the airplane while the confetti origin fell outside the view in every sampled burst frame of the two clean rendered flights. A close-up showed that the effect did fire. The next visible problem was a roll discontinuity when firing from a bank.

[Prioritized improvement plan](../plans/toy-fireworks.md) · [Current controls](../FIRST-LAUNCH.md#toy-fireworks)

## Test boundary

Working tree based on `63c71775e` with the seven paints and concurrent changes. Pinned Godot 4.8 beta 2, build `cafc17a19`. The SHA-256 of [toy_fireworks.gd](../../app/render/toy_fireworks.gd) was `670330685f3e00d904a8afc4625e548a601a6579663a779ad953f6896b4ad279`. The tests used private profiles and disabled product telemetry. No game code or flight characteristics changed in the study.

- Uranio ran a 1920×1080 Wayland session on the RTX 3060 Ti, Vulkan Mobile, Low scenery. A checked test started the stock Stik airborne at Club Field and attached the [God Test observer](../../research/performance/godtest/fireworks.gd) directly to the flight. It used real X and M viewport events. The airplane reported the native backend. The toy was always a GDScript display.
- Ángela ran headless God Test with an M1 and the GDScript reference backend. This covered startup, Home, flight and exit. The Mac requested native execution but reported an unsupported configuration. Ángel was busy with other CPU work and remained untouched.
- These were scripted player actions and controlled fixtures. Audio was muted. Sound evidence covers stream selection, bus, playback and release. It cannot establish perceived loudness. No human pilot assessment or live multiplayer encounter took place.

## What the pilot could see

| Light and load | Rocket travel | Rocket flight time | Body centres in view, all toys | Frames with any burst origin in view |
| --- | ---: | ---: | ---: | ---: |
| Afternoon, Cinema sunset, Standard, X then M | 83.85 m | 2.462 s | 121 / 134 | 0 / 137 |
| Night, Radioactive, High, four M presses on one tick | 83.85–83.86 m | 2.462 s | 222 / 256 | 0 / 100 |
| Sunset, Black cat, Standard, one M press, exit timeout | 83.85 m | 2.462 s | 61 / 70 | 0 / 106 |

The first two runs passed the checked runner. Together they put the body centre in frame for 343 of 390 airborne samples and the impact origin in frame for **0 of 237 burst frames**. In the afternoon the bomb covered 35.13 m in 2.325 s. All six toys across these two runs made ground contact, switched to the pop cue and freed their voices. The afternoon flight cleared by tick 1497 and the night flight by tick 1332. The last row is partial evidence only. Photos and a completed shot record were written before the process stalled on shutdown.

The script sampled the pilot camera frustum once per process callback. Each airborne toy contributes one body sample per callback. A burst frame counts once even with four simultaneous bursts. We checked the origin, without testing individual ribbons, depth occlusion, the magnifier or eyesight. The camera follows the Stik at roughly 15 m/s. The rocket starts near 34 m/s, then falls toward the field while the camera stays high. A pilot can still get a good launch view and miss the payoff.

The close-ups exposed separate visual issues. Side-on Standard smoke formed separated puffs. At about 34 m/s the current 0.48 s history gives 0.34 m between 48 puffs versus 0.17 m with 96. In the night salvo the overlapping flame and smoke were easy to see, the dark parts of the bodies were difficult to separate, and the four confetti bursts visually merged. These are observations of specific views. Day and night also differed in load, paint and quality.

## Aircraft crossings and control shots

The fixture loaded the stock [parked Stik](../../app/scenery/parked_aircraft.gd) and its authored multipart volume. It launched one rocket from a Stik rack at 2 m with 15 m/s inherited forward speed. The target faced across the shot. Its body centre coincided with the nominal path at 0.35 s or was displaced 1 m up. We repeated all four configurations at 20, 30, 60, 120 and 240 presentation updates per second.

| Target | Production display | Independent relative-motion check |
| --- | --- | --- |
| Registered static airplane | 5/5 contacts with part 02 at 0.32691 s | 5/5 intersections |
| Static airplane, one metre high | 0/5 airplane contacts | 0/5 intersections |
| Moving airplane model, 12 m/s across the path | 0/5 airplane contacts, then ground at 0.50401 s | 5/5 intersections |
| Moving model, one metre high | 0/5 airplane contacts | 0/5 intersections |

The moving case used a scripted scene mesh, without a static collision entry. A second calculation subtracted the target displacement from each segment endpoint and queried the same stock volume in its rest frame. It was independent of the display decision and reused the game's segment tester. This demonstrates the missing input for moving aircraft. It does not measure AI pilot behaviour or network latency. [Main](../../app/main.gd) passes scenery into the [camera sweep](../../app/render/camera/camera_collision.gd). Moving aircraft never enter this call. Parked models can be part of [scenery collision](../../app/scenery/collision_world.gd). Neither route sends damage back to the aircraft.

## Motion and fit

A second fixture launched from a 30 m level rack with 15 m/s forward velocity at 1023.75 s, crossing the shader clock wrap. It combined five bank angles, the same five presentation rates and three render wind vectors with X components of −8, 0 and +8 m/s. There were 75 trajectories. Only shader wind changed. This isolates direct sensitivity of the toy and says nothing about wind changing the parent aircraft's motion.

| Bank | First change in the body's up vector at 60 Hz | Contact time |
| ---: | ---: | ---: |
| 0° | 2.80° | 2.3250 s |
| 45° | 45.10° | 2.3526 s |
| 90° | 90.01° | 2.4516 s |
| 135° | 134.93° | 2.5673 s |
| 180° | 177.75° | 2.6287 s |

The angle includes pitch. The defect is clearest near inversion. The first update reconstructs a world-up frame from velocity and discards rail roll. For any one bank, contact time spread across all rates and wind settings stayed below 0.002 ms. Varying shader wind alone never changed a trajectory. The height lock rejected 0.99 m and 1.00 m and admitted 1.001, 1.10 and 2 m.

The current launch inherits centre velocity, adds 1.5 m/s down the local rack axis, then adds 19 m/s forward for a rocket. Both types use constant gravity. The [exhaust shader](../../app/render/toy_exhaust.gdshader) repeats that path until impact, even though the launch cue lasts only 1.10 s at nominal pitch. The fixed-wing path combines an interpolated rendered mount and committed centre velocity. This is a potential source of separation during fast rotation, beyond the measured roll change.

The Stik scale is 0.60. The collision sphere has a 24 mm radius, while the 300 mm rocket mesh scales to 180 mm in length. Transforming the mesh vertices to the ideal velocity-aligned pose at the detected flat-ground contact put the lowest vertex about 31 mm below the plane. This is a reconstructed shape mismatch. The display hides the mesh on contact, so the result does not establish a visible buried frame.

## Capture reliability

The original asynchronous observer saved the four-rocket night launch but missed its impact. The image worker started about 6.42 seconds after readback readiness. The observer holds a single writer and declines another photo until it finishes. All four impact and cleanup records existed. A separate synchronous close-up observer captured launch and impact in a fresh flight. The same method captured both toys in the afternoon. Readback runs are excluded from timing comparisons.

The first time-of-day trials supplied a flag only to the flight node. [World conditions](../../app/render/world/conditions.gd) read the process arguments, environment or Home selection. Those captures used legacy light and were excluded from the light comparison. Subsequent runs specified the preset at the world boundary and checked the resolved time and installed lighting. Two earlier flight processes and one early crossing process wrote results but timed out during shutdown. The repeated crossings and both primary flights exited cleanly.

## CPU and graphics

Ángela ran a separate close-up experiment on the Apple M1, Metal Mobile, scale 1.0, VSync enabled on AC power. The built-in display was 2560×1600, the desktop reported 2880×1800 and the checked windows and viewports were 1920×1080 and 2560×1600. The app retained focus. The Mac reported no thermal warning. Other OS services ran in the background.

The harness mounted the Radioactive kit, fired four rockets together from 7 m, then framed the trails and the bursts from fixed offsets. It advanced the display clock by 1/80 s per sample. This isolates display submission and drawing, with a constant floor, no other scenery, no audio, no aircraft simulation and no image capture. Each resolution used four rounds, alternating Off → Standard → High and the reverse. We excluded round zero, then pooled 50 airborne and 70 burst samples per setting per round. The CPU timer surrounds the four-toy `present` call. GPU time is for the whole test viewport. No inference about full-field FPS follows from these numbers.

| Window and phase | VFX | CPU p50 / p95, µs | GPU p50 / p95, ms | Draws | Primitives |
| --- | --- | ---: | ---: | ---: | ---: |
| 1080p flight | Off | 144 / 151 | 0.874 / 0.947 | 4 | 11,744 |
| 1080p flight | Standard | 197 / 207 | 1.222 / 1.319 | 8 | 12,224 |
| 1080p flight | High | 197 / 220 | 1.601 / 2.188 | 8 | 12,608 |
| 1080p burst | Off | 61 / 65 | 0.637 / 0.687 | 0 | 0 |
| 1080p burst | Standard | 92 / 96 | 0.770 / 0.861 | 4 | 1,024 |
| 1080p burst | High | 90 / 96 | 0.814 / 0.914 | 4 | 2,048 |
| 2560×1600 flight | Off | 148 / 2,992 | 1.351 / 4.731 | 4 | 11,744 |
| 2560×1600 flight | Standard | 203 / 275 | 3.005 / 3.099 | 8 | 12,224 |
| 2560×1600 flight | High | 196 / 221 | 3.737 / 3.839 | 8 | 12,608 |
| 2560×1600 burst | Off | 57 / 66 | 0.981 / 1.027 | 0 | 0 |
| 2560×1600 burst | Standard | 96 / 105 | 1.213 / 2.261 | 4 | 1,024 |
| 2560×1600 burst | High | 93 / 107 | 1.288 / 1.329 | 4 | 2,048 |

Standard and High use the same draw count. At 1080p the airborne median GPU difference was about 0.38 ms compared with about 0.04 ms during the burst. Start with transparent trail coverage and overlap. A GPU capture is needed to separate fill, shader and blending costs. High's three airborne medians were 2.066, 1.590 and 1.594 ms, so avoid interpreting the pooled median as a stable device limit.

A second 2560×1600 run returned airborne GPU medians of 1.343, 3.022 and 3.735 ms for Off, Standard and High. The Off spike disappeared on the repeat, with p95 falling to 156 µs CPU and 1.414 ms GPU. The High burst GPU p95 rose to 4.561 ms despite a similar median of 1.290 ms. Both outliers warrant a longer trace with scheduling and GPU counters before attributing them to the effect.

The CPU experiment varied only the conservative upper bound used to skip ground work. With four level rockets from 30 m, 60 Hz presentation and a flat zero-height floor, the display made 58 height callbacks through the first rocket's impact with a tight bound and 4,506 with a deliberately loose 50 m bound. That is a workload sensitivity test. It does not establish that Club Field has the loose bound or that lookups dominate frame time. Count calls by location before considering conservative cell bounds or a native batch query. Preserve the existing narrow-ridge, bank and water checks.

All seven paint pairs had one surface per body. Rocket geometry ranged from 2,580 to 4,024 triangles and bombs from 2,656 to 4,124. The larger paint did not require additional material draws. Compare the projected body size and actual GPU cost before adding a new mesh tier.

## Functional coverage and reproduction

| Ángela, headless | Launches / ground impacts | Paper per impact | Last cleanup tick |
| --- | ---: | ---: | ---: |
| Ugly Stik, Standard full salvo | 6 / 6 | 128 | 1329 |
| Corsair, Standard pair | 2 / 2 | 128 | 1493 |
| Ugly Stik, night, Off, rocket salvo | 4 / 4 | 0 | 1329 |
| Ugly Stik, Reduced full salvo | 6 / 6 | 0 | 1328 |

All four completed with valid functional data, zero engine errors and warnings, and performance unqualified. The [focused check](../../app/tests/test_toy_fireworks.gd) reported zero failures, including helicopter and blimp routes, radio rearming, waves, terrain, thin obstacles, folding wings, crash and reset. No full suite was run.

Use an isolated fully imported checkout and the pinned engine on an [available host](../tools/test-hosts.md). These are the functional cases. Pass the host's pinned editor with `--godot` if the standalone resolver needs it.

```sh
export OPENRC_TELEMETRY_DISABLE=1
export PATH="$PWD/tools/godtest:$PATH"
godtest run corsair-fireworks --headless --scene-detail low --vehicle jensen-das-ugly-stik-60 --salvo
godtest run corsair-fireworks --headless --scene-detail low
godtest run corsair-fireworks --headless --scene-detail low --vehicle jensen-das-ugly-stik-60 --time night --fireworks rockets --salvo --firework-vfx off
godtest run corsair-fireworks --headless --scene-detail low --vehicle jensen-das-ugly-stik-60 --salvo --firework-vfx reduced
```

For the stock photo route use the [capture scenarios](../../tools/godtest/README.md#corsair-fireworks). The direct pilot-camera, synthetic crossing and display-cost experiments above used separate research harnesses. Standard God Test alone does not measure them.

**Exclusions.** Partial import caches initially omitted a motor mesh, vegetation data, alternate Corsair paints and ambient audio. Repeating with the required assets resolved the tested cases. We switched the Off and Reduced runs to the Stik, so there is no Off result for the Corsair. An experimental harness allocated an unused target outside the scene in its timing branch. We removed that allocation and reran the Mac tests. The shared RTX device gained a competing workload during the first timing trial. We discarded those times. Another job occupied the guest during the retry. The Linux captures retain visual and event evidence only.
