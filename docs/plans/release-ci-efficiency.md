# Release and CI efficiency plan

**PT1-CI-00 through PT1-CI-07.** CI and export maintainers own scheduling and coverage. DT-08/08a owns artifact provenance and promotion. Test, visual and native owners retain their acceptance criteria. The roadmap sets project priorities. [Roadmap gates](../../ROADMAP.md#execution-order-and-release-gates) · [CI commands](../../tools/ci/README.md) · [Release sequence](../TOOLS.md#release-sequence)

## Proposed rollout

The [December audit and measurements](../research/release-readiness/PT1-CI-00/ci-audit-2026-12-16.md) set the order below. The [current policy](#current-event-and-gate-policy) describes the implementation. Keep the full control until the experiments qualify. Restore the production baseline before evaluating skips. Review and roll back each change separately.

**Implementation status.** The workflow includes early source diagnostics, independent required fixtures, selected specialist gates, conditional PR export, annotated tag binding, case accounting and the mass trace mutations. The [manual trials](../../tools/ci/README.md#manual-diagnostics-and-scheduling) cover two visual runners, bounded unit diagnostics, transfer and Mac package launch. Hosted trials, UI and saved-settings qualification on the Mac, per-assertion coverage and performance acceptance remain open. All production and prototype skips remain disabled. Repository rules and main cancellation policy are unchanged.

### 1. Surface source failures before expensive work

**P0 · PT1-CI-00/01/02 · CI, AFC and D11g owners.** First restore the failing production baseline with the [companion](../../tools/companions/README.md) and [D11g](../research/aero-consistency/D11g/README.md#r02-provenance-qualification-for-v4) procedures. Never repair identities automatically. Compare both owner checks against the last good revision, the first broken one and the repaired tree.

- Run source, UID, version and notes checks immediately after checkout. In the same job report **all** mismatched guarded inputs with expected and actual identity, owner and reproduction command. Check the complete behavior manifest and D11g inventory even on subsequent pushes to unrelated paths. Start in observation mode. A changed digest can have a valid alternative derivation. Block early only when the owning admission rule proves refusal. On uncertainty run the owner check. Keep checked engine validation, independent oracles and numerical controls.
- Pilot the CI and Linux queue fixtures as independent required jobs. Keep policy selection in the trusted path and the fixtures in the aggregate. Reject a failed fixture even if downstream work passed. Isolate the queue process crash with verbose test IDs, fault traces and a bounded timeout. Keep the current layout if extra checkout and failure costs exceed the benefit.
- Publish a step summary immediately per failing job with the first failing case, owner, source, setup versus assertion, reproduction command and compact evidence link. Distinguish follow-on JUnit and aggregate failures from new defects. Emit an explicit incomplete verdict for interrupted shards. Track elapsed time from push and from runner start separately.

**Exit.** Replay the [observed cases](../research/release-readiness/PT1-CI-00/ci-audit-2026-12-16.md#why-main-stayed-red) and isolated mutations in both directions. Target a diagnostic within five minutes of runner start for known source refusals. A proven refusal must fail the aggregate before expensive jobs start. A fresh valid input, a legitimate new derivation and a valid receipt must still reach the expected suite.

### 2. Make publication intent and required outcomes agree

**P0 · PT1-CI-06 / DT-08/08a.** Limit the writing job to a push of an annotated version tag in the intended repository. Align preflight, exporter, publisher, watcher and guide. Verify the remote tag object, name and peeled commit again at promotion. A manual dispatch on a branch or tag should rehearse qualification with read-only permissions. Test lightweight, moved, nested, wrong-name and version-mismatched tags, a manual tag dispatch, two tags on one commit and a late failed visual after successful export. Keep strict version matching for the requested release. Decouple main candidate identity from unrelated exact tags without changing local build identity accidentally.

Before creating a tag, reuse the same source diagnostics locally on the frozen tree. Include the [affected generated consumers](../../tools/release/README.md#check-generated-consumers) and pinned dependencies. Rehearse the v0.5.2 drift cases and v0.6.2 companion refusal without cutting new tags. Track first-attempt tag success separately from recovered releases. Keep the complete hosted tag run and post-publication verification.

For each desktop ZIP, map actual launch coverage to the [desktop contract](../DESKTOP-DELIVERY-PLAN.md#current-delivery). Fill the Mac gap first with an isolated launch of the exact bundle on macOS. Exercise Home → Ugly Stik flight → pause → resume → exit, record the actual backend and package digest, and repeat with saved settings. Distinguish a hosted launch from Gatekeeper, radio, rendering and target-hardware acceptance. Reuse existing Linux and Windows evidence wherever it exercises the same boundary.

Document NK-4 Windows as required and distinguish the watcher's terminal jobs from their dependencies. Reconcile the successful [NK-13 runs](../research/release-readiness/PT1-CI-00/ci-audit-2026-12-16.md#boundaries-that-affect-a-release) with current kernel inputs. Promote UBSan on selected changes and full runs using the [owner recipe](../../research/native-kernel/README.md#c-development-tools-nk-3). Test missing, failed, cancelled and unexpected skips plus a valid exclusion.

Rehearse tag update/deletion restrictions, bypasses and withdrawal before enabling repository rules or release immutability. Keep direct main pushes available under current policy. If adopting protected PRs, require the stable aggregate after observing it on forks and merge commits. Never require an entire path-filtered workflow. A merge queue also needs end-to-end `merge_group` support.

### 3. Select work by proven dependencies

**P1 · PT1-CI-01/02.** Replace the single shadow toggle with per-domain activation in [policy.py](../../tools/ci/policy.py). Print the proposed and effective jobs, forcing paths and reason on each run. Recompute both in the aggregate. Introduce one row at a time after the [selection controls](#safe-selection-contract). Continue to report the latest passing production SHA and any unresolved production failure separately from narrower outcomes.

| Proposed event or change | Required work after qualification |
| --- | --- |
| Audited prose only | Preflight, policy fixtures, changed and inbound links, aggregate. Audit the four [observed shadow guides](../research/release-readiness/PT1-CI-00/ci-audit-2026-12-16.csv) for generators, hashes and imports first. Add paths individually. No blanket Markdown or directory rule. |
| Website only | Locale generation, browser/download checks and link checks. Audit root README download edits separately. The [REVOC logo](../../tools/skins/build_vehicle_paints.py#L1186-L1195) feeds shipped Avanti paint. Route it to production and a pinned paint freshness check. |
| Frozen prototype only | Type, unit, capture and browser checks on prototype, lock, runtime pin or harness changes. Isolate Playwright dependency setup from unrelated feeds. Keep prototype code frozen. |
| Specialist tooling or standalone shadow lab | Exercise the affected OS matrix and shared consumers. Require disjoint input proof before dropping production. Kernel, Stik producer, shared runner and build inputs force the union. |
| Production PR | Full app, native, visual and affected specialist checks. Add package rehearsal for export, manifest, engine, packaging or platform-admission changes in a read-only context. Preserve same-PR supersession. |
| Production main | Full checks and package qualification. Keep distinct results per push. Never infer a pass from a nearby tag. |
| Version tag, manual full control or uncertain impact | Full suite and exact packages. Only a qualifying annotated tag push may promote. Policy errors block. |

Use the union for mixed changes. A docs-only pilot must leave site and prototype skips disabled. Test a logo-only diff, shared locks, renamed guides, unknown inputs and an invalid receipt. Keep a force-full route and run periodic full controls on the same tree during rollout. If a narrow green would hide an unverified production change since the last trusted full run, carry forward the unverified paths or force full scope. A known unresolved source refusal stays red.

**Push bursts.** Keep a result for every main push. Model batching related commits and replacing pending downstream work against recorded arrival times without cancelling live jobs. Actually replacing pending work would end per-push qualification. Treat it as a separate policy decision requiring review of branch protections, reporting and recovery. A candidate must keep immediate checks per push, mark superseded work incomplete, cover the entire range from the last verified ancestor and guarantee a full run on a stable tip. Missing ancestry forces full scope. Keep tags and manual runs independent.

### 4. Close gaps and remove measured duplicate work

**P1 · PT1-CI-02/04/05.** Add [mass trace mutations](../../app/tests/test_mass_trace_contract.py) explicitly to source checks and require their completion. Inventory runtime cases with stable IDs, backend, expected failures and result. A missing case or a green JUnit file after a failed shell gate must fail. Keep unit fail-fast by default. Offer bounded diagnostic continuation after a first failure only if later failures remain visible and no success receipt can be written.

- Align [GOD TEST](../../.github/workflows/godtest-tooling.yml) triggers with its actual imports and wrapper changes. Compare Windows case IDs, skips, dependencies, checkouts and logs against [queue tests](../../.github/workflows/testqueue-windows.yml) before assigning one Windows invocation. Preserve process containment and optional-dependency coverage. Audit fixed-brake Python discovery the same way. Leave cheap duplication in place if removing it adds more complexity than it saves.
- Reuse specialist jobs inside the aggregate when blocking their affected changes. Start with deterministic offline contracts for changed tooling, receiver and platform inputs. Keep receiver uptime, evidence collection, experimental renderers and hardware campaigns outside promotion. Make manual and automated results distinguish software, packaged-device and real hardware evidence.
- Measure sparse checkout for isolated tooling and the verifier, retaining the full Git comparison and all roster inputs. Compare compression levels 0 and 6 for precompressed ZIPs, then Windows-only transfer with the same-run checksums bound to the verified producer and six-file publication manifest. Set retention by consumer and retry window. Preserve compact logs, complete failure evidence and release inputs. Defer cross-run binaries and shared mutable imports.

### 5. Shorten the measured critical path

**P1 · PT1-CI-03/07.** Instrument the Home → Fly → Pause capture at load, first flight frame, freeze, save and exit. Compare passing and timed-out logs under the same renderer. Exercise a delayed success and a real stall before adjusting the bound. Keep both languages and the existing visual assertions. Do not turn timeout into a passing retry.

First resolve the [visual equivalence gaps](#visual-partitions). Then compare two isolated runners in shadow mode against the same full control. One runs ground, quality and scenario. The other runs vegetation, core, UI and terrain/atmosphere. This divides the observed phase seconds about 52/48 before extra setup. It is a scheduling hypothesis. The current one-group command and reducer need explicit grouping and receipt tests. Preserve paired views, shared scenario history, mutation boundaries and complete diagnostics. Reject any unexplained difference or missing case. Count queue, extra imports, transfer and reducer costs.

**P2 · PT1-CI-04/07.** Recompute the critical path before splitting integration or increasing unit concurrency. Test weighted assignment of the existing eight shards first. The combined integration flag also routes helicopter oracles and parse exclusions. Reconcile that pairing across all jobs before any split. Keep the [qualification budgets and rollback](#qualification-budgets-and-rollback) below. Do not claim a full-suite speedup from cancelling runs or running fewer cases.

<a id="1-assessment-and-priorities"></a>

## What the evidence establishes

The October audit recovered `ci/local-checks`. Its blanket Markdown exclusion, separate prototype workflow and native prerequisites are obsolete. Run `41211622610` verified a three-platform export and independent six-file transfer. The aggregate rejected two failed unit shards. [Proposal and source](../research/release-readiness/PT1-CI-00/README.md#source-identity-and-recovered-proposal) · [Candidate and verification](../research/release-readiness/PT1-CI-00/README.md#completed-hosted-candidate)

On 2026-11-29, main `259165077` passed combined integration, eight unit shards, full visuals, native checks, export, Windows package qualification and `CI required`. This branch run skipped publication. The separate Windows queue workflow also passed. [Main CI](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46246716129) · [Windows queue](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46246716070)

At `9b6f00d0`, the publication-fixture rebind accepted typed checkpoints and events from complete Linux attempt 1 and Windows attempt 2 under its declared one-repeat policy. Windows attempt 1 failed the historical comparison and remains recorded. The focused water/audio check used reference flight physics. The queue repair still detects failed deletion. [Fixture cohorts and reproducer](../research/release-readiness/PT1-CI-00/publication-rebind-2026-11-29-evidence/README.md) · [Water and audio](../research/release-readiness/PT1-CI-00/water-checkpoint-2026-11-29.md) · [Queue failure controls](../research/release-readiness/PT1-CI-00/windows-reclamation-2026-11-29.md)

<a id="2-target-event-and-gate-policy"></a>

## Current event and gate policy

**PT1-CI-01.** The selector records recommended and required jobs after preflight. Production and the frozen prototype remain mandatory in shadow mode. Site selection is active. `CI required` uses `always()` to evaluate dependencies after failures, recomputes selection from Git and the event, checks job outcomes and reconciles parse/unit receipts. Optional manual visual, Vulkan and publication-fixture experiments sit outside the aggregate. [Workflow](../../.github/workflows/ci.yml) · [Selector and verifier](../../tools/ci/policy.py) · [Roster checker](../../tools/ci/phase_roster.py)

| Event | Scope today | Packaging and publication |
| --- | --- | --- |
| Pull request | Production, prototype and selected site checks. Cancel superseded runs of the same PR only. | Export and Windows launch for packaging, engine or platform changes and forced full runs. Fork permissions are read-only. |
| Push to `main` | Same selection, including on audited docs changes. | Candidate export and Windows package check. |
| `v*` tag or manual dispatch | All three domains. Main, tag and manual runs have unique run groups. | Export and Windows package check. Only an annotated version-tag push in the official repository may publish after all required jobs pass. |

### Safe selection contract

Only ten named guides qualify for a docs-only recommendation. `check_docs.py` checks their new local links and previously valid links broken by changed targets. Timber and X8 hash source READMEs. The fuel-document builder consumes a plan. After activation, eligible docs/site/prototype-only changes would run preflight and their respective document, locale/download or prototype checks without export. Mixed site/prototype changes require both domains. Shared, production or unknown paths select all three. [Document checker](../../tools/ci/check_docs.py) · [Website checks](../../site/README.md)

The v3 selection receipt is data. It records source/event/ref, base/head, changed paths, reason, policy hash and required jobs. Verify both PR merge parents and compare against the first. Compare a main push’s `before` with its checked-out `after`. Use full SHAs, NUL-delimited paths and `--no-renames`. Unavailable comparison history after an authorized fetch, empty diffs, zero bases, mismatched comparison metadata, deletions, mode changes, new executables and nonregular files force full scope. Existing executables edited in place follow ordinary path rules. Preflight/classifier errors or invalid receipts block the aggregate. Required jobs must succeed. Only explicitly excluded dependencies may skip.

Retain five representative full-shadow changes before enabling skips. Cover docs/site/prototype/runtime, mixed changes, tags, dispatches, fork PRs, hashed or renamed Markdown, unusual pathnames, multi-commit pushes and moved merge parents. Test classifier failure, each required job missing/failed/cancelled/skipped and a valid intentional skip. Activate audited docs first, then site/prototype with their workflow, generator and lock dependencies. Retain a force-full control and the always-running aggregate. The October inspection found no main protection or repository rulesets at that time. Inspect actual rules, observe `CI required` alongside existing checks, rehearse rollback and verify migration before retiring any legacy requirement. A merge queue requires tested `merge_group` coverage. [Dated settings inspection](../research/release-readiness/PT1-CI-00/README.md#implementation-follow-up)

<a id="3-reduce-execution-while-preserving-coverage"></a>
<a id="5-implementation-sequence-and-acceptance"></a>

## Implementation contracts

### One inventory, existing runners

**PT1-CI-00 and PT1-CI-02.** Inventory command, arguments, environment, fixtures, platform/backend, owner, assertions, outputs and completion. For each removal, name the defect and the surviving check that catches it. Preserve independent references, negative controls, different user states, real-engine diagnostics, optional-resource checks and separate expected-failure logs. Physical-pending exceptions cover only the named Stik rudder/sideslip and R02 yaw cases. [App runner](../../app/test.sh)

The shared source phase kept 17 original generator commands and removed nine duplicates. Full runs execute six helicopter tests once with all five independent oracle arguments. Standalone source/integration retains the six comparisons. One hosted inventory reconciled 867 unit scripts and 13 support/import invocations. The shell inventory now includes section outcomes and expected CLI exits. Per-assertion evidence and comparable visual/integration timings remain open. Improve existing tests before adding scheduling infrastructure. Remove redundant setup before reducing case matrices or settling waits. [Source checks](../../tools/ci/check-sources.sh) · [Timing inventory](../research/release-readiness/PT1-CI-00/README.md#unit-invocation-timing-inventory)

Local `quick` checks source identities and runs fixtures. `full` adds the app, visuals, website and prototype. `release` checks installed Windows/Linux ground-native, Linux NK-3 and Windows NK-4 receipts before full checks and export. Each mode reports its omissions. Publication belongs to the hosted tag gate. [Local entry point](../../tools/ci/README.md#local-entrypoint)

### Integration and unit execution

**PT1-CI-04** uses shared source checks and the timing inventory. Source/offline, parse and runtime/CLI/trace/replay phases can run separately. CI schedules combined integration and eight modulo unit shards. Required unit execution plus explicit parsing covers every discovered GDScript. Standalone integration/parse parses all scripts. Receipts reject missing, duplicate, wrong-shard or drifted coverage. Runtime failures propagate under keep-going. The local default runs every phase and unit. [App phases and receipts](../../tools/ci/README.md#app-phases-and-coverage)

For balancing, persist one assignment for execution and fixed-brake history setup. Include new tests with conservative estimates. Reject invalid/empty shards. Compare descending observed cost with stable case-ID ties against modulo. Isolate profiles, imports, native libraries and outputs before adding concurrency. Adopt split scheduling or balancing only with equivalent coverage and measured gains.

### Imports and dependencies

**PT1-CI-05.** Editor caches use audited paths keyed by OS, architecture and pin. Preserve standalone and fresh pre-schema imports. Same-job reuse requires a successful import with matching checkout, engine and inputs. Require matching cold/warm coverage and invalidate reuse for changed pins, locks, sources or native receipts. A cache miss must work correctly. Keep mutable imports, preferences and native build trees private. Adopt reuse only when setup savings exceed transfer and verification costs.

<a id="visual-execution-is-the-main-latency-opportunity"></a>

### Visual partitions

**PT1-CI-03.** Full capture remains required. Manual `visual_shadow` compares seven groups distributed across two runners with that run’s full capture. The reducer checks source/run/engine/configuration, milestones and output hashes. Missing, duplicate or stale groups fail. Its result is `production_qualified: false`. Two hosted comparisons found image/data differences. Keep private checkouts, profiles and output roots, one renderer per host and paired comparisons together. [Capture contract](../tools/graphics.md#visual-capture-suite)

Before using the aggregate to replace the full job, prove exact-once coverage, reconcile structured metrics, scenario history, mutation outputs and cross-runner llvmpipe effects, and retain failure diagnostics. Preserve historical baseline sizes and frame counts. Check current readability at 1080p first, then higher resolutions, then 720p. Apple Silicon Retina acceptance uses native display pixels. Software-rendered image checks and target-hardware performance require separate evidence. [Display policy](../../AGENTS.md#display-resolution-priorities)

<a id="4-release-improvements"></a>

## Export and tag promotion

**PT1-CI-06.** Preflight checks clean source, pins and tracked, nonempty UID sidecars. Tags require an annotated object, valid grammar, matching version/commit and tracked notes. After Linux/Windows ground-native builds and NK-3 Linux/NK-4 Windows prerequisites, export runs alongside app and visuals. Linux and Windows qualify the actual package executables on their own OS. The universal Mac ZIP uses reference physics. Tag promotion requires `CI required`, `export` and `native-kernel-windows-package` to succeed. Test that a late unit/visual failure blocks promotion after successful export. Keep main verification independent of nearby tags. [Desktop delivery](../DESKTOP-DELIVERY-PLAN.md#current-delivery)

The trusted tag job serializes publication per tag and promotes the same run’s bytes. Inspect final archives/native receipts, reject source/input drift and verify exactly six files against independent commit/tag/run/repository expectations. Publication requires manifest v2 with the Mac receipt bound inside its ZIP. Historical v1 verification covers integrity only. Recheck the remote tag object, name and peeled commit, use `--verify-tag` and verify downloads. Only identical assets, hashes, title/notes and published/prerelease state permit a no-write retry. A moved tag, partial draft, missing/extra/changed file or metadata mismatch stops promotion. Use fresh staging and retain failures. Cross-run reuse stays deferred pending trusted producer/promoter identities, qualifying event/commit/tag, immutable artifact ID/digest, successful checks and retention. Coordinate package changes with DT-LNX-02 and DT-08/08a. [Release contract](../../tools/release/README.md#export-and-transfer-contract)

<a id="6-measurement-stopping-rules-and-rollback"></a>

## Qualification, budgets and rollback

**PT1-CI-07.** Use five comparable baseline/candidate full runs with equivalent cases and verdicts. Record run IDs, elapsed time including queue, critical-path execution, summed job minutes, setup/import, artifact bytes, first failure and cancelled work. Report min/median/max and cold/warm conditions. Billing also depends on runner class, multipliers and retries. Five runs cannot establish a reliable p95. The October observations used different commits. The matched performance campaign remains open. [Timing evidence](../research/release-readiness/PT1-CI-00/README.md#observed-actions-execution-times)

| Provisional objective | Acceptance |
| --- | --- |
| Known source refusal | Actionable diagnostic within 5 minutes of runner start, and no expensive jobs launched on a proven refusal |
| Audited docs only, after activation | Within 5 minutes without Godot/native/export jobs |
| Full suite | At least 30% lower median critical-path time and 20% lower median summed job minutes |
| Eight unit shards | Slowest duration / mean at most 1.25 |

Preserve the full control and unpartitioned local defaults. Roll back any selector/partition that omits a case, skips without justification, changes a verdict, mismatches a manifest or bypasses publication dependencies. Preserve physics goldens, failed attempts and negative controls. Never auto-quarantine or treat a successful retry as a clean result. Adopt optimizations separately and retain the simpler schedule when runner minutes exceed budget. Update operating guides after qualification and the policy’s named input before retiring this plan.

<a id="7-platform-references"></a>

## Platform references

Pin Actions and record the exact `actionlint` version when validating workflow changes. See GitHub’s [required checks](https://docs.github.com/en/enterprise-cloud@latest/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks), [concurrency](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency) and [dependency cache scope](https://docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching).
