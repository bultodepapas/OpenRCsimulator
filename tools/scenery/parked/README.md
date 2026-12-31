# Static Club aircraft shells (SC-09-R8)

Low uses single-surface airframes except for the two Stiks. The Low factory glow Stik uses 2,863 triangles and four surfaces at the nearest level. The electric Stik uses 2,726 triangles and three surfaces. They share the same rendering method across all tiers. Wood, rubber and metal share a draw using vertex colour and a pair of material values in the UV channel. Medium and High keep the mapped powerplant finishes.

The general C++ reducer targets 14,000 triangles per Medium airframe and 64,000 in High. The Medium and High factory P-51 share a seven-surface bake with the original panel shaders, clear canopy and a single batch of opaque fittings. High also reuses the Turbo Lumber factory snapshot. Repaints use per-instance colours.

The electric Extra, Corsair, MoonRunner and display Avanti use one opaque surface per level. Their 512, 1024 and 1536 pixel prints live inside the selected mesh. The [print collector](print_atlas.gd) takes the original UVs and the registered Élan 35 artwork for the Avanti. It packs four tiles for the jet and Extra, keeps a single wrap for the Corsair, MoonRunner and A-10, and generates mips. The five prints of the Impulso XL also fit in four tiles: `STACKS` puts its two flanks in the halves of one tile. Only the MoonRunner uses lossy compression. Glass gets an opaque smoked finish where the cabin has been stripped.

Each offline vertex holds nine float32 values for position, linear RGB, UV and a finish tag. The C++ reducer protects panel boundaries and rejects mixed triangles. At packaging, UV holds the normalized planform, UV2 the original print coordinates and vertex alpha the opaque finish selector. [Club tests](../../../app/tests/test_club_pits.gd) check the panel tags on every exported distance level. Keep the untextured shader separate to avoid a sampler on ordinary airframes.

All Stiks use a separate part-aware cook. It poses each aircraft in its installed configuration, reduces each visible part with Godot’s native meshoptimizer and retains the four authored empennage surfaces. It then compacts the surviving vertices and batches them by finish. The tail has a separate screen-space LOD chain. Each candidate must retain projected area on both sides of the stabilizer and on the fin. Both Stiks keep their UV-mapped covering and exposed powerplant. The glow Stik also supports the Honeybee scheme. The inventory check independently measures the projected tail area at the nearest and coarsest LOD and checks the assembled glow model’s tread at all three installed contacts.

On the Medium and High glow Stik the mapped engine pieces need a separate distance pass. The shared [C++ reducer](reduce.cpp) pins a triangle at each indexed extremum of each casting. It weights UVs for the printed parts and normals for the curved muffler. It returns only indices into the original surface. Godot selects this buffer by projected size, so a zoom lens can bring the near geometry back. The [Club test](../../../app/tests/test_club_pits.gd) decodes the stored levels, checks each casting's indexed extent and caps their combined distant cost at 2,500 triangles per engine.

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
    sebart-avanti-s-a200-p100rx_assembled.bin) light_tris=2550 ;;
    f4u-corsair-250_assembled.bin) light_tris=4400 ;;
    extra-300-electric_assembled.bin) light_tris=2200 ;;
    guaro3d-twin-porter_assembled.bin) light_tris=1900 ;;
    moonrunner-x99_assembled.bin) light_tris=1800 ;;
    p51d-mustang-120_assembled.bin) light_tris='2800 10' ;;
    a10-thunderbolt_assembled.bin|impulso-xl_assembled.bin) light_tris='3600 10' ;;
    *) light_tris=1500 ;;
  esac
  "$pit_work/reduce" "$input" "${input%.bin}" $light_tris || exit 1
done
python3 tools/godot/run_checked.py --timeout 150 --require-text "PARKED SHELL PACKAGE COMPLETE" -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/tools/scenery/parked/package.gd" -- "$pit_work"
python3 tools/godot/run_checked.py --timeout 420 --require-text "PARKED STIK EXTERIORS COMPLETE" -- \
  "$(app/get-godot.sh)" --rendering-driver opengl3 --path app --audio-driver Dummy \
  --script "$PWD/tools/scenery/parked/stik_exterior.gd" -- "$pit_work/reduce"
