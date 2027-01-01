# Telemetry status and qualification plan

<a id="transparent-product-telemetry--implementation-plan"></a>

**Opt-in telemetry is implemented and collecting. Stable-release qualification is open.** The receiver and dashboard repairs from the [December field audit](../research/telemetry/field-audit-2026-12-12.md) are deployed. First close the [internal machine and reporting gaps](#telem-30). Qualification also requires elapsed deletion, exact desktop packages, observer cost, a volunteer week and four useful private weeks.

This plan owns the status, dependencies and closure criteria of **TELEM-00…30**. The [roadmap](../../ROADMAP.md) owns priority between projects.

The purpose is to use consenting observations to investigate slow configurations, frame cadence, stock-vehicle use and release changes. The game stays fully usable with telemetry off or the receiver unavailable.

<a id="read-in-this-order"></a>

## Task navigation

| Task | Home |
| --- | --- |
| Find status, dependencies or a TELEM ID | This plan |
| Exclude internal machines and repair release reporting | [TELEM-30](#telem-30) |
| Inspect hardware reporting and qualification | [TELEM-29](#telem-29) |
| Understand a decision and when to revisit it | [Telemetry decisions](../decisions/telemetry.md) |
| Change client admission, lifecycle or transport | [Architecture](telemetry/architecture.md) |
| Change the notice, choice or Settings controls | [Consent](telemetry/consent.md) |
| Change payloads, measurement, retention or report mathematics | [Data contract](telemetry/data-contract.md) |
| Operate ingestion or reporting | [Delivery contract](telemetry/delivery.md) · [Receiver commands](../../services/telemetry/README.md) |
| Operate the dashboard, collectors or archive | [Dashboard tools](../../tools/telemetry/README.md) · [Deployment runbook](../../tools/telemetry/deploy/README.md) |
| Qualify packages, faults or overhead | [Verification](telemetry/verification.md) · [Validation laboratory](telemetry/validation-lab.md) |
| Review and reconcile a GitHub publication | [Publication protocol](telemetry/publication-protocol.md) |
| Reproduce schemas and offline fixtures | [Executable reference](../../research/telemetry/README.md) |
| Read past audits | [Sources](#sources-and-audit-history) |

<a id="decisions-ready-for-implementation"></a>
<a id="phases-and-independently-reviewable-steps"></a>

## Implemented work and evidence limits

"Implemented" means the source exists with fixtures or dated receipts. The last column lists the evidence still missing.

| IDs | Implemented | Still missing |
| --- | --- | --- |
| TELEM-00/01 | [Investigation](../research/telemetry/TELEM-00/README.md), [follow-up](../research/telemetry/TELEM-00-R1/README.md), versioned schemas, adversarial fixtures and an offline reference model. | Nothing. The offline model is not the deployed service. |
| TELEM-02/03 | Consent storage, route and release policy, notice, Home state, Settings and preview. Earlier English and Spanish notices were reviewed. See TELEM-27 for the revised copy. | Exact-package rendering, input, accessibility and failed-save restart checks. |
| TELEM-04/05 | Read-only cadence observer, coarse context, activity projection and slices. Input comes from the active vehicle's controller. | Overhead on matched hardware; evaluator and input attribution across vehicle families. |
| TELEM-06/07 | Memory queue, identical-byte retries, deadlines, single-request sender and byte-exact preview. | Package qualification. Direct-client TLS receipts on three OSes do not replace it. |
| TELEM-08/09 | Strict receiver, transactional deduplication, abuse limits, separate SQLite stores, category-only logs and an independent five-minute purge. | Elapsed retention, restoration and expiry of every copy. |
| TELEM-10/11 | Atomic daily rollup with hourly recovery, day coverage receipts, weekly report, frozen weeks and a durable-intent GitHub publisher. | Closed-week field coverage and one real private publication with reconciliation. |
| TELEM-12…15 | Release activation (v0.3.0, before the planned preview cohort). | Exact packages, volunteer week, release verdict and four useful private weeks. |
| TELEM-16/17 | Private insights v2 with a conservative lower bound; schema 2 with activity evaluator provenance. | Regenerated artifacts and comparison evidence. Backend usage is not a physics-cost benchmark. |
| TELEM-18/19 | Pixel-area resolution bands and five-minute activity slices. | Coordinate-space checks, GPU classification and bias from short or interrupted use. |
| TELEM-20/21/22 | Series admission, suspension, catalogue compatibility check, public compatibility response, outcome counters and [TELEM-22a activation evidence](https://github.com/bultodepapas/OpenRCsimulator/commit/a70d2a8f7c382451a47d6d327a2939a176954348). | A renewed deployment baseline and a receipt for each configured release. |
| TELEM-23/24 | Dashboard, archive, scheduled build, second-host monitor and [TELEM-24c private-access evidence](https://github.com/bultodepapas/OpenRCsimulator/commit/85a2fa98dd2f3028d11de2d9cca0007f960a9b98). | Private field reporting, GA4 setup, longer schedule evidence and acknowledged alerts. |
| TELEM-27 | [Pilot experience](#telem-27--pilot-experience) implemented in the client. Receiver and private dashboard deployed. | Human review of revised notices, package qualification and field coverage. |
| TELEM-28 | [Countries and languages](telemetry/data-contract.md#countries-and-languages) use schema 3 or 4. The receiver has a local country database. | Review both notices and verify address resolution on consenting starts. Measure unresolved estimates after rollout. |
| TELEM-29 | [Hardware](#telem-29) collector in source, schema 4 receiver and private dashboard deployed. | Desktop package and observer cost checks, notice review and pilot coverage. |
| TELEM-25/26 | Proposals only. | See [conditional improvements](#conditional-coverage-improvements). |

<a id="implementation-telem-0211"></a>

### Source map (TELEM-02…11)

| Boundary | Source and checks |
| --- | --- |
| Client policy, observation and delivery | [app/telemetry](../../app/telemetry/) · [contract](../../app/tests/test_telemetry_contract.gd), [admission](../../app/tests/test_telemetry_admission.gd), [queue](../../app/tests/test_telemetry_queue.gd), [service](../../app/tests/test_telemetry_service.gd) and [sender](../../app/tests/test_telemetry_sender.gd) fixtures |
| Product integration | [AppRoot](../../app/app_root.gd), [notice](../../app/ui/telemetry_screen.gd), [Settings](../../app/ui/settings_screen.gd) · [UI checks](../../app/tests/test_telemetry_app.gd) |
| Export admission | [Export plugin](../../app/addons/build_info/export_plugin.gd), [runtime release gate](../../app/telemetry/telemetry_release.gd), [release CI](../../.github/workflows/ci.yml) |
| Receiver and reporting | [Service and tests](../../services/telemetry/README.md) · [contracts workflow](../../.github/workflows/telemetry-contracts.yml) |

## Activation and release checklist

**27 December 2026 · TELEM-29.** Receiver `telem-693c9c90b8a4a989`, the host collector and private dashboard `telem-f4cc87f48338d752` are running ahead of the schema 4 client. The receiver retained its release allowlist including `v0.7.*`, the country database and the existing data directories. All 34 retained catalogues passed before and after activation. The installed receiver accepted 451 offline fixtures for provisional tag `v0.7.3`. Read-only public checks passed for `v0.7.2` and `v0.7.3`. Repeat the gate for the chosen tag.

The [receiver check](../../services/telemetry/README.md#is-data-arriving-telem-20) compared file SHA-256 `527cad915145e3c5c855d7cd66e8bd4fd5d558ba806798c19752e399500a4b9a`. The [public release gate](../../tools/telemetry/release_gate.py) uses canonical JSON SHA-256 `6ee4ea796a468d7e4e5409f3f1e72c6e99e0887b0de78ffe9224ca80ca8f1ebd`. A first activation rolled back after comparing unlike hashes. Use the matching check for each format.

The private HTTPS dashboard and health document matched the rebuilt files at a floor of 22. Receiver checks and scheduled purge passed. Website reporting remains partial pending GA4 dimensions. The daily GitHub archive backup and host export passed after isolating SQLite temporary files. Previous versions are receiver `telem-913668386153eb9a` and dashboard `telem-e3bc9175036880da`. Once schema 4 clients contribute, retain support for their batches and aggregate tables during any rollback.

1. **Receiver compatibility.** Before switching receiver versions, run the retained-catalogue inventory. For each release, run `check-release <tag> --client-schema <file>` on the installed receiver. Configured release CI compares the public compatibility response with the client schema. [Receiver commands](../../services/telemetry/README.md#is-data-arriving-telem-20)
2. **Packages.** Only an official annotated version-tag push may package `OPENRC_TELEMETRY_ENDPOINT`, `OPENRC_TELEMETRY_OPERATOR` and `OPENRC_TELEMETRY_CONTACT`. CI verifies the build identity and configuration of each configured release. For other builds, including manual runs on tags, CI checks all three ZIPs with `python3 tools/telemetry/release_gate.py disabled <zip> …` and rejects any packed `telemetry_release.json`. Shipped binaries keep their endpoint.
3. **Client evidence.** Attach the exact-package consent, network and overhead receipts from TELEM-12, the retained catalogue verdict, monthly classification and [lab isolation results](#telem-30). Keep test submissions out of player figures.
4. **Operations.** Check receiver `status`, admission, suspension, intake counters, rollup coverage and source ages. `/healthz` shows liveness only. The [health workflow](../../.github/workflows/telemetry-health.yml) fails when its endpoint variable is absent.
5. **Incidents.** Use release or global suspension, then the independent purge runbook. A 410 stops an admitted client for its process. `OPENRC_TELEMETRY_DISABLE=1` closes admission locally. [Transport contract](telemetry/architecture.md#transport-contract)
6. **Weekly reading.** After Monday 23:00 UTC, inspect a closed week with `insights` or `report` ([commands](../../services/telemetry/README.md#operations)). Review audience, coverage and the exact artifact before publishing anything.

Changes that need coordination:

- **Godot minor version:** update the generator, client constant and receiver together. Otherwise admission fails closed.
- **New stock vehicle:** add a reviewed wire ID, or it reports as `unknown`. Deploy a receiver that accepts the new schema before tagging. The contract gained Big Gasser 123 and Mega Stick IDs on 16–18 December and Sendero 318 on 23 December, and the receiver has accepted all of them since 24 December. Confirm the installed schema digest after each deployment.
  - **Deployed 24 December 2026:** receiver `telem-a5a08425a95acef9`, schema `292bfdff97a8b20ac4134e14a332b41ace68b811d627a7d49b8d8ede8609050c`, with the `v0.7.*` series and the TELEM-20-R1/TELEM-09-R1 limits. Before the switch, 176 service tests ran on the host (one skipped) and all 31 retained client catalogues were accepted. After a container reboot, the public v0.7.0 release gate passed, and the purge and rollup-retry services ran successfully. `telem-2587f69f3c537435` and `telem-302fde17d80b1810` remain installed for rollback.
- **AppRoot:** renew the [companion source pins](../COMPANION-ARCHITECTURE.md) where they apply.

<a id="completion-plan-telem-1626"></a>

## Open work (TELEM-16…26)

Operations and retention (TELEM-09, 20, 21), reporting (TELEM-10, 16, 17, 24) and package work (TELEM-12) can run in parallel. The volunteer week needs their receipts. Private reports and the four-week gate follow it.

<a id="phase-6--establish-operational-control-and-retention-evidence--p0"></a>

### Operational control and retention

Owners: receiver, operations and release. Highest priority.

| Step | State | Closure evidence |
| --- | --- | --- |
| TELEM-21-R1 | Independent monitor, private inbox and workstation delivery work. A simulated overdue rollup arrived with six hours to recover. | A dated receipt with the deployed build, schema digest, origin, admission state, location, volumes, timers, contact, owners and budget. It separates liveness, intake, completeness and freshness, and lists unknowns. A person acknowledges a stopped-build or failed-source alert without manual forwarding. |
| TELEM-09-R1 | Idle abuse-key expiry, the UTC cutoff and the independent purge are implemented. A [48 h rehearsal](../../tools/telemetry/deploy/retention-drill.md) started on 12 December; it **passed on 14 December**: the synthetic row was erased 47.9 h after receipt and was still absent at 48 h ([receipt](../research/telemetry/TELEM-09-R1/2026-12-14-field-rehearsal.json)). | Cover historical swap, storage extents, proxy logs, snapshots, backups, private artifacts, restored copies and a whole-host outage against the [required lifetimes](telemetry/data-contract.md#retention-and-aggregation-lifetimes). Prove recovery under a blocked reader, disk pressure, restart and timer failure. Limit the snapshot subprocess to the settings it needs. Restore an aggregate without raw data and record who recovered each service and how long it took. If expiry fails, suspend intake and purge independently. |
| TELEM-20-R1 | Catalogue and public compatibility gates are live. An identical retry is accepted at quota with its original expiry. | Qualify HTTPS, proxy trust and rate buckets with 3xx, 401/403, 410, 422, 429 and 503, supported, unsupported and suspended tags, full storage and invalid overrides. Retries stay bounded and payloads are never redirected. Missed-rollup, stale-source and admission alerts reach their owner. [Network matrix](telemetry/verification.md#network-acceptance-matrix) |

<a id="phase-7--correct-reporting-and-make-coverage-explicit--p0p1"></a>

### Reporting correctness and coverage

Owners: receiver and dashboard, with disclosure review.

| Step | State | Closure evidence |
| --- | --- | --- |
| TELEM-16-R1 | The [insights v2 lower bound](telemetry/data-contract.md#operator-only-insights) is live. The headline uses the largest safe disclosed cell. | Cover 19/20 tokens, ten tokens using two vehicles, disjoint and overlapping cells, several receipt days, a withheld remainder, an absent OS table and a fully suppressed week. Never add across cells or releases. Regenerate artifacts from retained cells, label older ones with their counting basis, and make Markdown, JSON and HTML agree. Keep session IDs out of aggregates. |
| TELEM-10-R1 | Day receipts, scheduled rollup recovery and conservative handling of uncertain days are live. Older days without a heartbeat stay unknown. | Quiet, interrupted, missing, overdue and suppressed days stay distinct through JSON, dashboard and comparisons. Cover restart, transaction failure and the last retry before day start +47 h (retries start at +25 h). Measure completion under a representative load. Never rebuild expired raw input. |
| TELEM-17-R1 | Ground input projection and context segmentation are repaired in source. Unknown evaluator provenance is kept. | Map every field to an output, a contract purpose or removal. Label tokens, slices, windows, minutes and absent metrics. Compare only matching schema, GPU/driver, pacing, resolution and exposure. Fixtures with equal average FPS and different hitches must differ. Confirm backend findings with a controlled replay. |
| TELEM-24-R1 | Private GitHub sync runs every six hours. The archive was restored on the second host. | Show continued six-hour refreshes. With an authorized Editor session, register the seven GA4 dimensions, one metric and one key event found by the plan tool (with [WEB-17](website-analytics.md)), then see later events arrive. Test stale credentials, collector fallback, older pushes and Windows time-zone data. Missing, zero, partial, stale and provisional must look different, and a rebuild must not make a stale source look fresh. Watch archive growth. [Dashboard checks](../../tools/telemetry/test_dashboard.py) |

<a id="phase-8--qualify-the-shipped-client-and-close-the-release-gate--p1"></a>

### Package and release qualification

Owners: release, UI/input and performance.

| Step | State | Closure evidence |
| --- | --- | --- |
| TELEM-12-R1 | The Linux v0.5.3 package passed three no-traffic consent cases with software rendering. The repaired client, which needs a fresh grant in each process, is in v0.6.0 and later and has no package receipt. Remembering an answered notice came after v0.6.15. | Use Windows, Linux and macOS assets from one tag. Record digests, schema, notice, evaluator, OS, renderer and device. Review EN and ES at 1080p and native Retina pixels with keyboard, gamepad/radio, large text and assistive technology. Cover untouched, decline, enable, off, restart, unsupported locale, changed notice, disconnected delivery, and denied removal plus replacement of an old grant across a restart. No telemetry before consent or after revocation. Isolated enabled runs must seal and arrive. |
| TELEM-12-R2 | [CPU measurements](../research/telemetry/field-audit-2027-01-01.md#observer-cost) and a [rendered runway diagnostic](../research/telemetry/field-audit-2027-01-01.md#rendered-runway-diagnostic) cover service costs and short paired runs. Rendered release qualification remains open. | At least five alternating off/on pairs per target with the same tape, settings and power state. Record output, drawable and internal pixels. The on case seals observations; the off case stays idle. Meet the [observer and seal budgets and the 1% median cadence limit](telemetry/verification.md#target-hardware-performance-campaign). Show native, selected, domain, stale, missing and unsupported evaluator paths in real summaries. v1 and v2 stay accepted. |
| TELEM-13-R1 | No release or volunteer week is enrolled. W49 lacked seven verified intake dates for v0.5.0 and v0.5.3. | Follow one opted-in release for a named UTC week. Choose one question first, such as excess slow intervals at matched pacing, renderer and resolution. Record intake, rollup coverage, request outcomes and exclusions on all seven days. Rehearse 410, restart, late rollup and purge on a controlled instance. Controlled normal traffic needs zero 429s and under 1% unexpected rejections of received requests, excluding scripted faults. Extend the week if volume is insufficient. |
| TELEM-14-R1 / TELEM-22-R1 | Release CI checks compatibility and packed settings. | Attach tag, reviewer, `check-release`, package, consent, retention and performance receipts. Each gate reads pass, fail or inconclusive. Suspend and purge on a confirmed privacy violation. |

<a id="phase-9--deliver-private-reports-and-act-on-them--p1"></a>

### Private reports and engineering decisions

Owners: reporting maintainer and operations reviewer. Rehearse with synthetic data first; consented reports follow the release gates.

| Step | State | Closure evidence |
| --- | --- | --- |
| TELEM-23-R1 | Frozen weeks fence late rollups. | Choose one approved operator audience, closed week and release. Export a deterministic aggregate-only artifact with coverage, and review exact bytes, destination and digest. Reject open weeks, misleading coverage and unsafe content. Qualify expiry of ledger text, issues, artifacts and restores without losing unresolved publication state. Sparse input gives a valid table or explicit suppression. |
| TELEM-23-R2 | The publisher checks private repository and actor identity and keeps unresolved claims. | Stop older publisher processes, then publish one controlled private issue. Cover lost responses, incomplete discovery, duplicate or edited issues, concurrent attempts, visibility changes and a restored old ledger. An ambiguous create survives a restart without a blind retry. A failure alerts the owner and keeps the last valid report. [Protocol](telemetry/publication-protocol.md) |
| TELEM-15-R1 | Waiting for TELEM-13. | Four consecutive closed weeks, each with a valid private table. Reproduce one lead on a controlled same-tape run before naming a cause, or record a justified no-action decision. Low volume extends the observation; the floor does not drop. Set a quarterly review of field use, expiry and restore. |

<a id="phase-10--improve-coverage-where-the-evidence-warrants-it--p2"></a>

### Conditional coverage improvements

Start one only when the qualified baseline leaves a named decision unanswered and a controlled replay cannot answer it. The December review deferred all further collection.

| Step | Closure evidence |
| --- | --- |
| TELEM-18-R1 | Verify Retina, external-display and scale coordinate spaces; keep unknown where unavailable. Refine GPU families from classification failures that affect a decision. New categories need purpose, notice review and version/grant migration. |
| TELEM-17-R2 / TELEM-19-R1 | Quantify excluded windows and short-flight bias. Profile physics and GPU locally first. A slice change needs partial-slice semantics, quit/offline/revocation/traffic fixtures, compatible notices or reviewed migration, expiry and a report use. |
| TELEM-03-R1 | Admit one locale after fluent notice review and layout/input evidence for both choices, with fail-closed checks. [Locale procedure](telemetry/consent.md#languages) |
| TELEM-25 | Build the [separate manual preview and export](telemetry/consent.md#manual-diagnostics-and-crash-reporting). The player chooses to submit. Cover cancellation, redaction and export failure. Reject token/batch IDs, paths, logs and custom names. Review crash attachments separately. |
| TELEM-26 | Consider public output after four reviewed private weeks. Review overlapping tables, revisions and prior visibility against the full disclosure inventory. Use the conservative public floor, state that the sample is not representative, and bind approval to exact content and audience. Optional. |

## Decisions that bind new work

The [decision record](../decisions/telemetry.md) holds the reasons. Keep these unless you revisit it:

- A small Godot adapter, an operator-controlled receiver, memory-only delivery and fail-closed admission.
- Transactional deduplication, separate raw and aggregate stores, atomic rollups and independent source clocks.
- Keep the [receiver and dashboard disclosure rules](telemetry/data-contract.md) distinct. Show suppressed, empty and missing input differently.
- Insights stay with the operator. Any publication binds an exact reviewed digest and audience.
- Collection data can point to an investigation. A controlled replay supports the performance decision.
- Current receiver traffic gives no reason to add capacity. Measure job duration and peak memory first.

## Audit findings that still need evidence

Source repairs exist for every item below. **Do not reopen them as unimplemented work.** The original U1–U5 and R1–R6 findings are closed the same way: their remaining checks are the gates above.

| Finding | Repair | Remaining gate |
| --- | --- | --- |
| TA22-R01 | Integral JSON numbers normalized for reducers. | Deployed; keep it in compatibility checks (TELEM-20). |
| TA22-C01…C05 | Context changes, epoch rotation, crash counts, pause ownership and observation age. | Exact-package behavior and OS suspension (TELEM-12). |
| TA22-R02 | Publisher claim coordination. | Stop old publishers and rehearse (TELEM-23). |
| TA22-O01 | Monitor passes on warnings and recovery. | Acknowledged alert (TELEM-21). |
| TA22-O02 | Safe credential storage permissions. | Check existing operator credentials and the installed path. |
| TA22-O03/O04 | Archive restore and UTC timers. | Schedule continuity and restores (TELEM-24). |
| TA22-H01/L01 | HUD height reading and recording staging. | HUD and Windows recording acceptance stay with those owners. These are not telemetry fields. |
| TA22-R2-F01 | Error-only runs now [seal](../../app/telemetry/telemetry_service.gd). | Exact-package check (TELEM-12). |
| TA22-R2-F02 | Input follows the active vehicle family. | Packaged device input on each target (TELEM-12). |
| TA22-R2-F03, F05, G02 | GitHub merge, GA4 dates and GA4 row validation. | Stale and conflicting sources (TELEM-24). |
| TA22-R2-F04, G01 | Retry at quota; invalid rate settings refused at startup. | Network and quota cases (TELEM-20). |
| TA22-R2-O01, O03 | Lower reducer memory; streamed archive reads. | Load and archive growth (TELEM-10, TELEM-24). |
| TA22-R2-O02 | **Partial.** The service skips early expiry scans, encodes each batch once and reads the physics backend only at summary start. | Qualify the remaining AppRoot context cost and large batches on exported builds (TELEM-12-R2). |

## Success criteria

Closure needs evidence tied to packaged and deployed versions: stable-release qualification, deletion of every copy, delivered alerts and four useful private weeks. The hourly dashboard refreshes on its own. At least one release comparison informs a recorded decision, and every retained field has a purpose or a removal decision. The UI, transmitted fields, logs and actual retention must agree. Green source tests or a liveness response do not close hardware, operational or disclosure gates.

Store sanitized receipts by TELEM step under [telemetry research](../research/telemetry/).

<a id="telem-27--pilot-experience"></a>

## TELEM-27 · Pilot experience

1. Define a closed, versioned milestone event and a new English and Spanish notice. Keep prior declines, session-only consent, the internal-build veto, the exact preview and existing upload limits. Reject unrecognized fields and keep v1/v2 readable.
2. Follow the first eligible stock fixed-wing runway activity within ten minutes of admission. Distinguish an observed Home choice from starting with the current selection. Count first takeoff, 30 and 120 airborne seconds on that flight, successful landing and a subsequent takeoff. Track the first accident phase and observed reset or return to Home separately. Never infer quitting from a missing upload.
3. Reduce ordered receipts once per consenting start within the same release, temporary token and UTC receipt day. Publish only private aggregates above the configured floor. Compare by first aircraft and input separately. Show sample coverage and loss limitations alongside conversions.
4. Check the projection, consent boundaries, rotations, slices, disorder, disclosure and desktop/mobile rendering with synthetic observations. Roll out the compatible receiver before enabling a new client. Verify the revised notices and exact packages before shipping.

Follow-up measurements need separate evidence. Use controlled replay to qualify impact, stall and control-state measurements before assigning crash causes. Evaluate load time, camera, scenario and graphics changes against the payload budget. Cross-launch loyalty would require a separate choice and design for local history. This observer stores no cross-launch activity.

<a id="telem-29"></a>

## TELEM-29 · Hardware and performance reports

**Receiver and dashboard live. Client pending release and desktop qualification.** The [data contract](telemetry/data-contract.md#hardware-detail-in-schema-4) owns field definitions, provenance and limits. The [private Hardware tab](../../tools/telemetry/README.md#tabs) compares previously retained observations and new reports. Use the results to choose test PCs and investigate sustained flight below 60 FPS at 1080p or higher.

| Step | Implemented | Remaining evidence |
| --- | --- | --- |
| 29A | Monthly mix across compatible releases, per-release flight performance and weekly fallback for older snapshots. | Record contributing days, unknowns and withheld groups when comparing weeks with months. Historical observations cannot supply discarded models. |
| 29B | Post-grant hardware classification and display, rendering and settings bands. | TELEM-18-R1 desktop comparisons on Windows, Linux and macOS, including dual GPUs, integrated graphics, VRAM variants, Retina, external monitors and dynamic scaling. Add platform adapters or driver branches only after validating active-device attribution. |
| 29C | Closed schema 4, revised notice, generated catalogues, receiver compatibility and private aggregates. | Follow the [activation checklist](#activation-and-release-checklist). Review English and Spanish consent, preview, network, retention and package receipts. Measure payload and observer cost. Keep the receiver compatible with shipped clients during rollback. |
| 29D | Automatic 1080p flight by GPU generation or model and pacing, with exposure and frame interval histograms. | Review overlapping tables, lost starts and missing windows. After four complete pilot weeks compare useful groups, classification coverage and costs against 29A. Merge sparse groups, remove unused fields and reproduce suspected regressions with matched replays before tuning defaults. |

### Desktop classifier checks on 27 December 2026

Isolated checks using Godot 4.8.beta2.cafc17a19 ran in 1920×1080 windows with uploads disabled. All three reported a 1080p window and estimated 3D area. Screen area was measured separately.

| System | Renderer | Observed categories |
| --- | --- | --- |
| Windows 11, GeForce RTX 3090 | Vulkan Mobile | Discrete RTX 30, RTX 3090, 2160p display class. Dedicated capacity unknown. |
| macOS 27, MacBook Air M1 | Metal Mobile | Laptop, Apple M1, unified memory. The 2560×1600 Retina display falls in the 1440p area class. |
| Linux, Xvfb and llvmpipe | OpenGL Compatibility | Software rendering, unknown model and refresh rate. The driver rejected VSync changes. |

These checks cover classification only. Physical Linux GPUs, dedicated memory capacity, observer cost and final packages still need separate evidence.

<a id="telem-30"></a>

## TELEM-30 · Internal machine exclusion and release evidence

**Implementation and remaining gates.** See the [implementation receipt](../research/telemetry/field-audit-2027-01-01.md#implementation-receipt). The [January field audit](../research/telemetry/field-audit-2027-01-01.md) found a gap in manual launch protection and missing monthly fleet coverage. Reporting is repaired. Hold external-player comparisons until every lab launch path passes. Continue monitoring receiver operations separately.

### A · P0 · Keep all internal runs out of production

The lab operator owns the inventory and deployment. The client owner owns admission. Cover Uranio and Primis game guests, both MacBooks (Ángela and Ángel), Megatrón, DEVIL, every interactive account, runner, VM template and clone. Inventory actual game launch environments separately from the receiver hosted on Primis. Leave receiver intake and reporting online.

1. Use the [lab installers](../../tools/telemetry/deploy/README.md#lab-client-isolation) to make the existing [disable flag](telemetry/architecture.md#admission-and-lifecycle) persistent for desktop login, terminal, SSH, CI, queue workers and child processes. Include Windows Explorer and macOS Finder. Refresh long-lived workers and login sessions during an agreed maintenance window. Shell profiles alone miss GUI launches. Require a verified launch environment before running older public packages.
2. Maintain a local disable marker outside game preferences and the install folder. Check it before service construction, consent access, hardware sampling or queue creation. An installed marker or inaccessible policy root vetoes production before consent. Check each managed account with the ordinary disable flag cleared in an isolated fixture. Keep the environment veto independent. Allow synthetic qualification only in a separate debug build locked to loopback. Never embed the lab policy in public packages.
3. For already shipped binaries add a per-device outbound block for the telemetry destination where supported. Validate the rule with traffic intercepted locally. Avoid shared IP ranges, hardware matching, machine identifiers and server-side household filters. Verify downloads, updates and receiver operations still work. If an old binary cannot be isolated, restrict it to an isolated test environment.
4. Make onboarding and post-update checks mandatory before lab use. Test cold boot, direct double-click, shell, queue, historical consent file, attempted Enable, renderer restart, binary upgrade and a cleared flag with the local policy present. Use an isolated network with a local sink. Require **zero attempted production requests**, zero queued events and no product service on blocked paths. A firewall denial alone fails the client test. On an unmanaged control, prove off before consent, delivery after consent to loopback and immediate stop on withdrawal.

Keep dated per-host results private. Record OS, package digest, launch path, policy state and result. Start the first eligible full UTC day after the last host passes and any old processes exit. Mark older periods as origin unverified. Never infer or delete suspected lab rows. A failed check suspends comparisons from the last known good check until requalification. Keep the outbound block and disable flag during rollback.

### B · P0 · Make missing releases visible

The reporting owner replaced the hard-coded fleet cutoff in [snapshot.py](../../tools/telemetry/snapshot.py) with an explicit compatibility decision per series. Review activity, crash, vehicle, cadence and hardware definitions independently across schemas 2 and 4. Keep unreviewed releases separate and visible with a reason. Pool only reviewed equivalent metrics. Preserve the existing disclosure floor and conservative overlap rules.

Test v0.7.2, v0.8.1, v0.9.0, a future stable tag and an XR preview with synthetic fixtures above and below the floor. Require every eligible release to appear or explain exclusion. Distinguish no data, partial coverage, suppression and unsupported classification. Verify the rendered selector and monthly totals against fixtures. Rebuild December privately from retained aggregates, preserve the prior snapshot and label the correction. Never reconstruct expired raw data.

### C · P1 · Detect loss and qualify each release

- **Operations** should report intake continuity, service starts, terminal outcomes, rollup completion, purge age and dashboard freshness together. Alert on an unexpected restart, any schema refusal or storage failure, overdue purge, a missing closed-day rollup after recovery, or a skipped health probe. Review partial dates daily. Correlate duplicates with deployments before changing retries. A quiet day alone warrants investigation only.
- **Release engineering** should extend the [activation checklist](#activation-and-release-checklist) with a retained-tag fixture receipt, an explicit reporting classification and the lab isolation result. Check the exact candidate digest before shipping. Rehearse restart, timeout after commit, retry, suspension and rollback on an isolated receiver. Require one stored batch per accepted ID, no double-counted activity and visible failure status. Preserve historical partial flags.
- **Client and QA** should replay identical short and long flights on Windows, Linux and macOS. Include quit at 15, 60, 299 and 301 seconds, Home, crash, landing, second takeoff, offline recovery and consent withdrawal. Compare eligible simulated time with summarized, queued, acknowledged and rolled-up time using local test counters only. Explain every gap. Test a shorter first summary against the current five-minute baseline if early exits lose material exposure. Measure bytes, frame cadence and observer cost before adoption. Keep memory-only delivery and nonblocking exit.

### D · P2 · Decide when the sample supports action

Start TELEM-13-R1 after isolation and reporting pass. Follow one release for seven verified UTC days with all rollups complete. Compare matched release ages and notice versions. Track steady-flight exposure, excluded gaps and slow intervals at matched renderer, pacing and resolution. Report pilot milestones only where eligible starts and follow-up are observable. Show uncertainty for missing follow-up. Review translated notices with humans before expanding eligible locales. Do not collect refusal or pre-consent events.

Apply TELEM-15-R1 for four useful closed weeks. Extend observation when cells are sparse. Keep the dashboard at its default 22 session-days for this assessment. Require controlled reproduction before changing game defaults. Record an inconclusive result when coverage fails.

## Sources and audit history

- [1 January 2027 field audit](../research/telemetry/field-audit-2027-01-01.md)

- [12 December 2026 field audit and deployment receipt](../research/telemetry/field-audit-2026-12-12.md)
- 22 November: [repairs](../research/telemetry/TELEM-AUDIT-2026-11-22/scope-and-remediation.md) · [second pass](../research/telemetry/TELEM-AUDIT-2026-11-22/second-pass.md)
- [21 November](../research/telemetry/TELEM-AUDIT-2026-11-21/README.md) activation and v0.3.2 packages · [19 November](../research/telemetry/TELEM-AUDIT-2026-11-19/README.md) hosting
- [TELEM-02…11 receipts](../research/telemetry/TELEM-02/README.md) · [integration receipt](../research/telemetry/TELEM-00-R1/verification.md#main-integration)
- The November 22 [first](../../research/telemetry/audit-2026-11-22/evidence/source-inventory.json) and [second](../../research/telemetry/audit-2026-11-22/round2/evidence/source-sha256.json) inventories hash source `7940a4081e10994f34c858c4acac3d7a1a271464`. Keep them frozen; they do not certify current files.
