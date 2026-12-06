# Round-two evidence and reproduction limits

This evidence supports the [24-investigation follow-up](../README.md), not a current Windows release or GPU performance claim. Application baseline: `1c7bcdd9189acf895a98c269478e1ab80282eddd`; audited parent: `54027efec88cc3354242069ea69e0fdbfe863539`.

## Final checked run

[policy-receipt.json](policy-receipt.json) is copied byte-for-byte from `round2-policy-03/receipt.json`. It binds the production dependencies, final fixture, runner, minimal fixture project and executable hashes. Its two original checked reports and logs are retained as [policy-report.json](policy-report.json), [policy-engine.log](policy-engine.log), [cache-gate-report.json](cache-gate-report.json) and [cache-gate-engine.log](cache-gate-engine.log). [archive-map.json](archive-map.json) maps each archive file to its original path and SHA-256; original command/path strings are provenance, not portable execution locations.

The official Linux x86_64 executable reports `4.8-beta2 (official)` / `4.8.beta2.official.cafc17a19`. SHA-256: `34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564`. The original repository getter verified its pinned checksum, and the final research runner enforces this audited hash. It uses a minimal disposable Compatibility project, isolated XDG profile/cache paths, unchanged production code dependencies and the repository checked runner. Headless operation does not qualify Compatibility rendering.

| Observation / control | Actual result | What it proves and does not prove |
| --- | --- | --- |
| Helper with 300 × 1 ms GPU samples, no auxiliary arrays | Complete; scene offset +1; not CPU-bound | `evaluate()` accepts this pure-function input. The normal collector appends a CPU value with each accepted GPU sample, so this is not proof of live missing-CPU reachability. Invalid-total-to-zero and stale-sample handling still need collector-boundary tests. |
| Same GPU data plus 300 × 20 ms CPU and 25 ms intervals | CPU-bound; scene offset 0 | Existing adequate CPU evidence blocks promotion in the helper. |
| Model High recommendation with supplied Compatibility runtime | Summary reports model High | The helper's model/effective distinction, not a live UI failure. Manual/CLI differences can be correct; the documented defect is an Auto recommendation that ignores an applicable guard/calibration veto or stale evidence. |
| Synthetic active flight | Gate defers; chunk threshold 1,000,000 MB | Existing live-activity policy branch. This is a threshold, not an allocation or observed disk write. |
| Synthetic session held, simulation paused, tree unpaused | Gate still defers at the raised threshold | The branch corresponding to the independently traced normal Pause state. The fake session does not execute `AppRoot.open_pause()`, a real session, or pipeline I/O. |
| Global tree pause | Restores fixture's 3 MB threshold | Existing tree-pause control. |
| Loading flag | Restores fixture's 3 MB threshold | Existing loading control. |
| Unchanged `test_pipeline_cache_gate.gd` | 9 checks, 0 failed | Existing tree-pause test remains green; it does not cover normal simulation-hold semantics. |

Both checked runs completed with **zero engine errors and zero warnings**. The seven-case fixture expects those observations; passing does not mean the outstanding product issues are repaired. No GPU, SDK, real menu, cache persistence, frame presentation or physical latency was exercised.

## Invalid first fixture and superseded run

The first attempt (`round2-policy-01`) failed to parse the new research script because the local variable `initial_chunk` inferred its type from a property on a `Node`. This was a **fixture defect**, not a production failure. The correction explicitly declares `float`. The [invalid-first-report.json](invalid-first-report.json), [invalid-first-engine.log](invalid-first-engine.log) and [invalid-first-receipt.json](invalid-first-receipt.json) retain that outcome; the existing cache test's passing result in that attempt is not added again to the final count.

The corrected intermediate `round2-policy-02` passed before isolation/claim-label hardening. It is superseded for final-run provenance by `round2-policy-03`; only the final receipt's hashes are asserted to match the committed runner/fixture. The intermediate run is not a separate qualification result.

## Research and source integrity

[research-register.json](research-register.json) enumerates all 24 sections with official sources and code evidence. [source-inventory.json](source-inventory.json) fingerprints the cited repository code/config/patch inputs; Markdown plans and audit artifacts are excluded from that code inventory. Each report gives specific functions or source locations and distinguishes a pinned upstream commit from living documentation. External documentation is compared as retrieved on 6 December 2026; it is not evidence that the project has adopted the latest upstream behavior.

Independent review checked the Pause source chain, initialization/cleanup counterevidence, normal calibration collection, UI labeling, private-cache scope, selected-device/provider distinctions and final receipt hashes. The review deliberately narrowed claims where a synthetic helper input did not establish live reachability. Sparse local absence was not reported as a repository defect.

## Reproduce within the recorded scope

From a complete checkout, use the [research runner instructions](../../../../../research/nvidia-audit-2026-12-06/README.md#5-round-two-policy-observations-and-cache-gate-controls). A fresh output must be outside the whole repository. The runner is Linux-only, disables Python bytecode writes, checks the audited executable hash and refuses both configured pool routing and enabled queue admission rather than bypassing them. A separately qualified isolated fixture is required for those environments; this local harness makes no remote-profile isolation claim.

Changes to source, engine, fixture or runner require a new output/receipt. Permanent production regression tests should be added when the owning contract is implemented, using the actual collector/menu/provider boundary involved. Do not reinterpret a failing research counterexample after a valid fix as a reason to restore the old behavior.
