# NK-10 cost ledger (GDScript side)

Exclusive per-bucket timings of the production tick, measured in a **disposable instrumented copy** of `app/`. The repository's own `app/` is never instrumented. Results are measurements for the [NK-10 record](../../../docs/plans/native-kernel-roadmap.md#nk-10--cost-ledger), not a qualification or a Gate P verdict.

## How it works

- `instrument.py` copies `<source>/app` (with `.godot` and `native` when present, so no import is needed) to `<dest>/app`. For each function in `buckets.json` it renames the original to `__ledger_<name>` and adds a same-named wrapper with the same signature (`static`, defaults, return type). The wrapper calls `__Ledger.enter(id)`, forwards and calls `__Ledger.leave(id)`. Callers, `Callable(self, "name")`, `has_method` and the kernel's method-name checks still reach the wrapper. All transforms run in memory first; a refusal names the file and function and writes nothing.
- It refuses a missing or duplicated function, `await`, an implicit `super()`, an inner-class-only definition, a setter/getter, `@rpc`, a variadic parameter and a file that is already instrumented.
- It refuses a source whose `app/`, `app/native` or `app/.godot`, or anything beneath the last two, is a symbolic link or junction, and it checks that every file it writes resolves inside `--dest`.
- `ledger_runtime.gd` (copied to `res://__ledger/`) keeps a static stack on the main thread only. Per bucket it accumulates calls, inclusive time (outermost call only), exclusive time (inclusive minus timed children), maximum, the same while the tick root is open, and the time of calls made directly under the root (kernel callbacks from `integrate_tick` land there). Each root completion appends its inclusive time to a bounded array.
- `ledger_probe.gd` extends an unchanged copy of [`session_probe.gd`](../../performance/session_probe.gd). At the first sampled tick it resets the ledger and calls `NativeStage.reset_method_stats(on)`; right after the last sampled tick it captures both. The base report is written unchanged; one key, `nk10_ledger`, is appended.
- **Switches.** `OPENRC_LEDGER=0` keeps the wrappers and skips GDScript timing. `OPENRC_LEDGER_KERNEL=0|1` turns the kernel's method timers off or on and is passed to the kernel explicitly; unset, it follows `OPENRC_LEDGER`. `verify_identical.py run` sets both through `--ledger` and `--kernel-timing`.
- **Native receipts.** The native loader refuses a receipt whose `mirrored_sources` hashes differ from the loaded GDScript, and `simulation.gd`, `flight_session.gd` and `native_stage.gd` are mirrored. `instrument.py` therefore rewrites those entries in the copy's `app/native/kernel/build-receipt*.json` only, for measurement only. It refuses if an entry was already stale before instrumentation and records every rewrite in `ledger-manifest.json`. The binary is unchanged; `verify_identical.py` supplies the evidence that the simulation is too.

## Buckets

`buckets.json` lists 103 buckets in 24 files. Each has an id, a group, a file and a function. `simulation.step` is the tick root. `tick_entries` names the buckets outside the root that `session_probe`'s whole-tick stopwatch brackets (`flight_session._physics_process`).

| Group | Count | Contents |
| --- | ---: | --- |
| transaction | 21 | `Simulation.step` and its guard, dispatch, commit, remember and reference-path phases |
| session | 16 | `FlightSession` input, guards, pre-step and contact bookkeeping, including hull event normalization, construction and validation |
| crossing | 33 | `native_stage.gd` functions that call `_native.*` on tick or published-endpoint paths, and the four stage adapters' `set_context` |
| callback | 14 | What the kernel calls back during `integrate_tick`, or the reference integration calls in its place |
| observer | 19 | Every method connected to `Simulation.stepped` or `before_step` under `app/` |

Kernel methods per bucket come from `kernel_methods` in the table plus a scan of each wrapped body for `_native.`, `native.`, `checker.` and `integrator.` calls. The table's `omitted` list says what was left out and why: small predicates whose wrapper would cost as much as the body, setup paths, and one anonymous lambda. Check the table against the current source, without writing anything:

