# Mega Stick: model source and integration guide

Experimental aircraft built from the owner's Ultra Stick Blender delivery ([plan](../../../docs/plans/mega-stick.md), [model review](../../../docs/research/mega-stick/2026-12-17-delivery.md), [evidence](../../../docs/research/mega-stick/2026-12-17-evidence.md)). Catalog ID `mega-stick`; visual family `mega-stick`. The MGS-03 GLB supplies the rig, compact hardware, propeller and player paint atlas. All six variants share the [stock covering](#stock-covering-and-structure).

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
7. [split_tailwheel.py](../../../research/mega-stick/split_tailwheel.py) separates the tail wheel from its wire and collar, which the master joins in one mesh. `tailwheel_steering` lies on the rudder hinge line and carries both; only the wheel is under `tailwheel_axle`, so only the wheel spins.

## Stock covering and structure

To port a finish from the Ultra Stick collection, follow the [Mega Stick skin adaptation guide](SKINS.md).

In Home, choose **Mega Stick** → **Variants** → **Change skin**. The [paint registry](../../../app/data/vehicle_paints.json) offers Ruby Film (default), Azure Circuit, Solar Racer and [Blender adaptations](#finishes-from-the-blender-delivery). Azure Circuit and Solar Racer have distinct underside bars. Custom kits retain their original UV shell and [its limitations](#limits).

[Skin quality](SKINS.md#skin-quality-on-mega-stick) sets maps, trim, coating and hardware at build time. Aircraft detail independently controls the structure shown below.

| Aircraft detail | Translucent stock finishes |
| --- | --- |
| Low | Opaque film. A fresh build skips timber. |
| Balanced | Timber visible within 18 m. |
| Full | Timber visible at all distances. |

Solid finishes skip timber. See the [collection table](#procedural-collection) for the frame mode of each procedural interpretation. Armadura Carmesí shows timber only inside fixed wings on Balanced and Full. A live downgrade hides already loaded timber. [Runtime binding](../../../app/aircraft/mega_stick_covering.gd) refreshes the projected shadow in Home and flight when the visible structure changes.

Balanced and Full use [Revision B](../../../docs/research/mega-stick/2026-12-21-mechanical-audit.md) for the engine, gear and both wheels, even with an opaque finish. Four replacement meshes share the existing nodes, section assignments and axle pivots. Low uses the compact hardware in the flight GLB. The Home and flight builders load only the batched libraries. **Explore This Model** opens the individual parts, including the flexing GP123 reeds.

The [generator](../../../research/mega-stick/build_covering.gd) lofts wings and stabilizers from intact sections and closes the aft fuselage around seven measured sections. It groups film and timber by crash section and moving part, with 11 batches per layer on monoplanes and 16 on the biplane. The upper wing’s braces use a separate opaque surface so they cast shadows through clear film.

The versioned visual layers carry a digest of section names, mesh arrays and pivot overrides for the Home geometry cache. The swept models' authored control axes run straight across angled surfaces. Their presentation rotates around the swept leading edges while preserving the rest pose. [build_visual.py](../../../research/mega-stick/build_visual.py) measures the control chords, and so the travel in degrees, from the same swept lines. On 20 December 2026 a Blender 5.2.2 check of the six hash-verified masters found a 102.18 mm aileron chord on both sides after removing sweep (206 mm per source unit). The [assembled model test](../../../app/tests/test_mega_stick_covering.gd) checks that dimension and the direction of travel, including both biplane wings.

### Finishes from the Blender delivery

The [V109_Skin selectors](../../source-deliveries/ultra-stick-delivery/skins-index.csv) below use the neutral pose, with corrections for sweep and extended span. The [procedural film shader](../../../app/assets/vehicle-paints/mega-stick/original.gdshaderinc) handles 2, 3, 6, 44 and 45. It approximates transmission with alpha and edge highlights and omits factory lettering. Selectors 7–12 share the [five-chart projection](../../../app/assets/vehicle-paints/mega-stick/charts.gdshaderinc). Selectors 7 and 8 share hardware. The [procedural collection](#procedural-collection) covers the other 48 selectors. See the [adaptation guide](SKINS.md#check-the-result) for verification and the [original covering checks](../../../docs/research/mega-stick/2026-12-20-covering.md) for their scope.

| Selector | In-game finish | Visual check |
| --- | --- | --- |
| 2 | Prisma | Honey, lagoon, coral and violet panels with gold and petrol trim |
| 3 | Transparente | Clear film without decals, with opaque biplane struts |
| 6 | Rojo clásico | Opaque scarlet, ivory fields and black crosses |
| 7 | [Abisal](../../../tools/skins/recipes.md#mega-stick-abisal) | Opaque teal scales, eyes on both flanks, mirrored wings and tail, luminous cyan and violet dots, pale propeller tips |
| 8 | [Abisal Orgánico](../../../tools/skins/recipes.md#mega-stick-abisal) | Varying scale patterns, raised eyelids, curved gills, rooted fangs, fin rays, cyan patches and a dark painted firewall |
| 9 | [Lazos de Palacio](../../../tools/skins/recipes.md#lazos-de-palacio) | Strawberry ribbons and ivory scallops on both wing faces, tail bows, a champagne tiara with a painted blue gem, pink running gear and pearl blade tips |
| 10 | [Vuelo Rosa](../../../tools/skins/recipes.md#vuelo-rosa) | Crossed pink ribbons on both wing faces and tail, a long fuchsia side stripe, pearl spinner with a blush tip and pink blade bands |
| 11 | [Armadura Carmesí](../../../tools/skins/recipes.md#armadura-carmesí) | Crimson lacquer, champagne metal, three amber windows per half-wing, blue markings and gold spinner and blade tips |
| 12 | [Ojo del Tiempo](../../../tools/skins/recipes.md#ojo-del-tiempo) | Opaque indigo and burgundy film, circular wing seals, brass trim, emerald and amber lights and gold blade tips |
| 44 | Stik Rubí y Cromo | Translucent ruby with ivory fields and reflective crosses |
| 45 | Stik Rubí Cristalino | Clear fields with the final airframe's black crosses. V142 used chrome. V276 moved the wing marks 18 mm outboard and 12 mm forward. |

### Procedural collection

These are original game interpretations of the [delivery notes](../../source-deliveries/ultra-stick-delivery/skins-index.csv). Use the selector to match a neutral Home label to the source. “Clear” means parts of the film reveal structure on Balanced and Full. See the [recipe](../../../tools/skins/recipes.md#mega-stick-procedural-collection) for artistic substitutions, tier behavior and limitations.

| Selector | Home label | Stock ID | Film | Hardware layer | Shell |
| --- | --- | --- | --- | --- | --- |
| 0 | Acuario cristal | `acuario_cristal` | glass | coral | Clear |
| 1 | Verde clásico | `verde_clasico` | panels | jade | Clear |
| 4 | Curare Jade | `curare_jade` | panels | jade | Solid |
| 5 | Plata estelar | `plata_estelar` | panels | red | Solid |
| 13 | Invierno bordado | `invierno_bordado` | panels | winter | Solid |
| 14 | Cromo espejo | `cromo_espejo` | panels | chrome | Solid |
| 15 | Cromo texturado y bronce | `cromo_bronce` | panels | bronze | Solid |
| 16 | Cromo y bronce · placa con film | `cromo_placa` | panels | bronze | Solid |
| 17 | Chapa remachada | `chapa_remachada` | panels | bronze | Solid |
| 18 | Ojiva carbono y hélice de hierro | `carbono_hierro` | panels | graphite | Solid |
| 19 | Ojiva de fibra de carbono negra | `carbono_negro` | panels | twill | Solid |
| 20 | Derrame Cromático | `derrame` | glass | spill | Clear |
| 21 | Derrame · carbono negro interior | `derrame_carbono` | glass | spill | Clear |
| 22 | Derrame · metales pulidos | `derrame_plata` | glass | spill | Clear |
| 23 | Derrame · policromía interior | `derrame_policromo` | glass | spill | Clear |
| 24 | Policromía · spinner azul y coral | `derrame_cobalto` | glass | cobalt | Clear |
| 25 | Cristal interior | `cristal_interior` | glass | cobalt | Clear |
| 26 | Cristal · rines y spinner | `cristal_rines` | glass | glass | Clear |
| 27 | Cristal · tripala carbono y tren acrílico | `cristal_acrilico` | glass | acrylic | Clear |
| 28 | Cristal · goma principal afinada | `cristal_goma` | glass | acrylic | Clear |
| 29 | Acuario · proa de estrella de mar | `acuario_coral` | glass | coral | Clear |
| 30 | Libélula Anax · sólo piel | `anax` | glass | jade | Clear |
| 31 | Dona Exprés / Cielo y Rosquilla | `dona_expres` | display | icing | Solid |
| 32 | Correo estelar | `correo_estelar` | display | mint | Solid |
| 33 | Orbital Courier | `orbital_courier` | display | mint | Solid |
| 34 | Hangar gris | `hangar_gris` | display | shuttle | Solid |
| 35 | Cruz alpina | `cruz_alpina` | display | red | Solid |
| 36 | Azul y oro | `azul_oro` | display | navy | Solid |
| 37 | Aire 37 | `aire_37` | display | red | Solid |
| 38 | Tigres Voladores | `tigres` | display | olive | Solid |
| 39 | Tigres Voladores · Taller | `tigres_taller` | display | olive | Solid |
| 40 | Tigres Voladores · Verde Ahumado | `tigres_humo` | display | olive | Clear |
| 41 | Tigres Voladores · Verde Ahumado · cantos repasados R2 | `tigres_humo_r2` | display | olive | Clear |
| 42 | Tigres Voladores Digital | `tigres_digital` | display | olive | Clear |
| 43 | Tigres Voladores Marino Digital | `tigres_marino` | display | marine | Clear |
| 46 | Plumas de Vuelo | `plumas` | plumes | indigo | Solid |
| 47 | Plumas de Vuelo · Edición Exhibición | `plumas_exhibicion` | plumes | indigo | Solid |
| 48 | Plumas de Vuelo · Perfil de Águila | `perfil_aguila` | plumes | indigo | Solid |
| 49 | Plumas de Vuelo · Águila de Luz | `aguila_luz` | plumes | indigo | Solid |
| 50 | Águila de Luz · Cola en Abanico | `aguila_abanico` | plumes | indigo | Solid |
| 51 | Águila de Luz · Espectro | `aguila_espectro` | plumes | azure | Solid |
| 52 | Águila de Luz · Perfil Real | `aguila_perfil` | plumes | azure | Solid |
| 53 | Águila · Carriles | `aguila_carriles` | plumes | azure | Solid |
| 54 | Águila de Luz · Pico y Abanico | `aguila_pico` | plumes | azure | Solid |
| 55 | Águila de Luz · Film translúcido | `aguila_film` | plumes | azure | Clear |
| 56 | Orbital blanco | `orbital_blanco` | plumes | shuttle | Solid |
| 57 | Orbital · Teselas | `orbital_teselas` | plumes | shuttle | Solid |
| 58 | Orbital · Reentrada | `orbital_reentrada` | plumes | shuttle | Solid |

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

For the stock layers alone, after importing the exploration packs, run from the repository root on an admitted host. Omit the final `-- --check` to regenerate the eighteen compressed mesh libraries.

```sh
python3 tools/godot/run_checked.py --timeout 100 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/mega-stick/build_covering.gd" -- --check
```

## Limits

- The flight engine is a static batch behind the animated propeller. Individual internals, radio, fuel and linkage demonstrations belong to Explore This Model. Performance and owner acceptance remain open.
- Existing custom kits still use the original remeshed UV surface and can show [streaks and gaps](../../../docs/research/mega-stick/2026-12-17-low-tier.md#open-skin-defect-mgs-04). The new stock geometry has no compatible player atlas.
- The R168 retract hardware on the low wing, both swept wings and the biplane stays deployed. Their simulation data declares fixed taildragger gear.
- Control travel is one trailing-edge distance for all variants, turned into degrees with each measured chord. No clearance sweep has been run.
- Flight data is an estimate: Ugly Stik family aerodynamics at geometric similarity, Ultra Stick 25e identified lateral totals, the Big Gasser's estimated GP123 curve. Pitch inertia is 2.6 times the scaled Ultra Stick 25e because of the heavy engine and tail ballast.
