# MCP and test fleet DevOps master plan

Owner: **TQ shared-host test admission**, with **PT1h-R11 debug tooling** owning the
interactive MCP contract. Coordination and observability steps: **TQ-08-M0…M6**.
Baseline: `65d2c409aaffd7dc1b17aab996c6f931f43d8f89`, audited 29 November 2026;
see the [dated audit](../research/testqueue/2026-11-29-devops-audit.md).

This is the cross-track implementation order, acceptance and dependency map for the
OpenRC MCP, debug bridge and test fleet. It retains the detailed steps and evidence
in the existing plans; overlapping work is done once under its original step ID.
Current source and configuration establish implemented behavior. The
[queue operating guide](../../tools/testqueue/README.md) and
[debug bridge guide](../../tools/debug/README.md) own commands and runtime contracts.
The master does not turn historical measurements, proposed features or fixture
results into claims about today's deployed fleet.

**Status:** the branch `audit/mcp-observability-master-2026-11-29` contains an
integrated, fixture-tested first slice of M1–M3. It adds targeted queue fixes,
correlated best-effort file events and a local read-only console; the broader
milestones and qualification gates remain open. Deployment, host configuration,
native campaigns and sustained measurements are separate. The event stream does
not cover every process or reconstruct past requests. A browser visual review has
not been completed: the connected extension was unavailable and the cloud browser
refused the local address.

## Outcome and boundaries

A developer should be able to see what the MCP and test fleet are doing, inspect
why work is waiting or failed, recover the original request safely and find its
evidence after the graphical console or client closes. The local graphical
console should make the current server, recent calls, test requests, hosts and
diagnostics understandable without making extra fleet probes or controlling a
simulator behind the user's back. Structured files should retain the supported
event history beyond the lifetime of an MCP client.

The existing authority remains in charge of admission, owned process lifetime,
receipts and cleanup. A console or log is an **observer**, not a scheduler or a
proof that an attempt has stopped. The first console is local and read-only;
future actions need explicit scope and must use existing capability-checked APIs.
PT, DT, UI, physics, release/CI and hardware owners retain their separate
performance, product, native and policy gates.

## Existing plans and evidence

