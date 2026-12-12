# Crops from the circuit to the furrow

[Study and test results](field-study.md) · [Ground plan](../../plans/ground-surface-realism.md) · 12 December 2026

**Optional art study after the Club comparison.** Try a fictional Boyacá highland field. Place a mown strip on a gentle bench beside pasture. Give the pilot three landmarks that work from either end of the circuit. A dogleg in a living fence marks the turn, a wedge of freshly ridged soil points toward the strip, and a small wood beside a drainage hollow frames the far end. Leave a gate aligned with the access track. A low camera following that track should encounter the same break the pilot saw from above. Any playable truck route needs independent terrain and contact admission.

Let the altitude change what the eye picks out. From above, a few dark tree lines should divide broad areas of soft pasture, open soil and dense crops. On approach, the exposed soil between young rows should narrow toward the adjoining mature plot. In a close art study, plants should follow the visible ridge and leaves should overlap. Keep any unqualified ridges outside playable areas. Keep the richest contrast around boundaries and entrances. A distant field of equally sharp green and brown stripes will shimmer as the aircraft banks.

The location is fictional. The field observations below constrain its appearance. The proposed scene, algorithms, budgets and checks are design experiments for the existing field renderer and offline toolchain. They require no live map service or geographic data at runtime.

## Colombian references

### F01 · [Landscape structure and live fences in Andes Colombian agrosystems — upper basin of the Cane-Iguaque River](https://pubmed.ncbi.nlm.nih.gov/20073343/)

**Evidence.** This study of the upper basin in Boyacá describes crops, pasture, remnant forest and living fences at 2,600–3,000 m. Living fences occupied only 4.6% of the studied landscape while contributing strongly to its structure.

**OpenRC experiment.** Store each shared boundary once. Assign selected connected sections a mix of low scrub and taller crowns, cut out gates before placing stems, then compare overhead views with and without those sections. Check whether a pilot can identify the return leg by the dogleg alone.

**Limit.** The 4.6% measures area in one study. It gives no reason to cover 4.6% of every perimeter or to enclose every plot. Dense, continuous tree walls would also obscure the model from a ground camera.

### F02 · [Modelo productivo de papa (Solanum tuberosum L.) de la variedad Tuquerreña para el departamento de Boyacá](https://repository.agrosavia.co/bitstream/20.500.12324/36714/6/Ver_documento_36714.pdf#page=61)

**Evidence.** AGROSAVIA reports about 0.40 m between plants and 0.80–1.00 m between rows in the system described on printed page 60. Table 8 describes emergence, lateral shoots, neighboring rows meeting, flowering and senescence.

**OpenRC experiment.** Start one Tuquerreña parcel at 0.90 m across rows and 0.40 m along them. Reuse the planting positions across four snapshots. Show bare ridges, isolated shoots, a closed canopy and yellowing foliage. As rows meet, reduce the visible soil fraction in the overhead material as well as in the nearby meshes.

**Cost.** A fully planted, flat hectare at that spacing contains about 27,800 planting positions before margins. Generate close instances by visible patch. Keep the spacing choice stable across patch boundaries.

### F03 · [Ficha comercial — Papa criolla CORPOICA Sol Andina](https://www.agrosavia.co/media/rkebdp2a/2-ficha_sol-andina.pdf)

**Evidence.** AGROSAVIA describes an upright potato cultivar for the Cundiboyacense highlands with a reported height of about 0.86 m, green leaves and dark lilac flowers. The sheet gives 0.20–0.30 m along the row, 0.80–1.00 m across rows and describes hilling soil around the plant bases.

**OpenRC experiment.** Build a second potato prototype with an upright silhouette, compound leaf clusters and small flower accents visible only nearby. At 0.90 × 0.25 m spacing, align the ridge crest with the plant roots. Compare both cultivars beside a vehicle camera at the same scale.

**Limit.** Keep height, growth dates and spacing attached to their cultivar. A single reported height is a scale reference. Vary individual crowns modestly and avoid turning a flowering field into a solid purple patch.

### F04 · [Establecimiento de plantaciones de café](https://biblioteca.cenicafe.org/bitstream/10778/834/1/Establecimiento%20plantaciones.pdf)

**Evidence.** Cenicafé and SENA illustrate planting across slopes, shade-dependent spacing, and a conservation arrangement with 2 m vegetated strips between groups of coffee rows. The guide explicitly discusses how spacing changes with terrain and management.

