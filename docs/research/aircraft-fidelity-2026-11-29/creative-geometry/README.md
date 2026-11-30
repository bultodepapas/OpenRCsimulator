# Creative aircraft geometry and appearance research

**AS-VF-00-R2 · 30 November 2026 · research and synthetic C++ experiments complete; renderer prototypes and device qualification open.**

The strongest direction is to prepare an aircraft from several kinds of detail, then spend resources where they produce a visible, useful improvement. Keep authored geometry for the silhouette, canopy and moving mechanisms; use error-controlled curves for cables and coils; preserve fine surface appearance with correctly filtered textures; integrate fast propeller motion over an explicit exposure. Select compatible resource sets before construction and reuse native engine LOD during flight. This is a proposed combination of the investigations below, not a newly implemented renderer.

This follow-up adds **12 studies, N01–N12**, to the [twenty completed C++ investigations](../cpp-geometry/README.md). Those twenty remain recorded as two sequential batches of ten. The new studies explore representations, sampling, optimization and experimental design rather than counting the same libraries again. Three specialists investigated separate areas; the lead combined the ideas and implemented the mathematical probe; a separate reviewer checked the mathematics, numerical edge cases and integration claims.

## Evidence and navigation

| Record | Purpose |
| --- | --- |
| [Twelve source investigations](studies.md) | Primary papers, official documentation, pinned GitHub implementations, fit, experiments and stop conditions |
| [Mathematics and combined experiments](math-and-experiments.md) | Perspective bounds, adaptive tessellation, shutter integration, constrained allocation and six falsifiable prototypes |
| [C++17 probe and reproduction](../../../../research/aircraft-fidelity-2026-11-29/creative-geometry/README.md) | Executed synthetic calculations, source and compiler identity, raw results and limitations |
| [Owning plan](../../../plans/aircraft-visual-fidelity.md) | AS-VF implementation order, existing contracts, settings and acceptance |
| [Device campaign](../hardware-campaign.md) | Unperformed RTX 3090, MacBook M1 and lower-tier measurements |

Research parent: `a3706c1ddce787ec2fb107e0aea30c14a8d58d3a`. Audited runtime source: `259165077f0dce8a392601b1240e541b93119d9d`. Engine: Godot `4.8.beta2.official.cafc17a19`, source `cafc17a192acf67903910a68aeb3c076c0907a4b`. External implementations are pinned at each study. The existing asset census remains the source for the Corsair's **337,664 triangles and 57 surfaces**; this follow-up did not import or render that aircraft again.

## What deserves experimentation

| Priority | Combined prototype | Why it is a good next question | Required comparator |
| --- | --- | --- | --- |
| 1 | **E01: detail allocated by semantic part** — N02, N04, N07, N09, N11 plus R03/R12/R13/R19 | More close-up quality can coexist with fewer low-value triangles. Keep wing/tail contours, hinges and recognizable markings; reduce hidden or subpixel detail deliberately. | Current native LOD and uniformly reduced candidates at matched realized budgets |
| 1 | **E02: finite-shutter propeller** — N06 plus the existing VQ-05 profile | Reuse existing measured coverage; retain angular information to represent intermediate-speed exposure more faithfully. | Current VQ-05 and a converged, temporally supersampled 3D reference |
| 2 | **E03: geometry, texture and highlight detail together** — N05, N08, N09 | Lower geometry can still look rich if normal variance, paint cues and texture residency remain appropriate. | Current materials and supported Godot filters before a new shader; extracted textures without streaming before streaming |
| 2 | **E04: a conservative quality controller** — N07, N09, N10 | Spend a measured budget without rapidly alternating quality or fighting the paint owner. | Fixed settings and a simple threshold controller on the same recorded workload |
| Conditional | **E05: distant rigid geometry plus impostors** — N01, N02, N04 | A parked/fixed aircraft or rigid subassembly can be a bounded place to test a different representation. | Native LOD with equal silhouette, markings, depth and shadow quality |
| Exploratory | **E06: analytic/SDF fittings and splat references** — N03, N12 | Learn whether another representation solves a specific small-detail or static-capture problem. | Ordinary indexed meshes; for simple primitives, exact analytic intersections before ray marching |

E01 and E02 can begin as isolated prototypes after the relevant baseline is captured. E03 starts with existing filters and fixed resource sets; streamed textures need their own compatibility pilot. E04 requires usable asynchronous timing and one policy owner. E05 is conditional on a real distant-aircraft workload. E06 remains a separate lab exercise. Combining every technique simultaneously would hide which change caused a benefit or failure; each experiment has component ablations.

## Twelve investigations at a glance