| Source | Scope and present role | Relationship to this master |
| --- | --- | --- |
| [Shared-host orchestration](agent-test-orchestrator.md) | TQ-00…04: local authority, Linux/Mac checked jobs and original acceptance. Several parent status labels predate later work. | Retain original evidence and open native and Jenkins-comparison gates. Do not repeat the old blanket description of TQ-05/07 as entirely proposed. |
| [Queue resilience](mcp-queue-resilience.md) | TQ-04-R1…R9: launch/recovery proofs, scheduler health, MCP, guardians, physical resources, CI, retention and native faults. | Its [invariants](mcp-queue-resilience.md#2-invariants), [retry matrix](mcp-queue-resilience.md#retry-and-cancellation-matrix) and fault gates remain binding. Implementation and rollout are partial. |
| [Agent-first fleet](mcp-agent-fleet.md) | TQ-05-F0…F5: repairs, agent-facing tools, progress, efficient inputs, bypass and fair placement. | Retain detailed rows; several F0/F1/F2 and remote-cache slices exist, with the rest gated. |
| [MCP reliability incidents](openrc-mcp-reliability.md) | PT1h-R11 and TQ repairs, 23–25 November cohorts and interactive reply defects. | Preserve the dated cohorts and repair evidence. Repeat comparable measurement before claiming a fleet improvement. |
| [PRIMIS host](primis-intel-test-host.md) | TQ-06-P0…P5: restricted Linux container and Intel GPU lane. | Headless parity and bounded real-GPU MCP checks have dated evidence; soak, heavier workloads, native desktop and distribution gates remain separate. The host was unreachable in part of the 28 November record. |
| [Fleet autopilot](test-fleet-autopilot.md) | TQ-07-A…H and the later 28 November R1…R3 re-audit. | Its later fix → improve → optimize order supersedes its earlier sequence. Many slices have fixtures; live deployment and sustained acceptance remain open. |
| [15 November resilience audit](../research/testqueue/2026-11-15-resilience/README.md), [handoff](../research/testqueue/2026-11-15-resilience/implementation.md), [verification](../research/testqueue/2026-11-15-resilience/verification.md) and [reproducers](../../research/testqueue/resilience/README.md) | F01…F14, pinned-baseline reproducers, candidate results and historical recovery instructions. | Keep all as dated evidence; the old runbook is not the current operating guide. |
| [Stutter diagnostics](stutter-diagnostics.md), [GOD TEST](god-test.md), [release/CI efficiency](release-ci-efficiency.md) | PT1h-R15, including proposed MCP watch access; full-session benchmarks; CI selection and release policy. | These owners retain their gates. TQ admission and observability support them without turning headless checks into graphics or performance qualification. |
| [Debug-gap research](../research/debug-tooling-gaps-2026-10-24.md), [GPU/rewind research](../research/debug-tooling-render-rewind-2026-11-06.md) and [game findings](../research/game-findings-debug-tooling-2026-11-06.md) | Historical PT1h-R8…R12 context, including a correction to early GPU attribution. | Preserve the correction and existing debug history; use current bridge behavior for implementation. |

[Decisions](../DECISIONS.md), the [storage policy](../TOOLS.md#scratch-and-caches),
and the [PRIMIS](../tools/primis-testlab.md), [Mac](../tools/macos-m1.md) and
[Linux](../tools/linux-ssh.md) guides retain their own decisions and procedures.
Node credentials, machine-specific configuration and raw incident logs stay outside
Git. A historic reference to an external Windows audit is not a retained copy of
that audit in this checkout.

### Crosswalk: one implementation, all applicable gates

| Existing work | Related fleet step | Rule |
| --- | --- | --- |
| TQ-04-R4 guardian continuity and owned cancellation | TQ-07-A9/A10, C7 | Existing nonlaunch/reboot proofs improve recovery; they do not replace an independent guardian or qualify remote running-job cancellation. |
| TQ-04-R5 physical identity and reservations | TQ-07-B8, C2 | Physical parent, volume and memory admission precede increased concurrency. |
| TQ-04-R6 concurrency/fairness | TQ-07-C3, E6/E7 | Keep exclusives and platform requirements; increase capacity only through measured host-specific canaries. |
| TQ-04-R7 CI | Existing release/CI plan | Preserve required coverage and verify actual required-check policy; trusted-pool integration is separately gated. |
| TQ-04-R8 retention | TQ-07-G1…G5 and late R1.2/R1.4 | Evidence ownership and reader lifetime gate each broader reclaim. The 25 November decision permits a narrower verified remote-input reclaim. |
| TQ-04-R9 native faults | TQ-07-H2 | One dated native campaign per affected host, with fixtures reported separately. |
| TQ-05-F0.4/F0.7 | TQ-07-D7, G4 and decision D4 | Typed outcomes and storage split are shared work. |
| TQ-05-F2.3…F2.5, F3.1…F3.3 | TQ-07-B3/C3/E10 and E3/E4/E5 | Responsive loops, inputs and collection are implemented once, with each original acceptance preserved. |
| TQ-05-F4/F5 | TQ-07-E8/E9, C/E/H | Bypass policy, placement and fairness remain gated by the original safety and native proofs. |
| TQ-06 | TQ-07-F4 | PRIMIS retains its own operational and resource restrictions; discovered capabilities do not replace its qualification. |

See [TQ-07's mapping](test-fleet-autopilot.md#8-relation-to-the-earlier-plans)
for the full original crosswalk. `TQ-07-D1` is a requirements-schema **step**;
TQ-07 decision **D1** is a different question about cross-host retry.

## Safety and decisions

1. Every accepted request keeps its identity, frozen input binding, destination,
   attempt history and owner. A lost acknowledgement is reconciled at the original
   authority; a second call is not proof of nonexecution.
2. Neither an absent receipt/PID, elapsed time, missing heartbeat nor an observer
   timeout proves cleanup. Release execution capacity only after a proved nonlaunch
   or witnessed teardown **and** all launch-capable actors are fenced or stopped.
   Otherwise retain `UNKNOWN`/quarantine and state the missing proof. Explicit
   operator abandonment remains a documented, incomplete-evidence exception, not
   an automatic recovery mechanism.
3. An observer timeout ends observation, not ownership. An accepted hard execution
   budget is separate and is enforced on the owned process tree. A pass requires
   the right checked evidence, platform, source and engine identity, verified
   collection and confirmed cleanup; collection retry must not run the test again.
4. No action may kill a foreign process, duplicate an accepted attempt, let a stale
   actor cross a launch gate, free an uncertain claim, hide a failed test by retry,
   or contaminate a reserved performance measurement. Unknown workloads remain
   exclusive. Platform `any` is a reviewed portability declaration; the CLI and
   MCP do not have identical defaults. A reviewed registry may supply MCP routing.
5. **Cross-host retry:** TQ-07 decision D1 proposes a new functional attempt after a
   host loss, whereas the current TQ-04 matrix forbids failover when dispatch may
   have happened. Keep the current rule until an owner records an explicit revised
   contract and both documents change together. Any future proposal must retain the
   original host's claim and both verdicts, including late disagreement.
6. **Remote fencing:** TQ-07 decision D2 is still described as needing approval,
   while its A2 tombstone path is implemented and documented. Reconcile the decision
   record with that behavior; the existing path requires the matching request and
   machine identity plus a durable fence. Transport failure or `NOT_FOUND` alone
   cannot settle it. Decision D9, automatic same-boot release from absent Job/gate
   evidence, defaults to **no** unless the owner approves a qualified new proof.
7. **Storage:** the owner approved keeping small durable authority records on local
   `C:` and reproducible bulk on local `F:`. Preserve original-record compatibility,
   references and supported SQLite backups. This does not permit deleting owner
   files, unfinished or uncertain work, or the only evidence of a failure. Physical
   free bytes and logical bytes selected for cleanup are different measurements.

Automation may resolve proved nondispatch and transient conditions. It cannot
promise that every uncertain request is resolvable without a person. Similarly, an
old reserving receipt is an escalation signal, not permission to release a claim.

## Milestones and gates

Each milestone is independently reviewable. The corresponding existing step IDs
keep detailed task status; this plan orders them and adds observability acceptance.

### TQ-08-M0 — Establish the baseline and contracts

| Work | Acceptance |
| --- | --- |
| Inventory the configured coordinator, clients, host identities/physical parents, deployed runtime digests, engine pins, state and bulk volumes, active/unknown claims and existing logs. Record read-only observations with source and timestamp. | A fresh report distinguishes repository source from deployed code, fresh observations from stale records, fixture evidence from native results and unknown hosts from idle hosts. Do not restart or disturb active work to gather it. |
| Reconcile the decision and status discrepancies above and preserve original evidence links. Establish a repeatable report and workload definition. | The existing TQ-04/05/06/07 rows remain traceable. D1, D2 and D9 have explicit recorded status; no policy is silently changed to improve a metric. |

### TQ-08-M1 — Correctness, disk and recovery first

Implement or qualify the applicable TQ-04-R1/R2/R8 and latest TQ-07-R1 work before
raising capacity. Address hard-deadline enforcement independent of a stalled
attempt filesystem; all-waiting supervisors discovering a newly eligible host;
legacy shell-snapshot use of the state root; source/evidence ownership before
reclaim; and one-coordinator binding without orphaning old work. Preserve older
worktree inputs and opt-in client-version enforcement for reproducible baselines.

**Branch slice:** the hard-deadline watchdog no longer reads the attempt directory
before terminating its owned process; the supervisor refreshes pool configuration
at each round so an all-waiting batch can consider a newly added host without
refreezing. Focused fixtures exercise these paths. Passing-count and status views
now require qualifying cached completion/collection metadata, mark missing or
legacy evidence for recovery, and label observation as cached. They do not rehash
all artifacts during a status call. Local submission also passes its selected
authority root explicitly to `bulk_root`, keeping an isolated authority's
snapshot and receipt in the same selected storage domain. The original test
failure exposed a fixture-isolation mismatch; it is not proof that normally
configured production roots differed. The [audit](../research/testqueue/2026-11-29-devops-audit.md)
records scope and remaining checks.

**Gate:** private fault fixtures cover lost replies, cancel/dispatch races, stale
actors, observer disconnect, filesystem stall/ENOSPC, reboot and unchanged boot,
foreign coordinator, old source trees, held readers and interrupted collection.
The original request and its claims survive ambiguity; a proved nondispatch
recovers once; no test falsely passes. Verify the exact integrated candidate and
separately qualify each host before deployment. A fresh measurement must show
real disk headroom; a dated `C:`/`F:` target is not a universal license to delete.

The current local worker can reclaim some finished sources after a durable terminal
record, before independently verified pool collection. Until preset-specific
artifact inventory and failure cases establish that this is safe, do not call the
broader TQ-07-G2 collect-then-reclaim gate complete. Retain the legacy shell
fallback until its completion-receipt compatibility is proved by a replacement.

### TQ-08-M2 — Persistent, correlated operational events

Build on the existing session `engine.log`/`log.jsonl`, queue receipts, immutable
collections, watchdog state and fleet transition log. A first branch implementation
adds a versioned, bounded local event stream at the instrumented MCP and queue
boundaries. It records MCP calls and protocol/rejection events, debug-bridge
messages, pool SSH RPCs, placement and supervisor/batch transitions; it does not
instrument every process or all historical work. Record
the server/process instance and event sequence; RPC and durable request IDs where
known; job, attempt, host and session references when they are actually bound;
phase, timestamps, duration, result or failure stage, cleanup/evidence state and
the safe next action. Treat a client disconnect, an acknowledged action followed
by a failed observation, and an incomplete log as distinct events. Sequence and
correlation must not depend on clocks being synchronized across hosts.

Each process uses one daemon writer and a bounded 512-record queue. Writers that
share a log directory coordinate a fixed `mcp-events.jsonl` spool: up to 4 MiB
per file plus three rotated backups, across process restarts. Writes are best effort:
they do not fsync or certify power-loss durability. Dropped or failed writes are
counted; a loss marker can appear when a later write succeeds, but persistent disk
failure or no later event can prevent that marker from being written. An optional
logging failure must not alter the underlying tool result.

Default to useful metadata, not raw request bodies or credentials. Redact tokens,
owner capabilities, private paths and sensitive content before persistence or
export; protect local files with platform-appropriate access controls. Keep the
retention policy bounded and inspectable, with rotation and explicit handling of
disk full, permission errors, partial lines, dropped events and writer shutdown.
Preserve required failure artifacts separately from expendable operational logs.
Asynchronous logging and a slow viewer must never block process ownership, extend
an admitted hard deadline or change the authoritative result. An event-stream
failure must be visible as a coverage gap, not silently reported as complete.

**Status and gate:** focused writer and MCP fixtures cover redaction, bounded
rotation across restarts, concurrent writers, saturated queues, failed storage,
partial lines and real stdio behavior. Broader coverage remains open. Exercise
concurrent calls, reused RPC IDs in different server instances,
same-ID recovery, server and viewer restart, truncated/rotated files, lost client,
slow or unwritable storage, full queues and shutdown. Compare events with original
receipts and test secret redaction. MCP `stdout` must remain exclusively valid
protocol messages; best-effort progress notifications are not a durable audit log.
Document exactly which processes and operations the initial instrumentation covers.

### TQ-08-M3 — Local graphical MCP console

The branch's [local console](../../tools/testqueue/console_server.py) provides a
read-only view of available receipts, cached fleet state and bounded event-log
tails. It binds to loopback, serves a fixed asset/API allowlist, checks host and
browser-origin headers, and refuses mutating HTTP methods. A single background
reader refreshes its bounded snapshot; a slow read leaves the last observation
available and marked stale. Its demonstration data is explicitly labelled.
It does not probe hosts, submit work or acquire execution authority. The intended
view should show:

- MCP server instances and freshness, calls queued/running/completed, and clear
  distinction between a failed action and an acknowledged action whose later
  observation failed.
- Recent test requests and rows, their attempt, host/OS, current phase, waiting
  reason, timing, outcome, cleanup/evidence state and useful next action.
- Host availability, last observation, storage/headroom and uncertainty as
  reported by the authority, plus links to the relevant local logs or collected
  artifacts when available.
- A filterable event timeline and failure detail that remain readable after the
  console restarts, with explicit gaps for uninstrumented or unavailable history.

The console must not infer a passed test from a green log line or display a stale
observation as a live fact. It must never hold an execution lock, cause a remote
probe on every refresh or create a second coordinator. If implemented as a local
HTTP service, bind to loopback, restrict accepted browser origins and protect
against local cross-origin requests; do not expose an unauthenticated network
service. Preserve the current simulator UI and MCP stdio transport.

**Status and gate:** HTTP fixtures exercise local access, traversal refusal,
redaction, bounded reads, missing/corrupt records, stale refresh and conservative
pass display. Visual review is unverified because the connected browser extension
was unavailable and the cloud browser refused localhost. Demonstrate at the
project's 1920×1080 priority with multiple server
instances, concurrent calls, long work, unavailable authority, stale fleet data,
missing/rotated logs and console restart. Verify read-only operation with a private
fixture and that the console remains responsive while a host or logger is slow.
The console cannot grant ownership, retry a test, stop a session or delete evidence.

### TQ-08-M4 — Explainable agent workflow and host lifecycle

Continue TQ-05-F1/F2 and TQ-07-B/D plus the late R2 work: typed waiting and failure
causes, exact destination and runtime identity, host freshness, a reviewed routing
registry, safe preflight validation, and documented recovery. Expand the registry
only where OS and workload evidence supports it. `sim_test_plan`, `sim_test_cancel`,
full `needs`, enrollment and automatic rollout are separate planned capabilities;
do not describe them as existing solely because their names appear in a plan.

**Gate:** every claimed state has a source and freshness, all meaningful waits
have a reason and action, existing clients/receipts remain compatible, and a host
added while every batch row waits can be considered without replacing an accepted
attempt. Validate failure and unsupported-requirement paths before snapshot work.
Drift deployment requires an idle/drained host, committed runtime bytes, identity
verification, a canary and rollback; do not replace a runtime under a live owner.

### TQ-08-M5 — Qualified throughput and hardware lanes

Only after M1 and the relevant TQ-04-R4/R5 gates, qualify TQ-04-R6 and TQ-07-C/E/F:
atomic resource admission, physical-parent accounting, fairness, verified cache
reuse, bounded parallel preparation and per-class capacity. A new fleet ledger is
conditional on measured need; it must not become a second authority or weaken
receipt ownership. Portable, OS-specific, rendered and performance jobs retain
different eligibility and evidence. The PRIMIS Intel lane and Mac GUI/native
lanes follow their own plans and limitations.

**Gate:** fault tests and one-host-at-a-time native canaries show no over-admission,
foreign kill, false pass or duplicate accepted execution. Benchmarks use a fixed
reserved physical host, pinned engine/driver, comparable source and cache state,
and no competing preparation, collection or user workload. Report distributions,
sample count and foreground impact; do not infer speedup from slot counts.

### TQ-08-M6 — Sustained proof and closeout

Run TQ-04-R7/R9 and TQ-07-H against the integrated, deployed candidate. Record the
actual Windows, Linux, ANGEL and ANGELA_AIR coverage separately, plus PRIMIS when
its route is available. Reserve real desktop/GPU sessions for rendered checks;
headless or container evidence is not native desktop, physical or performance
qualification. Keep CI policy and required-check rollout with the CI owner.

**Gate:** zero duplicate/foreign execution, premature release or unverified pass
in applicable adversarial and native campaigns. Observe the TQ-07 target cohort
for seven consecutive days and the storage gate for two weeks, with counts,
sample sizes, excluded/unreachable hosts and competing load. Unprovable teardown
may remain quarantined beyond a time target and must carry an escalation reason.
Once qualified, fold only completed operating instructions into the existing
guides; retain useful dated research, source references and unresolved steps.

## Targets and measurement

The following are targets, not measured results of this branch. Use the same
workload definition, verified result and eligible-host conditions throughout.
Record request counts and cold/warm state; small samples do not justify tail claims.

| Measure | Staged target | Evidence and interpretation |
| --- | --- | --- |
| Warm short checked job, free eligible slot | First ≤60 s p50; later ≤30 s p50 and ≤90 s p90 | TQ-07 late R3 gives the first stage; TQ-07 §3 gives the later target over seven days. Time snapshot, placement, import, execution and collection separately. |
| Placement when a compatible slot is free | ≤5 s p50, ≤30 s p90 | Measure from actual eligible-capacity observations, not reconstructed assumptions. |
| Unresolved safety state | Bounded diagnosis and a named missing proof/action | A claim may remain quarantined indefinitely; no age-based release or forced host reuse. |
| Storage pressure | No avoidable `ENOSPC`; two-week TQ-07-G observation | Admission can truthfully refuse for insufficient capacity. Keep evidence and unknown work even if a watermark is missed. |
| Agent errors | Typed causes, including incomplete evidence and host loss | Distinguish test assertion, caller input, import, transfer, disk and infrastructure. Do not relabel a test failure as infrastructure to improve a metric. |
| Local console/log stream | Timely updates with displayed freshness and coverage | Compare with authoritative receipts; unavailable, dropped or uninstrumented data remains visible. |

Earlier 20–28 November cohorts used different windows and code revisions; they are
historical baselines, not interchangeable before/after trials. The
[audit](../research/testqueue/2026-11-29-devops-audit.md) identifies the limits.

## Rollout and rollback

1. Establish a private fixture authority and record the exact candidate, available
   host versions and outstanding claims. Back up consistent local authority state
   and receipt references through supported procedures.
2. Canary logging and the read-only console without changing admission. Verify
   load, failure reporting, secret redaction and protocol behavior. Disable either
   observer independently if it harms the authority; retain evidence of gaps.
3. For ownership, recovery, storage or deployment changes, drain one eligible
   boundary, preserve its existing runtime for its in-flight attempts, then run
   its native fault and operational canaries. Expand only after the prior host passes.
4. Stop new admissions or disable the affected feature on duplicate execution,
   foreign stop, premature release, stale launch, false pass, evidence loss,
   unexpected overcommit or unacceptable foreground impact. Let healthy original
   owners finish; keep uncertain claims quarantined. Do not roll back a newer live
   database by loading an incompatible old binary or overwrite it with an old backup.
5. Keep the existing CLI/MCP and guide as the recovery path if the console or
   event stream is unavailable. Roll back UI/logging independently from host
   ownership, and record the exact version, evidence and residual unknowns.

## Primary references

- [MCP stdio transport, 2025-11-25](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports): stdout is protocol-only; stderr may be ignored by the client.
- [MCP progress notifications, 2025-11-25](https://modelcontextprotocol.io/specification/2025-11-25/basic/utilities/progress): progress is optional and token-scoped, not a durable receipt.
- [SQLite write-ahead logging](https://www.sqlite.org/wal.html): WAL participants must be on the same host; use structured remote transport rather than a shared network database.
- [Python logging handlers](https://docs.python.org/3/library/logging.handlers.html): standard-library queue and rotation primitives are available, subject to this project's own failure, isolation and retention gates.
