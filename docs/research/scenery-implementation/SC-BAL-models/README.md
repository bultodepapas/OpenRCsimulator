# Club balloon model comparison

The left image shows Lightweight. The right shows Detailed 3D with the same Boyacá palette, camera, lighting, basket swing and burner state. Both were captured at 1920 × 1080 on an Intel UHD 630. The [Club field capture](club-1080.jpg) shows the detailed model from pilot height in an Ugly Stik flight with Calm weather and Low scenery detail on Linux OpenGL Compatibility.

![Close views of the lightweight and detailed balloons](close-pair.jpg)

## Isolated GPU timings, 13 December 2026

The comparison used Godot 4.8-beta2, 1920 × 1080 output and internal resolution, 4× MSAA, uncapped rendering and VSync off.

| GPU and renderer | Camera distance | Lightweight GPU ms | Detailed 3D GPU ms |
| --- | ---: | ---: | ---: |
| Intel UHD 630, Linux OpenGL Compatibility | 580 m | 4.310–4.353 | 4.305–4.315 |
| Intel UHD 630, Linux OpenGL Compatibility | 32 m | 5.151–5.382 | 5.558–5.613 |
| RTX 3090, Windows Vulkan Forward+ | 580 m | 0.089 | 0.090 |
| RTX 3090, Windows Vulkan Forward+ | 32 m | 0.120–0.121 | 0.151 |

Each number is the median time for the whole isolated viewport in one of two 90-frame passes per model and distance. Each pass had 30 warmup frames. The order was lightweight, detailed, detailed, lightweight. Both used one draw. A complete Club flight and other GPUs have separate performance costs. [Intel per-pass measurements](uhd630.json) · [RTX per-pass measurements](rtx3090.json) · [Measured input hashes](inputs.json)

The [asset generator](../../../../tools/scenery/balloon/bake.py) bakes the geometry and six cloth colours for each representation. Lightweight loads only the original 540-triangle far mesh. The daytime benchmark used Detailed meshes with 1,524, 5,328 and 13,924 triangles. Projected size determines which mesh the renderer submits. The close envelope encloses 2,199.74 m³ with its volume centroid 8.756 m above the mouth.

The [comparison fixture](../../../../research/scenery/balloon/compare_models.gd) captures both distances. On a standalone host with Vulkan, run the following command from the repository root with a fresh output directory. Select `gl_compatibility` to repeat the Intel route. Shared hosts use their [admitted renderer routes](../../../../tools/testqueue/README.md). The measurement hosts imported an isolated copy of the same presenter and assets with the comparison script installed as `app/tests/compare_models.gd`.

```sh
"$(app/get-godot.sh)" --path app --rendering-method forward_plus --resolution 1920x1080 \
  --script "$PWD/research/scenery/balloon/compare_models.gd" -- --out="$PWD/tmp/balloon-comparison"
```

## Night burner

