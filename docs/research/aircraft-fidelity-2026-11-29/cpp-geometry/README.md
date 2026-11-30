# Twenty C++ geometry investigations

**AS-VF-00-R1 · 29 November 2026 · both batches complete; production and target-device qualification open.**

The recommended next step is to improve prepared aircraft representations and a few concrete CPU/update paths while reusing Godot's existing native geometry work. Twenty source investigations found that this engine already supplies attribute-aware LOD, cache/fetch ordering, UV2 generation and native spatial-query infrastructure. Additional C++ should address a measured gap: authored constraints, repeated preparation, unsafe or expensive updates, or missing resource-sharing contracts.

This follow-up extends the [aircraft-fidelity report](../README.md) and [implementation plan](../../../plans/aircraft-visual-fidelity.md). Every investigation contains a primary implementation, project fit, limiting conditions, a proposed discriminating experiment and an adoption decision. Repository revisions and license observations are recorded at the relevant entry; inspecting a project does not adopt it as a dependency.

The later [AS-VF-00-R2 creative follow-up](../creative-geometry/README.md) adds twelve distinct studies and a synthetic mathematical C++ probe. It combines these native foundations with parametric geometry, filtered appearance, finite-shutter propellers, constrained allocation and carefully bounded alternative representations. The two sequential batches below remain the original twenty-study record.

## Two sequential batches

Batch 1, **R01–R10**, closed at **2026-11-30 00:59 UTC**. Only then were R11–R20 assigned, based on the remaining quality, preparation, query and integration gaps. Batch 2 closed at **01:07 UTC**. Both timestamps fall on 29 November in America/Bogota. The [workflow receipt](../../../../research/aircraft-fidelity-2026-11-29/cpp-geometry/batches.json) records the sequence; later review and probe reproduction do not change that source-research order.

Three specialist helpers covered topology, buffers/assets, and rendering/runtime in the first pass. In the second pass, the asset and rendering specialists investigated the remaining areas while the topology specialist implemented the bounded CPU probe. The lead researched the native boundary, independent error and preparation/cache design, integrated all entries and recompiled the probe. A separate reviewer checked consequential claims and independently reproduced source/probe invariants. Model/effort requests are orchestration settings, not evidence of research quality.

### Batch 1 — Geometry representation and native execution

