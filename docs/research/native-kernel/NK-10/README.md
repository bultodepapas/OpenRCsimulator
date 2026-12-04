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
19 gates are accepted, the mutant under a 50% CPU quota. The first session of the day installed and timed nothing: at
midday the CPU package reached 78–81 °C with the benchmark guest stopped, the 84 °C guard stopped the guest three
times, and a 78 °C limit left no window for a 30-second run. The second session, from 15:37 local with the package at
46–60 °C idle, ran everything in the [next section](#megatron-rows-3-december) with no guard trip.

### Final rows, 4 December

uranio, the round's final candidate `87daf46ef` (library `b780d8c2…`) at its shipped defaults, pristine probe with
kernel timers, 2,400 warm-up and 14,400 ticks, one run per row, µs per tick. Gate P is the p95 of 120-tick means. In
brackets, the same row on `45ed897d5` the day before.

| Row | p50 | p99 | Gate P | Kernel self | Callbacks in `integrate_tick` |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ugly Stik trim | 94 [116] | 109 [158] | 96.3 [123.4] | 22.1 [28.1] | 0.0 [14.6] |
| Ugly Stik runway | 103 [127] | 114 [158] | 104.0 [131.8] | 30.1 [38.0] | 0.0 [15.2] |
| Avanti trim | 110 [140] | 125 [151] | 112.2 [142.5] | 26.9 [36.1] | 12.0 [29.5] |
| Avanti runway | 118 [148] | 128 [162] | 119.6 [150.0] | 32.8 [42.1] | 12.5 [30.0] |
| Electric pack trim | 120 [151] | 131 [162] | 121.8 [152.6] | 26.5 [34.6] | 19.4 [39.5] |
| Electric pack runway | 131 [161] | 143 [235] | 133.2 [173.7] | 40.3 [49.3] | 19.7 [40.7] |
| Corsair trim | 123 [160] | 313 [331] | 143.3 [192.7] | 35.6 [44.5] | 15.3 [33.8] |
| Corsair runway | 126 [166] | 139 [236] | 128.6 [178.1] | 40.2 [50.8] | 11.7 [31.3] |
| Glow 61FX trim | 121 [172] | 132 [244] | 124.0 [185.0] | 40.4 [57.5] | 6.1 [39.0] |
| Glow 61FX runway | 129 [233] | 139 [317] | 130.6 [245.7] | 47.6 [67.2] | 6.4 [94.2] |

Every row stands at 94–131 µs p50, about a quarter of the 500 µs target, and the worst row of the day before (the
glow Stik on the runway) fell from 233 to 129. About 70–75 µs of every row is neither kernel self time nor a callback
inside `integrate_tick` (the session's work around the tick), unchanged by this round except on the Corsair, 85 to 74.
The Corsair in
trim keeps a p99 near 310 µs with no other load on the host. Timed and untimed fingerprints are identical in all ten
rows. Switch-by-switch proof: [NK-11](../NK-11/README.md#the-rounds-final-candidate-on-linux-4-december).

### Megatron rows, 3 December

The low-end host: six guest CPUs, the CPU shared with video surveillance and other guests, native backend, headless,
no CPU quota, package temperature below 78 °C in every row, one run per row. `main` at `45ed897d5`, library
`6b33eec9…`; the columns are those of the uranio table above, µs per tick.

| Row | p50 / p95 / p99 | Gate P statistic | Kernel self | Callbacks in `integrate_tick` | Rest |
| --- | --- | ---: | ---: | ---: | ---: |
| Ugly Stik 60, trim | 152 / 247 / 380 | 221.6 | 44.7 | 20.8 | 105.3 |
| Ugly Stik 60, runway | 155 / 226 / 294 | 190.8 | 52.0 | 19.5 | 94.3 |
| Avanti, trim | 181 / 252 / 315 | 208.9 | 52.7 | 39.3 | 98.9 |
| Avanti, runway | 188 / 270 / 346 | 233.0 | 60.4 | 40.3 | 100.8 |
| Electric Stik 6S, finite pack, trim | 197 / 289 / 356 | 241.9 | 51.9 | 54.0 | 105.7 |
| Electric Stik 6S, finite pack, runway | 206 / 303 / 417 | 256.8 | 69.7 | 54.5 | 97.8 |
| Corsair, trim | 212 / 316 / 472 | 267.7 | 65.4 | 46.2 | 117.5 |
| Corsair, runway | 218 / 310 / 422 | 262.9 | 73.2 | 42.9 | 116.1 |
| Glow Stik 61FX, trim | 224 / 321 / 413 | 270.5 | 80.5 | 53.9 | 103.8 |
| Glow Stik 61FX, runway | 302 / 434 / 584 | 358.8 | 95.2 | 127.9 | 100.2 |

The median tick is 1.22–1.33 times uranio's and the Gate P statistic 1.39–1.80 times. No row reaches 500 µs; the worst
is the glow Stik on the runway, 358.8 µs (364.2 untimed).

Rule 4 on megatron, `main` at `45ed897d5`, 16 blocks per arm:

| Check | Median block delta, µs per tick | Verdict |
| --- | ---: | --- |
| `native_tight_reach_enabled` off, Corsair runway | +92.0 (MAD 3.0), tick 221 to 315 | Pass, 16 of 16 blocks |
| `native_clear_contact_enabled` off, Corsair trim | +15.5 (MAD 2.0) | Pass, 16 of 16 |

Four null runs give a median within ±0.75 µs and a resolution (three times the null MAD) of 4.5–7.5 µs.

`main` at `39d29a03f` (library `f5a09b5d…`, source `f5e9200e…`) was also run there: 19 gates accepted, the mutant
refused, 14 installed checks and 52 native tests with the four known skip lines. Its median ticks are 7–25 µs below
those of `45ed897d5` on every row (single runs). Rule 4 for the batch's switches, trim, 16 blocks per arm, switch off
minus on in µs per tick:

| Switch | Corsair | Ugly Stik |
| --- | --- | --- |
| `native_pretick_share_enabled` | +8.0 (MAD 3.5), 15 of 16: fails on MAD | +9.0 (MAD 2.0), 16 of 16: pass |
| `native_rotor_momentum_enabled` | +6.0 (MAD 1.5), 14 of 16: pass | +2.5: fails |
| `native_flight_tick_enabled` | +13.5 (MAD 4.5), 15 of 16: pass | 0.0 |
| `native_clear_marker_enabled` | +18.75 (MAD 6.25), 16 of 16: pass | +9.0 (MAD 3.0), 16 of 16: pass |

Rendered native tour (Compatibility renderer on the Intel UHD 630, 1920×1080 borderless at 75% render scale,
uncapped, one repeat), runway circuit:

| Aircraft | Mean FPS | 1% low | Physics per typical frame |
| --- | ---: | ---: | ---: |
| Ugly Stik | 32.7 | 20.6 | 3.9 ms |
| Avanti | 30.9 | 18.8 | 4.7 ms |
| Corsair | 30.0 | 18.0 | 5.3 ms |

Render time is 21.8–23.1 ms per typical frame. The tool marks the run not qualified: its pacing and loading targets are
not met and its CPU and GPU monitoring is incomplete.

### M1 rows, 3 December

**Host and build.** A fanless MacBook Air (`MacBookAir10,1`, Apple M1) on AC power, with the owner's background load
running (RustDesk at 20–28% of a core in every host-state sample, and system indexing at times). The source is `main`
at `39d29a03f` in an APFS clone with its installed library `fdbfd4f3…` (source `f5e9…`, lock `f84581d9…`) on the pinned
Godot 4.8-beta2. Native macOS needs the research opt-in (`--experimental-native-macos`): without it a Mac probe session
does not install the native stage.

Qualified on macOS in the same session: 17 oracle gates pass and the mutant is refused (112,421 of 140,771 identical);
the domain guard passes 72 checks; the installed stage, lifecycle and replay qualifications pass; the default-route
gate passes 74 checks (a custom spawn, an explicit reference request and a default launch without the opt-in all reach
the reference, with their reasons recorded). The run states that fleet, package, performance and distribution remain
separate claims. The Mac roster has 17 gates, as in the [28 November run](../../god-test/2026-11-28-m1-native-tour.md);
the Windows and Linux rosters have 19.

**Rows.** Pristine probe with the kernel timers, 2,400 warm-up and 14,400 sample ticks, one run per row, µs per tick.
The Gate P statistic is the p95 of 120-tick batch averages, timed run; the callback column is GDScript inside
`integrate_tick`.

| Row | p50 / p95 / p99 | Gate P statistic | Kernel self | Callbacks | Rest |
| --- | --- | ---: | ---: | ---: | ---: |
| Ugly Stik 60, trim | 110 / 113 / 114 | 110.8 | 35.4 | 8.0 | 65.9 |
| Ugly Stik 60, runway | 117 / 120 / 122 | 118.4 | 41.7 | 8.2 | 66.7 |
| Avanti, trim | 128 / 131 / 133 | 129.6 | 40.6 | 19.8 | 66.5 |
| Avanti, runway | 131 / 133 / 135 | 131.0 | 43.4 | 19.9 | 66.3 |
| Electric Stik 6S, finite pack, trim | 133 / 135 / 137 | 133.1 | 38.8 | 25.2 | 67.6 |
| Electric Stik 6S, finite pack, runway | 140 / 143 / 145 | 141.0 | 48.2 | 25.4 | 65.9 |
| Corsair, trim | 135 / 138 / 273 | 148.6 | 45.9 | 21.7 | 68.5 |
| Corsair, runway | 139 / 143 / 145 | 141.4 | 49.6 | 19.8 | 68.7 |
| Glow Stik 61FX, trim | 140 / 144 / 146 | 143.0 | 50.3 | 22.2 | 67.2 |
| Glow Stik 61FX, runway | 185 / 189 / 191 | 188.1 | 55.1 | 59.9 | 69.4 |

Every row is under 190 µs. Engine reads are 0.9–1.1 µs. The timers' own cost is between −2.2 and +3.0 µs per tick, which
single runs do not resolve. The Corsair's trim p99 of 273 µs is a tail inside one run.

**Against uranio.** The M1's Gate P statistic is 77–91% of uranio's in every row (Corsair trim 148.6 against 192.7,
glow runway 188.1 against 245.7, Ugly Stik trim 110.8 against 123.4), and p95 lies within 5 µs of p50 in every row. The
glow runway shows the same open cause as on the other hosts: 59.9 µs in callbacks, the resting engine's finish in
GDScript (NK-11g).

**The Mac domain guard.** The guard runs once per tick in every row; its kernel timer reads 19.2–19.6 µs per call, which
sits in the "rest" column, not in kernel self. A tight-loop profile of seven sessions splits the start guard (23 keys
and 756–776 bytes in production sessions, 19 keys and 632 bytes in reference sessions) from the native world and field
watch:

| Part, µs per call | Production start (23 keys) | Reference start (19 keys) |
| --- | ---: | ---: |
| `guard_matches` in GDScript | 19.4–19.7 | 16.6 |
| of which `_start_bytes` | 16.9–17.1 | 14.0 |
| of which `var_to_bytes(start)` alone | 2.6 | 2.1–2.2 |
| native domain guard (world and field watch, 1,078 packed leaves) | 19.5–19.9 | 19.5–19.7 |
| both together (`_macos_domain_matches`) | 40.0–41.1 | 37.1–37.3 |
| all configuration guards (`configuration_matches`) | 51.8–54.3 | 48.4–50.7 |

The start guard's validation walk, not the serialization, is the larger part: `_start_bytes` takes 17.1 µs and
`var_to_bytes` alone 2.6. The native world and field watch is a separate 19.2–19.9 µs per tick.

**Rule 4 on the M1,** 16 blocks per arm, one fingerprint across the three flights in every run:

| Check | Regime | Median block delta, µs per tick | Verdict |
| --- | --- | ---: | --- |
| `native_tight_reach_enabled` off | Corsair, runway | +53.0 (MAD 0.0), tick 137 to 190 | Pass, 16 of 16 blocks |
| `native_clear_marker_enabled` off | Corsair, trim | +10.0 (MAD 0.0) | Pass, 16 of 16 |
| `native_clear_marker_enabled` off | Ugly Stik, trim | +6.0 (MAD 0.75) | Pass, 16 of 16 |
| `native_flight_tick_enabled` off | Corsair, trim | +7.0 (MAD 0.75) | Pass, 16 of 16 |
| `native_pretick_share_enabled` off | Corsair, trim | +6.0 (MAD 0.5) | Pass, 16 of 16 |
| `native_pretick_share_enabled` off | Ugly Stik, trim | +6.0 (MAD 0.5) | Pass, 16 of 16 |
| `native_rotor_momentum_enabled` off | Corsair, trim | +2.0 (MAD 0.0) | Pass, 16 of 16 |
| `native_rotor_momentum_enabled` off | Ugly Stik, trim | +1.0 (MAD 0.0) | Pass, 16 of 16 |
| `native_guard_call_enabled` off | Corsair, trim | +1.0 (MAD 0.0) | Fail, 12 of 16 |
| Null switch | Corsair runway, Corsair trim, Ugly Stik trim | 0.0, 0.0, +1.0 (MAD 1.25) | Fail in all three, as required |

Three times the null MAD is 1.0 µs (Corsair, both regimes) and 3.75 (Ugly Stik). Every switch except the guard call
passes rule 4; the guard call fails alone, as on the other hosts. Fingerprints are identical on and off in every run.

**Not established.** One run per row on a laptop under other load; the figures are not those of the Gate P host. In the
same session the production session baseline failed (Corsair trim, 5 issues; the ideal and finite-pack baselines
passed), and three research tests, `test_macos_fleet_domain`, `test_native_weather` and `test_native_admission`, exited
non-zero. The host summaries do not explain these failures, and no row above depends on them. The rule 5 column of the
host summary reads false for the Corsair marker row and is not analysed here.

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
- M1 rows exist ([above](#m1-rows-3-december)) but are single runs on a fanless laptop under other load. The ledger
  tools needed the `--experimental-native-macos` passthrough to install the native stage on macOS (landed in
  `23da2731b`); the earlier "rebound receipt" explanation was wrong. The `app/tests/test_native_*.gd` scripts cannot
  exercise native on macOS: in the M1 run those that need the native library print their skip lines, because default
  admission there refuses the native stage. Mac evidence comes from the oracle gates, the installed checks and the switch
  harness.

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
