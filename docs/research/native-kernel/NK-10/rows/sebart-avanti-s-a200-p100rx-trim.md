# NK-10 ledger row: sebart-avanti-s-a200-p100rx / trim / native

14400 sampled ticks after 2400 warmup; kernel timing on; fingerprint `a05761144441e4d0…`; valid for record: **True**.

## Tick

| Series | mean | p50 | p95 | p99 | max | Gate P (p95 of 120-tick means) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ledger root (`simulation.step`) | 165.27 | 163 | 174 | 190 | 281 | 167.71 |
| Probe Simulation stopwatch | 167.77 | 166 | 177 | 193 | 284 | 170.19 |
| Probe session + simulation | 209.48 | 207 | 220 | 238 | 355 | 212.43 |
| Pristine Simulation stopwatch | 118.20 | 117 | 124 | 137 | 637 | 120.54 |
| Pristine session + simulation | 144.71 | 143 | 152 | 166 | 663 | 147.50 |

## Split of the ledger's exclusive time (µs per tick)

| Part | kind | µs/tick |
| --- | --- | ---: |
| Kernel, called directly from Simulation transaction (measured) | measured | 17.09 |
| Callback transition around step's direct kernel calls (upper bound) | upper bound | 10.19 |
| Kernel, called from crossing wrappers (measured) | measured | 20.32 |
| Kernel, called from session/callback/observer buckets (measured) | measured | 0.00 |
| Crossing and marshalling (residual) | residual | 31.93 |
| Simulation transaction GDScript + step's direct-call marshalling (upper bound) | upper bound | 36.50 |
| Session GDScript (residual) | residual | 78.08 |
| Kernel callbacks, GDScript (residual) | residual | 5.86 |
| Observers (residual) | residual | 5.19 |
| **Sum (ledger exclusive time)** | check | 205.17 |

Direct kernel crossings from `Simulation.step`: 27.29 µs/tick (kernel time measured; the transition is an upper bound; the argument marshalling of these calls is not separable and stays in the transaction upper bound. Not additive with the partition (both lines are already in it)).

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
| transaction | 6/21 | 63.78 | 63.78 | 0.00 | 17.09 |
| session | 11/13 | 78.08 | 41.98 | 36.10 | 0.00 |
| crossing | 9/33 | 52.25 | 48.45 | 3.80 | 20.32 |
| callback | 2/14 | 5.86 | 5.86 | 0.00 | 0.00 |
| observer | 1/19 | 5.19 | 5.19 | 0.00 | 0.00 |

## Buckets called in the window

| Bucket | group | calls/tick | exclusive µs/tick | inclusive µs/tick | kernel µs/tick | max µs |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `simulation.step` | transaction | 1.000 | 48.86 | 165.27 | 17.02 | 281 |
| `simulation._commit_step` | transaction | 1.000 | 5.68 | 22.96 | 0.00 | 44 |
| `simulation._configuration_is_valid` | transaction | 1.000 | 4.38 | 4.38 | 0.00 | 29 |
| `simulation._native_integrator` | transaction | 1.000 | 2.45 | 2.45 | 0.00 | 18 |
| `simulation._remember_valid_state` | transaction | 1.000 | 1.34 | 1.34 | 0.00 | 17 |
| `simulation._refresh_inertia_inverse` | transaction | 1.000 | 1.08 | 1.08 | 0.07 | 8 |
| `flight_session._clear_contact_step` | session | 1.000 | 22.14 | 25.28 | 0.00 | 55 |
| `flight_session._session_after_input` | session | 1.000 | 15.87 | 23.72 | 0.00 | 69 |
| `flight_session._kernel_pre_step` | session | 1.000 | 9.76 | 54.40 | 0.00 | 102 |
| `flight_session._physics_process` | session | 1.000 | 9.51 | 39.90 | 0.00 | 89 |
| `flight_session._inputs` | session | 1.000 | 6.67 | 6.67 | 0.00 | 28 |
| `flight_session._native_hull_guard` | session | 1.000 | 3.46 | 4.76 | 0.00 | 20 |
| `flight_session._guard_gear_collapsed` | session | 1.000 | 3.39 | 5.58 | 0.00 | 25 |
| `flight_session._refresh_soft_contacts` | session | 1.000 | 2.77 | 7.53 | 0.00 | 24 |
| `flight_session._observe_contact_tick` | session | 1.000 | 2.59 | 10.12 | 0.00 | 27 |
| `flight_session._drop_tick_facts` | session | 2.000 | 1.25 | 1.25 | 0.00 | 6 |
| `flight_session._check_prop_strike` | session | 1.000 | 0.67 | 0.67 | 0.00 | 14 |
| `native_stage.configuration_matches` | crossing | 1.000 | 20.82 | 21.49 | 16.99 | 46 |
| `native_stage.pre_step` | crossing | 1.000 | 10.40 | 10.40 | 1.47 | 35 |
| `liquid_adapter.set_context` | crossing | 1.000 | 8.31 | 8.31 | 0.00 | 24 |
| `native_stage.tick_context` | crossing | 1.000 | 3.81 | 12.12 | 0.00 | 29 |
| `native_stage.clear_contact_step` | crossing | 1.000 | 3.14 | 3.14 | 0.40 | 19 |
| `native_stage.guard_collapsed` | crossing | 1.000 | 2.19 | 2.19 | 1.06 | 17 |
| `native_stage.state_valid` | crossing | 2.000 | 1.61 | 1.61 | 0.00 | 6 |
| `native_stage.hull_guard` | crossing | 1.000 | 1.30 | 1.30 | 0.11 | 16 |
| `native_stage._macos_domain_matches` | crossing | 1.000 | 0.67 | 0.67 | 0.00 | 7 |
| `flight_session.rotor_momentum` | callback | 1.000 | 3.49 | 3.49 | 0.00 | 28 |
| `flight_session._resolve_mass_contact_step` | callback | 1.000 | 2.37 | 27.65 | 0.00 | 58 |
| `flight_session._on_sim_stepped` | observer | 1.000 | 5.19 | 15.94 | 0.00 | 35 |