| ID | Idea and implementation reference | Proposed disposition |
| --- | --- | --- |
| N01 | Full-sphere octahedral impostors; Godot Octahedral Impostors | Conditional for fixed poses or rigid parts; the reference is Godot 3 and its depth atlas does not write fragment depth |
| N02 | Curvature and error-controlled tubes; tubular-cpp, parallel-transport frames | Prioritize a Timber cable/spring prototype; retain a fixed-topology update comparator |
| N03 | Bounded implicit details; Hart, Enhanced Sphere Tracing, Godot raymarch example | Small fitting experiment only; covered pixels and iteration cost can exceed the mesh cost |
| N04 | Local progressive refinement; Hoppe's C++ mesh-processing library | Offline candidate extraction first; dynamic topology and upload are separate research |
| N05 | Filter a distribution of normals; LEAN, SpecularAA, Filament | Compare available Godot controls first; extra maps and shading require a measured benefit |
| N06 | Finite-shutter propeller coverage; higher-order blur research and existing OpenRC profile | Prioritize a small visual prototype; preserve phase, lifecycle and occlusion semantics |
| N07 | Detail selected for orientation and silhouette cues; perceptual simplification research | Add task-specific and held-out quality checks, followed by pilot evaluation |
| N08 | Joint geometry/texture residency; pinned Godot streaming source and KTX | Construction-time sets first; experimental streaming only through an explicit asset/import migration |
| N09 | Global discrete allocation; cost–benefit LOD and multiple-choice knapsack research | Offline enumeration/small exact models before a complex optimizer |
| N10 | Delayed-measurement-aware adaptation; native `lod_bias`, dynamic-resolution control guidance | Conditional on telemetry and a single composed paint/user/quality policy |
| N11 | Designed experiments and Pareto search; textured-mesh quality research, pagmo2 | Start with 18 candidates and a baseline; use advanced search only if it beats a simple equal-budget search |
| N12 | Hybrid Gaussian splats and meshes; original 3DGS authors, NVIDIA Vulkan sample | Reference for static capture/composition; no demonstrated replacement for the articulated, paintable aircraft |

The [full entries](studies.md) contain source links, exact revisions and relevant license observations. A paper's result or another renderer's demonstration is a hypothesis for this project, not an OpenRC performance measurement.

## Findings that materially change the plan

**The camera and the pilot's task should determine where detail matters.** A fixed percentage reduction distributes damage poorly: a small fin, stripe or hinge can be more important than a large smooth panel. Mathematical point-error bounds can reject some poor candidates, but they do not prove silhouette, shading or orientation quality. Use component survival, rendered comparisons and pilot checks as separate gates. See N07/N09 and the [derivation](math-and-experiments.md).

**Resource residency and drawn detail need separate controls.** The prior native import census established index LOD on all 57 Corsair surfaces. Selecting those lower index sets keeps the base vertex allocation. A smaller resident geometry set requires a separately prepared representation selected before loading. Texture streaming is another independent mechanism, with its own upload and fallback costs. See N08 and the [earlier evidence](../README.md).

**There are useful capabilities already in the project and engine.** OpenRC's propeller blur measures a 36 × 240 polar mask and then retains ring averages. The new proposal preserves that mask for partial exposures. Godot's pinned source also includes experimental texture streaming, but the current embedded Basis Universal path creates a different resource type; switching on a flag is insufficient. Existing native LOD, roughness filtering and buffer-update paths remain mandatory comparators. See N02/N05/N06/N08.

**Checking implementation code matters when documentation disagrees.** The NVIDIA splat sample's pinned lighting deep dive still says its materials are not PBR; the same revision's material/shader code implements GGX PBR. The research records that correction. The remaining limitation is that trained radiance still feeds the material, so applying PBR shading does not recover each particle's original unlit material or remove captured illumination. See N12.

## Actual mathematical results

The [standalone probe](../../../../research/aircraft-fidelity-2026-11-29/creative-geometry/README.md) compiled and ran with C++17 and compiler warnings enabled. All inputs are synthetic. It performs no aircraft loading, GPU work or timing benchmark.

| Calculation | Observed result | Meaning and limit |
| --- | --- | --- |
| Perspective displacement | 117,504 sampled directions stayed within the derived bound | Numerical support for a corresponding-point bound; the proof and its domain matter more than the sample count |
| Off-axis counterexample | Naive estimate 0.9353 px; actual displacement 1.3237 px; conservative bound 1.3240 px | The common `f × error / depth` estimate can underestimate an off-axis change |
| Circular profile, radius 0.1 m, 1080 px height, 60° vertical FOV, 0.25 px tolerance | 61, 31, 14 and 7 sides at 0.5, 2, 10 and 50 m respectively | Exact for a front-parallel circular profile at constant depth; not a complete wheel, tube or lighting-quality budget |
| Discrete allocation | Greedy benefit 12; exact feasible benefit 18 at the same maximum budget of 10 synthetic units | A counterexample to greedy optimality, not a 50% OpenRC quality gain |
| Periodic shutter coverage | 18 cases compared with 200,000 midpoint samples each; maximum absolute difference about `8.46e-6` | Agreement for the sampled planar mask, not 3D propeller correctness |

Independent numerical review caught cancellation near zero sweep and loss of a tiny negative angle at the periodic seam. The retained probe has local-bin integration and signed range reduction, with explicit positive/negative seam checks. Near-plane rejection, zero tolerance and a finite segment cap are also exercised. This research code demonstrates formulas in its stated domain; it is not a production geometry or blur library.

## Hardware and acceptance remain empirical

No new RTX 3090 or MacBook M1 run, GPU duration, visual capture, preset qualification or maximum-triangle result was produced here. Use the existing [hardware campaign](../hardware-campaign.md) for those steps. Record the actual renderer/backend, output and internal resolution, selected resources, memory and frame-time tails; use repeated matched runs and held-out poses/liveries. A fixed 1600-pixel height in the math probe is illustrative, not an assertion about the user's MacBook model or display configuration.

All visual candidates must preserve the accepted 240 Hz float64 simulation, fold/throttle behavior, independent controls, paint/UV0, livery identity, frozen Workshop proofs, shadow/damage ownership and supported fallback behavior. This follow-up adds research, experiment designs and a standalone mathematical probe; production graphics settings and assets are unchanged.
