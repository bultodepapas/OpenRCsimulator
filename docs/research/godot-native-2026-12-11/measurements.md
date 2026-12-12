# Reproducing the Godot boundary measurements

> These results retain the original revisions. The [12 December reproduction](review.md#reproduce-the-review) covers a new integrated baseline. Its fixtures do not regenerate the prior flight captures.

[Audit](README.md) · [Ordered changes](../../plans/godot-native-boundaries.md) · [Probe source](../../../research/performance/godot-native-2026-12-11/) · [Native rows](native.csv) · [Callback rows](aux.csv) · [FPV blocks](fpv.json)

**Follow-up experiments.** The [capture replay](evidence.md) now reconstructs both sets of rows from checked runs. The [FPV payload and timing repeat](boundary-review.md), [render thread and skyline lifetime tests](engine-review.md), [55AX sweep](math-review.md) and [event timestamp tests](tie.md) each include their own reproduction commands. Use the same import and kernel receipt described here.

## Environment and identity

11 December 2026. Initial source `f30afb01e1d8b9ca6489c72a24f3ecba19cfa4ee`, pinned Linux x86-64 Godot `4.8.beta2.official.cafc17a19`, editor in headless mode, dummy audio, AMD EPYC 9V74, nine logical CPUs visible, no device under `/dev/dri`. Virtualized host with variable scheduling. This is component evidence. Display, sound, controller latency, the normal scheduler, device memory and physical performance were outside this run.

The [initial CI preflight](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48784144008/job/149979976801) stopped on four missing RT script UIDs before the native build. The next revision carried those sidecars. The locally available compiler differed from the Linux lock. For the actual native runs I used the verified [Linux NK-3 artifact](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48777972453/artifacts/16521052021) from `48326b906b0185e9877164d4a326e35c3b503e7b`. There was no intervening diff under `research/native-kernel` or `app/native`. The pinned build installer accepted the receipt. Do not bypass receipt verification if the artifact expires. Use the [locked build or verified reuse procedure](../../../research/native-kernel/README.md#reuse-a-verified-linux-ci-artifact-before-rebuilding).

| Identity | Value |
| --- | --- |
| Download ZIP SHA-256 | `88a1f615493c03cfaae6a87a15e805469e47e23264f1919e1e8353cca3de7751` |
| Shared builder SHA-256 | `a41a0e1d9bee663dfdf81dd7c3f5f27d821058f105e006b5546492957d4d3745` |
| Native ABI 2 binary SHA-256 | `7b76604e9016dbf558943980651896318c49208eae029e30c4bc2cff6976efc6` |
| Artifact toolchain | GCC 13.3.0 lock, `-O3 -fno-fast-math -ffp-contract=off -fexceptions --param=inline-unit-growth=1000` |
| Scanned path/content SHA-256 | `9eff2cb59659493acafdf919c482a0ef7316223e67d4f2503ccba6b7cbbfb4fc` |
| Scanned digest after updating to `54cab7a4` | `4427020462a3c52d30390030235702d16c97480605d75f483dc39133d7801db1` |

**Recheck at `54cab7a4`.** Re-ran both drivers below end to end. All seven native and five callback rows matched the earlier per-case fingerprints. The list of active callback buckets was identical. Part of this second check overlapped other correctness tests, so the CSV files and timing analysis use only the initial series. The Nitro, rotor-stop and additional native contract tests ran on the updated base.

## Fixed-wing timer pairs

The [session probe](../../../research/performance/session_probe.gd#L147-L204) supplies deterministic raw inputs on the default field with lake and 6,139 collision proxies. It invokes the session and simulation callbacks [in order](../../../research/performance/session_probe.gd#L225-L248), including the connected collision and accepted-step observers. Runway is the idle case. Trim uses the aircraft's default trim configuration. The electric case verifies a dynamic finite pack. A direct probe does not attach the Home screen's observers.

Seven cases × two arms × 14,400 sampled ticks = **201,600 sampled ticks**, after 2,400 warmup ticks per arm. Each finished tick 16,800 with 16,800 native contexts and 67,200 stage calls. Each timed arm reported one `integrate_tick` call per sampled tick. The 16,801 boundary fingerprints matched within every pair. The fingerprint checks types, shapes and numerical arrays, with [hashing outside the stopwatch](../../../research/performance/session_probe.gd#L276-L281). It omits some event and session state and can perturb cache behavior. Full replay is a separate test. Order alternated between cases, one pair per case in this series.

All entries below are microseconds per tick. Off columns refer to the complete detached tick with kernel method timers disabled. Batch p95 is the 95th percentile of 120 nonoverlapping means of 120 ticks each. On columns are means from the timed peer. Guard is part of kernel self. The [CSV](native.csv) includes hashes, tails, timer order, guard maxima and the residual. Compare columns within an arm.

| Aircraft and case | Off p50 | Off p99 | Off batch p95 | On total | On kernel self | On guard | On callbacks | On residual |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Stik trim | 71 | 283 | 120.01 | 89.63 | 22.73 | 12.59 | 0.00 | 65.65 |
| Corsair runway | 108 | 409 | 170.68 | 137.00 | 49.07 | 19.33 | 11.48 | 75.12 |
| Avanti trim | 85 | 272 | 111.83 | 107.87 | 27.92 | 13.62 | 11.66 | 66.91 |
| Corsair trim | 102 | 459 | 188.97 | 134.89 | 40.93 | 15.82 | 17.67 | 74.71 |
| Stik runway | 80 | 369 | 151.47 | 107.34 | 33.77 | 13.47 | 0.00 | 72.22 |
| Glow trim | 97 | 313 | 182.36 | 115.19 | 42.08 | 13.63 | 5.15 | 66.55 |
| Electric pack trim | 92 | 329 | 115.33 | 107.40 | 25.38 | 12.07 | 17.28 | 63.28 |

[The reducer](../../../research/native-kernel/ledger/reduce.py#L597-L649) partitions the on total into kernel self, scoped property reads (1.25–1.57 µs/tick, in CSV), callback time net of re-entered methods, and residual. Engine APIs called outside those explicit read scopes can remain in kernel self. The integrator's self time and the guard's self time are subsets of kernel self. The initial guard price is a reason to profile watches, not a warrant to relax them.

**Sensitivity.** One timed Corsair runway tick took 79.798 ms. The largest guard call was 42.689 ms. Dropping just that guard maximum would move its mean from 19.33 to about 16.37 µs. Retain both the event and the original mean. These clocks cannot attribute a pause to a scheduler, allocation or algorithm. No row establishes [Gate P](../../plans/native-kernel-roadmap.md#targets-and-stop-rule), a production speedup or a throughput regression.

## Where the callback time goes

An additional series used 480 warmup and 2,400 sampled ticks per arm. The [standard map](../../../research/native-kernel/ledger/buckets.json) wraps 100 functions in 22 files in a disposable copy. On Corsair runway it named **zero active callbacks out of 14**. Meanwhile `integrate_tick` reported 10.60 µs/tick of callbacks. Ledger coverage was 156.87 of 160.74 µs. Passing closure only checks the accounting. The transition upper bound swallowed a callback's body.

[The dispatcher](../../../app/sim/aircraft_propulsion_runtime.gd#L33-L68) selects `block_aux`. The [native driver](../../../research/native-kernel/src/nk_kernel.cpp#L4609-L4621) fetches it, duplicates the prior auxiliary array, invokes the callable on accepted continuous values and rejects a malformed projection. [Liquid fuel](../../../app/sim/liquid_fuel_flight.gd#L138-L142) delegates to [coupled](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/sim/flight_session.gd#L6012-L6021) or [turbine](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/sim/flight_session.gd#L5634-L5641) code. Those three function names were absent from the callback group.

The [experimental map](../../../research/performance/godot-native-2026-12-11/aux_buckets.py) instruments all three and assigns `set_flight_tick` to [its caller](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/sim/flight_session.gd#L6731-L6741). All four expanded cases passed identity and closure. Each function listed below averaged **one entry per sampled tick**. Times are from the instrumented process only. The transition column is the remainder around direct step callbacks including wrapper costs. The [compact record](aux.csv) retains each warning and exclusive call time.

| Case | Pristine tick | Wrapped tick | Gross callback in integrator | Body time, exclusive µs/tick | Transition upper bound |
| --- | ---: | ---: | ---: | --- | ---: |
| Corsair runway, standard map | 109.62 | 160.74 | 10.60 | No named entry | 10.60 |
| Corsair runway, expanded | 114.83 | 174.73 | 15.27 | Liquid 8.97 + coupled 4.21 | 2.09 |
| Avanti trim, expanded | 103.44 | 149.39 | 17.39 | Liquid 8.14 + turbine 2.42 + rotor momentum 3.01 | 3.82 |
| Electric pack trim, expanded | 118.09 | 153.14 | 21.00 | Coupled 11.16 + pack supervisor 5.99 | 3.85 |
| Glow trim, expanded | 141.28 | 181.11 | 10.22 | Coupled 6.71 plus nested work | 2.30 |

Corsair's liquid wrapper measured **13.18 µs inclusive**. Its 4.21 µs child is already inside that number. Adding them would overstate the work. For glow, the coupled function measured 7.92 µs inclusive. `state_valid` appears under several groups and stays in caller residuals. There is no unique attribution for that method here.

The Avanti rotor callback is expected. The [binding](../../../research/native-kernel/src/nk_kernel.cpp#L3949-L3960) and [runtime check](../../../research/native-kernel/src/nk_kernel.cpp#L3987-L3997) both exclude a liquid turbine. Its stage lacks the exact rotor law decoded for the prescribed turbine. [The earlier NK-11 rows](../native-kernel/NK-11/README.md#L617-L625) label Avanti unbound. Retain the [reference call](../../../research/native-kernel/src/nk_kernel.cpp#L4291-L4305) unless a separate binding proves the inertia, sense and axis bit for bit. The [rotor equivalence suite](../../../app/tests/test_native_rotor_momentum.gd) passed 88 checks. Four of five tested aircraft bound the native law. Avanti glide counter totals showed 960 rotor callbacks in 960 kernel ticks even with the switch enabled. An auxiliary-only projection would leave this and finite-pack supervision in place.

**Observer effect.** The standard ledger raised the observed Corsair mean by 51.12 µs/tick (46.6%). Turning on one layer at a time gave whole-tick differences of +37.18 for wrappers, +38.03 for GDScript clocks and −24.09 for kernel clocks across separate runs. The negative value exposes noise. All three switch settings and the expanded case preserved the same Corsair fingerprint. Use the wrappers to identify call paths. Price a proposed change with pristine controlled runs. Never subtract the two maps' transition times as a claimed saving.

## FPV guard cost

[The driver](../../../research/performance/godot-native-2026-12-11/fpv.py) copies a minimal test project outside the checkout. It runs the original simulation script, a counter copy and a separate copy with a switch. The [probe](../../../research/performance/godot-native-2026-12-11/fpv_probe.gd) uses the electric multirotor test fixture, one disarmed tick, one armed tick and 480 ticks at 0.62 throttle. It requires every tick to advance without a crash or fault. It compares 13 equality controls and hashes the frame, previous state, inputs, loads, events, fault, pause and crash data on each tick.

| Accepted ticks | Sampled stages per tick | Calls to `var_to_bytes` in guard comparison per tick |
| ---: | ---: | ---: |
| 448 | 4 | 280 |
| 34 | 16 | 376 |

The [source derivation](physics.md#2-fpv-has-a-measurable-target-before-porting-the-plant) predicts `248 + 8 × stages` for this fixture. Continuous four-stage flight would generate 67,200 calls per simulated second in this comparison alone. That is a call count. It does not reveal elapsed time per conversion, heap traffic or the guard's exclusive cost.

The switch used direct equality for booleans and integers, byte arrays for three packed types and the original fallback elsewhere. Across 12 alternating pairs the two arms shared the switch code. Each arm used 122 warmup ticks and summed 360 single-tick elapsed times, excluding hashing. All 26 flights, including the original and count run, produced the same digest. In [the raw paired totals](fpv.json), median control minus candidate was **−48.17 µs/tick**, MAD 39.07, with only **2/12 positive**. Reject the shortcut. Neither a reliable penalty magnitude nor a C++ gain follows. This is a synthetic climb, separate from the full race replay.

## Camera and skyline

[The camera probe](../../../research/performance/godot-native-2026-12-11/skyline_probe.gd) uses the production multirotor rig and glare code, an active FPV camera, a minimal field and zero glare intensity. Each case advances 60 times at a nominal 60 Hz. The counter tracks changes of skyline instance. A 0.5 m step passes the strict 2 m rebuild threshold every fifth update. The captured output was `SKYLINE_RESULT [12,0,1,0]`.

| Camera motion | Optics | Field node | Distinct builds started |
| --- | --- | --- | ---: |
| 30 m/s straight | Current default | Yes | 12 |
| 30 m/s straight | Lens override | Yes | 0 |
| Stationary | Current default | Yes | 1 |
| 30 m/s straight | Current default | No | 0 |

A second control used a 0.25 m high box 6 m ahead. Stock mount and rest height give a 0.033 m eye height. The early capture skipped the box, but direct low-eye evaluation saw an elevation of 0.03927 radians. A pilot eye at 1.6 m was clear. Output was `LOW_CAMERA [0.033,false,0.03927231580019,true]`. This establishes the geometric counterexample. The experiment never measures mesh readback stalls, worker completion, allocation peaks or GPU time. This reproducer asserts the **old** behavior. Write regression expectations for the new optics when fixing it.

## Nitro audio window

The [probe](../../../research/performance/godot-native-2026-12-11/nitro_probe.gd) inherits the [production test helpers](../../../app/tests/test_rcv_nitro_audio.gd#L68-L77) and overrides the entry point so it writes no WAV preview. On the same 6,000 RPM input, a single request for 12,000 frames yielded 4,096 and a 1,096-frame slice. Accumulating bounded blocks yielded 12,000 frames and an 8,000-frame slice. The entire original prefix was byte-identical, all samples stayed finite and bounded, and the longer window passed the existing fundamental/subharmonic comparison. Output was `NITRO_WINDOWS [[4096,1096,12000,8000],true,true]`. Repair the test before timing the oscillator. This establishes no mixer latency or underrun rate.

## Fleet and rotor stop

The [separate analysis](rotor-stop.md) reconciles 89 paired flights and a shared mathematical refusal even though all 1,995 driver checks passed. The [depletion probe](../../../research/performance/godot-native-2026-12-11/glow_probe.gd) compares three backend/driver combinations, a traced reference control and three neighboring fixtures. See [the observations](glow.json). The general resource-event suite passed 90 checks and the glow counter suite passed 102. Neither suite guarantees this trajectory completes.

## Run the probes

On an isolated Linux host, use a complete checkout, including the top-level aircraft authoring files. Follow the [repository setup](../../../AGENTS.md), install the verified native stage for the pinned engine, import the editor project and use a fresh output directory outside the repository. Reserve space for one additional imported `app/` at a time. The [ledger guide](../../../research/native-kernel/ledger/README.md) describes the disposable copy and receipt adjustments. On a managed host use the [queue's admission procedure](../../../tools/godtest/PERFORMANCE_TOUR.md#managed-host-admission). Run performance measurements alone. The timing series above was collected with the ledger commands that these drivers wrap. Raw run files, import caches, binaries and output logs stay local.

```bash
set -eu
LAB=research/performance/godot-native-2026-12-11
OUT="$(mktemp -d)"
export XDG_DATA_HOME="$OUT/data"
mkdir -p "$XDG_DATA_HOME"
ENGINE="$(app/get-godot.sh)"
"$ENGINE" --headless --path app --audio-driver Dummy --import
python3 "$LAB/inventory.py"
python3 "$LAB/native.py" "$OUT/native" > "$OUT/native.csv"
python3 "$LAB/aux.py" "$OUT/aux" > "$OUT/aux.csv"
python3 "$LAB/fpv.py" --out "$OUT/fpv"
python3 tools/godot/run_checked.py --timeout 30 --require-text SKYLINE_RESULT --require-text LOW_CAMERA \
  -- "$ENGINE" --headless --path app --audio-driver Dummy --script "$PWD/$LAB/skyline_probe.gd"
python3 tools/godot/run_checked.py --timeout 30 --require-text NITRO_WINDOWS \
  -- "$ENGINE" --headless --path app --audio-driver Dummy --script "$PWD/$LAB/nitro_probe.gd"
python3 tools/godot/run_checked.py --timeout 260 --require-text GLOW_CONTROL_DONE \
  -- "$ENGINE" --headless --path app --audio-driver Dummy --script "$PWD/$LAB/glow_probe.gd"
```

Use `--summarize-only` on the native or auxiliary driver with its existing output directory to recheck the verdicts and regenerate the CSV. The auxiliary driver discards the large copied projects. Source edits that invalidate exact text substitutions, receipt verification, the canonical map or baseline counters warrant re-review. Run the historical probes from the audit branch for comparison. For the original source in a separate checkout, copy only the probe directory to the same relative path. Do not adapt the expected results to a candidate without first explaining the observed change.

## Verification record

| Check | Result and limits |
| --- | --- |
| Offline tool tests | 351 God Test, 297 performance and 30 + 22 + 15 ledger tests passed, **715 total**. The first pass skipped five optional fixtures. Supplying the real Godot and portable fixture paths exercised all five on rerun. |
| Standalone native control | Local GCC 14.2 with undefined-behavior sanitizer passed 40 glow rejection boundary checks. Separate from the locked extension. |
| [Native method statistics](../../../app/tests/test_native_method_stats.gd) | Explicit native requirement. 59 checks, including 960 integrated ticks each for glow, Corsair and finite-pack electric. |
| [Race replay](../../../app/tests/test_race_session_replay.gd) | Three laps, all 16,374 ticks recorded and replayed exactly, including the final lap durations. Same-build test, separate from the synthetic climb. |
| Session, observer and service checks | Framed sampling, endpoint transition, multirotor session, graded crashes, native endpoint facts, native statistics sample, incident hold, RC input, telemetry admission and controller pause recovery passed. Controller initially timed out with missing authoring inputs in a sparse checkout. Restoring the data produced 60/60 without a code change. |
| Rendering and ground contracts | Frame phases, sun optics, skyline, RT scene geometry and road batch passed. The headless skyline suite skipped MultiMesh tree transforms. The road batch exercised the script adapter. The separate ground binary and real graphics device were outside this run. |
| Current-base checks | [Native guards](../../../app/tests/test_native_guard_call.gd) passed 13,927 checks over 1,388 rows including 719 refusals. [Tick context](../../../app/tests/test_native_tick_context.gd) passed 111 checks. [Shadow parts](../../../app/tests/test_native_shadow_parts.gd) passed its 400-round equivalence comparison and switch-off control. |

For offline verification from the repository root, retain the shell variables above.

```bash
export OPENRC_LEDGER_GODOT="$ENGINE" OPENRC_LEDGER_SCRATCH="$OUT"
export OPENRC_SUSTAINED_TEST_GODOT="$ENGINE"
export OPENRC_PAIR_EXPORT_TEST_MODULE="$PWD/research/native-kernel/test_pair_export_integration.py"
python3 -m unittest discover -s tools/godtest -p 'test_*.py'
python3 -m unittest discover -s research/performance -p 'test_*.py'
for module in instrument reduce switch_ab
do
  python3 "research/native-kernel/ledger/test_$module.py"
done
g++ -std=c++17 -O2 -fno-fast-math -ffp-contract=off -fsanitize=undefined -fno-sanitize-recover=all \
  research/native-kernel/test_glow_rejection_boundaries.cpp -o "$OUT/glow"
"$OUT/glow"
for suite in frame_phases sun_skyline sun_optics sf_framed_sampled endpoint_transition mr_session \
  mr_graded_crashes race_session_replay native_endpoint_facts native_stats_sample accident_ledger_hold \
  controller_pause_recovery rc_input rcv_road_batch telemetry_admission rt_scene_geometry \
  native_method_stats native_guard_call native_tick_context native_shadow_parts native_tick_driver native_rotor_momentum \
  resource_event_step glow_event_counters
do
  python3 tools/godot/run_checked.py --out-dir "$OUT/checks/$suite" --timeout 1000 \
    -- "$ENGINE" --headless --path app --audio-driver Dummy --script "res://tests/test_$suite.gd" -- --require-native
done
```

Read the per-suite completion markers and explicit skip messages in the logs. A zero exit code alone does not establish that the native path ran. For the deferred hardware work use the [complete tour](../../../tools/godtest/PERFORMANCE_TOUR.md#run-the-complete-workload) and the [case matrix and exit criteria](../../plans/godot-native-boundaries.md).
