# Ray tracing: inputs for the next tiers — 11 December 2026

[Plan](../../plans/optional-ray-tracing.md) · [First plan inputs](2026-12-11-plan-inputs.md) · [P1 path-tracer look](VQ-RT-P1/README.md) · [S5 static world](VQ-RT-S5/README.md)

Three helper reviews on one day: a census of the game's rendering content, a web review of techniques for the next tiers, and a reading of the NVIDIA fork's acceleration-structure code. Helpers read sources and searched the web; nothing here was executed or measured. Items the lead checked against the source or a capture are marked **checked**; the rest is a helper's reading.

## 1. Content census

### Receivers

| Class | Shaders | Receives a term in the engine's light path |
| --- | --- | --- |
| Custom `light()` using `ATTENUATION` | Ground, near grass, countryside surface, ridge haze, lake water | Ground and grass yes (**checked**: the traced shadow shows on both in the E3 captures). Water unverified. |
| Stock lighting | Buildings, props, aircraft skins and paints, vegetation, people, gravel, roofs, vehicles | Expected yes; aircraft and barrier **checked** |
| Unshaded or self-lit | Lamp glows, LED strips, light sprites, windows, flames, stars, weather, lens effects, projected-shadow cues, sky | No, by design: they emit or overlay |
| Blended | Canopy glass, water, grime overlays | Transparent pass; canopy and water unverified |

- 93 spatial shader files under `app/`, plus shader strings built in scripts.
- 40 application files use screen-space derivatives and 15 shaders use `discard` (**checked** by search). These are the constructs that fail as hit shaders in the [P1 look](VQ-RT-P1/README.md).

### Night lights

| Light | Node | Notes |
| --- | --- | --- |
| Landing light | Spot light, one or two per aircraft | Traced since N1 |
| LED tape | Physical tape and diodes with halos, plus coloured spill: budgeted omni lights at the strips' midpoints ([FW-RGB-17D](../../plans/night-flight-lighting.md#physical-aircraft-leds-and-automatic-installation-fw-rgb-17)). One light per diode is ruled out there. | Spill lights are collected for tracing by node type; not yet captured |
| **Navigation lamps and strobes** | **Physical bulbs with halos, no light node** (**checked**: `aircraft_lights.gd` builds them with `bulb()`) | They are visible but light neither the airframe nor the ground, so there is nothing to trace |
| Field floods, veranda lamps, campfire | Spot and omni lights | Traced within 60 m since N1 |
| Helicopter, ground-vehicle, race-gate and crash-fire lights | Spot and omni lights | Outside the scanned owners; not traced |

- Game lights have shadows off; the lighting track gates an optional shadowed spill on the High level. Light passing through opaque parts is that track's open item 17D.1, with a leakage fixture already specified.
- The engine patch accepts 8 traced lights.

### Reflections today

- The lake uses a static reflection probe. The High profile adds a planar capture: a second full render of the main world each frame, including the aircraft.
- That planar view and the magnifier share the main world, so the engine-side traced terms apply in them. The composite seam's omission of those views does not carry over to the engine lane. Unverified by capture.
- No screen-space reflections, SDFGI or VoxelGI anywhere.
- Aircraft surfaces get only the sky and probe reflection. Canopy glass is alpha-blended and casts no shadow in any current path.

### Geometry classes

- People, parked vehicles, birds, flowers, hedges, tree lines, groves and near grass are MultiMesh batches (**checked** by search). The script-side registry refuses them all.
- Vegetation, flags, the windsock and people move vertices in the shader. A traced caster built from the rest pose would not match what is drawn.

## 2. Techniques

