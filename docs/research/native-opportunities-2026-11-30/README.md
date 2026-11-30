# Runtime, Blender and benchmark opportunities — 30 November 2026

Latest continuation: [immediate response, delayed work and statistics](latency.md) inspects main6461011, retains the new Linux component and independent audit, and updates the single plan. The findings below keep their original source/measurement scope.

**Current decision:** correct the custom-field coordinate contract; reject source-order chunks as a general replacement; measure the actual packaged collision/loading parent and a fresh Timber model baseline. Test validated template persistence and the small pinned Blender review-output experiment. Current main now implements Extra EP admission and glass fallback: [latest refresh](main-refresh.md). The [single plan](../../plans/native-concurrency.md) and [benchmark matrix](../native-concurrency-2026-11-29/benchmark-matrix.md) contain the current order. The dated experiment record below remains unchanged in scope.

Three GPT-6.2 Astra agents at max reasoning examined runtime opportunities, Blender/assets and independent falsification. The lead inspected current source and branches, ran bounded isolated CI, checked the original artifact, and integrated the findings. No production code or authored asset is changed by this investigation.

## Final current-main refresh

Main advanced during publication to `966793df6077df97f228bcbe0820676eb6773c37`. The [final source review](main-refresh.md) supersedes the earlier EP allocation: its actual generated aircraft, glass fallback, binding, rigid assembly consolidation and specific Windows presentation evidence are now delivered. The raw d220 material result below remains historical input evidence, not a defect in the new generated model. All 25 scenery and 54 coordinate input blobs remain identical; old native qualification does not transfer unchanged. The [single plan](../../plans/native-concurrency.md) removes redundant EP admission work and parks optional lower LODs behind an actual integrated-asset bottleneck. All measurements below retain their original pin.

## Source, branch and evidence identity

| Item | Identity / scope |
| --- | --- |
| Inspected main | `d2203ae6201db9bfaed8649d77181bb6d54869f0` |
| Prior inspected main | `259165077f0dce8a392601b1240e541b93119d9d`; two new commits and 20 changed paths |
| Current app / assets trees | `2094b1b095318a655315f7f50b429300d31d23d2` / `7cf388f18270d9d18f589b165ed1d07fc1c43c5c` |
| Research publication parent | `a8419553dd775ad85599db27e119168ee5a6ac35` on `research/native-concurrency-2026-11-29` |
| Isolated experiment | `07dd54ff30661c23be2143609eeb2b51409053ee` on `experiment/native-opportunities-2026-11-30`; 24 added workflow/research files, no app/assets delta |
| Engine | Godot `4.8.beta2.official.cafc17a19`, full commit `cafc17a192acf67903910a68aeb3c076c0907a4b` |
| CI | [Run 46465818450](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46465818450), [job 142014070183](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46465818450/job/142014070183), first attempt successful |
| Original artifact | `15400543371`, 2,360,837 bytes, 101 members; SHA-256 `1b2ebd1543f4c430e98bdc3b3351501a0ca5be6678349b856ae29fdc1b7a3857` |
| Retained evidence | [Original ZIP and receipts](../../../research/native-concurrency-2026-11-30/ci-evidence/), [reproduction](../../../research/native-concurrency-2026-11-30/README.md), [independent review](independent-review.md) |

The main delta adds the root-level [Extra 300 Electric delivery][extra], release records and minor tools/documentation changes; application runtime changes only its project version. The source paths measured below remain identical. The new source delivery is outside the unchanged production `assets` tree. The old 138-file Windows mirrored-source set has no intersection with the 20 changed paths. That comparison preserves old source observations; it does **not** turn the old whole-application receipt into a qualification of the new main revision.

The sibling multicore branch at `ec41217051c5f566bd2e94ebea46a9cdbe645261` is four commits behind the already consolidated `bedee5a6b8af4d3981599fde52866c1a4ccc4eb2`. Its 24 summary cells have eight median wins and five p95 wins. At up to four states only one median win is 1.028×, with p95 worsening from 27.963 to 82.524 microseconds. These toy endpoints after 24 warmup and 120 ticks are not flight evidence; the retained summaries do not recover discarded per-pair timings. There is no new reason to fund a work-stealing scheduler from that branch. [Existing sibling review](../native-concurrency-2026-11-29/README.md).

