---
name: openrc-godtest
description: Plan and run repeatable OpenRC God Test vehicle scenarios, mixed campaigns and the three-aircraft performance tour. Use the saved run evidence to explain results or diagnose a failed phase.
---

# OpenRC God Test

Use the source checkout's launcher. From the repository root it is `.\tools\godtest\godtest.cmd` in PowerShell and `./tools/godtest/godtest` on Linux or macOS. With that directory on PATH, the examples below work from any directory. The launcher uses the checkout's pinned editor for local runs. [Setup and commands](../../../tools/godtest/README.md#commands)

## Choose the workload

- Use `godtest list --brief` to find scenario names. Narrow the list with `--family plane`, `helicopter`, `drone`, `car` or `airship`. Pass a **scenario name** to `run` or `campaign`. Use `run --vehicle` to override the model within a compatible scenario.
- Use `quick` for the standard Stik, helicopter and drone smoke campaign. Use `campaign` for a requested vehicle order. Campaign options apply to every case. Run cases separately when they need different settings.
- Use `--dry-run` to inspect the expanded cases and configuration. For an execution request, run the chosen command without that flag and follow it to completion. Use `--headless` for a functional check and rendered mode for drawing, resolution or frame timing. For repeatable FPS and stutter measurements of the Stik, Avanti and Corsair, use `performance-tour` and its [measurement guide](../../../tools/godtest/PERFORMANCE_TOUR.md).

```sh
godtest list --family car --brief
godtest campaign mustang-pass helicopter-hover drone-hover bisonte-drive blimp-cruise --dry-run
godtest run nitro-drive --start runway --sample-s 6
```

## Launch and interpret the result

Honor the requested host. On an enrolled machine, use the God Test CLI's managed route. The worker owns the engine, snapshot and output paths. Retain the job handle until teardown and reconcile an uncertain submission before retrying. On a standalone machine, the launcher prints its output directory, or accepts a fresh directory via `--out`. Frozen source copies are cached under the output root (`snapshots/`) and reused after a verified stat check, so repeated runs of an unchanged checkout take seconds to prepare; run directories stay small. `godtest clean --dry-run` shows what `godtest clean` would prune; `--fresh-snapshot` forces a new copy. [Managed-host admission](../../../tools/godtest/PERFORMANCE_TOUR.md#managed-host-admission)

Every completed case prints a one-screen summary (also saved as `summary.json`): RESULT, CAUSE (the earliest decisive failure and where to look), SETUP (backend, renderer), PHASES (wall seconds, simulation/wall ratio, frame percentiles, FPS, 1% low, frames over 33 ms), FLIGHT numbers per family, HITCHES with their phase, LOADING against targets, MEMORY growth per Home visit, ENGINE errors with their phase, AT FAIL (the state snapshot at the first failure) and PERF (valid data that cannot qualify target hardware, such as a software renderer). A suite summary starts with SUITE PASS/FAIL and a ROSTER line when retained cases do not match the plan. Run `godtest report --brief <run-or-suite-directory>` or `godtest report --latest --brief` to print it again; `godtest runs` lists recent runs with verdicts and root causes; `--json` gives the structured form. `report` does not rewrite retained files unless `--rebuild` is given. For frame drops, slow loads or a first fault, `godtest diagnose <run-or-suite-directory> [--out <fresh directory>]` ranks callback-budget overruns per phase with the render/physics/process split, periodic hitches, pace, loading, Home growth and faults, each with a source and next experiment; exit 1 means a case needs attention, 2 invalid input. Summarize each vehicle's outcome, coverage, data validity and observed physics backend. For a car, include distance and braking speed. For a blimp, include distance and minimum clearance. For a helicopter or drone hover, include hold time and drift. For performance questions, read the `performance` verdict and identify the measured phase, resolution and renderer.

If a case fails, start from the CAUSE line: a supervisor fault (deadline, stalled heartbeat, launcher refusal) is in `execution.json`; an engine crash in `bridge/engine.log`; a driver fault or failed phase in `runtime.json` (`failure_snapshot`, `engine_errors`) and `events.jsonl`; movement in `trajectory.csv`. A benchmark pilot outcome or an accident fails only its phase and the run still completes its Home return and later cycles. Engine errors are recorded with their phase and the scenario continues unless `--fail-fast` was given. Link the relevant report or log and preserve the original attempt. Exit 1 can indicate partial coverage or ineligible data. Exit 2 indicates a configuration or tool failure. Exit 130 is cancellation. [Measurements and reports](../../../tools/godtest/README.md#measurements-and-reports)
