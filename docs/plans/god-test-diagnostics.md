# GOD TEST developer diagnostics

10 December 2026 · GOD-AUD-01, GOD-12-R2f/g, PT1h-R15

A developer should be able to open one saved case, find the first failure or the
most expensive interval and choose the smallest experiment that would distinguish
two plausible explanations. An agent needs the same evidence with stable codes and
a way to stop when the evidence is incomplete.

The [operating guide](../../tools/godtest/README.md#diagnose-a-saved-run) owns
commands and exit codes. The [audit and research](../research/god-test/2026-12-10-developer-diagnostics.md)
explain why these are the next investigations. The [GOD TEST plan](god-test.md)
owns benchmark acceptance, [stutter diagnostics](stutter-diagnostics.md) owns the live
recorder and [audit remediation](god-test-hardening.md) owns collection integrity.
The numbers below order work within those tracks. Only phase 1 ships in this revision.

## 1. Make retained evidence useful immediately

| Subphase | Implemented behavior | How to falsify it |
|---|---|---|
| 1.1 Evidence checks | Require explicit engine and frozen-source checks. Reject invalid exit records, unknown or regressing phase indices and inconsistent startup/loading durations. Read bounded hardware and watcher bytes against their receipts. | Delete both comparisons' identities, reverse a phase, substitute a short summary for a long event or truncate a stream. An eligible comparison must disappear. |
| 1.2 Investigation command | Read retained runs and local suite slots. Show actionable findings, exact evidence locations, an expandable HTML view and agent JSON. Original reports remain in place. | Forge a cached report, duplicate a slot or drop the last case. Still inspect unaffected local slots and flag the gap. |
| 1.3 FPS drops | Choose a callback budget, rank cumulative excess, retain the worst contiguous burst, flag repeating large hitches and show time-matched watcher trigger positions. | Test ideal 60/120/144 Hz, slow frames across chunk boundaries, continuous overload, and a watch trigger just outside the burst. |
| 1.4 CPU and rendering | Compare eight within-phase elapsed brackets, show absolute slow means, physics time per tick and supported local simulation misses. Reject false leaders on ties or missing contrast. | Keep total simulation pace at one while alternating slow and fast windows. Corrupt a split by one microsecond. |
| 1.5 Loading | Hash the closed event log. Separate Fly, Ready, pilot binding, the following callback, activity Ready draws and product work versus checkpoints when recorded. | Swap cycles, change an aircraft, overlap stages or alter the file. Preserve independent frame data. |
| 1.6 Host resources | Recompute process CPU, RSS and optional counter deltas. Distinguish system pressure from process use. Rebuild device sensors with availability counts. | Inject stale peaks, reset a counter, deny a sensor, or retain utilization-only data. Check HTML and JSON. |
| 1.7 Retained state | Look for persistent growth across complete post-load Home visits, excluding the warm-up cycle. | Insert a second Home, drop a cycle, hold a value steady or omit a sample. Suppress the lead. |
| 1.8 Vehicle failures | Preserve the first supported course failure with a bounded location, expected and observed evidence. A damaged stream takes precedence over an apparent physical failure. | Break a jump into two short segments, then corrupt the final digest. Only the intact stream can support a physical finding. |

These are offline investigations. They add one bounded hash after shutdown. No new
per-frame measurement runs in the simulator. Review the [fixture checks](../research/god-test/2026-12-10-developer-diagnostics.md#verification)
before changing the defaults.

## 2. Find expensive work in the simulator

Highest priority after the offline repairs. Run 2.1 and 2.2 first on the same
ground vehicle, route, backend and input history. Keep the 240 Hz simulation contract.

| Subphase | Experiment and integration | Evidence required before acting |
|---|---|---|
| 2.1 Ground tick breakdown | Add sampled spans around checkpoint creation, model integration, contacts, state publication and signal dispatch. Cross-reference the accepted tick in the course stream and compare a session-only replay against the full scene. | Per-tick p50/p95/max, iteration counts, contact count, allocations, sampled fraction and unchanged replay state. Separate inclusive and exclusive costs. |
| 2.2 Catch-up versus expensive ticks | Graph physics ticks per callback beside milliseconds per tick, simulation lag and longest recovery. Add a point for the first transition into saturation. | Distinguish higher cost per tick at stable tick count from extra work following a long render or wait. Never change integration frequency to improve a score. |
| 2.3 Observer cost | Alternate an unchanged control, frame history only, watch, process monitoring and targeted profiler runs. Test the historical periodic hitch by changing one observer cadence at a time. | Retain every attempt and the independent timing reference. The hitch must move with a changed cadence and return when restored before assigning ownership. |
| 2.4 Script and native hot paths | Use the existing script profile for self and inclusive times. For native code preserve build IDs, symbol availability, sampled stacks, thread IDs and profile duration. | Identify one repeatable stack on the affected route. A missing symbol or sparse sample is an explicit gap. |
| 2.5 Scheduler waits | Add an opt-in platform trace around an incident, with process/thread identity and dropped-event checks. | Distinguish running, runnable, blocked, sleeping and unknown time. A busy process alone cannot identify the main thread. |
| 2.6 Renderer sensitivity | Use the graphics ladder, fixed camera, cap, VSync and window size. Sweep internal scale, then a single layer with A–B–A restoration. | Verify actual internal and output dimensions, unchanged simulation pace and scene state. Reject a hidden dynamic-scale or viewport change. |
| 2.7 Pipeline spikes | Record before/after pipeline counters by kind on supported renderers around first gate, vehicle, crash effects and menu transitions. Repeat a warm pass. | Require renderer support, matching content and a localized counter change. Establish pass cost separately with a supported GPU profiler. |
| 2.8 Presentation and latency | Attach Windows presentation data by PID, swapchain and mapped time. Keep engine callbacks, draw progress, displayed cadence, dropped frames and available latency markers on distinct tracks. | Preserve missing columns and unmatched rows. Check a capped session, two swapchains, an overlay and unsupported APIs. A present call alone cannot establish display time. |

## 3. Explain loading, pressure and intermittent stalls

| Subphase | Experiment and integration | Evidence required before acting |
|---|---|---|
| 3.1 Asset loading | Extend the [existing loading transaction](home-to-flight-loading.md) with request, cache lookup, ready, blocking get, instantiate, attach, first draw and first accepted input spans. Include scene and resource IDs. | Keep overlapping spans as intervals. Show the longest blocking chain without summing parallel work. Check fallback and cancellation. |
| 3.2 Feedback gaps | Plot largest interval without a loading-screen update beside total duration and [visible progress](loading-screen-responsiveness.md). | A long responsive load and a shorter frozen load need different findings. Preserve reduced-motion, focus and progress settings. |
| 3.3 Activity startup | Break the current Ready interval into world creation, resource preparation, pilot binding, each of the two observed draws and Continue handling. | Reproduce on Bisonte, Nitro, drone and blimp. Mark headless draw evidence unavailable. |
| 3.4 Cache and storage | Stratify first launch, first vehicle, warm repeat and vehicle switch. Add bytes read, page faults and worker queue depth where available. | Record cache policy, volume, concurrency and missing counters. Keep private disposable profiles. Never clear a player's caches. |
| 3.5 Leaks and churn | Link a Home-growth lead to an object census and retained-resource diff. Track allocation bursts separately from persistent growth and high-water marks. | Require steady-state controls, an intentional retained object and a cache that reaches a plateau. Keep process RSS, engine bytes and device memory independent. |
| 3.6 Audio interference | Correlate audio pump lateness, starvation, queue depth and device changes with callback hitches. Route a reproduction to the existing audio bench. | Compare normal output, muted processing and Dummy audio as distinct workloads. Verify device, buffer, sample rate and backend. |
| 3.7 Long-run degradation | Mark route-matched windows in the soak test. Compare early, middle and late cost with clock, temperature, power and memory coverage. | Flag drift and missing sensors separately. Require a repeat under controlled cooling or power conditions before attributing throttling. |
| 3.8 Incident capture | Reuse the watcher ring and Perfetto exporters. Preserve the lead-up, recovery, event names, original files and their hashes. | Bound file count, bytes and capture duration. Require repeated clock anchors with uncertainty before aligning host and engine. Refuse time joins across epochs or suspend. |

## 4. Save developer and agent time

| Subphase | Proposed capability | Acceptance example |
|---|---|---|
| 4.1 Reliable UI fuzzing | Return route, scope and frame atomically from the bridge. Record refusals as attempts. Verify cumulative errors against retained log rows. | A Home → flight action labels the new route correctly. A refused click receives no hitch credit. A flooded log produces an incomplete result. |
| 4.2 Stateful discovery | Extend seeded monkey tests with legal transitions, a visited-edge map and explicit invariants from the [scenario catalog](god-test-scenario-catalog.json). | Pause → Settings → Audio → Cancel → Resume restores settings, focus and control. Save a minimal missing-edge list. |
| 4.3 Failure reduction | Remove action subsequences in fresh sessions while preserving the same first failure code, route, invariant and setup. Cap attempts and time. | Save the original and shortest confirmed replay. A different exception or timeout cannot count as reproduction. |
| 4.4 Bug packet | Package the failing step, normalized stack, frame range, build identity, manifest, before/after state diff and minimal replay for local review. | Redact home paths, identifiers and unrelated logs. Retain original hashes. No external submission or automatic issue creation. |
| 4.5 Agent query | Expose a read-only query over the same diagnosis model through the existing debug integration. Add case, code, phase, count, byte limit and pagination. | CLI and agent return identical evidence references. Treat all captured strings as data. No generated shell text is executed. |
| 4.6 Retry history | Give attempts distinct IDs and group failures by stable code, vehicle, phase and first relevant stack frame. | A passing retry preserves the original failure and records intermittency. Infrastructure errors never become simulated crashes. |
| 4.7 Regression decision | Extend matched comparisons with randomized, interleaved repeated pairs. Predeclare warm-up, effect threshold, uncertainty and stop rule. | Return inconclusive for drift, failed workloads, inadequate pairs or an unqualified flight path. Show both paired effects and attempt coverage. |
| 4.8 Revision search | Use a separate worktree and a fixed external test oracle for a reproducible bug or a qualified performance regression. | Return 0 for known good, 1 for the same confirmed failure and 125 for untestable revisions. Never forward raw runner exit codes to Git. |

## Release sequence

1. Check the offline fixture pack and input preservation on each supported OS.
2. Qualify observer overhead before adding always-on counters. Prefer a bounded targeted rerun when cost is measurable.
3. Validate process, renderer, adapter and clock identity per platform. Enable only the proven channels.
4. Exercise the same contracts through CLI, HTML and agent queries. Review incomplete, retry and interruption paths before unattended use.

A feature can ship independently when its negative controls hold. Hardware performance claims
still require the target-machine protocol. Preserve the original outcome even when the next
investigation finds a different underlying cause.
