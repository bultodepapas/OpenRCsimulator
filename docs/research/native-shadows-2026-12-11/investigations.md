# Thirty investigations for a native shadow pipeline

[Audited source](README.md) · [Proposal](../../plans/native-shadows/README.md) · [CPU experiments](../../../research/native-shadows/README.md)

11 December 2026. Three rounds of ten questions, each with a decision and a test. Sources are design evidence. No third-party source, binaries, shaders, vendor timings or assets have been incorporated. Links to moving upstream branches are reading references. Pin exact versions, verify redistribution terms and retain required notices before using an implementation.

## Round 1 · Who owns visibility?

The current name Native refers to engine maps. First determine the smallest independent renderer that preserves useful cues at RC scale. A physically correct direction and a single owner of beam energy matter more than visual parity.

### 01 · Stable directional coverage

[GPU Gems 3, parallel splits](https://developer.nvidia.com/gpugems/gpugems3/part-ii-light-and-shadows/chapter-10-parallel-split-shadow-maps-programmable-gpus) explains how linear and logarithmic partitions allocate samples. [Pettineo's shadow study](https://therealmjp.github.io/posts/shadow-maps/) covers stable fits and the changing-FOV limitation. Use unjittered, overlap-expanded spheres and absolute texel snapping. Compare fixed split fractions against λ=0.5/0.75 at fixed bytes. Reject if panning or changing autozoom creates crawling edges. Check guard support after snapping, including the half-texel worst case.

### 02 · Off-camera upstream blockers

[Filament's ShadowMap.cpp](https://github.com/google/filament/blob/main/filament/src/ShadowMap.cpp) separates receiver and caster extents. Its [view controls](https://github.com/google/filament/blob/main/filament/include/filament/View.h) flag the risk of aggressive culling with soft shadows. Sweep receiver bounds toward the source, include penumbra and wind margins and intersect the world hierarchy. At 5° a wing can matter hundreds of metres away. Compare all eligible casters with the culled result under a moving offscreen plane. Any unexplained missed silhouette invalidates the optimization.

### 03 · Dedicated vehicle inset

[Unreal movable-object inset shadows](https://dev.epicgames.com/documentation/unreal-engine/API/Runtime/Engine/Components/UDirectionalLightComponent/bUseInsetShadows-?application_version=5.5) illustrate additional reach at per-object cost under stationary lighting. Adapt the concept to a moving primary source with one explicitly refitted tile per controlled actor. Evaluate receiver depth on real surfaces including roofs. Try 256² and 512² against an equal-budget world-only control. Reject a detached footprint, incomplete actor partition or allocation scaling with every parked object.

### 04 · Direct, ambient and specular energy

[Filament's lighting model](https://google.github.io/filament/main/filament.html) and [material semantics](https://google.github.io/filament/main/materials.html) distinguish diffuse accessibility from specular treatment and optional microshadowing. Attenuate direct specular and diffuse together. Keep AO on indirect diffuse first. A metallic lake highlight and an emissive lamp are useful counterexamples to a final-color multiplier. Halving source radiance must halve the linear lit-minus-shadow difference at fixed visibility.

### 05 · Cloud shade outside the terrain shader

[Epic's volumetric cloud comparison](https://dev.epicgames.com/documentation/unreal-engine/volumetric-cloud-component-in-unreal-engine) distinguishes long-range Beer shadow maps from per-sample secondary marches. First implement one shared native analytic density and deck intersection for all material families. Offer cached density or optical-depth integration as controlled alternatives. Test spatial continuity at the shoreline, a climbing aircraft, paused transport, seed replacement, horizon fade and zero density. Do not hide already-dimmed lighting behind a second attenuation.

### 06 · Contact cues versus occlusion

[Unreal contact shadows](https://dev.epicgames.com/documentation/unreal-engine/contact-shadows-in-unreal-engine) describe longer rays becoming noisier at a fixed sample count. [Filament shader source](https://github.com/google/filament/blob/main/shaders/src/surface_shadowing.fs) illustrates screen-boundary handling. Keep direct contact optional after wheel geometry and bias. A camera-edge fade cannot restore an offscreen blocker. Compare grounded and lifted tires with contact disabled and enabled. Wall bands, under-wing halos and flicker reject the pass.

### 07 · Native device abstraction

[bgfx](https://github.com/bkaradzic/bgfx) and its [shadow examples](https://github.com/bkaradzic/bgfx/blob/master/docs/examples.rst) show an engine-independent C++ route. Select thin direct Vulkan and Metal adapters for explicit synchronization, timing and layer lifetime. This costs a second backend. Reopen bgfx if direct maintenance proves disproportionate. Require the same asymmetric capture, device matrix, barrier behavior and standalone build before switching. No assumption of older Intel Mac support from an API list.

### 08 · Vulkan write-to-sample hazards

[Khronos synchronization examples](https://docs.vulkan.org/guide/latest/synchronization_examples.html) cover a sampled shadow depth attachment. Include early and late fragment tests, depth writes, the actual consuming stages and layer layout transitions. Handle read-before-rewrite with multiple in-flight submissions. Exercise dirty and reused layers, resize and abort with synchronization validation. Reject stale sampled generations even if validation reports no hazards.

### 09 · Metal tile memory

Apple's [memoryless storage](https://developer.apple.com/documentation/metal/mtlstoragemode/memoryless) and [attachment store actions](https://developer.apple.com/documentation/metal/mtlrenderpassattachmentdescriptor/storeaction) make persistence a deliberate choice. Shader-read depth used in a later encoder needs backed storage. Compare full clear/store against independent cached slices, preserving untouched texels. Measure external bandwidth, store actions and frame time. An extra copy that saves draw calls can still lose on a tile GPU.

### 10 · What to retain from Godot

[Godot's directional shadow documentation](https://docs.godotengine.org/en/latest/tutorials/3d/lights_and_shadows.html) illustrates the repeated work when a large caster spans every split. It informs the comparison, while the pinned OpenRC code establishes actual behavior. Retain the lessons about finite range, split overlap, filtering and caster count. Instrument depth draws per object per split. Reject a design that only renames the current Native route or requires an engine resource to run.

**Round 1 decision.** Start with a presented native frame, fixed world-map control and a controlled-vehicle inset. Two open questions direct round 2. Can thin geometry survive sampling and bias? Can the field be cheaper without making the aircraft stale?

## Round 2 · Precision, coverage and cost

### 11 · Receiver-plane correction

[Microsoft's cascade guidance](https://learn.microsoft.com/en-us/windows/win32/dxtecharts/cascaded-shadow-maps) describes correcting receiver depth across the filter. A [GameDev.net discussion](https://gamedev.net/forums/topic/694395-how-to-add-a-fall-off-to-a-shadow-map/) illustrates developer confusion around acne and filtering, not a quantitative guarantee. Use per-texel geometric gradients in the validation path. Test D16 and D32F on slopes and one-to-three-texel struts. The CPU section reproduces self-shadowing and lost near-contact blockage at 5°. Track both errors before adjusting bias.

### 12 · Fewer PCF lookups

[GPU Gems, shadow-map antialiasing](https://developer.nvidia.com/gpugems/gpugems/part-ii-lighting-and-shadows/chapter-11-shadow-map-antialiasing) motivates averaging comparisons. [Castaño's derivation](https://www.ludicon.com/castano/blog/articles/shadow-mapping-summary-part-1/) pairs weighted samples. Try nine hardware lookups in place of a separable 5×5 filter only for qualified single-map regions. [Vulkan format features](https://docs.vulkan.org/refpages/latest/refpages/source/VkFormatFeatureFlagBits.html) and actual hardware tests determine eligibility. Compare fractional phases, impulses, neighboring layers and sloped surfaces against manual PCF. CPU equality does not prove hardware equality.

### 13 · Contact hardening from the solar disc

[GPU Gems 3, section 8.6](https://developer.nvidia.com/gpugems/gpugems3/part-ii-light-and-shadows/chapter-8-summed-area-variance-shadow-maps) and [Filament's shadow code](https://github.com/google/filament/blob/main/shaders/src/surface_shadowing.fs) inform the blocker-search experiment. Derive an orthographic radius from beam separation and half the angular diameter. Use the repository's 0.53° as the test diameter. Translate the depth origin at fixed separation. The radius must stay constant. Compare stacked occluders and thin parts to a multi-ray reference. Clamp and record both search and filter support.

### 14 · Alpha at distance and in wind

[Wyman and McGuire, Hashed Alpha Testing](https://research.nvidia.com/publication/2017-02_hashed-alpha-testing) and [extended analysis](https://cwyman.org/papers/tvcg17_hashedAlphaExtended.pdf) address disappearing cutouts. Retain coverage-preserving mips first. Trial rest-space hashes only where subpixel leaves fail, correcting the interpolated threshold distribution. Vary wind, LOD, cascade and pause. Compare projected occupied area, registered variance and masked fragment cost against a supersampled crop. No frame-indexed seeds.

### 15 · Moving rotor visibility

[Stochastic rasterization research](https://research.nvidia.com/publication/2010-06_real-time-stochastic-rasterization-conventional-gpu-architectures) separates visibility over time from shading. [MSFS propeller guidance](https://docs.flightsimulator.com/msfs2024/flighting/models-and-textures/modeling/aircraft/airframe/propellers-turbines-and-blades/) and a [DCS discussion](https://forum.dcs.world/topic/286164-blur-shadows-of-rotor-blades/) motivate a cockpit strobe test. Test radial blade occupation instead of an opaque disc. Compare partial exposure and time-averaged transmission against angularly swept triangles. Reject aliasing at frame-locked RPM, broken blades retaining a ghost, or double-counted hub.

### 16 · Tinted film and layered glass

[Lokovic and Veach, Deep Shadow Maps](https://graphics.stanford.edu/papers/deepshadows/gamma-fixed/deepshad.pdf) treat transmission as depth-dependent. [Unreal's colored-shadow workflow](https://dev.epicgames.com/documentation/en-us/unreal-engine/using-colored-translucent-shadows-in-unreal-engine) illustrates material intent with static-light limits. Keep ordinary blends out of opaque depth. Trial one nearest authored layer on the inset, with linear RGB transmission behind the sheet. Test receivers between and behind panes. If depth ordering fails, exclude the asset or test two layers. Full deep maps remain a reference.

### 17 · Reuse static scenery

[Epic's virtual shadow map caching](https://dev.epicgames.com/documentation/unreal-engine/virtual-shadow-maps-in-unreal-engine?application_version=5.9) motivates separating static and invalidating casters. Begin with complete matching slices, no virtual-page manager. Try static depth plus dynamic rendering only when observed update rate allows it. Against forced redraw, move the light, remove a tree, skip an intermediate frame and rotate through a mirror. Charge both allocations, dirty redraws and copies. Reject any stale visibility or worse frame tails.

### 18 · CPU batches or GPU-driven work

[Khronos multi-draw indirect](https://github.com/KhronosGroup/Vulkan-Samples/blob/main/samples/performance/multi_draw_indirect/README.adoc) demonstrates indirect draw slots and GPU culling. Start CPU-side with cells and packed bounds. Compare fixed 0/1 instance counts, then compaction only if empty commands matter. Sweep empty, dense and overflow bins against an inclusive draw list. Reject missing IDs and include compute, synchronization and submission time in the verdict.

### 19 · Caster-only geometry

[meshoptimizer shadow indexing](https://github.com/zeux/meshoptimizer#shadow-indexing) and the [API](https://github.com/zeux/meshoptimizer/blob/master/src/meshoptimizer.h) motivate removing redundant attributes only where shading does not affect visibility. Position-only indices suit rigid opaque surfaces. Retain UV, alpha, joints and wind inputs where needed. Requalify the current pinned cook with animated Stik and quad, mixed vegetation and scale changes. Reject missing struts even with high global silhouette overlap.

### 20 · Variance and moment alternatives

[Lauritzen on variance leakage](https://developer.nvidia.com/gpugems/gpugems3/part-ii-light-and-shadows/chapter-8-summed-area-variance-shadow-maps), [Peters and Klein, Moment Shadow Mapping](https://momentsingraphics.de/Media/I3D2015/MomentShadowMapping.pdf) and their [supplement](https://momentsingraphics.de/Media/I3D2015/MomentShadowMappingSupplementary.pdf) explain the prefiltering trade. A [developer thread](https://gamedev.net/forums/topic/664292-glsl-prevent-lights-from-casting-onto-shadows/) raises practical filtering and format issues. With equal depths 1 and 9, a receiver at 10 is blocked everywhere but the two-moment bound is 16/41. Try four moments only for a costly wide static filter. Include blur passes, precision, memory and ringing on overlapping wings and fences. Reject light leakage in the cockpit.

**Round 2 decision.** The reference requires a shared tap identity and independent comparison before filtering. Keep deterministic PCF and fresh aircraft poses. Defer moments, time accumulation and virtual pages. Round 3 must decide how to catch the remaining errors, integrate secondary lighting and prove efficiency across devices.

## Round 3 · Falsification and shipping

### 21 · Ray-based reference and selective RT

[AMD Hybrid Shadows](https://gpuopen.com/fidelityfx-hybrid-shadows/) and [NVIDIA's self-intersection treatment](https://developer.nvidia.com/blog/solving-self-intersection-artifacts-in-directx-raytracing/) motivate reference rays and careful origin offsets. Start with cropped double-precision samples. An optional GPU classifier must include swept aircraft influence even where the raster map misses a strut. Account for acceleration-structure build/refit, classifier, traversal and denoising. Test nonuniform scale, seams and wheel contact. No vendor-specific epsilon becomes a universal constant.

### 22 · Dynamic sample distribution

[Lauritzen, Salvi and Lefohn, Sample Distribution Shadow Maps](https://www.intel.com/content/www/us/en/developer/articles/technical/sample-distribution-shadow-maps.html) adapts partitions to visible samples. [Pettineo](https://therealmjp.github.io/posts/shadow-maps/) discusses stalls and stale bounds. Reopen only if the sky-heavy pilot camera wastes enough texels. Test a GPU-only reduction at equal memory with conservative expansion and fixed fallback. Reject empty-sky holes, missed transparent receivers, FPV descent lag, blocking readback or increased shimmer.

### 23 · Temporal denoising under a moving aircraft

[AMD's shadow denoiser](https://gpuopen.com/manuals/fidelityfx_sdk/techniques/denoiser/) and [NVIDIA NRD](https://github.com/NVIDIA-RTX/NRD) illustrate the guides and history cost. A runway may have zero velocity while the shadow crosses it rapidly. Keep baseline PCF history-free. For noisy RT test validity by receiver ID, depth, normal, light, previous and current projected caster influence. Reject stale illumination on flyby, cut, zoom, seek and sudden moon change. Two 1080p R16F histories alone take about 7.91 MiB.

### 24 · Limited local light faces

[Unity HDRP shadow controls](https://github.com/Unity-Technologies/Graphics/blob/master/Packages/com.unity.render-pipelines.high-definition/Documentation~/Shadows-in-HDRP.md?plain=1) explain face costs and cache limits. Test a world budget measured in faces after OpenRC's existing lamp grants. Compare one complete cube against all eligible cubes at fixed light intensity. Reject missing faces, wrong lamp assignment after teardown, mirror duplication or churn between owners. An unshadowed light remains visible.

### 25 · Fog, shafts and water

[Hillaire's Frostbite sky and atmosphere presentation](https://media.contentapi.ea.com/content/dam/eacom/frostbite/files/s2016-pbs-frostbite-sky-clouds-new.pdf#page=10) ([SIGGRAPH course and slide mirror](https://blog.selfshadow.com/publications/s2016-shading-course/)) separates visibility, source attenuation and view extinction. [Epic planar reflections](https://dev.epicgames.com/documentation/en-us/unreal-engine/planar-reflections-in-unreal-engine) explain secondary-view cost. Reuse valid world maps in a mirror and directional in-scatter only. Compare zero-density haze, blocked shaft, aircraft crossing the lake and mirror-only receivers. Reject double fog, stale reflection or a full second map build without evidence.

### 26 · Temporal and perceptual validation

[FLIP](https://github.com/NVlabs/flip) supports spatial differences. [FovVideoVDP](https://github.com/gfxdisp/FovVideoVDP) addresses display and time. Its [license](https://github.com/gfxdisp/FovVideoVDP/blob/main/LICENSE) warrants separate rights review before use. Require portable temporal visibility error and explicit disocclusion reporting. Deliberate one-frame dropout and ±1 pixel jitter must fail. Test physical landing and gate control separately. A global image average can hide an entire small aircraft.

### 27 · One shader family across native APIs

[DXC's SPIR-V path](https://github.com/microsoft/DirectXShaderCompiler/blob/main/docs/SPIR-V.rst), [SPIRV-Tools](https://github.com/KhronosGroup/SPIRV-Tools) and [SPIRV-Cross reflection](https://github.com/KhronosGroup/SPIRV-Cross/wiki/Reflection-API-user-guide) support an offline compiler chain. Generate both backend binding manifests, verify host offsets and compiled shader IDs, and test a deliberately asymmetric matrix and layer markers. Fail any silent descriptor remap, inverted UV, missing cutoff or compare polarity difference. Keep no translator in the runtime.

### 28 · Reliable frame and memory attribution

[Khronos queries](https://docs.vulkan.org/spec/latest/chapters/queries.html), [heap budget](https://docs.vulkan.org/refpages/latest/refpages/source/VK_EXT_memory_budget.html), [Metal counter sampling](https://developer.apple.com/documentation/metal/sampling-gpu-data-into-counter-sample-buffers) and [Metal device allocation](https://developer.apple.com/documentation/metal/mtldevice/currentallocatedsize) have different scopes. Use delayed available results and record valid bits, periods and clock domains. Cross-check logical bytes against real backing and pending frees. Toggle Off → Ultra → Off repeatedly. Reject blocking collectors, overlapping timer sums or zeroes standing in for missing data.

### 29 · Pipeline stalls and cached binaries

[Khronos pipeline management](https://docs.vulkan.org/samples/latest/samples/performance/pipeline_cache/README.html), [Vulkan cache header](https://docs.vulkan.org/refpages/latest/refpages/source/VkPipelineCacheHeaderVersionOne.html) and [Metal archive miss testing](https://developer.apple.com/documentation/metal/mtlpipelineoption/failonbinaryarchivemiss) guide startup policy. Prewarm reachable variants before reveal. Corrupt a cache, change device identity and force a first-tree encounter. Require safe rebuild outside active flight, a complete prior profile on allocation failure and startup cost in the report.

### 30 · Independent mathematical oracle

[Laine et al., Soft Shadow Volumes for Ray Tracing](https://doi.org/10.1145/1186822.1073327) connects source visibility to occluder silhouettes. [PBRT's sampling chapter](https://pbr-book.org/4ed/Sampling_Algorithms/Sampling_Multidimensional_Functions) and [disk samplers](https://github.com/mmp/pbrt-v4/blob/master/src/pbrt/util/sampling.h) inform independent uniform-disc integration. Instead of cloning a complex general algorithm, solve a straight-edge circular segment analytically and test deterministic polar quadrature. The [executable](../../../research/native-shadows/reference.cpp) also checks dimensional penumbra scale, low-angle ray intersections, joint occlusion and negative controls. More complex occluders require the separate multi-ray test.

**Result.** Implement the low-risk world-only control first. The aircraft inset earns its place by improving measured moving contact and silhouette quality at bounded cost. The [qualification matrix](../../plans/native-shadows/qualification.md) lists evidence that would reverse each major choice. No production recommendation is inferred from a paper, discussion or isolated CPU calculation.
