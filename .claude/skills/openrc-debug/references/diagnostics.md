# Select the diagnostic

Read only the row relevant to the observed symptom. The linked guide owns the
command options and evidence format; retain original observations before changing
configuration.

| Symptom or question | Read |
| --- | --- |
| Intermittent session stutter or freeze | [Continuous frame watch](../../../../tools/debug/README.md#automatic-session-watch-pt1h-r15-s2) |
| Slow frames or loading episodes | [Frame capture and attribution limits](../../../../tools/debug/README.md#frame-pacing-and-stutter-captures-pt1h-r15) |
| GPU observations, ablation or rewind | [GPU cost and rewind](../../../../tools/debug/README.md#gpu-cost-and-rewind-pt1h-r9) |
| Hot script, leak, watchpoint or seeded UI fuzz | [Profiling and bug diagnostics](../../../../tools/debug/README.md#hunting-stutter-leaks-and-bugs-pt1h-r8) |
| Force overlay or exact bug state | [Flight gizmos and BugIt](../../../../tools/debug/README.md#flight-gizmos-and-bugit-pt1h-r10) |

Treat frame events and ablation deltas as observations. Root GPU readings can have
unverified freshness, zero can mean unavailable, and separate SubViewport readings
can be stale. A diagnosis needs an appropriate controlled comparison; do not call
correlated events proven causes. Native target performance needs the production
path on the measured hardware. Preserve the recording/replay contract when a bug
report needs flight equivalence rather than an inspection snapshot.
