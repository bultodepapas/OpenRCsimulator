# Club pit detail on desktop GPUs

SC-09-R4, 2026-12-13. The stock Club has three independently loadable levels of exterior detail. The field still selects the airplane, paint and cart load once per visit. [Player controls](../../../plans/parked-club-aircraft.md) · [Previous version](../SC-09-R3/README.md)

## Geometry and storage

The inventory check loads every eligible waiting airplane and paint. Each count includes the airplane beside the pilot, the shelter fleet, the helicopter, the loaded trolley, the folded chair and the wing rack. Counts are instance-weighted at the nearest mesh level. [Inventory and contact checks](../../../../app/tests/test_club_pits.gd)

| Largest installed inventory | Low | Medium | High |
| --- | ---: | ---: | ---: |
| Blimp on trolley | 29,233 | 199,846 | 373,135 |
| Jet fuselage on trolley | 26,942 | 185,766 | 352,613 |
| Parked aircraft switched off | 0 | 0 | 0 |

The two furnished shelter prefabs add 10,500, 12,156 and 14,964 triangles respectively, before the scenery builder attaches local planting. Each shelter keeps one material surface. Medium and High use the existing textured crew outfits with different screen-space LOD bias.

All twelve Low aircraft files and five Low equipment files match the preceding revision byte for byte. The full set of new aircraft shells occupies 14,271,650 bytes, and all fifteen equipment GLBs occupy 1,271,020 bytes. The combined increase over R3 is 10.3 MiB. In High, factory-painted Stiks, the Avanti, Mustang and Turbo Lumber also reuse stock textured snapshots already in the distribution. Five resource paths are reused this way, including the service Stik. An isolated Linux release-template run loaded 40 reachable aircraft resources and 15 equipment resources for both loads from a 34,887,032-byte pack. Pack SHA-256 `55252bbb692102fb3e25bf62eebba41ceb31a8c0c29f484a9cdf1fdf8cec79a3`. [Native mesh cook](../../../../tools/scenery/parked/README.md)

## Render comparison

The rendered candidate is `9c13c0e6107f28ad9ed3171ce329163b0899cd0b`. Seed 72 keeps the factory-painted glow Ugly Stik beside the pilot and the small blimp on the trolley. The test builds the production field once per pit detail level with balanced scenery. Four stationary cameras look at the waiting airplane, helicopter worktop, mechanic’s bench and trolley. Each angle has 24 warm-up draws after positioning, followed by 50 measured inter-frame wall intervals. Times include CPU, GPU and presentation. Field construction and PNG writing occur outside the sampling window. The requested V-Sync setting is Off. The fixture excludes flight simulation, pilot input and camera travel. [Rendered fixture](../../../../app/tests/check_club_pit_tiers.gd) · [Cameras and counters](../../../../app/scenery/capture_views.gd)
