# Mown grass, clover and the verge

[Study and test results](field-study.md) · [Ground plan](../../plans/ground-surface-realism.md) · 12 December 2026

**Build one convincing runway edge first.** Include a mown strip, a worn crossing and a taller verge. Let the terrain material and the plants share the same map of those areas. From the pilot’s position the edge should help judge the flare. During a climb its shape and colour should survive the loss of individual blades. Add wind once that transition holds up, then test a visual bend where the vehicle provides a wheel position.

The species below form one illustrative temperate field. Match each actual site to local photographs. The experiments are proposals for OpenRC. No timings or visual results have been measured in the simulator.

## Plant shape and placement

### G01 · [Turfgrass Maintenance — Mowing](https://uthort.tennessee.edu/wp-content/uploads/sites/228/2023/11/W161-I.pdf)

Tom Samples and John Sorochan, University of Tennessee Extension, W161-I. The guide explains how shoots form near the base and leaves alternate on opposite sides. Its cool, humid Kentucky bluegrass example gives a mowing range of about 38–57 mm.

**OpenRC test.** Use a 45 mm cut in an offline turf study. Render the active strip as a material and reserve any trial geometry for the permitted verge. Group blades around short shoots, clip some tips bluntly and let a few younger leaves end below the cut. Compare against independent spikes beside a model wheel of known diameter. Reject a scale that makes the strip look like rough pasture. Actual field measurements take precedence.

### G02 · [Dutch white clover](https://extension.umn.edu/weeds/dutch-white-clover)

University of Minnesota Extension. White clover spreads in low mats, tolerates little traffic and has three rounded leaflets, often with pale crescents. A stalk carries a rounded cluster of white or pinkish flowers. The guide describes mats spreading roughly 0.3–0.6 m.

**OpenRC test.** Grow a few irregular colonies on the quieter verge, with more leaves than flower heads. Match the size of the colony even where individual flowers disappear. During a fast pan, replace unresolved heads with a slight change in the patch colour if white specks flicker.

### G03 · [Goosegrass](https://turf.purdue.edu/goosegrass/)

Purdue University Turfgrass Science. Goosegrass occurs on compacted or disturbed sites. It forms a low rosette with flattened, pale sheaths near the centre. This gives a worn edge a distinctive silhouette.

**OpenRC test.** Use the same wear signal to thin grass, reveal soil and place occasional flattened rosettes outside path clearance near the pits. Keep the most abraded patches bare. Switch the plants off. If the exposed soil moves or disappears, the terrain and vegetation disagree about the location of wear.

## Stable coverage from taxi to climb

### G04 · [Real-Time Grass (and Other Procedural Objects) on Terrain](https://jcgt.org/published/0004/01/02/paper.pdf)

Dimitris Papavasiliou, *Journal of Computer Graphics Techniques*, 2015. The paper varies plant detail and population separately. It also addresses a subtle failure on adaptive terrain by seeding at a consistent level of the terrain hierarchy as the visible mesh changes.

**OpenRC test.** Give each candidate root a permanent identifier derived from its world cell and local index. Sample the wear map at that position. Fly out and back with wind paused, then compare root identifiers and positions at the same view. Reject moving clumps, even if average density stays constant.

### G05 · [Procedural Grass in ‘Ghost of Tsushima’](https://gdcvault.com/play/1027033/)

Eric Wohllaib, Sucker Punch Productions, GDC 2021. The talk describes generating individual blades on the GPU and varying their appearance and motion across large fields. Its production setting supplies no frame budget for OpenRC.

**OpenRC test.** Compare individually varied blades with repeated tuft meshes at the same apparent coverage. Run the comparison at the pilot station and during a low pass. Keep individual blades only in views where they improve the edge silhouette enough to justify the added GPU time.

### G06 · [Procedural grass rendering](https://gpuopen.com/learn/mesh_shaders/mesh_shaders-procedural_grass_rendering/)

AMD GPUOpen, 2024. The example models a blade with a quadratic Bézier curve, derives normals from the tangent and adjusts the curve to limit stretching under wind. It uses eight vertices and six triangles per blade. Its distance transition gradually narrows the departing blade and widens the survivors.

**OpenRC test.** Compare two and three ribbon segments at the same root count. Try a modest cap on widening as density falls. Check for angular tips in close views and broad, flashing strips in a bank. The curve can be evaluated on a reusable instanced mesh without adopting AMD’s mesh shader pipeline.

### G07 · [Unity-Grass](https://github.com/cainrademan/Unity-Grass/blob/main/README.md)

