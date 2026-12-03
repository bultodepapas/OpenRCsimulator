# NK-10 ledger row: stik-glow-61fx-2t / trim / native

14400 sampled ticks after 2400 warmup; kernel timing on; fingerprint `4a855865eb7a5083…`; valid for record: **True**.

## Tick

| Series | mean | p50 | p95 | p99 | max | Gate P (p95 of 120-tick means) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ledger root (`simulation.step`) | 196.01 | 194 | 204 | 228 | 410 | 198.49 |
| Probe Simulation stopwatch | 198.55 | 196 | 207 | 231 | 413 | 201.10 |
| Probe session + simulation | 246.48 | 244 | 257 | 287 | 480 | 249.43 |
| Pristine Simulation stopwatch | 144.58 | 143 | 151 | 170 | 290 | 146.24 |
| Pristine session + simulation | 176.88 | 175 | 185 | 208 | 323 | 178.86 |

## Split of the ledger's exclusive time (µs per tick)

| Part | kind | µs/tick |
| --- | --- | ---: |
| Kernel, called directly from Simulation transaction (measured) | measured | 42.39 |
| Callback transition around step's direct kernel calls (upper bound) | upper bound | 14.03 |
| Kernel, called from crossing wrappers (measured) | measured | 19.78 |
| Kernel, called from session/callback/observer buckets (measured) | measured | 0.00 |
| Crossing and marshalling (residual) | residual | 27.33 |
| Simulation transaction GDScript + step's direct-call marshalling (upper bound) | upper bound | 35.30 |
| Session GDScript (residual) | residual | 78.63 |
| Kernel callbacks, GDScript (residual) | residual | 19.48 |
| Observers (residual) | residual | 5.15 |
| **Sum (ledger exclusive time)** | check | 242.10 |

Direct kernel crossings from `Simulation.step`: 56.42 µs/tick (kernel time measured; the transition is an upper bound; the argument marshalling of these calls is not separable and stays in the transaction upper bound. Not additive with the partition (both lines are already in it)).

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
| transaction | 6/21 | 91.72 | 91.72 | 0.00 | 42.39 |
| session | 11/13 | 78.63 | 36.43 | 42.21 | 0.00 |
| crossing | 12/33 | 47.11 | 43.23 | 3.88 | 19.78 |
| callback | 4/14 | 19.48 | 19.48 | 0.00 | 0.00 |
| observer | 1/19 | 5.15 | 5.15 | 0.00 | 0.00 |

## Buckets called in the window

| Bucket | group | calls/tick | exclusive µs/tick | inclusive µs/tick | kernel µs/tick | max µs |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `simulation.step` | transaction | 1.000 | 76.84 | 196.01 | 42.29 | 410 |
| `simulation._commit_step` | transaction | 1.000 | 5.69 | 22.86 | 0.00 | 44 |
| `simulation._configuration_is_valid` | transaction | 1.000 | 3.60 | 3.60 | 0.00 | 46 |
| `simulation._native_integrator` | transaction | 1.000 | 3.14 | 3.14 | 0.00 | 19 |
| `simulation._remember_valid_state` | transaction | 1.000 | 1.34 | 1.34 | 0.00 | 16 |
| `simulation._refresh_inertia_inverse` | transaction | 1.000 | 1.11 | 1.11 | 0.10 | 7 |
| `flight_session._clear_contact_step` | session | 1.000 | 16.81 | 20.31 | 0.00 | 47 |
| `flight_session._session_after_input` | session | 1.000 | 15.67 | 29.55 | 0.00 | 62 |
| `flight_session._physics_process` | session | 1.000 | 9.65 | 46.09 | 0.00 | 89 |
| `flight_session._kernel_pre_step` | session | 1.000 | 9.63 | 47.48 | 0.00 | 105 |
| `flight_session._inputs` | session | 1.000 | 6.89 | 6.89 | 0.00 | 23 |
| `flight_session._check_prop_strike` | session | 1.000 | 6.67 | 6.67 | 0.00 | 23 |
| `flight_session._guard_gear_collapsed` | session | 1.000 | 3.33 | 5.58 | 0.00 | 36 |
| `flight_session._native_hull_guard` | session | 1.000 | 3.32 | 4.63 | 0.00 | 20 |
| `flight_session._refresh_soft_contacts` | session | 1.000 | 2.79 | 7.42 | 0.00 | 24 |
| `flight_session._observe_contact_tick` | session | 1.000 | 2.61 | 10.03 | 0.00 | 26 |
| `flight_session._drop_tick_facts` | session | 2.000 | 1.27 | 1.27 | 0.00 | 7 |
| `native_stage.configuration_matches` | crossing | 1.000 | 20.27 | 20.96 | 16.47 | 44 |
| `native_stage.pre_step` | crossing | 1.000 | 8.34 | 8.34 | 1.29 | 25 |
| `glow_adapter.set_context` | crossing | 1.000 | 4.13 | 4.13 | 0.02 | 20 |
| `native_stage.tick_context` | crossing | 1.000 | 3.79 | 7.92 | 0.00 | 25 |
| `native_stage.clear_contact_step` | crossing | 1.000 | 3.51 | 3.51 | 0.60 | 22 |
| `native_stage.guard_collapsed` | crossing | 1.000 | 2.25 | 2.25 | 1.08 | 32 |
| `native_stage.state_valid` | crossing | 2.000 | 1.63 | 1.63 | 0.00 | 26 |
| `native_stage.hull_guard` | crossing | 1.000 | 1.31 | 1.31 | 0.10 | 8 |
| `native_stage.glow_mass_check` | crossing | 1.008 | 1.18 | 1.18 | 0.12 | 7 |
| `native_stage._macos_domain_matches` | crossing | 1.000 | 0.69 | 0.69 | 0.00 | 7 |
| `native_stage.contact_reach` | crossing | 0.004 | 0.01 | 0.01 | 0.00 | 10 |
| `native_stage.scenery_state_valid` | crossing | 0.008 | 0.01 | 0.01 | 0.00 | 2 |
| `flight_session.native_glow_step_plan` | callback | 1.000 | 13.39 | 13.39 | 0.00 | 44 |
| `flight_session.rotor_momentum` | callback | 1.000 | 3.35 | 3.35 | 0.00 | 32 |
| `flight_session._resolve_mass_contact_step` | callback | 1.000 | 2.45 | 23.08 | 0.00 | 152 |
| `flight_session._resolve_collision_step` | callback | 0.004 | 0.29 | 0.31 | 0.00 | 116 |
| `flight_session._on_sim_stepped` | observer | 1.000 | 5.15 | 15.82 | 0.00 | 33 |

