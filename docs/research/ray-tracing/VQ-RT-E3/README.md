# VQ-RT-E3: sun visibility traced inside the engine's lighting — 11 December 2026

[Plan](../../../plans/optional-ray-tracing.md#63-engine-lane-and-integrated-shadows) · [Lane tooling](../../../../tools/graphics/raytracing/README.md) · [E1 baseline](../VQ-RT-E1/README.md) · [S1 composite](../VQ-RT-S1/README.md)

**Result:** with one patch, the Forward+ scene shader traces the sun's visibility itself against the application's TLAS. The ray-traced shadow is then the directional light's own shadow term: darkness and colour agree with the shadow map without any calibration, the shape holds at height, and self-shadowing is clean. With the startup setting off, the patched engine is indistinguishable from the official one in the checks run. The game runs on it with the feature on. Two costs are open: the setting slows every frame by about 0.25 ms even when nothing is traced, and the first launch recompiles every scene shader.

![Shadow map on the left, ray tracing inside the lighting on the right](shadow-map-vs-integrated.jpg)

| Identity | Value |
| --- | --- |
| Patch | [`0001-openrc-rt-sun-visibility.patch`](../../../../tools/graphics/raytracing/patches/0001-openrc-rt-sun-visibility.patch), 13 files, +371 −1, SHA-256 `61c35f2b…3d7c3645`, on pin `cafc17a19` |
| Build | Linux test host, incremental 4 min 26 s after the E1 build, no compile error on the first attempt |
| Device | NVIDIA GeForce RTX 3060 Ti, driver 620.70.10, Forward+ on Vulkan, 1920×1080, 4× MSAA |
| Probe | [`s1_composite_probe.gd`](../../../../research/performance/raytracing/s1_composite_probe.gd) with `--seam=integrated`; project setting `rendering/openrc/ray_tracing/scene_queries=true` through `override.cfg` |
| Kept here | Four probe reports, one receipt, the comparison sheet |

## What the patch adds

- A startup project setting, `rendering/openrc/ray_tracing/scene_queries`, default off. Only when it is on and the device supports ray queries do the scene shaders gain the ray-query code and two extra bindings in the render-pass uniform set: the TLAS at binding 39 and a 96-byte parameter block at binding 40.
- Three experimental `RenderingServer` methods: `openrc_rt_is_available`, `openrc_rt_set_scene` and `openrc_rt_get_status`.
- In the directional-light loop, the light whose direction matches the supplied sun direction has its shadow term joined with the traced visibility before diffuse and specular light are accumulated. The traced term keeps the light's opacity and is not cut off by the shadow-map distance fade.
- The early-out by caster bounding spheres and the Vogel disc sampling of the plan. With no spheres nothing is traced.
- Mobile, Compatibility and the dummy renderer are untouched.

## Checks

| Check | Result |
| --- | --- |
| Feature off: [F2 fixture](../VQ-RT-F2/README.md) on the patched engine | 90 passed, 0 failed |
| Feature off: game capture, Club field, Ugly Stik, native shadows | SHA-256 identical to the official binary and to the unpatched lane build |
| Feature on: probe with `--gpu-validation` | No validation message |

| Feature on, against the shadow map | Mask overlap (IoU) | Shadow-map only | Traced only | Umbra ratio, shadow map | Umbra ratio, traced |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ugly Stik at 6 m | 0.84 | 1,866 px | 137 px | 0.35 | 0.33 |
| P-51D at 6 m | 0.93 | 2,002 px | 65 px | 0.29 | 0.27 |
| Ugly Stik, close view with self-shadowing | 0.94 | 1,822 px | 863 px | 0.28 | 0.27 |
| Ugly Stik at 20 m | 0.60 | 9,808 px | 235 px | 0.50 | 0.48 |

The pixels only the shadow map darkens are its blur; at 20 m they are the grainy patch it degrades into.

## In the game

The flight controller selects this seam by itself when the engine reports it. Club field, Ugly Stik at 0.6 m, close-up view, native shadows on:

![Shadow map, composite on the official engine, and tracing inside the lighting on the patched engine](in-game-three-way.jpg)

The traced term reaches the game's own ground and grass shaders through the engine's light path, with no change to them.

Uncapped scripted flight over the Club field, 1920×1080, 4× MSAA, one 15-second run each after 3 seconds of warm-up. Single runs on a shared GPU: indicative only.

| Engine and state | Mean FPS | Frame p50 | Frame p95 |
| --- | ---: | ---: | ---: |
| Official engine, no ray tracing | 404 | 2.66 ms | 3.22 ms |
| Official engine, composite active | 370 | 2.83 ms | 3.67 ms |
| Patched engine, startup setting off | 401 | 2.68 ms | 3.26 ms |
| Patched engine, startup setting on, nothing traced | 377 | 2.93 ms | 3.50 ms |
| Patched engine, startup setting on, tracing active | 361 | 3.02 ms | 3.67 ms |

- Tracing the aircraft's shadow costs about 0.1–0.2 ms per frame in flight, inside the 0.7 ms budget.
- **The startup setting alone costs about 0.25 ms per frame**, before anything is traced. The shader variants with ray-query code are slower for every fragment. This exceeds the plan's Off limit for a player who has enabled the startup setting and then turned the effect off. With the setting off the patched engine matches the official one.
- The first launch with the setting on took 93 s instead of 15 s on this host, because every scene shader was compiled again.

## Motion

The probe draws the shadow map and the traced shadow together while the aircraft moves 0.5 m per frame, which is 41 pixels in that view. A traced shadow one frame late would widen the dark area by that much. The dark area has the same extent and pixel count as with the aircraft at rest, on both seams: integrated on the patched engine and composite on the official one. One speed, one direction, one view; no control run with a deliberately late snapshot.

## After patch 0003

[`0003-openrc-rt-lean-idle.patch`](../../../../tools/graphics/raytracing/patches/0003-openrc-rt-lean-idle.patch) adds a specialization constant that is true only while a scene with casters is set, so the driver removes the ray-query code from the pipelines used while nothing is traced. It also caps the ray-origin offset at 5 cm and runs the early-outs from the offset origin.

Same flight, same host, patches 0001–0004, single 15-second runs:

| State | Mean FPS | Frame p50 | Frame p95 |
| --- | ---: | ---: | ---: |
| Startup setting on, nothing traced, warm cache | 398 | 2.68 ms | 3.26 ms |
| Startup setting on, aircraft shadow traced, warm cache | 381 | 2.81 ms | 3.34 ms |

- In these single runs the idle cost looked gone: 2.68 ms, the same as the official engine. **The paired runs below do not confirm that.**
- The runs right after the build were slower and uneven (279–355 FPS, with frames of 18–50 ms) while pipelines compiled in the background.
- The ubershader fallback still carries the ray-query code, by design, so the shadow is never missing while a pipeline compiles.

## Paired runs

Same flight and host, patches 0001–0004, warm caches, interleaved 15-second runs. Frame p50 in milliseconds per round:

| State | Round 1 | Round 2 | Round 3 | Mean |
| --- | ---: | ---: | ---: | ---: |
| Official engine | 2.651 | 2.661 | 2.686 | 2.67 |
| Patched engine, startup setting off | 2.640 | 2.670 | 2.686 | 2.67 |
| Patched engine, startup setting on, nothing traced | 2.840 | 2.862 | 2.853 | 2.85 |
| Aircraft shadow traced | 3.012 | 3.025 | 3.033 | 3.02 |
| Aircraft shadow and 4 ambient rays | 3.046 | 3.049 | 3.067 | 3.05 |
| Aircraft and static world traced | 3.171 | 3.207 | 3.211 | 3.20 |
| Aircraft, static world and 4 ambient rays | 3.249 | 3.257 | 3.248 | 3.25 |

The first three rows are one interleaved set; rows three to five are a second set, whose idle rounds read 2.832, 2.853 and 2.877; the last two rows are a third set, whose aircraft-only rounds read 3.019, 3.028 and 3.034.

- With the setting off the patched engine costs nothing: it matches the official engine in every round.
- **The startup setting alone still costs about 0.19 ms per frame with nothing traced.** Patch 0003 did not remove it; the earlier single runs were misleading. [Patch 0005](#patch-0005-the-idle-cost) found and removed the cause.
- Tracing the aircraft's shadow adds 0.17 ms to that, four ambient rays 0.03 ms more, and the [static world](../VQ-RT-S5/README.md) 0.17 ms more.
- Everything on costs 0.58 ms over the official engine in this flight, inside the 1.5 ms limit for tiers 1–2. The aircraft tier alone costs 0.35 ms against its 0.7 ms limit, of which more than half is the idle cost.
- Frame time is the whole frame, CPU and GPU together, on a GPU shared with another service. Rounds differ by up to 0.04 ms.

## Patch 0005: the idle cost

A helper found the cause on 2026-12-11 with one build. The engine specializes SPIR-V on the CPU before it creates a pipeline, using the vendored `re-spirv`. That code did not know the ray-query instructions. With the startup setting on, every scene shader declares the TLAS, so `re-spirv` gave up on all of them and the driver received unspecialized code for every scene pipeline. The specialization bit of patch 0003 therefore never removed anything.

- Evidence for the cause: an idle run logged 638 lines of `OpTypeAccelerationStructureKHR is not supported yet`; switching the specializer off with the setting off reproduces the same slowdown (2.85–2.88 ms against 2.67–2.69 ms); the GPU profile shows the depth pre-pass at 0.636 ms idle against 0.345 ms off before the patch, and 0.350 against 0.348 after.
- [`0005-openrc-rt-idle-cost.patch`](../../../../tools/graphics/raytracing/patches/0005-openrc-rt-idle-cost.patch) adds the acceleration-structure and ray-query types and the ray-query instructions to `re-spirv`, with their operands, and marks the proceed instruction as having side effects. 65 lines in two files.

Helper's interleaved runs after the patch, frame p50 in milliseconds:

| Round | Setting off | Setting on, nothing traced |
| --- | ---: | ---: |
| 1 | 2.647 | 2.700 |
| 2 | 2.679 | 2.692 |
| 3 | 2.658 | 2.689 |

- The idle cost falls from 0.16–0.19 ms to about 0.03 ms. A second set with the idle run first reads the same.

The lead repeated it independently with the application code of that evening, three interleaved rounds:

| State | Round 1 | Round 2 | Round 3 | Mean |
| --- | ---: | ---: | ---: | ---: |
| Setting off | 2.686 | 2.688 | 2.691 | 2.69 |
| Setting on, nothing traced | 2.684 | 2.692 | 2.696 | 2.69 |
| Aircraft shadow traced | 2.834 | 2.855 | 2.850 | 2.85 |
| Aircraft, static world and 4 ambient rays | 3.097 | 3.083 | 3.091 | 3.09 |

- **The idle cost is gone**: 0.003 ms in this set.
- The aircraft's shadow costs 0.16 ms and everything on 0.40 ms, down from 0.35 ms and 0.58 ms before the patch, because idle pipelines and traced pipelines are both specialized again.

- With the aircraft shadow traced the helper read 2.83–2.85 ms, against 3.02 ms before; those runs were not interleaved with the earlier ones.
- Checks on the patched build: the feature-off capture has the official engine's SHA-256 `7f0cec87…b8dc7154`; the known-answer fixture passes 90 of 90, now through the specializer; the sun probe returns the same numbers as before with no validation message.
- Open: the 0.03 ms that remains; a first run with a cold pipeline cache hangs at exit until the runner's timeout, on the earlier build as well; the change could be offered to the `re-spirv` project.

## Compared with the composite

- No light-balance estimate is needed: the renderer removes exactly the sun's share.
- Specular light, emission and other lights are left alone.
- Transparent surfaces and shaders with their own `light()` function receive the term through the engine's light path. Not yet checked on the game's ground, grass and water shaders.
- It needs the patched engine and a restart to enable, because the shader source changes.

## Independent review

A Good Enemy helper read both patches, the patched shader and the application code on 2026-12-11. It found nothing that changes behaviour with the startup setting off. Accepted findings:

| Finding | Action |
| --- | --- |
| On the patched engine the controller counted calls, not evidence, before taking the aircraft out of the shadow maps. | Controller to require the engine's status and the casting sun's own direction first. |
| The engine state is global and the sun is matched by direction, so two controllers, or a second world lit from the same direction, would interfere. | One controller at a time, enforced in the application. Identity per world is a later patch. |
| A light with zero shadow opacity is treated as having no native shadow and gets the traced term at full strength. | The controller treats zero opacity as a sun that is not casting. |
| The ray origin offset grows without limit with distance: 0.2 m at 100 m, enough to lift a receiver through a thin part. The early-out tested the unoffset position. | Offset capped and the early-out moved to the offset origin, in patch 0003 and in the composite. |
| The 0.25 ms cost of the startup setting is most likely the ray-query code raising the lighting shader's register use for every fragment. | Patch 0003: a specialization constant so the driver removes the ray-query code from idle pipelines. The [paired runs](#paired-runs) still show 0.19 ms, so the hypothesis is not confirmed. |
| Render-thread callbacks could run after the controller retired; a yield during binding was lost. | Guards and a hold flag in the controller. |
| Rebuilding the TLAS in place every frame needed a synchronization-validation run. | Done the same day: both probes, with synchronization validation enabled and the aircraft moving, report nothing. |

The project does not enable the engine's physics interpolation, so the transforms the registry reads are the ones drawn.

## Open

- The 0.03 ms left of the idle cost after [patch 0005](#patch-0005-the-idle-cost), a hang at exit on a cold pipeline cache, and the long first launch.
- Every scene-shader variant now compiles as GLSL 4.60 with ray-query support when the setting is on. Compile time, pipeline-cache size and the cost for fragments that never trace are not measured.
- Other aircraft, the magnifier and lake views, and motion in the game itself.
- A TLAS left unbuilt after a BLAS rebuild cannot be detected by the renderer; the application must not hand over such a TLAS.
- Export template, Windows build, native-kernel and replay checks for the lane.
