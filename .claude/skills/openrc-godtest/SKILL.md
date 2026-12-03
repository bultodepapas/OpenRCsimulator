---
name: openrc-godtest
description: "Plan, run, resume or assess OpenRC GOD TEST scenarios and three-aircraft performance tours. Use for automated flight/menu campaigns and their reports, not ordinary Godot unit scripts or generic MCP setup."
---

# Run a source-bound GOD TEST campaign

## Establish the workload

Read the [scenario guide](../../../tools/godtest/README.md#commands), or the [three-aircraft tour](../../../tools/godtest/PERFORMANCE_TOUR.md#run-the-complete-workload) when that campaign is requested. Start from the repository root with offline discovery:

```sh
python3 tools/godtest/godtest.py list
python3 tools/godtest/godtest.py performance-tour --dry-run --repeats 1
```

Use native Windows `python` where applicable. Inspect the expanded cases, requested phases, rendering and lease before launching. Keep the implemented V1 tour separate from the planned scenic/crash revision; verify current source before claiming planned phases. `godtest fleet` selects aircraft profiles; `sim_fleet` inspects compute hosts.

## Admit and retain the campaign

Follow [managed-host admission](../../../tools/godtest/PERFORMANCE_TOUR.md#managed-host-admission). On enrolled hosts, the worker owns engine, output and snapshot paths; caller `--godot`, `--out`, `--snapshot` and external manifests are refused. The graphical adapter's documented platform support is narrower than the checked-test pool. SSH access alone does not admit a rendered tour; never disable enrollment to force a launch.

For a genuinely standalone target, use fresh outputs and the guide's isolated profile. Verify actual engine/backend, host, GPU and display configuration. Keep baseline and candidate workloads matched and measurements uncontended. Retain original manifests, frozen inputs, run receipts and failed attempts. Use [recovery](../../../tools/godtest/PERFORMANCE_TOUR.md#recovery-and-verification) only within its supported route; standalone resume is not available on enrolled hosts.

## Judge the evidence

Rebuild reports from retained artifacts. Inspect [measurements and reports](../../../tools/godtest/README.md#measurements-and-reports): execution, data, coverage, flight outcome and performance are separate. Confirm requested phases, cleanup and eligible raw measurements. Headless runs cannot qualify graphics; exit zero cannot establish target-hardware performance. An eligible comparison remains exploratory, not a statistical regression verdict.

Report the tested source/configuration, actual workload and results, with omitted, failed or unsupported phases visible. Preserve the distinction between software checks, physical validation and hardware qualification.
