# GOD TEST audit evidence — 6 December 2026

The [dated audit](../2026-12-06-code-audit.md) is preserved from the earlier review of
`1c7bcdd9189acf895a98c269478e1ab80282eddd`. Its historical statement that no commit
was made describes that review; the documents and evidence were integrated into
a dedicated audit branch on 7 December. The simulator code was not changed.

The JSON outputs and logs here are retained originals. Historical temporary paths
identify disposed fixtures, not portable files to reopen. Re-run the committed
probes to create new fixtures. The [import receipt](import-receipt.json) records
the source bundle and byte identities of the imported files.
The Markdown report's header uses backslash hard breaks instead of trailing
spaces; the import receipt retains both its original and repository byte hashes.
Its text, findings and audited source identity are unchanged.

## Reproduce

From a full source checkout, with Python 3.12, first follow the shared
[scratch setup](../../../../research/god-test/README.md#scratch-setup). Then:

```sh
python3 research/god-test/2026-12-06/reproduce_evidence_gaps.py --repo .
python3 research/god-test/2026-12-06/reproduce_workflow_contracts.py --repo .
python3 research/god-test/2026-12-06/reproduce_runner_boundaries.py .
```

These are observed-baseline probes, not regression tests asserting repaired behavior.
They use temporary artifacts and mocked launches; no Godot, GPU or remote job runs.
They depend on the existing fixture helpers and source at the recorded revision.
After a repair, update the owning production tests to assert the corrected contract.

## Retained evidence

- [Structured 15-finding backlog](backlog.json).
- [Report/reducer outputs](evidence_gap_results.json).
- [CLI/recovery outputs](workflow_results.json).
- [Finalization and snapshot outputs](runner_boundary_results.json).
- [Source and environment identity](audit_identity.json).
- 271 GOD TEST and 31 frame-watch unit-test results (raw logs not retained; rerun the suites on the audited commit).

The [7 December deeper audit](../2026-12-07-deep-code-audit.md) adds separately identified
findings and fresh portable checks; it does not replace the original evidence.
