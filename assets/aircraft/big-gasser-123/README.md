# Big Gasser 123: source models, geometry and bindings

Catalog ID and visual family `big-gasser-123`. A fictional 2.64 m gasoline aerobat made from the owner's electric Extra 300 v19 models. The [plan](../../../docs/plans/big-gasser.md) covers flight, sound, smoke and open work.

| Item | Source |
| --- | --- |
| [source](source/) | The four LOD2 exports of the owner's v19 delivery: Base, Hot Rod, Delirio and Transparent. The rest of the delivery stays [outside Git](../../../docs/research/big-gasser/2026-12-16-delivery.md#access-and-identity) |
| Generator | [build_visual.py](../../../research/big-gasser/build_visual.py). It needs Linux x86_64, its [pinned requirements](../../../research/big-gasser/requirements.txt) and the project's Blender. Its header lists the steps |
| [geometry.json](geometry.json) | Input and output hashes, datum, dimensions, pivots and the four finishes. Written by the generator, with a [GDScript copy](../../../app/aircraft/big_gasser_123_geometry.gd) |
| [model-bindings.json](model-bindings.json) | Controls, propeller and crash sections. Written by the generator and read by [build_models.py](../../../research/aircraft-standardization/build_models.py) |
| Runtime models | One GLB per finish in [the app](../../../app/assets/aircraft/big-gasser-123/) |
| Flight data | [big_gasser_123.json](../../../app/data/aircraft/big_gasser_123.json), by [build_aircraft.py](../../../research/big-gasser/build_aircraft.py) |

**Do not edit the JSON files by hand.** Change the generator, then run it with `--check` and run [test_visual.py](../../../research/big-gasser/test_visual.py), which needs only Python.

## Frame and scale

Metres, +X right, +Y up, nose −Z. The origin is the wing-root leading edge on the centreline, at chord height. The donor is enlarged uniformly by 2.6416/1.029. The thrust line is 87.67 mm above the origin.

## What is provisional

The model keeps the electric donor's details. Its enlarged 9×6E blades stand in for the gasoline propeller. Servo arms and linkages that do not follow the controls correctly are hidden.

## Rights

On 16 December 2026 the owner confirmed permission to publish the four finishes and their four source GLBs in the public OpenRC repository. The [delivery record](../../../docs/research/big-gasser/2026-12-16-delivery.md#access-and-identity) holds that confirmation. No other terms are recorded. See the [asset register](../../../ASSET-LICENSES.md).
