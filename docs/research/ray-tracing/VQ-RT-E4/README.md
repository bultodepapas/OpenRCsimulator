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

## Independent review

A Good Enemy helper read patches 0005 to 0007 and the application's engine-scene code on 2026-12-12, without running anything. Its verdict: 0006 is acceptable for development use; the ownership model must change before the engine scene becomes the default caster path. Accepted findings:

| Finding | Action |
| --- | --- |
| The application switches a caster's own shadow off after polling aggregate status once per second, while the engine decides per instance and per frame what it traces. An owned part whose mesh is replaced, as crash and broken-propeller code do, loses its mark in the engine and then has no shadow at all. | The decision moves into the engine: patch 0011, being drafted, excludes an instance from the sun's shadow maps only in frames where the engine actually traces it. The application then stops switching shadows in engine mode. |
| The Stik's gear carries blend shapes driven by wheel load, so it alternates between traced and skipped. | Same patch: an instance that is not fully traced keeps its shadow-map shadow in that frame. |
| A surface whose BLAS failed is dropped while its instance still joins the TLAS. | Same patch: all surfaces or none. |
| The engine's scene state is global to the renderer. A SubViewport of another world rendered in the same frame would shade against the flight world's TLAS. | Same patch: the terms are active only while the engine scenario is rendered. |
| Index values in mesh buffers are range-checked in debug builds only. A malformed imported mesh could feed an acceleration-structure build with out-of-range reads. | Same patch if the maximum index can be recorded when a surface is created; until then only stock and admitted aircraft are marked. |
| With about 130 casters the 16 bounding spheres may merge into a few large ones, so most fragments near the field would trace. | Measure with the static world and MultiMesh batches before choosing defaults. |

Not adopted: nothing was rejected. Not verified by the review: draw-list state during the TLAS build, the specializer's handling of ray-query instructions without a result, and behaviour in the editor.

## Stage 2 on the application side

Written and checked headless on 2026-12-12 (`test_rt_static` 184 checks, `test_rt_engine_scene` 156); patches 0008 and 0011 are not built yet, so nothing below has run on a GPU.

- The first census of the Club field admitted no MultiMesh batch at all: every parked car, parked aircraft and rock batch is built with shadow casting off and relies on a painted contact patch. The plan's scene contract now names these [traced-only casters](../../../plans/optional-ray-tracing.md#42-scene-contract).
- Census with that rule, engine scene only: 14 batches with 28 items, 537,007 triangles and 412 TLAS instances of the engine's 4,096: three car batches with 11 cars, eight parked-aircraft batches with 13 aircraft, three rock batches. Canopy glass is left out by surface. One more static mesh joins; the others are beyond the 120 m reach.
- People, vegetation, birds, flat pieces and anything that alpha-tests or moves vertices stay out.
- With patch 0011 the controller no longer switches any shadow setting in engine mode. It marks casters, marks again a part whose mesh was replaced, and hides its projected cues from the engine's per-instance answer.
- Expected on the GPU: about 108 caster bounds merged by the engine into 16, and a traced shadow on top of the painted contact patch under cars and parked aircraft, because those patches share one mesh with the people's.

## Patches 0008 and 0011 on the GPU

Built together with 0009 and 0010 on 2026-12-12; all compiled on the first attempt.

| Check | Result |
| --- | --- |
| MultiMesh probe: 200 boxes in one batch, shadow casting off | 14 of 14 checks: 200 TLAS instances from one BLAS, traced shadow at 0.37 of the lit ground, the status follows a moved item and a changed visible count, no shadow once disabled |
| Ownership probe: two boxes with their own shadow casting left on | 28 of 28 checks: exactly one shadow per box with the engine scene on; a box whose mesh is swapped keeps a shadow-map shadow; a box with a blend weight is not traced and keeps one; all return to shadow maps when the scene is disabled |
| Engine-scene probe, specular probe, hit-colour probe | Pass |
| Validation layers on all five probes | No message |
| Known-answer fixture; feature-off game capture | 90 of 90; SHA-256 `7f0cec87…`, identical to the official engine |

## In the game with patches 0001 to 0011

Club field by day, `--rt=aircraft_shadows --rt_scene=engine --rt_world=on`, looking from the pilot toward the car park. Left the lane with nothing traced, right the engine scene:

![The car park without tracing and with the engine-owned scene](in-game-car-park.jpg)

![The pits and parked aircraft without tracing and with the engine-owned scene](in-game-parked-aircraft.jpg)

- The parked cars and the table under the shelter cast traced shadows. They had none before: they are built without shadow casting.
- The controller reports 86 aircraft parts, 3 shared and 8 traced-only static objects and 14 traced-only batches marked; the engine reports 550 TLAS instances from 329 BLAS, 14 batches with 28 items, none dropped, none failed, and 108 instances traced in full and taken out of the sun's shadow maps by the engine. 111 casters carry a colour, 3 fall back to grey.
- Each capture exited by itself in 17 to 54 seconds once the shader caches were warm.
- The flight cost of this configuration has not been measured: the [test host went down](../2026-12-12-test-host-crashes.md) before that batch.

## Open

- Flight cost in engine mode with ownership, the static world and the batches.
- The painted contact patches under cars and parked aircraft now sit under a traced shadow.
- No cost or memory measurement. The usage flags on every mesh buffer with the setting on are unmeasured.
- Surfaces that alpha-test are traced by the script registry when opaque enough, and skipped by the engine.
- Stage 3, skinned meshes, is not started.