**OpenRC experiment.** For a different landscape, consider a separate coffee hillside. Author a cross-slope guide, resample it by surface distance, then generate neighboring curves at controlled spacing. Insert an occasional 2 m grass strip in the conservation variant. Walk a camera along it to inspect continuity and the scale of shade trees.

**Limit.** Equal elevation intervals produce changing ground distances on uneven slopes. Split or end a row where offsets converge. Keep this hillside separate from the highland potato circuit.

## Parcel layout and machinery

### F05 · [ALGR — A multi-purpose agricultural landscape generator in R](https://pmc.ncbi.nlm.nih.gov/articles/PMC12574932/)

**Evidence.** ALGR defines where fields can occur, excludes features such as roads and rivers, and varies field size, shape and coverage. It compares two placement strategies, including one that grows a field in segments.

**OpenRC experiment.** Reserve the runway, track, stream corridor, woods and impractical slopes first. Within the remaining blocks, grow parcels from accessible edges. Save an area histogram, aspect ratios and the proportion of plots reachable through a gate for each seed. Convert thin remnants to verge or pasture.

**Cost.** Raster growth can leave stair-stepped borders. Trace and simplify the shared edges once at build time. The paper supplies a generation method, while local field-size distributions still need calibration.

### F06 · [Large Scale Farm Scene Modeling from Remote Sensing Imagery](https://graphics.cs.uh.edu/wp-content/papers/2024/2024-TOG-SIGA-FarmSceneModeling.pdf)

**Evidence.** Xiao and colleagues compared overhead views from 16 input images. Mean realism scores fell from 6.72 for the full model to 5.44 without crop layout, 5.58 without crop vitality variation and 5.81 without the tree model. Of the tested omissions, removing layout caused the largest drop.

**OpenRC experiment.** Spend the first art pass on planting direction and row endings. Then add broad, correlated differences in canopy coverage and finally edge trees. Record the same banked turn with each layer disabled individually. Ask viewers to identify the approach field and flag any distracting patterns.

**Limit.** The study measured still-image realism. It cannot establish in-flight readability, frame time or how well a pilot tracks the aircraft. Skip satellite segmentation for a fictional map.

### F07 · [Fields2Cover — Part 8, Complete flow](https://fields2cover.github.io/source/tutorials/complete_flow.html)

**Evidence.** The C++ example constructs an interior by reserving a headland, generates parallel working passes at an implement width, orders the passes and connects them with turn paths.

**OpenRC experiment.** For a mechanized plot, inset the boundary for turning space, clip the passes against that interior, and derive two tire paths from each traveled centerline. Keep implement width, wheel spacing and tire width independent. Test a concave corner and an island of trees. Reject turns that cross either obstacle.

**Cost.** Tight bends and disconnected interiors make robust offsets expensive. Bake paths offline, keep a simple gate-to-yard path for hand-tended plots, and omit machinery turns that cannot fit.

### F08 · [Reducing the risks associated with autumn wheeling of combinable crops to mitigate runoff and diffuse pollution — a field and catchment scale evaluation](https://ahdb.org.uk/reducing-the-risks-associated-with-autumn-wheeling-of-combinable-crops-to-mitigate-runoff-and-diffuse-pollution-a-field-and-catchment-scale-evaluation)

**Evidence.** AHDB reports four years of work at four English and Scottish sites. Wet, compacted cereal tramlines can concentrate runoff. The study discusses interrupted connections to a lower headland as one way to reduce that effect.

**OpenRC experiment.** Use a mechanized cereal field as a separate control scene. Compare a pair of continuous downhill wheelings with a pair interrupted by a grass buffer. Repeat after simulated rain. The connected tracks should show a longer damp streak, with exposed soil and reduced plant coverage confined to the tire paths.

**Limit.** These are British cereal observations. Import the relationship between traffic, wet soil and flow only where the scene supports it. Exclude regular sprayer tramlines from the default coffee and smallholder plots.

## From plants and soil to moving pixels

### F09 · [Generating Diverse Agricultural Data for Vision-Based Farming Applications](https://openaccess.thecvf.com/content/CVPR2024W/Vision4Ag/papers/Cieslak_Generating_Diverse_Agricultural_Data_for_Vision-Based_Farming_Applications_CVPRW_2024_paper.pdf)

**Evidence.** Cieslak and colleagues use procedural models for soybean and weeds. Their early soybean plants vary by developmental stage and seed, with leaf placement and orientation tied to position on the stem. They describe both Blender Geometry Nodes and specialized plant modeling tools.

