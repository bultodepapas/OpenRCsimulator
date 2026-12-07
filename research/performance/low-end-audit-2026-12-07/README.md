# Low-end audit source evidence

The [dated report](../../../docs/research/performance/low-end-audit-2026-12-07.md)
owns findings, settings, priorities and validation proposals. This directory holds
reproducible source evidence for VQ-07h-A2-R1, PT1h-R15 and NK-10.

## Reproduce

From the repository root, with both recorded commits available:

```sh
python3 research/performance/low-end-audit-2026-12-07/inspect_source.py
```

This prints JSON. To retain a fresh result, create its parent directory and use
`--out /absolute/new-result.json`; an existing output file is refused. The default
revisions are main `1c7bcdd9189acf895a98c269478e1ab80282eddd` and v4.0.2
`d2203ae6201db9bfaed8649d77181bb6d54869f0`. `--base` and `--release` allow an
explicit later comparison; failed witnesses require renewed inspection.

The script reads Git objects rather than the working tree. A partial clone may
retrieve missing objects through its configured Git remote. It records Git blob
IDs, SHA-256, line counts, release equality and eleven mechanical source
witnesses. Configuration arithmetic explains catch-up capacity and nominal pixel
area. These are **not runtime tests or performance measurements**; a passing
source witness does not prove a bottleneck, a speedup or absence of other work.

`source_inventory.json` is the retained result. `findings.csv` is a compact triage
index, not a second specification. `historical_statistics.json` records the
additional GitHub-source equality checks for the historical five-second-stutter
lead. The source identities support applicability, not causal attribution.

No engine, GPU benchmark, flight capture or physics test was executed for this
source-only audit. Consult the dated report for target-host experiments and the
limits of previously recorded hardware measurements.
