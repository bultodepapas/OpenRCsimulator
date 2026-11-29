# RTX 3090, M1 and lower-tier aircraft-detail campaign

`AS-VF-01/02/08`, proposed on 2026-11-29. **New target-device runs: not performed.** This session has a Linux CPU environment, no GPU device exposed, no configured OpenRC test fleet and no retained SSH configuration for the owner's hosts. The [research record](README.md) separates fresh asset/import observations from historical device measurements. The [plan](../../plans/aircraft-visual-fidelity.md) owns production work.

## 1. Questions and minimum useful experiment

1. At a fixed camera and output, how much does the same Corsair cost with different geometry density, keeping parts/materials/textures constant?
2. How much of that cost follows surfaces, passes and animated parts instead of triangles?
3. Which improvements can a pilot actually see at close inspection, chase and normal flying distance?
4. What are the memory, loading, paint-switching and sustained thermal costs?
5. Does a native batch improve the complete scene after simpler caching/LOD/resource changes?

Begin with the current g2.2 baseline and one real author-produced richer candidate. Use the same physical configuration, rig, livery, normal maps, lighting, camera, field, weather, command tape and actual native physics backend. A trainer-versus-Corsair comparison cannot answer question 1. Subdividing the existing reduced mesh creates a throughput stress case, not restored art detail; label it accordingly if used.

## 2. Host and display matrix

| Lane | First display/renderer case | Additional qualification |
| --- | --- | --- |
| RTX 3090 Windows | Actual 1920×1080 output, production Forward+/Vulkan unless an explicitly identified native graphics package selects another path | Actual 2560×1440/3840×2160; same AA, reconstruction and scene for A/B; test renderer variants separately |
| M1 MacBook Air | Built-in panel, mirror off, native arm64 Mobile/Metal; AC power, normal fanless configuration | Verify physical panel, OS logical size, backing drawable, viewport and internal 3D pixels independently; compare supported reconstruction; external 1080p is a separate result |
| Low tier | Available real integrated-GPU Windows/Linux machine at actual 1080p with supported renderer | Use an enrolled host such as PRIMIS only through its owner workflow and only for claims the lane can establish; a functional GPU lane is not automatically a performance lane |
| Middle tier | One identified representative desktop/laptop GPU and CPU, actual 1080p | Qualify its own memory, driver, thermal and battery/AC behavior; do not infer from the RTX 3090 or M1 |

The 28 November M1 record reports a 2560×1600 physical panel but a 2880×1800 full-screen window/render size under the selected macOS scaling mode. That is 26.56% more pixels. It does not independently establish the compositor drawable and every intermediate buffer. A command-line resolution request is insufficient: stop the comparison if applied dimensions are unknown or mismatched. Log reconstruction input/output and UI output separately. A reduced internal 3D scale must not blur the interface by silently reducing its output resolution.

