# VQ-RTL-00: why the ray-traced game still looks cartoonish — 13 December 2026

[Plan](../../../plans/ray-traced-realism.md) · [Optional ray tracing](../../../plans/optional-ray-tracing.md) · [S7 Full mode](../VQ-RT-S7/README.md) · [S8 day cycle](../VQ-RT-S8/README.md)

**Question (owner, 13 December 2026):** ray tracing is on but the game still looks cartoonish. Are we using it fully? What would make the sun, reflections, textures and shadows look realistic?

**Answer:** no. Ray tracing in the Full mode answers one question per term: *is this light blocked?* It removes sun, lamp, ambient and sky-reflection light where a caster is in the way, and adds nothing. It costs 0.34 ms at 1080p on the RTX 3090, about a tenth of a realistic ray-tracing budget for that card. The cartoon look comes from the light and the surfaces that this visibility multiplies, and ray tracing cannot repair those by tracing more visibility rays:

1. **Ambient light is one constant colour.** Every shadowed surface, up-facing, wall or underside, gets the same bluish fill. Real shade is lit by a blue sky from above and by warm-green ground bounce from below.
2. **Reflections show haze below the horizon.** The sky cubemap that glossy surfaces reflect in the High profile contains no ground, so the fuselage and wing undersides reflect bright horizon haze where the dark field should be. This is the main reason the paint looks like plastic.
3. **Reflected objects are flat colour patches.** Where a ray-traced reflection hits a caster, the hit is one colour per object, lit without texture, normal or shadow.
4. **The ground is a saturated procedural carpet.** Lambert-only lighting, no specular, photo detail only within 28–65 m, and ACES's per-channel curve pushes the greens toward neon.
5. **Aircraft materials are single colours** with one roughness and no clearcoat, maps or wear.
6. **The lake has no real reflection**: a cubemap probe captured once, a Fresnel about 4.5 times too strong for water, and a body colour that goes black at low sun.

The ray-tracing engine lane already has the hard parts in place: an engine-owned scene with 550 instances, inline queries in every lit fragment, 16 traced lights, coverage casters and validation-clean patches on Linux and Windows. What it lacks is **surface data at hits** (UVs, normals, textures, materials) and **light transport** (sky irradiance, bounce, lit reflections). Those are the plan.

## Method

