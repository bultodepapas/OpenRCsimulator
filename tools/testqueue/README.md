# Shared-host test admission

The [15 November 2026 resilience audit](../../docs/research/testqueue/2026-11-15-resilience/README.md)
records known recovery/control gaps and a [baseline recovery runbook](../../docs/research/testqueue/2026-11-15-resilience/runbook.md).
The [implementation handoff](../../docs/research/testqueue/2026-11-15-resilience/implementation.md)
records the tested repair candidate, evidence and remaining gates. The
[TQ-04 repair plan](../../docs/plans/mcp-queue-resilience.md) distinguishes partial
implementation from proposed guardian/resource work. This guide describes the
source on this branch; deployed hosts may still run the older audited version.

The [MCP DevOps master plan](../../docs/plans/mcp-devops-master.md) consolidates
the TQ-04/05/06/07 dependencies and the [29 November audit](../../docs/research/testqueue/2026-11-29-devops-audit.md).
For the graphical observer and ordinary diagnostic files, see
[MCP console and event logs](#mcp-console-and-event-logs-tq-08).

## Automatic multi-host checked tests

`testctl.py pool` coordinates independent GDScript checks across the Windows
authority and SSH agents on ANGEL, ANGELA_AIR, Linux and PRIMIS. PRIMIS is a
Linux container with an Intel iGPU and also takes
[rendered checks](#rendered-checks-on-a-gpu-host); its
[host guide](../../docs/tools/primis-testlab.md) has the details. Host configuration
on DEVIL is `C:\ProgramData\OpenRC\testpool\config.json`. SSH aliases and private
keys belong to the user's SSH configuration. Override the configuration with
`--config PATH` after `pool`, or `OPENRC_TESTPOOL_CONFIG`.

### MCP checked batches

Agents can submit independent headless checked scripts directly through the
`openrc-sim` MCP server, without opening an interactive simulator session. Reconnect
the MCP client after updating the server so it discovers `sim_test_launch`,
`sim_test_status` and `sim_test_recover`. The server uses the configured pool above.
The repository's `.mcp.json` registers it for compatible clients. On DEVIL it is
also registered in the user's Codex MCP configuration with the absolute server
path and `OPENRC_TESTPOOL_CONFIG`; `codex mcp get openrc-sim` inspects that entry.
Existing Codex sessions must reconnect to load the new tools.

For the common case, call `sim_test_run` with `jobs` and an optional `wait_s`
(default 60, maximum 300). It launches and waits for the compact result in one
call. Without `request_id` it generates a new one, so a rerun is a new attempt.
While a test is still running, repeat the call with the returned `request_id`;
waiting never cancels.

- `sim_test_status` defaults to `detail: "summary"`: one line per test with its
  outcome, host, seconds, missing markers, flagged log lines or a typed waiting
  reason (`NO_HOST_FOR_PLATFORM`, `NO_ONLINE_HOST_FOR_PLATFORM`, `HOST_BUSY`,
  `DISK`, `CIRCUIT_OPEN`, `QUARANTINED`, `TRANSFER_DEFERRED`, …). `detail: "full"`
  returns the authoritative rows.
- For a placement refusal, inspect the row's host reasons, first and last observation
  and next probe time. Identical refusals back off to 30 seconds. Snapshot duration
  appears in the summary when the supervisor measured it. An interrupted dispatch
  without its original receipt is `MISSING_RECEIPT`: keep its ID for reconciliation.
- When the Windows authority explicitly refuses a submit, the pool asks it whether
  the request was accepted and, if not, records its durable tombstone. The row
  ends `REJECTED` with cause `LOCAL_SUBMIT_REFUSED` and the authority's message; the
  tombstone proves it never ran, so the host is released at once. A transport
  failure, or a refusal after the authority accepted the ID, stays uncertain. An
  unconfirmed local receipt older than ten minutes is settled the same way when
  observed, including by any placement sweep.
- A remote host refused for `INSUFFICIENT_DISK` triggers `pool gc` on that host
  (at most every 20 minutes per host, starting no new job after two minutes;
  journal `retention/auto-gc-<host>.json`). A remote `run` answered `BUSY` (for
  example during that sweep) wrote no job, so it becomes `TRANSFER_DEFERRED` at
  stage `run` and the same ID retries on that host.
- A batch with explicit host pins can advance up to four independent host groups
  concurrently. A batch that includes unpinned work and specifies an OS for
  every job can advance independent OS groups concurrently. Overlapping jobs
  within a group use the shared placement loop. A mixed batch with unpinned
  work and an `any` constraint uses one lane. An in-flight transfer can outlast
  an observation window. Cached status still reports its elapsed placement time
  and other groups' published results while the batch retains ownership.
  In compact results,
  `stage_seconds.placement` includes preflight, archive preparation and transfer.
  The separate transfer duration measures the successful upload/cache check and
  is already included in placement. Other available durations include admission
  wait, import, check and collection.
- `sim_fleet` shows hosts (online, typed `busy_code`, disk/RAM/load, active pool
  jobs) and every Godot process on the coordinator, with unmanaged ones flagged.
  It uses a 15-second cache; `refresh: true` probes now.
- `sim_test_list` lists recent requests.
- These tools run in their own lane, so they never wait behind a simulator call.

A source edited by another agent during freezing is retried up to four times
with a fresh destination. A remote archive transfer that fails before the agent's
`run` is recorded as `TRANSFER_DEFERRED`; it holds no host and the same job
retries on the same host. All ssh/scp calls use `BatchMode`, `ConnectTimeout`
and `ServerAliveInterval`.

The detached flow below remains for long batches:

1. Choose a unique, stable `request_id` (1–80 letters, digits, `_` or `-`) and
   call `sim_test_launch` with 1–64 `jobs`. Each job accepts `script` and optional
   `platform`, `require` (literal completion markers), `timeout` (seconds; default
   90) and `host` (configured host ID). Optional `source` selects a checkout;
   otherwise the repository root is used.
2. The call returns promptly while source freezing and dispatch proceed in the
   background. Keep the candidate stable until `sim_test_status` reports
   `source_frozen: true`. Checked jobs then run from the frozen snapshot on every
   host, so a disposable worktree may be removed; presets that clone Git history
   still need it. Status reads durable state only: `supervisor_active`,
   `supervisor`, optional `result` (`INCOMPLETE`, `PASSED` or `FAILED`), snapshot,
   job outcomes and collected artifact locations. It does not launch work.
   Read its `summary` first: counts (`passed`, `failed`, `rejected`, `blocked`,
   `running`, `queued`), `attention` (each failed, rejected or blocked test with
   its report/log or error), `next_action` and, while incomplete,
   `suggested_poll_seconds`, `pending_test_seconds_serial` (serial sum of
   historical medians for queued and running tests; parallel hosts finish sooner,
   advisory, not a deadline) and `unmeasured_pending_tests`. `summary` is the
   first field so it survives client-side truncation of long replies.
   `next_action` recommends recovery only when the supervisor is not running,
   a new request ID only when no snapshot was frozen, and operator inspection
   when only blocked rows remain. An unknown request ID returns an explicit error. `jobs` remains authoritative.
3. Inspect the checked outcomes, cleanup and collected evidence. A failed test is
   not retried. If interrupted or a reply is lost, use `sim_test_recover` with the
   same ID; recovery retains the frozen snapshot, request identity and selected
   host, and never reruns a failed test. An uncertain attempt is not moved to a
   different host. Repeating `sim_test_launch` with the same ID and inputs is
   idempotent; reusing the ID with changed inputs is refused.

The supervisor observes the batch until it has a final result, retrying receipt
recovery and artifact collection without rerunning tests (TQ-05-F2.2). It stops
early with `NEEDS_OPERATOR`, a `detail` and an `action` in two cases:

- every remaining test has been `BLOCKED`/`COLLECTION_BLOCKED` without change for
  15 minutes;
- nothing has changed for six hours, for example while waiting for an offline host.

Stopping observation never cancels work, and `sim_test_recover` resumes it.
`BLOCKED` receipts are re-observed at most every five minutes.

On Windows the supervisor breaks away from the MCP client's Job Object. MCP
clients start their servers inside a kill-on-close job, so a plain child used to
die with the agent session and leave a batch claiming `RUNNING` for days.

Infrastructure failures retain their available diagnostics
and cannot qualify a passing batch.
If freezing is interrupted before a snapshot manifest exists, exact inputs were not
frozen and no tests were dispatched. Submit a new request ID for a stable source.

Protocol ping/list/validation and cached `sim_test_status` have independent intake
from the ordered simulator tool lane. Other tools, including `sim_stop`, still
execute in order. The lanes have fixed workers and bounded queues; overload is
an explicit nonacceptance error. A disconnected or saturated observer cannot
block accepted calls behind reply publication. After input EOF, accepted calls
finish, then reply delivery has a 0.5-second drain window; queued or partial replies
may be lost. Individual reply bytes are not capped. Recover durable work by its
original batch ID or session handle. Use a fresh JSON-RPC wire ID for each call;
that wire ID is separate from the stable batch `request_id` argument.

For example, pass these argument objects to the named MCP tools:

```text
sim_test_launch: {"request_id":"mathcheck20261114a","jobs":[{"script":"res://tests/test_math3d.gd","require":["0 failed"],"timeout":90}]}
sim_test_status: {"request_id":"mathcheck20261114a"}
sim_test_recover: {"request_id":"mathcheck20261114a"}
```

`platform` is `windows`, `linux`, `darwin`, a list of them (for example
`["linux", "darwin"]`), or `any` for a reviewed portable check. When a job omits
it, the MCP looks the script up in the reviewed
[routing registry](routing.json) (TQ-07-D2/D3). A listed script runs on whichever
of its operating systems has a free host first, and its reviewed markers and
timeout fill an omitted `require`/`timeout`. A script without an entry keeps the
caller's OS. An entry claims only operating systems where the pool recorded a pass;
`python tools/testqueue/routing.py --suggest` lists candidates from the pool's
receipts for review, and `--check` (also a CI fixture) validates the file. A pass
on one host does not establish coverage on the other platforms: the result names
the host and OS it ran on.
Tests with performance, interactive or composite-suite requirements retain their
existing dedicated entry points and acceptance gates. Functional checks that need
real Linux GPU rendering use the GPU lane below.

## MCP console and event logs (TQ-08)

The console reads existing pool metadata and recent MCP diagnostic events. It
does not probe hosts, submit or retry jobs, cancel sessions, reclaim storage or
change admission. The Python standard library is sufficient; there is no npm
build, hosted service or external font/CDN dependency.

### Start the console

From this checkout, on the same machine as the MCP coordinator:

```sh
python tools/testqueue/console_server.py
```

Open `http://127.0.0.1:8765/`. The default pool configuration is the same one used
by the MCP server (`OPENRC_TESTPOOL_CONFIG`, otherwise the platform default).
Choose an explicit configuration, log directory or port when needed:

```sh
python tools/testqueue/console_server.py --config /path/to/config.json --log-dir /path/to/mcp-logs --port 8765
```

On DEVIL, the usual explicit configuration is
`C:\ProgramData\OpenRC\testpool\config.json`. `--port 0` chooses an available
port and prints it. The server binds only to `127.0.0.1`; there is no external
bind option. Stop this observer with Ctrl+C. Stopping it has no effect on accepted
tests or their diagnostic writers.

The dark dashboard shows the observed message routes, recent MCP call durations,
cached fleet cards, request/job states, event filters and a JSON detail inspector.
Search a request ID to follow its recorded activity and select an event for its
details; pause freezes display
refresh, not execution. **Export JSONL** exports the bounded redacted event window
currently available through the API. The original rotated files remain on disk.
`http://127.0.0.1:8765/?demo=1` selects a clearly labelled, fixed **DEMO** dataset
for inspecting the interface without a fleet. Live mode never falls back to it.

The browser polls every three seconds. A slow read runs in one background scanner;
the server retains its last readable snapshot and labels it stale after six
seconds. Fleet freshness separately uses the timestamp of `fleet-cache.json`
(older than 30 seconds is stale). No cache means no observed fleet, not an empty
or healthy fleet. Request and job states are `CACHED_METADATA`; this observer
does not rehash artifacts or perform authority reconciliation. Missing original
receipts, incomplete/legacy collection and conflicting terminal observations
cannot qualify a pass. An ordinary `COLLECTING` row stays evidence-pending.

Read limits are deliberate: at most 100 requests, 64 rows per request and 1,000
recent events; 8 MiB for pool metadata and 2 MiB of log tails per refresh. A
truncated or malformed input produces a visible warning. The MCP duration p95
uses only retained completed handler events, mixes methods/outcomes and excludes
queue time and unfinished calls. It is a diagnostic sample, not end-to-end test
latency. Its sample/window labels and future-clock freshness handling remain
open in [TQ-08-M3](../../docs/plans/mcp-devops-master.md#tq-08-m3--qualify-the-graphical-console-as-an-operator-tool).
Host/transport arrows show recorded destinations; they are not packet capture or
proof that every hop of an action was observed.

The fixed HTTP routes serve only the bundled interface, `/api/snapshot` and
`/api/events.jsonl`. Requests with foreign Host/Origin or cross-site fetch metadata
are refused; mutation methods are rejected. Receipt reads reject symlinks and
nonregular files. This is a local diagnostic observer, not a network management
service or an authenticated multi-user dashboard. Host/Origin checks do not
authenticate another local process or user; a client without Origin can connect.
Use it only within a trusted local account/process boundary. A future-dated fleet
cache is currently clamped to age zero, so the displayed freshness alone must not
be used to infer available execution capacity.

### Persistent files and configuration

An instrumented MCP server and coordinator write diagnostics by default. Reconnect
an idle MCP client to load updated server code; already-running processes retain
the version they started with. Deployment/restarts of authority workers remain
subject to the existing ownership and host rollout procedure.

| Setting | Behavior |
| --- | --- |
| `OPENRC_MCP_LOG_DIR` | Common output directory for instrumented processes; set the same environment for the console, or pass its `--log-dir`. |
| Default directory | `logs/mcp` beside the pool configuration file. With the platform default, `C:\ProgramData\OpenRC\testpool\logs\mcp` on Windows or `/var/tmp/OpenRC/testpool/logs/mcp` elsewhere. |
| `OPENRC_MCP_LOGGING=0` | Disables new diagnostic events without changing MCP or queue execution. `false` and `off` also disable them. Existing files remain readable. |
| File format | UTF-8 JSON Lines, `schema_version: 1`, one event per line; usable with an ordinary editor or JSONL tools. |
| Rotation | Shared `mcp-events.jsonl` plus `.1`, `.2`, `.3`, each capped at approximately 4 MiB, about 16 MiB total per directory across process restarts. |

Set logging environment variables in the process that launches the MCP server.
Changing only the console's `--log-dir` does not redirect writers. Each process
has one daemon writer and a queue of 512 events; a short cross-process append and
rotation lock is acquired only by that daemon. New files request mode `0600` and
new directories `0700` on POSIX; Windows protection follows the directory's ACLs.
Keep the directory on local storage with the same access scope as coordinator
metadata. Retention of diagnostic files is separate from required failure evidence.
The byte cap promises no minimum number of minutes or days of history, and the
console reads a smaller tail than the complete spool. A long call can outlive its
retained start event.

### What the initial instrumentation records

| Boundary | Events and meaning |
| --- | --- |
| MCP tools | `mcp.call.started` and `mcp.call.finished`, tool name, correlation ID, queue wait and elapsed duration, safe argument summary, `RETURNED` or typed error. A returned tool call is not a passing test. |
| MCP protocol | Rejected intake, protocol replies and disconnected output. An undelivered reply does not prove an action failed or never ran. |
| Interactive bridge | `bridge.send`, `bridge.reply`, `bridge.error`, owned-session target and local TCP/queue-RPC transport. Arbitrary custom command names and raw UI arguments are omitted. |
| Pool transport | `pool.rpc.send`, `pool.rpc.reply`, `pool.rpc.error`, configured host/SSH destination, action, latency and a shared span ID. A transport error remains `UNCONFIRMED`; a typed authority refusal remains `REFUSED`. |
| Request lifecycle | `pool.request.accepted`, `pool.supervisor.state`, `pool.placement.observed` and changed `pool.job.transition` records after the corresponding authority data is written or observed. |

Events include a random process-instance/sequence identity, UTC timestamp and
monotonic timestamp. Request/job IDs are included when bound; string JSON-RPC IDs
are hashed, and arbitrary raw arguments, session capabilities and response bodies
are excluded. Common credential-shaped fields and values are redacted before
writing and again before export. Operational host IDs and SSH targets remain
visible to answer where the MCP sends work. Independent probes may have no parent
MCP call; clocks and neighboring lines do not establish a causal link.
The custom 32-hex `span_id` is not a W3C/OTel span ID. MCP invocation starts are
recorded after queue admission, and handler completion is recorded before reply
publication; those records do not prove client delivery. Redaction is pattern
based: operational paths/targets and unrecognized sensitive strings may remain.

These are **best-effort diagnostics**, separate from durable receipts. Producers
never wait for log-file I/O. Saturation drops events; write errors produce a
rate-limited stderr warning, never text on MCP stdout. The next successful write
emits `observability.loss` with cumulative loss counts. A partial last line is
separated before the next record so later JSONL remains readable. Shutdown waits
up to 0.5 seconds for queued records. Abrupt process termination can lose a queued
tail without a later loss marker; a completely unavailable disk cannot retain its
own warning. Files are closed after append but not fsynced, and a successful flush
does not certify survival of power loss. Do not use them to release claims or
replace checked evidence.
Completeness is unknown when no independent proof exists. Loss counters are
currently process-wide even when that writer uses several log directories;
a marker must not be read as a precise loss count for its directory. File
readability does not establish that a writer is alive. Producers still perform
redaction, hashing and serialization synchronously; their foreground cost remains
to be measured under [R1–R3](../../docs/plans/mcp-devops-master.md#research-experiments-and-stop-conditions).

Coverage starts when updated processes run. It does not backfill earlier calls,
instrument every remote-agent internal step or replace `engine.log`, session
`log.jsonl`, supervisor/watchdog records and verified collected artifacts. For a
missing or uncertain result, retain the original request/session identity and use
the existing status/recovery contract; the console intentionally supplies no
execution controls.

### Fixture verification

Run from the repository root without a simulator or real fleet:

```sh
python -m unittest discover -s tools/testqueue -p 'test_observability.py'
python -m unittest discover -s tools/testqueue -p 'test_console_server.py'
python -m unittest discover -s tools/debug -p 'test_mcp_observability.py'
node --check tools/testqueue/console/app.js
```

The tests include concurrent process rotation, stalled/full/unwritable log paths,
partial records, bounded redaction, missing and contradictory evidence, stale
snapshot fallback, HTTP isolation and a real stdio MCP subprocess. They do not
qualify a deployed fleet or replace a browser check of the graphical layout.

## Watchdog

`tools/testqueue/watchdog.py` runs from the `\OpenRC\TestWatchdog` logon
scheduled task on DEVIL, windowless through `pythonw`, with `--loop --interval 60
--serve-engine <pinned console engine>`. Each pass:

- resumes, through the idempotent `recover`, every MCP request with a frozen
  manifest, no final result, no live supervisor and a change within 6 hours;
- skips `ERROR`. For `NEEDS_OPERATOR` it can resume a recent frozen batch when
  a row recorded a proved placement refusal and a fresh probe now satisfies
  that row's original constraints. Older records without that proof and
  ambiguous submissions require operator reconciliation. Recovery uses the
  existing IDs and stops after six automatic resumes per request in a day;
- reports older requests as stale and never resumes them: their queued tests
  would run old source;
- starts `testctl serve` after a failed probe if the authority's worker lock is
  available. A held or inaccessible lock is recorded in the watchdog report
  along with the probe error. The machine-wide singleton still guards startup;
- observes, read-only, submitted receipts that no batch has observed for an hour
  (TQ-07-R1.7), on the local authority and on remote hosts the heartbeat holds
  `ONLINE`. A finished job then stops pinning its snapshot; an inconclusive
  answer leaves the receipt untouched, so it never starts reserving its host;
- runs the keeper heartbeat (TQ-07-B3), described below;
- runs coordinator retention (TQ-07-G4) every hour, or every 15 minutes while
  the pool volume or a bulk volume (TQ-07-D4) has less than 25 GB free, with the
  same checks as `retention.py --execute` but a **2 h** age floor (TQ-07-R1.4:
  on 28 November the queue wrote 87 GB in a day, all younger than the old 24 h
  floor) and requests idle for 72 h. An attempt's copy is aged from when the
  attempt finished. A pass with nothing to remove writes no journal; the last
  run is in `watchdog.json` under `retention`.

The last pass is in `<pool root>/watchdog.json`. A running watchdog keeps the
code it started with, so restart the task after updating it:

```powershell
python tools/testqueue/watchdog.py --dry-run
Stop-ScheduledTask -TaskPath \OpenRC\ -TaskName TestWatchdog; Start-ScheduledTask -TaskPath \OpenRC\ -TaskName TestWatchdog
Unregister-ScheduledTask -TaskPath \OpenRC\ -TaskName TestWatchdog   # remove
```

#### Host reachability (TQ-07-B3)

Each remote host has a reachability state in `<pool root>/fleet-health.json`:

- One failed probe makes a host `SUSPECT`; a second in a row, at least 5 s after
  the first, makes it `OFFLINE`. Several placements that see one blip in the same
  moment count once. One good probe makes it `ONLINE` again.
- An `OFFLINE` host is checked again after 15 s, 30 s, then every 60 s, so a
  returning host rejoins within a minute.
- The heartbeat probes every remote host that is not waiting for its next check.
  A host that fails right after being online is probed once more 5 s later, so
  an unplugged host is `OFFLINE` within one pass.
- Between checks, placement and `sim_fleet` answer for an `OFFLINE` host from
  that state ("offline since 14:02:11, next check in 40 s: …") instead of
  waiting on its SSH connect timeout. A probe of one named host,
  `testctl pool hosts` and `sim_fleet` with `refresh` are always live.
  Without a heartbeat for 2 minutes after a check fell due, placement makes the
  check itself. A next check further away than 60 s (a clock stepped back) counts
  as due.
- The heartbeat runs last in each watchdog pass, after receipt settlement and
  boot recovery.
- Changes between `ONLINE` and `OFFLINE` are appended to
  `<pool root>/fleet-events.jsonl`. A host flapping between one good and one
  failed probe stays `ONLINE` and logs nothing.

### Rendered checks on a GPU host

To render a check on a real GPU instead of headless, add `rendering_driver`
(`vulkan` or `opengl3`) to a job in `sim_test_run`, `sim_test_launch` or a batch
manifest. The job is otherwise unchanged:

```text
sim_test_run: {"jobs":[{"script":"res://tests/test_x.gd","platform":"linux","rendering_driver":"vulkan","require":["0 failed"]}]}
```

- **Placement.** The job is `workload: graphics` and goes only to a remote host
  that advertises the `graphics` capability. A remote agent advertises it only
  while its `<root>/graphics.json` is valid, the declared render node is
  readable and writable, and `weston` is installed. The Windows authority never
  takes graphics work.
- **Import.** The import stage stays headless.
- **Check.** The agent starts a private
  `weston --backend=headless --renderer=gl` at 1920×1080 in the stage's owned
  process group. It then runs
  `godot --path … --audio-driver Dummy --display-driver wayland --rendering-driver
  <driver> --resolution 1920x1080 --script …` without `DISPLAY`. The compositor is
  stopped before the stage ends, so the existing teardown proof covers it.
  `remote_agent.checked_command` defines the argv, and collection verifies the
  same list.
- **GPU verdict.** The check passes only if the engine's `… Using Device …` line
  contains the declared adapter. A software renderer (`llvmpipe`, `lavapipe`,
  `softpipe`), another adapter, a missing line or a compositor that never starts
  makes the job `INFRA_FAILED`. The status records the verdict as `gpu`, with
  evidence in `check-gpu.json` and `check-compositor.log`.
- **Identity.** `rendering_driver` is part of the receipt inputs only when set,
  so headless receipts keep their identity.
- **Scope.** These are functional checks. They are not performance or display
  qualification, which keeps its native workflows.

Hosts with a GPU lane: `primis` (Intel UHD 630, Mesa ANV/iris); see its
[host guide](../../docs/tools/primis-testlab.md).

### CLI checked batches

```powershell
python tools/testqueue/testctl.py pool hosts
python tools/testqueue/testctl.py pool run --script res://tests/test_math3d.gd --script res://tests/test_camera_math.gd --require "0 failed"
```

`run` freezes the candidate once and distributes its independent scripts. It
prints a durable batch manifest/state pair before dispatch. Each job has its
own project, imports, profile, deadline and results. Explicit pool jobs default
to `--platform any`, declaring that their checks may run on any configured OS.
Use `--platform windows`, `linux` or `darwin` when the required coverage is OS
specific. Different platforms in one batch use a JSON manifest with a `snapshot`
path and `jobs` array, each containing `script`, `platform`, `timeout`, `require`
and optional `host`. A pool snapshot is created with `pool snapshot --source PATH`.

Batches submit the longest expected test first (fleet-best historical median, or
the timeout when unmeasured; ties keep manifest order), so short tests fill the
tail. When one submission answers `WAITING` for its platform/host constraint,
rows with the same or a narrower constraint wait for the next pass instead of
repeating a probe of every host; a refusal caused only by that script's history
does not hold back other scripts. Ordering never changes eligibility or identity.

```powershell
python tools/testqueue/pool_batch.py --config C:/ProgramData/OpenRC/testpool/config.json --manifest batch.json --state batch-state.json --timeout 3600
python tools/testqueue/testctl.py pool status JOB_ID
python tools/testqueue/testctl.py pool collect JOB_ID
python tools/testqueue/testctl.py pool recover JOB_ID
```

Reusing the batch command resumes its saved IDs. Finished attempts must have
complete checked evidence, confirmed cleanup and locally verified artifacts
before the batch passes. Failed tests remain failed. SSH ambiguity retains the
selected host and request identity. `recover` retries that identical submission
on the same host only after querying the original authority and only when the
saved destination permits replay. A receipt also missing its dispatch metadata
stays `UNKNOWN/UNCONFIRMED`.

#### Destination binding and settlement (TQ-07-A1/A2)

Each new receipt binds its own **destination**: the host ID, whether it is the
local authority, and for a remote host its root, SSH alias and the store identity
the agent reported (a digest of the OS machine ID plus a random `store_id` kept in
`<root>/store-id.json`). Editing `config.json` no longer strands work in flight:
adding a host or changing another host's settings leaves every receipt observable,
recoverable and collectable. A running supervisor follows the edit. Only a change
to the receipt's own destination refuses it, naming the field (`root`, `ssh`,
`local`); the SSH alias may change only when the bound store identity is proved
again before a replay. A refused destination leaves the receipt untouched, so it
cannot start reserving its host. The pool keeps every configuration it loads under
`<pool root>/config-history/<sha256>.json`; an older receipt that bound a whole-file
digest is resolved from there or from a backup beside the file (`config.json*`).
Without either it may be observed but never replayed or settled automatically.

Receipts that reserve a host are settled only with proof:

- `PREPARING`: dispatch happens only after `SUBMISSION_UNCONFIRMED` is durable,
  and a coordinator that binds a destination holds the job lock until then. Under
  that lock the receipt becomes `TRANSFER_DEFERRED` (`COORDINATOR_INTERRUPTED`)
  and the same ID retries on the same host. Older receipts wait one hour first,
  because the first coordinator released the lock before dispatch.
- A remote `SUBMISSION_UNCONFIRMED` receipt that was never acknowledged, is older
  than ten minutes and binds a store identity: on `NOT_FOUND` the pool asks the
  agent to `fence` the request. The agent writes a durable tombstone and then
  checks for the job directory, while `run` creates the directory and then checks
  for the tombstone, so a request is either fenced and never launched or launched
  and reported. Only a `FENCED` reply naming the request and the bound store
  settles the receipt (`CANCELED_BEFORE_DISPATCH`, `REMOTE_FENCED`). A transport
  error, a `KNOWN` reply, another store or an agent without `fence` settles
  nothing. `pool reconcile` uses the same proof without `--operator-confirm`; an
  operator release still leaves a tombstone where the agent supports it.
- An **accepted** remote job whose agent answers `NOT_FOUND` (its record is
  gone) settles without an operator only when its host has rebooted since
  (TQ-07-R1.6): the probe names the bound machine; its boot token differs from
  the one recorded at acceptance; its uptime is shorter, by 10 minutes, than the
  time since submission on the coordinator's clock; on the host's own clock its
  boot came 10 minutes after `accepted_at`; and the agent fences the ID. The
  receipt becomes `REBOOT_RECONCILED` (`INFRA_FAILED`,
  `HOST_REBOOTED_FORGOTTEN`, evidence incomplete) and its batch row ends
  `REJECTED` without a collection. Without every proof it stays an operator
  release. Receipt `41c57b93…` held `angel` this way for 302 h.
- The watchdog sweeps overdue reserving receipts every pass (45 s budget), so a
  receipt with no live batch still reaches these proofs; hosts whose observation
  is slow are skipped for that pass.

A job directory left without its journal by a launch that died is cleared under
the host lock by the next `run` or `fence` of that ID (TQ-07-A9a).

#### A remote supervisor that dies (TQ-07-A9b–f)

- **Launch order.** Each stage writes `RUNNING` with
  `launch_order: identity-before-release`, creates its gated process, makes the
  process identity durable (bounded retries; on failure the gate is torn down
  unreleased and nothing runs), and only then releases the gate. The gate runs
  nothing until it reads that byte. With the host lock free (no live supervisor),
  `status` settles a `RUNNING` record of this order without an identity as
  `FINISHED`/`INFRA_FAILED`/cleanup `CONFIRMED`, `reason_code: SUPERVISOR_LOST`
  and `nonlaunch_stage`. `launch: NOT_CREATED` is set only when no earlier stage
  ran; an earlier `reason_code` is kept as `previous_reason_code`.
- **Never started.** A `STARTING` record older than 30 s whose recorded
  `supervisor_pid` is gone, and whose process group has no member left (an
  import-cache copy can outlive it), is settled the same way. `supervise`
  re-checks `STARTING` under the host lock, so a late supervisor runs nothing. A
  record without `supervisor_pid` (older agents) still becomes `UNKNOWN`.
- **Slow observation.** A process listing that times out is retried with backoff;
  it no longer tears down healthy work. The deadline still applies.
- **Waiting for the lock.** A supervisor waits up to 600 s for the host lock
  instead of 30 s.
- **Full disk.** A 1 MiB reserve under `<root>/reserves/<id>` is released just
  before the terminal journal. `gc-incoming` removes reserves left by a lost
  supervisor.
- **Reboot.** Agent action `recover-boot` settles every `UNKNOWN` job whose
  recorded boot ended and whose process group is gone (`reason_code:
  HOST_REBOOTED`). Both are needed because macOS derives its boot identity from
  `kern.boottime`. The watchdog calls it every 10 minutes for quarantined hosts
  that advertise the feature.

Deploy `remote_agent.py` **and** `processes.py` together: the launch order needs
`OwnedProcess.start(release=False)`.

#### Host description and agent deployment (TQ-07-B1/B4)

`probe` returns a `description`:

- **runtime:** digests of the agent's own files;
- **hardware** (cached for a day in `<root>/hardware.json`): OS and version,
  architecture, CPU, cores, memory, GPUs;
- **volatile facts:** clock, uptime, boot, power and battery, macOS thermal
  warning and console user, memory without `psutil`, free inodes;
- **caches:** incoming archives and import-cache engines;
- **slots.**

Unknown facts are `null`. The pool counts an archive the host already holds as
`cached_inputs`, so placement charges no transfer for it. The digest of each
coordinator archive is recorded beside it as `archives/<source>.tar.sha256`.
`sim_fleet` shows a compact `facts` summary and `runtime: current|behind|unknown`,
comparing the host's digest with the LF bytes this coordinator runs.

```powershell
python tools/testqueue/testctl.py pool deploy --host linux            # dry run: current or behind
python tools/testqueue/testctl.py pool deploy --host linux --execute  # install, verify, or roll back
```

`deploy` installs only bytes that Git already stores. It stages them on the host,
then swaps them under the host lock with no unfinished job, keeping
`<file>.prev-<timestamp>`. If the host does not then report the expected digest,
it restores the previous files.

**One coordinator per host (TQ-07-R1.5).** On 28 November a second coordinator,
with its own configuration and state root, drove `angela`, `linux` and `primis`;
the main pool could not see its jobs, reservations or disk use. Each pool now
has an ID in `<pool root>/coordinator.json`, and `deploy --execute` binds the
host's store to it (`<root>/coordinator.json` on the host). A bound agent takes
`run`, `fence` and `gc` only with that ID and refuses anything else with
`FOREIGN_COORDINATOR`, before the action runs. Everything else stays open:
reads (`probe`, `status`), proof-based settlement (`recover-boot`,
`reconcile`), `gc-incoming`, `store-put` and the operator's `reclaim-input`. An
unbound host, or one whose agent predates the binding, still takes work from any
coordinator. The pool sends the ID only to agents whose probe in the last minute,
or recorded under `<pool root>/host-features/`, declared the `coordinator`
feature. It treats a refused `run` as proved nondispatched (`TRANSFER_DEFERRED`,
same ID), and placement treats a host bound elsewhere as busy
(`FOREIGN_COORDINATOR`). Use the shared pool through the MCP: a private
configuration cannot run jobs on a bound host. To move a host to another
coordinator, remove its `coordinator.json` only after the old coordinator has no
open work there.

#### Send only missing files (TQ-07-E4a)

A remote host that advertises `content-store` keeps files named by their
SHA-256 under `<root>/store/`. For such a host the coordinator builds no archive.
It asks `store-have` which digests are missing, streams only those plus a
canonical file manifest to `store-put`, checks that nothing is missing any more,
and sends `run` with `source_manifest: {sha256}` instead of `archive`.

- The host publishes a stored file only when its bytes hash to its name.
- `run` refuses while any file is missing.
- The job copies its private tree from the store (never links, because Godot
  writes files) and re-verifies every file before it runs.
- A second snapshot of the same commit sends a few kilobytes instead of about
  1 GB.
- The receipt records `content_transfer` (`files_sent`, `bytes_sent`).
- Hosts without the feature keep the archive path.

Store bounds (TQ-07-G3). After every remote job, and on `gc-incoming`, the
agent prunes under the host lock:

- The store is least-recently-used above 4 GiB, down to 3 GiB. `store-have`
  and `store-put` mark every entry they find present as used.
- Kept regardless: files that an unfinished job's manifest names, and any entry
  used within the last hour. A transfer takes at most 30 minutes, so files the
  coordinator just checked survive until its `run`.
- An unfinished job whose manifest cannot be read keeps the whole store.
- An engine's import cache goes after 14 days without a seed or publication,
  except the most recently used one and those of unfinished jobs.
- Each pass is reported in `<root>/cache-bounds.json`; `sim_fleet` shows the
  size as `facts.store_gb`.
- If `run` still finds a file missing, it refuses with `STORE_MISSING` before
  writing a job. This is a proved nondispatch, in submission and in
  `recover`'s replay: the receipt becomes `TRANSFER_DEFERRED` and the next
  submit of the same ID sends the files again.

#### Batch state

Batch state is version 2. `SUBMITTING` is persisted before calling the pool;
interrupted calls and legacy version-1 `WAITING` rows are reobserved rather than
blindly resubmitted. Proved predispatch lock/I/O deferral uses `RETRY_WAIT` with
0.25-second initial backoff capped at 30 seconds. Returned invalid-input refusal
uses `REJECTED`, without asserting global nonexecution or cleanup. Old
`NOT_DISPATCHED` and associated terminal/collection results require reobservation;
their previous status/artifacts remain available and new collection uses
`recovery-1`. MCP cached status exposes `recovery_required: true` and `INCOMPLETE`
for those records. Old supervisors refuse version-2 state; do not downgrade it.
The lower-level `pool submit` returns exit 3 when no host is eligible and nothing
was submitted. `pool run` and the batch driver retain and wait for pending work.

### Verified collection and retry

`pool collect JOB_ID` publishes a new immutable generation under
`results/JOB_ID/collection-<binding-sha256>/`. The binding covers the retained
request/destination and the exact finished status observation. The returned
`report`, `log`, `pool_status` or `pool_report` paths are authoritative; callers
must not assume the old `results/JOB_ID/report.json` layout. Legacy nonexecution
recovery retains its `recovery-1` parent. Existing files are preserved.

Collection first writes an isolated pending directory. It checks the declared
sizes and hashes, the selected report's inventory digest and strict parsed JSON
value, command, required markers and settings, and the report/log membership in that same inventory. Passing
reports also require complete evidence, confirmed process cleanup and matching
log error/warning counts and required markers. A fresh manifest is published only after verification. A retry
revalidates an existing generation instead of overwriting it or reading a stale
log from an older directory. For a local authority, it can reuse verified
evidence after the original attempt directory is no longer available, provided
the authority still confirms completion. A new remote collection still requires
original-authority status; local batch revalidation is described below.

Local collection copies only `checks/`, `imports/`, `worker.log` and `verdict.json`
when declared by the worker. Private request/control files are not copied.
Remote collection copies the remote inventory through a bounded Python reader
over noninteractive SSH; it retains the configured host-key policy. The limits
are 128 MiB of declared artifacts, 4,096 files and 4 MiB per collection JSON.
Paths must be portable and must not traverse links, device aliases or conflicting
file/directory names. Cooperating processes under one private account are assumed;
these checks are not isolation from a hostile writer under the same account.

Interrupted transfers retain their pending evidence and never replace an earlier
verified generation. Three retained pending attempts block further collection in
that job/output directory. Inspect them before retrying, or explicitly select
another output root:

```powershell
python tools/testqueue/testctl.py pool collect JOB_ID --out C:/OpenRC/review-results
```

This cap is not a general disk quota or automatic garbage collector. Collection
does not delete remote originals, workspaces, snapshots, failed output or unknown
attempts. POSIX publication synchronizes files and directory entries; Windows
power-loss durability remains separately unqualified. Filesystem operations can
still block beyond a cooperative observation budget.

An incomplete import, interrupted remote runner or legacy failed attempt can
produce a `diagnostic_only: true` collection retaining its original outcome and
available evidence. It cannot satisfy a passing batch or the functional checked
runner. New results carry `collection_format: openrc-pool-collection-v1`.
Completed batch rows with older unverified collections require original-identity
observation and collection; their previous results remain in history. MCP cached
status exposes recovery required without issuing network requests. Recollection
does not submit a new execution attempt.

MCP status labels its evidence observation `CACHED_METADATA`: it reads retained
metadata without continuously hashing large artifacts. An active batch resume
revalidates a completed generation locally before accepting it again, without
contacting the authority when that evidence is intact. A missing or changed
generation blocks collection; it cannot keep passing from cached metadata alone.
Direct `pool collect` also revalidates existing generations.

### Background consoles on Windows

Queue launch gates, engine probes, snapshot/history Git commands, SSH/SCP
helpers, checked runners and debug launch/cleanup helpers request
`CREATE_NO_WINDOW` for background console processes. The launch sites retain their
existing pipes/logs, Job Object assignment and cancellation code. Preserving these
behaviors on the combined Windows revision remains a native validation gate. Native simulator GUI windows retain their normal
visibility; no global `SW_HIDE` policy is applied. The MCP batch supervisor and
the Windows remote supervisor start with `CREATE_NO_WINDOW` and a new process
group, never `DETACHED_PROCESS`: a detached process has no console to inherit,
so every helper below it that lacks the flag (Git, SSH, shells, console wrappers)
opened its own visible window. Measured on Windows 11 26100 (17 November 2026):
an unflagged `git`/`cmd` pair under a detached parent produced 4 visible console
windows, and none under the hidden-console parent.

These changes affect newly launched helpers after the compatible runtime is
installed. Updating or restarting a worker must wait for an idle/drained boundary.
Hosted Windows fixtures can verify console visibility and retained I/O for owned
fake processes; the user's interactive desktop still needs a controlled check.
Creation flags apply to the targeted launch, not every descendant a shell or
external program may create; shell-launched grandchildren need native checking.
The launcher used by an external MCP client is outside these child-process
settings and may need separate diagnosis if its own initial window remains.

Placement rejects unavailable/busy hosts, incompatible platforms, mismatched
engine hashes and insufficient storage/memory. The estimate combines observed
load, recorded per-test duration, import setup and configured transfer bandwidth.
Two consecutive source-specific infrastructure failures on one host start a
600-second cooldown from the terminal observation. After expiry, unpinned
placement reserves one trial. Explicit host pins keep their normal admission
checks. Older receipts use the recorded completion time or receipt modification
time when completion time is unavailable.

For checked jobs, a foreign Godot process that appears after preparation keeps
the original attempt waiting at the admission gate for up to its configured
timeout. The execution budget starts at launch. If the conflict persists, the
authority reports the admission stage, `EXTERNAL_SIMULATOR` and its nonlaunch
evidence. An interrupted launch still requires ownership reconciliation.

`history.json` keeps the newest nine successful durations per host and script,
tagged with their pool job so a retried collection adds no second sample (legacy
single numbers are read as one sample). Placement uses the median, so one cold
or loaded run does not dominate. A host that has not run a script borrows other
hosts' medians, scaled by the median speed ratio over scripts both have run
(`duration_source: peer`), and assumes at least the peers' median import setup,
instead of competing with the full timeout. Unreadable or overflowing history is
ignored rather than taking a host offline. History only ranks eligible hosts and
orders submissions; it never admits, reserves or retries. The window format is
one-way: older pool code refuses history-based placement for those scripts, so
keep `history.json` with the version that wrote it (or move it aside) on rollback.
Host probes (SSH, remote engine hashing, the local `hosts` call) run before the
pool's dispatch lock; under the lock only local receipts are re-read, and any host
that received a receipt since the probe stays reserved. `BUSY` names the
reserving receipt; an unreadable receipt is reported instead of stopping placement.
Bandwidth starts as an estimate. Repeated source archives are content-addressed,
verified and reused over SSH; each attempt still receives writable isolation.
Initial capacity is one exclusive attempt per remote host. Windows submissions
retain the existing queue's admission and ownership. Long-lived remote jobs are
detached from SSH and supervised with process-group cleanup and durable state.
Cooperative POSIX containment retains its documented limits.

For local placement, `hosts` reports free space on the worker's attempt filesystem,
not necessarily the coordinator's filesystem. An older worker without this storage
observation, or one reporting it unavailable, is ineligible for pool placement with
`DISK_UNKNOWN`. The observation runs in one shared background probe; if the volume
does not answer within 1 s, `hosts` reports it unavailable ("pending") instead of
waiting, and a stalled probe is never duplicated.
Update the worker only at an idle, drained boundary after confirming
its claims are clear; do not restart active work to refresh the observation.

When a remote host is selected, the coordinator prepares and verifies its archive
before writing a dispatch receipt. It releases the dispatch lock during preparation,
then probes and selects again before recording a destination; that selection may
change before a receipt exists. Once a destination is recorded, the existing
original-host recovery rule applies. Failed archive builds discard only the unique
unpublished temporary whose identity that invocation can verify. If its identity or
removal is unresolved, or an archive needs inspection, the batch can remain blocked;
preserve the reported path and investigate rather than sweeping temporary files.

The regular checked runner can opt into automatic placement in a shell.

```powershell
$env:OPENRC_TESTPOOL_CONFIG = 'C:/ProgramData/OpenRC/testpool/config.json'
# Declare portability only for a reviewed cross-platform check or batch.
$env:OPENRC_TESTPOOL_PLATFORM = 'any'
```

Without the platform override, the hook preserves the caller's OS. It routes
only the registered engine's headless script calls and preserves requested
output directories, required markers and diagnostic settings. Custom engines,
graphics, resource measurements, recognized timing scripts and composite
suite/CI/capture flows continue through their existing host-specific entry points.
Automatic migration of those composite/graphical workloads remains future work.
Hardware-specific benchmarks need a fixed machine and their native acceptance.

Deployment requires `remote_agent.py`, `processes.py` and `common.py` under the
configured remote `runtime/tools/testqueue/`, native Python and the verified
engine. Use one pool root per physical host for every client. The config pins
each remote engine SHA-256 and the shared exact engine version. Inputs include
the frozen source manifest; extracted files and target profile transformations
have separate receipts. Private configuration, generated snapshots, caches,
reports and runtime copies remain outside Git.

The experimental local worker owns each admitted process tree until verified teardown.
It classifies exclusive and parallel work across worktrees, isolates writable projects and
profiles, and preserves uncertain attempts as `UNKNOWN`. It does not change simulator
physics. Broader remote presets and native graphical qualification remain in the
[implementation gates](../../docs/plans/agent-test-orchestrator.md).

## Start one authority

For the configured Linux connection, use the [Linux SSH guide](../../docs/tools/linux-ssh.md).
SSH access alone does not qualify remote graphical or composite workloads.

Use Python 3.11 or newer. The worker uses the standard library; no package installation
or separate queue server is required. Run it in the intended logged-in Windows user's
session, with the exact official engine pinned by the checkout:

```powershell
python tools/testqueue/testctl.py serve --engine .tools/Godot_v4.8-beta2_win64_console.exe
```

The default authority is `C:\ProgramData\OpenRC\testqueue`, outside all checkouts.
Provision access for the intended development account. All participating clients must
use that same authority. If that volume lacks space, provision one shared
`OPENRC_TESTQUEUE_ROOT` on another local volume for the worker **and every client**.
Never place the live SQLite database on SMB, SSHFS or another network filesystem.
A machine-wide Windows mutex rejects another enrolled worker even with a different
root. Private fake-process fixtures deliberately use independent test domains.

Starting `serve` enrolls the chosen root in enforced mode. Existing `debugctl` and MCP
launch/control, GOD TEST CLI, `app/test.sh`, `app/capture.sh`, `app/run-landscape.sh`
and local CI enter the same boundary. Nested operations validate an opaque inherited
attempt capability against the live authority. An environment flag or bridge port
alone cannot authorize a launch. Unenrolled checkouts/hosted CI retain their existing
execution behavior. Once enrolled, an unavailable worker refuses managed launches.
Do not remove enrollment/lock files as a recovery shortcut.

To stop the worker normally, drain it, close owned sessions and confirm `hosts`
has no claims before stopping the foreground process. Interrupting a busy worker
retains unresolved claims for reconciliation.

This is cooperation among trusted development tools under one OS account. It does
not prevent a person from invoking the engine outside those tools, or protect secrets
from another process under the same account. External Godot occupancy blocks admission
and is never killed or adopted. Rendered work requires an active, unlocked user desktop;
losing that desktop fails the attempt and initiates owned cleanup.

## Jobs and session ownership

```powershell
python tools/testqueue/testctl.py hosts --json
python tools/testqueue/testctl.py list --json
python tools/debug/debugctl.py launch --mute
# Copy the returned handle into the caller's environment for subsequent commands.
$env:OPENRC_TESTQUEUE_HANDLE = '<job>:<opaque secret>'
python tools/debug/debugctl.py look
python tools/debug/debugctl.py stop
```

CLI `launch` waits up to ten minutes for readiness. If still queued, it returns a
successful accepted result with `ready: false`, the job and handle; the request remains
queued. Ownership is retained before waiting. Use `status` and `wait` to follow it, or
`cancel` with its owning handle. Managed MCP `sim_launch` returns after acceptance;
use `sim_session_status` until `ready: true`, or `sim_stop` to cancel queued/running work.
An MCP server retains the handle from its own launch. A fresh
MCP client does not silently acquire the last session. Session controls, including
read operations and stop, require that handle. The service brokers the bridge token.

For a focused script, first create a frozen snapshot in a **new** output directory
whose parent exists, then submit the declared preset:

```powershell
python tools/testqueue/testctl.py snapshot --out D:/OpenRC-queue-inputs/check-001 --imports
python tools/testqueue/testctl.py submit --preset checked --owner physics-agent --snapshot D:/OpenRC-queue-inputs/check-001 --options '{"script":"res://tests/test_simulation.gd","require":["0 failed"],"timeout":90}'
python tools/testqueue/testctl.py status <job> --json
python tools/testqueue/testctl.py wait <job> --timeout 600
python tools/testqueue/testctl.py result <job> --json
python tools/testqueue/testctl.py cancel '<job>:<opaque secret>'
```

The `checked` preset accepts test/tool scripts within the submitted application and
literal requested completion markers. Ordinary focused `run_checked.py` commands
using the registered editor, `--path app` and a test/tool script enter this preset
automatically and preserve checked verdicts. Unsupported engine options or resource/
performance capture require a separately qualified inherited runner. Review a
script's real completion text before selecting its markers. Options are JSON, never
an arbitrary shell command. `suite`, `capture` and `ci` require full repository scope;
their existing admitted entry points capture that scope automatically. `godtest`
rejects mutable external manifests and output/snapshot overrides. `landscape` rejects
external project/script selection. Presets may fail on unsupported dependencies;
their existence does not advertise native platform qualification.

Submission writes a private receipt **before** the RPC. After a lost response,
`testctl resubmit <receipt.json>` repeats the same request, secret and snapshot.
Reusing an ID with different inputs or credentials is refused, and the original
receipt survives. Status/result never return owner or inherited secrets.
`testctl recover <receipt.json>` retrieves an existing handle without verifying
the snapshot or creating a job. `testctl cancel-submission <receipt.json>` cancels
that request even if the first submit is still in flight. Resubmit tries recovery
first, so an already accepted job remains recoverable after its inputs disappear.

MCP retains an unresolved submission receipt before sending it. If the reply is
lost, retrying the same `sim_launch` reuses that request; different launch inputs
are refused until it is resolved or stopped. `sim_session_status` recovers an existing
handle without rehashing inputs or creating a session. `sim_stop` records durable
cancellation by request ID even before acceptance, so a delayed submit cannot start
after stop. An unconfirmed status remains explicit when the authority has no job yet.
Preserve the printed receipt if the client exits; another client can recover it with
`testctl resubmit` and use the returned owning handle. The authority upgrades schema
1 to 2 in place, preserving jobs/claims; older workers refuse schema 2. Drain before
upgrading and preserve the existing authority root and database.

`wait` returns immediately for `UNKNOWN` so callers can see the required reconciliation.
Timing out or a client disconnecting does not cancel a job. Finite execution
has a monotonic deadline. Interactive sessions default to a thirty-minute maximum;
all jobs are bounded to six hours. Queued requests have no automatic expiry.

## Parallel and exclusive admission

Every submission and status includes `scheduling`: policy version, selected mode,
workload, reason and resource claims. Callers submit typed preset options, never their
own resource amounts. Classification is deterministic; it does not inspect arbitrary
GDScript and prove that it is safe to run concurrently.

| Request | Mode | Admission contract |
| --- | --- | --- |
| `godtest`, `suite`, `ci`, `capture`, `landscape` | Exclusive | Composite work can include timing or shared-desktop operations. |
| `debug-session`, `debug-smoke`, including headless sessions | Exclusive | The unrestricted bridge can start profiling or focus-sensitive work later. |
| `checked`, default `workload: auto` | Exclusive | Unknown scripts are conservative by default. |
| `checked`, `headless: true`, `workload: functional` | Parallel | A trusted developer declares a reviewed functional check with no timing or shared-device dependency. |
| Recognized benchmark/performance/profile/latency/soak/stress/memory script names, or `workload: performance` | Exclusive | Performance classification overrides a functional declaration. A filename alone is not a proof about arbitrary script semantics. |
| `aircraft-screenshot` | Parallel | Fixed studio still renderer, one catalog aircraft, 1920×1080, no flight window, debug port, arbitrary arguments or animation. |

An exclusive attempt waits for **all** managed claims to drain and blocks all other
dispatch through preparation, execution, teardown and evidence collection. Any
`UNKNOWN` attempt quarantines new execution across the host, including records made
by an earlier queue version without an exclusive marker. An eligible exclusive waiter
blocks younger work from continually refilling slots. Requests that cannot run because
the desktop is locked or reserved do not prevent eligible functional headless work.
Human reservations also block headless exclusive performance work.

Headless slots and studio-capture slots both default to one. To allow two independent
studio renders after checking native GPU/RAM/disk headroom:

```powershell
python tools/testqueue/testctl.py serve --engine .tools/Godot_v4.8-beta2_win64_console.exe --headless-slots 2 --capture-slots 2
```

Explicit slot flags are remembered in `<authority root>/capacity.json`. A later
`serve` without flags, such as the watchdog's restart, reuses them instead of
falling back to one slot (TQ-07-A6). Pass the flag again to change a count.

Create a fresh frozen snapshot as above, then submit a studio capture:

```powershell
python tools/testqueue/testctl.py submit --preset aircraft-screenshot --owner aircraft-agent --snapshot D:/OpenRC-queue-inputs/check-001 --options '{"aircraft":"jensen-das-ugly-stik-60","timeout":300}'
```

The worker verifies the studio script and Python launch dependencies against its
startup identity, including added package initializers/shadow modules. It rechecks
the materialized copy before execution, so a queued job cannot silently use an older
adapter after an authority upgrade. All clients must use matching reviewed tooling.
The aircraft/project inputs remain the candidate being tested; this is a trusted
development workflow, not a sandbox for untrusted code. The still and its manifest
must agree on aircraft, source identity, checksum and actual 1920×1080 PNG data.
An exit-zero runner or completion marker alone cannot pass. Studio screenshots
establish model presentation only, not flight behavior or frame-rate performance.

For a reviewed functional script, add `"workload":"functional"` to the `checked`
options. Resource sampling through `run_checked(..., resources=True)` also validates
an actual exclusive inherited grant. Unknown wrappers or tests with timing assertions
must remain exclusive. Do not label a benchmark functional to increase throughput.

The exclusivity guarantee covers admitted attempt execution. Client-side snapshot
creation and submission-time snapshot verification still happen outside resource
claims; direct/unwrapped research launchers and unrelated host applications can also
compete. Prepare snapshots before a timing campaign and keep that host otherwise
quiet. Per-copy disk checks are not atomic reservations across concurrent copies.
Increasing slot counts is an opt-in capacity setting, not hardware qualification.

The named research launchers `session_baseline.py` and `run_visibility_capture.py`
now refuse standalone execution on enrolled hosts. They require both an exclusive
inherited grant and their actual headless/rendered scope, including engine identity
probes. They have no standalone queue adapter. Other unwrapped research tools remain
outside this boundary. GOD TEST `resume` also reports its unsupported standalone
state before reading retained suites or launching retries on an enrolled host.

## Recovery and evidence

Resource allocation and dispatch intent are transactional. The database is opened
only by the authority, using schema-version checks, WAL and full synchronization.
The worker holds a singleton guard; a restart converts unresolved dispatch/running/
cleanup records to `UNKNOWN` and retains their claims. Cancellation is durable before
a delayed start can proceed. Execution is not automatically retried and claims
do not expire. Typed predispatch pool deferrals and pending journal writes can
retry without creating another execution attempt.

Proved failures before process creation finalize as infrastructure failures with
confirmed nonlaunch. An allocated execution thread must receive a one-way grant
after thread startup succeeds; a denied grant cannot launch, even if the thread
was created before startup raised. Ambiguous start or cleanup failure retains
quarantine. If the quarantine write fails, an in-memory fence blocks allocation
and preallocated launches until the same journal transition becomes durable.

After an owned process is created, storage is observation, not ownership. The
admitted hard deadline is armed from a monotonic clock at the creation boundary
and enforced by a separate per-attempt watchdog that touches only the session
bridge and the process lock, so it fires even while the monitor thread hangs
inside a storage call. Process handles, cancellation enforcement and teardown use
that process lock, never the storage/admission lock; the monitor waits at most
0.05 s per pass for the storage lock, and occupancy probes never wait out another
attempt's teardown (busy ownership is unknown occupancy). A failed or blocked `RUNNING`/`CLEANING`/`FINISHED` journal keeps
the attempt's newest transition pending. Its monitor retries it each second, and
the scheduler retries it before any new allocation. The process keeps running,
its outcome is never rewritten as an infrastructure failure, and its claims stay
held until teardown is proved **and** the terminal record is durable. An
unobservable cancel flag delays cancellation; it is never a cancellation or a
reason to stop healthy work. A new attempt does not cross its launch gate while
another attempt's teardown is still unresolved. The store refuses any transition
on an attempt whose `FINISHED` record is already durable. A worker restart still
converts undurable attempts to `UNKNOWN`.

`hosts` includes scheduler thread/liveness, last successful scan/dispatch, age,
error and recovery state, `pending_quarantines`, `pending_journals` and
`journal_errors`. Any pending journal reports `DEGRADED`. The same scheduler
recovers with capped backoff after dispatch/diagnostic faults. Unavailable claim
inventory is `null`, not an empty list. If the worker lock stays busy for 1 s
(stalled storage or scheduler), `hosts` answers `DEGRADED` with `claims: null`
instead of waiting. Scheduler health is not proof that capacity is free: inspect
claims, reservations and attempt states too. A stalled capacity volume is also
bounded (1 s) and reported as unknown storage. Other operations wait at most
25 s for the worker lock and then answer `WORKER_BUSY`; clients treat that like
a socket-step timeout (nothing changed, observe again) instead of a refusal.

The remote supervisor follows the same rule: a failed post-start `state.json`
write is retried while the owned child keeps running, a stage result that cannot
be read after proved teardown is `result_unreadable` (not cleanup uncertainty),
and the terminal record gets six ordered attempts before the host lock is
released. If they all fail, the stale `RUNNING` record is later observed as
`UNKNOWN` and quarantines the host. A filesystem call that hangs rather than
fails still blocks that single supervisor thread.

`wait` shares a monotonic socket deadline across connection, send and every read.
A prior nonterminal observation returned on timeout carries
`wait_observation: {state: STALE, reason: DEADLINE_EXPIRED|RPC_STEP_TIMEOUT}`.
With no observation it raises an explicit observation timeout identifying the
job. Zero wait issues no status RPC. Managed MCP launch retains the accepted
handle and returns `ACCEPTED / NOT_REQUESTED`; an initial positive observation
timeout retains the same handle with `observation: TIMEOUT`. This does not cancel
the job, bound preparation/filesystem I/O, or alter its accepted execution limit.

Windows containment assigns a blocked Python launch gate to a kill-on-close Job Object
before it can execute the adapter. A Job completion port observes member processes;
retained process handles and lifetime accounting witness teardown. Root exit and
Job active-count zero alone are insufficient. Unobserved membership or failed cleanup
quarantines the attempt. Direct children and descendants that inherit the Job are
covered; external broker/service launches are outside that boundary and unsupported.

When `testctl serve` starts, before it accepts clients or schedules, it settles
the `UNKNOWN` attempts that already carry an accepted proof (TQ-07-A10): the host
rebooted since the recorded process identity, or the attempt never durably wrote
its launch fence. Every worker version writes `RUNNING` (now with
`launch: CREATION_UNCERTAIN`) in one transaction before creating a process, so
without that event nothing was created. Such attempts finish `INFRA_FAILED` with
`reason_code: WORKER_RESTART`, release their claims, and the pool treats the cause
as host-transient. The `RESTART_RECOVERY` event lists them. Every other `UNKNOWN`
stays quarantined, and `hosts` now reports `condition: QUARANTINED` with
`quarantined_attempts` instead of `READY`; the pool shows it as
`CONDITION_QUARANTINED`.

After a lost supervisor, `testctl reconcile <handle>` normally requires proof that
the same physical host rebooted since the durable prelaunch identity. On the same
Windows boot, a drained worker can also reconcile an attempt interrupted during
preparation. This requires a single durable dispatch event, the original host and
boot, and only the materialized source and manifest in the attempt directory. A
launch-fence record or any adapter setup artifacts rule out that recovery. Preserve
the journal and use an ordinary host reboot when the evidence cannot establish
recovery.

An operator who explicitly accepts the remaining cleanup uncertainty can close a
same-boot Windows orphan with `testctl abandon <handle> --reason "owner request"`.
Drain the worker first and wait for all executing attempts to finish. The command
authenticates ownership and requires the recorded gate to be absent or signaled
and its named Job Object absent. Access errors refuse release. It records the
operator's reason, preserves the original identity and audit trail, and releases
only that attempt's claims. The terminal result is `INFRA_FAILED` with
`cleanup: UNCONFIRMED` and `evidence: INCOMPLETE`. This administrative exception
requires an explicit operator decision each time. After closure, restore admission
with `testctl drain off`. Ordinary cancellation and reconciliation retain their
existing process-tree proof requirements. Abandonment is also refused while any
attempt has a pending in-memory fence/journal retry or an unresolved teardown;
let that journal recover first.

### Remote import cache

Remote jobs never receive `.godot`, so each one used to import the whole project
cold. With the current assets that took 4–9 minutes on a Mac, and on a loaded
host it exceeded the default 90-second budget (`why: import timeout`).

The import now has its own budget and the job's `timeout` bounds only the check
(TQ-07-A8): 900 s on a remote host (`IMPORT_BUDGET_SECONDS`, feature
`import-budget`) and the adapter's 600 s locally, where the worker's hard stop
allows `timeout + 660 s` for a checked attempt. An import that outlasts its budget
ends `INFRA_FAILED` with `reason_code: IMPORT_TIMEOUT`; a check that outlasts the
timeout carries `CHECK_TIMEOUT`. Older remote agents keep the shared deadline
until they are redeployed.

Each remote host also keeps `<root>/import-cache/<engine sha256>/imported/` (TQ-05-F3.4):

- **Seeding.** Before the import stage, and outside the test budget, the
  supervisor copies that directory into the job's `app/.godot/imported/`.
  It uses a copy-on-write clone on APFS (`cp -c`) or Linux (`cp --reflink=auto`)
  and otherwise a plain copy. It never hard-links, because Godot rewrites
  imported files in place.
- **Validation.** Godot still checks every asset against its recorded source
  md5 and reimports what changed. The class, UID and filesystem caches are not
  seeded; they are rebuilt from the job's own source.
- **Publication.** After the check, and only if the import was complete and
  passed, the job's `imported/` replaces the cache by rename. Leftovers from
  an interrupted publication are removed first. Jobs hold the host lock, so
  there is one writer.
- **Failure.** A seeding or publication fault never fails the job; the job
  starts cold.
- **Reporting.** `import_cache` in the job status records the seeding
  (files, bytes, seconds, source job) and the publication.

The cache is one directory per engine, about the size of one import. `pool gc`
does not touch it. Remove `<root>/import-cache` on an idle host to reclaim it.

Snapshots also freeze the coordinator's git-ignored native installs under
`app/native/`, which are built per platform. After verifying the source, a remote
host removes each `app/native/**/*.gdextension` (and its `.uid`) that declares no
library for its own OS and architecture, using Godot feature-tag matching. The
removed paths are recorded under `native_adaptation`.

This reproduces a native checkout on that host. Before this, the Windows/Linux
ground-vehicle descriptor made every Mac import log "No GDExtension library
found for macos.arm64" and fail. The app itself already selects its GDScript
reference there. Tracked descriptors outside `app/native/` are never changed.

### Storage after a remote checked job

After a remote checked job durably records `FINISHED`, `PASSED`, `COMPLETE` evidence
and process `cleanup: CONFIRMED`, the remote supervisor attempts to remove only its
redundant job-local `input.tar`. It verifies that file and the retained incoming
archive against the original digest, and pins a verified `retained-input.tar` hard
link in the job before recording unlink intent. The anchor retains the verified
archive even if the shared incoming name is later replaced. Files that fail these
checks are not removed.

`storage_cleanup` is separate from process `cleanup` and the test outcome:
`PENDING` means storage work or its journal is unresolved; `RECLAIMED` reports
`logical_bytes_removed`, not guaranteed physical space; `SKIPPED` means the cleanup
did not act; and `ABSENT_AFTER_INTENT` means the file is absent after a durable
intent but the deletion could not be witnessed, so removed bytes are unknown.
Status or a duplicate launch does not retry storage cleanup. Inspect its reason or
pending state and use the original host and identity for a single-job retry:

```sh
# On the original remote host, set these from pool status and that host's config.
printf '{"request_id":"%s","payload_sha256":"%s"}\n' "$TQ_REQUEST_ID" "$TQ_PAYLOAD_SHA256" | \
  python3 "$TQ_REMOTE_AGENT" reclaim-input --root "$TQ_REMOTE_ROOT"
```

Use the remote `request_id` and exact lowercase `payload_sha256` from that job's
status. The digest binds the original request; it is not a secret or an ownership
credential. A mismatch returns `CONFLICT`; a busy host lock returns `BUSY`. This
action does not launch tests or sweep other jobs.

Reclamation requires POSIX descriptor-relative no-follow operations and hard links;
it is unsupported on Windows. Hashing is limited to 16 GiB per file and a cooperative
30-second budget; a blocked filesystem call can exceed the deadline. A private
queue directory with cooperating processes under one account is required. The checks
confine path operations and refuse detected changes, but cannot make unlink atomic
against an arbitrary same-account writer.

Source trees, profiles, temporary directories, captures, logs, artifacts, job
records, journals, locks, shared snapshots and caches remain protected, including
failed, incomplete and `UNKNOWN` work, except for the reproducible inputs that
`pool gc` removes after verified collection (below). Full capture evidence can live
inside an attempt's source tree, so that removal keeps every file the run wrote or
changed. The queue does not yet provide shared-cache garbage collection
or atomic storage reservations; remote upload can still leave a partial file before
remote admission checks. A completed infrastructure-failure collection does not
prove that all remote diagnostics were inventoried. Preserve remote evidence until
independently verified. For a bounded read-only size inventory, use
[`storage_audit.py`](../godot/README.md#process-ram-io-and-storage-pt1h-r4);
its logical sizes and partial-scan indicators do not authorize deletion.

### Bulk storage off C: (TQ-07-D4)

The authority's database, submissions, logs and locks, and the pool's
receipts, batches and collected evidence are small and stay in their state
roots on `C:`. The reproducible bulk, gigabytes per run, can live on another
local volume:

| Bulk | Setting | Read by |
| --- | --- | --- |
| Local attempt workspaces and snapshots | `<authority root>/bulk-root.json`: `{"path": "F:/OpenRC/testqueue-bulk"}` | The authority at startup; clients, `local_gc` and retention on each use |
| Pool snapshots and archives | `"bulk_root": "F:/OpenRC/testpool-bulk"` in the pool configuration | Each pool process when it starts |

- Work created before a change stays where it was and is still found there;
  retention scans both places. A change takes effect for the authority on its
  next restart and for pool processes when they start, so restart them after
  editing either setting.
- A network share, a path inside a checkout, or a volume that is absent keeps
  bulk in the state root, so testing continues (on `C:`).
- A shell preset (`suite`, `capture`, `landscape`, `ci`) whose snapshot
  predates this change keeps its workspace in the state root: its own
  `entry.py` writes the shell completion receipt there. Newer snapshots read the
  attempt directory from `OPENRC_TESTQUEUE_ATTEMPT_DIR`, which the authority
  sets. Every other preset receives its directory as an argument, so it uses the
  bulk volume whatever its tree (TQ-07-R1.2: on 28 November an older worktree's
  checked runs and sessions put 3.2 GB per attempt on `C:`).
- An attempt's own logs and artifacts are on the bulk volume until collection
  copies them; losing that volume before collection loses that evidence.
- After a restart with the bulk volume absent, a dispatched attempt whose
  workspace was on it stays quarantined until an operator reconciles it.

### Operator storage and reconciliation tools

Measured on 17 November 2026, retention filled every queue disk. Each local
checked attempt keeps a writable copy of the frozen tree (about 3 GB), and each
remote job keeps its extracted source; local attempts held 52 GB on `C:` and
`angel` 45 GB. Remote jobs now hard-link the verified incoming archive into the
job instead of copying it (one copy less; placement counts one upload plus the
extraction). On 25 November finished failures held 24 GB of the 25 GB queue
store on `linux`, while 14 waiting rows were refused for disk. The tools below
never touch `UNKNOWN` or unconfirmed work, logs, reports or job records:

```powershell
python tools/testqueue/retention.py                    # dry run: reclaimable inputs and why the rest is held
python tools/testqueue/local_gc.py                     # dry run; --execute removes
python tools/testqueue/testctl.py pool gc --host angel  # dry run; --execute removes
python tools/testqueue/testctl.py pool reconcile JOB_ID [--operator-confirm]
python tools/testqueue/testctl.py pool remote-reconcile --host angel JOB_ID
```

- `retention.py` (TQ-05-F0.1) removes, after `--min-age-hours` (default 24):
  - the `source` copy of finished, unclaimed `checked`/`debug-session` attempts, whatever their outcome except `UNKNOWN`. Those presets keep their evidence outside `source`.
  - local and pool snapshots, and pool archives, that no unfinished job, unresolved submission, non-terminal receipt or non-final batch/MCP request names.
  - A batch or MCP request without a final result that has not changed for `--stale-request-hours` (default 72; `0` disables) no longer pins its snapshot (TQ-07-G4). The watchdog stops resuming a request after 6 h, so its undispatched rows would run days-old source. Rows it did dispatch keep their snapshot through their own non-terminal receipts. On 28 November this released 45 snapshots (30.2 GB) on `C:` that requests idle for 5–13 days had pinned.

  It prints hold reasons, so an abandoned batch that pins inputs is visible. Any unreadable pool receipt holds every pool input. `--execute` journals the plan under `<pool root>/retention/`, then recomputes references and removes only inputs that are still unreferenced. Archives are removed under the builder's lock. Records, verdicts, logs, collected results and `*.pending` files are never removed. The first run, on 20 November 2026, reclaimed 101 GB on `C:`.
- `local_gc.py` removes `<attempt>/source` only for unclaimed attempts recorded
  `FINISHED/PASSED/COMPLETE/CONFIRMED`. It reads the store read-only and never
  follows a link, junction or reparse point.
- `pool gc` first collects (or re-verifies) each finished remote job with
  `cleanup: CONFIRMED` on this coordinator, then asks the remote agent to reclaim it,
  then removes incoming archives older than an hour that no unfinished job uses
  (refused if an unfinished journal is unreadable). A `PASSED/COMPLETE` job loses its
  source and archive copies. A `TEST_FAILED`, `TIMED_OUT` or `INFRA_FAILED` job loses
  only reproducible bytes: archive copies, `source/app/.godot`, Python bytecode and
  source files whose size and SHA-256 match its own verified `source-inventory.json`.
  Every other file stays and is reported as `retained_residue`; the coordinator
  receipt records `storage_gc`. Operator-reconciled attempts and Windows remotes
  keep failures. Placement runs it automatically for a remote host refused for
  disk (see [MCP checked batches](#mcp-checked-batches)), at most once per host in
  20 minutes unless the last sweep ran out of budget with jobs left (TQ-07-G2).
- A batch does the same for each remote job as soon as it has collected and
  verified that job's evidence (TQ-07-G2): the row records `storage_reclaim`.
  A refusal, for example `BUSY` while the host runs the next job, leaves the job
  for the next sweep and changes nothing else.
- `pool reconcile` releases a coordinator receipt that never reached execution.
  Local receipts use the authority's durable submission tombstone. A remote
  authority that has no record of the request releases the host only with
  `--operator-confirm`, because a remote run has no tombstone.
- `pool remote-reconcile` closes a remote `UNKNOWN` quarantine only when the host
  lock is free and the host rebooted or no process remains in the recorded gate's
  PID/process group.

Unpinned placement also skips a host whose newest two finished attempts of the
same source ended `INFRA_FAILED` (`BUSY: CIRCUIT_OPEN …`); a different source or
a later test result closes it. A local worker that sees an unmanaged simulator
reports `occupancy.external_simulators: true`, and placement treats it as busy
instead of queueing work behind the user's session. `hosts` also reports
`queued` local jobs (they hold no claim yet), so placement spreads work to other
hosts instead of stacking it behind a busy desktop. A local attempt removes its
own writable source copy as soon as its terminal record is durable when nothing
is left to inspect in it: a passed checked attempt with complete evidence, a
canceled checked attempt, or any finished interactive session (TQ-07-R1.4).
A failed checked attempt keeps its copy for diagnosis until retention.

Snapshots bind actual dirty/untracked bytes, deletions, relevant metadata, launcher
digests, referenced aircraft authoring files, installed native inputs and optional
prepared imports. Stored input and per-attempt materialization are both verified.
Admission uses the exact verified manifest object. Batch receipt hashes and
engine-pin policy reads are bound to the same verified inputs; new pool and
interactive requests also pin expected source and manifest digests.
Writable source, `.godot`, profile, temp and output directories are independent.
History-dependent presets receive a separate local clone of Git history. Copies are
verified per file and inventories rechecked; this is **not an atomic multi-file
filesystem snapshot**. Coordinate a stable candidate with other writers. Imported
caches are frozen inputs, not proof of compatibility. Missing caches are imported
inside the owned attempt. Admission requires a 512 MiB disk reserve before source
copy and before materialization; it never deletes unrelated data to make room.

Results preserve each runner's verdict and completion evidence, checked diagnostics,
engine/version/digests, host/boot/process identity, source/adapter manifest, cleanup
status and artifact checksums. `PASSED` requires exit success, a complete runner
verdict and required artifacts. Missing evidence is `INFRA_FAILED/INCOMPLETE`, even
after an underlying exit zero. Capture receipts and GOD TEST case reports are checked
against their actual artifacts. Queue diagnostics establish no physics, GPU,
performance, radio or Mac qualification.

`reserve --owner <name>` reserves a free desktop and returns a release handle;
`release <handle>` removes that reservation. Reservations do not expire automatically.
`drain on` stops new dispatch while existing jobs finish; `drain off` resumes it.
CPU/memory units are conservative configured admission
slots, not measured hardware limits; do not increase concurrency before measuring
headroom and qualifying adapters. The scheduler is FIFO among feasible jobs with
an eligible-exclusive waiting barrier.
The local authority has no remote-host substitution, priority override or owner
transfer. The checked pool above selects a host before a new attempt is submitted.

## Verification

Set `TEMP`, `TMP` and `TMPDIR` to a local volume with at least the snapshot reserve.
On an **enrolled** workstation, also point `OPENRC_TESTQUEUE_ROOT` at a fresh empty
private directory (as the `tools/ci` fixtures do). Otherwise the debug, checked-runner
and GOD TEST fixtures inherit the host's real enrollment and fail because they
require a running worker; hosted CI runners are not enrolled and do not show this.
Fixture engines are dedicated files, never `sys.executable`: a Microsoft Store
Python alias cannot be opened for hashing.
For MCP checked-batch changes, run the focused client and coordinator fixtures:

```powershell
python -m unittest tools.testqueue.test_pool_mcp tools.debug.test_mcp_server
```

For broader changes to queue ownership or the debug bridge, select the affected
suite when its scope is justified:

```powershell
python -m unittest discover -s tools/testqueue -p 'test_*.py'
python -m unittest discover -s tools/debug -p 'test_*.py'
```

Fake runners measure actual Windows process creation/exit times for contention,
orphan children and declared headless/studio-capture overlap. Contract fixtures cover ownership, delayed
cancellation, restart quarantine, lost acknowledgements, snapshot mutation and
missing evidence. POSIX process-group fixtures establish only their weaker cooperative
boundary; the scheduler does not advertise a qualified Linux/macOS worker.

The opt-in native campaign is `python -m unittest -v tools.testqueue.test_native`.
Set `OPENRC_TESTQUEUE_NATIVE_ENGINE` to the pinned console executable and
`OPENRC_TESTQUEUE_ROOT` to a fresh local evidence directory first. It requires an
active desktop with no unmanaged Godot sessions, uses two real 1920×1080 sessions,
and retains evidence outside the checkout. It stops only its own attempts and worker.
The default suite skips this campaign.

The dedicated `Windows test queue regressions` workflow runs process, queue, MCP and
checked-runner fixtures on a hosted Windows runner when their sources change. It
does not run the graphical campaign or qualify simultaneous real studio captures.

Local evidence and outstanding platform gates live in the
[TQ plan](../../docs/plans/agent-test-orchestrator.md). Keep generated logs/images
outside Git and retain failures rather than weakening assertions.
