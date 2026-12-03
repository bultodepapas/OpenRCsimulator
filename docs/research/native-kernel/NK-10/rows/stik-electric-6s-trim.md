# NK-10 ledger row: stik-electric-6s / trim / native

14400 sampled ticks after 2400 warmup; kernel timing on; fingerprint `6d2eeab960d6c7e6…`; valid for record: **True**.

## Tick

| Series | mean | p50 | p95 | p99 | max | Gate P (p95 of 120-tick means) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ledger root (`simulation.step`) | 174.36 | 173 | 182 | 199 | 332 | 176.62 |
| Probe Simulation stopwatch | 176.92 | 175 | 185 | 201 | 335 | 179.20 |
| Probe session + simulation | 230.49 | 228 | 241 | 260 | 412 | 233.57 |
| Pristine Simulation stopwatch | 121.76 | 121 | 128 | 138 | 209 | 123.12 |
| Pristine session + simulation | 155.68 | 154 | 162 | 173 | 266 | 157.44 |

## Split of the ledger's exclusive time (µs per tick)

| Part | kind | µs/tick |
| --- | --- | ---: |
| Kernel, called directly from Simulation transaction (measured) | measured | 18.24 |
| Callback transition around step's direct kernel calls (upper bound) | upper bound | 21.82 |
| Kernel, called from crossing wrappers (measured) | measured | 17.77 |
| Kernel, called from session/callback/observer buckets (measured) | measured | 0.00 |
| Crossing and marshalling (residual) | residual | 26.94 |
| Simulation transaction GDScript + step's direct-call marshalling (upper bound) | upper bound | 36.30 |
| Session GDScript (residual) | residual | 77.58 |
| Kernel callbacks, GDScript (residual) | residual | 22.22 |
| Observers (residual) | residual | 5.23 |
| **Sum (ledger exclusive time)** | check | 226.10 |

Direct kernel crossings from `Simulation.step`: 40.06 µs/tick (kernel time measured; the transition is an upper bound; the argument marshalling of these calls is not separable and stays in the transaction upper bound. Not additive with the partition (both lines are already in it)).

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
| transaction | 6/21 | 76.36 | 76.36 | 0.00 | 18.24 |
| session | 11/13 | 77.58 | 30.64 | 46.93 | 0.00 |
| crossing | 9/33 | 44.71 | 39.90 | 4.82 | 17.77 |
| callback | 4/14 | 22.22 | 22.22 | 0.00 | 0.00 |
| observer | 1/19 | 5.23 | 5.23 | 0.00 | 0.00 |

## Buckets called in the window

| Bucket | group | calls/tick | exclusive µs/tick | inclusive µs/tick | kernel µs/tick | max µs |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `simulation.step` | transaction | 1.000 | 61.65 | 174.36 | 18.17 | 332 |
| `simulation._commit_step` | transaction | 1.000 | 5.78 | 23.08 | 0.00 | 53 |
| `simulation._configuration_is_valid` | transaction | 1.000 | 3.69 | 3.69 | 0.00 | 20 |
| `simulation._native_integrator` | transaction | 1.000 | 2.87 | 2.87 | 0.00 | 17 |
| `simulation._remember_valid_state` | transaction | 1.000 | 1.31 | 1.31 | 0.00 | 16 |
| `simulation._refresh_inertia_inverse` | transaction | 1.000 | 1.06 | 1.06 | 0.07 | 34 |
| `flight_session._session_after_input` | session | 1.000 | 17.90 | 35.40 | 0.00 | 66 |
| `flight_session._clear_contact_step` | session | 1.000 | 10.87 | 13.88 | 0.00 | 44 |
| `flight_session._kernel_pre_step` | session | 1.000 | 9.66 | 45.90 | 0.00 | 92 |
| `flight_session._physics_process` | session | 1.000 | 9.51 | 51.75 | 0.00 | 99 |
| `flight_session._inputs` | session | 1.000 | 6.84 | 6.84 | 0.00 | 24 |
| `flight_session._native_hull_guard` | session | 2.000 | 6.73 | 9.12 | 0.00 | 26 |
| `flight_session._check_prop_strike` | session | 1.000 | 6.32 | 6.32 | 0.00 | 25 |
| `flight_session._guard_gear_collapsed` | session | 1.000 | 3.09 | 5.15 | 0.00 | 29 |
| `flight_session._refresh_soft_contacts` | session | 1.000 | 2.80 | 7.55 | 0.00 | 30 |
| `flight_session._observe_contact_tick` | session | 1.000 | 2.59 | 10.14 | 0.00 | 32 |
| `flight_session._drop_tick_facts` | session | 2.000 | 1.26 | 1.26 | 0.00 | 15 |
| `native_stage.configuration_matches` | crossing | 1.000 | 18.75 | 19.44 | 14.97 | 43 |
| `native_stage.pre_step` | crossing | 1.000 | 8.18 | 8.18 | 1.22 | 30 |
| `electric_adapter.set_context` | crossing | 1.000 | 4.31 | 4.31 | 0.00 | 22 |
| `native_stage.tick_context` | crossing | 1.000 | 3.68 | 7.99 | 0.00 | 30 |
| `native_stage.clear_contact_step` | crossing | 1.000 | 3.01 | 3.01 | 0.29 | 33 |
| `native_stage.hull_guard` | crossing | 2.000 | 2.39 | 2.39 | 0.16 | 23 |
| `native_stage.guard_collapsed` | crossing | 1.000 | 2.06 | 2.06 | 1.05 | 17 |
| `native_stage.state_valid` | crossing | 2.000 | 1.64 | 1.64 | 0.00 | 17 |
| `native_stage._macos_domain_matches` | crossing | 1.000 | 0.69 | 0.69 | 0.00 | 7 |
| `flight_session.native_electric_step_plan` | callback | 1.000 | 8.31 | 8.31 | 0.00 | 31 |
| `flight_session._supervise_pack` | callback | 1.000 | 7.97 | 7.97 | 0.00 | 25 |
| `flight_session.rotor_momentum` | callback | 1.000 | 3.20 | 3.20 | 0.00 | 25 |
| `flight_session._resolve_collision_step` | callback | 1.000 | 2.74 | 16.62 | 0.00 | 48 |
| `flight_session._on_sim_stepped` | observer | 1.000 | 5.23 | 15.99 | 0.00 | 39 |

