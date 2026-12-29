# Névé 360 Trail runtime efficiency audit

[RCV-53 audit index](README.md) · 29 December 2026 · Independent review in English

## Engineering follow-up

| ID | Change and verification |
| --- | --- |
| O1 | Reuse the settled track pose during pause. Accepted ticks and reset or restore invalidate it. The [activity test](../../../../app/tests/test_rcv_neve.gd) counts adapter calls across 300 identical parked frames and checks a same-tick reset. Camera and damage updates remain active. |
| O2 | Bake the bridge boxes once on the private reference render course. Compare 357 reference samples with uncached results, including approach and deck geometry. The reference branch was exercised on Linux. Windows hardware remains untested. |
| O3 | Reuse the shaft buffer and accumulate samples while filtering each side. The separate summing pass is gone. The [audio regression](../../../../app/tests/test_rcv_car_audio.gd) covers twin drive, one side and silence. A separate comparison against the archived voice matched all 199,800 stereo frames in 135 blocks across 15 stages. |
| O4 | Preserve imported LOD indices and update compact shadow vertices with the matching dented positions. Fall back to visible geometry if the positions cannot be mapped. The [damage test](../../../../app/tests/test_rcv_damage.gd) passed 308 checks including stock Névé, Titan and MT8. The track view and asynchronous render audit also passed. |
| O5 | Reuse the pre-step and accepted poses while publishing a detached snapshot. An instrumented comparison of the original and revised sessions measured four to two joins on ordinary ticks and six to two while recording. All 678 checks passed across Névé, MT8 and Monster Car 2, including byte-identical recording arrays, recovery, reverse and mutating listeners. The [session test](../../../../app/tests/test_rcv_session.gd) now checks listener isolation during recording. |
| O6 | Compact the ring at half occupancy while retaining birth order, opacity and transforms. The [terrain test](../../../../app/tests/test_rcv_neve_terrain.gd) reproduced two failures before the change and passed all 49 checks afterwards. It checks CPU records and the submitted prefix. |
| O7 | Only schedule a meter redraw when a visible input, scale, language, layout, contact or pivot changes. The [dashboard test](../../../../app/tests/test_rcv_dashboard.gd) covers 300 identical observations, angle-only changes and clearing the angle. Pivot integration still uses accepted ticks. |

The O1–O7 checks measure avoided work and functional equivalence. The following runs measure a separate change to first-use rendering.

## Frame pacing on 29 December 2026

On Uranio, the first OpenGL drive at Circuit · Bridge lost almost three seconds to first-use work. The fix moves the four pivot views, tread material and track meter under the loading cover. It also skips the two additive runway glow rows when their lighting factor is zero. The fixtures remain in place. Dusk restores both rows.

The [drive preparation](../../../../app/vehicles/ground/ground_scene.gd) uses a temporary 100° field of view. A 70° trial took almost the same time to prepare and still hit a 147 ms frame during the pivot. The [sample tread](../../../../app/vehicles/ground/ground_effects.gd) shares the mesh with the live prints and leaves their history untouched. The simulation stays paused throughout preparation.

### Measurements

Godot 4.8 beta 2 (`cafc17a19`), 1920 × 1080, scale 1.0, VSync disabled, no FPS cap and Dummy audio. A scripted chase camera run started at `track_rollers`, after covered preparation and four seconds in the garage. The driver accelerated, braked, pivoted, reversed and pivoted in the other direction. Each run stopped at the first frame reaching 3,840 accepted ticks. The repeat column pools two reset drives. Times measure intervals between process callbacks. They exclude loading and do not measure display scanout.

| Machine and renderer | Physics | First drive FPS | First worst ms | Repeat FPS | Repeat p99 ms | Repeat worst ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Uranio · RTX 3060 Ti · OpenGL before | Native | 193.1 | 1,098.83 | 239.3 | 7.51 | 9.03 |
| Uranio · RTX 3060 Ti · OpenGL after | Native | 239.8 | 15.53 | 239.9 | 7.51 | 9.24 |
| Uranio · RTX 3060 Ti · OpenGL cached relaunch | Native | 240.6 | 8.90 | 238.0 | 7.54 | 9.54 |
| Uranio · RTX 3060 Ti · Vulkan Forward+ | Native | 147.1 | 29.16 | 154.7 | 9.86 | 13.77 |
| DEVIL · RTX 3090 · Windows OpenGL before | GDScript reference | 4.4 | 2,381.76 | 4.6 | 350.53 | 358.80 |
| DEVIL · RTX 3090 · Windows OpenGL after | GDScript reference | 4.8 | 355.42 | 4.8 | 331.59 | 362.61 |
| DEVIL · RTX 3090 · Windows OpenGL after | Native MinGW | 231.2 | 9.48 | 235.4 | 7.50 | 8.99 |