cainrademan, GitHub. The author assigns shared height, lean and bend parameters to neighbouring blades through Voronoi cells. The write-up also describes blending distant blade normals toward the ground normal to reduce sparkling highlights. The author says the shader was created for a portfolio and was never intended for commercial use.

**OpenRC test.** Implement the grouping idea independently. Blend between neighbouring groups and retain small variations within each. Compare against the same blades with independent random parameters. Reject visible polygon boundaries from overhead. Test normal blending separately so it cannot hide a poor distribution.

### G08 · [Procedural Grass & Infinite Terrain Rendering](https://github.com/AntonBertelsen/ProceduralGrass/blob/main/README.md)

Anton Dalsgaard Bertelsen, GitHub. This OpenGL project orders its instances so the first quarter still covers the tile. Reducing the draw count leaves the buffer intact. It also describes a top-down texture for bending grass around objects.

**OpenRC test.** Order roots once so the first 25%, 50% and 100% each cover the tile evenly. Try the three counts on a disposable cell, then compare a root-preserving transition on approach. Preserve the existing fixed-pilot selection until a measured defect warrants a change. Inspect a steep descending turn for checkerboards or bands of exposed soil. Compare CPU time and buffer uploads with regenerating each tile.

## Light, motion and contact

### G09 · [Terra](https://github.com/spacejack/terra)

Mike Linkovich, GitHub. This WebGL demo computes normals from the animated orientation, darkens the lower part of each blade and uses a tinted response to light from behind. The author illustrates the risk of excessive specular highlights.

**OpenRC test.** Compare fixed and bending normals in low sunlight. Lower the root shading where wear has opened the canopy. Reject a dark fringe around the path or glints that distract from the aircraft. Measure the cost of updating normals with the same number of visible blades.

### G10 · [Shading Models in Unreal Engine — Two Sided Foliage](https://dev.epicgames.com/documentation/en-us/unreal-engine/shading-models-in-unreal-engine)

Epic Games. The foliage model allows thin leaves to transmit light. A colour mask controls how much light passes through different parts, including veins and stems. The documentation shows how an opaque lighting model can leave undersides almost black.

**OpenRC test.** On broad clover leaves, compare a single transmission strength with a mask that passes less light through stems. Rotate the sun from front to back, then move the patch into shadow. Reject glowing shaded leaves. Drop the mask if its effect disappears at the closest ordinary pilot view.

### G11 · [Vegetation Procedural Animation and Shading in Crysis](https://developer.nvidia.com/gpugems/gpugems3/part-iii-rendering/chapter-16-vegetation-procedural-animation-and-shading-crysis)

Tiago Sousa, *GPU Gems 3*, chapter 16. The chapter separates whole-plant bending from leaf motion. It combines directional and local wind sources in world space and varies stiffness and phase.

**OpenRC test.** Use the render wind observation supplied by the activity. Keep the calm pose when that observation is unavailable. Drive the main bend from the observed wind, with less travel on cut grass than on tall stems. Add faint, staggered tip motion. Run calm, steady crosswind and reversal cases. Verify the mean lean against a known downwind vector. Reject sliding roots or waves that travel with the camera.

### G12 · [Responsive Real-Time Grass Rendering for General 3D Scenes](https://www.cg.tuwien.ac.at/research/publications/2017/JAHRMANN-2017-RRTG/JAHRMANN-2017-RRTG-draft.pdf)

Klemens Jahrmann and Michael Wimmer, I3D 2017. The paper evaluates wind, gravity and contact per blade, uses spheres to approximate colliders and culls blades by visibility, orientation and distance. Its rolling-ball example illustrates temporary displacement.

**OpenRC test.** Use a truck with valid per-wheel observations. Begin with a visual bend confined to the swept contact path. Try a fixed pool of stamps first. Two contact endpoints can hide an airborne bounce. Sweep only with evidence of uninterrupted contact. Exercise a hidden bounce before comparing a local displacement texture. Keep historic wear in the authored field map. Skip live traces on fixed-wing routes without a qualified per-wheel position. Reject a trail that begins before touchdown, bridges an airborne bounce or changes the aircraft’s motion.

## How to judge the result

Replay the same taxi, low pass, landing and climb with the same seed, sun, exposure and resolution. Change one feature at a time. Save a ground-level crop beside the wheel and a full pilot view at touchdown. Use the crop to diagnose scale and the full view to decide what earns its cost. Use the [grass gates](../../plans/grass-quality.md#acceptance-and-reproduction) for frame tails and counters. If extra detail is visible only in the diagnostic crop, reserve it for close inspection.
