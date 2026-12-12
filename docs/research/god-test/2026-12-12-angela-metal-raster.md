# DT-MAC-06b — Raster coverage and pipeline hitches on Ángela

## Why change the geometry?

Apple's GPU bins geometry into screen tiles before shading. Translucent overlays blend with the scene. The previous optics shader already returned transparent outside the ghost region, but the two triangles still covered the whole viewport. The new shader places the triangles around the visible lens ghosts. In pilot view it projects the cone defined by the existing straylight cutoff onto both view axes. A two-pixel margin allows for rasterization at the boundary. The fragment shader retains the original depth occlusion, veiling and ghost equations. [Apple Silicon GPU architecture](https://developer.apple.com/documentation/metal/tailor-your-apps-for-apple-gpus-and-tile-based-deferred-rendering) · [Apple's Metal performance session](https://developer.apple.com/videos/play/wwdc2020/10632/) · [Godot's clip-space convention](https://docs.godotengine.org/en/stable/tutorials/shaders/advanced_postprocessing.html)

The pinned Mobile renderer separates postprocessing when it needs a screen or depth texture and prepares depth for transparent passes. This change still uses that depth. Viewport timings measure the combined workload. They do not measure how many bytes travelled to memory. Reconstruction and output scale were held fixed to isolate the geometry change. [Godot renderer at cafc17a19](https://github.com/godotengine/godot/blob/cafc17a19/servers/rendering/renderer_rd/forward_mobile/render_forward_mobile.cpp#L1028-L1045) · [OpenRC MetalFX qualification](../../plans/apple-metalfx.md)

## M1 results

Ángela is an 8 GiB fanless MacBook Air M1 (MacBookAir10,1), running macOS 27.0.1 and the pinned ARM64 Godot 4.8 beta 2 editor. Moving and stationary daytime trials used Mobile/Metal, a 2560 × 1600 window, uncapped FPS and disabled VSync. The control already includes the [previous optics optimization](2026-12-12-angela-maneuvers.md). These are short device measurements. Actual screen presentation, sustained thermal behaviour and other Macs require separate evidence.

| Bisonte field, stationary camera facing the sun | Original GPU ms | Candidate GPU ms |
| --- | ---: | ---: |
| Pilot eye, final shader | 16.367 | 16.134 |
| Camera lens, final shader | 16.976 | 16.479 |
| Lens with two copies of the original shader | 16.968 | 16.965 |

The moving candidate preceded a guard for a source exactly perpendicular to the camera, where two-argument arctangent can be undefined. The final shader was retested in both renderers with that direction and on the stationary field above. Three of the four moving car launches warned about six retained objects at shutdown, including the second control. Both drone and night launches exited cleanly.

Each GPU number is the median of four block medians. The fixture alternated shader order within a launch. The moving test used the same fixed camera and drove the production vehicles. All Bisonte frames drew the lens and all FPV5 frames drew the eye. The ground solver reported native physics and the drone used its reference model.

| Moving phase | Mean FPS, original → candidate | 1% low FPS | P99 draw interval, ms | Longest draw interval, ms |
| --- | ---: | ---: | ---: | ---: |
| Bisonte, first pair | 59.45 → 61.57 | 40.46 → 40.97 | 19.30 → 18.71 | 36.19 → 41.66 |
| Bisonte, reversed launch order | 59.49 → 61.68 | 40.72 → 43.52 | 19.45 → 18.67 | 35.46 → 33.57 |
| FPV5, takeoff | 49.04 → 49.45 | 36.39 → 37.14 | 24.45 → 24.24 | 34.30 → 33.48 |
| FPV5, hover | 49.55 → 50.02 | 43.71 → 44.58 | 22.72 → 22.23 | 23.15 → 22.55 |

A separate normal pilot-camera pass used a native Ugly Stik already airborne at night. Both launches verified the moon as the active light source and stayed airborne for 720 simulation ticks. Throughput was effectively unchanged (84.47 → 84.40 FPS), the 1% low was 31.34 → 31.86 FPS and the longest interval was 59.11 → 53.38 ms. Each short run had one interval above 50 ms.

The 1% low uses the reciprocal of the average duration of the slowest 1% of draw intervals, rounded up to a whole frame. Temperatures and clocks were uncontrolled. Neither Bisonte pair had a draw interval above 50 ms.

## Water impact and compilation

A separate native Ugly Stik test starts paused, positions the aircraft two metres above the water, then advances the real simulation until impact. It records five cumulative Godot pipeline counters after each draw. The first run had a **70.38 ms** interval ending at tick 45, before contact, with zero change in canvas, mesh, surface, draw or specialization counts. Its smoothed physics cost at that point was 1.93 ms/tick. The interval ending at contact was 28.29 ms with three new draw and three specialization counts. The second descent peaked at 36.97 ms on release, with eight draw and 25 specialization counts. Its final pre-contact interval was 27.8 ms. Both runs showed additional pipeline work in the first two draws after repositioning. Counter increments indicate activity in an interval and provide neither a per-material duration nor the cause of the full interval.

Godot documents how first-use and background specialization differ. A forum report describes a material that benefited from preparation during loading. Here the largest pre-contact interval showed a different signature. The HUD logging experiment on this host failed to reach flight startup within the observation window and was stopped. The unified-log capture provided no presentation or compiler events for attribution. The active toolchain was Command Line Tools and lacked `xctrace`. [Godot pipeline guide](https://docs.godotengine.org/en/stable/tutorials/performance/pipeline_compilations.html) · [Godot forum case](https://forum.godotengine.org/t/stuttering-when-material-is-first-used-despite-preload/139752) · [Apple Metal HUD](https://developer.apple.com/documentation/xcode/monitoring-your-metal-apps-graphics-performance)

## Controls and reproduction

Twenty stationary eye and lens configurations returned identical RGB8 images before and after the change on both Metal and M1 OpenGL Compatibility. They cover edge and rear sources, portrait, actual depth blockers, a shader-level asymmetric frustum, zoom and 4× MSAA. Deliberately flipping the cropped quad vertically changed 21,322 colour channels in the offset Metal lens case. An alternative that moved the angular test earlier in the fragment shader produced small RGB8 differences. Sampling depth in the vertex stage reduced the stationary lens viewport from 16.982 to 16.136 ms on M1. Its stage dependency changes and the upstream Compatibility compiler issue deserve separate driver qualification. [Godot Compatibility issue](https://github.com/godotengine/godot/issues/124537)

A moving-blocker test compared three simultaneous HDR viewports on the M1. One drew the original, another drew the candidate and the third hid the effect. All 48 paired readbacks matched byte for byte across day and full-moon lighting in eye and lens views. The effect was visible in nine of the twelve samples in each sequence. A preliminary sequential readback fixture had timing-dependent differences and missed the weak lunar lens signal in RGB8. The synchronized original/original control also passed.

The [rendered coverage check](../../../app/tests/check_glare_coverage.gd) constructs a full-screen reference from the production shader. It exercises a perpendicular source, portrait MSAA and 0.667 internal scale as well as ordinary perspective and shifted frustum projections. Run the checked runner with a graphical display and `--script res://tests/check_glare_coverage.gd`. The existing solar and lunar optics suites passed 138 software assertions.

Ángela retains the frozen test checkout, all shader variants, scripts, checked logs, frame streams and `measurements.json` in `~/OpenRC-m1-work/metal-tiling-20261212/`. Run `python3 results.py .` there to regenerate the tables' inputs.
