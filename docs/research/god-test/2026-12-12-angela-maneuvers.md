# DT-MAC-06b — Flight maneuvers and shared camera optics on Ángela

## Where the long frames occurred

Ángela is a fanless MacBook Air M1 with 8 GiB. Godot 4.8 beta 2 (cafc17a19, ARM64) used Mobile/Metal with VSync and the frame cap disabled. The game requested a 2560 × 1600 window. The clock below measures intervals between completed Godot draws. Physical presentation and input latency were not instrumented. The 1% low is 1,000 divided by the mean duration in milliseconds of the slowest 1% of frames, rounded up to a whole number of frames.

| Stock case and phase | Frames | Mean FPS | 1% low FPS | P99 ms | Longest ms | Frames >50 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ugly Stik, first runway start | 372 | 38.8 | 16.1 | 34.7 | 113.2 | 2 |
| Ugly Stik, warm runway start | 377 | 39.8 | 30.2 | 28.4 | 42.4 | 0 |
| Ugly Stik, directly above the lake | 143 | 70.5 | 56.4 | 17.3 | 18.2 | 0 |
| Ugly Stik, water impact sequence | 80 | 52.1 | 18.9 | 52.9 | 52.9 | 1 |
| Bisonte, accelerate and brake | 265 | 31.7 | 18.9 | 44.0 | 64.7 | 1 |
| FPV5, pad takeoff | 361 | 50.0 | 43.3 | 22.6 | 23.8 | 0 |
| FPV5, hover | 397 | 49.5 | 43.9 | 22.7 | 22.8 | 0 |

* **Runway.** The first launch had a 113.2 ms interval within 0.14 s of release. Two later stock runs peaked at 41.3–42.4 ms about 6.4 s into the roll. This separates first-use work from a reproducible point on the runway. The specific cause of the first spike is unresolved.
* **Lake.** The pilot drove the runway takeoff. The harness then positioned the aircraft in the air for two independent segments. One flew across both shores. The other descended into the water at 12 m/s. The flight session confirmed a water impact. In two warm runs, the longest draw interval ended about 0.22 s into the descent, one sample before the first reported collision. It measured 52.4–52.9 ms. The interval ending with the collision measured 33.4 ms. In the first launch, the approach peaked at 64.2 ms. There was no comparable stall while flying over open water.
* **Other vehicles.** The Bisonte's slowest frame was its second, in the first 0.11 s of driving. The car moved 15.6 m. The FPV5 completed takeoff and an eight-second hover. The Stik and Bisonte reported native physics. The drone used its GDScript model. The checked drone run reported four retained objects at exit.

The fixed-wing rows use phase-complete maneuver files. The parallel 150-second application collector was closed early by the harness. Its timestamps and GPU counters provide context during their recorded interval. The four uncontrolled chase-camera launches failed the runway/lake route checks and showed no active ghost pass. Their FPS are excluded.

## Shared camera optics

The pilot eye shader now stops evaluating the corona outside the veil's existing angular cutoff. In lens views the projected ghost centres lie on a line. The vertex shader computes a rectangle around the two end centres plus the maximum ghost radius, adjusted for aspect ratio. Fragments outside that rectangle have zero opacity and skip the depth and ghost calculations. Both changes apply to the shared sun and moon effect.

The Metal image fixture compares every RGB8 channel with the original shader and then hides the effect to check its visible contribution. It includes an unobstructed source, a partial blocker, full occlusion, sources near the edge, landscape and portrait formats, and pilot and lens optics. The timed fixture alternates original and candidate in four paired blocks after warm-up, collecting the GPU time of the entire test viewport. Profiling a running scene and timing an isolated shader answer different questions. [Apple GPU profiling guide](https://developer.apple.com/documentation/xcode/optimizing-gpu-performance)

## Experiments left out

A matched photographic-terrain comparison measured 13.37 vs 13.36 ms from the pilot position and 15.05 vs 15.04 ms in a close-up. A first comparison using differently constructed materials had overstated the difference. Replacing the lake's setup traversal also produced mixed results. The car measured 0.219 vs 0.214 ms and the drone 0.222 vs 0.236 ms. All field geometry masks, including the water exclusion, matched. Both experiments stayed in the device scratch checkout.

## Device evidence

Ángela retains the raw per-draw times, positions, ticks, collision flags, startup and shutdown logs, checked-run reports, shader controls and launch scripts under `~/OpenRC-m1-work/angela-maneuvers-20261212/`. Run `python3 summarize.py .` there to rebuild `measurements.json`. The original broad God Test campaign retains its own frozen source and independent results.