## Kernel methods (NativeStage)

per bound method (nk_method_timing.hpp): self = total - callback - engine; engine = wrapped engine property reads; nested (kernel methods re-entered from this method's callbacks) is already inside callback or engine. A bucket that calls a method is charged self + engine; its GDScript callbacks are timed in their own buckets.

| Method | calls/tick | self | callback | engine | nested | max µs | buckets |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `arrays_finite` | 1.000 | 0.12 | 0.00 | 0.00 | 0.00 | 0.8 | simulation.step |
| `configuration_guard_matches` | 1.000 | 9.91 | 0.00 | 0.00 | 0.00 | 27.1 | native_stage.configuration_matches |
| `inertia_cached` | 1.000 | 0.07 | 0.00 | 0.00 | 0.00 | 0.4 | simulation._refresh_inertia_inverse |
| `integrate_tick` | 1.000 | 16.66 | 57.92 | 1.39 | 0.29 | 150.5 | simulation.step |
| `pre_step` | 1.000 | 1.22 | 0.00 | 0.00 | 0.00 | 22.0 | native_stage.pre_step |
| `set_power_context` | 1.000 | 0.02 | 0.00 | 0.00 | 0.00 | 0.4 | electric_adapter.set_context, liquid_adapter.set_context, prescribed_adapter.set_context |
| `set_tick_context` | 1.000 | 0.07 | 0.00 | 0.00 | 0.00 | 4.7 | native_stage.tick_context, electric_adapter.set_context, liquid_adapter.set_context, glow_adapter.set_context, prescribed_adapter.set_context |
| `stage_contact_clear` | 1.000 | 0.29 | 0.00 | 0.00 | 0.00 | 4.8 | native_stage.clear_contact_step |
| `stage_guard_collapsed` | 1.000 | 1.05 | 0.00 | 0.00 | 0.00 | 16.1 | native_stage.guard_collapsed |
| `stage_hull_guard` | 2.000 | 0.16 | 0.00 | 0.00 | 0.00 | 4.8 | native_stage.hull_guard |
| `state_valid` | 3.000 | 0.10 | 0.00 | 0.00 | 0.00 | 0.8 | simulation.step, native_stage.state_valid |
| `weather_guard_matches` | 1.000 | 5.06 | 0.00 | 0.00 | 0.00 | 21.2 | native_stage.configuration_matches |

## Closure and coverage

- Within root: sum of exclusive 2510714 µs vs root inclusive 2510714 µs; flag False.
- Independent: root inclusive vs the stopwatch around the same call differ by -1.45%; flag False.
- Whole tick: 230.49 µs/tick; covered (root + flight_session._physics_process) 226.10; uncovered 4.38 µs/tick; flag False (limit 5%).
- Root inline self (upper bound): 21.66 µs/tick = 9.40% of the tick; limit 15%; flag False.
- Root self 61.65 µs/tick = kernel 18.17 + callback transition 21.82 + inline GDScript 21.66 (upper bound).

## Overhead (µs per tick; Simulation stopwatch mean / whole-tick mean)

- GDScript wrappers: 19.28 / 26.54 (--off minus --pristine: wrappers present, all timing off, versus the pristine app).
- GDScript timing: 34.10 / 45.85 (--kernel-off minus --off: GDScript ledger timing on versus off, kernel timers off in both).
- Kernel timers: 1.78 / 2.42 (--probe minus --kernel-off: kernel timers on versus off, GDScript ledger on in both).
- Total: 55.17 / 74.81 (--probe minus --pristine).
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
