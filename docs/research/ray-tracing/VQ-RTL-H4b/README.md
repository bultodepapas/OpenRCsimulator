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
stripes, wear, height LOD selection, thin features at transitions and moving-light cost remain open.

## Horizon crossing

[Results](sectors.json) · [Reproduce](../../../../research/performance/raytracing/realism/README.md#horizon-crossing)

Windows Forward+ Vulkan, 1920×1080, 4× MSAA. A level-of-detail split at 800 m separates the Club's disc and sixteen authored horizon sectors. The experiment admits the original sector meshes within their world bounds expanded by 160 m around the eye or aircraft. This covers the current 100 m ray reach plus margin. It keeps them on the terrain mask, outside sun visibility. The material clipmap remains centred on the eye.

At noon the Stik banked 35° across the eastern seam. At x = 795, 799, 800, 801 and 805 m the control missed 32,768 of 65,536 vertical terrain queries. Two more TLAS instances closed all those gaps. Both paths repeated their own 800 m image on return. Back at the origin both dropped to 564 instances and the images agreed. The very first control differed by one display level at 30 pixels. The first attempt at night lacked directional ownership and yielded no usable samples.

These are held poses. The test covers membership after builds settle. It does not establish first-draw continuity, far materials beyond the clipmap or cost under continuous movement. Both runs printed the existing OpVectorExtractDynamic notices.

## Moving across the seam

[Paired scans](crossing.json) · [Reproduce](../../../../research/performance/raytracing/realism/README.md#horizon-crossing)

Uranio, RTX 3060 Ti, 57-patch editor, 1080p 4× MSAA with Vulkan synchronization validation. After settling at x = 500 m the Stik advanced one metre per draw to 810 m and back, banked 35° at frozen noon. All 221 scans from 700 m through the turn and back to 700 m had consecutive TLAS generations. No pending builds were reported. Both arms exactly repeated all six paired PNGs on return.

| Sectors | Instances | Misses per 65,536 rays | Hits lacking an edge buffer |
| --- | ---: | ---: | ---: |
| Off | 403 | 32,768 | 0 |
| On | 405 | 0 | 32,768 |

The two sectors closed the gap but lacked the triangle data needed for lit hits. The source buffers occupied 16,777,184 bytes, leaving 32 bytes. Only one reflection-only instance qualified for lighting. Keep the packed colour fallback. The scan checks source handles against the same generation, before verifying atlas upload or material bindings. It starts after sector admission. These readbacks do not measure cost.
