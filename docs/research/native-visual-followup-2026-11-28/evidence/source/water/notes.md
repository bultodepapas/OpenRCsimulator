# Club lake

Source revision a46dc92c99e9ac8d7780548cb2d06139e6e3ce92. Source inspection and a CPU calculation from the shipped geometry. No native capture, visibility assessment or GPU timing was run for either finding.

## W5 · Exposed lake bank drops the field's cloud-shadow factor

The stock Club field removes its ground inside the bank polygon and places the basin in that opening. The basin's outer ring reproduces the field's turf and blends to soil nearer the water. The field and water use spatial cloud transmission for directional lighting. The basin shader never reads that field and its material is absent from the live cloud receiver list. For a controlled density of 0.8, the stock shadow strength of 0.22 and sun elevation above the fade threshold, directional light receives a factor of 0.824 on the field and 1 on the bank. This example is an input to a test, not a measured shade at a particular site.

- Construction: app/render/lake/lake_world.gd:60–82, app/render/lake/lake_terrain.gd:64–74.
- Material and selection: app/render/lake/bank.gdshader:38–54,99–115, app/render/atmosphere.gd:949–975.
- Reference receivers: app/render/ground.gdshader:313–325,394–397, app/render/lake/water.gdshader:234–246,261–274. Stock setting: app/spec.gd:56, app/render/shadow_settings.gd:15.
- Candidate: register the bank and reuse the same coordinate transform, selected tile and fallback, strength, and direct-only attenuation. Preserve the bank's current Burley and specular response when shade is zero. Wholesale reuse of the ground light function would change the bank's base lighting.
- Acceptance: with matched flat dry turf on both sides of the cut and a prescribed density, measure the normalized direct-only on/off ratio on either side in linear units. At density 0.8 and strength 0.22, target 0.824 (e.g. ±0.005 in the isolated readback) on both sides. Check Off and zero strength against the existing bank, direct-only versus ambient and local-light controls, wrap/drift continuity, shared tile lifecycle and the stock bank camera on each renderer.
- Primary source: https://docs.godotengine.org/en/latest/tutorials/shaders/shader_reference/spatial_shader.html#light-built-ins

## W6 · Wave displacement separates edges inside the baked water sheet

app/render/lake/lake_terrain.gd:146–188 refines each original shoreline triangle independently using its longest edge. A coarse edge can meet several smaller segments on its neighbor. app/render/lake/water.gdshader:126–133 computes wave height separately for every vertex, including those present on just one side of such an edge. At intermediate points the coarse side interpolates its two endpoint heights and the finer side can have a different height.

Private reproduction from the repository root: python tmp/native-visual-audit/phase2/water/water_edges.py. The script decodes the actual Zstandard Godot RSCC bake, verifies the array types and lengths and matches opposite-oriented collinear segment coverage on exact dyadic coordinates. It reads the baked shoreline fade, uses both waves from app/data/fields/lake.json, and surveys 960 simulation ticks (one 4 s repeat). See water_edges.json for the exact asset SHA, world coordinates, heights and time. There are 296 distinct hanging vertices across 264 coarse interior edges in the 19,008-triangle mesh. The largest sampled absolute gap is 6.85647 mm at tick 61. This is the computed vertical separation of geometry before projection; it does not measure a visible line on the display.

- Candidate: split only coarse incident faces at the existing fine-edge vertices during generation and triangulate the resulting face boundaries consistently. Keep the existing analytic displacements, shoreline and normals. Regenerate the default bake and source stamp through tools/ground/bake_lake_geometry.gd. Unexpected custom lake meshes must use the same builder.
- Acceptance: match every interior oriented edge to exactly one reverse after welding by position (outer silhouette separately); assert consistent winding, no degenerate faces and unchanged shoreline. Compare shared-edge height profiles throughout the wave cycle, target absolute difference < 1e-5 m against the double-precision oracle. Inspect close grazing motion over the supplied point on the native renderers before attributing a visible crack. Record triangle and vertex counts, GPU timing on target hardware only.
- Primary source: https://developer.nvidia.com/gpugems/gpugems2/part-i-geometric-complexity/chapter-7-adaptive-tessellation-subdivision-surfaces (section 7.1.6, Watertight Tessellation).
