# Where the three-host fleet lost time

The two cars are the first place to profile. Both completed the drive and braking sequence on all three machines, yet their simulations advanced at only 0.145–0.387 seconds per wall second. The ten aircraft showed different problems on each machine. Megatron struggled throughout the circuit, Uranio usually held 60 FPS with occasional long frames, and ANGEL ran the simulation in real time while drawing more slowly than the requested 60 FPS. [Campaign, revision and attempt ledger](2026-12-03-three-host-fleet.md)

## Observed circuit pacing

These are Godot callback intervals on the selected 1080p attempts. The circuit columns give the median of the ten aircraft's individual results, giving each model equal weight. P95 and P99 are the times below which 95% and 99% of intervals fell. The last two columns count individual intervals across the ten circuits. The Turbo Lumber circuit on Megatron is included as a phase observation. Its full run remains ineligible because of missing initial Home drawing evidence.

| Ten right circuits | Mean FPS per aircraft, median | P95 / P99 (ms), median | Sim seconds per wall second, median | Intervals >50 ms | Intervals >100 ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| Megatron · Intel UHD 630, OpenGL | 13.4 | 85.8 / 95.6 | 0.672 | 10,393 / 10,666 | 843 |
| Uranio · RTX 3060 Ti, Vulkan | 60.0 | 18.1 / 19.4 | 1.000 | 19 / 31,886 | 0 |
| ANGEL · Apple M1, Metal, windowed | 41.3 | 27.1 / 28.1 | 1.000 | 0 / 21,240 | 0 |

The [45-row maneuver table](2026-12-03-three-host-maneuvers.csv) gives FPS, interval counts, percentiles, hitches, simulation pace and timing brackets for each model and host. The `over_33ms` count uses the recorder's 33.333 ms threshold. Each row identifies its original report by SHA-256.

- **Megatron has a sustained frame-budget problem.** The Avanti averaged 11.2 FPS and the Moonrunner 17.2. Even the faster aircraft missed real time. Of 10,656 attributable intervals wholly within the circuits, 10,469 reached the 12-tick ceiling. The stock Stik's typical interval contained 44.9 ms in the render bracket and 21.2 ms in physics. The Avanti recorded 51.1 and 29.7 ms respectively. Reducing only one cost may still leave the other above the 16.7 ms frame budget.
- **Uranio has a periodic hitch worth reproducing.** Of 34 circuit intervals above 33.333 ms, 33 spent their largest share in late `_process` after the frame observer, with a median of 30.81 ms there. The 23 gaps between successive such hitches within the same aircraft were all within 0.20 s of a multiple of 5.05 s. The longest circuit interval was 63.1 ms in the GP Extra. Trace periodic callbacks, progress reporting and sampling against those timestamps. Vary one observer's cadence and check whether the spike moves with it before assigning the cost to the game or the harness. [Frame timing boundaries](../../../app/render/frame_phases.gd)
- **ANGEL's stable circuits were slowest on the Corsair, Avanti and Mustang** at 35.1, 35.8 and 36.1 FPS. Simulation kept pace in all ten. The distinct 2880×1800 borderless observation produced a circuit median of 20.1 FPS versus 41.3 in the 1080p window. Resolution, window mode and run order changed together. A fixed-window render-scale sweep on the same scene would isolate pixel cost. The API window size and physical drawable are separate measurements.

## Cars, rotors and airship

| Main maneuver, mean callback FPS | Megatron | Uranio | ANGEL |
| --- | ---: | ---: | ---: |
| X-Cell hover | 12.4 | 60.0 | 32.5 |
| FPV5 hover | 16.3 | 60.0 | 50.3 |
| Bisonte drive and brake | 3.98 | 6.23 | 7.84 |
| Nitro drive and brake | 2.58 | 4.91 | 6.12 |
| Airship cruise | 8.63 | 60.20 | 21.94 |

