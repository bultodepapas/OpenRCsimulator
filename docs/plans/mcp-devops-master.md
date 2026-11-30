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

**Status after adversarial review, 29 November:** an implemented candidate, not a
qualified deployment. The first local runs passed with an explicit, long-lived log
directory; hosted Linux and Windows CI then exposed asynchronous fixture-cleanup
races and Windows byte-translation behavior. That falsifies the earlier assumption
that local success adequately covered the default logging configuration. The
[initial audit](../research/testqueue/2026-11-29-devops-audit.md) retains those results;
the [critical review](../research/testqueue/2026-11-29-master-plan-review.md) records
the counterevidence, corrections and remaining experiments. Check the exact
candidate's CI before claiming automated qualification. Browser visual review,
real-host fault campaigns and sustained performance acceptance remain open.

This revision preserves the original TQ-08-M0…M6 IDs but separates a small observer
release from changes to execution authority and from optional fleet expansion.
A failed or inconclusive gate stays visible; elapsed time and a long test list do
not convert it to a pass.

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

## Delivery order and evidence rules

The next useful deliverable is a trustworthy local observer: explain a request,
its destination, what is known about its outcome and where the authoritative
evidence is. More concurrency, a central ledger, new hardware lanes and automatic
rollout are separate, conditional programs. They are not prerequisites for using
an independently qualified read-only viewer.

```mermaid
flowchart TD
    A["Exact candidate and default-config CI"] --> B["Observer experiments and operator walkthroughs"]
    A --> C["One isolated ownership or recovery change"]
    B --> D["Limited local observer release"]
    C --> E["Drained host canary and rollback proof"]
    E --> F["Expand only the qualified capability"]
    D --> G["Comparable measurements"]
    F --> G
    G --> H["Conditional optimization or closeout"]
```

Every gate records candidate commit/tree, Python/OS/runtime versions, command and
configuration, named workload and host/capability, expected result, actual counts,
skips, missing evidence and responsible owner role. When the CI merge candidate
includes a newer `main`, record that base too. Three claims stay separate:
implementation exists; fixtures/CI verify a stated behavior; native/operational
use qualifies a stated capability. One cannot stand in for another.

Use **PASS**, **FAIL**, **BLOCKED** (required environment unavailable),
**INCONCLUSIVE** (insufficient or ambiguous evidence), or **PARTIAL** (a named
subset passed). Only PASS closes that gate. A missing Mac, an unreachable PRIMIS,
a skipped Windows primitive or no organic traffic is not a zero-incident pass.
The lead owns integration; TQ owns queue evidence; PT1h-R11 owns MCP/console
semantics; CI owns required-check policy; each host owner owns native qualification.
These are role assignments, not claims that a person has accepted a schedule.

### TQ-08-M0 — Freeze the claim, baseline and decisions

1. Record the exact candidate and distinguish repository code from deployed code.
   Inventory coordinator identity, clients, host/physical-parent identities,
   engine/runtime digests, state/bulk locations and unresolved claims through
   read-only observations. Unknown hosts remain unknown; do not restart active
   work to complete the inventory.
2. Reconcile TQ-07 D1/D2/D9 with the safety rules above. Preserve the six-plan
   crosswalk and historical evidence. A changed status label is not a policy grant.
3. Before each experiment, freeze its workload, comparison, sample rule, numeric
   budget where applicable and stop condition. A preliminary calibration may
   change a proposed budget only before the acceptance run, with the reason filed.

**Gate:** the next change has one bounded claim, an owner role, independently
checkable evidence and an explicit outcome if the environment or samples are
missing. No broad claim about fleet readiness is permitted from source review.

### TQ-08-M1 — Repair and qualify one correctness boundary at a time

The branch already contains a hard-deadline watchdog change, configuration refresh
between supervisor rounds, conservative cached-evidence/pass counting and explicit
local `bulk_root(state_root())` binding. Their focused fixtures are useful; they
do not qualify unrelated recovery, storage or deployment behavior.

Split remaining TQ-04-R1/R2/R8 and late TQ-07-R1 work into independent candidates:

