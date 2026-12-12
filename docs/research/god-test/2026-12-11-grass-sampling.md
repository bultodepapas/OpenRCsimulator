# Shared grass sampling and the four-vehicle God Test, 11 December 2026

The base grass and photographic ground materials choose two texture offsets from the integer part of a continuous noise value. The same few pairs apply to every field and vehicle. A C++17 cooker evaluates them offline and writes two constant arrays into a shared shader include. Each array has nine pairs, including the rounded endpoint. This costs 288 bytes of binary32 vector values before shader compilation, plus one scalar for the grass tone at the stock pilot station. A custom pilot station retains the original tone calculation. The terrain shader still evaluates the spatial noise, blend, texture gradients and mip selection. [C++ cooker and reproduction](../../../tools/ground/README.md#shared-grass-sampling-constants)

The ordinary Simple grass path returns after a single texture read. The base-table optimization applies to Full grass, and the photographic table applies where the material draws that detail. Ground, near grass, worn path shoulders and lake banks include the shared code. The fixed sample offsets require no additional sampler, texture upload or per-frame CPU work.

## Visual acceptance

A first candidate also tabulated the offsets for the fine turf normal map. In a close 1080p view on Mesa llvmpipe, 95.83% of pixels met the limit of four RGB levels per channel, below the required 99%. GPU floating-point contraction can shift a hash slightly, and a small UV shift can be visible in the normal map. Restoring the analytic turf offsets brought that view to 100% within four levels. The final implementation retains that calculation.

The checker covers a pilot view, procedural close grass, photographic close grass, aerial terrain, a displaced pilot station and the Simple path. A grid compares all nine offset pairs for each salt and the stock anchor against the GPU's analytic result. Perturbed grid cells and a magenta replacement grass texture verify that the checks detect changes. With the stock Club field's 1.5 m tile and mowing markings, all six local Compatibility views passed. At least 99.980% of pixels were within four levels in each view. This was software-rendered image verification. [Checker](../../../app/tests/check_grass_sampling.gd)

On the RTX 3060 Ti, the 6 m fixture passed the same six views and all grid controls. The photographic close view had the largest deviation, with 99.9384% of pixels within four levels per channel and a peak of 12. Every other view had 100% within four levels. The Simple control peaked at one level. A separate local check exercised near-grass, worn-shoulder and lake-bank materials on a lit patch. Their respective shares within four levels were 100%, 99.986% and 99.952%. A scoped Linux release PCK also loaded all four shaders and their transitive includes in a separate Compatibility process. A requested Mobile export check on this development host fell back to OpenGL because the host lacked a Vulkan driver. Mobile and Metal remain unverified.

## Isolated RTX terrain timing

The checker used the full-detail material, a 6 m base tile, native 1920 × 1080 and VSync off. For each view it alternated analytic/cooked and cooked/analytic across four pairs, warmed for 30 draws per arm and recorded 120 intervals per arm. Each value is the median of the four per-arm medians. Godot reports the last measured viewport GPU duration without an independent freshness stamp. Wall time measures completed render intervals. The close view used the procedural fine turf and the unchanged normal-map sampling. The separate photographic close view was image-scored.

| RTX 3060 Ti, Forward+/Vulkan | GPU median, analytic → cooked | Wall median, analytic → cooked |
| --- | ---: | ---: |
| Pilot | 0.926 → 0.817 ms | 1.336 → 1.166 ms |
| Close grass | 1.525 → 1.353 ms | 1.630 → 1.456 ms |

All four pairs improved both GPU and wall time in each view. In the pilot view the first analytic GPU reading was higher than the next three (1.313 ms versus 0.925–0.927 ms). All three subsequent cooked readings were 0.813–0.820 ms. The paired reductions persisted after the opening pass.

## Expanded campaign

The standard workload now includes an Ugly Stik circuit, an Avanti circuit, an FPV drone takeoff and eight-second hover, and an eight-second airship cruise. Each arm uses the same aircraft-specific manifest. The circuits use native fixed-wing physics and the classic sky. The drone and airship use their respective supported reference backends and clear skies. Seed 1253, calm weather, Medium scene detail, 100% render scale, VSync disabled and unlimited FPS apply across all four. [Campaign](../../../tools/godtest/README.md#commands)

The comparison used Godot 4.8-beta2 (`cafc17a19`) on Uranio’s physical RTX 3060 Ti, Forward+/Vulkan, with a 1920 × 1080 borderless Weston display. Source baseline `48326b906` already includes the optimized horizon. Each arm used the automatic graphics policy with the explicit settings above. The reference flew Stik, Avanti, drone and airship in order. The candidate used the reverse order. The hardware shared resources with Frigate. The four per-vehicle manifests executed on each arm match the new suite’s options. Reproduce the workload on a 1080p desktop with:

```sh
tools/godtest/godtest graphics-standard --rendering-method forward_plus --rendering-driver vulkan
```

All eight runs completed with valid data and complete route coverage. Each flight phase confirmed 1920 × 1080, scale 1.0, unlimited FPS and VSync disabled. The slow-frame counts use the exact 120 FPS interval (1,000,000/120 microseconds), independently counted in the accepted frame streams. God Test marked the runs `NOT_QUALIFIED` because GPU-utilization sampling was partial. The rates describe engine frames and do not measure physical monitor presentation.

| Phase | Mean FPS | 1% low FPS | p95 (ms) | p99 (ms) | Frames over 8.33 ms / measured frames |
| --- | ---: | ---: | ---: | ---: | ---: |
| Stik circuit | 252.91 → 273.35 | 124.11 → 131.31 | 5.400 → 5.058 | 6.631 → 6.265 | 32/17,001 → 20/18,375 |
| Avanti circuit | 258.49 → 258.51 | 130.29 → 118.82 | 5.198 → 5.285 | 6.354 → 6.615 | 42/40,338 → 63/40,342 |
| Drone takeoff | 300.30 → 294.15 | 82.38 → 96.81 | 7.170 → 7.674 | 9.149 → 8.645 | 46/2,162 → 45/2,117 |
| Drone hover | 341.82 → 348.38 | 149.39 → 160.02 | 4.403 → 4.047 | 5.538 → 5.085 | 0/2,740 → 1/2,793 |
| Airship cruise | 246.53 → 244.32 | 105.44 → 111.00 | 5.103 → 5.284 | 6.604 → 6.971 | 4/2,078 → 5/2,060 |

Both drone hovers held for 8.00 simulated seconds with 0.00 m maximum reported drift. Both airship cruises advanced 17.02 m with 5.29 m minimum clearance. The Stik circuit gained 8.1% mean FPS and its 1% low increased. The Avanti mean was essentially unchanged, while the 1% low fell from 130.29 to 118.82. Its frames exceeding 33.33 ms increased from five to eleven, while its longest frame fell from 56.64 to 39.80 ms. A planned reversed Avanti pair and an additional hardware Club-material check were withheld when a separate workload started on Uranio. One pair per vehicle leaves the flight differences exploratory.

**Default decision.** Keep the cooked base and photographic offsets and the stock pilot tone enabled. The isolated terrain required less GPU and wall time in all eight timed pairs, both close-view image checks passed with the analytic turf normals, and the eight flights completed. Flight-level gains vary with the camera and workload. The Avanti tail remains an open measurement.

No physical Intel measurements were available for this iteration. Before any rendering work, Megatron reached 82 °C under an external load, above the 80 °C cutoff. Later idle readings of 64, 48, 60 and 58 °C did not reach the sustained admission window. Primis had a graphics-capable agent but its admission coordinator was unavailable in this session.
