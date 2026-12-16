# RCV-48 · RC car cost investigation, 16 December 2026

The [optimization plan](../../../plans/rc-car-performance.md) ranks the proposed changes. [M1 observations](m1.json) and [Linux rendering observations](uranio.json) preserve the reduced runs, including distinct source and binary identities. Times here describe the tested cases. The probes changed no vehicle law, artwork or production setting.

## What was measured

The starting commit was `4c02e3438f08b02e9e497ce00eafd6c4172434b2`. A private index froze the concurrent RCV-47 truck work over it as tree `004e74afca8f49d66c86e823a6d42be26b983176`. This was a local snapshot. A checkout of the starting commit alone lacks those optimizations. Match the files in `frozen_truck_changes` and the installed receipt before comparing. Other concurrent graphics and application edits were excluded. Neither an editor label nor a native request proves whole-tick execution.

Ángela ran native arm64 on an M1 MacBook Air on AC, macOS 27.0.1, Apple clang 21.0.0 (2100.3.34.2), SDK 27.0 and the pinned Godot 4.8.beta2.official.cafc17a19 editor. The isolated headless project used the normal scripts, vehicle, field and lake data with a minimal 240 Hz project file and dummy audio. Control and timing builds each passed 16,422 native parity checks and 164 [native execution checks](../../../../app/tests/test_rcv_native_steps.gd). The probe saw actual body steps on both models and native midpoints on Nitro. The comparisons exclude compilation, imports and known competing jobs. Rehearsals and observations overlapping another build or shadow test were discarded. Ordinary macOS background activity varied. There was no reported power or thermal warning. These short tests do not establish sustained performance.

### Track start

Three paired runs per truck used the [Bisonte](../../../../research/rc-monster-truck/performance-r2/bench_active_session.gd) and [Nitro](../../../../research/rc-monster-truck/monster-car-2/rcv37/bench_session.gd) session probes. Both start at `track_start` with the course and its authored walls, without lake or scenery collision world. Bisonte used 0.55 throttle for 60 warmup and 480 measured ticks. Nitro used 60 neutral ticks then 960 ticks of launch, right and left turns, braking, relaunch, combined input and coast. Run order was control then instrumented, reversed, then control first again. Car order also reversed for the middle pair. The probes time the call to `Session.tick_once`, excluding hash and replay work, scene consumers, recording and rendering.

| Control, µs | Mean | p50 | p95 | p99 | Worst | Ticks over 4.167 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Bisonte | 836 | 819 | 903 | 1,293 | 1,539 | 0 / 1,440 |
| Nitro | 1,234 | 1,148 | 1,623 | 2,191 | 2,518 | 0 / 2,880 |

Tables use the median of the three per-run statistics, the largest maximum and the combined overrun count. For sorted zero-based tick samples use index `floor(N/2)` for p50 and `ceil((N-1)*p)` for p95/p99. Count durations above `1,000,000/240` µs. Each vehicle's trajectory digest matched in all six runs. Nitro's complete same-build official and trace replays and checkpoint restoration matched. Bisonte's straight probe establishes trajectory agreement only. Each build retained its own identity.

| Instrumented mean µs per measured tick | Bisonte | Nitro |
| --- | ---: | ---: |
| Session | 839.66 | 1,235.88 |
| Entry through simulation step | 610.84 | 867.02 |
| Next-state validation and endpoint telemetry | 170.72 | 306.00 |
| Damage observer and visual state reads | 44.74 | 47.22 |
| Road batch requests | 465.64 | 596.81 |
| Native dry sampler | 20.88 | 26.61 |
| Native evaluation after sampling | 41.19 | 210.68 |
| Friction within evaluation | 34.07 | 203.10 |
| Endpoint friction within total friction | 6.88 | 40.76 |

The first three sections after the total are sequential. The other rows overlap them. Road time covers `read_road_batch` including callback and channel decoding. An outer specialist returning a completed derivative is excluded to avoid counting the nested solve twice. Dry sample time includes successful native calls throughout the tick, including centers outside the batch. Native evaluation excludes earlier contact-point construction. Counters and clocks add cost. Subtracting a nested timer cannot predict an optimization's speedup.

