# NK-10 — the cost ledger: kernel method timers, the GDScript ledger and the first rows

2026-12-03. Windows 11 x86_64 (Ryzen 9 5900X, a shared desktop with other sessions active), pinned Godot 4.8-beta2,
MinGW-w64 GCC 15.2.0, the [NK-4](../NK-4/README.md) build route and its nineteen installer gates.
Plan: [NK-10](../../../plans/native-kernel-roadmap.md#nk-10--cost-ledger).

These are scoped observations on the Windows workstation: headless detached sessions, one run per setting. They are
not rows of the Gate P host and decide nothing about Gate P.

## Why

The kernel timed only the stage, and its paired trajectory timing measures the research adapter. Nothing separated
kernel work from crossings, callbacks and GDScript on the production tick, so no later batch could be priced
([admission rule 1](../../../plans/native-kernel-roadmap.md#admission-rule)).

## Change

- **Kernel.** [`nk_method_timing.hpp`](../../../../research/native-kernel/src/nk_method_timing.hpp) times 63 bound
  methods of the tick, published-endpoint, frame-audio, frame-render and statistics paths. Each row holds calls,
  total and maximum time, time inside GDScript callbacks, time inside engine property reads, and time of timed
  methods re-entered from those. `reset_method_stats(enabled)` and `method_stats()` are bound without an ABI change;
  `NativeStage` forwards both and does nothing with an older library. Timing is off by default.
- **Timed methods bind through a wrapper.** The first candidate opened a scope inside each method body. With timing
  off it slowed the research adapter's runway stage from 26.3 to 28.8 µs per tick (+9.8%): the translation unit is
  at GCC's `inline-unit-growth` cap (678 refused inlinings at base), and the added code pushed `wing_polar_sample`,
  `q_rotate3`, `prop_torque`, `air_compute` and the RK lambda out of line. The final candidate keeps the bodies free
  of timing code and binds each method through a template wrapper. `integrate_tick` alone carries bracket lines
  around its callbacks and engine reads.
- **Clock.** MinGW's `steady_clock` resolves 1 µs (32.6 ns per read). The timer reads `QueryPerformanceCounter` on
  Windows: 100 ns resolution, 16.8 ns per read.
- **GDScript.** The [ledger tool](../../../../research/native-kernel/ledger/README.md) instruments a disposable copy
  of `app/`: 100 buckets in 22 files, exclusive and inclusive time per bucket, a partition that sums exactly to the
  ledger's exclusive time, and three closure checks. The repository's `app/` is never instrumented.

## Evidence

### Qualification of the candidate library

Source `69e0b56c…`, library `70782f86…` (the hash depends on the build directory: godot-cpp compiles absolute
`__FILE__` paths into the library).

- Nineteen installer gates accepted in 291 s; the mutant fails `negative_control` as required (112,456 of 140,771
  identical).
- All 47 `test_native_*` scripts pass, with the same skip lines as the base library at `7b41062c2`.
- [`test_native_method_stats.gd`](../../../../app/tests/test_native_method_stats.gd) passes with `--require-native`:
  sessions with timing on and off are byte-identical every tick (tick, state, previous, continuous, aux, modes,
  loads, fault) on the glow Stik, the Corsair and the finite-pack electric; row invariants and reset behaviour hold.
- Every ledger row below reproduced the pristine fingerprint with timing on, with kernel timers off and with all
  timing off, on the native backend with equal native call counts.

Not run: Linux, macOS, and the CI jobs.

### The instrument's cost

Kernel timing off, alternating runs against the base library at `7b41062c2`:

| Measure | Base | Candidate | Difference |
| --- | --- | --- | --- |
| Research adapter, runway stage, µs/tick (5 runs, median) | 26.13–26.28 (26.20) | 26.50–26.91 (26.69) | +0.49 µs; ranges do not overlap |
| Research adapter, trim stage, µs/tick (5 runs, median) | 11.20–11.27 (11.24) | 11.47–11.88 (11.71) | +0.46 µs; ranges do not overlap |
| Production session, whole tick median, six cases (3 runs) | 117–248 | 116–247 | within ±1 µs in every case |

The 0.5 µs is code placement, not inlining (established later the same day). Base and candidate make the same
10,270 inlining decisions in the law headers and the stage call tree compiles to the same bytes apart from register
names. The PE linker orders `.text$*` sections by name, so the new kernel methods move the laws to other cache-line
and page offsets. Research stage time over three or four alternating runs per option, runway / trim, µs per tick:
base 26.16 / 11.20; candidate 26.57 / 11.58; a flattened, 64-byte-aligned `stage_evaluate` 27.11 / 11.32; the stage
in its own translation unit 26.77 / 11.40; `--param=inline-unit-growth=1000` 26.56 / 11.57; `-falign-functions=64`
26.37 / 11.49; both flags 26.46 / 11.49, and 27.17 / 11.48 once unrelated methods were added. No option removes the
shift. The unit-growth parameter is pinned ([guide](../../../../research/native-kernel/README.md#build-verify-negative-control))
because it alone stops the re-inlining that cost the first candidate 9.8%. The shift is 0.12 ms per second of
flight, and an A/B through a switch on one binary does not see it.

Kernel timers on cost between −0.6 and 3.6 µs per tick in the seven rows, which single runs cannot resolve.
The GDScript ledger is the heavy part: its wrappers add 15–19 µs and its clock reads 29–41 µs per tick to
`Simulation.step`, 64–80 µs per whole tick. GDScript lines below therefore carry instrument cost and are upper
bounds; kernel lines are measured.

### First rows

Microseconds per tick, 14,400 ticks after 2,400 of warm-up. The pristine columns come from the uninstrumented app;
the others from the instrumented run of the same case. The [reduced rows](rows/) hold every bucket and method.

| Row | Pristine tick p50 | Gate P statistic, pristine tick | `integrate_tick` self | Configuration and weather guards, kernel | All kernel time | Callbacks inside `integrate_tick` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| [Corsair, trim](rows/f4u-corsair-250-trim.md) | 171 | 231.8 | 27.7 | 17.3 | 50.3 | 51.0 |
| [Corsair, runway](rows/f4u-corsair-250-runway.md) | 251 | 255.9 | 35.2 | 17.8 | 61.2 | 127.5 |
| [Ugly Stik 60, trim](rows/jensen-das-ugly-stik-60-trim.md) | 117 | 121.0 | 12.0 | 13.6 | 29.9 | 24.2 |
| [Ugly Stik 60, runway](rows/jensen-das-ugly-stik-60-runway.md) | 134 | 138.0 | 26.5 | 13.7 | 46.4 | 24.4 |
| [Electric Stik 6S, pack, trim](rows/stik-electric-6s-trim.md) | 154 | 157.4 | 16.7 | 15.0 | 36.1 | 57.9 |
| [Avanti, trim](rows/sebart-avanti-s-a200-p100rx-trim.md) | 143 | 147.5 | 15.4 | 17.0 | 37.5 | 41.3 |
| [Glow Stik 61FX, trim](rows/stik-glow-61fx-2t-trim.md) | 175 | 178.9 | 40.7 | 16.5 | 62.3 | 53.8 |

The Gate P statistic is the p95 of consecutive 120-tick means. The callback column is the kernel's own measure of
time spent in GDScript it called; that GDScript ran instrumented, so the figure is an upper bound.

Closure: the partition sums exactly in every row; the ledger root differs from the independent stopwatch by 0.9–1.9%;
4.3–4.4 µs per tick (1.3–2.3%) of the whole tick is uncovered; no flag was raised.

### Exact callbacks

Added later the same day. `session_probe.gd --kernel-timing=on` switches the kernel timers on in the uninstrumented
app, so the kernel's own rows split a pristine tick. Fingerprints are identical with the timers on and off in all
seven rows. Library `eed68170…`, built before the inlining pin; one run per row under the host lock.

| Row | Kernel self | Engine reads | GDScript inside `integrate_tick` callbacks (instrumented bound above) | Rest of the tick |
| --- | ---: | ---: | ---: | ---: |
| Corsair, trim | 52.5 | 1.55 | 43.2 (51.0) | 97.3 |
| Corsair, runway | 65.5 | 1.72 | 114.0 (127.5) | 99.9 |
| Ugly Stik 60, trim | 28.7 | 1.30 | 15.5 (24.2) | 76.7 |
| Ugly Stik 60, runway | 45.5 | 1.36 | 15.7 (24.4) | 76.0 |
| Electric Stik 6S, pack, trim | 34.2 | 1.32 | 44.2 (57.9) | 78.9 |
| Avanti, trim | 37.1 | 1.47 | 33.2 (41.3) | 81.2 |
| Glow Stik 61FX, trim | 62.9 | 1.48 | 41.3 (53.8) | 81.6 |

The callbacks cost 8–14 µs less than the instrumented bound. The rest, 76–100 µs, is GDScript outside the kernel
plus marshalling. Another session's Godot import ran beside the Corsair trim row, so its tails are not clean. The
timers' own cost is not resolved: single runs differ by −3.5 to +10 µs per tick with the timers on.

### Admission rule 4 on this workstation

[`switch_ab.py`](../../../../research/native-kernel/ledger/README.md#admission-rule-4-switch-ab-harness) flies one
process and alternates a session switch in blocks of 450 ticks, 16 blocks per arm, and requires one fingerprint
across the alternating, all-on and all-off flights.

| Check | Regime | Median block delta, µs per tick | Verdict |
| --- | --- | ---: | --- |
| `native_terminal_quiet_enabled` off | Corsair, runway | +69.0 (MAD 1.0) | Pass, 16 of 16 blocks |
| `native_clear_contact_enabled` off | Corsair, trim | +11.5 (MAD 1.5) | Pass, 16 of 16 |
| `native_clear_contact_enabled` off | Ugly Stik, trim | +3.0, exactly 3 × MAD | Pass, 16 of 16 |
| Null switch (both arms equal), seven regimes | | | Fail in all seven, at most 8 of 16 blocks |

Three times the null MAD, the smallest delta the rule can accept here, is 1.0 µs (Ugly Stik runway), 1.5 (glow and
Avanti trim), 3.0 (Corsair runway, Ugly Stik trim, electric trim) and 4.5 (Corsair trim). Rule 5 cannot be judged
yet: the switches count answers but not eligible calls.

### Linux host rows, 3 December

`main` at `45ed897d5` (with NK-11d, before the batch of `0ffb1f09c`) was built and qualified on two Linux hosts with
the locked compiler, Debian 13's `g++-13` 13.3.0 exposed through a session-local `PATH`. Both receipts show the
Windows source digest `138957cc…`, the lock `f84581d9…` and effective flags equal to the lock, the inlining
parameter included. These are the first Linux builds under the pinned flags; CI has not run.

**Uranio** (Ryzen 5 5500, guest with six logical CPUs, otherwise idle, under its thermal guard): 19 gates accepted
with the mutant refused (112,466 of 140,771 identical), the library installed, the installed checks and all 47
`test_native_*.gd` pass with the four known skip lines. Pristine probe with the kernel timers, 2,400 warm-up and
14,400 sample ticks, one run per row, µs per tick:

| Row | p50 / p95 / p99 | Gate P statistic | Kernel self | Callbacks in `integrate_tick` | Rest |
| --- | --- | ---: | ---: | ---: | ---: |
| Ugly Stik 60, trim | 116 / 126 / 158 | 123.4 | 28.1 | 14.6 | 74.2 |
| Ugly Stik 60, runway | 127 / 137 / 158 | 131.8 | 38.0 | 15.2 | 73.9 |
| Avanti, trim | 140 / 148 / 151 | 142.5 | 36.1 | 29.5 | 73.8 |
| Avanti, runway | 148 / 157 / 162 | 150.0 | 42.1 | 30.0 | 75.6 |
| Electric Stik 6S, finite pack, trim | 151 / 159 / 162 | 152.6 | 34.6 | 39.5 | 76.2 |
| Electric Stik 6S, finite pack, runway | 161 / 177 / 235 | 173.7 | 49.3 | 40.7 | 72.9 |
| Corsair, trim | 160 / 178 / 331 | 192.7 | 44.5 | 33.8 | 85.9 |
| Corsair, runway | 166 / 181 / 236 | 178.1 | 50.8 | 31.3 | 85.2 |
| Glow Stik 61FX, trim | 172 / 188 / 244 | 185.0 | 57.5 | 39.0 | 77.5 |
| Glow Stik 61FX, runway | 233 / 253 / 317 | 245.7 | 67.2 | 94.2 | 73.8 |

The Gate P statistic is the p95 of 120-tick batch averages; every row is under half of the 500 µs target on this
host. Fingerprints are identical with the timers on and off. The glow Stik's 94.2 µs of callbacks on the runway is
the largest bucket of any row: a runway start leaves the glow engine off, the steady finish answer (NK-6n)
excludes engine-off ticks, and `GlowFlight.finish` then runs in GDScript on every tick, 53 µs more than in trim.
The kernel answered 0 of 14,400 runway finishes against 14,400 of 14,400 in trim. A native answer for the resting
engine is in work (NK-11g). Instrumented ledger rows for the runway and maneuver regimes put the remaining
callbacks at the post-tick contact step, 17–29 µs, and the plans, 8–14 µs. Per tick this host is at parity with the Windows
workstation: kernel self 28–67 µs against 29–66, the rest 73–86 against 76–100.

Rule 4 on uranio, 16 blocks per arm, one fingerprint across the three flights:

| Check | Median block delta, µs per tick | Verdict | Windows |
| --- | ---: | --- | ---: |
| `native_tight_reach_enabled` off, Corsair runway | +67.5 (MAD 0.5), tick 169 to 236 | Pass, 16 of 16 | +71.25 |
| `native_tight_reach_enabled` off, P-51 runway | +63.0 (MAD 0.0), tick 168 to 231 | Pass, 16 of 16 | +68.0 |
| `native_clear_contact_enabled` off, Corsair trim | +12.0 (MAD 0.0) | Pass, 16 of 16 | +11.5 |
| Null switch, three regimes, two runs each | 0.0 | Fail in all six | |

Three times the null MAD is 1.0–3.0 µs there, so uranio resolves at least as finely as the workstation.
`trajectory.gd` gives 18.4 µs (runway) and 9.9 µs (trim) of research stage time per tick against 26.7 and 11.5 on
Windows.

One rendered performance tour on the native backend (Forward+ Vulkan on the RTX 3060 Ti, 1920×1080 borderless,
application cap 60 FPS, one repeat) held 60.0 FPS on the Ugly Stik, Avanti and Corsair with 1% lows of 51.4, 49.3
and 49.5 FPS and 1.4–1.7 ms of physics per frame of four ticks. That equals the
[2 December tour](../../god-test/2026-12-02-uranio-tour.md) within run-to-run spread. The tool marks the run
not qualified because GPU utilization sampling is partial.

**Megatron** (i5-10500, UHD 630, shared with video surveillance and other guests): the build matches the lock and all
19 gates are accepted, the mutant under a 50% CPU quota. Nothing was installed, tested or timed: at midday the CPU
package reached 78–81 °C with the benchmark guest stopped, the 84 °C guard stopped the guest three times, and a
78 °C limit left no window for a 30-second run. The low-end host has no native rows yet.

## What the rows say

1. **Native code is a quarter to a third of the tick.** All kernel time is 23–36% of the pristine tick, and the
   integration itself 10–23%. The rest is GDScript and crossings.
2. **The two guards cost as much as the laws on a light aircraft.** `configuration_guard_matches` takes 8.7–12.6 µs
   and `weather_guard_matches` 4.9–5.3 µs in the kernel on every tick, before their wrapper: 7–12% of the pristine
   tick, and more than `integrate_tick`'s own 12.0 µs on the Ugly Stik in trim. This is measured kernel time and by
   itself exceeds the 10 µs of admission rule 3.
3. **`integrate_tick` spends more time in callbacks than in its own code** in six of seven rows. Airborne, the
   post-tick contact filter is the largest: 16.6–35.4 µs inclusive, to prove a clear step. The plans cost 13.4 µs
   (glow) and 8.3 µs (electric), pack supervision 8.0 µs and `rotor_momentum` 2.7–3.5 µs, all exclusive.
4. **On the runway the Corsair's contact step fell back to the reference:** `_resolve_collision_step` is 69.3 µs
   exclusive GDScript per tick, the largest bucket of any row. It is the reference contact step, re-run because the
   clear contact step's scenery reach proof refused next to the threshold lamps; the hull terminal answered quiet on
   every tick. [NK-11d](../NK-11/README.md#nk-11d--each-contact-reach-proof-sized-to-the-reject-it-stands-in-for)
   removes it.
5. **Context marshalling is expensive for what the kernel receives.** `liquid_adapter.set_context` costs 14.4 µs
   (Corsair) and 8.3 µs (Avanti) in GDScript; the three context setters it calls take 0.4 µs in the kernel.
6. **Session GDScript is the largest group, at 77–85 µs per tick instrumented**, about half of it outside
   `Simulation.step`. The wrapped session functions carry part of the instrument's cost, so the true figure is
   lower by an amount these rows do not give.
7. **Commit and remember are small.** `_commit_step` is 5.5–5.9 µs exclusive and `_remember_valid_state` 1.3 µs. The
   transaction's other 35–37 µs is an upper bound that holds `Simulation.step`'s own body, the marshalling of its
   direct kernel calls and instrument cost; these rows do not separate them.

Findings 2, 3 and 5 price NK-11a and NK-11b. Finding 4 became NK-11d.

## Limits

- One run per setting on a shared desktop. A difference of a microsecond or two between runs is not resolved.
- Headless detached session: no rendering, audio, OS input or pacing, and no presentation observers. Frame-path
  consumers are not measured. The audio, shadow and statistics owners hold their own kernel instances, whose rows
  nothing collects yet.
- No hull-contact, lake, active-wake or electrical-event case. No rolling case for the glow, electric or Avanti rows.
- GDScript residuals include the instrument's cost. Argument marshalling into the kernel is never measured alone.
- The kernel timers' own cost needs repeated interleaved runs; they are a method call, which the switch harness
  cannot alternate.
- No M1 rows: the copy's rebound receipt fails the macOS admission markers
  ([tool limits](../../../../research/native-kernel/ledger/README.md#limits)).

## Reproduce

From an imported checkout with the native library installed, on the engine its receipt names, with copies and outputs
off `C:`:

```sh
ENGINE=.tools/Godot_v4.8-beta2_win64_console.exe
OUT=F:/openrc-scratch/nk10
python3 research/native-kernel/ledger/instrument.py --source . --dest "$OUT/copy"
CASE="--aircraft f4u-corsair-250 --case trim --physics-backend native"
python3 research/native-kernel/ledger/verify_identical.py run --godot "$ENGINE" --source . --copy "$OUT/copy" --out "$OUT/row/on" $CASE
python3 research/native-kernel/ledger/verify_identical.py run --godot "$ENGINE" --source . --copy "$OUT/copy" --out "$OUT/row/kernel-off" $CASE --kernel-timing off
python3 research/native-kernel/ledger/verify_identical.py run --godot "$ENGINE" --source . --copy "$OUT/copy" --out "$OUT/row/off" $CASE --ledger off
python3 research/native-kernel/ledger/reduce.py --probe "$OUT/row/on/instrumented.json" \
  --kernel-off "$OUT/row/kernel-off/instrumented.json" --off "$OUT/row/off/instrumented.json" \
  --pristine "$OUT/row/on/pristine.json" --json "$OUT/row/row.json" --markdown "$OUT/row/row.md"
```

The rows used `--case trim` and `--case runway` for `f4u-corsair-250` and `jensen-das-ugly-stik-60`, and `--case trim`
for `stik-electric-6s --battery pack`, `sebart-avanti-s-a200-p100rx` and `stik-glow-61fx-2t`. The research-adapter
comparison is `research/native-kernel/run.py --script trajectory.gd --option ticks=14400 --option pairs=3
--option warmup=600 --option samples=4800`; the production comparison is `research/performance/session_baseline.py`
with its defaults.
