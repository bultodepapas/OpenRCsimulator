# Developer diagnostics review · 10 December 2026

## Where I would spend the first profiling session

Start with **one car on Uranio**. Run the same route and backend in a session-only
test and in the full application. Record tick cost, contact count and solver iterations.
If the session alone reproduces the slowdown, profile integration and contacts. If the
gap appears only in the full scene, investigate checkpoint copies, observers, telemetry,
signal handling and other work inside the physics bracket. Preserve the inputs and the
fixed 240 Hz step.

I recalculated the [3 December fleet CSV](2026-12-03-three-host-maneuvers.csv).
Of 45 selected rows, 44 have valid case data. The table filters to those rows and
two maneuvers. It excludes the ineligible Megatron Turbo Lumber circuit. The first
four measurements give each eligible vehicle equal weight by taking the median
of its row statistic. The last two columns sum counts. These are historical
observations on the original configurations.

| Host and maneuver | Vehicles | Callback FPS | Sim / wall | Physics ms | Render ms | 12 ticks / attributed | Over 100 ms / all |
|---|---:|---:|---:|---:|---:|---:|---:|
| Megatron · drive | 2 | 3.28 | 0.175 | 255.98 | 5.46 | 185 / 185 | 187 / 187 |
| Uranio · drive | 2 | 5.57 | 0.274 | 183.12 | 2.64 | 185 / 185 | 175 / 187 |
| ANGEL · drive | 2 | 6.98 | 0.347 | 148.25 | 2.02 | 185 / 185 | 154 / 187 |
| Megatron · circuit | 9 | 13.29 | 0.664 | 29.74 | 39.46 | 9,738 / 9,925 | 839 / 9,934 |
| Uranio · circuit | 10 | 59.97 | 1.000 | 5.91 | 1.40 | 0 / 31,876 | 0 / 31,886 |
| ANGEL · circuit | 10 | 41.35 | 1.000 | 7.07 | 14.27 | 0 / 21,230 | 0 / 21,240 |

Three practical consequences follow.

- All **555 of 555** attributed drive intervals reached 12 ticks. The physics
  bracket is large on all three hosts. The split includes callbacks and other
  elapsed time. It cannot identify one expensive function. This is a stronger
  starting point than tuning car graphics indiscriminately.
- The [original interval investigation](2026-12-03-three-host-frame-times.md)
  found 34 Uranio circuit intervals over 33.333 ms and an approximately 5.05 s
  pattern including multiples. Compare observer cadences with one change per run.
  The new detector tests regular consecutive onset gaps within one phase.
  It does not reconstruct missing multiples or fit a period from the aggregate CSV.
- On ANGEL, a circuit median of 41.35 callback FPS coexisted with real-time
  simulation. Test internal render scale at fixed output before considering the
  physics step. Megatron needs both costs investigated. For loading, the earlier
  26.20 s Nitro example included 15.38 s between Ready and observing the Ready
  screen. Preserve that interval separately from the initial load.

## Inventory and integration