Uranio used an exclusive turn and a private Weston/XWayland display. The OpenGL pair started with empty GL shader caches. Frames over 50 ms fell from five to zero on the first drive. All 11,513 frames after the fix stayed within 16.67 ms. The [GOD TEST timing rule](../../../../tools/godtest/frame_pacing.py) still counted 14 short spikes on the first drive and 18 across the repeats. The cost moved into covered preparation, from 66.02 s to 76.13 s on a cold launch. Relaunching with the cache brought that stage down to 1.59 s. These are preparation times only.

For Vulkan, the standalone probe initially omitted the host node that [defers pipeline cache writes](../../../../app/render/pipeline_cache_gate.gd). That probe hit a 61.3 ms frame on the second drive. Repeating with the ground session under `AppRoot.ground_vehicle` confirmed deferral in all three runs. Two frames exceeded 16.67 ms on the first drive and none did on the repeats. The cache policy already exists in the game.

DEVIL's first two Windows runs used the GDScript reference because the checkout lacked a matching DLL for the tracked model. The physics callback averaged 207 ms per frame on the baseline repeats and 201 ms after the presentation change. Each 16 s drive took about 67 s. Driver cache state was uncontrolled, so the first-drive difference cannot be attributed solely to presentation changes.

### Windows native follow-up