**Car physics is expensive even after the transition into the drive.** Every attributable interval wholly inside the six selected drives reached 12 ticks (555/555). At 240 Hz these ticks advance 50 ms of simulation. The median physics bracket per interior interval for Bisonte / Nitro was 227 / 285 ms on Megatron, 161 / 205 ms on Uranio and 131 / 165 ms on ANGEL. The bracket spanning the scene?s physics callbacks accounted for almost all of this time. It includes the test harness and leaves the cost of the vehicle session itself unresolved. A separate pair of spikes occurred at the start of the Megatron Nitro drive. Of the first two intervals (4.40 and 5.75 s), 4.17 and 5.60 s fell in the render bracket. With only 97 intervals in that drive, its P99 equals its maximum. Both the initial stall and the persistent slowdown need their own reproducer.

**The airship shows a different cost distribution.** The median interior render bracket during cruise was 100.4 ms on Megatron and 31.9 ms on ANGEL, against 12.0 and 10.4 ms in physics. Uranio recorded 1.2 ms in render and 2.4 ms in physics. The helicopter also drew appreciably more slowly than the drone on both Megatron and ANGEL. Start comparisons with the same field, camera and graphics settings. The render bracket includes CPU submission, presentation and waits. GPU profiling is needed to distinguish shader or geometry work from synchronization.

## Startup, loading and Home

| Median elapsed seconds across 15 selected cases | Megatron | Uranio | ANGEL |
| --- | ---: | ---: | ---: |
| Instrumented startup to Home ready and drawn | 21.71 | 14.50 | 13.43 |
| Fly through ready, drawing and pilot binding | 7.50 | 2.47 | 4.35 |
| Return-Home phase start to `home_returned`, before dwell | 1.42 | 0.89 | 0.88 |

The startup screen exceeded 5 s in all 45 cases. The normal intro itself schedules 4.8 s, and startup waits for both the intro and the Home scene. Capture scene-ready, intro-finished and first draw independently with the intro enabled and skipped. Each run had a fresh process with unknown OS cache state. The separate launcher-to-bridge clock overlaps startup. [Intro](../../../app/ui/brand_intro.gd) · [Startup gate](../../../app/ui/startup.gd)

Fly exceeded the exploratory 2 s screen in 40/45 cases. For fixed wing, `Preparing flight scene` was the largest work interval on Megatron in all ten loads (median 2.85 s). On ANGEL, `Preparing contacts` was largest on eight, around 1.45–1.49 s. These are elapsed checkpoint intervals. Trace threaded scene load, scene attachment and first draw separately on Megatron. On ANGEL, time field, lake, track and collision-world setup separately, using the electric Extra or Twin Porter as the faster control. [Loading checkpoints](../../../app/app_root.gd) · [Flight setup](../../../app/main.gd)

The worst activity load was Megatron Nitro at 26.20 s. Fly to `flight_ready` took 6.42 s, then 15.38 s elapsed to `activity_ready_draw_observed` and another 4.40 s to `flight_draw_observed`. Those waits span preparation and benchmark synchronization. Trace the ground scene's world construction, resource preparation and first two draws independently. Nitro also had the longest return to Home on every host (3.30 / 1.71 / 2.12 s). [Ground scene](../../../app/vehicles/ground/ground_scene.gd) · [Activity loading and return markers](../../../app/debug/godtest_driver.gd)

## Defects and next checks

