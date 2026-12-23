# RCV-52 · Natural ground around the RC circuit, 23 December 2026

The club figure eight kept its layout and lane but looked placed on the lawn: orange clay, a painted kerb, a continuous black edge pipe and mown grass up to a clean border. This step shapes the ground around it, replaces the finish and lets plants grow in. The [circuit decision](../../../decisions/ground-contact.md#the-rc-circuit-is-terrain-under-aircraft-never-decoration) owns the rules; this page holds the references, evidence and limits.

![Matched camera positions before and after](before-after.jpg)

RTX 3060 Ti, Forward+, 1920×1080, Full ground, same cameras and light.

## What the photographs changed

[sources.json](sources.json) lists 29 photographs with author, licence, page and SHA-256: 12 drove the design, 10 supported it and 7 were collected but not used. They are visual references only. No photograph, texture or mesh from them ships with the simulator. To rebuild the ignored `references/rc-track-terrain/` folder, download each `download_url` and compare its hash.

| Seen in the photographs | Applied here |
| --- | --- |
| [Haanja](https://commons.wikimedia.org/wiki/File:Haanja_krossirada_2023.jpg) and [Golding Barn](https://www.geograph.org.uk/photo/80151): bare driven faces, grass over the back of each berm | The bank falls away behind its crest over 3.3 m and turf climbs it, with bare eroded patches |
| [Peak Down from above](https://www.geograph.org.uk/photo/5269120): broad relief that overlaps between lanes | 30 low mounds, 0.20–0.56 m each, grouped into swells |
| [Great Ashby](https://commons.wikimedia.org/wiki/File:Great_Ashby_District_Park_was_ruined_(5042265401).jpg) and [a rut close up](https://commons.wikimedia.org/wiki/File:Rut_with_transverse_grooves.jpg): brown soil, ruts that cross, tread bars | Loam palette, tyre lines that wander and cross, tread and groove shading |
| [Fort Knox RC park](https://www.flickr.com/photos/48099890@N08/8295133304) and [a wet dirt road](https://commons.wikimedia.org/wiki/File:Dirt_road_3.jpg): water at the low inside of a turn, damp rim, drain pipe as edging | Mud and puddles in the low spots; a half-buried drain hose replaces the kerb and most of the edge pipe |
| [A worn path](https://commons.wikimedia.org/wiki/File:Desire_path_(19811581366).jpg): clumped border with grass islands | The edge breaks at tuft scale, and the infield S-turn and access lane are partly grown over |
| [bcs78's RC photographs](https://www.flickr.com/photos/95561208@N04/9459417111): tufts, weeds and flowers beside the car | Tufts, clover, ferns, daisies, buttercups and loose stones scaled to a 1/8 truck |

## What is physical and what is only drawn

- **Physical:** the mounds and berm backs. They are part of the [course data](../../../../app/data/ground_vehicle/airfield_track.json), so trucks, aircraft wheels, hulls and the quad meet the same surface. The GDScript reference and C++ use the same float64 formula. The lane's centre height is unchanged; within the lane the edge moves by at most 38 mm. Dirt coverage and grip are unchanged.
- **Hull contact, corrected the same day:** the first version left the [aircraft hull sweep](../../../../app/physics/rc_track_crossing.gd) stopping at the dirt shoulder, so airplane hulls passed through relief beyond it. A parallel review found 977 of 9,094 sampled raised points affected, up to 1.43 m high. The sweep now uses the sampler's own margin, and the crossing test drops a hull on raised points across the whole circuit.
- **Settled interface:** no further change to the sampler formulas or the JSON keys `berm_back_m`, `relief_margin_m`, `mound_cap_m` and `mounds` is planned. Mound positions and heights may still change after a driver review. [NK-15](../../../plans/native-kernel-roadmap.md#nk-15--club-circuit-terrain) can build on them.
- **Drawn only:** mud, puddles, tyre marks, plants, flowers and stones. A puddle does not change grip, and plants have no collision.
- **Settings:** plants follow the Runway meadow setting and Scene detail. High draws about 5,900 plants, 2,400 flowers and 206,000 triangles. Simple ground keeps the relief and drops the fine finish.

Heights, plant density and wetness are estimates from photographs, not a survey.

## Checks

| Check | Result |
| --- | --- |
| [Relief contract](../../../../app/tests/test_rcv_track_relief.gd): lane, limits, invalid data, slopes, plants | 27 passed |
| [Native and script geometry](../../../../research/rc-monster-truck/native/geometry_parity.gd), Linux | 87,780 passed, equal by float64 bytes |
| [Course driving](../../../../app/tests/test_rcv_airfield_track.gd), both trucks, full lap | 51 passed |
| Native truck steps, aircraft on the circuit, crossing, scenery collision, quad session | 207, 134, 103, 41 and 67 passed |
| Driving session on Uranio, native backend | Two recorded starts ran and rendered |

`test_landscape_collision_setup` has one failure, an expected obstacle count of 17 against 16. The club boundary work recorded the same failure separately from this step.

Median frame time on the RTX 3060 Ti at 1920×1080, uncapped, from fixed cameras:

| View | Before | After | After, without plants |
| --- | ---: | ---: | ---: |
| Bank | 3.92 ms | 4.53 ms | 4.39 ms |
| Infield | 4.17 ms | 4.52 ms | 4.26 ms |
| Overview | 4.32 ms | 5.15 ms | 4.87 ms |
| Runway verge | 4.09 ms | 4.26 ms | 4.12 ms |

## Open

- Rebuild the Windows and macOS ground extension. Until then those systems use the slower script road samples on this circuit. The truck's native dynamics are selected separately.
- Measure integrated GPUs and Apple Silicon. The numbers above are one desktop GPU.
- A driver's opinion of the raised verges, and an aircraft pilot's of the taller obstacle. The gentle camber reaches the west edge of the access lane, at most 0.15 m high.
- Old checkpoints hold the previous course identity and can be refused.

To repeat the pictures, use the [field capture tool](../../../plans/ground-surface-realism.md#build-the-first-comparison) with `circuit_overview,circuit_bank,circuit_infield,circuit_quarry`.