| Topic | Finding | Consequence |
| --- | --- | --- |
| Reflections with ray queries | Shipped route: the ray writes a visibility record (instance, triangle, barycentrics) and a resolve step shades it with material data. It needs vertex buffers readable at the hit and texture arrays or bindless textures. | Full hit shading waits for the engine-owned scene (E4) and a material table (M1). |
| Lake mirror | One mirrored ray per pixel is noise-free. No published comparison with a planar view was found. | Worth it only when vegetation is in the traced scene; otherwise the planar view must still render. Stays behind M2. |
| Alpha-tested vegetation | Candidate-hit loop with a texture sample is the baseline. Opacity micromaps accelerate it in hardware from the RTX 40 series; older RTX cards use a software mode. One report of driver hangs on an RTX 3090 Ti. A Khronos version of the extension shipped in 2026. | Measure the candidate loop first. Micromaps are an option for newer cards, not a base requirement. |
| Many lights | NVIDIA's RTXDI and similar resampling methods need a G-buffer and temporal reuse. No shipped example without temporal filtering was found. | Keep the current design: a few chosen lights, one to four rays each. Raise the count per cluster, not globally. |
| Denoisers | NRD and DLSS Ray Reconstruction need normal, roughness, depth and motion guides. A Forward+ renderer with MSAA has none of them. | No temporal denoiser. A spatial filter only if a tier proves noisy. |
| NVIDIA technologies | Usable now: DLSS, DLAA, Reflex (Windows lane). With engine work: opacity micromaps, NRD, Ray Reconstruction. Not applicable to this renderer: RTXDI, frame generation on Vulkan, neural radiance caching. | The top tier is more rays and more tiers on the same hybrid design, combined with DLSS on Windows. |

## 3. The fork's acceleration structures

- The fork builds one BLAS per mesh surface from the raster vertex and index buffers, without a copy, and caches it. Compressed positions are handled by folding the surface's bounds transform into the instance.
- MultiMesh: one BLAS instanced per item, or a merged BLAS baked by a compute shader for small batches.
- Skinned meshes: built from the skinning output buffer and refitted each frame. The refit call is a fork addition to the RD layer.
- The TLAS is rebuilt every frame per viewport.
- **The fork adds device-address and acceleration-structure usage flags to every mesh buffer whenever the device supports ray tracing.** That would break this lane's feature-off identity; the lane must gate the flags on its startup setting.
- The fork is MIT-licensed. Its memory counter is never incremented and it has no cap on builds per frame.

## 4. Decisions by the lead

| Decision | Reason |
| --- | --- |
| The caster scene moves into the engine: [VQ-RT-E4](../../plans/optional-ray-tracing.md#63-engine-lane-and-integrated-shadows). | People, vehicles and animated meshes cannot join through script. Owner direction: native code. |
| New step VQ-RT-N2: ray-traced shadows as the occlusion answer for the lighting track's leakage item 17D.1, and a first capture of the traced LED spill. | The traced term removes light passing through wings and fuselage without a shadow map per light. |
| Night lighting is audited for both renderers before any light is added. | Navigation lamps and strobes light nothing in either mode; whether they get real lights, and under which budget, belongs to the owning plans, not to ray tracing: see the [night light audit](../night-flight-lighting/night-light-audit-2026-12-11.md). |
| New step VQ-RT-R0: ray-traced specular occlusion on glossy surfaces. | It needs no material table: one ray along the reflection direction decides whether the sky reflection is blocked. Canopy, film and metal stop reflecting sky where the airframe or the ground is in the way. |
| Lake reflection (R1) stays behind vegetation (M2). | Without trees in the traced scene the planar view must still render, so the trace saves nothing. |
| Vegetation (M1, M2) waits for E4. | Alpha at a hit needs the raster vertex buffers and a texture table; wind displacement needs a decision of its own. |
| No path tracer, no temporal denoiser, no RTXDI. | They need shaders or buffers this renderer does not have. |

## Sources

Web sources named by the technique review: the Android developer story on Diablo Immortal's ray-query reflections, Arm's bindless-materials learning path, the Vulkan tutorial's reflection chapter, NVIDIA's Opacity Micro-Map SDK integration guide, the `VK_EXT_opacity_micromap` proposal, the `SPV_KHR_opacity_micromap` registry entry, NVIDIA's RTXDI integration guide, the MegaLights SIGGRAPH 2025 slides, Moreau et al. 2019 on many-light sampling, and the NRD repository. Fork source: `NVIDIA-RTX/godot` at `135dff3887a3d2ccf45cafbd9bdffa7b718e1e76`, `servers/rendering/renderer_rd/forward_clustered/render_raytracing.cpp` and `storage_rd/mesh_storage.cpp`. Several web findings rest on search summaries rather than full pages; licence texts of NRD, the micromap SDK and DLSS were not read.
