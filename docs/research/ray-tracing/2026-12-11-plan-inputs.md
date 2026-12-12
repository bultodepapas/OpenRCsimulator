# Optional ray tracing: inputs for the VQ-RT plan — 11 December 2026

[Optional ray-tracing plan](../../plans/optional-ray-tracing.md) · [Research index](../README.md#visual-quality-and-landscape)

This record holds the evidence behind the plan: two local probes, the findings carried over from the external audit branches, and a web review of engine, SDK, hardware and technique sources. It records inputs only. No ray-tracing code was written, no image was traced and no frame time was measured.

| Identity | Value |
| --- | --- |
| Date | 2026-12-11, America/Bogota |
| Application source | `main` near `95234a14f`, working tree with unrelated uncommitted site and tool edits |
| Engine pin | Godot `4.8.beta2.official.cafc17a19` ([downloader](../../../app/get-godot.sh)) |
| Method | Lead review of both audit branches; two local probes; five research helpers (four web, one source map). Helper claims marked *unverified* were not checked against a primary source. |

## 1. Local probes

### 1.1 Pinned engine API (executed)

A headless `ClassDB` query on the pinned Linux editor listed the ray-tracing surface that scripts can reach.

| Group | Present at the pin |
| --- | --- |
| Acceleration structures | `blas_create(geometries, flags)`, `blas_build(blas)`, `tlas_create(max_instance_count, flags)`, `tlas_build(tlas, instances)`; classes `RDAccelerationStructureGeometry`, `RDAccelerationStructureInstance` |
| Pipelines and tables | `raytracing_pipeline_create`, `raytracing_pipeline_is_valid`, `hit_sbt_create`, `hit_sbt_set_pipeline`, `hit_sbt_range_alloc`, `hit_sbt_range_free`, `hit_sbt_range_update`, `raytracing_list_*` |
| Feature flags | `SUPPORTS_RAY_QUERY = 11`, `SUPPORTS_RAYTRACING_PIPELINE = 12`, `SUPPORTS_BUFFER_DEVICE_ADDRESS = 6` |
| Build flags | `ACCELERATION_STRUCTURE_ALLOW_UPDATE_BIT`, `ALLOW_COMPACTION_BIT`, `PREFER_FAST_TRACE_BIT`, `PREFER_FAST_BUILD_BIT`, `LOW_MEMORY_BIT`; geometry `OPAQUE_BIT`; instance cull-disable, flip-facing, force-opaque and force-no-opaque bits |
| Buffers and uniforms | `BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT`, `BUFFER_CREATION_AS_STORAGE_BIT`, `UNIFORM_TYPE_ACCELERATION_STRUCTURE` |
| Absent | Any BLAS update, refit or compaction method; any acceleration-structure device-address getter |
| Related | `CompositorEffect` with callback stages `PRE_OPAQUE`, `POST_OPAQUE`, `POST_SKY`, `PRE_TRANSPARENT`, `POST_TRANSPARENT`; `Light3D.set_shadow_caster_mask` |

This establishes script-visible names only. It does not show that a call succeeds on a GPU.

### 1.2 Uranio test host (executed)

`vulkaninfo` inside CT 603 on the Uranio node, read-only, with the container left running as found:

| Item | Result |
| --- | --- |
| GPU, driver, API | NVIDIA GeForce RTX 3060 Ti (8 GiB), driver 620.70.10, Vulkan 1.4.357 |
| Core extensions | `VK_KHR_acceleration_structure` r13, `VK_KHR_ray_query` r1, `VK_KHR_ray_tracing_pipeline` r1, `VK_KHR_deferred_host_operations` r4, `VK_KHR_buffer_device_address`, `VK_KHR_pipeline_library` |
| Optional extensions | `VK_KHR_ray_tracing_maintenance1`, `VK_KHR_ray_tracing_position_fetch`, `VK_EXT_opacity_micromap` r2 |
| Vendor extensions | `VK_NV_ray_tracing`, `VK_NV_ray_tracing_invocation_reorder`, `VK_NV_cluster_acceleration_structure`, `VK_NV_partitioned_acceleration_structure` |
| Load at the time | GPU 45 °C, 382 MiB in use by the shared Frigate workload |

The unprivileged container therefore exposes the complete Vulkan ray-tracing extension set. Whether opacity micromaps are hardware-accelerated on this GPU generation is unresolved (section 3.3). No ray was traced.

## 2. Findings carried over from the audit branches

Sources, all documentation-only:

- `ray-tracing@47468d9cc`: [plan](https://github.com/bultodepapas/OpenRCsimulator/blob/47468d9cca1ea22b49569f99aea8a2fb66e00bd6/docs/plans/optional-ray-tracing.md), [twenty investigations](https://github.com/bultodepapas/OpenRCsimulator/blob/47468d9cca1ea22b49569f99aea8a2fb66e00bd6/docs/research/ray-tracing/2026-11-19-twenty-investigations.md) (I01–I20), [adversarial audit](https://github.com/bultodepapas/OpenRCsimulator/blob/47468d9cca1ea22b49569f99aea8a2fb66e00bd6/docs/research/ray-tracing/2026-11-19-adversarial-plan-audit.md) (A01–A16).
- `audit/nvidia-dlss-reflex-2026-12-06@78a55683e`: [reconciliation](https://github.com/bultodepapas/OpenRCsimulator/blob/78a55683e/docs/research/nvidia-audit-2026-12-06/ray-tracing/README.md), [current-code review](https://github.com/bultodepapas/OpenRCsimulator/blob/78a55683e/docs/research/nvidia-audit-2026-12-06/ray-tracing/current-code-review.md), [official contracts](https://github.com/bultodepapas/OpenRCsimulator/blob/78a55683e/docs/research/nvidia-audit-2026-12-06/ray-tracing/official-contracts.md), [reconciled plan](https://github.com/bultodepapas/OpenRCsimulator/blob/78a55683e/docs/plans/optional-ray-tracing.md).

### 2.1 Adopted

| ID | Finding | Use in the plan |
| --- | --- | --- |
| AUD-01 | Rasterization stays the primary renderer; ray tracing replaces individual lighting terms. | Design rule 1 |
| AUD-02 | Use Vulkan ray queries for visibility. Queries need no ray-tracing pipeline in Vulkan; the pinned Godot `tlas_build` nevertheless requires a nonzero hit-SBT range. | F2, E1 |
| AUD-03 | No BLAS refit or compaction route exists at the pin. Budget full builds; flags alone prove nothing. | Scene contract |
| AUD-04 | RD BLAS span checks use 32-bit arithmetic that can wrap (A01, with a CPU witness). | F2 negative tests, E1 |
| AUD-05 | A sun-caster list is not the camera-frustum list; offscreen casters shadow visible receivers. | Scene contract |
| AUD-06 | Trace the displayed transforms after interpolation, articulation and the flight shell's late update, not a fresh conversion of physical state. | Frame order |
| AUD-07 | The Extra 300 electric flight shell submits server-only instances and a shadow-only silhouette that a node walk cannot see. | Registry producers |
| AUD-08 | Auto and Native shadow techniques own different field casters and projectors; grass, treeline and field-tree detail are noncasters but still receivers. | Ownership census |
| AUD-09 | The sun is not always directional light zero: lightning adds another directional light. | Sun identity |
| AUD-10 | Native reconstruction can carry a saved render scale below 100%, and dynamic resolution can own the same viewport. Record output, internal and traced extents separately. | Evidence rules |
| AUD-11 | Requested, effective and observed state are distinct. A saved request survives an unsupported or failed launch. | Settings |
| AUD-12 | Off by default, including Automatic and Restore defaults; no recurring RT work when Off or after retirement. | Settings, gates |
| AUD-13 | A durable active-session latch is required: confirming a first frame does not cover a later crash (A05). | Admission |
| AUD-14 | Evidence levels are not interchangeable: source-reviewed, compiled, submitted, GPU-completed, image-correct, performance-qualified, package-qualified. | Evidence rules |
| AUD-15 | A receiver's motion vector does not describe a moving caster's shadow (I05, I15). Temporal shadow filtering can lag behind a fast aircraft. | Sampling decision |
| AUD-16 | Sun disc 0.53° full angle; uniform solid-angle sampling; frame-indexed render-only random sequence that never consumes simulation or weather generators. | Soft sampling |
| AUD-17 | The FidelityFX shadow denoiser takes packed 8×4 binary visibility plus depth, motion and normals; NRD SIGMA needs occluder distance; DLSS Ray Reconstruction needs noisy HDR radiance and guides. They are not interchangeable. | Denoiser decision |
| AUD-18 | Nominal screen-space cost of the audited design at 1080p: 8 bytes per pixel (15.8 MiB) for Hard, 56 bytes per pixel (110.7 MiB) for Soft, before geometry. | Sampling decision |
| AUD-19 | Club source census: 17 trees, 116,962 source triangles, 94,798 of them on 13 wind-enabled placements; Green is one grass plane. Build an early feasibility ledger from queried build sizes, not triangle-count estimates. | F6 |
| AUD-20 | Vulkan instance masks are eight bits; apply the full-width native layer test before admission and give admitted instances one fixed mask (A15). | Scene contract |
| AUD-21 | A custom engine build needs its own native-kernel, companion and package identity; version text matching stock is not admission. | Engine lane |
| AUD-22 | Compare per-frame matched-state differences, not differences of run percentiles (A08, with a CPU witness). | Measurement |
| AUD-23 | DLSS Super Resolution preset K is not a Ray Reconstruction preset; Streamline 2.11.1's Ray Reconstruction guide excludes dynamic resolution. | NVIDIA lane |

### 2.2 Changed, with reasons

| Audited decision | Plan decision | Reason |
| --- | --- | --- |
| Sun shadows only; every other effect deferred indefinitely | A staged ladder: shadows, ambient occlusion, reflections, indirect light, reference path tracing | The owner asked for the best achievable image on capable hardware. Each later tier still needs its own trigger and gate. |
| Prepass visibility mask, guide buffers and a temporal denoiser for Soft | Three seams in order of engine cost: a ground shadow window sampled by OpenRC's own shaders, a screen composite for comparison, then a query inside the engine's lighting shader. Soft shadows by multi-sampling with no history. | Removes the moving-caster lag (AUD-15), the guide producers, 56 bytes per pixel and the MSAA restriction. A spatial-only filter remains the fallback. |
| Any unsupported influential caster selects native shadows for the whole viewport | Every caster has exactly one owner, raster or ray traced; the two results are combined | The audited rule would leave Club, the main field, without ray tracing until all foliage alpha is solved. |
| Ray-traced visibility must reproduce the native alpha and mip decision | Compare against a multi-sample ray-traced reference of the intended geometry | Shadow maps are an approximation, not the reference. |
| Engine-owned scene registry | Application-side registry with explicit producers, checked by a census test | OpenRC creates all of its content. A thin engine seam is cheaper to carry across engine upgrades. |
| No range extension beyond native shadows | The aircraft shadow is traced at any distance and replaces the projected cue where effective. The audited precondition is kept: ray tracing is effective only while native directional shadows are. | Accurate aircraft shadow at altitude and on approach is the main pilot-visible gain. |
| Support only exactly tested device rows | Capability checks plus a runtime self-test, with tested and untested hardware labelled | The feature is meant for any card that supports it; only two RT-capable hosts are available. |
| First row Windows | First row Linux on Uranio, then Windows | The available development host; Windows remains the first packaged target. |
| 80 subphases, 11-pair statistics for every step | Spike-first milestones with stop rules; the 11-pair protocol only at product qualification | Find the blocking unknowns on a GPU before specifying further. |

The audited phase contracts remain the detailed reference for the steps that map to them ([mapping](../../plans/optional-ray-tracing.md#12-mapping-to-the-audited-phases)).

## 3. Web review

### 3.1 Godot upstream

| Finding | Source |
| --- | --- |
| The RenderingDevice ray-tracing API was merged for 4.7 and is Vulkan-only. All methods and flag enums are tagged experimental so they can change if the renderer integrates ray tracing later. | [PR 99119](https://github.com/godotengine/godot/pull/99119) · [PR 118377](https://github.com/godotengine/godot/pull/118377) · [class reference](https://docs.godotengine.org/en/latest/classes/class_renderingdevice.html) |
| The class reference states ray query and ray-tracing pipelines are unsupported on macOS and iOS because of MoltenVK. The D3D12 backend is an open draft. No upstream Metal ray tracing was found. | Class reference · [PR 118654](https://github.com/godotengine/godot/pull/118654) |
| `SUPPORTS_RAY_QUERY` always returned false until a 4.8 fix, which also repaired indexed BLAS creation in release builds and raygen push constants on NVIDIA. By date it precedes beta2; ancestry was not checked. | [PR 122051](https://github.com/godotengine/godot/pull/122051) |
| Two pull requests that allowed `tlas_build` with a zero hit-SBT range were closed unmerged. The requirement stands, matching AUD-02. | [PR 123093](https://github.com/godotengine/godot/pull/123093) |
| BLAS update and compaction exist only as a proposal. Its author reports ray-traced shadows, ambient occlusion and one-bounce indirect light through a GDExtension on the 4.7 API. Their timing is from their own scene. | [Proposal 15180](https://github.com/godotengine/godot-proposals/issues/15180) |
| `.gdshader` has no acceleration-structure uniform; ray queries are reachable only from RD GLSL or an engine patch. *Inferred, not verified.* | Shader language reference |
| `CompositorEffect`: normal-roughness is available from `PRE_OPAQUE` on Forward+; motion vectors are produced in the opaque pass; `access_resolved_color` and `access_resolved_depth` trigger a resolve when MSAA is on; callbacks run on the render thread. | [Class reference](https://docs.godotengine.org/en/latest/classes/class_compositoreffect.html) |
| There is no engine-maintained scene TLAS and no built-in ray-traced effect. Maintainers consider shadows and ambient occlusion feasible; reflections and indirect light need bindless textures. Non-uniform texture indexing for ray-tracing shaders is an open issue. | [Proposal discussion 5162](https://github.com/godotengine/godot-proposals/discussions/5162) · issue 117166 *(unverified)* |
| The only upstream-adjacent sample draws one triangle and is a personal test project. Import-time vertex compression broke geometry in the author's larger test. | [Demo](https://github.com/Fahien/godot-raytracing-gdscript-demo) · [author's post](https://www.antoniocaggiano.eu/posts/integrating-vulkan-ray-tracing-in-godot/) |
| Godot 4.8 reached RC2 on 4 December 2026. Its highlights list no ray-tracing change after beta2. | [RC2 post](https://godotengine.org/article/release-candidate-godot-4-8-rc-2/) |

Open after this review: whether `rayQueryEXT` compiles and validates in an RD compute or fragment shader at the SPIR-V version the pin targets; thread rules for the RD ray-tracing calls; layout of the mesh buffers returned by `mesh_surface_get_*_buffer_rd_rid`.

### 3.2 NVIDIA fork and vendor SDKs

| Finding | Source |
| --- | --- |
| `NVIDIA-RTX/godot` is MIT. Its default branch `nvidia-pt-dlss` (tip `49a825dc`, 2026-11-02) adds a path-tracing renderer with DLSS, not a hybrid renderer. OpenRC's NVIDIA package pin `135dff38` is an earlier squash of the same work. | [Repository](https://github.com/NVIDIA-RTX/godot) |
| The path tracer denoises with DLSS Ray Reconstruction. It handles MultiMesh and alpha-scissor shadow casters. Skinned-mesh refit was closed unmerged. It needs shader invocation reorder; one AMD RADV report crashed. Custom-shader, particle and sky coverage were not established. | Fork issues 9, 11, 12, 16–19 |
| NRD 4.18 (ReBLUR, ReLAX, SIGMA) runs on Vulkan and D3D12, Windows and Linux, on any vendor. Its license is the proprietary NVIDIA RTX SDKs License: binaries may ship inside an application, the source may not be placed under an open-source license. | [NRD](https://github.com/NVIDIA-RTX/NRD) · [license](https://github.com/NVIDIA-RTX/NRD/blob/master/LICENSE.txt) |
| NRD SIGMA is quoted at 0.40 ms at 1440p on an RTX 4080 and is designed for 0.5–1 ray per pixel. | NRD README |
| DLSS Ray Reconstruction works on Vulkan through Streamline on Windows. Linux availability is unverified and one forum report says unavailable. | Streamline README · NVIDIA developer forum *(unverified)* |
| FidelityFX SDK 2.x release notes mention occlusion denoising and a denoiser API, not the classic shadow denoiser from SDK 1.1.4. Ray Regeneration is reported as RDNA 4 only. *Vulkan paths unverified.* | [FidelityFX SDK releases](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/releases) |

Not reviewed: RTXDI, RTXGI, RTX Mega Geometry, the opacity micromap SDK, Intel denoisers.

### 3.3 Hardware and drivers

| Platform | Ray query | Notes |
| --- | --- | --- |
| NVIDIA RTX 20 series and newer, Windows and Linux proprietary driver | Yes | Confirmed on Uranio (section 1.2) |
| NVIDIA GTX 10 and 16 series | No | A 2020 driver note limits ray query to RTX GPUs; one report of a crash on a GTX 1060 |
| AMD RX 6000 and newer, Windows; RADV on Linux | Yes | RADV can emulate ray tracing on older GPUs in software; exclude it |
| Intel Arc and Xe-LPG or newer, Windows; ANV from DG2 on Linux | Yes | Linux performance has lagged Windows |
| Intel UHD 630 (PRIMIS, Megatron) | No | Negative-control hosts |
| Mesa lavapipe, NVK | Software, or absent | Exclude |
| Apple Silicon | Not through Godot | Metal ray tracing exists from M1; hardware acceleration from M3. The Godot route is the separate Metal patch series. |

- Distinct-device coverage in the Vulkan hardware database, fetched 2026-12-11: ray query 47% on Windows and 48% on Linux; opacity micromap 19% and 13%. These count device reports, not players. [Windows list](https://vulkan.gpuinfo.org/listextensions.php?platform=windows)
- Mesa feature list: RADV `gfx10.3+` and ANV `gfx12.5+` for the ray-tracing extensions; lavapipe lists them in software. [features.txt](https://docs.mesa3d.org/features.txt)
- Steam survey, November 2026: RTX 5070 3.9%, RTX 3060 3.7%, RTX 4060 Laptop 3.6%, RTX 4060 3.4%; the top fourteen RT-capable discrete GPUs sum to about 32%, a floor. The VRAM table of that month looked inconsistent and is not used. [Report](https://www.thefpsreview.com/2026/12/02/november-steam-survey-the-rtx-5070-breaks-the-tie-and-this-time-simplified-chinese-cant-take-the-credit/)
- 3DMark Port Royal community scores: RTX 3060 5,234; RTX 3060 Ti 6,666; RTX 4060 5,808; RX 6600 XT 5,058; RX 6700 XT 6,822; Arc B580 about 7,100–8,300; Radeon 780M 1,235; Steam Deck 679. [ComputeBase](https://www.computerbase.de/artikel/grafikkarten/3dmark-community-benchmark.97826/seite-4)
- Opacity micromap acceleration is stated for RTX 40 and 50. Sources conflict on RTX 20 and 30, and AMD and Intel support was not confirmed.
- BeamNG ships optional Vulkan ray tracing behind extension checks with driver-version warnings (NVIDIA 550, Mesa 23.0), not a hard device list. [BeamNG documentation](https://documentation.beamng.com/support/troubleshooting/vulkan/)

No source gave the cost of one shadow ray per pixel on an RTX 3060 Ti. That number has to be measured.

### 3.4 Techniques

| Finding | Source |
| --- | --- |
| Alpha-tested geometry invokes any-hit work per layer and dominates traversal cost. Opacity micromaps cut one path-traced title's trace pass from 7.90 ms to 3.58 ms on an RTX 5080. | [NVIDIA best practices](https://developer.nvidia.com/blog/best-practices-for-using-nvidia-rtx-ray-tracing-updated/) · [Indiana Jones micromaps](https://developer.nvidia.com/blog/path-tracing-optimizations-in-indiana-jones-opacity-micromaps-and-compaction-of-dynamic-blass) |
| Hybrid shadows that ray trace the nearest model and keep shadow maps for the rest are an established design. Shadow maps can also classify pixels so that rays are skipped. | [NVIDIA GDC 2015](https://developer.download.nvidia.com/assets/events/GDC15/hybrid_ray_traced_GDC_2015.pdf) · [AMD hybrid shadows](https://gpuopen.com/learn/hybrid-shadows/) |
| Rebuild the TLAS every frame with fast-trace preference; build static BLAS once; give each rigid part its own BLAS and move instance transforms; use terminate-on-first-hit and opaque flags for shadow rays; avoid no-duplicate-any-hit. | NVIDIA best practices · [Intel Arc guide](https://www.intel.com/content/www/us/en/developer/articles/guide/real-time-ray-tracing-in-games.html) |
| Wind applied in the raster vertex shader is missing from ray-traced shadows unless the BLAS is rebuilt; shipped engines show the mismatch. | [Unreal forum report](https://forums.unrealengine.com/t/weird-shadow-with-nanite-rt-shadow-foliage-wpo-ue-5-4-3/1945306) |
| Shadows need dedicated shadow motion vectors for temporal reuse. | [Zeng et al. 2021](https://sites.cs.ucsb.edu/~lingqi/publications/paper_trmv.pdf) |
| War Thunder samples the whole solar disc and reports foliage as its hardest case; it traces at reduced resolution on lower presets. | [Gaijin, 2024-11-08](https://warthunder.com/en/news/9199-development-ray-tracing-in-war-thunder-en) |
| Microsoft Flight Simulator 2024 ships ray-traced shadows as its only confirmed ray-traced effect; cost reports are anecdotal. X-Plane 12 ships none. | Community guides *(unverified)* |
| One full-scene path tracer began as a photo-mode feature and needs at least 8 GiB of VRAM. | [NVIDIA interview, 2023-04-11](https://www.nvidia.com/en-us/geforce/news/cyberpunk-2077-ray-tracing-overdrive-mode-interview/) |

Computed for this plan: a 0.53° solar disc gives a penumbra width of about 0.93% of the caster-to-receiver distance: 2 cm at 2 m, 0.28 m at 30 m, 0.93 m at 100 m. A high aircraft's shadow is mostly penumbra.

## 4. Independent review of the plan

A Good Enemy helper reviewed the first draft of the plan against current source on 2026-12-11. It ran no GPU or engine work. Accepted findings and the resulting changes:

| Finding | Change |
| --- | --- |
| Layer and mask tests pass on any shared bit, and aircraft meshes carry layer 1 and the magnifier layer, so excluding one extra layer from the sun's caster mask removes nothing. | Ownership is stated as an invariant; F5 chooses the mechanism by rendered test, with the per-instance cast-shadow setting as default candidate. |
| A failure detected after the frame's ownership is published cannot restore shadow maps in that frame. | Bounded, measured gap of at most two frames; the projected cue is suppressed only after a confirmed good frame. |
| `native_handoff` returns the full cue when no light casts; cue suppression needs its own term and a receipt entry. | Integration points named; ray tracing requires effective native shadows; `ShadowSettings` receipt extended in F4. |
| Four binary samples cannot meet a 0.10 error bound; agreeing probes miss thin occluders; a fixed pattern can shimmer under MSAA alone. | Soft gate applies at 16 samples; lower levels are measured and offered only if clean; thin parts are separate regions. |
| Engine repairs need the lane's build tooling first. | Lane tooling is E1, repairs E2, the lighting seam E3. |
| Product qualification needs a Windows package; its relation to the NVIDIA package was undefined. | S6 depends on X1; owner decision added. |
| A colour-buffer composite darkens ambient, emission and other lights. A ground-aligned shadow window sampled by OpenRC's own shaders is cheaper and correct for the ground. | The window is the first seam (A1); the composite (A2) is a comparison that ships only against a relit reference. |
| The shader-version compile cost, the cost of a query loop on non-tracing fragments, and receivers with their own lighting were not priced. | E3 starts with a measuring spike; S4 lists unaffected shaders. |
| Per-frame meshes, non-opaque aircraft parts, the shell's silhouette and the update hook were unspecified. | Scene contract rows and F5 proof added. |
| The plan stated as fact three items this record marks unverified. | Listed as assumptions that F2 must answer. |
| The budgets exceed the shared +0.5 ms visual allowance without saying so. | Exemption stated and put to the owner. |
| Sub-0.2 ms gates cannot be resolved on a shared GPU. | Qualified only on the dedicated Windows host. |

Not adopted: importing the audited documents into main. CI checks links in changed documentation and those files carry relative links to paths that do not exist here. Their commits are linked by full hash, and keeping them reachable is an owner decision in the plan.

## 5. Limits of this record

- Nothing here qualifies a device, a frame time, an image or a package.
- Web sources were read by helpers; items marked *unverified* rest on a secondary source or a search summary.
- Rolling pages are dated by fetch day. Recheck volatile facts (engine release state, SDK versions, survey shares) before relying on them.
