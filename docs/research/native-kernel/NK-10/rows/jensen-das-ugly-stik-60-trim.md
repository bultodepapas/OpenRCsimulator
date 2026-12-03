# NK-10 ledger row: jensen-das-ugly-stik-60 / trim / native

14400 sampled ticks after 2400 warmup; kernel timing on; fingerprint `2e890317f8ae28de…`; valid for record: **True**.

## Tick

| Series | mean | p50 | p95 | p99 | max | Gate P (p95 of 120-tick means) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ledger root (`simulation.step`) | 128.81 | 127 | 135 | 148 | 240 | 130.44 |
| Probe Simulation stopwatch | 131.33 | 130 | 138 | 151 | 243 | 133.01 |
| Probe session + simulation | 184.50 | 183 | 192 | 209 | 334 | 186.91 |
| Pristine Simulation stopwatch | 84.77 | 84 | 90 | 105 | 176 | 86.21 |
| Pristine session + simulation | 118.76 | 117 | 125 | 144 | 234 | 120.95 |

## Split of the ledger's exclusive time (µs per tick)

| Part | kind | µs/tick |
| --- | --- | ---: |
| Kernel, called directly from Simulation transaction (measured) | measured | 13.51 |
| Callback transition around step's direct kernel calls (upper bound) | upper bound | 4.15 |
| Kernel, called from crossing wrappers (measured) | measured | 16.25 |
| Kernel, called from session/callback/observer buckets (measured) | measured | 0.00 |
| Crossing and marshalling (residual) | residual | 22.61 |
| Simulation transaction GDScript + step's direct-call marshalling (upper bound) | upper bound | 34.99 |
| Session GDScript (residual) | residual | 78.20 |
| Kernel callbacks, GDScript (residual) | residual | 5.42 |
| Observers (residual) | residual | 5.06 |
| **Sum (ledger exclusive time)** | check | 180.18 |

Direct kernel crossings from `Simulation.step`: 17.66 µs/tick (kernel time measured; the transition is an upper bound; the argument marshalling of these calls is not separable and stays in the transaction upper bound. Not additive with the partition (both lines are already in it)).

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
| transaction | 6/21 | 52.64 | 52.64 | 0.00 | 13.51 |
| session | 11/13 | 78.20 | 31.57 | 46.63 | 0.00 |
| crossing | 8/33 | 38.86 | 34.12 | 4.74 | 16.25 |
| callback | 2/14 | 5.42 | 5.42 | 0.00 | 0.00 |
| observer | 1/19 | 5.06 | 5.06 | 0.00 | 0.00 |

## Buckets called in the window

| Bucket | group | calls/tick | exclusive µs/tick | inclusive µs/tick | kernel µs/tick | max µs |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `simulation.step` | transaction | 1.000 | 38.82 | 128.81 | 13.44 | 240 |
| `simulation._commit_step` | transaction | 1.000 | 5.48 | 22.43 | 0.00 | 50 |
| `simulation._configuration_is_valid` | transaction | 1.000 | 3.63 | 3.63 | 0.00 | 27 |
| `simulation._native_integrator` | transaction | 1.000 | 2.38 | 2.38 | 0.00 | 17 |
| `simulation._remember_valid_state` | transaction | 1.000 | 1.32 | 1.32 | 0.00 | 17 |
| `simulation._refresh_inertia_inverse` | transaction | 1.000 | 1.02 | 1.02 | 0.07 | 16 |
| `flight_session._session_after_input` | session | 1.000 | 17.76 | 35.14 | 0.00 | 72 |
| `flight_session._clear_contact_step` | session | 1.000 | 11.70 | 14.61 | 0.00 | 36 |
| `flight_session._kernel_pre_step` | session | 1.000 | 9.93 | 40.51 | 0.00 | 77 |
| `flight_session._physics_process` | session | 1.000 | 9.47 | 51.37 | 0.00 | 99 |
| `flight_session._inputs` | session | 1.000 | 6.75 | 6.75 | 0.00 | 34 |
| `flight_session._native_hull_guard` | session | 2.000 | 6.64 | 8.97 | 0.00 | 27 |
| `flight_session._check_prop_strike` | session | 1.000 | 6.25 | 6.25 | 0.00 | 30 |
| `flight_session._guard_gear_collapsed` | session | 1.000 | 3.11 | 5.14 | 0.00 | 24 |
| `flight_session._refresh_soft_contacts` | session | 1.000 | 2.79 | 7.39 | 0.00 | 24 |
| `flight_session._observe_contact_tick` | session | 1.000 | 2.56 | 9.94 | 0.00 | 26 |
| `flight_session._drop_tick_facts` | session | 2.000 | 1.23 | 1.23 | 0.00 | 28 |
| `native_stage.configuration_matches` | crossing | 1.000 | 17.41 | 18.07 | 13.64 | 47 |
| `native_stage.pre_step` | crossing | 1.000 | 7.93 | 7.93 | 1.10 | 25 |
| `native_stage.tick_context` | crossing | 1.000 | 3.96 | 3.96 | 0.00 | 21 |
| `native_stage.clear_contact_step` | crossing | 1.000 | 2.91 | 2.91 | 0.27 | 18 |
| `native_stage.hull_guard` | crossing | 2.000 | 2.33 | 2.33 | 0.15 | 18 |
| `native_stage.guard_collapsed` | crossing | 1.000 | 2.03 | 2.03 | 1.02 | 21 |
| `native_stage.state_valid` | crossing | 2.000 | 1.62 | 1.62 | 0.00 | 15 |
| `native_stage._macos_domain_matches` | crossing | 1.000 | 0.67 | 0.67 | 0.00 | 15 |
| `flight_session.rotor_momentum` | callback | 1.000 | 2.73 | 2.73 | 0.00 | 19 |
| `flight_session._resolve_collision_step` | callback | 1.000 | 2.69 | 17.31 | 0.00 | 43 |
| `flight_session._on_sim_stepped` | observer | 1.000 | 5.06 | 15.62 | 0.00 | 32 |

