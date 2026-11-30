# Nested Windows field evidence

The [dated attribution record](../../../docs/research/native-concurrency-2026-11-29/field-attribution.md) interprets this evidence. The [single plan](../../../docs/plans/native-concurrency.md) owns priorities. This is a baseline attribution experiment, not an optimization implementation.

`source.zip` preserves the exact five files at experiment `40758c760bf5c861e9a5d47d42ac56b65739b105`, the five frozen startup-fixture dependencies, all 16 measured source/data inputs required by the strict reducer, and `.gitattributes`. Its 27 members use the original repository-relative layout. `source-manifest.json` records every file's byte length and SHA-256, the archive identity and the two explicit LF-Git-blob to CRLF-checkout conversions. Those two JSON inputs must retain their executed bytes. The archive is sufficient for offline reduction, not a complete project or qualified native build checkout.

The first attempt succeeded: [run 46416702156](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46416702156), job `141841118482`, artifact `15378202146`.

- `attempt-01.zip` is the complete original 61-member, 863,759-byte result, SHA-256 `617ecef4995860a79f05fcc1a4c6b5f94c5b761a5bd9d062868fa3ceead4bdca`. `archive-members.json` binds every member. The original logs and typed binaries remain inside it.
- `attempt-01/` exposes the original manifest, nine process reports, generated driver, installation records and complete reduction without newline normalization. Each of the three profiled engine logs in the ZIP retains all 4,732 rows. The reduction retains all 130 active signatures, selected zero-call contracts and the complete table size.
- `execution.json` retains the run/artifact identities and actual outcome. `lead-verification.json` records the unchanged reducer's exact semantic reproduction and disjoint arithmetic. `independent-review.json` records the separate raw-profile/Variant/provenance audit and malformed-evidence challenges; `independent-review.md` explains its conclusions.
- `job-log.txt.gz` retains the connector's decoded full job log re-encoded as UTF-8, preserving its BOM/CRLF. `job-log-provenance.json` describes that representation and hashes. Original checked engine logs remain exact in the result archive.

The source archive is 344,001 bytes, SHA-256 `894ecae5550bb81a18c08c849858b87eb3b1d85f068d955178cb0a8dfa047532`. It matched all 16 live run input hashes and the frozen prior/new harness hashes during the lead's successful offline reproduction. Timings from this source-editor host cannot be subtracted from the prior host's results to claim a speedup.

## Reproduce the reduction without launching Godot

From this research checkout, choose a new output directory. This command extracts the frozen source and result to distinct subdirectories. It retains original archive member bytes; it does not normalize text line endings.

```sh
field_evidence=research/native-concurrency-2026-11-29/field-ci-evidence
field_review_dir="$(mktemp -d /tmp/openrc-field-review.XXXXXX)"
python3 -m zipfile -e "$field_evidence/source.zip" "$field_review_dir/source"
python3 -m zipfile -e "$field_evidence/attempt-01.zip" "$field_review_dir/result"
python3 "$field_review_dir/source/research/native-concurrency-2026-11-29/field-probe/reduce.py" \
  "$field_review_dir/result"
```

The strict reducer checks its old fixture dependencies, assembled driver, exact new five-file roster, all 16 input hashes, installation identities, checked logs, all profile rows/counts/nesting, observer-control bands, every immediate field witness and the original complete flight/world oracles. It writes `reduction.json` in the extracted result directory. Compare that JSON object to the retained original; a successful rerun supplies no new timing samples.

For a new engine execution use the matching real experiment checkout and its scoped workflow, with the unchanged full import, original qualified input and installer checks. The qualified input ZIP is already retained in [the startup evidence](../startup-ci-evidence/README.md); it is not copied again here. The published workflow downloads the live upstream artifact and will fail after that artifact expires. A future execution must declare its input acquisition route and preserve the original gate checks, or perform fresh qualification. Offline source extraction is not permission to skip admission or run an incomplete project.
