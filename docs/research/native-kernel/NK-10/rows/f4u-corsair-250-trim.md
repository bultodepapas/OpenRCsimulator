# NK-10 ledger row: f4u-corsair-250 / trim / native

14400 sampled ticks after 2400 warmup; kernel timing on; fingerprint `467e241f3603cb9f…`; valid for record: **True**.

## Tick

| Series | mean | p50 | p95 | p99 | max | Gate P (p95 of 120-tick means) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ledger root (`simulation.step`) | 194.14 | 185 | 269 | 404 | 531 | 254.77 |
| Probe Simulation stopwatch | 196.74 | 187 | 272 | 407 | 535 | 257.32 |
| Probe session + simulation | 244.96 | 235 | 320 | 456 | 582 | 305.23 |
| Pristine Simulation stopwatch | 147.52 | 138 | 209 | 343 | 447 | 198.57 |
| Pristine session + simulation | 180.52 | 171 | 242 | 377 | 492 | 231.84 |

## Split of the ledger's exclusive time (µs per tick)

| Part | kind | µs/tick |
| --- | --- | ---: |
| Kernel, called directly from Simulation transaction (measured) | measured | 29.43 |
| Callback transition around step's direct kernel calls (upper bound) | upper bound | 12.37 |
| Kernel, called from crossing wrappers (measured) | measured | 20.77 |
| Kernel, called from session/callback/observer buckets (measured) | measured | 0.00 |
| Crossing and marshalling (residual) | residual | 38.28 |
| Simulation transaction GDScript + step's direct-call marshalling (upper bound) | upper bound | 36.85 |
| Session GDScript (residual) | residual | 84.60 |
| Kernel callbacks, GDScript (residual) | residual | 12.97 |
| Observers (residual) | residual | 5.26 |
| **Sum (ledger exclusive time)** | check | 240.53 |

Direct kernel crossings from `Simulation.step`: 41.80 µs/tick (kernel time measured; the transition is an upper bound; the argument marshalling of these calls is not separable and stays in the transaction upper bound. Not additive with the partition (both lines are already in it)).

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
| transaction | 6/21 | 78.66 | 78.66 | 0.00 | 29.43 |
| session | 11/13 | 84.60 | 42.03 | 42.57 | 0.00 |
| crossing | 12/33 | 59.04 | 55.23 | 3.81 | 20.77 |
| callback | 3/14 | 12.97 | 12.97 | 0.00 | 0.00 |
| observer | 1/19 | 5.26 | 5.26 | 0.00 | 0.00 |

## Buckets called in the window

| Bucket | group | calls/tick | exclusive µs/tick | inclusive µs/tick | kernel µs/tick | max µs |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `simulation.step` | transaction | 1.000 | 63.50 | 194.14 | 29.35 | 531 |
| `simulation._commit_step` | transaction | 1.000 | 5.74 | 23.16 | 0.00 | 48 |
| `simulation._configuration_is_valid` | transaction | 1.000 | 4.50 | 4.50 | 0.00 | 26 |
| `simulation._native_integrator` | transaction | 1.000 | 2.51 | 2.51 | 0.00 | 9 |
| `simulation._remember_valid_state` | transaction | 1.000 | 1.33 | 1.33 | 0.00 | 16 |
| `simulation._refresh_inertia_inverse` | transaction | 1.000 | 1.08 | 1.08 | 0.08 | 7 |
| `flight_session._clear_contact_step` | session | 1.000 | 22.08 | 25.29 | 0.00 | 299 |
| `flight_session._session_after_input` | session | 1.000 | 16.51 | 30.10 | 0.00 | 63 |
| `flight_session._kernel_pre_step` | session | 1.000 | 9.82 | 60.77 | 0.00 | 120 |
| `flight_session._physics_process` | session | 1.000 | 9.57 | 46.39 | 0.00 | 89 |
| `flight_session._inputs` | session | 1.000 | 6.72 | 6.72 | 0.00 | 23 |
| `flight_session._check_prop_strike` | session | 1.000 | 6.39 | 6.39 | 0.00 | 22 |
| `flight_session._native_hull_guard` | session | 1.000 | 3.49 | 4.84 | 0.00 | 20 |
| `flight_session._guard_gear_collapsed` | session | 1.000 | 3.38 | 5.59 | 0.00 | 28 |
| `flight_session._refresh_soft_contacts` | session | 1.000 | 2.77 | 7.61 | 0.00 | 24 |
| `flight_session._observe_contact_tick` | session | 1.000 | 2.58 | 10.19 | 0.00 | 28 |
| `flight_session._drop_tick_facts` | session | 2.000 | 1.29 | 1.29 | 0.00 | 16 |
| `native_stage.configuration_matches` | crossing | 1.000 | 21.19 | 21.87 | 17.30 | 53 |
| `liquid_adapter.set_context` | crossing | 1.000 | 14.37 | 14.37 | 0.00 | 31 |
| `native_stage.pre_step` | crossing | 1.000 | 10.21 | 10.21 | 1.43 | 28 |
| `native_stage.tick_context` | crossing | 1.000 | 3.85 | 18.22 | 0.00 | 37 |
| `native_stage.clear_contact_step` | crossing | 1.000 | 3.20 | 3.20 | 0.44 | 262 |
| `native_stage.guard_collapsed` | crossing | 1.000 | 2.21 | 2.21 | 1.09 | 24 |
| `native_stage.state_valid` | crossing | 2.000 | 1.61 | 1.61 | 0.00 | 19 |
| `native_stage.hull_guard` | crossing | 1.000 | 1.35 | 1.35 | 0.12 | 16 |
| `native_stage._macos_domain_matches` | crossing | 1.000 | 0.69 | 0.69 | 0.00 | 7 |
| `native_stage.contact_reach` | crossing | 0.064 | 0.15 | 0.15 | 0.01 | 9 |
| `native_stage.liquid_store_valid` | crossing | 0.128 | 0.12 | 0.12 | 0.01 | 4 |
| `native_stage.scenery_state_valid` | crossing | 0.128 | 0.11 | 0.11 | 0.00 | 6 |
| `flight_session._resolve_collision_step` | callback | 0.064 | 6.79 | 7.05 | 0.00 | 219 |
| `flight_session.rotor_momentum` | callback | 1.000 | 3.23 | 3.23 | 0.00 | 28 |
| `flight_session._resolve_mass_contact_step` | callback | 1.000 | 2.95 | 35.40 | 0.00 | 303 |
| `flight_session._on_sim_stepped` | observer | 1.000 | 5.26 | 16.09 | 0.00 | 40 |

