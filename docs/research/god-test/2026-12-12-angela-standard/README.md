# Ángela M1 standard graphics baseline, December 12, 2026

The target is the fanless MacBookAir10,1 with a seven-core M1 GPU and 8 GiB unified memory. The measured game is commit `2de1aefe540f34bc204805b5e0d4dd53d00c2de1`. The official ARM64 Godot 4.8 beta 2 editor has SHA-256 `2051c48febe532a5b156ffd8dd0c9381f74e40fde9177faff07a713851baba80`. Each launch uses a fresh private player profile and the same verified source and imported resources. The import passed the checked runner. Independent workloads have a 12-second cooldown.

Automatic chose Standard (Mobile/Metal), Medium scene detail, borderless mode, VSync enabled and no explicit FPS cap. System Profiler identifies a 2560 × 1600 Retina panel. On the active display configuration, Godot reports a 2880 × 1800 window, a 1920 × 1200 logical viewport and 2× display scale. MetalFX Spatial is available. Those coordinates do not establish the internal 3D render target or the timing of physical presentation.

## Home, settings and paint

Times run from dispatch of the input through the verified action and a subsequent Godot draw. The maximum frame interval comes from the bridge process sampler in the same action window. Skin selection waits for the replacement preview and reads the livery on the rendered airplane. One sample per action includes bridge and observer overhead. [All 21 actions, frame statistics and original capture hashes](ui.json)

| Action | Ready and next draw | Longest process interval |
| --- | ---: | ---: |
| Open settings | 0.348 s | 225.48 ms |
| Open controls | 0.270 s | 163.40 ms |
| Open help | 0.164 s | 67.53 ms |
| Open Workshop | 2.853 s | 1396.51 ms |
| Hide birds | 0.150 s | 55.47 ms |
| Restore birds | 0.181 s | 81.31 ms |
| Disable tree detail | 0.149 s | 56.43 ms |
| Restore tree detail | 0.170 s | 72.22 ms |
| Select Corsair and rebuild preview | 6.213 s | 282.11 ms |
| Open skins | 0.122 s | 37.95 ms |
| Apply Carbon 12 | 5.555 s | 288.17 ms |
| Apply Coastal Three Tone | 5.220 s | 284.95 ms |

The two bird groups changed from 1 and 14 visible instances to zero, then returned to their original counts. The scene registered six trees. The launcher verified the tree visibility change and restoration of Full detail. Aircraft, livery, language and display settings matched the pre-test state at shutdown.

## Runway, lake crossing and impact

The Stik started on the ground. Separate initial states place the same live aircraft outside the shoreline for the crossing and above the lake for a reproducible vertical impact. Both runs verified entry and exit using the actual shore polygon. The crash trigger and material both reported water. Night had 98.27% lunar illumination, with the Moon 19.07° above the horizon and the Sun 22.79° below it. [Phase measurements, instrumentation hashes, lighting and collision witnesses](lake.json)

| Phase | Day FPS | Day 1% low | Day max ms | Night FPS | Night 1% low | Night max ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ground takeoff | 45.23 | 31.93 | 37.76 | 54.70 | 44.75 | 24.28 |
| Directly over water | 60.00 | 58.87 | 16.99 | 59.99 | 57.27 | 17.46 |
| Water impact and crash presentation | 55.37 | 8.97 | 111.44 | 55.55 | 8.99 | 111.25 |

Each first crash draw took about 111 ms. Both draws coincided with increases of three in the draw pipeline counter and three in the specialization counter. These counters can describe overlapping work. The samples establish temporal coincidence only. The independent observer measures Godot post-draw intervals and drops the first interval of each segment. The 1% low is the reciprocal of the mean of the slowest 1% of intervals (rounded down, minimum one).
