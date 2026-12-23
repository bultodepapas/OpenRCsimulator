# Toy parachute models

`build_toys.py` makes every shipped file of the toy-parachute drop: the pod with its shutters, the packed rolls, the
canopy with its lines, the helmeted figure and the far version. Everything is our own design; no third-party model,
texture or motion is used.

## Rebuild

Use Blender **5.3.0** (the script refuses another version). From the repository root:

```sh
blender --background --factory-startup --python-exit-code 1 \
  --python tools/toy_parachute/build_toys.py -- --out OUTPUT_DIRECTORY
```

It takes about a minute on a desktop PC. Two builds on the same PC give identical game files, `raw_cloth.npz` and
`manifest.json`. `toys.blend` holds the same models but its bytes can differ, so the manifest does not list it. Another PC
may simulate the cloth slightly differently.

Then copy `toys.glb`, `toys.png`, `toy_shapes.tres` and `toy_normals.tres` to `app/assets/toy_parachute/`, copy
`manifest.json` and `toys.blend` here, and run the Godot import once. Keep the existing `.import` files: they switch off
mesh LODs, shadow meshes and vertex compression, which would break the texture columns in `UV2`.

`--reuse-cloth` skips the simulation and takes `raw_cloth.npz` from the output directory. Use it while changing the
models or colours, never for the shipped build. To render review images:

```sh
blender --background OUTPUT_DIRECTORY/toys.blend --python tools/toy_parachute/review_toys.py -- --out REVIEW_DIRECTORY
```

They use fixed red and cream, without the stripes and cuffs that the game's shader paints in the player's colours.

## How it works

- `toy_cloth.py` simulates one canopy of 1 m diameter: filling, folding on grass, lying on water, hanging on a branch,
  over a roof edge and against a wall. The bundle and the streaming tail are shaped by hand.
- `toy_models.py` builds the pod, rolls and figure. `build_toys.py` samples 32 cloth shapes and 4 figure poses into two
  small textures, one row per shape. The shader blends two rows, so one mesh serves every state and size.
- `toy_shapes.tres` carries the row layout as metadata, which `app/render/toy_parachute_mesh.gd` reads.
- `toys.blend` is a generated master for inspection. Change the scripts, not the file.
- `manifest.json` records the Blender version and the SHA-256 of sources and outputs.

Check the result with `app/tests/test_toy_parachute_view.gd` and by looking at it on a real GPU.
