# Statistics data path component

The fixture compares the data that the Statistics screen and Home consume at source `6461011b7dee6e0f3fa19c01600baea4a7f312db`. It requires the official Godot 4.8-beta2 binary at `cafc17a192acf67903910a68aeb3c076c0907a4b`. The project uses no flight, native kernel, storage, renderer, display text, or user profile. It measures elapsed host time for GDScript data processing.

```sh
python3 prepare.py --repo /path/to/pinned-checkout --out /path/to/new-project
# Use the repository's checked runner around this command, requiring STATISTICS_LATENCY_COMPONENT_OK.
"$GODOT" --headless --audio-driver Dummy --path /path/to/new-project --script res://harness.gd -- \
  --out=/absolute/path/receipt.json --variant=A1 --size=100 --seed=731 --samples=1 --warmups=0
```

Preparation verifies all six upstream Git blob IDs and SHA-256 digests in [inputs.json](inputs.json). It copies the schema, reducer and aircraft identity unchanged. It extracts the stock service query, summary and active-record update methods, and the screen's newest-first sort, expanded-ID prune and record-ID methods verbatim. Each timed screen operation begins with an empty service cache. Home reports the first pair of selected-aircraft and pilot-total queries, followed by the same pair with populated caches. Each process first constructs and checks an untimed oracle. “Cold” describes an empty application-level query cache in an already loaded process.

| Charged phase | Stock A1 and A2 | Candidate B |
| --- | --- | --- |
| Statistics overview | Service full query and caller's deep copy, then screen's deep copy and descending sort | Same service code and metadata using validated `include_history=false` and a separate cache |
| Immediate first page | Stock expanded-ID scan, first 50 row references, full rendered-history deep copy | Independently validate the frozen ledger, reuse the exact production scope predicates, reverse canonical primary sequence, and deep-copy up to 50 matching visible records |
| Next page, when available | Full-history equality check, expanded-ID scan, next 50 row references, full rendered-history deep copy | Revalidate the frozen ledger and copy the next 50 matching visible records |
| Home lifetime text inputs | Public `query` for selected aircraft and all aircraft | Public `summary` for both scopes |

The receipt records per-iteration microseconds, including immediate-open and through-second-page totals. `-1` means the UI has no next page. Shipped UI construction, per-row widgets, scene insertion, draw, translations, and focus cost lie outside this fixture. The candidate assumes no expanded prior rows. Actual UI adoption requires retained expansion across pages, deletion and refresh, scoped Back/focus restoration, stale-result rejection and finite copy/publication work. Ordered streak calculations retain the source reducer's distinct terminal-sequence ordering.

The deterministic ledger contains 0, 100, 1,000 or 10,000 flights, each with ten bounded synthetic detail records. The receipt records the byte length and SHA-256 of Godot's binary serialization of the whole ledger and checks the 64 MiB value bound outside timing. Store canonicalization, packet framing and disk writes are outside this workload. Full non-history results, selected page contents and both Home availability flags plus six displayed values are compared with the stock oracle using `var_to_bytes`. The report retains independent digests of each iteration's actual outputs. Controls cover alias namespaces and epochs, distinct UTC dates in ledger order, absent selection, hidden gaps, invalid order, exact maximum sequence, a 128-detail flight, a crash before tied/later flight completion, mixed overview/full-query caches, frozen active data, and an unavailable store.

A moving-flight negative control intentionally distinguishes the existing caches. After a cached query at 4.125 airborne seconds, an active detector can reach 4.25 before query invalidation. At that point `summary` returns 4.25 and the full cached query returns 4.125. The frozen Home projection and running HUD have different freshness contracts. No asynchronous worker or publication is simulated.
