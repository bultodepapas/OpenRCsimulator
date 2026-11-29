# LU-16-R3 — Club mountain crest and surface refinement

2026-11-28. The Club field uses a rotated, scaled Chingaza SRTM crop for its
visual backdrop. The reference image and the v0.4.0 Club capture show angular
breaks at the skyline. The `193 × 73` vertex grid samples the rotated source about
13 by 5.625 posts apart, while the original filter averages 5 × 5 posts.
That leaves narrow elevation features underfiltered, particularly along the north
axis of the rendered backdrop. The captured skyline also reflects the fixed
triangles and genuine ridges in the source.

## First investigation round

| Topic | Application |
| --- | --- |
| SRTM sampling | The one-arc-second grid posting is finer than the effective terrain resolution. Keep the retained crop and treat the output scale as an art choice. [NASA/USGS collection guide](https://lpdaac.usgs.gov/documents/179/SRTM_User_Guide_V3.pdf) |
| Resampling footprint | Match the filter to the output sample spacing. Compare the existing window with a rectangular window aligned to the rotated source. [GDAL resampling](https://gdal.org/en/stable/programs/gdalwarp.html) |
| Feature-preserving smoothing | Surface-normal filtering can retain drainage. A bounded correction derived from the source footprint serves this narrower case. [Lindsay et al.](https://www.mdpi.com/2072-4292/11/16/1926) |
| Adaptive triangulation | A maximum-error terrain mesh can spend more geometry at breaks. It would also revise chunk and settlement contracts. [Delatin](https://github.com/mapbox/delatin) |
| Godot indexed meshes | Retain the existing four static ArrayMesh surfaces. The refinement fits the current indexed topology. [ArrayMesh](https://docs.godotengine.org/en/stable/classes/class_arraymesh.html) |
| Mesh LOD | The R2 experiment observed divergent edge simplification across chunks. The current detail gain can be baked at the existing tessellation. [Godot mesh LOD](https://docs.godotengine.org/en/stable/tutorials/3d/mesh_lod.html), [R2 evidence](../LU-16-R2/README.md#why-automatic-lod-was-not-adopted) |
| Texture minification | Keep mipmapped anisotropic samples for the oblique distant surfaces and preserve the relative bandwidth of the relief and geometry. [NVIDIA graphics pipeline guidance](https://developer.nvidia.com/gpugems/gpugems/part-v-performance-and-practicalities/chapter-28-graphics-pipeline-performance) |
| Multidirectional relief | Oblique illumination exposes the directionality of landforms. Use it as review inspiration and retain live sun and haze in the game. [USGS, Robert Mark](https://pubs.usgs.gov/of/1992/of92-422/) |
| Chingaza landscape | The transition from humid high-Andean forest to páramo informs cool sheltered greens and drier olive uplands. [Parques Nacionales](https://www.parquesnacionales.gov.co/nuestros-parques/pnn-chingaza/) |
| Surface reference | The existing two CC0 photographs provide broken rock and grass variation through the established world-space projections. [Aerial Grass Rock](https://polyhaven.com/a/aerial_grass_rock), [Aerial Rocks 01](https://polyhaven.com/a/aerial_rocks_01) |

## Independent Terra Max investigation

| Topic | Application |
| --- | --- |
| Shape-preserving interpolation | PCHIP avoids overshoot along one axis. A silhouette improvement would need intermediate vertices and new settlement checks. [SciPy PCHIP](https://docs.scipy.org/doc/scipy/reference/generated/scipy.interpolate.PchipInterpolator.html) |
| Median filtering | Local median filters can reduce isolated elevations and can also erase narrow natural ridges. Community experience informed the question. [SciPy median filter](https://docs.scipy.org/doc/scipy/reference/generated/scipy.ndimage.median_filter.html), [Height map terrains discussion](https://www.reddit.com/r/gameenginedevs/comments/14s92as/height_map_terrains/) |
| Bilateral filtering | It favors neighbors at similar heights. That can preserve the very sharp features this pass needs to soften. [OpenCV filtering](https://docs.opencv.org/4.10.0/d4/d13/tutorial_py_filtering.html) |
| Terrain curvature | Landform classification and local curvature distinguish ribs from sheltered hollows. The existing habitat bake uses a compact concavity proxy. [GRASS slope/aspect](https://grass.osgeo.org/grass-stable/manuals/r.slope.aspect.html), [GRASS geomorphon](https://grass.osgeo.org/grass-stable/manuals/r.geomorphon.html) |
| Sky view factor | A baked visibility field can accentuate valleys. The settled design uses the existing cavity channel and live time-of-day lighting. [GRASS sky view](https://grass.osgeo.org/grass-stable/manuals/addons/r.skyview.html) |
| Border-locked simplification | Locking chunk edges could address later LOD seam work. It still requires transition and cost evidence. [meshoptimizer](https://github.com/zeux/meshoptimizer) |
| Native GPU terrain | Terrain3D uses concentric LOD geometry and GPU height displacement. Those mechanisms serve much larger dynamic terrains than this backdrop. [Terrain3D architecture](https://github.com/TokisanGames/Terrain3D/blob/main/doc/docs/system_architecture.md) |
| Offline erosion | A hydraulic erosion script can generate drainage. The retained SRTM already supplies real drainage patterns and keeps the original range identity. [Hydraulic erosion example](https://github.com/mustartt/hydraulic-erosion) |
| Texture repetition | Irregular tiling can reduce repetition at extra sampling cost. The current two photographs already use distinct angles and footprints. [NVIDIA texture bombing](https://developer.nvidia.com/gpugems/gpugems/part-iii-materials/chapter-20-texture-bombing) |
| Perceptual comparison | Differences can be localized with matched renders and a perceptual map. An intentionally changed skyline needs visual inspection alongside the measurements. [NVIDIA FLIP](https://github.com/NVlabs/flip) |

## Design and review

The Good Enemy review challenged a filter based solely on neighboring heights.
A continuous narrow ridge can evade such a filter, while a sloping shoulder can
trigger it. It also showed that a terrain point with more than 46 m of local
curvature differed by only 6.29 m under the wider source footprint. The final
filter compares both source windows, fades in with height and excess, and caps
vertex displacement at 24 m. Smooth interpolation of that correction over the
original fine samples keeps normals and the habitat masks consistent with the
new shape and retains the original fine relief.

The habitat bake separates exposed ribs from sheltered slopes. The material
keeps the existing four shader texture lookups, renderer color transform and
lighting behavior. Geometry stays at 27,648 triangles across four chunks. The
settlement bake updates the profile hash and preserves the twelve house and
foundation records byte for byte. The skyline still uses the existing mesh
edges for sun occlusion.

## Verification

Compared with baseline `d8f2b37db`, 2,005 of 14,089 vertices move. Only 549
move by 5 m or more. The RMS height difference is 2.25 m and the maximum is
24 m. All boundary heights match. Across bearings −40° to 40° in 0.05° steps,
the mesh-only north skyline changes by at most 0.296° at pilot height and
0.299° at 120 m. This measures the original triangle edges as seen from the
origin of the backdrop coordinate system.

Matched 1920 × 1080 captures used the production ridge builder, terrain shader,
and textures in an isolated fixture with fixed lighting and default material
haze. Godot 4.8.beta2 Compatibility rendered through Mesa llvmpipe in WSL2.
The greatest skyline movement was 7 px in the pilot view, 10 px in the oblique
view and 15 px in the detail view. Median movement was at most 1 px. Several
short peaks soften and the main ridgelines stay recognizable. Both builds drew
four chunks and 27,648 triangles in the pilot view, and three visible chunks
and 20,736 triangles in each of the other views. These are render counts from a
controlled fixture. GPU frame-time qualification requires a hardware run.

All three offline generator checks reproduced the tracked outputs on Windows
and Linux. The checked Godot 4.8.beta2 pool ran the candidate's horizon (48 checks),
landscape selection (49), world flow (26), sun occlusion (22), regional lighting
(201), staged-field parity (43), and field integration checks. Field integration
and regional lighting passed after correcting the requested completion markers
and rerunning on the same frozen candidate. The isolated render establishes the visual
comparison. The attempt to capture the complete field at 1080p timed out while
loading the copied project under WSL2.
