# VQ-RTL-H1 · Material identity at the ray hit

On 13 December 2026, Uranio's RTX 3060 Ti ran the experimental Forward+ editor on Linux with the lane through 0018, H0 and H1. A compute shader queried the actual engine-built TLAS and its matching table. It fired 90 rays per readback through a fixed grid of indexed and unindexed triangles and empty cells. CPU expectations came from the scene's material and texture resources. The window was 1920×1080. This experiment measures identity at committed intersections.

| Scene change | Published rows | Observation |
| --- | ---: | --- |
| Two instances sharing a two-surface mesh | 4 | A different override on each surface of the first instance. A whole-instance override wins on both surfaces of the second. |
| Exchange the first instance's surface overrides | 4 | The two material RIDs trade positions. Their existing textures and revisions follow them. |
| Exchange just the two albedo textures | 4 | The material RIDs and instance keys stay fixed. The texture RIDs exchange places and both edited material revisions increase. |
| Delete the earlier instance | 2 | Both deleted surfaces miss. The surviving object's ordinal changes and its lifetime key stays fixed. |
| Recreate that instance and add two MultiMesh items | 8 | The replacement gets a fresh lifetime key. The two items share their owner's key and resolve to item indices 0 and 1. |
| Introduce a nine-surface mesh | 8 → 17 | The eight-build budget leaves one surface pending. All 18 rays aimed at the new object miss on that frame and hit the expected triangles on the next. |
| Expose all 2,048 MultiMesh items | 0 → 17 | The engine builds 4,109 TLAS entries. Both diagnostic handles disappear and the published generation becomes zero. Restoring two items restores all 17 rows. |
| Switch to a script-owned empty TLAS | 0 | The script TLAS is active with bit 8 set. The engine scene is off and the diagnostic pair is absent. |

Three independent launches each checked 720 ray outcomes across eight snapshots (128 hits and 592 misses), including the packed 24-bit caster colour on every hit. Reading both primitive indices on each surface distinguished triangle bounds from the original mesh surface index. The oracle with two exchanged material expectations rejected 28 hits. With the startup switch absent, four traced entries produced zero diagnostic rows and the positive oracle failed on its first readback. [Hardware receipts and per-hit results](linux-rtx3060ti.json)

## Rendering controls

The existing H0 fixture passed 54/54 checks and reproduced all twelve previously retained Linux PNGs byte for byte. F2 passed all 91 valid-geometry checks. The emission and coverage fixture passed 33/33 checks with bit 8 clear and 33/33 with it set. All thirteen image pairs matched byte for byte. The H1 arm reported a material row for every traced entry in each of those captures. The projected foliage card shadow measured 0.5072 of the opaque reference, with the solid trunk at 1.0. All nine final runs logged Khronos device-layer insertion with synchronization validation requested and no reported Vulkan validation errors. [Per-run hashes and verdicts](linux-rtx3060ti.json)

## Scope

The scene builder admits a caster's material rows only after accepting all its traced surfaces. The render thread publishes the diagnostic pair after the TLAS build and row upload succeed. An allocation or upload failure leaves the current lookup unavailable. A synchronous readback consumes both borrowed handles within one render-thread callback. Production use still needs a tested lifetime policy for overlapping frames and GPU failures, including retirement of any BLAS needed by the previous generation.

The renderer lifetime key survives ordinal compaction. A MultiMesh item is identified by its current slot within that owner. Compaction inside the item buffer needs separate history invalidation. The parameter revision follows Forward+ material updates. Replacing pixel data inside the same texture or replacing triangle data inside the same mesh also needs a content generation before history can be reused. This test resolves a StandardMaterial3D texture reference. Sampling its texels, normals and radiance belongs to the next rendering phases.

The patch stays outside the shipping engine lane. The GPU measurements cover this Linux editor and Vulkan driver. [Build and repeat the fixture](../../../../research/performance/raytracing/realism/README.md#per-hit-material-and-instance-identity-h1) · [Plan and remaining gates](../../../plans/optional-ray-tracing.md#64-later-tiers)
