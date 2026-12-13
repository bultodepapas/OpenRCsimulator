# Static Club aircraft shells (SC-09-R4)

Low and Medium use single-surface ArrayMesh exteriors. The offline reducer targets up to 14,000 triangles per Medium airframe and 64,000 for High. High uses the original textured parked snapshot for a factory-painted glow Stik, Avanti, P-51 or Turbo Lumber. High repaints and the remaining airplanes use the reduced shells. Each tier loads independently. Additional screen-space LODs share its vertex buffers. The glow Stik also embeds a 512 × 112 mipmapped crop of the original wing artwork in the Medium shell and High repaintable shell. The reduced mesh keeps the wing markings sharp in one material submission. The remaining factory colour samples come from the posed stock aircraft, their baked textures and vertex colours. The offline sampler evaluates procedural finishes with their original shader, uniforms, mesh coordinates, UVs and normals. The assembled glow Stik also has its registered Honeybee paint. The other two club palettes are original scenery schemes selected with per-instance custom data. The legacy parked assets and their contact metadata remain the inputs for their five aircraft families.

Run on an imported checkout with the pinned Godot engine and a C++17 compiler. Allocate an empty scratch directory and use the v0.25 meshoptimizer checkout from the [offline shadow cook](../../shadows/README.md). The reducer checks the API version at compile time. A working OpenGL Compatibility renderer is required for the source texture readbacks and procedural paint sampling. Use checked/admitted engine sessions according to the [tool guide](../../../docs/tools/shared.md#one-godot-script).

```sh
pit_work=$(mktemp -d)
meshopt_src=/path/to/meshoptimizer/src
c++ -std=c++17 -O2 -ffp-contract=off -I "$meshopt_src" tools/scenery/parked/reduce.cpp \
  "$meshopt_src/indexgenerator.cpp" "$meshopt_src/simplifier.cpp" \
  "$meshopt_src/vcacheoptimizer.cpp" "$meshopt_src/vfetchoptimizer.cpp" -o "$pit_work/reduce"
python3 tools/godot/run_checked.py --timeout 420 --require-text "PARKED SHELL EXTRACTION COMPLETE" -- \
  "$(app/get-godot.sh)" --rendering-method gl_compatibility --resolution 240x120 --path app --audio-driver Dummy \
  --script "$PWD/tools/scenery/parked/extract.gd" -- "$pit_work"
for input in "$pit_work"/*.bin; do
  case ${input##*/} in
    sebart-avanti-s-a200-p100rx_assembled.bin) light_tris=2200 ;;
    f4u-corsair-250_assembled.bin) light_tris=4400 ;;
    *) light_tris=1500 ;;
  esac
  "$pit_work/reduce" "$input" "${input%.bin}" "$light_tris" || exit 1
done
python3 tools/godot/run_checked.py --timeout 150 --require-text "PARKED SHELL PACKAGE COMPLETE" -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/tools/scenery/parked/package.gd" -- "$pit_work"
```

The native reducer tests visibility from fourteen directions, discards fully enclosed connected components, then simplifies with position and colour error. A sparse set of lower support vertices protects the landing gear. The extra 700-triangle allowance on the Avanti keeps both small main tires connected. The package check verifies recorded tire contacts at every tier. Godot generates the final LOD indices. The five additional airplane records use bounded span/chord cells fitted to the high exterior; MoonRunner adds two padded ground supports. Physics reads these records without loading render meshes. Parked geometries are scenery adaptations of their stock sources. The [asset-specific notices](../../../ASSET-LICENSES.md) continue to apply.

For a paint-only or LOD change, the normal package step preserves existing collision records. The five records were fitted from the source shells at `303c2e71a`. Use that revision's cook to reproduce them. New aircraft receive their first contact fit automatically. After a source pose or shape changes, pass a second argument `--refit-contacts` to `package.gd` and verify the changed collision worlds, replay and parked support before accepting the fit.
