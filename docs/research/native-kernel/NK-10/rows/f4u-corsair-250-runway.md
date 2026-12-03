# NK-10 ledger row: f4u-corsair-250 / runway / native

14400 sampled ticks after 2400 warmup; kernel timing on; fingerprint `3cbc56bebfc1faa9…`; valid for record: **True**.

## Tick

| Series | mean | p50 | p95 | p99 | max | Gate P (p95 of 120-tick means) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ledger root (`simulation.step`) | 281.59 | 279 | 293 | 309 | 455 | 284.43 |
| Probe Simulation stopwatch | 284.12 | 282 | 296 | 312 | 459 | 286.97 |
| Probe session + simulation | 333.04 | 330 | 346 | 364 | 534 | 336.14 |
| Pristine Simulation stopwatch | 221.05 | 219 | 235 | 253 | 381 | 223.72 |
| Pristine session + simulation | 252.82 | 251 | 268 | 286 | 429 | 255.90 |

## Split of the ledger's exclusive time (µs per tick)

| Part | kind | µs/tick |
| --- | --- | ---: |
| Kernel, called directly from Simulation transaction (measured) | measured | 36.90 |
| Callback transition around step's direct kernel calls (upper bound) | upper bound | 12.62 |
| Kernel, called from crossing wrappers (measured) | measured | 24.22 |
| Kernel, called from session/callback/observer buckets (measured) | measured | 0.00 |
| Crossing and marshalling (residual) | residual | 46.11 |
| Simulation transaction GDScript + step's direct-call marshalling (upper bound) | upper bound | 37.31 |
| Session GDScript (residual) | residual | 82.74 |
| Kernel callbacks, GDScript (residual) | residual | 83.46 |
| Observers (residual) | residual | 5.27 |
| **Sum (ledger exclusive time)** | check | 328.63 |

Direct kernel crossings from `Simulation.step`: 49.52 µs/tick (kernel time measured; the transition is an upper bound; the argument marshalling of these calls is not separable and stays in the transaction upper bound. Not additive with the partition (both lines are already in it)).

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
| transaction | 6/21 | 86.83 | 86.83 | 0.00 | 36.90 |
| session | 11/13 | 82.74 | 40.89 | 41.84 | 0.00 |
| crossing | 14/33 | 70.33 | 65.13 | 5.20 | 24.22 |
| callback | 3/14 | 83.46 | 83.46 | 0.00 | 0.00 |
| observer | 1/19 | 5.27 | 5.27 | 0.00 | 0.00 |

## Buckets called in the window

| Bucket | group | calls/tick | exclusive µs/tick | inclusive µs/tick | kernel µs/tick | max µs |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `simulation.step` | transaction | 1.000 | 71.42 | 281.59 | 36.80 | 455 |
| `simulation._commit_step` | transaction | 1.000 | 5.86 | 23.35 | 0.00 | 44 |
| `simulation._configuration_is_valid` | transaction | 1.000 | 4.52 | 4.52 | 0.00 | 20 |
| `simulation._native_integrator` | transaction | 1.000 | 2.56 | 2.56 | 0.00 | 18 |
| `simulation._remember_valid_state` | transaction | 1.000 | 1.37 | 1.37 | 0.00 | 7 |
| `simulation._refresh_inertia_inverse` | transaction | 1.000 | 1.10 | 1.10 | 0.10 | 7 |
| `flight_session._clear_contact_step` | session | 1.000 | 20.97 | 24.20 | 0.00 | 54 |
| `flight_session._session_after_input` | session | 1.000 | 16.35 | 30.54 | 0.00 | 62 |
| `flight_session._kernel_pre_step` | session | 1.000 | 9.85 | 63.73 | 0.00 | 127 |
| `flight_session._physics_process` | session | 1.000 | 9.78 | 47.04 | 0.00 | 84 |
| `flight_session._inputs` | session | 1.000 | 6.73 | 6.73 | 0.00 | 28 |
| `flight_session._check_prop_strike` | session | 1.000 | 5.62 | 6.92 | 0.00 | 23 |
| `flight_session._native_hull_guard` | session | 1.000 | 3.39 | 4.79 | 0.00 | 20 |
| `flight_session._guard_gear_collapsed` | session | 1.000 | 3.37 | 5.64 | 0.00 | 21 |
| `flight_session._refresh_soft_contacts` | session | 1.000 | 2.79 | 7.58 | 0.00 | 27 |
| `flight_session._observe_contact_tick` | session | 1.000 | 2.62 | 10.20 | 0.00 | 29 |
| `flight_session._drop_tick_facts` | session | 2.000 | 1.28 | 1.28 | 0.00 | 15 |
| `native_stage.configuration_matches` | crossing | 1.000 | 21.75 | 22.46 | 17.84 | 52 |
| `liquid_adapter.set_context` | crossing | 1.000 | 14.42 | 14.42 | 0.00 | 34 |
| `native_stage.pre_step` | crossing | 1.000 | 12.49 | 12.49 | 3.56 | 29 |
| `native_stage.tick_context` | crossing | 1.000 | 3.88 | 18.30 | 0.00 | 38 |
| `native_stage.clear_contact_step` | crossing | 1.000 | 3.23 | 3.23 | 0.40 | 19 |
| `native_stage.guard_collapsed` | crossing | 1.000 | 2.27 | 2.27 | 1.12 | 18 |
| `native_stage.contact_reach` | crossing | 1.000 | 2.26 | 2.26 | 0.19 | 23 |
| `native_stage.liquid_store_valid` | crossing | 2.000 | 1.82 | 1.82 | 0.11 | 13 |
| `native_stage.scenery_state_valid` | crossing | 2.000 | 1.64 | 1.64 | 0.07 | 16 |
| `native_stage.state_valid` | crossing | 2.000 | 1.63 | 1.63 | 0.00 | 15 |
| `native_stage.liquid_terminal_quiet` | crossing | 1.000 | 1.53 | 1.53 | 0.35 | 8 |
| `native_stage.hull_guard` | crossing | 1.000 | 1.40 | 1.40 | 0.15 | 8 |
| `native_stage.prop_strike_clear` | crossing | 1.000 | 1.30 | 1.30 | 0.08 | 17 |
| `native_stage._macos_domain_matches` | crossing | 1.000 | 0.71 | 0.71 | 0.00 | 15 |
| `flight_session._resolve_collision_step` | callback | 1.000 | 69.33 | 74.76 | 0.00 | 160 |
| `flight_session._resolve_mass_contact_step` | callback | 1.000 | 10.74 | 111.52 | 0.00 | 207 |
| `flight_session.rotor_momentum` | callback | 1.000 | 3.39 | 3.39 | 0.00 | 25 |
| `flight_session._on_sim_stepped` | observer | 1.000 | 5.27 | 16.12 | 0.00 | 36 |

