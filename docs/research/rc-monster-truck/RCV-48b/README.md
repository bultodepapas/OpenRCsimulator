# RCV-48b · Prepared lake and wall queries, 16 December 2026

The [RC car performance plan](../../../plans/rc-car-performance.md#rcv-48b--keep-prepared-road-work-together) identified a sustained 240 Hz overrun at the lake. The [original trace](../RCV-48/README.md#shoreline-follow-up) showed repeated road calls and two substeps even before any wheel entered the water. This comparison includes a separate drive into the water with scenery collision enabled.

## Results on Ángela

| Drive | Mean µs before → after | p95 µs | p99 µs | Worst µs | Ticks over 4.167 ms | Longest run in ticks |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Bisonte immersion | 4,958 → 3,021 | 5,526 → 3,348 | 5,646 → 3,448 | 5,990 → 4,229 | 7,680 → 1 | 2,560 → 1 |
| Nitro immersion | 4,951 → 3,105 | 6,500 → 3,966 | 6,662 → 4,097 | 7,817 → 4,444 | 5,982 → 44 | 1,994 → 8 |
| Bisonte lake shore | 2,230 → 1,443 | 5,027 → 3,161 | 5,117 → 3,237 | 5,470 → 3,306 | 312 → 0 | 104 → 0 |
| Nitro lake shore | 1,170 → 1,110 | 1,207 → 1,139 | 1,292 → 1,192 | 1,442 → 1,336 | 0 | 0 |
| Bisonte track start | 847 → 834 | 917 → 911 | 1,315 → 1,302 | 1,564 → 1,553 | 0 | 0 |
| Nitro track start | 1,236 → 1,220 | 1,644 → 1,634 | 2,209 → 2,200 | 2,503 → 2,451 | 0 | 0 |
| Bisonte track technical | 1,263 → 1,230 | 1,823 → 1,799 | 2,065 → 2,040 | 2,208 → 2,118 | 0 | 0 |
| Nitro track technical | 1,247 → 1,175 | 1,353 → 1,284 | 1,404 → 1,295 | 1,566 → 1,425 | 0 | 0 |
| Bisonte track rollers | 988 → 943 | 1,152 → 1,107 | 1,219 → 1,176 | 1,299 → 1,306 | 0 | 0 |
| Nitro track rollers | 1,200 → 1,138 | 1,327 → 1,262 | 1,344 → 1,280 | 1,962 → 1,421 | 0 | 0 |

On the original Bisonte approach, ticks 377–480 averaged 4.862 → 2.981 ms. All 312 ticks exceeded the 240 Hz interval in the control. None did in the candidate. Neither car showed positive immersion during the short mixed-input approach.

The two longer drives reached positive wheel or body immersion on 2,505 Bisonte and 1,883 Nitro ticks per run. Over the complete 12 simulated seconds, including approach, mean tick time fell 39.1% and 37.3% respectively. An overrun counts a slow tick. It does not measure a dropped frame.

There were 8,640 measured ticks per car and build on the immersion route, 1,440 per short recorded case and 1,440 / 2,880 for Bisonte / Nitro track start. The longest remaining Nitro overrun was eight consecutive ticks. Track-start means fell only 1.5% and 1.3%. Treat those small differences as a regression check. They fall below the plan's 5% improvement threshold.

Across the 30,240 timed ticks per build, every pair matched on the fingerprints each probe records. The eight recorded cases agreed on controls, recording bytes, state, accepted telemetry, damage and event streams, including the initial snapshot. Checkpoint restoration after perturbation passed within each build. Both track-start trajectories agreed and Nitro also passed same-build trace and official replay. These comparisons do not authorize cross-build checkpoint exchange.

## Scope of the change

- The [native geometry context](../../../../research/rc-monster-truck/native/README.md#prepared-airfield-geometry) prepares the lake once per frozen course. It reads vertices through a const pointer, uses the decoded bed rows and reuses the center's signed distance. It retains the four neighboring samples for the bank normal and applies the track overlay last. The mutable entry still validates every call.
- The [course](../../../../app/physics/ground_vehicle/airfield_course.gd) keeps ownership of water depth, mud, surface metadata and wall diagnostics. The [track](../../../../app/physics/ground_vehicle/airfield_track.gd) stores the inclusive 1 m limits of each authored wall plus their enclosing bounds for the prepared road. Queries preserve authored order and still run the independent scenery query with the remaining contact budget.
- The [environment pass](../../../../app/physics/ground_vehicle/vehicle_dynamics.gd) computes the hub locations, first derivatives, speeds and spin axes used for the same eight cell evaluations. The dynamics solve still computes the full corner geometry. The 240 Hz clock, wet substep rule, force laws, recording and scene components are unchanged.

An intermediate version cached only the outer wall bounds. Across three pairs, its dry track-start means were 3.7% slower for Bisonte and 2.0% slower for Nitro. The final version precomputes each wall's exact limits as well and skips empty wet metadata merges. The table measures the combined change. It cannot assign an individual saving to each edit.

## Reproduction and checks

Use [host admission](../../../tools/test-hosts.md) and the [RCV-48 procedure](../RCV-48/README.md#reproduction) for building the development extension and running each script through the checked runner. Start from `2d76dd4defad800627bee2ed677a090d67b99546` in two disposable copies. Apply the RCV-48b physics scripts, native wrapper and parity tests to one. Match the digests in [paired.json](paired.json). Use a separate verified library and receipt in each copy. Omit the cost and shore instrumentation. The isolated project uses the original data and scripts, 240 Hz, dummy audio and the pinned 4.8.beta2.official.cafc17a19 editor. Timing was on an M1 MacBook Air on AC, macOS 27.0.1, arm64, Apple clang 21.0.0 (2100.3.34.2), SDK 27.0.

1. Apply the [recording patch](../../../../research/rc-monster-truck/performance-r2/rcv48-recording.patch) to the [observation script](../../../../research/rc-monster-truck/native/session_observations.gd) with `patch -p1`. Keep a copy as `obs.gd`. Apply the [immersion patch](../../../../research/rc-monster-truck/performance-r2/rcv48-immersion.patch) next and save as `immersion.gd`. Use identical probes on both builds.
2. Run immersion, observation, [Bisonte track start](../../../../research/rc-monster-truck/performance-r2/bench_active_session.gd) and [Nitro track start](../../../../research/rc-monster-truck/monster-car-2/rcv37/bench_session.gd) in separate processes per arm. Run control first, candidate first, then control first again. Exclude build and import time. We discarded an earlier series with overlapping compilation. The final 24 launches showed no competing Godot or compiler job in the half-second process samples and no reported thermal warning. Use the `RCV48_CASE` arrays for recorded drives and `measured_tick_durations_us` for track start. Time only `Session.tick_once`. Fingerprinting and replay are outside the timers.
3. Each immersion starts at `lake_shore` with full throttle and straight steering for 2,880 ticks. Require the same 6,231-proxy collision world and positive body or wheel submersion. The three shorter recorded cases per car use the original 480-tick mixed input without that world. Both recorded probes time from tick one. Track start omits recording, lake and scenery, with 60 warmup ticks followed by 480 straight or 960 mixed ticks. Read the [input details](../RCV-48/README.md#track-start) before comparing.
4. Compute each statistic per run. For sorted zero-based samples use index `floor(N/2)` for p50 and `ceil((N-1)*p)` for p95 and p99. Overruns satisfy `duration_us * 240 > 1000000`. Report median means and percentiles, combined overrun counts and the worst maximum and longest consecutive overrun across runs. The JSON preserves each run in pair order.

## Verification

The build harness passed 17,091 checks on both Ángela and Uranio's Linux x86-64 guest (GCC 13.3.0). The 669 new checks compare all nine packed channels against composition using the mutable native sampler. Both paths share the C++ lake math. As an independent check, [geometry parity](../../../../research/rc-monster-truck/native/geometry_parity.gd) compares the complete prepared road with the forced script reference by float64 bytes. Its 33,704 checks passed on each host, including polygon vertices with ±1 µm offsets, source mutation and rejected results. The installed native execution test passed 164 checks per host.

On Linux the checked runner passed the airfield course and track, prepared road, road batch, obstacle contacts, passivity, vehicle dynamics, attitude integration, handling, powertrain, nitro service, damage, recovery and replay, electric session and nitro session tests. Repeating course, prepared road and road batch without an extension passed. The [prepared road test](../../../../app/tests/test_rcv_prepared_road.gd) rejects a wall missing a coordinate while retaining the accepted checkpoint. Using the updated scripts with the control macOS library also passed all 42 prepared-road checks and reproduced all six short recorded cases, including their checkpoint and fingerprint checks. On macOS, [scenery collision](../../../../app/tests/test_rcv_scenery_collision.gd) passed 37 checks.

The Linux [water force tests](../../../../research/rc-monster-truck/water/test_environment.gd) passed 24 checks. [Water dispatch](../../../../research/rc-monster-truck/water/test_water_dispatch.gd) passed 36, including submerged full versus reduced corner geometry on both models, singular travel refusal, and Bisonte derivative and timestep checks at 1, 8 and 20 m/s. Both water scripts now request one explicit substep through `integrate_plan` for their uncapped comparison. Their previous private RK4 helper had been removed.

These short, headless sessions exclude live consumers and rendering. They establish neither the 500 µs target nor sustained frame pacing, CPU utilization, GPU savings or physical validation. Full CI, Windows, signed exports, driver tests and the [longer promotion protocol](../../../plans/rc-car-performance.md#verification-and-promotion) remain open.
