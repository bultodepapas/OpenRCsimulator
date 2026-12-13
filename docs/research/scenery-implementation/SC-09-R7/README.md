# Parked aircraft and Club finishes

SC-09-R7 · 2026-12-13 · [Graphics controls](../../../plans/parked-club-aircraft.md) · [Reproduce the models and captures](../../../../tools/scenery/parked/README.md)

[Before and after](parked-audit.jpg) · [Low, Medium and High](aircraft-tiers.jpg) · [Base, Sunburst and Regatta on ten models](club-finishes.jpg) · [Flight line, exhaust and workbench](field-audit.jpg)

## What the cameras showed

| Aircraft | Observation and change |
| --- | --- |
| Extra 300 Electric | The thin paint rays blurred into the mesh and the clear PETG canopy turned white. Preserve the printed film and use smoked glazing over the stripped cabin. |
| F4U Corsair | Vertex colours lost the 308 and wing insignia. All four painted surfaces already use the same image. Share that wrap, and keep most of the navy finish under the Club trim. |
| Avanti S | The reduced orange and violet print broke into triangles. Use the registered Élan 35 finish for the display jet. A rear view on grass exposed a hole through the outlet. The short rolled rim and recessed end plate close it. |
| MoonRunner X99 | The old generic band covered the lettering. Keep the original print and shift the Club colour to the winglets. |
| Both Stiks | The old bands crossed the printed emblems. Recolour the dyed film around them. Honeybee still uses its own artwork. A close-up exposed a missing length of wire above the nose coil in Low. Both Stiks now retain their steering wire and blade roots in the existing fittings batch. |
| P-51D | Low read as white plastic. Restore a metallic finish and distinguish rubber from the spoke plates. Medium and High retain the base model's procedural panels, fasteners, clear canopy and pilot in seven surfaces, down from 29. |
| Twin Porter, Extra 300S and Turbo Lumber | Keep each visible blade and strut separate during simplification. Dye the existing trim. The Porter now has orange, red and turquoise tip options. |

The [offline C++ reducer](../../../../tools/scenery/parked/reduce.cpp) protects finish boundaries and the extrema of thin components. The [print shader](../../../../app/scenery/club_parked_surface.gdshaderinc) samples the surviving UVs. Low still shows angular tyres and larger gaps at the Avanti flap hinges on close inspection. The displayed jet's colour choice leaves the pilot's selected aircraft and its paint untouched. All aircraft and equipment collision records stayed byte-identical.

## Visual evidence

The final [studio inspection](../../../../tools/scenery/parked/capture_prints.gd) used the application at `512bd849b`, Godot 4.8.beta2.official.cafc17a19, OpenGL Compatibility on llvmpipe, 1920 × 1080 and scale 1.0. It rendered every finish at all three tiers (93 images), then four extra angles of each base model (120 images). The comparison pairs use the same camera rule and joint crop against the earlier `056f81f60` aircraft. Only the model bounds determine the camera target and viewing distance. The contact sheets use the simulator's own assets, with cropping, labels and JPEG encoding. [Asset notices](../../../../ASSET-LICENSES.md)

The [field cameras](../../../../app/scenery/capture_views.gd) use Balanced scenery. The first three rows are 1080p crops from llvmpipe except for the Corsair, captured on Uranio with Vulkan Forward+ and V-Sync enabled outside the timed matrix. The Extra (Medium, seed 27) and Corsair (High, seed 20) use Regatta in `club_waiting_close`. The `club_waiting_tail` pair shows the Low jet at seed 14 with the same crop before and after the outlet fix. The third row shows `hangar_bench` at seed 27 and `club_heli_mechanism` at seed 20. The final row compares the Low glow Stik on Primis at 1080p and Ángela at 2560 × 1600, both at seed 72. The separate tier sheet uses studio views plus matching `club_heli_mechanism` crops from Devil at seed 72.

All 99 pairs of distinct finishes on matching models and tiers produced different images. This includes the dark wraps that looked identical when their palette selector was missing during a trial bake.

## Geometry, loading and verification

| Largest near inventory across all draws | Low | Medium | High |
| --- | ---: | ---: | ---: |
| [R6](../SC-09-R4/README.md) | 35,290 | 276,312 | 578,085 |
| R7 with blimp | 38,494 | 277,145 | 572,558 |
| R7 with fuselage | 35,722 | 262,761 | 553,553 |
| Existing limit | 40,000 | 300,000 | 620,000 |
| Furnished shelters, counted separately | 10,500 | 12,156 | 14,964 |

The [inventory test](../../../../app/tests/test_club_pits.gd) includes the waiting airplane, other parked aircraft, helicopter and trolley equipment. Common shelter furniture and people have separate budgets. It checks each printed triangle at every stored LOD for conflicting finish tags. The Avanti check requires the nose strut above the tyre and a blocked rear sightline. On the Low Stik a horizontal slice 150 mm above ground intersected no wire faces before the last fix and ten afterwards.

The 37 parked mesh files total 30,552,936 bytes, up 6,052,750 from R6. All Low files together account for 1,289,554 bytes. Each embedded print has a 512, 1024 or 1536 pixel square base level and generated mips. In a seed 72 Off → Low → Medium → High → Low → Off build sequence, both Avanti batches shared the same texture object. The resource cache held only the current jet tier and the final Off build held none. Actual GPU memory and process RSS were not measured.

