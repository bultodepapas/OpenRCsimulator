# Production telemetry audit and repair plan

**Decision, 12 December 2026.** Repair the contract between shipped clients and the installed receiver first. The receiver counted 1,500 accepted batches across 17 UTC days with traffic. The installed schema rejects valid observations from two stock aircraft supported by the v0.5.0 and v0.5.3 clients. The available closed weeks support decisions about collection and reporting quality. They supply insufficient evidence to tune aircraft, change graphics defaults or rank releases by frame cadence.

This is the field assessment for the [TELEM qualification plan](../telemetry.md). It covers the opt-in desktop client, public intake, both Proxmox guests, rollups, private dashboard, companion data sources, monitoring, backups and publication. Local HUD instruments, manual recordings and flight tapes have separate owners. The findings below distinguish the running deployment, the release artifacts and the source candidate.

## What arrived

The 30-date receiver snapshot ended at **2026-12-12 03:06:25 UTC**. The first counted acceptance was on 21 November and the most recent was at **18:26:53 UTC on 11 December**. The private page built at 03:12:18 on 12 December from a 353-second-old receiver snapshot. All times below are UTC unless stated otherwise.

| ISO week | Snapshot dates | Accepted batches | Duplicate acknowledgements | Dates with accepted traffic |
| --- | --- | ---: | ---: | ---: |
| W46 | Nov 13–15 | 0 | 0 | 0 |
| W47 | Nov 16–22, first traffic Nov 21 | 368 | 5 | 2 |
| W48 | Nov 23–29 | 410 | 1 | 4 |
| W49 | Nov 30–Dec 6 | 400 | 0 | 7 |
| W50 | Dec 7–12, last date partial | 322 | 2 | 4 |
| **Observed total** | **30 calendar dates** | **1,500** | **8** | **17** |

