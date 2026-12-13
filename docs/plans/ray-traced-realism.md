# Ray-traced realism (VQ-RTL)

- **Status:** planned on 2026-12-13 after the owner's question "why does it still look cartoonish with ray tracing?". The owner delegated every decision the same day and asked for the most robust and most beautiful option in each case; section 9 records them, and the [decision record](../decisions/graphics-policy.md#ray-traced-realism-adds-light) holds the rationale. Nothing here is implemented. Evidence and sources: [VQ-RTL-00 review](../research/ray-tracing/VQ-RTL-00/README.md).
- **Owner:** Visual quality (VQ) with the ray-tracing engine lane ([VQ-RT](optional-ray-tracing.md)). Steps that change grass, ground, sky, lighting presentation or aircraft finishes are executed under their owning plans and gates, listed per step.
- **Step prefix:** `VQ-RTL-` followed by a family letter and a number: V verification, A light inputs, M materials, H hit data, L light transport, S shadows and sun, N night, P top tier.
- **Relation to VQ-RT:** [optional ray tracing](optional-ray-tracing.md) owns the lane, admission, settings, caster scene and visibility tiers, all delivered. This plan owns the next goal: realism. It supersedes VQ-RT-R1/R2 (reflections) and G1 (indirect light) in that plan's §6.4, which link here.

## 1. Goal

Make the ray-traced game look photographic: sunlight and shade with the right colour and contrast, reflections that show the real field and aircraft, surfaces that read as grass, film, metal, glass and water, and soft, stable shadows. Efficiency is secondary. The official engine and the raster fallback must improve too wherever the fix is not ray tracing.

## 2. Diagnosis

The [review](../research/ray-tracing/VQ-RTL-00/README.md) found that ray tracing is used well for what it does, and that it does only visibility: each term answers "is this light blocked?" and removes light. It never adds light. The Full mode costs 0.34 ms at 1080p on the RTX 3090, about a tenth of a realistic ray-tracing budget for that card. In the run-24 captures it changes 0.7–9.3 % of each frame's pixels.

The cartoon look comes from what that visibility multiplies:

| Cause | Effect on screen | Where |
| --- | --- | --- |
| Constant-colour ambient | Every shadow has the same flat bluish fill: up-facing, wall or underside | `atmosphere.gd:379-393, 900-913` |
| Radiance cubemap shows haze below the horizon | In the High profile, paint, film and canopy reflect bright haze where the dark field should be: plastic look | `sky.gdshader:201`; `high_graphics_profile.gd:120` |
| Reflection hits are one flat colour per object, unlit by texture, normal or shadow | Reflected airframe and buildings look like colour patches | lane patch `0010` |
| ACES by day, procedural ground with Lambert-only lighting and no specular | Neon, uniform carpet of grass; faint low-sun shadows | `sky_state.gd:76-79`; `ground.gdshader:339-397` |
| Single-colour aircraft finishes, one roughness, no clearcoat | Toy-like airframes | `ugly_stik_finish.gd:20-34` |
| Lake: single-capture probe, F0 4.5× too high, dark body colour | Black or flat dark blue water | `water.gdshader`, `lake_terrain.gd` |

