# Runtime and asset opportunities, 30 November 2026

Source-scouting record prepared before the pinned component CI. Its proposed probes were subsequently executed where specified in the [integrated findings](README.md); that report and the [single plan](../../plans/native-concurrency.md) control current dispositions. Historical timings and static counts below retain their original scopes.

Source used throughout is `bultodepapas/OpenRCsimulator` at `d2203ae6201db9bfaed8649d77181bb6d54869f0`. The compare against `259165077f0dce8a392601b1240e541b93119d9d` has two commits. Production `app/` changes only the project version. Changes elsewhere comprise the new Extra 300 source delivery, release records and two D11g tool edits. Treat the prior app-tree identity as historical. The sanctioned engine pin in the prior reports is Godot 4.8-beta2 `cafc17a192acf67903910a68aeb3c076c0907a4b`. No engine, native kernel or CI benchmark was launched by this scout.

## Collision construction plus installation

I re-read the six individual process reports below on research commit `a8419553dd775ad85599db27e119168ee5a6ac35`. For each cycle the numerator is `spans_usec.build_collision_world + spans_usec.set_collision_world`. The durations are nonoverlapping. The two denominators are that cycle's own `contacts_owner_usec` and `total_usec`. Both groups retain their original host and probe identities. The primary field-only profiling window excludes the two collision calls. The rows here use the startup **timed** arm and the field **plain** arm. In the latter the earlier field-operation stopwatch and immediate witness are still present. All reported cache hits are main-thread hits. Each full-world witness has 4,987,844 bytes, 6,139 proxies, 1,078 bins and SHA-256 `ca6a0af1dc1603e0e99c46e1dd3dd12c1f9e079c63dfca2a4c97cfbae18a0e77`. All six report eight accepted native-integrated answers per entry without faults. The warm hit is a new detached session in the same process.

| Archive and block | Warm collision build ms | Warm session install ms | Both ms | Warm contacts % | Warm complete numeric startup % | Cold build + install ms | Cold contacts % |
|---|---:|---:|---:|---:|---:|---:|---:|
| Startup 1 | 96.263 | 41.125 | 137.388 | 40.73 | 24.10 | 366.016 | 64.88 |
| Startup 2 | 96.283 | 42.257 | 138.540 | 40.85 | 24.39 | 384.629 | 65.92 |
| Startup 3 | 95.627 | 41.810 | 137.437 | 41.05 | 24.29 | 368.204 | 64.60 |
| Field 1 | 78.867 | 43.722 | 122.589 | 43.60 | 26.65 | 329.706 | 66.97 |
| Field 2 | 81.736 | 49.651 | 131.387 | 45.00 | 27.70 | 338.097 | 66.94 |
| Field 3 | 80.150 | 43.374 | 123.524 | 43.76 | 26.81 | 349.880 | 68.18 |

