# SC-FLYBY S4 · One mesh across scenery tiers

13 December 2026 · [Club encounter](../../../plans/ambient-flyby.md) · [First-draw preparation](uranio-entry.md#first-draw-preparation)

## Primis

Four fresh Godot 4.8 beta 2 processes ran the same native Club crossing on the Intel UHD 630 with Mesa 25.0.7, Compatibility, two CPU cores, 30 FPS, VSync and MSAA off. Output was 1920 × 1080, internal 1440 × 810. Each run had a separate copy of the prepared Club caches with the Blackbird program absent. Crash effects were disabled for the host memory guard. CPU pacing ended before the crossing.

To repeat the comparison, use the frozen Club at `fb3fcd5fa` with the ambient preparation and flight readiness check from `4071b5108`. Keep Low in both the field and native host. In a disposable copy, vary only the detailed mesh argument to `passes.setup` for the Blackbird. Use the study command in the plan with seed 1, Dummy audio and crash effects off. Measure frame intervals with both endpoints inside ticks 2496–3263. Select entry by actual mesh visibility. Viewport GPU times include the whole scene.

| Run | Triangles | First visible ms | Event p95 ms | Event max ms | Visible GPU p95 ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 | 752 | 33.430 | 33.706 | 34.858 | 19.881 |
| 2 | 17,224 | 33.206 | 33.695 | 34.930 | 19.496 |
| 3 | 17,224 | 33.360 | 33.860 | 35.470 | 19.474 |
| 4 | 752 | 33.405 | 33.690 | 34.643 | 19.613 |

Each crossing had 95 measured intervals, 50 visible frames, one body draw and one pressure trigger at tick 3046. The detailed model increased peak rendering buffers from 90,697,176 to 91,088,968 bytes (+391,792 bytes). Textures stayed at 543,018,176 bytes. Median Godot static memory rose by 32,684–32,724 bytes. Process peak RSS varied by more than that difference. The GPU samples do not establish a speed improvement. This comparison isolates mesh choice with the visitor already enabled. It cannot establish the entire cost of enabling the encounter or qualify other hardware.

## Uranio

On a GeForce RTX 3060 Ti, use the interactive airborne Ugly Stik, 1920 × 1080, calm, default daylight, Clear sky and fixed north pilot eye. These flights used the native kernel, fresh application and driver caches, Dummy audio, VSync and MSAA off, crash effects and mountain rainbow off. Low used Compatibility at 75% and 30 FPS. High used Vulkan Forward+ at 100% and 60 FPS. A disposable checkout of `4071b5108` with the initial automatic presenter fixed only the lottery outcome to route 1 and a 480-tick delay, or no encounter for the control. The normal accepted clock advanced through tick 4032. Compare ticks 2976–3743.

| Flight | Entry or equivalent ms | Event p95 ms | Event max ms | Peak tick | Visible frames | Voice starts |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Low | 33.405 | 33.467 | 72.344 | 3335 | 51 | 1 |
| Low without visitor | 33.253 | 33.546 | 69.980 | 3335 | 0 | 0 |
| Low repeat | 33.440 | 33.539 | 69.926 | 3343 | 51 | 1 |
| High with balloon | 16.742 | 16.883 | 26.161 | 3460 | 100 | 1 |

The three Low peaks coincided with writes of the same 1,237,100-byte GLES3 scene program, `60ee22c83cae5940091f3b52d81e90adc18e3ea6.cache`. The cold scene stall persisted without a visitor. It was separate from the Blackbird's first draw. The High balloon continued through tick 4030 after the visitor retired. These timings do not qualify physical audio output or prove that every frame meets the cap.

The final Low check used Classic sky, a camera bearing of 53.96° and elevation of 18°. Passing a private RNG seeded with 2506 into the normal launch selected route 1906125127. The first visible interval lasted 33.295 ms. The event p95 was 33.660 ms and the longest interval was 53.559 ms at tick 3339, again alongside the shared program write. The visitor drew for 50 frames, triggered one voice and retired by tick 3886. A separate 630.284 ms cold frame occurred at tick 415, before the visitor's native origin at tick 480. Its cause remains unqualified.

For a repeatable lifecycle check, run [check_blackbird_flight.gd](../../../../app/tests/check_blackbird_flight.gd) with `--fixed-fps 30` and user argument `--automatic`. It exercises the same lottery seed with the balloon, zero draw budget, capture exclusion and reset. The [pass test](../../../../app/tests/test_ambient_passes.gd) selected 1,047 opportunities across 100,000 rolls with seed 711, covering all 31 delays.