The isolated Linux release PCK grew from 54,881,480 to 60,937,784 bytes. The template loaded 38 exterior resources including the reused Turbo Lumber, 15 equipment resources and five crew poses. The R7 probe pack SHA-256 was `a78ac2aa3cab9b8b12704f4ae34901bf81aaa788c8e1cd5977796218eec07b9a`. The probe covers the packaged subset. A full application export was outside this check.

Ten GDScript parse checks passed. Checked runs covered the Club inventory, parked collisions, landscape contacts, texture reuse, staged field construction, world resource retention, advanced graphics settings and viewport colour. The legacy scene build passed its 800 ms warm limit on CPUs 8–9 at 751.5 and 287.9 ms.

## Hardware runs

The [six cameras](../../../../app/tests/check_club_pit_tiers.gd) use Balanced scenery, V-Sync off, 1.0 scale and seed 72. The waiting aircraft is the base glow Stik. The workbench contains the display jet. This controls the layout across tiers and exercises one printed model. The other waiting paints are covered by the studio inspection. After three settling draws and 24 warm-up draws, each camera times 50 intervals between rendered frames. Times include presentation and scheduling. These runs assess a static field with no active flight simulation.

Each cell gives the **mean of the six camera medians / highest camera p95**, in milliseconds. The [camera records](frame-times-r7.csv) include the source revision, renderer, draws and rendered primitives for each pass.

| Host | Renderer | Window / viewport | Low | Medium | High |
| --- | --- | ---: | ---: | ---: | ---: |
| Primis · Linux · Intel UHD 630 | OpenGL Compatibility | 1920 × 1080 | 66.016 / 90.362 | 66.979 / 90.618 | 67.633 / 90.874 |
| Devil · Windows · RTX 3090 | OpenGL Compatibility | 1920 × 1080 | 1.393 / 2.064 | 1.527 / 5.209 | 1.977 / 4.996 |
| Uranio · Linux · RTX 3060 Ti | Vulkan Forward+ | 1920 × 1080 | 4.309 / 7.101 | 4.299 / 6.382 | 4.331 / 6.376 |
| Ángela · macOS · Apple M1 | Metal Mobile | 2560 × 1600 | 22.924 / 36.876 | 23.049 / 36.820 | 23.193 / 37.464 |

All four machines ran the three tiers at `7dc926f5f`. The last change to the exterior models at `512bd849b` affected three Low Stik meshes. With two Stiks in this layout, Low grew from 29,579 to 29,985 fleet triangles. Medium and High stayed at 244,216 and 479,663. Primis repeated Low alone. It ran one tier per process on CPUs 0–1 with cooldowns and peaked at 70 °C on the repeat.

Devil and Ángela repeated all tiers at `512bd849b`. Another campaign held Uranio, so its Low result predates the wire fix. On Primis, Devil and Ángela, only the two waiting views changed in Low. The new geometry added 203 submitted primitives to each of these two views on Devil and kept the draw counts unchanged.

On Devil, Low's highest p95 fell from 7.513 to 2.064 ms between passes. The High mean rose from 1.513 to 1.977 ms. The close view of the Stik accounts for that increase. Its median rose from 1.898 to 4.756 ms with identical geometry, 193 draws and 427,191 submitted primitives. Only one pixel changed by one 8-bit step in red and green. Two short runs leave the cause of that timing variation unresolved.

Against the [earlier R6 field](../SC-09-R4/frame-times-r6.csv), Low and Medium have the same draw counts on Primis, Devil and Uranio. In High the rotor close-up, trolley and hangar workbench cost 23 fewer draws on OpenGL and 24 fewer on Vulkan. The other three views retained their counts. The Primis Low mean was 66.131 ms in R6. Even the latest Low run spends over 90 ms at p95 looking toward the Stik's tail. Changing the pit tier alone makes little difference on this GPU. The builds also differ outside the Club, so these timings cannot isolate the cost of the new finishes.

Ángela ran on AC with macOS 27.0.1 and the built-in Retina display. Window, viewport and saved images matched the panel. The Metal drawable and internal 3D target were not independently instrumented. No R6 M1 run was available.

Primis reported three known vehicle texture UID fallbacks and Devil reported eight OBJ material warnings during import. Blender was resident on Devil with zero GPU utilisation observed before starting. Uranio reported root and GameMode warnings and four remaining audio objects on exit. Ángela and the second Devil pass also reported four remaining objects at shutdown.

## Capture colour

The first Metal PNGs were much darker than the other field captures, including grass and sky. The [world](../../../../app/render/world/world.gd) enables HDR 2D on Mobile. The field tool saved linear values straight to an 8-bit PNG. At `f2bbf8aed` it uses the simulator's [display conversion](../../../../app/render/viewport_color.gd) after sampling each camera and records `viewport_hdr_2d`. Lighting and the aircraft materials are unchanged. Two seed 14 OpenGL PNGs matched their original SHA-256 hashes after the change.

The table uses the final Metal run at `f2bbf8aed`. All three tiers reported HDR 2D enabled. All 18 views retained their draw, object and primitive counts from `512bd849b`. In the Low close-up, a patch of grass below the model (x 1280–1535, y 1280–1439) rose from a mean 8-bit luma of 20.3 to 75.6 in the saved image. This checks the capture path only.