| Boundary | Required proof before changing it |
| --- | --- |
| Default logging and fixture lifetime | Linux and Windows suites with normal logging enabled, default per-config destinations and bounded drain before temporary roots disappear. Preserve exact byte assertions and protocol stdout. See R0 below. |
| Deadline and ownership | Block the attempt filesystem; lose the client; race cancel/dispatch. The owned deadline path must still act without a foreign kill or premature claim release. Qualify the changed primitive on its native host. |
| Supervisor/configuration recovery | Change eligible hosts while all rows wait; recover the original accepted ID and frozen inputs; reject incompatible coordinator binding. No orphaned or duplicated attempt. |
| Collection, legacy snapshots and reclaim | Establish preset-specific artifact inventory, reader lifetime and verified collection before broad deletion. Preserve old receipts and the shell fallback until replacement compatibility is proved. |

The current local worker can reclaim some finished sources after a terminal
record, before independently verified pool collection. The broader TQ-07-G2
collect-then-reclaim gate therefore remains open. Real disk headroom must be
measured; the `C:`/`F:` split does not authorize deletion of uncertain work.

**Gate:** focused private fault proof first; exact integrated CI second; then a
private canary on one drained affected host. Limited deployment follows that
host's pass, and expansion follows separate host/capability passes. Do not require
an already deployed whole fleet to prove the first canary, or make a console-only
change wait for unrelated hardware programs.

### TQ-08-M2 — Honest event coverage and bounded logging cost

The existing implementation writes best-effort JSONL from instrumented MCP, debug
bridge, pool RPC, placement, supervisor and batch boundaries. Durable requests,
receipts, collections and owned-process proofs remain authoritative.

| Available observation | What it can establish | What it cannot establish |
| --- | --- | --- |
| `mcp.call.started` inside `_invoke` | Invocation began after queue admission, with measured queue-wait metadata | Every accepted/queued request; an admission event is not currently emitted |
| `mcp.call.finished` | Handler completion and its local duration/result | Client received the reply; emission occurs before reply publication |
| RPC ID plus server instance and custom `span_id` | Local correlation where context is propagated | W3C/OTel trace conformance or an unbroken subprocess/remote trace |
| Pool RPC and durable request/job references | Known destination and supported causal links | Arbitrary network traffic, payload contents or every destination in the system |
| Retained event file and optional loss marker | Some history and some detected loss | Writer liveness, complete history, or absence of loss after abrupt death |
| Wall-clock timestamps and local sequence | Display order and per-emitter metadata | A total causal order across processes or unsynchronized hosts |

Current `span_id` is a custom 32-hex identifier; do not export it as a standard
16-hex span ID. Prefer a documented mapping or a versioned future schema when
actual interoperability is needed. Explicit parent/request links matter more than
inventing a total order. Keep source-event time distinct from observation time.

Each process has a bounded 512-record queue. Writers sharing a directory serialize
a spool of four files of up to 4 MiB each. The viewer reads at most 512 KiB from
each file and retains at most 1,000 events, so visible history can be much shorter
than stored history. These are byte/count bounds, **not a minimum retention time**.
Measure the oldest available record and bytes/events per second for a named
workload before promising a horizon; a long call's start may have rotated away.

A final dropped write or abrupt exit may leave no marker. Default completeness is
**unknown**, with known gaps shown when evidence exists. Current dropped/error
counters are process-wide even when one writer routes to multiple directories;
per-directory attribution needs R1. File readability is not a health heartbeat.
Avoid a second durable authority merely to certify optional diagnostic logs.

Pattern redaction reduces exposure but does not guarantee that paths, internal
host names or unrecognized secrets are removed. Classify fields before persistence
or export: allowed operational identity/destination; transformed sensitive values;
forbidden credentials, owner capabilities and raw payloads. Verify representative
secrets and benign values. POSIX modes do not prove Windows ACL isolation.

