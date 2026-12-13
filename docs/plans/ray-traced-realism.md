# Ray-traced realism (VQ-RTL)

- **Status:** planned 2026-12-13 after the owner asked why the game still looks cartoonish with ray tracing. The owner delegated the decisions and asked for the most robust and most beautiful option in each (section 14). Nothing is implemented yet.
- **Evidence:** [VQ-RTL-00 review](../research/ray-tracing/VQ-RTL-00/README.md) (code findings, research, official-against-Full captures) · [licensing record](../research/ray-tracing/2026-12-13-rtx-sdk-licensing.md) · [toolbox survey](../research/ray-tracing/2026-12-13-toolbox-survey.md).
- **Owner:** Visual quality (VQ) with the ray-tracing engine lane. Work on grass, ground, sky, lighting presentation and aircraft finishes runs under those plans' gates, named per step.
- **Relation:** [optional ray tracing (VQ-RT)](optional-ray-tracing.md) owns the lane, settings, admission and the delivered visibility tiers. This plan owns realism; it supersedes VQ-RT-R1, R2 and G1.
- **Step IDs:** `VQ-RTL-` plus a family letter: V verify, E engine, A light inputs, M materials, H hit data, L light transport, S shadows and sky, N night, P top tier, C licensing.

## 1. Diagnosis

Ray tracing today only removes light: it checks whether sun, lamps, sky and reflections are blocked. It never adds light, costs 0.34 ms on an RTX 3090 (about a tenth of a realistic budget) and changes 0.7–9.3 % of a frame's pixels. The cartoon look comes from what it multiplies:

| Cause | On screen | Fixed in |
| --- | --- | --- |
| Constant-colour ambient (`atmosphere.gd:379-393, 900-913`) | Every shade has the same flat bluish fill | Phase 1, then 3 and 5 |
| Sky cubemap shows haze below the horizon (`sky.gdshader:201`) | Paint and canopy reflect bright haze instead of the dark field: plastic | Phase 1 |
| Single-colour aircraft finishes (`ugly_stik_finish.gd:20-34`) | Toy-like airframes | Phase 1 |
| Lake probe, F0 4.5× too high, dark body colour | Black or flat grey water | Phase 1, then 3 |
| ACES by day; procedural Lambert ground | Neon, uniform grass; faint low-sun shadows | Phase 1 (tonemap), grass plan |
| Reflection hits are one flat colour per object (lane patch 0010) | Reflected objects look like colour patches | Phase 3 |

## 2. Principles

1. **Biggest return first.** Repair the inputs every renderer shares before tracing more rays; each later phase is judged on top of them.
2. **Ray tracing adds light.** New terms return radiance (lit hits, sky along free rays, bounce), not only visibility.
3. **Native first.** Everything new is C++ and GLSL in the engine lane, and the per-frame GDScript controller moves there. GDScript keeps settings, admission, UI and test orchestration; Python only offline tools. Godot is the host and a tool, not the place for hot code.
4. **Open core, optional NVIDIA module.** Every build is complete with open code. NVIDIA's RTX SDKs ship only in an optional module, outside the MIT grant (section 11).
5. **No ghosting on the aircraft.** Sun and lamp shadows of moving casters keep no history; indirect light may use world-space or motion-gated history.
6. **Measured.** Every step is judged on fixed views, a calibration scene and a path-traced reference, with its GPU and CPU cost.

## 3. Phases at a glance

| Phase | Goal | The player sees | Exit gate |
| --- | --- | --- | --- |
| 0. Measure | Baseline, tools, CPU cost of today's controller | Nothing | Baseline numbers and references recorded |
| 1. Repair the inputs | Shared light, materials, water, colour | Aircraft reflect the field, shade lit by sky and ground, real paint, a living lake, natural greens; **official engine included** | Calibration ordering holds; FLIP against the reference lower on the close-up; owner review of the captures |
| 2. Native foundation | Per-frame ray-tracing work in C++; surface data at hits | Nothing (same pictures, less CPU) | Byte-identical captures; main-thread cost ≤ 0.25 ms |
| 3. Ray tracing adds light | Lit, textured reflections; traced sky light; ray-traced lake | Real reflections in paint, canopy and lake; porches and undersides lit correctly | Reference FLIP lower on every targeted view; budget held |
| 4. Clean signal | Denoising pass, soft penumbrae, clean lamps; NVIDIA module | No grain; smooth high-aircraft shadows; DLSS Ray Reconstruction on RTX | Noise at most that of 64-ray references; no ghost behind a 30 m/s pass |
| 5. Bounce light, foliage, night | Probe GI, real leaf alpha, many lights | Bounce light on walls and under cover; leaf-shaped shadows; every lamp counts | No light leaks; foliage and night costs inside budget |
| 6. Top tier | Per-pixel GI, reference stills, light shafts | Best image on RTX 5090; photo-mode stills | Paired review gain over phase 5 |

