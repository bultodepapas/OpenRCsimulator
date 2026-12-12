# RCV-45 — Prepared native airfield geometry, 11 December 2026

Both cars already have a native body evaluator, but each RK evaluation calls back into script for the road under every wheel and hull probe. The [RCV-44 investigation](../RCV-44/README.md) found 29,767 full road samples over 540 Bisonte ticks. That count identifies a useful boundary; the profiler's native/self times include reentrant callbacks and cannot isolate solver time.

This change applies the aircraft native path's **prepare once, evaluate from detached data** approach to the existing car terrain and track. It does not install the aircraft integrator into a car model. Bisonte retains its body RK policy; Monster retains its nitro midpoint policy and nested body step. The 240 Hz clock, contact sweeps, tolerances, wet forces, damage and tick transaction remain intact.

## Implementation and rejected alternative

The ground extension now prepares a private surface vector, track geometry and feature IDs in `OpenRCAirfieldGeometry`. Each query evaluates the existing analytic microrelief and track at its exact coordinates. The code follows the script operation order, strict mask/feature precedence and signed-zero behavior; it does not interpolate or retain query results. Its local `.hpp` is included in the native source receipt. Direct inclusion of the aircraft terrain header was unsuitable because its math shim does not support this extension's MSVC toolchain.

`AirfieldCourse.prepare_road` owns only the sampler's required fields, with detached packed leaves and read-only containers. The native context owns a further copy of the numeric geometry. Lake composition still happens before adding the track overlay. Normal construction, surface precedence, friction blending, wet metadata, scenery walls and omission diagnostics remain in the script sampler. Public mutable-course sampling keeps its existing behavior; a ground session explicitly selects the detached road during preparation. Old native libraries without the optional preparation method and explicit reference selection retain script sampling.

A first stateless prototype re-decoded track dictionaries on every point query. Its seven local sampler rounds overlapped the reference timings, and its first whole-session result did not establish a gain beyond host noise. It is not the production route. The optional stateless native entry remains a comparison surface for decoding/preparation tests; the prepared route shares its arithmetic.

The context's code is part of the existing body binary identity, including Monster's composite identity. Course/script source identities also change. Cross-build checkpoint digests are therefore not equality tests; restoration and replay are checked within each identity.

## Verification

Pinned Godot is `4.8.beta2.official.cafc17a19`; the Linux extension uses locked GCC 13.3.0, `-fno-fast-math`, `-ffp-contract=off` and exceptions. The final native build passes load/float64 smoke and **16,422 checks**, including the geometry core. The separate final-source geometry run passes **33,570 checks**: prepared/stateless float64 bytes, custom/overlapping tracks, shoulders, ramps, banks, invalid input, independent contexts, source mutation, missing-method/malformed-result fallback and **8,468 complete road dictionaries**, including the lake.

Seventeen focused regression scripts pass **703 checks**, including both sessions, attitude integration, passivity, road batches, obstacles, shared scenery collisions, damage, checkpoint review, recovery/replay and the shared environment/kernel adapter. The full-scenery test drives both cars against axis-aligned and rotated buildings. Four existing airplane golden flights pass without re-recording, within their recorded tolerances. This is scoped software evidence; physical calibration, full CI and exported-package acceptance are separate gates.

Independent review found a new malformed-preparation failure: a string surface table reached a typed preparation call before the old sampler could reject it. A checked red run reproduced four script errors. The guarded implementation passes **22 of the 703 checks**, rejecting malformed replacement courses while preserving the accepted session checkpoint, with no diagnostics. Three initial sparse-project consumer attempts lacked assets; fresh complete-project reruns pass and supersede those attempts. All failed/aborted attempts remain in the local evidence.

The separate `session_observations.gd` control runs both cars at `track_technical`, `track_rollers` and `lake_shore`. All six cases match between committed pre-change sources/old native and final guarded sources/new native: **481 snapshots per case** of state, canonical telemetry, damage and event tape, plus accepted controls and the complete recording buffer. Each recording retains 481 samples, and each case restores its own matching-build checkpoint after perturbation. These fingerprints exclude source/backend identity fields that intentionally differ.

## Local paired control

The development VM is `vscode-megatron`, i5-10500. Three alternating native/native controls use the same frozen project, current car integration and either the previous verified library or the prepared-context library. They isolate the optional capability; the previous-library control includes the new script fallback. Median per-run means are descriptive shared-VM measurements:

| Vehicle / tape | Previous native library | Prepared geometry | Tick wall-time reduction |
| --- | --- | --- | --- |
| Bisonte, straight drive | 3.783 ms | 2.847 ms | 24.7% |
| Monster, mixed controls | 4.668 ms | 3.635 ms | 22.1% |

