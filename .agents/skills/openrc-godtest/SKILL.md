---
name: openrc-godtest
description: "Plan, run or assess repeatable OpenRC GOD TEST vehicle scenarios, mixed campaigns and three-aircraft performance tours. Use saved run evidence to explain results or diagnose a failed phase."
---

# Run a source-bound GOD TEST campaign

Use the checkout's launcher: `./tools/godtest/godtest` on Linux/macOS or
`.\tools\godtest\godtest.cmd` in PowerShell. It uses the pinned editor by default for local
runs. With that directory on PATH, the examples below work from any directory;
relative input/output paths resolve from the calling directory.
[Setup and commands](../../../tools/godtest/README.md#commands) own the options.

## Choose the workload

- Discover scenario names with `godtest list --brief`; filter with `--family`
  `plane`, `helicopter`, `drone`, `car` or `airship`. Pass scenario names to `run`
  or `campaign`; `run --vehicle` overrides a compatible scenario's model.
- Use `quick` for the standard Stik, helicopter and FPV drone smoke campaign.
  Use `campaign` for a requested scenario order. Campaign options apply to every
  case; use separate runs for different settings. `quick` fixes its vehicle and
  phase selection; campaign-wide vehicle overrides are unsupported.
- Inspect expanded cases, phases, rendering and lease budget with `--dry-run`.
  For an authorized execution request, then run without that flag and follow it
  through completion. Use headless mode for functional checks and rendered mode
  for drawing, resolution or frame timing.
- Use the [performance tour](../../../tools/godtest/PERFORMANCE_TOUR.md#run-the-complete-workload)
  for repeatable Stik/Avanti/Corsair timing. Keep implemented V1 separate from the
  planned scenic/crash revision. `godtest fleet` selects aircraft profiles;
  `sim_fleet` inspects compute hosts.

```sh
godtest list --family car --brief
godtest campaign mustang-pass helicopter-hover drone-hover bisonte-drive blimp-cruise --dry-run
```

## Admit and retain the campaign

Honor the requested host and follow
[managed-host admission](../../../tools/godtest/PERFORMANCE_TOUR.md#managed-host-admission).
On enrolled hosts, use the managed route: workers own engine, snapshot and output
paths and refuse caller overrides or external manifests. Graphical support is
narrower than the checked-test pool; SSH access alone does not admit a rendered
run. Retain the owning handle and reconcile uncertain submissions before retrying.

For a standalone target, use a fresh directory on the
[configured scratch drive](../../../docs/TOOLS.md#scratch-and-caches), with
`OPENRC_GODTEST_OUTPUT_ROOT` or `--out` when needed; do not assume the automatic
fallback satisfies the Windows system-drive rule. Keep the isolated profile,
actual engine/backend and relevant GPU/display identity. Match baseline and
candidate workloads and keep measurements uncontended. Preserve frozen inputs,
receipts and failed attempts.

## Report and recover

Use `godtest report --brief <run-or-suite-directory>` on retained output. Explain
outcome, coverage, data validity and actual backend per vehicle. Eligible activity
reports add hover hold/drift, car distance/braking speed or blimp distance/minimum
clearance. For failure analysis, inspect the first failed phase, `events.jsonl`,
`trajectory.csv` and the printed engine log. Live progress is advisory.

Suite `report` and `resume` reject a stopped campaign when the recorded `cases`
do not match `planned_cases` in `suite.json`; altered rosters are also refused. Inspect retained
case artifacts individually. After reconciling active ownership, use a fresh
campaign when required. Follow only the supported
[recovery route](../../../tools/godtest/PERFORMANCE_TOUR.md#recovery-and-verification);
enrolled hosts do not support standalone resume.

Read [measurements and reports](../../../tools/godtest/README.md#measurements-and-reports).
Exit 1 can mean partial coverage or ineligible data; exit 2 indicates configuration
or tool failure. For performance, read `report.json`'s performance verdict and
identify phase, resolution, renderer and cleanup. Execution, flight outcome,
physical validation and hardware performance remain separate claims. Headless
runs do not qualify graphics, and eligible comparisons remain exploratory rather
than statistical regression verdicts. Report missing or unsupported phases.