| Counts per tape, identical across instrumented runs | Bisonte | Nitro |
| --- | ---: | ---: |
| Stage requests / outer specialist returns | 2,414 / 14 | 4,800 / 0 |
| Actual solves including endpoints | 2,400 | 4,800 |
| Dry sample calls per tick | 55 | 70 |
| Solver sweeps | 13,368 | 516,891 |
| Saturated projections / all projections | 33,530 / 46,857 | 264,735 / 2,067,564 |
| Integration evaluations reaching 128 sweeps | 0 / 1,920 | 2,992 / 3,840 |
| Endpoint evaluations reaching 128 sweeps | 0 / 480 | 754 / 960 |
| Cap hits still above a last-update threshold | 0 | 3,740 |

The remaining six Nitro hits satisfied both update tests at the cap. The tests compare maximum force and brake torque changes with the kernel's thresholds. They do not measure the final coupled constraint residual. Counts vary by trajectory. The other Nitro tapes reached the cap 1,235, 612 and 67 times in 2,400 evaluations each.

### Recording and boundaries

This probe adds the lake to the course and leaves the optional scenery collision world empty. The [live scene](../../../../app/vehicles/ground/ground_scene.gd) normally builds that world too. The [session observation probe](../../../../research/rc-monster-truck/native/session_observations.gd) recorded 480 ticks from each reset, including the first tick. Each drive covers throttle, steering, braking and coast, followed by electric reverse or nitro coast. This adds recording and changes course and controls. The differences from track start cannot isolate the recording cost.

| Vehicle and spawn | Mean µs | p50 | p95 | p99 | Worst | Over interval / 1,440 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Bisonte technical | 1,251 | 1,065 | 1,787 | 2,030 | 2,093 | 0 |
| Bisonte rollers | 974 | 955 | 1,135 | 1,212 | 1,299 | 0 |
| Bisonte lake shore | 2,200 | 1,646 | 4,932 | 5,162 | 5,296 | 312 |
| Nitro technical | 1,223 | 1,232 | 1,323 | 1,336 | 1,486 | 0 |
| Nitro rollers | 1,175 | 1,146 | 1,303 | 1,318 | 1,465 | 0 |
| Nitro lake shore | 1,144 | 1,138 | 1,190 | 1,258 | 1,525 | 0 |

All six cases agreed across three control and three instrumented runs on control, recording and the 481 sampled snapshots of state, accepted telemetry, damage and events. Each passed same-build checkpoint restoration. The technical Bisonte registered wall contacts on 21 ticks and the rollers Bisonte was airborne on 26. Nitro registered neither in these cases. No case showed positive body or wheel immersion at the observed endpoints. A spawn name alone cannot certify coverage of a physical regime.

### Shoreline follow-up

Three more Bisonte control runs recorded the chosen substeps immediately after each timed tick. Ticks 1–376 always used one substep and averaged 1,506 µs. Ticks 377–480 always used two and averaged 4,867 µs. Across all three runs the slowest one-step tick was 2,610 µs and the fastest two-step tick was 4,525 µs. The change coincides with the existing 2 m wet query margin and 1/480 s limit. There were 2,816 solves, consistent with 480 endpoints and four evaluations per substep. The switch preserves the existing integration policy.

Three further runs timed the uncached callback within `_evaluation_road`, the native lake call and the wet branch in `_evaluate_active`. Hashes still matched the full recorded case. The profiled two-step ticks averaged 5,002 µs. The following are medians of per-run totals divided by ticks in each group.

| Probe | First 376 ticks | Last 104 ticks |
| --- | ---: | ---: |
| Evaluation cache misses per tick | 55.04 | 135 |
| Time inside the corresponding road calls, µs | 829 | 2,722 |
| Native lake calls per tick | 40.25 | 135 |
| Native lake call time, µs | 208 | 771 |
| Wet evaluations per tick | 0.01 | 9 |
| Wet branch including corner geometry, µs | 3 | 2,273 |
| Cache misses inside that branch per tick | 0.09 | 72 |
| Road time inside that branch, µs | 2 | 1,456 |