| Study | Technique | Inspected implementation | Recommendation |
| --- | --- | --- | --- |
| [R01](batch-1.md#r01--robust-polygon-triangulation-and-holes) | Polygon triangulation and holes | Earcut; libtess2 | Conditional: current native triangulation already exists |
| [R02](batch-1.md#r02--topology-aware-edge-collapse-and-quadric-error) | Topology-constrained edge collapse | OpenMesh; CGAL | Secondary offline quality comparison |
| [R03](batch-1.md#r03--attribute-aware-simplification-authored-locks-and-component-survival) | Attribute-aware LOD and authored locks | meshoptimizer; Godot ImporterMesh | Prioritize missing semantic/UV/component constraints |
| [R04](batch-1.md#r04--index-ordering-vertex-cache-vertex-fetch-and-overdraw) | Cache/fetch ordering and overdraw | meshoptimizer; Godot importer | Reuse existing ordering; test overdraw only where relevant |
| [R05](batch-1.md#r05--quantization-packed-attributes-and-16-bit-indices) | Quantization and packed indices | gltfpack; Godot RD storage | Conditional; current compression saving was small |
| [R06](batch-1.md#r06--meshoptdraco-compression-decoding-and-package-cost) | Geometry codecs and decode cost | meshoptimizer; Draco; GDDraco | Conditional storage/loading prototype |
| [R07](batch-1.md#r07--rigid-part-consolidation-and-instancing) | Consolidation and instancing | ImporterMesh; RenderingServer/MultiMesh | Prioritize strict semantic/material grouping |
| [R08](batch-1.md#r08--meshlets-conservative-culling-and-mesh-shaders) | Meshlets and mesh shaders | NVIDIA CAD sample; meshoptimizer; Metal/Vulkan | Defer production renderer work |
| [R09](batch-1.md#r09--continuous-cluster-hierarchy-and-geometry-residency) | Cluster hierarchy and streaming | NVIDIA vk_lod_clusters; meshoptimizer | Defer virtualized geometry; compare smaller assets first |
| [R10](batch-1.md#r10--the-native-integration-boundary-and-existing-build-contract) | Native integration boundary | godot-cpp; OpenRC native toolchain | Small separate visual/preparation API where justified |

### Batch 2 — Quality, updates, preparation and validation

| Study | Technique | Inspected implementation | Recommendation |
| --- | --- | --- | --- |
| [R11](batch-2.md#r11--adaptive-subdivision-with-opensubdiv) | Adaptive subdivision | Pixar OpenSubdiv | Offline only with a valid author control cage |
| [R12](batch-2.md#r12--uv-and-tangent-safe-reparameterization) | UV atlas and tangent consistency | xatlas; MikkTSpace; Godot | Prioritize UV0 preservation and bake/runtime parity |
| [R13](batch-2.md#r13--geometry-to-texture-baking-and-material-consolidation) | Bake fine geometry into textures | Blender C++; lightmap-baking | Prioritize suitable fixed-surface detail |
| [R14](batch-2.md#r14--spatial-queries-with-tinybvh-and-embree) | Spatial queries and BVH reuse | TinyBVH; Embree; Godot TriangleMesh | Benchmark against the already-cached native BVH |
| [R15](batch-2.md#r15--cpu-pose-evaluation-for-rigid-parts) | Contiguous and SIMD pose evaluation | ozz-animation; native bulk transforms | Conditional on computation versus publication cost |
| [R16](batch-2.md#r16--dynamic-cable-and-spring-buffers) | Fixed-topology mesh updates | ArrayMesh/RenderingDevice; bgfx | Prioritize Timber cable/spring region-update prototype |
| [R17](batch-2.md#r17--bounded-geometry-jobs) | Bounded jobs and cancellation | Godot WorkerThreadPool; enkiTS | Use existing pool and owner/generation rules first |
| [R18](batch-2.md#r18--indexed-indirect-draws-and-hi-z) | Indexed indirect draws and Hi-Z | Niagara; Vulkan/Metal indirect APIs | Defer engine integration; zero false-cull tolerance |
| [R19](batch-2.md#r19--independent-geometry-error-and-visual-acceptance) | Independent geometry/visual error | libigl; CGAL distance functions | Required quality gate before accepting richer/smaller tiers |
| [R20](batch-2.md#r20--native-asset-preparation-ownership-and-cache-identity) | Preparation and validated cache ownership | fastgltf; Filament gltfio | Profile full path; preserve derivation and admission |

## Actual new experiment

A standalone C++17/meshoptimizer 1.2 probe processed the actual Corsair source: **57 surfaces, 337,664 triangles, 266,598 vertices**. It retained all source vertex streams accepted by the fixture, kept surface/material partitions, and checked exact oriented corner/vertex-byte preservation during cache/fetch remapping. A separate index-sequence codec round trip was exact. The independent reviewer matched every exported record and index against the GLB; a fresh lead compile reproduced the original JSON with no compiler diagnostics.

| Requested per-surface triangle target | Geometry-only result | Normal + UV0 result |
| --- | ---: | ---: |
| 50% target; sum 168,822 triangles | 168,846 triangles | 170,272 triangles |
| 10% target; sum 33,743 triangles | 45,520 triangles | 66,390 triangles |

At 10%, **44/57** geometry-only surfaces and **52/57** attribute-weighted surfaces stopped above their targets. The test uses a relative error setting of `0.01`, locked borders, no pruning and exploratory attribute weights. This demonstrates constrained simplification behavior, not approved visual quality or an ideal triangle budget.

Cache/fetch software models improved ACMR **1.4931 → 0.8754**, ATVR **1.8912 → 1.1087**, and overfetch **1.7267 → 1.0183** against raw GLB order. **Godot already performs these passes.** These numbers do not establish an incremental shipping improvement, hardware-cache behavior or any FPS gain. Independent compact vertex counts describe separately prepared candidates, not the residency of ordinary Godot index LOD.

The [probe report and reproduction commands](../../../../research/aircraft-fidelity-2026-11-29/cpp-geometry/README.md) own exact settings, code, raw per-surface JSON, source/compiler/library hashes, aggregate calculations and limitations. No 3090/M1 run, rendered acceptance test, native GDExtension integration, new aircraft asset or target-host timing was performed in this follow-up.

## Recommended next experiments

The ordering below refines AS-VF-01…07 in the owning plan; it is not an implementation already completed by the research.

| Order | Concrete prototype | Success condition |
| --- | --- | --- |
| 1 | Establish matched current-device baseline and independent geometry/pose/appearance checks (R19) | Reliable actual selected geometry, pixels and timing; existing support, hinge, skin/paint and physical contracts remain valid |
| 2 | Prepare one Corsair lower-memory representation with semantic groups, authored locks and UV-aware error; compare the exact stock importer (R03/R07/R12/R13) | Measurable whole-resource savings and accepted silhouette, markings, materials and full travel; no lost protected components or unsafe transform merging |
| 3 | Prototype Timber cable/coil fixed-topology region writes (R16) | Equivalent instances, deformed bounds and shading; fewer rebuild/allocation/upload costs with a measured full-frame or hitch benefit |
| 4 | Audit and eliminate duplicate geometry, livery and BVH preparation; validate cache/derivation ownership (R14/R17/R20) | Lower cold/warm selection cost or memory without stale results, shared mutable paint or weaker source proofs |
| 5 | Build a coarse visual GDExtension only for remaining measured CPU work; compare scalar arrays before SIMD (R10/R15) | Gains beyond native-host variance after copies, scheduling and main-thread application, with separate visual API/build identity |
| 6 | Revisit quantization, codecs or overdraw if the measured constraint calls for them (R04/R05/R06) | Improvement in the relevant complete package, resident asset or target-GPU stage at accepted quality |

Mesh shaders, continuous geometry streaming, hardware tessellation and GPU-driven Hi-Z remain research options. They require substantially more renderer, material/pass, bounds, synchronization and platform work than ordinary authored tiers. Neither the current Corsair counts nor the standalone CPU probe establishes that this investment is necessary.

## Platform and evidence limits

**RTX 3090:** use the actual driver's feature/limit queries for Vulkan paths. C++ CPU work runs on the host processor; the GPU name does not determine parsing or simplification speed. Match selected LODs and draw passes before comparing geometry throughput. The old many-surface benchmark remains historical and auto-LOD-confounded.

**Base M1:** use native arm64 builds and the actual Metal backend/drawable. Metal mesh-shader API availability on Apple7 is distinct from M3's dedicated mesh-shading hardware and from Godot's missing mesh/task-stage exposure. The inspected ozz release does not establish NEON SIMD simply by using SoA. CPU Embree support does not establish Apple GPU support. Refer to R08/R14/R15/R18 for primary evidence.

**Both:** use the [hardware campaign](../hardware-campaign.md) for effective output/internal dimensions, GPU/CPU separation, frame tails, cold/warm loading and sustained behavior. Retain Low/Medium choices with genuinely smaller loaded resources. No universal safe triangle maximum, target FPS, new preset default or raised Creator ceiling follows from this report.

## Material review corrections

The integrated research explicitly distinguishes the stock glTF extension registry from dynamically installed extensions; records Godot's retry without pruning when an LOD iteration becomes empty; restricts initial merging to proven transforms because generic nonuniform/mirrored normal/tangent handling is insufficient; and requires trusted derivation for prepared-cache payloads. The summary tool requires the expected recorded check keys/settings, while source derivation is established separately by the input comparison and receipt. These corrections are retained in R03/R05–R07/R20 and the probe report.

## Baselines and scope

Research branch parent: `20a4a01ae025afba3391c65b07694b0ddcbc8ad7`. Production audit: `259165077f0dce8a392601b1240e541b93119d9d`. Godot: `4.8.beta2.official.cafc17a19`, full source `cafc17a192acf67903910a68aeb3c076c0907a4b`. The native physics toolchain remains unchanged. This branch update contains research, a standalone probe and retained evidence; adoption of a proposed renderer, asset contract or dependency remains separate work.
