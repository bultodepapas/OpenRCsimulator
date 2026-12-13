# VQ-RTL-H2b and H3 · Textured reflected hits

13 December 2026 · [Plan](../../../plans/ray-traced-realism.md) · [Reproduction](../../../../research/performance/raytracing/realism/README.md#hit-attributes-and-albedo) · [Measurements](results.json)

Windows RTX 3090, 621.40, Vulkan Forward+ at 1920×1080. The Godot 4.8-beta2 engine used lane 0018 and the research chain through H3. Engine logs were clean. These runs did not request Khronos synchronization validation.

The eight committed hits cover unindexed, reordered indexed, UV-only edited and compressed surfaces. Normals and tangents vary at the three corners. Maximum errors were 0.000008 for barycentrics, 0.000065 for UV, 0.000044 for local normals and 0.000061 for local tangents. Both tangent signs matched exactly. Exchanging two weights in the UV oracle rejected all eight hits. Attribute edits retire only the affected stream while H2b is active.

All twelve H3 comparisons passed. Measured linear RGB divided by the packed-white control agreed with the product of decoded albedo and tint within 0.00118 per channel. The second target stayed stable. Coverage includes the repeat boundary, a uniquely coloured 1×1 mip, in-place upload, same-material exchange, override replacement, removal, restoration and disable.

This experiment samples one eligible texture per publication. The choice depends on scene order. Unrepresented materials keep the packed estimate. The seam check assumes linear filtering and repeat. A selected final mip does not establish the accuracy of the cone approximation at intermediate distances. Material arrays, other sampler modes, reflected normal maps, metal, coat and cutout visibility still need separate validation.
