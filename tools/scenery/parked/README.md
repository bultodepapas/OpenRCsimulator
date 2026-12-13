# Static Club aircraft shells (SC-09-R5)

Low uses single-surface exteriors. The assembled factory Stik has 1,496 triangles, with 639- and 238-triangle distance levels. The factory and Honeybee finishes share the installed wheel positions. For each Low Stik, the packager rejects any distance level that loses projected area on either half of the tailplane or the fin. The wingless service Stik keeps its 1,492-triangle mesh to the visibility limit because every smaller candidate lost part of the stabilizer.

The general C++ reducer targets 14,000 triangles per Medium airframe and 64,000 in High. The P-51 keeps its stock metal finish in Medium and High. The Avanti and Turbo Lumber also reuse stock factory snapshots in High. Club repaints use per-instance colours.

Medium and High Stiks use a separate part-aware cook. It poses each aircraft in its installed configuration, reduces each visible part with Godot’s native meshoptimizer and retains the four authored empennage surfaces. It then compacts the surviving vertices and batches them by finish. The fin, rudder, stabilizer and elevator retain their own screen-space LODs. Both Stiks keep their UV-mapped covering and exposed powerplant. The glow Stik also supports the Honeybee scheme. The inventory check measures the projected tail area at the nearest and coarsest LOD and checks the assembled glow model’s tread at all three installed contacts.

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
python3 tools/godot/run_checked.py --timeout 420 --require-text "PARKED STIK EXTERIORS COMPLETE" -- \
  "$(app/get-godot.sh)" --rendering-driver opengl3 --path app --audio-driver Dummy \
  --script "$PWD/tools/scenery/parked/stik_exterior.gd"
```

The native reducer tests visibility from fourteen directions, discards fully enclosed connected components, then simplifies with position and colour error. A sparse set of lower support vertices protects the landing gear. The extra 700-triangle allowance on the Avanti keeps both small main tires connected. The package check verifies recorded tire contacts at every tier. Godot generates the final LOD indices. The five additional airplane records use bounded span/chord cells fitted to the high exterior; MoonRunner adds two padded ground supports. Physics reads these records without loading render meshes. Parked geometries are scenery adaptations of their stock sources. The [asset-specific notices](../../../ASSET-LICENSES.md) continue to apply.

For a paint-only or LOD change, the normal package step preserves existing collision records. The five records were fitted from the source shells at `303c2e71a`. Use that revision's cook to reproduce them. New aircraft receive their first contact fit automatically. After a source pose or shape changes, pass a second argument `--refit-contacts` to `package.gd` and verify the changed collision worlds, replay and parked support before accepting the fit.

The bench HX-700 derives from the existing static stock visual and factory paint PNGs. Its opaque smoked glazing encloses a display shell. The cook removes the concealed battery, electronics and motor, aligns both stopped rotors to the Club contact geometry and reduces the assembled exterior with native gltfpack 0.25. High keeps the exposed fasteners and higher-resolution paint. The two loaded carts use section lofts with continuous normals in these tiers. The original Low props supply the contact shapes. The HX-700’s [source and beta inclusion record](../../../docs/AIRCRAFT-LICENSING.md#aircraft-decision-table) applies to both derivatives.

Build `gltfpack` from the same meshoptimizer v0.25 checkout (`make -C /path/to/meshoptimizer gltfpack`). With the project visual Python environment, run `python tools/scenery/bake_pit_equipment.py --gltfpack /path/to/gltfpack`. Append `--check` to compare all 15 GLBs and the contact manifest byte for byte.