The wet and road timers overlap. The cache-miss counter measures calls to the wrapped road, including calls satisfied by the initial center cache. The native lake timer also sees queries outside that wrapper. The slight wet activity in the first group is consistent with stage-level checks before a tick begins inside the margin. Zero endpoint submersion cannot justify skipping mud, bank geometry or environmental evaluation.

## Rendered runway

Uranio's Linux x86-64 GPU guest used a Ryzen 5 5500, RTX 3060 Ti, driver 620.70.10, Forward+ Vulkan and a dedicated Weston/Xwayland virtual display. The God Test scenario uses a 1920×1080 borderless window and viewport, uncapped with VSync disabled, medium scene detail, chase camera, classic sky, seed 1253 and the Club field by day in calm weather. The pilot requests 1,920 moving ticks and then brakes. Peak speed was about 2.01 m/s for Bisonte and 1.20 m/s for Nitro. This measures the game loop on a real GPU. It does not establish physical presentation, driving latency, performance on another OS or high-speed handling.

### Existing RCV-47 runs rechecked

The eight `final*` rows in [the render data](uranio.json) are an independent reduction of pre-existing local God Test reports. They are distinct from the new thread comparison. For the six 100% drives, take the median of three complete `car_drive` phase statistics per car, including entry and braking.

| Car | FPS | 1% low | p95 / p99 ms | Mean physics / process / render ms per frame | Scene draws / primitives |
| --- | ---: | ---: | ---: | ---: | ---: |
| Bisonte | 187.6 | 46.0 | 7.29 / 11.03 | 2.23 / 0.71 / 1.87 | 675 / 635,620 |
| Nitro | 118.5 | 29.8 | 10.90 / 19.63 | 4.16 / 1.26 / 2.39 | 1,540 / 1,014,601 |

All intervals above 33 ms ended within the first 0.25 s. Each worst interval contained 12 ticks. After the first second the longest interval across runs was 11.77 ms for Bisonte and 15.88 ms for Nitro. Dividing summed physics phase time by summed ticks per run gives medians of 1.75 and 2.07 ms per tick including engine and scene work. The M1 probes have a different scope and host.

In the third pair per vehicle the sole requested change was 100% → 67% internal bilinear scale. Bisonte rose from 187.6 to 268.0 FPS as median viewport GPU readings fell from 4.83 to 2.59 ms. Nitro rose from 118.4 to 123.2 FPS as the readings fell from 4.94 to 2.89 ms. This suggests a strong pixel cost for Bisonte and a likely CPU or submission limit for Nitro on this route. The GPU readings are asynchronous and can repeat. The render phase includes CPU waits, so adding it to GPU readings would double count work.

Across the three full-scale runs, median process CPU was 113% and 110% respectively, median whole-device GPU utilization 94.5% and 66%, median peak process RSS 2,850 and 3,735 MiB, and median peak device memory use 2,217 and 2,730 MiB. These are medians of per-run statistics over the **entire monitoring window** after bridge startup, including Home and loading. Polling is roughly 1 Hz. Process CPU covers the launched PID with 100% per logical CPU. NVIDIA monitoring has partial coverage and includes other device activity. These polls cannot identify which thread or GPU pass limited a drive.

### Render thread screen

The new runs used the same Linux native binary and the same eight checked truck scripts and shaders as the inherited group. The complete snapshot digests differ. Comparisons stay within their group. The native step receipt passed 164 checks in a fresh process. An earlier attempt was stopped before the bridge became ready when another graphics job appeared. It contributed no measurement. Retained trials ran sequentially with a competing-job and temperature guard.

The explicit Safe and Separate arms used identical viewport-timing suppression. Each observed the requested rendering thread and zero GPU viewport polls. Compare only whole intervals and resource samples between those arms. The default-mode probes keep their standard monitoring. Each run used a fresh process. OS and driver cache warmth were uncontrolled.

