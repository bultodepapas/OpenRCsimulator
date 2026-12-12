# Flight statistics upgrade before aircraft rewards

**UI-FS-01…08 · Proposed implementation order** · [Metric definitions and release gates](flight-statistics.md) · [Audit S1–S15](../research/flight-statistics/2026-12-12-achievement-audit.md#repair-order) · [Achievement rules](aircraft-achievements.md)

The first release question is whether Statistics can prove **what was saved for this pilot and aircraft**. Give the Statistics screen and the gallery one answer. Keep the ledger authoritative throughout the work. Each numbered step below is a reviewable change with a rollback test. These steps refine the [existing work packages](flight-statistics.md#8-implementation-phases).

| Order | Owner | Dependency and output |
| --- | --- | --- |
| U0 | QA, session and storage | Reproduce the cases, pin expected data and measure the baseline. |
| U1 | App shell and store | After U0, choose the allowed profile before any file access. Block future payloads. |
| U2 | Store and service | After U1, serialize adoption, publication and recovery. Prove the save decision cannot change behind the dialog. |
| U3 | Detector, native and reducer | Start fixture work after U0. Qualify the F4U and historical contributions before U4 publication. Isolate speed and streak changes. |
| U4 | Service and menu | Join U2 and U3. Provide committed totals, lifetime eligibility, live overlays and bounded history pages. |
| U5 | Performance | Measure from U0 onward, optimize the slow stages after U4 and rerun fault, replay and cost tests. |
| U6 | Release and pilot QA | Qualify the integrated build and P0 gates. Keep the optional rewards switch off until the relevant finish passes too. |

## U0 Establish reproducible failures

1. **U0.1** Freeze a clean F4U profile, an independently identified Stik, a historical mixed profile, a pre-fence pair and a verified survivor set. Use disposable paths only. Record input SHA, engine build, OS, storage, backend and expected pilot, epochs, record IDs, session state, first and last accepted tick and totals. Keep golden expectations independent of the candidate reducer.
2. **U0.2** Add fault switches to the existing store and writer fixtures for delay, failed temporary write, valid substitution, rename, interruption after publish and deletion cleanup. For each failure retain the last verified generation, candidate identity, visible totals, file digests, operation result and cold-reopen totals. Mark a suspected path as unconfirmed until a fixture demonstrates it.
3. **U0.3** Baseline empty, 1,000 and 10,000 flights with up to 100,000 events across records. Run the A10 scenarios in U5. Record native execution counters and exact replay on the matching backend before changes. Capture on/off cases without using a player's profile.

## U1 Admit once and protect old data

- **U1.1 · S1.** Resolve interactive, technical and disposable execution before [store setup](../../app/app_root.gd#L539-L544). Pass one admission decision through launch, trial suspend/resume, random flight and Restart. A debug bridge that reaches Home may touch only its disposable store. Verify no player directory, lock or write, then an ordinary player launch as a positive control.
- **U1.2 · S9.** Separate `verified_writable`, `verified_read_only`, `unsupported`, `deletion_pending` and `unavailable` at the service boundary. Only verified, fence-safe data is queryable. A newer container exposes a diagnostic and no rows, aircraft IDs, selection, grants, management or tracking. Preserve its bytes. An independently verified read-only session may show history. Earned equip still requires a verified writable profile.
- **U1.3.** Run both slot orders with a lock owner and a second reader, and repeat after process death. An incompatible store never silently creates an empty working profile. An unknown classifier in a supported record passes to U3 for metric-specific coverage.

## U2 Own every save until it settles

**U2.1 · S12.** Have one serialized writer own each operation. Pin a detached candidate with pilot, open token, operation ID, base generation and relevant fence identity. Reject a stale base even when record sequence is unchanged. Assign the next generation under the store lock. Compare independent temporary readback against the exact intended canonical content before replacing a slot. Keep structural checks, limits, checksum and retained-record protection.

**U2.2 · S2 and S11.** Treat the following as proposed operation results. The result reaches the service only after the worker has joined or the synchronous path has finished. Serialize snapshot, finalization, recovery, reset and deletion through the same ownership rule. Preserve the store's existing deletion receipts.

| Result | Publication | Next permitted action |
| --- | --- | --- |
| Verified publication | Publish the matching saved projection exactly once. Preserve any newer live edits separately. | Admit a successor from that verified base. |
| Confirmed pre-publication failure | Keep the previous saved view. Preserve the detector state needed by Cancel. | Retry the failed operation or resolve the exit decision below. |
| Outcome unknown after possible rename | Retire active earned tokens. Hold finalization, new presentations, parked preview adoption, launches and successor writes. Keep an already flying model intact. Block Retry, Discard and Cancel until the outcome is known. | Reread under exclusive ownership. Match the intended candidate, previous state or committed fence. Adopt the verified outcome with a fresh token. If ambiguous, stay unavailable and preserve bytes. |
| Deletion committed, cleanup pending | Immediately retire the old view and revoke stale selections. Only verified survivors may be displayed. | Finish forward recovery. Withhold earned access until verified writable operation resumes. Resolve pending deletion before showing a saved earned selection. Never retry as a new deletion. |

**U2.3 · S10.** Before finalization, drain the old job and fence off automatic checkpoints. Only on a confirmed pre-publication failure keep one decision token tied to the held session and operation. Block queued flushes and retry timers while the dialog owns that decision.

| Choice | Required transition | Check after waiting beyond five seconds |
| --- | --- | --- |
| Retry | Submit one equivalent final candidate, keeping the session held. Reconcile uncertainty first. | Exactly one close and at most one reward notice. A second failure remains held. |
| Cancel | Restore the pre-close detector, active row, event cursors and scheduling state. Resume once. | No phantom interruption. The next accepted interval continues the same flight. |
| Leave without saving | Drop the unacknowledged tail and queued writes. Adopt the last proven prefix and normalize it. | Reopen has exactly the saved contribution. No late worker or stale dialog restores the discarded interval. |

**U2.4 · S3 and S4.** Normalize session state on every adoption, including scoped deletion before the next launch. A closed session pointer cannot be reused. Preserve a valid session owned by this running instance. Clear stale ground context and recover active rows once. Commit required normalization of the acknowledged prefix before enabling management. On failure stay blocked with retry. Verify clean quit → reopen → delete A → fly B, interrupted ground-only start and discard. Reopen twice to prove idempotence.

**Exit** — Cross a threshold with a slow writer. Interrupt before and after rename, reset, discard and kill during fence cleanup. On every cold reopen the displayed saved set equals the eligible verified survivors. The service cannot resurrect a deleted aircraft or reverse an acknowledged reset.

## U3 Qualify measurements independently

1. **U3.1 · S5 and S13.** Track separate availability and reasons for clearance, time, touchdown and terminal outcome. Test the F4U and Stik against accepted terrain endpoints and an unreviewed installation as a negative control. Reject sentinel height arithmetic in both adapters. Compare launch at 239/240/241 ticks, stable support at 119/120/121 and stop/rearm at 479/480/481. Record whether the first sample represents elapsed time. Exercise two consecutive sorties with no extra support sample. Reset the flight cursor without resetting the accident grouping contract.
2. **U3.2 · S6.** Build a pure versioned contribution function returning accepted integer ticks, stops, touch-and-goes, crashed flights and coverage reasons. Apply [the historical bounds](../research/flight-statistics/2026-12-12-achievement-audit.md#s6--validate-eligibility-beyond-file-structure) and [per-row grid test](../research/flight-statistics/2026-12-12-achievement-audit.md#time-at-the-threshold). Reject ambiguous identity for the entire row. Reject an unproven measurement and its dependents only. Off-grid duration cannot establish time or a time-dependent minimum. Keep an independently verified partial prefix for M1 and M5. Lava requires complete observation. Never derive it by counting M7 markers.
3. **U3.3 · Arithmetic.** Validate before adding. For nonnegative integers require `delta <= INT64_MAX - total`, including combined counts and raw reducer paths. The [schema](../../app/statistics/schema.gd#L299-L327) can admit large counts individually. 1,025 copies of 2⁵³−1 exceed signed 64-bit range. Flag the affected metric unavailable on overflow. Preserve the original records. An invalid or unavailable metric cannot satisfy a rule through saturation. Test exact, one-under and one-over boundaries and mixtures of valid and excluded rows.
4. **U3.4 · S14, separate change.** For the M9 test, start with an inclusive exclusion through ±60 ticks at 240 Hz. Record the approved endpoint rule. If confirmed, hold collection until the cutoff, extend it on repeated impulses and checkpoint it with bounded pending samples. Compare [reference and C++](../../app/tests/test_native_stats_speed.gd), split restores, unsupported checkpoint fallback and actual native calls. Version changed classifier semantics and preserve historical labels. M9 does not grant paint.
5. **U3.5 · S7, separate change.** Order a clean prefix before its first incident. Verify 60 + 40 seconds ending in one terminal crash, an earlier survivable event, ground Restart and mid-flight Restart. If the historical split is unprovable, surface incomplete coverage and defer precise streak credit. Keep any richer persisted evidence behind its own migration review. No streak gate on Gold.

**Exit** — The documented fixture results match live, cold and restored paths. Publish only the three independently qualified reward measures. Keep streak and speed fixes reviewable on their own. The parent P0 criteria still govern release.

## U4 Serve both screens from one read model

1. **U4.1 · S2.** Build one immutable saved projection per verified candidate in the existing job. Key it by pilot, open instance, generation, rule set and canonical aircraft. Adopt only a matching completion. A stale callback cannot confer access. Replacing an active row changes its prior contribution exactly once. Open, rollback and scoped deletion may rebuild from the entire safe snapshot. Compare incremental results with a full fold after every fixture operation. No new on-disk counter file.
2. **U4.2 · S15.** Give each query separate period, epoch owner, aircraft filter and revision. Pilot breakdown uses the pilot epoch for all aircraft. An aircraft's own counters use its aircraft epoch. Lifetime awards ignore both resets. Compute rates from their denominators, averages from eligible totals and counts, maxima from samples and streaks in event order.
3. **U4.3.** Return a compact overview, exact management impact and a descending page of up to 50 records. A cursor includes the revision, filter and stable sequence/ID. Fetch detail only when expanded. Drop obsolete results on delete, reset, language change or return from a detached view. Restore focus by ID, then nearest surviving row or heading. Revalidate management impact immediately before action. [Reset UI](../../app/ui/statistics_reset_dialog.gd#L130-L143) should never need a history copy.
4. **U4.4.** Label an active flight “In progress”. A recovered incomplete flight displays “Partial observation”. Distinguish unknown from zero. Provide separate recorded and eligible totals when coverage differs, e.g. “10 landings recorded · 9 confirmed for Gold” with a reason. Label a live crossing “Pending save”. Display the last confirmed view alongside it. Keep all earned actions out of the HUD.

**Worked reset fixture.** Give A one stop. Reset A. Give A and B one more each. Reset pilot. Give A two more and B one. Assert pilot counters = 3 (A 2, B 1), A's own counters = 3, B's own counters = 2, lifetime = 6 (A 4, B 2). Delete A and verify lifetime = 2 with no A access. Expand and page 120 real rows as 50/50/20, delete between pages and verify no duplicate focus or stale details. Extend [screen open](../../app/tests/test_statistics_screen_open.gd) and [UI behavior](../../app/tests/test_ui_statistics.gd) tests.

## U5 Measure before moving work into C++

| Step | Candidate | Proof |
| --- | --- | --- |
| U5.1 | Replace the reverse scan on [new flight insertion](../../app/statistics/service.gd#L397-L410) with direct append on a verified new ID. Cache active and incident positions, validate IDs and rebuild on adoption. Emit one consistent UI invalidation per ingested batch. | Identical semantic event order and final records. Verify checkpoint immutability after later edits. Count scanned records and UI notifications. |
| U5.2 | Remove full history comparisons and hidden detail construction on [page changes](../../app/ui/statistics_screen.gd#L575-L607). Keep summary and detail allocations separate. | One page of row widgets at a time, no per-card history folds. Test rapid filter switching, two languages, nested return and 100 open/close cycles. |
| U5.3 | Instrument candidate copy, validation, canonicalization, encoding, checksum, queue wait, write, independent readback, publish, join and UI adoption. Reuse the finalized private canonical payload if justified. | Retain independent verification and one writer. Exercise slow storage and the first applicable record, session or 64 MiB limit. Oversize fails with the prior generation readable. Report maximum checkpoint age. |
| U5.4 | If the remaining cost is bulk reduction, compare one packed native batch with the pure reference including transfer cost. Keep profiles, admission, UI and disk ownership with their existing owners. | Require a positive native call count, identical totals, reasons, errors and deterministic fallback. Retain the reference if end-to-end gains are within noise. Follow the [multicore measurement order](https://github.com/bultodepapas/OpenRCsimulator/blob/1a9c2ea3ef9470c8c6e069a1cfc4713e1e917453/docs/plans/multicore-performance.md#L60). |

At 1080p on each named host, report p50/p95/p99 and worst added main-thread stall. Preserve [A10](flight-statistics.md#11-measurable-acceptance-criteria) at 10,000 flights / 100,000 events. Detector plus adapter p95 ≤50 µs per accepted tick, first page ≤200 ms, subsequent page ≤100 ms, maximum commit-induced main-thread stall ≤2 ms and no tick I/O. Report open, first card, checkpoint, finalization, reset and deletion separately. Include peak memory, evidence of writer progress during load and no unbounded replay data. A slow writer is never permission to skip readback.

## U6 Release and rollback

- **U6.1** Run the [existing fixture suites](../research/flight-statistics/2026-12-12-achievement-audit.md#verification-handoff), parent edge cases and [award cases](aircraft-achievements.md#acceptance-cards) against a stable candidate. Verify physics bytes and compatible exact replay with observation on and off. Check exported native and reference builds separately.
- **U6.2** Exercise clean install, upgrade, read-only lock, stale lock, interrupted deletion, restart and downgrade on Windows, Linux and macOS. Verify protection under the actual platform lock policy. Show that an old client can still read the original supported format or safely refuse a future one. Keep unsupported files intact.
- **U6.3** Ask a beginner and an experienced pilot to explain a touch-and-go, partial observation, a pending reward, the two reset windows and deletion consequences, then operate the UI. Record separate A8 and A11 findings. Review Lava at 19 qualifying crashes separately.
- **U6.4** If a projection regresses, turn off earned access and fall back to verified history queries. If a native path regresses, select its qualified reference. Keep profile isolation, opaque unsupported handling and fence protection in force. Do not restore an earlier snapshot across a deletion fence.
