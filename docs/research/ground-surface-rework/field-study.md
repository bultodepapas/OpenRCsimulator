# What survives from wheel height to the circuit?

**12 December 2026 · L9b, L11a and LU-28.** [Implementation sequence](../../plans/ground-surface-realism.md#delivery-and-quality-choices) · [Grass contract](../../plans/grass-quality.md) · [December 11 study](README.md)

The first experiment separates general cover from fine marks. The second isolates a deterministic link between the crop and its planting direction. Both use offline data. Neither measures a rendered frame, preference or flight cost.

## Four research rounds

Each of the following 48 investigations has a source, a proposed transfer and a reason to decline or limit it. The count excludes the offline experiments, the [five photo comparisons](../../plans/ground-landscape-art.md#five-photographic-comparisons) and previous research. A few earlier references reappear where they inform a different test.

| Round | Actionable result | Use it when |
| --- | --- | --- |
| 1 · [G01–G12 · vegetation](grass.md) | Sketch the shoot, cut tips, mats and flattened rosettes first. Keep persistent roots, simplify before animating and test light from both sides. | Start with the G01–03 material study. G04–12 require a demonstrated placement, transition, shading or motion defect. |
| 2 · [S01–S12 · soil and gravel](soil.md) | Give the path an asymmetric shoulder and leave a history of wear in the material. Separate old silt from active moisture. | S02–04 inform the dry path. S05–08 are alternatives for a specific artifact. S09–12 require slope, weather or contact evidence. |
| 3 · [F01–F12 · fields and crops](fields.md) | Keep a field gate readable from the air, break the automatic alternation of axes and derive soil coverage from growth stage. | F05–08 and F12 inform Club. F01–04 and F09 describe separate regional studies. F10–11 are conditional. |
| 4 · [T01–T12 · marks and tools](marks.md) | Separate matting, stress, wear, sealed soil and deposits. Use measured colour and time-aligned references. | Choose one localized imperfection per cause. Use the tools only where existing captures leave a question open. |

## Experiment 1 — How much of a mark survives the proposed map?

[Source and self-checks](../../../research/landscape/l9b/coverage_probe.py) · Python 3.12.16, standard library. Run from the repository root with assertions enabled.

```sh
python3 research/landscape/l9b/coverage_probe.py
```

Sweep an isolated, axis-aligned stripe over 256 offsets within a texel. Integrate its true coverage per cell, quantize to linear UNORM8, then reconstruct across the stripe at mip zero using linear interpolation. Along the stripe the signal is constant. Five spacings and four widths give 5,120 cases. The zero-width, one-texel and half-phase controls and area checks passed.

| Sample spacing | Peak retained for a 5 cm mark | Phases below half strength | Peak retained for a 1 m band | 128 m square RGBA8 with mips |
| ---: | ---: | ---: | ---: | ---: |
| 25 cm | 10.2–20% | 256 / 256 | 100% | 1.333 MiB |
| 12.5 cm | 20–40% | 256 / 256 | 100% | 5.333 MiB |
| 6.25 cm | 40–80% | 51 / 256 | 100% | 21.333 MiB |
| 3.125 cm | 80–100% | 0 / 256 | 100% | 85.333 MiB |
| 1.5625 cm | 100% | 0 / 256 | 100% | 341.333 MiB |

**Why a full peak can still look wrong.** The 1 m band at 25 cm retains full peak strength, yet the 95th percentile of integrated absolute difference divided by stripe width is 25%. The measure counts both lost interior and spill outside. A narrow blurred mark can exceed 100% by that measure. Half strength is a diagnostic cutoff. It supplies no visual acceptance threshold.

**Design consequence.** Use the shared map for broad weights. Evaluate narrow accents in the owner's local coordinates. If a winding stain cannot be expressed that way, one 16 m square R8 study at 3.125 cm costs 0.333 MiB in raw mips. It still blurs the boundary. Test at several angles, mip levels, zooms and import formats before considering a local patch. The table excludes alignment, compression, memory copies and engine overhead. No GPU timing or allocation was measured.

## Experiment 2 — Is the countryside alternating by construction?

[Generator](../../../tools/scenery/bake_countryside.py) · [Probe](../../../research/landscape/lu-28/parcel_axes.py) · [Existing geometry tests](../../../tools/scenery/test_countryside.py) · [Previous LU-28 measurements](../landscape-upgrade/LU-28/README.md)

The generator indexes the six-entry palette with `(7*ni + 11*ei) % 6`. The parity of that expression is the parity of `ni + ei`, which also selects the UV orientation. Both wheat entries occupy odd slots. Consequently every retained wheat or stubble grid parcel runs one way, and every maize, pasture or soil grid parcel runs the other. Shear changes the world heading slightly. The diagnostic measures the **parent UV axis** before shear. It includes the pasture mowing direction and the soil furrow direction.

![Two north-up grid diagrams. None of 56 neighboring pairs share an axis in the retained bake. In the grouped control 36 do.](parcel-axes.svg)

A pair means two occupied cells one 220 m grid step apart in a cardinal direction. Count each once. The 51 regularly generated parcels exclude the three hand-placed parcels. The control changes only the rotation expression in a temporary copy of the generator, grouping three by two grid positions. This keeps the same overall count on each axis. It intentionally remains regular, so use it to test visibility before designing a final pattern.

| Grid sample | Retained A, east–west / north–south | Grouped B, east–west / north–south |
| --- | ---: | ---: |
| Maize | 8 / 0 | 3 / 5 |
| Pasture | 6 / 0 | 5 / 1 |
| Tilled soil | 15 / 0 | 7 / 8 |
| Stubble | 0 / 9 | 5 / 4 |
| Wheat | 0 / 13 | 9 / 4 |
| **Total** | **29 / 22** | **29 / 22** |

Adjacent pairs with matching axes rise from **0/56 to 36/56**. Assigning each cover its most frequent axis matches **51/51** in A and **32/51** in B, a descriptive count within this sample. Neither statistic has a target for a real landscape. B flips 28 of 51 axes. Nominal two-end headland area falls from 98,856 to 96,696 m² before any road overlays. This sum uses twice the recorded headland width times the cross-row dimension of each grid plot. Rotation also changes row length, end placement, association with shear and texture direction. Follow the [positive control](../../plans/ground-surface-realism.md#farmland-from-the-air-and-at-the-gate) on changed interiors with a constant base and isolated bands before judging the complete materials.

### Reproduce the comparison

Use Python 3.10+ with checkout filters applied. On the owner’s Windows host, direct temporary files and diagram output to [approved scratch](../../TOOLS.md#scratch-and-caches). The test script copies only the required inputs, generator and tests into a temporary directory for B. It checks A against its retained file first. Run the existing suite on A separately. The optional diagram goes to standard output.

```sh
python3 tools/scenery/bake_countryside.py --check
python3 tools/scenery/test_countryside.py
python3 research/landscape/lu-28/parcel_axes.py --test
python3 research/landscape/lu-28/parcel_axes.py --map > parcel-axes.svg
```

**Recorded run.** Linux, CPython 3.12.16, source subset from [a0a1570](https://github.com/bultodepapas/OpenRCsimulator/commit/a0a1570df3654716be0153ca3ecf131cb04469f8). A first import of raw Git blobs failed the byte-for-byte check. The only differing JSON field was the source digest for `app/data/fields/default.json`. A fresh checkout honoring [the repository attributes](../../../.gitattributes) supplied its required CRLF. Scenery, horizon and the baked output use LF. The retained bake then matched byte for byte. Keep that check intact.

- A passed 10/10 offline tests. SHA-256 of the bake was `c82c327cb3253ad8199ba75ca11de730dbe545912f58622dd1aedd1c8621fc7b`.
- B passed 10/10 offline tests. SHA-256 was `a89801c82376bb9c8e64326dade61a5fbd56911db495dcf15735256cfe011dcd`.
- Both contained 54 parcels, 16 routes, 24 batches and 7,168 triangles. The comparison checked positions, indices, kinds, tints, roads, source digests, style, hand-placed entries and parcel metadata other than direction. Only row coordinates and their associated extent may differ in the vertex payload.
- No production asset was regenerated in place. No Godot run, new in-game photograph, pilot judgment, hardware benchmark or physics approval follows from these checks.

**Next visual comparison.** Use a capture-only candidate with the same inputs. Review the two controls from the same banking circuit, pilot zoom and oblique low pass. If observers cannot identify the orientation change in the diagnostic, repair the view or the stimulus. If they can, yet see no benefit in normal flight, retain A. If both look mechanical, try a third variant in which one farm shares a guide across adjacent plots until a road, drainage edge or gate changes it. Preserve the current hand-placed entrances and repeat every geometry check.

## December 12 integration check

The [current source reviewed](https://github.com/bultodepapas/OpenRCsimulator/commit/2de1aefe540f34bc204805b5e0d4dd53d00c2de1) is 24 commits past the original base. The [new Club layout](../../../app/data/scenery/default.json) has three companion positions with pilot bays alongside the player. The revised rail planting, shelter details and new bays warrant fresh camera matches. Keep the earlier results above as historical controls.

**Repeat of the offline checks.** Linux, CPython 3.12.16, scoped checkout with repository attributes. The current countryside JSON differs from the first recorded A only in `source_sha256`. The bake check passed, and A and B each passed 10/10 tests. The 54 parcels, 16 routes, 24 batches, 7,168 triangles and 0/56 versus 36/56 pairs held. The diagram matched byte for byte. The stripe tests passed again. A 5 cm stripe still peaks at just 10–20% with 25 cm spacing.

| Current check | SHA-256 |
| --- | --- |
| Retained countryside A | `d1652454718523ca077f1e9142c7c3f313465fd6eef03af5adf48df2f4f72d35` |
| Temporary grouped B | `2b9752dd5ab81554cb37c3c4070cff7d4b171fa7463c6e3f80a00febdf888efd` |
| Generated and retained [grass include](../../../app/render/grass_sampling_tables.gdshaderinc) | `e701f2dd8618bc27d033cfacf1bb1aea3acf93a902d598c14aac60220276cfbf` |

**Native control.** Rebuilding the [existing table generator](../../../tools/ground/cook_grass_sampling.cpp) with GCC 14.2.0 and contraction disabled gave a byte match. Use a disposable output directory. This establishes an unchanged sampling input for the [performance experiments](../../plans/ground-native-performance.md). It establishes no frame-time benefit.

```sh
out=$(mktemp -d)
c++ -std=c++17 -O2 -ffp-contract=off tools/ground/cook_grass_sampling.cpp -o "$out/grass-cook" &&
    "$out/grass-cook" > "$out/generated.inc" &&
    diff -u app/render/grass_sampling_tables.gdshaderinc "$out/generated.inc"
python3 research/landscape/l9b/club_ground_map.py --check
python3 research/landscape/lu-28/highway_ridge.py
```

**Club inspection map.** The [generator](../../../research/landscape/l9b/club_ground_map.py) reads the field, scenery and retained countryside. Run without `--check` to emit the [two-scale SVG](club-ground-map.svg) to standard output. The script checks the gate and pad alignment, pilot count, common door, road endpoints, hedge opening and two parcel controls. It draws the shelter extents from the current [support dimensions](../../../app/scenery/support_surfaces.gd) using the layout centres. Recheck the dimensions and orientation if the prefab changes. Treads use source guides. Camera comparisons must use built, rounded geometry. The wheat and maize pair is a visibility test, separate from the unchanged farm entrances.

### Highway and ridge

The [source check](../../../research/landscape/lu-28/highway_ridge.py) compares kind-2 faces of the LU-28 highway against the [LU-16 triangles](../../../app/render/landscape_upgrade/ridges.gd) inside the mountain footprint. For each road triangle, clip to each crossed cell and both sides of its northwest–southeast diagonal. Height difference is linear on each resulting polygon. Clip once more at zero difference and sum the horizontal area on the ridge-above-road side. Include the 20 mm ridge lift. A synthetic raised corner, diagonal probe and known one-eighth area guard against accidentally using bilinear interpolation. Run with assertions enabled.

| Observation | Offline result |
| --- | --- |
| Unique highway vertices inside the ridge domain | 6 below the ridge out of 69 |
| Largest vertex deficit | 4.3852 m at N 1891.7357, E 1673.7270 |
| Largest deficit including face intersections | 4.3870 m at N 1891.6667, E 1673.6649. The road is at 56.7412 m and the ridge at 61.1282 m. |
| Projected road area below the ridge, counted per face | 866.37 m² out of 11,301.05 m² within the footprint, or 7.67% |

Use these numbers to aim the camera. They describe an idealized mesh from JSON before GPU rounding, depth offsets and occlusion. Overlapping road faces contribute separately. The fraction is neither screen coverage nor a count of missing road pixels. The [road shader](../../../app/render/landscape_upgrade/countryside_surface.gdshader) can bias depth by up to 6.9 m toward the eye. Follow the [production-view test](../../plans/ground-terrain-joins.md#phase-4--join-the-road-network-and-the-hills) before proposing a mesh fix. No new game captures, target hardware measurements or changes to terrain and collision are part of this audit.