| Run in launch order | FPS | 1% low | p95 / p99 ms | Max ms | Sim/wall | CPU / GPU % | Exit |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| Nitro Safe first | 72.7 | 19.7 | 17.19 / 23.10 | 77.91 | 0.997 | 405.7 / 26.0 | leak warning |
| Nitro Separate | 170.3 | 36.8 | 9.52 / 11.80 | 97.99 | 1.002 | 178.0 / 92.0 | failed |
| Bisonte Separate | 193.5 | 48.0 | 7.27 / 9.59 | 56.04 | 1.002 | 193.4 / 99.0 | failed |
| Bisonte Safe | 188.6 | 54.6 | 7.28 / 10.20 | 62.96 | 1.001 | 100.7 / 97.5 | clean |
| Nitro Safe repeat | 119.5 | 27.6 | 10.73 / 18.55 | 75.13 | 1.000 | 109.7 / 63.0 | clean |
| Nitro default | 114.2 | 27.2 | 11.61 / 19.09 | 73.31 | 0.999 | 109.7 / 63.0 | clean |
| Bisonte default | 187.0 | 45.2 | 7.29 / 11.87 | 66.25 | 1.001 | 120.7 / 97.0 | clean |

The first four rows are group B. Group C starts with the Safe repeat and ends with two standard launches. CPU and GPU percentages use the monitoring windows defined above. The names Safe and Separate refer to the Godot render-thread option. The first Safe run, its repeat and Separate used different startup histories. This is a screening sequence without balanced repetitions. The peak observed GPU temperature was 63.53 °C.

**Every drive interval above 33 ms ended in the first 250 ms across all 15 observations**, including the two failed exits. The two standard launches reproduced the entry burst. The last interval ending before each drive had a 40.30 ms render phase for Bisonte and 67.28 ms for Nitro, with 0.63 ms or less of physics. The worst drive intervals ended 68 and 75 ms into the drive. Each contained 12 ticks. The first interval assigned to a drive can straddle loading because the phase is assigned by end time. The JSON includes the last interval before the boundary and the next four. Render time includes waits and submission. These observations support tracing the transition before attributing the spike to the solver or shader compilation.

| Standard launch | Mean physics / process / render ms per frame | Physics / render in worst frame, ms | Median GPU reading, ms | Max after 1 s, ms |
| --- | ---: | ---: | ---: | ---: |
| Bisonte | 2.23 / 0.69 / 1.94 | 23.24 / 39.53 | 4.84 | 8.67 |
| Nitro | 4.34 / 1.30 / 2.52 | 29.62 / 38.39 | 4.93 | 16.70 |

Both Separate processes reached the end of the drive and then failed with `RenderingDevice::finalize` restricted to the render thread at `servers/rendering/rendering_device.cpp:9118`. Both returned −6. Their frame observations are diagnostic only. The first Nitro Safe run logged one leaked ObjectDB instance despite a passing God Test verdict. It also took 34.1 s to reach the bridge, 11.4 s in loading and showed much higher whole-process CPU. Retain it as a first-use outlier. The experiment establishes neither a reliable speedup nor a cause for that outlier. Check shutdown on every process independently of the drive verdict.

This GPU guest had a 12 GiB memory limit. Imported resources and snapshots used shared memory and swap was in use. Per-run minima and sampled swap peaks are in the JSON. Allow more memory for qualification and separate first launch, repeated startup and drive time. No run here is a 60 s qualification pair.

## Nitro asset audit

The [source GLB](../../../../app/assets/vehicles/monster-car-2/monster_truck_nitro_1.glb) had SHA-256 `cd894dd4cc365934626d4b4d45c64a22521d0bc89fb9918b07afe546a7910759`. Its 532 nodes include 441 mesh instances referencing 414 mesh definitions and 43 opaque materials. Nine meshes are each referenced four times and 405 are used once. The 414 indexed triangle primitives sum to 516,240 triangles counted once per mesh definition. There are no skin or morph targets in this file.

