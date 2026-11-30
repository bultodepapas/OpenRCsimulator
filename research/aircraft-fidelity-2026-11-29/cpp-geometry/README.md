# Standalone C++ geometry probe

**AS-VF-00-R1 · 29 November 2026 (America/Bogota).** Reproducible CPU experiment accompanying the [twenty investigations](../../../docs/research/aircraft-fidelity-2026-11-29/cpp-geometry/README.md). This is a separate source-GLB experiment, not a new Godot import result or an aircraft delivery. It does not change production assets, simulation, admission limits or renderer settings.

## What ran

The exporter reads the default Corsair g2.2 at production commit `259165077f0dce8a392601b1240e541b93119d9d`: `app/assets/aircraft/f4u-corsair-250/f4u_corsair.glb`, 20,026,424 bytes, SHA-256 `9fa3b86a9b33cdc16eefde328b347bb8af2c4191684f4c7db922acf7ba2c0851`. The file contains **57 primitives, 337,664 triangles and 266,598 source vertex records**. This differs from the earlier editor-imported vertex count because engine preparation can change the representation.

The [exporter](export_probe.py) uses the existing [F4U-04 reader](../../f4u-corsair/F4U-04/preflight_glb.py) and writes a deliberately narrow, bounded interchange: position, normal, UV0, tangent and UV1 in 56-byte records, material/surface IDs, attribute-presence flags and uint32 indices. It preserves separate primitives and does not bake node transforms or weld vertices. Missing optional tangent/UV1 data is zero-filled with distinct absence flags. This is a trusted-fixture research utility, not the production Creator preflight or a general GLB admission implementation.

The [C++17 probe](native_probe.cpp) compiles against **meshoptimizer 1.2**, commit `9d9890c73011d75920af614485296d1e03e95448`, the version vendored by the pinned engine. It performs cache ordering, fetch remapping, index-sequence coding and four independent simplification runs per primitive. No third-party source, GLB, interchange or binary is added by this change.

Environment: Linux x86_64, GCC **14.2.0**, `-O2`, with no fast-math flag. A fresh lead-agent compile produced no diagnostics and exactly reproduced the helper's JSON. The [manifest](evidence/manifest.json) records compiler, commands, source/library/script hashes and output hashes. Execution timestamps are UTC; the report date follows America/Bogota.

## Results and meaning

### Cache/fetch software model

The cache analyzer uses 16 entries, warp size 0 and primitive group size 0. Aggregate ratios use total simulated work divided by total triangles or unique referenced vertices, not an unweighted mean of surface ratios.

| Modeled quantity | Raw GLB order | Cache + fetch order |
| --- | ---: | ---: |
| Average transformed vertices per triangle (ACMR) | 1.493141 | 0.875376 |
| Average transforms per unique referenced vertex (ATVR) | 1.891162 | 1.108722 |
| Fetched bytes / unique vertex bytes (overfetch) | 1.726679 | 1.018321 |
| Simulated vertex transformations | 504,180 | 295,583 |
| Simulated fetched bytes, 56-byte probe layout | 25,778,432 | 15,203,008 |

These are **meshoptimizer CPU analyzer estimates**. They do not describe RTX/M1 hardware caches, GPU time, frame rate or measured memory traffic. Godot's inspected editor importer already performs cache/fetch optimization, including LOD indices. This raw-input comparison therefore cannot establish an incremental gain for shipped aircraft. It demonstrates the standalone processing and preservation checks that a candidate pipeline would need.

### Simplification with constraints

Each primitive is simplified directly from its original indices at a requested 50% or 10% target, rounded down per primitive with a minimum target of one triangle. The error setting is `0.01`, border locking is enabled, and pruning/permissive options are disabled. The attribute run uses exploratory weights `(1,1,1)` for normals and `(10,10)` for UV0. These weights are not tuned aircraft acceptance criteria; tangents and UV1 are preserved in retained vertices but do not contribute to the error function. No aircraft-specific vertex-lock array is supplied.

| Run | Sum of targets | Produced triangles | Surfaces above target | Compact vertices | Compact vertex bytes, probe layout |
| --- | ---: | ---: | ---: | ---: | ---: |
| Geometry, 50% | 168,822 | 168,846 | 2 / 57 | 147,576 | 8,264,256 |
| Normal + UV0, 50% | 168,822 | 170,272 | 3 / 57 | 147,965 | 8,286,040 |
| Geometry, 10% | 33,743 | 45,520 | 44 / 57 | 54,527 | 3,053,512 |
| Normal + UV0, 10% | 33,743 | 66,390 | 52 / 57 | 69,301 | 3,880,856 |

