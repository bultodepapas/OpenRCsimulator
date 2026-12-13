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

All twelve Low aircraft files and five Low equipment files match the preceding revision byte for byte. The full set of new aircraft shells occupies 14,279,280 bytes, and all fifteen equipment GLBs occupy 1,271,020 bytes. The combined increase over R3 is 10.3 MiB. In High, factory-painted Stiks, the Avanti, Mustang and Turbo Lumber also reuse stock textured snapshots already in the distribution. Five resource paths are reused this way, including the service Stik. An isolated Linux release-template run loaded 40 reachable aircraft resources and 15 equipment resources for both loads from a 34,896,272-byte pack. Pack SHA-256 `3878343c8329b102651f5826ea1c5b757293ffd01a37d8d11909d9a7fbd22668`. [Native mesh cook](../../../../tools/scenery/parked/README.md)

## Render comparison

The final render source is `32474c85dc7f80db707b5a8ff217673872ed7a5d`. The first Intel comparison at `9c13c0e61` exposed blurred Stik wing markings in Medium. The final Medium shell embeds a mipmapped 512 × 112 crop of the original wing covering and still draws in one surface. Low and the factory High snapshot use their original finishes. Seed 72 keeps the factory-painted glow Ugly Stik beside the pilot and the small blimp on the trolley. The test builds the production field once per pit detail level with balanced scenery. Four stationary cameras look at the waiting airplane, helicopter worktop, mechanic’s bench and trolley. Each angle has 24 warm-up draws after positioning, followed by 50 measured inter-frame wall intervals. Times include CPU, GPU and presentation. Field construction and PNG writing occur outside the sampling window. The requested V-Sync setting is Off. The fixture excludes flight simulation, pilot input and camera travel. [Rendered fixture](../../../../app/tests/check_club_pit_tiers.gd) · [Cameras and counters](../../../../app/scenery/capture_views.gd)
