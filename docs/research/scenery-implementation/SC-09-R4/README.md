# Club pit exteriors on four GPUs

SC-09-R5, 2026-12-13. The previous factory Ugly Stik lost its tailplane and fin during mesh reduction. Even High used a generic helicopter. The replacement comparison shows six matched views from Uranio. Each row uses the same crop and the same aircraft, camera and lighting across the three tiers. The two full frames show High.

[Compare Low, Medium and High](club-pit-tiers.jpg) · [HX-700 at 1080p](hx700-high.jpg) · [Stik from the rear at 1080p](stik-tail-high.jpg) · [Player controls](../../../plans/parked-club-aircraft.md)

## Models and contacts

The [Jensen plan and kit photos](https://outerzone.co.uk/plan_details.asp?ID=1253) informed the tail silhouette. The [San Fernando Valley Flyers gallery](https://valleyflyers.com/gallery/helicopters) provided bench and rotorcraft references. The display meshes derive from the simulator’s aircraft.

The Medium and High glow Stiks have 25,504 and 76,946 triangles. The offline builder preserves the stabilizer, elevator, fin and rudder as separate components through simplification. Both Stiks retain their printed covering and exposed powerplants. The Low factory Stik has 1,496 triangles up close, 639 at the next level and 238 at the farthest. The 118-triangle candidate lost the fin. Every smaller version of the service airframe lost part of the stabilizer. The [geometry checks](../../../../app/tests/test_club_pits.gd) measure the projected area of both halves and the fin, and check the three wheel contacts. They caught an offset on the Low Honeybee, which now shares the factory gear pose.

The HX-700 has 448, 24,218 and 84,115 triangles. Medium and High retain the canopy and blade artwork, rotor head, tail drive, carbon frame, pushrods, skids and bench mat. High retains the exposed fasteners. An opaque smoked canopy hides the omitted battery, electronics and motor. Both stopped rotors fit the existing contact bounds. The trolley carries a blimp in slings or a fuselage on padded supports. [Build instructions](../../../../tools/scenery/parked/README.md) · [HX-700 beta source and distribution record](../../../AIRCRAFT-LICENSING.md#aircraft-decision-table)

| Largest installed inventory in triangles at the nearest LOD | Low | Medium | High |
| --- | ---: | ---: | ---: |
| Fleet, waiting aircraft and equipment with blimp trolley | 29,244 | 275,414 | 576,579 |
| Fleet, waiting aircraft and equipment with fuselage trolley | 26,953 | 261,262 | 555,681 |
| Fleet and equipment with the field option off | 0 | 0 | 0 |
| Furnished shelters, counted separately | 10,500 | 12,156 | 14,964 |

The inventory covers all ten eligible airplanes, their paints and both cart loads. Each furnished shelter uses one surface. Medium and High use the textured crew at different levels of detail. The field build test checks the selected helicopter and cached service Stik, then verifies that switching the fleet off removes both. A separate Off → Low → Medium → High → Low → Off run also released the previous factory Stik.

The 36 aircraft files occupy 24,498,508 bytes and the 15 equipment GLBs occupy 4,777,988 bytes, a combined increase of 13.1 MiB over SC-09-R4. An isolated Linux release template loaded 39 exterior resources including three reused factory snapshots and all 15 equipment resources. The test pack occupied 54,047,372 bytes with SHA-256 `551c462f1001f40d59ca421009616f03444e8a1c5788aae3204c96edfcbb579a`. [Earlier fleet measurements](../SC-09-R3/README.md)

## Real-device frame intervals

The [rendered fixture](../../../../app/tests/check_club_pit_tiers.gd) used Godot 4.8.beta2.official.cafc17a19 with Balanced scenery, V-Sync off and 1.0 3D scale. Seed 72 selects the factory glow Stik beside the pilot and the blimp trolley. Each camera gets 24 warm-up draws before 50 wall-clock frame intervals. The table shows the **highest camera p95 in milliseconds** per tier. These intervals include the whole view and presentation. Field construction, image writing, flight simulation and camera travel are outside the samples.

[Per-camera medians, p95s, draw calls, submitted primitives and source revisions](frame-times.csv) · [Cameras and counters](../../../../app/scenery/capture_views.gd)

| Host | Renderer | Output / viewport pixels | Low | Medium | High |
| --- | --- | ---: | ---: | ---: | ---: |
| Primis · Linux · UHD 630 | OpenGL Compatibility | 1920 × 1080 | 89.503 | 89.730 | 89.420 |
| Devil · Windows · RTX 3090 | OpenGL Compatibility | 1920 × 1080 | 2.530 | 3.575 | 4.783 |
| Uranio · Linux · RTX 3060 Ti | Vulkan Forward+ | 1920 × 1080 | 6.515 | 6.483 | 8.732 |
| Ángel · macOS · Apple M1 | Metal Mobile | 2560 × 1600 | 34.203¹ | 35.378 | 34.539 |

¹ The Mac timings come from the complete windowed run at `c51432775`. Low predates the factory tail repair. A follow-up on `4b2130307` captured Low and Medium before desktop activity interrupted the run. Those captures provide visual evidence only. Output and viewport matched the built-in Retina panel. The Metal drawable and internal render target were not independently measured. The earlier full-screen trial reported 2880 × 1800 and is excluded.

### Revisions and limitations

The Club files in the final render source `4b21303071e8de4c1aa70fdae4749e21356a3990` match integration revision `e2028574d`. Medium and High assets are identical across the three verification revisions. Uranio ran the final matrix. All 18 PNGs matched the previous run byte for byte. Primis and Devil ran Low on `3c48556d8`, which includes the repaired factory Stik. Later Low changes affected the distant service mesh and two variants absent from seed 72, Honeybee and electric.

Primis ran one process per tier with CPU affinity 0–1. Medium and High used `c51432775`. Two initial runs stopped at the thermal limit during setup. After cooldown the retained runs peaked at 78, 78 and 77 °C. The view behind the Stik was slowest at every setting. These measurements cannot isolate the cost of the parked models or predict flight performance.

Primis Low logged three vehicle texture UID fallbacks. Godot reported four remaining objects at shutdown on Primis Low and Devil, and two audio objects on Uranio. The retained captures had no script errors.

The separate [scene build check](../../../../app/tests/test_scenery_build.gd) exercises the legacy 13-aircraft layout and has an 800 ms warm-build limit. On the shared Linux runner, two paired runs in opposite order measured 788.8 and 804.5 ms for the first warm build on SC-09-R4, and 808.1 and 942.2 ms for the candidate. With the other Godot process gone, the integration checkout passed at 617.8 and 271.7 ms for its two warm builds. The limit was unchanged. These variable timings do not establish a speedup.
