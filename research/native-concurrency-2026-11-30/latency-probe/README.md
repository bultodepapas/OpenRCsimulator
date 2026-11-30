# Statistics latency discriminator

Investigation only. Frozen input is main `6461011b7dee6e0f3fa19c01600baea4a7f312db` and the official Linux x86-64 Godot 4.8-beta2 executable. This value-only project does not import or qualify the application, change native-flight admission, or measure rendered responsiveness.

## Retained result and corrected analysis

All 36 component probes and the checked import passed. The original CI postprocessor expected two active-cache fields while the fixture recorded four, so that workflow remains red. Its source and archive are frozen. Use `analyze_receipts.py` for the four-field contract and `independent_verify.py` for an independently derived output oracle. The separate evidence-audit CI passed without rerunning the engine. [Receipts, results and exact commands](ci-evidence/README.md).

## Reproduce

From the isolated experiment checkout:

```sh
app/get-godot.sh
python3 research/native-concurrency-2026-11-30/latency-probe/run_campaign.py \
  --repo "$PWD" --out "$PWD/tmp/statistics-latency/campaign" \
  --engine "$PWD/.tools/Godot_v4.8-beta2_linux.x86_64"
python3 research/native-concurrency-2026-11-30/latency-probe/analyze_receipts.py \
  "$PWD/tmp/statistics-latency/campaign"
```

Use a new output directory. The [fixture description](statistics/README.md) explains the six pinned inputs, exact extracted functions, constructed ledgers and output comparisons. The preparer checks both Git blob identity and SHA-256 before creating an explicit minimal project.

## Frozen comparison

A1 and A2 are identical current data paths. B changes only the required output: the complete Statistics overview omits history until requested; its canonical page reader validates the ledger and copies at most 50 matching rows. The separate Home comparison substitutes the existing `summary` API for two `query` calls, projecting only the fields Home consumes. This is exact for the eligible frozen capture tested. The moving-active-flight control intentionally distinguishes a cached full query from the fresher HUD summary; these APIs are not universally interchangeable.

There are 36 sequential fresh processes: three paired blocks at each of 0, 100, 1,000 and 10,000 completed flights, ten bounded synthetic metadata event dictionaries per flight. Role order rotates A1/B/A2, B/A2/A1, A2/A1/B; size order rotates by block. Each process runs one recorded iteration. The common original-production oracle and directed correctness controls run before timing in every process. Thus service-cache misses are tested, while engine, allocator and machine caches are not cold-start claims.

Each iteration records overview preparation, first expansion, their directly timed total, second page and cumulative second-page total, plus cold and warm Home two-scope queries. Candidate outputs are compared as typed Godot Variant bytes after timing and receive their own signatures. Cases cover canonical aliases, filters, reset epochs, gaps, unavailable/invalid stores, a maximum sequence, terminal chronology, cache namespace separation and a nested large detail. Input mutation is refused. Every receipt is bound to its checked engine log by SHA-256.

The reducer requires all 36 receipts and 37 checked launches, exact commands, source and engine identities, valid timing arithmetic, matching outputs and log digests. It reports descriptive per-case medians, paired ranges and A/A spread. Three independent candidate samples do not support a p95/p99 product claim. Small durations may occupy a single timer-resolution bucket.

## Limits and decision

No Controls, layout, fade, real focus, displayed frame, GPU, physical input, writer thread, disk commit, native physics, worker scheduling or additional-core experiment runs here. Process CPU and peak RSS include the common reference oracle, fixture creation and correctness controls; they cannot establish query-only working-set savings. The first-history total exposes displaced cost, including B's repeated validation. A negative later-page result must be retained.

Advance only a supported data-path candidate to a rendered measurement through the normal Home/Statistics handlers. Preserve management/status fields, expansion state, keyboard/controller focus, delete fences and current writer completion. The native-concurrency plan and the owning flight-statistics A9/A10 gates govern promotion; this component campaign alone adopts no production change.
