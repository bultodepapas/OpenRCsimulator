# NK-10 ledger row: jensen-das-ugly-stik-60 / runway / native

14400 sampled ticks after 2400 warmup; kernel timing on; fingerprint `8c172be370cb3cac…`; valid for record: **True**.

## Tick

| Series | mean | p50 | p95 | p99 | max | Gate P (p95 of 120-tick means) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ledger root (`simulation.step`) | 145.37 | 144 | 152 | 169 | 258 | 147.08 |
| Probe Simulation stopwatch | 147.88 | 146 | 155 | 172 | 262 | 149.58 |
| Probe session + simulation | 201.61 | 200 | 210 | 229 | 341 | 203.71 |
| Pristine Simulation stopwatch | 102.93 | 101 | 110 | 122 | 201 | 104.22 |
| Pristine session + simulation | 135.98 | 134 | 145 | 160 | 260 | 138.02 |

## Split of the ledger's exclusive time (µs per tick)

| Part | kind | µs/tick |
| --- | --- | ---: |
| Kernel, called directly from Simulation transaction (measured) | measured | 27.99 |
| Callback transition around step's direct kernel calls (upper bound) | upper bound | 4.19 |
| Kernel, called from crossing wrappers (measured) | measured | 18.35 |
| Kernel, called from session/callback/observer buckets (measured) | measured | 0.00 |
| Crossing and marshalling (residual) | residual | 23.84 |
| Simulation transaction GDScript + step's direct-call marshalling (upper bound) | upper bound | 35.00 |
| Session GDScript (residual) | residual | 77.35 |
| Kernel callbacks, GDScript (residual) | residual | 5.44 |
| Observers (residual) | residual | 5.10 |
| **Sum (ledger exclusive time)** | check | 197.26 |

Direct kernel crossings from `Simulation.step`: 32.18 µs/tick (kernel time measured; the transition is an upper bound; the argument marshalling of these calls is not separable and stays in the transaction upper bound. Not additive with the partition (both lines are already in it)).

Definitions:

- Kernel, called directly from Simulation transaction (measured): measured: kernel self + engine reads of methods only Simulation transaction buckets call directly (integrate_tick, arrays_finite, inertia_cached, ...).
- Callback transition around step's direct kernel calls (upper bound): residual, upper bound: callback_ns of those methods minus the inclusive time of callback buckets entered directly under the tick root; the kernel-to-GDScript transition around each callback, wrapper entry bookkeeping and any unwrapped callback body.
- Kernel, called from crossing wrappers (measured): measured: kernel self + engine reads of methods only crossing buckets call.
- Kernel, called from session/callback/observer buckets (measured): measured: kernel self + engine reads of methods only session, callback or observer buckets call.
- Crossing and marshalling (residual): residual: crossing-group exclusive time minus its kernel time; GDScript wrapper work, argument marshalling and kernel-to-GDScript transitions of the crossing calls.
- Simulation transaction GDScript + step's direct-call marshalling (upper bound): residual, upper bound: Simulation transaction exclusive time minus its direct kernel time and the callback transition; Simulation's own GDScript (guards, dispatch, commit, remember, publication) plus the argument marshalling of step's direct kernel calls, which cannot be separated here.
- Session GDScript (residual): residual: session-group exclusive time minus its kernel time.
- Kernel callbacks, GDScript (residual): residual: callback-group exclusive time minus its kernel time.
- Observers (residual): residual: observer-group exclusive time minus its kernel time.

## Groups (µs per tick)

| Group | buckets called | exclusive | under root | outside root | kernel |
| --- | ---: | ---: | ---: | ---: | ---: |
| transaction | 6/21 | 67.18 | 67.18 | 0.00 | 27.99 |
| session | 11/13 | 77.35 | 31.50 | 45.86 | 0.00 |
| crossing | 9/33 | 42.19 | 36.16 | 6.03 | 18.35 |
| callback | 2/14 | 5.44 | 5.44 | 0.00 | 0.00 |
| observer | 1/19 | 5.10 | 5.10 | 0.00 | 0.00 |