- Code review of the lighting, environment, material, water and ray-tracing paths, and of lane patches 0001–0019 (four read-only audits plus the lead's own checks of the key lines).
- Sixteen web investigations by Sonnet helpers: reflections with hit shading, diffuse GI outdoors, sky ambient, denoisers, soft shadows and foliage, water, grass and terrain, tonemapping and units, Godot upstream, material data at hits, vehicle paint, night many-light, GPU budgets, sun and atmosphere, shipped hybrid pipelines, and evaluation methods. Each finding below names its source. Items a helper marked as recalled rather than read are labelled *(unverified)*.
- Fresh captures on the RTX 3090 (official engine against the lane's default Full High mode): [Captures](#captures-run-24).

## Code findings

Ranked by visual impact. Paths are under `app/` unless stated.

| # | Finding | Evidence |
| --- | --- | --- |
| 1 | Flights with a time-of-day world, or with the appearance profile, light all ambient with one colour: `AMBIENT_SOURCE_COLOR`, `k·(0.4·zenith + 0.6·haze)`, fitted to the legacy Compatibility look. No sky directionality, no ground bounce. | `render/atmosphere.gd:379-393, 900-913, 1086-1090`; `render/world/sky_state.gd:81-87, 329-331` |
| 2 | The sky shader clamps `EYEDIR.y` to 0, so the radiance cubemap shows horizon haze for the whole lower hemisphere. Every sky reflection in a flight with `REFLECTION_SOURCE_SKY` (the High profile) sees haze below the horizon. The cubemap keeps the original solar disc (line 335); limb darkening, moon and aureole are background-pass only, as the [sun plan](../../../plans/sun.md#2-model-what-is-implemented) records. | `render/sky.gdshader:4, 201-212, 335`; `render/atmosphere.gd:910`; `render/high_graphics_profile.gd:120` |
| 3 | Ray-traced reflection hits are a per-instance sRGB colour packed in the 24-bit custom index, lit by the ambient colour or the roughest sky mip plus a fixed `0.25·(1+facing·L)` sun share: no texture, normal or shadow. One ray, 2.5 m range, roughness below 0.25 only; the clearcoat lobe is excluded. | lane patches `0007` (l.144-262), `0010` (l.217-344); `render/ray_tracing/controller.gd:120-127` |
| 4 | Ray-traced ambient visibility is a scalar `ao = min(ao, vis)` on the constant ambient, over 1.5–5 m. A blocked ray adds nothing back (no bounce); SSAO and the traced term both darken the same light. | patch `0004` (l.112-201); `render/high_graphics_profile.gd:112-117` |
| 5 | The A2 composite on the official engine scales colour by a fixed sun-to-ambient ratio (`0.77` fitted once on the Club default sky). | `render/ray_tracing/shadow_composite.gd:116-126`; `render/atmosphere.gd:452-454` |
| 6 | The ground is procedural colour (`rough_grass_colour`, `club_turf`). The photo grass only modulates it (×0.7) within 28–65 m on a 1.4 m tile; beyond that there is no normal or roughness variation. Grass has `SPECULAR = 0` and a Lambert-only `light()`. Near-grass blades force an up normal. | `render/ground.gdshader:265-266, 339-362, 394-397`; `render/rc_ground_detail.gdshaderinc:13-21`; `render/near_grass.gdshader:67-95` |
| 7 | Tonemapper ACES by day (Godot's Hill/BakingLab per-channel fit), AgX only below −1° sun; exposure 0.6 from a readability sweep; white 1.0; no glow; no grading. | `render/world/sky_state.gd:76-79`; `spec.gd:38`; `render/atmosphere.gd:1068-1080` |
| 8 | Aircraft finishes are single-colour `StandardMaterial3D`s: the Stik skin is roughness 0.2, `metallic_specular` 0.5, no maps, no clearcoat ("artistic estimate"); Extra and P-51 default roughness 0.55. Some liveries lack normal or metallic maps. | `aircraft/ugly_stik_finish.gd:20-34`; `extra_300s_model.gd:25-33`; `p51d_model.gd:68-80` |
| 9 | The lake reflects a `ReflectionProbe` updated once (refreshed by a 1 mm nudge when the lighting signature changes). The water shader's `SPECULAR 0.76` gives F0 ≈ 0.092 (water is 0.020), roughness 0.22, two sine waves and no detail normals; at grazing view the albedo moves up to 76 % toward a dark depth tint. Planar reflection is opt-in, 720p half scale, and zeroes the probe's mask. | `render/lake/lake_terrain.gd:82-94`; `render/lake/lake_reflection.gd:33-42`; `render/lake/water.gdshader:41-59, 182-209`; `render/lake/lake_planar_reflection.gd:30, 88-142` |
| 10 | Sky: a two-colour analytic gradient plus lobes; fog is exponential with no aerial perspective, no height fog and no volumetrics. | `render/sky.gdshader:24-58`; `render/atmosphere.gd:1082-1085` |
| 11 | Foliage casts through a fixed per-triangle hash pattern at the leaf texture's mean coverage, the same every frame; foliage never shadows foliage. | patches `0015` (l.448-501), `0017` |
| 12 | No SSR, SSIL, SDFGI, VoxelGI or field reflection probe anywhere. Treeline `specular_disabled`; building windows unshaded quads. | source search; `render/treeline.gdshader:2`; `regional_window.gdshader:3` |

What is right: inline queries reach every receiver through the engine's light path, including `ground.gdshader` and `near_grass.gdshader`, whose `light()` reads `ATTENUATION`; the sun disc is sampled at its real 0.53°; caster ownership, bounds early-out, emission and coverage marks are sound; the lane costs ≤0.01 ms when idle; `--rt=off` stays byte-identical to the official engine.

The controller always passes frame index 0 (`controller.gd:763, 771`; the shader seeds its per-pixel hash with it, patch `0001` l.377), so every traced term uses a sample pattern that is fixed on screen. This follows the plan's rule to rotate only with a temporal provider ([§4.4](../../../plans/optional-ray-tracing.md#44-sampling)). It also means more rays are the only way to reduce noise today.

## External research

### Shipped hybrid renderers

- **Battlefield V (DICE)** shades reflection hits with the full material: about 3,000 auto-converted hit shaders per level, G-buffer payload, any-hit alpha for foliage, per-cell light lists at hits. Total 6.29 ms (intersect + material 1.98, lighting 0.46, filters about 2.7). Culling objects under 4° of angular size cut TLAS instances from 20,000 to 2,800 and build time from 64 to 1.15 ms with staggered refits. [GTC 2019 slides](https://developer.download.nvidia.com/video/gputechconf/gtc/2019/presentation/s91023-it-just-works-ray-traced-reflections-in-battlefield-v.pdf)
- **Metro Exodus Enhanced (4A)** shades GI and reflection hits with one average colour per object and no textures, lit by up to 256 analytic lights with the full BRDF, sun and sky; a DDGI-style probe grid feeds the previous frame for multi-bounce; reflections only on highly glossy surfaces, filling SSR gaps; RTGI made SSAO redundant. [4A technical dive](https://www.4a-games.com.mt/4a-dna/in-depth-technical-dive-into-metro-exodus-pc-enhanced-edition)
- **idTech 8 (Indiana Jones, Doom: The Dark Ages)**: cascaded 16³ irradiance volumes (6 cascades, 16–64 visibility rays per probe, one cascade per frame), hits shaded later from a hashed world radiance cache (25 cm cells, about 14 MB). About 1.7 ms in total on an RTX 4080 at 4K. [Sousa, SIGGRAPH 2025](https://www.advances.realtimerendering.com/s2025/content/SOUSA_SIGGRAPH_2025_Final.pdf)
- **Cyberpunk 2077**: Digital Foundry's largest gap between the raster/IBL path and path tracing was indirect light. [Summary](https://wccftech.com/cyberpunk-2077-rt-overdrive-mode-is-the-real-deal-says-digital-foundry-test)
- **Alan Wake 2**: one bounce plus AO at Medium, NRD replaced by DLSS Ray Reconstruction on RTX. [Remedy](https://remedygames.com/article/alan-wake-2-on-playstation-5-pro---behind-the-scenes)
- **Forza Motorsport**: RT reflections on paint and glass only. [GamingBolt](https://gamingbolt.com/forza-motorsport-graphics-analysis-a-new-visual-benchmark-for-racing-games). **MSFS 2024**: the fuselage uses a ClearCoat material; only RT shadows are confirmed. [SDK docs](https://docs.flightsimulator.com/msfs2024/html/3_Models_And_Textures/Modeling/Aircraft/Airframe/Liveries/Dynamic_Liveries.htm)

Pattern: every renderer that looks real **lights its hits** (sun with a shadow ray, sky, a light list) and replaces constant ambient with **traced or probed indirect light**. None ships visibility-only ray tracing as its realism tier.

### Indirect light and sky

- Clear-day incident light measured for Filament: noon sun 105 klx, sky 25 klx; 17:30 sun 81 klx, sky 9 klx. A realistic shadow on open ground is therefore 15–25 % of the sunlit luminance, about 2.3–2.7 stops, never near-black and never a flat 50 %. [Filament](https://google.github.io/filament/Filament.md.html)
- Diffuse IBL as 2–3 band spherical-harmonic irradiance, projected once per sky update. Same source.
- DDGI: world-space probes with visibility, hysteresis in probe space, no screen TAA needed. About 1 ms of diffuse GI on an RTX 2080 Ti (GTC figure, read through a summary). [Majercik 2019](https://cim.mcgill.ca/~derek/files/DDGI-lowres.pdf) · [scaling, 2021](https://research.nvidia.com/publication/2021-05_scaling-probe-based-real-time-dynamic-global-illumination-production)
- Bent normals and cone visibility on SH irradiance. [Klehm 2011](https://diglib.eg.org:443/xmlui/handle/10.2312/PE.VMV.VMV11.177-182) · [Activision HemiLighting](https://www.activision.com/cdn/research/HemiLighting-1.pdf)
- Multi-bounce AO (Jimenez 2016, GTAO); coefficients *(unverified)*. [Paper](https://www.activision.com/cdn/research/Practical_Real_Time_Strategies_for_Accurate_Indirect_Occlusion_NEW%20VERSION_COLOR.pdf)
- ReSTIR GI and AMD GI-1.0 (1.9–3.4 ms at 1080p on an RTX 3080) depend on screen-space temporal reuse. [ReSTIR GI](https://research.nvidia.com/publication/2021-06_restir-gi-path-resampling-real-time-path-tracing) · [GI-1.0](https://arxiv.org/abs/2310.19855)

### Material data at hits

- Ray queries expose instance custom index, geometry index, primitive index, barycentrics and the object-to-world matrix. [GLSL_EXT_ray_query](https://github.com/KhronosGroup/GLSL/blob/main/extensions/ext/GLSL_EXT_ray_query.txt)
- Without bindless textures (Godot's RenderingDevice has no descriptor arrays, per a 4.5.1 forum report *(unverified for the lane)*), the practical route is a material-table SSBO, a geometry pool of normals and UVs, and a `texture2DArray` of downscaled albedo and roughness. BC7 at 256² with mips is about 87 KB per layer *(estimate)*.
- Ray cones select the mip at a hit with one trilinear lookup. [Akenine-Möller et al. 2021, JCGT](https://jcgt.org/published/0010/01/01/paper.pdf) (public-domain Falcor `TexLODHelpers.slang`).
- Lumen: surface-cache reflections show black where the cache has no coverage; "hit lighting" evaluates the real material at higher cost. [Epic](https://dev.epicgames.com/documentation/unreal-engine/lumen-technical-details-in-unreal-engine)

### Denoising

- **NVIDIA NRD** (REBLUR, RELAX, SIGMA): on an RTX 4080 at 1440p, REBLUR 2.55 ms, RELAX 3.25 ms, SIGMA 0.40 ms; SIGMA can run without history. Licence: the NVIDIA RTX SDKs licence; usable in an MIT game as an optional, separately licensed module ([licensing record](../2026-12-13-rtx-sdk-licensing.md)). [NRD](https://github.com/NVIDIA-RTX/NRD)
- **AMD FidelityFX Denoiser** (shadows, reflections), MIT, Vulkan and GLSL, spatio-temporal. [GPUOpen](https://gpuopen.com/manuals/fidelityfx_sdk/techniques/denoiser/)
- **DLSS Ray Reconstruction** needs noisy colour, diffuse and specular albedo, normals, roughness, motion vectors, depth and specular hit distance; it replaces the upscaler and its own TAA. Its integration guide lists a DLAA mode without upscaling (input size = output size), Linux support and NGX's Vulkan API, with driver 580 or newer ([licensing record](../2026-12-13-rtx-sdk-licensing.md#capabilities-on-our-targets-vulkan-windows-and-linux)). [Streamline guide](https://raw.githubusercontent.com/NVIDIA-RTX/Streamline/main/docs/ProgrammingGuideDLSS_RR.md)
- Blue noise: NRD recommends Owen-scrambled Sobol for low sample counts; STBN helps most with a temporal filter. [STBN](https://research.nvidia.com/publication/2022-07_spatiotemporal-blue-noise-masks)
- Godot `CompositorEffect` exposes motion vectors and prepass normal-roughness; stages include `PRE_OPAQUE`. [Docs](https://docs.godotengine.org/en/latest/classes/class_compositoreffect.html)

### Shadows and foliage

- Penumbra width ≈ 0.0093 × occluder distance (sun 0.53°): 2 cm at 2 m, 2.8 m at 300 m. A 0.2 m chord loses its umbra beyond about 22 m, so a high aircraft's shadow is all penumbra, and 16 rays give 17 grey levels. *(geometry)*
- Indiana Jones: opacity micromaps cut the main trace from 7.90 to 3.58 ms on foliage; dynamic vegetation BLAS are refit, not rebuilt; compaction −41 % memory. [NVIDIA](https://developer.nvidia.com/blog/path-tracing-optimizations-in-indiana-jones-opacity-micromaps-and-compaction-of-dynamic-blass)
- Shadow of the Tomb Raider: any-hit alpha for foliage; translucent leaves pass two thirds of the light per layer. [GTC 2019](https://developer.download.nvidia.com/video/gputechconf/gtc/2019/presentation/s9984-shadows-of-the-tomb-raider-ray-tracing-deep-dive.pdf)

### Ground and grass

- Lawn visible-band albedo, linear: about R 0.04–0.06, G 0.10–0.15, B 0.02–0.04 *(recalled; verify against USGS GDS91 or ASTER before use)*; whole-sward broadband 0.2 includes near-infrared. Game grass is typically twice too green with a too-low R/G ratio. [USGS GDS91](https://pubs.usgs.gov/of/2003/ofr-03-395/DESCRIPT/V/lawn_grass_gds91.html)
- Stochastic, histogram-preserving tiling. [Heitz & Neyret 2018](https://hal.archives-ouvertes.fr/LJK/hal-01824773v1)
- Canopy hotspot (opposition effect), mowing stripes as blade lean (a BRDF effect, not a colour), low-sun sheen, backlit translucency. [NASA NTRS](https://ntrs.nasa.gov/api/citations/19970021464/downloads/19970021464.pdf)
- CC0 sources: [Poly Haven](https://polyhaven.com), [ambientCG](https://ambientcg.com).

### Water

- Water F0 = 0.0204; Schlick reflectance about 0.06 at 60°, 0.15 at 70°, 0.41 at 80°.
- Cox–Munk total slope variance ≈ 0.003 + 5.12·10⁻³·U *(coefficient recalled)*: 0.013 at 2 m/s, 0.029 at 5 m/s; a sheltered pond is closer to 0.001–0.003. [Guérin et al.](https://arxiv.org/pdf/2210.05456)
- Pure water absorption a(500 nm) = 0.0204 m⁻¹, a(630 nm) = 0.29 m⁻¹. [Pope & Fry](https://opg.optica.org/abstract.cfm?URI=ao-36-33-8699)
- BFV traces screen space first and falls back to rays; water needed more rays. Same slides as above.

### Tonemapping, exposure and units

- Godot's ACES is the Hill/BakingLab per-channel fit, which drives bright saturated colours to primaries. AgX defaults: contrast 1.25, white 16.29; the docs recommend white ≥ 6 for photoreal. [tonemap.glsl](https://raw.githubusercontent.com/godotengine/godot/master/servers/rendering/renderer_rd/shaders/effects/tonemap.glsl) · [Environment](https://docs.godotengine.org/en/latest/classes/class_environment.html)
- Hue-preserving alternatives: [Khronos PBR Neutral](https://github.com/KhronosGroup/ToneMapping/blob/main/PBR_Neutral/README.md), [Tony McMapface](https://github.com/h3r2tic/tony-mc-mapface) (MIT/Apache), the GT7 operator adopted by [BeamNG](https://documentation.beamng.com/modding/lighting/tonemapping/).
- Godot glow in Mix mode is energy-conserving; HDR output arrived in 4.7 and does not support ACES. [HDR output](https://docs.godotengine.org/en/stable/tutorials/rendering/hdr_output.html)

### Sun and atmosphere

- Hillaire 2020: transmittance, multiple-scattering, sky-view and aerial-perspective LUTs; one source for sky, sun colour and ambient. No Godot 4 implementation was found. [Paper](https://sebh.github.io/publications/egsr2020.pdf) · [reference code](https://github.com/sebh/UnrealEngineSkyAtmosphere)
- Solar limb darkening: the edge is about 30 % of the centre at 550 nm. [Limb darkening](https://en.wikipedia.org/wiki/Limb_darkening)
- Godot volumetric fog is froxel-based and shows shadow-mapped light shafts. [Docs](https://docs.godotengine.org/en/4.2/tutorials/3d/volumetric_fog.html)

### Night lights

- ReSTIR DI needs reuse. RTXDI is under the NVIDIA RTX SDKs licence (usable only in the optional NVIDIA module) and its samples are built on NVRHI; the algorithms (RIS over candidates, light trees) can also be written from the papers for the open build. [RTXDI](https://github.com/NVIDIA-RTX/RTXDI) · [Conty Estevez & Kulla 2018](https://fpsunflower.github.io/ckulla/data/many-lights-hpg2018.pdf)
- RTX Remix: emissive meshes are noisier than primitive lights; pair a primitive light with the emissive mesh. [Remix docs](https://docs.omniverse.nvidia.com/kit/docs/rtx_remix/latest/docs/howto/learning-lighting.html)

### Hardware and budgets

- Inline queries keep traversal state in registers; divergent hit shading in one shader hurts. SER helps ray-generation pipelines (now `VK_EXT_ray_tracing_invocation_reorder`), not pure inline queries. Opacity micromaps are hardware on Ada and Blackwell. [NVIDIA best practices](https://developer.nvidia.com/blog/best-practices-for-using-nvidia-rtx-ray-tracing-updated/)
- Relative RT throughput: RTX 4090 about 63 % ahead of the 3090; RTX 5090 about 26 % ahead of the 4090. [PCGH](https://www.pcgameshardware.de/Geforce-RTX-4090-Grafikkarte-279170/Tests/RTX-4090-vs-5090-vs-5080-1489086/3/)
- No published per-effect ms costs per GPU were found; budgets in the plan are inferences to calibrate on our hosts.

### Godot upstream

- `godot#99119` (RenderingDevice ray-tracing plumbing: acceleration structures and ray-tracing pipelines, no ray queries in Godot's shader compiler) merged into 4.7 on 2026-01-27. The lane is ahead of mainline for in-shader queries. [PR](https://github.com/godotengine/godot/pull/99119)
- NVIDIA's Godot fork (MIT, path tracer with DLSS RR) does not handle custom shader materials; reference only. [Repository](https://github.com/NVIDIA-RTX/godot/tree/nvidia-pt-dlss)
- HDDAGI (software GI replacing SDFGI) is an open PR. [godot#119869](https://github.com/godotengine/godot/pull/119869)
- `TimethyH/godot-raytrace` traces hybrid reflections from reconstructed depth (licence not stated). [Project](https://j111m.github.io/projects/Godot-Hardware-Raytracing/)

### Evaluation

- NVIDIA FLIP (LDR and HDR) for render-against-reference error maps. [FLIP](https://github.com/NVlabs/flip)
- A virtual ColorChecker and an 18 % grey card in a calibration scene check albedo and exposure; a path-traced reference (Cycles) must match sun, sky and exposure first. [ColorChecker](https://en.wikipedia.org/wiki/ColorChecker) · [Unreal path tracer as reference](https://dev.epicgames.com/documentation/en-us/unreal-engine/path-tracer-in-unreal-engine)

## Captures (run 24)

Windows, RTX 3090, 1920×1080, 4× MSAA, 13 December 2026. Official Godot `4.8.beta2` against the lane (patches 0001–0011, 0013–0018) on its default route, which resolved to Full High on the engine scene (16 sun rays, 4 ambient rays to 5 m, 1 specular ray; 52 frames submitted in the close-up). Runner `run_evidence24.ps1` on the workstation, 14 steps, all passed with no error lines.

![Official engine left, Full High right. Rows: close-up at noon, close-up at golden hour, chase in the morning, lake from 40 m in the morning, clubhouse in the afternoon, pilot's eye at noon](official-vs-full-run24-2026-12-13.jpg)

| View | Pixels changed by more than 8 levels, Full against official |
| --- | ---: |
| Close-up, noon | 2.4 % |
| Close-up, golden hour | 1.4 % |
| Chase, morning | 1.7 % |
| Lake from 40 m, morning | 3.2 % |
| Clubhouse, afternoon | 9.3 % |
| Pilot's eye, noon | 0.7 % |

What the frames show:

- Ray tracing changes little of the picture. The clear gain is local: porch and pavilion shade in the clubhouse view, a crisper and slightly darker aircraft shadow in the close-up.
- The shade is dark enough. In the noon close-up, display-space shade on grass is 0.22–0.28 of the sunlit grass per channel with Full (0.26–0.35 official), bluer than the sunlit grass. What reads as fake is that the fill has the same colour everywhere and the grass is one uniform yellow-green (mean display sRGB 113, 133, 70 at the pilot's eye in both engines).
- At golden hour both engines show a dark, muddy field with almost no visible shadow, as the [S8 review](../VQ-RT-S8/README.md) found.
- **The lake is black on the official engine in the morning**, not only at sunset. With Full it is a pale grey-blue with ripple bands and no visible reflection of the trees or sky. Repair before any lake work ([plan step M3](../../../plans/ray-traced-realism.md#5-phase-1-repair-the-inputs)).
- The aircraft's paint is a flat red with a white highlight; its underside does not show the dark ground.

These are display values after tonemapping. Scene-referred ratios need linear captures, which the plan's verification step V1 adds.
