# Club geometry at flight-line distances

SC-09-R8 · 2026-12-13 · [Reproduce the run](../../../../tools/scenery/parked/README.md#benchmark-the-club) · [Per-camera measurements](field.csv) · [Previous visual audit](../SC-09-R7/README.md)

The CSVs retain the original benchmark revisions. To find the corresponding Club files in the published history, run `git log --oneline --fixed-strings --grep='Club source: 04383bd03'` and substitute the source prefix of interest. The published commits isolate the Club changes from concurrent work in the measured checkouts.

## Which detail to keep

The glow Ugly Stik's engine could still cost 10,383 triangles on a Medium service model under the roof. The original reduction split the metal parts by material. Godot found little room to simplify some of those surfaces. The [offline reducer](../../../../tools/scenery/parked/reduce.cpp) now supplies a coarser index buffer that reuses each surface's vertices, textures and draw. Godot picks the level by projected size. Low, the electric Stik, the flying model and all contacts retain the same assets.

| Mapped engine pieces only | Medium near | Medium coarsest | High near | High coarsest |
| --- | ---: | ---: | ---: | ---: |
| Assembled or Honeybee | 12,096 | 1,897 | 55,666 | 2,458 |
| Service | 10,383 | 1,640 | 50,418 | 2,140 |

These are triangle counts within the final models. Actual savings depend on the previous level in each view. Locking just the outer vertices lost a face and moved one indexed bound by 7.45 mm in a trial. Pinning complete triangles kept all 28 casting bounds across the six resources. The simplifier uses a 2 mm absolute error metric and the stored level uses a 4 mm key. Neither value specifies a camera distance.

## Visual check

[Engine transition at 4×](engine-transition.png) uses the simulator's own geometry, nearest-neighbour enlargement and labels. [Per-distance counts and RGB error](engine.csv) · [Asset notices](../../../../ASSET-LICENSES.md)

The baseline at `04383bd03` adds the benchmark to the R7 assets. The first revision at `b6ee2682d` weighted UVs across the engine. The muffler highlight darkened. At `daf8afa2a` the muffler alone weights normals. Across 32 matched 192 × 128 crops per tier, summed absolute RGB error against baseline fell from 138,615 to 110,518 in Medium and from 23,071 to 22,294 in High. A small highlight change remains visible under enlargement.

The sweep used Godot 4.8.beta2.official.cafc17a19 on Linux OpenGL Compatibility with llvmpipe at 1920 × 1080. It held the nose, sun and background fixed. Each tier used 16 distances from 2 to 50 m at 50° FOV and five times those distances at 10°. The first sampled differences appeared at 8 and 15 m in Medium and High, respectively, and at 40 and 75 m with zoom. In the full field, 20 of 24 final OpenGL views matched the original RGB pixels exactly. Each of the four changed views differed in 11–13 of 2,073,600 pixels. The driver could not change V-Sync, so these runs provide counts and images only.

## Field benchmark

The [capture script](../../../../app/tests/check_club_pit_tiers.gd) fixes Balanced scenery and seed 72, with the glow Stik and blimp. Off keeps Low crew and furniture. Comparing Medium or High with Off includes their changes to those props. Each pass covers four options and six cameras in a fixed order. The CSV records whole-field render counters and RGB differences against the same camera, option and renderer at `04383bd03`. Blank cells indicate unavailable measurements. At `d72b261ca`, [the managed entry point](../../../../app/tests/bench_club_pits.gd) reproduced all 24 images and counters from the direct invocation on llvmpipe.

On Uranio, Linux Vulkan Forward+ used the RTX 3060 Ti, driver 620.70.10, at 1920 × 1080, scale 1.0 and V-Sync off. After three settling frames and 24 warm-ups, the script timed 50 consecutive wall intervals per view before PNG readback. It reports sorted samples 26 and 48 as median and p95. Short, single passes include CPU work and scheduling. They cannot establish a flight FPS gain.

| Uranio view | Primitives before | Final | Change | Draws both | Median ms before → final | p95 ms before → final | Changed pixels |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Medium, aerial | 518,168 | 491,597 | −5.13% | 309 | 4.874 → 4.864 | 5.243 → 5.234 | 10 |
| Medium, west shelter | 575,719 | 556,777 | −3.29% | 287 | 3.930 → 3.929 | 5.206 → 4.966 | 13 |
| High, aerial | 683,783 | 560,127 | −18.08% | 332 | 4.965 → 4.933 | 5.304 → 5.322 | 17 |
| High, west shelter | 685,511 | 647,579 | −5.53% | 307 | 3.986 → 3.985 | 5.268 → 5.027 | 13 |

All 24 Vulkan views kept their draw counts. The other 20 kept their primitive counts and RGB values, including the pilot facing both ways and the close-ups of the waiting aircraft and helicopter. Keeping the metal highlight cost 414 extra primitives over the first reduction in the High aerial view. The three runs peaked at 57, 51 and 55 °C. Godot reported superuser execution and unavailable GameMode.

| Uranio option | Mean of six medians, ms before → final | Highest per-camera p95, ms before → final |
| --- | ---: | ---: |
| Off | 4.372 → 4.328 | 5.984 → 6.018 |
| Low | 4.339 → 4.329 | 6.037 → 6.045 |
| Medium | 4.363 → 4.503 | 6.216 → 6.201 |
| High | 4.478 → 4.496 | 6.577 → 6.160 |

The Medium runway median rose from 3.735 to 4.609 ms with identical pixels, 174 draws and 286,361 primitives. This one unchanged view accounts for the increase in the six-view mean. The other five Medium medians averaged 4.488 then 4.482 ms. Treat the geometry reduction as measured and the frame-time effect as unresolved.

## Windows check

Devil ran the final assets at `d72b261ca` on an RTX 3090, driver 621.40, OpenGL Compatibility, 1920 × 1080, scale 1.0, V-Sync off. The partial checkout reported a dirty index. SHA-256 comparison against the commit covered all 7,542 scoped files and 31 aircraft references. The exclusive performance job passed, with eight OBJ material warnings on import and no diagnostics during the rendered check. All 24 draw and primitive counts matched the final Linux OpenGL pass. Windows has one final run, so the timing comparisons here are between tiers on that machine.

| Devil option | Mean of six medians, ms | Highest per-camera p95, ms | West shelter p95, ms |
| --- | ---: | ---: | ---: |
| Off | 1.610 | 2.118 | 1.990 |
| Low | 1.625 | 2.327 | 2.105 |
| Medium | 1.620 | 2.494 | 2.247 |
| High | 1.729 | 2.559 | 2.369 |

In every tier the aerial camera had the highest p95 on Devil. At the west shelter, switching from Low to High added 0.264 ms at p95. The pilot facing the runway had a median between 1.465 and 1.481 ms across all four options. The two NVIDIA machines used different rendering methods and shadow passes, so these numbers cannot rank the GPUs.

## Ángela on Apple Silicon

Ángela ran the same `d72b261ca` benchmark on AC with macOS 27.0.1 and a seven-core Apple M1 GPU. All 7,542 source and tool files matched the archive before isolating the user profile by project name. The checked import left those inputs intact. Use the [managed script](../../../../app/tests/bench_club_pits.gd) with `--rendering-method mobile --rendering-driver metal --windowed --resolution 2560x1600 --disable-vsync`. Godot reported Metal 4.0, Mobile, HDR 2D, scale 1.0 and V-Sync off.

The [field CSV](field.csv) records the Retina pass. Window, viewport and PNG matched 2560 × 1600 on the built-in display. The capture tool does not measure the Metal drawable or internal 3D buffer separately. These are static rates calculated as 1,000 divided by the median wall interval in milliseconds.

| Camera, Retina FPS | Off | Low | Medium | High |
| --- | ---: | ---: | ---: | ---: |
| Pilot facing runway | 40.1 | 40.1 | 40.3 | 40.2 |
| Pilot facing club | 41.2 | 41.1 | 41.1 | 41.0 |
| Aerial | 34.4 | 34.3 | 34.0 | 33.7 |
| West shelter | 44.3 | 44.4 | 43.5 | 43.1 |
| Waiting Stik | 32.2 | 33.1 | 32.8 | 32.6 |
| Helicopter and trolley | 37.5 | 38.6 | 38.4 | 38.3 |

At the west shelter, Low to High changed the median by 0.658 ms and the p95 by 4.375 ms. Both pilot views changed by less than 0.1 ms at the median between Low and High. One short pass cannot establish the cause of the p95 difference.

The [second window size](angela-1080.csv) used the same inputs with `--resolution 1920x1080`. Window, viewport and PNG matched 1920 × 1080 on the built-in display. This changes aspect ratio as well as pixel count. On High, the west shelter rose from 43.1 to 67.5 FPS. The waiting Stik rose from 32.6 to 52.8 FPS. Changing the window size had a larger effect than changing the parked tier in every camera. Neither windowed run qualifies full-screen pacing or flight.

Two attempts at each resolution overlapped a separate shadow benchmark and were discarded. In the retained runs, checks about three seconds apart detected no competing shadow process, screen lock, loss of AC power or thermal warning. A Retina focus sample before the first Off image showed another foreground process. Treat that first runway sample as provisional. Godot was in front at the remaining samples through Low, Medium and High. Both checks passed with a warning about four remaining ObjectDB instances at shutdown. Import reported eight OBJ material warnings.

## Active flight and limits

The [R7 Mac results](../SC-09-R7/README.md) cover different cameras and assets. A separate GPU campaign held Uranio after the static pass. The prepared native package matched the engine and 146 source inputs, but the right circuit could not start. There is no evidence of native execution from the static passes.

Primis attempted the [God Test](../../../../tools/godtest/README.md) `ugly-club-short` at `b078b7e01` using the unchanged Low assets. It requested native execution, a pilot view, calm daylight, seed 20261110, Club seed 72, scene Low, OpenGL Compatibility at 1080p and 75% scale. The host passed its 4 GiB preflight. During the flag phase its watchdog stopped CT405 after 45 seconds below 1,536 MiB available, reaching 1,288 MiB. No completed report or runtime backend receipt was available. The host event does not identify the cause of the memory pressure.

## Next performance test

Keep the current Low assets and near geometry. Looking down the runway on Uranio, Off and Low both submitted 286,363 primitives in 175 draws. Turning toward the club added 4,016 primitives for Low compared with Off and kept the same 200 draws. This leaves little geometry to recover from the pilot camera by hiding more detail.

1. When Primis has memory headroom, repeat the same instrumented flight on Low and Off, then reverse the order. Hold resolution, seed, pilot camera and shadow settings fixed. Check actual native selection, simulation pace, frame p95 and memory by phase.
2. If slow frames persist on Off, profile the shared field and shadows first. If only the shelter view slows down, separate draw submission and shadow cost before changing the artwork. Recheck the zoom sweep for any further reduction.

## Resource and regression checks

The [inventory test](../../../../app/tests/test_club_pits.gd) checks the serialized distant indices and caps the mapped components at 2,500 triangles per engine. Maximum near inventories across aircraft and paints remain 38,494, 277,145 and 572,558. The two furnished shelters add 10,500, 12,156 and 14,964 triangles respectively.

All seven checked Linux headless scripts passed on the publication candidate using the existing import cache. They covered the inventory, landscape collision setup (47 checks), landscape collisions (52), parked collisions (45), texture reuse (13), staged field build (44) and world resource retention (11). Godot resolved a texture by path on three background cars after warning about its cached UID.

The six meshes together shrank by 93,644 bytes. The isolated Linux release probe loaded 38 exterior resources for ten aircraft, 15 equipment assets for five types and five crew poses. Its pack fell from 60,937,784 to 60,844,120 bytes, SHA-256 `74f8c2e55d30a06ff4af79481aef9aa005a188d7dc3d5e176f6546ca4f926f0d`. This covers the selected resources. Full application export, full CI and resident memory savings remain unverified.
