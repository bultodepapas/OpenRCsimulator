# VQ-RTL-H5 · Alpha-tested ray candidates

[Plan](../../../plans/ray-traced-realism.md) · [Run](../../../../research/performance/raytracing/realism/README.md#alpha-scissor)

[Windows](shadow.json) tested the secondary sun shadow of a cutout on a reflected target. Fourteen checks passed. The lit linear red channel was 0.07449 and the shadowed channel was zero. Alpha 0.4 blocked at threshold 0.3 and passed at 0.6. Equality blocked. Forcing a distinct 1×1 mip, moving the UV, replacing image data, suppressing the ray mask and withdrawing the feature each selected the expected visibility. Removing the map reproduced the original hashed coverage window at 0.00208. A single narrow window need not reproduce the global coverage fraction.

[Uranio](nearest.json) used lane 0018 with the [L6a renderer](../VQ-RTL-L6a/README.md#viewport-interval) and H5. A front cutout alternated between the exact red rear window and an opaque white control. The independent white window remained unchanged. All nine nearest-hit checks passed alongside 12 residency, 27 diffuse and 33 emission and coverage checks with Khronos synchronization validation.

These 1080p Vulkan probes exercise stationary materials with explicit alpha scissor, unit tint alpha and an albedo texture. A screen-footprint estimate selects the mip. Anisotropic filtering, intermediate mips, moving foliage, custom discard shaders and transmission remain unqualified.
