# RCV-47 · RC truck performance on Uranio, 16 December 2026

The [plan](../../../plans/rc-native-dynamics.md#rcv-47-frame-time-and-road-cost)
and [measurements](summary.json) distinguish three builds. All used the native
ground library. The first build used the ground sources from `58907ff07` with
C++ force evaluation and prepared geometry. [RCV-46](../RCV-46/README.md)
added native body RK4 and the nitro midpoint step. RCV-47 adds dry road and
friction optimizations, shared animation work and cheaper ground shading.

## Rendered drives

Uranio ran the pinned Godot `4.8.beta2.official.cafc17a19` editor on Linux
x86_64, Ryzen 5 5500 and GeForce RTX 3060 Ti, driver 620.70.10. Each drive
ran alone on the real GPU through a dedicated virtual Weston/Xwayland
display. God Test observed a 1920×1080 window and viewport, Forward+ Vulkan,
100% internal scale, disabled VSync, uncapped FPS and complete rendering.
These are engine frame measurements. Physical presentation and full hardware
qualification remain open.

| Vehicle | Build | FPS | 1% low FPS | p95 frame, ms | Mean physics phase, ms/frame |
| --- | --- | ---: | ---: | ---: | ---: |
| Bisonte | Evaluator | 173.4 | 34.8 | 7.86 | 3.19 |
| Bisonte | RCV-46 | 178.7 | 36.8 | 7.65 | 2.80 |
| Bisonte | RCV-47 | 187.6 | 46.0 | 7.29 | 2.23 |
| MONSTER CAR 2 | Evaluator | 68.2 | 15.6 | 18.93 | 9.57 |
| MONSTER CAR 2 | RCV-46 | 85.1 | 18.4 | 15.36 | 7.02 |
| MONSTER CAR 2 | RCV-47 | 118.5 | 29.8 | 10.90 | 4.16 |

RCV-47 gained 4.9% and 39.4% over RCV-46 respectively, or 8.2% and 73.8%
over the evaluator builds. RCV-47 ranged from 186.3 to 188.6 FPS for the
Bisonte and 118.4 to 123.0 FPS for the nitro truck.

Each value is the median of three run statistics from the complete
`car_drive` phase, including entry and braking. The [summary](summary.json)
keeps the individual FPS, 1% low, p95, worst frame, render and physics
observations for each run. `old3–5`, `native1–3` and `final1–3` each use one
source digest and verified library per build. The order of the trucks varies.
The first pair on the machine (`old2`, 116.7 and 75.4 FPS) is recorded
separately as warmup. That Bisonte process reported a leaked ObjectDB
instance at exit. Including that first pair gives baseline medians of
173.4 and 71.8 FPS. The sample size and shared host limit precision.

Entry remains expensive. All RCV-47 frames longer than 33 ms in the six
100% drives ended within the first 0.25 s. Each slowest frame contained
12 physics ticks (23–28 ms) plus 33–42 ms in the render phase. After one
second, the longest observed intervals were 11.77 ms and 15.88 ms.
Investigate first-draw preparation and the resulting physics backlog together.
Retain the complete drive in comparisons so the transition stays visible.

### Where the time went

From RCV-46 to RCV-47 the observed physics phase per tick fell from 2.10 to
1.75 ms on the Bisonte and from 2.51 to 2.07 ms on the nitro truck.
These are ratios of summed phase time to summed ticks across valid frames
in each run, followed by the median across runs. They include engine work.
Faster frames also carry fewer fixed steps. This amplifies the change in
physics time per frame, especially on the nitro truck.

Nitro still submitted about 1,540 draws and 1.01 million primitives per
frame across the scene, versus 675 and 636 thousand on the Bisonte.
Animation changes reduced CPU work without altering mesh detail. Nitro's
mean process phase fell from 1.66 to 1.26 ms. Profile material grouping and
shadow passes before changing the mesh hierarchy or its independent parts.

The resolution diagnostic held output at 1080p and reduced only internal
bilinear scale from 100% to 67%. Each cell compares one pair of drives.
The Bisonte is sensitive to pixel cost. Nitro gained little from the same
change despite a lower GPU reading, consistent with a CPU limit.

| Vehicle | Build | FPS at 100% → 67% | Median GPU reading, ms |
| --- | --- | ---: | ---: |
| Bisonte | RCV-46, run 1 | 179.5 → 237.6 | 4.82 → 2.61 |
| Bisonte | RCV-47, run 3 | 187.6 → 268.0 | 4.83 → 2.59 |
| MONSTER CAR 2 | RCV-46, run 1 | 82.4 → 84.4 | 5.08 → 3.76 |
| MONSTER CAR 2 | RCV-47, run 3 | 118.4 → 123.2 | 4.94 → 2.89 |

The per-frame GPU readings are asynchronous observations. The whole-device
monitor had partial coverage. The render phase includes CPU submission and
waits. Avoid adding those measurements to estimate total frame cost.

### Reproduce a drive

Run the [God Test](../../../../tools/godtest/README.md) scenarios with the
matching installed library. Repeat for each build on an idle GPU. Keep the
same imports, output dimensions, camera and preset. Replace 100 with 67
only for the scale diagnostic.

```sh
for car in bisonte nitro; do
  tools/godtest/godtest run "$car-drive" --resources --godot "$(app/get-godot.sh)" \
    --sample-s 8 --start runway --sky classic --seed 1253 --scene-detail medium \
    --camera chase --window-mode borderless --resolution 1920x1080 \
    --vsync-mode disabled --max-fps 0 --render-scale 100 \
    --rendering-method forward_plus --rendering-driver vulkan
done
```

The scenarios requested the same 1,920 moving ticks per truck followed by
braking. The Bisonte covered 15.58 m at a peak of 2.01 m/s. The nitro truck
covered 9.13 m at a peak of 1.20 m/s. These short, low-speed runs leave
jumps, collisions, long sessions and other circuits unmeasured.

## CPU checks without rendering

The [Bisonte](../../../../research/rc-monster-truck/performance-r2/bench_active_session.gd)
and [nitro](../../../../research/rc-monster-truck/monster-car-2/rcv37/bench_session.gd)
probes used the dirt circuit, 60 warmup ticks and 240 Hz on Uranio. Values
are medians of each run statistic across five RCV-46 samples (three controls
and two repeats) and three RCV-47 samples. Units are microseconds per
whole session tick. Each car retained exactly the same trajectory digest.

| Vehicle | Timed ticks per run | Mean before → after | Median before → after | p95 before → after |
| --- | ---: | ---: | ---: | ---: |
| Bisonte | 480 | 1,553 → 1,195 | 1,536 → 1,171 | 1,616 → 1,254 |
| MONSTER CAR 2 | 960 | 2,070 → 1,596 | 2,012 → 1,537 | 2,426 → 1,898 |

No timed tick in these probes exceeded 4.167 ms. Both cars still exceed the
500 µs target. The nitro friction solve reached its existing sweep cap on
741 of 960 ticks in each run. The Bisonte had zero hits. Measure residuals
and solver cost under load before revisiting convergence.

The [native context](../../../../research/rc-monster-truck/native/README.md#prepared-airfield-geometry)
now returns dry road channels without intermediate terrain and track
dictionaries. The solver computes fixed targets and force limits once per
contact. Lake banks, wet composition, wall contacts, the reference backend
and the existing iteration limits remain in place.

## Animation and image checks

The nitro adapter decodes unique render samples at binding time, shares
corner weights across matching grids and writes spinning mesh transforms
once. The [archived rig probe](../RCV-45/car-render-inputs.zip) used
`bench_grid.gd` with the baseline adapter from `58907ff07` and its updated
hash. All 173 pose comparisons passed. Three rounds of 720 draw updates
gave 364.6 → 198.5 µs per update at the median. This measures CPU animation
work in isolation.

The RC ground shaders skip the other tile at exact blend endpoints and
skip fine albedo when its weight is zero. The
[paused capture probe](../../../../research/rc-monster-truck/ground-closeup/capture.gd)
used the production material on both builds, day chase views at `start` and
`track_start`, 60 warmup and 240 measured frames per case at 1080p. Two
passes reversed build order. Across eight pairs, median frame intervals
fell by 0.058–0.136 ms. The changes are small and include all frame work.
They do not isolate the shader or establish a gain on other GPUs.

All captures preserved the reset state. Seven pairs had byte-identical PNGs.
In the second nitro track pair, four of 2,073,600 pixels differed by one
8-bit level. That same difference occurred between the two RCV-46 captures.
The two RCV-47 images matched each other and the first RCV-46 capture.

## Regression coverage

Uranio (GCC 13.3) and Ángela (Apple M1, native ARM64, Apple Clang 21)
passed 16,422 builder checks, 33,576 geometry checks including 8,468 complete
road points, 164 [native integration checks](../../../../app/tests/test_rcv_native_steps.gd),
38 prepared-road checks and both session suites. The
[session probe](../../../../research/rc-monster-truck/native/session_observations.gd)
compared six cases per host against RCV-46. State, telemetry, damage, events,
control tapes and recording buffers matched within each platform. Each
candidate restored its own checkpoints.

Linux also passed the visual, render, ground effects, activity, contact,
passivity, replay, crossing and four aircraft golden checks. The Linux
development install passed the native execution check locally. These tests
cover source builds and focused regressions. Windows, Metal rendering,
signed packages, full CI and physical validation remain separate checks.