**Gate:** R1 and R2 below pass for the claimed configuration, MCP stdout remains
protocol-only, and disk/queue/shutdown failure cannot change the authoritative
result. A daemon writer avoids synchronous disk I/O; redaction, hashing,
serialization and locks still cost foreground time. In the current MCP path,
argument summarization and response parsing also run with logging disabled:
on/off timing alone measures only the marginal enabled cost. R2 must measure
total instrumentation cost with an equivalent uninstrumented control as well.
Do not claim logging is free or never blocks. Shutdown may use an explicit bounded
drain outside execution-critical paths. Preserve required failure evidence
separately; this stream has no fsync/power-loss durability guarantee.

### TQ-08-M3 — Qualify the graphical console as an operator tool

The current viewer is read-only and loopback-only, with fixed routes, host/origin
checks, bounded background snapshots and clearly labelled demonstration data.
It makes no fleet probes and owns no execution locks. Its metrics and traffic view
are a view of the supported observations, not a packet capture or scheduler.

The intended first release must let an operator find the original request,
identify its actual or unresolved destination, explain waiting/failure, locate
receipts/logs and follow the existing safe recovery path. Verify three private
walkthroughs against the CLI/status baseline: a waiting request, a lost reply
with an accepted original ID, and incomplete/rotated evidence. Record time,
incorrect conclusions and calls needed. A pretty graph alone does not close this
gate. No console action may retry, cancel or delete work in this release.

Two source findings remain open: future-dated fleet observations are currently
clamped to age zero, and the p95 card covers retained completed MCP handlers,
without a full cohort explanation. R3 must prove conservative clock-skew/freshness
handling and explicit sample/window labels before those displays are trusted.
A future timestamp must not imply fresh idle capacity. Handler p95 cannot serve
as end-to-end test latency or omit unfinished calls from a fleet SLI silently.

**Trust boundary:** this release assumes a trusted local OS account and local
processes. Loopback and browser-origin controls do not authenticate another local
user/process that can connect without an Origin header. If local-user isolation
is required, add and test explicit authentication/OS isolation before release to
that environment. Network exposure, proxying and multi-user hosting are outside
the first release. Python's HTTP server is used only within this bounded local
scope; no production-hosting or full security qualification is claimed.

**Gate:** R3 and the three operator walkthroughs pass; visually inspect 1920×1080
first, keyboard navigation, error/empty states, long work and multiple instances.
Confirm no mutation/probe occurs while reading, stale snapshots remain visibly
stale, and the CLI still works when the viewer stops. Browser visual review was
blocked in the initial work; HTTP fixtures do not close it.

### TQ-08-M4 — Explainable agent and host workflow

Continue TQ-05-F1/F2, TQ-07-B/D and late R2 only as separate bounded changes:
typed waits/failures, requirement validation before snapshot work, identity and
freshness, reviewed routing and original-ID recovery. Expand routing only with
OS/workload evidence. Proposed `sim_test_plan`, `sim_test_cancel`, full `needs`,
enrollment and automatic deployment are not existing APIs merely because a plan
names them. Drift rollout needs a drained host, committed bytes, identity check,
a passing canary and a compatible rollback; never replace a live owner's runtime.

**Gate:** each claimed state has a source, age and action; unsupported requirements
fail before expensive preparation; existing clients/receipts remain compatible;
newly eligible hosts can serve waiting work without replacing an accepted attempt.

### TQ-08-M5 — Optimize only a demonstrated bottleneck

Capacity changes require relevant TQ-04-R4/R5 ownership and physical-resource
proofs. TQ-04-R6 and TQ-07-C/E/F then address measured contention, fair admission,
verified source-cache reuse, preparation and per-class capacity. A new ledger is
conditional: first show the receipts/observations cannot meet correctness or
measured load requirements. TQ-07-H3 may report from those existing sources;
ledger-specific gates apply only if a ledger is introduced.

**Gate:** use R4/R5 and one reserved physical host with pinned source, engine,
driver and explicit source/import-cache states. Report failures, unresolved work,
counts and distributions as well as successes. No competing preparation,
collection or user workload may contaminate a claimed performance comparison.
Use a separate control or matched alternating runs where safe. PRIMIS GPU, Mac
GUI/native and Windows Job Object claims retain their respective native gates.
Do not infer throughput gains from more configured slots.

