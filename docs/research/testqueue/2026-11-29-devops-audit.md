# MCP and test fleet DevOps audit — 29 November 2026

Baseline: `65d2c409aaffd7dc1b17aab996c6f931f43d8f89` on `main`.
Review branch: `audit/mcp-observability-master-2026-11-29`. Owner: TQ shared-host
test admission, with PT1h-R11 owning interactive MCP behavior. The
[master plan](../../plans/mcp-devops-master.md) owns the cross-track order; this
record preserves the dated findings and their evidence limits.

## Scope and method

The audit read the six active TQ/MCP plans, their operating guides, the retained
[15 November resilience evidence](2026-11-15-resilience/README.md), the later
23–25 November incident review and 28 November autopilot re-audit, and current
queue/debug source and fixtures. Source findings below refer to the pinned baseline
unless labelled **branch candidate**. The configured codebase-memory MCP was not
available for this review; repository search and source inspection were used
instead. No live fleet, Godot, native desktop, host cleanup, deployment or
performance campaign was run for this document. Historical host observations
are not today's health report.

This audit ranks concrete mismatches and missing proof. It does not claim that
every historical failure recurred on the baseline, or that a fixture passing on
one OS qualifies another. For the original F01…F14 reproductions, see the
[15 November verification](2026-11-15-resilience/verification.md); its 119
fixture cases and six reproducers describe that earlier baseline. Its
[runbook](2026-11-15-resilience/runbook.md) explicitly describes that baseline,
not the current operating procedure.

## Retained safeguards and capabilities