**OpenRC experiment.** Author three silhouettes per visible growth stage in Blender, using the cultivar references above. Bake indexed meshes, cutout textures and a top-down coverage image for each group. Hash parcel, row and plant indices to choose variants so reloading a patch restores the same plants.

**Limit.** The study evaluates agricultural vision tasks. Its soybean morphology would misrepresent potatoes. Use its authoring process and budget the exported variants by comparing silhouette quality and foliage overdraw.

### F10 · [GRASS GIS — r.watershed](https://grass.osgeo.org/grass-stable/manuals/r.watershed.html)

**Evidence.** The manual documents drainage direction and flow accumulation. Its default multiple-flow method distributes flow among lower neighbors with slope weighting. The single-direction option routes along one of eight directions.

**OpenRC experiment.** Bake accumulation over the entire synthetic catchment before slicing it into tiles. Compare both methods on a convex shoulder and a convergent hollow. Compress the accumulation range logarithmically and combine it with rain state, exposed soil and wheel paths to vary soil tone and roughness.

**Limit.** Catchment area alone cannot predict puddle depth, traction or actual soil moisture. Keep this a visual mask. Independent tile solves can lose upstream contributions and create abrupt changes along seams.

### F11 · [Real-time Realistic Rendering and Lighting of Forests](https://diglib.eg.org/items/9de7c594-877a-4d97-a2e0-bcab5acb10bf)

**Evidence.** Bruneton and Neyret combine nearby individual trees with a distant surface response that depends on position, view and illumination. The distant representation accounts for unresolved plants. The paper concerns forests.

**OpenRC experiment.** Start with one crop and three light directions. Measure mean radiance of a close reference patch from each side and above, then compare the filtered field with a low-order directional correction. Test an orbit plus a fixed-pilot zoom. Use the coherent row frame from F12.

**Cost.** Reject the correction if one angle brightens during the handoff, if foliage is counted twice or if the current filtered field already matches at flight scale. A forest renderer would be excessive here.

### F12 · [GPU Gems, Chapter 24 — High-Quality Filtering](https://developer.nvidia.com/gpugems/gpugems/part-iv-image-processing/chapter-24-high-quality-filtering)

**Evidence.** Section 24.3 integrates a repeating stripe pattern over a pixel footprint. The result represents the average fraction of the stripe visible to the pixel, which reduces aliasing during minification.

**OpenRC experiment.** Extend the [existing periodic band integral](../../../app/render/landscape_upgrade/countryside_surface.gdshader) to a changing canopy fraction. Express signed cross-row distance in units of row spacing. Estimate the screen footprint from derivatives of that continuous coordinate before wrapping it. Integrate canopy coverage over the interval. As many rows fall inside one pixel, converge on the plot’s mean soil and canopy mixture. Keep the larger boundary and track masks independent.

**Limit.** Curves, row endings and parcel boundaries can break the assumption of parallel repeating stripes. Use a mipmapped coverage texture in those regions. Check a slow banking turn with temporal filtering disabled to expose any crawling pattern.

## First build and acceptance pass

Use a persistent parcel ID, an ordered boundary, shared edge IDs, a planting guide, spacing in metres, a growth stage and a seed. Generate rows and tracks in parcel coordinates before cutting render tiles. The terrain material and visible plant instances should read the same row positions, gaps and growth state. This lets the renderer change detail without moving the field.

| Proposed replay | What to inspect | Reject the build if |
|---|---|---|
| Bank from 120 m toward 30 m above terrain | Fence dogleg, soil wedge, runway and far wood | Rows reverse direction on screen, or the approach landmarks disappear into texture noise |
| Fly diagonally across a tile boundary at 3 m | Ridge crests, planting gaps, plant shadows and gate | Rows restart at the border, float above soil or jump when the tile reloads |
| Follow a fixed path with a wheel-height camera, dry and after rain | Paired wheelings, vegetated margins and the hollow | Tire marks cross the fence or dampness ends at an arbitrary tile edge |
| Zoom from the ground pilot position and repeat the circuit | Aircraft visibility, brightness during level changes and frame time | The crop flashes during transitions or plant density changes distract from the aircraft |

Repeat each replay at fixed resolution, exposure, weather and seed for each comparison. Measure frame tails and memory in separate, capture-free runs. Follow the [combined gates](../../plans/ground-surface-realism.md#acceptance). Keep the simplest version that preserves the landmarks, planting scale and motion stability within the simulator’s measured frame budget.
