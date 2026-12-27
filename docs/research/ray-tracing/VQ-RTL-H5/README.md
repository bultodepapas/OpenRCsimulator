# VQ-RTL-H5 · Alpha-tested ray candidates

[Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Run](../../../../research/performance/raytracing/realism/README.md#alpha-scissor)

[Windows](shadow.json) tested the secondary sun shadow of a cutout on a reflected target. Fourteen checks passed. The lit linear red channel was 0.07449 and the shadowed channel was zero. Alpha 0.4 blocked at threshold 0.3 and passed at 0.6. Equality blocked. Forcing a distinct 1×1 mip, moving the UV, replacing image data, suppressing the ray mask and withdrawing the feature each selected the expected visibility. Removing the map reproduced the original hashed coverage window at 0.00208. A single narrow window need not reproduce the global coverage fraction.

[Uranio](nearest.json) used lane 0018 with the [L6a renderer](../VQ-RTL-L6a/README.md#viewport-interval) and H5. A front cutout alternated between the exact red rear window and an opaque white control. The independent white window remained unchanged. All nine nearest-hit checks passed alongside 12 residency, 27 diffuse and 33 emission and coverage checks with Khronos synchronization validation.

These 1080p Vulkan probes exercise stationary materials with explicit alpha scissor, unit tint alpha and an albedo texture. A screen-footprint estimate selects the mip. Anisotropic filtering, intermediate mips, moving foliage, custom discard shaders and transmission remain unqualified.

## Solid marks

[Solid and population trials](solid.json) retain mask 1 for solid-marked alpha cards even with all foliage ray types off. Windows passed eleven MultiMesh checks. Uranio passed nine checks with the actual population shader on a test card at rest. Alpha 0.2 passed through its default 0.3 threshold. Setting the threshold to 0.1 or raising alpha to 0.4 blocked the same sun ray. Turning off the texture restored the opaque result.

The first Club run exhausted the 16 MiB arena on earlier surfaces and published zero cutout maps. The revised opt-in trial limits other geometry to the first quarter of the arena. In the same pavilion view it published three maps for 21 instances with zero overflow. The cost is lower general hit coverage, from 168 to 101 lit instances. The 563-instance TLAS stayed intact. Both runs used the H5 Linux subset with the solid-mark and person changes. The pilot view faced 180° at −8° from 2.5 m at 08:00. Specular was disabled.

Two candidate PNGs matched exactly. Only 16 pixels changed against the control, by at most two RGB8 levels. This view confirms residency and repeatability. It gives little evidence of visible improvement. The population shader's vertex animation, cloth and individual tint are outside the rest-pose approximation. Do not combine this reservation with a general reflection quality preset.