The nominal 10% budget is therefore not a guaranteed output count. Topology, seams, locked borders and allowed error constrain what can collapse. The normal/UV run retains more geometry under this combined error metric. It does **not** establish that either result looks acceptable, nor that those weights are optimal. The library estimate is not an independent Hausdorff bound or screen-space threshold; [R19](../../../docs/research/aircraft-fidelity-2026-11-29/cpp-geometry/batch-2.md) specifies the missing validation.

Each reduced index set is separately compacted to count its referenced vertices. That models a separately prepared representation; it does not claim Godot's ordinary index LOD drops the original vertex buffer. The 56-byte layout is the probe's own representation, not Godot's packed format or a measured GPU allocation. The four results are independent candidates, not a nested LOD chain. Reduced meshes were not exported for visual acceptance.

### Exact index-sequence round trip

The reordered uint32 index payload totals **4,051,968 bytes**. `meshopt_encodeIndexSequence` produces **1,023,348 bytes** and decodes to the exact same index sequence. This experiment uses the sequence codec deliberately, preserving corner order. It does not test the triangle codec (which can rotate corners), vertex compression, a glTF extension loader, a complete export package or resident-memory reduction.

## Verification retained

- The C++ probe checks index ranges and triangle counts, the exact multiset of oriented triangle-corner IDs after inverse remapping, and complete referenced vertex-record bytes. Cache/fetch reorder is lossless under those invariants.
- An independent reviewer compared every exported record/index, surface/material identity and attribute flag against the source GLB, then reran the executable with byte-identical output. Bad magic, truncated input and out-of-range indices were refused. The exporter also refused a nontriangle primitive in the helper's negative control.
- The lead compiled a fresh executable and reproduced the original result exactly. [summarize_probe.py](summarize_probe.py) recomputes aggregates and requires the recorded invariant keys and settings. It verifies the result's internal consistency, not source derivation by itself; input provenance comes from the source comparison and manifest.
- No Godot runtime, rendered-quality, GPU, RTX 3090, M1, end-to-end loading or sustained-performance test was performed in this follow-up probe. The existing [hardware campaign](../../../docs/research/aircraft-fidelity-2026-11-29/hardware-campaign.md) remains open.

Raw evidence: [per-surface native results](evidence/native-results.json), [export counts](evidence/export.json), [derived summary](evidence/summary.json), [identity/build manifest](evidence/manifest.json), [two-batch workflow receipt](batches.json). The native result SHA-256 is `c107946c7dbb75d10e6c275740f38e868e75af883135909520062795cc8099de`.

## Reproduce

Run from the repository root with Python 3, Git and a C++17 compiler. Put temporary outputs outside the checkout. Obtain the source GLB at the recorded revision and verify its SHA-256; current production replacements must not be silently substituted. Check out meshoptimizer v1.2 at the exact commit above. No CMake or Godot installation is needed.

```bash
probe_work=/tmp/openrc-cpp-geometry
mkdir -p "$probe_work"
git clone --depth 1 --branch v1.2 https://github.com/zeux/meshoptimizer.git "$probe_work/meshoptimizer"
git -C "$probe_work/meshoptimizer" rev-parse HEAD
git show 259165077f0dce8a392601b1240e541b93119d9d:app/assets/aircraft/f4u-corsair-250/f4u_corsair.glb > "$probe_work/corsair.glb"
sha256sum "$probe_work/corsair.glb"

probe_src=research/aircraft-fidelity-2026-11-29/cpp-geometry
python "$probe_src/export_probe.py" "$probe_work/corsair.glb" "$probe_work/corsair.orcprobe" > "$probe_work/export.json"

c++ -std=c++17 -O2 -Wall -Wextra -Wpedantic \
  -I "$probe_work/meshoptimizer/src" \
  "$probe_src/native_probe.cpp" \
  "$probe_work/meshoptimizer/src/allocator.cpp" \
  "$probe_work/meshoptimizer/src/indexgenerator.cpp" \
  "$probe_work/meshoptimizer/src/indexanalyzer.cpp" \
  "$probe_work/meshoptimizer/src/indexcodec.cpp" \
  "$probe_work/meshoptimizer/src/vcacheoptimizer.cpp" \
  "$probe_work/meshoptimizer/src/vfetchoptimizer.cpp" \
  "$probe_work/meshoptimizer/src/simplifier.cpp" \
  -o "$probe_work/native_probe"

"$probe_work/native_probe" "$probe_work/corsair.orcprobe" > "$probe_work/native-results.json"
python "$probe_src/summarize_probe.py" "$probe_work/native-results.json"
```

Record a new receipt for a different compiler or architecture. Cross-platform floating-point simplification and JSON identity have not been qualified. Source counts and lossless preservation checks remain required, while acceptance of reduced geometry needs the independent checks described in R19.