The six liveries use the same cloth transmission pattern. Light rises from the open throat, scatters through the dyed panels and falls off at the crown. Doubled seams, load tapes and the heat skirt attenuate the light. The two modeled burner jets widen above the coils, with a blue core and a warmer tip. Upward-facing surfaces catch a small reflection. The airborne Dawn Patrol and the grounded Levin glow guided the appearance. [Dawn Patrol photograph](https://commons.wikimedia.org/wiki/File:Albuquerque_Balloon_Fiesta_Dawn_Patrol.jpg) · [Levin photograph](https://commons.wikimedia.org/wiki/File:Hot_air_balloons_glowing_at_night_at_Lift_Off_Levin_night_glow.jpg)

![Idle, burning, reduced flashes and dusk at a fixed viewing distance](night-cycle.jpg)

The [six liveries](night-liveries.jpg) were also captured on Vulkan Forward+ at the same native pulse. Across both OpenGL Compatibility and Vulkan Forward+ on Linux Mesa llvmpipe, 48 comparisons exercised both models at 32 m and 580 m. The resolved Boyacá lower panel gained 0.167 and 0.172 in linear display luminance on the two renderers. Its crown sample gained zero. Repeating the held sample reproduced identical pixels.

The native director derives the effect from each balloon’s four-second heating command and accepted simulation ticks. Full night contrast starts at −4° solar elevation and smoothly falls to 10% by +3°. Normal cloth response rises over 50 ms and fades over 300 ms after cutoff. Reduced flashes smooth the onset over 600 ms, limit peak cloth emission to 32% and suppress the visible jets. In the production shader, fabric, jets and hardware share an opaque draw. The detailed model uses 1,524, 5,376 and 13,972 triangles from Far to Close. Lightweight uses 540.

The [Club night view](club-night.jpg) shows the burner during an Ugly Stik flight at the Club. Both panels use the pilot’s position at 1.7 m and accepted tick 2,880 (12 s). The left view uses the normal 50° vertical field of view and the right uses an 8° zoom. The scene uses the Calm weather preset and fixed astronomical lighting at 19:00 at the reference equatorial site on the March equinox. The Sun is 13.16° below the horizon. [Player flight fixture](../../../../research/scenery/flight_effects.gd)

**Night GPU timings at 1920 × 1080.** The stationary benchmark submits one Boyacá balloon against a dark background with the burner at peak cloth emission. Each range spans the medians of two 90-frame passes at 4× MSAA. Values are total GPU milliseconds for the isolated viewport. Both options used one draw. [Per-pass results and settings](night-gpu.json) · [Benchmark input hashes](night-inputs.json)

| GPU and renderer | Distance | Lightweight | Detailed 3D |
| --- | ---: | ---: | ---: |
| Intel UHD 630, Linux OpenGL Compatibility | 580 m | 4.292–4.329 | 4.305–4.323 |
| Intel UHD 630, Linux OpenGL Compatibility | 32 m | 5.217–5.291 | 5.935–5.945 |
| RTX 3090, Windows Vulkan Forward+ | 580 m | 0.090 | 0.091 |
| RTX 3090, Windows Vulkan Forward+ | 32 m | 0.116–0.122 | 0.146 |

The Club capture and the 48 isolated visual checks used the qualified Linux x86_64 kernel (SHA-256 `256656b6642494e870a0ae8b7af4c27c79f0eaa72a47748bd3f519fefa58b821`). The isolated GPU timings measure the submitted material and mesh at a prescribed pulse.

Append `--night` to the [comparison command above](#isolated-gpu-timings-13-december-2026) to repeat the GPU measurements. To capture the native pulse and the full Club view, use the pinned editor with a verified native stage and fresh output directories:

```sh
"$(app/get-godot.sh)" --path app --rendering-method forward_plus --resolution 1920x1080 \
  --script "$PWD/research/scenery/balloon/night_glow.gd" -- --out="$PWD/tmp/balloon-night"
OPENRC_SCENE_DETAIL=low "$(app/get-godot.sh)" --path app --rendering-method gl_compatibility --resolution 1920x1080 \
  --script "$PWD/research/scenery/flight_effects.gd" -- --player-balloon=detailed --night-out="$PWD/tmp/club-night"
```

## Flight path

![Three pilot views of the same eastbound pass with detail crops](club-drift.jpg)

The three frames show 82.5, 165 and 247.5 s from a single pilot camera. The inset in each row enlarges that frame’s balloon. The Linux OpenGL Compatibility capture on Mesa llvmpipe saved all seven requested frames and matched the headless positions. Both headless runs exited successfully. The rendered runner timed out during shutdown after saving its report and printing the success marker.

One enabled Club balloon follows the horizontal wind measured by the flight weather provider. The stock field survey covers an ellipse centered 520 m north of the pilot, with north and east radii of 135 and 495 m. In a steady breeze it enters from the upwind edge. Coverage eases in and out over at most 12 seconds or 48 m. The camera can turn away, pause or change zoom while the pass follows the same accepted clock.

| Menu weather | Flight path | Time across the ellipse |
| --- | --- | ---: |
| Calm | Already aloft at N 520 m, E 245 m. The suspension hangs below the envelope as the balloon climbs and descends | Remains aloft |
| Steady breeze, 3 m/s from the west | E −495 to +495 m along N 520 m | 330 s |
| Crosswind, 5 m/s from the north | N 655 to 385 m along E 0 | 54 s |

A steady custom wind under 0.5 m/s starts the balloon already aloft near the middle and carries it toward the downwind boundary. Strong winds, gusts, vertical air movement and spatial wind profiles are outside the player pass. After an exit the sky remains clear until the next flight start or scenery reset.

The burner uses its four-second pulses to make small changes in cruise altitude. The target starts at 105 m, then changes by 3–5 m above or below that height at intervals of 75–106 s. The target moves at up to 0.18 m/s. Heating, cooling and inertia determine the actual height. In a 30-minute sea-level calm-air run with seed 0, height ranged from 100.0 to 111.3 m and vertical speed from −0.29 to +0.28 m/s. The first flame appeared at 12.0 s while the basket was still descending. It began to rise at 20.4 s.

![Native altitude trace with individual burner commands shaded in orange](calm-altitude.png)

The rendered rig retains over 40 m of obstacle clearance even at the lower survey limit. The highest obstacle in the stock route’s bounding rectangle is a 24.924 m tree crown. In one-hour standalone runs across 63 admitted density/temperature combinations with seed 0, the lowest and highest sampled centers were 81.46 and 131.72 m. The [regression](../../../../research/native-kernel/ambient_balloon_test.cpp) also exercises diagonal, reversed and weak winds, cold dense air, low density, solar independence and interpolation at large tick counts.

A single player balloon updates its motion in C++ at 20 Hz. The burner controller runs at 10 Hz. The presenter interpolates between accepted positions and submits at most one draw per frame. In a standalone Linux VM probe (Core i5-10500, g++ 13 `-O2 -ffp-contract=off`), the updated director took **0.061–0.085 µs per 60 Hz frame** in two batches. Each batch used the median of 21 three-minute passes with four tick accepts and one presentation per frame, after one warmup. The sampler returned constant air. This figure covers the C++ director alone. The [GPU comparison above](#night-burner) measures the material and mesh separately.

The [Club drift fixture](../../../../research/scenery/flight_effects.gd) exercises the player option with the selected weather. It first matches an accepted pose 1.05 s into the live native flight. With the Ugly Stik it starts on the runway in Steady breeze and already airborne in Crosswind. The stationary runway support solve refused the latter combination in this checkout. It then advances the same native director in a separate instance with the installed weather data and a fixed pilot camera to sample the complete route. Both cases submitted zero balloon draws at entry and retirement. [Positions and native backend identity](flight-paths.json) Run with the verified native stage and a fresh output directory. Replace `steady` with `crosswind` for the shorter pass.

```sh
OPENRC_SCENE_DETAIL=low "$(app/get-godot.sh)" --path app --rendering-method gl_compatibility --resolution 1920x1080 \
  --script "$PWD/research/scenery/flight_effects.gd" -- --player-balloon=detailed --drift-weather=steady --drift-out="$PWD/tmp/club-drift"
```
