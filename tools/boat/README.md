# Sprint 460 geometry

[RCB plan](../../docs/plans/rc-speedboat.md) · [Research and reference limits](../../docs/research/rc-speedboat/README.md) · [Blender setup](../blender/README.md)

The original [Blender generator](build.py) is the source of the [GLB](../../app/assets/vehicles/boat/boat.glb). It uses no third-party meshes or textures. Dimensions are design estimates. The 460 × 135 mm V hull uses the same quartic keel, chine and beam equations as the [boat model](../../app/physics/boat/model.gd). The physical volume excludes the raised hatch, thin rub rail, antenna, latch and running gear. The stem closes 0.23 mm short of the theoretical point to avoid a degenerate section.

The [bench cradle](../../app/assets/vehicles/boat/cradle.glb) is a separate Home resource. Its two padded arches follow the V at 91 mm aft and 110 mm forward of the CG. The four `foot_*` anchors sit 99 mm below the CG and leave 33 mm below the rudder. Home uses the soles for placement and contact shading on the pit table. The ride loads only the boat.

The tubular rails draw on [Arrow Shark's metal boat stand](https://arrowshark.com/2020/goods.php?id=237) and the hull protection on [Enforcer's padded stand](https://enforcerrcboats.com/product/heavy-duty-boat-stand/). The arch profiles, dimensions and number plates are original Sprint geometry.

From the repository root, run this small mesh export with Blender 5.2.2, then import with the project's pinned Godot engine on an admitted host.

```sh
blender -b -t 1 --factory-startup --python-exit-code 1 --python tools/boat/build.py
```

Append `-- --blend /absolute/scratch/Sprint460.blend` to save the editable hull and cradle with individual paint materials before batching. Keep the working file outside the app. The game export uses per-corner colour for the opaque enamel, retaining separate steel and smoked glazing. The race number 46 is built from polygons on each side and the deck. There are no texture files to install.

## Stock paint

Use [God Test boat paints](../godtest/README.md#boat-paints) for an automated Home → Club lake → Home check. Run [the stock preview](../skins/README.md#develop-a-stock-skin) to compare all finishes with Factory at the same camera angle, lighting and tier.

Home → Hangar → Boats → Sprint 460 → Change skin offers Factory, **Marea Eléctrica** and **Latón Remachado**. Use the favorite button to pin the startup choice. Direct boat launches use Factory.

The [registry](../../app/data/vehicle_paints.json) binds both custom finishes to Sprint enamel. Keep the original face colours and the hull and hatch node names. Both paints use the rest position in millimetres and treat red, white, turquoise and dark blue as masks. Part 1 wraps the hull, part 2 carries the stripe across the lid and part 0 recolours the stand and fittings. All tiers share geometry, the number and the original metal and canopy materials. The Blender and GLB files retain the factory finish.

- [Marea Eléctrica](../../app/assets/vehicle-paints/sprint-460/marea.gdshader) drops the checker pattern, pinline and clearcoat on Low.
- [Latón Remachado](../../app/assets/vehicle-paints/sprint-460/laton.gdshader) pairs brushed brass with satin aluminium panels and polished stainless trim. Its rivet rows follow the rub rail and chine. Keep the height formula in sync with `section()` in [build.py](build.py). The [material](../../app/assets/vehicle-paints/sprint-460/laton.tres) uses the shared Metal 009 roughness map. Low keeps the seams and rivet colour, skipping the texture sample and the domed normal detail.

### Manta 720 Electric

Choose **Hangar → Boats → Manta 720 Electric → Change skin**. Factory restores the original GLB. Only the electric ID offers these three additional finishes. The Nitro shares the mesh and retains its original colours.

- [Caoba Náutica](../../app/assets/vehicle-paints/manta-720/caoba.gdshader) simulates varnished mahogany, pale maple seams and brass inlay. Check the port number oval and starboard compass against the raised deck graphics.
- [Arrecife](../../app/assets/vehicle-paints/manta-720/arrecife.tres) wraps an [original vector illustration](../../app/assets/vehicle-paints/manta-720/arrecife.svg) over the deck. Each SVG unit represents one millimetre. The origin of the boat is at (300, 200), with the bow pointing right. Keep the koi clear of the port vents and the wave crest on the opposite float. Import with mipmaps.
- [Pulso Boreal](../../app/assets/vehicle-paints/manta-720/boreal.gdshader) projects a polar sky over two mountain ridges. Low retains the crescent, peaks and aurora while omitting fine trees and star spikes.

These are original OpenRC designs. The mesh has no UVs. The [shared projection](../../app/assets/vehicle-paints/manta-720/manta.gdshaderinc) uses rest millimetres. Map all five enamel slots on `hull` to the same finish with part numbers 1–5 so the art crosses the factory stripes and raised plates. Bind the moving `lower_unit` separately. The stand and propeller share material names with the hull, so use node bindings. Leave the clear shield, mechanical fittings and the stand alone. Run [the preview and tier checks](../skins/README.md#develop-a-stock-skin), `test_home_vehicle_roster.gd` and `test_boat_home.gd` after changing the paint bindings or the Blender export.

## Water detail

Run `python3 tools/boat/water.py` with NumPy to regenerate the [256 × 256 data texture](../../app/assets/vehicles/boat/water_detail.png). The [generator](water.py) uses a fixed seed and integer Fourier modes to make the boundaries periodic. Red and green encode signed surface slopes around 0.5. Blue holds a separate turbulent foam mask with air pockets. Keep the texture linear and lossless with mipmaps enabled. The [lake](../../app/render/lake/water.gdshader) and [wake](../../app/vehicles/boat/wake.gdshader) sample the same resource at different scales. Use the [capture procedure](../../research/rc-speedboat/README.md#rendered-inspection) to compare calm water and waves.

## Coordinates and presentation

Blender coordinates are millimetres in the design functions, converted to metres before export. Blender +Y maps to Godot −Z forward. The origin is the loaded CG, 147.2 mm ahead of the transom and 34 mm above the keel. Preserve the shaft and rudder pivots at 180 and 205 mm aft of CG, both 46 mm below it. Each closed component is checked for manifold edges and triangle area. The GLB contains separate fittings and overlapping shells. Do not integrate the combined visible mesh to compute displacement.

The [visual adapter](../../app/vehicles/boat/visual.gd) builds the parked model for Home. During a ride it reads the accepted rudder and shaft pose. The pushrod origin is the horn pin. Its forward axis aims through the fixed steering boot in the boat frame. The link is a visual approximation and adds no servo load. Verify both stops and centre with [the activity test](../../app/tests/test_boat_activity.gd), then check the [parked preview](../../app/tests/test_home_vehicle_roster.gd) and [Hangar route](../../app/tests/test_boat_home.gd). The [wake shader](../../app/vehicles/boat/wake.gdshader) expands a bounded history of world-space deposits into two crest bands, wash and six spray drops per sample. The fade uses shoreline distance at emission. The effects estimate wetness at the stern and sample once per accepted tick. They do not modify the water seen by physics.

## Manta 720 design study

The [Manta generator](manta720.py) builds an independent RC tunnel racer with two 720 mm sponsons, a central canopy, an aft wing and a steerable outboard. Overall length including the drive is 834 mm. Nominal beam is 360 mm. All dimensions are original design estimates. The model uses polygon markings and built-in materials. It has no external texture or font dependencies.

Run it from the repository root with Blender 5.2.2 and a fresh scratch directory.

```sh
blender -b --factory-startup --python-exit-code 1 --python tools/boat/manta720.py -- /absolute/scratch/manta720
```

Open `Manta720.blend` to edit the components or render the studio camera. Hide the **Pit stand** collection to remove the fixture. The generator saves the master before joining the fixed parts. It exports `Manta720.glb` and `Manta720-stand.glb` in metres with a shared origin. Place them at the same transform for display. The stand feet sit at −104 mm in Blender Z. The generator checks individual solids, surface contacts and the reimported geometry and records the results in `audit.json`.

In Godot, forward is −Z. Rotate `rudder_hinge` around local Y to steer the whole outboard and its child `propeller` around local Z to spin the shaft. The hoses and pushrods show the neutral pose. The origin is the fixed simulation datum. Copy the exports to `app/assets/vehicles/boat/manta720.glb` and `manta720-stand.glb` and reimport both. Home places the stand under both variants. The [visual adapter](../../app/vehicles/boat/visual.gd) adds a pipe to the Nitro outboard. Verify rig names and pivots against the [Manta model](../../app/physics/boat/manta.gd) and repeat the [static screen](../../research/rc-speedboat/README.md#open-water-handling) if the running surfaces change.
