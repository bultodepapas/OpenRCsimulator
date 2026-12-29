# Club lake detail study

28–29 December 2026 · LU-22-R2 and RCB · [Build and checks](README.md)

## Plan and scale

1. Keep the existing [150 mm contact radius](../../../app/physics/boat/impact.gd), the 100 mm origin above mean water, all gate centres and accepted impact poses. Model a soft, 300 mm wide race mark with a raised strap and printed identifiers. These dimensions fit the simulator. They are not a claim of compliance with a competition standard.
2. Use the two existing lily assets and the existing reeds. Target 0.20–0.36 m pads, 0.10–0.14 m flowers, grass clumps about 0.3 m tall, taller flowering spikes and small fallen leaves. Heights and packing are art estimates. Use the terrain sampler for roots and world metres for floating displacement.
3. Make a small fish mesh in Blender. Animate shoals in shallow water with the simulation clock. Keep the entire swimming envelope inside the lake, away from the launch point and below the trough. No physical contacts, actor AI or per-frame script updates.
4. Preserve the central driving corridor, test both water settings, trial and return markers, incident recovery, Low and optional-off modes. Inspect the exported render at 1080p, then compare driving callbacks separately from stills.

## In-game check

The low camera exposed a thin gap between the polygon cut in the field and the coarser bank mesh. The bank shader now keeps the triangles that cross the rim and lifts their outer vertices by 12 mm. Rechecking the same camera showed continuous turf. This is a rendering adjustment only.

On Uranio (RTX 3060 Ti, Vulkan Forward+, 1920×1080, High, Godot 4.8 beta 2), compare the Manta nitro oval with waves on, native hull, muted audio and four fixed steps per callback. After warm-up, collect 360 intervals between process callbacks in a private Weston session with a 60 FPS cap. Take screenshots separately.

| Scene | Median ms | p95 ms | p99 ms | Last frame draws | Last frame primitives |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original | 25.106 | 25.308 | 25.522 | 241 | 290,680 |
| With lake detail | 25.102 | 25.302 | 25.518 | 245 | 298,922 |

This short comparison measures the whole callback interval, including frame pacing. It cannot isolate GPU cost, establish a speedup or guarantee 60 FPS. Renderer checks also covered Mobile on Apple M1 with Metal.

## Reference log

These are design references. OpenRC does not redistribute the photographs or incorporate external code from this study. Existing aquatic meshes retain their original credits.