### TQ-08-M6 — Close only the demonstrated scope

Run TQ-04-R7/R9 and applicable TQ-07-H gates for each changed capability. Record
Windows, Linux, ANGEL, ANGELA_AIR and PRIMIS outcomes separately when in scope;
headless/container evidence does not qualify desktop/GPU behavior. Stop expansion
on a failed safety invariant. Missing hosts are BLOCKED, not passed by exclusion.

TQ-07's seven consecutive days of organic use and two-week storage observation are
minimum windows, not sufficient sample sizes. Predeclare sample rules; if traffic
is insufficient at the campaign's deadline, report INCONCLUSIVE and retain the
open gate. Synthetic tests remain a separate cohort. Legitimate quarantines may
outlive any service objective; diagnose/escalate them without releasing capacity.
Fold only completed operating instructions into the existing guide and retain
useful dated evidence and unresolved original step IDs.

## Measurement contract

An SLI is defined before its query. Every report states its authority, candidate,
cohort, start/end events, denominator, observation window, missing/censored cases,
clock basis and sample count. The following changes to reporting are planned;
the current `fleet_report.py` is historical analysis, not a qualified acceptance
oracle. In particular, it classifies transfers shorter than 60 seconds as reuse:
a faster cold upload therefore changes category without becoming a cache hit.

| Measure | Definition and treatment of unknowns | Initial target or decision |
| --- | --- | --- |
| End-to-end checked request | Accepted original request to its verified checked result/collection being available at the authority; include preparation, admission, import, execution and collection. A valid assertion failure is completed checked work, with its FAILED verdict preserved. Infrastructure rejection/expiry, missing evidence and unresolved work are not completed checks. Count all eligible accepted requests; rejected inputs are separate. Apply the threshold/unknown rule below. | Preserve TQ-07's staged warm short-check targets (first p50 ≤60 s; later p50 ≤30 s, p90 ≤90 s) as hypotheses until the full eligible cohort can support them. |
| Placement with available capacity | First recorded eligible-capacity observation after acceptance to dispatch decision, using one clock/defined observation uncertainty. Eligibility includes physical reservations and workload/OS rules. | TQ-07 p50 ≤5 s, p90 ≤30 s remains a target. Missing eligibility timestamps make this metric unknown, not retrospectively reconstructed. |
| Source transfer and cache | Use actual transfer kind, verified manifest/cache identity and bytes sent. Record source-cache state separately from Godot import/engine-cache state. | Never infer warm/cold from duration; zero bytes alone does not prove warm import. Old untyped records remain UNKNOWN. |
| Terminal reliability | Typed verified outcomes over all accepted original requests, plus pending-age distribution, missing evidence and unresolved ownership counts. Preserve assertion failures as test failures. | No silent exclusion of failures/timeouts; report counts with rates. No target permits a false pass or release of an uncertain claim. |
| Quarantine response | Time from detecting missing ownership proof to recorded diagnosis, missing proof, safe next action and escalation. Track unresolved age separately. | A proposed 15-minute diagnosis/escalation objective; never a 15-minute expiry. Weekly uncertainty incidence triggers investigation, not forced resolution. |
| Console handler duration | Completed retained `mcp.call.finished` durations, labelled by method/outcome with sample count and retained window; queue wait separate. | Diagnostic sample only. No fleet latency or delivered-reply claim. Current card needs R3. |
| Logging/observer cost | Equivalent uninstrumented control versus full instrumentation measures total cost; logging on/off measures marginal enabled cost separately. Include external call timing, producer work, critical sections, p95/p99/max, memory/queue pressure and disk faults. | Proposed R2 p95 budget below, fixed before acceptance. It is not a bound on all tail stalls; any ownership/deadline disturbance fails independently. |

Freeze eligibility, source/import-cache state and outcome policy before a
campaign. For each time target `t`, retain **all N eligible accepted original
requests** in the declared cohort. Count `S` with verified checked results
available within `t`, `F` known not to meet it (including infrastructure failures
and work observed past `t` without a valid result), and `U` with genuinely
insufficient follow-up or observation proof. A legitimate assertion failure with
valid checked evidence may count in S; preserve its FAILED verdict. Missing
observations are not successes, and an open request observed beyond the deadline
is a known miss, not conveniently censored away.