Phases 0 and 1 need no engine-lane work and can start at once. The licensing track (section 11) runs in parallel and must finish before any NVIDIA package is published, including today's.

## 4. Phase 0: measure

| Step | Content | Done when |
| --- | --- | --- |
| **VQ-RTL-V1** | Realism views (run 24 set) on both engines with linear EXR beside PNG; a calibration scene (18 % grey card, virtual ColorChecker, white card in sun, in shade, face-down over grass, under the porch); Cycles reference of the calibration scene and the close-up with matched sun, sky, camera and exposure, Mitsuba 3 as a spectral cross-check; FLIP 1.7 on stills, ColorVideoVDP on short motion clips; albedo gates from USGS splib07 grass, soil and water spectra; a coverage matrix of renderer × profile × time-of-day mode × ambient and reflection source; pinned seeds and frame index. | Script and references under `research/performance/raytracing/realism/`; baseline numbers recorded |
| **VQ-RTL-V2** | Tooling on the Windows RTX 3090 and the Linux host (none installed today): Nsight Graphics 2026.4, RenderDoc, Vulkan SDK, Slang; debug-utils labels on every lane pass; scripted GPU Trace with `ngfx-capture`; a developer-only Nsight Aftermath build for device loss, never shipped. | One labelled GPU Trace per host with per-pass costs |
| **VQ-RTL-E1** | Main-thread cost of the GDScript controller per phase (pre-draw, light selection, `mark_all`, cloth stand-ins, static reconcile), noon and night, RTX 3090 and 3060 Ti, paired against `--rt=off`. | Per-phase CPU costs recorded |

**Gates used from here on.** Lighting: open-ground shade 15–25 % of sunlit luminance at noon, scene-referred; ordering lit > up-facing shade > wall shade > underside. Reference: a step that targets a view lowers its mean FLIP against the Cycles reference. Regression: every other view stays within 1.05 × its noise floor (two seeds). Grass-albedo targets stay provisional until checked against the spectra.

## 5. Phase 1: repair the inputs

Largest gain for the least work; both renderers; no new ray tracing.

**1a. Light: what the shade and the reflections see**

| Step | Content | Owner gate | Done when |
| --- | --- | --- | --- |
| **VQ-RTL-A0** | Two-day probe, no merge: on the V1 views compare (a) today's constant ambient, (b) `AMBIENT_SOURCE_SKY` on Forward+ High, (c) (b) with a temporary lit-ground lower hemisphere in the cubemap. | — | Record with captures and card ratios; it fixes A1/A2's mechanism |
| **VQ-RTL-A1** | Lit ground below the horizon in the radiance cubemap only (`AT_CUBEMAP_PASS`: mean grass albedo × (sun + sky) / π, fading into haze at the horizon; background pass and solar disc unchanged), plus horizon occlusion of specular (`h = min(1 + R·N, 1)`, × h²). | [Sun](sun.md), [sky](sky-clouds-weather.md); companion pins via [`rebind.py`](../../tools/companions/rebind.py) | Aircraft region FLIP lower in the close-up; background pixel-identical |
| **VQ-RTL-A2** | Engine sky ambient for Forward+ (`AMBIENT_SOURCE_SKY` reads the cubemap per normal, so A1 gives ground bounce natively), energy calibrated on the cards; Compatibility keeps its colour path; the official-engine composite reads the applied ambient instead of the fixed 0.77. A native spherical-harmonic patch only if A0 shows the cubemap route fails. | FW/TOD tests; [shadows](shadows.md) S05; companion pins | Ordering and shade ratio inside the gate at noon, 25° and 6° sun |

**1b. Surfaces**

