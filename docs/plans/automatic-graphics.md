# Automatic graphics configuration (VQ-07h)

Automatic picks the starting renderer and quality settings for the detected GPU. A first eligible flight can then move Automatic Scene detail one step, or reject automatically chosen High. It never changes physics, the scenario or an explicit player choice.

This [advanced graphics](advanced-graphics.md) subplan owns A0–A7. The [roadmap](../../ROADMAP.md) sets priority. F01–F20 refer to the [November source audit](../research/visual-quality-implementation/VQ-07/automatic-graphics-audit-2026-11-21/source-audit.md#4-findings-register); N01 comes from the [November 22 reconciliation](../research/visual-quality-implementation/VQ-07/automatic-graphics-main-review-2026-11-22.md).

<a id="first-launch-policy-on-main"></a>
<a id="a3-data-model-provenance-first-more-fields-only-when-they-predict"></a>
<a id="a4-intelligent-bundle-from-quality-ceiling-to-efficiency-floor"></a>

## First-launch policy

A fresh Home launch has neither player settings file. AppRoot chooses a 1920×1080 window when the usable desktop leaves 32 × 64 pixels of clearance. Smaller desktops and Apple Silicon Retina displays start borderless. Retina targets native panel pixels with MetalFX where available. [Startup](../../app/app_root.gd) · [Display priorities](../../AGENTS.md#display-resolution-priorities)

**Hardware estimates (A3).** The offline [lookup](../../app/render/gpu_capability.gd) reads a [table](../../app/data/gpu/capability.json). Speed `rel` is relative to an RTX 3090 and comes from OpenRC measurements, external benchmarks or extrapolation. `vram_gb` is a model estimate, not observed memory. A specific model wins over a shared chip. Unidentified and family-only rows cannot get High or Extreme.

**Initial settings (A1/A4).** The [policy](../../app/render/auto_graphics_policy.gd) returns renderer, Scene detail, first-run settings and reasons. Constants live there; [boundary tests](../../app/tests/test_gpu_capability.gd) guard them.

| Decision | Current rule |
| --- | --- |
| Automatic High | Windows or Linux x86-64, identified dedicated GPU, estimated ≥4 GB. Linux needs a desktop card; Windows also admits laptops. Choose High if `(1.151 + 0.591 × MP) / rel ≤ 9.6 ms` ([fit and budget](../research/god-test/2026-12-23-graphics-options.md#high-cost-estimate)), with at least 1080p output, unless a startup veto applies. |
| Automatic Scene detail | `rel × min(1, 1080p pixels / render pixels)`: below 0.04 Low, below 0.15 Medium, otherwise High. Software and unidentified models start Low. |
| Extreme and enhanced effects | High recommended and running on Forward+, desktop card with `rel ≥ 0.60`, ≥8 GB, ≥8 CPU threads, and **1.25 × predicted cost ≤9.6 ms**. Every such card starts with High aircraft lighting and Many birds. Below 0.75 it also gets 4× MSAA and High shadows; at ≥1.50, 8× MSAA and Ultra/Far shadows. Provisional margins; see the RTX 3060 Ti data for [Extreme](../research/god-test/2026-12-04-automatic-defaults-uhd630-rtx3060ti.md#rtx-3060-ti) and for [lighting and birds](../research/god-test/2026-12-23-graphics-options.md). |
| Interactive runway grass | The [L11a-R5 desktop GPU list](grass-quality.md#interactive-runway-grass) selects Ultra ground and High 3D runway grass together on first install and Restore. This recommendation is independent of Extreme, output size and the running renderer. The interactive layer requires desktop Forward+ at Club. Same-adapter refresh leaves both preferences alone. |
| Lightweight bundle | Off Retina: software, a row below 0.04, or a non-Apple integrated row below 0.10. Low detail, Simple trees and ground, MSAA off, projected aircraft cue, Few birds, reduced effects ([UHD 630 data](../research/god-test/2026-12-04-automatic-defaults-uhd630-rtx3060ti.md#uhd-630)). Home explains the choice. An unmatched GPU gets basic settings at 100% scale. |
| Apple MSAA | 2× below `rel` 0.06 (base M1, A18 Pro). Faster Apple GPUs keep the product 4×. [M1 data](../research/god-test/2026-12-23-graphics-options.md) |
| Flight scale | Lightweight starts at 75%, with a 30 FPS adaptive target on identified Compatibility hardware. With completed GPU timing, lightweight, integrated and identified rows below 0.15 can get 30 FPS with an 85% ceiling. Software stays fixed, as does Retina with MetalFX Spatial. Any identified hardware GPU can choose a target by hand on Compatibility. [Details](dynamic-resolution.md) |
| Retina above 61 Hz | Starts capped at 60 FPS below `rel` 0.18 |
| Reconstruction | Tries MetalFX Spatial Quality, then 85%, if at least 1,000 input rows remain; otherwise Native. [Source](../../app/render/reconstruction.gd) |

**Known gaps in the source.** A saved oversized window is budgeted before it is fitted to the monitor (N01). The table has only the laptop and base RTX 5090 rows, so a D V2 name still matches the base row (F04).

<a id="a1-consolidate-into-one-policy-output-identical"></a>
<a id="a2-renderer-strategy-efficient--mobile-behind-measurement"></a>

## Startup, saved choices and recovery (A1/A2)

Standard uses the project renderer: Compatibility, or Mobile on arm64. High uses Forward+. Compatibility stays supported for weak hardware, Intel Macs, recovery and captures. [Decision and removal gates](../decisions/graphics-policy.md#compatibility-is-a-frozen-legacy-renderer)

- **Automatic restart.** Exported Windows and Linux x86-64 builds read `user://renderer.cfg` before scripts run. A trial records its target and build before restarting. A failed trial, an unconfirmed High launch or a measured Forward+ miss blocks Automatic High for that build. Launch arguments win. [Preference](../../app/app_state/renderer_preference.gd) · [Tests](../../app/tests/test_renderer_preference.gd)
- **Recovery guard.** A guarded launch confirms after 120 process callbacks **and** three seconds, or on clean quit. Otherwise the next launch falls back to Compatibility. This proves a responsive process, not a visible image. [Guard](../../app/app_state/renderer_guard.gd)
- **Open defects (F02/F14/F15).** A manual High restart bypasses the guard and restarts even when saving fails. The guard also continues after its marker could not be written. Settings offers only Standard and High, so a player cannot return to Automatic.
- **Ownership.** The [display store](../../app/app_state/display_preferences.gd) records which values Automatic wrote, in `GPU_MANAGED_KEYS` and `GPU_REVIEW_ONLY_KEYS`. On another recognized adapter, Home and Settings offer a preview; Keep changes only options that still hold their automatic value, and it can be undone. Keys with unknown ownership need a kept Restore.
- **Restore.** It waits for Keep. Keep writes the display file first, then clears calibration. A failed step can be retried. It excludes the RC circuit and camera choices. [Settings](../../app/ui/settings_screen.gd) · [Repair receipt](../research/visual-quality-implementation/VQ-07/automatic-graphics-audit-2026-11-21/README.md)
- **Physical scenario.** Collision uses the full chosen layout at every tier. Tree detail Off hides trees but keeps their collisions. [Setup](../../app/scenery/collision_setup.gd) · [Test](../../app/tests/test_landscape_collision_setup.gd)

<a id="a5-measurement-loop-and-hardware-lab"></a>

## First-flight calibration (A5)

The [collector](../../app/render/auto_calibration.gd) attaches to a Home airplane or helicopter flight when Scene detail is Automatic, or when Automatic runs High. Cars, FPV quads, the blimp, direct technical flights, headless runs and macOS Compatibility do not calibrate. It suspends flight scaling while measuring.

After 10 s of active flight it samples for 20 s, or up to 40 s to reach **300 GPU readings**. Decision p95 is sorted index `floor(0.95 × N)`, stricter than the HUD figure. Ordinary GPU readings can repeat cached values.

| Evidence at `B = 1000/60 ms` | Verdict |
| --- | --- |
| Forward+ GPU p95 **> B** | Reject Automatic High; keep the detail tier |
| Otherwise GPU p95 **> 0.85 B** | One detail step down |
| GPU p95 **< 0.30 B** | One step up, at most to High. An active SubViewport or CPU pressure blocks it |
| Anything else | Keep the tier. CPU pressure alone never lowers detail or rejects High |

CPU pressure means render CPU p95 **> 0.40 B**, or a missed frame interval (above `max(1.10 × floor, floor + 2 ms)`) while the GPU is not near its budget. With fewer than 300 CPU or interval samples the value is zero, so a promotion can happen without that evidence (F12). [Tests](../../app/tests/test_auto_calibration.gd)

Verdicts are stored per GPU and renderer in `user://graphics_calibration.cfg` (format 4) by a worker. Scene-detail reuse needs output and internal pixels within 1.5×, equal MSAA and matching skin quality; the High rejection checks output size and skin quality only. An incomplete attempt waits for the next launch or a kept Restore. [Reset test](../../app/tests/test_graphics_reset_transaction.gd) · [Consumer](../../app/render/scene_detail.gd)

<a id="a0-decision-report-legacy-snapshot-and-reference-baseline"></a>
<a id="a7-player-transparency-and-documentation"></a>

## Reporting (A0/A7)

A [snapshot test](../../app/tests/test_auto_graphics_snapshot.gd) covers GPU, platform and output combinations; review its differences for every intended policy change. The [report](../../app/render/auto_graphics_report.gd) prints one line at startup, and the `graphics_auto` [debug request](../../app/debug/debug_bridge.gd) adds driver data. The summary can still show High after a veto, or a p95 from an old workload (F17/F18).

## Open work

| Step and findings | Change and acceptance |
| --- | --- |
| **A1-R4** · N01 | Share one achievable-output calculation between startup and window fitting. Test a saved 4K window on a smaller desktop, borderless, Retina, a reserved dock, unknown bounds and live resize. Independent of the rest. |
| **A1-R1 → A1-R3** · F02/F14/F15 | The working parent saves and verifies the pending target and last good renderer, with bounded retries. Then add Standard/High → Automatic with saved, session-only, unsupported and failed outcomes. Test technical overrides, inherited environment, alternating adapter names, failed markers and new-build retry in an export. [Guard](../../app/tests/test_renderer_guard.gd) · [Restart](../../app/tests/test_high_graphics_restart.gd) |
| **A3-R1/R2** · F03/F04/F06 | Add an RTX 5090 base case and a D V2 negative case. Separate estimated, dedicated and shared memory, with units and source, while keeping the 4/8 GB gates. Changing the gates needs its own reviewed diff. A native probe needs device correlation, bounded cost and safe teardown. Check the [generator](../../tools/graphics/build_gpu_capability.py) with `--check` and its [tests](../../tools/graphics/test_build_gpu_capability.py). |
| **A5-R2 → A5-R3** · F03/F08/F10/F12 → F09/F11 | First block promotion when CPU or interval evidence is missing; over-budget GPU evidence may still lower detail. Then tie evidence to device, driver, renderer, size, provider, AA, effects, activity and target, captured before warmup. Apply the tier at a safe boundary, remeasure and bound rollback. Test Medium → High → miss → rollback, Extreme → High still slow, and manual overrides. An outdated High veto must not itself promote; retrying is an A1-R1 transition. [Scene-detail tests](../../app/tests/test_scene_detail.gd) · [Settings tests](../../app/tests/test_advanced_graphics_settings.gd) |
| **A5-R4 / A7-R1** · F12/F17/F18 | Show which routes can calibrate, and reconcile request, running renderer, provider, measurement age and fallback in Settings and diagnostics. Extend to other activities only with comparable workloads. |
| **A2-R1 / A4-R1** · F09/F12/F20 | One candidate at a time on a demonstrated bottleneck. A Mobile default needs matched scenes, Intel and AMD integrated evidence and Windows look acceptance. Before widening Extreme, test the cost model on held-out workloads. Keep current choices when results are inconclusive. [Intel work](low-end-gpu-performance.md) · [Benchmark proposal](in-game-graphics-benchmark.md) |

| Finished | Outcome |
| --- | --- |
| A0 | Report and snapshot |
| A1-R2 (F13/F16) | Transactional Restore |
| A5-R1 (F07) | Persistent verdicts and process-local retry delay |
| F01, F05, F19 | Verified automatic restart, no High for family-only rows, no driver lookup on interactive paths |

Home energy control, native probes, new forks and more adaptive activities each need a demonstrated problem first. [20 investigations](../research/visual-quality-implementation/VQ-07/automatic-graphics-audit-2026-11-21/research.md#investigation-index)

<a id="2-evidence-and-extrapolation"></a>

## Evidence and extrapolation

| Observation | Consequence |
| --- | --- |
| The High cost fit comes from ground views on one RTX 3060 Ti at three output sizes. It replaced a scripted RTX 3090 circle that predicted about half the cost. On an RTX 3090 in the same views it predicts 21–27% too much, which changes no decision for that card. The M1 correction still comes from its own data. The 1.25 factor came from one 3090 scene; 3060 Ti ground views gave 1.20–1.26 at 1080p. [Fit](../research/god-test/2026-12-23-graphics-options.md#high-cost-estimate) · [Matrix](../research/visual-quality-implementation/VQ-07/rtx3090-matrix-2026-11-17/README.md) · [Worst case](../research/visual-quality-implementation/VQ-07/worst-case-2026-11-18/README.md) · [Old fits](https://github.com/bultodepapas/OpenRCsimulator/blob/a663500e7f961c4007dbb267c35c5326174aefa8/docs/plans/automatic-graphics.md#2-evidence-and-extrapolation) | Dividing all cost by one `rel` may overstate weak-GPU cost. A new fit needs held-out errors near the thresholds. |
| RTX 3090 flight was mostly main-thread limited, while Home and ground views were pixel limited. A separate render thread did not improve capped pacing. [Ladder](../research/visual-quality-implementation/VQ-07/graphics-ladder-2026-11-19/README.md) · [Follow-ups](../research/visual-quality-implementation/VQ-07/ladder-analysis-2026-11-19/README.md#8-implementation-results) | Test the affected view. Fewer pixels in CPU-bound flight cannot justify a promotion. |
| The M1 ladder used reference physics and an external display, without proof that the scaler ran. A later native tour was GPU bound at 2880×1800. [Ladder](../research/desktop-delivery-investigations/DT-MAC-03b/README.md) · [Panel pairs](../research/desktop-delivery-investigations/DT-MAC-00-R4/README.md#dt-mac-05c-five-pair-compatibility-versus-metal-campaign-2026-11-05) · [Tour](../research/god-test/2026-11-28-m1-native-tour.md) | Compare one setting on the intended drawable and verify scaler execution, readability and heat. |
| On UHD 630 a scripted run favoured Compatibility over Mobile and Forward+. [Comparison](../research/visual-quality-implementation/VQ-07/igpu-uhd630-2026-11-20/README.md) · [Options receipt](../research/god-test/2026-11-22-intel-green-club-screen.md#23-november--player-graphics-options-on-primis) | Physical-display pacing, readability and other GPU classes stay open. |

<a id="a6-platform-completion"></a>

## Platform and package acceptance (A6-R1/R2)

The reset test uses a fixed 1080p view and synthetic RTX 3090 data. It proves the transaction only, not a scaler or an Intel selection. The [November receipt](../research/visual-quality-implementation/VQ-07/automatic-graphics-audit-2026-11-21/README.md#verification-performed) ran headless with reference physics.

| Target | Smallest extra evidence |
| --- | --- |
| Windows RTX 3090 | Keep, Revert, Close, kept display and paused state at 1080p; 4K/120 Hz when pixels or refresh change; native backend during comparisons; recovery in the export. |
| Apple Silicon Retina | The same on the actual panel, with panel mode, drawable, internal size, scaler execution, power and moving readability. Follow the [Apple protocol](apple-silicon-performance.md#campaign-protocol-and-acceptance-budgets). |
| Primis UHD 630 | One admitted light reset job with an Intel device receipt. The display is virtual. [Host guide](../tools/primis-testlab.md) |

Freeze source, engine, display, driver, workload, settings and rollback trigger for each claim. Use the [paired-run gates](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c), the [graphics ladder](../../research/performance/graphics_ladder/README.md) and the [managed tour](../../tools/godtest/PERFORMANCE_TOUR.md#managed-host-admission). CI, exports, hardware pacing and pilot acceptance are separate gates.
