# Bake the Club Field hedge

The intake [manifest](../../../../docs/plans/club-field-hedgerow/sources.json) pins the supplier files by URL, size and SHA-256. Restore the paths under its source root before baking. The delivered [notice](../../../../app/assets/landscape/vegetation/LICENSE_CLUB_HEDGE.txt) covers the composite, original twig mesh and resized branch photographs.

Run from the repository root on Linux with Blender 5.2.2, Node/npm and Python/Pillow. Set the scratch directory on an approved bulk volume. The Basis package used here contains a Linux executable.

```sh
bake_dir=$(mktemp -d)
intake=references/scenery/club-field-hedgerow
recipe=tools/landscape/vegetation/club_hedge
npm install --prefix "$bake_dir" --ignore-scripts meshoptimizer@1.0.1 basis_universal@1.16.4-1
chmod +x "$bake_dir/node_modules/basis_universal/bin/basisu"
node "$recipe/decode_hazel.mjs" "$intake/tevy/hazel-shrub/lod1.glb" "$bake_dir"
blender --background -t 4 --python-exit-code 1 --python "$recipe/bake.py" -- "$intake" "$bake_dir"
python3 "$recipe/pack.py" "$bake_dir"
```

The decoder expands meshopt buffers and transcodes the Basis images to RGBA via BC7 for the offline importer. Each variant uses original source instances arranged in an 8 m strip. Front/rear frames share a crop and the overhead view has its own footprint. The packer keeps four-pixel tile gutters. Its output is the Club Field atlas plus two 512 px twig photographs and the medium OBJ for camera-local detail. Reimport using the committed alpha-coverage settings. Combine the existing imported-hedge check with an approach, wire-level pass and overhead view.
