# Car track construction and Nitro animation on 12 December 2026

The camera, wheel effects and track mesh can use the same prepared ground geometry as the simulation. Their private course snapshot omits the scenery wall index because these callers only read surface geometry and materials. The simulation and obstacle rendering keep their complete course. The airfield sampler uses the installed C++ geometry evaluator on qualified Mac and Linux installations. Practice courses and reference installations use their existing script implementation.

The Nitro visual adapter binds 209 authored tracks to 59 unique samplers. Sharing requires equality of the complete sample bytes, axes, grid ranges and correction transform. Each mesh still gets its own pose with the original spin and animation order. The adapter releases the comparison keys after binding.

## Component measurements

Values are medians of three paired rounds using Godot 4.8 beta2. The track measurement includes preparing its surface and building the mesh. Each rig round contains 720 draws per version. Track surface arrays matched across all six builds, including all 72,721 vertices. Both adapters produced identical mesh transforms for 173 poses. The updated Nitro visual test also exercises distinct metadata and sample data with otherwise identical tracks.

| CPU work | Ángela M1 before → after | Shared Linux VM before → after |
| --- | ---: | ---: |
| Build the dirt track for either car | 1.659 → 1.008 s | 4.187 → 2.448 s |
| Animate the Nitro once | 0.901 → 0.310 ms | 2.156 → 0.831 ms |

Building the complete Nitro visual on Ángela took a median 100.48 ms before and 102.50 ms after across five builds per version. During driving, 60 frames per start supplied 420 real query points. Each round replayed those points four times through each version. All surface fields matched byte-for-byte after excluding obstacle lists and their omission diagnostics. With the script reference forced on Ángela, all six cases also matched. Dirt-track queries fell from 16.58 to 14.53 µs for Bisonte and from 16.23 to 14.56 µs for Nitro. These are source-editor measurements. Independent Linux checks passed for both activities, track rendering, effects, collisions and the 33,570-check native geometry suite.

| Ángela, µs per surface query | Runway | Dirt track | Lake shore |
| --- | ---: | ---: | ---: |
| Bisonte before → after | 12.32 → 9.12 | 16.41 → 9.63 | 15.16 → 11.95 |
| Nitro before → after | 12.41 → 9.09 | 16.14 → 9.60 | 12.78 → 9.67 |

## Driving from Home on Ángela

Twelve focused daytime drives started on the runway with fresh profiles, the native chassis evaluator, chase camera, Mobile/Metal and Automatic reconstruction. Each car ran three alternating pairs and completed 1,920 moving ticks per drive. The policy selected MetalFX Spatial Quality, with estimated 2880 × 1800 output and nominal 1920 × 1200 internal rendering. The built-in panel is 2560 × 1600. Physical drawable dimensions and MetalFX execution were unobserved.

| Median per drive, before → after | Mean FPS | 1% low FPS | p95 frame interval | p99 frame interval |
| --- | ---: | ---: | ---: | ---: |
| Bisonte | 46.415 → 46.422 | 29.195 → 28.776 | 23.312 → 23.434 ms | 24.691 → 24.745 ms |
| Nitro | 40.075 → 40.079 | 24.676 → 24.705 | 26.930 → 26.905 ms | 28.632 → 28.247 ms |

Mean FPS differences were within run-to-run variation. The median count of frames longer than 50 ms was zero for Bisonte and rose from zero to one for Nitro. Simulation time divided by wall time ranged from 1.0020 to 1.0033. Travel and speed after braking matched exactly in all six drives per vehicle, at 18.99 m and 0.299 m/s for Bisonte and 9.13 m and 0.287 m/s for Nitro. These short runs measure current source installations on one M1. Night drives, other GPUs, thermally sustained play and exported apps have separate acceptance gates.

## Windows

On Windows 11 x86-64 (Ryzen 9 5900X), the production visual provider matched the old provider byte-for-byte on all surface fields in 2,520 samples across both cars and three starts. The 72,721-vertex dirt mesh matched in all four variants, including the experimental prepared native path. That experimental path differed from the reference on 226 complete surface samples. The Windows scene therefore uses the reference surface evaluator with the scenery wall index removed. Revisit native selection when a Windows build passes [native geometry parity](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/49001619263/job/150720999356).

The Bisonte render audit passed 34 checks and the Nitro activity passed 99 with the previous surface provider. The separate road and mesh check exercised the final scene and animation adapter together. A human reservation on the Windows machine prevented exclusive paired timings. These checks exercise headless Windows functionality.

## Reproduction

The [rounds and source identities](car-render-2026-12-12.json) record the measurements. Extract the [comparison scripts](car-render-inputs.zip) to a scratch directory. From the repository root, write `git show 533ffdfb9:app/vehicles/ground/monster_car_2_model.gd` to `baseline_model.gd` beside the scripts. Use a full imported app with the pinned engine and the appropriate [native installation](../../../../research/rc-monster-truck/native/README.md). Run the scripts through the [checked runner](../../../tools/shared.md#one-godot-script) under the host's admission rules.

`bench_grid.gd` takes `-- --output=<fresh absolute JSON path>`. Run `bench_bind.gd` for the complete visual build and `bench_render_road.gd` for the driving tapes. Repeat the road test with `-- --reference` to exercise fallback. `bench_track.gd` compares prepared and original geometry on qualified native hosts. On Windows, use `test_car_render_road_win.gd` to compare the installed scene provider against the reference and the experimental native sampler. For the rendered comparison use [the Home probes](angela-car-drive-inputs.zip) with one frozen snapshot per version, a fresh profile per run and alternating order. The Mac snapshots share the December 12 Home campaign base and accepted damage changes. The baseline versions of both runtime files match commit `533ffdfb9`.