The observed fraction meeting the target is bounded by `S/N` and `(S+U)/N`.
For the proposed p50 target require the lower bound to reach 50%; for p90 require
90%. If the upper bound is below the threshold, FAIL; if the threshold lies
between bounds, INCONCLUSIVE. A fast completed subset or quick infrastructure
failure cannot make the full-cohort latency gate pass. Report N/S/F/U, typed
outcomes, follow-up counts and sample uncertainty. This rule qualifies the
observed cohort; it does not by itself prove a population-level service guarantee.

As initial sampling floors, propose 30 eligible observations for the p50
comparison and 100 for p90 per declared cohort, in addition to the bounds above.
Completed-only percentiles may be shown descriptively with their subset count,
but never close the gate. These are engineering starting points, not statistical
proof or values prescribed by SRE. Start with one named lane; do not pool
heterogeneous hosts to manufacture sample size. Set a 21-day maximum observation
campaign; insufficient organic traffic/follow-up then yields INCONCLUSIVE rather
than extending forever or changing the cohort.

## Research experiments and stop conditions

These are bounded work packages with outcomes that can disprove the proposal.
R0 is the immediate repair/verification task; the others remain open unless the
[dated review](../research/testqueue/2026-11-29-master-plan-review.md) supplies results.
Numeric budgets below are proposed for initial qualification, not measured limits.

| ID / owner | Smallest useful experiment and recorded evidence | Pass, failure and stop rule |
| --- | --- | --- |
| R0 / TQ + CI | Reproduce cleanup before a queued writer finishes; verify bounded drain and exact bytes. Run exact-candidate Linux/Windows discovery with logging on and normal per-config destinations. Keep original assertions and identify skips. | No cleanup race, no protocol/byte regression. Any failing required suite blocks this gate; a blocked platform remains BLOCKED. Do not disable logs, ignore cleanup errors or rerun until a lucky pass. |
| R1 / TQ observability | Two independent config/log directories in one process; fail only A, write B, saturate queue, terminate after a last dropped event, rotate during a long call and restart reader/writer. Record retained ranges, instance/sequence and receipts. | No cross-directory certainty claim; known loss attributed correctly and otherwise coverage unknown. No promise that every loss has a final marker. Retention horizon either measured for this workload or explicitly unqualified. |
| R2 / TQ + PT1h-R11 | 1,000 calls per condition with three equivalent controls: full instrumentation, logging disabled, and an otherwise equivalent instrumentation-bypassed candidate in a disposable harness. Check output/exception/protocol equivalence. Use external timing, 1 and 4 producers, typical/max accepted metadata and healthy/slow/unwritable disk. Record producer/tool p95, p99/max, critical-section time, queue high-water/drop counts. | Proposed total extra tool p95 ≤max(2 ms, 5% of uninstrumented control), bounded memory, unchanged authority results. Report enabled-versus-disabled cost separately; if total cost cannot be isolated, it is unknown. Freeze hardware/workload/budget; any ownership/deadline disturbance fails independently. A p95 pass is not a universal stall bound. |
| R3 / PT1h-R11 | Private observer fixtures with future/stale clocks, missing starts/finishes, incomplete receipts, rotation and unreachable authority; local-origin and no-Origin requests; then three operator walkthroughs and 1080p visual review. | No false freshness/pass/delivery claim; explicit diagnostic cohort/window; trusted-local-user scope is stated. Each walkthrough reaches the correct original ID, destination/unknown reason, safe next action and evidence without a duplicate submission. Record timing/errors against CLI; no adoption/speed claim without improvement. |
| R4 / TQ reporting | Hand-labelled receipts covering a fast cold upload, slow verified reuse, zero-byte transfer with cold import, valid assertion failure, quick infrastructure failure, 100 timely results plus 900 open requests, missing eligibility time and insufficient follow-up. Reconcile generated measures against independent enumeration. | Correct typed cohorts, N/S/F/U bounds and all accepted requests accounted for. The fast subset and quick infrastructure failures cannot pass the whole-cohort gate. Unknowns remain unknown; current duration-based reporting cannot accept performance work. |
| R5 / TQ + affected host owner | One drained host and one changed ownership/resource capability; run its private candidate fault matrix and rollback; compare a matched workload/control before expanding. | Zero duplicate execution, foreign kill, premature release, stale launch, over-admission or false pass in the applicable cases. Any such observation stops new admissions/expansion immediately; missing coverage is PARTIAL/BLOCKED. |
| R6 / TQ + affected host owner | Limited organic cohort with predeclared counts/window and daily provenance; two-week storage observation only for changes that claim it. Record host availability, competing load and retained evidence. | Meet the applicable target, full-cohort bounds and sample rules without hidden exclusions. Deadline without sufficient samples/follow-up is INCONCLUSIVE. Close only named qualified steps, not all six plans. |

