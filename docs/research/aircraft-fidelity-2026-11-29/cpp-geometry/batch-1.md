# C++ geometry research, batch 1: R01–R10

**AS-VF-00-R1 · 29 November 2026 (America/Bogota).** First ten investigations, completed before selecting the second ten. This extends the [aircraft-fidelity investigation](../README.md), on research branch baseline `20a4a01ae025afba3391c65b07694b0ddcbc8ad7`. Production source remains `259165077f0dce8a392601b1240e541b93119d9d`; engine source is Godot `cafc17a192acf67903910a68aeb3c076c0907a4b` (4.8-beta2). Source review, proposed experiments and measured results are distinct. No target-device performance is inferred from a repository example.

## R01 — Robust polygon triangulation and holes

**Question.** Does a native triangulator solve a demonstrated gap in Creator's polygon handling?

**Inspected implementations.** [mapbox/earcut.hpp v3.2.4](https://github.com/mapbox/earcut.hpp/tree/92acda9e2ed96ff1f910cda35de444727e9da7b0), ISC, implements `earcutLinked`, `eliminateHoles` and spatial indexing in `include/mapbox/earcut.hpp`. The input has an outer ring followed by holes; output indices refer to the concatenated input vertices. Its [robustness contract](https://github.com/mapbox/earcut.hpp/blob/v3.2.4/README.md#robustness) does not guarantee correct output for arbitrary invalid geometry. [libtess2 at 8dbd6483](https://github.com/memononen/libtess2/tree/8dbd6483e920311a58c9af10a10beb278efebc36), SGI Free Software License B 2.0, exposes `tessAddContour`, `tessTesselate` and winding rules in `Include/tesselator.h`. Its default scalar is float; newly created intersection vertices have `TESS_UNDEF` source indices.

**OpenRC fit.** The [ClearView converter](../../../../app/workshop/creator/clearview/converter.gd) already projects AC3D faces onto a Newell plane, bounds intersection work and calls Godot's native `Geometry2D.triangulate_polygon`. The source format's reader supplies one reference list per face, not an admitted hole-aware contour schema. Phoenix geometry already supplies triangles. Replacing that call with another C++ library is therefore not an established improvement. A new contour format or reproducible failure is the reason to investigate it. Generated intersection vertices also require an explicit rule for UVs, normals and source identity.

**Experiment.** Compare the current path, Earcut and libtess2 on concave rings, valid holes, winding reversals, nearly coincident points, nonplanar projections and crossings. Independently check area, overlap, boundary coverage, winding, attribute mapping, rejection diagnostics, bounded CPU time and peak memory. Preserve existing admission and cancellation. Run native x86_64 and arm64 builds; an RTX 3090 does not accelerate these CPU algorithms.

**Decision: conditional.** Keep the current path until a concrete input or measured preparation bottleneck justifies replacing it. Do not turn invalid polygons into silently accepted aircraft.

## R02 — Topology-aware edge collapse and quadric error

**Question.** Can a different constrained simplifier produce better authored tiers than the current engine path?

**Inspected implementations.** OpenMesh's [`ModQuadricT`](https://github.com/autodesk-forks/OpenMesh/blob/5ed8f3c05351a1a2c780498661fe91497be076df/src/OpenMesh/Tools/Decimater/ModQuadricT.hh) evaluates combined quadrics at a surviving vertex. Its [`BaseDecimaterT`](https://github.com/autodesk-forks/OpenMesh/blob/5ed8f3c05351a1a2c780498661fe91497be076df/src/OpenMesh/Tools/Decimater/BaseDecimaterT.cc) checks collapse legality, boundaries, features and locks. This inspected GitHub mirror is older than the current release; use it as implementation evidence, not as a current dependency pin. [Official OpenMesh documentation](https://www.graphics.rwth-aachen.de/media/openmesh_static/Documentations/OpenMesh-Doc-Latest/a03434.html) documents the quadric module; normal-flip constraints are separate.

[CGAL 6.2.1 Surface Mesh Simplification](https://doc.cgal.org/latest/Surface_mesh_simplification/) supports cost/placement policies, stop predicates and filters. The [Garland–Heckbert example](https://github.com/CGAL/cgal/blob/v6.2.1/Surface_mesh_simplification/examples/Surface_mesh_simplification/edge_collapse_garland_heckbert.cpp) demonstrates `edge_collapse`. A constrained edge map prevents removal of marked edges; retaining endpoint position additionally needs an appropriate constrained placement policy. Its domain is an oriented manifold triangle mesh, not every arbitrary imported scene.

**License and fit.** [OpenMesh](https://www.graphics.rwth-aachen.de/software/openmesh/license/) uses BSD-3-Clause from release 4.0; older versions through 3.3 were LGPLv3 with an exception. The inspected [CGAL package](https://github.com/CGAL/cgal/blob/v6.2.1/Surface_mesh_simplification/include/CGAL/Surface_mesh_simplification/edge_collapse.h) is GPL-3.0-or-later or commercially licensed. A research comparison does not choose a distribution license. Topological legality does not know aircraft hinges, paint targets or damage sections. Simplify only within accepted semantic boundaries, carrying protected coordinates and mappings.

**Experiment.** At matched budgets, compare the existing Godot result with OpenMesh and a license-compatible CGAL reference. Measure independent surface deviation, flips, degeneracy, component/boundary survival, UV distortion, pivot transforms, full control travel, preparation time and peak memory. Test both CPU architectures and render the resulting assets separately.

**Decision: secondary offline prototype.** Choose a new simplifier for a demonstrated quality advantage, not because its language is C++.

## R03 — Attribute-aware simplification, authored locks and component survival

**Question.** Which additional constraints would materially improve the engine's existing LOD quality?

**Baseline discovery.** The pinned [`ImporterMesh::generate_lods`](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/resources/3d/importer_mesh.cpp) already calls attribute-aware meshoptimizer simplification. It compares UV/UV2 during vertex merging, weights normals and present RGB colors, enables border locking and initially pruning, and supplies no authored per-vertex lock array. If an iteration removes every triangle, it retries that iteration without pruning; this is not a protected-component survival guarantee. Attribute-aware simplification is already present; authored locks, UV error tuning and protected-component policy are the distinct opportunities.

**Inspected implementation.** [meshoptimizer 1.2](https://github.com/zeux/meshoptimizer/tree/9d9890c73011d75920af614485296d1e03e95448) is the version vendored by this engine; [1.3](https://github.com/zeux/meshoptimizer/tree/9e1f07b159d3cb777f1c67ed31fc11fd117986f4) was inspected as a separate upstream reference. Both are MIT. `meshopt_simplifyWithAttributes` returns indices referring to original vertices and combines geometric/attribute error. That returned metric is not an independent maximum-distance or visible-quality guarantee. Lock and Protect have different meanings: a lock prevents ordinary collapse of the vertex; Protect concerns attribute discontinuities under permissive simplification.

**Failure mode.** The [1.2 advanced-simplification guidance](https://github.com/zeux/meshoptimizer/blob/v1.2/README.md#advanced-simplification) states that pruning can remove a disconnected component even when its vertices are locked. A tiny light housing, hinge or wire must therefore be protected through component policy as well as vertex flags. Mark corresponding seam copies consistently; a locked original beside an unlocked duplicate can still break the intended boundary.

**Experiment.** Compare the exact engine baseline with UV-weighted, authored-lock and selective permissive/protect variants. Disable pruning for protected components or reject any failed survival check. Preserve material partitions and node/hinge mappings. Measure achieved counts, independent shape error, texture error, component survival, folded/control views, loading and CPU memory; qualify both host architectures and target renderers.

**Decision: high-priority bounded prototype.** Investigate the missing author controls through offline processing or a deliberate native import API, preserving the existing generator as the comparison.

## R04 — Index ordering, vertex cache, vertex fetch and overdraw

**Question.** Is there remaining geometry throughput to gain from buffer ordering?

**Baseline discovery.** The pinned [scene importer](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/editor/import/3d/resource_importer_scene.cpp) calls `ImporterMesh::optimize_indices` after LOD/shadow processing. Its [implementation](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/resources/3d/importer_mesh.cpp) already applies vertex-cache optimization to the base and each LOD, joins indices coarse-to-fine, and fetch-remaps all streams and blend shapes. A standalone cache/fetch result against the raw GLB cannot establish an incremental improvement over imported aircraft.

The engine's [`SurfaceTool::index`](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/resources/surface_tool.cpp) returns immediately for an already indexed surface. Its equality otherwise considers normals, tangents, UVs, colors, bones, weights, custom data and smoothing. Any additional render-vertex deduplication must include all relevant streams and morph data. Position-only welding is valid for some separate shadow representations, not generally for painted visual geometry.

**Remaining candidate.** MIT [meshoptimizer's overdraw pass](https://github.com/zeux/meshoptimizer/blob/v1.2/README.md#overdraw-optimization) can reorder eligible opaque triangles after cache optimization and before final fetch remapping. Its threshold is an algorithmic tradeoff, not a GPU-time promise. Transparent geometry and corner-order-sensitive consumers need separate treatment; the upstream notes that tiled deferred Apple GPUs may not benefit.

**Experiment.** First establish exact oriented triangle-corner/attribute equivalence for lossless passes. Use ACMR/ATVR/overfetch analyzers as simulations, not GPU counters. Then compare the existing imported path with the added opaque overdraw pass at matched selected LODs, cameras, passes, settings and poses. Measure actual CPU submission, GPU duration and frame tails independently on 3090 and M1.

**Decision: reuse existing cache/fetch work; low-priority overdraw experiment.** Do not claim an optimization already supplied by the native importer.

## R05 — Quantization, packed attributes and 16-bit indices

**Question.** Which smaller representations save bytes without violating accepted geometry or appearance?

**Inspected implementations.** The pinned [glTF importer](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/modules/gltf/gltf_document.cpp) manages the compressed-attributes flag; the checked-in Corsair explicitly disables it. Several attribute/skin/morph/tangent conditions also disable compression. [RD mesh storage](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/storage_rd/mesh_storage.cpp) selects 16-bit indices per surface for 1–65,536 vertices, otherwise 32-bit. Splitting surfaces merely to reach 16 bits can increase draws and duplicate vertices. Normals/tangents already use packed representations in relevant uncompressed-attribute paths.

The earlier headless control saved only 0.334% of Corsair main packed bytes by permitting compression. Keep that measured negative result. A hypothetical nearest-rounded 14-bit grid across 2 m has about 0.061 mm half-step error per axis; Godot's inspected 16-bit position packing casts/truncates instead, so an idealized full-step bound across 2 m is about 0.031 mm, plus floating-point effects. Neither is measured Corsair error. Its [visual verifier](../../../../app/aircraft/verify_f4u.gd) checks certain authored support planes within 2 µm and wheel travel within 1 mm; do not invent a looser blanket tolerance.

MIT [`gltfpack` 1.2](https://github.com/zeux/meshoptimizer/tree/v1.2/gltf) offers quantization and scene optimization, but normally requires [KHR_mesh_quantization](https://github.com/KhronosGroup/glTF/tree/main/extensions/2.0/Khronos/KHR_mesh_quantization). Its node/material changes need explicit retention/remapping. The inspected stock Godot required-extension registry does not advertise that extension, so default gltfpack output is not established as a drop-in input. Per-mesh quantization grids can also introduce boundary gaps.

**Experiment.** On derived copies, measure decoded positional error, shared-boundary agreement, UV error in texels, normal/tangent error, actual packed resources and complete contract checks before target-GPU timings. Keep the physical data unchanged.

**Decision: retain current default; conditional quantization prototype.** A smaller file or analytical grid spacing is not acceptance.

## R06 — Meshopt/Draco compression, decoding and package cost

**Question.** Can geometry compression improve delivery or loading in OpenRC's actual package path?

**Inspected implementations.** [EXT_meshopt_compression](https://github.com/KhronosGroup/glTF/tree/main/extensions/2.0/Vendor/EXT_meshopt_compression) operates on buffer views. MIT meshoptimizer has exact codecs and separately lossy quantization/filter choices; triangle index coding may cyclically rotate corners. [Draco](https://github.com/google/draco), Apache-2.0, and [KHR_draco_mesh_compression](https://github.com/KhronosGroup/glTF/tree/main/extensions/2.0/Khronos/KHR_draco_mesh_compression) operate on mesh primitives and may change vertex order/count. Neither codec inherently shrinks the decoded GPU arrays.

The inspected stock [Godot extension registry and required-extension checks](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/modules/gltf/gltf_document.cpp) do not list these three extensions: meshopt compression, Draco compression or mesh quantization. Vendored codec source is not proof of loader integration. Unsupported required extensions are refused. Registered `GLTFDocumentExtension` implementations can add support; this conclusion concerns the inspected built-in setup, not every possible plugin configuration. A format fallback can preserve compatibility while also retaining much of the uncompressed data.

[GDDraco at b335ef33](https://github.com/itslebi/GDDraco/tree/b335ef3373858bceaa0955039d320ae118c89df4) is an MIT GDExtension using Draco 1.5.7. Its author reports Godot 4.5 testing and Windows/Linux releases; M1 and this beta engine require their own build and qualification. This is a possible implementation reference, not an accepted dependency.

**OpenRC fit.** The export plugin remaps GLBs to imported scenes and also packages raw authoring/proof bytes for relevant assets. Registry checks bind proof hashes separately. Therefore measure the complete export including imported resources, source proofs and sidecars. Replacing frozen bytes with compressed files is not an identity-preserving optimization.

**Experiment.** Compare original, meshopt and Draco fixtures at matched fidelity: source bytes, complete exported bytes, cold decode/import time, peak CPU memory, load latency and actual buffers. Determine whether decoding happens only in the editor or in the shipped path. Recheck hinges, mappings, attributes and proof identity on each platform.

**Decision: conditional storage/loading work.** Adopt only where complete-path evidence beats the current imported representation and migration cost is justified.

## R07 — Rigid-part consolidation and instancing

**Question.** Can fewer compatible surfaces or repeated instances reduce submission work without breaking aircraft semantics?

**Existing native paths.** Pinned [`ImporterMesh.merge_importer_meshes`](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/ImporterMesh.xml) transforms and merges resources. Its optional surface deduplication uses matching names/formats and the first matching material; it does not prove material equivalence. It discards existing LODs/blend shapes in this build and excludes weighted surfaces from deduplication. Group more strictly before using it, and generate appropriate LODs after consolidation. The inspected implementation transforms normals with the ordinary basis and keeps tangent W; it does not supply a general inverse-transpose/mirrored-tangent correction. Restrict the initial prototype to proven rigid or positive uniform-scale transforms. Nonuniform or negative scales need explicit normal, winding and tangent-frame correction plus rendered shading validation before using this path.

[`RenderingServer`](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_server.h) also exposes MultiMesh allocation, mesh selection, instance transform/custom data and bulk buffers. The [MultiMesh guide](https://docs.godotengine.org/en/4.7/tutorials/performance/using_multimesh.html) is a practical C++ integration reference. One MultiMesh does not mean one total draw: surfaces and color/depth/shadow passes still contribute. It shares geometry and a culling domain; arbitrary independent materials are not free. Do not equate explicit MultiMesh with the renderer's separate automatic-instancing policy.

**OpenRC fit.** Merge only matching rigid owner, material/shader/transparency, visibility/layers, damage section, paint/skin targets, attributes, shadow state and LOD policy. Keep required nodes and consumer-compatible resource types or version every mapping. A transform placeholder cannot replace a mesh expected by paint/scuff logic. Controls inside a folded wing must still compose correctly; independent crash releases must remain independent. Instance repeated identical geometry only when it really exists, with conservative bounds.

**Experiment.** Match actual selected indices, not only source triangles. Compare stock, safe static consolidation and legitimate instancing with full pose, paint, gear, blur and crash cases. Count draws per pass; measure submission, GPU work, memory and startup in Forward+/3090 and Mobile/Metal/M1 separately.

**Decision: high-priority prototype.** Use existing Godot native facilities with strict semantic buckets; preserve the simpler path when already-small groups do not benefit.

## R08 — Meshlets, conservative culling and mesh shaders

**Question.** Do clusters and programmable geometry execution offer enough benefit to justify deeper renderer work?

**Inspected implementation.** NVIDIA's [CAD meshlet sample at 4f6f7f19](https://github.com/nvpro-samples/gl_vk_meshlet_cadscene/tree/4f6f7f19f34482a5c4c0424116bdfe3f5baa9db8), Apache-2.0, uses `CadScene::buildMeshletTopology`, `PackBasicBuilder::buildMeshlets`, early-culling bounds, and `vkCmdDrawMeshTasksEXT/NV`. MIT [meshoptimizer 1.3](https://github.com/zeux/meshoptimizer/tree/9e1f07b159d3cb777f1c67ed31fc11fd117986f4) provides `meshopt_buildMeshlets` and `meshopt_computeMeshletBounds`. Example cluster sizes are starting points, not universal optima.

Build clusters per independently moving material/rigid group. Pose their bounds with hinges, fold and gear. Double-sided geometry, mirrored transforms, deforming parts and normal-cone assumptions need conservative treatment; false culling is a correctness failure. Small parts can lose to cluster/dispatch overhead. Clusters alone do not automatically reduce draw calls.

**Platform distinction.** Query the actual 3090 driver for [Vulkan mesh/task features and limits](https://docs.vulkan.org/refpages/latest/refpages/source/VkPhysicalDeviceMeshShaderFeaturesEXT.html); task support is separate. Base M1 is [Apple7](https://developer.apple.com/documentation/metal/mtlgpufamily/apple7): Apple exposes native Metal object/mesh-shader APIs for Apple7/Mac2 with a suitable OS. [Dedicated hardware acceleration arrived with Apple9/M3](https://developer.apple.com/videos/play/tech-talks/111375/). Thus “M1 has no mesh-shader API” and “M1 has M3's dedicated hardware” are both wrong. None of this proves Godot exposes the feature.

The pinned [`rendering_device_commons.h`](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_device_commons.h) lacks mesh/task stages. Integrating this execution with Godot materials, shadows, motion vectors and its render graph requires backend/engine work or a substantial separate renderer.

**Experiment and decision.** Compare ordinary indexed draws, meshlets without culling and conservative culling at identical visible geometry and materials, with no-false-rejection image checks. Measure actual GPU/CPU stages on both targets. **Defer production integration; permit an isolated prototype with an indexed fallback.**

## R09 — Continuous cluster hierarchy and geometry residency

**Question.** Would hierarchical error selection and streaming improve on per-part LOD for the aircraft workload?

**Inspected implementation.** NVIDIA's [vk_lod_clusters at 04e5b44f](https://github.com/nvpro-samples/vk_lod_clusters/tree/04e5b44f0d2f6376a2edf60702165e38c44f972c), Apache-2.0, contains `Scene::buildGeometryLod`/`clodBuild`. Its [hierarchy design](https://github.com/nvpro-samples/vk_lod_clusters/blob/04e5b44f0d2f6376a2edf60702165e38c44f972c/docs/lod_generation.md) locks group borders for simplification and regroups across earlier borders to form a DAG. Bounds and shared error guide projected-error selection. The modified builder originates from MIT [meshoptimizer clusterlod at 8c6bb4f3](https://github.com/zeux/meshoptimizer/blob/8c6bb4f32ca8cfad31886745321a0ebabc3f0453/demo/clusterlod.h); retain both applicable notices. Bundled assets/optional third-party features need separate license checks.

Its [streaming design](https://github.com/nvpro-samples/vk_lod_clusters/blob/04e5b44f0d2f6376a2edf60702165e38c44f972c/docs/streaming.md) keeps a coarsest fallback, requests missing groups, budgets transfers, publishes residency after upload and retires data after dependent work. This distinguishes it from index LOD that keeps the original vertices resident. Quadric error is still approximate. Its optional NVIDIA cluster ray-tracing extension is not a requirement of the hierarchy concept, and must not be assumed available on 3090 or M1.

**OpenRC fit.** Keep separate hierarchies at independently moving/detachable/paint-semantic boundaries. Locked cluster borders do not prove agreement between independently quantized parts; verify shared encoding, adjacent levels and intended mechanical gaps. GPU traversal, page tables, streaming synchronization and renderer integration are a much larger project than generating ordinary indexed LODs offline.

**Experiment.** Compare stock automatic LOD, authored smaller per-part resources and an offline hierarchy at identical pose/camera/output tapes. Measure silhouette and texture error, cracks, popping, selected geometry, resident bytes, build/cache cost and upload tails. Include neighboring LOD and folded-control combinations. The existing Corsair's small stored minimum is not evidence that virtualized geometry is needed.

**Decision: defer a virtualized renderer.** Explore the offline hierarchy only if authored representations fail the measured memory/quality requirement.

## R10 — The native integration boundary and existing build contract

**Question.** Where should C++ geometry work live so it produces a real benefit without destabilizing the simulator?

**Inspected implementation.** OpenRC already uses a godot-cpp GDExtension in [native-kernel/src/nk_kernel.cpp](../../../../research/native-kernel/src/nk_kernel.cpp). Its [toolchain lock](../../../../research/native-kernel/toolchain-lock.json) pins MIT [godot-cpp 10.0.0-stable, 507ed9d8](https://github.com/godotengine/godot-cpp/tree/507ed9d840c01a3c5b2a39af8bb4000bfac30bf5) and targets the 4.7 API on the pinned 4.8-beta2 engine. Its generated class profile enables OS and RefCounted. That is not an existing typed geometry/render binding profile. A visual extension needs its own explicit class/API/build identity; do not silently widen or repurpose the qualified physics artifact.

The [official C++ guidance](https://docs.godotengine.org/en/latest/tutorials/scripting/cpp/about_godot_cpp.html) distinguishes GDExtension from engine modules: an extension avoids rebuilding the engine, but does not expose every internal renderer capability. Earlier targeted APIs generally work on later minors, not the reverse; precision and exact custom-engine API remain relevant. The inspected current godot-cpp head was `c83a65144f01ad65b4fbbca76f1a4108d2fca1f2`; it is background, not a proposed upgrade to the repository pin.

**Proposed boundary.** Accept immutable, validated packed source data and explicit semantic ranges; return detached buffers, remaps, bounds, costs and refusal diagnostics. Keep ownership and cancellation visible. Publish engine resources and active-tree changes at their accepted main/render-thread boundary. [Godot threading guidance](https://docs.godotengine.org/en/4.7/tutorials/performance/thread_safe_apis.html) and [OpenRC's runtime contract](../../../STACK.md#godot-runtime-boundaries) prohibit treating a worker thread or mutex as universal permission for resource mutation. Expensive simplification belongs in authoring/preparation and its cache, not the flight loop.

**Experiment.** Compare the existing pipeline, a pure offline native preparation tool, and a coarse GDExtension boundary using the same algorithm and bytes. Count copies, allocations, peak memory, preparation/cancellation latency and final publication stalls; measure complete startup/selection, not just a C++ function. Build native Windows x86_64, Linux x86_64 and macOS arm64 packages independently, preserving physics/replay identity. No extension or hardware result is claimed by this source review.

**Decision: prioritize a small native preparation boundary where a gap is measured.** Existing native engine calls do not become faster merely because C++ invokes them.

## Batch-1 checkpoint and questions for batch 2

All ten investigations above were completed before assigning R11–R20. The strongest findings are existing cache/fetch/attribute-aware optimization, semantic constraints missing from generic algorithms, a strict quantization contract, incomplete compressed-glTF loader routes, and the difference between hardware APIs and Godot exposure. These findings move the second batch toward shape quality, geometry queries, material/baking preparation, many-part updates, upload lifetime, jobs/cancellation and independent error measurement. They do not justify replacing the renderer or raising Creator admission limits.

Native CPU probes derived from R03/R04 are reported separately when complete. Raw-input analyzer improvements will not be presented as an improvement over Godot's already optimized import or as target-GPU performance.