The [MinGW development build](../../../../research/rc-monster-truck/native/README.md#windows-development-with-mingw) passed the float64 load check and 48,414 parity checks. The [installed integration test](../../../../app/tests/test_rcv_native_steps.gd) passed 224 checks on Windows, including native and reference trajectories. The [CI check](../../../../tools/ci/check_rcv_native.py) now requires the Névé pass marker alongside the general native steps marker.

The exclusive Windows performance run used the same route and settings as the reference run with the presentation changes. The probe required `evaluate_tracks_v2`, a native session identity and one native body step per accepted tick. It counted 3,840 of 3,840 on each drive. Each run took 16.00 s and ended at the same recorded position. Covered preparation took 2.57 s.

The two repeats averaged 235.41 FPS with 0.887 ms in physics and 1.346 ms in the ground scene's process callback per frame. The slowest 1% averaged 124.26 FPS. None of the 11,232 frames across all three drives exceeded 16.67 ms. The relative timing rule still flagged 23 short spikes on the first drive and 36 on the repeats. These measurements cover the editor with a `template_release` extension on this machine. They do not establish packaged MSVC performance or rank the GPUs.

[Presentation](../../../../app/tests/test_rcv_presentation.gd), [terrain](../../../../app/tests/test_rcv_neve_terrain.gd), [Névé](../../../../app/tests/test_rcv_neve.gd), [effects](../../../../app/tests/test_rcv_effects_activity.gd), [marker optics](../../../../app/tests/test_landscape_marker_optics.gd), [field lights](../../../../app/tests/test_world_field_lights.gd) and [cache policy](../../../../app/tests/test_pipeline_cache_gate.gd) passed 385 checks. The local `neve-fps-2fhytpR4` evidence directory contains the initial probe and selected traces. Its draft patch predates the marker fix. The table above reports the measured runs for the current source.

## Original review

The reviewer received a fresh context and inspected the working tree based on `d0b99ff92` before these fixes. References to line numbers, local probes and outstanding work below describe that snapshot. The follow-up above records the subsequent changes.

This review covers the working tree, including local changes and all seven shell assets. It uses source inspection and GLB index counts. **No application runs, profiler captures or benchmarks were performed.** Counts below describe work requested by the code. They do not establish frame times, GPU submissions or missed deadlines. Severity reflects the likely scope and frequency of the cost.

## O1 · Medium · Garage repeats the entire track pose every frame

`app/vehicles/ground/ground_scene.gd:1018–1041` sets interpolation to 1 while paused, then calls `draw()` on every render. In `app/vehicles/ground/neve_360_model.gd:191–329`, two `_pose_side()` calls perform eight hull iterations, place 104 shoes and issue 104 `MultiMesh.set_instance_transform()` calls. Four supported bogies also trigger eight road queries. At 60 fps, a stationary Garage view requests 6,240 shoe writes and up to 480 rocker samples per second. The wheeled MT8 has no equivalent shoe loop.

This spends CPU time while the player inspects the vehicle or reads controls. Draw the settled pose once on pause. Invalidate it on a new accepted pose, reset, restore, recovery, model or road change. Keep the camera, lighting, menu and pending damage work live. During motion, compare the existing setters against two reusable packed belt buffers before adopting a more complex upload path.

**Check** — Count shoe writes and rocker samples across 300 unchanged paused frames after settling. Both should be zero. Check the first frame after resume, same-tick restore, reverse, phase wrap and one-sided support against `app/tests/test_rcv_neve_terrain.gd`.

## O2 · Medium · Windows rebuilds bridge geometry for individual road samples

`app/vehicles/ground/ground_scene.gd:274–278` retains reference rendering on Windows because terrain results differ. `app/sim/environment.gd:157–164` consequently routes through `AirfieldCourse.sample()`. In `app/physics/ground_vehicle/airfield_course.gd:444–455,490–504`, a query within bridge reach rebuilds the deck and two curb boxes when `bridge_boxes` is absent. `app/physics/ground_vehicle/airfield_track.gd:212–230` first constructs three part dictionaries.

A fully supported Névé with effects enabled samples eight rocker footprints, four effect stations and the vehicle centre per moving frame, before camera, shadow or debug queries. If all 13 points are within reach, that produces **39 part dictionaries and 39 oriented box dictionaries per frame**. This occurs precisely where the precision trail asks the player to manoeuvre carefully.

Bake the boxes once into the private render course, reusing the existing `_bridge_boxes()` implementation. Preserve the Windows reference terrain calculation, per-point deck selection and public mutable-course sampler semantics.

**Check** — Count one bridge preparation per course and zero during steady driving. Compare height, normal, surface ID and wall membership above, below and beside the deck on Windows. Repeat with the MT8 and verify an unchanged course without a bridge.

## O3 · Medium · Two active tracks multiply main-thread audio work

`app/vehicles/ground/ground_scene.gd:1075–1086` calls `CarAudio.refill()` synchronously. `app/vehicles/ground/neve_360_voice.gd` runs one electric motor loop and one `Belt.mix()` loop per active side, then allocates a right-side buffer and walks it again to sum both sides. Each belt integrates the shaft speed ramp a second time. `app/audio/car_voice.gd:207–247` can add a shared road and impact pass.

At 22,050 source frames/s, sustained dual-track operation entails **110,250 motor, belt and summing loop iterations/s**, before the optional road mix. A wheeled electric voice uses 22,050 motor iterations/s. A maximum 4,096-frame refill concentrates up to 20,480 tracked iterations in one render callback. These are unlike operations, so their ratio does not predict the timing ratio. Large refills could compete with rendering after a slow frame.

Profile dual-track refills first. Reuse right-side storage and preserve silence on early returns. If synthesis is material, fuse motor and belt synthesis around one shaft ramp per side in a native block routine, retaining the reference implementation, independent phases, seed sequences, filters and output fade.

**Check** — Record refill duration by block size, queue depth and generator skips during straight driving, pivots, one stopped belt, coast and pause/resume. Extend `app/tests/test_rcv_car_audio.gd` with matched PCM comparisons across different block boundaries, including transitions from two active sides to one.

## O4 · Medium · Damage discards imported mesh optimizations

All seven `app/assets/vehicles/neve-360/*.glb.import` files request generated LODs and shadow meshes. `app/vehicles/ground/ground_damage_view.gd:165–177,217–228` replaces the whole shell after a dent, rebuilding every surface with an empty LOD dictionary and no shadow mesh. Even unchanged lights and glass pass through this rebuild. The source shell ranges from 18,886 triangles on Apex 86 to 36,944 on Titan 900, with 18,999 on stock. Actual imported LOD coverage remains unverified.

A dent can increase distant-view geometry and shadow processing until repair. Capture the imported LOD index sets when available and reuse them where vertex indexing remains unchanged. Build a matching deformed shadow mesh only where profiling justifies it. Reusing the intact shadow shape could make dents disagree with the silhouette.

**Check** — Compare imported and damaged surface LODs, shadow geometry, visible triangles and GPU frame times at matching chase and overview distances. Test stock, Titan 900 and the MT8. Extend `app/tests/test_rcv_damage.gd` to verify material preservation, valid indices, restoration of the original mesh and safe exit during deformation.

## O5 · Low · The shared ground session repeatedly joins identical state arrays

`app/sim/ground_vehicle/session.gd:67–74,507–587,1222–1229,2412–2415` implements `_state` as a fresh body duplicate followed by an append of the continuous state. An ordinary accepted tick with signals enabled joins four times for validation, previous state, next state and publication. Recording adds two more joins. At 240 Hz this is **960 joins/s normally and 1,440 joins/s while recording**. The Névé state contains 31 doubles.

Reuse the local `previous_state` for pre-step validation and `next_state` for recording and detached publication. Keep public snapshot isolation, rollback and the full accepted-tick signal contract. The smaller allocation count benefits every ground vehicle.

**Check** — Count two session joins per ordinary accepted tick with and without recording. Verify byte-identical replay, recording, damage and event histories on Névé and MT8. Test a rejected tick and a listener that mutates its received snapshot.

## O6 · Low · Track impressions can retain invisible geometry after a busy stretch

`app/vehicles/ground/ground_effects.gd:885–994` uses a bounded 256-slot ring. `TrackPrints.advance()` fades expired slots to zero alpha and decrements `count`, but only lowers `visible_instance_count` when the entire pool empties. `press()` only increases the visible prefix. Once full, a few continually renewed marks can keep all 256 slots submitted. Each mark has 18 transparent triangles, for up to 4,608 source triangles even with few live marks.

This is a small, bounded cost during slow driving after a fast dirt run. If a GPU capture shows material overhead, compact only when the live count falls well below the submitted count, preserving timestamps and order. Avoid adding a full buffer rewrite every frame.

**Check** — Fill the pool, slow down for longer than the two-second lifetime and compare live versus submitted instances. Verify fade, wrap, pause, airborne gaps and reset in `app/tests/test_rcv_neve_terrain.gd`.

## O7 · Low · The track meter redraws unchanged information

`app/vehicles/ground/ground_dashboard.gd:104–112,159–194,867–936` recomputes both contact labels and queues a redraw every visible frame, including stationary driving and paused diagnostics. The redraw formats speeds, brake values and optional independent requests, and draws two 48-segment arcs during a pivot. `telemetry_plot.gd:observe()` already suppresses repeated ticks. `precision_trail.gd:observe()` keeps scoring at 240 Hz and updates guidance at 12 Hz plus transitions.

Compare the meter’s displayed values and geometry before requesting a redraw. Keep `observe_pivot()` on every accepted tick so a dropped frame cannot lose a turn. Update immediately on contact, brake, control mode, language or pivot-hold changes.

**Check** — Count zero repeated meter redraws over an unchanged 300-frame interval. Verify immediate support warnings, signed speed, pivot wrap and hold expiry at multiple render rates with `app/tests/test_rcv_dashboard.gd` and `app/tests/test_rcv_precision_trail.gd`.

## Verification priorities

Start with paused pose reuse and Windows bridge preparation. Both remove demonstrably repeated work without altering vehicle dynamics. Measure audio and damaged-shell costs before commissioning larger changes. For paired runs, use 1920×1080 on the same real device and renderer, record the active physics backend and native step counts, and compare median and p95/p99 frame times using identical controls and cameras.

Existing safeguards worth retaining include the two live belt `MultiMesh` instances, bounded wet-effect pools, Home’s parked track mesh, explicit trail removal and pending damage-job cleanup. Source inspection found no clear unbounded scene leak. Verify repeated Home → Garage → Precision Trail → Home cycles with live node, orphan, resource and memory counts after warmup.
