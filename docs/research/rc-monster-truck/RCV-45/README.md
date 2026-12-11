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

## Local paired control

The development VM is `vscode-megatron`, i5-10500. Three alternating native/native controls use the same frozen project, current car integration and either the previous verified library or the prepared-context library. They isolate the optional capability; the previous-library control includes the new script fallback. Median per-run means are descriptive shared-VM measurements:

| Vehicle / tape | Previous native library | Prepared geometry | CPU time reduction |
| --- | --- | --- | --- |
| Bisonte, straight drive | 3.783 ms | 2.847 ms | 24.7% |
| Monster, mixed controls | 4.668 ms | 3.635 ms | 22.1% |

All twelve trajectories match their corresponding previous hashes: Bisonte `5fca0b17386ab69953b47cbfc58928b682c225b877497bf986a56f3638c5722e`, Monster `7da6584b0478e423010776859b39252036c7c8cc2af8e9c267679980a59ea1c6`. The Monster controls also retain complete replay, checkpoint restoration, official replay and trace replay. These controls predate the final malformed-input guard; target controls use the final guarded files and a source-before/source-after comparison. Monster p95 remains above 4.167 ms in every local round; one Bisonte round also exceeds it. No VM FPS or general 240 Hz acceptance is claimed.

## Target control and remaining gates

Target measurements are collected under the owning physical-host guard and exclusive benchmark admission. The bundle contains the committed pre-change car sources and previous verified native library, plus the final candidate sources/library, exact probe files and external SHA-256 manifests. Old God Test snapshots are preserved.

The candidate libraries are staged in isolated Linux verification/measurement projects. The normal two-platform installation/export gate is unchanged; a matching current Windows build, native Windows geometry parity and package qualification remain open. The 500 µs mean target, whole-app rendered performance and calibration also remain separate. A per-session script snapshot and native context replace repeated decoding; retained-memory and preparation-latency costs need their own measurements.

## Reproduction and evidence

[summary.json](summary.json) retains source/binary identities, results and target status. Raw local evidence lives in `tmp/rcv-native-geometry-20261211/`. Source discovery, native migration analysis, terrain analysis, implementation, test drafting and independent challenge used bounded Terra/max helper assignments; the lead integrated the candidate and ran its checks.

Build through the [native guide](../../../../research/rc-monster-truck/native/README.md), which runs the geometry core on each native platform. On a source copy with the current verified extension installed, run `research/rc-monster-truck/native/geometry_parity.gd` through the [checked runner](../../../tools/shared.md#one-godot-script). The existing `performance-r2/bench_active_session.gd` and `monster-car-2/rcv37/bench_session.gd` require fresh absolute `--output=<file.json>` values. Use exclusive performance admission on enrolled hosts, retain exact source/backend identities, and compare complete trajectories as well as distributions.
