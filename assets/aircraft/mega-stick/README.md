# Mega Stick: model source and integration guide

Experimental aircraft built from the owner's Ultra Stick Blender delivery ([plan](../../../docs/plans/mega-stick.md), [model review](../../../docs/research/mega-stick/2026-12-17-delivery.md), [evidence](../../../docs/research/mega-stick/2026-12-17-evidence.md)). Catalog ID `mega-stick`; visual family `mega-stick`. The MGS-03 GLB supplies the rig, engine, propeller, wheels and player paint atlas. All six variants also have a [stock covering](#stock-covering-and-structure).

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

## Stock covering and structure

[MGS-04/08 generator](../../../research/mega-stick/build_covering.gd) reads each imported exploration pack in the same datum. The old remesh and some decimated exploration sheets have holes or folded faces. The generator lofts each constant-chord wing from the full tip section in unswept coordinates, cuts it at the aileron and mirrors the intact horizontal stabilizer section. Behind the wing it joins seven rectangular sections measured around the frame. The tail seat locates the taper in each variant, with extra clearance for the low wing. It batches film and timber separately by crash section and moving part, including the upper wing. Each layer has 11 batches per monoplane and 16 on the biplane. The biplane’s upper wing keeps its braces on a separate opaque surface so they cast shadows through clear film. The detailed explorer scene stays out of flight.

[Runtime binding](../../../app/aircraft/mega_stick_covering.gd) uses the same stock selection on every variant. Ruby Film shows the wood through red covering. Azure Circuit and Solar Racer use rest-space markings and different bars on each underside. **Aircraft detail** controls the structure. Low builds opaque film without loading timber. Under translucent coverings, Balanced draws timber within 18 m and Full retains it at all distances. Rojo clásico skips the concealed timber at all three levels. The 18 m cutoff follows the Extra's existing setting pending GPU qualification. A live downgrade hides an already loaded frame to keep node references stable. Home and flight refresh the projected silhouette when the visible assembly changes.

The versioned visual layers carry a digest of section names, mesh arrays and pivot overrides for the Home geometry cache. The swept models' authored control axes run straight across angled surfaces. Their presentation rotates around the swept leading edges while preserving the rest pose. The GLB, model manifest, paint kit identity, collision geometry and flight data remain unchanged. On 20 December 2026 a Blender 5.2.2 check of the six hash-verified masters found a 102.18 mm aileron chord on both sides after removing sweep (206 mm per source unit). The [assembled model test](../../../app/tests/test_mega_stick_covering.gd) checks that dimension and the direction of travel, including both biplane wings.

### Finishes from the Blender delivery

The [film shader](../../../app/assets/vehicle-paints/mega-stick/original.gdshaderinc) adapts five [V109_Skin selectors](../../source-deliveries/ultra-stick-delivery/skins-index.csv) from the material groups in the delivered high-wing master. It maps the neutral pose back to source units, compensates for sweep and adjusts the bands for the extended span. It approximates film transmission with alpha and edge highlights and omits factory lettering. The stock default remains Ruby Film.

| Selector | In-game finish | Visual check |
| --- | --- | --- |
| 2 | Prisma | Honey, lagoon, coral and violet panels with gold and petrol trim |
| 3 | Transparente | Clear film without decals, with opaque biplane struts |
| 6 | Rojo clásico | Opaque scarlet, ivory fields and black crosses |
| 44 | Stik Rubí y Cromo | Translucent ruby with ivory fields and reflective crosses |
| 45 | Stik Rubí Cristalino | Clear fields with the final airframe's black crosses. V142 used chrome. V276 moved the wing marks 18 mm outboard and 12 mm forward. |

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

For the stock layers alone, after importing the exploration packs, run from the repository root on an admitted host. Omit the final `-- --check` to regenerate the twelve compressed mesh libraries.

```sh
python3 tools/godot/run_checked.py --timeout 100 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/mega-stick/build_covering.gd" -- --check
```

## Limits

- Balanced and Full expose wood. Working servo linkages, radio, fuel and the detailed engine remain open, along with hardware budgets and owner acceptance.
- Existing custom kits still use the original remeshed UV surface and can show [streaks and gaps](../../../docs/research/mega-stick/2026-12-17-low-tier.md#open-skin-defect-mgs-04). The new stock geometry has no compatible player atlas.
- The R168 retract hardware on the low wing, both swept wings and the biplane stays deployed. Their simulation data declares fixed taildragger gear.
- Control ranges still use the original chord estimates. The swept variants need a separate throw and flight validation pass. No clearance sweep has been run.
- Flight data is an estimate: Ugly Stik family aerodynamics at geometric similarity, Ultra Stick 25e identified lateral totals, the Big Gasser's estimated GP123 curve. Pitch inertia is 2.6 times the scaled Ultra Stick 25e because of the heavy engine and tail ballast.