## Kernel methods (NativeStage)

per bound method (nk_method_timing.hpp): self = total - callback - engine; engine = wrapped engine property reads; nested (kernel methods re-entered from this method's callbacks) is already inside callback or engine. A bucket that calls a method is charged self + engine; its GDScript callbacks are timed in their own buckets.

| Method | calls/tick | self | callback | engine | nested | max µs | buckets |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `arrays_finite` | 1.000 | 0.13 | 0.00 | 0.00 | 0.00 | 5.2 | simulation.step |
| `configuration_guard_matches` | 1.000 | 12.63 | 0.00 | 0.00 | 0.00 | 35.2 | native_stage.configuration_matches |
| `contact_reach` | 1.000 | 0.19 | 0.00 | 0.00 | 0.00 | 0.8 | native_stage.contact_reach |
| `inertia_cached` | 1.000 | 0.10 | 0.00 | 0.00 | 0.00 | 5.2 | simulation._refresh_inertia_inverse |
| `integrate_tick` | 1.000 | 35.17 | 127.53 | 1.50 | 1.12 | 291.4 | simulation.step |
| `pre_step` | 1.000 | 3.56 | 0.00 | 0.00 | 0.00 | 18.4 | native_stage.pre_step |
| `scenery_state_valid` | 2.000 | 0.07 | 0.00 | 0.00 | 0.00 | 0.9 | native_stage.scenery_state_valid |
| `set_power_context` | 1.000 | 0.03 | 0.00 | 0.00 | 0.00 | 5.0 | electric_adapter.set_context, liquid_adapter.set_context, prescribed_adapter.set_context |
| `set_preview_context` | 1.000 | 0.09 | 0.00 | 0.00 | 0.00 | 0.8 | liquid_adapter.set_context, prescribed_adapter.set_context |
| `set_tick_context` | 1.000 | 0.24 | 0.00 | 0.00 | 0.00 | 1.5 | native_stage.tick_context, electric_adapter.set_context, liquid_adapter.set_context, glow_adapter.set_context, prescribed_adapter.set_context |
| `stage_contact_clear` | 1.000 | 0.40 | 0.00 | 0.00 | 0.00 | 5.6 | native_stage.clear_contact_step |
| `stage_guard_collapsed` | 1.000 | 1.12 | 0.00 | 0.00 | 0.00 | 16.1 | native_stage.guard_collapsed |
| `stage_hull_guard` | 1.000 | 0.15 | 0.00 | 0.00 | 0.00 | 5.8 | native_stage.hull_guard |
| `stage_liquid_store_valid` | 2.000 | 0.11 | 0.00 | 0.00 | 0.00 | 5.0 | native_stage.liquid_store_valid |
| `stage_liquid_terminal_quiet` | 1.000 | 0.35 | 0.00 | 0.00 | 0.00 | 6.3 | native_stage.liquid_terminal_quiet |
| `stage_prop_strike_clear` | 1.000 | 0.08 | 0.00 | 0.00 | 0.00 | 5.0 | native_stage.prop_strike_clear |
| `state_valid` | 3.000 | 0.10 | 0.00 | 0.00 | 0.00 | 4.9 | simulation.step, native_stage.state_valid |
| `weather_guard_matches` | 1.000 | 5.21 | 0.00 | 0.00 | 0.00 | 25.1 | native_stage.configuration_matches |

## Closure and coverage

- Within root: sum of exclusive 4054865 µs vs root inclusive 4054865 µs; flag False.
- Independent: root inclusive vs the stopwatch around the same call differ by -0.89%; flag False.
- Whole tick: 333.04 µs/tick; covered (root + flight_session._physics_process) 328.63; uncovered 4.41 µs/tick; flag False (limit 5%).
- Root inline self (upper bound): 22.00 µs/tick = 6.60% of the tick; limit 15%; flag False.
- Root self 71.42 µs/tick = kernel 36.80 + callback transition 12.62 + inline GDScript 22.00 (upper bound).

## Overhead (µs per tick; Simulation stopwatch mean / whole-tick mean)

- GDScript wrappers: 18.98 / 24.74 (--off minus --pristine: wrappers present, all timing off, versus the pristine app).
- GDScript timing: 40.49 / 50.93 (--kernel-off minus --off: GDScript ledger timing on versus off, kernel timers off in both).
- Kernel timers: 3.59 / 4.55 (--probe minus --kernel-off: kernel timers on versus off, GDScript ledger on in both).
- Total: 63.06 / 80.21 (--probe minus --pristine).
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