```sh
python3 research/native-kernel/ledger/instrument.py --source . --check
```

## One row: aircraft, case, backend

The source needs an imported `app/` with the native library installed for this engine. Use the engine the receipt names. Put copies and outputs on `F:` (or `U:`, fallback `D:`) on the owner's workstation, and delete them afterwards. A copy includes `app/.godot` and is several GB.

One row needs four runs on the same copy, aircraft and case. Each `verify_identical.py run` also runs the pristine app and requires identical fingerprints, so every switch setting is checked for identity too.

| Run | `--ledger` | `--kernel-timing` | Role |
| --- | --- | --- | --- |
| `on` | on | follow (on) | the timed row |
| `kernel-off` | on | off | kernel-timer control |
| `off` | off | follow (off) | GDScript-timing control: wrappers present, all timing off |
| pristine | – | – | written by every run; the `on` run's copy is used |

```sh
ENGINE=.tools/Godot_v4.8-beta2_win64_console.exe   # Linux: "$(app/get-godot.sh)"
OUT=F:/openrc-scratch/nk10
CASE="--aircraft f4u-corsair-250 --case trim --physics-backend native"
python3 research/native-kernel/ledger/instrument.py --source . --dest "$OUT/copy"
for run in "on --ledger on" "kernel-off --ledger on --kernel-timing off" "off --ledger off"; do
  set -- $run
  name=$1; shift
  python3 research/native-kernel/ledger/verify_identical.py run --godot "$ENGINE" --source . --copy "$OUT/copy" \
    --out "$OUT/$name" $CASE "$@" || break
done
python3 research/native-kernel/ledger/reduce.py --probe "$OUT/on/instrumented.json" \
  --kernel-off "$OUT/kernel-off/instrumented.json" --off "$OUT/off/instrumented.json" \
  --pristine "$OUT/on/pristine.json" --json "$OUT/row.json" --markdown "$OUT/row.md"
```

Other plan aircraft: `stik-glow-61fx-2t`, `stik-electric-6s --battery pack`, `sebart-avanti-s-a200-p100rx`. Without `--battery pack` the probe flies the historical ideal battery and the row shows no pack supervision. Cases are `session_probe.gd`'s: `trim`, `maneuver`, `runway` and `lake`. The defaults are 2,400 warmup and 14,400 sample ticks; `--observer on` (the default) is needed for the per-tick stopwatches. `verify_identical.py` applies the repository's admission rule and runs each process through `tools/godot/run_checked.py`. Use `verify_identical.py compare --pristine P.json --instrumented I.json` for outputs produced elsewhere.

## Exact callback time: the pristine kernel row

The ledger's GDScript runs instrumented, so the kernel's callback time in a ledger row is an upper bound. The pristine app gives it exactly, at the cost of the kernel timers only:

- `session_probe.gd --kernel-timing=on` switches the native stage's method timers on for exactly the sampled window, outside the per-tick stopwatch, and adds `kernel_timing` and `kernel_method_stats` to its report. It needs the native backend and fails if the library has no timers. The ledger probe refuses this option; in the copy, `OPENRC_LEDGER_KERNEL` owns the timers.
- `verify_identical.py kernel` runs the case on the pristine app with the timers off and on (`--order off-on` or `on-off`), requires identical fingerprints and writes `untimed.json`, `timed.json` and `verdict.json`.
- `reduce.py --pristine-timed timed.json --pristine untimed.json` gives the kernel row. It splits the whole tick (`tick_usec` mean) into four lines that sum to it:
  - kernel self (measured);
  - kernel engine property reads (measured);
  - GDScript inside kernel callbacks (measured, exact): `callback_ns - nested_ns`, the uninstrumented GDScript the kernel called back;
  - the rest (residual): GDScript outside the kernel, argument marshalling into it and the stopwatch.

  It also gives `integrate_tick`'s own split, the methods by total time, Gate P with the timers on and off, and the timer cost (single-run difference). A negative line, or a fingerprint that differs from the untimed run, makes the row invalid. Given with `--probe`, the same row is added to a ledger row as `pristine_kernel`.