| Step | Content | Owner gate | Done when |
| --- | --- | --- | --- |
| **VQ-RTL-M1** | Aircraft finishes from measured values (physicallybased.info): film F0 0.04, roughness 0.12–0.22 with ±0.03–0.05 variation; clearcoat on painted glass-fibre; chrome spinner metallic 1, roughness 0.05–0.1; aluminium F0 (0.91, 0.92, 0.92); canopy F0 0.04 with thin transmission; specular anti-aliasing; wear and exhaust grime. Stik first, then one other family. | [Aircraft contract](../AIRCRAFT_CONTRACT.md); `openrc-skins`; [advanced graphics](advanced-graphics.md) | Airframe FLIP lower in the close-up; no specular flicker in a 20/50/100 m pass |
| **VQ-RTL-M3** | Lake. Repair first: it renders black on the official engine even in the morning ([run 24](../research/ray-tracing/VQ-RTL-00/README.md#captures-run-24)); find the cause in the probe capture and refresh, and keep the probe as fallback when the planar mode zeroes its mask. Then water: F0 0.02 with exact Fresnel, roughness from wind (slope variance 0.001–0.003 calm, 0.013 at 2 m/s, 0.029 at 5 m/s), 2–3 detail normal maps on the simulation clock, body colour `(1−F) × sky irradiance × 2–5 % scatter albedo`, Beer–Lambert absorption. | Lake owner (L/SC) | No black water at sunset or morning in either renderer |

**1c. Colour**

| Step | Content | Owner gate | Done when |
| --- | --- | --- | --- |
| **VQ-RTL-A3** | AgX at every hour (one curve, no colour step), white and contrast chosen by re-running the L1b readability sweep that chose Day ACES ([`sky_state.gd:78`](../../app/render/world/sky_state.gd)) over white 6–16 and contrast 1.0–1.25, scored also by grass and sky hue against a photograph of a mown field with a grey card; glow in Mix mode (0.03–0.08). Fallback: Khronos PBR Neutral in the engine's tonemap shader (lane, C++/GLSL). | FW/TOD readability tests; [Day calibration](../decisions/presentation.md#solar-glare-and-day-calibration) | Readability not worse than ACES; hues closer to the photograph |

**Handed to their owners** (this plan consumes the result): **M2** ground and grass, under the [grass plan](grass-quality.md) matte-first rule and the [ground surface plan](ground-surface-realism.md): albedo re-graded toward measured lawn, macro variation and photo detail beyond 65 m, stochastic tiling, mowing stripes as blade lean, the low-sun canopy response ([S8 proposal](../research/ray-tracing/VQ-RT-S8/README.md#proposal-for-the-grass-plan-grazing-sun-canopy-response)). **M4** small scenery repairs: treeline sheen, foliage roughness maps, shaded window glass. **S3** physically based sky (Hillaire 2020 tables as the one source of sky, sun colour, ambient and haze; tables computed natively, the sky shader only samples them), under the sun and sky plans; limb darkening stays as [SUN-D2](sun.md).

## 6. Phase 2: native foundation

Same pictures, less CPU, and the data phase 3 needs. All C++ and GLSL in the lane.

| Step | Content | Done when |
| --- | --- | --- |
| **VQ-RTL-E2** | Native ray-tracing scene service beside the renderer: caster discovery, ownership marks, light roles and camera scoring, cloth stand-ins, static reconcile and budgets, with change tracking so an unchanged world costs nothing. GDScript keeps settings, admission and reasons and makes one call per world. Ported rule by rule against the GDScript reference, which is removed once the port matches. | Same TLAS, light list and captures on the run-24 views (byte-identical); main-thread cost ≤ 0.25 ms |
| **VQ-RTL-H0** | Probe: storage-buffer bindings and descriptor arrays in the lane's set; `VK_KHR_ray_tracing_position_fetch` and `VK_EXT_descriptor_heap` behind capability checks (both exposed on the RTX 3090, driver 621.40); memory headroom on the RTX 3060 Ti. | Binding layout for H1–H3 fixed |
| **VQ-RTL-H1** | Material table: one SSBO entry per traced surface (linear albedo, roughness, metallic, emission, flags, texture layer, UV transform), built by the engine from the materials it already holds and indexed by the instance custom index; today's packed caster colour becomes its default. | Known-answer probe reads every field; `--rt=off` identical; F2 90/90 |
| **VQ-RTL-H2** (stage 1) | Hit normals from position fetch (BLAS built with `ALLOW_DATA_ACCESS`), no buffers of our own; flat-normal fallback on devices without it. | Hit normals match raster normals in a probe |

## 7. Phase 3: ray tracing adds light

The core of the realism tier. Order inside the phase is by visible gain.

| Step | Content | Done when |
| --- | --- | --- |
| **VQ-RTL-L1** | Lit hits: every reflection hit gets `albedo × (sun · N·L · traced shadow ray + sky along N) + emission`, then haze by distance; the clearcoat lobe is included. | Reflected airframe parts lit and shadowed in the close-up |
| **VQ-RTL-L2** | Traced sky light replaces scalar occlusion: cosine-weighted rays (4/8/16 by level) return sky radiance from a low-mip cubemap when free and the lit hit (L1) when blocked; also gives a bent normal and specular occlusion; reach 10–20 m for porches and the space under parked aircraft. **A4:** SSAO stops darkening the same term; multi-bounce correction by albedo. | Ordering holds; a parked wing's underside lit green by the ground; no double darkening |
| **VQ-RTL-L3** | Wider reflections: roughness cut-off 0.25 → 0.4 with roughness-widened cones and a smooth blend to the cubemap; range from 2.5 m to the whole field for mirror-like surfaces; 1 ray stays the default. | Canopy and film reflect hangar, trees and sky; no added grain |
| **VQ-RTL-H2** (stage 2), **H3**, **H4** | Textures at hits: geometry pool of octahedral normals and half-precision UVs per BLAS geometry; texture array of albedo and roughness (512² aircraft and hero assets, 256² scenery, BC7 through Godot's layered importer, baked on the GPU), ray-cone mip selection; custom-shader proxies; the ground as a top-down albedo clipmap and as a reflector (coarse terrain BLAS or analytic height field). | Liveries and decals readable in reflections; undersides and lake show the field; VRAM within budget |
| **VQ-RTL-L4** | Ray-traced lake (replaces VQ-RT-R1): mirrored ray per water pixel from the water's roughness, lit hits, sky on a miss, analytic sun glint widened by the sun's radius and clamped; probe as fallback. | Trees, sky and aircraft in the lake; cost ≤ the planar path |

## 8. Phase 4: clean signal

| Step | Content | Done when |
| --- | --- | --- |
| **VQ-RTL-L6** | Native filter pass in the lane's Forward+ renderer (C++, not a script effect) after the depth and normal-roughness prepass: half-resolution sky and reflection rays with Owen-scrambled Sobol samples; open denoisers by default (AMD FidelityFX 1.1.4 shadow and reflection, MIT, plus our own à-trous filter guided by depth, normal and hit distance); bilateral upsample that keeps 4× MSAA edges; motion-gated history for static receivers only. Unlocks 2–4 reflection rays and stochastic glossy sampling. | Noise at most that of 64-ray references; no offset behind an aircraft passing at 30 m/s |
| **VQ-RTL-S1** | Penumbrae: a closest-hit ray to the disc centre gives the occluder distance and penumbra width (≈ 0.0046 × distance per side); remaining rays any-hit; Owen-scrambled Sobol; a filter sized by the penumbra for high aircraft. | 50 m and 300 m shadows without steps against a 256-ray reference |
| **VQ-RTL-N1** | Lamps without grain: real emitter shapes sampled with Owen-scrambled Sobol, rays by role (4 near, 1 far), filtered by L6. | Lamp-pool noise at most that of a 64-ray reference |
| **VQ-RTL-C2** | The NVIDIA module (off by default; section 11 rules): NRD fetched at a pinned commit, compiled in through Slang, replaces the open denoisers on any GPU; Linux NVIDIA package beside the Windows one; Windows package moves to Streamline 2.14.16. | Default build identical with the module off; module builds on both systems with licence receipts |
| **VQ-RTL-P1** | DLSS Ray Reconstruction as the Maximum-level denoiser on RTX cards: NGX Vulkan API directly, DLAA mode (input = output size; driver 580+), preset D, preset F after a cost check on the RTX 3060 Ti; it replaces MSAA while active; the propeller disc goes in as the transparency overlay. | Adopted where it shows no ghost behind a fast aircraft against L6, or stopped with the reason |

## 9. Phase 5: bounce light, foliage and night

| Step | Content | Done when |
| --- | --- | --- |
| **VQ-RTL-L5** | Probe GI (replaces VQ-RT-G1): cascaded irradiance probes around the pilot and the aircraft (16³ per cascade, 16–64 rays per probe, one cascade per frame), lit by L1 hits, previous volume for multi-bounce, probe-space hysteresis, feeding the ambient term with A2 as fallback. Open: our own probes (AMD GI-1.x and Brixelizer GI as references); module: SHaRC as the hit cache. First a lane probe that the volume can replace the engine's ambient. | Bounce light under the pavilion and on walls; no leaks in the calibration scene |
| **VQ-RTL-H5** | Real alpha for foliage and people in the candidate loop (UV from H2, alpha from H3), a stochastic per-ray threshold for partial coverage, green-tinted leaf transmission; opacity micromaps on RTX 40/50 as a fast path; Mega Geometry only if foliage dominates the cost. | Leaf-shaped shadows; foliage cost measured on the RTX 3060 Ti |
| **VQ-RTL-N2** | Light choice by importance: resampled importance sampling over 8–16 candidate lights per pixel, then 1–4 shadow rays (RTXDI in the module where it beats ours). | Every visible lamp contributes; cost per light measured |
| **VQ-RTL-N3** | LED strips and neon: a proxy area light per strip, the emissive mesh for reflections. | RGB strip light on the grass with correct shadowing |
| **VQ-RTL-S2** | Grass contact: a short screen-space contact ray (≤ 1 m) combined with the traced sun by minimum (grass stays out of the scene); re-check Godot 4.8's directional contact shadows first. | Grass reads as standing in the shadow edge |

## 10. Phase 6: top tier

**VQ-RTL-L7** per-pixel indirect light (one diffuse ray per pixel, probes as the secondary cache, filtered by L6; RTX 5090 Maximum). **VQ-RTL-P2** accumulating reference mode for paused views and replays, matched against the Cycles reference. **VQ-RTL-S4** light shafts through Godot volumetric fog with the sun's shadow at low density, ray-traced only if the shadow-map range fails. Each lands only with a paired review gain over phase 5 and inside the top-tier budget.

## 11. Licensing track

MIT allows NVIDIA's RTX SDKs beside our code; NVIDIA's licence forbids placing them under MIT or committing their source. Rules and evidence: [licensing record](../research/ray-tracing/2026-12-13-rtx-sdk-licensing.md). Owner: the [Windows NVIDIA package](../../tools/graphics/native/README.md) owner with VQ. Runs in parallel with every phase.

| Step | Content | Done when |
| --- | --- | --- |
| **VQ-RTL-C1** | A third-party notice that lists every non-MIT component and excludes NVIDIA's from the MIT grant, named in [LICENSING.md](../../LICENSING.md); each NVIDIA package carries NVIDIA's licence (the revision of that SDK drop) and a first-run notice. | Owner review of notice and package |
| **VQ-RTL-C3** | Before any NVIDIA package is public, today's DLSS and Reflex package included: NVIDIA marks on splash screen, about box and credits for DLSS and Reflex and in credits for the other RTX SDKs, after NVIDIA approves mark use; the release notification; optionally a question to `nvidia-rtx-license-questions@nvidia.com`. | Attribution visible; notification and answers recorded |
| **VQ-RTL-C4** | Scope statement: a recreational simulator, not for real-aircraft or certified training or real vehicle control; in NVIDIA package notes and the website FAQ. | Published with the first NVIDIA package |

C2, the module itself, is in phase 4.

## 12. Budgets and verification

Working budgets (D5), frozen after L1 and L2 are measured; Full High costs 0.34 ms (1080p) and 0.66 ms (4K) on the RTX 3090 today.

| Hardware | Output | Level | Added GPU time | Main spend |
| --- | --- | --- | --- | --- |
| RTX 3060 Ti | 1080p | High | ≤ 2.5 ms | Shadows, sky light, lit reflections at 1 ray, lake |
| RTX 3090 | 1440p | Maximum | ≤ 4 ms | Adds probes, filter pass, 2–4 reflection rays |
| RTX 5090 | 4K | Maximum | ≤ 6 ms | Adds per-pixel indirect light, 16 sky rays, Ray Reconstruction |

- Added main-thread CPU ≤ 0.25 ms per frame (VQ-RT gate). Added VRAM within the VQ-RT ceiling of 512 MiB, and 256 MiB on an 8 GiB card.
- Every step: V1 views on both engines, calibration scene, FLIP against its baseline and, for lighting changes, against the Cycles reference; paired interleaved cost runs (three rounds); GPU and CPU cost reported.
- Lane steps keep the VQ-RT gates: F2 known-answer, `--rt=off` byte identity, clean validation layers, Linux and Windows rows. Shared shaders run their owning plan's checks and the [AGENTS.md](../../AGENTS.md) GDScript rules.
- Software checks, pilot acceptance and target-hardware performance are separate claims; each record says which it made.

## 13. Risks and stop rules

- Phase 1 changes the calibrated daytime look that FW/TOD tests and readability metrics protect: paired candidates, owner review before merge.
- Lighting presentation sources carry companion hash pins (A1, A2, A3, M1): regenerate with [`rebind.py`](../../tools/companions/rebind.py), never by hand.
- VRAM over the ceiling: stop and re-plan phase 3 textures or phase 5 probes.
- Any history that ghosts behind the aircraft: back to spatial-only.
- Probe light leaks through thin walls: keep A2 + L2 and re-plan L5.
- The native port (E2) not matching the GDScript captures: keep GDScript until it does; never ship both paths active.

## 14. Decisions

Taken 2026-12-13 by the lead under the owner's delegation. Rationale and revisit conditions: [decision record](../decisions/graphics-policy.md#ray-traced-realism-adds-light).

| # | Decision |
| --- | --- |
| D1 | The constant ambient is replaced: engine sky ambient over a cubemap that contains the lit field (A1, A2), then traced sky light (L2) and probe GI (L5). A0 chooses the mechanism, not whether. Compatibility keeps its colour path. |
| D2 | AgX at every hour, tuned by the re-run L1b readability sweep; Khronos PBR Neutral as fallback (A3). |
| D3 | History only for indirect light: probe-space hysteresis (L5) and motion-gated history for static receivers (L6). |
| D4 | Denoising in two layers: open on every GPU (own filters, FidelityFX 1.1.4); NVIDIA module on Windows and Linux (NRD on any GPU, Ray Reconstruction in DLAA mode on RTX; RTXDI and SHaRC where they beat ours), outside the MIT grant. |
| D5 | Section 12 budgets are working targets, frozen after L1 and L2 are measured. |
| D6 | No physical light units now; calibrate ratios with the grey card. Revisit when S3 lands. |
| D7 | A Maximum ray-tracing level above High for RTX 3090-class cards and faster, recommended from measured cost. |
| D8 | The sky moves to a physically based model (S3) under the sky plan's gates. |
| D9 | Hit textures 512² for aircraft and hero assets, 256² for scenery. |
| D10 | Native first: new work in C++ and GLSL in the lane; the per-frame GDScript controller moves to a native service (E1, E2); Godot is the host and a tool. |

## 15. Toolbox

What the steps use, from the [December 2026 survey](../research/ray-tracing/2026-12-13-toolbox-survey.md), which also lists what was skipped and why (frame generation, Frame Warp, NRC, neural materials and textures, DLSS 5, FSR Ray Regeneration, real-time Open Image Denoise).

| Area | Used | Steps |
| --- | --- | --- |
| Vulkan | Position fetch; descriptor heap behind a capability check; opacity micromaps and Mega Geometry as later fast paths; no Shader Execution Reordering on Ampere | H0–H5 |
| Denoising and GI | FidelityFX 1.1.4 denoisers and Brixelizer GI (MIT); module: NRD, SHaRC, RTXDI, Ray Reconstruction | L5, L6, N2, P1, C2 |
| Shader porting | Slang | C2 |
| Profiling | Nsight Graphics, RenderDoc, debug-utils labels, developer-only Aftermath | V2 |
| Evaluation | FLIP 1.7, ColorVideoVDP, Cycles, Mitsuba 3 | V1 |
| Data | USGS splib07, physicallybased.info, Poly Haven and ambientCG (CC0) | V1, M1–M3 |
| Godot | 4.8 contact shadows, multi-bounce AO, fog in sky reflections; 4.7 clearcoat energy conservation and HDR output (Windows HDR on the Vulkan lane unverified) | A3, M1, L2, S2 |
