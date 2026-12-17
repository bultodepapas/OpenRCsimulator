# Mega Stick: model source and integration guide

Experimental aircraft built from the owner's Ultra Stick Blender delivery ([plan](../../../docs/plans/mega-stick.md), [model review](../../../docs/research/mega-stick/2026-12-17-delivery.md), [evidence](../../../docs/research/mega-stick/2026-12-17-evidence.md)). Catalog ID `mega-stick`; visual family `mega-stick`. This tier is the **Low** tier (MGS-03): an opaque skin with the delivered finish baked in, moving control surfaces, a spinning propeller and wheels, and no interior.

## Origin and identity

| Item | Source |
| --- | --- |
| Master | High-wing scene `Ultra_Stick_Lite_V249_Ala_Alta.blend`, SHA-256 `0db1b168…c2af1a`, kept outside Git ([custody](../../source-deliveries/ultra-stick-delivery/README.md)) |
| Inventory | [source-inventory-high-wing.json](source-inventory-high-wing.json), by [inventory.py](../../../research/mega-stick/inventory.py) |
| Derivation | [derive_low.py](../../../research/mega-stick/derive_low.py) writes the runtime GLB and [derive-low-report.json](derive-low-report.json) (export map, measured pivots, triangle counts, GLB hash) |
| Runtime GLB | [mega-stick.glb](../../../app/assets/aircraft/mega-stick/mega-stick.glb) and its import sidecar |
| Geometry and bindings | [geometry.json](geometry.json), [model-bindings.json](model-bindings.json) and [mega_stick_geometry.gd](../../../app/aircraft/mega_stick_geometry.gd), by [build_visual.py](../../../research/mega-stick/build_visual.py) |
| Flight data | [mega_stick.json](../../../app/data/aircraft/mega_stick.json) and [wheel profiles](../../../app/data/ground/mega_stick/wheel_profiles.json), by [build_aircraft.py](../../../research/mega-stick/build_aircraft.py) |
| Installation | Owner decision MGS-D3 (17 December 2026): GP123 with a 26×12 three-blade propeller, main gear 70 mm longer, tail ballast |

## Frame and datum

Metres; +X right, +Y up, nose −Z. D0 is the wing-root leading edge on the centreline at leading-edge height. The thrust line is 74 mm below D0. The aircraft data uses `[x_aft, y_right, z_up] = [z_model, x_model, y_model + 0.0742]`; `geometry.json` records the exact value. The master's 6.17° ground attitude is removed; the generator works in the root's own frame.

The master names parts at +Y with *Izq* and *Babor* (left, port), but +Y is the pilot's right in its right-handed frame. Sides here come from geometry.

## How the Low tier is made

1. Survey: rays from 120 directions with every surface opaque. Objects with at least 20 first hits are kept; 993 of 1,449 objects are never seen and are dropped.
2. Groups by pivot and name: each control surface follows its `CTRL_*` pivot; the propeller and spinner follow the crankshaft; wheels follow their axles; the engine, gear and fixed sections follow names and position.
3. Airframe groups (fuselage, wing halves, tail, control surfaces): thicken open sheets by 1.6 mm, voxel-remesh at 2.6 mm, drop shells no ray reaches, project the skin back onto the original surfaces, decimate, unwrap, and bake the covering's colour (skin-zone and film materials only) into one 2048 px atlas on the GPU.
4. Mechanical groups (engine, propeller, spinner, wheels, gear) keep decimated meshes with simple metal, carbon, rubber and plastic materials chosen from source material names.
5. Pivots come from driving the master's own control properties (10°) and reading the turn. Each `*_hinge` node's +X makes the app's positive angle move the trailing edge up (ailerons, elevator), right (rudder) or down (flaps). The thrust axis comes from the crankshaft's own animation.
6. MGS-D3 is applied to the derived meshes: the drawn 23 in propeller is scaled about the hub to 26 in, and the main gear strap is stretched 70 mm below its mount with the wheels.

## Regenerate

The derivation needs the master, the pinned Blender 5.2.2, about 12 GB of memory at peak (16 GB hosts or more) and a GPU for the bake; the whole run takes about 16 minutes on an RTX 3090. Use the 64 GB Windows workstation ([host limits](../../../docs/tools/test-hosts.md)).

```sh
blender -b --factory-startup --disable-autoexec <master> --python research/mega-stick/derive_low.py -- --out <dir>
cp <dir>/mega-stick-low.glb app/assets/aircraft/mega-stick/mega-stick.glb
cp <dir>/derive-low-report.json assets/aircraft/mega-stick/derive-low-report.json
python3 research/mega-stick/build_visual.py
python3 research/mega-stick/build_aircraft.py
python3 research/aircraft-standardization/build_models.py
```

Then re-import in Godot and refresh the downstream generators listed in the [model package guide](../../../docs/aircraft/model-packages.md#regenerate-and-verify). `build_visual.py --check` and `build_aircraft.py --check` run without Blender.

## Limits

- Low tier only. The Balanced and Full tiers with visible structure, servos and linkages are MGS-08.
- The skin is a remeshed shell: hinge gaps, small hardware and fine relief are lost; colours come from a bake of the delivered finish's covering.
- Under a low sun the wing and rear fuselage show streaks along the span from the remeshed geometry ([open defect](../../../docs/research/mega-stick/2026-12-17-low-tier.md#open-skin-defect-mgs-04)).
- Control ranges convert the HAN2365 high-rate throws with chords measured on this mesh. No clearance sweep has been run.
- Flight data is an estimate: Ugly Stik family aerodynamics at geometric similarity, Ultra Stick 25e identified lateral totals, the Big Gasser's estimated GP123 curve. Pitch inertia is 2.6 times the scaled Ultra Stick 25e because of the heavy engine and tail ballast.
