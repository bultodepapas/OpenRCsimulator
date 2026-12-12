# Telemetry implementation and qualification

<a id="transparent-product-telemetry--implementation-plan"></a>

Scope: current implementation, evidence status and remaining **TELEM-00…26** work. Reviewed against integrated `main` at [259165077](https://github.com/bultodepapas/OpenRCsimulator/commit/259165077f0dce8a392601b1240e541b93119d9d). The [project roadmap](../../ROADMAP.md) owns cross-project priority. This guide owns telemetry dependencies and closure criteria.

**Opt-in telemetry is implemented; stable-release qualification remains open.** The [December 12 production audit and phased repair plan](telemetry/field-audit-2026-12-12.md) measures intake across releases, identifies two v0.5.3 aircraft missing from the installed schema, and sets the order for repair and qualification. The [November 21 audit](../research/telemetry/TELEM-AUDIT-2026-11-21/README.md) retains the activation and v0.3.2 package evidence.

## Outcome

Use consenting observations to investigate slow configurations, frame cadence, stock-vehicle use and release changes. Gameplay remains usable with telemetry off or the receiver unavailable. The [consent guide](telemetry/consent.md) owns the recommended first-launch choice and explicit grant. The [data contract](telemetry/data-contract.md) owns what observations can establish and what they exclude.

<a id="read-in-this-order"></a>

## Task navigation

Read the relevant subject rather than the whole track.

| Task | Authoritative home |
| --- | --- |
| Find implementation status, dependencies or an existing TELEM ID | This guide |
| Understand decisions, alternatives and revisit conditions | [Telemetry decisions](../decisions/telemetry.md) |
| Change client admission, lifecycle or transport | [Architecture](telemetry/architecture.md) |
| Change the notice, choice or Settings controls | [Consent](telemetry/consent.md) |
| Change payloads, measurement, retention or report mathematics | [Data contract](telemetry/data-contract.md) |
| Operate ingestion or reporting | [Delivery contract](telemetry/delivery.md) · [Receiver commands](../../services/telemetry/README.md) |
| Operate the dashboard, collectors or archive | [Dashboard tools](../../tools/telemetry/README.md) · [Deployment runbook](../../tools/telemetry/deploy/README.md) |
| Qualify packages, faults or overhead | [Verification](telemetry/verification.md) · [Validation laboratory](telemetry/validation-lab.md) |
| Review and reconcile a GitHub publication | [Publication protocol](telemetry/publication-protocol.md) |
| Reproduce schemas and offline fixtures | [Executable reference](../../research/telemetry/README.md) |
| Read original investigations or audit evidence | [TELEM-00](../research/telemetry/TELEM-00/README.md) · [adaptive follow-up](../research/telemetry/TELEM-00-R1/README.md) · [November 22 repairs](../research/telemetry/TELEM-AUDIT-2026-11-22/scope-and-remediation.md) · [second pass](../research/telemetry/TELEM-AUDIT-2026-11-22/second-pass.md) |

<a id="decisions-ready-for-implementation"></a>

## Decision ownership

The [decision record](../decisions/telemetry.md) retains the reasons for a small Godot adapter, an operator-controlled receiver, memory-only delivery, separate raw/aggregate stores, Settings placement, reviewed locales and digest-bound publication. It also records the SQLite/PostgreSQL trade-off, historical hosting choice and schema-v2 notice migration. Use those rationales when revisiting a choice; implementation and deployment evidence remain separate.

<a id="phases-and-independently-reviewable-steps"></a>

## Implemented work and evidence limits

“Implemented” below means source exists with linked fixtures or dated receipts. It does not close the package, hardware or operational gates below.

| IDs | Current state | Remaining evidence |
| --- | --- | --- |
| TELEM-00/01 | Original 38-question investigation, adaptive follow-up, versioned schemas, adversarial fixtures and offline reference delivered. | [Integration](../research/telemetry/TELEM-00-R1/verification.md#main-integration) records its source scope. The offline model is not the deployed service. |
| TELEM-02/03 | Consent storage, route/release policy, generation fence, notice, Home state, Settings and preview exist. Notice text exists in nine UI languages; admission follows the reviewed-locale policy. | Exact-package rendered/input/accessibility checks and failed-save restart behavior. |
| TELEM-04/05 | Read-only cadence observer, coarse context and accepted activity projection exist, including fixed-wing counts, reset and slices. | Matched hardware overhead and evaluator/input attribution across vehicle families. |
| TELEM-06/07 | Memory queue, immutable retries, deadlines, one-request sender and byte-exact preview exist. | Direct-client TLS receipts on three OSes do not replace package qualification. Manual export/submission is TELEM-25. |
| TELEM-08/09 | Strict receiver, transactional deduplication, abuse limits, separate SQLite stores and category-only logs exist. Busy purge checkpoints are logged and retried. | Current proxy/configuration checks and all-copy retention, including the idle-key and aggregate-cutoff gaps. |
| TELEM-10/11 | Atomic daily rollup, conservative weekly report and durable-intent GitHub publisher exist. | Ingress coverage, real private publication/reconciliation and destination review. |
| TELEM-12…15 | Qualification and follow-through remain open. v0.3.0 activation preceded the planned preview cohort. | Exact packages, volunteer week, release verdict and four useful private weeks. |
| TELEM-16/17 | Private insights retain context and fold small cells. Schema 2 adds activity evaluator provenance. The overlap-floor repair is implemented as insights v2. | Renew artifacts and comparison evidence; backend usage is not a physics-cost benchmark. |
| TELEM-18/19 | Pixel-area resolution bands and five-minute activity slices exist. | Coordinate-space qualification, coarse GPU classification and short-use/lost-tail bias. |
| TELEM-20/21/22 | Series admission, suspension, `check-release` and ID-free outcome counters exist. Dated hosting/TLS/proxy receipts and [TELEM-22a activation/Windows package evidence](https://github.com/bultodepapas/OpenRCsimulator/commit/a70d2a8f7c382451a47d6d327a2939a176954348) exist. | Renew the deployed baseline and each exact release receipt. |
| TELEM-23/24 | Dashboard, archive and scheduled-build tooling exist, with [TELEM-24c unattended/private-access evidence](https://github.com/bultodepapas/OpenRCsimulator/commit/85a2fa98dd2f3028d11de2d9cca0007f960a9b98). | Qualified private reporting, current source freshness, independent alerts and second-host restoration. |
| TELEM-25/26 | Manual diagnostics and optional public reporting remain proposals. | Reviewed local export first; public disclosure only after the private observation gates. |

## Implementation (TELEM-02…11)

| Owner/boundary | Source and checks |
| --- | --- |
| Client policy, serialization, observation and delivery | [app/telemetry](../../app/telemetry/) · [contract](../../app/tests/test_telemetry_contract.gd), [admission](../../app/tests/test_telemetry_admission.gd), [queue](../../app/tests/test_telemetry_queue.gd), [service](../../app/tests/test_telemetry_service.gd) and [sender](../../app/tests/test_telemetry_sender.gd) fixtures |
| Product integration | [AppRoot](../../app/app_root.gd), [notice](../../app/ui/telemetry_screen.gd), [Settings](../../app/ui/settings_screen.gd) · [AppRoot/UI checks](../../app/tests/test_telemetry_app.gd) |
| Export admission | [Export plugin](../../app/addons/build_info/export_plugin.gd), [runtime release gate](../../app/telemetry/telemetry_release.gd), [release CI](../../.github/workflows/ci.yml) |
| Receiver/reporting | [Service and tests](../../services/telemetry/README.md) · [contracts workflow](../../.github/workflows/telemetry-contracts.yml) |

The [TELEM-02…11 receipts](../research/telemetry/TELEM-02/README.md) retain the original execution results. The November 22 [first-pass inventory](../../research/telemetry/audit-2026-11-22/evidence/source-inventory.json) and [second-pass inventory](../../research/telemetry/audit-2026-11-22/round2/evidence/source-sha256.json) hash these guides on audited source `7940a4081e10994f34c858c4acac3d7a1a271464`. Keep those inventories and receipts frozen; they are not certificates for this revised documentation or current source.

## Activation and release checklist

The [November 19](../research/telemetry/TELEM-AUDIT-2026-11-19/README.md) and [November 21](../research/telemetry/TELEM-AUDIT-2026-11-21/README.md) audits own the historical host, endpoint, admission and package observations. Re-establish operational facts before a configured release:

1. Record the exact tag and client/receiver schema compatibility. The export must pass the [release rules](../../app/telemetry/telemetry_release.gd). Run `python -m openrc_telemetry check-release <tag>` in the configured receiver environment; retain its result. It tests one example. The [December field audit](telemetry/field-audit-2026-12-12.md#defects-that-change-the-priorities) found two stock IDs that failed on a tag that passed this check. Qualify the shipped tag’s stock IDs and applicable event types against the installed validator, recording the schema digest.
2. Inspect each exported package for its build identity and packed `telemetry_release.json`. The export uses `OPENRC_TELEMETRY_ENDPOINT`, `OPENRC_TELEMETRY_OPERATOR` and `OPENRC_TELEMETRY_CONTACT`. Removing these affects later exports; already shipped binaries retain their endpoint.
3. Attach the exact-package consent/network and matched overhead receipts from TELEM-12. Preserve ordinary-route off-state checks and isolate enabled/fault submissions from player figures.
4. Inspect receiver `status`, admission/suspension, ingest counters, rollup coverage and source ages. `/healthz` is liveness only. The [health workflow](../../.github/workflows/telemetry-health.yml) exits successfully without a request when its endpoint variable is absent; a green run alone proves neither intake nor expiry nor delivered alerts.
5. Use release or global suspension for an applicable incident, and follow the independent purge runbook. A 410 stops an admitted client for its process. Local `OPENRC_TELEMETRY_DISABLE=1` closes admission. The [transport contract](telemetry/architecture.md#transport-contract) owns other response handling.
6. After Monday 23:00 UTC, inspect a closed week's `insights --week <week> --release <tag>` or conservative `report` through the [receiver commands](../../services/telemetry/README.md#operations). Review the intended audience, coverage and exact artifact before any publication.

A Godot minor change requires coordinated generator, client constant and receiver compatibility; otherwise admission fails closed. A new stock vehicle needs a reviewed wire ID or projects to `unknown`; the client contract fixture checks catalog coverage. An AppRoot change also needs the applicable [companion source-pin renewal](../COMPANION-ARCHITECTURE.md). Keep release work tied to the affected tag.

## Completion plan (TELEM-16…26)

### Audit findings at the current baseline

The original U1–U5 and R1–R6 findings are addressed by the implementation and gates above: private disclosure (U1), retained/absent context (U2/U3), display/GPU classes (U4/U5), release/proxy/response handling (R1–R3), slicing (R4), admission exclusions (R5) and coverage (R6). **Do not reopen the old summed-membership floor bug or discarded busy-checkpoint result as unimplemented work.** Their remaining tasks are qualification and deployment.

The [first-pass repair record](../research/telemetry/TELEM-AUDIT-2026-11-22/scope-and-remediation.md#verification-on-main--2026-11-22) records source repairs for all thirteen TA22 findings. Retain their acceptance boundaries:

| Finding IDs | Source repair | Gate still requiring evidence |
| --- | --- | --- |
| TA22-R01 | Integral JSON measurements normalized for reducers without changing byte identity. | Deployed recovery and client/receiver compatibility. |
| TA22-C01…C05 | Context transitions/warmup, epoch rotation, once-per-accident counts, actual activity pause ownership and observation-age deadlines repaired. | Exact-package family/display behavior and OS suspension/timing. Existing headless receipts do not replace these. |
| TA22-R02 | Publisher revision/claim coordination prevents concurrent duplicate creates. | Stop older publisher processes and rehearse reconciliation on the chosen private destination. |
| TA22-O01 | Monitor propagates warning/details/recovery. | Install matching checker and prove independent notification before a deadline. |
| TA22-O02 | Atomic credential handling applies POSIX permissions/NTFS DACLs and refuses unsuitable storage. | Verify existing operator credentials and the installed path. |
| TA22-O03/O04 | Archive schema/restore handling and UTC timer scheduling repaired. | Qualify installed timers and restoration on a second host. |
| TA22-H01/L01 | Local AGL composition and recording-staging ownership repaired. | Rendered HUD and native Windows/local-recording acceptance remain with those owners. They are not automatic telemetry fields. |

The [second-pass evidence map](../research/telemetry/TELEM-AUDIT-2026-11-22/second-pass.md#findings-and-evidence-map) is historical. Current source dispositions are:

| Finding | Current source and next action |
| --- | --- |
| [TA22-R2-F01](../../app/telemetry/telemetry_service.gd) | **Corrected:** the service's periodic seal considers pending events **or error counters** and tracks their observation age. Qualify ineligible/error-only runs in the exact package; preview still waits for sealing to show counters. |
| [TA22-R2-F02](../../app/app_root.gd) | **Open:** AppRoot reads the flight controller selection for ground activity. Project the active family's registry and qualify distinct flight/ground selections (TELEM-17-R1/12-R1). |
| [TA22-R2-F03](../../tools/telemetry/deploy/sync_private_github.py) | **Open:** private GitHub synchronization skips overlapping community data yet can return success. Define merge/failure semantics that preserve newer observations (TELEM-24-R1). |
| [TA22-R2-F04](../../services/telemetry/openrc_telemetry/storage.py) | **Open:** raw-store capacity is checked before duplicate identity. A full store can return 503 for an already committed retry. Preserve atomic conflicts and original TTL when fixing the lookup order (TELEM-20-R1). |
| [TA22-R2-F05](../../tools/telemetry/dashboard.py) | **Open:** a stale receiver timestamp can select the window used for independent GA4 data. Give each source its own freshness/window semantics (TELEM-24-R1). |
| [TA22-R2-G01](../../services/telemetry/openrc_telemetry/config.py) | **Open:** configuration does not fully reject nonfinite rates, sub-token bursts or invalid capacities. Define valid zero-rate behavior and bound overrides before startup (TELEM-20-R1). Defaults are not evidence that every override is safe. |
| [TA22-R2-G02](../../tools/telemetry/ga4.py) | **Open:** malformed GA4 dates/shapes can become apparent zero without a quality flag. Preserve unknown/invalid state (TELEM-24-R1). |
| [TA22-R2-O01](../../services/telemetry/openrc_telemetry/rollup.py) | **Unqualified cost:** rollup materializes raw days and repeats event-digest work across reducers. Measure representative volume while preserving atomicity and disclosure (TELEM-10-R1). |
| [TA22-R2-O02](../../app/telemetry/telemetry_queue.gd) | **Partial:** queue expiry now has an oldest-observation early return; per-frame context/reflection/backend queries remain. Measure observer overhead before further optimization (TELEM-12-R2). |
| [TA22-R2-O03](../../tools/telemetry/github_archive.py) | **Unqualified cost:** archive loading queries assets per observation and reconstructs historical intervals. Measure growth and backup/restore before changing retention (TELEM-24-R1). |

These dispositions come from source inspection, not new runtime or production measurements. The [consent persistence exception](telemetry/consent.md#settings--interface) and [retention mismatches](telemetry/data-contract.md#retention-and-aggregation-lifetimes) also remain open.

<a id="phase-6--establish-operational-control-and-retention-evidence--p0"></a>

### Operational control and retention

Receiver/operator and release owners lead. Start the 48-hour observation as soon as the disposable environment is ready; run package inspection and reporting fixtures in parallel.

| Step | Next action and closure evidence |
| --- | --- |
| TELEM-21-R1 | Record deployed source/build, origin, admission/suspension, processing location, volumes/timers, contact, alert/publication owners and budget. Capture ID-free daily intake, last accepted time, rollup coverage, dashboard/source ages and backup freshness. A dated receipt must distinguish liveness, intake, completeness and freshness, including unknowns. Demonstrate an independent stopped-build/failed-source alert reaching its owner. |
| TELEM-09-R1 | Enforce idle abuse-key expiry and resolve the aggregate date-cutoff mismatch. Inventory SQLite/WAL, journals/proxy logs, temporary files, snapshots, backups/restores and private artifacts. The busy-checkpoint warning/15-second retry already exists; prove timely recovery under blocked readers, disk pressure, restart and timer failure. Demonstrate the [required lifetimes](telemetry/data-contract.md#retention-and-aggregation-lifetimes) across readable copies, no persistent address/body canary, and a disposable aggregate restore without raw data. On failure use intake suspension plus independent purge. |
| TELEM-20-R1 | Qualify canonical HTTPS, proxy trust and independent rate buckets. Cover 3xx, 401/403, 410, 422, 429/Retry-After and 503; valid/unsupported/suspended tags; full-store duplicate behavior and invalid overrides. Preserve bounded retries and prevent redirected payloads. Deliver missed-rollup, stale-source and admission alerts to their owner. [Network matrix](telemetry/verification.md#network-acceptance-matrix) |

<a id="phase-7--correct-reporting-and-make-coverage-explicit--p0p1"></a>

### Reporting correctness and coverage

Receiver/dashboard owners lead, with disclosure review. Source repairs and coverage evidence precede the volunteer-week report.

| Step | Next action and closure evidence |
| --- | --- |
| TELEM-16-R1 | Qualify the implemented [insights-v2 lower bound](telemetry/data-contract.md#operator-only-insights). Cover 19/20, ten tokens using two vehicles, disjoint/overlapping cells, multiple receipt days, a withheld remainder and skewed pilot data. Regenerate available artifacts from retained daily cells, label older artifacts with their prior counting basis, and make Markdown/JSON/HTML agree. Keep session IDs out of aggregates. |
| TELEM-10-R1 | Distinguish observed zero/traffic, partial/unknown intake, overdue and irrecoverably missed rollups. A lost counter flush, 503 or suspension must not silently become full coverage; global counters do not establish per-release health. Cover quiet days, restart, transaction failure and the final eligible retry before day start +47 h; retries start at +25 h. Carry the same state through weekly JSON/dashboard/comparisons. Never reconstruct expired raw input. Measure load and completion inside the existing window. |
| TELEM-17-R1 | Map every field to output, contract purpose or removal. Label tokens, slices, completed observations, eligible windows/minutes and absent metrics. Fix ground input projection; retain unknown evaluator provenance. Match schema, GPU/driver, pacing, resolution and exposure before comparison. Equal-average-FPS/different-hitch fixtures must differ; cap classes, incomplete windows and unavailable draw counts remain identifiable. Backend usage needs controlled replay before performance attribution. |
| TELEM-24-R1 | Walk snapshot → scheduled build → private page → independent monitor, including atomic publication/recovery and clock/source-age budgets. Resolve F03/F05/G02 above. Test stale/failed credentials, public collector/workstation fallback, older pushes and Windows IANA time-zone data. Missing, zero, partial, stale and provisional must differ; rebuilding cannot freshen a stale source. Restore the GitHub archive separately from raw retention with observation times intact, and detect stopped generation from another host. [Dashboard checks](../../tools/telemetry/test_dashboard.py) · [Runbook](../../tools/telemetry/deploy/README.md) |

<a id="phase-8--qualify-the-shipped-client-and-close-the-release-gate--p1"></a>

### Package and release qualification

Release, UI/input and performance owners lead. Hardware/package work can overlap reporting work; start the cohort after receiver, retention and reporting gates have evidence.

| Step | Next action and closure evidence |
| --- | --- |
| TELEM-12-R1 | Use Windows/Linux/macOS assets from one tag; record digests, schema/notice/config, evaluator, OS, renderer and device. Review EN/ES at 1080p and native Apple Silicon Retina pixels with keyboard, gamepad/radio, large text and assistive technology. Cover untouched, decline, enable, off, restart, unsupported locale, stale notice and failed-save recovery. Ordinary shipped-route checks must show no telemetry before grant/after revocation; isolated enabled/fault cases need corresponding ID-free acceptance. Keep synthetic traffic out of player figures. |
| TELEM-12-R2 | Use the same flight tape, effective settings and power state for at least five alternating off/on runs per applicable target. Record output/drawable/internal pixels. Prove the on case seals observations and off stays idle. Apply [observer/seal budgets and the 1% median cadence criterion](telemetry/verification.md#target-hardware-performance-campaign), reporting variation. Qualify native/selected/domain/stale/missing/unsupported evaluator paths in actual summaries; valid v1 and v2 remain accepted and unavailable provenance stays unknown. |
| TELEM-13-R1 | Observe one opted-in release cohort for a named UTC week, recording daily receipts and exclusions. Rehearse 410, restart/recovery, late rollup and purge on a controlled instance. Document all seven closed days' intake/rollup coverage and accepted/duplicate/retryable/rejected/rate-limited requests. Controlled normal traffic requires zero 429s and under 1% unexpected rejections among received requests, excluding scripted faults. Obtain a valid disclosed cohort or record insufficient volume and extend. |
| TELEM-14-R1 / TELEM-22-R1 | Attach exact tag, reviewer, `check-release`, package and consent/retention/performance receipts to the release checklist. Each gate is pass, fail or inconclusive. Use applicable suspension/purge for a confirmed privacy violation; retain the dated v0.3.0 activation record. |

<a id="phase-9--deliver-private-reports-and-act-on-them--p1"></a>

### Private reports and engineering decisions

Reporting maintainer and operations reviewer lead. Synthetic artifacts can follow reporting repairs; consented reporting follows the release gates.

| Step | Next action and closure evidence |
| --- | --- |
| TELEM-23-R1 | Choose one approved operator audience and closed week/release. Export a deterministic, aggregate-only artifact with disclosure and coverage metadata; review exact bytes, destination and digest. Reject open weeks, misleading coverage and unsafe content. Qualify expiry of private copies, ledger title/body, Git history, issues, artifacts and restores without discarding unresolved publication state. Sparse input yields a valid table or explicit suppression. |
| TELEM-23-R2 | Qualify one controlled private publication using durable intent and reconciliation. Cover lost responses, incomplete discovery, duplicate/edited issues, concurrent attempts, visibility changes and stale-ledger restore. Demonstrate one reviewed/confirmed issue; ambiguous creation survives restart without a blind retry. Preserve the last valid report and deliver a failure alert. [Publication protocol](telemetry/publication-protocol.md) |
| TELEM-15-R1 | Obtain four consecutive closed weeks with at least one valid private table each. Compare compatible cohorts, then reproduce one lead on a controlled same-tape run before assigning cause. Record an investigation, change or justified no-action decision with sample/coverage/context evidence. Insufficient volume extends observation without lowering the predeclared floor. Establish quarterly field-use, expiry and restore review. |

<a id="phase-10--improve-coverage-where-the-evidence-warrants-it--p2"></a>

### Conditional coverage improvements

Product/UI/performance owners scope these only when the qualified baseline reveals an unanswered question.

| Step | Next action and closure evidence |
| --- | --- |
| TELEM-18-R1 | Verify Retina/external-display/scale coordinate spaces and retain unknown where unavailable. Refine bounded GPU families from sanitized classification failures that affect a decision. New categories require purpose, notice review and version/grant migration. |
| TELEM-17-R2 / TELEM-19-R1 | Quantify excluded windows and short-flight bias. Profile physics/GPU locally first; add automatic metrics only for a named question within cost/disclosure budgets. Any slice change needs explicit partial semantics and quit/offline/revocation/traffic-budget fixtures, compatible notices or reviewed migration, expiry and report use. |
| TELEM-03-R1 | Admit one new locale after fluent notice review and exported layout/input evidence for both choices, with fail-closed regression checks. [Locale procedure](telemetry/consent.md#languages) |
| TELEM-25 | Implement the [separate manual preview/export](telemetry/consent.md#manual-diagnostics-and-crash-reporting). The player chooses submission. Cover cancellation, redaction and export failure; reject token/batch IDs, paths, logs and custom names. Review crash attachments separately. |
| TELEM-26 | Consider public output only after four reviewed private weeks. Review overlapping tables, revisions and prior visibility against the full disclosure inventory. Use the conservative public floor and explicit non-representativeness; bind approval to exact frozen content/audience. Publication remains optional. |

## Success criteria and limits

Closure requires evidence tied to packaged/deployed versions for stable-release qualification, all-copy deletion, alert delivery and four useful private weeks. The hourly dashboard must refresh independently. At least one release comparison informs a recorded decision, and each retained field has a purpose or removal decision.

Use the [verification scope](../tools/shared.md#verification-scope), checked Godot runner/configured pool and applicable contracts/required CI. Store sanitized receipts by TELEM step under [telemetry research](../research/telemetry/). A green source test, liveness response or reviewed document does not close hardware, operational or disclosure gates. The UI, transmitted fields, logging and actual retention must agree.
