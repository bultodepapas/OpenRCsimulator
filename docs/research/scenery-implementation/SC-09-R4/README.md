# Club pit exteriors on four GPUs

SC-09-R6, 2026-12-13. Low now shows both printed Stiks, the stock HX-700, smooth trolley loads and five posed crew members. Medium and High combine materials on the aircraft and retain more detail on the workbench. The current hardware comparison covers three GPUs. The earlier four-device results below include the M1.

[Compare six matching views at all three levels](club-pit-tiers.jpg) · [HX-700 before and after](hx700-compare.jpg) · [HX-700 at 1080p](hx700-high.jpg) · [Stik from the rear at 1080p](stik-tail-high.jpg) · [Player controls](../../../plans/parked-club-aircraft.md)

## Models and contacts

The [Jensen plan and kit photos](https://outerzone.co.uk/plan_details.asp?ID=1253) informed the tail silhouette. The [San Fernando Valley Flyers gallery](https://valleyflyers.com/gallery/helicopters) provided bench and rotorcraft references. The display meshes derive from the simulator’s aircraft and [existing crew models](../../landscape-upgrade/LU-21/people-research.md). The images are simulator captures. Each row uses the same crop across the three levels. The full frames show High. The helicopter comparison uses identical pixel crops from the two Uranio runs.

| Installed model at the nearest level | Low | Medium | High |
| --- | ---: | ---: | ---: |
| Factory glow Stik, triangles | 2,660 | 25,504 | 76,946 |
| Factory glow Stik, surfaces | 4 | 12 | 15 |
| HX-700 with work mat, triangles | 4,429 | 24,868 | 85,357 |
| HX-700 with work mat, surfaces | 6 | 14 | 15 |
| Trolley with blimp, triangles | 1,296 | 2,224 | 5,208 |
| Largest fleet with blimp and equipment, triangles | 35,290 | 276,312 | 578,085 |
| Largest fleet with fuselage and equipment, triangles | 32,983 | 262,136 | 557,163 |
| Fleet and display equipment with field option off | 0 | 0 | 0 |
| Both furnished shelters, counted separately | 10,500 | 12,156 | 14,964 |

The [inventory check](../../../../app/tests/test_club_pits.gd) covers ten airplanes, all offered finishes and both trolley loads. It measures projected area on each half of the Stik tailplane and on the fin at both ends of the LOD chain. It also checks wheel and rotor placement. The graphics changes leave the aircraft and equipment contact records byte-identical to SC-09-R5. On the same nine extracted input files, the R5 and R6 general C++ reducers emitted 27 byte-identical buffers. Feeding the packager four legacy Low Stik buffers left all 12 component-built resources unchanged.

The glow Stik previously needed 47 surfaces in Medium and High. Wood, rubber and metal now share a draw, with per-vertex colours, roughness and metallic values. The engine retains its mapped finishes at these levels. The helicopter keeps its printed canopy and blade artwork at all three levels. Oblique texture filtering on Medium and High sharpens the canopy stripes. The mat carries a ruler, hex drivers and a tray in the same surface. High adds fasteners and tool grips. Both carts retain one surface with webbing fitted to their loads. Seed 35 shows the Honeybee and fuselage together.

A first Low crew trial lost part of the mechanic’s head and hands. A second trial with the first imported LOD cost 18,269 triangles. Native colour-aware reduction brought the five outfits to 6,588 triangles, with corrected corner normals. They share existing scenery cells and require no runtime outfit atlas for these poses. Explicit Off retains the basic people instead. With Balanced scenery the Low cells total 174,651 triangles against a 175,000 limit. Medium and High use the textured population batches. [Bake instructions](../../../../tools/scenery/parked/README.md) · [HX-700 distribution record](../../../AIRCRAFT-LICENSING.md#aircraft-decision-table)

### Loading and package size

The 36 aircraft files occupy 24,500,186 bytes, the 15 equipment GLBs occupy 5,587,980 and the Low crew resource adds 222,527. The combined increase over R5 is 1,034,197 bytes. The isolated Linux release template loaded all five poses, 39 airplane resources including the three reused stock snapshots, and 15 equipment resources. Its test pack grew from 54,047,372 to 54,881,480 bytes. The R6 pack SHA-256 was `13390c64aaf57204fac1952ba92849b9b129b6d524a6001ddd3eaf4087bed7a1`. These are file sizes. RAM and VRAM residency were not measured.

A separate Off → Low → Medium → High → Low → Off build sequence verified selection and release of the factory Stik, helicopter mesh selection and release of the temporary crew arrays. The [scene build check](../../../../app/tests/test_scenery_build.gd) exercises the legacy 13-aircraft scene. Shared-runner first warm builds of 816.3 and 866.0 ms exceeded its 800 ms limit. Isolated runs passed at 737.1 / 288.6 ms and 764.7 / 332.8 ms. The final run after the Off guard passed at 666.0 / 286.0 ms on CPUs 8–9. The limit is unchanged.

## Real-device frame intervals

The [rendered fixture](../../../../app/tests/check_club_pit_tiers.gd) used Godot 4.8.beta2.official.cafc17a19 with Balanced scenery, V-Sync off and 1.0 3D scale. Seed 72 selects the factory glow Stik beside the pilot and the blimp trolley. Each of six cameras gets 24 warm-up draws followed by 50 wall-clock frame intervals. The intervals include the whole view and presentation. Field construction, image writing, flight simulation and camera travel are outside the samples.

[R6 per-camera data](frame-times-r6.csv) · [R5 baseline](frame-times.csv) · [Cameras and counters](../../../../app/scenery/capture_views.gd)

The first table gives the **mean of the six camera medians in ms**. Each camera receives equal weight. The second table gives the **highest camera p95 in ms**. Lower values mean shorter waits between frames. Compare each device against its own earlier result. Single runs include scheduling and presentation variation.

| Mean camera median, R5 → R6 | Low | Medium | High |
| --- | ---: | ---: | ---: |
| Primis · UHD 630 | 65.218 → 66.131 | 66.249 → 66.959 | 66.658 → 67.457 |
| Devil · RTX 3090 | 1.280 → 1.559 | 1.510 → 1.520 | 2.034 → 1.658 |
| Uranio · RTX 3060 Ti | 4.183 → 4.213 | 4.255 → 4.278 | 4.312 → 4.309 |

| Worst camera p95, R5 → R6 | Low | Medium | High |
| --- | ---: | ---: | ---: |
| Primis · UHD 630 | 89.503 → 89.409 | 89.730 → 90.577 | 89.420 → 90.955 |
| Devil · RTX 3090 | 2.530 → 2.506 | 3.575 → 3.213 | 4.783 → 2.666 |
| Uranio · RTX 3060 Ti | 6.515 → 6.804 | 6.483 → 6.676 | 8.732 → 7.206 |

In the two Stik views and the shelter view the renderer submitted 35 fewer draws in Medium and 32 fewer in High. Other views kept their counts at those levels. Low adds three draws in those three views and five in the remaining views. The geometry budget alone does not predict the frame interval.

### Revisions and limitations

Primis ran Linux OpenGL Compatibility on CPUs 0–1, Devil ran Windows OpenGL Compatibility and Uranio ran Linux Vulkan Forward+. All used a 1920 × 1080 output and viewport. Each host had a separate isolated checkout. The R6 capture source was `b35de31b6805afe04a85bb1dd087c7b1f7b1af5d` except for Primis Medium and High at `e35841229283a78af8ecdc4d68f6e908f3340867`. Only the Low outfit arrays and their offline generator changed between the two. A comparison of the two Uranio runs found identical Medium and High pixels at all six cameras. Only the two Low cameras showing the crew changed. After the captures, the explicit Off guard at `eadaec204` restored the basic people in Low when the display fleet is disabled. The [Club test](../../../../app/tests/test_club_pits.gd) exercised that switch at every level. The render fixture uses the enabled fleet throughout.

Primis peaked at 71, 68 and 70 °C in the retained Low, Medium and High runs. Its first Low pass at `7718d289c` measured 65.884 ms on the same average and 90.017 ms worst camera p95. The final Low run averaged 66.131 ms and reached 89.409 ms worst camera p95. The view behind the Stik still took about 90 ms on this GPU at all three settings. Changing parked detail alone has little effect on that whole view.

Godot logged three existing vehicle texture UID fallbacks on Primis. Uranio logged root and GameMode warnings. Devil reported eight OBJ material warnings during import and four remaining ObjectDB instances at shutdown. The latter also occurred in the baseline. No R6 timings are available for Apple Silicon. Ángela was occupied by another campaign and the owner was using Ángel on battery. The M1 numbers below apply only to R5.

Primis added 0.71–0.91 ms to the six-camera mean at each tier. The largest absolute change on Uranio was about 0.03 ms. Devil was less consistent. Low rose from 1.280 to 1.559 ms (+21.7% using unrounded measurements) and High fell from 2.034 to 1.658 ms. The Low helicopter close-up contributed 0.883 ms of the 1.669 ms sum of changes, even though the same camera took only 1.497 ms in Medium. Another campaign occupied the Windows GPU when a repeat was attempted. One pass cannot establish whether the Low increase will recur. These intervals cannot isolate the cost of one model or predict flight performance.

### SC-09-R5 baseline

The original table reports the highest camera p95 in ms on each device. The original captures and package notes remain available in the history at `1271292e6`.


| Host | Renderer | Output / viewport pixels | Low | Medium | High |
| --- | --- | ---: | ---: | ---: | ---: |
| Primis · Linux · UHD 630 | OpenGL Compatibility | 1920 × 1080 | 89.503 | 89.730 | 89.420 |
| Devil · Windows · RTX 3090 | OpenGL Compatibility | 1920 × 1080 | 2.530 | 3.575 | 4.783 |
| Uranio · Linux · RTX 3060 Ti | Vulkan Forward+ | 1920 × 1080 | 6.515 | 6.483 | 8.732 |
| Ángel · macOS · Apple M1 | Metal Mobile | 2560 × 1600 | 34.203¹ | 35.378 | 34.539 |

¹ The Mac timings come from the complete windowed run at `c51432775`. Low predates the factory tail repair. A follow-up on `4b2130307` captured Low and Medium before desktop activity interrupted the run. Those captures provide visual evidence only. Output and viewport matched the built-in Retina panel. The Metal drawable and internal render target were not independently measured. The earlier full-screen trial reported 2880 × 1800 and is excluded.

The Club files in the final render source `4b21303071e8de4c1aa70fdae4749e21356a3990` match integration revision `e2028574d`. Medium and High assets are identical across the three verification revisions. Uranio ran the final matrix. All 18 PNGs matched the previous run byte for byte. Primis and Devil ran Low on `3c48556d8`, which includes the repaired factory Stik. Later Low changes affected the distant service mesh and two variants absent from seed 72, Honeybee and electric.

Primis ran one process per tier with CPU affinity 0–1. Medium and High used `c51432775`. Two initial runs stopped at the thermal limit during setup. After cooldown the retained runs peaked at 78, 78 and 77 °C. The view behind the Stik was slowest at every setting. These measurements cannot isolate the cost of the parked models or predict flight performance.

Primis Low logged three vehicle texture UID fallbacks. Godot reported four remaining objects at shutdown on Primis Low and Devil, and two audio objects on Uranio. The retained captures had no script errors.

The separate [scene build check](../../../../app/tests/test_scenery_build.gd) exercises the legacy 13-aircraft layout and has an 800 ms warm-build limit. On the shared Linux runner, two paired runs in opposite order measured 788.8 and 804.5 ms for the first warm build on SC-09-R4, and 808.1 and 942.2 ms for the candidate. With the other Godot process gone, the integration checkout passed at 617.8 and 271.7 ms for its two warm builds. The limit was unchanged. These variable timings do not establish a speedup.