| # | Reference | Design implication |
| --- | --- | --- |
| 1 | [NAMBA official courses](https://namba.com/content/library/rules/rulebook_update_2026-1.pdf#page=3) | Use a conspicuous soft float with most of the visible body above the surface. Keep the Club course dimensions. |
| 2 | [Sailboat RC regatta marks](https://www.sailboatrc.com/product/rc-sailing-regatta-buoys-marks/) | The photograph shows a rounded shoulder, short black grip and large identifiers. Repeat a number around the float so either approach works. |
| 3 | [Euronete buoy catalogue](https://euronete.co.uk/wp-content/uploads/2020/09/230423_EU_Product_Catalogue_Digital.pdf#page=25) | Contrast the dark reinforced grip and coloured jacket. |
| 4 | [Optiparts training mark](https://www.optiparts.com/ex2655-training-and-regatta-mark-windesign-sailing/) | Separate the waterline collar visually from the inflatable jacket. Omit the ballast bag below the water. |
| 5 | [IALA daymarks](https://www.iala.int/repository/20220217/guidelines/1094%20Ed2%20Daymarks%20for%20Aids%20to%20Navigation_June%202016.pdf#page=26) | Use saturation against grass and differing brightness against water. Keep the gate HUD as the redundant cue. |
| 6 | [Sealite marker](https://www.sealite.com/wp-content/uploads/2018/04/SPEC_SLB700RB_V3.1.pdf#page=1) | Use a narrow reflective-looking crown band, without a light source. Its full-size dimensions do not transfer to model racing. |
| 7 | [Model Boats, MPBA finals](https://www.modelboats.co.uk/751/mpba-finals/) | Leave the sight line across the lake clear for shore pilots. |
| 8 | [Michigan State shoreline workshop](https://www.canr.msu.edu/michiganlakes/uploads/files/Convention_Presentations_Thursday/Introduction__Chpt_123_MILC_Natural_Shoreline_Workshop_2014.pdf#page=18) | Layer emergent and floating plants across the wet margin, leaving gaps. |
| 9 | [Florida IFAS fragrant water lily](https://plant-directory.ifas.ufl.edu/plant-directory/nymphaea-odorata/) | Keep the notched round pad and variations in olive, green and the paler veins. Reuse the licensed leaf. |
| 10 | [UKFRI white water lily plate](https://www.ukfri.org/assets/nursery_technique/NURSERY%20TECHNIQUE%20%28Miscellenous%29%20-VOL-V.pdf#page=48) | Keep white petals with a warm centre close to the water. |
| 11 | [RHS yellow waterlily](https://www.rhs.org.uk/plants/11602/nuphar-lutea/details) | Use this related species as a scale check. Avoid metre-wide pads beside a 460 mm hull. |
| 12 | [Somerset Rare Plants Group duckweeds](https://www.somersetrareplantsgroup.org.uk/wp-content/uploads/2020/01/Introduction-to-Duckweeds-Helena-Crouch.pdf#page=10) | Fronds would often be subpixel. Skip individual duckweed geometry. |
| 13 | [UC Irvine broadleaf cattail](https://nathistoc.bio.uci.edu/Plants%20of%20Upper%20Newport%20Bay%20%28Robert%20De%20Ruff%29/Typhaceae/Typha%20latifolia.htm) | Use emergent spikes as the tallest accent. Leave the existing reed stands intact. |
| 14 | [RHS common club-rush](https://www.rhs.org.uk/plants/62982/schoenoplectus-lacustris/details) | Keep the upright rush silhouette distinct from the drooping grass fans. |
| 15 | [Irish wetland identification guide](https://www.npws.ie/sites/default/files/general/irish-wetlands-guide.pdf#page=34) | Make overlapping tussocks with a compact brown base and spreading pointed blades. |
| 16 | [USDA pickerelweed plate](https://plants.sc.egov.usda.gov/DocumentLibrary/factsheet/pdf/fs_poco14.pdf#page=1) | Use a few violet spikes above broad leaves, as a colour accent rather than a continuous purple border. |
| 17 | [Pexels floating leaf reference](https://www.pexels.com/photo/autumn-leaves-floating-on-water-surface-35419771/) | Distribute ochre and green leaf litter in loose rafts with negative space. |
| 18 | [Canal & River Trust minnow](https://canalrivertrust.org.uk/things-to-do/fishing/caring-for-our-fish/freshwater-fish-species/minnow) | Use small groups with dark backs, lighter sides and aligned headings. The model represents generic lake fish. |
| 19 | [Hawkins et al., swimming mechanics](https://bpb-us-e1.wpmucdn.com/sites.tufts.edu/dist/f/2763/files/2025/08/Hawkins_2025_Biomechani.pdf#page=7) | Bias lateral flexion toward the caudal fin. Keep the head stable. |
| 20 | [Cherry Creek monitoring report](https://www.cherrycreekbasin.org/files/70159f10d/2018-CCBWQA-Monitoring-Program-Report.pdf#page=34) | Depth affects contrast. Use the existing lake transmission pass rather than a glowing outline. |
| 21 | [Godot MultiMesh optimisation](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html) | Batch small repeated elements. Split fish by group for culling. |
| 22 | [Godot fish shader tutorial source](https://github.com/godotengine/godot-docs/blob/master/tutorials/performance/vertex_animation/animating_thousands_of_fish.rst) | Drive tail motion in a vertex shader, with phase per swimmer and no CPU skeletons. |
| 23 | [Godot MultiMesh reference](https://docs.godotengine.org/en/stable/classes/class_multimesh.html) | Set formats before count. Include all displaced positions in the bounds. |
| 24 | [Godot screen-reading shaders](https://docs.godotengine.org/en/stable/tutorials/shaders/screen-reading_shaders.html) | Use opaque fish so they enter the existing screen copy before water transmission. |
| 25 | [Godot spatial shaders](https://docs.godotengine.org/en/latest/tutorials/shaders/shader_reference/spatial_shader.html) | Pass phase, orbit radius and frequency in instance custom data. |
| 26 | [Godot visibility ranges](https://docs.godotengine.org/en/stable/tutorials/3d/visibility_ranges.html) | Limit near-only detail by distance. Account for the batch centre. |
| 27 | [Godot 3D rendering limitations](https://docs.godotengine.org/en/stable/tutorials/3d/3d_rendering_limitations.html) | Prefer cut geometry over stacked transparent grass cards. |
| 28 | [Blender glTF manual](https://docs.blender.org/manual/en/5.0/addons/import_export/scene_gltf2.html) | Use one vertex colour layer for each opaque mesh and inspect the actual export. |
| 29 | [Blender Mesh API](https://docs.blender.org/api/current/bpy.types.Mesh.html?highlight=from_pydata) | Construct indexed geometry with from_pydata and reject invalid topology. |
| 30 | [Godot-Grass on GitHub](https://github.com/scene-team-app/Godot-Grass) | Use tapered blades and vary their bend and tip colour in a tuft. |
| 31 | [Stylized water shader on GitHub](https://github.com/Jtfinlay/stylized-water-shader) | Keep OpenRC depth tint and refraction. Adding shoreline decoration needs no second water pass. |
| 32 | [VeilLight Boids on GitHub](https://github.com/VeilLight/Boids) | Compare steering rules with bounded paths. The visual-only fish need no neighbour search. |
| 33 | [Khronos glTF-Blender-IO](https://github.com/KhronosGroup/glTF-Blender-IO/blob/main/docs/blender_docs/scene_gltf2.rst) | Export the active colour attribute even when a shader replaces the Blender material. |
| 34 | [Godot asset import options](https://docs.godotengine.org/en/latest/tutorials/assets_pipeline/importing_3d_scenes/import_configuration.html) | Use the pinned importer. Check generated mesh surfaces and scene transforms. |
| 35 | [Godot Resource reference](https://docs.godotengine.org/en/stable/classes/class_resource.html) | Share immutable meshes while keeping wave parameters local to the lake. |
| 36 | [Godot FastNoiseLite](https://docs.godotengine.org/en/4.0/classes/class_fastnoiselite.html) | A seeded scatter around existing shelf anchors is sufficient. Omit an extra noise field. |
| 37 | [Tippecanoe RC marks](https://sailingisme.com/products/racing-marks) | The flag photo suggests a different marker family. Keep the softer, shorter silhouette here to avoid a mast over the course. |
