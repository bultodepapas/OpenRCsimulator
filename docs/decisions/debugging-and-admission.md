# Debugging and shared-host admission

Scope: consequential choices and trade-offs for debugging and shared-host admission. [Decision index](../DECISIONS.md) · [Current roadmap](../../ROADMAP.md). Dated evidence retains its original scope; the linked guides own current operation.

## Use the debug bridge and engine diagnostics for agent work

**PT1h-R7/R8.** The opt-in debug-only loopback bridge provides stable state/input/UI operations, invalid-line rejection and main-thread scene mutation. The launcher issues a per-session token; a manually enabled bridge checks a token when configured. Engine profiling and compiler diagnostics avoid implementing another debugger protocol or depending on a stale language parser. The bridge is not exact replay authority; flight logs retain that role. PT1h-R9 attributes GPU cost by elimination (interleaved A-B-A ablation with Godot's measured render times) instead of a GPU capture tool, and rewinds through the existing session checkpoint boundary, handing input back to the pilot by default. PT1h-R10 draws flight-model gizmos with the repository's `ImmediateMesh` overlay pattern instead of a native debug-draw addon, and carries bug reports as the session's own checkpoint JSON (BugIt/BugItGo). PT1h-R11 gives agents an accessibility-style snapshot with per-control refs and field names, one `choose` verb and validated `setup`, and exposes them through a standard-library stdio MCP server instead of an SDK dependency. [Design choice](../../tools/debug/README.md#choice-of-design), [limits](../../tools/debug/README.md#how-it-works-and-limits), [tool index](../tools/README.md).

## Preserve stutter evidence before extending attribution

**PT1h-R15 / S0, 2026-11-19; planning direction.** Extend the existing bounded
callback recorder and client exporter. Preserve its live detector policy and
metric formulas; collect one owned incident with explicit lead-up/recovery and
coverage before adding continuous streaming or native instrumentation. Periodic
engine maxima, last-read GPU values and physics catch-up are contextual evidence,
not automatic CPU/GPU cause labels. Keep runtime identity separate from client
checkout identity, and retain independent clock domains until measured alignment
is available. GOD TEST owns campaign comparisons; platform profilers remain optional.
The [24 investigations](../research/release-readiness/PT1h-R15/research-2026-11-19.md)
justify this sequence and its deferred alternatives. The [active plan](../plans/stutter-diagnostics.md)
owns pending S1–S7 work. This decision adds no runtime feature or performance qualification.

**PT1h-R15-S3a, 2026-11-19; offline implementation.** Extend existing debug captures
and GOD TEST phase reports with observed slow episodes/time, without another recorder
or runtime instrumentation. Preserve original debug flags and mark disagreement;
window-edge episodes have unknown boundaries. GOD TEST reduces verified phase
samples and cannot substitute zero for a missing measurement. The three capture
formats retain their different thresholds, completion rules and clocks; future
attachment adapters must preserve originals and prove any joins. The
[tool integration evidence](../research/release-readiness/PT1h-R15/tools-integration-2026-11-19.md)
records the eight follow-up investigations and software-only verification.

**GOD-12-R1 / GOD-13-R1, 2026-11-20; source/debug campaign.** The three-aircraft
runway/menu tour reuses GOD TEST, the continuous frame watcher and the existing
process sampler. A position-based lap receipt establishes the flown circuit;
heading rotation alone does not. Passive device-wide GPU observations extend
capability reporting without claiming per-frame attribution or automatic rendering
device identification. Completion, raw-data integrity, monitoring availability and
performance screening remain separate. Resume preserves every planned slot and
requires the same retained source, engine, observers and host/boot identity.
macOS uses a verified private launch copy whose sole project change is a unique
application name, because its user-data path cannot use the Linux profile redirect.
Startup refuses an explicitly requested benchmark before normal profile access
when that isolation cannot be established. The [operating contract](../../tools/godtest/PERFORMANCE_TOUR.md)
owns commands and capabilities; the [GOD TEST ledger](../plans/god-test.md#13-execution-steps-and-evidence-ledger)
keeps real-hardware qualification open.

**GOD-12-R2, 2026-11-20; planned scenic/crash sequence.** The next three-aircraft
tour starts on the runway, climbs low, turns right past the club scenery and rural
house, completes the declared circuit count, then performs a horizontal roll and
an intentional terminal aircraft impact. Home and Pause navigation exercise panel
responsiveness without changing settings; aircraft-preview selection is the explicit
exception inside the isolated profile. Preserve impact, aftermath and accident-report
observations before returning Home. Expected aircraft accident, application completion
and performance remain separate outcomes; an app failure cannot satisfy the crash
phase. All three aircraft need admitted takeoff/roll profiles. This changes the
planned workload, not the implemented V1 command or its historical evidence; the
[revised GOD TEST contract](../plans/god-test.md#4a-planned-scenic-and-crash-tour) owns
route details and acceptance work.

**GOD-12-R3 / GOD-13-R2, 2026-11-20; independent audit.** Requested rendered
coverage must fail closed when drawing proof is missing; it cannot be downgraded
to successful headless execution. Independent coverage receipts, per-action settings
invariants and a terminal report bound to the accepted impact are required for the
revised tour. Preserve clock/monitoring uncertainty, sampled-device association,
failed attempts and absolute targets separately from collection success. Qualification
requires a resolved profile, admitted full-campaign resources and observer/host
evidence; documentation cannot close unimplemented guards. The
[source audit](../research/god-test/2026-11-20-plan-audit.md) records counterexamples;
the [GOD TEST plan](../plans/god-test.md) owns corrections and remaining acceptance.

**GOD-12-R2f/g / GOD-13-R2, 2026-11-21; implemented measurement foundation.**
Rebuild acceptance from raw observations and the owning runner's independent
timestamps, rather than treating summary labels as proof. An original graphics
request cannot become a successful headless run. Legacy evidence without newly
required owner receipts remains readable but cannot regain complete monitoring.
Local simulation pace uses verified ticks and supported fixed windows; omitted
tails remain inconclusive rather than receiving a positive target. Automatic
managed submission reserves the full expanded roster, while an execution lease
is explicitly not an end-to-end completion guarantee. This is intentionally
conservative: unresolved coverage preserves useful observations and blocks the
stronger claim. The [implementation evidence](../research/god-test/2026-11-21-measurement-hardening.md)
owns exact checks and limits; target-hardware and scenic/crash acceptance remain
with the existing plan. Revisit support thresholds only through a versioned,
predeclared protocol, not after seeing a candidate's results.

**PT1h-R15-S1a/S2a, 2026-11-19; automatic session watch.** Replace the planned
one-shot collector and two-snapshot union with a bounded multi-incident client
watch. It reads every new row through cheap passive `since`/`lean` polls guarded by
epoch and launch identity, and evaluates triggers on raw intervals client-side,
because bridge budget flags cannot see drops above the target and changing the
target resets other clients. Incidents keep the client rows plus one capped v1
snapshot; a full-ring fetch costs about 51 ms on the game thread and would cause
the stall it reports. A freeze is a main-thread poll unanswered while the network
thread's `ping` answers. Statistics stay per epoch segment and route.
[Evidence and audit](../research/release-readiness/PT1h-R15/watch-2026-11-19.md).

## Keep host admission outside worktrees and retain uncertain claims

**TQ-00/TQ-01, experimental local implementation.** Use one host-local authority,
durable attempts and Windows Job supervision above existing port/capture locks.
Reservations follow verified process-tree teardown. A lost worker retains claims as
UNKNOWN; heartbeat loss and launcher exit never establish cleanup. Owner capabilities
also gate existing CLI/MCP controls. See the [operating contract](../../tools/testqueue/README.md).

The initial combined worker uses Python's SQLite locally to avoid adding an otherwise
unused controller/service/plugin deployment to the developer desktop. This is a
provisional deployment choice, not evidence that existing queues lack these features:
[Jenkins Lockable Resources](https://plugins.jenkins.io/lockable-resources/) supports
remote resource clients and stale leases. Local inventory found Java and a Docker CLI,
but no running Jenkins installation. A live Jenkins contention/restart/disconnect
comparison remains a TQ-00 gate. OpenRC still needs snapshots, ownership and worker
containment with either backend; do not build a generic backend framework meanwhile.
[SQLite WAL](https://www.sqlite.org/wal.html) requires same-host access, so remote
workers must use structured transport rather than share this database.

**TQ-04 resilience direction, 2026-11-15; partial implementation under review.** The
[resilience audit](../research/testqueue/2026-11-15-resilience/README.md) reproduces
avoidable nonlaunch quarantine, dead-scheduler readiness, pre-receipt recovery
gaps and falsely confirmed nonexecution during local replay. The
[repair subplan](../plans/mcp-queue-resilience.md) keeps the existing authority
and proof-based release contract, separates observation/progress deadlines from
explicit owned cancellation, and gates higher concurrency on physical-host and
resource reservations. Repair these failures before expanding the pool; a new
queue backend is not a prerequisite. Independent guardians and remote cancel are
proposed work, not capabilities of the current combined worker.

The [implementation handoff](../research/testqueue/2026-11-15-resilience/implementation.md)
records the candidate repairs and their negative controls. Keep typed nonlaunch
proof, pending journal fences, identity-first recovery and conservative version-2
batch migration. Bounded MCP output delivery may lose replies; it must not block
accepted work or admit new actions after delivery is abandoned. Preserve the
concurrent upstream operator-abandonment exception as explicit incomplete evidence;
automatic recovery must never use it or bypass pending journal fences. Fleet
capacity and native qualification have not changed.

**TQ-04-R8, narrow storage candidate.** Reclaim a redundant successful remote
input copy only after verifying and pinning the original archive and journaling
intent; record storage uncertainty separately from process cleanup. Remove failed
coordinator temporaries only when owned by that invocation. A terminal state or
file age cannot establish nonuse: source trees can hold capture evidence, abandoned
attempts can retain unconfirmed cleanup, and shared archives can have readers.
Broader retention waits for explicit evidence ownership and reader lifetimes in
the [same repair plan](../plans/mcp-queue-resilience.md#storage-cleanup-and-retention-acceptance).

**TQ-04-R8 collection, 2026-11-16; review candidate.** Publish isolated, immutable
evidence generations bound to the original request and finished status, with an
explicit collection format and verified reuse. An interrupted copy must not
overwrite the files behind an earlier passing report. Reobserve/recollect older
unverified batch results under the same execution identity and preserve their
history. Local control files are excluded, diagnostic-only results cannot pass,
and collection does not grant authority to delete a workspace. The selected
checked-evidence contract is intentionally narrower than a complete per-preset
artifact inventory; broaden retention only after the ownership, reader-lifetime
and native durability gates in the [handoff](../research/testqueue/2026-11-15-resilience/implementation.md#16-november-re-audit-of-current-main-and-the-review-branch).

**TQ-04-R8 / TQ-05-F0.7, reproducible remote inputs, 2026-11-25.** A remote checked job
that finished with confirmed cleanup may lose, after the coordinator re-verifies its
collected evidence, only bytes it can regenerate: archive copies, Godot's import
cache, Python bytecode and source files whose size and SHA-256 match the job's own
verified inventory. Files the run wrote or changed stay as reported residue, which
answers the capture-evidence concern above; `UNKNOWN`, unconfirmed and
operator-reconciled jobs are never touched. Placement may run this, time-bounded, for
a host it refuses for disk; a remote `run` refused `BUSY` meanwhile wrote no job and
is deferred under the same ID. Retained failures
had filled the Linux host (24 of 25 GB) while rows waited on disk for hours. Local
`retention.py` already removes whole failed checked sources (TQ-05-F0.1).

**TQ-04-R1, explicit local refusals, 2026-11-25.** An explicit refusal from the
local authority is settled by that authority's durable submission tombstone after
`recover` shows no acceptance; it is not inferred from the reply. Transport
failures stay uncertain, and a refused replay waits ten minutes so a late original
can still be found. A transient error reply therefore ends the row `REJECTED`
(relaunch) rather than reserving the host. An acceptance landing between `recover`
and `cancel_submission` is canceled, never duplicated; an atomic tombstone-if-absent
operation would remove that window. Checked submissions no longer require the frozen
worktree to exist; history presets still do.