Reviewed branch parent [4caf62e](https://github.com/bultodepapas/OpenRCsimulator/commit/4caf62e65840d8c5c4644f481eae40e96a24557e).
Compared the shared tooling with [main at 330d3a6](https://github.com/bultodepapas/OpenRCsimulator/commit/330d3a6816db0d54f6eb77fe35c2cac57c2be7ed).
Between the audit base and that main snapshot the scoped GOD TEST change was a
test fixture. Three parallel reviews covered CPU and loading, GPU and frame
timing, and failure diagnosis for developers and agents. A separate pass
challenged the combined analyzer with artificial boundaries and ideal clocks.

| Existing tool | What to keep | Connection or remaining gap |
|---|---|---|
| [GOD TEST](../../../tools/godtest/README.md) and [tour](../../../tools/godtest/PERFORMANCE_TOUR.md) | Repeatable routes, rendered eligibility, simulation windows, CPU/GPU observers and independent tour validation | New read-only diagnosis rebuilds the child evidence, reports issues and ranks investigative leads. Tour acceptance stays with the tour reducer. |
| [Frame watch and snapshots](../../../tools/debug/README.md#automatic-session-watch-pt1h-r15-s2) | Pre-trigger history, relative stutter, sustained overload, stalls, drops and freezes | Link the worst burst to watcher trigger positions using matching phase and engine time. Existing watcher thresholds remain separate. |
| [Frame splits](../../../app/render/frame_phases.gd) and [phase CLI](../../../tools/godtest/frame_phases.py) | Eight mutually exclusive wall brackets including engine waits | Preserve elapsed costs even when all frames are slow. Report a contrast only with a supported comparison group. |
| [CPU per simulation second](../../../research/performance/app_cpu_per_sim.py) and [process samples](../../../tools/godot/resource_samples.py) | Linux thread context, process CPU, RSS, optional I/O and pressure counters | Rebuild checkable counters. Add sampled scheduler and named native stack evidence in phase 2. |
| [Render and ablation commands](../../../tools/debug/README.md) and [graphics ladder](../../../research/performance/graphics_ladder/README.md) | Cost sensitivity by layer or option, reversible A–B–A experiments | Next check for a render bracket. Physical presentation and device ownership require additional telemetry. |
| [Loading probe](../../../research/performance/loading_probe.gd), [AppRoot](../../../app/app_root.gd) and [driver](../../../app/debug/godtest_driver.gd) | Existing Ready, checkpoint, interaction and draw observations | Reuse event payloads and verify their hash. Per-asset blocking, wait ownership and actual first visible feedback remain separate investigations. |
| [Bridge diagnostics](../../../tools/debug/README.md) | BugIt, replay, rewind, seeded monkey, crawl, logs, object diffs, breakpoints, smoke and soak | Link a failing phase to a narrow replay. UI transition coverage, shrinking and failure-preserving retries are priorities. |
| [Perfetto export](../../../tools/godot/perfetto_export.py) and [snapshot export](../../../tools/debug/frame_capture.py) | Trace conversion for their supported formats | Keep each artifact's clock. Scenario streams need a distinct adapter. No automatic external trace upload. |
| [Audio bench and probes](../../../tools/audio/README.md) | Bus tests, gameplay captures and device-independent probes | Match pump deadlines and audio configuration to a reproduced hitch in a separate experiment. |

## Defects and evidence boundaries

The [initial audit](2026-12-06-code-audit.md) and [second audit](2026-12-07-deep-code-audit.md)
remain historical records. These corrections address specific reproductions.
They do not close every gate of GOD-AUD-01.

| Reproduction | Change and remaining scope |
|---|---|
| GDT-01 · both cases lack engine or source proof, or exit code is Boolean false | Require explicit clean source and engine flags, empty change lists, nonempty SHA-256 identities and integer zero. Old inputs lacking those receipts are ineligible. This verifies the recorded contract, without rebuilding the executable. |
| GDT-02 · stream revisits an earlier phase or uses an unknown index | Invalidate the report and comparison. Diagnosis separately withholds phases containing endpoints outside their event bounds, including possible focus waits. Full per-cycle state-machine validation remains open. |
| GDT-03 · failed or inconsistent startup claims a short time | Reconcile event clocks and verified endpoints, require a complete rendered screen and preserve unavailable status. Keep stage work, checkpoint waits and post-Ready callbacks distinct. |
| GDT-09 · standalone phase analysis accepts an interrupted file | CLI now requires the scenario receipt and full stream checks. Loose Python fixtures carry an explicit unverified status. Zero contrast or a tie yields no unique leader. |
| Stale CPU peak, thread or I/O summary contradicts raw rows | Recompute from adjacent samples with field availability and reset handling. A peak above 100% can be valid for a multithreaded process. |
| A null temperature summary can crash tour HTML, a fabricated peak can survive | Rebuild optional sensors from available polls, show denominator and tolerate older utilization-only evidence. Whole-device load can include other processes. |
| An invalid line hides the useful location, or later receipt damage defeats an early course assertion | Bound the read, preserve safe location and last accepted context, and publish a physical finding only after the file passes its independent checks. |
| An exact 60 Hz signal quantized to microseconds appears to miss 400 of 600 budgets | Round the comparison boundary up to one microsecond. Tests exercise 60, 120 and 144 Hz. Preserve precise excess for actual misses. |
| A valid digest can accompany an oversized hardware payload or a nonregular stream | Check kind and size before opening. Hash and parse the same retained monitoring bytes. |

Two live issues remain **source-review leads**. In [debugctl](../../../tools/debug/debugctl.py)
a UI transition can associate the current scope with a previously polled route,
and a refused action can enter the hitch attribution window. A bounded
[debug log](../../../app/debug/debug_log.gd) can also evict an earlier error during
a very noisy step. Pair route and scope in the same response, and reconcile
cumulative counters against the cursor and retained records. Test these on the
real bridge before claiming a fix.

## External research translated into design choices

The links below are primary references consulted on 10 December 2026.
They guide experiments. API support and overhead must be checked on the project's
pinned engine, renderer and target platform.

| Source | What matters in OpenRC |
|---|---|
| [Godot profiler](https://docs.godotengine.org/en/stable/tutorials/scripting/debug/the_profiler.html) and [Visual Profiler](https://docs.godotengine.org/en/stable/tutorials/scripting/debug/debugger_panel.html) | The rendering CPU track omits script and physics work. Use targeted script or engine sampling in a separate reproduction. |
| [RenderingServer](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html) and [Performance](https://docs.godotengine.org/en/stable/classes/class_performance.html) | Viewport measurement is opt-in. Some monitors depend on debug builds. A zero without capability evidence can mean unavailable. |
| [Godot pipeline compilation](https://docs.godotengine.org/en/stable/tutorials/performance/pipeline_compilations.html) and [ResourceLoader](https://docs.godotengine.org/en/stable/classes/class_resourceloader.html) | Check first-use versus warm behavior. A threaded resource retrieval can still wait synchronously. Time request, ready and get separately. |
| [Unreal Timing Insights](https://dev.epicgames.com/documentation/en-us/unreal-engine/timing-insights-in-unreal-engine) and [Playwright Trace Viewer](https://playwright.dev/docs/trace-viewer) | Select a time window or action first, then inspect related activity, evidence and the first error. Carry phase IDs and evidence positions through CLI, HTML and JSON. |
| [Perfetto scheduler data](https://perfetto.dev/docs/data-sources/cpu-scheduling) and [trace import](https://perfetto.dev/docs/getting-started/other-formats) | Distinguish scheduling delay from executed CPU work. Keep concurrent work on separate tracks and map clocks explicitly. |
| [PresentMon CSV](https://github.com/GameTechDev/PresentMon/blob/main/README-ConsoleApplication.md) and [runtime caveats](https://github.com/GameTechDev/PresentMon#analyzing-opengl-and-vulkan-applications) | Collect optional Windows presentation evidence with PID and swapchain identity. Preserve unavailable display times and runtime limitations. |
| [WPR](https://learn.microsoft.com/en-us/windows-hardware/test/wpt/windows-performance-recorder), [Metal](https://developer.apple.com/documentation/xcode/analyzing-the-performance-of-your-metal-app), [Nsight Systems](https://docs.nvidia.com/nsight-systems/UserGuide/index.html), [Radeon GPU Profiler](https://gpuopen.com/manuals/rgp_manual/) | Choose one compatible deeper trace for the reproduced problem. Check vendor, OS, renderer and driver first. No mandatory profiler dependency. |
| [Hypothesis stateful testing](https://hypothesis.readthedocs.io/en/latest/stateful.html), [libFuzzer](https://llvm.org/docs/LibFuzzer.html) and [Playwright retries](https://playwright.dev/docs/test-retries) | Explore legal action sequences, reduce a reproduction while preserving the same failure and retain pass-after-failure history. |
| [Google Benchmark](https://github.com/google/benchmark/blob/main/docs/user_guide.md) and [git bisect](https://git-scm.com/docs/git-bisect.html) | Interleave repeated trials, separate warm-up and never call an unsupported revision bad because its runner exited nonzero. |

## Verification

Python 3.12.16 on Linux. From the repository root, 334 GOD TEST tests and
31 watcher tests passed. These are portable software checks. They cover generated
streams, damaged receipts, process and device fixtures, loading stages, the
standalone phase command, course evidence, suite slots, HTML escaping and CLI boundaries.

```sh
python3 -B -m unittest discover -s tools/godtest -p 'test_*.py'
python3 -B -m unittest discover -s tools/debug -p 'test_frame_watch.py'
```

[Example HTML](2026-12-10-example/diagnosis.html) · [Agent JSON](2026-12-10-example/diagnosis.json).
The example is synthetic. Eight 50 ms intervals appear among 760 intervals of
10 ms each. Mean callback rate is 96 FPS. At 60 FPS the overrun totals 266.67 ms.
All seven gaps between the eight large onsets are one second. The largest
bracket increase is 40 ms of elapsed render time. The fixture deliberately supplies
no GPU sensors. A DOM check verified the two expanded findings, table, JSON link
and equality of embedded case details with the saved JSON.

Recreate it in a fresh destination with the [fixture generator](../../../tools/godtest/test_diagnose.py).

```sh
PYTHONPATH=tools/godtest python3 -B - <<'PY'
from pathlib import Path
from tempfile import TemporaryDirectory
from test_diagnose import synthetic_case
import godtest
with TemporaryDirectory() as folder:
    path = Path(folder) / "synthetic-periodic-hitches"
    synthetic_case(path)
    raise SystemExit(godtest.main(["diagnose", str(path), "--out", "tmp/godtest/diagnosis-example-01"]))
PY
```

There was no new Godot run, native profile, physical display or target-machine
capture in this review. Observer overhead, real-world sensitivity and false alarm
rates remain unqualified. The HTML was checked structurally. A browser layout
check could not run because the installed Chromium launcher lacked its executable.
The branch's 32-part phased diagnostics plan was not adopted; follow-up experiments are scheduled through the [robustness plan](../../plans/god-test-robustness.md).
