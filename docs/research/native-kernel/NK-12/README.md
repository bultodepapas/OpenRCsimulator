# NK-12 — design inventory: who evaluates each published endpoint, and how often

2026-12-03. Read from source at `45ed897d5`; nothing here is implemented or measured. Prices come from the
[NK-10 rows](../NK-10/README.md#first-rows) and earlier batch records where named. Plan:
[NK-12](../../../plans/native-kernel-roadmap.md#nk-12--one-endpoint-record). This is the inventory the plan needs
before NK-12 starts. Lines marked *inferred* were not confirmed in source; counts are read from the call graph, not
measured.

Sources: [`nk_kernel.cpp`](../../../../research/native-kernel/src/nk_kernel.cpp),
[`nk_pre_step.hpp`](../../../../research/native-kernel/src/nk_pre_step.hpp),
[`native_stage.gd`](../../../../app/sim/native_stage.gd), [`flight_session.gd`](../../../../app/sim/flight_session.gd),
[`simulation.gd`](../../../../app/sim/simulation.gd), [`flight_audio.gd`](../../../../app/audio/flight_audio.gd),
[`ground_audio_model.gd`](../../../../app/audio/ground_audio_model.gd),
[`glow_audio_state.gd`](../../../../app/audio/glow_audio_state.gd),
[`glow_audio_pump.gd`](../../../../app/audio/glow_audio_pump.gd), [`glow_voice.gd`](../../../../app/audio/glow_voice.gd),
[`fixed_wing_adapter.gd`](../../../../app/statistics/fixed_wing_adapter.gd),
[`smoke_wash.gd`](../../../../app/render/smoke/smoke_wash.gd), [`main.gd`](../../../../app/main.gd),
[`overlay_manager.gd`](../../../../app/render/overlays/overlay_manager.gd),
[`director.gd`](../../../../app/render/crash/director.gd) and
[`presentation_cadence.gd`](../../../../app/render/presentation_cadence.gd).

## What the rows cannot see

`FlightSession.cost_observations_enabled` is `false` by default (`flight_session.gd:1441`). Only `main.gd`'s accident
ledger sets it (`main.gd:1374-1381`, `3198-3200`), and only when accident reports are on and the run is not scripted,
a capture or a trace. With it off, `_observe_contact_tick` measures nothing (`flight_session.gd:2851`), and every
`published_*` query refuses because `_cost_support_tick != sim.tick`.

The NK-10 probe (`research/performance/session_probe.gd`) never sets it. Its rows therefore show no
`stage_compressions`, `stage_endpoint_*` or `stage_wheel_*` calls at all. They show only the guards, which key on
`_native_facts_tick` alone. **No NK-10 row prices NK-12's endpoint work.** The live app pays it; the headless probe
does not.

The same flag decides reach (admission rule 5). With accident reports off, every presentation reader falls back to
GDScript.

## Endpoint methods

All on the session's kernel instance (`NativeStage._native`, `native_stage.gd:361`). None reads another instance.
"Key inputs" are what decides the answer besides the prepared stage (`stage_`, assigned only in `prepare_stage`,
`nk_kernel.cpp:3004-3035`).

| Method (`nk_kernel.cpp`) | Arguments | Recomputes from state, aux and time | From caller inputs | Refuses (empty, -1 or 0) | Returns |
| --- | --- | --- | --- | --- | --- |
| `stage_endpoint_air` (2751-2771) | s, aux, time_s | `weather_wind` once, then `pre_step_air`, which evaluates `weather_wind`, `weather_air` and `air_compute` again | — | helicopter, no stage, `!tick_.ready`, wrong state size, nonfinite time, spatial weather, aux size, `pre_step_air` false | fresh `[wind 3, v_air 3, V]` |
| `stage_endpoint_torques` (2675-2706) | s, aux, time_s, rpm | `pre_step_air`, `weather_air` again for rho | rpm: glow blade model twice, or `prop_thrust_torque` and `prop_torque` | as air, plus no Ct/Cp tables | fresh `[torque, static torque]` |
| `stage_endpoint_wash` (2713-2749) | s, aux, time_s, rpm | `pre_step_air`, `weather_air` | rpm: blade model or `prop_thrust_torque`, then `wake_state` | as torques, plus no slipstream | fresh `[w]` |
| `stage_endpoint_facts` (2773-2805) | s, aux, time_s | `stage_compressions`, `pre_step_air`, `terrain_sample_validated` at the CG, collapse compare | — | every compressions refusal, aux size, nonfinite time, contact count, NaN travel limit, `pre_step_air` false | fresh `[V, terrain 3, collapsed, compressions…]` |
| `stage_compressions` (2102-2109) | s, aux | `endpoint_ground` (finite state, quaternion norm, posed gear when the gear aux bits equal `tick_.aux`), `wheels_compressions` | — | no stage or context, no wheels, nonfinite state, gear aux bits differ from the context, empty or invalid table, invalid lake | fresh array |
| `stage_guard_collapsed` (2232-2243) | s, aux | `stage_compressions`, collapse compare | — | as compressions | 1, 0 or -1 |
| `stage_wheel_rows` (2249-2277) | s, aux, steer, anchors, speeds, brake | `endpoint_ground`, `wheels_evaluate` with row collector | steer and anchors are aux slices; speeds come from `continuous`, brake from `inputs` | `endpoint_ground`, wheel count, nonfinite inputs | fresh rows, `[0]` beyond reach |
| `stage_wheel_audio_rows` (2286-2336) | wheel-row arguments plus arms, ids, reference load, time, surfaces, support | `stage_wheel_rows`, `endpoint_ground` again, frames (`endpoint_frames`) beyond reach | table and support bytes, arms | each sub-refusal falls back to `[rows]` or empty | fresh Array of rows and Dictionaries |
| `stage_wheel_approach_speeds` (2362-2367) | s, aux, steer, arms | `endpoint_ground`, `endpoint_frames` | arms bits | as frames | fresh array |
| `stage_hull_guard` (4361-4385) | previous, s | terminal and contacts proofs | previous state | not prepared, wrong size, nonfinite | bits 1 and 2 |
| `stage_prop_strike_clear` (2192-2227) | s | disc depth and lake footprint | — | not prepared, invalid lake, nonfinite | 1 or -1 |
| `stage_hull_scrape_rows` (4486-4526) | s, properties | `hull_loads` or `hull_loads_at_properties` with diagnostics | live mass properties | lake-covered sample, refused live sample, other hull kind | fresh rows or `[0]` |
| `stage_glow_audio_keys` (3986-4049) | body, values, time_s, geometry, family, geometry family, frame | `stage_glow_firing` → `glow_firing_at` → a whole `stage_evaluate` (4057-4072), then `glow_vibration` | `continuous`, the tick context's power fields | no glow stage or context, unpack checks, vibration refusal | new Dictionary, read-only vibration |
| `stage_glow_blade_torques` (2374-2383) | rpm, axial speed, density | none: pure in its arguments | all | no glow stage | fresh pair |
| `stage_terrain_sample` (1611-1620) | north, east, surfaces | ground sample at any point | position, table bytes | no stage, table bytes differ | fresh triple |

Not endpoint methods: `audio_unloaded_rows` and `audio_source_kinematics` (2528-2536) are pure functions of their
arguments on separate static instances; `stage_terrain_sample` samples arbitrary render positions.

Two duplications the table hides:

- `stage_endpoint_air` evaluates `weather_wind` twice: at 2763 and again inside `pre_step_air` (`nk_pre_step.hpp:183`).
- The next tick's native pre-step evaluates `pre_step_air` for this same endpoint when the layout has a downwash index
  (`nk_pre_step.hpp:320-333`). Its inputs are the endpoint's state, aux and `sim.time()`: Simulation passes
  `old_aux` = the committed aux (`simulation.gd:444`, `476`) and `NativeStage.pre_step` passes `sim.state` and
  `sim.time()` (`native_stage.gd:654`). On the ground it also evaluates every wheel frame of the endpoint for the
  anchors (`nk_pre_step.hpp:283-317`), with the gear posed from the same aux.

## Consumers

| # | Consumer (file:line) | Cadence and trigger | Instance | Passes again | On refusal |
| --- | --- | --- | --- | --- | --- |
| 1 | `_observe_contact_tick` → `_endpoint_compressions` → `stage_compressions` (`flight_session.gd:2853`, `3536-3543`) | per tick, first `stepped` observer (`_on_sim_stepped`, 2603); only with cost observations | session | `sim.state`, `sim.aux` | `gear_compressions` |
| 2 | `_refresh_soft_contacts` → `_native_hull_guard` → `stage_hull_guard` bit 2 (2838-2842, 3465-3473) | per tick in `_on_sim_stepped`, with soft hull | session | `sim.previous`, `sim.state` | `HullContact.contacts` |
| 3 | `_session_after_input` → `_native_hull_guard` bit 1 (3277) | per tick before the next step, without finite fuel | session | same arguments as #2 | `HullContact.terminal` |
| 4 | `_guard_gear_collapsed` → `stage_guard_collapsed` (3282, 3289, 3507-3514) | per tick before the next step | session | `sim.state`, `sim.aux` | `published_gear_collapsed` or `gear_collapsed` |
| 5 | `_check_prop_strike` → `stage_prop_strike_clear` (3443-3492) | per tick before the next step, when the GDScript disc proof fails | session | `sim.state` | `HullContact.prop_disc_depth` |
| 6 | Statistics `_stepped` → `sample(true)` → `published_endpoint_facts` (`fixed_wing_adapter.gd:68-74`, `97`; `flight_session.gd:3617-3626`) | per tick, `stepped` | session; the adapter's own `_native_sample` instance receives the facts array | `s`, `sim.aux`, `sim.time()` | `air_data`, `environment.ground`, compressions |
| 7 | `FlightAudio.snapshot` → `published_endpoint_air` (`flight_audio.gd:289`; 3568-3574) | per frame, `_process` (546-559) | session | `sim.state`, `sim.aux`, `sim.time()` | `wind_at`, `air_data` |
| 8 | `snapshot` → `published_endpoint_torques(rpm = sim.aux[0])` (307-310; 3584-3591) | per frame, only when #7 answered | session | as #7 plus rpm | `GlowAudioState.shaft_torques` |
| 9 | `snapshot` → `GlowAudioState.native_keys` → `presented_glow_audio_keys` → `stage_glow_audio_keys` (`glow_audio_state.gd:58-77`; 3762-3766) | per frame, glow only; its own conditions (`_presented_glow_allowed`, 3754-3757) | session (the vibration fallback uses a static instance, `glow_audio_state.gd:91-100`) | `sim.state`, `sim.continuous`, `sim.time()`, geometry, frame | `build()` → `presented_glow_firing` (a second stage evaluation), then `glow_state()` |
| 10 | `snapshot` → `_source_kinematics` (351, 416-433) | per frame | static `_kinematics_kernel` | state, offset, axis | GDScript |
| 11 | Ground observation → `snapshot_contacts` → `published_wheel_audio_rows` or `published_wheel_rows` (`ground_audio_model.gd:24-142`; 3634-3665) | per frame through the ground cadence; per tick when forced near touchdown (`flight_audio.gd:164-169`) | session; airborne rows use static `_rows_native` (297-341) | state, aux, steer = aux[3], anchors = aux slice, speeds = `continuous` slice, brake = inputs[5] | `Ground.evaluate`, `Wheels.frame` |
| 12 | Skipped-tick `approach_speeds` → `published_approach_speeds` (`flight_audio.gd:170-173`; `ground_audio_model.gd:225-273`) | per skipped tick near touchdown | session | state, aux, steer, arms | GDScript frames |
| 13 | `_airborne_wheel_may_load`, `wheels_clear_of_ground` (`flight_audio.gd:164-209`; `ground_audio_model.gd:278-315`) | per tick in `stepped` while the ground cadence defers | none: GDScript and the NK-5f cache | — | — |
| 14 | Smoke `_sample_profile_smoke_at` → `SmokeWash.speed` → `published_endpoint_wash(rpm = aux[0])` (`main.gd:4262-4289`, `4390-4400`; `smoke_wash.gd:18-23`) | per frame through its cadence (`main.gd:1478-1485`); per tick at cadence 0 | session | state, time, rpm | `SmokeWash.reference_speed` |
| 15 | Crash director → `hull_scrape_observation` → `stage_hull_scrape_rows` (`director.gd:923-968`; `flight_session.gd:2653-2744`) | per tick while touching, else per frame | session | `sim.state`, mass properties | `HullContact.loads` |
| 16 | Next tick's native pre-step (`native_stage.gd:645-658`) | per tick, before `set_tick_context` | session | state, aux, time, inputs, continuous | `_pre_step` |

GDScript readers of the same endpoint's air and wind, with no native answer today:

| Reader | Cadence | Evaluates |
| --- | --- | --- |
| HUD overlays `snapshot` (`overlay_manager.gd:599-613`) | per frame | `observer_air_and_wind(sim.state, sim.time())`: `wind_at` and `air_data` (`flight_session.gd:703-714`) |
| HUD telemetry text (`main.gd:1826-1856`) | per frame when visible | `_observer_air`, `wind_at` |
| RGB lighting airspeed (`main.gd:1612`) | per frame when lighting reacts to airspeed | `_observer_air(sim.state, sim.time())` |
| Windsock (`main.gd:1488-1489`) | per frame through its cadence | `wind_at(time_s)` at the endpoint position |
| Flight log (`flight_log.gd:252`) | per tick while recording | `wind_at(sim.time())` |

## Evaluations per published endpoint today

Read from source, not measured. "Air" is one `pre_step_air`. Columns are the evaluations of one endpoint: for the
last tick before a frame, the per-frame readers add to the per-tick ones. *Inferred*: the aircraft has a downwash
index, statistics are attached, and flight audio, smoke (v2 profile) and HUD overlays are on.

| Regime | Air (native) | Compressions | Terrain at CG | Other native | GDScript air or wind for the same endpoint |
| --- | ---: | ---: | ---: | --- | ---: |
| Headless probe (cost observations off) | 1 (pre-step) | 1 (guard) | 0 | hull guard 1–2 | 0 |
| Live tick, cost observations on, no statistics | 1 | 2 (observer, guard) | 0 | hull guard 1–2 | 0 |
| + statistics | 2 (facts, pre-step) | 3 | 1 | — | 0 |
| + rendered frame, flight audio | 4 (facts, audio air, torques, pre-step); `weather_wind` 5 | 3 | 1 | — | overlays 1+1, HUD text and lighting when on, windsock 1 |
| + glow voice | 4 | 3 | 1 | 1–2 whole `stage_evaluate` (#9) | as above |
| + on the ground with wheels | 4 | 3 | 1 | wheel evaluation 1 per observed endpoint, frames 1 in the pre-step; `endpoint_ground` 2–3 | as above |
| + wake/wash (smoke) | 5 | 3 | 1 | Ct/Cp `prop_thrust_torque` twice at the same rpm bits (torques, wash) | as above |

Earlier ticks of the same frame keep the per-tick counts only.

## The record

**What state, aux and time alone decide** (with the prepared stage of that instance):

- **Air:** wind, rho and the whole `nk::Air` (v_air, V, alpha, beta, qbar), and whether `pre_step_air` succeeded.
  Spatial weather is included: `pre_step_air` reads the spatial flow through the aux (`nk_pre_step.hpp:190-197`),
  although every `stage_endpoint_*` refuses spatial weather today.
- **Terrain at the CG:** `terrain_sample_validated(state[0], state[1], surfaces, lake)`. The posed and unposed grounds
  share the table and lake.
- **Compressions and collapse:** they also depend on the posed gear, which `endpoint_ground` takes from `tick_` only
  when the gear aux bits equal the context's (2083-2094). With aux in the key, the pose is fixed by those bits; the
  refusal still depends on the context.
- **Wheel frames:** state, steer = aux[`servo + 2`] and the posed gear. Optional: one consumer per endpoint today.

**Stays an argument:** rpm (torques, wash), speeds and brake (wheel rows; `continuous` and `inputs` are outside the
key), previous state (hull guard), `continuous` and the power context (glow firing). The mechanical snapshot is not a
kernel evaluation (see the frame snapshot).

**Today's publication checks.** The session compares tick numbers and state and aux bits:

- `_native_facts_tick == sim.tick`, set by `_on_sim_stepped` only for an endpoint whose guarded pre-step installed
  the native context (`flight_session.gd:2606`, `2615`; `_native_endpoint_tick = sim.tick + 1` at 6435).
- `_cost_support_tick == sim.tick` and `_same_bits` (`to_byte_array` equality, 3807-3808) of `sim.state` and
  `sim.aux` against the copies the observer took (2871-2873). Air 3569-3573, torques 3585-3590, wash 3604-3609,
  facts 3618-3622, wheel rows 3636-3640 and 3682-3686, hull rows 2719-2722.
- No RC track, no pending weather reset, this script class.
- Time is compared only as the tick (`sim.time() = tick * dt`, `simulation.gd:368-369`; a changed `dt` faults the
  step, 396-398). Wash compares `time_s == sim.time()` by value (3607). `observer_air_and_wind` compares time bits
  (706).
- The guards key on the tick alone: hull guard 3466-3468, prop strike 3486, collapse 3508. They rely on nothing
  writing `sim.state` between the publication and the next step.

The kernel compares only the gear aux bits against the context (2083-2094), the table and support bytes
(2298-2312) and the arm bits (2347-2352). It has no endpoint identity today.

**Key.** `memcmp` of the 13 state doubles, all aux doubles and the time double, plus a record generation that every
invalidation bumps. The session's checks stay: they establish that the endpoint is published.

**Invalidation.** Each repreparation builds a new `NativeStage` and therefore a new kernel instance
(`flight_session.gd:812-826`, `native_stage.gd:361`), so a record never survives reset, restore or a configuration
setter. The kernel must still clear it at:

| Event | Where |
| --- | --- |
| Next context | `set_tick_context` entry (`nk_kernel.cpp:3039-3046`), `set_heli_tick_context` (1785); wherever NK-11 installs the context instead |
| Power or preview context, if the glow firing joins the record | `set_glow_context`, `set_power_context`, `set_preview_context` (3071-3104) |
| Repreparation on the same instance | `prepare_stage` (3004-3035, beside `tick_ = TickContext()` at 3019), `prepare_heli_stage` (1773-1784) |
| Uninstall | `NativeStage.uninstall` (`native_stage.gd:506-546`) sends nothing to the kernel except `prepare_substeps(null, {})`; the wrappers refuse through `_installed`. Add an explicit clear |
| Reset and restore | new instance (`flight_session.gd:4782`, `4921`, `7657`); the session drops `_native_facts_tick` (2924-2959) |
| Fault or rollback | `_on_sim_faulted` (2591-2600) drops only session facts. A fault after the pre-step has already replaced the context, so the record is cleared there; a fault before it leaves endpoint N published with equal bits |
| Weather change | the setter marks a pending reset and reprepares, which refuses (555-558, 806-808): no native stage until reset |
| Pause | nothing to clear: the endpoint is unchanged |

**Where it lives.** In the session's kernel instance, the only one with a prepared stage and context. The audio
(`_kinematics_kernel`, `_rows_native`, the vibration kernel, the voices and the soundscape cores), statistics
(`_native_sample`, the speed detector) and shadow instances evaluate no endpoint law, so nothing needs sharing.
Another instance could read it only through a binding that takes the session's kernel object. That couples lifetimes
across owners, and today's GDScript values already cross where needed (the facts array into `stats_sample_build`).
Companion sessions have their own `NativeStage` and record.

**Thread safety.** The record is touched only by main-thread calls. The glow worker's voice is created on the worker
(`glow_audio_pump.gd:162-165`) and instantiates its own kernel lazily (`glow_voice.gd:451-460`). The only crossing is
`GlowAudioPump.update_telemetry`'s detached copy under `_mutex` (91-102, 265-274). Keep returning fresh arrays (`pack`)
and new Dictionaries; never expose record storage.

## Frame snapshot (NK-7n, NK-7o)

What flight audio reads per frame, from where:

| Field | Source today | Native today |
| --- | --- | --- |
| Wind, v_air, V | `published_endpoint_air` | yes (#7) |
| Shaft torques (load) | `published_endpoint_torques`, else `shaft_torques` | yes (#8) |
| Glow keys and vibration | `presented_glow_audio_keys` under `_presented_glow_allowed` | yes (#9) |
| Source, velocity, exhaust | `audio_source_kinematics` on a static instance | yes (#10) |
| rpm, throttle, time, paused | `sim.aux[0]`, `sim.inputs[3]`, `sim` | read |
| Sound speed, pressure, humidity, rho | `atmosphere_configuration`, `air_density` (GDScript) | no |
| Turbine jet velocity | `Turbine` (GDScript) | no |
| Mechanical snapshot | `surface_angles_deg` and `gear_state` (GDScript), anchor **render-node** positions, a smoothed mask (`flight_audio.gd:504-543`) | no |
| Airborne clearance | `_clear_of_ground` (`ground_audio_model.gd:311-315`), per tick in the gate and per observation | no |

One call could return a fresh packed array: a part mask, then wind, v_air, V, the two torques, the clearance flag
and the nine kinematics values. A new Dictionary would carry the glow keys. Each part keeps its own conditions and
refusal: the glow keys have presentation conditions (unpaused, no hold, engine running now and at the context), not
the published-endpoint conditions. The render-node anchors, listener and lighting cannot come from the kernel.
Surface angles would need a port of `Commands.surface_deflections_deg`, and gear state a port of `gear_state`; that
is new native work, not a shared evaluation. Every value returned is a detached copy. The pump makes its own copy
before the worker reads it.

## Observers

Presentation observers already defer to one observation per frame through `presentation_cadence.gd` (VQ-01c-R1):
audio, windsock, smoke, wheel spin and the hull director. The accident ledger holds gear support per frame under its
[decision](../../../decisions/damage.md#the-accident-ledger-samples-gear-support-once-per-frame).

| Observer (file:line) | Carries | Stays per tick | Per-frame or shared candidate | Owner ([tracks](../../../TRACKS.md)) |
| --- | --- | --- | --- | --- |
| `FlightSession._on_sim_stepped` (`flight_session.gd:1746`, 2603) | contact events, failures, crash, damage | all | — | SF, flight session |
| Statistics `_stepped` (`fixed_wing_adapter.gd:56`, 68) | detector samples | all | reads facts from the record (no move) | UI-FS |
| `FlightAudio._on_accepted_mechanical_tick` (`flight_audio.gd:111`, 156-173) | touchdown gate, skipped-tick approaches | gate | clearance from the record; needs owner review | AUD |
| `main._advance_windsock` (`main.gd:1214`, 1471) | cloth and people state | already per frame | wind from the record; needs owner review | FW, M5-W |
| `main._sample_profile_smoke` (1258, 4262) | source and request tapes keyed by tick | already per frame | wash from the frame record; needs owner review | SM |
| Crash director `_on_accepted_hull_tick` (`director.gd:892`, 923) | scrape audio | per tick while touching | — | CR, AUD |
| `GroundGear` `_stepped` (`ground_gear.gd:39`, 47) | wheel angles | already per frame | none: reads interpolated states | AS, VQ |
| Legacy `EngineAudio._accepted_tick` (`render/engine_audio.gd:44`, 53) | three copied scalars | — | per frame; needs owner review (trivial cost) | AUD |
| Recorder, flight log, fleet record, package observer | recording | all | flight log wind from the record; needs owner review | FL, AFC, DT |
| Companions `_after_step` (`ai/companions/manager.gd:140`) | companion ticks | all | — | AFC |
| FPV `_on_fpv_tick` (`main.gd:1690-1705`) | gimbal acceptance | *not determined* | needs owner review | CAM-FPV |

No observer is a clear new decimation. The remaining gains are shared values, not cadence moves.

## Price and ranking

At 240 Hz and 60 FPS, 40 µs per frame equals 10 µs per tick (rule 3).

| Item | Best number | Kind | What would price it |
| --- | --- | --- | --- |
| A. Record air and wind for GDScript presentation readers (overlays, HUD text, lighting, windsock) | `wind_at` ≈ 10 µs and `air_data` ≈ 12 µs per call in GDScript ([NK-7i](../NK-7i/README.md)); up to about 40–65 µs per frame with every reader on | estimate, headless 2026-11-28 | Rendered session at 1920×1080 with cost observations on; ledger buckets around `OverlayManager.snapshot`, `_observer_air` callers and `_advance_windsock_to` |
| B. Frame snapshot: one publication check and one crossing for #7–#10 | `FlightAudio.snapshot` is 36–76 µs per frame after NK-7g/7i/7m ([NK-7m](../NK-7m/README.md#gain), [NK-7g](../NK-7g/README.md)); the crossing and `_same_bits` share is unmeasured | upper bound | Buckets for `published_*`, `_same_bits` and the NativeStage wrappers in the same run, kernel timers on |
| C. Glow firing from the tick's own endpoint evaluation (#9) | one `stage_evaluate` per frame, about 9–12 µs (*inferred* from 34–47 µs for four stages in [NK-6b](../NK-6b/README.md)) | inference | `kStageGlowAudioKeys` self time in a rendered glow flight, and the key hit rate (below) |
| D. Hull guard bits once per endpoint (#2, #3) | at most ≈ 4.6 µs per tick: the second call's `_native_hull_guard` 3.3, crossing 1.2, kernel 0.08–0.15 ([Ugly Stik and electric rows](../NK-10/rows/)) | measured, instrumented upper bound | rule 4 switch run on those two aircraft |
| E. Kernel record: compressions and air once (#1, #4, #6, #7, #8, #14) | per tick, two compressions at ≈ 1 µs each (`stage_guard_collapsed` 1.02–1.12 µs includes them); per frame, two or three `pre_step_air` at ≲ 1 µs each (*inferred* from the 2.0 µs facts call in [NK-5i](../NK-5i/README.md)) | measured guard row, other parts inferred | headless probe with cost observations on and statistics attached, kernel timers on, plus a new `pre_step_air` counter |
| F. Pre-step reads the record (#16) | part of `pre_step`'s 1.10–1.47 µs (trim) and 2.92–3.56 µs (runway) in the kernel | measured upper bound | the same probe on a downwash aircraft |
| G. Shared Ct/Cp thrust and torque between torques and wash | ≲ 1 µs per frame | inference | as B |
| H. Clearance for the per-tick touchdown gate (#13) | unmeasured | — | ledger bucket on `wheels_clear_of_ground` during approaches |

**Per frame:** A, then B, then C (glow only), then E's frame part and G. **Per tick:** D, E, F, H.

**Alone against rule 3:** only A might clear 40 µs per frame, and only with several readers on together; its readers
belong to HUD, FW-RGB, FW and M5-W. Everything else ships only as a batch. E, the plan's core, saves a few
microseconds; its value is that it makes A, B and C exact and countable.

## Landing order

Each step has its own switch on one binary and counters for eligible and answered calls (rule 5). A step that changes
`nk_kernel.cpp` needs a fresh receipt and the installer gates. "Byte-identical" means the whole consumer output with
the step on, off and on the full reference, every tick or frame.

| Step | Change | Test and regimes | Deliberate mutation it must detect |
| --- | --- | --- | --- |
| 0 | Counters only: `pre_step_air` evaluations per key, and eligible and answered calls per endpoint method. NK-10 frame rows with cost observations on | `test_native_method_stats.gd`: counters on and off are byte-identical | none: no behaviour change |
| 1 | Session keeps the hull-guard bits from #2 for #3 when the tick, `sim.previous` and `sim.state` match; GDScript only | `test_native_ground_guard.gd`, `test_native_hull_rows.gd`: soft contacts and crash outcomes byte-identical in rolling, hull-contact and lake cases, and across a restore between publication and guard | reuse ignoring `sim.previous` |
| 2 | Kernel record (air, terrain, compressions, collapse), read by `stage_endpoint_air/torques/wash/facts`, `stage_compressions` and `stage_guard_collapsed`; invalidation as listed | `test_native_endpoint_{air,torques,wash,facts,compressions}.gd`, `test_native_ground_guard.gd`: air, ground, beyond terrain reach, lake-covered ground, spatial weather (refusal parity), a stale endpoint (state, aux or time changed after publication) and an unavailable one (no native stage, cost observations off, RC track, pending reset, derived class); the counter shows at most one `pre_step_air` per key outside the pre-step | key without time; no clear in `set_tick_context` (retractable gear with differing context bits); a 1e-9 change to a cached V |
| 3 | Native pre-step reads the record | `test_native_pre_step.gd`: next aux and RNG state byte-identical; counter at most one per key including the pre-step | record kept across `prepare_stage` |
| 4 | Frame snapshot (NK-7n, NK-7o): one session call per frame for #7–#10, with the smoke reading the same frame answer | `test_native_endpoint_air.gd`, `test_native_endpoint_torques.gd`, `test_native_glow_audio_keys.gd`, `test_native_glow_voice_render.gd` (rendered PCM with a running voice), `test_native_endpoint_wash.gd`; hand-over cost per frame reported apart from worker cost per block | one part answered while another part's condition refuses |
| 5 | Record air and wind for the GDScript readers (item A), each behind its owner's review | per reader: overlay snapshot, HUD lines, lighting inputs, windsock state byte-identical; prove alpha, beta and qbar equal `air_data` and `_observer_air` | a 1e-9 change to cached alpha |
| 6 | Glow firing from the tick, only if step 0 shows a hit rate of at least 99% | `test_native_glow_firing.gd`, `test_native_glow_finish.gd`, PCM as step 4 | a stale firing after `set_glow_context` |
| 7 | Clearance in the record for the touchdown gate | ground audio touchdown cases (`test_native_audio_band_rows.gd`) | clearance kept across a gear change |

Order by dependency: 0 first; 1 is independent; 2 before 3–7.

## Conflicts with NK-11 work in flight

| NK-12 step | Touches | NK-11 overlap |
| --- | --- | --- |
| 1 | `_session_after_input`, `_native_hull_guard`, `_refresh_soft_contacts` | `_session_after_input` is being edited by NK-11 |
| 2 | `set_tick_context`, `prepare_stage`, `prepare_heli_stage`, the endpoint methods, `NativeStage.install` | NK-11's context installed in one kernel call moves where `tick_` is replaced; `prepare_rotor_momentum` and the bindings at installation sit beside `prepare_stage` |
| 3 | `pre_step`, `nk_pre_step.hpp`, `_kernel_pre_step` | NK-11 step 5 (context from the integration call) and the blocked NK-11c |
| 4, 5, 7 | `published_*` in `flight_session.gd`, new `NativeStage` wrappers, audio, smoke and HUD readers | none functional; textual only in `native_stage.gd` |
| 6 | `integrate_tick`'s NK-6n block (`nk_kernel.cpp:3755-3768`) | NK-11 glow plan binding (its step 4) |

`_check_prop_strike` needs no NK-12 change: the strike proof reads only the state and the prepared disc.

## Not determined by reading

- The kernel cost of `pre_step_air`, `stage_compressions` and each `stage_endpoint_*` call; no row exists.
- Whether `air_data`, `_observer_air` and `observer_air_and_wind` equal `pre_step_air` in alpha, beta and qbar for
  every non-spatial weather. NK-7i proved v_air and V only.
- The glow firing hit rate: the tick evaluates it on the state before finish, at time `t + dt`
  (`nk_kernel.cpp:3757-3758`), while presentation passes the finished `continuous` and `tick * dt`.
- Which aircraft layouts carry a downwash index, so that the pre-step evaluates air.
- Frames per tick at 1920×1080 on the tour hosts, and whether HUD overlays, HUD text, lighting airspeed and statistics
  run in the standard tour.
- Whether a posed retractable gear's reach equals the unposed reach used by `_clear_of_ground`.
- Whether the endpoint aux's servo slots always equal the context aux (relevant to any native surface angles).
- Whether any production path calls `glow_voice_render` on an instance the main thread also uses. Reading found none.
- Whether the FPV tick observer carries integration state.

## What the plan text gets wrong or already has

- **Pricing.** "Gate P host rows block NK-12" understates the problem: NK-10's probe runs with cost observations off,
  so no row can price NK-12 until it turns them on and attaches the statistics adapter.
- **Mechanical snapshot.** It is GDScript plus render-node positions, not a kernel evaluation. Putting it in the
  record is a port.
- **Wheel rows.** Steer and anchors are aux slices and therefore part of the key; only speeds (`continuous`) and
  brake (`inputs`) are caller inputs.
- **"At most once per published endpoint."** The next tick's pre-step evaluates `pre_step_air` again for downwash
  layouts. The Done-when counter fails unless step 3 lands or the counter excludes the pre-step.
- **"As today's publication checks compare them."** Today they compare state and aux bits and the tick, not time
  bits.
- **Several kernel instances.** None of them evaluates an endpoint; the record has one home.
- **Thread safety.** The worker's voice owns its kernel; the record never crosses threads. The
  [NK-13 thread contract](../../../plans/native-kernel-roadmap.md#nk-13--kernel-engineering-baseline) wording should
  be checked against that.
- **Glow telemetry.** It has its own presentation conditions, not the published-endpoint ones, and costs a whole stage
  evaluation per frame.
- **Observer decimation.** Mostly done already through the presentation cadence and the accident-ledger hold.
- **Already done.** NK-5f's `published_gear_compressions` cache already shares compressions in GDScript, and NK-5i
  already folds the statistics sample's evaluations into one call.
- **Missing duplicate.** `stage_endpoint_air` evaluates `weather_wind` twice in one call.