All twelve trajectories match their corresponding previous hashes: Bisonte `5fca0b17386ab69953b47cbfc58928b682c225b877497bf986a56f3638c5722e`, Monster `7da6584b0478e423010776859b39252036c7c8cc2af8e9c267679980a59ea1c6`. The Monster controls also retain complete replay, checkpoint restoration, official replay and trace replay. These controls predate the final malformed-input guard; target controls use the final guarded files and a source-before/source-after comparison. Monster p95 remains above 4.167 ms in every local round; one Bisonte round also exceeds it. No VM FPS or general 240 Hz acceptance is claimed.

## Target control and remaining gates

The final-source control ran on **Megatron CT206, i5-10500**, with the debug editor, one inherited logical CPU (`[3]`), nice 19 and idle I/O priority. Three alternating before/after rounds completed from **22:19:46 to 22:21:38 UTC** under the owning physical-host guard and benchmark locks. Frigate and other services remained active; this is monitored shared-host headless timing, not a claim that the whole physical host was idle. The bundle contains committed pre-change car sources and the previous verified native library, plus final candidate sources/library, exact probe files and SHA-256 manifests. Old God Test snapshots are preserved.

| Vehicle | Before mean → after mean | Reduction | Before p95 → after p95 | Timed ticks per version |
| --- | --- | --- | --- | --- |
| Bisonte | 3.340 → 2.629 ms | 21.30% | 4.546 → 3.663 ms | 1,440 |
| Monster Car 2 | 4.078 → 3.395 ms | 16.74% | 5.466 → 4.648 ms | 2,880 |

The lead independently recomputed these pooled distributions from the twelve hash-verified raw reports. Trajectories match all six runs of each vehicle; Monster's accepted tape and all replay checks match. All fourteen checked invocations, including two imports, pass without errors. The guard sampled 51–68 °C CPU temperature, at least 3.52 GiB available memory, zero full memory PSI and eight healthy cameras. Teardown left no owned processes, cgroup or held locks. Monster p95 and both maximum ticks still exceed the 4.167 ms interval; the measured improvement does not close the general real-time gate.

Uranio attempts stopped or refused before timing: a monitor initially misclassified an owned child and was corrected, then foreign ray-tracing work resumed. A first completed Megatron roster overlapped the lead's VM functional probe at 22:17–22:18 UTC; that entire roster remains diagnostic and is excluded from the table. The fresh roster above ran after those local Godot processes ended.

Four 1080p Forward+/Vulkan car cases were considered but **none launched**. Megatron had 5,110,764 KiB free; two isolated full source copies alone would leave 217,396 KiB before imports, frozen snapshots or output. No old cache/source was deleted to make space. Rendered FPS, output/driver selection and pace under rendering therefore remain unmeasured.

The **Linux development checkout now uses the measured candidate**, installed through explicit `--install-host-only` after confirming no local Godot process was running. A fresh process on the actual app passes all 33,570 geometry/complete-road checks, including prepared-context dispatch counts. Its receipt declares exactly Linux and `development_host_only: true`; other platform binaries are not qualified by that installation. The normal two-platform install/export gate remains unchanged. Nine installer tests cover host-only identity checks, invalid inputs/flags, unsupported hosts, safe per-file replacement and recovery after a late failure. Installations require closing and restarting Godot; per-file atomic writes do not constitute an all-files transaction.

A matching current Windows build, native Windows geometry parity, package qualification and full CI remain open. The 500 µs mean target, whole-app rendered performance and calibration also remain separate. A per-session script snapshot and native context replace repeated decoding; retained-memory and preparation-latency costs need their own measurements.

## Reproduction and evidence

[summary.json](summary.json) retains source/binary identities, results and target status. Raw local evidence lives in `tmp/rcv-native-geometry-20261211/`; the final target receipt is `target/megatron/attempt-03/RESULTS.md` beneath it. Eight bounded helper assignments requested Terra/max for source analysis, implementation, tests, independent review and target execution; the lead integrated the candidate and checked the evidence.

The seven measured runtime/C++ files still match the target bundle byte-for-byte and were subsequently integrated in `8203dae39`. Installer changes were integrated in shared commit `a47cf4225`, which also contains unrelated ray-tracing work. The bundle manifest and individual file hashes identify this study's inputs, rather than the whole later working tree.

