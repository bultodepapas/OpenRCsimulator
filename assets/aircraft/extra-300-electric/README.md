# Extra 300 EP: geometry and model bindings

Catalog ID and visual family `extra-300-electric`. The [aircraft record](../../../research/extra-300-electric/README.md) covers the flight model, detail levels, breakup and rebuild steps. This page says where the files in this folder come from.

| Item | Source |
| --- | --- |
| Master | The owner's delivery in [EXTRA 300 Electric](../../../EXTRA%20300%20Electric/), in Git since 30 November 2026. Its [audit](../../../EXTRA%20300%20Electric/Auditoria_Extra300.md) names Roger Hardie's plan as the main drawing |
| Input | `Extra300_completo.glb` from that delivery. `Extra300_mandos_animado.glb` supplies the motion of servo arms, pushrods and clevises |
| Generator | [build_visual.py](../../../research/extra-300-electric/build_visual.py) with its [pinned requirements](../../../research/extra-300-electric/requirements.txt) |
| [geometry.json](geometry.json) | Input and output hashes, datum, dimensions, pivots and scene counts. Written by the generator, with a [GDScript copy](../../../app/aircraft/extra_300_electric_geometry.gd) |
| [model-bindings.json](model-bindings.json) | Controls, propeller and crash sections. Written by the generator and read by [build_models.py](../../../research/aircraft-standardization/build_models.py) |
| Runtime model | [extra-300-electric.glb](../../../app/assets/aircraft/extra-300-electric/extra-300-electric.glb) and its import sidecar |

**Do not edit the JSON files by hand.** Change the generator, then run [the listed checks](../../../research/extra-300-electric/README.md#regenerate-and-verify).

## Frame and datum

Metres, +X right, +Y up, nose −Z. The origin is the wing-root leading edge on the centreline, at chord height. The thrust line is 34.15 mm above it. Aircraft data uses `[x_aft, y_right, z_up] = [z_model, x_model, y_model − 0.03415]`.

## Rights

Git records the owner's delivery. It does not record the terms of the model, its artwork or the plan. See the [asset register](../../../ASSET-LICENSES.md).
