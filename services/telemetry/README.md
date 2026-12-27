# OpenRC telemetry receiver

The [November 21 production audit](../../docs/research/telemetry/TELEM-AUDIT-2026-11-21/README.md) recorded deployed v0.3.0 traffic and checked configuration in the v0.3.2 packages. The [telemetry plan](../../docs/plans/telemetry.md#completion-plan-telem-1626) tracks release and operations qualification. The commands below include a loopback setup.

Python 3.12, Starlette + uvicorn, jsonschema (Draft 2020-12), stdlib `sqlite3` and `urllib`. No ORM. The canonical generated contracts in `research/telemetry/contracts/` are the schema source; `research/telemetry/reference.py` is the semantic reference and is exercised by `tests/test_equivalence.py` (the service never imports research code).

## Layout

| Path | Purpose |
| --- | --- |
| `openrc_telemetry/contract.py` | Strict decode (duplicate keys, NaN/Infinity, depth, UTF-8), schema + semantic checks, report validation |
| `openrc_telemetry/ingress.py` | ASGI app: `POST /v1/batches`, `GET /healthz`, optional `GET /v1/reports/weekly` |
| `openrc_telemetry/limits.py` | Per-client address HMACs and one global token bucket. Key rotation is checked on a subsequent limiter check |
| `openrc_telemetry/storage.py` | Raw batches and deduplication keys, ID-free dated aggregates and a separate publication intent ledger |
| `openrc_telemetry/rollup.py` | Daily GPU and stock-vehicle tables with the 20-token suppression rule |
| `openrc_telemetry/report.py` | Deterministic weekly Markdown and digest |
| `openrc_telemetry/publisher.py` | Reconcile-then-create GitHub issue publisher with a durable intent ledger |
| `openrc_telemetry/counters.py` | ID-free daily ingest counters per fixed status category (TELEM-20) |
| `openrc_telemetry/insights.py` | Unsuppressed ID-free daily cells for several context dimensions and the weekly operator insights report with per-cell disclosure (TELEM-16/17) |
| `openrc_telemetry/cli.py`, `__main__.py` | `serve`, `purge`, `rollup`, `report`, `insights`, `publish`, `status`, `check-release` |
| `tests/` | `unittest` suite incl. equivalence with `reference.py` and a fake GitHub server |

## Run locally

Run from `services/telemetry`. In a second PowerShell terminal, use `curl.exe` for the example request while the server is running.

```powershell
uv venv --python 3.12 U:\OpenRC\tmp\telem-svc-venv
uv pip install --python U:\OpenRC\tmp\telem-svc-venv\Scripts\python.exe -r requirements.txt
$env:OPENRC_TELEMETRY_RELEASES = "v0.2.7"
$env:OPENRC_TELEMETRY_DATA_DIR = "U:\OpenRC\tmp\telem-data"
U:\OpenRC\tmp\telem-svc-venv\Scripts\python.exe -m openrc_telemetry serve --host 127.0.0.1 --port 8787
curl.exe -i -X POST -H "Content-Type: application/json" --data-binary "@..\..\research\telemetry\examples\batch.json" http://127.0.0.1:8787/v1/batches   # 202
```

Run the tests from `services/telemetry` (set `TEMP`/`TMP` to a scratch drive first):

```powershell
U:\OpenRC\tmp\telem-svc-venv\Scripts\python.exe -m unittest discover -s tests -t .
```

The default schema directory resolves `../../research/telemetry/contracts` relative to this directory, so repository runs need no configuration. With an empty release allowlist every batch is rejected with 422 (fail closed; `serve` warns).

## Configuration (environment)

| Variable | Default | Meaning |
| --- | --- | --- |
| `OPENRC_TELEMETRY_DATA_DIR` | `./data` | Default directory for both databases |
| `OPENRC_TELEMETRY_RAW_DIR` / `_AGGREGATES_DIR` | the data directory | Separate locations; the container uses `/data/raw` and `/data/aggregates` (two volumes) |
| `OPENRC_TELEMETRY_SCHEMA_DIR` | `../../research/telemetry/contracts` | Folder with `batch.schema.json` and `report.schema.json` (container: `/app/contracts`) |
| `OPENRC_TELEMETRY_RELEASES` | empty | Comma list of accepted `build.release_id` values: exact tags or series prefixes `vX.*` / `vX.Y.*` (for example `v0.2.*,v0.3.*`), so a new tag in an accepted series is never dropped because it was not added in time. Anything else refuses to start |
| `OPENRC_TELEMETRY_SUSPEND_RELEASES` | empty | Releases (tags or prefixes) answered with `410`: clients stop collecting for the rest of their process; nothing is stored |
| `OPENRC_TELEMETRY_SUSPEND_ALL` | unset | `1` answers every batch with `410` (operator off switch) |
| `OPENRC_TELEMETRY_PURGE_INTERVAL_S` | `300` (30–1800) | `serve` schedules raw-row deletion this often. Its cutoff is 48 h minus the interval and 60 s, leaving the 47 h rollup window open |
| `OPENRC_TELEMETRY_TRUST_PROXY` | `0` | `1`: use the right-most `X-Forwarded-For` entry. Set only when every request passes the trusted proxy, which must append the peer address |
| `OPENRC_TELEMETRY_COUNTRY_DB` | unset | Path to a local DB-IP Country Lite, GeoLite2-Country or GeoIP2-Country MMDB file for [automatic country estimates](#country-estimates). Unset or unavailable yields unknown |
| `OPENRC_TELEMETRY_CLIENT_BURST` / `_CLIENT_REFILL_PER_S` | `20` / `0.1667` | Per-client bucket (about 10 requests/min sustained). Zero refill exhausts the bucket until its key rotates |
| `OPENRC_TELEMETRY_GLOBAL_BURST` / `_GLOBAL_REFILL_PER_S` | `200` / `50` | Global ingress cap. With zero refill, an exhausted global bucket remains empty until restart |
| `OPENRC_TELEMETRY_MAX_CLIENTS` | `100000` | Bound on tracked limiter keys; beyond it new clients get 429 |
| `OPENRC_TELEMETRY_MAX_RAW_BYTES` | `2147483648` | New writes receive 503 at this live-page limit. Identical retries retain their original expiry and acknowledgment. The quota excludes free pages and WAL bytes |
| `OPENRC_TELEMETRY_REPORT_TOKEN` | unset | Enables `GET /v1/reports/weekly` (Bearer token); unset means 404 |
| `OPENRC_TELEMETRY_GITHUB_API` | `https://api.github.com` | API base (https, or http on loopback for tests) |
| `OPENRC_TELEMETRY_BOT_AUTHOR` | unset | Login that authors the issues (for example `my-app[bot]`); required for `publish --execute` |
| `OPENRC_TELEMETRY_ISSUE_LABEL` | `telemetry` | Label set on created issues |
| `GITHUB_TOKEN` | unset | Used for private issue execution or recovery. The service omits the token from logs and output |

## Endpoints

| Request | Result |
| --- | --- |
| `POST /v1/batches` | `202` accepted or identical replay (empty body, as in the OpenAPI); `408` body not received within 10 s, connection closed; `400` malformed JSON, duplicate key, NaN/Infinity, bad UTF-8, depth; `409` same `batch_id` with other bytes, or overlapping session/seq; `410` suspended release or `SUSPEND_ALL` (never stored); `413` over 32768 bytes (checked while reading, before parsing); `415` not `application/json` (UTF-8 only) or an unsupported `Content-Encoding` (omitted, empty and `identity` are accepted); `422` schema, sequence order, histogram/duration, 30 s window floor, unapproved release, finite-overflow numbers; `429` + `Retry-After` (IPv6 clients are limited per /64); `503` storage unavailable or full |
| `GET /healthz` | `200 {"status":"ok"}` checks HTTP liveness only. Use receipt and rollup evidence for data flow |
| `GET /v1/reports/weekly?week=2026-W47&release=v0.2.7` | `Authorization: Bearer <token>`; `200 {"title","body","digest"}`; `401`, `400`, `404` when disabled |
| anything else | `404` (`405` for a wrong method on a known path) |

Error bodies are `{"code": "<fixed category>"}` and never echo input. Request bodies, addresses, headers and jsonschema messages are never logged; only fixed categories (for example `category=schema`). uvicorn access logs are disabled.

## Storage and retention

- `raw.sqlite` holds batches (`batch_id` primary key, body digest, session, receipt time/day, body) and the `(session_id, seq)` dedup keys. WAL, `synchronous=FULL`, `secure_delete=ON`, incremental auto-vacuum. One transaction per batch; dedup and conflict come from the constraints, not from a cache.
- `aggregates.sqlite` holds ID-free daily tables, daily status rows and publication intents. The daily GPU table also keeps the summed 8-bucket frame-interval histogram (`hist0`…`hist7`) and excluded-gap total. The weekly report uses these for slow-frame shares and intervals over 100 ms per minute. The receiver refuses an aggregate store from before the histogram columns were added. Preserve its data and publication ledger, and verify compatibility on a disposable aggregate copy before switching a deployed service. Report v2 publishes under `weekly-v2/<week>/<release>`. Reconcile any earlier publication for the same week before attempting a new issue.
- **Raw data must never be backed up** (nor snapshotted, replicated or copied: `raw.sqlite`, `raw.sqlite-wal`, `raw.sqlite-shm`). The [retention contract](../../docs/plans/telemetry/data-contract.md#retention-and-aggregation-lifetimes) requires erasure within 48 hours of each receipt across all readable copies.
- Manual `purge` deletes raw rows at age 48 h or older, runs `incremental_vacuum` and attempts `wal_checkpoint(TRUNCATE)`. Exit 1 means the checkpoint was busy. Rerun the idempotent purge. For dated aggregate, status, counter and rollup rows it deletes dates strictly before today (UTC) minus 180 days. Rows on the cutoff date remain. The purge clears stored report text when the first day of its week reaches the aggregate cutoff. Minimal publication metadata retains the digest, target binding, attempt state and issue number for reconciliation. Qualify the 180-day summary requirement and all-copy raw erasure separately, including WAL, backups and restores. [Operator drill](../../docs/plans/telemetry/delivery.md#retention-and-logging-feasibility)
- Dedup protection ends with the record's expiry, as documented in the data contract.

## Operations

`serve` purges at startup and every `OPENRC_TELEMETRY_PURGE_INTERVAL_S`. A busy WAL checkpoint logs `purge category=checkpoint_busy` and schedules a retry after 15 seconds. Repeated warnings require an operator to check the blocking reader and the expiry deadline. `status.retention_ok` checks the ages of the current logical rows. Qualify readable copies independently. Run the other jobs from cron or a systemd timer next to the service. In Docker use `docker exec <container> python -m openrc_telemetry ...` so the commands share the container's SQLite WAL index.

| Job | Schedule (UTC) | Command |
| --- | --- | --- |
| Independent purge | Every five minutes, with a six-minute expiry lead and a 15-second retry on failure | `python -m openrc_telemetry purge --scheduled` |
| Daily rollup | every day 01:30 | `python -m openrc_telemetry rollup --day yesterday` |
| Retry incomplete rollup | Hourly at :30 from 02:30 through 22:30 UTC | `python -m openrc_telemetry rollup --day yesterday --if-missing` |
| Weekly report | Monday after 23:00 UTC (Sunday + 47 h, when no day of the week can change) | `python -m openrc_telemetry report --week 2026-W47 --release v0.2.7` |
| Weekly insights | same time | `python -m openrc_telemetry insights --week 2026-W47 --release v0.2.7` |

### Weekly insights (TELEM-16/17)

Each daily `rollup` also stores ID-free cells in `daily_cells` (aggregates database, [dated purge](#storage-and-retention)) without suppression:

| Group | Tables (dimensions) | Values |
| --- | --- | --- |
| Flight frame cadence (complete steady windows with observed draws) | GPU family; frame-pacing limit (`vsync_or_fps_cap` when VSync or any FPS cap is on — a refresh band alone cannot identify the limit; `unlimited`; `unknown`); resolution class; OS + graphics driver; vehicle | windows, observed time, frames, 8-bucket interval histogram, excluded gaps |
| Menu and workshop cadence | screen (`home`, `workshop`, `other`) | same |
| Vehicle usage | vehicle, vehicle + physics evaluator | activity summaries, active and simulated time, takeoffs/landings/crashes for supported fixed-wing summaries. Schema v1 contributes an unknown evaluator |
| Software errors | error category | occurrences |
| Hardware and settings mix | OS + architecture, CPU family + threads, RAM, GPU family, renderer + driver, resolution class, frame-pacing limit, graphics settings, input | sessions |
| Hardware at start (schema 4) | One table per field of `session_started.hardware` | First received start by sequence per temporary token, release and UTC receipt day |
| Graphics workload (schema 4) | One table per field of `context.workload` | Sessions in each category, including changes within one session |
| Automatic graphics (schema 4) | GPU generation and frame pacing, GPU model and frame pacing | Flight cadence for the 1080p window class under automatic selection |

Each private cell counts distinct temporary tokens. Within a release, it accepts at most 120 qualifying windows or activity summaries per token and UTC receipt day. A token can appear on more than one receipt day. `python -m openrc_telemetry insights --week 2026-W48 --release v0.3.0 [--floor 20] [--format json]` pools the rolled-up days and applies the floor per cell (default 20, minimum 10, labelled "private floor" below 20). Categories can share sessions. Within one release, hardware at start and audience categories are exclusive within each table, so their combined counts are exact. For other tables, version 2 tests a combined row using the largest constituent count on each day, summed across days. Markdown labels a conservative count with `≥` and JSON sets `sessions_lower_bound`. The smallest eligible row joins the combination when needed. The table is withheld when the combined row cannot clear the floor. Stored cells are validated on read and daily counts stay inside the receiver.

**Insights are operator-only and must not be published.** Tables share tokens, so nested dimensions (for example a GPU family inside a renderer/driver cell) can still be differenced. Count a token once per UTC receipt day and cell. Rotation, relaunch and re-enabling can add contributions; one active player can fill a weekly floor. The [data contract](../../docs/plans/telemetry/data-contract.md#retention-and-aggregation-lifetimes) defines admission, observation-time rotation and sealed batches that retain their original token. The separate `report` uses daily whole-table suppression and digest-bound publication. Its [release conditions](#known-limits) require audience and disclosure review. Never publish both forms for the same week and release.

### Is data arriving? (TELEM-20)

`serve` counts handled `POST /v1/batches` outcomes per UTC day under a fixed category (`accepted`, `duplicate`, `conflict`, `rejected:<validation category>` such as `rejected:unapproved_release`, `rate_limited`, `unsupported_media`, `too_large`, `bad_length`, `suspended_release`, `suspended_all`, `storage_unavailable`) and `forwarded_for_present` when the request carried `X-Forwarded-For` (its value is never read into the counters). The minute and orderly-shutdown flushes write in-memory counts to the ID-free `ingest_counts` table. Unflushed counts can be lost. The [UTC date purge](#storage-and-retention) applies.

| Command | Use |
| --- | --- |
| `python -m openrc_telemetry status` | JSON: allowed and suspended releases, proxy trust, raw batch count, oldest raw age, seconds since the last stored batch, today's and yesterday's counters, yesterday's rollup statuses. Exit 1 when a current logical raw row is at least 48 h old |
| `python -m openrc_telemetry check-release vX.Y.Z --client-schema <file-or-stdin-dash>` | Tests configured admission plus the tagged client catalogue against installed validation. `--admission-only` checks only the tag and one canonical example |

Before switching a receiver release, run `research/telemetry/check_retained_catalogues.py emit` in a checkout with full tags. Supply its output to the candidate's `check --inventory -` in the service environment. Each retained tagged schema must pass. The public read-only `GET /v1/compatibility/{tag}` exposes the installed canonical schema digest and admission. The release job compares this digest with the new client's schema and inspects the packed build resources in every ZIP.

Compare `rejected:unapproved_release` with the intended allowlist. `rate_limited` counts rate-limit responses. `forwarded_for_present` records only header presence. Verify the trusted proxy path and its handling of the final address before enabling `OPENRC_TELEMETRY_TRUST_PROXY`.

Schema 3 adds [pilot milestones](../../docs/plans/telemetry/data-contract.md#pilot-experience) and [countries and languages](../../docs/plans/telemetry/data-contract.md#countries-and-languages) under its own notice. Schema 4 adds [hardware and workload categories](../../docs/plans/telemetry.md#telem-29) under notice `2026-12-27-hw`. Update ingestion, rollup, private reporting and dashboard readers together before shipping schema 4 clients. Include the generated `openrc_telemetry/audience.py` alongside the matching schemas. Older readers cannot validate the new private cell types. Run the retained-catalogue check above and keep the public report unchanged.

The [operator dashboard](../../tools/telemetry/README.md) renders `status`, the daily counters, rollup coverage and recent weekly insights from the live receiver as one local HTML page.

Rollup works only for a closed day: from day start +25 h inclusive until +47 h exclusive. Outside that window it refuses with an explanation. A missed deadline leaves the day missing and does not extend the 48 h raw retention requirement. Each run replaces the whole day in one SQLite transaction with a completion marker, including days with no accepted batches. The dashboard snapshot distinguishes legacy rollups with all expected tables from those with missing tables. The conservative GPU and vehicle tables each suppress the whole table when any populated cell has fewer than 20 distinct tokens. Per release and UTC receipt day, a token contributes at most 120 eligible windows across all GPU cells and, separately, 120 activity summaries across all vehicle cells.

### Private weekly publication

1. Stop older receiver, rollup and publisher processes before changing the aggregate schema. Restore the aggregate store to a disposable instance and qualify the migration there first. Published, pending and uncertain legacy intents without a reviewed audience require manual reconciliation.
2. After Monday 23:00 UTC, run `report --week W --release R --freeze --format json`. Freeze serializes with active SQLite writers, seals rollup dates through Sunday and stores the seven receiver coverage states. Read the exact title, body and digest. An ordinary report or HTTP GET previews one committed view without freezing. Review partial coverage and any prior disclosures for the intended private audience.
3. Obtain the **GitHub node IDs** of the approved private repository and publisher account from the operator's trusted inventory. Set `OPENRC_TELEMETRY_BOT_AUTHOR` and ensure the configured issue label exists there. Run `publish --week W --release R --repo owner/name --repository-id REPOSITORY_NODE_ID --actor-id PUBLISHER_NODE_ID --approved-digest CONTENT_SHA256`. The offline dry run prints a target digest binding the exact content, private audience and publisher. Review and retain both digests.
4. With a token limited to the selected repository, repeat that command with `--reviewed-target TARGET_SHA256 --execute`. The publisher checks the GraphQL viewer, private visibility, repository identity and label, reconciles ordinary issues, rechecks the destination, then claims one write and creates by immutable repository ID. Permissions, incomplete discovery or an uncertain response can leave the intent pending review. Exit codes are 0 for completion, 2 for refused input, 3 for review, 4 for pending or unknown, and 5 for a refused write.
5. On restoration, stop and account for all writers. Use the same digests and pins with **`--reconcile-only`** for each possibly affected issue before enabling any creates. This persists uncertainty about unremembered attempts and performs discovery without sending a create mutation. A matching issue can be rebound. Missing, edited or conflicting evidence stays unresolved. A rollback to a snapshot that lost the ledger requires an independent inventory to enumerate the affected periods. Preserve receipts for repository renames or transfers. [Publication protocol](../../docs/plans/telemetry/publication-protocol.md)

### Country estimates

1. Install [DB-IP Country Lite](https://db-ip.com/db/download/ip-to-country-lite) ([CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)) as a local read-only file. Verify the **uncompressed** MMDB against the published checksum. Set `OPENRC_TELEMETRY_COUNTRY_DB=/etc/openrc-telemetry/country.mmdb` or the equivalent path inside the container. Keep the database outside the repository. Refresh monthly by replacing the file atomically and restarting the receiver. The private dashboard and insights report credit DB-IP. If using another supported country edition, match both credits to the chosen provider.
2. Verify the address path with an isolated fixture before enabling the lookup. Direct connections use the socket peer. Behind a proxy, restrict ingress to that trusted proxy and enable `OPENRC_TELEMETRY_TRUST_PROXY=1` only after confirming it supplies the client address as the last entry of a single `X-Forwarded-For` header. Missing, duplicate or invalid headers then yield unknown. An upstream proxy or VPN can change the apparent country.
3. Check for `country category=database_unavailable` or `country category=lookup_failed` in service logs. Either failure leaves ingestion available. The receiver makes no network request for this lookup. Only schema 3 and 4 starts with audience fields qualify. Neither client-supplied country headers nor earlier notices supply an estimate.

The [private dashboard](../../tools/telemetry/README.md) counts unresolved starts. A high share can indicate a missing database or a proxy that supplies private addresses. The country row expires with the batch under the same 48-hour ceiling. Existing records are never backfilled.

### TLS reverse proxy (Caddy example, unverified here)

```caddyfile
{
    servers { timeouts { read_body 10s read_header 5s } }
}
telemetry.example.org {
    log { output discard }
    request_body { max_size 32KB }
    @public path /v1/batches /healthz
    handle @public { reverse_proxy 127.0.0.1:8787 }
    handle { respond 404 }
}
```

Publish the container port on `127.0.0.1` only, set `OPENRC_TELEMETRY_TRUST_PROXY=1`, and disable or redact every proxy, WAF and journal log that could contain addresses or bodies. The service itself logs only fixed categories at warning level; bound the container log retention anyway. Expose `/v1/reports/weekly` only if a workflow needs it, and keep the token long, secret and rotated.

### Docker

```bash
docker build -f services/telemetry/Dockerfile -t openrc-telemetry .   # from the repository root
docker run -d --name telemetry -p 127.0.0.1:8787:8787 \
  -v telemetry-raw:/data/raw -v telemetry-aggregates:/data/aggregates \
  -e OPENRC_TELEMETRY_RELEASES=v0.2.9 -e OPENRC_TELEMETRY_TRUST_PROXY=1 openrc-telemetry
```

Back up only `telemetry-aggregates` (`sqlite3 aggregates.sqlite ".backup out.sqlite"`). Qualify summary lifetimes in backups and restores and preserve the publication ledger for reconciliation. Exclude `telemetry-raw` from every backup, snapshot and replica. Losing a tmpfs raw volume loses accepted bodies and unexpired dedup keys. A retry can be admitted again, and a later rollup can see a partial or empty receipt day. Record the coverage gap.

## Known limits

- One process and one SQLite connection per database; scale-out needs another store.
- Rate limiting is in memory per process.
- The operator supplies the digest. The CLI does not authenticate that review or check repository visibility. Verify the actual audience before execution. Reconciliation ignores issues of the same title from other authors.
- Among the shipped report formats, only the conservative `report` is eligible for a separately reviewed public release under the [disclosure protocol](../../docs/plans/telemetry/publication-protocol.md#identity-and-review-receipt).
- The stock-vehicle table extends the reference GPU reducer. Include that additional dimension in the disclosure review. It is suppressed whenever any vehicle (including `custom`/`unknown`) has 1–19 session tokens, so at pilot volume it will usually be suppressed.
- A conservative report can include `ready` rows from a day with interrupted ingress. Review its separate daily ingress coverage and suspension/refusal counters before approval.
- A rollup aborts the whole day if any stored body no longer validates (for example after a stricter schema); rerunning after a fix is idempotent.
- Vehicle rows are re-validated at publication (floor, bounds, stock id) in addition to the rollup.