## Kernel methods (NativeStage)

per bound method (nk_method_timing.hpp): self = total - callback - engine; engine = wrapped engine property reads; nested (kernel methods re-entered from this method's callbacks) is already inside callback or engine. A bucket that calls a method is charged self + engine; its GDScript callbacks are timed in their own buckets.

| Method | calls/tick | self | callback | engine | nested | max µs | buckets |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `arrays_finite` | 1.000 | 0.12 | 0.00 | 0.00 | 0.00 | 5.4 | simulation.step |
| `configuration_guard_matches` | 1.000 | 11.86 | 0.00 | 0.00 | 0.00 | 29.1 | native_stage.configuration_matches |
| `inertia_cached` | 1.000 | 0.07 | 0.00 | 0.00 | 0.00 | 0.4 | simulation._refresh_inertia_inverse |
| `integrate_tick` | 1.000 | 15.44 | 41.34 | 1.45 | 0.40 | 111.5 | simulation.step |
| `pre_step` | 1.000 | 1.47 | 0.00 | 0.00 | 0.00 | 16.1 | native_stage.pre_step |
| `set_power_context` | 1.000 | 0.02 | 0.00 | 0.00 | 0.00 | 0.3 | electric_adapter.set_context, liquid_adapter.set_context, prescribed_adapter.set_context |
| `set_preview_context` | 1.000 | 0.02 | 0.00 | 0.00 | 0.00 | 0.3 | liquid_adapter.set_context, prescribed_adapter.set_context |
| `set_tick_context` | 1.000 | 0.25 | 0.00 | 0.00 | 0.00 | 5.1 | native_stage.tick_context, electric_adapter.set_context, liquid_adapter.set_context, glow_adapter.set_context, prescribed_adapter.set_context |
| `stage_contact_clear` | 1.000 | 0.40 | 0.00 | 0.00 | 0.00 | 14.9 | native_stage.clear_contact_step |
| `stage_guard_collapsed` | 1.000 | 1.06 | 0.00 | 0.00 | 0.00 | 15.0 | native_stage.guard_collapsed |
| `stage_hull_guard` | 1.000 | 0.11 | 0.00 | 0.00 | 0.00 | 1.1 | native_stage.hull_guard |
| `state_valid` | 3.000 | 0.09 | 0.00 | 0.00 | 0.00 | 4.8 | simulation.step, native_stage.state_valid |
| `weather_guard_matches` | 1.000 | 5.13 | 0.00 | 0.00 | 0.00 | 27.7 | native_stage.configuration_matches |

## Closure and coverage

- Within root: sum of exclusive 2379851 µs vs root inclusive 2379851 µs; flag False.
- Independent: root inclusive vs the stopwatch around the same call differ by -1.49%; flag False.
- Whole tick: 209.48 µs/tick; covered (root + flight_session._physics_process) 205.17; uncovered 4.32 µs/tick; flag False (limit 5%).
- Root inline self (upper bound): 21.64 µs/tick = 10.33% of the tick; limit 15%; flag False.
- Root self 48.86 µs/tick = kernel 17.02 + callback transition 10.19 + inline GDScript 21.64 (upper bound).

## Overhead (µs per tick; Simulation stopwatch mean / whole-tick mean)

- GDScript wrappers: 18.94 / 24.84 (--off minus --pristine: wrappers present, all timing off, versus the pristine app).
- GDScript timing: 29.62 / 38.96 (--kernel-off minus --off: GDScript ledger timing on versus off, kernel timers off in both).
- Kernel timers: 1.02 / 0.97 (--probe minus --kernel-off: kernel timers on versus off, GDScript ledger on in both).
- Total: 49.58 / 64.77 (--probe minus --pristine).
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
