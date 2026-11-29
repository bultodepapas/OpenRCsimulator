# TQ-07-R1.4 — await worker reclamation in the cancellation fixture

The canceled-worker test observed durable terminal status before the worker finished reclaiming its temporary source directory. This is a valid production ordering: process-tree cleanup completes, the terminal journal is committed, source reclamation runs, and the attempt capability is revoked. The test previously asserted source absence immediately after reading the journal. The correction waits for that specific attempt's capability to be revoked, using the fixture's existing bounded wait, then performs the original source-absence and record-preservation assertions. Production worker code and ownership checks are unchanged.

## Observed Windows failures

The initial [audit Windows job](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46233525905/job/141254399275) failed `test_queued_and_running_cancellation_and_ownership` at the source-directory assertion. Its [same-source retry](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46233525905/job/141257474253) passed six suites, 1,165 cases including skips. Main `6004dd7acbedc7f01fb6433268b130ff21f22886` then recorded [the same failed assertion](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46245326129/job/141291052422): one failure and 36 skips among 646 cases in 154.782 seconds. All three runs used identical queue source and workflow bytes.

Those logs do not record the eventual filesystem state at the failure. The controlled experiment below proves a valid failing schedule; it does not establish the precise timing or I/O cause of either Windows observation. Both failed runs remain part of the record.

## Source and independent qualification

The sole code edit adds a comment and `wait_until(lambda: directory.name not in self.worker.contexts)` to [test_worker.py](../../../../tools/testqueue/test_worker.py). The attempt context is installed before process launch and removed in the execution thread's `finally`, after `_reclaim_finished_source` returns. The active-process registry is unsuitable as the synchronization condition because `_close_process` removes its entry earlier. The existing wait is bounded to 20 seconds. No retry or deletion behavior is added to the worker.

Patched test SHA-256: `d5ce7c9bd8bed400a555b68c4f683cc70a815c899eac24146956960e2fc27283`. Before this change the Git blob is `752690480` on both main and the frozen graphics candidate. The proposed patch SHA-256 is `c074d918f8a10807b5fbd4c7575beaf603b4c7061a361edb91a445a5bd68ed9f`.

The owning Linux worker module ran 50 cases in 33.610 seconds: 49 passes and one platform skip. The architect and independent verifier separately exercised three schedules with real temporary fake-adapter processes and SQLite stores. An event barrier held the worker immediately before reclamation, after `FINISHED/CANCELED/CONFIRMED` was durable and while the source and attempt context remained present:

| Test and schedule | Observed outcome |
| --- | --- |
| Original test; real reclaimer blocked | Failed the original source-absence assertion. Releasing the barrier allowed actual deletion. |
| Corrected test; same barrier and real deletion | Wait predicate remained false before release; test passed after deletion and capability revocation. |
| Corrected test; deletion deliberately suppressed | Failed the original source-absence assertion after capability revocation. |

The attempt record directory remained present in all three cases. This verifies synchronization and retained error detection. It is tooling evidence, with no rendering, flight or physical-GPU performance implication.

Reproduce the owning module from the committed checkout with `python3 -m unittest tools.testqueue.test_worker`. Actual integrated Windows CI remains the platform gate for this correction; a Linux pass alone is not Windows qualification.