1. **Profile the ground tick first.** On Uranio, repeat Nitro and Bisonte at the same initial state and backend. Compare the existing session-only tick-cost test with the full scene. Split the full tick around checkpoint creation, model integration, contact solving, telemetry and signals. Record contact iteration counts before changing tolerances or iteration limits. Check P95 physics milliseconds per tick, drive wall/sim ratio, final distance and braking speed together. A 60 FPS frame has to accommodate about four 240 Hz ticks plus rendering. [Session tick](../../../app/sim/ground_vehicle/session.gd) · [Vehicle dynamics and friction sweeps](../../../app/physics/ground_vehicle/vehicle_dynamics.gd) · [Existing tick-cost control](../../../app/tests/test_rcv_vehicle_dynamics.gd)
2. **Separate graphics cost from simulation on the UHD 630 and M1.** Repeat the airship, stock Stik and Avanti at a fixed 1080p output. First vary only internal render scale, then restore scale and vary scene detail. Compare render-bracket P95, physics milliseconds per tick and simulation pace. Repeat with a qualified native backend where supported and label it separately. The earlier Intel tour changed backend, quality, AA, scale and frame limit, so it provides no matched regression baseline. [Intel experiment plan](../../plans/low-end-gpu-performance.md)
3. **Preserve and improve the Home and Retina checks.** Both Megatron Turbo Lumber runs had one frame and zero draw intervals in the initial Home phase. Across the 15 selected Megatron cases the median was three callbacks despite a two-second dwell. Trace the previous selection boundary, Home readiness and actual draws. Preserve the missing-evidence verdict. On ANGEL, capture requested size, window size, viewport, backing scale and drawable during window creation and after the first stable draw to localize the borderless mismatch. [Render evidence gate](../../../tools/godtest/render_evidence.py)
4. **Investigate log warnings with narrow reproductions.** A single Uranio Bisonte exit reported four leaked ObjectDB instances, with a clean process exit. Repeat under verbose object diagnostics, then loop entry and exit in one process and compare retained object IDs/counts. The hatch, crossover and sedan assets emitted UID-to-path fallback warnings in all 18 Megatron and all 30 ANGEL vehicle logs. Compare import metadata with Uranio before editing the assets. All 15 Uranio vehicle logs contained `OpVectorExtractDynamic is not supported yet.` Identify the emitting component and any rendering artifact. None of the 63 vehicle logs had an `ERROR:` line.
5. **Make pacing failures visible in the God Test brief.** Display sim/wall ratio, the phase's frame count and the pacing screen beside the maneuver result. The Uranio Bisonte completed braking while the drive advanced at 0.305× real time. Also give the frame-phase analyzer a distinct result when every interval exceeds its slow threshold. Its current slow-versus-all means are then identical, and the tie returns the first bracket, `tail_process`. The measured physics duration in the cars demonstrates why this label can misdirect profiling. [Brief reporter](../../../tools/godtest/godtest.py) · [Phase analyzer](../../../tools/godtest/frame_phases.py)

## Scope and reproduction

The offline analysis matched all 63 vehicle reports to their SHA-256 ledger entries and checked every reported phase's sample count and maximum against the raw interval stream (472 phase rows). Tables use one selected attempt per host/vehicle. The separate sizing control and repeat attempts are excluded from pooled counts. Physics and render brackets use `phase_valid` samples wholly inside the phase. Remaining time percentiles use the recorder's end-of-interval phase assignment, which can include transition work. These are application callbacks from instrumented reference-backend runs. Physical presentation, per-pass GPU cost and native production performance still need controlled measurements.

The 45 selected reports contain 81 pacing screens (72 missed, nine inconclusive). Restricting to the 44 eligible reports gives 70 missed and nine inconclusive. Uranio's nine inconclusives had an unscored partial tail. This small number of runs per configuration supports triage. Hardware acceptance requires matched conditions and repeated runs.

The local evidence collection's `summary/phase-pacing.csv` retains phase duration, P50/P95/P99/max, hitch counts, simulation pace, interval counts and timing brackets for all attempts. `summary/uranio-circuit-hitches.csv` contains the 34 timestamped Uranio circuit intervals. Rebuild both with `python summary/analyze_pacing.py <checkout>` from the evidence collection using the campaign's timing code and committed attempt ledger. For a single case, use `python tools/godtest/frame_phases.py <case-directory> --phase car_drive --json`. [Timing code and bracket definitions](../../../tools/godtest/frame_phases.py)
