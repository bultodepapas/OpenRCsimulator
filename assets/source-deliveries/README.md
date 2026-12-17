# Source deliveries

This directory groups the source packages below. The owner-supplied packages preserve delivered file bytes, license files and names; the Poly Haven barrier is an independently downloaded CC0 source. Current asset guides, manifests and integration evidence are linked below; they describe the repository's prepared or runtime copies.

| Package | Supplied files | Current asset reference |
| --- | --- | --- |
| HX-700 original source | [hx-700-original](hx-700-original/) | [source manifest](../aircraft/hx-700/source-manifest.json) · [helicopter guide](../../docs/HELICOPTER.md) |
| HX-700 articulated source | [hx-700-articulated](hx-700-articulated/) | [asset guide](../aircraft/hx-700/articulated/README.md) · [HELI-25b source audit](../../docs/research/helicopter/HELI-25b/README.md) |
| Ventage Jet Blender source | [ventage-jet](ventage-jet/) | [asset guide](../aircraft/avanti-s-a200/README.md) · [source manifest](../aircraft/avanti-s-a200/source-manifest.json) · [aircraft guide](../../docs/AVANTI-S-PLAN.md) |
| Turbo Timber Evolution original source | [turbo-timber-evolution-original](turbo-timber-evolution-original/) | [R1 intake evidence](../../docs/research/timber-integration/TT-00-R1/README.md) · [integration guide](../../docs/TIMBER-INTEGRATION-PLAN.md) |
| Turbo Timber Evolution R2 source | [turbo-timber-evolution-r2](turbo-timber-evolution-r2/) | [asset guide](../aircraft/turbo-lumber-evolution/README.md) · [source manifest](../aircraft/turbo-lumber-evolution/source-manifest.json) · [TT-19 evidence](../../docs/research/timber-integration/TT-19/README.md) |
| Extra 300 EP | [Owner delivery](../../EXTRA%20300%20Electric/) | [Model, generation and verification](../../research/extra-300-electric/README.md) |
| Bisonte MT8 source | [mt8-bisonte](mt8-bisonte/) | [source manifest](../vehicles/mt8-bisonte/source-manifest.json) · [vehicle guide](../../research/rc-monster-truck/README.md) |
| MONSTER CAR 2 source | [monster-car-2](monster-car-2/) | [asset guide](../vehicles/monster-car-2/README.md) · [source manifest](../vehicles/monster-car-2/source-manifest.json) · [vehicle guide](../../research/rc-monster-truck/README.md) |
| F4U Corsair g1.3 game source (1:4.5) | [f4u-corsair-g1-3](f4u-corsair-g1-3/) | [asset guide](../aircraft/f4u-corsair-250/README.md) · [source manifest](../aircraft/f4u-corsair-250/source-manifest.json) · [F4U-04 review](../../docs/research/f4u-corsair/F4U-04/README.md) |
| Skywalker X8 r4 game source (X8 flying wing; images and demo omitted, zip kept local) | [skywalker-x8-r4](skywalker-x8-r4/) | [asset guide](../aircraft/skywalker-x8/README.md) · [source manifest](../aircraft/skywalker-x8/source-manifest.json) · [X8 plan](../../docs/X8-PLAN.md) |
| O.S. MAX 61 SF engine, mount, carburettors and propellers (Ugly Stik) | [Blender scene copies](glow-engine-61/README.md) | [complete owner package](glow-engine-61/owner-package/LEEME.txt) · [Ugly Stik asset guide](../aircraft/ugly-stik-60/README.md) |
| Radiolink T12D transmitter (owner draft) | [radiolink-t12d](radiolink-t12d/) | [package notes](radiolink-t12d/README.md) · [SC-HUM-01 evidence](../../docs/research/scenery-implementation/SC-HUM-01/README.md) · [generator](../../tools/scenery/population/generate_people.py) |
| RC blimp 5 m: three skins (Tiburón Blanco, Histórico, Cromo Carbono Azul) | [rc-blimp-5m](rc-blimp-5m/) | [asset guide](../aircraft/rc-blimp-5m/README.md) · [source manifest](../aircraft/rc-blimp-5m/source-manifest.json) · [airship plan](../../docs/plans/rc-airship.md) |
| Poly Haven concrete road barrier | [concrete-road-barrier-polyhaven](concrete-road-barrier-polyhaven/) | [source manifest](concrete-road-barrier-polyhaven/source-manifest.json) · [runtime LOD2](../../app/assets/landscape/track-barrier/concrete-road-barrier-lod2.glb) · [export script](../../tools/landscape/export_track_barrier_lod.py) |
| Ultra Stick Blender delivery (six airframes, 59 finishes, GP123/WJ-71; `.blend` files kept outside Git) | [ultra-stick-delivery](ultra-stick-delivery/README.md): manifests and hashes only | [Mega Stick plan](../../docs/plans/mega-stick.md) · [model review](../../docs/research/mega-stick/2026-12-17-delivery.md) |

## Aircraft Blender scene index

The links below locate the aircraft and helicopter `.blend` files in this repository. Revisions are kept separately; this index does not select a runtime asset. The O.S. 61 scenes are byte-for-byte copies of the [complete package](glow-engine-61/owner-package/LEEME.txt). Other delivered scenes remain in their original package directories.

| Aircraft or part | Blender scenes |
| --- | --- |
| Vantage Jet / Avanti S | [owner delivery](ventage-jet/avanti_s.blend) · [prepared source](../aircraft/avanti-s-a200/source/avanti_s.blend) · [game scene](../aircraft/avanti-s-a200/game/avanti_s_game.blend) |
| F4U Corsair | [g1.3](f4u-corsair-g1-3/f4u_corsair/g1_3/source/aircraft_game.blend) · [g1.13](f4u-corsair-g1-13/f4u_corsair/g1_13/source/aircraft_game.blend) · [g2.1](f4u-corsair-g2-1/f4u_corsair/g2_1/source/aircraft_game.blend) · [g2.2](f4u-corsair-g2-2/f4u_corsair/g2_2/source/aircraft_game.blend) |
| Skywalker X8 flying wing | [r4](skywalker-x8-r4/skywalker_x8/r4/source/aircraft_game.blend) |
| Turbo Timber Evolution | [original v12](turbo-timber-evolution-original/turbo_timber_evolution_v12.blend) · [r1](turbo-timber-evolution-original/turbo_timber_evolution/r1/source/aircraft.blend) · [r2](turbo-timber-evolution-r2/turbo_timber_evolution_r2/r2/source/aircraft_game.blend) |
| HX-700 helicopter | [original](hx-700-original/HX-700_Helicoptero_RC.blend) · [articulated](hx-700-articulated/HX-700_Helicoptero_RC_1.blend) |
| Ugly Stik O.S. 61 engine and propellers | [eight copied scenes with checksums](glow-engine-61/README.md) |
