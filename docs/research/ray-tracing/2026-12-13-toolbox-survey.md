# Ray-tracing toolbox survey — 13 December 2026

[Ray-traced realism plan](../../plans/optional-ray-tracing.md#7-verification) · [Licensing record](2026-12-13-rtx-sdk-licensing.md) · [VQ-RTL-00 review](VQ-RTL-00/README.md)

**Question (owner, 13 December 2026):** survey NVIDIA's current documentation, SDKs and technologies, and anything else available in December 2026 (libraries, tools, scripts, guides, data), and decide what the realism plan should use.

**Method:** eight Sonnet helpers, one topic each, about five searches each: the NVIDIA RTX Kit catalogue; NVIDIA developer tools and samples; Vulkan ray-tracing extensions; neural rendering and DLSS; material and texture tools and data; cross-vendor frameworks and tools; the Godot ecosystem; reference data and evaluation tools. The lead checked the decisive claims against primary sources: licence files from each repository, NVIDIA's Ray Reconstruction integration guide, and the extension list of the RTX 3090 workstation itself. Marks: **V** verified by the lead from a primary source or the device; **R** read from a primary page by a helper; **U** unverified.

## Extensions on our hardware

`vulkaninfo` on the RTX 3090 (Ampere), driver 621.40, Vulkan 1.4.357, 13 December 2026 (V):

| Extension | Exposed | Meaning for the plan |
| --- | --- | --- |
| `VK_KHR_ray_tracing_position_fetch` | Yes | A ray query returns the hit triangle's three object-space positions (`rayQueryGetIntersectionTriangleVertexPositionsEXT`), so hit normals need no vertex buffer. The BLAS must be built with `ALLOW_DATA_ACCESS` |
| `VK_EXT_descriptor_heap` (KHR version expected at the end of 2026, U) | Yes | Bindless textures at hits become possible on NVIDIA; the texture array stays the portable path |
| `VK_EXT_descriptor_buffer` | Yes | Older alternative to the heap |
| `VK_EXT_opacity_micromap`, `VK_KHR_opacity_micromap` | Yes | Exposed on Ampere; hardware acceleration is Ada and newer (U). Alpha in the candidate loop stays the baseline |
| `VK_EXT_ray_tracing_invocation_reorder` | Yes, but reordering hint `NONE` | Shader Execution Reordering does nothing on Ampere; it is useful only for a ray-generation or compute pass on RTX 40/50 |
| `VK_NV_cluster_acceleration_structure`, `VK_NV_partitioned_acceleration_structure` | Yes | RTX Mega Geometry runs on Ampere through the driver; NVIDIA-only |
| `VK_NV_cooperative_vector` | Yes | Neural shading; not needed |
| `VK_NV_low_latency2` | Yes | Reflex on Vulkan, including Linux (driver 615+, R) |
| `VK_KHR_shader_maximal_reconvergence`, `VK_KHR_ray_tracing_maintenance1` | Yes | Well-defined subgroup behaviour in traversal loops; acceleration-structure size queries |

The same query is owed on an AMD RDNA and an Intel Arc device; none is available to the project (gpuinfo.org has reports).

## Adopt

| Item | Licence | Use | Plan step | Source |
| --- | --- | --- | --- | --- |
| Position fetch | Vulkan (no SDK) | Hit normals and positions without vertex buffers | H2 | [Proposal](https://docs.vulkan.org/features/latest/features/proposals/VK_KHR_ray_tracing_position_fetch.html) (R), device (V) |
| AMD FidelityFX SDK 1.1.4: shadow and reflection denoisers, Brixelizer GI | MIT, with GLSL shader variants (V) | Open default denoisers; alternative GI | L6, L5 | [v1.1.4](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/tree/v1.1.4) |
| NRD, SHaRC (RTXGI 2), RTXDI | NVIDIA RTX SDKs licence (V) | NVIDIA module: denoising on any GPU, radiance cache, many lights | C2, L5, L6, N2 | [NRD](https://github.com/NVIDIA-RTX/NRD), [RTXGI](https://github.com/NVIDIA-RTX/RTXGI), [RTXDI](https://github.com/NVIDIA-RTX/RTXDI) |
| DLSS Ray Reconstruction | NVIDIA RTX SDKs licence | Top denoiser on RTX cards in DLAA mode; preset D is the documented one, preset F (DLSS 4.5) after an Ampere cost check (R/U); RR is then the antialiasing, so MSAA is off in that mode | P1 | [RR guide](https://github.com/NVIDIA/DLSS/blob/main/doc/DLSS-RR%20Integration%20Guide.pdf) (V), [Streamline RR guide](https://github.com/NVIDIA-RTX/Streamline/blob/main/docs/ProgrammingGuideDLSS_RR.md) (R) |
| Streamline 2.14.16 | MIT (V) | Upgrade from 2.11.1 for the Windows package: Vulkan Reflex through `VK_NV_low_latency2`, fixes (R) | P1, package | [Releases](https://github.com/NVIDIA-RTX/Streamline/releases) |
| Slang | Apache 2.0 with LLVM exception (R) | Offline compiler to bring HLSL-first code (NRD, RTXDI, AMD samples) to SPIR-V/GLSL; part of the Vulkan SDK | C2 | [Slang](https://github.com/shader-slang/slang) |
| Nsight Graphics 2026.4 | NVIDIA developer tool | GPU Trace per pass, RT Inspector with per-acceleration-structure VRAM, scripted capture with `ngfx` / `ngfx-capture`; Windows and Linux (driver 580.126+) | V2 | [2026.4 notes](https://developer.nvidia.com/nsight-graphics/getting-started/release-note-v2026.4) (R) |
| Vulkan debug-utils labels in lane passes | — | Readable passes in Nsight and RenderDoc | V2 | — |
| RenderDoc | MIT (U) | Raster, compute and filter passes; it captures ray queries but cannot debug ray tracing | V2 | [RenderDoc RT notes](https://renderdoc.org/docs/behind_scenes/raytracing.html) (R) |
| NVIDIA FLIP 1.7 | BSD-3 (R) | Image error against references; `pip install flip-evaluator` | V1 | [FLIP](https://github.com/NVlabs/flip) |
| ColorVideoVDP 0.5.7 | MIT (R) | Video metric for temporal artifacts: ghosting, shimmer, flicker in motion | V1, L6, P1 | [cvvdp](https://github.com/gfxdisp/ColorVideoVDP) |
| Mitsuba 3.9 | BSD-3 (U) | Spectral cross-check of the calibration scene beside Cycles | V1 | [Mitsuba 3](https://github.com/mitsuba-renderer/mitsuba3) |
| USGS spectral library splib07 | Public domain (R) | Measured grass, soil and water reflectance for albedo gates | V1, M2, M3 | [splib07](https://data.usgs.gov/datacatalog/data/USGS:5807a2a2e4b0841e59e3a18d) |
| physicallybased.info | Data CC0 (V) | Metal F0, IOR and colour values as JSON | M1, M3 | [API](https://github.com/AntonPalmqvist/physically-based-api) |
| Poly Haven, ambientCG | CC0 (Poly Haven R; ambientCG U) | Ground, grass, soil and concrete scans, with a provenance manifest | M2 | [Poly Haven](https://polyhaven.com/license) |
| Godot layered-texture importer (BPTC/BC7) | MIT | Texture array for hits without an extra tool | H3 | [Importer](https://docs.godotengine.org/en/stable/classes/class_resourceimporterlayeredtexture.html) |
| Godot 4.8 directional contact shadows, multi-bounce AO, fog in sky reflections; 4.7 clearcoat energy conservation | MIT | Small raster gains; contact shadows were left off at beta 1 for artifacts and need a re-check | A4, S2, M1 | [4.8](https://godotengine.org/releases/4.8/), [4.7](https://godotengine.org/releases/4.7/) (R) |

## Reference only

- **AMD Capsaicin** (MIT, D3D12 only): GI-1.x two-level radiance cache; algorithm reference for L5 and L7. [Capsaicin](https://github.com/GPUOpen-LibrariesAndSDKs/Capsaicin)
- **Falcor** (BSD-3, V): pass structure, ReSTIR PT; its bundled NVIDIA SDKs keep their own licences.
- **RTXPT**: reference path tracer; Windows only. **nvpro_core2** (Apache 2.0, R) and `vk_raytracing_tutorial_KHR`: acceleration-structure and ray-query examples.
- **kajiya** (Apache 2.0 or MIT; archived June 2026): irradiance cache; it adapted AMD's shadow denoiser.
- **MERL BRDFs** (research use only) and **ECOSTRESS** (terms unclear): numbers for comparison, never shipped.
- **Intel XeGTAO** (MIT, U), **Embree 4** (Apache 2.0, U): AO reference and CPU test oracles.

## Watch

- **Opacity micromaps:** worthwhile on RTX 40/50 for foliage once H5 works without them.
- **RTX Mega Geometry 2.0:** cluster acceleration structures, with a dense path-traced foliage preview at GDC 2026 (U). Exposed on our Ampere card; revisit for trees and hedges if H5 foliage cost dominates.
- **Shader Execution Reordering:** only for a separate ray-generation pass on RTX 40/50.
- **DLSS 4.5 Super Resolution models M and L, RR preset F:** opt-in after measuring the cost on the RTX 3060 Ti.
- **Descriptor heap, KHR version:** move the H3 bindings when it is ratified and AMD and Intel ship it.
- **Godot upstream:** RenderingDevice acceleration-structure classes are documented as experimental in 4.7 (R); compare with the lane before adopting.
- **HDR output (Godot 4.7):** Windows through D3D12, Linux through Wayland with Vulkan (R); the lane is Vulkan on Windows, so its HDR path there is unverified.

## Skip

- Multi Frame Generation and Dynamic MFG (RTX 50 only; frame generation is out of the ray-tracing plan's scope), Reflex 2 Frame Warp (not shipping; would fight the simulation clock), DLSS 5 (RTX 50, stylisation).
- NRC (experimental), Neural Materials and Neural Faces (unreleased), RTX Neural Shaders and Neural Texture Compression (VRAM is not our limit), RTXCR and linear swept spheres (no strand hair; RTX 50 hardware).
- AMD FSR Ray Regeneration and Radiance Caching (DX12, RDNA 4, Windows 11 only; no Vulkan), Intel Open Image Denoise for real time (no Vulkan backend; not temporally stable), Intel XeSS (an upscaler, no denoiser).
- Nsight Aftermath and Nsight Perf SDK as shipped components: their redistributable libraries carry NVIDIA's restrictions. Use them only in developer builds behind an option, never in a public package.

## Workstation tooling

The Windows RTX 3090 workstation has no Nsight Graphics, RenderDoc, Vulkan SDK or Slang installed (13 December 2026, V). Install all four there and on the Linux host. Keep the installers and caches on the scratch drive, following [scratch and caches](../../TOOLS.md#scratch-and-caches).
