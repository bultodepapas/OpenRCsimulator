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

- The idle cost is gone in the warm run: 2.68 ms, the same as the official engine.
- The runs right after the build were slower and uneven (279–355 FPS, with frames of 18–50 ms) while pipelines compiled in the background. One run with the setting off also read 371 FPS. The spread between single runs on this shared host is about 0.1 ms, so these numbers need paired repeats before they count.
- The ubershader fallback still carries the ray-query code, by design, so the shadow is never missing while a pipeline compiles.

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
| The 0.25 ms cost of the startup setting is most likely the ray-query code raising the lighting shader's register use for every fragment. | Patch 0003: a specialization constant so the driver removes that code while nothing is traced. |
| Render-thread callbacks could run after the controller retired; a yield during binding was lost. | Guards and a hold flag in the controller. |
| Rebuilding the TLAS in place every frame needed a synchronization-validation run. | Done the same day: both probes, with synchronization validation enabled and the aircraft moving, report nothing. |

The project does not enable the engine's physics interpolation, so the transforms the registry reads are the ones drawn.

## Open

- Paired repeats of the idle and traced costs after patch 0003, and the long first launch, which patch 0003 does not address.
- Every scene-shader variant now compiles as GLSL 4.60 with ray-query support when the setting is on. Compile time, pipeline-cache size and the cost for fragments that never trace are not measured.
- Other aircraft, the magnifier and lake views, and motion in the game itself.
- A TLAS left unbuilt after a BLAS rebuild cannot be detected by the renderer; the application must not hand over such a TLAS.
- Export template, Windows build, native-kernel and replay checks for the lane.
