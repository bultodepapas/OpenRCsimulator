# Dynamic resolution in flight

**VQ-07d / PT / UI.** Two controllers can adjust the internal 3D resolution during Home-started flights. The HUD stays at output resolution and the simulation stays at 240 Hz. Both need **Native bilinear reconstruction**. They are implemented; no device, readability or package row is qualified yet.

The [roadmap](../../ROADMAP.md#graphics-landscape-and-readability) owns priority, [automatic graphics](automatic-graphics.md#first-launch-policy-on-main) owns first-launch recommendations, and the [proposed guided benchmark](in-game-graphics-benchmark.md) owns user-directed tuning. Measured results live in the [16 December audit](../research/visual-quality-implementation/VQ-07/dynamic-resolution-audit-2026-12-16.md), with its [32 research questions](../research/visual-quality-implementation/VQ-07/dynamic-resolution-audit-2026-12-16.md#external-engineering-review).

## Current controllers and player controls

<a id="phase-3--implement-the-controller-and-player-controls-m2"></a>

| Route | Needs | Steps per axis |
| --- | --- | --- |
| [Compatibility cadence](../../app/render/flight_compatibility_resolution.gd) (stock engine) | A rendered Compatibility viewport on an identified hardware GPU: integrated, laptop or desktop. Unknown, family-only and software renderers are excluded. | 67%, 75%, 85% and the saved ceiling; a 100% ceiling can add 92% |
| [Completed GPU frames](../../app/render/flight_dynamic_resolution.gd) (experimental) | An engine with the [completed-frame patch](../../tools/graphics/dynamic_resolution/README.md). An ordinary GPU poll cannot replace it. Takes precedence when both routes are available. | 75%, 85% and the saved ceiling |

Both need at least two usable sizes, a target within the frame cap and, with VSync on, within the refresh rate.

- **Player control.** Settings → Display → Dynamic resolution offers Off, 30, 60, 90 and 120 FPS. The default is Off unless policy recommends 30 FPS. The menu marks a recommended target and explains the blocking setting. Keep saves the choice and the fixed ceiling; the live scale is temporary. A saved target can always be turned Off.
- **First launch or kept Restore.** Policy can select 30 FPS with a 75% ceiling on lightweight Compatibility devices, or 85% on eligible completed-GPU devices. A refresh below 30 Hz with VSync blocks it. Retina configurations with MetalFX Spatial keep their fixed provider.
- **Scope.** [AppRoot](../../app/app_root.gd) handles fixed-wing, helicopter, car, airship and drone [sessions started from Home](../../app/tests/test_activity_dynamic_resolution.gd). A direct technical flight does not get a controller. Adaptation pauses during loading, passive calibration, pause, Settings, and unfocused or minimized windows.
- **Ownership.** One scale writer per viewport, alongside [Home's budget](../../app/render/home_render_budget.gd) and [reconstruction](../../app/render/reconstruction.gd). Suspension restores a scale only while the controller still owns it. Cap, VSync, display and refresh changes start a new observation.

### Feedback and transition contracts

The exact constants live in [flight_resolution_policy.gd](../../app/render/flight_resolution_policy.gd) and [flight_compatibility_resolution.gd](../../app/render/flight_compatibility_resolution.gd). These rules must hold when they change.

**Completed-GPU route**

- Accept only unique, increasing completions tied to configuration, actual input size and time. Reject feedback older than 100 ms.
- Each request must appear in a newer generation within 1 s. Otherwise retire, try to restore, and report `fixed_unverified` if there is no proof.
- A window holds at least 120 samples over 2 s. A reduction needs two high windows and 5 s dwell; recovery needs 10 s of low pressure and 10 s dwell.
- At the ceiling, a sample is high when GPU time exceeds 90% of budget and covers at least 75% of its submission interval. Below the ceiling, only a missed budget counts, so a small reserve cannot cost more detail.
- Recovery counts GPU time below 75% of budget with intervals up to 110% of budget.
- The first frame after a resize never pairs with the old size.

**Cadence route**

- Measure contiguous draws after settling: at least 30 draws and 1 s. Extreme intervals leave the p75 but stay in the raw mean, elapsed time and discarded share. More than 5% discarded time makes a window unreliable.
- A reduction needs two reliable windows with **both** p75 and raw mean above 105% of budget. From 100% try 85% first. Both metrics must then improve by at least 5%, or the step is rolled back and blocked for that view.
- For **75% → 67%** only, with no cap and VSync off, one extra observation at the same scale is allowed when both metrics improve by more than 2.5%. The 5% gate then applies to all draws in both windows.
- Recovery needs six clean windows and 12 s, or four windows and 6 s on the upper steps, with headroom below 80% of budget. At a matching cap or refresh, the next level must have met the target within the last 60 s. A failed step up rolls back and waits 25 s.
- Camera cuts, view changes, resets and gaps allow fresh evidence and cancel an active trial. A failed or interrupted reduction delays more reductions by 25 s.
- If load disappears during a trial, restore the higher level instead of crediting fewer pixels.
- A resize crossing 100% that costs over 100 ms defers optional returns to 100% for 60 s. A costly resize never triggers an immediate reversal.
- Collection ends after 5 s for a lower trial and 9 s otherwise, even with no draws, with an explicit reason.
- A 100% ceiling with enough headroom starts at 92% when VSync is off and at 100% when it is on, because a refresh multiple can hide headroom.
- Under the loading cover, [flight_draw_warmup.gd](../../app/render/flight_draw_warmup.gd) prepares the lake probe, horizon, particles and next smaller size with the simulation held. It stops on cancel or focus loss.

The 5% tolerances and the 60 s evidence lifetime are provisional. Recheck them against fixed runs before widening automatic enrolment.

## Evidence so far

| Evidence | What it shows, and what stays open |
| --- | --- |
| [Audit and revised flight comparison](../research/visual-quality-implementation/VQ-07/dynamic-resolution-audit-2026-12-16.md#revised-native-flight-comparison) | On UHD 630 the controller held 67% and lowered late callbacks against fixed 75%, but fixed 67% did better. Unmet p95, incomplete monitoring and a virtual display leave performance open. |
| [Integrated graphics](../research/visual-quality-implementation/VQ-07/integrated-graphics-2026-12-16.md#implementation-and-experiments) | Staged entry and recovery on Primis. AMD hardware and readability are open. |
| 22 November [RTX 3090](../research/visual-quality-implementation/VQ-07/dynamic-resolution-rtx3090-2026-11-22.md), [UHD 630](../research/visual-quality-implementation/VQ-07/dynamic-resolution-primis-2026-11-22.md), [M1](../research/visual-quality-implementation/VQ-07/dynamic-resolution-angela-2026-11-22.md) | The patched engine reports matching time, generation and size on synthetic loads. Fixed 85% was steadier under constant pressure. |
| [Windows integration failure](../research/visual-quality-implementation/VQ-07/dynamic-resolution-flight-experiments-2026-11-22.md#windows-flight-integration-screen) | The private build used reference physics and retired stale feedback without a verified transition. No native comparison exists. |
| [Player options on Primis](../research/god-test/2026-11-22-intel-green-club-screen.md#23-november--player-graphics-options-on-primis), [December flight](../research/god-test/2026-12-04-automatic-defaults-uhd630-rtx3060ti.md#uhd-630) | A native flight started the controller, and pause restored the ceiling. No matched fixed comparison. |
| [Timing ownership](../research/visual-quality-implementation/VQ-01c/timing-ownership-2026-11-17/README.md) | Shared leases exist; ordinary GPU polls can repeat old values. |

**Retained choice:** keep a readable fixed mode as comparison and fallback. A scale request is not a rendered frame, a viewport duration is not whole-frame cost, and callback cadence is not physical presentation.

## Low-end revision

The stock route measures draw cadence, which includes CPU and pacing effects. That is why it needs two slow windows, a reversible trial and a long recovery. Do not mix its signal with completed-GPU time. No extra render targets, readbacks, hardware tiers or shader variants are needed. The [lessons from other games](../research/visual-quality-implementation/VQ-07/dynamic-resolution-audit-2026-12-16.md#lessons-from-game-implementations) explain the choices.

Next on Primis: 1080p, Club Field, Ugly Stik, 75% ceiling, 60 FPS target, uncapped. Compare fixed 75%, fixed 67% and the controller, with the normal 30 FPS target as a ceiling control, over the whole circuit. Look for a retained step under sustained load, fewer late callbacks and less total excess than fixed 75%, with no new repeated reversals and no loss of simulation pace.

<a id="flight-stutter-investigation"></a>
<a id="improvement-sequence"></a>
<a id="3-measure-where-reducing-pixels-helps--m1"></a>

## Open work

Change one thing at a time. The order matters, because fixing stalls at fixed scale can change the best fixed comparison.

| Order | Work | Finish when |
| ---: | --- | --- |
| 1 | **Locate the long frames** · M0 / PT1h-R15. Fixed 75%, Ugly Stik: ticks 300–350 (tied to the [lake probe](../research/visual-quality-implementation/VQ-07/flight-frame-pacing-2026-12-16.md#isolating-the-lake-reflection)), and separately 25, 993 and 7,860. Buffer shader, cache, buffer and swap timings in a diagnostic C++ build. | Each stall has a named cause, and the observer cost is known |
| 2 | **Move confirmed first use out of pilot control** · M0 / M1. Cross fresh and reused private caches. Prepare only the missing combinations under the loading cover. | The hitch is gone, not moved, within startup limits |
| 3 | **Charge every resize to the flight** · M0 / M2. Trace 75 ↔ 67, 92 ↔ 85, 100 ↔ 92 and 100 ↔ 85 in both directions, plus 99 ↔ 91 as a scaled-only control. | Excess time saved, including rollback, beats matched fixed runs |
| 4 | **Measure where fewer pixels help** · M1. Same command tape over quiet sky, trees, bank, low pass and approach at fixed 75% and 67%, with 100% as context; repeat with a second aircraft and a ground activity. | Repeated pixel benefit in the demanding part and an affordable higher level in a lighter part |
| 5 | **Set the readable floor** · M1. [Paired captures](../tools/graphics.md#compare-captures) per scale, then a blind physical-display test with banks and reversals over trees. | The lowest readable step is named; a level that hides orientation is rejected |
| 6 | **Verify cadence recovery** · M0 / M2. Run the [regressions](../../app/tests/test_flight_compatibility_resolution.gd) and [diagnostic](../../research/performance/flight_resolution_audit.gd) on the cases below. | Every case ends with the expected outcome |
| 7 | **Test faster response** · M2. Fix the Windows native admission first. Replay offline with 250 and 500 ms of verified pressure, then one live change at a time. Predict recovery only when measured error allows it. | Fewer misses at equal readability, transitions included |
| 8 | **Exercise handoffs and messages** · M5 / UI. Staged car garage, quad ready menu, pause, resume, exit, timed-out trials, displays with different refresh rates, and exported builds. | One owner throughout, clear messages, and Off always works |

| Cadence case | Expected result |
| --- | --- |
| 20/20/20/120 ms at 30 FPS | No recovery, even after the dwell. Clean 20 ms intervals still recover. |
| 20/20/20/200 ms at 30 FPS | No step up, no drop from one stall, no samples from before a pause |
| Every draw takes 200 ms | An explicit outcome within 60 s, at most one reversible step |
| Steady at the cap or refresh | One reversible step up when it fits, quick rollback, no repeated probing |
| CPU load changes during a trial | Trial cancelled; no credit for fewer pixels |
| VSync hides the gain | Skip a step only if a readable lower one crosses a measured deadline |

For completed-GPU data, fit pixel cost `b = (T_high − T_low) / (P_high − P_low)` and fixed cost `a = T_low − b × P_low` from two fixed sizes, and check the prediction on a held-out size. Reject a nonpositive slope, an implausible intercept or a phase change. Never fit callback intervals. The [4K example](../research/visual-quality-implementation/VQ-07/dynamic-resolution-audit-2026-12-16.md#prediction-from-fixed-sizes) fails this check.

**Other providers.** Keep the first comparison on Native. FSR2, MetalFX Temporal and DLSS need their own size, history, jitter and motion-vector proof ([questions 27–32](../research/visual-quality-implementation/VQ-07/dynamic-resolution-audit-2026-12-16.md#reconstruction-provider-requirements)), both resize directions, and a fixed fallback before they can adapt.

**Decision rule.** Set noise limits from interleaved fixed repeats before adaptive runs. Balance mode order. Count callbacks above 105% of budget, tail time, the longest late sequence and real missed presentations where available. Compare whole paired runs, not adjacent frames. Advance only when the gain exceeds noise **including transition frames**. If one readable fixed setting wins heavy and light parts, recommend that setting. Reject a candidate that adds a reproducible transition above 100 ms, even if p99 improves, and investigate any new spike above 50 ms.

## Native platform trials

| Target | Required comparison |
| --- | --- |
| Windows / RTX 3090 / Forward+ Vulkan | 1920×1080 on the interactive desktop, then 4K. Fixed native scales against the experimental controller on a matching engine and kernel. Cap and VSync headroom, Alt-Tab, fullscreen, resume. [Host data](../research/visual-quality-implementation/VQ-07/rtx3090-matrix-2026-11-17/README.md) |
| Apple Silicon M1 / Mobile Metal | Built-in 2560×1600 Retina panel at 60 Hz, on AC. Record output, drawable and internal pixels. Native bilinear first; fixed MetalFX Spatial is a separate row. [M1 procedure](../tools/macos-m1.md) · [Apple protocol](apple-silicon-performance.md) |
| Primis UHD 630 / Compatibility | Fixed scale against the cadence route. State whether the display is virtual. [Linux screen](../research/god-test/2026-11-22-linux-uhd630-comparison.md) |

[Fixed-scale](../../tools/godtest/PERFORMANCE_TOUR.md#fixed-scale-flight-comparison) and [adaptive](../../tools/godtest/PERFORMANCE_TOUR.md#dynamic-resolution-flight-comparisons) GOD TEST runs exist; the stock route needs `--dynamic-resolution-source rendered_frame_interval`.

## Remaining work and acceptance

| Milestone | Closure proof |
| --- | --- |
| **M0 — feedback and identity** | Duplicate, delayed, stale and out-of-order samples, viewport reuse, late acknowledgements and a timeout while drawing stops, on the exact engine and driver. Observer cost within the 0.2 ms p95 screening budget. |
| **M1 — useful fixed range** | Frozen aircraft, field, tape, camera, weather, quality and display. Fixed 100, 85 and 75% plus any lower step under review. Name the best readable fixed setting. Fewer than two readable sizes closes the row as fixed. |
| **M2 — flight adaptation** | Matching native engine and kernel. Fixed against adaptive on the same route, a verified step down and up, and checks of transition spikes, allocations and memory. |
| **M5 — player and package** | On each OS: Keep a target, fly heavy then light, switch Off, relaunch. Check saved scale and AA, released timing lease, unavailable combinations, Keep/Revert/timeout, focus, resize, renderer failure and Home → Flight → Home, in an export. |

Use **three interleaved repeats per mode, at least 10 s warmup + 60 s measured**, comparing native, best fixed and adaptive. Keep every stall, p95/p99, worst transition, time per scale and sim/wall. At 60 Hz apply the [shared gates](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c): p95 ≤18 ms, p99 ≤25 ms, sim/wall 0.99–1.01.

Review matched moving passes with distant banks, thin wings against trees, propeller motion, approach lights and cuts. Check exact replay on the matching backend. Pilot acceptance needs a physical display. The lifecycle screen is **20 cycles and a 30-minute flight**; Apple claims follow the stricter [campaign protocol](apple-silicon-performance.md#campaign-protocol-and-acceptance-budgets). Test 1080p first, then higher, then 720p.

Label each GPU, driver, renderer, provider and output row **qualified opt-in**, **fixed only** or **unmeasured**, with the failed condition and the fallback.