## Kernel methods (NativeStage)

per bound method (nk_method_timing.hpp): self = total - callback - engine; engine = wrapped engine property reads; nested (kernel methods re-entered from this method's callbacks) is already inside callback or engine. A bucket that calls a method is charged self + engine; its GDScript callbacks are timed in their own buckets.

| Method | calls/tick | self | callback | engine | nested | max µs | buckets |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `arrays_finite` | 1.000 | 0.10 | 0.00 | 0.00 | 0.00 | 4.3 | simulation.step |
| `configuration_guard_matches` | 1.000 | 8.77 | 0.00 | 0.00 | 0.00 | 25.0 | native_stage.configuration_matches |
| `inertia_cached` | 1.000 | 0.07 | 0.00 | 0.00 | 0.00 | 0.4 | simulation._refresh_inertia_inverse |
| `integrate_tick` | 1.000 | 11.99 | 24.18 | 1.36 | 0.27 | 76.3 | simulation.step |
| `pre_step` | 1.000 | 1.10 | 0.00 | 0.00 | 0.00 | 17.0 | native_stage.pre_step |
| `set_tick_context` | 1.000 | 0.07 | 0.00 | 0.00 | 0.00 | 0.7 | native_stage.tick_context, electric_adapter.set_context, liquid_adapter.set_context, glow_adapter.set_context, prescribed_adapter.set_context |
| `stage_contact_clear` | 1.000 | 0.27 | 0.00 | 0.00 | 0.00 | 5.0 | native_stage.clear_contact_step |
| `stage_guard_collapsed` | 1.000 | 1.02 | 0.00 | 0.00 | 0.00 | 19.1 | native_stage.guard_collapsed |
| `stage_hull_guard` | 2.000 | 0.15 | 0.00 | 0.00 | 0.00 | 6.5 | native_stage.hull_guard |
| `state_valid` | 3.000 | 0.10 | 0.00 | 0.00 | 0.00 | 0.7 | simulation.step, native_stage.state_valid |
| `weather_guard_matches` | 1.000 | 4.87 | 0.00 | 0.00 | 0.00 | 30.0 | native_stage.configuration_matches |

## Closure and coverage

- Within root: sum of exclusive 1854907 µs vs root inclusive 1854907 µs; flag False.
- Independent: root inclusive vs the stopwatch around the same call differ by -1.92%; flag False.
- Whole tick: 184.50 µs/tick; covered (root + flight_session._physics_process) 180.18; uncovered 4.32 µs/tick; flag False (limit 5%).
- Root inline self (upper bound): 21.23 µs/tick = 11.51% of the tick; limit 15%; flag False.
- Root self 38.82 µs/tick = kernel 13.44 + callback transition 4.15 + inline GDScript 21.23 (upper bound).

## Overhead (µs per tick; Simulation stopwatch mean / whole-tick mean)

- GDScript wrappers: 16.33 / 23.43 (--off minus --pristine: wrappers present, all timing off, versus the pristine app).
- GDScript timing: 30.79 / 43.17 (--kernel-off minus --off: GDScript ledger timing on versus off, kernel timers off in both).
- Kernel timers: -0.56 / -0.86 (--probe minus --kernel-off: kernel timers on versus off, GDScript ledger on in both).
- Total: 46.57 / 65.74 (--probe minus --pristine).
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