Build through the [native guide](../../../../research/rc-monster-truck/native/README.md), which runs the geometry core on each native platform. On a source copy with the current verified extension installed, run `research/rc-monster-truck/native/geometry_parity.gd` through the [checked runner](../../../tools/shared.md#one-godot-script). The existing `performance-r2/bench_active_session.gd` and `monster-car-2/rcv37/bench_session.gd` require fresh absolute `--output=<file.json>` values. Use exclusive performance admission on enrolled hosts, retain exact source/backend identities, and compare complete trajectories as well as distributions.

## Apple M1 source installations, 12 December 2026

The original God Test reports identified the ground backend as `gdscript_reference` on both Macs. The aircraft extension was already present. The car body and prepared road use a separate extension. Both machines built the same evaluator sources (`0667d0064c98b5a6c768cbb0df169df079da54f06efd3c73e385d84e2dbf58cf`) with their own pinned Apple toolchain and the official beta2 editor. Each passed the load smoke, 16,422 parity checks, 33,570 full-project geometry checks and 62 dynamics checks, including the driven native/reference trajectory. A fresh process on Ángela selected the reference backend when an isolated copy of the receipt identified a different editor. [Build and install](../../../../research/rc-monster-truck/native/README.md#apple-silicon-source-builds)

On Ángela, one headless session per backend ran the same accepted controls for each car. The comparison uses 480 timed ticks for Bisonte and 960 for Nitro. The trajectory hashes matched between backends for both cars. The Nitro benchmark also passed same-build checkpoint restore and replay.

| Ángela, headless | Mean tick, reference → native | p95 tick, reference → native |
| --- | ---: | ---: |
| Bisonte | 3.777 → 1.229 ms | 5.431 → 1.302 ms |
| Nitro | 14.015 → 1.681 ms | 22.190 → 2.072 ms |

The strict six-case session observation test reported a Bisonte checkpoint discrepancy on the rollers on both Macs. On Ángela, reference and native produced identical state, telemetry, damage and event fingerprints across 481 snapshots per case on all six tapes. The mismatch occurs on restore with either backend. In the native diagnostic, JSON serialization changed the braking-distance event by one float64 ULP. State, controls, damage and telemetry restored byte-for-byte. The strict observation check remains open.

Ángel ran the rendered God Test on Mobile/Metal with VSync disabled, a 2880×1800 window and a 1920×1200 viewport at scale 1.0. The table uses the driving phase. Each comparable pair has the same requested manifest and observed window and viewport. The native drawable was unobserved. These are individual runs on a shared laptop.

| Ángel, car and start | Mean FPS, reference → native | 1% low FPS, reference → native | Native travel / speed after braking |
| --- | ---: | ---: | ---: |
| Bisonte, runway | 7.3 → 34.3 | 6.1 → 22.3 | 11.71 m / 0.29 m/s |
| Bisonte, dirt track | 7.7 → 32.9 | 5.4 → 17.2 | 16.42 m / 0.29 m/s |
| Nitro, runway | 6.1 → 23.9 | 5.3 → 15.1 | 9.13 m / 0.29 m/s |
| Nitro, dirt track | Stalled → 40.0 | — → 21.7 | 17.63 m / 0.29 m/s |

All four native driving phases passed and ran within 1% of real time. The older Nitro dirt pilot stalled near 3.93 m. Its replacement uses a 3.3 m/s approach to the tabletop and keeps the same movement and braking checks. Both Macs completed the six-second variant with the car intact. The pilot change makes this row a functional recovery with a new FPS measurement. An initial native Bisonte runway attempt at a smaller actual window and an old-pilot native Nitro dirt attempt interrupted by focus loss are excluded from the comparisons.

The base campaign source was `adf2dbd7e`. Each Mac retains its source installation, build receipts, logs and the combined `resumen.json` under `~/OpenRC-m1-work/rcv-m1-20261212113125/`. The prior campaign and reference manifests are under the sibling `m1-godtest-var-20261212-HpP2Se/`. Reproduce the rendered cases with the [God Test launcher](../../../../tools/godtest/README.md#commands) and manifests 14, 15, 29 and 30 from Ángel's campaign. Subsequent [rendered car measurements on Ángela](angela-car-drive-2026-12-12.md) cover both tracks, the first-second hitch and the normal Home graphics settings. Generic macOS export and sustained thermal qualification remain separate.

### Universal package experiment, 12 December

On Ángel's M1, the ad-hoc signed release executable and its bundled car library passed `codesign --verify --deep --strict`. The hardened executable then rejected the library during an actual car start because the signatures lacked a matching Team ID. Both cars completed 720 ticks through the GDScript reference. The standard export therefore keeps its reference evaluator. A native distribution needs a library and executable signed for the same team and a successful on-device session. The [source-editor results above](#apple-m1-source-installations-12-december-2026) apply only to that installation.

The rejected ZIP had SHA-256 `0d7fdb8573748fd3b3ea66ad2a9da834fab2ebcb992a19be2ef0437591b3b9c7`. Its engine log and both state hashes are in `~/OpenRC-m1-work/mac-parity-1797076086647/package-check/native.log` on Ángel.

The [car rendering follow-up](car-render-2026-12-12.md) measures reuse of the prepared surface by both cars and sharing identical animation tracks on the Nitro.
