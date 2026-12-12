# Native migration review · 12 December 2026

[Implementation plan and milestones](../../plans/godot-native-boundaries.md) · [Windows blocker](windows.md) · [C++ projection contract](auxiliary-contract.md) · [Prior studies](README.md)

**Decision.** Start the independent Windows repair, camera and numerical regressions, Nitro fixture and player hitch investigation now. Hold new NK performance batches. The previous sequence delayed correctness behind instrumentation, proposed work already covered by RCV-45 and allowed a misleading performance result through the audit screen.

The review challenged [89939b0f](https://github.com/bultodepapas/OpenRCsimulator/commit/89939b0f73139232225a461ecb1d936af32a6391) against [e6e15d37](https://github.com/bultodepapas/OpenRCsimulator/commit/e6e15d3726db167c92e6148bd1af7262a11efedd), 102 commits after the earlier main baseline. All fresh controls below use that integrated source. The [inventory](inventory.txt) covers 2,458 selected files across 898 app scripts, 113 other app sources, 1,369 tests, 75 aircraft and three ground native files. Manual checks focused on the reachable boundaries. Search hits measure source patterns, never time or dynamic calls.

## Independent challenge and decisions

The English review brief asked a hostile senior C++ reviewer to try to reject the entire plan, find each missing failure path, disprove its fastest-looking results, identify native work already shipped and require the cheapest sufficient correction backed by source or a runnable counterexample. The lead checked the objections against code, CI and the controls below. This is the disposition of that review.

| Objection | Disposition and next action | What could overturn it |
| --- | --- | --- |
| The timed-out import is the current shipping blocker | Superseded. [Three Windows jobs](windows.md) fail the independent evaluator. Run MI.1 before combining engines. Track CI and import jobs separately | Green independent evaluator, application gates and installed package receipts on the same candidate |
| Another road port would solve the car tail | Reject. [Prepared road geometry](../rc-monster-truck/RCV-45/README.md) already landed. Retain the 4.648 ms Monster p95 as a lead for M3.2 | A matched breakdown showing residual cost in a particular sampler or body operation |
| Fixing a flag ends skyline work | Incomplete. [Old jobs survive a switch](engine-review.md#skyline-lifetime-across-lens-and-eye-switches). M1A covers first update, bounded retirement and exact baked-profile eligibility | Zero unwanted starts, one reap per ID and matching views under field and lens churn |
| Empty ticks are safe to return from immediately | Rejected by a controlled mutation. Keep assessment and refusal precedence in M1B | A narrower shortcut passes the observer trace and benefits a real Home flight |
| A strong median, matching digest and service fraction suffice | Rejected by synthetic counterexamples. M0.2a adds independent evidence and tail controls | A canonical implementation with real launch receipts, null runs, refusal accounting and complete workload proof |
| Trim callback time justifies a port | Hold. [None of three switches isolates projection](auxiliary-contract.md). A late driver refusal can replay integration after contact | A behavior-preserving hook and five NK criteria, followed by family and fault tests |
| Equal trajectories prove successful simulation | Reject. [Four modified-fuel cases](math-review.md) fail together. A hard zero test misses a second discontinuity. MN includes completion on three actual routes | A reviewed law with bounded residuals, healthy controls, replay versioning and independent physical checks |
| Serialize all tracks behind one profiler and one approved batch | Reject. [UHD 630 observations](../god-test/2026-12-11-megatron-graphics-recovery.md#L14-L27) warrant immediate reproduction. M0 separates interval, CPU and drawn-frame evidence | Qualified traces assign the limiting route. Restart prioritization there |
| Port FPV serialization wholesale, then replace Godot | Reject the [tested shortcut](boundary-review.md). Reprice complete typed contexts. M5 first replays recorded boundary values, then regenerates them | Matching recovery and state plus material residual cost on supported targets |

## Reproduce the review

From a clean checkout of this audit commit on Linux x86-64, with Git, Python 3.10+ and GCC with UBSan, run the [fixture driver](../../../research/performance/godot-native-2026-12-11/check_review.py). The engine option uses the project's [verified editor](../../../app/get-godot.sh#L4-L5) and [checked launcher](../../../tools/godot/run_checked.py). Allow a download on first use. Use a new output directory outside the checkout.

```bash
set -eu
lab=research/performance/godot-native-2026-12-11
reports=docs/research/godot-native-2026-12-11
work=$(mktemp -d)
python3 -B "$lab/inventory.py" > "$work/inventory.txt"
diff -u "$reports/inventory.txt" "$work/inventory.txt"
python3 -B "$lab/check_review.py" "$work/check" --engine
printf 'Evidence retained in %s\n' "$work"
```

Omit `--engine` for reducer and standalone C++ checks only. The runner compares reviewed CSV bytes, invokes the actual reducer unit tests and builds both C++ witnesses with C++17, strict floating-point options, warnings as errors, optimized and UBSan variants. No application library installation or project import is required. Each mutation uses an isolated copy. Inspect `unit.log`, per-probe text, checked logs and JSON receipts in the output directory. A successful run requires the known failures to remain reproducible on this revision. After a fix, retain this control at its SHA and add a positive regression on the new code.

**Observed here.** Linux x86-64, GCC 14.2.0, Python 3.12.16, Godot 4.8.beta2.official.cafc17a19 headless, Dummy audio. All 15 reducer unit tests passed. The two [old](switch.csv) [screens](switch-screen.csv) reproduced their 14 rows each. The [new screen](promotion.csv) matched 40 expectations, including intentionally rejected evidence. Optimized and UBSan output agreed for both native probes. [Tie reports](tie.md) agreed across script and C++ for 20 cases and 40 reports per route. Eight displacements exceeded their own local widths as expected, with both declaration orders, both priorities and five spacings. This is a metadata distinction. It does not show a missing event.

## Protect the decision

The [fresh challenges](../../../research/performance/godot-native-2026-12-11/promotion_probe.py) extend the [previous screen](evidence.md). All five objections reproduced on synthetic inputs. The existing statistical test is a detector. Approval requires more evidence.

| Mutation | Earlier audit screen | Additional check |
| --- | --- | --- |
| Replay one matched A/B pair across process slots | +10 µs/tick for A | Reject duplicate launch or report ID, even when outputs are allowed to match |
| All-A reports zero opportunities | +15 | Compare to an independent expected count in the control arm |
| Only one eligible answer reported over 120 candidate ticks | +15 | Reject undercount against the route tape. A genuine 119/120 served with one named refusal passes the 99% fixture |
| Final tick of each A window changed to 40,000 µs | +15 | Reject on both total and predeclared end-of-window event |
| Change only the B control solver digest | +15 | Reject identity mismatch. Aircraft and tape substitutions also fail |

**Second adversarial pass.** The first 33-case draft accepted a zero-exposure B route and a consistent 2,000-tick warmup shift. Seven more checks now exercise inconsistent and shifted opportunity tapes, empty comparisons and warmup drift in both execution layouts. Fix the sampling geometry before launch. The fixture requires 20 warmup ticks, ten ticks per window, 12 blocks for the alternating run and its controls, or 12 pairs of one-block processes. Both measured arms and every control must have positive exposure. On these deterministic cases the independent per-tick opportunity tapes must match across runs. Counts can vary by tick. The current reports provide window totals, so reconciliation within each report stops at window sums. Require per-tick production instrumentation before claiming exact dispatch positions.

The stall case has 12 windows per arm with ten ticks each. A totals 12 × (9 × 100 + 40,000) = **490,800 µs** against B at 12 × 10 × 115 = **13,800 µs**. The window medians remain 100 and 115. The suite independently triggers the total-only and event-only vetoes. This constructed event is a test fixture. Real runs must define event windows, acceptable variation and missing-data handling before collection.

1. **Launcher.** Assign run, slot and process IDs before launch and bind checked completion, expected order, report digest, probe, source, installed binary, solver, aircraft, scenario, tape and hardware to a retained manifest. Reconcile every window and process. [Current reports](../../../research/native-kernel/ledger/switch_ab.gd#L163-L182) need additional identities. Identical timing arrays alone are legitimate.
2. **Exposure.** Freeze the eligibility predicate. Independently count route opportunities. Require total opportunities = ineligible + eligible, then eligible = valid answers + mutually exclusive eligible misses, including faults by first reason. Distinguish disabled controls, local fallbacks and accepted publications. Report zero exposure separately. Verify controls as well as alternation. The [current reducer](../../../research/native-kernel/ledger/switch_ab.py#L192-L212) divides every other selected counter by the base. Keep refusal counts separate until the reducer understands their roles.
3. **Decision.** Reconstruct signed deltas from the raw tick tape. Require both orders, null controls, coverage and observer bounds. Veto a reproducible whole-cost regression or a new named hitch even with favorable medians. Keep the workload gate independent. The new fixture generates mock receipts and known eligibility. It cannot authenticate real launches. The earlier 24 saved reductions cannot be reconstructed from derived CSVs alone.

## Terrain bisection

At north 20 m the [production-header probe](../../../research/performance/godot-native-2026-12-11/road_trace.cpp) and [script probe](../../../research/performance/godot-native-2026-12-11/road_trace.gd) matched five rows × 22 binary64 values on Linux. Each row contains east, three sampled components, then three reconstructed waves of phase, sine, cosine, cumulative height and both cumulative slopes. The probes verify each reconstruction against its production output. The additional E −30 m point is a Linux control. The [Windows jobs](windows.md) expose final bytes for four positions, without their intermediate waves.

| East in m | First reported component | Reference, little-endian | Windows native, both routes |
| ---: | --- | --- | --- |
| −28.75 | North slope | `f8ef432b172f653f` | `f7ef432b172f653f` |
| −25 | Height | `dd54526365784bbf` | `dc54526365784bbf` |
| −7.5 | Height | `894eafa36a752bbf` | `8a4eafa36a752bbf` |
| −3.75 | Height | `bd0881a29ace123f` | `ba0881a29ace123f` |

One downward binary64 step in the first cosine reproduces the first Windows slope here. This is a possible explanation only. Confirm the first differing operation on Windows before changing the math. The 110-value comparison includes known inputs and reconstructed terms. It is a focused diagnostic, separate from the full extension and 16,422-check parity job.

## Thread identity

The [launcher](../../../research/performance/godot-native-2026-12-11/thread_matrix.py) stages both [calibration](../../../app/render/auto_calibration.gd#L234-L236) and [frame phases](../../../app/render/frame_phases.gd#L144-L150). The [witness](../../../research/performance/godot-native-2026-12-11/thread_matrix.gd) compares a rendering callback's caller ID to the main thread. [Results](threads.csv) show two misclassifications in six original combinations. Setting 1 with `separate` would allow a timing read at 10 ms. Setting 2 with `safe` would suppress it. In disposable copies, checking `not RenderingServer.is_on_render_thread()` from the initialized main thread matched all six combinations. This verifies classification and polling decisions only. GPU cost, presentation latency and exported behavior remain open.

## Empty contact ticks

The [incident fixture](../../../research/performance/godot-native-2026-12-11/incident_probe.gd) passed 20 checks on the unchanged observer. It bypasses optional recipe loading and explicitly seeds one prior assessment. A pending invalid support release followed by a valid empty tick reports `invalid_events` while the cursor advances from 2 to 4. A second pending failure followed by an invalid tick reports `invalid_tick` with the cursor still at 5. A same-tick crash returns `duplicate` and sets terminal revision 1.

The negative control reset the event count, advanced the cursor and immediately returned `duplicate` on empty forward ticks without crash or restore. It failed both history assertions. In the original, after an empty restore and a seeded revision, tick 9 advances revision 1 → 2 and tick 10 leaves it unchanged. Preserve the [assessment tail](../../../app/economy/incident.gd#L782-L808). Live frequency and CPU return are unmeasured.

## What remains unqualified

No new full aircraft or vehicle session, rendered performance tour, Windows binary, macOS package, hardware input, physical validation or export was qualified here. The [prior measurements](measurements.md) retain their original dates, toolchains and hardware. Reprice against the integrated build with the actual backend verified. Follow the [milestones](../../plans/godot-native-boundaries.md#review-milestones) to decide which proposals survive.