Group instances by ordered primitive signatures. For each primitive compare draw mode, material index, index accessor and all vertex attributes sorted by semantic. For each accessor compare count, type, component type and SHA-256 of its binary buffer view. This asset uses no nonzero accessor offsets, sparse accessors or interleaved strides in those streams. The result is 353 singletons, 14 pairs and 15 groups of four. That leaves 382 signatures. This tests source identity in local space, before import settings, per-instance overrides, transforms, lights, animation and damage. It is an upper bound on simple exact matches under that rule. It predicts neither draw commands nor memory savings.

## Reproduction

Use [host admission](../../../tools/test-hosts.md) and the [native installation guide](../../../../research/rc-monster-truck/native/README.md). Use disposable copies of the matching inputs. The following zero-context patches are for short-lived diagnostic copies only. Keep each copy's extension, receipt, imports, caches and outputs separate.

1. Leave the control core unchanged. Apply the [cost patch](../../../../research/rc-monster-truck/performance-r2/rcv48-cost.patch) with `patch -p1` at the root of the instrumentation copy. It adds thread-local counters and steady-clock nanoseconds to the native wrapper and solver, and microsecond brackets to the session. `take_cost` returns and clears the counters. The benchmark probes reset them after warmup.
2. Apply the [recording patch](../../../../research/rc-monster-truck/performance-r2/rcv48-recording.patch) to the observation probe in both copies. It reads telemetry and writes observations outside the tick timer. For the control substep check, select only the Bisonte lake case and append `session._tick_substeps` after each elapsed time. For the separate road check start from a copy of the control with the recording patch, then apply the [shore patch](../../../../research/rc-monster-truck/performance-r2/rcv48-shore.patch). Its eight fields are paired totals and call counts for cache misses, native lake calls, wet processing and misses inside wet processing.
3. On Ángela the build used `python3 -B research/rc-monster-truck/native/build_macos.py --godot "$engine" --toolchain-profile apple-clang-2100.3.34.2-sdk-27.0 --jobs 3 --install-host-only` for each native variant. Use the matching pinned engine. Import and parse under the [checked runner](../../../tools/shared.md#one-godot-script). Require `RCV_NATIVE_STEPS verdict=pass` from a fresh process running `res://tests/test_rcv_native_steps.gd`.
4. From each root set `probe` to the absolute path of one of the three linked probes and `output` to a fresh absolute JSON filename outside the project. Run one process at a time. Require a complete JSON result, correct vehicle, tick count and backend. Inspect `RCV48` and `RCV48_CASE` in the log for the supplemental counters. Divide totals by measured ticks and convert nanoseconds to microseconds before taking the median across runs. In the JSON, the drive and recording timer arrays hold totals in the units named by their keys. The shore follow-up combines counter totals with per-tick statistics for each group.

```sh
python3 tools/godot/run_checked.py --label rcv48 --timeout 120 -- \
  "$engine" --headless --path app --audio-driver Dummy \
  --script "$probe" -- --output="$output"
```

For the rendered trial use the unmodified control project and verified Linux host library. Set `car` to `nitro` or `bisonte`, `mode` to `safe` or `separate`, and `out` to a new report directory. Omit the thread flag for the inherited default-mode protocol. Only the diagnostic scale arm changes 100 to 67.

```sh
tools/godtest/godtest run "$car-drive" --resources --godot "$engine" \
  --sample-s 8 --start runway --sky classic --seed 1253 --scene-detail medium \
  --camera chase --window-mode borderless --resolution 1920x1080 \
  --vsync-mode disabled --max-fps 0 --render-scale 100 \
  --rendering-method forward_plus --rendering-driver vulkan \
  --render-thread "$mode" --out "$out"
```

Verify the resolved manifest, runtime display and scale, backend hash, source immutability, pilot completion, render coverage and teardown. Use `summary.json` for the whole drive. Within that phase select frame records by ending timestamp for the entry and settled windows. Only use valid phase brackets for the default mode. Take the mean phase times and median scene counters per run. Report the worst interval after one second separately. Exclude unavailable polls, take the median of valid CPU and GPU polls separately, and use the largest observed RSS and device allocation. The reduced JSON retains the results needed for these comparisons. Full raw logs and transient profiles are excluded from Git.
