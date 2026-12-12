# VQ-RT-E4: engine-owned caster scene, stage 1 — 11 December 2026

[Plan](../../../plans/optional-ray-tracing.md#63-engine-lane-and-integrated-shadows) · [Lane patches](../../../../tools/graphics/raytracing/README.md#patches) · [Inputs](../2026-12-11-next-tier-inputs.md#3-the-forks-acceleration-structures) · [Probe](../../../../research/performance/raytracing/e4_engine_scene_probe.gd)

**Result:** the engine builds the ray-traced caster scene itself, in C++, from the meshes' own vertex and index buffers. An application only marks instances. A box and the stock Ugly Stik cast correct traced shadows through it on the first build. The game can use it behind the developer argument `--rt_scene=engine` and then gives the same shadow as the script-side registry; the registry stays the default.

![The same scene with the engine's caster scene enabled and disabled](engine-scene-on-off.jpg)

Both casters have their own shadow casting off, so every shadow on the left comes from the engine's scene. The left capture was taken at frame 15, while 36 of the aircraft's surfaces were still queued.

| Identity | Value |
| --- | --- |
| Patch | [`0006-openrc-rt-engine-caster-scene.patch`](../../../../tools/graphics/raytracing/patches/0006-openrc-rt-engine-caster-scene.patch) on 0001–0005: 13 files, about 1,000 lines; first draft SHA-256 `53ab9416…7142c0`, compiled on the first attempt in 4 minutes; revised the same day to `b0696785…61b2a` |
| Device | NVIDIA GeForce RTX 3060 Ti, driver 620.70.10, Forward+ on Vulkan, 1920×1080, 4× MSAA |
| Reference | Position formats, compressed positions and TLAS growth are adapted from the NVIDIA fork's `render_raytracing.cpp` under the MIT licence; the notice is in the patch header |

## What the patch adds

- `RenderingServer.instance_set_openrc_rt_caster(instance, enabled)` marks an instance. The mark is independent of the instance's shadow casting and is dropped when its mesh is replaced.
- `RenderingServer.openrc_rt_set_engine_scene(scenario, enabled)` makes the Forward+ renderer own the scene for one scenario: one BLAS per mesh surface from the raster buffers without a copy, at most eight builds per frame, a TLAS rebuilt each frame before the scenario is drawn, and up to 16 caster bounding spheres computed by the engine. The parameter block grows from 256 to 448 bytes.
- `openrc_rt_set_scene` keeps supplying the sun and sample count; its TLAS and sphere arguments are ignored while the engine scene is on.
- Surfaces that alpha-test or do not cast are skipped. MultiMesh and skinned instances are counted and skipped in this stage.
- With the startup setting off nothing changes. With it on, every mesh vertex and index buffer is created as an acceleration-structure input from startup.

## Checks

| Check | Result |
| --- | --- |
| Box alone | Traced shadow at 0.38 of the lit ground's luminance; 1.03 with the engine scene disabled. One instance, one BLAS. |
| Stock Ugly Stik, 90 marked instances | Correct aircraft shadow through the compressed-position path; 96 BLAS, none failed, 16 spheres; two instances counted as skinned |
| Known-answer fixture on this build | 90 passed, 0 failed |
| Feature-off game capture | SHA-256 `7f0cec87…`, identical to the official engine |
| Validation layers, first draft | One error, twice per run: `VUID-VkPipelineShaderStageCreateInfo-pName-00707` from the minimal ray-tracing pipeline the patch creates for the TLAS build. The engine's shader container sorts stages by type while the patch listed its modules in another order. |
| Validation layers, revision | No message, in the probe and in two game captures |
| Game, aircraft close-up, script registry against engine scene | 25 pixels differ out of 2 million; controller active in both; engine scene: 86 aircraft instances marked, 131 BLAS, none failed |
| Game, flightline barrier with the static world | Same barrier shadow in both; 3 static objects marked; 130 BLAS |

## Open

- The Stik's main gear and nose strut carry blend shapes driven by wheel load, so the engine skips them whenever a weight is not zero. In engine mode they keep their shadow-map shadow.
- No cost or memory measurement. The usage flags on every mesh buffer with the setting on are unmeasured.
- Surfaces that alpha-test are traced by the script registry when opaque enough, and skipped by the engine.
- Stage 2, MultiMesh batches, is drafted as patch 0008 and not built. Stage 3, skinned meshes, is not started.
