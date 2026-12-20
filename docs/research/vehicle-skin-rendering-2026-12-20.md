# AAA vehicle finishes, visibility and mip filtering

20 December 2026 · VQ-02-SK0 and VQ-04a · Input revision `e4aa84974` plus the changes described here. [Skin plan](../plans/vehicle-skin-quality.md) · [Shadow plan](../plans/shadows.md)

**Three changes fit the current renderer.** Reject hidden shadow candidates before inspecting paint, use directional UV density to place graphics, and measure how much normal detail disappears in smaller mip levels. The first runs during geometry collection. The other two run during authoring. All preserve the source assets and physics. The studies below supply design principles. Their timings and renderer features do not establish performance in OpenRC.

## Applied changes

### Visibility before material work

[ProjectedShadow](../../app/render/projected_shadow.gd) collects shapes for a separate silhouette pass. Stop climbing a mesh's ancestors at the first hidden, excluded or ineligible rotor node. Inspect surfaces only for survivors. For repeated projected paint materials, classify their shared shader once during admission. Forget the result at the end of that walk. Material overrides on standard materials remain independent. A single accepted surface goes directly to Godot's native `get_faces()`. Mixed surfaces retain ordered filtering and may still need additional shader checks.

For N eligible single-surface instances of one opaque projected shader, the full collector previously scanned the shader text 2N times. It now scans once. This changes preparation work and preserves the submitted triangles. Keep scene traversal with the existing Godot builder and native mesh operations. A new C++ extension would still need to read the same scene objects.

A hidden rotor blade tagged for live blur still binds, but a hidden parent suppresses it. Keep field rules separate. Never discard a caster merely because it lies outside the pilot's view. An offscreen part can shadow visible ground. In a future spatial query, bound the receivers in light space, include the filter footprint and possible motion, and keep the candidate when bounds are uncertain. The [C++ sector test](../../native/render/shadows/core/sectors.cpp) already implements conservative decisions in the standalone lab.

### Measure the weakest direction

[Paint audit](../../tools/skins/paint_audit.py) constructs a 2×2 Jacobian J from orthonormal distances in the triangle plane (mm) to texture coordinates scaled by the actual image dimensions (texels). For singular values σ₁ ≥ σ₂, equivalent density is √|det J|, directional stretch is σ₁/σ₂, and the weakest sampling rate is σ₂. For J with rows (a,b) and (c,d), σ₁ = (hypot(a+d,c−b) + hypot(a−d,c+b))/2. Compute stretch as σ₁²/|det J|. A collapsed mapping has zero density and infinite stretch. Reject a requested material with no usable UV area. A mirrored island still needs an independent text-direction check.

Use the area-weighted tenth percentile of σ₂ to estimate the height that spans 20 texels in the weak direction. It is a screening value. Inspect the actual island and projected screen size. Two equal-length texture edges can conceal 7:1 stretch in a sheared triangle. Doubling both image dimensions doubles density but leaves this ratio unchanged.

| Source material | Image | Measured triangles | Median equivalent px/mm | Area over 3:1 |
| --- | --- | ---: | ---: | ---: |
| Avanti `paint_fuselage` | 4096² | 38,952 | 3.06 | 49.5% |
| Same UVs | 8192² | 38,952 | 6.12 | 49.5% |
| Extra 300 EP `Film_Deriva_Timon` | 2048×1024 | 7,422 | 4.90 | 4.1% |

The old edge ratio reported 12.3% for Avanti. The new calculation changes the measurement, leaving the model intact. For both models, form an independent reference with the two 3D edges as rows of P in mm and their 2D texel edges as rows of T. Compute `svd(pinv(P) @ T)` on each face above 0.001 mm². All 46,374 classifications matched at the two base sizes. The [regression tests](../../tools/skins/test_paint_audit.py) repeat the independent comparison on generated triangles and test order, reflection, collapse and unsupported mappings.

The [shared reader](../../tools/skins/build_vehicle_paints.py) now skips unmapped and unassigned surfaces before transforming normals. For the [kit materials](../../app/assets/skin-kit/models.json), compare its mapped arrays byte for byte to the input revision. HX-700 and Avanti matched on 2 and 18 primitives respectively. The old reader stopped on Extra's unassigned balsa primitive. Expanding the new indexed data for all 10 painted primitives matched the scene positions, normals and UVs from the [Extra generator](../../tools/skins/build_extra300ep_radiolink.py).

### Find normal maps worth a lighting trial

