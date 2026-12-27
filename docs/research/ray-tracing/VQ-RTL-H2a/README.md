# VQ-RTL-H1 publication and H2a geometric normals

## Which TLAS and material did the GPU read?

The research renderer builds into a writable TLAS and material buffer. A successful upload appends a 64-bit generation after the final row. A successful publication exchanges slots. A failed update keeps the last complete diagnostic pair eligible while its scene and geometry are live. The ordinary shading path continues to use its own current visibility and lighting state.

The fixture moved one object, changed its material and kept a second object stationary. Each dispatched query inspected the packed colour from the TLAS, the full material RID from the addressed row and the generation from the same buffer on the GPU. During an injected upload failure, the candidate rows had already been queued when the fixture withheld the generation write. During an injected build failure, the renderer skipped the candidate build. In each arm three successive attempts still returned the old hit at its original position. Recovery moved the hit to the new position and exposed the new material and generation.

Six more updates changed the object's position and colour on every frame. Distinct output buffers and asynchronous downloads let the GPU report which payload each dispatch consumed. Removing the mesh withdrew the old pair even while build failure remained selected. Re-selecting the current scenario retained the pair. Switching to another scenario withdrew it immediately. These observations apply to one diagnostic dispatch per sampled update. Final presentation, actual device loss and multiple publications in a single render graph require separate evidence.

## What surface did the ray hit?

The H2a compute pass copies the position and index streams already used by the renderer's BLAS into temporary GPU storage and emits two edges per triangle. The stored edges are in BLAS coordinates. The hit shader transforms them into world space and takes their signed cross product. The CPU oracle uses the equation of the authored plane, its inverse-transpose transform and the determinant sign. The fixture gives the tilted triangle flat vertex normals to distinguish geometric and shading normals.

The independent fixture also sends secondary rays toward and away from the hit. A nearby parallel blocker is translated by 4 mm in world Z. The expected distance along the face normal includes the projection of that translation and subtracts the applied offset. The controls include nonuniform scale, mirror winding, a narrow strut and a target around 512 m from the origin. The offset is a candidate tested at these coordinates. Large triangles, other transforms, moving flight and production hit shading still need qualification.

[Fixture sources and reproduction](../../../../research/performance/raytracing/realism/README.md#transactional-publication-and-geometric-normals-h1-h2a) · [Plan and next gate](../../../plans/optional-ray-tracing.md#64-later-tiers)

## Uranio results on 13 December 2026

The fixtures ran on a GeForce RTX 3060 Ti with Linux driver 620.70.10, Forward+ Vulkan and a 1920×1080 output. The patched engine used the lane through 0018. The official editor supplied an independent control for the analytic scene. The [GPU readbacks and build identities](linux-rtx3060ti.json) record the executable, fixture and result hashes for each run.

| Test | Measured result |
| --- | --- |
| H1 publication | Two runs of 21 samples passed, with two downloads pending at once. An intentionally wrong generation rejected all 18 samples with a live pair. |
| H2a engine geometry | Across five captures, all 20 hits and five misses matched. The largest Euclidean error between measured and expected unit normals was 1.84 × 10⁻⁷. Editing a vertex on the same mesh replaced its edge buffer. A second edit rebuilt the BLAS with edges disabled. Re-enabling them in a later frame recovered the new slope. The mixed scene selected distinct streams for a 32-bit indexed mesh and a compressed 16-bit indexed mesh. Reversing winding rejected all 20 normals. |
| H2a analytic scene | All 35 checks passed on each editor, including outward rays clearing the surface and reaching the nearby blocker. Reversing winding failed ten checks on each editor. |
| Existing controls | H1 passed 720 identity rays, F2 passed 91 checks and N3 passed 33. All 13 N3 image hashes matched the earlier H1 control. |

An initial build returned correct normals after a vertex edit but produced two Vulkan validation errors. The render graph now orders a transfer copy after prior storage-buffer readers, including the BLAS build. Khronos validation with synchronization checks reported zero errors in all twelve final runs.

## Device and integration limits

The Uranio device inventory lists `VK_KHR_ray_tracing_position_fetch`. The pinned Godot Vulkan driver does not request that feature, and the pinned RenderingDevice acceleration-structure flags do not expose the required data-access build option. These runs qualify the portable stream only. Before adding an optional fetch variant, enable and verify both the device feature and the BLAS flag, then compare it against the same rays. [Uranio capability inventory](../2026-12-11-plan-inputs.md)

The diagnostic consumer binds a fixed pair of edge buffers for the controlled scene. A general scene still needs a bounded shader lookup, a memory and timing ledger including resources awaiting GPU retirement, and validation at pilot distance. Texture pixel edits and reassigned MultiMesh slots still require history invalidation before temporal accumulation.