- Local admission uses durable identities, serialized claims and ownership.
  [Queue rules](../../plans/mcp-queue-resilience.md#2-invariants) require
  confirmed nonlaunch or teardown plus fencing before capacity release. A stale
  heartbeat, missing process or observer timeout is not that proof.
- Current [pool recovery and collection](../../../tools/testqueue/README.md#verified-collection-and-retry)
  preserve request/destination identity and verify immutable checked-evidence
  generations. Collection failure does not authorize another execution. A checked
  pass still needs the required report and markers, completed evidence and cleanup.
- The [remote tombstone and reboot paths](../../../tools/testqueue/README.md#destination-binding-and-settlement-tq-07-a1a2)
  require identity-bound evidence. For a forgotten accepted job, the implementation
  combines a different boot token, timing checks and a fence; `NOT_FOUND` alone
  is insufficient. Some historical/unbound cases remain operator work.
- The MCP already exposes `sim_test_run`, `sim_test_launch`, `sim_test_status`,
  `sim_test_recover`, `sim_test_list` and `sim_fleet` alongside the interactive
  tools ([server](../../../tools/debug/mcp_server.py)). `sim_test_cancel`,
  `sim_test_plan` and a complete `needs` object are plans, not an advertised
  current API. The [routing registry](../../../tools/testqueue/routing.json)
  supplies reviewed defaults for a subset of scripts.
- A debug launch already keeps an engine log and flushed JSONL session log; queue
  records, watchdog state, fleet transitions and verified collection are separate
  sources. See [debug outputs](../../../tools/debug/README.md#quick-start) and
  [queue operation](../../../tools/testqueue/README.md#mcp-checked-batches).
  The branch adds bounded event logging and a read-only console, with the limits
  in A8/A9. Neither source establishes complete history of every MCP invocation.

## Ranked findings

Priority P1 protects ownership, capacity or evidence; P2 improves observability and
availability after those controls. Status distinguishes source, candidate and
qualification. Branch changes below are not deployment claims.

| ID | Priority / status | Finding, evidence and next proof |
| --- | --- | --- |
| A1 | P1 · **fixed in branch candidate; native qualification needed** | At baseline, the local hard-deadline watchdog checked `ready.json` and could wait on the same stalled storage it was meant to outlast before terminating the owned process. The branch candidate changes [`worker.py`](../../../tools/testqueue/worker.py) to enforce the accepted hard budget without reading that file. The team reports three new deadline-observer cases plus two existing cases passing; retain final exact-candidate results and test native containment separately. Termination still does not by itself prove cleanup. |
| A2 | P1 · **fixed in branch candidate; native qualification needed** | The baseline batch supervisor can continue using an old pool configuration when all rows remain `WAITING`, so adding an eligible host need not make that running observer place work. The branch refreshes the pool before each supervisor round, before parallel lanes start. [`test_pool_mcp.py`](../../../tools/testqueue/test_pool_mcp.py) changes host configuration between stubbed rounds and verifies that the new host is seen without refreezing or changing the manifest. This fixture does not establish a live fleet placement or native no-duplicate campaign. |
| A3 | P1 · **open** | TQ-07-R1.2 says the snapshot's shell harness fallback is removed, but [`worker.py`](../../../tools/testqueue/worker.py) still retains `_snapshot_knows_bulk` for old `suite`, `capture`, `landscape` and `ci` snapshots. Other presets, including checked jobs and sessions, use the bulk root. The [operating guide](../../../tools/testqueue/README.md#bulk-storage-off-c-tq-07-d4) describes the actual fallback. Legacy shell work can therefore still consume system-volume space; its old completion receipt must continue to work until a replacement is qualified. |
| A4 | P1 · **qualification needed** | TQ-07-R1.4 promises local source removal after verified collection. At baseline [`worker.py`](../../../tools/testqueue/worker.py) can remove a passed checked, canceled checked or finished debug-session source after the terminal record is durable, before independent pool collection. Worker artifact hashing excludes `source`, `profile` and `temp`, while the documented local collector has a narrower declared inventory. This is an ordering and ownership-proof gap, not a demonstrated lost artifact. Inventory each affected preset and test source-contained outputs, failed or interrupted collection, readers and missing evidence before expanding or declaring G2/R8 complete. |
| A5 | P1 · **decision needed** | TQ-07 decision D1 proposes a second functional attempt on a different host after `HOST_LOST`; the binding [TQ-04 retry matrix](../../plans/mcp-queue-resilience.md#retry-and-cancellation-matrix) forbids cross-host replacement after possible dispatch. Keep the existing no-failover rule until a documented owner decision amends the contract and addresses original-claim retention and divergent late outcomes. Decision D9 likewise defaults to no automatic release from absent same-boot Job/gate evidence. |
| A6 | P1 · **decision-record mismatch** | TQ-07 lists automatic settlement from a durable remote tombstone as decision D2, yet the request-bound fence path is implemented and documented. Resolve whether the owner decision is recorded; do not equate an SSH failure or missing record with the required `FENCED` proof. The implementation's existence is not evidence of current deployment on every host. |
| A7 | P1 · **qualification needed** | [`common.write_json`](../../../tools/testqueue/common.py) flushes and fsyncs its temporary file before replacement but does not explicitly fsync the containing directory after that replacement. This is a platform/filesystem power-loss durability question, not a reproduced data-loss incident and not established by killing a process. Inventory state transitions that rely on the helper, define platform-specific durability requirements and test or document the supported guarantees without weakening existing journal fences. |
| A8 | P2 · **initial branch implementation; broader coverage open** | Evidence was fragmented. The [23 November inventory](../../plans/openrc-mcp-reliability.md#what-the-records-show) found 119 empty MCP `supervisor.log` files; separate watchdog errors lacked request correlation. [`observability.py`](../../../tools/testqueue/observability.py) now records selected MCP calls and protocol events, bridge traffic, pool RPC/placement and supervisor/batch transitions with bounded metadata and redaction. Each process has one daemon and a 512-record queue; processes sharing a log directory coordinate the same 4 MiB spool plus three rotated backups, including across restarts. Writes are best effort and do not fsync. Drop/write-error counters can produce a loss marker on a later successful write; a lasting disk failure or absence of another event can leave no marker. Focused fixtures cover redaction, rotation, concurrent writers, queue saturation and failed storage. This is not complete execution history or power-loss durability. |
| A9 | P2 · **initial branch implementation; visual and native qualification open** | The new [local graphical console](../../../tools/testqueue/console_server.py) reads bounded log tails, cached fleet and local receipt metadata through a loopback-only, read-only HTTP endpoint. It exposes cached/stale or unavailable state and does not probe or control the fleet. HTTP fixtures exercise same-origin restrictions, traversal refusal, read-only methods, sanitization, corrupt/torn data, bounded reads and conservative pass display. A hung refresh serves a stale snapshot. Browser visual review remains unverified: the connected extension was unavailable and the cloud browser refused localhost. The console is not an admission authority or proof of completion. |
| A10 | P2 · **reconciled in branch** | At baseline, [the parent plan](../../plans/agent-test-orchestrator.md) and documentation registry described TQ-05 and TQ-07 broadly as proposed, although [TQ-05](../../plans/mcp-agent-fleet.md) and [TQ-07](../../plans/test-fleet-autopilot.md) recorded implemented slices. The branch updates these indexes and links all six plans to one master, retaining original decisions and dated evidence. The TQ-07 late re-audit supersedes its earlier sequence; partial implementation remains distinct from qualification. |
| A11 | P2 · **gate clarification** | TQ-07's no-old-reservation and no-human wording conflicts with proof-based indefinite quarantine. Measure and escalate old claims; do not release them to hit a time target. Likewise, a disk watermark can stop admission safely and a target cannot justify deleting owner data or sole evidence. |
| A12 | P1 · **fixed in branch candidate; full evidence verification remains separate** | The baseline recent-request count could count a `DONE/PASSED` row without checking required cached completion and collection fields, and status did not consistently label its evidence as cached. The branch's [`agent_view.py`](../../../tools/testqueue/agent_view.py) counts only qualifying cached rows, treats missing/legacy receipts or incomplete reported passes as requiring recovery, and exposes `CACHED_METADATA`; focused [`test_agent_view.py`](../../../tools/testqueue/test_agent_view.py) cases cover incomplete, unconfirmed, diagnostic-only and mismatched collections. Status remains a cached observation, not a fresh artifact hash verification. |
| A13 | P1 · **fixed in branch candidate; isolated-submission scope** | Baseline [`integration.py`](../../../tools/testqueue/integration.py) called `bulk_root()` without passing the `state_root()` selected by the integration module. An isolated fixture that redirected that module's authority root could therefore use the default root for its snapshot while placing its receipt under the fixture authority; the sandbox's default `/var/tmp` path made the mismatch fail visibly. The branch passes `bulk_root(state_root())` so the same selected authority determines both paths. This demonstrates a test/authority-override isolation defect, not a proven production cross-authority incident when both modules use the same environment. The existing fresh-submission contract fixture exercises the corrected path. |

## Historical signals, not current fleet results

The [20 November fleet audit](../../plans/mcp-agent-fleet.md#11-measured-baseline)
reported 115 batches and 232 jobs over 14–19 November, with 37 unfinished batch
records and 1.9 GB free on the coordinator's `C:` at observation. The
[23–25 November review](../../plans/openrc-mcp-reliability.md#post-repair-inventory-25-november)
identified failure copies consuming remote disk, an uncertain local refusal and
runtime drift; it also records fixes and that day's rollout. These cohorts use
different dates and definitions.

The [28 November late re-audit](../../plans/test-fleet-autopilot.md#11-re-audit-28-november-2200-bogotá)
reported 2 of 27 requests needing a person in its latest 24-hour window,
placement p50 132 s, snapshot p50 101 s, disk pressure on `C:` and `F:`, a second
coordinator and some unreachable hosts. It later records operator cleanup and
candidate fixes, not a fresh seven-day or two-week qualification. Its earlier
seven-day cohort and the later 24-hour cohort are not a controlled before/after
experiment. Capacity, deployed revisions and disk figures must be re-observed
before operational use.

## Branch verification and limits

An initial debug discovery run reported **187 cases: 186 passed and one skipped**.
An initial queue discovery run reported **646 cases: 631 passed, 14 skipped and
one error** in the isolated fresh-submission fixture discussed in A13. These are
earlier candidate results, not the final integrated verification. The assertion was
not weakened; the branch selects the intended authority root explicitly.

The final implementation is commit
`67e54e8120026cb95985853fddcf59fd3dc15b50`; its tree
`bd771d338f2adeb7d4ca24becbdb93223762c5e4` exactly matches the locally tested
implementation. The following consolidation commit changes documentation only.
These Linux fixture runs used Python **3.12.14**,
`PYTHONDONTWRITEBYTECODE=1` and a task-private `OPENRC_MCP_LOG_DIR` under `/tmp`.
The simulator and real fleet were not started.

| Command, from repository root | Cases | Passed | Skipped | Result |
| --- | ---: | ---: | ---: | --- |
| `python3 -m unittest discover -s tools/testqueue -p 'test_*.py'` | 691 | 677 | 14 | OK, 75.618 s |
| `python3 -m unittest discover -s tools/debug -p 'test_*.py'` | 191 | 190 | 1 | OK, 6.346 s |
| `python3 -m unittest discover -s tools/godot -p 'test_run_checked.py'` | 22 | 21 | 1 | OK, 4.499 s |
| `python3 -m unittest discover -s tools/godot -p 'test_resource_runner.py'` | 14 | 14 | 0 | OK, 1.912 s |
| **Total** | **918** | **902** | **16** | **No failures or errors** |

The branch adds **49 regression cases** across the queue and debug suites. The
new coverage includes real subprocess stdio initialization/list/rejection,
correlated events read by the console, huge numeric arguments, malformed tool
content, custom-command redaction, four concurrent writers, rotation across
restarts, saturated/stalled/failed writes, partial-line recovery, HTTP isolation,
bounded receipt reads and stale snapshot fallback. Supervisor events follow the
accepted request's explicit configuration even if the environment selects another
pool. The all-waiting refresh fixture preserves its original manifest and snapshot.
Controlled mutations of the watchdog storage read and supervisor log routing failed
their new regressions. Native-dependent skips remain skips, not passing claims.

Broader checks caught two integration regressions before the final run: optional
protocol metadata mishandled an invalid list-valued method, and the pool logging
wrapper assumed a configuration attribute absent in a supported transport test
fixture. Both were fixed without weakening their existing assertions. Independent
review also produced corrections for shared rotation, partial writes, redaction,
stale snapshots, missing/contradictory receipts and normal collection-in-progress.
The UI labels incomplete/unverified states without a success color.

`node --check tools/testqueue/console/app.js` passed with Node **24.22.3**;
`git diff --check` passed. A path check covered **804 relative document links**
without missing targets; the two new documents' heading anchors were checked as
well. Browser visual review remains unverified: neither available browser route
could display the local server. No screenshot-based approval is claimed.

GitHub CI must be assessed on the final PR head/merge candidate; local fixture
success does not establish that hosted checks passed. The existing Linux CI and
Windows ownership/MCP workflow discover the added tests without workflow changes.
No claim is made here that the user's native Windows Job Object behavior, macOS
sleep/GUI handling, Linux containment, real GPU rendering, cross-host failover,
live rollout, seven-day latency or two-week retention has been qualified on this
branch. Those remain explicit gates in the master plan.

## Subsequent CI counterevidence and critical review

Later on 29 November, the published candidate's hosted checks contradicted any
inference of CI parity from the local table above. The local runs explicitly
redirected diagnostics to a long-lived directory. With default destinations,
Linux queue CI reported three temporary-cleanup errors; Windows queue CI reported
33 cleanup errors and two failures involving byte translation and a canonical
path fixture. Subsequent debug/runner steps skipped by those failures did not pass.

The [critical review](2026-11-29-master-plan-review.md#ci-counterevidence-and-repair)
retains job URLs, exact counts, commit/base identities, the causal reproduction,
repairs and newer verification. It also challenges the measurement and inherited
plan gates. Preserve the earlier results as scoped historical evidence; they do
not close default-configuration, native, visual or operational acceptance.

## References

Repository evidence is linked at each finding. Primary external contracts used by
the master are the [MCP stdio transport](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports),
[MCP progress protocol](https://modelcontextprotocol.io/specification/2025-11-25/basic/utilities/progress),
[SQLite WAL documentation](https://www.sqlite.org/wal.html) and
[Python logging handlers](https://docs.python.org/3/library/logging.handlers.html).
They describe protocol and library behavior; they do not prove OpenRC's runtime,
security, durability or fleet performance.
