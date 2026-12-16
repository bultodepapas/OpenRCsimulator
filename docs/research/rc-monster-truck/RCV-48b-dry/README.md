# RCV-48b · Dry wheel and hull queries, 16 December 2026

The [first comparison](../RCV-48b/README.md) moved lake preparation out of repeated queries. This second change removes the script loop and surface dictionaries for eligible dry contacts. Both cars use the [same prepared C++ sampler](../../../../research/rc-monster-truck/native/README.md#prepared-contact-batches). The center still supplies walls and environmental observations. Wheel and hull counts, stage order, endpoint, 240 Hz clock, wet substeps, tire solver, damage, recording and rendering stay intact.

## Ángela with recording and scenery

Each row uses three 480-tick mixed-control drives per build with the lake and 6,231 collision proxies installed. Times cover the full `Session.tick_once` call in a headless session. The table shows medians of run means and p95s, and the largest single tick. No tick in these eight cases exceeded 4.167 ms.

| Vehicle and spawn | Mean µs before → after | Reduction | p95 µs | Worst µs |
| --- | ---: | ---: | ---: | ---: |
| Bisonte runway | 1,056 → 594 | 43.8% | 1,252 → 791 | 1,357 → 939 |
| Bisonte track start | 1,091 → 551 | 49.5% | 1,274 → 754 | 1,503 → 870 |
| Bisonte technical | 1,340 → 933 | 30.4% | 1,925 → 1,695 | 2,208 → 1,975 |
| Bisonte rollers | 1,047 → 568 | 45.8% | 1,209 → 734 | 1,391 → 882 |
| Nitro runway | 1,213 → 609 | 49.7% | 1,270 → 656 | 1,467 → 876 |
| Nitro track start | 1,329 → 671 | 49.5% | 1,432 → 776 | 1,602 → 929 |
| Nitro technical | 1,288 → 674 | 47.7% | 1,393 → 779 | 1,718 → 924 |
| Nitro rollers | 1,253 → 638 | 49.1% | 1,376 → 762 | 1,591 → 945 |

At 240 ticks per second the runway difference amounts to about 111 ms for Bisonte and 145 ms for Nitro per simulated second on the calling thread. The measurements exclude live scene listeners, display and audio. All eight new means remain above the 500 µs goal. On the lighter track-start tests without recording, lake or scenery, Bisonte went from 833 to 433 µs and Nitro from 1,219 to 699 µs. These use different inputs for each car.

## Scenery guard

An initial rule required every contact to be in an empty scenery bin. It allowed zero packed requests at track start on either car. [SceneryWalls](../../../../app/physics/ground_vehicle/scenery_walls.gd) now reserves space for every authored wall, validates the frozen bins and flags only bins whose unfiltered contents could exceed the remaining capacity. A possible overflow retains the full ordered lookup and its diagnostics. The center still receives actual nearby walls even in sparse bins.

In separate diagnostic drives the revised rule allowed 2,398 packed handoffs for Bisonte and 2,400 for Nitro at track start. On Bisonte's technical course the count rose from 844 to 1,896. These are counts of successful requests, including endpoint work. The two guard variants produced the same recorded fingerprints. Only the final rule contributed candidate timings.

## Water and tail risk

Each immersion run covers 2,880 ticks including the approach. The two wet drives recorded positive immersion. Counts below combine three runs per car. Small changes in the tails warrant longer tests.

| Drive | Mean µs | p99 µs | Worst µs | Ticks over 4.167 ms | Longest run |
| --- | ---: | ---: | ---: | ---: | ---: |
| Bisonte immersion | 3,038 → 3,035 | 3,442 → 3,476 | 3,665 → 4,461 | 0 → 2 | 0 → 1 |
| Nitro immersion | 3,121 → 3,061 | 4,095 → 4,103 | 5,588 → 5,228 | 49 → 54 | 2 → 4 |
| Bisonte shore, ticks 377–480 | 2,960 → 2,990 | 3,277 → 3,308 | 3,327 → 3,453 | 0 → 0 | 0 → 0 |

The last row isolates the two-substep part of the shorter recorded approach with no scenery world and zero positive immersion. The dry optimization has no demonstrated wet benefit. Measure the eight environmental cells and friction separately before changing either. Retain the [wet acceptance tests](../../../plans/rc-car-performance.md#shoreline-and-obstacles).

## Uranio at 1080p

[God Test results](uranio.json) cover one fresh process per configuration on a Ryzen 5 5500 and GeForce RTX 3060 Ti with driver 620.70.10, Forward+ Vulkan and a dedicated Weston GL/Xwayland virtual display. Each comparison uses the native ground extension, Club runway, calm day, classic sky, seed 1253, medium detail, chase camera, borderless 1920×1080 window and viewport, 100% 3D scale and VSync off. Physical presentation and input latency remain unmeasured.

| Uncapped drive | FPS | 1% low FPS | p95 / p99 ms | Worst ms | Physics µs per tick | Median GPU readback ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Bisonte control | 187.0 | 47.4 | 7.33 / 9.44 | 49.18 | 1,741 | 4.79 |
| Bisonte candidate | 192.4 | 53.0 | 6.52 / 8.49 | 39.88 | 920 | 4.89 |
| Nitro control | 118.0 | 27.8 | 10.81 / 19.14 | 70.94 | 2,021 | 4.97 |
| Nitro candidate | 163.2 | 37.5 | 8.46 / 11.48 | 76.37 | 1,006 | 5.13 |

FPS and frame percentiles cover the complete drive phase including entry and braking. For phase-valid frames ending in that phase, divide summed physics phase time by total physics ticks. This includes other scene work beyond the Mac session timers. GPU readings can repeat and overlap CPU waits. Bisonte already had high GPU utilization. Nitro drew more frames and GPU utilization rose. These single runs support a CPU improvement. They show no reduction in GPU work per frame.

The worst uncapped Nitro candidate frame ended 136 ms into the drive. It included 12 ticks, 12.63 ms of physics and **51.99 ms in the render phase** including waits. After the first second the worst Nitro interval fell from 14.68 to 11.09 ms. Keep the [entry investigation](../../../plans/rc-car-performance.md#rcv-48e--find-the-first-expensive-frame) separate.

| 60 FPS cap | FPS | p95 / p99 ms | Physics ms per frame | Approximate process CPU | Device GPU |
| --- | ---: | ---: | ---: | ---: | ---: |
| Bisonte control | 59.0 | 17.24 / 26.92 | 6.63 | 58.8% | 38% |
| Bisonte candidate | 59.6 | 17.19 / 18.02 | 3.25 | 39.4% | 38% |
| Nitro control | 58.6 | 19.10 / 21.55 | 8.12 | 80.3% | 37% |
| Nitro candidate | 59.0 | 19.04 / 19.43 | 3.83 | 55.9% | 39% |

The capped runs show lower CPU demand during driving. Nitro still missed the 18 ms p95 goal. CPU is the launched PID across threads, with 100% per logical core. For the two right columns, use the medians of the 5–6 complete CPU intervals and 6–7 NVIDIA polls in `approx_drive_interior`. Estimate Godot time at the resource sampler origin from its start Unix time minus the PID creation time. Map GPU polls using the same monotonic clock. Keep intervals strictly within the drive after trimming a second at each end. Polling is roughly 1 Hz, alignment is approximate and GPU monitoring is partial and device-wide.

The separate `polls` values include Home and loading after bridge startup. For example, capped Nitro whole-window median CPU rose from 91.7% to 101.7%. Uncapped Nitro peak process RSS rose from 3,536 to 3,861 MiB while the capped pair differed by 15 MiB. Guest swap rose from 208 to 322 MiB after the capped control Nitro drive and stayed at 322 MiB for the following Bisonte run. Repeat with controlled cache state and longer drives before inferring any memory change or whole-session saving.

All eight retained runs completed startup, selection, Home, loading, drive, return and shutdown with valid data, zero reported engine errors or warnings and no reported leaks. The engine log also printed unclassified `OpVectorExtractDynamic` messages. Each pilot moved for 1,920 ticks and braked. Bisonte advanced 15.58 m and Nitro 9.13 m. Both ended at 0.29 m/s to two decimals. Simulation/wall was 0.996–1.001. These paced runs sample different frames and can start from different ticks. The headless tapes provide the exact comparison.

Use [host admission](../../../tools/test-hosts.md) and the pinned [God Test launcher](../../../../tools/godtest/README.md) on each isolated installation. The following command runs Nitro.

```sh
tools/godtest/godtest run nitro-drive --resources --godot "$engine" \
  --sample-s 8 --start runway --sky classic --seed 1253 --scene-detail medium \
  --camera chase --window-mode borderless --resolution 1920x1080 \
  --vsync-mode disabled --max-fps 0 --render-scale 100 \
  --rendering-method forward_plus --rendering-driver vulkan --out "$fresh_output"
```

Run Nitro then `bisonte-drive` with a fresh output each time. Order was uncapped control and candidate, then candidate and control with `--max-fps 60`. `base` and `fast` identify builds in the JSON. The suffix `60` identifies the cap. Cache warmth was uncontrolled. The shared device had two idle Weston/Xwayland pairs. Preflight utilization was zero and process samples showed no competing Godot or compiler job.

A first setup failed before launch. A later attempt with a software compositor and automatic import failed source verification on generated editor metadata and reported an object leak. It contributes no measurements. The retained series used a prepared import cache, excluding mobile ETC2 textures and alternate Corsair scene imports to fit guest memory. The imported hashes match. The source copies used a private Git marker for the supervisor. Use the recorded file digests for identity. Only the three ground physics scripts, library and receipt differ between frozen application snapshots.

## Reproduction and verification

Use two disposable copies of `51a9188915cbcb349f6d7d545a8db1c22f228900`. In one copy take only `airfield_course.gd`, `scenery_walls.gd` and `vehicle_dynamics.gd` from `app/physics/ground_vehicle` and `src/ground_vehicle_native.cpp` and `geometry_parity.gd` from `research/rc-monster-truck/native` at `2e5a6aa4301d8d52d5fde2db51037635500b1234`. Exclude unrelated changes. Build and verify each native library independently.

1. Follow the [previous host, build, probe and reduction procedure](../RCV-48b/README.md#reproduction-and-checks) on Ángela, M1 arm64 on AC, macOS 27.0.1 and Godot 4.8.beta2.official.cafc17a19. Use the same headless checked runner and uninstrumented libraries. Make an additional copy of the observation script after applying the recording patch alone. Apply the [world patch](../../../../research/rc-monster-truck/performance-r2/rcv48-world.patch) to that copy with `patch -p1`. This adds four spawns per car.
2. Run world, Bisonte track start, Nitro track start, observation and immersion as separate processes in that order. Run control then candidate, reverse the pair, then repeat the first order. The 30 measured launches had no competing Godot or compiler job in process samples and no reported thermal warning. For a separate world diagnostic take the difference in `Vehicle.native_contact_batches` immediately before and after each tick loop.
3. Compare [paired.json](paired.json) for input hashes, native receipts, world identity, diagnostic counts and per-run statistics. Across 18 cases and 41,760 measured ticks per build, all compared fingerprints agreed. The 16 recorded cases compare state, telemetry, damage, events, input tape and recording samples, with same-build checkpoint restore. The two track-start probes compare trajectory hashes and friction cap counts. Nitro also passed replay and checkpoint checks. Checkpoints retain their backend identity.

The build harness passed 17,453 checks per host on Ángela and Uranio Linux x86-64 (GCC 13.3.0). The separate [geometry suite](../../../../research/rc-monster-truck/native/geometry_parity.gd) passed 34,101 and [installed native steps](../../../../app/tests/test_rcv_native_steps.gd) passed 164 on each. Coverage includes signed zero, duplicate points, center reuse, mixed lake and bank requests, bin overflow, invalid indices, source mutation, malformed batches and both vehicle models.

Linux passed the focused course, track, road, obstacle, passivity, dynamics, attitude, handling, powertrain, Nitro service, damage, recovery and replay, and both session checks. Course, prepared road and road batch also passed without the extension. Water force and dispatch checks passed 24 and 36 respectively. On macOS the scenery suite passed 37 checks. New scripts with the old library passed 42 prepared-road checks and reproduced the eight recorded world cases.

These results cover development installations. Full CI, Windows, signed packages, sustained performance, physical validation and driver acceptance remain open. Follow the [promotion protocol](../../../plans/rc-car-performance.md#verification-and-promotion).
