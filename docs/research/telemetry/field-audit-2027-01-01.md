# Desktop telemetry field audit · 1 January 2027

**The receiver is collecting. We cannot certify the observations as external-only or rank the latest releases.** The [TELEM-30 plan](../../plans/telemetry.md#telem-30) puts lab exclusion first. The initial review was read-only. The [implementation receipt](#implementation-receipt) records subsequent changes. No tests submitted batches to production.

## Receiver evidence

At 15:11:30 UTC the [operator snapshot](../../../tools/telemetry/README.md) covered 35 receipt dates and six ISO weeks at the default floor of 22 session-days. The snapshot and HTML stay private outside Git. Only aggregate operational results appear here. The snapshot used the checkout's reader at `1f6383d4c` against the installed service. The initial snapshot was independent of the hosted dashboard.

| UTC dates | Accepted batches | Duplicate responses | Verified / partial / unknown / pending days |
| --- | ---: | ---: | --- |
| Nov 28–29 | 213 | 0 | 0 / 0 / 2 / 0 |
| Nov 30–Dec 6 | 400 | 0 | 0 / 0 / 7 / 0 |
| Dec 7–13 | 351 | 2 | 1 / 1 / 5 / 0 |
| Dec 14–20 | 146 | 5 | 5 / 2 / 0 / 0 |
| Dec 21–27 | 554 | 16 | 5 / 2 / 0 / 0 |
| Dec 28–Jan 1, open | 69 | 1 | 2 / 2 / 0 / 1 |
| **Total** | **1,733** | **24** | **13 / 7 / 14 / 1** |

- December alone had 1,485 accepted batches and 24 duplicates. December 24 contributed 240 and 16 respectively. Investigate retries on a controlled receiver. The counters cannot identify the source of the spike. Do not attribute a day to the release published that day.
- No rejection, throttling or storage error appeared in the snapshot counters. Buffered counters, unobserved intervals and client-side loss prevent a delivery percentage. All 34 closed dates had complete rollup markers. A rollup can process everything stored during a day with a gap in intake.
- [Ingress accounting](../../../services/telemetry/openrc_telemetry/storage.py) marked December 12, 14, 18, 24, 27, 28 and 30 partial. The available service journal showed starts on the last four dates, including four starts each on December 24 and 27. A restart can invalidate continuity. Neither outage length nor lost volume follows from that flag. The first three causes remain unresolved.
- Public health returned OK, the five most recent scheduled checks succeeded, and the December 31 log confirmed a real probe. The receiver reported no suspension, 24 raw batches, oldest age 42.75 hours and a passing retention flag. This does not establish elapsed deletion from every copy.

## Recent stable releases

GitHub publication dates and ready daily insight cells through December 31 are UTC. A ready cell set establishes processing for that release and date. It gives no player count or proof that every event type arrived. Experimental XR packages are outside this desktop comparison.

| Tag | Published in December | Schema | Ready dates in December | Installed offline catalogue fixtures passed |
| --- | ---: | ---: | --- | ---: |
| v0.7.0 | 24 | 2 | 25, 26, 27 | 146 |
| v0.7.2 | 26 | 2 | 27, 30, 31 | 146 |
| v0.8.1 | 28 | 4 | 28, 29, 31 | 451 |
| v0.9.0 | 30 | 4 | 30 | 535 |

All four public compatibility responses admitted the tag. Only v0.9.0 matched the installed canonical digest exactly. That equality is the new-release gate. To check older clients, we piped each tagged batch schema into the installed [check-release command](../../../services/telemetry/README.md) with `--client-schema -`. All 1,278 fixtures passed offline. This covers catalogue validation, including the expanded v0.9.0 vehicle set. Actual ZIP launches, loss during play and pilot milestone completeness remain unverified.

## What limits interpretation

1. **Internal origin is unresolved.** [App startup](../../../app/app_root.gd) and [route policy](../../../app/telemetry/telemetry_policy.gd) exclude technical launches. CI and the checked runner set the disable flag. Without the flag a tester can deliberately enable sharing in an ordinary public launch. All four tags convert a historical positive choice to `seen` at startup. A saved grant alone never starts collection. The audit shell on Megatrón lacked the flag. We have no fleet-wide proof for desktop sessions. Historical aggregates cannot distinguish lab use reliably. Neither contamination nor its absence is established.
2. **Fleet reporting skips both latest series.** In [snapshot.py](../../../tools/telemetry/snapshot.py), `_fleet_series` ends the current 0.x group at 0.7. The monthly loop skips fleet rows for 0.8 and 0.9 even before thresholding. Hardware retains separate groups for those versions. The December snapshot showed both hardware groups with withheld mix tables. A missing fleet row cannot establish zero use.
3. **The sample changed.** The notice changed from `2026-11-20` to `2026-12-27-hw` with schema 4. The revised notice can prompt again. Enable lasts for one process, so repeat play can go unobserved even on the same version. Only English and Spanish qualify. None of the four releases yielded a disclosed weekly table at 22. In W52 only v0.6.15 yielded weekly tables, covering display, graphics, input and pacing. Neither downloads nor accepted batches measure consent, unique players or retention.
4. **Short sessions can disappear from activity totals.** [The service](../../../app/telemetry/telemetry_service.gd) periodically summarizes ongoing activity at five minutes and discards pending work on exit. A direct quit can lose the final segment. Its size is unknown. A missing landing milestone cannot prove abandonment.


## Implementation receipt

On 1 January the private reporting installation switched to `telem-4db7bd1c73e97b12`, a content-labelled copy of the previous installation with the updated collector, wrapper, dashboard and assessment script. Their installed SHA-256 values matched the checkout. The previous dashboard release, host scripts and private snapshot were retained for rollback. Intake, raw data, aggregate records and release admission were unchanged.

The 15:21:23 UTC dashboard build read a 12-second-old snapshot. The receiver was active with no automatic restarts reported, no receiver alerts and a successful purge 39 seconds before observation. The corrected December fleet selector included v0.8.1 and v0.9.0 in their own group. Both vehicle tables remained below the floor. We verified the correction and origin warning in the served HTML on disk. The overall dashboard remained degraded due to website coverage. A read-only [GA4 setup check](../../../tools/telemetry/README.md#website-ga4) found seven missing dimensions, one missing metric and one missing key event. No property settings changed.

### Client and lab evidence

- Installed persistent local protection in three Linux environments and one Mac desktop account. Two dedicated Linux guests resolved the exact intake name only to loopback. The Mac login agent exited successfully and both the GUI environment and a new SSH session returned the veto. Two other game hosts were unreachable. The per-host record stays private.
- The marker check, active-session purge, queue worker flag, periodic accounting fix and CI changes are in source. They do not change existing release executables. No new game package was published. Older packages still need an inherited veto or network isolation.
- The fleet remains unqualified. No cold-boot or full three-platform package matrix was run. Never backdate isolation to this deployment. The W52 v0.7.2 assessment refused qualification with missing isolation proof, incomplete coverage and no eligible table.

### Focused verification

Six checked Godot scripts covered admission, sender, service, queue, contract and AppRoot. The focused Python runs passed 69 operator and worker tests plus eight receiver checks including loopback. Actionlint, ShellCheck, changed links and whitespace checks passed. The Windows installer has not run on Windows. The real client also ran against a disposable loopback receiver. A separate HTTP fixture discarded the first acknowledgement, reopened both stores across UTC midnight, retried the same bytes and ran two rollups. One 300-second activity remained on the original receipt day.

The activity collector now closes on the frame reaching 300 seconds. The prior implementation lost the next interval before restarting the summary. Returning Home immediately after the cut emits no empty tail. At synthetic 10 Hz with zero jitter and a fake 202, the standard schedule reported 0, 0, 0 and 300 acknowledged active seconds at 15, 60, 299 and 301 seconds. A test-only 30 + 270 second split reported 0, 30, 30 and 300. It added 272 bytes across five requests at 301 seconds. Maximum jitter kept the fifth request queued at 300 seconds. Keep the five-minute production cadence until desktop cost, summary counts and compatible comparisons are qualified.

The seven-day volunteer study and four consecutive usable weeks have not started. Host deployment alone cannot establish that any historical or current week consists solely of external play.

## Observer cost

The [component probe](../../../research/performance/README.md#product-telemetry-observer-cost) compared the client after the 300-second boundary fix with the same client after the cost changes. SHA-256 prefixes for contract and service before the preload rewrite were `18e9a1d5a9f5` and `a4999b59d248` for the baseline, then `a95ba92f91f9` and `ad00ef5f5046` for the candidate. The candidate reuses compiled validators and vehicle lists, checks key sets with Godot’s Dictionary.has_all, reads histogram bins once, encodes the validated batch once before clearing its events, compares activity fields directly and skips expiry scans until unsealed data can reach its lifetime. The pilot deadline still runs.

Each Linux guest ran the checked Godot 4.8-beta2 debug engine headless under its exclusive lock with production telemetry disabled. One warmup preceded six alternating cycles. Each enabled pass timed 18,060 calls to the service at a synthetic 60 Hz over 301 seconds. Elapsed main-thread time includes context reads, validation, queue insertion and handoff to an in-memory sender. Acknowledgements happen outside the timer. The disabled control only times the clock and branch and checks that processing stays off and no bytes leave. Times below are medians across cycles, with the range of cycle means in brackets. The p95 columns summarize the six within-cycle percentiles. All times are in microseconds.

### Service with a fixed context

| CPU | Mean before | Mean after | Frame p95 | Seal p95, 2 events | Seal p95, 16 events |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ryzen 5 5500 | 10.51 [10.46–10.68] | 9.36 [8.73–10.00] | 11 → 10 | 154.5 → 87 | 479 → 273 |
| Core i5-9500T | 14.70 [14.19–15.02] | 13.35 [13.07–13.63] | 15 → 14 | 247 → 142 | 850.5 → 439.5 |

Each seal percentile uses 64 additional synchronous seals of real performance windows. Sixteen events cover the count limit at about 6.4 kB. The largest accepted body remains unmeasured.

### Frozen Ugly Stik with the AppRoot provider

| CPU | Mean before | Mean after | Frame p95 | First send frame, median |
| --- | ---: | ---: | ---: | ---: |
| Ryzen 5 5500 | 32.19 [32.04–33.59] | 31.87 [30.54–32.29] | 34 → 33 | 290.5 → 195 |
| Core i5-9500T | 48.83 [48.57–49.74] | 46.88 [45.37–47.57] | 52 → 50 | 455.5 → 314.5 |

On the i5 the mean fell in all six pairs. On Ryzen it fell in five pairs with overlapping ranges. With the game loaded, the separate 16-event seal p95 fell from 800.5 to 467 µs on the i5 and from 499 to 284 µs on Ryzen. The i5 cycle percentiles ranged from 421 to 540 µs after optimization, so the 500 µs target still needs verification. The i5 split schedule averaged 46.80 µs and added 278 bytes (8,633 → 8,911).

The provider read a focused runway session with the native backend selected. The scene stayed frozen during timing. The loaded project fixtures had the same `_telemetry_context` method (SHA-256 prefix `91c309a6733a`). We excluded an earlier reference-backend run caused by a cached extension registration. This measures reading current game state without advancing the solver. The gap from the fixed provider suggests profiling the AppRoot queries next. AppRoot still allocates a dictionary per call.

In every retained comparison, message contents matched within each schedule after removing random IDs. Both schedules acknowledged 300 active seconds in five requests with no drops. On Ryzen with AppRoot the split schedule used 8,917 bytes instead of 8,639 and averaged 32.14 µs against 31.87 µs. Its timing difference changed sign across pairs. Keep the split experimental until its effect on short-session coverage and historical comparisons is qualified.

The 1920×1080 window and viewport were headless inputs. There was no drawable, internal render target, GPU timing or actual HTTP transport. Power and thermal conditions were not controlled across hosts. These measurements cannot establish FPS impact, peak memory, long-session overhead after expiry starts or the [rendered release budgets](../../plans/telemetry/verification.md#target-hardware-performance-campaign). Repeat paired exported flights with real rendering, simultaneous simulation, a loopback receiver and maximum-size valid batches before qualification.

### Backend query follow-up

The first optimization left a backend status query on every frame. The event only uses the category at the start of a summary. AppRoot now checks the observed session identity and classifies the current backend when the service opens a summary, including after a reset, vehicle change or periodic cut. A stale session returns unknown. No raw status or refusal text enters the frame context.

A second paired run on the i5-9500T compared the previous candidate against this change (service SHA-256 prefix `efc016809e03`). The earlier context method remained available under a different name in the disposable fixture. The native runway case went from 46.34 [45.61–46.81] to 36.10 [35.71–37.61] µs per call and p95 went from 49 to 38 µs. The mean fell in all six pairs. Both versions produced 8,633 bytes under the standard schedule with identical normalized messages. The seal code was unchanged. The 16-event p95 varied between 419 and 482 µs across candidate cycles. Keep the earlier 540 µs observation in the risk assessment.

### Rendered runway diagnostic

On the i5-9500T, Godot 4.8-beta2 reported Intel UHD Graphics 630, Mesa 25.0.7, OpenGL Compatibility under Xwayland on a private Weston compositor, window and viewport 1920×1080, observed 3D scale 1.0, VSync disabled and no application FPS cap. The native Ugly Stik session advanced on the runway with neutral controls. Each enabled leg forced one partial window and synchronous seal at three seconds. An in-memory sender acknowledged it. No production request was possible. We omitted one warmup pair and retained all six alternating pairs of six-second legs in each completed run.

The first completed run had median throughput of 16.35 FPS off and 16.37 FPS on. The median paired difference was +0.17%, with individual differences from −9.10% to +0.44%. Median within-leg p95 frame intervals were 63.46 and 63.39 ms respectively. The last enabled leg contained a 670.48 ms frame, so its throughput fell to 14.89 FPS. We had no per-frame attribution for this outlier. The simulation advanced about 0.82 seconds per wall second in the median leg of both groups.

We excluded a terminated graphics attempt and a separate Ryzen follow-up in which another Godot process appeared during timing. The Ryzen follow-up cannot establish the benefit of moving the backend query on that CPU. The earlier isolated comparisons remain separate.

The second run timed the service callback and forced seal separately. Median throughput was 14.08 FPS off and 14.00 FPS on. Paired differences ranged from −9.83% to +22.20%, with median −0.23%. The longest disabled frame took 1,190.59 ms. The longest enabled frame took 610.41 ms and contained 0.339 ms of observer work. Its forced seal happened in a different frame of 68.63 ms. Across all six enabled legs the forced close and seal took 0.251–0.355 ms. One service callback took 2.85 ms. Keep these peaks in the evidence. The earlier 670 ms frame remains unattributed.

The third run recorded the full callback distribution with the minimized-state override still active. Its six within-leg p95 values ranged from 426 to 481 µs (median 436 µs). In a separate 64-read check after the legs, retrieving the mode and current screen each took a median 31 µs. The screen count also took 31 µs. The focus and VSync queries each had a median under 1 µs. These isolated warm reads cannot account for stalls during drawing. The ordinary app queried the OS mode twice per frame, once for minimization and again for the window key. It now shares one read within a frame and still refreshes on every frame. The earlier diagnostic overrode minimization, so its results cannot quantify the saving from removing that second read.

The final run used the shared mode read, the actual minimized state and forced focus. An idle second compositor remained present, with no other game process observed during the locked run. The six pairs had median throughput 14.18 FPS off and 14.22 FPS on, median paired change +0.04% (−0.28% to +1.07%). The within-leg observer p95 ranged from 422 to 452 µs with median 439 µs. Forced partial seals took 247–289 µs. No disabled leg processed or sent observations. Every enabled leg delivered one window to the fake sender.

The rendered callback exceeds the proposed 100 µs p95 target in elapsed time. It includes any scheduling and display waits, so a CPU profile is needed to separate execution from blocking. The next measurement should separate display reads, remaining AppRoot queries and service work within the same live frames. Preserve per-frame minimization, focus and display-change boundaries. Across runs the typical cadence varied considerably. The compositor, debug engine, advancing runway scene, forced focus, lack of independent drawable and internal pixel measurements, and absence of a replayed flight or real transport leave the 1% release gate open. The paired results provide no consistent evidence of a frame-rate loss.

### Apple M1 follow-up

The modified M1 MacBook Air (8 GiB, macOS 27.2.1, AC power) ran the pinned arm64 Godot 4.8-beta2 editor against an isolated copy of `1f6383d4c` with the telemetry changes. The candidate and negative control used Apple Clang 2100.4.1.1 and SDK 27.2. The installer verified all 21 required results. The standalone stock collision test passed ten checks. Media analysis and other macOS background processes remained active. We excluded measurements overlapping another task's file transfer or import. Production collection stayed disabled and the probe used its in-memory sender.

In six service-only pairs the median mean per call fell from 7.43 to 6.99 µs. The 16-event seal p95 fell from 409.5 to 220 µs (218–231 µs after), and the two-event p95 from 102.5 to 60.5 µs. All six pairs improved for both seal sizes. Standard runs preserved 8,657 bytes per pass after accounting for random identifiers. These figures compare the original service baseline with the optimized service and exclude reading application state.

The ordinary interactive setup selected reference physics outside the screened domain. Turning off the optional RC circuit, selecting calm weather and fixing the Club inventory admitted the native runway session without changing the guard or saved preferences. In the [stock Mac probe](../../../research/performance/README.md#product-telemetry-observer-cost), the frozen Ugly Stik observation averaged 15.38 µs (15.11–15.50), p95 16 µs, over six candidate passes. Each pass reported 300 seconds in five fake acknowledgements (8,580 bytes). The 1920×1080 input was headless. This result does not describe the default interactive scenario.

The first visible run requested 2560×1600 and reported Apple M1, Metal 4.0, Forward+ and MetalFX. We ended the run at the agreed three-minute limit while Metal was compiling. No paired frame samples were available from that attempt.

A separate paired headless run used the stock Mac setup, both implementations in one process, the original AppRoot provider under a separate name and the original service baseline. Mean elapsed time fell from 19.59 [19.51–19.74] to 15.19 [15.13–15.23] µs (22.46%). The median p95 fell from 20 to 16 µs. The first send frame fell from 170 to 115.5 µs. Sealing 16 windows fell from 392.5 to 219 µs at p95. The normalized payloads matched and every pair improved.

### Visible M1 results

We selected the project's ARM64 default Mobile renderer with Metal. A separate Godot job began during the first Mobile warmup. We stopped our process and discarded the attempt. The retained run started after the other job had ended. Godot reported Apple M1, Metal 4.0, a 2880×1800 output and a nominal 2880×1800 3D input at scale 1.0, with a logical 1920×1200 viewport. The requested fullscreen size was 2560×1600. We did not change the desktop scaling or independently measure the physical drawable. The renderer guard held MetalFX off after the unconfirmed Forward+ startup. VSync was off and the engine cap was zero. All 111 host samples reported nominal thermal state, AC and Low Power Mode off.

The [visible probe](../../../research/performance/README.md#product-telemetry-observer-cost) kept focus and checked native physics throughout six pairs after warmup. In each pair the same stock runway session advanced with neutral controls. Each six-second enabled leg delivered one partial performance window to the in-memory sender. Disabled legs produced none. No drops were reported.

| Median across legs | Disabled | Enabled |
| --- | ---: | ---: |
| Draws per second | 28.257 | 28.252 |
| Frame interval (ms) | 35.303 | 35.314 |
| Within-leg p95 frame interval (ms) | 37.373 | 37.791 |
| Within-leg p95 observer elapsed time (µs) | 0 | 124.5 |

The paired throughput change had median −0.15% and range −0.49% to +0.20%. The paired p95 frame interval increased by a median 1.15%. The simulation advanced at real time in both conditions. Five of six enabled legs exceeded the 100 µs observer target (99–132 µs). Forced partial closes including sealing took 262–601 µs, median 301.5 µs. The 601 µs close warrants follow-up. Six forced closes do not establish the maximum-body p95. Display mode, screen, count, VSync and focus probes after the run each had a p95 of 1 µs. Profile the in-frame provider and service separately on M1 before selecting further optimizations.

This is a short development-build result for a fixed scenario. It cannot establish the release budget with MetalFX, real network delivery, the default interactive reference path, or a sustained flight. The machine has modified cooling. Its results do not qualify an unmodified M1 Air.