A new logging framework, collector, metrics database or central ledger requires a
separate measured need and comparison with the existing bounded design. Python's
queue/listener primitives are candidates for reuse; an unlocked rotating file
handler is not a safe substitute for a multi-process spool. OTel-compatible field
mapping can precede any SDK/collector. Do not turn this review into an automatic
platform migration.

## Rollout and rollback

1. Freeze candidate and private fixture authority; run R0 and the relevant smaller
   tests. Preserve a consistent supported backup of authority records and their
   references. Do not copy a live database casually.
2. Qualify observer semantics/cost separately through R1–R3. Enable only on a
   trusted local account within the verified scope. The console may be disabled
   independently; `OPENRC_MCP_LOGGING=0` is an operational rollback, never a way to
   pass logging tests. Record that coverage stopped.
3. For ownership/storage/runtime changes, drain **one** affected host, preserve
   runtimes needed by existing attempts, run R5, then allow limited ordinary work.
   Expand only after that host/capability passes. Observers need no full-fleet
   rollout to be useful, and canary deployment is part of qualification.
4. The TQ lead and affected host owner stop expansion/new admissions on any safety
   violation above or a predeclared R2/performance-budget failure. Healthy original
   owners may finish; uncertain claims stay quarantined. Disable only the affected
   optional observer when that is sufficient. Preserve incident evidence.
5. Keep CLI/MCP recovery available. Never roll a live authority back by loading an
   incompatible binary or overwriting it with an old database. Record exact
   versions, proof, missing evidence and whether rollback is safe; otherwise stop
   and retain ownership rather than improvising a destructive rollback.

## Primary references

External references inform these choices; none verifies OpenRC's implementation.
The [critical review](../research/testqueue/2026-11-29-master-plan-review.md) maps
individual sources to the criticism and resulting decision.

- [MCP stdio transport, 2025-11-25](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports): protocol-only stdout. Its HTTP rules do not make this separate console an MCP HTTP endpoint.
- [OpenTelemetry log data model](https://opentelemetry.io/docs/specs/otel/logs/data-model/) and [W3C Trace Context](https://www.w3.org/TR/trace-context/): timestamp/correlation semantics; no unearned conformance claim.
- [OpenTelemetry performance and blocking](https://opentelemetry.io/docs/specs/otel/performance/): bounded resource use, loss/blocking tradeoffs and explicit flush behavior.
- [Google SRE: implementing SLOs](https://sre.google/workbook/implementing-slos/), [alerting with low traffic](https://sre.google/workbook/alerting-on-slos/) and [canarying releases](https://sre.google/workbook/canarying-releases/): define the measured user outcome and comparable cohorts before targets.
- [Python 3.12 logging cookbook](https://docs.python.org/3.12/howto/logging-cookbook.html), [file descriptors](https://docs.python.org/3.12/library/os.html) and [HTTP server](https://docs.python.org/3.12/library/http.server.html): concurrency, binary I/O and bounded server scope.
- [OWASP logging guidance](https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html): field handling, access boundaries and failure-path verification.
- [SQLite WAL](https://www.sqlite.org/wal.html): preserve the single-host database boundary and supported backup procedures.