[Normal mip audit](../../tools/skins/normal_mip_audit.py) decodes RGB vectors, normalizes each input, then measures **1 − ‖mean(n)‖** over aligned square blocks. For unit inputs, more disagreement shortens the average. Renormalizing first at every mip would discard that signal. The probe reads the original artwork in strips. It excludes compression, shader normal scale, UV repetition, exposure and screen coverage.

| Source file | Mean loss at 2×2 | 4×4 | 8×8 | Worst block at 8×8 |
| --- | ---: | ---: | ---: | ---: |
| [Silver Ace](../../app/assets/vehicle-paints/ugly-stik/silver_ace_normal.png) | 0.000850 | 0.001388 | 0.001551 | 0.031922 |
| [Blackbird](../../app/assets/vehicle-paints/ugly-stik/blackbird_normal.png) | 0.000741 | 0.001194 | 0.001336 | 0.032943 |
| [Shared carbon](../../app/assets/vehicle-paints/shared/carbon_twill_normal.jpg) | 0.007485 | 0.015410 | 0.019931 | 0.142833 |

Compare the carbon weave first. Hold camera motion and sun angle fixed across two runs. In one disposable import, pair its roughness texture with the corresponding normal through [Godot's roughness filter](https://docs.godotengine.org/en/latest/tutorials/assets_pipeline/importing_images.html). Check subpixel sparkle, highlight width and lost weave at 1080p before any adoption. Keep independent UV scales and incompatible map pairs out. A larger value alone establishes neither shimmer nor a suitable roughness increment.

## Reproduce the observations

From the repository root, use the [pinned visual environment](../TOOLS.md) and the [skin tools](../../tools/skins/README.md#stock-vehicle-paints). These Bash commands read stock files only.

```sh
py=.tools/visual-venv/bin/python
jet=app/assets/aircraft/avanti-s-a200/avanti_s.glb
extra=app/assets/aircraft/extra-300-electric/extra-300-electric.glb
"$py" -B tools/skins/test_paint_audit.py
"$py" -B tools/skins/glb_inspect.py "$extra"
"$py" -B tools/skins/glb_inspect.py "$jet" --material canopy_glass
"$py" -B tools/skins/paint_audit.py "$jet" paint_fuselage 4096x4096
"$py" -B tools/skins/paint_audit.py "$jet" paint_fuselage 8192x8192
"$py" -B tools/skins/paint_audit.py "$extra" Film_Deriva_Timon 2048x1024
"$py" -B tools/skins/normal_mip_audit.py app/assets/vehicle-paints/{ugly-stik/{silver_ace,blackbird}_normal.png,shared/carbon_twill_normal.jpg}
```

The [checked runner](../tools/shared.md#one-godot-script) passed **992 checks** on the Linux development VM with Godot 4.8 beta 2 headless. Other work was in progress in the shared checkout.

| Test | Checks | Scope |
| --- | ---: | --- |
| [Projected shadows](../../app/tests/test_projected_shadow.gd) | 86 | Includes shader replacement, rotor ancestry and exclusions |
| [Vehicle cues](../../app/tests/test_vehicle_shadow_cue.gd) | 30 | Includes truck and multirotor |
| [Aircraft proxies](../../app/tests/test_aircraft_shadow_proxy.gd) | 444 | LOD and full collection |
| [Home geometry](../../app/tests/test_home_preview_geometry_cache.gd) | 70 | Geometry reuse |
| [Field shadows](../../app/tests/test_field_projected_shadows.gd) | 63 | Field collection and integration |
| [Ray tracing scene](../../app/tests/test_rt_engine_scene.gd) | 299 | Includes an intentional BLAS failure warning to test fallback |

Home and field logged scenery texture UID warnings for three parked car models and resolved the file by path. These tests establish software behavior only. For performance, use the [paired collector comparison](../../tools/shadows/README.md#paired-aircraft-collection-comparison) on a permitted host, then check complete workload time.

## Sources and transfer decisions

Each row pairs a published technique with an OpenRC decision. The transfer is ours. Companion code and research papers are listed separately from game production accounts.

### Call of Duty and Activision research

| Source | Published technique | Decision for OpenRC |
| --- | --- | --- |
| [Advanced Warfare · Real-world measurements](https://research.activision.com/publications/archives/real-world-measurements-for-call-of-dutyadvanced-warfare) | Measurements guided material and lighting choices. | Compare a real wheel, painted cowl and spinner under the same light. Record which values are artistic estimates. |
| [WWII · Reflectometer](https://research.activision.com/publications/2024/11/Reflectometer_Material_Capture) | Capture diffuse reflectance, smoothness and normal-incidence specular response independently. | A bright photo alone cannot justify a metallic canopy. Calibrate any future swatches before comparing materials. |
| [Infinite Warfare · Multilayer materials](https://research.activision.com/publications/archives/practical-multilayered-materials-in-call-of-dutyinfinite-warfare) | Compose a layered surface from simpler physical media in Forward+. | Separate substrate, printed color and protective coat. Bake static artwork and keep the coat adjustable. |
| [WWII · Material advances](https://research.activision.com/publications/archives/material-advances-in-call-of-dutywwii) | Use average normal length when filtering gloss. | Implemented the length-loss diagnostic above. Qualify any change to roughness filtering separately. |
| [Activision · Geometry pipeline](https://research.activision.com/publications/2021/09/geometry-rendering-pipeline-architecture) | Prepare unlike geometry sources for shared passes. Combine Forward+ and visibility techniques. | Share caster selection across builders. Preserve part transforms and transparent boundaries when batching. |
| [Infinite Warfare · Improved culling](https://research.activision.com/publications/archives/improved-culling-for-tiled-and-clustered-rendering-in-call-of-dutyinfinite-warfare) | Depth bins and conservative proxies narrow volumetric influence tests. | Use cheap necessary conditions first. Do not treat a light-volume test as proof an aircraft is hidden. |
| [Modern Warfare · Software variable rate shading](https://research.activision.com/publications/2020-09/software-based-variable-rate-shading-in-call-of-duty--modern-war) | Match shading density to image frequency. | Keep thin lettering, rotor tips and highlights at full fidelity. Test reducing smooth secondary details first. |
| [Black Ops Cold War · Terrain](https://research.activision.com/publications/2021/09/boots-on-the-ground--the-terrain-of-call-of-duty) | Virtual textures blend terrain layers within a frame and memory budget. | Start with independent part maps. Revisit page streaming only if measured working sets exceed available memory. |
| [Black Ops Cold War · Scalable shadows](https://research.activision.com/publications/2021/10/shadows-of-cold-war--a-scalable-approach-to-shadowing) | Allocate shadow resolution across lights within a bounded budget. | Preserve the ground contact cue on Low. Budget secondary light shadows separately. |
| [Modern Warfare · Ray-traced shadows](https://research.activision.com/publications/2020-10/raytraced-shadows-in-call-of-duty--modern-warfare) | Integrate area-light rays and noise removal alongside Forward+. | Keep ray tracing optional and reuse material identities. Include denoising and transparency in the cost. |
| [Activision · Sparse shadow trees](https://research.activision.com/publications/archives/sparse-shadow-trees) | Compress baked visibility for large outdoor scenes. | Limit any trial to fixed scenery. Flying models, moving sun and deflected controls invalidate static assumptions. |

### Other shipped games and studios

| Source | Published technique | Decision for OpenRC |
| --- | --- | --- |
| [Assassin’s Creed Unity and RedLynx · GPU-driven pipelines](https://advances.realtimerendering.com/s2015/aaltonenhaar_siggraph2015_combined_final_footer_220dpi.pdf) | Combine material batching with smaller independently culled clusters. | Reuse shared shader classification while retaining independent mesh visibility. Keep hinges and transparent panes separable. |
| [Horizon Zero Dawn · Decima visibility](https://www.guerrilla-games.com/read/decima-engine-visibility-in-horizon-zero-dawn) | Collect instance batches during visibility queries. | Use the accepted shadow list directly for single-surface meshes. Avoid a second classification. |
| [Horizon Zero Dawn · Procedural placement](https://www.guerrilla-games.com/read/gpu-based-procedural-placement-in-horizon-zero-dawn) | Populate the world around the player dynamically. | Separate scenery demand from the active vehicle. Never remove simulation geometry on a visual distance decision. |
| [Horizon Forbidden West · Deferred texturing](https://www.guerrilla-games.com/read/adventures-with-deferred-texturing-in-horizon-forbidden-west) | Classify visible foliage and cutouts before compute shading. | Apply visibility first in the CPU collector. A new GPU visibility buffer needs overdraw evidence and backend support. |
| [Killzone Shadow Fall · Lighting](https://www.guerrilla-games.com/read/lighting-killzone-shadow-fall) | Move physical properties into the asset pipeline. | Make roughness and metal boundaries reviewable alongside each part’s albedo. |
| [Decima · Lighting and AA](https://www.guerrilla-games.com/read/decima-engine-advances-in-lighting-and-aa) | Use approximate area lighting and distinct temporal reconstruction paths. | Compare edge stability at actual internal and output resolutions, especially on wheel spokes and lettering. |
| [Horizon Forbidden West · Nubis Evolved](https://www.guerrilla-games.com/read/nubis-evolved) | Fast motion and lighting changes stress temporal reconstruction. | Test rotating blade tips and glossy moving silhouettes in motion. Still images can miss ghosting. |
| [Horizon · Nubis³](https://www.guerrilla-games.com/read/nubis-cubed) | Compressed distance fields accelerate empty-space traversal through volumes. | Skip empty work only with a safe bound. Dense volumetric data is unjustified for thin glazing. |
| [Horizon Zero Dawn · Cloudscapes](https://www.guerrilla-games.com/read/the-real-time-volumetric-cloudscapes-of-horizon-zero-dawn) | Cloud appearance and lighting vary with time of day. | Check canopy reflections under the actual sky at midday and dusk. Avoid baking a fixed sun into paint. |
| [Assassin’s Creed Shadows · Technical Q&A](https://www.ubisoft.com/en-us/game/assassins-creed/news/4XbPPtFyQEtIMWrA9xVDmZ) | Combine presets, tunable individual settings and hardware fallbacks. | Allow independent skin overrides and preserve the portable gloss and tint path. |
| [Ghost of Tsushima · Real-Time Samurai Cinema](https://www.advances.realtimerendering.com/s2021/jpatry_advances2021/index.html) | Combine changing sky illumination with local transfer data. | Inspect the same material in open light and shelter shade. Keep local occlusion out of moving hinge seams. |
| [S.T.A.L.K.E.R. · Deferred shading](https://developer.nvidia.com/gpugems/gpugems2/part-ii-shading-lighting-and-shadows/chapter-9-deferred-shading-stalker) | Cull lights hierarchically, then mask affected pixels. | Reject hidden branches before consulting shaders. Portal partitioning has little value on an open flight line. |
| [Tabula Rasa · Deferred shading](https://developer.nvidia.com/gpugems/gpugems3/part-iii-rendering/chapter-19-deferred-shading-tabula-rasa) | Keep a forward path for translucent objects. | Keep glass, propeller discs and smoke out of assumptions made for opaque depth. |

### Papers and technical analysis

| Source | Published technique | Decision for OpenRC |
| --- | --- | --- |
| [Sander et al. · Texture Mapping Progressive Meshes](https://hhoppe.com/tmpm.pdf) | Characterize sampling with singular values of a texture mapping. | Adapted the Jacobian analysis to texels per millimetre and an area-weighted anisotropy test. |
| [JCGT · Stable geometric specular antialiasing](https://www.jcgt.org/published/0010/02/02/paper-lowres.pdf) | Projected normal distributions address filtering errors near edges and grazing angles. | Test rotating painted panels and grazing views before considering a custom specular filter. |
| [Decoupled sampling for graphics pipelines](https://research.nvidia.com/publication/decoupled-sampling-graphics-pipelines) | Vary the sampling rates of visibility and shading independently. | Keep silhouette coverage stable when reducing material work. Avoid a renderer rewrite. |
| [Intel · Masked software occlusion culling](https://www.intel.com/content/www/us/en/developer/articles/technical/masked-software-occlusion-culling.html) | Use a CPU visibility buffer to reject occluded objects. | Consider only for many overlapping opaque objects. Include CPU rasterization cost and conservative fallback. |

### GitHub implementations and specifications

| Source | Published technique | Decision for OpenRC |
| --- | --- | --- |
| [meshoptimizer](https://github.com/zeux/meshoptimizer) | Optimize indices and vertex fetch, and construct meshlets with bounds. | Trial offline on detached shadow proxies. Never weld away UV seams or alter live kit identities. |
| [Microsoft · Sampler feedback](https://github.com/microsoft/DirectX-Specs/blob/master/d3d/SamplerFeedback.md) | Record actual texture demand for streaming or shading. | Use as a design reference for telemetry. Direct3D-only features cannot be a portable dependency. |
| [Intel · MaskedOcclusionCulling code](https://github.com/GameTechDev/MaskedOcclusionCulling) | Reference implementation of masked depth tests. | Compare against full visibility on camera cuts. Never let translucent film serve as an opaque occluder. |
| [AMD · GeometryFX](https://github.com/GPUOpen-Effects/GeometryFX) | Compute filtering rejects unproductive clusters and triangles. | Compare saved work against dispatch and buffer costs before touching small vehicle meshes. |
| [Microsoft · MeshletCull shader](https://github.com/microsoft/DirectX-Graphics-Samples/blob/master/Samples/Desktop/D3D12MeshShaders/src/MeshletCull/MeshletAS.hlsl) | Test cluster spheres against the frustum and reject back-facing normal cones. | Only use reliable bounds and winding. Disable cone rejection for two-sided, mirrored or deforming surfaces unless proven safe. |
