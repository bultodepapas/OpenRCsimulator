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

`buckets.json` lists 100 buckets in 22 files. Each has an id, a group, a file and a function. `simulation.step` is the tick root. `tick_entries` names the buckets outside the root that `session_probe`'s whole-tick stopwatch brackets (`flight_session._physics_process`).

| Group | Count | Contents |
| --- | ---: | --- |
| transaction | 21 | `Simulation.step` and its guard, dispatch, commit, remember and reference-path phases |
| session | 13 | `FlightSession` input, guards, pre-step and contact bookkeeping |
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
- **No M1 rows as written.** On macOS the native admission markers bind the receipt's SHA-256, so the copy's rebound receipt fails closed and the native backend does not load. This tool cannot produce macOS rows until that binding is addressed.

## Tests

```sh
python3 research/native-kernel/ledger/test_instrument.py
python3 research/native-kernel/ledger/test_reduce.py
```

The link tests skip cleanly where the OS user can create neither symbolic links nor junctions. With `OPENRC_LEDGER_GODOT=<engine>` and `OPENRC_LEDGER_SCRATCH=<existing directory outside the repository and off C:>`, `test_instrument.py` also builds tiny import-free projects there and runs them through the checked runner, one process at a time:

- **Fixture.** An instrumented fixture runs with timing on and off. The test checks call counts and that exclusive times sum exactly to the root's inclusive time.
- **Probe stub.** The real `ledger_probe.gd` runs over a `session_probe` stand-in in the full run set: timed, kernel timers off, all timing off, and the stand-in alone. The outputs are reduced with all three overheads, the partition check and coverage.
- **App subset.** The asset-free subset of instrumented app files compiles: `simulation.gd`, `physics/glow/flight.gd`, `engine_audio.gd`, `rotorcraft_recorder.gd` and `statistics/fixed_wing_adapter.gd`. The real `Simulation` steps 480 ticks with the same state fingerprint as its pristine copy.