## Buckets called in the window

| Bucket | group | calls/tick | exclusive µs/tick | inclusive µs/tick | kernel µs/tick | max µs |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `simulation.step` | transaction | 1.000 | 53.39 | 145.37 | 27.92 | 258 |
| `simulation._commit_step` | transaction | 1.000 | 5.46 | 22.45 | 0.00 | 75 |
| `simulation._configuration_is_valid` | transaction | 1.000 | 3.62 | 3.62 | 0.00 | 31 |
| `simulation._native_integrator` | transaction | 1.000 | 2.34 | 2.34 | 0.00 | 15 |
| `simulation._remember_valid_state` | transaction | 1.000 | 1.34 | 1.34 | 0.00 | 24 |
| `simulation._refresh_inertia_inverse` | transaction | 1.000 | 1.02 | 1.02 | 0.07 | 23 |
| `flight_session._session_after_input` | session | 1.000 | 17.65 | 35.45 | 0.00 | 73 |
| `flight_session._clear_contact_step` | session | 1.000 | 11.81 | 14.79 | 0.00 | 44 |
| `flight_session._kernel_pre_step` | session | 1.000 | 9.77 | 42.31 | 0.00 | 88 |
| `flight_session._physics_process` | session | 1.000 | 9.63 | 51.89 | 0.00 | 96 |
| `flight_session._inputs` | session | 1.000 | 6.81 | 6.81 | 0.00 | 40 |
| `flight_session._native_hull_guard` | session | 2.000 | 6.54 | 8.97 | 0.00 | 35 |
| `flight_session._check_prop_strike` | session | 1.000 | 5.45 | 6.66 | 0.00 | 37 |
| `flight_session._guard_gear_collapsed` | session | 1.000 | 3.09 | 5.15 | 0.00 | 28 |
| `flight_session._refresh_soft_contacts` | session | 1.000 | 2.78 | 7.36 | 0.00 | 31 |
| `flight_session._observe_contact_tick` | session | 1.000 | 2.55 | 9.91 | 0.00 | 34 |
| `flight_session._drop_tick_facts` | session | 2.000 | 1.28 | 1.28 | 0.00 | 27 |
| `native_stage.configuration_matches` | crossing | 1.000 | 17.42 | 18.10 | 13.66 | 61 |
| `native_stage.pre_step` | crossing | 1.000 | 9.80 | 9.80 | 2.92 | 46 |
| `native_stage.tick_context` | crossing | 1.000 | 4.01 | 4.01 | 0.00 | 27 |
| `native_stage.clear_contact_step` | crossing | 1.000 | 2.99 | 2.99 | 0.30 | 28 |
| `native_stage.hull_guard` | crossing | 2.000 | 2.43 | 2.43 | 0.29 | 23 |
| `native_stage.guard_collapsed` | crossing | 1.000 | 2.06 | 2.06 | 1.04 | 10 |
| `native_stage.state_valid` | crossing | 2.000 | 1.60 | 1.60 | 0.00 | 8 |
| `native_stage.prop_strike_clear` | crossing | 1.000 | 1.21 | 1.21 | 0.06 | 7 |
| `native_stage._macos_domain_matches` | crossing | 1.000 | 0.67 | 0.67 | 0.00 | 7 |
| `flight_session.rotor_momentum` | callback | 1.000 | 2.73 | 2.73 | 0.00 | 25 |
| `flight_session._resolve_collision_step` | callback | 1.000 | 2.71 | 17.51 | 0.00 | 56 |
| `flight_session._on_sim_stepped` | observer | 1.000 | 5.10 | 15.65 | 0.00 | 53 |

## Kernel methods (NativeStage)

