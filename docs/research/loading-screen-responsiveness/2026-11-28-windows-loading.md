# Windows flight-loading trials · 28 November 2026

The following checks describe their recorded source snapshots. The [current task](../../plans/loading-screen-responsiveness.md) owns follow-up and acceptance.

## Instrumented candidate and software checks

The trial used the [optional sound-preparation timestamps](../../plans/loading-screen-responsiveness.md#implemented-presentation-and-instrumentation) from the existing debug bridge. The following identities and results qualify the recorded snapshots.

On 28 November 2026, the frozen candidate `98c5a08a675b1506d8e4a990638380a91d9bc5fb673281e680e6b46ab4f3f4a0` passed 51 startup/loading, 58 flight transaction and 12 staged Home checks on Linux x86-64 with the pinned Godot 4.8-beta2. All three checks were headless. The flight transaction check verifies that the debug timestamps lie within the actual stage receipt. A separate arithmetic check covered the wrapped gradient at five track widths, including a 1-pixel track. The following Windows trials attribute engine callback gaps. Foreground presentation cadence still needs matched visible runs.

### Windows attribution with normal audio · 28 November 2026

I ran three fixed-wing Fly entries on Windows with the RTX 3090, Godot 4.8-beta2, Compatibility/OpenGL, a private profile and the normal audio device configuration. All three used the native physics backend, Club field and runway Ugly Stik at evening. The window was requested at 1920×1080. This reference kept the original presentation and included only the timing hook. Its snapshot source digest was `02698ed28e937db8371f5bd6b32340229121e44ce103e97fb062721af5b1773b`.

| Entry | Fly to ready | Preparing sound | Flight audio | Crash director | Largest callback gap and stage |
| --- | ---: | ---: | ---: | ---: | --- |
| First in process, timings on | 4.278 s | 336.2 ms | 51.6 ms | 220.1 ms | 1,043.6 ms · Checking flight |
| Repeat, timings on | 2.722 s | 223.4 ms | 49.5 ms | 99.5 ms | 374.0 ms · Preparing contacts |
| Repeat, timings off | 2.680 s | 217.0 ms | — | — | 371.5 ms · Preparing contacts |

These are main-thread wall intervals. I intersected the largest complete callback interval inside each Fly receipt with that receipt's stage intervals. The crash director includes the measured warmup and other setup. Flight audio took about 50 ms in both traced entries. The time after the last measured operation until the next checkpoint was less than 2 ms in both. These observations move the next performance ticket to the first Checking flight gap and the repeated Preparing contacts gap. Within Preparing sound, split crash setup before testing audio reuse. The two repeats give an observer-off control with the same largest stage. Their order and small sample limit the observer-cost inference.

### Windows candidate comparison

The candidate ran on the same host, with a fresh private profile and a confirmed 1920×1080 engine window. Its frozen source differs from the instrumented reference in the loading bar, flight surface, receipt hook and its test. All three entries reached a ready and unpaused flight with the native backend.

| Entry | Fly to ready | Preparing sound | Largest callback gap and stage | Crash warmup |
| --- | ---: | ---: | --- | ---: |
| First in process, timings on | 4.050 s | 302.8 ms | 977.8 ms · Checking flight | 132.7 ms |
| Repeat, timings on | 2.483 s | 194.4 ms | 360.4 ms · Preparing contacts | 40.2 ms |
| Repeat, timings off | 2.503 s | 186.1 ms | 361.2 ms · Preparing contacts | 39.2 ms |

The 132.7 ms and 40.2 ms warmup receipts are included in crash director totals of 191.4 ms and 87.7 ms respectively. Their two non-swapping draws are not ordinary window updates. The reference and candidate were measured in sequence, in one process per arm. The deltas do not qualify a speedup or a fix for the freeze. The longest gaps remained above the acceptance limit.

I verified the empty bar in five 1920×1080 PNGs read back by the simulator from the actual flight-loading control at fixed phases. Across these frames the only changed pixels were inside the sweep's 728 × 6 pixel strip. The bright area retained 114 pixels above the selected half-intensity boundary across the sample, including both split edge fragments at wraparound. This verifies rendered geometry at those phases. The external capture never observed the game in the foreground, so visible cadence and perceived responsiveness remain open.

Both owned processes stopped and the host confirmed cleanup. Both debug logs report the same frame observer teardown error after shutdown, which leaves the clean engine-exit gate open. [Flight builders](../../../app/main.gd) · [Crash director](../../../app/render/crash/director.gd) · [Exit trace owner](../../../app/render/frame_phases.gd)

## Evidence behind the order

### Current rendered experiment · 28 November 2026

**Question.** Does the long Fly interruption survive turning off decorative motion? I drove the real Home Fly control in one admitted Windows source session using a private profile. Frozen runtime commit `e0df797849768e181e0977f39a31a2e8eb1ff7d2`, Godot 4.8-beta2, Ryzen 9 5900X, RTX 3090, OpenGL Compatibility, VSync enabled, Dummy audio, English at 100%. The window and viewport both reported 1920×1080 on a 3840×2160 display. Flight reported the native physics backend. The setup was Club field, runway Ugly Stik, evening, gentle breeze, keyboard. The debug build emitted verbose resource logs. Driver cache, filesystem cache and physical display presentation were unmeasured.

| Fly in execution order | Motion preference | Receipt feedback (ms) | Receipt ready (s) | Complete callback intervals | p95 / largest (ms) | Counts >33 / >50 / >100 ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| First in this process | Normal | 8.0 | 6.586 | 59 | 799.5 / 1,548.6 | 18 / 15 / 13 |
| Repeat A1 | Normal | 6.9 | 3.306 | 56 | 287.4 / 556.6 | 17 / 14 / 11 |
| Repeat B1 | Reduced | 6.9 | 2.960 | 56 | 254.8 / 516.2 | 15 / 13 / 9 |
| Repeat B2 | Reduced | 6.8 | 3.180 | 56 | 285.6 / 532.8 | 15 / 13 / 11 |
| Repeat A2 | Normal | 6.9 | 2.985 | 57 | 266.5 / 511.3 | 15 / 13 / 10 |
| Extra diagnostic | Normal | 6.8 | 2.992 | 57 | 260.9 / 501.2 | 15 / 13 / 10 |

**What the experiment establishes.** Feedback was quick once the request was accepted. The four warm maxima overlapped across motion settings, and all six maxima fell almost entirely inside **Preparing sound**. In the extra trial the stage lasted 501.0 ms including its checkpoint wait. The crash director's existing timer reported 42.8 ms for its two-draw Compatibility warmup and associated setup. That leaves roughly 458 ms outside this particular timer within the stage. Measure audio configuration, scenery damage, the rest of crash setup, lens effects, accident/report initialization and the remaining code to the next checkpoint separately. Do the same with the normal audio driver. The result prioritizes attribution of this stage on this host. It supplies neither a general speed difference between motion settings nor a direct observation of the player's display. [Operations inside the stage](../../../app/main.gd) · [Audio configuration](../../../app/audio/flight_audio.gd) · [Crash warmup receipt](../../../app/render/crash/shader_warmup.gd)

**Reproduction and reduction.** Use the admitted [debug bridge](../../../tools/debug/README.md) at 1920×1080 with a fresh isolated profile. Confirm the actual window and viewport, setup, native backend and motion toggle. Press the focused Fly control and wait for `AppRoot.last_flight_loading.status == "ready"`. Each repeat above returned to Home and waited at least 5 s before Fly. For the four A/B repeats use Settings → Interface → Reduce interface motion, keep the change and return to Home. Reset the frame ring just before pressing Fly. Collect `last_flight_loading`, `frames samples=true` and flight state when ready. On the extra trial read `AppRoot/Main/CrashDirector.shader_warmup`. The snapshot source digest was `5bd04ffbdad8d4858d4b7f2a1ac516ffaec867859d1d568a421bf996350223d9`. All six reached ready, and the subsequent state checks observed unpaused flight. The owned session closed with confirmed cleanup.

Use the receipt window from `accepted_usec` to `accepted_usec + total_usec`. Keep rows where the complete callback interval `[end_usec − wall_usec, end_usec]` falls inside it. Use nearest-rank p95 and strict threshold counts. For the largest interval, intersect it with each stage's `[started_usec, started_usec + checkpoint_wait_usec + work_usec]`. The overlap with Preparing sound ranged from 500.3 to 1,547.5 ms across the six trials. Boundary fragments of up to 9 ms at either end were excluded. A single process, small sample, instrumentation and subsequent unpaused observation limit this to diagnostic evidence. First visible pixels and first pilot input remain separate measurements.

All six receipts recorded `scene_prefetch_adopted=false`. That flag tests whether a scene job is still running at the instant Fly adopts it. A scene that finished earlier can already be retained in the broker. For the next comparison, capture the preparation snapshot, retained selected-resource status and trim counters immediately before Fly and after handoff. The present evidence leaves the exact pre-click preparation state open. [Scene adoption and snapshot](../../../app/ui/home_flight_preparation.gd)

<details>
<summary>Timing samples for checking the stage attribution</summary>

Times below are microseconds since the launch owner accepted Fly. Subtract the later of the two starts from the earlier of the two ends to recover the overlap for each trial.

| Fly | Longest callback start | Callback end | Preparing sound start | Stage end |
| --- | ---: | ---: | ---: | ---: |
| First | 4745639 | 6294204 | 4744913 | 6293150 |
| A1 | 2674214 | 3230850 | 2673471 | 3229923 |
| B1 | 2366808 | 2883016 | 2366271 | 2882198 |
| B2 | 2565812 | 3098603 | 2565276 | 3097685 |
| A2 | 2396706 | 2907988 | 2396063 | 2907026 |
| Extra diagnostic | 2412039 | 2913286 | 2411314 | 2912359 |

</details>

### Checks against earlier evidence

**Fresh reduction of recorded loading intervals, 28 November 2026.** I reprocessed all three held-resource reports from the 18 November experiment. Each contains three fixed-wing Home → Fly transitions on Windows, RTX 3090, 1920×1080, Compatibility, Godot 4.8-beta2, airborne Ugly Stik, zero requested dwell and prefetch off. The following are intervals between process-frame observations during handoff. The first and repeated entries have very different numbers of frames. [Raw reports and original method](../visual-quality-implementation/VQ-01c/loading/world-resource-hold-2026-11-18/README.md)

| Entry within process | Entries / intervals | Median time to first overlay draw | Median of entry p95s | Range of each entry's largest gap | Intervals over 33 / 50 / 100 ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| First Fly | 3 / 1,051 | 17.3 ms | 38.4 ms | 505.6–608.1 ms | 59 / 38 / 29 |
| Second and third Fly | 6 / 339 | 14.3 ms | 239.6 ms | 254.0–284.5 ms | 93 / 63 / 46 |

To reproduce, read `hold-r1.json` through `hold-r3.json`, require `complete`, group `cycles` by `cycle == 1`, and use `loading_first_draw_usec` and `handoff_frames_usec`. Within each entry sort the intervals and take rank `ceil(0.95 × n)` starting at one. Take the median across entries. Count strict exceedances across their intervals. One first entry had 328 observations, one subsequent entry had 56. Shorter loads can have worse percentiles because they contain fewer short waiting frames. Every held-resource entry had a gap above 250 ms. All nine held-resource first draws were unpaused, while all nine base first draws were paused. That confounds any claim about a change in interactive latency between arms. Cache states were uncontrolled. These data establish a reason to measure continuity separately from first feedback. They cannot identify the frame the pilot saw or its cause.

**Motion experiment on the current shader.** I sampled the position of a fixed mote center for two seconds at 60 equal clock steps per second. For the two live layers, vertical speed in pixels per UI-clock second is `height × 0.045 × (3 − depth) / (8 × depth)`, with depth 1 or 2. At 1080 pixels tall this gives 12.15 and 3.04 px/s, or 0.20 and 0.051 pixels per frame. The slower layer takes about 329 ms to travel one vertical pixel even at uninterrupted cadence. Brightness and horizontal drift can change within that time. This calculation describes the shader coordinates on a full-height surface. Visibility still needs a display and a viewer. Use the bar as the primary activity cue and test whether the motes help. [Shader under test](../../../app/ui/shaders/brand_atmosphere.gdshader)

**Zero-fill sweep experiment after the GitHub review.** At the branded intro's 1920×1080 reference size the track is 560 × 8 logical pixels. I sampled the current bar and a one-way wrapping band at 60 Hz for one 1.8 s cycle, with zero fill and normal motion. In **13 of 108 samples** less than a quarter of the current band intersected the track. The wrapping candidate kept its full geometric width on the track across all 108 samples, split across the two edges during wraparound. This identifies an inexpensive visual candidate for Phase 2. It measures horizontal coverage of the polygons. Contrast, perceived motion and the actual window update rate still need rendered tests. [Brand track size](../../../app/ui/brand_intro.gd) · [Bar geometry](../../../app/ui/loading_bar.gd)

To repeat, take track width `W = 560`, half-band `b = max(0.16W, 6 × 8) = 89.6` and phase `u = i / 108` for integers 0–107. For the current bar use center `−b + (W + 2b)u`. Divide the width of the intersection of `[center − b, center + b]` with `[0, W]` by `2b`. For the candidate use center `Wu` and sum the intersections for offsets `−W, 0, W`. Both complete one cycle in 1.8 s. The candidate also travels a shorter distance per cycle. In the visual trial check that the two edge fragments read as one moving cue at the intended speed.

| Earlier experiment | What changes the next experiment |
| --- | --- |
| Windows branded startup, November 12. After fixes, the longest blocks on a rerun were about 1.6 s for the aircraft and 1.4 s for the first 3D draw. Returning Home and switching landscapes still produced hundreds-of-milliseconds frames. | Give aircraft construction and the first draw separate timing spans. Repeat on today's source and real entry point. [UI-28-R5/R5b evidence](../menu-investigations/UI-28-R5/README.md) |
| Selected preparation after stable Home already ships. Earlier zero-dwell overlap improved median first readiness from 3.789 to 3.531 s. A pre-Home scene warmup trial delayed Home and introduced exit leaks. Finer scenery checkpoints shortened work slices but could add wait time. | Compare immediate Fly and settled Home. Count the whole launch and first use. Avoid a second loader, speculative whole-catalog preload or indiscriminate yields. [Selected preparation](../../plans/home-to-flight-loading.md#selected-preparation-while-home-is-visible) · [Rejected warmup](../visual-quality-implementation/VQ-01c/loading/scene-warmup-2026-10-21/README.md) · [Scenery trials](../menu-investigations/UI-34c-R5/scenery-chunks-2026-10-28/README.md) |
| UHD 630 Compatibility, November 23. The opening **flight** draw around tick 391 took 6.69 s with both shader caches cold and 0.26 s with both reused, one run per condition. The cold analytic-cloud control still took 6.74 s. | Include the opening flight in the measurement window. Cache sensitivity warrants a render/driver trace. The exact operation remains unassigned. [Intel cache matrix](../god-test/2026-11-22-intel-green-club-screen.md#first-use--shader-caches-and-cloud-readback) |


## Audio source inventory at the measured revision

A source inventory at the measured revision found 19 eagerly requested one-shot wildlife WAVs. There are six `birds`, four `wildlife/bird`, and three each for crow, owl and dog. Two separately loaded cricket loops fall outside this count. Their source files total 1,537,280 bytes (1.47 MiB). The scheduler consumes the clips' durations and a scene seed before flight. This constrains deferral even if the first call occurs later. The byte count describes the checkout. Measure package reads, cache hits where observable, retained PCM and elapsed work separately. Reproduce the inventory by summing file lengths for those exact groups and counting each path once. [Configuration and scheduler inputs](../../../app/audio/soundscape.gd)