Sources are the three `block-*-timed.json` files in [startup runs](https://github.com/bultodepapas/OpenRCsimulator/tree/a8419553dd775ad85599db27e119168ee5a6ac35/research/native-concurrency-2026-11-29/startup-ci-evidence/attempt-01/runs) and three `block-*-plain.json` in [field runs](https://github.com/bultodepapas/OpenRCsimulator/tree/a8419553dd775ad85599db27e119168ee5a6ac35/research/native-concurrency-2026-11-29/field-ci-evidence/attempt-01/runs). Physical Windows separately showed 360–374 ms repeat-entry contact callbacks without these nested owners. The older physical M1 setup profile separately logged 105,570 calls / 46 ms for `_cache_value_is_safe` and 35–89 ms for `set_collision_world`. Its profiling window and hardware differ. No headless fraction above measures removable time or the rendered callback. [Physical M1 report](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/docs/research/god-test/2026-11-28-m1-native-tour.md#L127-L150)

The live Club adapter reaches `CollisionSetup.build`, which loads/validates scenery, makes a detached copy and loads lights. `CollisionWorld.build` checks outer shapes and track, loads parked model snapshots, recursively vets the precise key, serializes it and compares full key bytes. A hit uses `bytes_to_var` to decode a new dictionary. Installation checks the world header and identity and uses `world.duplicate(true)`. The original returned dictionary remains referenced by both camera and crash presentation. A public getter deliberately supplies another detached view. A shared mutable dictionary would break isolation. The mainframe frametime report also copies the installed world to read its identity, but does so once *after* sampling. The latter does not explain steady-flight frame time. [Scene acquisition](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/scenery/collision_setup.gd#L10-L25) · [Exact key and hit](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/scenery/collision_world.gd#L73-L106) · [Key budget and inputs](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/scenery/collision_world.gd#L188-L245) · [Solver ownership](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/sim/flight_session.gd#L2200-L2256) · [Camera ownership](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/main.gd#L1134-L1146)

To apportion it, profile the actual public `Landscapes.collision_world` and `set_collision_world` windows separately, following the existing plain, debugger-only and scoped-script-profiler comparison. The debugger-only arm has the debugger on and profiling off. Report disjoint load/normalize, parked metadata, key validation/encoding, hit decode and install. Inclusive helper totals shared between two callers cannot be assigned twice. Engine built-ins in script self time do not distinguish primitive costs. An independent paired microprobe can time Godot `bytes_to_var` and `duplicate(true)` on the identical production result, charging construction, callers' actual ownership and first use where claimed. The decisive comparison is still the complete control/candidate route. A faster standalone primitive does not establish its share there. Inspect cold miss, warm hit, worker bypass, cache budget, nested camera/session alias isolation, first near-prop contact, first camera obstruction, accepted native tape and mutated inputs. Preserve the public late/Mac policy, reset/publication refusal, cache's 8 MiB cap, changed-key eviction and defensive object/depth guards. Estimate 0.5–1 engineering day for a scoped discriminator, excluding physical hardware access. [Cache and mutation oracle](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/tests/test_collision_world_cache.gd#L43-L150)

## Exact scenery treeline clearance

Both `Scenery.begin_attach` and `CollisionSetup.build` call the same scenery loader when enabled and applicable. Stock accepted Club data has one treeline of 1,680 points and 41 `instances` groups containing 170 placement rows. Each row runs an exhaustive strict squared-distance query against every tree. Seven `fleet` groups have 13 other placements, which do not call this predicate. Fleet validation does read parked snapshot metadata per placement, then the world builder reads again once per distinct aircraft/configuration, six stock combinations. Reuse of metadata is secondary until shown to matter. The large existing *collision world cache* is downstream of the scenery read/validation and does not suppress these queries on hit. [Loader, queries and early rejection](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/scenery/scenery_loader.gd#L261-L342) · [Scenery entry point](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/scenery/scenery.gd#L183-L201)

I evaluated counts from exact stock data with per-operation float32 rounding for Godot `Vector2` and a float64 threshold. All 170 original outcomes are clear, for 285,600 exact point predicates each successful validation. A 32 m square grid with one additional whole cell on each side of the query rectangle inserts 1,680 trees into 490 occupied cells. It performs 1,956 bucket lookups and 42 original exact distance tests, returning the same 170 booleans. Including the 1,680 insertions matters. These are counts, without elapsed time, allocation, normalized-output or engine-parity evidence. An alternative in source order built 53 AABBs around successive blocks of 32 trees and required 9,010 bound checks and 8,128 exact point tests. The one-axis data is not already globally sorted. The smallest stock clearance margin is about 20.814 m. Negative and near-threshold fixtures therefore matter more than the all-clear stock equality alone.

| Candidate grid | Occupied cells | Cell queries, one-cell halo | Original distance checks |
|---|---:|---:|---:|
| 16 m | 1,142 | 2,522 | 0 |
| 32 m | 490 | 1,956 | 42 |
| 64 m | 204 | 1,762 | 396 |

**Discriminator.** Run a fresh per-validation native Godot benchmark for the exact original loop, A/A, and candidate. Build the cell table within every candidate measurement. Include empty and small fields and high-density near-miss fixtures. Reserve complete stock `Loader.load_from`, `Landscapes.collision_world` cold/hit, and an ordinary physical or rendered Home/Fly / package run for affected-workload evidence. Headless or custom harnesses can establish standalone work only. Reuse the checked runner and existing `test_scenery_loader` and `test_collision_world_cache` suites. Preserve first refusal / exact error order, normalized bytes, exact world, cache counters, native identity/answers and 240 Hz checkpoints when measuring a flight. No global cache, launcher change, native admission bypass or simulation-tick change is necessary. A simple local broadphase with exact distance oracle is preferred unless the measured parent warrants a native bulk leaf. Estimate 0.5–1 day for a scoped component screen and 1–2 days for a checked production candidate plus affected routes if the screen supports it.

**Numeric and adversarial controls.** Build keys and query centers from the *same float32 Vector2 values* `_tree_points` and `_tree_clash` use. Preserve `p.distance_squared_to(t) < r * r`, where `r` is the existing float64 sum. The authored stock field's pilot is zero; current `_tree_points` copies authored offsets as-is. Do not add the pilot offset for custom fields as an accidental behavior change. Test exact radius, both adjacent float32 values, a candidate in the next cell in each diagonal quadrant, negative cell boundaries, signed zero, coincident points with zero radius, multiple or empty treelines, late-only hits, group error precedence, and dense cells. `SceneryLoader` accepts finite input scalars without universal horizontal or clearance bounds. Large finite inputs can become infinity in Vector2, or overflow a cell coordinate / span / enumeration product. Before integer conversion/check multiplication, cap finite absolute cell coordinates and query spans conservatively, compare cardinality using division or an overflow-safe cap, and fall back to the original scan for pathological radii and nonfinite projected coordinates. Do not allocate an area-proportional grid. Check table lifetime on rejected / canceled scenes and a completely fresh validator per load. A native arithmetic implementation would also need exact default precision and overflow/refusal behavior under supported build flags.

**Static reproduction.** Run the following with stock Python 3 from the pinned repository root. The four input blob SHAs are `a631028d482bd77a300496652004fe915c7ae9e3` (field), `26d169a73df3b823c1fc7c7dbf3c68b57e24da4b` (scenery), `e62ff5d84e18f8aa19093a829e9564974a53293b` (prefabs) and `1a14e2d76c41e40e23b05e251fde7ea42ddc0d63` (models). The loader blob is `772b11cfe548500ec9799996006fd502a164ed8c`. The script covers the finite stock input, records insertion/lookup/narrow-phase counts, and checks each original result. A compiled production routine still needs the exceptional-input guards above.

```python
import json
import math
import re
import struct
from pathlib import Path

def f32(x):
    return struct.unpack('<f', struct.pack('<f', x))[0]

def squared(x, y):
    x, y = f32(x), f32(y)
    return f32(f32(x * x) + f32(y * y))

def seed(label):
    value = 2166136261
    for byte in label.encode():
        value = ((value ^ byte) * 16777619) & 0xffffffff
    return value

assert seed('cars/0') == 2575726993

def read(path):
    return Path(path).read_text(encoding='utf-8')

field = json.loads(read('app/data/fields/default.json'))
scenery = json.loads(read('app/data/scenery/default.json'))
sizes = {}
pattern = r'"(\w+)":\s*\{size = Vector3\(([\d.]+), ([\d.]+), ([\d.]+)\)'
for source in ['app/scenery/models.gd', 'app/scenery/prefabs.gd']:
    for identifier, x, y, z in re.findall(pattern, read(source)):
        sizes[identifier] = (f32(float(x)), f32(float(z)))
trees = [(f32(n), f32(e)) for obj in field['objects'] if obj['type'] == 'treeline'
         for n, e, down in obj['positions']['value']]
queries = []
for group in scenery['groups']:
    if group['type'] != 'instances':
        continue
    choices = group.get('prefabs') or [group['prefab']]
    for index, (n, e, heading) in enumerate(group['placements']['value']):
        choice = choices[0] if len(choices) == 1 else choices[seed(f"{group['id']}/{index}") % len(choices)]
        r = 0.5 * f32(math.sqrt(squared(*sizes[choice]))) + scenery['profile']['tree_clearance_m']['value']
        queries.append((f32(n), f32(e), r))

def collides(query, tree):
    n, e, r = query
    return squared(n - tree[0], e - tree[1]) < r * r

baseline = [any(collides(q, t) for t in trees) for q in queries]
assert (len(trees), len(queries), any(baseline)) == (1680, 170, False)
print('baseline exact checks', len(trees) * len(queries))
for width in [16, 32, 64]:
    cells = {}
    for t in trees:
        cell = (math.floor(t[0] / width), math.floor(t[1] / width))
        cells.setdefault(cell, []).append(t)
    probes = leaves = 0
    results = []
    for query in queries:
        n, e, r = query
        candidates = []
        for i in range(math.floor((n - r) / width) - 1, math.floor((n + r) / width) + 2):
            for j in range(math.floor((e - r) / width) - 1, math.floor((e + r) / width) + 2):
                probes += 1
                candidates.extend(cells.get((i, j), ()))
        leaves += len(candidates)
        results.append(any(collides(query, t) for t in candidates))
    assert results == baseline
    print(width, len(cells), len(trees), probes, leaves)

groups = []
for start in range(0, len(trees), 32):
    group = trees[start:start + 32]
    north, east = zip(*group)
    groups.append(((min(north), max(north), min(east), max(east)), group))
bounds_tested = leaves = 0
results = []
for query in queries:
    n, e, r = query
    hit = False
    for (n0, n1, e0, e1), group in groups:
        bounds_tested += 1
        nearest = (max(n0, min(n1, n)), max(e0, min(e1, e)))
        if not collides(query, nearest):
            continue
        for tree in group:
            leaves += 1
            if collides(query, tree):
                hit = True
                break
        if hit:
            break
    results.append(hit)
assert results == baseline
assert (len(groups), bounds_tested, leaves) == (53, 9010, 8128)
print('32-tree groups, bounds tests, exact leaves', len(groups), bounds_tested, leaves)
```

**Chosen lower-complexity control.** The lead is screening the 32-tree source-order AABB option first. It needs no hash table, sorting, area-scaled queries or integerized coordinates. Per block, retain independent componentwise minima and maxima chosen directly from its trees. Computing an end as `origin + extent` could round the bound inward on a wide asymmetric chunk. Clamp the query's original Vector2 to the two corners and call the same native `distance_squared_to`. If the finite closest point is already at or outside the strict threshold, every finite tree in that block has a distance at least as large. Keep the exact leaf in source order for surviving blocks and fall back to the original scan for exceptional projected input. Charge preprocessing once for each loaded scene, including empty/no-prop, early refusal and sparse cases. A compact AABB is most useful on the stock file because some consecutive trees are locally correlated. Shuffling input or spanning widely separated points is a strong negative control; identical booleans and potentially little pruning are the expected results. More aggressive grids are an alternative only if the simpler path still leaves an important cost. Timing for the chosen implementation must distinguish inclusive separately rebuilt AABBs, paired linear A/A, and original/invalid public routes.

I ran the reproduction above against the four fetched file contents after recomputing their Git blob IDs. Its printed baseline and all four candidate count lines matched the reported counts. A source-order static first-hit comparison also agreed for 5,145 stock and constructed queries (2,253 hits and 2,892 misses). That included the 170 stock negative queries; four probes around every seventh stock tree; a synthetic hit only after a full 32-point chunk, duplicate points, zero radii, exact 3–4–5 cutoff, adjacent representable float32 center positions around a negative coordinate, infinity/NaN and empty inputs; and 400 seeded queries at each of ten sizes adjacent to block boundaries. This exercises the modeled float32 arithmetic, with original-scan fallback for nonfinite values. The original engine and its accepted checked public pair still own runtime parity and allocation evidence.

The reproduction uses `_seed`'s unsigned 32-bit mask and checks the high-bit witness `cars/0 = 2575726993`. An earlier scratch draft used a 31-bit mask. Comparing all 170 selected prefabs after the correction gave identical choices: 159 single-choice rows and 11 `cars` rows with four alternatives. In those 11 rows the high bit changes the hash by 2³¹, a multiple of four. A three-choice input would detect the difference for `cars/0` (source index 1, erroneous index 2). The corrected reproduction was rerun against all four verified blobs and returned the exact counts above. Its comparison covers these stock placement choices and distance queries, without claiming full normalized-seed parity for the earlier draft. [Pinned seed function](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/scenery/scenery_loader.gd#L103-L108)

To quantify order sensitivity I permuted only the 1,680 tree rows, preserving all 170 queries and all point positions. A Fisher–Yates shuffle driven by `s = (1664525*s + 1013904223) mod 2^32`, seed 230117, index `floor((s/2^32)*(i+1))`, retained all-clear outcomes but raised the exact leaf count from 8,128 to **257,648** alongside the same 9,010 bounds checks. Interleaving smallest/largest north after a coordinate sort gave 164,352 exact tests. The stock order makes this source-order grouping particularly effective. A shuffle is an adverse synthetic workload. A measured fallback or alternative becomes relevant only if such inputs are actually expensive and supported.

## First Home aircraft lighting

The physical M1 return repair already parks one visible model and its compact lighting layout. The repaired warm aircraft step cost 9.2 ms. The reported first Home aircraft step took 937 ms, and a separate earlier observed breakdown attributed about 450 ms to the light-layout trace when the selected hour needed a kit. These are different frames and conditions. At first Home the synchronous `finish_construction` invokes `show_aircraft`; it directly builds the aircraft, fits presentation, gathers the projected shadow and dresses lights. Later selection is already staged, with an owned snapshot worker and bounded 96 MiB input. `AircraftLights.prepare_layout` returns only model-local compact measurements. `attach(root, prepared_layout)` already accepts these and still resolves material emission and live anchors/hosts per root. [First/return measurements](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/docs/research/god-test/2026-11-28-m1-native-tour.md#L145-L168) · [First Home](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/ui/home_scene.gd#L161-L176) · [Later selection](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/ui/home_scene.gd#L539-L616) · [Measurement and live attach](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/render/world/aircraft_lights.gd#L750-L799)

A small import-time sidecar for one stock neutral parked model could feed the existing native Godot deserializer and normal light attachment. Generate it with the existing fitted-mesh algorithm and pinned engine for one validated Corsair geometry/equipment/pose/landing-anchor policy. Charge validation, resource read, first-use upload, allocation and input/draw latency, plus changed preset/livery/time and teardown. Retain dynamic fit on unavailable/stale/unsupported content and test a deliberate stale source, a moved hinge, prop-scale change, equipment, mismatched landing seat and imported livery. Warm parked shelf and first daylight/no-kit are negative controls. Full typed layout bytes, positions/group enablement, component identity and crash host attachment must match. No Node/GPU handles go into the sidecar. Flights, physical collision geometry and unregistered models keep their own contracts. The shipped single parked preview, bounded caches, and later asynchronous worker are already active. Estimated 0.5–1 day for cold attribution and 2–4 days for one asset plus the build and validation path. Physical M1 Metal/pixel attribution remains independent.

## Multicore Part I archive

`research/multicore-engineering-2026-11-29` at `ec41217051c5f566bd2e94ebea46a9cdbe645261` contains the report and [`fleet_jobs.cpp`](https://github.com/bultodepapas/OpenRCsimulator/blob/ec41217051c5f566bd2e94ebea46a9cdbe645261/research/native-kernel/multicore/fleet_jobs.cpp#L89-L116). That source compares the final four doubles per independent state after 24 warmup and 120 timed toy RK4 steps; it retains five alternating serial/parallel pairs per cell only long enough to report their aggregate. It outputs a median of run medians, a median of run p95s and a median of same-pair median ratios. There are no per-pair runtimes, tick samples or per-tick state witnesses in this commit. Its report prints seven selected table rows. The checked [comparison](https://github.com/bultodepapas/OpenRCsimulator/compare/ec41217051c5f566bd2e94ebea46a9cdbe645261...bedee5a6b8af4d3981599fde52866c1a4ccc4eb2) establishes that the advanced branch descends from Part I by four commits and adds the full [24-cell summary CSV](https://github.com/bultodepapas/OpenRCsimulator/blob/bedee5a6b8af4d3981599fde52866c1a4ccc4eb2/research/native-kernel/multicore/fleet_jobs_results.csv), Part II and its separate SPSC example/results. Part II explicitly identifies the CSV as inherited without another run. The research plan already [consolidates this result](https://github.com/bultodepapas/OpenRCsimulator/blob/a8419553dd775ad85599db27e119168ee5a6ac35/docs/research/native-concurrency-2026-11-29/startup-revalidation.md#L106-L114).

Independently counting the CSV yields eight median wins in 24 cells and five lower parallel p95s. Three of the median wins worsened p95. Across all 12 cells with one or four states, only one improved median (1.028×), and that cell's p95 rose from 27.963 to 82.524 µs. All 24 summary endpoints are marked equal; five final-state comparisons in each cell account for 120 endpoint pairs. The printed values permit these descriptive counts, without confidence intervals or a reconstruction of the discarded timing series. The toy covers a quota-constrained Linux container, fixed static partitions, and uniform isolated compute. It supports testing tails and workload size, with zero evidence of a threshold or general-purpose CPU scheduler for real player flights. The existing qualified product, GPU and fleet claims retain their separate identities.