The lane already has what a realism tier needs underneath: an engine-owned scene, inline queries in every lit fragment, emission and coverage marks, and validation-clean builds on Linux and Windows. It lacks **surface data at hits** and **light transport**. Shipped renderers that look real all light their hits and replace constant ambient with traced or probed indirect light ([review: shipped renderers](../research/ray-tracing/VQ-RTL-00/README.md#shipped-hybrid-renderers)).

## 3. Design decisions

1. **Fix the inputs first.** Ambient, cubemap, tonemapping and materials are wrong in both renderers. Repair them before tracing more rays; every later step is judged on top of them.
2. **Ray tracing adds light.** New terms return radiance (sky along unblocked rays, lit hit surfaces, bounce), not only a visibility factor.
3. **Hits are lit.** A ray hit gets an albedo (first a material table, then textures), a normal, sun light with its own shadow ray, sky light and distance haze.
4. **No bindless dependency.** Surface data reaches the shader through storage buffers and a texture array bound once in the lane's existing set. Whether the pinned RenderingDevice offers descriptor arrays is unverified; H0 probes it, and H3 may use them if present, but no step depends on them.
5. **World-space history is allowed; screen history only for static receivers.** Probe-space hysteresis (DDGI style) cannot ghost a moving aircraft. A screen-space history needs motion vectors and must reject moving casters and their shadows. Sun and lamp shadows of the aircraft keep the [VQ-RT rule](optional-ray-tracing.md#3-design-decisions): no history. This revises VQ-RT decision 4 for indirect terms only (D3, decided).
6. **Noise is filtered, not hidden by ray count alone.** Low-discrepancy sampling (Owen-scrambled Sobol or a static blue-noise mask) plus an edge-aware spatial filter guided by depth, normal and hit distance. A separate half-resolution pass is introduced when an effect needs a filter, not before.
7. **An open core, and an optional NVIDIA module.** Every build is complete with open code: our own filters plus the MIT AMD FidelityFX 1.1.4 shadow and reflection denoisers. NVIDIA's RTX SDKs (NRD, DLSS Ray Reconstruction, RTXDI, SHaRC) may be used in an MIT game, as DLSS and Reflex already are in the Windows NVIDIA package, provided they stay outside the MIT grant: never committed to the repository, fetched from NVIDIA at build time, compiled into an optional module and shipped only in NVIDIA packages with NVIDIA's licence and credits ([licensing record](../research/ray-tracing/2026-12-13-rtx-sdk-licensing.md); section 4.9). An earlier version of this plan said the opposite; that was wrong.
8. **Measured against references.** Each step is judged against fixed views, a calibration scene and a path-traced reference (section 6), not by eye alone.
9. **Native code.** New tracing and filtering live in engine-lane C++ and GLSL; GDScript only orchestrates, registers and configures.

## 4. Steps

Each step is one reviewable change with its own capture set and cost. Sections marked "both renderers" also improve the official engine and the raster fallback.

### 4.1 Verification baseline

| Step | Content | Done when |
| --- | --- | --- |
| **VQ-RTL-V1** | Fixed realism views (run 24 set: close-up noon and golden hour, chase, lake, clubhouse, pilot eye) on both engines, with linear (EXR) captures beside the tonemapped PNGs so ratios are scene-referred; a calibration scene with an 18 % grey card, a virtual ColorChecker, a white card in sun, in shade, face-down over grass and under the porch; a Blender Cycles reference of the calibration scene and the close-up with matched sun, sky, camera and exposure; NVIDIA FLIP 1.7 for still views and ColorVideoVDP for short motion clips (ghosting, shimmer, flicker), plus luminance-ratio reports; a Mitsuba 3 spectral render of the calibration scene as a cross-check of Cycles; albedo gates from the public-domain USGS splib07 grass, soil and water spectra converted to linear sRGB under D65; a coverage matrix of renderer × graphics profile × time-of-day mode × ambient and reflection source as actually applied; pinned sample seeds and frame index so baselines repeat. | Captures, reference and metric script checked in under `research/performance/raytracing/realism/`; baseline numbers and the coverage matrix recorded |
| **VQ-RTL-V2** | Tooling for the lane: install Nsight Graphics 2026.4, RenderDoc, the Vulkan SDK and Slang on the Windows RTX 3090 workstation and the Linux host (none is installed today), installers and caches on the scratch drive; Vulkan debug-utils labels on every lane pass; a scripted GPU Trace capture with `ngfx-capture` beside the cost runs; an optional developer-only Nsight Aftermath build for device-loss incidents, never shipped. | One labelled GPU Trace of a Full High flight frame on each host, per-pass costs read from it |

Gates. *Lighting*, from the [measured daylight](../research/ray-tracing/VQ-RTL-00/README.md#indirect-light-and-sky): open-ground shade at 15–25 % of sunlit luminance at noon, scene-referred; ordering lit > up-facing shade > wall shade > underside. *Reference*: a step that targets a view must lower that view's mean FLIP against the Cycles reference. *Regression*: every other view keeps mean FLIP against its last accepted capture ≤ 1.05 × its noise floor (two seeds of the same build). Grass-albedo targets stay provisional until verified against USGS or ASTER spectra.

### 4.2 Light inputs (both renderers)

| Step | Content | Owner gate | Done when |
| --- | --- | --- | --- |
| **VQ-RTL-A0** | Probe before code: with the coverage matrix of V1, compare on the V1 views (a) today's constant ambient, (b) `AMBIENT_SOURCE_SKY` on Forward+ High, (c) (b) with a temporary lit-ground lower hemisphere in the cubemap pass. No merge; a record that decides A1 and A2. | — | Record with captures and the calibration-card ratios for (a)–(c) |
| **VQ-RTL-A1** | Ground below the horizon in the radiance cubemap: in `AT_CUBEMAP_PASS` only, the lower hemisphere returns the field's lit ground radiance (mean grass albedo × (sun + sky) / π, fading to haze at the horizon). The background pass keeps the fog-matched haze; the cubemap keeps its solar disc. Add horizon occlusion (`h = min(1 + R·N, 1)`, specular × h²) where the engine lacks it. Benefits every flight whose reflection or ambient source is the sky (High today); the matrix says which. | [Sun](sun.md) and [sky](sky-clouds-weather.md) plans; companion pins, regenerated with [`tools/companions/rebind.py`](../../tools/companions/rebind.py) | Close-up FLIP against the Cycles reference lower on the aircraft region; background pass pixel-identical |
| **VQ-RTL-A2** | Directional ambient for Forward+: return to the engine's `AMBIENT_SOURCE_SKY`, which reads the radiance cubemap per normal, so A1's lit ground gives ground bounce natively; recalibrate its energy against the calibration cards instead of the fitted constant colour. Compatibility keeps its colour path. A lane patch for spherical-harmonic irradiance follows only if A0 shows the cubemap route fails. Re-fit the A2 composite's sun-to-ambient ratio from the applied ambient instead of the fixed 0.77. | FW/TOD calibration tests; [shadows plan](shadows.md) S05 (High's separate ambient treatment); companion pins | Calibration ordering holds; shade ratio inside the gate at noon, 25° and 6° sun |
| **VQ-RTL-A3** | Colour pipeline (D2): AgX at every hour, one curve from dawn to night so colour never steps when the tonemapper used to switch; white and contrast chosen by re-running the L1b readability sweep that chose ACES for Day ([`sky_state.gd:78`](../../app/render/world/sky_state.gd)) over white 6–16 and contrast 1.0–1.25, scored by the same readability metrics plus grass and sky hue angles against a photograph of a mown field with a grey card in frame. Glow in Mix mode (0.03–0.08) so the sun and glints bloom and the sky does not. If no AgX setting keeps readability, the hue-preserving Khronos PBR Neutral curve on the HDR buffer is the fallback. | FW/TOD readability tests (`test_atmosphere.gd:98` asserts grading off); [Day calibration decision](../decisions/presentation.md#solar-glare-and-day-calibration) | Readability metrics not worse than ACES; grass and sky hue angles closer to the photograph |
| **VQ-RTL-A4** | One occlusion source: with ray-traced sky visibility active (L2), SSAO stops darkening the same term; multi-bounce correction by albedo. | — | No double darkening on the porch and gear in the calibration scene |

### 4.3 Materials

| Step | Content | Owner gate | Done when |
| --- | --- | --- | --- |
| **VQ-RTL-M1** | Aircraft finishes: film as F0 0.04 dielectric with roughness 0.12–0.22 and ±0.03–0.05 variation; optional clearcoat for painted glass-fibre; chrome spinner metallic 1, roughness 0.05–0.1; aluminium F0 (0.91, 0.92, 0.92); canopy F0 0.04 with thin transmission; specular anti-aliasing against sparkle under MSAA; wear and exhaust grime as roughness and albedo variation. Stik first, then one other family. | [Aircraft contract](../AIRCRAFT_CONTRACT.md); skins via `openrc-skins`; [advanced graphics](advanced-graphics.md) surface gate | Close-up FLIP against the Cycles reference lower on the airframe; no frame-to-frame specular flicker above the noise floor in a 20/50/100 m pass |
| **VQ-RTL-M2** | Ground: albedo re-grade toward measured lawn (olive, lower green, R/G up; verify against USGS GDS91 or ASTER first), photo detail beyond 65 m through macro variation, stochastic tiling, mowing stripes as blade lean, canopy response at low sun (the [S8 proposal](../research/ray-tracing/VQ-RT-S8/README.md#proposal-for-the-grass-plan-grazing-sun-canopy-response)), faint sheen and hotspot. | [Grass plan](grass-quality.md) matte-first comparison; [ground surface plan](ground-surface-realism.md) | Not a step of this plan: proposals filed in those plans' queues; L2, L4 and the ground clipmap (H3) wait for their accepted albedo |
| **VQ-RTL-M3** | Water: F0 0.02 (exact unpolarised Fresnel), roughness from wind (slope variance 0.001–0.003 calm, about 0.013 at 2 m/s, 0.029 at 5 m/s), 2–3 scrolling detail normal maps on the simulation clock with variance kept as roughness, body colour `(1−F)·(sky irradiance × 2–5 % scatter albedo)` so the lake never turns black, Beer–Lambert absorption with pond coefficients. Repair first: the lake renders black on the official engine even in the morning ([run 24](../research/ray-tracing/VQ-RTL-00/README.md#captures-run-24)); find the cause in the probe capture and refresh, and keep the probe as fallback when the planar mode zeroes its mask. | Lake owner (L/SC) | Lake body luminance at sunset and morning at least the sky irradiance × 2 % scatter albedo in both renderers; trees visible in the reflection with RT |
| **VQ-RTL-M4** | Small surface repairs: treeline specular (sheen) instead of `specular_disabled`; foliage roughness from a map; shaded glass on building windows. | Scenery owners | Matched captures |

### 4.4 Surface data at hits (engine lane)

| Step | Content | Done when |
| --- | --- | --- |
| **VQ-RTL-H0** | Probe: does the pinned RenderingDevice accept descriptor arrays and storage-buffer bindings in the lane's set; can the lane enable `VK_KHR_ray_tracing_position_fetch` (exposed on the RTX 3090, driver 621.40) and `VK_EXT_descriptor_heap` behind capability checks; memory available for H1–H3 and L5 on the RTX 3060 Ti. | Record that fixes H1–H3's binding layout |
| **VQ-RTL-H1** | Material table: one SSBO entry per traced instance-surface (linear albedo, roughness, metallic, emission, flags, texture layer, UV transform), indexed by the instance custom index. The packed caster colour becomes the table's albedo default; existing callers keep working. | Known-answer probe reads every field; `--rt=off` byte-identical; F2 90/90 |
| **VQ-RTL-H2** | Hit geometry in two stages. Stage 1: position fetch (BLAS built with `ALLOW_DATA_ACCESS`) gives the hit triangle's positions and therefore its geometric normal with no buffers of our own, on every device that exposes it; a flat normal is the fallback. Stage 2: a geometry pool with octahedral normals and half-precision UVs per BLAS geometry in one storage buffer with per-geometry offsets; the shader reads `PrimitiveIndex`, `GeometryIndex` and barycentrics to rebuild the smooth normal and the UV. | Hit normals match the raster normals in a probe; memory per traced triangle recorded |
| **VQ-RTL-H3** | Texture array: per material, a downscaled albedo and roughness layer baked at registration, 512² for aircraft and other hero assets and 256² for scenery, mipmapped (D9); ray-cone mip selection (Akenine-Möller 2021). Procedural and custom shaders (ground, people, flight shell) bake a proxy layer; the ground uses a top-down albedo clipmap sampled by world XZ. The array is imported by Godot's layered-texture importer as BC7 (BPTC); descriptor heaps replace it only after the KHR extension ships on all three vendors. | Reflected decals and liveries readable in the close-up; VRAM within budget |
| **VQ-RTL-H4** | Ground as a reflector: terrain joins the scene as a coarse BLAS, or a ray below the local ground plane intersects an analytic height field; either way it is shaded from the H3 ground clipmap. | Wing undersides and the lake show the field, not haze |
| **VQ-RTL-H5** | Real alpha for foliage and people in the candidate loop (UV from H2, alpha from H3), replacing the fixed coverage hash; a stochastic per-ray threshold for partial coverage. Leaf transmission as a green-tinted pass-through. Opacity micromaps on Ada and newer as an optional fast path; RTX Mega Geometry cluster structures (exposed on Ampere, NVIDIA-only) are reconsidered only if foliage dominates the cost. | Leaf shadows show leaf shapes; foliage cost measured on the RTX 3060 Ti |

### 4.5 Light transport (engine lane)

| Step | Content | Done when |
| --- | --- | --- |
| **VQ-RTL-L1** | Lit hits: every reflection hit gets `albedo × (sun · N·L · traced shadow ray + sky SH along N) + emission`, then haze by hit distance. Uses H1, then H2 and H3 as they land. Include the clearcoat lobe. | Reflected airframe parts are lit and shadowed in the close-up |
| **VQ-RTL-L2** | Ray-traced sky light: replaces scalar ambient occlusion. N cosine-weighted rays (4 Low, 8 Medium, 16 High) return sky radiance from a low-mip cubemap when unblocked and the lit hit surface (L1) when blocked; the result also gives a bent normal and specular occlusion. Range grows to cover porches, hangars and the space under a parked aircraft (10–20 m). | Calibration ordering holds; the underside of a parked wing is lit by green ground bounce |
| **VQ-RTL-L3** | Reflections widened: roughness cut-off 0.25 → 0.4 with roughness-widened cones, smooth blend to the cubemap; range from 2.5 m to the whole field for mirror-like surfaces; 1 ray per pixel stays the default, stochastic GGX sampling only with L6. | Canopy and film reflect hangar, trees and sky; no added grain at 1 ray |
| **VQ-RTL-L4** | Lake reflection by ray tracing (replaces VQ-RT-R1): mirrored ray per water pixel, sampled from the water's roughness, lit hits from L1, sky function on a miss, analytic sun glint widened by the sun's radius and clamped. The probe stays the fallback. | Trees, sky and aircraft in the lake; cost no more than the planar path |
| **VQ-RTL-L5** | Indirect light from probes (replaces VQ-RT-G1): cascaded irradiance probes around the pilot and the aircraft (16³ per cascade, 16–64 rays per probe, one cascade per frame), lit by L1 hits, previous volume for multi-bounce, probe-space hysteresis. Feeds the ambient term with A2 as the fallback. Prerequisites: D3, and a lane probe that the volume can replace the engine's ambient in the scene shader. Open default: our own probes, with AMD's GI-1.x (Capsaicin) and Brixelizer GI (MIT) as algorithm references; NVIDIA module: SHaRC from RTXGI 2 as the radiance cache for probe hits. | Bounce light under the pavilion and on walls; no light leaks in the calibration scene; budget held |
| **VQ-RTL-L6** | Ray-tracing pass and filter: a half-resolution RD compute pass at `PRE_OPAQUE` from the depth and normal-roughness prepass, tracing L2 and L3 rays with Owen-scrambled Sobol samples; denoising by tier: the open default is the AMD FidelityFX 1.1.4 shadow and reflection denoisers (MIT, GLSL) plus our own edge-aware à-trous filter guided by depth, normal and hit distance for sky light and indirect light; the NVIDIA module (C2) replaces them with NRD (SIGMA for shadows, ReBLUR or ReLAX for reflections and indirect light) on any GPU; bilateral upsample in the scene shader that keeps 4× MSAA edges (nearest-depth sample at depth discontinuities). Motion-gated history for static receivers only after D3. | Pixel noise (standard deviation over a flat patch) of 2–4 reflection rays and 8–16 sky rays at most that of 64-ray references; no shadow or reflection offset behind an aircraft passing at 30 m/s in the chase view |
| **VQ-RTL-L7** | Per-pixel indirect light: one diffuse ray per pixel with the probe volume as cache for secondary hits, filtered by L6. Top tier only. | Lower FLIP against the Cycles reference than L5 on the clubhouse and close-up views; cost inside the top-tier budget |

### 4.6 Shadows and sun

| Step | Content | Owner gate | Done when |
| --- | --- | --- | --- |
| **VQ-RTL-S1** | Penumbra quality: one closest-hit ray toward the disc centre gives the occluder distance and penumbra width (≈ 0.0046 × distance per side); remaining rays any-hit; Owen-scrambled Sobol instead of the hashed spiral; a spatial filter sized by the penumbra for a high aircraft, whose shadow is all penumbra. | — | Shadows of an aircraft 50 m and 300 m up show no visible steps against a 256-ray reference (VQ-RT soft-correctness limits); no offset in motion |
| **VQ-RTL-S2** | Grass contact: a short screen-space contact ray (≤ 1 m) combined with the traced sun term by minimum, since grass stays out of the scene. | Grass plan | Grass reads as standing in the aircraft's shadow edge |
| **VQ-RTL-S3** | Physically based sky (D8): transmittance, multiple-scattering, sky-view and aerial-perspective tables (Hillaire 2020) become the one source for sky, sun colour, the cubemap that feeds ambient (A2) and haze colour, with aerial perspective that depends on the view-to-sun angle. Executed in the sky plan under its gates; limb darkening and the solar glare model stay as decided in [SUN-D2](sun.md). | [Sun](sun.md) and [sky](sky-clouds-weather.md) plans; companion pins | Day-cycle views: sunset sky, sun colour and far haze agree with the Cycles reference; readability metrics not worse |
| **VQ-RTL-S4** | Light shafts: Godot volumetric fog with the sun's shadow at low density, behind a quality setting; ray-traced visibility only if shadow-map range fails at the field's distances. | [Sky and weather plan](sky-clouds-weather.md) | Shafts through trees at golden hour without banding |

### 4.7 Night

| Step | Content | Owner gate | Done when |
| --- | --- | --- | --- |
| **VQ-RTL-N1** | Lamp grain: real emitter shapes (sphere, disc, rectangle) sampled with Owen-scrambled Sobol, rays allocated by role (4 near, 1 far), filtered by L6. | [Night lighting](night-flight-lighting.md) | Pixel noise of the pilot-station lamp pool at most that of a 64-ray reference |
| **VQ-RTL-N2** | Light choice by importance: per pixel, resampled importance sampling over 8–16 candidate lights (flux / distance², cone) from a small light list, then 1–4 shadow rays. ReSTIR's first stage without reuse; spatial reuse later. | Night lighting | Every visible field and aircraft light contributes; cost per light measured |
| **VQ-RTL-N3** | LED strips and neon: a proxy area light per strip for illumination, the emissive mesh for reflections (L1). | Lighting track | RGB strip light on the grass with correct shadowing |

### 4.8 Top tier

| Step | Content | Done when |
| --- | --- | --- |
| **VQ-RTL-P1** | DLSS Ray Reconstruction as the Maximum-level denoiser on RTX cards (D4), in the NVIDIA module on Windows and Linux: called through NGX's Vulkan API directly (Streamline is Windows-only), in DLAA mode with equal input and output size (supported per NVIDIA's RR integration guide; driver 580+), preset D first and the DLSS 4.5 preset F after its cost is measured on the RTX 3060 Ti, replacing MSAA as the antialiasing while it is active, the propeller disc passed as the transparency overlay, fed albedo, normals, roughness, motion vectors, depth and specular hit distance. Adopted where it shows no ghosting behind a fast aircraft against L6. | Adopted with a record, or stopped with its reason |
| **VQ-RTL-P2** | Path-traced reference stills and replays: an accumulating mode for paused views using L1 hit shading, matched against the Cycles reference of V1. | Stills within the V1 reference gate |

### 4.9 Licensing and third-party components

The rules and evidence are in the [licensing record](../research/ray-tracing/2026-12-13-rtx-sdk-licensing.md). Owner: the packaging owner of the [Windows NVIDIA package](../../tools/graphics/native/README.md) with VQ.

| Step | Content | Done when |
| --- | --- | --- |
| **VQ-RTL-C1** | Licence separation in the documents: a third-party notice that lists every non-MIT component and excludes NVIDIA's from the MIT grant; [LICENSING.md](../../LICENSING.md) names it; each NVIDIA package carries NVIDIA's licence (the revision shipped with that SDK drop) and a first-run notice of its terms. Owner wording; counsel or NVIDIA confirmation for open points. | Notice and package contents reviewed by the owner |
| **VQ-RTL-C2** | The NVIDIA module: a build option of the lane (off by default) that fetches NRD, and later RTXDI or SHaRC, from NVIDIA's repositories at pinned commits, verifies their hashes and compiles them in, using Slang for HLSL-first code; no NVIDIA source or patch is committed. The Windows package moves from Streamline 2.11.1 to 2.14.16 (Vulkan Reflex through `VK_NV_low_latency2`). Default builds stay complete without it. Linux NVIDIA package beside the Windows one. | Default lane build byte-identical with the option off; module builds on Windows and Linux; licence receipts in each package |
| **VQ-RTL-C3** | Attribution and notice before any public NVIDIA package, including today's DLSS and Reflex package: NVIDIA marks on the splash screen, about box and credits for DLSS and Reflex, and in credits for NRD and the other RTX SDKs, after NVIDIA's approval of mark use; the release notification through NVIDIA's form; optionally a message to `nvidia-rtx-license-questions@nvidia.com` describing the separation model. | Attribution visible in the package; notification and any answer recorded |
| **VQ-RTL-C4** | Scope statement: OpenRC is a recreational simulator, not for real-aircraft or certified training or real vehicle control (clause 4(f)); kept in the release notes of NVIDIA packages and the website FAQ. | Statement published with the first public NVIDIA package |

### 4.10 Toolbox

The [December 2026 survey](../research/ray-tracing/2026-12-13-toolbox-survey.md) lists every tool, SDK, extension and data set considered, with licences and verification status. What the steps above use:

| Area | Used | Steps |
| --- | --- | --- |
| Vulkan features | Position fetch; descriptor heap behind a capability check; opacity micromaps and Mega Geometry only as later fast paths; Shader Execution Reordering not on Ampere | H0, H2, H3, H5 |
| Denoising and indirect light | AMD FidelityFX 1.1.4 denoisers and Brixelizer GI (MIT); NVIDIA module: NRD, SHaRC, RTXDI, DLSS Ray Reconstruction | L5, L6, N2, P1, C2 |
| Shader porting | Slang | C2 |
| Profiling and debugging | Nsight Graphics GPU Trace and RT Inspector, RenderDoc, debug-utils labels, developer-only Aftermath | V2 |
| Evaluation | FLIP 1.7, ColorVideoVDP, Cycles, Mitsuba 3 | V1 |
| Material and albedo data | USGS splib07, physicallybased.info, Poly Haven and ambientCG (CC0) | V1, M1–M3 |
| Godot | 4.8 contact shadows, multi-bounce AO and fog in sky reflections; 4.7 clearcoat energy conservation and HDR output (Windows HDR on the Vulkan lane unverified) | A3, A4, M1, S2 |

Not used: frame generation, Reflex 2 Frame Warp, NRC, neural materials and textures, DLSS 5, AMD FSR Ray Regeneration (DX12 and RDNA 4 only), real-time Open Image Denoise. The survey gives the reasons.

## 5. Budgets

The Full High mode costs 0.34 ms (1080p) and 0.66 ms (4K) on the RTX 3090 today. Decided working budgets (D5), frozen after L1 and L2 are measured on our hosts (no published per-effect costs per GPU were found). A new **Maximum** quality level above High (D7) carries the top-tier terms:

| Hardware | Output | Level | Added GPU time, all ray-traced terms | Main spend |
| --- | --- | --- | --- | --- |
| RTX 3060 Ti | 1080p | High | ≤ 2.5 ms | Shadows, sky light (L2), lit reflections at 1 ray, lake |
| RTX 3090 | 1440p | Maximum | ≤ 4 ms | Adds L5 probes, L6 filter, 2–4 reflection rays |
| RTX 5090 | 4K | Maximum | ≤ 6 ms | Adds L7 per-pixel indirect light, 16 sky rays, DLSS RR where adopted |

Each step reports its own cost with paired interleaved runs (at least three rounds), as the VQ-RT records do. Off and the official engine stay unchanged in cost.

## 6. Verification

- Every step: the V1 views on both engines, the calibration scene, FLIP against its baseline and, for steps that change lighting, against the Cycles reference.
- Lane steps also keep the VQ-RT gates: F2 known-answer, `--rt=off` byte identity, validation layers clean, Linux and Windows rows.
- Steps that change shared shaders run the owning plan's checks and the parsed-GDScript and checked-runner rules in [AGENTS.md](../../AGENTS.md).
- Software checks, pilot acceptance and target-hardware performance are separate claims; each record says which it made.

## 7. Order

1. **V1**, **V2**, **A0**, then **A1** and **A2**: the largest visible gain for the least work, for every High flight.
2. **A3** and **M1** in parallel; **M2**, **M3** and **S3** handed to their owners. All A steps and M1 land before any L step, so lit hits and sky light are judged on the repaired inputs.
3. **H0**, **H1** → **L1** (lit hits with the table's albedo) → **L2** (sky light).
4. **H2**, **H3**, **H4** → **L3**, **L4**.
5. **L6** when an effect's grain needs it; **S1**, **N1** use it.
6. **L5**, **H5**, **S3**, **N2**, **N3**.
7. **L7**, **P1**, **P2**, **S4** last.

The first steps are independent of the lane and improve every High-profile flight, official engine included.

## 8. Risks and stop rules

- A3 and A2 change the calibrated daytime look that FW/TOD tests and readability metrics protect. Run them as paired candidates; do not merge without the owner's review of the captures.
- Lighting presentation sources carry companion hash pins; A1, A2, A3 and M1 trigger them. Regenerate with [`tools/companions/rebind.py`](../../tools/companions/rebind.py), never by hand.
- VRAM: everything this plan adds (H1–H3, L5 probes, L6 buffers) stays within the VQ-RT ceiling of 512 MiB for all tiers, and within 256 MiB on an 8 GiB card; stop and re-plan beyond it.
- A screen-space history that ghosts behind the aircraft is a stop: fall back to spatial-only.
- If L5 leaks light through thin walls, keep A2 + L2 and re-plan L5.

## 9. Decisions

Taken on 2026-12-13 by the lead under the owner's delegation ("take the decisions: the most robust, the most beautiful, the best"). Rationale and revisit conditions: [decision record](../decisions/graphics-policy.md#ray-traced-realism-adds-light).

| # | Decision |
| --- | --- |
| D1 | The constant ambient is replaced. Forward+ uses the engine's sky ambient over a cubemap that contains the lit field (A1, A2); traced sky light (L2) and probe bounce light (L5) build on it. A0 chooses the mechanism, not whether. Compatibility keeps its colour path. |
| D2 | AgX at every hour, tuned by the re-run L1b readability sweep; Khronos PBR Neutral is the fallback if no AgX setting keeps readability (A3). |
| D3 | History is allowed for indirect light: probe-space hysteresis (L5) and motion-gated history for static receivers (L6). Sun and lamp shadows of moving casters keep no history. |
| D4 | Denoising in two layers (revised the same day after the [licensing review](../research/ray-tracing/2026-12-13-rtx-sdk-licensing.md)). Open default on every GPU: own filters plus the MIT AMD FidelityFX 1.1.4 denoisers. NVIDIA module, optional, on Windows and Linux: NRD on any GPU and DLSS Ray Reconstruction (DLAA mode) on RTX cards as the Maximum-level denoiser; RTXDI and SHaRC where they beat our own code. NVIDIA code stays outside the MIT grant (C1–C4). |
| D5 | The section 5 budgets are the working targets; they are frozen after L1 and L2 are measured. |
| D6 | No switch to physical light units. Ratios are calibrated against the grey card and the measured sun-to-sky ratios; revisit when S3 lands, because its tables are in physical units. |
| D7 | A Maximum ray-tracing quality level is added above High for RTX 3090-class cards and faster. Automatic selection on the lane recommends it from measured cost; the player can always choose it. |
| D8 | The sky moves to a physically based model (S3) as the single source of sky, sun colour, ambient and haze, executed under the sky plan's gates. |
| D9 | Hit textures are 512² for aircraft and hero assets, 256² for scenery, inside the section 8 VRAM ceiling. |
