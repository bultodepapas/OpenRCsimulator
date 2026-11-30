# NK-8c — the exhaust smoke's propeller wash from the published endpoint

2026-11-29. Windows 11 x86_64, pinned Godot 4.8-beta2, MinGW-w64 GCC 15.2.0, the [NK-4](../NK-4/README.md) build route
and its nineteen installer gates. Plan: [presentation work and qualification](../../../plans/global-performance-visual-quality.md#november-28-presentation-and-ground-profile).

## Why

A v2 smoke profile carries the propeller's slipstream into the smoke. For every accepted tick that the smoke
observer samples, `main.gd` `_profile_smoke_wash` evaluated this in GDScript:
- the datum air data (`Air.compute` with `wind_at`);
- the density;
- `Propulsion.thrust_torque`;
- `Slipstream.wake`.

That cost about 90 µs per frame on the 28 November per-frame attribution (smoke 0.45–0.6 ms in all,
[roadmap](../../../plans/native-kernel-roadmap.md)). The stock aircraft with a slipstream are the Corsair, the P-51 and
the GP Extra 300S. The native stage already mirrors every one of these laws bit for bit for the same endpoint:
`pre_step_air` ([NK-7i](../NK-7i/README.md)), `prop_thrust_torque` and the glow blade model
([NK-7m](../NK-7m/README.md)), and `wake_state`.

## Change

- `nk_kernel.cpp` `stage_endpoint_wash(s, aux, time_s, rpm)` answers `[w]`, where w is
  `Slipstream.wake(v_air, thrust, torque, propulsion, rho).w`.
  - `v_air` and the density are the endpoint's, as `pre_step_air` evaluates them.
  - Thrust and torque come from a glow stage's blade model at `Propulsion.axis`' axial speed, otherwise from the
    stage's Ct/Cp propeller.
  - It answers empty for spatial weather, for a stage without a slipstream and for one without propeller tables.
- `NativeStage.endpoint_wash` binds it.
- `FlightSession.published_endpoint_wash(s, time_s, rpm)` answers under `published_endpoint_air`'s conditions, and
  also requires `s` to carry the published bits and `time_s` to equal `sim.time()`.
  - Hook: `native_endpoint_wash_enabled`.
- `render/smoke/smoke_wash.gd` holds the wash:
  - `speed()` asks the session first and otherwise calls `reference_speed()`, the GDScript specification (the former
    `main.gd` arithmetic);
  - `vector()` clamps the speed and turns it into render axes, as before.

  `main.gd` `_profile_smoke_wash` keeps its gates (profile version, slipstream, running, finite inputs) and calls it.
  The companion manifest's `main.gd` pin is renewed.
- Presentation only: nothing here reaches the simulation.

## Evidence

- `app/tests/test_native_endpoint_wash.gd` (13 checks) flies the three stock aircraft with a slipstream:
  - the Corsair and the P-51, whose Ct/Cp propellers answer;
  - the GP Extra 300S, whose glow blade model answers.

  Each flies 480 frames of four ticks on the production field in calm, gusty, turbulent and spatial weather, with
  throttle and pitch changes. Every frame:
  - the native w equals `SmokeWash.reference_speed` bit for bit;
  - `SmokeWash.speed()` and `vector()` are byte-identical with the hook on and off;
  - another time or another state is refused.

  The native answer served all 480 calm, gusty and turbulent frames, with a positive wash in each; spatial weather
  kept the reference. A 10⁻⁹ change is detected.
- On the installed binary, with the checked runner, these suites pass with 0 failures:
  - every `test_native_endpoint_*` script: air 13, torques 21, facts 218, compressions 110, wash 13 checks;
  - `test_native_stage` (104) and `test_native_session`;
  - the smoke suites: aux 60, bindings 28, profiles 36, renderer v2 44, steady schedule 4, system 57;
  - `test_presentation_sources` (233);
  - `test_main_startup_cleanup` (29) and `test_main_startup_overlap` (18).

  The companion suites stop on the solver pin until it is renewed. `tools/companions/rebind.py` replays all nine
  retained companion tapes byte-identically (2,881 rows each), and its `--accept` re-pin follows this change.
- All nineteen installer gates pass for binary `3bb76aeaf922a50c539070584a72cbfd6562b38dc965e935a5ee385fed5f9903`,
  and the mutant build still fails (112,456 of 140,771 identical). Accepted results (tool root, not in Git):
  - `stage-20261129T045738414001Z.json` `14e07648cd762536128d8d0079b876902e39a2222ee674b67f786219275a4dfc`
  - `stage_mutant-20261129T050400336724Z.json` `a1dc830b7aa7a3acc03c013300148a6e45687899dbf3095ba0e36dd225fab91d`
  - `trajectory-20261129T045817422869Z.json` `548016425392ea20d53af285e5f2f3a8ed2588073403181d09265f2405775092`
  - `legacy-ground-20261129T050340113993Z.json` `6675c9fd47dc0d1d13979f5671d954fcd74781cc7aae150addb8b7fa28e93a11`
- An independent review of the candidate found no defect. Two points remain:
  - like the other `test_native_*` scripts, the test passes as a skip without a library that has the method;
  - the wiring of `main.gd`'s arguments (`_aux[0]`, the tick time and state) is checked by reading, not by a test.

## Gain

The setup was headless, with the native backend, the production field and cost observations on. Each run took 2,000
accepted ticks at 0.8 throttle after 400 warm-up ticks, with the hook alternating every tick in one process
(`SmokeWash.speed` and `vector`). The host was loaded by other work, so read the paired difference, not the absolute
values. Median per sampled tick:

| Aircraft | Calm, µs | Gusty, µs |
| --- | --- | --- |
| Corsair (Ct/Cp) | 39 → 23 | 40 → 24 |
| P-51 (Ct/Cp) | 39 → 24 | 40 → 23 |
| GP Extra 300S (glow blade model) | 70 → 26 | 74 → 27 |

The native stage answered all 1,000 native-arm ticks in every row. Multiplying the per-sample differences by four
gives about 65 µs on the Corsair and P-51 and 180 µs on the GP Extra 300S. That arithmetic assumes four wash
observations per rendered frame, as with per-tick sampling; the default [presentation cadence](../../../../app/render/presentation_cadence.gd)
normally coalesces observations once per rendered frame. Measure actual sample counts and complete live frames
before claiming a frame saving. What remains per sample is the session's publication checks (`_same_bits` on the
state and aux) and the render-axes turn.