## Kernel methods (NativeStage)

per bound method (nk_method_timing.hpp): self = total - callback - engine; engine = wrapped engine property reads; nested (kernel methods re-entered from this method's callbacks) is already inside callback or engine. A bucket that calls a method is charged self + engine; its GDScript callbacks are timed in their own buckets.

| Method | calls/tick | self | callback | engine | nested | max µs | buckets |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `arrays_finite` | 1.000 | 0.15 | 0.00 | 0.00 | 0.00 | 15.8 | simulation.step |
| `configuration_guard_matches` | 1.000 | 11.14 | 0.00 | 0.00 | 0.00 | 31.7 | native_stage.configuration_matches |
| `contact_reach` | 0.004 | 0.00 | 0.00 | 0.00 | 0.00 | 5.9 | native_stage.contact_reach |
| `inertia_cached` | 1.000 | 0.10 | 0.00 | 0.00 | 0.00 | 0.5 | simulation._refresh_inertia_inverse |
| `integrate_tick` | 1.000 | 40.68 | 53.85 | 1.45 | 0.73 | 259.8 | simulation.step |
| `pre_step` | 1.000 | 1.29 | 0.00 | 0.00 | 0.00 | 16.4 | native_stage.pre_step |
| `scenery_state_valid` | 0.008 | 0.00 | 0.00 | 0.00 | 0.00 | 0.1 | native_stage.scenery_state_valid |
| `set_glow_context` | 1.000 | 0.02 | 0.00 | 0.00 | 0.00 | 5.3 | glow_adapter.set_context |
| `set_tick_context` | 1.000 | 0.09 | 0.00 | 0.00 | 0.00 | 0.6 | native_stage.tick_context, electric_adapter.set_context, liquid_adapter.set_context, glow_adapter.set_context, prescribed_adapter.set_context |
| `stage_contact_clear` | 1.000 | 0.60 | 0.00 | 0.00 | 0.00 | 7.1 | native_stage.clear_contact_step |
| `stage_glow_mass_check` | 1.008 | 0.12 | 0.00 | 0.00 | 0.00 | 5.5 | native_stage.glow_mass_check |
| `stage_guard_collapsed` | 1.000 | 1.08 | 0.00 | 0.00 | 0.00 | 21.8 | native_stage.guard_collapsed |
| `stage_hull_guard` | 1.000 | 0.10 | 0.00 | 0.00 | 0.00 | 5.6 | native_stage.hull_guard |
| `state_valid` | 3.000 | 0.10 | 0.00 | 0.00 | 0.00 | 5.4 | simulation.step, native_stage.state_valid |
| `weather_guard_matches` | 1.000 | 5.32 | 0.00 | 0.00 | 0.00 | 21.3 | native_stage.configuration_matches |

## Closure and coverage

- Within root: sum of exclusive 2822568 µs vs root inclusive 2822568 µs; flag False.
- Independent: root inclusive vs the stopwatch around the same call differ by -1.28%; flag False.
- Whole tick: 246.48 µs/tick; covered (root + flight_session._physics_process) 242.10; uncovered 4.38 µs/tick; flag False (limit 5%).
- Root inline self (upper bound): 20.52 µs/tick = 8.32% of the tick; limit 15%; flag False.
- Root self 76.84 µs/tick = kernel 42.29 + callback transition 14.03 + inline GDScript 20.52 (upper bound).

## Overhead (µs per tick; Simulation stopwatch mean / whole-tick mean)

- GDScript wrappers: 18.74 / 24.23 (--off minus --pristine: wrappers present, all timing off, versus the pristine app).
- GDScript timing: 34.91 / 45.09 (--kernel-off minus --off: GDScript ledger timing on versus off, kernel timers off in both).
- Kernel timers: 0.33 / 0.28 (--probe minus --kernel-off: kernel timers on versus off, GDScript ledger on in both).
- Total: 53.98 / 69.60 (--probe minus --pristine).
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