```sh
python3 research/native-kernel/ledger/verify_identical.py kernel --godot "$ENGINE" --source . \
  --out "$OUT/kernel" --aircraft f4u-corsair-250 --case trim --physics-backend native
python3 research/native-kernel/ledger/reduce.py --pristine-timed "$OUT/kernel/timed.json" \
  --pristine "$OUT/kernel/untimed.json" --json "$OUT/kernel-row.json" --markdown "$OUT/kernel-row.md"
```

## Outputs

- `ledger-manifest.json` in the copy holds the source commit and dirty paths. It also lists each instrumented file's SHA-256 before and after, the wrapped functions, the bucket table with kernel methods and tick entries, the rebound receipt entries and the runtime and probe hashes.
- `verdict.json` records identical or not, and every differing field with both values; a missing or empty fingerprint fails. `probe_sha256` and `solver_sha256` are expected to differ and are reported only.
- The reduced row, in JSON and Markdown, has these parts:
  - per bucket: calls, exclusive and inclusive µs per tick, time directly under the root, and the kernel time it calls;
  - group totals under and outside the root;
  - the split: a partition of the ledger's exclusive time, checked to sum exactly, with each line marked measured, residual or upper bound;
  - p50, p95 and p99 per tick, plus the Gate P statistic (nearest-rank p95 of consecutive 120-tick batch means) for the ledger root, the probe's `Simulation` stopwatch, session plus simulation, and the same two stopwatches of the pristine run;
  - closure and coverage checks;
  - three overheads and the list of what the run does not cover.

### Definitions

- **Kernel self.** Per method, `total_ns - callback_ns - engine_ns` ([`nk_method_timing.hpp`](../src/nk_method_timing.hpp)). A bucket that calls a method is charged `total - callback`: self plus engine reads. Its GDScript callbacks are timed in their own buckets. A method called from buckets in several groups (today `state_valid`, from `Simulation.step` and `NativeStage.state_valid`) is listed as ambiguous, and a method no bucket declares as unmapped; both stay inside the residual of the bucket that called them.
- **Split.** These lines sum exactly to the ledger's exclusive time. A negative line is an error; nothing is clamped.
  - *Kernel from transaction* (measured): kernel time of methods `Simulation.step` and its transaction buckets call directly (`integrate_tick`, `arrays_finite`, `inertia_cached`).
  - *Callback transition* (upper bound): those methods' `callback_ns` minus the inclusive time of callback buckets entered directly under the root. It holds the kernel-to-GDScript transition around each callback, wrapper entry bookkeeping and any unwrapped callback body. On a tick where the kernel refuses and the reference calls a callback bucket directly from `step`, that bucket is subtracted too, which can drive the line negative and invalidate the row.
  - *Direct kernel crossings from `Simulation.step`*: the two lines above, also reported together. The argument marshalling of those calls happens before the kernel's timer starts and cannot be separated; it stays in the transaction upper bound.
  - *Kernel from crossing* and *kernel from other groups* (measured).
  - *Crossing and marshalling* (residual): crossing-group exclusive time minus its kernel time.
  - *Simulation transaction GDScript + direct-call marshalling* (upper bound): transaction exclusive time minus its direct kernel time and the callback transition. It is not commit/rollback cost alone.
  - *Session, callback and observer GDScript* (residuals).
