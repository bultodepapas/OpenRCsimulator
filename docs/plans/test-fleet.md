# Test fleet plan

Owner: **TQ shared-host test admission** (TQ-00…07). This plan replaces five
earlier ones: orchestration (TQ-00…03), queue resilience (TQ-04), agent-first
fleet (TQ-05), PRIMIS host (TQ-06) and fleet autopilot (TQ-07).

- **How to use it:** [queue guide](../../tools/testqueue/README.md) ·
  [choose a host](../tools/test-hosts.md) · [PRIMIS](../tools/primis-testlab.md) ·
  [Macs](../tools/macos-m1.md) · [Linux SSH](../tools/linux-ssh.md)
- **What it is for:** an agent states what a check needs, makes one call and gets a
  verified result. The fleet places the work, survives lost hosts and always ends
  the request with a clear outcome.

**Status.** The queue, multi-host pool, MCP tools, watchdog, content-addressed
transfer, storage retention and PRIMIS GPU lane work today. TQ-07 phase R1
(fix) is implemented except the items in [group 1](#remaining-work). R2 (improve)
and R3 (optimize) are open. The last fleet audit is from 28 November 2026, so
measure again before relying on its host states. The
[retired plans](#history-and-sources) keep the full audits in Git history.

## Current design

One coordinator on DEVIL (Windows). Python standard library, local SQLite and SSH.

| Part | Role | Source in `tools/testqueue/` |
| --- | --- | --- |
| MCP and CLI | Accept a request, freeze the source, observe, recover | `pool_mcp.py`, `testctl.py`, `../debug/mcp_server.py` |
| Batch supervisor | One detached process per request; places and collects its rows | `pool_batch.py` |
| Pool | Chooses a host, transfers inputs, keeps one receipt per job | `pool.py`, `pool_policy.py`, `routing.json` |
| Host authority | Final say on admission; owns the process tree | `worker.py` (Windows), `remote_agent.py` (SSH hosts) |
| Collector | Verifies and copies evidence, never re-runs a test | `collection.py` |
| Watchdog | Resumes supervisors, settles receipts, probes hosts, runs retention | `watchdog.py` |

Main limits, checked in source on 22 December 2026:

- Every ordinary pool job is sent as `workload: auto`, which is exclusive
  (`pool.py`). Each remote host runs one job at a time.
- There is no shared scheduler. Supervisors compete for one `dispatch.lock`.
- There is no `sim_test_cancel`, `sim_test_plan`, `sim_test_retry` or `needs`.
- `routing.json` has 19 entries. An unlisted script stays on the caller's OS.
- Only PRIMIS takes rendered pool checks. Performance jobs are refused.
- Placement does not know the owner's [host-use limits](../tools/test-hosts.md)
  for Ángel and Megatrón, so agents must still pin a host. This works against the
  "no host names" goal and has no step of its own yet; settle it with
  TQ-07-B2 labels.

## Remaining work

Work in this order unless a new measurement says otherwise. Each step is one
reviewable change that starts with a failing fixture. Steps that touch receipts,
process ownership or evidence also get an independent challenge. Steps in
parentheses are the same work under an older ID.

### 1. Finish R1: fix

| ID | Work | Done when |
| --- | --- | --- |
| TQ-07-R1.5, A11 | Deploy the current agent to every reachable host, bind each to the coordinator, run a canary. No record of the live rollout was found. | Each host reports `runtime: current`, is bound, and passes one canary; a private configuration gets `FOREIGN_COORDINATOR` |
| TQ-07-R1.8 | Ángel: check its flapping link, mains sleep and Wi-Fi power saving. It is the owner's workstation, so agree changes first. PRIMIS: it was offline on 28 November and used again on 10–11 December; confirm its pool state or drain it with a reason. | No flap in 24 h on Ángel; every host is online or drained |

**Exit gate R1.** After a day of real use: `C:` ≥ 50 GB and `F:` ≥ 30 GB free, no
reserving receipt older than 15 minutes, one coordinator, and every client that
reaches the authority runs its version (the last point now belongs to R2.10).

### 2. R2: improve

| ID | Work | Done when |
| --- | --- | --- |
| TQ-07-R2.1 | **Validate before the snapshot.** The script and runner exist, `project.godot` can be isolated, and each `require` string matches text the script can print. Suggest the script's own summary lines. | Refusal in ≤ 1 s for each case. Two real rows failed because callers required `0 failed` while scripts print `0 failures` and `checks passed` |
| TQ-07-R2.2 (D2) | **Markers from the registry.** `routing.py --suggest-markers`; reviewed entries for the most-run scripts. | Registry covers the scripts behind 80 % of a month's jobs |
| TQ-07-R2.3 (E1, E7; TQ-05-F5.1/F5.2) | **Windows capacity.** Send `workload: functional` when the registry says so. Restart the authority with two headless slots, then canary a third. A rendered session takes only the rendered slot. Reproduce or dismiss the false `external_simulators: true` seen while a rendered attempt runs. | Windows-only rows: placement p90 ≤ 10 min over a week; unclassified checks still run alone |
| TQ-07-R2.4 (C6; TQ-05-F2.2) | **Every wait ends.** Resume an `ERROR` caused by disk or snapshot reserve when space returns. Remove the six-hour stop for causes the keeper can act on. Add an optional `deadline_s`. `NEEDS_OPERATOR` stays only for unproved teardown and names the missing proof. | Replay of past `ERROR` and `NEEDS_OPERATOR` requests ends without a person |
| TQ-07-R2.5 (C7, D5; TQ-05-F5.6) | **Cancel and dry run.** `sim_test_cancel` for queued, leased and running rows. The remote agent only writes a durable request; the job's own supervisor stops it and proves teardown. An unproved cancel reports `CANCEL_REQUESTED` and keeps the slot. `sim_test_plan` shows eligible hosts, the choice, expected times and each exclusion. | Cancel fixtures in every phase and racing dispatch; native cancel on Linux, a Mac and Windows; plan equals real placement when nothing changes |
| TQ-07-R2.6 (G1) | **Disk watermarks.** Below a low mark a host is `DEGRADED: DISK`; reclaim runs to a high mark from the keeper, not from placement. On `angela`, 152 GB is owner work in `~/OpenRC-m1-work`: the owner decides where it goes, and the pool gets a quota. | No host below its low mark for 30 min over a week |
| TQ-07-R2.7 (B4) | **Automatic agent rollout** to one idle host at a time: committed bytes from `main` only, host lock, atomic swap, canary, automatic rollback. Never from another worktree. | `runtime: behind` lasts ≤ 1 h; a failed canary rolls back |
| TQ-07-R2.8 (part of E4d) | Show round trip and flaps per day; `DEGRADED: FLAPPING` for long jobs. | Ángel's 28 November history reproduces the state |
| TQ-07-R2.9 (A3, G5; TQ-05-F2.4) | Settle or retire old requests; compact terminal receipts and remove their lock files once collection and reclaim are recorded. | Lock files exist only for open work (1,409 on 28 November) |
| TQ-07-R2.10 (rest of R1.3) | **One tools version, visibly.** The MCP launcher runs the server and client from `main` and freezes the session's own checkout; `debugctl` accepts the same source. The authority records client protocol and `sim_fleet` names older clients. Refusal stays opt-in, because old trees must remain reproducible. | A worktree session freezes its own tree with current tools; an old client appears within one pass |

**Exit gate R2.** Over seven days no request needs a person for an actionable
cause, at most 1 % of rows fail on a caller error that validation can detect, and
R2.3 holds.

### 3. R3: optimize

| ID | Work | Done when |
| --- | --- | --- |
| TQ-07-R3.1 (E3; TQ-05-F3.1, F0.2) | **Snapshots in a local content store**, same format as the remote store. Capture through a private Git index and object directory with filters off. Re-read every file's size, time and identity until one pass finds no change; otherwise fail typed. List ignored inputs that must travel, such as native libraries, and leave out `node_modules`. | Warm snapshot ≤ 5 s (101 s measured), ≤ 50 MB new bytes per snapshot of one commit (3.2 GB). A continuous writer makes capture fail, never pass |
| TQ-07-R3.2 (E2; TQ-05-F3.4) | **Local import cache** per engine, copy-on-write where supported, instead of copying 2.2 GB of `.godot` into each snapshot. | Cold and warm import timed on DEVIL |
| TQ-07-R3.3 (E5; TQ-05-F3.3) | **One prepared workspace per request and host**, one script at a time, each with its own profile, temp and output. Check the whole tree after each script. Any undeclared change discards the workspace and re-runs every later result in a fresh one. Never hard-link files the engine may write. | Fixtures catch a source write, an added file and a leftover child; ten checks cost their sum plus one warm setup |
| TQ-07-R3.4 (E6, E7; TQ-04-R6) | **Remote slots.** Replace the host-wide lock with an admission lock and per-job locks, with a liveness rule for a dead supervisor. Needs C2. `linux` up to four was the original ceiling, but that host is now for [light checks only](../tools/test-hosts.md); get the owner's agreement or use another host. | Native overlap; one `UNKNOWN` still stops the whole host; cache publication stays consistent |
| TQ-07-R3.5 (C1–C3) | **Ledger and queue**, see [group 4](#4-host-lifecycle-scheduling-and-agent-surface). Build C3 only if measurements after R2 still show rows waiting while a compatible slot is free, or unfair competition. | Phase C proofs |
| TQ-07-R3.6 | Measure a Dev Drive (ReFS block cloning) in a VHDX on `F:`. | Adopt only if clones beat NTFS copies |
| TQ-07-R3.7 (E4d, E10; TQ-05-F2.5) | Path-aware transfer; one collection stream per job. | See E4d and E10 below |

**Exit gate R3.** One warm short check takes p50 ≤ 60 s end to end, against about
4–5 minutes on 28 November. Then the E gate applies: p50 ≤ 30 s over a day.

### 4. Host lifecycle, scheduling and agent surface

These steps follow R2, or run beside R3 when they touch different files.

| ID | Work | Done when |
| --- | --- | --- |
| TQ-07-B1 (rest) | Probe facts still missing: Linux display and lock state, per-volume list. | Schema fixture; native probes on all hosts |
| TQ-07-B2 | One file per host in `hosts.d/` with only what cannot be observed: ID, SSH target, root, labels, slot ceilings, drain flag. Migrate `config.json` once. | Host files can change during a batch without affecting it |
| TQ-07-B3 (rest) | One published fleet snapshot that placement, `sim_fleet` and batches read, including busy state. | Cached reply ≤ 100 ms with its age |
| TQ-07-B5 | Send only fields a host's feature list declares. Verify old-agent reports with a reviewed coordinator-side table; an unknown version collects as diagnostic only. | No `INVALID` and no reserving receipt against the two previous agents |
| TQ-07-B6 | `testctl pool host add/remove`: install runtime and pinned engine, probe, canary, then `ONLINE`; any failure leaves `REJECTED` and changes nothing else. | A fresh Linux VM and macOS account each join in ≤ 15 min during a running batch |
| TQ-07-B7 | Windows as a remote host. Build it only when a second Windows machine will join. | Hosted fixtures and one native enrollment |
| TQ-07-B8 (TQ-04-R5) | Physical-parent identity. Hosts that share a parent share CPU, memory and volume budgets. One machine under two IDs is refused. Record the parent of `linux` (documented as a guest on Megatrón). | Two aliases give one capacity |
| TQ-07-C1 | SQLite ledger (WAL, full sync, local volume): hosts, slots, leases, queue, events. Receipts stay as files and can rebuild it. | Two processes cannot lease one slot; decision ≤ 50 ms with 5,000 receipts |
| TQ-07-C2 (TQ-04-R5) | Leases reserve disk and memory and expire by proof. Only a lease **without** a receipt expires by time. | Two large jobs on a nearly full host: one waits |
| TQ-07-C3 (TQ-05-F2.3, F5.4; TQ-04-R6) | One queue: priority, age, per-owner fair share, bounded aging, longest check first within a request. Waiting exclusive or pinned work reserves its scarce host. | Two owners share fairly; a pinned Mac job is not starved |
| TQ-07-C4 | Move undispatched rows when a host becomes unusable; release the binding after three deferred transfers. | Host drops during upload; the row runs once elsewhere |
| TQ-07-C5 | `HOST_LOST` and the optional second attempt. See [lost hosts](#when-a-host-is-lost). Needs decision D1. | Late agreeing and disagreeing results; non-functional work is never retried |
| TQ-07-C8 (TQ-05-F5.5) | Interactive sessions renew while their MCP server lives and end after an idle timeout (proposed 10 min). Reservations and drains get an owner and an expiry. | A dead client leaves no exclusive claim |
| TQ-07-D1 (rest) | The [`needs`](#requirements-instead-of-places) object. Refuse an unmeetable need before the snapshot. | Refused in < 1 s, naming the nearest host and what it lacks |
| TQ-07-D4 | `select`: lists, patterns and `changed` scripts, sharded over free slots. The 64-job limit becomes a fair per-request limit. After gate C. | 100 short checks finish in ≤ 1.5 × the longest-first lower bound |
| TQ-07-D6 (TQ-05-F1.1) | `sim_fleet` v2: state and cause, free slots, queue depth, expected wait, drift, watermarks and the command that clears a block. | ≤ 3 KB for five hosts; every number has a source |
| TQ-07-D7 (rest; TQ-05-F0.4, F0.5) | Typed cause on every non-pass: `TEST`, `INCOMPLETE_EVIDENCE`, `IMPORT`, `HOST_LOST`, `HOST_TRANSIENT`, `TRANSFER`, `DISK`, `CANCELED`, `UNKNOWN`. `wait_history` exists. | No untyped non-pass in a week |
| TQ-07-D8 | `sim_test_retry` on the same snapshot, infrastructure causes only. After gate C. | A failed test is refused |
| TQ-07-D9 | `testctl` host administration, `fleet events` and a read-only `fleet doctor`. MCP exposes drain and undrain only. | `fleet doctor` names each known wedge and its fix |
| TQ-07-D10 (TQ-05-F1.6) | Update guidance and skills. | A fresh agent runs a portable, a Windows-only and a GPU check correctly |

**Gates.** *B:* an unplugged host is `OFFLINE` and a returned one `ONLINE` within
60 s, and machines join and leave during a batch. *C:* with a free compatible slot,
first placement p50 ≤ 5 s over a day, and a host lost mid-batch costs at most its
grace period. *D:* in a week at most 10 % of jobs pin a host.

### 5. Throughput, hardware lanes and storage

| ID | Work | Done when |
| --- | --- | --- |
| TQ-07-E4b | Fetch cold bytes from the host's own Git mirror, a same-site peer or DEVIL; verify every file. Needs decision D10. | Timed cold start; no unverified file enters a job |
| TQ-07-E4c | Compress only where the route is slower than the compressor. | Kept per route only if faster |
| TQ-07-E4d (TQ-05-F5.3) | Record path class (direct, Internet, relayed), round trip and measured rate; remove the constant. Serialize uploads that share an uplink. Placement also counts time until a slot frees, Mac power state and host flakiness. | Estimate within 25 % for 20 consecutive jobs |
| TQ-07-E7 (TQ-04-R6) | Capacity canaries, one slot at a time, up to the [ceilings](#capacity-ceilings). | Highest count with no failed check, no duration > 25 % worse and no foreground regression |
| TQ-07-E8 (TQ-05-F4.2) | Unmanaged **headless** Godot stops blocking functional slots; rendered keeps blocking exclusive, rendered and performance work. Always reported, never killed or adopted. Needs decision D7. | Fixtures and one native check of each kind |
| TQ-07-E9 (TQ-05-F4.1, F4.3) | Owned dev lane against the live checkout, labelled `UNFROZEN`, never qualifies a batch. Only if agents still start the engine by hand after gate E. | Within 15 % of a direct run; nothing outlives its deadline |
| TQ-07-E10 | One archive per collected job; wake on state change. Low priority. | Finish to verified result p50 ≤ 3 s |
| TQ-07-F1 | RTX 3090 rendered functional lane at 1920×1080: unlocked desktop, adapter checked from the engine log, `vulkan` then `d3d12`. | One native pass; a locked desktop ends typed |
| TQ-07-F2 (TQ-03) | macOS Metal lane in a logged-in, unlocked GUI session; record output, drawable and internal pixels; preserve profiles and calibration. | One native pass; no GUI session, no lane |
| TQ-07-F3 | Performance lane: drain the host, check preconditions (mains, thermal, no foreign engine or load, display), run the existing native tool unchanged. Needs decision D8. | One DEVIL and one Mac run; refused on battery; nothing else ran |
| TQ-07-F4 | GPU classes from probe facts, not labels. | A new adapter is routable without code |
| TQ-07-G2 (rest) | Reclaim `profile` and `temp` after their artifacts are inventoried. | ≤ 10 MB kept per remote pass; failures keep their residue |
| TQ-07-G3 (rest) | Byte budget for incoming archives; sweep leaked compositor directories. | Cache stays in budget across an engine change |
| TQ-07-G4 (rest) | Measure that queue data on `C:` stays in budget. | Two weeks |

**Gates.** *E:* thirteen functional slots enabled or a measured reason for each one
withheld. *F:* a movable check, a 3090 check and a Mac performance run each succeed
from one MCP call. *G:* two weeks with no `INSUFFICIENT_DISK` on a host that held
reclaimable bytes, and no `ENOSPC`.

### 6. PRIMIS

| ID | Work | Done when |
| --- | --- | --- |
| TQ-06-P1.3, P1.4 | Weekly host-side `pct fstrim` timer; 2-hour soak of repeated portable checks. | Both recorded |
| TQ-06-P1.5 | Re-measure warm transfer now that only missing files are sent. | Decision records show the measured rate |
| TQ-06-P2.2 | Reviewed Home → Fly → Home smoke in both renderers. Spike and pooled checks passed; a record of this full route was not found. | Intel adapter lines and reviewed screenshots |
| TQ-06-P2.3 | Record whether the pinned engine crashes in X11 fallback without `DISPLAY`. Explicit `--display-driver wayland` works. | Result given to the [Linux plan](linux-support-distribution.md) |
| TQ-06-P3.1, P3.2 | Disposable Debian 13, Ubuntu 24.04 and Fedora containers for package lifecycle, ABI and GPU launch checks. Never more than one beside `openrc-testlab`. | Create/run/destroy log; evidence filed with DT-LNX as container evidence |
| TQ-06-P4.1 | Fixed scenes and presets for [automatic graphics](automatic-graphics.md). [Tour A/B runs](../research/god-test/2026-12-11-primis-tour-ab.md) exist; check whether they answer this. | Report labelled indicative |
| TQ-06-P5.1, P5.2 | Drain/stop drill; owner decision on autostart after two clean weeks. | Drill run once; decision recorded |

### 7. Proof and long-term resilience

| ID | Work | Done when |
| --- | --- | --- |
| TQ-07-H1 (TQ-05-F5.7) | Scripted fault suite, run on every queue or MCP change. See [fault cases](#fault-cases). | In `tools/testqueue/` and the Windows workflow |
| TQ-07-H2 (TQ-04-R9, TQ-01, TQ-05-F2.1) | Native campaign, one host at a time, including a reboot. On Windows: five independent clients, real simulator exclusion, nested GOD TEST and checked runs, worker crash and cancel, foreign sessions preserved. The host must be free of unmanaged sessions. | Separate dated results per host in `docs/research/testqueue/` |
| TQ-07-H3 (TQ-05-F2.6) | Daily report of the [targets](#targets), kept outside Git, with a seven-day view. | Targets are read from it |
| TQ-07-H4 | When targets hold for seven days, move what is still true into the queue guide and retire this plan. | One guide |
| TQ-04-R1 | Reconcile interrupted submissions with a missing receipt; acceptance cases are in the [23–25 November audit](../research/testqueue/2026-11-23-mcp-reliability.md#recorded-repair-order-and-acceptance). Most of this is implemented; confirm each case. | Original IDs, no duplicate execution, no uncertain claim released |
| TQ-04-R3 | Bound snapshot, transfer and filesystem time in MCP calls; immutable session context; request-scoped cancellation. Simulator actions stay ordered. | Ping, status and stop answer during blocked work |
| TQ-04-R4 | Independent guardians, so a controller restart keeps a healthy job. Highest native risk. C7 covers only owned remote cancel. | Same attempt continues; guardian loss never causes a duplicate |
| TQ-04-R7 | Optional CI-to-pool adapter for trusted `main` work, after R4, R5 and native gates. Public PR code never runs on personal machines. The Windows queue result already feeds the final `ci.yml` gate. | Same admission as MCP; CI cancellation does not erase ownership |
| TQ-04-R8 | Reader leases and full artifact ownership, backup and restore drill, redacted incident bundle, bounded diagnostics, Windows power-loss durability. | [Storage acceptance](#storage-cleanup-and-retention-acceptance) |
| TQ-02 | Composite suite adapters, software capture and automatic benchmark migration. | Per-adapter qualification |
| TQ-01 | Studio stills stay at one capture slot until two real parallel 1080p captures pass. Snapshot creation and unwrapped research launchers remain outside admission. | Native campaign |
| TQ-00 | Compare Jenkins contention, restart and disconnect behavior. The [SQLite choice](../decisions/debugging-and-admission.md#keep-host-admission-outside-worktrees-and-retain-uncertain-claims) is provisional; this blocks nothing. | Comparison recorded or the question closed by the owner |

## Owner decisions

Source comments that say `TQ-07-D4` mean decision D4 (bulk storage), not step D4.

| ID | Question | State and recommendation |
| --- | --- | --- |
| TQ-07 D1 | May a `functional` check on a lost host run again elsewhere? | **Open.** Recommended: yes, functional only, as a new attempt with the original still tracked. Record it in [DECISIONS](../DECISIONS.md) and change the [retry table](#retry-and-cancellation-matrix) together |
| D2, D3 | Settle by tombstone; bind receipts to their destination | Implemented (A2, A1). The destination is host ID, reported machine identity and root |
| D4 | Where do roots live? | **Decided 28 November:** durable records on `C:`, bulk on `F:`; never a network volume |
| D5 | Automatic agent rollout? | **Open.** Recommended: yes, under R2.7's limits. Manual `pool deploy` exists |
| D6 | Slot ceilings | **Open.** Approve as canary ceilings |
| D7 (TQ-05 D3) | Unmanaged headless Godot stops blocking functional slots? | **Open.** Recommended: yes |
| D8 | Exclusive performance reservations through MCP? | **Open.** Recommended: yes, visible and expiring |
| D9 | Close an attempt automatically when its Job Object and gate are both absent on the same boot? | **Open; default no.** Absence is not a witnessed teardown. The worker's Job name would then be journaled before launch (rest of A10) |
| D10 | (a) Read-only deploy key per host? (b) Put the Macs on DEVIL's subnet? | **Open.** (a) Recommended yes. (b) Measure first; it helps only cold transfers |
| TQ-05 D2 | Unfrozen dev lane? | **Open**, see E9 |
| TQ-05 D4 | Reviewed functional allowlist? | **Open.** Recommended: yes, from canary evidence; unknown stays exclusive |
| TQ-06 D0–D3 | Use PRIMIS despite its open stability gate; no upgrade; host-only bridge; restricted jump account | Decided 20 November. See [PRIMIS](#primis-constraints) |
| TQ-06 D4 | Start the container at boot? | **Open.** Not before two clean weeks |

<a id="2-invariants"></a>
## Invariants

These bind every step.

1. **One identity.** An accepted request has one durable ID and fixed inputs. A lost
   reply recovers the original. A retry is a new attempt with a reason, and the
   earlier one is kept.
2. **The host decides.** A plan, score, probe, alias or worktree cannot grant
   capacity. There is one coordinator per fleet.
3. **One grant, one launch.** Cancel, expiry and dispatch go through the same
   serialized state.
4. **Doubt is not proof.** `UNKNOWN`, a stale heartbeat, a missing PID, silence,
   a timeout or an expired lease never proves cleanup.
5. **Release needs proof**: nothing was created, or the process tree was seen to end,
   and no actor can still launch that attempt.
6. **Healthy work is not stopped** because an observer timed out. A hard limit is
   declared with the job and starts an owned, verified stop.
7. **Quarantine is host-wide** until narrower isolation is qualified per platform.
   Other hosts continue.
8. **Performance runs own the whole machine**, including preparation and transfer,
   and compare on the same physical host.
9. **A pass needs its evidence** and confirmed cleanup. Exit code or cached output is
   not enough.
10. **Active work keeps its runtime.** Upgrade only idle or drained hosts.

`abandon` is the one administrative exception. It needs an operator each time and
records unconfirmed cleanup. Automatic recovery never calls it. Foreign Godot
processes are reported, never killed.

## Contracts

### Retry and cancellation matrix

| Situation | Behavior |
| --- | --- |
| Invalid request or impossible host | Refuse before the snapshot; no retry |
| Transient failure proved before dispatch | Same ID, backoff |
| Reply lost, or dispatch may have happened | Reconcile the original ID on the original host. **No other host** unless D1 is approved |
| Input gone after an unclear reply | Recover the accepted identity first; a validation error does not prove nonacceptance |
| Test failed with valid evidence | Keep the failure; an explicit rerun is a new attempt |
| Finished, collection failed | Retry collection only |
| Cancel before dispatch | Durable tombstone; a late submit cannot start |
| Cancel while running | Owner requests; the job's supervisor stops it and reports cleanup; repeat is harmless |
| Client leaves | Observation ends; work continues |
| Supervisor lost | Keep the claim until proof |

### When a host is lost

| Situation | Behavior (C4, C5) |
| --- | --- |
| Not yet dispatched | Place again at once |
| Dispatched, functional | After the grace period: `HOST_LOST`, incomplete evidence, slot still held. With D1, a new attempt runs elsewhere. The first verified finish is the verdict and is never rewritten; a different late result adds `DIVERGENT_ATTEMPT` |
| Dispatched, any other workload | `HOST_LOST`, no second attempt |
| Host returns | Observe its jobs under their original IDs; release only what is proved |
| Host never returns | An operator retires it (`host remove --lost`); attempts end `HOST_RETIRED`, uncertain |

### Host states

`ENROLLING → ONLINE → SUSPECT → OFFLINE → REJOINING → ONLINE`, plus `DEGRADED`
(disk, memory, thermal, drift, clock skew above 60 s), `DRAINING`, `QUARANTINED` and
`RETIRED`. Today only `ONLINE`, `SUSPECT` and `OFFLINE` exist: two misses, checks
capped at 60 s. `DEGRADED` narrows what a host takes and never hides it. An outdated
runtime or wrong engine stops new work but its open jobs stay observable. The agent
should prevent sleep while a job runs.

### Time limits

| Boundary | Value | On expiry |
| --- | --- | --- |
| MCP launch reply / cached status | Target p95 < 1 s / < 250 ms | Same receipt, or a stale view that says so |
| `HOST_LOST` grace after `OFFLINE` | 120 s (proposed) | `HOST_LOST`; slot held |
| Lease without a receipt | 60 s (proposed) | Released |
| Transfer | 30 min; no stall over 60 s (stall limit proposed) | `TRANSFER_DEFERRED` |
| Admission wait on the host | 600 s | Typed expiry with nonlaunch proof (`ADMISSION_EXPIRED` is proposed) |
| Import | 900 s remote, 600 s local | `IMPORT_TIMEOUT` |
| Check | The job's `timeout` | `CHECK_TIMEOUT`, owned teardown |
| Collection | 120 s per try (proposed), capped retries | `COLLECTION_BLOCKED`; never re-executed |
| Recovery | Start within 60 s, publish a reason within 5 min (proposed) | Quarantine continues; time is never proof |

Pass the remaining budget down to nested calls. Report progress (bytes, phases)
separately from liveness. Do not change limits of accepted work.

### Requirements instead of places

Proposed `needs` fields (D1): `os` (list or `portable`; default from the registry,
else the caller's OS), `arch`, `workload` (`functional`, `graphics`, `performance`;
otherwise exclusive), `gpu` (class or `real`), `renderer` and `host`. A person
asserts "portable" or "functional" once in the routing registry. History may suggest
an entry but never adds one. Results always name the host, OS and GPU they used.

### Capacity ceilings

Canary ceilings (D6), not measured capacity. Start from the current count, DEVIL at two.

| Host | Functional | Rendered | Performance |
| --- | --- | --- | --- |
| `windows` | 6; 2 while the owner is active | 1 (RTX 3090) | Exclusive |
| `linux` | 4, subject to the host policy | none | none |
| `primis` | 1 | shared with the same slot | Indicative only |
| `angel`, `angela` | 1 each (8 GB) | 1 with an unlocked GUI session | Exclusive, mains power |

### Storage cleanup and retention acceptance

- Never delete live, unknown or sole evidence. Age or a terminal state alone does not
  prove that nobody reads a file.
- A partial or infrastructure-only collection does not allow deleting the originals.
- Cleanup is journaled, resumable, and tested for crash, permission, full disk, stale
  reference and concurrent reader.
- Reserve the full footprint per physical volume before admission (C2). Reported
  logical bytes are not proof of free space.

### PRIMIS constraints

- CT 405 is an unprivileged container sharing only the render node, with a headless
  Weston session. Xvfb would silently use software rendering, so a job passes only when
  the engine log names the UHD 630.
- The node also runs Home Assistant and a public telemetry receiver, which have
  priority. Its private record blocks guests with unique work while the NVMe/PCIe
  diagnosis is open and blocks load when `MemAvailable` is below 2.5 GiB. The owner
  allowed this container as an exception: stateless, `onboot=0`, no node upgrade.
- **Abort:** any new unsafe shutdown or sharp rise in PCIe errors removes the host
  until the owner reviews it. It never becomes the only host for a required platform.
- The container has Internet egress only, no route to the site LAN, and is reached
  through a restricted jump account. It holds no secrets.
- Results are container evidence on a shared hypervisor, not Linux desktop or 1080p
  performance qualification. Megatrón's separate UHD 630 container is the benchmark
  host for VQ-07h and stays outside the pool.
- Current sizes and watchdog limits are in the
  [host guide](../tools/primis-testlab.md#what-to-expect).

### Rollout and rollback

Drain a host, back up its database with SQLite's own mechanism, migrate, then expand
one host at a time. An old binary must refuse a newer schema; never restore an old
backup over live owners. Stop new admissions and disable the feature on duplicate
execution, an unowned stop, early claim release, a false pass, lost history,
overcommit or harm to the owner's desktop. For speed claims, compare identical
sources at least five times and report cache state and load.

### Fault cases

H1 and H2 cover at least: host offline before and after dispatch, flapping host,
sleeping Mac, full disk during snapshot, journal, log or transfer, agent drift, config
edit, worker, keeper and guardian kill, reboot, reused PID or cloned identity, cancel
race, lost reply, late result, blocked helper resuming after cancel, slow import,
silent healthy test, foreign Godot process, two submitters for one machine, exclusive
work behind functional work, corrupt cache or artifact, and missing CI results.

## Targets

A target is met on seven consecutive days of real use, reported with counts by
`fleet_report.py`.

<a id="11-measured-baseline"></a>

| Measure | 14–19 Nov | Week to 28 Nov | Last 24 h of 28 Nov | Target |
| --- | --- | --- | --- | --- |
| Requests needing a person | 32 % unfinished | 37 % | 7 % (2 of 27) | 0 for actionable causes; at most one a week for unproved teardown |
| Infrastructure share of attempts | 18 % of rows | 17 % | 3.8 % (4 of 105) | ≤ 3 %, all typed |
| Placement per row | not measured | p50 1,142 s, p90 6,148 s | p50 132 s, p90 2,365 s | p50 ≤ 5 s, p90 ≤ 30 s with a free slot |
| Snapshot | p50 30–44 s | p50 122 s | p50 101 s | ≤ 5 s warm |
| Warm input transfer | up to minutes | p50 149 s (`linux`) | 1–6 s | ≤ 5 s; ≤ 15 s on `primis` |
| One short warm check | 156 s p50 | not met | 4–5 min | p50 ≤ 30 s, p90 ≤ 90 s |
| Oldest reserving receipt | — | 264 h | 302 h, later released | 15 min |

In the first window 115 batches held 232 jobs, 37 batches never finished, and most
ran one test. The placement tail on 28 November was Windows. Iteration dominates:
one agent sent 13 single-script requests in 95 minutes and paid about 100 s of
snapshot for each, which is why R2.3 and R3.1 matter most.

## Delivered

Fixtures and behavior are described in the [queue guide](../../tools/testqueue/README.md).
Software fixtures do not replace the native campaign (H2).

| Steps | Outcome |
| --- | --- |
| TQ-01, TQ-02, TQ-03 (base) | Local authority, checked jobs over SSH on Linux and both Macs, verified collection |
| TQ-04-R1, R2, R3, R7, R8 (first slices) | Nonlaunch proof, scheduler health, bounded MCP lanes, Windows CI coverage, immutable collections. [Audit](../research/testqueue/2026-11-15-resilience/README.md) · [evidence](../research/testqueue/2026-11-15-resilience/implementation.md) |
| TQ-05-F0.1, F0.3, F0.6, F1.1–F1.6, F2.1, F2.2 | Retention, deferred transfers, `sim_fleet`, `sim_test_run`, `sim_test_list`, compact status, watchdog and progress rules |
| TQ-05-F0.2, F0.4, F0.5, F2.3, F2.6 (partly) | Snapshot retries, circuit cool-down with one trial, waiting reasons, host lanes, stage timings |
| TQ-05-F0.7, F3.2, F3.4 (remote) | Bulk on `F:`, missing-file transfer, remote import cache |
| TQ-06-P0.1–P0.3, P1.1–P1.3, P2.1, P2.4–P2.7 | PRIMIS enrolled; Vulkan and OpenGL checks pass through MCP on the UHD 630 |
| TQ-07-A0–A9 | Fleet report, destination binding, fences, fair reclaim, truthful counts, remembered slots, separate import budget, agent self-recovery |
| TQ-07-A10 (partly) | Restart recovery; the rest waits for D9 |
| TQ-07-B1, B3, B4, D1, D2, D7, G2–G4 (first parts) | Host description, reachability, drift and `pool deploy`, OS lists, registry seed, wait history, reclaim and bounded caches |
| TQ-07-D3, E4a | Spill to a free listed OS; content-addressed transfer |
| TQ-07-R1.1, R1.2, R1.4–R1.7 | Disks freed, bulk on `F:` (except shell presets from older trees), local reclaim, one-coordinator check, reboot proof, truthful ages |

## History and sources

- [15 November resilience audit](../research/testqueue/2026-11-15-resilience/README.md),
  [runbook](../research/testqueue/2026-11-15-resilience/runbook.md) and
  [verification](../research/testqueue/2026-11-15-resilience/verification.md)
- [23–25 November reliability audit](../research/testqueue/2026-11-23-mcp-reliability.md)
- [14 November Windows audit](https://github.com/bultodepapas/OpenRCsimulator/blob/audit/windows-testqueue-20261114/docs/research/testqueue/2026-11-14-windows-queue-mcp-audit.md)
- [Decisions](../decisions/debugging-and-admission.md#keep-host-admission-outside-worktrees-and-retain-uncertain-claims)
- Full 20 and 28 November audits: `git show 598db79d0:docs/plans/mcp-agent-fleet.md`
  and `git show 598db79d0:docs/plans/test-fleet-autopilot.md`
