# RCV-46 · Native truck dynamics, 16 December 2026

The [plan](../../../plans/rc-native-dynamics.md) covers both trucks. The old
installation could already run the C++ force evaluator and prepared geometry.
The new library also integrates the body for both trucks and advances the
MONSTER CAR 2 engine, clutch and fuel. Both builds ran at 240 Hz.

## Execution and correctness

Uranio ran Linux x86_64 with GCC 13.3.0. Ángela ran macOS ARM64 with Apple
Clang on an M1. Each used a focused source project with the pinned Godot
`4.8.beta2.official.cafc17a19` editor, a host-only release extension and the
checked headless runner. The [build guide](../../../../research/rc-monster-truck/native/README.md)
describes installation and the required execution marker.

Both machines passed the load and float64 smoke, 16,422 evaluator checks,
33,570 geometry checks and 164 [integration checks](../../../../app/tests/test_rcv_native_steps.gd).
The last group counts actual C++ operations in live sessions and exercises
reference selection, rejected stages, rollback, replay, wet transitions and
engine edge cases. Both passed the 180-tick vehicle comparison, session,
damage, recovery and nitro regressions and four unchanged aircraft goldens.
Early fixtures used the wrong project clock or lacked some assets. The results
above use the corrected clock and required dependencies. A fresh M1 import
without the extension passed 183 Bisonte and 41 nitro session checks. The
native integration probe skipped, as expected. CI requires its pass marker.

The [session probe](../../../../research/rc-monster-truck/native/session_observations.gd)
ran each truck at `track_technical`, `track_rollers` and `lake_shore`.
All six candidates restored their own checkpoint on both platforms. On M1
all six matched the baseline fingerprints for state, telemetry, damage,
events, controls and 481 recorded samples per case. The original M1 Bisonte
roller run lost one unit in the last place of braking distance through JSON.
A diagnostic baseline continued past that failure solely to compare traces.
The candidate preserves exact event measurements and passed the strict probe.
These checks establish same-build restoration and within-platform comparisons.

## M1 whole-session cost

Three alternating before/after rounds used the same headless editor and
60 warmup ticks per run. The baseline uses the ground sources through
`8b2868d44`. The [Bisonte probe](../../../../research/rc-monster-truck/performance-r2/bench_active_session.gd)
measured 480 straight-drive ticks per run. The [nitro probe](../../../../research/rc-monster-truck/monster-car-2/rcv37/bench_session.gd)
measured 960 mixed-control ticks. The table reports the median of three run
means, the median of three p95s and the largest individual tick, in ms.

| Truck | Mean before → after | Reduction | p95 before → after | Maximum before → after |
| --- | --- | --- | --- | --- |
| Bisonte MT8 | 1.248 → 1.092 | 12.5% | 1.327 → 1.166 | 1.854 → 1.817 |
| MONSTER CAR 2 | 1.708 → 1.537 | 10.0% | 2.150 → 1.946 | 2.922 → 2.714 |

All twelve trajectory hashes matched their respective vehicle baseline.
Nitro also passed checkpoint, official and trace replay in each run. No timed
tick exceeded 1/240 s. Both means remain above 500 µs. On every nitro run,
754 of 960 measured ticks reported the 128-sweep friction limit. Bisonte
peaked at 59. The limit was unchanged and reaching it does not establish
convergence. The [summary](summary.json) retains individual rounds and
hashes for the scripts, native builds and trajectories.

## Open gates

DEVIL lacked the pinned MSVC and Windows SDK. Windows execution, the paired
Windows/Linux install, exported builds, macOS distribution signing and full CI
remain open. The generic macOS export still uses the reference. These timings
exclude rendering and recording. Rendered pacing, physical calibration and
driver acceptance require separate tests.