- **Closure.** `within_root` sums every exclusive bucket while the root is open, root included, against the root's inclusive time. It closes by construction, so a difference means a ledger fault. `independent` compares the root's inclusive time with the `simulation_usec` stopwatch around the same call. Either flags above 5%.
- **Coverage.** The root's inclusive time plus the tick entries' inclusive time, against `session_probe`'s whole-tick stopwatch (`tick_usec`). The uncovered remainder per tick is reported and flagged above 5%; a negative remainder is an error. It also flags the root's inline self time (its exclusive time minus its direct kernel time and the callback transition) above `ROOT_SELF_SHARE_LIMIT` (15%) of the whole tick; the limit is printed with the row.
- **Overheads**, each the difference of Simulation and whole-tick stopwatch means between two single runs:
  - GDScript wrappers: `off` minus pristine;
  - GDScript timing: `kernel-off` minus `off`;
  - kernel timers: `on` minus `kernel-off`;
  - total: `on` minus pristine.

  Host noise is not removed. A difference of a microsecond or two is not resolved and can come out negative; the first rows put the kernel timers between −0.6 and 3.6 µs per tick. Repeat the run set before quoting a small overhead.

## Limits

- Headless detached session: no rendering, audio, OS input, pacing or frame cost. Presentation observers are not connected, so most observer buckets read zero.
- `Time.get_ticks_usec` has a 1 µs resolution. Each wrapped call costs about 1 µs on the development workstation, measured in the fixture. Wrapper bookkeeping between clock reads is charged to the parent bucket, mostly `simulation.step`'s own body. Compare overhead runs before trusting buckets of a few µs.
- Argument marshalling into the kernel is never measured on its own: it is inside the crossing residual or the transaction upper bound.
- Calls on other threads pass through untimed and are counted. A recursive bucket's inclusive time counts the outermost call only.
- A runtime script error that aborts an original before its wrapper leaves is repaired and reported as `unbalanced`; the row is then invalid.
- Instrumenting changes the GDScript source identity (`solver_sha256`). Never record flight logs or replay evidence from a copy.
- Kernel callbacks the kernel answers natively by method name (for example `_substeps_joint` under NK-6u) keep that identity, so their buckets correctly show no calls.
- **macOS needs the research opt-in.** A Mac probe session installs the native stage only with the explicit research opt-in that `session_baseline.py --experimental-native-macos` passes. Give `--experimental-native-macos` to `verify_identical.py run|kernel` and `switch_ab.py run`; without it every native request fails with "requested native backend was not installed". That, not the copy's rebound receipt, kept the M1 without rows: with the opt-in the instrumented copy loads its rebound receipt and `run` passes identity on the M1.

## Admission rule 4: switch A/B harness