## 1. Measured tree-block experiment: useful stock result, decisive adverse result

### Question and exact intervention

The current [scenery validator][loader] checks 170 ordinary placements against 1,680 tree points. The stock clear case reaches 285,600 exact distance predicates. Fleet groups follow their existing metadata path and exemption; the public loader still reads and parses the 13 real parked-aircraft metadata lookups across six distinct files.

The isolated candidate builds 53 conservative axis-aligned bounds over contiguous groups of at most 32 points on **each public call**. It tests distance to a bound before checking that chunk's original leaves. It neither sorts nor caches nor creates workers. The full bounds construction is timed. Fewer than 64 trees, non-finite projected points or a non-finite radius use the original linear path. The exact leaf remains native `Vector2.distance_squared_to` with the original strict `< radius * radius` rule. Projection and bound arithmetic use the same float32 vector semantics, while the radius remains the script float64 value. [Candidate and harness](../../../research/native-concurrency-2026-11-30/scenery-probe/).

This precision detail matters: [Godot documents Vector2's default 32-bit coordinates](https://docs.godotengine.org/en/stable/classes/class_vector2.html), distinct from script scalar precision. A broad phase using different rounding can reject a point that the original leaf would accept. Directed cases place the critical target alone in the third chunk of 65 finite points, so the float-bound checks exercise the candidate rather than its small-input fallback. The raw-double and inclusive-cutoff counterexamples are diagnostic scalar counterexamples, not whole-program injected-mutation tests.

### Measurement design

One GitHub Ubuntu 24.04 hosted x86-64 VM reported AMD EPYC 7763 and four eligible virtual logical CPUs (two reported cores with SMT). This supplies no dedicated physical-core entitlement. The official engine executable SHA-256 is `34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564`.

Nine fresh processes use three cyclic blocks: `A1/B/A2`, `B/A2/A1`, `A2/A1/B`. A1 and A2 execute byte-identical original source. Each process measures four cells: original-order and deterministically shuffled trees, each through `validate` and public `load_from`. Every cell has ten warmup and 60 recorded calls: **2,160 recorded calls**, plus 360 warmups. Calls are repeated warm operations; this is not a cold-filesystem startup study. File read/JSON work and new bounds remain inside `load_from`. Typed output checks occur outside each timed call and inside the charged whole process.

The shuffled control uses exactly the same points and placements, Fisher–Yates seed 230117. No workload is deleted. Counts are independently recomputed from source and inputs, not intrusive measured counters:

| Layout | Original exact predicates | Candidate bounds | Candidate exact leaves |
| --- | ---: | ---: | ---: |
| Stock source order | 285,600 | 9,010 | 8,128 |
| Same points shuffled | 285,600 | 9,010 | 257,648 |

### Public loader results

All times below are milliseconds. A is the arithmetic mean of the two **per-process** A medians or p95s in the corresponding block; samples are not pooled. Positive saving means faster B.

| Layout / block | A p50 mean | B p50 | Median saving | A p95 mean | B p95 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Stock / 1 | 14.93025 | 6.94550 | 53.48% | 15.3055 | 7.097 |
| Stock / 2 | 14.70900 | 6.73800 | 54.19% | 15.4100 | 6.967 |
| Stock / 3 | 14.58325 | 6.76550 | 53.61% | 14.8905 | 6.943 |
| Shuffled / 1 | 15.05200 | 18.71350 | **−24.33%** | 15.3255 | 19.401 |
| Shuffled / 2 | 14.71100 | 18.70300 | **−27.14%** | 15.0515 | 19.349 |
| Shuffled / 3 | 14.49900 | 18.87250 | **−30.16%** | 14.8880 | 19.198 |

Stock A/A median spread peaks at 2.2873%; the preregistered max(5%, twice that spread) screen is 5%. The stock component passes; the shuffled component fails badly, including 26.59–28.95% worse p95. `validate` alone has the same qualitative outcome: about 56.9% faster stock, 27.1–31.0% slower shuffled. Each process contributes only 60 samples per cell; no stable extreme-tail estimate or hardware-wide confidence interval is claimed.

Whole-process peak RSS overlaps: A 154,992–156,376 KiB, B 154,904–156,244 KiB. There is no demonstrated memory saving. Whole-process elapsed includes all four mixed cells and checking (A 4.62–4.91 s, B 4.06–4.16 s); it is not a product loading interval. [Raw summary](../../../research/native-concurrency-2026-11-30/ci-evidence/scenery-summary.json).

**Disposition:** reject unconditional adoption. Approximately 7.82–7.98 ms was removed from this stock Linux component, but no Home/Fly parent or frame improvement is measured. Do not subtract it from earlier Windows timings. A next experiment may use an order-independent grid or charge a cheap quality decision and linear fallback, after the coordinate contract below is corrected. Its query envelope needs a conservative floating-point proof or bounded fallback, not just an exact leaf: the independent reviewer supplied a cell-boundary counterexample now required by X11. The static 32 m grid census—1,680 insertions, 490 occupied cells, 1,956 bucket visits and 42 exact leaf tests for these clear queries—is an algorithmic lead, not elapsed-time evidence. Bound cell/query ranges, integer conversion, memory and fallback; sparse data can make indexing cost more than scanning. See [X11](../native-concurrency-2026-11-29/experiments.md#x11-order-independent-tree-search-with-a-budget).

### Correctness actually checked

Fourteen typed public-result pairs and two public file-refusal cases match, together with 4,160 generated predicates (1,029 hits, 3,131 misses) and 13 directed cases. Coverage includes strict equality, adjacent float64 radii, float32 projection/subtraction, negative coordinates, zero/huge/non-finite values, invalid group order, runway refusal precedence, fleet metadata and valid-invalid-valid reuse. This is substantial bounded coverage, not a proof for every field or every floating-point configuration. The candidate intentionally preserves the original coordinate behavior; it does not silently fix the next defect.

## 2. Confirmed custom-field coordinate defect

The original `SceneryLoader._tree_points` copies pilot-relative tree offsets, while rendering and [CollisionWorld][collision] add the field's pilot origin. Prop placements are world coordinates. A valid custom field with pilot `(10, 0)` and a tree offset `(300, 400)` therefore has its actual tree at `(310, 400)`.

The separate pinned-engine fixture uses the original FieldLoader, SceneryLoader and CollisionWorld, with 54 original dependencies. A round bale has radius 0.8485281467437744 m and requires another 3 m of tree clearance. Four observed outcomes establish both directions of the error:

| Pilot north/east | Bale north/east | Original validator | Actual world interpretation |
| --- | --- | --- | --- |
| `(10, 0)` | `(310, 400)` | Accepted | Tree trunk and bale proxy centers coincide |
| `(10, 0)` | `(300, 400)` | Refused as within tree clearance | Tree is 10 m away; this placement is clear |
| `(0, 0)` | `(300, 400)` | Refused | Correct coincident-tree refusal |
| `(0, 0)` | `(310, 400)` | Accepted | Correct 10 m separation |

The field itself passes its geometric admission rules. This is a demonstrated custom-field validation bug; it is not a claimed stock-field crash because the stock pilot origin is zero. The earlier stock `+100` smoke case fails the flight-box rule first and **does not** establish this defect. The dedicated test does. [Fixture and original-source reconstruction](../../../research/native-concurrency-2026-11-30/tree-offset-fixture/) · [checked observation](../../../research/native-concurrency-2026-11-30/ci-evidence/tree-offset-observation.log).

**First implementation ticket:** settle the world-coordinate contract in the scenery owner, then fix this one mismatch without changing collision geometry or numerical flight behavior. Require positive/negative shifts in both axes, unchanged zero-origin typed results, original refusal precedence, valid-invalid-valid reuse and agreement with installed world proxy positions. Keep this correctness patch separate from the search optimization; otherwise A/B equality would bless an old bug or confound a semantic change with performance.

## 3. Raw Extra EP delivery at d220: admission evidence

### What the new delivery contains

At the measured d220 pin, this raw delivery is the Roger Hardie 1.03 m electric Extra, approximately 812 g in the author's report. It is distinct from the current Great Planes Extra 300S .60 glow catalog entry `gp-extra-300s-60`. At d220 the root delivery was not a live catalog model. Latest main adds a separate EP entry and derived model as documented in the final refresh. [Binding][bindings] · [author report][extra-audit].

An independently reproduced census of the three GLB first JSON chunks finds:

| Source metric | Complete | Exterior | Animated controls |
| --- | ---: | ---: | ---: |
| Bytes | 40,474,300 | 32,813,560 | 33,496,404 |
| Scene roots | 1 | 1 | 173 |
| Reachable nodes | 486 | 216 | 213 |
| Mesh definitions / instances | 459 / 459 | 189 / 189 | 189 / 189 |
| Primitives | 479 | 205 | 204 |
| Indexed source triangles | 1,189,741 | 981,655 | 1,020,659 |
| Materials / embedded images | 81 / 20 | 55 / 20 | 55 / 24 |
| Animations | 0 | 0 | 1 |

All referenced meshes are reached once. Indexed counts can include degenerate triangles; they do not measure visible triangles, imported LOD selection or GPU submissions. The animated GLB is not simply the exterior plus a clip: it has 39,004 more triangles, 173 roots and different image/geometry content. Animation views occupy only 91,224 bytes of the 682,844-byte total difference. The clip has 32 channels over 20 nodes. All three exports retain nine `Pivote_*` nodes and four film meshes with the two named morphs; their position/normal views occupy 5,338,768 bytes. Do not discard those states as redundant static geometry.

The inspected first chunks total 833,140 bytes. The binary chunks were not downloaded or independently hashed; Git blob identities, source sizes and exact JSON SHA-256 values bind this metadata observation. The ZIP central directory contains 80 entries; the retained receipt identifies ranges, CRCs and hashes for the ten inspected members, including selected exporter source. Matching `.blend` backup blob identities do not establish extra Git object storage to recover. The MakeHuman component's CC0 notice does not establish the entire aircraft's license. [Census and receipt](../../../research/native-concurrency-2026-11-30/blender-evidence/).

### Runtime material observation

Both original glass records use optional `KHR_materials_transmission`, core alpha one and opaque/default alpha mode. The tiny fixture copies the complete original canopy and instrument-glass material objects and adds an opaque clone and an alpha-0.25 BLEND clone. Four indexed triangle surfaces deliberately overlap: this fixture inspects emitted resources, not pixels.

On pinned Godot, `GLTFDocument.append_from_buffer` and scene generation succeed. Every source index maps to the intended emitted `StandardMaterial3D`:

| Material | Albedo alpha | Transparency enum | Refraction enabled |
| --- | ---: | ---: | --- |
| `Canopy_PETG_Claro` | 1.0 | 0, disabled | false |
| `Instrumento_Vidrio` | 1.0 | 0, disabled | false |
| Matched opaque control | 1.0 | 0, disabled | false |
| Matched BLEND control | 0.25 | 4, alpha depth prepass | false |

The runtime extension roster advertises neither transmission nor IOR. Original material colors match the expected linear-to-sRGB conversion. This confirms the predicted **runtime material-property incompatibility on these two resources**. It does not qualify editor `ResourceImporterScene`, a full aircraft, a packaged app or displayed transparency. [Source-bound probe](../../../research/native-concurrency-2026-11-30/blender-evidence/glass-probe/) · [result](../../../research/native-concurrency-2026-11-30/ci-evidence/glass-result.json).

[Khronos specifies transmission separately from alpha coverage](https://github.com/KhronosGroup/glTF/blob/main/extensions/2.0/Khronos/KHR_materials_transmission/README.md). Blindly replacing transmission with alpha 0.25 is not physical equivalence. Use the project's admitted glass treatment in a derived adapter and compare a real cockpit/checker view. Preserve the owner source. Complete the EP-specific axes, datum, rest/hinge, gear and section bindings before a runtime performance claim; the common adapter already supplies `airplane`/`propeller` wrappers, so absence of those raw source names is not itself a contract violation.

### Historical geometry nomination, superseded by current integration

`Film_Fuselaje` has 176,489 triangles and `Capota` 131,270: together 307,759, or 31.35% of exterior source geometry. Start a derived-asset experiment on the fixed fuselage alone, with an unchanged round-trip control, then consider the cowling. Preserve all other meshes, pivots, morphs, UVs, normals, materials and rest transforms. Air intakes, spinner gaps, translucent film and close-up seams make blind interior stripping unsafe.

The pinned editor importer enables LOD/shadow-mesh generation and index optimization for eligible meshes by default. Shadow-mesh generation skips blend-shaped meshes, including the four film targets when their morphs are preserved; actual EP imported levels/resources remain unmeasured. [Pinned shadow-mesh implementation](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/resources/3d/importer_mesh.cpp#L955-L972). Compare actual imported resources and selected LODs before assuming source triangle reduction improves frames. Measure authoring/export time, fresh import, resource bytes, first use and matched close/flight views separately. This is a potential **new-aircraft integration** experiment, not an improvement to today's production Extra. [X14](../native-concurrency-2026-11-29/experiments.md#x14-optional-extra-ep-lod-after-current-asset-attribution).

## 4. Reinterpreting the existing Windows evidence

### The loose-file scans are a source-editor cost

Current [NativeStage][native-stage] handles `template_release` before `_source_error`: Windows/Linux use packaged `NativePackage.identity`, while macOS retains its own live guard. [NativePackage][native-package] memoizes `_inspect()` once but duplicates its cached result for each `identity()` call. Only the source-editor path scans the 138 loose mirrored files.

The earlier 78.298–80.787 ms nested scan remains a valid measured source-editor attribution. It is **absent from the Windows/Linux exported runtime route** and cannot justify a packaged-player optimization priority. Cold package identity work and recurring manifest duplication are separate unmeasured hypotheses. Keep them separate from first native-library admission, field configuration and final native install/context. No guard should be removed on this evidence.

### Collision build and install remain plausible owners

Reanalysis of existing raw rows, without rerunning them, sums the disjoint `build_collision_world` and `set_collision_world` spans **within each entry** and divides by that same entry's parent. It does not sum independent medians or nested spans:

| Historical source-editor block | Warm build ms | Install ms | Sum ms | Share of contact parent | Share of numeric startup parent |
| --- | ---: | ---: | ---: | ---: | ---: |
| Startup 1 | 96.263 | 41.125 | 137.388 | 40.73% | 24.10% |
| Startup 2 | 96.283 | 42.257 | 138.540 | 40.85% | 24.39% |
| Startup 3 | 95.627 | 41.810 | 137.437 | 41.05% | 24.29% |
| Field 1 | 78.867 | 43.722 | 122.589 | 43.60% | 26.65% |
| Field 2 | 81.736 | 49.651 | 131.387 | 45.00% | 27.70% |
| Field 3 | 80.150 | 43.374 | 123.524 | 43.76% | 26.81% |

These are distinct old hosted campaigns/CPU models, not six measurements of today's package and not an improvement across runs. Cold build/install account for 64.6–68.2% of their contact parents, separately. [Original startup rows](https://github.com/bultodepapas/OpenRCsimulator/tree/a8419553dd775ad85599db27e119168ee5a6ac35/research/native-concurrency-2026-11-29/startup-ci-evidence/attempt-01/runs) · [original field rows](https://github.com/bultodepapas/OpenRCsimulator/tree/a8419553dd775ad85599db27e119168ee5a6ac35/research/native-concurrency-2026-11-29/field-ci-evidence/attempt-01/runs).

A collision cache hit still pays scenery loading, metadata, identity serialization/keying, world decoding and session duplication. The retained witness is 4,987,844 bytes, 6,139 proxies and 1,078 bins. Main retains the original camera world; removing the session copy without proving independent ownership changes aliasing. The next useful trace observes the actual package, real rendered Home → Fly route, normal audio, cold/hit cache states, first contact and camera, and current 8 MiB cache budget. Select a removable owner there before designing a native boundary or another pool.

## 5. Concrete unrun experiments and expected return

The EP admission and X14 rows describe the initial d220 allocation. The [final refresh](main-refresh.md) retires the former and parks the latter behind a measured current-asset bottleneck, preserving current lossless LOD0. Other candidates retain their stated prerequisites.

Efforts are engineering person-day estimates for a discriminator/prototype, excluding machine provisioning and full release qualification. Expected benefits below are hypotheses; only the tree experiment above has new timings.

| Order / experiment | Why it deserves investigation | Complete cost and decisive control | Estimate / stop rule |
| --- | --- | --- | --- |
| Correctness first: custom-field frame | Exact source bug demonstrated in both acceptance directions | Compare original/corrected geometry contract, zero-origin controls and installed proxy positions | 0.5–1 day scoped fix and cases; keep separate from X11 |
| Extra material/binding admission | Two authored glass resources emit opaque runtime properties | Exact source material, opaque/BLEND controls, real cockpit pixels, full EP binding and retained owner source | 1–3 days first adapter/visual discriminator; no geometry performance claim until it passes |
| Packaged collision attribution, then X11 | Existing build/install costs and new tree locality result identify plausible work; shuffled control vetoes current candidate | Charge public acquire/load/key/build/decode/install and first use; A/A, stock/shuffled/clustered/empty/invalid fields, bounded fallback | 0.5–1 day attribution, 1–3 days next search prototype; reject parent or adverse-input regression |
| X12: offline Timber repair templates | Existing Windows cache-cold complete repair medians 463.616 and 395.532 ms versus warm 13.640 and 11.672 ms; source identity revalidated | Persist the current five target entries, including exact material-free templates or no-op markers; charge key/hash/read/decode/verify/install/first usable model; two independently painted instances and stale-transform fallback | 2–4 days prototype; reject wrong arrays/LODs/material ownership, stale acceptance or no complete first-build gain |
| X13: MPFB fast build without review outputs | Generator exports shipping glTF before unconditionally rendering PNG and saving `.blend`; these review outputs are outside packing inputs | Two-pilot A/A and alternating A/B; other nine unmerged closures identical; compare all 11 final GLBs and two atlases byte-for-byte; include merge and packaging | 0.5–1 day on provisioned authoring host; stop if shipping bytes differ or charged parent does not improve |
| X15: first-Home light layout sidecar | Historical first-aircraft 937 ms and another cold night-kit breakdown around 450 ms nominate cold work; shipped warm shelf already 9.2 ms | Same neutral Corsair preview and layout algorithm; exact anchors/hosts, key-relevant equipment/hinge fallback and same-geometry paint-livery reuse, day/no-kit/warm controls; charge read/decode/validation/first draw | 0.5–1 day attribution, 2–4 days pilot; reject moved first-use cost or wrong live attachment |
| X14: bounded Extra fixed-mesh reduction | Two fixed source meshes account for 31.35% of exterior triangles | Start fuselage only; unchanged exporter round-trip control, source/derived separation, actual imported LODs and close/flight visual tests | 1–3 days after material/binding admission; stop if current LODs already meet endpoint or any visual/pose gate fails |

Timber already has the paint-grid/bulk-split optimization and eight-entry material-free in-process LRU; adding another generic cache repeats shipped work. The new idea persists the current validated representation across processes using its exact key plus an outer persisted-format/engine/encoding identity that the in-process key does not currently contain. Five retained entries (29 surfaces) total about 1,882,664 logical array bytes in the historical study; that is not a serialized-file size or memory saving. [Current implementation][timber] · [historical TT-21 evidence][timber-evidence].

MPFB already supports incremental outfit/pose generation and shared atlases. The current comments suggesting roughly eight minutes for all people and two for two pilots are author estimates, not stage measurements. Blender 5.2.2, MPFB 2.0.18, pinned source packs, transmitter input and nine staged unmerged closures are needed; this session did not have that authoring environment. No local Blender 4.3.2 substitute was benchmarked. Any later warm Blender or process-sharded arm must use private output/profile directories and a single shared-merge owner: same-outfit poses currently share texture paths. [Generator][people] · [authoring manifest][people-manifest].

Home's later selection worker is distinct from initial synchronous construction. Its 3 ms per main-thread snapshot advance and 96 MiB input cap are configured budgets, not measured worker duration or residency. The 937 ms and approximately 450 ms observations are different scopes/frames and must not be added. `prepare_layout(root)` reads live Node/mesh geometry; `layout_from_geometry` consumes detached values and returns a compact node-free dictionary. Live `attach(root, prepared_layout)` retains crash/anchor ownership. A prepared layout must represent the actual preview geometry, not a cheaper parked-aircraft substitute. [Home owner][home] · [light layout][lights].

Physical M1 pixels/GPU attribution remains its own immediate hardware ticket. The historical 24.6 ms GPU / 24.7 ms frame and oversized backing surface justify checking actual dimensions/passes, not claiming CPU scheduling will improve it. Original native/IPC controls and closed X02 remain preserved. No worker/core scaling, process-parallel Blender run, physical target or GPU experiment was performed in this continuation.

## 6. Independent falsification and evidence limits

The verifier independently decoded raw Godot Variant data without importing the candidate or its reducer, reconstructed public source semantics, replayed float32 predicates, reduced all 2,160 raw timings, and checked the 15 checked command logs and all 101 archive members. The controls check binds 54 original offset dependencies, source-bound glass objects and exact fixture bytes. The lead also corrected a static census helper's 31-bit FNV mask to the source's full `0xFFFFFFFF`: stock choices happen to be unchanged, but a three-choice counterexample distinguishes them. Static modeling is not treated as execution proof.

Eight deliberately corrupted disposable evidence copies expose the frozen CI reducer's limitations:

| Corruption | Frozen reducer | Independent verifier |
| --- | --- | --- |
| Same wrong output hash across all arms | Rejected | Rejected |
| Missing measured cell | Rejected | Rejected |
| Wrong recorded process order | Rejected | Rejected |
| One-sided typed refusal corruption | Rejected | Rejected |
| Key-preserving permutation of sample rows | Accepted | Rejected |
| Same non-primary refusal corruption in both arms | Accepted | Rejected |
| Same predicate bit flipped in both tapes | Accepted | Rejected |
| Forged checked-log digest | Accepted | Rejected |

The row permutation preserves per-cell numeric values but destroys recorded source order; it is a provenance failure. Both checkers accept the original artifact, and the independent results reproduce the stock win/shuffled loss. Preserve the original reducer as an immutable experiment record. **Require the independent semantic/provenance checks for reproduction and any adoption decision; the original green reducer alone is insufficient.** [Review and mutation details](independent-review.md) · [checker sources and receipts](../../../research/native-concurrency-2026-11-30/independent-review/).

Local Godot 4.7 development smokes are excluded from pinned conclusions and timings. One early offset smoke lacked the vegetation catalog; that fixture dependency was corrected before CI. The pinned workflow passed its first attempt. No TSan race campaign, native flight, audio continuity, GPU visibility, exported application, physical macOS/Linux/Windows performance or representative core scaling is established here.

## 7. Separate release-CI observation

At the recorded inspection, both v4.0.2 tag and main workflows target `d2203ae`. The [tag release job](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46457800860/job/142004062261) exceeded its 600-second checked fresh-import budget and exited before the per-platform export loop; dependent Windows package qualification was skipped. The [same-source main release job](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46457800572/job/142005438968) succeeded, and its [NK-4 Windows package qualification](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46457800572/job/142024243205) subsequently passed. Last logged vegetation filenames do not identify a causal asset. This paired outcome argues against inferring an unconditional content regression. Retain the tag failure as a separate import-reliability investigation; do not retry blindly, increase the budget without attribution, or describe the successful component probe as a release gate. [Import boundary](https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/export.sh#L169-L171).

[extra]: https://github.com/bultodepapas/OpenRCsimulator/tree/d2203ae6201db9bfaed8649d77181bb6d54869f0/EXTRA%20300%20Electric
[extra-audit]: https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/EXTRA%20300%20Electric/Auditoria_Extra300.md
[bindings]: https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/assets/aircraft/model-bindings.json
[loader]: https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/scenery/scenery_loader.gd
[collision]: https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/scenery/collision_world.gd
[native-stage]: https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/sim/native_stage.gd#L1276-L1310
[native-package]: https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/app_state/native_package.gd#L12-L21
[timber]: https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/aircraft/timber_visual_details.gd#L264-L390
[timber-evidence]: https://github.com/bultodepapas/OpenRCsimulator/tree/d2203ae6201db9bfaed8649d77181bb6d54869f0/docs/research/timber-integration/TT-21/unsmoothed-split-20261109
[people]: https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/tools/scenery/population/generate_people.py#L739-L797
[people-manifest]: https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/assets/scenery/population/HUMAN_SOURCES.json
[home]: https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/ui/home_scene.gd
[lights]: https://github.com/bultodepapas/OpenRCsimulator/blob/d2203ae6201db9bfaed8649d77181bb6d54869f0/app/render/world/aircraft_lights.gd#L750-L799
