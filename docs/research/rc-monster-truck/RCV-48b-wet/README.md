# RCV-48b · Wet contact and water cell batches, 16 December 2026

Both cars now share an optional native wet query path. The [dry batch](../RCV-48b-dry/README.md) remains available on dry ground. In the Linux drives into the lake, **mean tick time fell 30.4% for Bisonte and 28.4% for Nitro**. Nitro still had 13 ticks beyond the 240 Hz interval, with at most two in succession.

## Results on Uranio

Each immersion row covers three 2,880-tick drives per build including the approach, recording and scenery collision. Bisonte recorded positive wheel or body immersion on 2,505 ticks per drive and Nitro on 1,883. Reported means and percentiles are medians of run statistics. Maximum time and longest run are the worst observations. Overrun counts are totals.

| Drive | Mean µs before → after | p95 µs | p99 µs | Worst µs | Ticks over 4.167 ms | Longest run in ticks |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Bisonte immersion | 4,482 → 3,122 | 4,932 → 3,404 | 5,025 → 3,445 | 5,908 → 4,058 | 7,680 → 0 | 2,560 → 0 |
| Nitro immersion | 4,431 → 3,175 | 5,778 → 3,873 | 5,852 → 3,909 | 6,189 → 4,465 | 5,982 → 13 | 1,994 → 2 |
| Bisonte shore, ticks 377–480 | 4,227 → 3,108 | 4,418 → 3,306 | 4,505 → 3,362 | 4,567 → 3,396 | 193 → 0 | 46 → 0 |

The last row isolates the two-substep portion of the shorter approach without scenery collision or positive immersion. Each of the eight dry routes with scenery stayed within 1.9% of its control mean, ranging from 0.2% faster to 1.8% slower. Nitro rollers rose from 835 to 850 µs. No dry case exceeded the interval. The 500 µs goal remains open.

All 16 cases matched across runs and builds on state, telemetry, damage, events, accepted controls, recording samples and counts of immersion, wall contact and airborne ticks. Each case passed same-build checkpoint restoration. Separate Linux track-start checks reproduced both trajectory hashes and friction cap counts, including exact Nitro replay and checkpoint restoration. The Linux guest used a Ryzen 5 5500 under Debian 13. The 445 half-second process samples across the 18 measured launches showed no competing Godot or compiler job.

## Why it helped

An instrumented control run on Uranio measured 1,880 µs per Bisonte tick and 1,883 µs per Nitro tick inside scalar road calls on evaluation cache misses. The eight water cells alone accounted for 982 and 767 µs respectively, averaged across the whole drive. These times overlap. Nitro averaged fewer wet stages over its approach. Dividing the water-cell call counts by wet evaluations gives exactly eight for each car.

1. [VehicleEnvironment](../../../../app/physics/ground_vehicle/vehicle_environment.gd) computes the same cell locations in the same order. The [prepared sampler](../../../../research/rc-monster-truck/native/README.md#prepared-wet-queries) returns physical data without constructing per-point scenery and feature metadata. The second pass reuses exact matches, including the hubs, and queries remaining contact points. No data survives the evaluation.
2. The [native lake stencil](../../../../research/rc-monster-truck/native/src/ground_vehicle_native.cpp) still evaluates shore distance at all four neighbors. Inside the shoreline their blend is exactly one and their ground height uses bed depth alone. Skip the unused bank distance there. The center always checks bank membership inside the stencil bounds. Outside the shoreline the bank still contributes to the blend. Finite differences and arithmetic order are unchanged.
3. All forces, moments, suspension travel, wheel spin drag and contact solves stay in their existing order. The 240 Hz clock, 1/480 s wet step limit, checkpoint and recording behavior are unchanged. No rendering or component visibility changes are involved.

## Reproduction

Use the [host rules](../../../tools/test-hosts.md), [dry comparison procedure](../RCV-48b-dry/README.md#reproduction-and-verification) and [statistics definitions](../RCV-48b/README.md#reproduction-and-checks). Match the input and library hashes in [paired.json](paired.json). The ground sources and data use `45ea3025865ea203f8046dbe3c01f707d51248be` as control. Select only the five listed files for the candidate. Each has its own verified development library built with GCC 13.3.0 and strict floating-point flags.

The isolated headless projects use the pinned 4.8.beta2.official.cafc17a19 editor, 240 Hz and dummy audio. They use a minimal project configuration, the same unrelated rendering dependencies and CRLF in the default field JSON. Match field and collision world identities within this series. Earlier Mac results come from a different machine and world digest.

- Run the 2,880-tick immersion, eight 480-tick world cases and six 480-tick observation cases in separate processes, in that order per build. Both long drives start at `lake_shore` with straight steering and full throttle. The shorter observations use mixed commands. World and immersion load 6,231 proxies. Observation omits scenery collision.
- Run control then candidate, reverse the pair, then repeat the original order. Time only `Session.tick_once` including recording. Exclude initialization, hashing and restore checks. Each arm has 37,440 measured ticks. Count an overrun when `duration_us * 240 > 1000000`. Statistics describe short headless sessions and exclude rendering, audio and scene listeners.
- For a separate diagnostic copy of the control, apply the [recording](../../../../research/rc-monster-truck/performance-r2/rcv48-recording.patch), [immersion](../../../../research/rc-monster-truck/performance-r2/rcv48-immersion.patch) and [cost](../../../../research/rc-monster-truck/performance-r2/rcv48-wet-cost.patch) patches in sequence with `patch -p1`. Run the modified observation script. Divide `WET_COST` totals by 2,880 for per-tick values. The environment timer includes cell calls and the evaluation timer includes contact callbacks. Exclude diagnostic runs from paired statistics.

## Verification and limits

Each build passed the 17,453-check parity harness and 164 installed native-step checks on Uranio and Ángela. The candidate's [standalone geometry test](../../../../research/rc-monster-truck/native/geometry_parity.gd) passed 34,299 checks on both hosts. It compares batches to independent script results at lake vertices, bank and shore offsets, the mud band, query margin and dry points. It exercises signed zero, initial-center reuse, crowded fallback, real immersion, drag, both priming passes at all eight wet RK stages, faults and input preservation for both models.

On Ángela, the control, candidate and candidate scripts with the older control library produced matching immersion fingerprints on both cars. Prepared road, road batch and course passed without the extension. The checked runner also passed the track, scenery, obstacle, passivity, recovery, replay, session, damage, dynamics, attitude, handling, powertrain and Nitro service tests. [Water force](../../../../research/rc-monster-truck/water/test_environment.gd) and [dispatch](../../../../research/rc-monster-truck/water/test_water_dispatch.gd) passed 24 and 36 checks. Background indexing made Mac timing unsuitable. The Mac results cover correctness only.

Native development installs require a rebuild for the new capability. Existing packages keep their prior path. No new FPS, GPU, physical validation, Windows, signed export or full CI claim follows from these tests. The [promotion gates](../../../plans/rc-car-performance.md#verification-and-promotion) still apply.