per bound method (nk_method_timing.hpp): self = total - callback - engine; engine = wrapped engine property reads; nested (kernel methods re-entered from this method's callbacks) is already inside callback or engine. A bucket that calls a method is charged self + engine; its GDScript callbacks are timed in their own buckets.

| Method | calls/tick | self | callback | engine | nested | max µs | buckets |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `arrays_finite` | 1.000 | 0.10 | 0.00 | 0.00 | 0.00 | 4.8 | simulation.step |
| `configuration_guard_matches` | 1.000 | 8.70 | 0.00 | 0.00 | 0.00 | 33.2 | native_stage.configuration_matches |
| `inertia_cached` | 1.000 | 0.07 | 0.00 | 0.00 | 0.00 | 21.9 | simulation._refresh_inertia_inverse |
| `integrate_tick` | 1.000 | 26.46 | 24.43 | 1.36 | 0.30 | 107.6 | simulation.step |
| `pre_step` | 1.000 | 2.92 | 0.00 | 0.00 | 0.00 | 25.3 | native_stage.pre_step |
| `set_tick_context` | 1.000 | 0.07 | 0.00 | 0.00 | 0.00 | 0.9 | native_stage.tick_context, electric_adapter.set_context, liquid_adapter.set_context, glow_adapter.set_context, prescribed_adapter.set_context |
| `stage_contact_clear` | 1.000 | 0.30 | 0.00 | 0.00 | 0.00 | 9.8 | native_stage.clear_contact_step |
| `stage_guard_collapsed` | 1.000 | 1.04 | 0.00 | 0.00 | 0.00 | 6.5 | native_stage.guard_collapsed |
| `stage_hull_guard` | 2.000 | 0.29 | 0.00 | 0.00 | 0.00 | 5.6 | native_stage.hull_guard |
| `stage_prop_strike_clear` | 1.000 | 0.06 | 0.00 | 0.00 | 0.00 | 0.8 | native_stage.prop_strike_clear |
| `state_valid` | 3.000 | 0.10 | 0.00 | 0.00 | 0.00 | 1.2 | simulation.step, native_stage.state_valid |
| `weather_guard_matches` | 1.000 | 4.96 | 0.00 | 0.00 | 0.00 | 36.2 | native_stage.configuration_matches |

## Closure and coverage

- Within root: sum of exclusive 2093346 µs vs root inclusive 2093346 µs; flag False.
- Independent: root inclusive vs the stopwatch around the same call differ by -1.69%; flag False.
- Whole tick: 201.61 µs/tick; covered (root + flight_session._physics_process) 197.26; uncovered 4.35 µs/tick; flag False (limit 5%).
- Root inline self (upper bound): 21.28 µs/tick = 10.56% of the tick; limit 15%; flag False.
- Root self 53.39 µs/tick = kernel 27.92 + callback transition 4.19 + inline GDScript 21.28 (upper bound).

## Overhead (µs per tick; Simulation stopwatch mean / whole-tick mean)

- GDScript wrappers: 15.01 / 22.44 (--off minus --pristine: wrappers present, all timing off, versus the pristine app).
- GDScript timing: 28.60 / 41.25 (--kernel-off minus --off: GDScript ledger timing on versus off, kernel timers off in both).
- Kernel timers: 1.34 / 1.95 (--probe minus --kernel-off: kernel timers on versus off, GDScript ledger on in both).
- Total: 44.94 / 65.63 (--probe minus --pristine).
- Runs supplied: probe, kernel_off, off, pristine. single-run differences between separate processes; host noise is not removed.

## Errors and warnings

- Warning: kernel methods called from buckets of several groups stay inside those buckets' residuals: state_valid

## Not covered

- Headless detached session (session_probe): no rendering, audio, OS input, real-time pacing or frame cost.
- Presentation observers are not connected; observer buckets show only what this workload connects (normally FlightSession._on_sim_stepped).
- Time.get_ticks_usec has 1 microsecond resolution: buckets of a few microseconds per call carry rounding, and wrapper bookkeeping between clock reads is charged to the parent bucket.
- Argument marshalling of a call into the kernel happens before the kernel's timer starts and is not measured on its own: it stays in the calling bucket's GDScript residual (an upper bound).
- One aircraft, case and backend per row; the backend is the one the probe observed.
- A measurement for the NK-10 record, not a qualification or a Gate P verdict on the accepted host.
