# Import time is a release risk

> Historical import evidence. The [12 December release investigation](windows.md) identifies a separate Windows geometry failure on the integrated baseline.

[Milestones](../../plans/godot-native-boundaries.md#review-milestones) · [Local control](../../../research/performance/godot-native-2026-12-11/import_probe.py)

## What failed on GitHub

On [main at 54cab7a4](https://github.com/bultodepapas/OpenRCsimulator/commit/54cab7a4a09c31fd324dba1319e0da0c432448b9), the Linux NK-3 and Windows NK-4 qualification jobs passed in [run 48788120001](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48788120001). The [release job](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48788120001/job/150013819679) failed at step 12, `Run app/export.sh`. The [export script](../../../app/export.sh#L149-L175) applies a 600 s timeout to a headless import before recording package identity. The checked runner reported a timeout with process exit −9.

The [diagnostic ZIP](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48788120001/artifacts/16527626863) had SHA-256 `b3c66974ac8fe96e00dcca478e5459a464363de0e39ad95517b3b5c67c037d22`. Its `export-failure.log` recorded 833 reimport steps, 48 scene starts and the last scene import beginning with `Rock_Medium_1.gltf` at 94% outer progress. The source-status file listed no changed paths. This identifies where output stopped. Without individual durations and worker traces it cannot distinguish a slow asset from cumulative work, scheduling delay or a stalled worker. The runner reported a timeout and three earlier OBJ material warnings. Treating those warnings as the cause would be speculative.

## Independent Linux control

Run after [installing the verified Linux aircraft library](measurements.md#environment-and-identity). Allow at least 5 GiB of scratch. Use a full, clean app checkout. The script copies the current tracked app files and installed `app/native` directory, starts without a project import cache and runs the same checked import twice. It leaves the original project alone. The second invocation runs only after a clean first result.

```bash
OUT=$(mktemp -d)
python3 -B research/performance/godot-native-2026-12-11/import_probe.py "$OUT/import"
cat "$OUT/import/import.json"
```

The [local record](import.json) covers all 6,827 tracked app files at `54cab7a4` and the verified Linux aircraft kernel. The local cache began empty. The second import reused it. Each duration includes the checked runner and editor startup, excluding the initial file copy. The editor was the pinned Linux build on the [virtualized host](measurements.md#environment-and-identity).

| Project cache | Wall seconds | Scene import starts | Reached the rock scene reimport | Checked exit |
| --- | ---: | ---: | --- | ---: |
| Empty | 343.354 | 91 | Yes | 0 |
| Reused | 6.624 | 0 | No | 0 |

The first run generated a scene for `Rock_Medium_1.gltf` and completed within 600 s. The asset therefore imports in this environment. Differences in runner resources and [native artifacts installed in CI](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/.github/workflows/ci.yml#L1187-L1220) prevent assigning the CI timeout to an asset or extrapolating this duration to the release runner. The comparison concerns the project cache. No OS page-cache purge was attempted. This exercise did not run the exporter.

After both imports, 13 Corsair paint caches account for 713,874,535 of 949,595,337 bytes across 91 `.scn` files at the root of `.godot/imported`, about 75.2%. The denominator excludes textures outside these scenes, other cache formats and the release pack. These are disk bytes. The active game's resident working set requires separate measurement.

### Contract checks on the imported project

An initial [F4U check](../../../app/aircraft/verify_f4u.gd#L55-L67) accepted the GLB and geometry but rejected the registry because my isolated project lacked the repository-level authoring files. Restoring `assets/aircraft` beside the disposable `app` resolved that setup error. The unchanged g2.2 verification passed **113 checks**. The [livery suite](../../../app/tests/test_aircraft_liveries.gd#L33-L46) passed **229 checks** including paint construction and UI behavior. These checks use the production sidecars, never the altered option experiments below.

```bash
# Continue with OUT from the full-project import.
mkdir -p "$OUT/import/assets"
cp -R assets/aircraft "$OUT/import/assets/"
for check in aircraft/verify_f4u tests/test_aircraft_liveries
do
  key=$(basename "$check")
  XDG_DATA_HOME="$OUT/import/$key-data" python3 -B tools/godot/run_checked.py \
    --out-dir "$OUT/import/$key" --timeout 240 --require-text "checks, 0 failures" -- \
    "$(app/get-godot.sh)" --headless --path "$OUT/import/app" --audio-driver Dummy \
    --script "res://$check.gd"
done
```

## A separate candidate for repeated import work

The [model catalog](../../../app/data/aircraft_models/f4u-corsair-250.json#L275-L368) ships 13 paint choices. The [paint probe](../../../research/performance/godot-native-2026-12-11/paint_probe.py) verified all 13 source and sidecar hashes. It checks single-buffer, contiguous accessor layouts and compares mesh name, primitive ordinal, attribute or index role, component type, shape, normalization, byte length and SHA-256 of the corresponding binary slice. It also hashes each embedded image payload. These are source-level comparisons.

| Scope | Total bytes counted | Bytes counting distinct payloads once |
| --- | ---: | ---: |
| Geometry accessors | 192,291,632 | 29,613,086 |
| Embedded images | 82,002,564 | 41,356,009 |

The distinct-column calculation drops slot identity and deduplicates by layout and bytes for accessors and by exact encoded bytes for images. Counting each of the other 12 paints against Midnight at **matching slots** gives 152,904,042 matching bytes. Each variant shares 272–280 slots with Midnight out of 284 or 290. The source GLBs total 275,507,084 bytes including metadata. The [per-paint results](paint.json) contain counts for every scheme. Nonmatching slots, different primitive counts, transforms and material bindings prevent inferring equivalence of whole scenes. Logical duplicates establish neither transferable asset savings nor runtime residency.

### Isolate the editor work

The [stock sidecar](../../../app/assets/aircraft/f4u-corsair-250/f4u_corsair.glb.import#L27-L32) enables LODs and shadow meshes. [The pinned scene importer](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/editor/import/3d/resource_importer_scene.cpp#L2904-L2913) generates LODs, creates a shadow mesh and optimizes indices. [LOD simplification](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/resources/3d/importer_mesh.cpp#L785-L805) uses a [native meshoptimizer binding](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/modules/meshoptimizer/register_types.cpp#L43-L46). [Shadow construction](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/resources/3d/importer_mesh.cpp#L1026-L1045) also remaps existing LOD indices. Interactions are possible. Porting GDScript by itself cannot remove this native work.

```bash
LAB=research/performance/godot-native-2026-12-11
python3 -B "$LAB/paint_probe.py"
OUT=$(mktemp -d)
python3 -B "$LAB/paint_probe.py" --imports "$OUT/test"
python3 -B "$LAB/paint_probe.py" --empty "$OUT/empty"
```

Five new minimal project directories, one Midnight GLB at its original relative path and one checked import per project. The serialized source stays unchanged. Only two flags in disposable sidecars vary. Each run verifies the treatment after import, a single scene start and a single scene file. The first and last run use production settings. Elapsed wall time includes the wrapper and engine startup. Disk page cache is uncontrolled.

| Run | Generate LODs | Shadow meshes | Seconds | Scene bytes |
| ---: | --- | --- | ---: | ---: |
| 1 | On | On | 23.433 | 52,714,155 |
| 2 | Off | On | 21.583 | 49,510,612 |
| 3 | Off | Off | 21.409 | 46,654,605 |
| 4 | On | Off | 23.114 | 48,331,288 |
| 5 | On | On | 26.350 | 52,714,155 |

**Keep both options enabled.** Disabling both left 21.409 s of wall time. The first stock and both-off runs differ by 2.024 s, smaller than the 2.917 s spread between the two stock runs. This short fixed-order sequence has no statistical power to assign a stable gain to either flag. The different file sizes also show that the output changed. A separate empty project took 6.535 s with zero scene starts while the livery contract test was running. Treat that as a startup check only. Repeat with an exclusive host and instrument decode, embedded texture conversion, mesh generation and serialization before selecting a cache boundary. Avoid multiplying standalone times by thirteen because the full project shares startup and scheduling.

**Proposed change.** Price reuse of derived geometry per identical input, first on two contrasting schemes. Key by full source dependency set, engine and importer version, mesh attributes, index order, surface layout, transforms, skinning, material-dependent requirements and import settings. For incompatible slots or uncertain keys use the original generation path. Keep each published livery and provenance hash. Verify [frozen geometry](../../../app/aircraft/verify_f4u.gd#L157), [folding panels](../../../app/aircraft/verify_f4u.gd#L70), canopy, navigation lamps, shadows, all livery bindings and distance transitions. Require an equivalent clean reimport, target export and same-view hardware check. Discard reuse if it changes output, costs more in maintenance than it saves, or fails to improve complete imports. Keep runtime quality settings unchanged.

## Next changes for release engineering

1. Record per-pass monotonic time, last progress and time since progress, imported source IDs, CPU quota, RSS, free space and I/O counters. Keep the checked timeout and archive the report, source identity and last timed markers even on termination. The present log lacks per-asset attribution.
2. Repeat at least three fresh and three warm imports on the same runner class, same native installations and complete base revision. Compare with its last successful predecessor in both orders. Keep the OS page cache distinct from the project cache. A single per-file replay cannot establish total cost.
3. If one asset repeatedly dominates, vary only its processing in an isolated diagnostic copy. Check imported mesh, material, collision and dependency equivalence. For broad repeated costs, profile import stages first. Validate any cache against a clean build and invalidate on toolchain, preset, dependency or asset changes.
4. Require an uninterrupted full import under the existing budget followed by manifest, export and platform checks. Publish clean timings separately from incremental timings. Measure first Fly in an actual player with no editor import phase. This failure provides no attribution for in-flight stutter.
