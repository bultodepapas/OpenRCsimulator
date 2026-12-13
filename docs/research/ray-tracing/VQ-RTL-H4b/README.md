# VQ-RTL-H4b · Secondary terrain materials

With `OPENRC_RT_TERRAIN=clipmap` and `--rt=full --rt_realism=combined`,
the native hit shader uses the field owner's consolidated rectangles.
Only existing reflection-only ground hits qualify. The packed grass colour
remains the fallback. Keep the experiment disabled by default.

Three 64² levels at 0.5, 2 and 8 m store two-bit material classes. The
native owner reuses the grid until the layout, Club palette or centre
changes. The camera snaps to the coarsest cell. The grid occupies 3,084
bytes of spare H3 header per ground instance and takes no albedo slot.
The shader interpolates coverage between cells and across the outer
quarter of each level. Out-of-range footprints, missing layouts and a
full header keep rough grass. The secondary hit still receives light
once. The near mesh owns intersections and lake holes.

[Windows linear checks](terrain.json) use the actual ground shader on
a hidden L2 ceiling with a red tint for separation. Eleven checks passed,
including mown and runway precedence, empty grass, a coarse level,
out-of-range fallback and a 288 m camera cut. The cut explicitly calls
the same focus update as the live controller. The headless engine scene
test moves then frees a camera while the same ground remains marked.

[Club comparison](club.json) uses the Stik at 6 m on the RTX 3090.
Unset the variable for h4raw2 and select clipmap for both other arms.
8,634 pixels changed by up to six display levels. The two trial images
matched. All three had 564 TLAS instances, 166 lit and 38 textured.
These measurements do not establish physical colour accuracy. Fine
stripes, wear, height LOD beyond the near mesh, thin features at transitions,
banked flight across a field edge and moving-light cost remain open.