[Admission rule 4](../../../docs/plans/native-kernel-roadmap.md#admission-rule) asks for at least 12 interleaved A/B blocks through the batch's hook on one binary, in both orders. The median block delta must be at least three times the median absolute deviation and have the same sign in at least 10 blocks, for each regime. `switch_ab.py` measures that for any session switch.

- **Flight.** [`switch_ab.gd`](switch_ab.gd) extends `session_probe.gd`: the same headless production session, collision world, lake, input tape, health checks, per-tick stopwatch (`FlightSession._physics_process` + `Simulation._physics_process`, `Time.get_ticks_usec`) and fingerprint. After the warm-up it flies blocks of two windows in ABBA order (AB, BA, BA, AB, …). Between ticks it sets every `--switch` to the arm's value and reads it back.
- **Switch paths.** A dotted path from the session (`native_clear_contact_enabled`, `sim.native_tick_enabled`, `_native_stage.<x>`) or a static `res://script.gd::name`. Several `--switch` options move together, as one batch's hooks.
- **Counters.** Each `--counter` (same path syntax, an integer) is recorded per window, giving answers per tick per arm. With `--eligible <counter>` that counts the calls meeting the switch's conditions, the row also gives rule 5: arm A served at least 99%.
- **Kernel timers.** `--kernel-timers` resets and reads the native stage's method timers per window, giving per-arm kernel time and `integrate_tick` callback time. They cost the same in both arms.
- **Exactness.** By default `run` also flies an all-A and an all-B flight of the same length. The three fingerprints must be identical: if all-A equals all-B but the alternating flight differs, toggling mid-flight is not exact. In that case rerun with `--mode process`, where each block is a pair of whole processes (one arm each) in the same ABBA order, and say so in the record.
- **Reduction.** Block delta = median tick of the B window − median tick of the A window, in µs per tick, so a positive delta means B is slower. The row gives:
  - per-block medians and deltas;
  - median delta, MAD, ratio and sign count;
  - the effect in ms per second of flight (×240/1000, to compare with rule 3);
  - the rule-4 verdict and its reasons.

  The sign rule needs 10 of 12 blocks, scaled up with the block count (20 of 24). Errors (incomplete flights, a regime mismatch, differing fingerprints, a non-native backend) make the verdict FAIL.
- **Null runs.** With `--b-value` equal to `--a-value` the row is a null run: any PASS is a false positive. It reports the null distribution (median, MAD, |delta| p50/p90/max). The smallest delta rule 4 can accept on that host and regime is three times the null MAD.

One regime per command, under the exclusive host lock. Default 16 blocks of 450 ticks per arm after 2,400 warm-up ticks, 16,800 ticks per flight as `session_probe.gd`: every plan aircraft flies that long in trim. A longer flight can reach the ground (the glow Stik crashes in trim before 40,800 ticks), and the harness then fails the flight. Three flights take about a minute once the lock is held. Window medians of the 1 µs clock move in 0.5–1 µs steps, so the row also reports window-mean deltas (informational).

```sh
$NK_LOCK --mode exclusive --label <name>:ab -- python research/native-kernel/ledger/switch_ab.py run \
  --godot "$(app/get-godot.sh)" --out D:/OpenRC/scratch/<name>-ab/<regime> \
  --aircraft f4u-corsair-250 --case runway \
  --switch native_terminal_quiet_enabled --counter native_terminal_quiet_answers [--eligible <calls counter>] \
  [--battery pack] [--kernel-timers] [--blocks 16 --block-ticks 1200] [--mode process] [--experimental-native-macos]
```

Outputs in `--out`: `abba.json`, `all-a.json`, `all-b.json` (or `pNNN-A|B.json` in process mode), `row.json` and `row.md`; `checks/` holds each flight's checked-runner log. `switch_ab.py reduce` re-reduces existing outputs. The exit status is 0 only when the row has no errors; the verdict is in the row.

## Club flights with the RC circuit

[circuit_rows.py](circuit_rows.py) prices the flight a player gets at Club, where the RC car circuit is on by default ([NK-15](../../../docs/plans/native-kernel-roadmap.md#nk-15--club-circuit-terrain)). It flies the same start with the circuit off and on, always requests native, and records the backend that really flew.

```sh
python3 research/native-kernel/ledger/circuit_rows.py --godot "$ENGINE" --out tmp/circuit-rows
```

| Regime | Flight |
| --- | --- |
| `cruise` | 30 m up, eastbound across the circuit |
| `low-pass` | 4 m up, eastbound across the circuit |
| `parked` | Standing on the flat dirt of the access road, idle command |

- The defaults are the Ugly Stik, P-51D and Extra 300S, three repeats, and 120 warm-up plus 240 measured ticks: 54 short processes. Narrow them with `--aircraft`, `--regime` and `--repeats`. The arms alternate their order between repeats.
- A row is refused when the circuit is not the requested one, the flight leaves its regime, or repeats differ in backend or trajectory. The circuit-off and circuit-on trajectories may differ, because the relief enters ground effect and wheel contact.
- `rows.json` and `rows.md` hold p50, p99, maximum and the p95 of 120-tick means. The last one uses only two batches per process, so it screens the 500 µs budget and does not replace a Gate P campaign.
- Both arms should now fly native on Linux and Windows. A `gdscript_reference` row means a missing or outdated library.
- For rendered frames use the GOD TEST scenario [`club-circuit`](../../../tools/godtest/README.md#rc-car-circuit).

## FWU-61 campaign terms

Use [fwu_terms.py](fwu_terms.py) to repeat the [December 18 comparison](../../../docs/research/native-kernel/NK-10/2026-12-18-fwu-terms.md).
Reserve an [exclusive turn](../../../docs/tools/test-hosts.md#benchmark-turns).
Set `APP` to a disposable, imported copy of the pristine project with the
qualified native installation and `ENGINE` to its pinned executable. Use the
same revision for the probe and project. Keep the output outside the project.
The runner temporarily adds an aircraft under the copy's data directory.
The catalog files, receipt and library stay intact.

```sh
python3 research/native-kernel/ledger/fwu_terms.py --godot "$ENGINE" --app "$APP" \
  --aircraft jensen-das-ugly-stik-60 --case maneuver --out "$OUT/stik-maneuver"
```

Choose a supported aircraft with `--help`. Use `--battery pack` for a finite
pack and `--experimental-native-macos` for Mac source research. The underlying
[session probe](../../performance/session_probe.gd) defaults to reference trim.
Use `--trim-profile production` to solve for the 0.5 cruise throttle used by
Home and Quick Flight before placement. The runway command still starts
at zero. Each configuration keeps its own solved start hash because
removing terms can change the trim solution. All repeats and the witness
for that configuration must agree.
Its runway case holds idle throttle. Each run warms up for 2,400 ticks,
then samples 14,400 by default. If a flight ends early, preserve the failed
attempt and use a new output directory for a shorter comparison.
`--samples` must be a positive multiple of 120. Compare equal windows only.

For [powered rolling](../../../docs/research/native-kernel/NK-10/2026-12-22-fwu-rolling.md)
choose an explicit throttle percentage and a window the installation can sustain.

```sh
python3 research/native-kernel/ledger/fwu_terms.py --godot "$ENGINE" --app "$APP" \
  --aircraft jensen-das-ugly-stik-60 --case rolling --roll-percent 10 \
  --trim-profile production --samples 2400 --out "$OUT/basic"
```

Rolling enables normal flight's contact observations, starts the glow engine
where fitted and raises throttle from zero starting 600 ticks before sampling.
An extra flight for each input checks powered motion and wheel contact on
every sampled tick. Its fingerprint must match the timing flights. The
runner excludes this extra flight from all cost estimates.

The runner flies current, reduced, reduced, current in separate processes,
then repeats each with kernel timers on. P-51, Big Gasser, Corsair and
Avanti are unchanged controls with two timer-off flights and one timed flight.
The runner checks the actual backend and requires one successful native
integration per sampled tick with zero refusals or faults. The two
untimed fingerprints must match the timed flight for the same data.
Removing terms can change the trajectory, so whole-tick deltas include
the cost of flying a different path.

`summary.json` contains both timer-off runs' individual tick statistics,
the p95 of consecutive 120-tick means for each run, the median of those
two p95s, the count above 500 µs and the timer-on breakdown. Keep the
raw reports, `checks/` logs and any `without.json` beside the summary.
The [Linux comparison](../../../docs/research/native-kernel/NK-10/2026-12-21-fwu-terms.md)
documents the host, inputs and limits of those measurements.

### Managed Windows campaign

On DEVIL use the [local queue](../../../tools/testqueue/README.md#parallel-and-exclusive-admission)
from a dedicated Windows checkout. Check the worker, available desktop,
queue volume and disk space first. The `suite` preset freezes the full
source scope and reserves the desktop slot even though Godot runs
headless. Keep the checkout through completion. Use fresh scratch
storage [off C:](../../../docs/TOOLS.md#scratch-and-caches) and keep the
submission receipt and handle private.

Use the [Windows installer](../README.md#windows-build-nk-4) inputs for
the selected source. Prepare matching Godot imports in the dedicated
checkout before qualification. The queue captures the existing import
cache and the first stage check needs the project classes. The timing
partition runs a checked import if the snapshot has no cache.
The qualification partition uses the pinned MinGW
compiler on PATH or DEVIL's installation under
`D:\OpenRC\nk-toolchain\mingw\components-20.0`. It can reuse the pinned
godot-cpp checkout and SCons wheel from `D:\OpenRC\nk-toolchain\tool-root-final`
by copying into private build storage. The builder checks their identities.

Run one partition at a time in a clean PowerShell environment with no
other suite settings. For example, to qualify a new Windows build,

```powershell
$env:OPENRC_TEST_PART = 'nk4-qualify'
python tools/testqueue/entry.py suite
```

Wait for `PASSED`, complete evidence and confirmed cleanup. The
attempt's `nk4` folder contains the installer gate JSONs and five
installation files. In the dedicated checkout, copy only `.gdignore`,
`LICENSE.godot-cpp.md`, `openrc_native_kernel.dll`,
`openrc_native_kernel_windows.gdextension` and
`build-receipt-windows.json` into an empty `app/native/kernel`. Keep
the same source and engine. With an existing qualified installation,
start here.

```powershell
$env:OPENRC_TEST_PART = 'fwu61'
python tools/testqueue/entry.py suite
```

The campaign checks native stage, session and replay markers before
timing. It uses the engine executable bound by the receipt and the
production trim profile. Choose `fwu61-hull`, `fwu61-rolling`,
`fwu61-airborne` or `fwu61-soft-cut` to run just one case. The
attempt's `fwu61` folder holds the Windows receipt, raw reports and
verified CSVs. Success establishes complete collection. Evaluate each
timer-off run separately against the performance budget. Keep Windows
results separate from Linux and macOS.

### Airborne cruise and propeller wake

Use the same five installations as powered rolling, with no control
pulses after the production trim solve. For example, run the finite pack
with the following command.

```sh
python3 research/native-kernel/ledger/fwu_terms.py --godot "$ENGINE" --app "$APP" \
  --aircraft stik-electric-6s --battery pack --case airborne \
  --trim-profile production --samples 2400 --out "$OUT/electric"
```

Use 2,400 sampled ticks except for the Corsair, which needs 1,440 to
end before the pylon on this flight path. Every arm has two flights
with kernel timers off, one with timers on and a separate witness. All four use
session contact observations. The witness requires both ends of each
sampled tick above 5 m relative to field datum, no reported hull contact
and positive endpoint airspeed. Where the aircraft installs slipstream,
the native stage must return positive propeller disc induced velocity
at every sampled endpoint. A zero in the CSV marks an installation
without slipstream. The witness measures neither tail immersion nor
individual surface loads. Its elapsed times never enter the cost rows.

### Finite-pack ESC soft cut

Use a new output directory per host. This campaign needs only the
electric Stik. The [fixture generator and checker](soft_cut.py) derive
the current input from the catalog pack, changing the initial charge
to 8% and updating its provenance. The reduced input starts from that
same fixture. Keep both `current.json` and `without.json` with the reports.

```sh
python3 research/native-kernel/ledger/fwu_terms.py --godot "$ENGINE" --app "$APP" \
  --aircraft stik-electric-6s --battery pack --case soft_cut \
  --trim-profile production --samples 4800 --out "$OUT/electric"
python3 research/native-kernel/ledger/rolling_report.py "$OUT" --case soft_cut \
  --trim-profile production --receipt "$APP/native/kernel/build-receipt.json" \
  --out "$OUT/soft-cut.csv"
```

The probe holds idle on the runway for 2,400 ticks, then raises throttle
at the normal command rate and holds full demand. Session contact
observations stay on. A separate witness records every sampled electrical
endpoint. The checker requires the expected throttle tape, 120 consecutive
samples below 19.2 V, the phase change, the full 720-tick ramp to 50%
effective duty and a subsequent sample at that limit.

The transition tick includes the supervisor decision. The first limit
decrement appears at the next endpoint and applies to the following
integration. The CSV includes the decision tick, the next tick and the
mean of the 120-tick batch containing the decision for each timer-off
run. Add `--match "$OTHER"` to compare all electrical endpoints and both
trajectories against another host on the same build.

### Sustained hull contact

Use the five directories and battery modes from the rolling campaign.
The custom inverted start is outside the screened macOS domain.
For each aircraft run the following command with its own output directory.

```sh
python3 research/native-kernel/ledger/fwu_terms.py --godot "$ENGINE" --app "$APP" \
  --aircraft "$AIRCRAFT" --battery "$BATTERY" --case hull \
  --trim-profile production --samples 2400 --out "$OUT/$NAME"
```

The probe starts from production runway initialization at idle. It resets
the body inverted, at rest, with 1 cm clearance at the lowest hull or
wheel point. Pitch is zero except for the stopped 61FX (−0.10 rad).
The start hash describes the trim solution before the drop. Keep the
probe revision and trajectory fingerprint to identify the actual run.

Allow 2,400 ticks to settle. The separate witness requires fresh native
force rows on active hull points, positive load and penetration, no
wheel support and the [inverted rest](../../../app/tests/test_airframe_contacts.gd)
speed and rate limits at each sampled endpoint. A propeller strike may
occur during settling. `strike_tick` is −1 when none occurred. This
fixture measures sustained rest and excludes the impact from timing.
Use the checker below with `--case hull --trim-profile production`.

### Verify a powered rolling campaign

Keep the five output directories named `basic`, `glow`, `electric`, `corsair`
and `avanti` under one directory per host. Use the aircraft, battery,
throttle and sample count from the [Primis table and CSV](../../../docs/research/native-kernel/NK-10/2026-12-22-fwu-rolling.md#results).
Run the offline [report checker](rolling_report.py) with the same aircraft
files, research scripts and platform receipt as the original measurements.

```sh
python3 research/native-kernel/ledger/rolling_report.py "$URANIO" \
  --trim-profile production --receipt app/native/kernel/build-receipt.json \
  --match "$PRIMIS" --out "$OUT/uranio.csv"
```

Use the same `--trim-profile` for the flights and report checker.
For airborne flights add `--case airborne` to the checker command
and use the windows above. The default remains `--case rolling`.
For the original implicit reference runs omit `--trim-profile` on both commands and
use the original script revisions. The [production trim study](../../../docs/research/native-kernel/NK-10/2026-12-22-fwu-production-trim.md)
includes each solved start hash in its CSVs.

The checker rebuilds all eight rows from the raw flights before writing a
new file. `--match` requires another complete campaign on the same platform
and build. It compares the workload, trajectory fingerprints and unrounded
regime observations. Timings come only from the first directory. Omit
`--match` to verify one host independently. Keep measurements from a
different platform or build separate.

## Tests

```sh
python3 research/native-kernel/ledger/test_instrument.py
python3 research/native-kernel/ledger/test_reduce.py
python3 research/native-kernel/ledger/test_fwu_terms.py
python3 research/native-kernel/ledger/test_soft_cut.py
python3 research/native-kernel/ledger/test_rolling_report.py
python3 research/native-kernel/ledger/test_switch_ab.py
```

The link tests skip cleanly where the OS user can create neither symbolic links nor junctions. With `OPENRC_LEDGER_GODOT=<engine>` and `OPENRC_LEDGER_SCRATCH=<existing directory outside the repository and off C:>`, `test_instrument.py` also builds tiny import-free projects there and runs them through the checked runner, one process at a time:

- **Fixture.** An instrumented fixture runs with timing on and off. The test checks call counts and that exclusive times sum exactly to the root's inclusive time.
- **Probe stub.** The real `ledger_probe.gd` runs over a `session_probe` stand-in in the full run set: timed, kernel timers off, all timing off, and the stand-in alone. The outputs are reduced with all three overheads, the partition check and coverage.
- **App subset.** The asset-free subset of instrumented app files compiles: `simulation.gd`, `physics/glow/flight.gd`, `engine_audio.gd`, `rotorcraft_recorder.gd` and `statistics/fixed_wing_adapter.gd`. The real `Simulation` steps 480 ticks with the same state fingerprint as its pristine copy.
