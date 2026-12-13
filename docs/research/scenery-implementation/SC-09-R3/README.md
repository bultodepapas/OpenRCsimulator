# SC-09-R3 · Club waiting bay and pit shelters

The pilot sees the next airplane six metres to the left. The west shelter has a wingless Stik on foam and a separate wing rack. The east shelter has a stationary helicopter and a field trolley with either a display blimp or a wingless jet. The same placements and part contacts apply across the three visible detail settings. [Player controls and design references](../../../plans/parked-club-aircraft.md)

![Six simulator views of the pilot-side aircraft, Club shelter, helicopter bench, maintenance bench and both trolley loads.](club-pits.jpg)

The two captures below use the same camera and different visit seeds. The Corsair keeps its original dark finish under the Club wing bands.

![The Extra 300S on its aluminium main gear beside the Corsair with orange Club Sunburst wing bands.](waiting-bay.jpg)

## Geometry and installation

These are instance-weighted near-mesh triangles, including every parked aircraft, support, chair and trolley in the new inventory. Each cell takes the most expensive combination across all ten waiting aircraft and eligible paints. The resource test loads and counts each tier. The legacy 13-aircraft layout measured 267,988 near triangles before the new dressing. [Inventory test](../../../../app/tests/test_club_pits.gd) · [Original fleet](../SC-09-R1/README.md)

| Trolley load | Lightweight | Standard | Detailed |
| --- | ---: | ---: | ---: |
| Small blimp | 29,233 | 63,878 | 134,558 |
| Large fuselage | 26,942 | 59,404 | 125,082 |
| Parked aircraft disabled | 0 | 0 | 0 |

Each parked aircraft uses one opaque material surface. Compatible paints share geometry. The C++ reducer preserves the three Avanti tire contacts with a 2,195-triangle Lightweight shell. The Corsair uses 4,386 triangles in Lightweight to retain its gear and engine cowl. The Extra has two aluminium gear legs even at the lowest tier. The 36 airplane resources occupy 4,265,813 bytes combined, and the eight equipment GLBs occupy 466,284 bytes. Each field build loads the tier it uses. The original aircraft resources remain available to explicit scenery and old layouts. [Shell cook](../../../../tools/scenery/parked/README.md) · [Equipment cook](../../../../tools/scenery/bake_pit_equipment.py)

## Checks on Linux

The final asset check used revision `dc0532492` on 2026-12-13. Captures used pinned Godot 4.8 beta 2, OpenGL Compatibility on Mesa llvmpipe, 1920 × 1080. To reproduce them, run the [field camera script](../../../../app/scenery/capture_views.gd) with `--club_pits_seed=1 --scenery_quality=high --views=club_waiting,club_trolley,club_heli_bench,hangar_service,hangar_west` after the engine's `--`. For the Corsair and jet fuselage use seed 50, Low, and the first two cameras. In that layout the camera facing the waiting airplane recorded 134 draws with the fleet and 129 with it disabled. The east trolley camera recorded 118 and 114 respectively. These counters cover the whole rendered view. Frame times on an integrated GPU, discrete GPU and Apple Silicon remain unmeasured.

The field solver hit the exposed helicopter rotor and both trolley loads. Probes passed below the rotor and tray. Both RC cars registered contact with the parked Stik's gear and the front caster. The multirotor and airship reproduced their recorded flights after the live field switch was disabled. The isolated Linux release template loaded all 36 exteriors, both trolley loads and their contacts from an isolated 4,462,544-byte pack (SHA-256 `36331cdc2c0dedb6ddef2964a25be374a8bcfcd526077b525d4a4fcb7d5aace3`). [Contact and inventory checks](../../../../app/tests/test_club_pits.gd) · [Multirotor recording](../../../../app/tests/test_mr_flight_log.gd) · [Airship recording](../../../../app/tests/test_airship_flight_log.gd)

The companion renewal compared nine recorded input tapes with their historical solver and exercised both cart layouts in the current airspace. [Admission and replay evidence](../../ai-companions/AFC-02-R6/2026-12-13-club-pits-renewal.json)