The busiest date was 22 November with 278 accepted batches. The outcomes sum to 1,508. The separate forwarding-header counter also totaled 1,508. The stored counters contained zero rejection, rate-limit or storage-failure outcomes. These independent totals cannot pair a forwarding header with a particular outcome or prove the proxy attributed it correctly. The receiver buffers its global counters until flush, and clients can discard events before sending. An end-to-end success percentage would require a denominator this system does not collect. [Receiver counters and limits](../../../services/telemetry/README.md#is-data-arriving-telem-20)

**Batches, events and people.** The November activation receipt counted 90 batches, 155 performance windows, 12 activity summaries and five start events on its first traffic day. Of the 155 windows, 118 qualified for the daily GPU reducer. In December the installed receiver held **67 batches** when inspected. An in-place aggregate confirmed that schema 2 performance windows and activity summaries were reaching production across releases. The 67 are already included in the intake history. Raw expiry prevents rebuilding a three-week event census. Neither a start, a batch nor a rotating token counts a unique player. [Activation receipt](../../research/telemetry/TELEM-AUDIT-2026-11-21/README.md) · [Measurement contract](data-contract.md)

**Rollups and usable results.** All 21 receipt dates from 21 November through 11 December had complete rollup markers, including four with no counted acceptances. The eight earlier dates in the snapshot had no marker. Both conservative daily report families encountered suppression and empty input. Neither yielded a ready daily table. Private configuration summaries did clear the operator floor in some closed weeks. Combining small categories often preserved the floor at the cost of the hardware detail an engineer would need. Explicitly allowlisted tags can also appear in a coverage grid on dates with no observations. [Daily reducer](../../../services/telemetry/openrc_telemetry/rollup.py) · [Private disclosure rules](data-contract.md#operator-only-insights)

**What we learned from the data.** The system can establish that collection continued across versions, identify a contract that drifted, detect a stale external source and flag frame pacing as a variable to control during replay. The closed weeks did not yield a usable field comparison for flight cadence, vehicle use, evaluator performance or error incidence. Suppressed error rows cannot support a claim of zero errors. Keep the floor at 20, preserve distinct labels for suppressed, empty and missing input, and use a controlled replay for a performance decision. The operator's local appendix retains the period-by-period disclosure inventory, retained event counts and website observations. [Weekly insights](../../../services/telemetry/README.md#weekly-insights-telem-1617)

## How a measurement reaches the dashboard

1. A configured clean release on an ordinary interactive route checks the reviewed locale and the grant for its current notice. English and Spanish are admitted. After grant the observer classifies hardware/settings locally and measures eligible windows and activities. At most 16 events sharing one context go into a batch. Updates to the notice may require a new grant. [Client policy](../../../app/telemetry/telemetry_policy.gd) · [Observer](../../../app/telemetry/telemetry_service.gd)
2. The memory queue holds up to 32 batches or 256 KiB for up to ten minutes. The sender allows one HTTPS request at a time, spaces ordinary attempts, retries eligible failures with the same bytes and drops pending data on exit or revocation. Short flights, offline exits and interrupted slices are systematically underrepresented. [Queue](../../../app/telemetry/telemetry_queue.gd) · [Sender](../../../app/telemetry/telemetry_sender.gd)
3. Tailscale Funnel fronts the loopback receiver in an unprivileged container. Public `GET /healthz` returned 200. The installed receiver checked release admission, had proxy trust enabled and had no suspension configured. Valid batches and deduplication keys share a SQLite transaction. Raw data lives on a separate mount. The 01:30 daily job reduces by UTC receipt day into an ID-free aggregate store. It last finished successfully on 12 December. [Receiver](../../../services/telemetry/README.md)
4. The host snapshots aggregates at :05. A second unprivileged container reads the snapshot through a read-only mount, joins separately timed GitHub and GA4 inputs, and builds the private page at :12. The page returned 200. A monitor on another physical host checks the served result every ten minutes. Weekly issue publication is a separate reviewed operation. The receiver's publication ledger had zero rows at inspection. [Deployment](../../../tools/telemetry/deploy/README.md) · [Publication protocol](publication-protocol.md)

## What the machines and the monitor showed

Both guests were running, each with one vCPU and about 16 days of current uptime. Proxmox month history used 30-minute **AVERAGE** buckets. The numbers below use only populated samples through 12 December 03:00. Peaks are the largest half-hour averages. They cannot resolve a brief memory spike or a time-critical job.

| Guest | CPU samples and first bucket | CPU mean / p95 / peak, % of one vCPU | Memory mean / peak / assigned, MiB | Root disk used / capacity at inspection |
| --- | --- | --- | --- | --- |
| Receiver | 1,059 of 1,440, from Nov 20 01:30 | 0.121 / 0.163 / 1.524 | 61.4 / 84.9 / 384 | 1,003 / 3,952 MiB |
| Dashboard | 1,028 of 1,440, from Nov 20 16:30 | 0.101 / 0.260 / 0.709 | 41.2 / 53.6 / 256 | 967 / 3,952 MiB |

The final seven days had all 336 CPU buckets for both guests. The older series includes missing buckets. The observed load gives no reason to increase the allocations for this traffic level. Establish job-duration and peak-memory evidence on a representative rollup before making a capacity change. At inspection the snapshot's oldest raw row was 45.25 h old, its logical age check passed, the raw WAL file had zero bytes, the raw mount had `backup=0` and the hypervisor listed no receiver snapshots. Current swap use was 17.4 MiB on the receiver and 5.2 MiB on the dashboard. Its contents were not inspected. Stalled-reader, swap, log, snapshot and restored-copy expiry still need qualification. [Retention and logging drill](delivery.md#retention-and-logging-feasibility)

| Operational source | Finding and consequence |
| --- | --- |
| Build and monitor | Fresh build, no reported receiver issues, dashboard **degraded**. The independent monitor exited 1 on its 03:20 check. Its unit had no configured `OnFailure` target. Other notification routes may exist. Delivery to a person remains unverified. A continuously degraded page can obscure a new intake emergency. |
| GitHub | Downloads and public community counters were fresh at 00:24. Views, clones, star history and referrals last updated Nov 29 at 14:12, about 12.5 days earlier. The public refresh kept working while the private series aged. The collector uses a rolling traffic window, so recover available days promptly and preserve any uncovered interval. |
| GA4 | Fresh at 03:12 and connected. Seven expected event dimensions were unregistered, affecting six report groups. The key-event list contained only `purchase` and retention showed two months. Site totals and download-request tracking remain useful within their own coverage. Platform, method, source, release, hand-off and named vitals breakdowns need configuration. Dec 9–11 were provisional in the property's Bogotá calendar. [Website analytics plan, WEB-17](../website-analytics.md) |
| Backup | The Dec 12 dashboard GitHub archive reached the independent host at 03:15. The source and destination matched SHA-256 `8e0fd04a472e…` at 1,654,784 bytes, and a read-only SQLite quick check there returned `ok`. This is evidence of a transfer and readable database. A timed restore and dashboard rebuild, aggregate restoration and the raw-data expiry drill remain separate gates. [Backup runbook](../../../tools/telemetry/deploy/README.md#independent-archive-backup) |

## Defects that change the priorities

**1. Release preflight passes incompatible clients.** The installed canonical `check-release` accepted v0.5.3, v0.5.0 and v4.0.2. For v0.5.0 and v0.5.3 we varied only the vehicle ID in an otherwise identical schema-2 performance window and passed the bytes to both validators in memory.

| Stock aircraft in the tagged client | Tagged schema and repository validator | Installed validator, both tags |
| --- | --- | --- |
| `f4u-corsair-250` (control) | Accepted | Accepted |
| `extra-300-electric` | Accepted | Refused, `schema` |
| `guaro3d-twin-porter` | Accepted | Refused, `schema` |

The installed batch schema SHA-256 begins `7ceba13799b8`. Tagged v0.5.3 and the source under review use `0bdbfc59b052`. A validation refusal produces 422 for the whole batch and the client drops it. v0.5.0 traffic reached the receiver. The available evidence cannot establish whether either aircraft was flown or how many real observations were lost. [Shipped contract](https://github.com/bultodepapas/OpenRCsimulator/blob/v0.5.3/research/telemetry/contracts/batch.schema.json) · [Receiver preflight](../../../services/telemetry/openrc_telemetry/cli.py) · [Client response handling](../../../app/telemetry/telemetry_queue.gd)

The deployed receiver directory was `audit-5a0e1a2cc1fe` and the dashboard was `platform-lines-370629f93b66`. After normalizing line endings, the installed reducer matched the file at `192e77ee43`, before the integral-number repair. The installed publisher matched `2207722027`, before the durable-claim repair, and the dashboard matched `61780739ea`, before receiver-warning propagation. These specific November fixes still need deployment. [Repair inventory and qualification limits](../../research/telemetry/TELEM-AUDIT-2026-11-22/scope-and-remediation.md)

The release manifest identifies three v0.5.3 ZIPs from `b1f094e3f178`. The export job had all three telemetry settings. This audit did not inspect the configuration inside those final archives. The v0.5.3 publication at 23:43:47 on 11 December followed the **last** counted batch. The GitHub archive saw 12 cumulative package downloads at 00:24. That early observation provides no denominator for estimating adoption or delivery failure. v4.0.2 predates the return to v0.5.0 numbering, so order this history by publication date. [Release manifest](https://github.com/bultodepapas/OpenRCsimulator/releases/download/v0.5.3/release-manifest.json) · [Export job](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48850050435/job/150336755526) · [Release-number correction](../../releases/v0.5.0.md)

**2. The dashboard hides a valid lower bound. Confirmed with the installed reader and its saved input.** The Players headline returned no value although the snapshot contained disclosed configuration tables. `latest_week_players` examines only `mix_os`. Other eligible tables can clear the floor while that one is absent. The existing disclosure repair already handles overlap by taking conservative maxima. Summing categories to fill the tile would reintroduce the earlier error. [Dashboard reader](../../../tools/telemetry/dashboard.py) · [Prior disclosure correction](../../research/telemetry/TELEM-AUDIT-2026-11-21/README.md#findings-and-corrections)

**3. A valid count can describe the wrong context. Source-confirmed.** AppRoot reads the flight registry for ground driving, which has its own device selection. Performance windows retain their observation context, activity summaries take context at closure, and error counters can inherit a pending batch's context. Counts are unsuitable for claims about controller use throughout an activity. GPU time is unmeasured, VSync and FPS caps limit cadence, and gaps over five seconds are counted outside the histogram. Activity summaries and error occurrences have different exposure. [AppRoot](../../../app/app_root.gd) · [Ground controller](../../../app/vehicles/ground/ground_scene.gd) · [Data contract](data-contract.md)

**4. A failed revocation can survive a restart as an old grant.** Turning collection off stops the active sender. If the client can neither remove nor overwrite the old grant, a later launch can read it and resume collection. The November audit reproduced this case. Package qualification needs to exercise the next launch and its network behavior. [Consent persistence and recorded failure](consent.md#settings--interface)

**5. Publication can overtake a late rollup. Source review identified a race.** A rollup tests eligibility at entry, prepares its day and commits later. A Sunday run admitted just before day-start +47 h can commit after the publisher considers the week closed. Direct weekly report reads span multiple table reads without a single read transaction. The dashboard snapshot already uses a read transaction. The publisher verifies author on the create response, while immutable destination, visibility and credential identity also need verification before any create. No publication incident was observed. [Rollup](../../../services/telemetry/openrc_telemetry/rollup.py) · [Weekly reader](../../../services/telemetry/openrc_telemetry/report.py) · [Publisher](../../../services/telemetry/openrc_telemetry/publisher.py)

## Repair and qualification phases

The TELEM IDs below retain their existing owners and contracts. Phases 1a and 1b can start together. Run Phase 2 retention and Phase 3 package work in parallel. Require their receipts before the volunteer cohort. Keep the P0 receiver and notification work independent of optional reporting.

### Phase 1 · Restore compatibility and operating visibility

**1a · Restore release compatibility** · TELEM-20/22-R1

Release + receiver. Compare the installed contract, reducer and raw/aggregate store compatibility against v0.5.3. Stage the compatible receiver and reducer on disposable stores. Make tagged-client versus installed-schema validation a release gate for every catalogue, notice or schema change, covering retained versions, every stock wire ID and each applicable event. Use publication history to enumerate still-supported packages.

**Acceptance.** A missing-enum fixture fails this gate even when the canonical tag passes. The corrected candidate accepts the tagged fixtures and older valid inputs, refuses unapproved tags and rolls up valid integral numbers. Record component digests, switch through the existing release pointer, verify in-process on the installed copy, and retain a tested rollback. Keep test batches outside player counts.

**1b · Restore source freshness and actionable alerts** · TELEM-21/24-R1, WEB-17

Operator + website owner. Diagnose the authenticated collector's last successful run. Recover available GitHub dates while the upstream window permits. Register the needed GA4 dimensions/key event under WEB-17. Separate collection incidents and persistent setup warnings from urgent intake/retention failures.

**Acceptance.** Two scheduled authenticated refreshes advance their own timestamps within 12 h. Old gaps stay visible. Fresh post-registration events populate the intended reports. A controlled missed-rollup notification reaches a named operator on another host with recovery time remaining, even while GA4 is partial.

### Phase 2 · Qualify the receiver and storage

**2a · Make receipts, coverage and storage trustworthy** · TELEM-09/10/20-R1

Receiver + operations. Account for lost counter flushes, restarts and suspension when assigning daily coverage. Check duplicate identity before applying the new-write quota. Reject invalid capacity/rate settings. Measure rollup cost and schedule retry within the existing +25 h to <+47 h window.

**Acceptance.** Quiet, interrupted, missing and suppressed fixtures differ through the dashboard. At quota an identical retry gets 202 with its original expiry, a new batch is refused and conflicting inputs stay atomic. A failed day can be recovered within the window. Measure job duration and peak memory on a disposable representative workload.

**2b · Prove deletion and recovery** · TELEM-09/21/24-R1

Operations + privacy reviewer. Expire idle limiter keys within 15 min, reconcile the UTC cutoff with 180-day aggregate retention, qualify raw/WAL, logs, swap, volumes, backups, private artifacts and restored copies. Constrain snapshot subprocess settings to required inputs.

**Acceptance.** A timed 48 h drill covers a blocked reader, missed purge and restart. Demonstrate independent purge after suspension, aggregate-only restore, dashboard rebuild from the second-host archive and safe handling of unresolved publication intents at expiry. Record who recovered each service and how long it took.

### Phase 3 · Correct the measurements and qualify the client

**3a · Repair the reader and measurement semantics** · TELEM-16/17/24-R1

Dashboard + client owners. Use the largest safe disclosed cell in the selected release/week for the headline. Label its week, provisional status and counting basis. Read ground input from its active registry, specify observation/closure context, distinguish unavailable from measured zero, and label custom/unknown vehicle usage accurately.

**Acceptance.** Tests cover an absent OS table with disclosed pacing, combined-only v2, overlapping cells, legacy unsafe folds and a fully suppressed week. No additions across cells or releases. Distinct flight/ground devices, hot unplug and a mid-activity context switch produce the specified sealed batch and report.

**3b · Qualify each shipped package** · TELEM-12-R1/R2, TELEM-14/22-R1

Release + UI/performance. On Windows, Linux and macOS inspect exact archive hashes and packed settings. Exercise EN/ES grant, decline, revocation, restart, failed save, unsupported locale and disconnected delivery. Run matched off/on hardware sessions. This can proceed during Phase 2.

**Acceptance.** Ordinary release route remains silent before consent and after revocation. For a previously enabled install, test denied removal and replacement together across restart with network capture. Qualify a reviewed admission or re-consent design that handles an unwritable store. An old grant silently resuming keeps the gate open. Isolated enabled runs demonstrably seal and arrive. Record renderer, evaluator, pacing and pixels, including native Retina. At least five alternating runs per applicable target meet the existing observer/seal budgets and 1% median cadence criterion, or the gate stays open. [Verification](verification.md)

### Phase 4 · Prove that a private report can guide a decision

**4a · Freeze and review the private report** · TELEM-23-R1/R2

Reporting + disclosure reviewer. Use one stable read for weekly material. Fence in-flight rollups before final review, bind the digest to the period and intended audience, and verify destination and author before a write. Retire old publisher processes before enabling the durable-claim version. Keep private insights local.

**Acceptance.** A paused Sunday rollup that crosses the cutoff cannot change approved bytes. Concurrent attempts, incomplete discovery, lost responses and a restored ledger yield one reconciled private artifact or an explicit unresolved state. Rehearse with synthetic data before a consented release.

**4b · Establish field usefulness** · TELEM-13/15-R1

Product + performance. After intake, retention, reporting and package gates pass, follow a named volunteer release for a closed week, then four consecutive usable private weeks. Select one question up front, such as excess slow intervals within matched pacing, renderer and resolution.

**Acceptance.** Record intake and exclusions on all seven days, the predeclared floor, eligible minutes/windows, excluded gaps and shared context. Use the [existing cohort thresholds](../telemetry.md#package-and-release-qualification). Reproduce a lead on a controlled same-tape run before attributing cause, or record a justified no-action decision. Extend observation if the floor or comparability fails.

### Phase 5 · Expand collection only for an unanswered question

**5a · Review proposed fields and diagnostics** · TELEM-18/19/25/26

Product + privacy reviewer. Review each field's utility and cost, short-flight bias, Retina coordinate basis, and whether a player-reviewed local diagnostic would answer the question.

**Acceptance.** A named decision, purpose, cost and notice/retention review justify each proposed field. Public reporting needs the separate disclosure and exact-audience gate. More collection alone does not resolve an absent denominator.

Keep the fail-closed client, bounded memory queue, transactional deduplication, independent clocks, separate stores, atomic rollups and conservative disclosure floor. The source already contains November repairs for context/epoch boundaries, crash double counts, observation-age expiry, integer-safe reducers, busy checkpoints and concurrent publisher claims. Requalify those repairs on the running components. Follow the existing work on private GitHub merge conflicts, GA4 window/date validation and growth of the GitHub archive in TELEM-24-R1. [Repair inventory and remaining gaps](../telemetry.md#completion-plan-telem-1626)

## Evidence and repeatability

- Source baseline `24cc386e93aab479af224c764e1e31dc17936f93`. Production and packaged identities are recorded separately above. Local Linux checks used Python 3.12 and the pinned dependency sets. Generated schemas and examples matched. Offline reference tests ran 129 with no failures, receiver tests ran 149 with one skip, and dashboard/GA4/archive/backup tests ran 112 with four skips. They establish source behavior. Package execution, hardware overhead, deletion over time and human alert acknowledgment require the phase evidence above. [Contract workflow and commands](../../../.github/workflows/telemetry-contracts.yml)
- For a new operator reading, use the existing receiver snapshot and the private `health.json`. Sum `ingest[].counts` by UTC receipt date, counting the forwarding flag separately. Group `coverage` by table/status and inspect weekly table availability at floor 20 with `week_closed`. The short-lived event tally used only grouped release/schema and event-name counts inside a read-only receiver transaction. Compare installed module SHA-256 to Git blobs after normalizing CRLF to LF, and validate schema behavior with the same fixture bytes. Private snapshots, addresses, tokens, raw bodies and analytics rows stay outside Git. [Snapshot reader](../../../tools/telemetry/snapshot.py) · [Operator dashboard](../../../tools/telemetry/README.md)
- On the owner-authorized Proxmox host, read each guest's `status/current` and `rrddata` with `timeframe=month`, `cf=AVERAGE`. Drop missing values per metric, convert CPU fraction to percent and bytes to MiB, and use the nearest-rank p95. Check service results and UTC execution times on both physical hosts. To repeat the compatibility check, use the [canonical schema-2 fixture](../../../research/telemetry/examples/batch.json), exercise the v0.5.0 and v0.5.3 release tags and vary only the first event's vehicle ID over the three listed in finding 1. Invoke the tagged and installed validators in memory. This requires no network submission, store change or release rollout.

## Implementation and deployment receipt, 12 December 2026

The audit above describes the pre-repair deployment. The receiver now serves release directory `telem-797b306c89817594` and the dashboard serves `telem-6d2fe17556df9d92`. Each identity derives from a SHA-256 manifest of the staged files. The raw database stayed on its excluded mount. Production verification used read-only requests, aggregate snapshots and a separate synthetic store.

| Phase | Implemented and observed | Remaining acceptance |
| --- | --- | --- |
| 1a · Release compatibility | Before promotion, the installed candidate accepted 1,280 catalogue cases across 15 retained tagged clients and three schema revisions. Public liveness returned 200. The public compatibility response matched v0.5.0 and v0.5.3 and refused an unapproved tag. A disposable restart rehearsal read a restored aggregate database with the previous compatible receiver in 1.77 s including SSH. | Re-run the inventory before each receiver switch and the public gate on each configured release. The counts cannot reconstruct historical lost batches. |
| 1b · External sources and alerts | Recovered the available authenticated GitHub window. A startup timer at 03:58 and a separate qualification timer at 04:11 both imported private sources. All six GitHub health indicators were fresh. The six-hour schedule is enabled. A separate monitor delivered a simulated overdue rollup to the operator's private inbox with six hours remaining while GA4 was partial. The one authorized test was forwarded to the owner's Gmail and received the INBOX label. | The inbox refreshes every five minutes. Automatic Taildrop delivery was verified with a genuine raw-age warning on the owner’s Windows workstation and its 128-byte file in Downloads. The receiver’s logical expiry check passed at the time. Email forwarding for the synthetic exercise was manual. Human acknowledgment and longer-term six-hour schedule continuity are open. The live GA4 read-only plan found seven missing dimensions, one metric and one key event. Applying them and seeing later events requires an authorized Editor session. |
| 2a · Intake and rollups | Continuous day receipts, duplicate-before-quota, interval checks, scheduled rollup recovery and conservative uncertain-day comparisons are in production. A refusal flushed across midnight still marks the day partial. Older days with no heartbeat stay unknown. On 278 synthetic batches of 16 events, three runs used 34,996 KiB peak RSS versus 35,572 before. Median runtime was 4.013 s versus 3.904 s before. | The benchmark supports a modest memory reduction on this workload. It offers no speedup or capacity-sizing evidence. |
| 2b · Expiry and restore | A five-minute purge timer runs independently of intake and rollup, with a six-minute expiry lead and a retry after a blocked checkpoint. The receiver and cleanup services have a zero cgroup swap limit. The separate host restored its actual archive, checked identity and SQLite integrity, and rebuilt the private dashboard with synthetic receiver input in 0.78 s including SSH. A real elapsed retention rehearsal started at 04:06:01 UTC on the excluded raw volume. | Earliest final observation is **14 December 04:06:01 UTC**. The operator's persistent receipt-collection timer starts at 04:08 and retries while necessary. The drill records logical rows, marker bytes and WAL state in its isolated database. Historical swap, storage extents, external copies and a whole-host outage have separate evidence requirements. |
| 3a · Measurement and consent | The running panel now shows a disclosed lower bound for the selected release and week. The client source observes the active controller, segments activity context, and keeps errors with their observed context. Each process asks before enabling collection. A stored refusal stays quiet. A Linux test made the prior grant file and its directory unwritable. Revocation stopped sends, and a fresh Godot process asked again and made zero POSTs during 200 seconds of observer time. | The new client behavior needs a qualified desktop release. Existing v0.5.3 binaries retain the shipped behavior. |
| 3b · Packages | Checked the whole ZIP checksum against the v0.5.3 manifest for Linux, Windows and macOS. All three contained the expected tag, clean commit and identical operator, contact and endpoint settings matching the configured release values. CI now inspects those resources before distributing configured builds. The [shipped Linux package](../../research/telemetry/TELEM-AUDIT-2026-12-12/linux-v0.5.3-consent.json) made zero destination-bearing IP calls over three observed Home intervals of at least 65 seconds. These covered the unanswered English prompt, declining in Spanish, and restarting with that refusal. The display used software rendering. Operator verification requests may contribute to public package download counters. | Outstanding coverage includes the Windows and macOS package consent/network cases, the remaining Linux cases, and five matched off/on target-hardware performance pairs per target, including native Retina. Headless and source-level evidence covers different conditions. |
| 4a–b · Reporting and usefulness | Frozen week reads fence late rollups. The publisher checks exact private repository and actor identities before creating anything, and preserves unresolved claims through expiry. The private readiness tool checked W49 for v0.5.0 and v0.5.3. Neither had seven verified intake dates. The disclosure floor remains 20. | No volunteer or release week is enrolled. Start the one-week study and the four-week usefulness gate after package, retention and enrollment acceptance. Production publication still requires review of exact bytes, audience and digest. |
| 5 · Further collection | Decision deferred. The historical data justifies intake, context and reporting repairs. It does not support changing aircraft behavior or graphics defaults. | Predeclare a decision and verify that the existing field data and a controlled replay cannot answer it before proposing another field or notice change. |

The receiver and proxy journals contained 1,102 and 14,157 available records respectively during the search from 12 November. An in-place check found zero JSON batch/session/event fields, logged forwarding or user-agent header values, or POST request lines matching the intake path. The raw mount had zero LVM snapshots and the aggregate backup directory contained zero raw-named database files. The running receiver had a zero soft core-file limit. These observations cover the inspected host, journal markers and paths.

The private service and reporting pipeline were exercised with 133 reference tests, 173 installed receiver tests (one skip) and 141 operator/restore tests (three skips) plus two device-delivery regressions. The hosted telemetry suite passed for the [receiver and dashboard rollout](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48930311329) and the [operator delivery update](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48931076929). The final Docker image accepted and deduplicated a synthetic batch on isolated storage. Six client suites passed 422 assertions on Linux. A separate language run passed 104 checks, and a headless layout run passed 4,290 geometry cases across nine languages. English and Spanish remain the reviewed consent locales. The app-root and flight-script source pins in the separate companion behavior manifest already differed before this work. The desktop release still requires its owning integration gate. Windows native airfield geometry also produced the same 1,530 parity mismatches in the [earlier full build](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48928903396/job/150487605709) and the [telemetry integration build](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48930311453/job/150492217534). [Deployment procedures](../../../tools/telemetry/deploy/README.md) · [Timed retention rehearsal](../../../tools/telemetry/deploy/retention-drill.md) · [Private field assessment](../../../tools/telemetry/README.md#private-field-assessment)