## Kernel methods (NativeStage)

per bound method (nk_method_timing.hpp): self = total - callback - engine; engine = wrapped engine property reads; nested (kernel methods re-entered from this method's callbacks) is already inside callback or engine. A bucket that calls a method is charged self + engine; its GDScript callbacks are timed in their own buckets.

| Method | calls/tick | self | callback | engine | nested | max µs | buckets |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `arrays_finite` | 1.000 | 0.12 | 0.00 | 0.00 | 0.00 | 0.5 | simulation.step |
| `configuration_guard_matches` | 1.000 | 12.23 | 0.00 | 0.00 | 0.00 | 36.6 | native_stage.configuration_matches |
| `contact_reach` | 0.064 | 0.01 | 0.00 | 0.00 | 0.00 | 5.8 | native_stage.contact_reach |
| `inertia_cached` | 1.000 | 0.08 | 0.00 | 0.00 | 0.00 | 4.8 | simulation._refresh_inertia_inverse |
| `integrate_tick` | 1.000 | 27.73 | 51.00 | 1.50 | 0.46 | 385.0 | simulation.step |
| `pre_step` | 1.000 | 1.43 | 0.00 | 0.00 | 0.00 | 18.3 | native_stage.pre_step |
| `scenery_state_valid` | 0.128 | 0.00 | 0.00 | 0.00 | 0.00 | 0.4 | native_stage.scenery_state_valid |
| `set_power_context` | 1.000 | 0.02 | 0.00 | 0.00 | 0.00 | 0.8 | electric_adapter.set_context, liquid_adapter.set_context, prescribed_adapter.set_context |
| `set_preview_context` | 1.000 | 0.09 | 0.00 | 0.00 | 0.00 | 4.6 | liquid_adapter.set_context, prescribed_adapter.set_context |
| `set_tick_context` | 1.000 | 0.25 | 0.00 | 0.00 | 0.00 | 5.3 | native_stage.tick_context, electric_adapter.set_context, liquid_adapter.set_context, glow_adapter.set_context, prescribed_adapter.set_context |
| `stage_contact_clear` | 1.000 | 0.44 | 0.00 | 0.00 | 0.00 | 253.0 | native_stage.clear_contact_step |
| `stage_guard_collapsed` | 1.000 | 1.09 | 0.00 | 0.00 | 0.00 | 22.2 | native_stage.guard_collapsed |
| `stage_hull_guard` | 1.000 | 0.12 | 0.00 | 0.00 | 0.00 | 1.3 | native_stage.hull_guard |
| `stage_liquid_store_valid` | 0.128 | 0.01 | 0.00 | 0.00 | 0.00 | 0.6 | native_stage.liquid_store_valid |
| `state_valid` | 3.000 | 0.10 | 0.00 | 0.00 | 0.00 | 5.1 | simulation.step, native_stage.state_valid |
| `weather_guard_matches` | 1.000 | 5.07 | 0.00 | 0.00 | 0.00 | 24.7 | native_stage.configuration_matches |

## Closure and coverage

- Within root: sum of exclusive 2795679 µs vs root inclusive 2795679 µs; flag False.
- Independent: root inclusive vs the stopwatch around the same call differ by -1.32%; flag False.
- Whole tick: 244.96 µs/tick; covered (root + flight_session._physics_process) 240.53; uncovered 4.43 µs/tick; flag False (limit 5%).
- Root inline self (upper bound): 21.78 µs/tick = 8.89% of the tick; limit 15%; flag False.
- Root self 63.50 µs/tick = kernel 29.35 + callback transition 12.37 + inline GDScript 21.78 (upper bound).

## Overhead (µs per tick; Simulation stopwatch mean / whole-tick mean)

- GDScript wrappers: 17.45 / 23.17 (--off minus --pristine: wrappers present, all timing off, versus the pristine app).
- GDScript timing: 30.89 / 40.41 (--kernel-off minus --off: GDScript ledger timing on versus off, kernel timers off in both).
- Kernel timers: 0.87 / 0.86 (--probe minus --kernel-off: kernel timers on versus off, GDScript ledger on in both).
- Total: 49.21 / 64.44 (--probe minus --pristine).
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
