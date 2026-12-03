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

Honor the requested host. On an enrolled machine, use the God Test CLI's managed route. The worker owns the engine, snapshot and output paths. Retain the job handle until teardown and reconcile an uncertain submission before retrying. On a standalone machine, the launcher prints its output directory, or accepts a fresh directory via `--out`. [Managed-host admission](../../../tools/godtest/PERFORMANCE_TOUR.md#managed-host-admission)

Run `godtest report --brief <run-or-suite-directory>` on the retained output. Summarize each vehicle's outcome, coverage, data validity and observed physics backend. For a car, include distance and braking speed. For a blimp, include distance and minimum clearance. For a helicopter or drone hover, include hold time and drift. For performance questions, read the `performance` verdict in `report.json` and identify the measured phase, resolution and renderer.

If a case fails, identify the first failed phase and its reason in the case report. Use `events.jsonl` for the phase sequence, `trajectory.csv` for movement and the printed engine log for startup or script errors. Link the relevant report or log and preserve the original attempt. Exit 1 can indicate partial coverage or ineligible data. Exit 2 indicates a configuration or tool failure. [Measurements and reports](../../../tools/godtest/README.md#measurements-and-reports)
