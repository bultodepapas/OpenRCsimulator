# VQ-RTL-01 · Ray-traced realism audit

**13 December 2026** · [Implementation plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Audited revision](https://github.com/bultodepapas/OpenRCsimulator/tree/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6) · [Original plan](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/docs/plans/ray-traced-realism.md)

**Keep the hybrid renderer.** The first useful new ray is a shadow ray from a reflected surface. If a wing reflects a lit wall, sliding a blocker between the wall and the sun should darken the wall in the reflection while the wing itself stays lit. This isolates a visible gain that increasing the number of current visibility rays cannot produce.

The audit covered the [run 24 montage](../VQ-RTL-00/README.md#captures-run-24), [run 13 and the MT8 repair](../VQ-RT-S7/README.md), [day cycle](../VQ-RT-S8/README.md), [near-pilot coverage](../VQ-RT-S9/README.md), application sources and ordered patches. Engine references use the [lane pin](../../../../tools/graphics/raytracing/README.md). Run 24 used patches through 0018. The source tree also includes 0019. This record combines source inspection, external research and analytic tests. It adds no new render captures, pilot verdict, SDK qualification or hardware timings.

[Scene and geometry](geometry.md) · [Lighting and filtering](signals.md) · [Nine shipped games](games.md) · [Analytic and timing tools](../../../../research/performance/raytracing/realism/README.md)

## What changes the order

| Priority | Finding | Action and evidence required |
| --- | --- | --- |
| First | The official and Full lake images disagree. S7 attributes black water to capture timing. The shader also sends illuminated screen colour through a lighting calculation. | Save the frame sequence and isolate transmission. Resolve timing before making a material change. See [M3](../../../plans/optional-ray-tracing.md#phase-e--extend-coverage). |
| First | F2 can read the custom index after a miss. The compute comparison leaves returned barycentrics untested. | Fix the fixture and add a two-geometry UV oracle. Keep the runtime self-test separate. See [geometry §1](geometry.md#1-repair-the-oracle-before-h0). |
| First | The GPU already carries packed RGB, coverage and emitter information. The script path and engine path assign different meanings to indices. | Add a generation-matched lookup without repurposing existing fields. Prove it on a material swap and a rolled-back batch. |
| First | The engine already applies horizon attenuation. The official composite reads colour ambient dynamically. The 0.77 sky estimate covers just one branch. | Change only missing inputs. Run the four-way A0 test and compare cards after sky updates. |
| Before L2/L4 | Ambient reach is capped twice. The current shadow scene omits or substitutes surfaces needed by other rays. | Compare requested, admitted and effective ranges. Add ground first and explicitly test tree coverage. Proxies need a separate reflection verdict. |
| Before L3b | The proposed 0.40 cutoff re-admits known rim artifacts. The prepass cannot supply all requested inputs. | Prove guide availability, mixed-edge handling and a moving reflection on stationary paint before increasing roughness. |
| Before C2/P1 | The AMD shadow filter assumes a different input and reuses history. A full-frame temporal provider can affect final direct shadows. | Preserve a history-free direct route. Compare indirect filters independently. Record provider eligibility, memory and restoration. |
| Before Maximum | The earlier 0.34 ms is median frame evidence. Hero textures, histories and acceleration structures compete for the same memory. | Measure peak live bytes, paired GPU times and whole-process pacing. A cap applies to the combined configuration. |

## Capture controls

The [flight session](../../../../app/render/ray_tracing/flight_session.gd) accepts these app arguments after the engine's `--` separator. Hold the launch, camera and weather constant. Inspect effective state, per-term counters, scene generation and fallback reason before pairing any records.

| Run | Arguments or environment | Interpretation |
| --- | --- | --- |
| O | `--rt=off` | Use on each engine. Check lane startup queries both enabled and disabled. |
| A | `--rt=aircraft_shadows` | Composite on official, integrated path on lane. Never mix the two labels. |
| F | `--rt=full --rt_quality=high` | Only the lane is the Full reference. Check [profile values](../../../../app/render/ray_tracing/settings.gd) and active scene. |
| F minus one term | Append just one of `--rt_specular_hit=off`, `--rt_specular=0`, `--rt_ambient=0`, `--rt_lights=off`, `--rt_vegetation=off` | Hit colour off also disables reflected emitter contribution. Separate it with the emission probe. |
| Traversal and reconstruction | Append `--rt_debug_flags=1` or `--rt_debug_flags=2` independently | Compare bounds off or 2×2 sharing off. Patch 0018 changes direction sampling too. Freeze raw rays before attributing a difference to pooling. |
| Water | Leave `OPENRC_LAKE_REFLECTIONS` unset, then use `planar` on High | Verify actual activity with the [probe report](../../../../app/render/lake/lake_reflection.gd) and capture size. Requested mode alone is insufficient. |

Use the [guarded runner](../../../../research/performance/raytracing/README.md#guarded-runner) and host admission. The historical workstation runner is not required. Reuse [hit colour](../../../../research/performance/raytracing/r0b_hit_color_probe.gd), [ambient](../../../../research/performance/raytracing/o1_ambient_probe.gd), [emission](../../../../research/performance/raytracing/n3_emission_probe.gd), [foliage](../../../../research/performance/raytracing/m1_foliage_probe.gd) and [native light capacity](../../../../research/performance/raytracing/native_light_capacity.gd) probes. Do not infer a lit hit from the existence of a TLAS.

### First reviewable change sets

1. **V1e, V2.** Keep the F2 fragment miss sentinel at −1 for distance and custom index. Move both reads into the committed-triangle branch. Compare geometry ID, barycentrics and UVs on both triangles with primitive ID zero. Deliberately swap the UVs in a disposable copy and require failure. Add a counter for invalid lookups. Preserve the old test identities.
2. **H0, H1.** Publish a debug visualization of material, surface and stable generation. Reorder instances without changing the picture. Insert a rejected surface between two accepted ones. Prove the second one still resolves correctly. Keep the existing packed-colour image as the expected output.
3. **H2a, L1.** Add a neutral floor, two coloured faces at different orientations, a movable blocker and a separate emissive patch to the hit-colour probe. Output raw hit, light visibility and radiance. Compare sun-only, sky-only, emitter-only and all enabled. Distinguish a miss from a valid zero-radiance hit. Only then promote to the Stik.
4. **H4a, L2.** Match a flat green tile under the wing in raster, the ground proxy and a reference render. Replace it with grey at equal luminance. Require the underside chromaticity change without changing the sky-facing card. Remove the tile and verify a smooth return to A1. Repeat near the lake to catch a terrain proxy covering water.

## Implementation references

| Need | Primary source and use |
| --- | --- |
| Query semantics | [Khronos traversal](https://docs.vulkan.org/spec/latest/chapters/raytraversal.html), [GLSL ray queries](https://github.com/KhronosGroup/GLSL/blob/main/extensions/ext/GLSL_EXT_ray_query.txt) and [position fetch](https://docs.vulkan.org/refpages/latest/refpages/source/VK_KHR_ray_tracing_position_fetch.html). First accepted intersection can answer visibility. Complete traversal for nearest materials and distances. Position fetch supplies object-space vertices, without UVs or smooth normals. |
| Secondary origin | [NVIDIA’s secondary-ray offset analysis](https://developer.nvidia.com/blog/solving-self-intersection-artifacts-in-directx-raytracing/). Bound reconstruction and transform errors. Verify constants on the actual Vulkan path, including compressed geometry and thin touching surfaces. |
| Textured and glossy hits | [Ray cones](https://jcgt.org/published/0010/01/01/), [Heitz GGX sampling](https://jcgt.org/published/0007/04/01/) and [blue-noise masks](https://research.nvidia.com/publication/2022-07_spatiotemporal-blue-noise-masks). Test a grazing decal and roughness ramp. Keep mip footprint, material roughness and temporal sampling distinct. |
| Lighting environment | [Sky pass and invalidation](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/sky_shader.html), [environment controls](https://docs.godotengine.org/en/stable/classes/class_environment.html), [incremental filtering](https://docs.godotengine.org/en/stable/classes/class_sky.html), [Hillaire atmosphere](https://diglib.eg.org/items/8a3e5350-18b3-46bd-9274-3add5af88c75). Inspect the pinned renderer for actual pass order. Avoid per-frame uniform churn and feedback into sky generation. |
| Filtering | [FidelityFX 1.1.4 release](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/releases/tag/v1.1.4), [AMD filter assumptions](https://gpuopen.com/manuals/fidelityfx_sdk/techniques/denoiser/), [NRD](https://github.com/NVIDIA-RTX/NRD), [RR inputs](https://github.com/NVIDIA-RTX/Streamline/blob/main/docs/ProgrammingGuideDLSS_RR.md). Use the [signal contracts](signals.md) against each pinned version. Count the SDK's internal textures in addition to guides. |
| Profiling | [Vulkan labels](https://docs.vulkan.org/guide/latest/extensions/VK_EXT_debug_utils.html), [Nsight GPU Trace](https://docs.nvidia.com/nsight-graphics/UserGuide/gpu-trace-overview.html) and [capture CLI](https://docs.nvidia.com/nsight-graphics/UserGuide/graphics-capture-cli.html). Record tool version and saved configuration. Verify the current CLI on each host. Use RenderDoc for supported pass inspection and keep diagnostic builds separate. |
| Image tests | [FLIP](https://github.com/NVlabs/flip), [ColorVideoVDP](https://github.com/gfxdisp/ColorVideoVDP), [PBR Neutral](https://github.com/KhronosGroup/ToneMapping/blob/main/PBR_Neutral/README.md). Record display, exposure range, angular resolution and clip frame rate. Measure before and after reconstruction. |

## Reference assets

| Candidate | Intended use and exclusion |
| --- | --- |
| [Meadow](https://polyhaven.com/a/meadow) and [Cloud Layers](https://polyhaven.com/a/cloud_layers) HDRIs | Compare lower-hemisphere brightness and cloud contrast on a chrome ball. Rotate to match the sun. Mask the solar disc if adding a directional light. Keep these calibration-only. |
| [Sparse Grass](https://polyhaven.com/a/sparse_grass), [Grass Path 2](https://polyhaven.com/a/grass_path_2) and [Asphalt 04](https://polyhaven.com/a/asphalt_04) | Trial small linear roughness and colour crops at a recorded physical scale on worn margins and a hardstand. Do not paint bare dirt over mown turf. Compare with the existing surface maps under the same light. |
| [USGS GDS91](https://pubs.usgs.gov/of/2003/ofr-03-395/DESCRIPT/V/lawn_grass_gds91.html) and [version 7 data](https://www.usgs.gov/DATA/USGS-SPECTRAL-LIBRARY-VERSION-7-DATA) | Record the actual sample, illuminant and wavelengths. Integrate visible reflectance with D65 and observer functions, normalize by the reference white and convert XYZ to linear sRGB. Avoid treating one species or a near-IR average as a universal lawn target. |
| [Khronos EnvironmentTest](https://github.com/KhronosGroup/glTF-Sample-Assets/blob/main/Models/EnvironmentTest/README.md), [CompareClearcoat](https://github.com/KhronosGroup/glTF-Sample-Assets/blob/main/Models/CompareClearcoat/README.md) and [ClearCoatCarPaint](https://github.com/KhronosGroup/glTF-Sample-Assets/blob/main/Models/ClearCoatCarPaint/README.md) | Use isolated assets for environment orientation and coat attenuation. Inspect imported material fields before comparing. Preserve model-specific attribution and license terms. |
| [Cox–Munk reanalysis](https://arxiv.org/abs/2210.05456) | Use sea-slope trends to design calm and windy sensitivity tests. Measure the existing wave gradients before tuning the lake. |

[Poly Haven's asset licence](https://polyhaven.com/license) covers the original asset files. Keep site imagery and API access separate. Record author, URL, licence, SHA-256, crop, scale, colour space, normal convention and conversion command per adopted source. Trial [KTX tools](https://github.com/KhronosGroup/KTX-Software) for offline validation, then verify actual imported bytes against [Vulkan formats](https://docs.vulkan.org/spec/latest/chapters/formats.html). This audit adds links and procedures only. No external assets or SDK binaries are bundled.