```

The P-51, A-10 and Impulso XL pass two numbers. The first is the Low triangle budget. The second is the lowest number of pixels per triangle a part may cover in Low, seen from nine directions. Parts under that limit are left out, so the budget goes to the airframe. Parts that touch the ground always stay. Without the second number the reducer works as before.

To cook only one player-selectable airplane, add `--aircraft=<catalog-id>` after the scratch directory in the extraction command. Reduce the resulting `.bin` and package from that otherwise-empty directory; this leaves other aircraft resources and contact records untouched. Verify its wheel support, footprint and all three tiers before admitting it to the Club roster.

The component cooks exchange float32 positions and uint32 indices with the native reducer. Fittings send RGBA, engine castings send UVs and the muffler sends normals. The fittings pass protects the three tread contacts. The nose wire and composite blades join the hardware draw after this pass so the per-part reduction controls their silhouettes. The people at Low are baked by the [population pipeline](../population/README.md#people) and join the ordinary cell meshes. Medium and High use the existing textured population batches.

The general native reducer tests visibility from fourteen directions, discards fully enclosed connected components, then simplifies with position, colour and print error. Sparse locks protect the tread contacts and the extrema of individual struts, blades and tyres. The Avanti has a short sealed outlet to prevent a clear view through the pipe. The package check verifies recorded tire contacts at every tier. Godot generates the final LOD indices. The five additional airplane records use bounded span/chord cells fitted to the high exterior; MoonRunner adds two padded ground supports. Physics reads these records without loading render meshes. Parked geometries are scenery adaptations of their stock sources. The [asset-specific notices](../../../ASSET-LICENSES.md) continue to apply.

For a paint-only or LOD change, the normal package step preserves existing collision records. The five records were fitted from the source shells at `303c2e71a`. Use that revision's cook to reproduce them. New aircraft receive their first contact fit automatically. After a source pose or shape changes, pass a second argument `--refit-contacts` to `package.gd` and verify the changed collision worlds, replay and parked support before accepting the fit.

The bench HX-700 derives from the existing static stock visual and factory paint PNGs. Its opaque smoked glazing encloses a display shell. The cook removes the concealed battery, electronics and motor, aligns both stopped rotors to the Club contact geometry and reduces the assembled exterior with native gltfpack 0.25. Low consolidates untextured fittings into one surface. Canopy textures have maximum sides of 512, 1024 and 1536 pixels. The work mat joins the reduced geometry after simplification so the graduations survive. High keeps the exposed fasteners and tool grips. The loaded carts use section lofts with continuous normals and webbing fitted to each load. The original proxy pass still supplies the contacts independently of the visual meshes. The HX-700’s [source and beta inclusion record](../../../docs/AIRCRAFT-LICENSING.md#aircraft-decision-table) applies to all three derivatives.

Build `gltfpack` from the same meshoptimizer v0.25 checkout (`make -C /path/to/meshoptimizer gltfpack`). With the project visual Python environment, run `python tools/scenery/bake_pit_equipment.py --gltfpack /path/to/gltfpack`. Append `--check` to compare all 15 GLBs and the contact manifest byte for byte.

The [hidden parts filter](hidden_parts.gd) saves the small budgets for what a visitor sees. It drops the wooden structure inside the Impulso XL, whose parked covering is opaque, and keeps the wood of its propeller. It also drops the fans and intake walls of the A-10. The packager draws clean ones in their place, because simplified blades look torn at Low and Medium. To add an airplane, list its timber or its fans in that file.

The Club repaints dye a coloured covering: blue by default, red for the airplanes in `RED_FILM` in [package.gd](package.gd). An airplane without such a covering, like the grey A-10, belongs in `FACTORY_ONLY` in [club_parked_models.gd](../../../app/scenery/club_parked_models.gd).

## Inspect the parked finishes

Use a graphical session on an imported checkout. This [capture tool](capture_prints.gd) exercises the same mesh and paint selection as the field. It saves a three-quarter view of each finish and top, side, underside and rear views of the base finish at each tier. The 14-model roster gives 291 JPEGs. Add `--aircraft=<catalog-id>` after the output directory to capture one airplane. Keep the raw output in scratch.

```sh
prints=$(mktemp -d)
python3 tools/godot/run_checked.py --timeout 440 --require-text "CLUB PAINTS COMPLETE" -- \
  "$(app/get-godot.sh)" --path app --audio-driver Dummy --resolution 1920x1080 \
  --rendering-driver opengl3 --rendering-method gl_compatibility \
  --script "$PWD/tools/scenery/parked/capture_prints.gd" -- "$prints"
```

Use the [field cameras](../../../app/scenery/capture_views.gd) for installed size, support, cockpit reflections and rear sightlines. The [R7 comparison](../../../docs/research/scenery-implementation/SC-09-R7/README.md) identifies the seeds and crops.

## Benchmark the Club

Use a fresh directory on an admitted graphical host with an imported checkout. The [field check](../../../app/tests/check_club_pit_tiers.gd) keeps the original six close-ups by default. Its `--benchmark` mode adds Off, uses two pilot views, two wider views and two close-ups, and measures 50 frames for each view. Off retains Low furniture and crew. To compare geometry alone, append `--counts-only`. Check the effective renderer, viewport, V-Sync and scale in each `views.json`.

```sh
results=$(mktemp -d)
python3 tools/godot/run_checked.py --timeout 420 --require-text "CLUB PIT TIERS PASSED" -- \
  "$(app/get-godot.sh)" --path app --audio-driver Dummy --resolution 1920x1080 \
  --rendering-driver vulkan --rendering-method forward_plus \
  --script res://tests/check_club_pit_tiers.gd -- --benchmark --out="$results"
```

For OpenGL use `--rendering-driver opengl3 --rendering-method gl_compatibility`. On managed hosts with a script-only `checked` preset, submit [bench_club_pits.gd](../../../app/tests/bench_club_pits.gd) with `headless=false`, `workload=performance` and the same completion marker. The four result directories appear under `checks/club-pits` in the attempt. Compare the same tier and camera across revisions. The [R8 measurements](../../../docs/research/scenery-implementation/SC-09-R8/README.md) separate the static field from active flight.
