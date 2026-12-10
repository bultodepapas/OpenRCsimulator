# External review of the menu performance branch

10 December 2026 · UI-34c / DT-11a · UI-FS · VQ-07h I2

**Decision. Keep the diagnostic work. Hold the runtime changes.** The old probe certifies a controller that stops adapting. Home can lose a player scale change even when it remains visible. The existing launch test can miss an unusable Fly button. Reproduce those paths before optimizing idle work or bundling native calls.

Reviewed [all 11 changed files at 05ca6ce](https://github.com/bultodepapas/OpenRCsimulator/commit/05ca6ce7a1bd1006155a9d9fafcd154033e479a0) against [main at 330d3a6](https://github.com/bultodepapas/OpenRCsimulator/commit/330d3a6816db0d54f6eb77fe35c2cac57c2be7ed). That includes three entry points, the [21 findings](2026-12-10-menu-performance.md), [20 studies](2026-12-10-menu-source-studies.md), three plans and three diagnostic scripts. Cross-checked the plans against the relevant engine, shell, simulation, C++ and test paths. The studies are hypotheses and historical evidence. This review checks their application here. The [revised implementation order](../../plans/menu-performance.md) supersedes the earlier rankings.

## Start here

P1 blocks the affected implementation or claim. P2 must be resolved before promoting the relevant experiment. **Reproduced** means an executable check exposed the problem. **Source** means the ordering or omission is visible in code and its effect in a real session still needs verification. **Design** means the proposed change could introduce the failure.

| Priority and evidence | Finding and consequence | Action and owner |
| --- | --- | --- |
| P1 · Reproduced | 01. The player can set 0.9, yet Home restores 1.0 on exit. A replacement policy can inherit a slow window measured under the previous policy. | Rendering · [rebase and restart](../../plans/menu-performance.md#1a-finish-interrupted-resolution-decisions). Qualify resize and flight exit on hardware. |
| P1 · Reproduced | 02. The old interruption test accepted a controller that stopped sampling forever on return. All four variants passed the stock suite. | QA · Use [strict mode](../../plans/menu-performance-tests.md#scale-regression). Require immediate rollback and a subsequent beneficial step. |
| P1 · Reproduced | 03. Invalid reports could reduce the apparent worst gap to zero or count a process twice. | Performance · [Hardened reader and tests](#evidence-failures) are on this branch. Recompute prior comparisons from originals. |
| P1 · Source | 04. Home latches Fly before AppRoot rejects a competing launch. A pending Workshop or Natural Random drain can leave the same Home disabled after Back. | UI · [R1](../../plans/menu-route-regressions.md#r1--fly-during-a-pending-route). Prove the control can be pressed during the wait, then verify a real retry. |
| P1 · Source | 05. Drive reads selection after yielding. A pending vehicle launch can outlive the choice that authorized it. | AppRoot · [R2](../../plans/menu-route-regressions.md#r2--selection-changes-during-drive-or-fpv-launch). Block edits or invalidate obsolete UI launches, including FPV. |
| P1 · Source | 06. The helicopter path checks cancellation before a shared scene wait. A late cancel can still reach candidate construction. Later rollback may conceal the work. | Loading · [R3](../../plans/menu-route-regressions.md#r3--cancel-after-helicopter-detachment). Require zero creations on this interleaving. No cancelled flight publication was observed or inferred. |
| P1 · Source | 07. The native fixture combines several installs and reset. Replacement coverage cannot establish first-install equivalence. | Simulation · [Snapshot a fresh session](../../plans/menu-native-loading.md#4e-native-merge-conditions) immediately around the first field install. Include failure after an earlier success. |
| P1 · Source | 08. Three requests see different hull or registry states. Automatic macOS admission may refuse all before C++. | Native · [Trace each attempt](../../plans/menu-native-loading.md#4b-count-calls-at-the-boundary), including refusal time, callback ownership and guarded roots. Exclude this macOS route from batching. |
| P1 · Design | 09. Suppressing polling while completed trim is still owned can strand shutdown. Busy reservations can also leave the same intent suppressed. | UI and simulation · [R4–R6](../../plans/menu-route-regressions.md). Keep a poll until release can wake both owners. Count worker starts separately from adoption intent. |
| P2 · Source | 10. Private profiles bypass production defaults, persistence and calibration. The probe observes a later post-draw. | QA · [Keep clocks separate](../../plans/menu-performance-tests.md#rendered-home-and-fly). Record physical response on a normal launch. |
| P2 · Reproduced | 11. GOD TEST phase analysis exits successfully even with no usable phase samples. | Performance · Require complete case coverage and valid intervals before attributing a hitch. Retain excluded stalls. |
| P2 · Design | 12. A page-only history can lose expanded rows or index outside the page. A write can complete without advancing the revision. | Statistics · [S1–S2](../../plans/menu-route-regressions.md). Keep global counts and stable IDs. Refresh writer status on every change. |
| P2 · Design | 13. A retained viewport risks losing local sound, dimming night colors or freezing late scenery changes. | Rendering · [Check the real target](#retained-view-and-pause). Require visual and audio equivalence or leave Home live. |
| P2 · Source | 14. A single Pause override can be overwritten by the next magnifier update. | Rendering · [Phase 5B](../../plans/menu-performance.md#phase-5--reduce-covered-pause-work). Count inset submissions over repeated updates and resume. |

## Resolution experiment

Linux x86-64, headless Godot `4.7.2.stable.official.ed1daf0bf`, Dummy audio. Used the [checked runner](../../../tools/godot/run_checked.py) with isolated copies of the production [budget](../../../app/render/home_render_budget.gd) and [stock fixture](../../../app/tests/test_home_render_budget.gd). The fixture drives deterministic intervals. It does not measure GPU time. The project [pins 4.8-beta2](../../../app/get-godot.sh#L4-L12).

| Controller under test | Stock checks | Deviating cases in expanded probe | Strict exit |
| --- | ---: | ---: | ---: |
| Unchanged source | 36/36 | 37 | 1 |
| Previous two-line rollback only | 36/36 | 5 | 1 |
| Rollback and setting rebase | 36/36 | 0 | 0 |
| Negative control that stops after rollback | 36/36 | 32 | 1 |

A second execution of strict mode reproduced all four results with zero fixture errors. The combined budget script had SHA-256 `0c7c304c6296e635b5749e52a324e3b421271b8fb1889b0b3e7312a3315a9163` in the disposable project. Each run covers 32 interrupted trials, four controls and six writer cases. Several scenarios expose the same underlying bug. The [earlier probe at 05ca6ce](https://github.com/bultodepapas/OpenRCsimulator/blob/05ca6ce7a1bd1006155a9d9fafcd154033e479a0/research/performance/menu_resolution_probe.gd) returned success on the negative control. To recreate that control, take the combined experiment and set `_done = true` and `_judging = false` immediately after decrementing the interrupted step. The new probe requires a later trial and a published reason.

For the writer failure, let a 1.0 viewport finish one slow window. While Home stays active, set 0.9 before any Home override. The [original check](../../../app/render/home_render_budget.gd#L79-L97) runs only after the budget has written a scale. The next window uses the old baseline and applies 0.85 too early. Exit restores 1.0. With [the proposed edits](../../plans/menu-performance.md#1a-finish-interrupted-resolution-decisions) it stays at 0.9 for the first fresh window, tries 0.765 after the second and restores 0.9. A writer was simulated directly. A real display resize still needs validation.

## Evidence failures

Tested independent copies of [hold-r1](../visual-quality-implementation/VQ-01c/loading/world-resource-hold-2026-11-18/reports/hold-r1.json). The old reader accepted **14 of 14** deliberately invalid or duplicated inputs. The revised reader rejected all 14. The [three untouched reports](../../plans/menu-performance-tests.md#offline-check-in-a-checkout) still produce the same summary for all nine cycles, including first and repeat worst gaps of 608.084 and 284.471 ms. This is historical replay, with no new speed claim.

| Alteration to the archived report | Cases |
| --- | ---: |
| Replace intervals with 9,000 zeros, inflate stage work beyond launch, or invent a 5 s dwell | 3 |
| Set return draw before return dispatch, zero the acceptance clock, claim 1 µs feedback, or exceed readiness with loading time | 4 |
| Add a second conflicting JSON key, pad the headless name, or invent a prefetch mode | 3 |
| Replay a file with extra metadata, relabel the first cycle as the second, or change a tick while reusing the run | 3 |
| Supply checkpoint fields with all starts outside the measured interval | 1 |

[The reader](../../../research/performance/menu_loading_summary.py) follows [the producer](../../../research/performance/loading_probe.gd#L123-L210) and [current checkpoint boundaries](../../../app/app_root.gd#L2029-L2052). Older stages lack wait fields. Only their elapsed-work bound can be checked. All 14 tests in the [synthetic suite](../../../research/performance/test_menu_loading_summary.py) passed. They cover mixed cohorts, sound tracing, missing fields and valid split clocks. Two further synthetic failures found on re-review were a synchronous dispatch finishing after feedback and two cycles sharing the same launch instant with different gaps. The revised checks enforce the first-checkpoint dispatch order on split clocks and a lower bound on the next Home timestamp within each process. Keep raw reports and run manifests. Passing consistency checks cannot prove provenance or recover omitted events.

For finding 11, one synthetic `frametimes.json.frames.jsonl` chunk had a 220,000 µs frame at phase index 2. With `--phase loading --json`, missing phase names returned `[]`. With index 2 named loading, missing fields returned `phase_metrics: absent` and `phase_valid = 0` returned `valid: 0`. All exited 0. [The tool](../../../tools/godtest/frame_phases.py#L113-L172) is exploratory. The [revised recipe](../../plans/menu-performance-tests.md#rendered-home-and-fly) checks the contents before attribution.

## Retained view and Pause

- A [new viewport defaults to a disabled 3D listener](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/main/viewport.h#L836-L840). [SceneTree enables the root](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/main/scene_tree.cpp#L2115) and [3D playback skips disabled listeners](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/3d/audio_stream_player_3d.cpp#L430-L440). Compare the enabled [lake path](../../../app/render/field.gd#L317-L320) within the [source radius](../../../app/render/lake/water_effects.gd#L316-L332). An already silent comparison proves nothing.
- [World construction](../../../app/render/world/world.gd#L381-L384) can skip detached color setup. [Bird updates](../../../app/scenery/birds/birds_runtime.gd#L34-L70) can still change a scene at a fixed shader time. Qualify the final composite after late updates and the first frame after wake.
- [Magnifier updates](../../../app/render/camera/magnifier.gd#L126-L167) can reassert [continuous rendering](../../../app/render/camera/magnifier.gd#L212-L216). Preserve actor links and effects even when suppressing a pass.

## What can move forward

1. Port both the interruption and external-writer test matrices into the production suite, then test the combined candidate on the pinned engine and on a real resize. Compare aircraft detail before and after Help and Alt-Tab. Keep flight free of the Home override.
2. Run [the eight shell and history regressions](../../plans/menu-route-regressions.md) before moving ownership or suppressing polling. Start with the competing Fly test. The original fixture calls AppRoot directly and closes without a retry.
3. Measure the full visible workload. Small UI reductions can proceed independently with the [phase 2 checks](../../plans/menu-performance.md#phase-2--remove-hidden-and-repeated-work). Defer graphics retention and native batching until their separate entry conditions hold.

This revision updates research scripts, findings and implementation instructions. It leaves the game, preset defaults, aircraft, physics and native binary unchanged. Full application, physical input, audio, hardware GPU, native execution and package checks remain open.