## Scope

- Windows x86_64 and Linux x86_64. The local Linux installation had gone stale before this batch: eight mirrored
  sources had changed since its build. It was rebuilt on 29 November from the same bytes in WSL Ubuntu (g++ 13.3.0,
  pinned Linux editor), and all nineteen installer gates pass with Windows’ comparison counts; the mutant fails
  (112,466 of 140,771 identical). Binary: `5ff42505c11d3296b96d378f03c8a4be2c06ad3fca74d60dad703bf4a497c531`. The pool’s Linux hosts ran the installed library natively:
  `test_native_endpoint_wash` 13 checks, `test_native_endpoint_torques` 21 and `test_native_stage` 104, 0 failed.
  These are Linux build/parity results; the timing table above remains Windows evidence.
- macOS: the Apple Clang source route builds the same kernel for flights in the screened stock domain. The M1
  parity run for this batch remains open. An absent method or refused published endpoint keeps the reference.
  The ordinary universal Mac export keeps reference flight physics;
  the [November 28 native ARM64 source tour](../../god-test/2026-11-28-m1-native-tour.md#native-kernel-on-macos-arm64)
  is separate evidence and does not qualify the new wash entry.
- The legacy smoke backend (`--smoke-backend=legacy`) samples its wash at the interpolated presentation clock, not at
  a published endpoint, and keeps the reference.
