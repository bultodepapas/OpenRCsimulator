# Toy fireworks

Build the removable display set from the repository root with Blender 5.2.2.

```sh
blender -b -Y --factory-startup --python-exit-code 1 --python tools/toy_fireworks/build.py -- app/assets/toy_fireworks/show.glb
```

These are original toy designs. The dimensions are visual estimates for the [2.778 m Corsair](../../assets/aircraft/f4u-corsair-250/README.md). The rounded bomb is 260 mm long and 74 mm across, the rocket 300 mm long and 36 mm across. Both have four swept fins. Each toy's centreline sits 32 mm plus its body radius below the wing. The shoe extends 4 mm into the wing. All four meshes share one vertex-colour material. The generator checks the exported meshes after reimport.

The [runtime](../../app/render/toy_fireworks.gd) owns the display animation and seats. The aircraft delivery stays clean.