Use the [M1 operating guide](../../tools/macos-m1.md), [test admission](../../../tools/testqueue/README.md), [GOD TEST managed-host route](../../../tools/godtest/PERFORMANCE_TOUR.md#managed-host-admission) and [scratch policy](../../TOOLS.md#scratch-and-caches). Recheck occupancy and available storage. Keep the owning session through teardown. On the owner's Windows machine, bulk work belongs on F: (U: if mounted, D: fallback), not C:. No configuration, key or access-policy changes are part of this campaign.

## 3. Freeze an identity receipt before measuring

Retain the full source commit and relevant dirty-file hashes, engine executable/version/hash, imported artifact hashes, export/debug/release identity, compiler/native binary hash and **actual selected** physics backend. Record aircraft/representation/livery/skin IDs, physical source hash, cameras, field/weather/seed, command tape or scene-state hash, run order, warmup and measured duration.

Host fields include OS, CPU, GPU variant/driver, RAM/VRAM, display refresh/cap/VSync/VRR, power mode, power source, thermal state and competing processes. Settings include renderer and driver, output/drawable/viewport/internal pixels, reconstruction, MSAA, LOD threshold/bias, shadows/cascades, reflections, lighting and post effects. Preserve exact AA enum and human-readable value; the old isolated Corsair study has a 2× prose versus 4× fixture conflict.

A native request that selected a reference fallback is not native coverage. A retired imported cache, changed source, window size failure or unknown effective setting invalidates a matched A/B claim. Preserve failed receipts rather than averaging them into the passing set.

## 4. Controlled sweep

Use a short screen first; carry only useful candidates into the full matrix. Exact counts below are exploratory Corsair targets, not fixed platform ceilings. Record actual exported and drawn counts.

| Axis | Candidate sweep | Hold fixed / required observation |
| --- | --- | --- |
| Geometry | Current 337,664; author tiers around 100k, 200k, 450k, 750k, 1.0M and 1.5M; larger only after evidence | Same rig, surface/material partition, texture set, pose and pixels where feasible. If authoring changes other axes, classify as a composite quality comparison. |
| Surface organization | Current partition; compatible static consolidation; deliberately split diagnostic copy | Same geometry/attributes/materials and transforms. Preserve control, damage and paint boundaries. Distinguish surface count from measured depth/shadow/color passes. |
| Moving parts | Current rig; richer supported mechanisms; cosmetic groups enabled/disabled | Same accepted state and motion. Preserve the Corsair fold/throttle interlock at every quality. Measure CPU update/allocation cost and startup as well as GPU. |
| Automatic LOD | Enabled/disabled negative control; effective threshold/bias sweep | Same asset. Capture actual camera-selected and shadow geometry. Stored minimum index counts are not drawn counts. Compose with paint's existing bias. |
| Texture set | Same imagery capped at 1k/2k/4k; selected 8k only for a justified close view | Same geometry/shader/AA. Record actual compression formats, mipmaps, residency and aliasing; file size is separate. |
| Material and transparency | Opaque/simple diagnostic; accepted PBR; richer qualified finish; glass/extra-pass ablation | Same geometry/textures/pixels. Diagnostic flat materials are not shipping appearance. Measure overdraw and separate glass, lighting-film and blur passes. |
| Resolution | Actual native output, internal scales 1.0/0.75/0.667/0.5 where supported | Hold all other settings; record applied scale and reconstruction. Inspect aircraft orientation and markings in motion. |
| Shadows | Baseline; aircraft shadow ablation; supported proxy; cascade/quality variants | Same camera/pose/scene. Distinguish renderer-generated shadow mesh from OpenRC's projected mask and its narrow source/renderer qualification. |
| Residency/load | Fresh process/cold asset preparation; repeated selection; 10 livery/quality switches; Home → flight → Workshop → Home | Identify OS disk-cache state instead of calling every fresh process cold. Track plateau/peak and cleanup, imported/package size and input responsiveness. |

Then test interactions that can change the winner: high geometry + high shadow quality; high textures + Home/Workshop caches; many parts + propeller blur/scuffs/wreck; rich glass + night lighting; high detail + low internal scale. Include gear up/down, flap travel, wings folded/spread, canopy and tailhook, rapid attitude changes, grazing light and a crash/reset. Test companions/parked models separately when their count is part of the product workload.

The 10-transition case is an initial screen. The [owning campaign protocol](../../plans/apple-silicon-performance.md#campaign-protocol-and-acceptance-budgets) also requires at least five fresh-process and five warm in-process load trials, 20 transitions for changes affecting resource ownership, and 50 Home/flight cycles for final DT qualification. Retain these later gates when selecting finalists; a short successful screen does not replace them.

## 5. Reuse the existing execution routes

The existing [F4U-18 isolated benchmark](../../../research/f4u-corsair/F4U-18/run_bench.py) and [cameras](../../../research/f4u-corsair/F4U-18/bench/cameras.json) provide a repeatable static aircraft screen. They hard-code OpenGL in the Python launcher and use a Compatibility fixture. They are suitable for a separately labelled legacy comparison, not automatic evidence for current Forward+/Metal production. Before a production-renderer screen, extend that fixture under its owner to accept/record the real method, driver, AA, LOD, texture variant, camera and output settings, and verify its effective configuration. Do not merely relabel the output JSON.

The complete-session command and its current options live in [PERFORMANCE_TOUR](../../../tools/godtest/PERFORMANCE_TOUR.md#run-the-complete-workload). Use its dry-run first, then one functional repeat, then its standard repetitions for baseline/finalists. The nine-launch tour includes three aircraft and lifecycle phases; it supplements the controlled Corsair comparison and does not isolate its triangle cost. `--graphics fixed` and `--graphics automatic` are different workloads and must not be pooled.

Use the [debug frame-capture workflow](../../../tools/debug/README.md#frame-pacing-and-stutter-captures-pt1h-r15) for long captures and the retained `tools/godtest/frame_phases.py` reducer for new tour phase streams. The reducer's render callback phase is not GPU execution time. Link every derived table to its raw stream and command. Native graphics profiling tools can provide complementary GPU/presentation evidence; do not sum overlapping per-viewport timers, particularly on the tile-based M1.

The new [headless import probe](../../../research/aircraft-fidelity-2026-11-29/run_import_probe.py) establishes resource structure only. It cannot substitute for any lane above. There is intentionally no new hardware benchmark result in this branch.

## 6. Sampling, metrics and decision rules

For an inexpensive screen, use identical fixed views with enough warmup to settle shader/asset preparation, followed by measured intervals. For finalists, follow the [Apple campaign protocol](../../plans/apple-silicon-performance.md#campaign-protocol-and-acceptance-budgets): at least 30 seconds warmup plus 120 seconds measurement, five matched baseline/candidate pairs with interleaved/counterbalanced order. Measure uncapped throughput separately from the 60 Hz pacing workload. Apply the same discipline on Windows. Store per-run results and spread; aggregate frame samples alone must not hide run-to-run variance or thermals.

Report mean/median/p95/p99 callback frame intervals, worst intervals, the precise 1% low definition, events over 33.3/50 ms and bursts, process CPU, main/render-thread work, qualified GPU duration, visible/shadow primitives and draw passes, texture/buffer estimates, process/RSS/commit, GPU memory, OS memory pressure/swap, load/selection time and simulation/wall pace. A reciprocal of a median frame time is not measured mean FPS. Do not add unified-memory counters that overlap. Assess observer overhead with a control run; keep diagnostic sampling and remote-viewer state matched.

For an initial 60 Hz product screen, retain the owning proposal of p95 ≤18 ms and p99 ≤25 ms at the declared dimensions, with complete simulation/wall pace and reported >33.3/50 ms events. These are process-loop acceptance proposals, not achieved measurements or proof of display presentation. A proposed additional research guard is no repeatable >5% regression in a required case unless its quality gain and revised budget are explicitly accepted. Assess changes against run variation and independent visual review. Set a separate 120 Hz budget if that is the target; do not reuse 60 Hz gates.

Preserve the owning physical clock Gate P ≤500 µs/tick and its regime/statistic definition, and require unpaused simulation/wall ratio 0.99–1.01 as applicable to the qualified workload. Report complete-session per-tick tails as well as any batch statistic. Rendering detail must not change the 240 Hz simulation contract to obtain a frame-rate pass.

Predeclare a host-specific process/asset memory ceiling from the baseline, OS headroom and allocation telemetry. An 8 GB M1 has shared system memory, not an 8 GB dedicated texture budget; an RTX 3090's capacity does not eliminate load and cache costs. Stop escalating on unresolved settings, missed pacing, recurring hitches, swap/memory pressure, thermal collapse, broken binding/interlock, visible LOD damage or unreadable attitude. Preserve the lower candidate. No universal triangle ceiling is inferred.

For a sustained claim, perform three independent 30-minute active-flight runs per baseline and per finalist in normal device operation, excluding the required warmup. On the fanless Air, log thermal evolution and cooldown; do not cool only the candidate or use an external fan to qualify normal fanless behavior. Keep audio and background workload controlled for attribution, then include ordinary audio and product lifecycle for final acceptance.

Require separate owner/pilot moving-readability and control-response acceptance, including aircraft orientation, landing cues, markings, silhouette, effects and UI. Screenshots and scripted motion support this review but do not qualify pilot acceptance. Final release remains subject to the [DT-MAC-08 gates](../../plans/apple-silicon-performance.md#dt-mac-08--m1-finalist) and corresponding Windows/package owners.

## 7. Report template

Each conclusion must contain: exact case identity → raw artifacts → reducer version/command → observed distribution and variation → visual evidence → acceptance/remaining gap. Label evidence as **source audit**, **fresh headless resource observation**, **historical device measurement**, **new device measurement**, or **proposal**. Only the fourth category can qualify a new renderer/hardware/preset result. Preserve input hashes and failures; do not convert an unexecuted row to a zero-cost result.
