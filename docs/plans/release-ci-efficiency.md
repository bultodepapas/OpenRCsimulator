# Release and CI efficiency plan

**PT1-CI-00 through PT1-CI-07.** CI and export maintainers own scheduling and coverage. DT-08/08a owns artifact provenance and promotion. Test, visual and native owners retain their acceptance criteria. The roadmap sets project priorities. [Roadmap gates](../../ROADMAP.md#execution-order-and-release-gates) · [CI commands](../../tools/ci/README.md) · [Release sequence](../TOOLS.md#release-sequence)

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
| Pull request | Production, prototype and selected site checks. Cancel superseded runs of the same PR only. | No routine export. Fork permissions are read-only. |
| Push to `main` | Same selection, including on audited docs changes. | Candidate export and Windows package check. |
| `v*` tag or manual dispatch | All three domains. Main, tag and manual runs have unique run groups. | Export and Windows package check. Only a version-tag ref with successful gates can publish. |

### Safe selection contract

Only six named guides qualify for a docs-only recommendation. `check_docs.py` checks their new local links and previously valid links broken by changed targets. Timber and X8 hash source READMEs. The fuel-document builder consumes a plan. After activation, eligible docs/site/prototype-only changes would run preflight and their respective document, locale/download or prototype checks without export. Mixed site/prototype changes require both domains. Shared, production or unknown paths select all three. [Document checker](../../tools/ci/check_docs.py) · [Website checks](../../site/README.md)

The v2 receipt is data. It records source/event/ref, base/head, changed paths, reason, policy hash and required jobs. Verify both PR merge parents and compare against the first. Compare a main push’s `before` with its checked-out `after`. Use full SHAs, NUL-delimited paths and `--no-renames`. Unavailable comparison history after an authorized fetch, empty diffs, zero bases, mismatched comparison metadata, deletions, mode changes, new executables and nonregular files force full scope. Existing executables edited in place follow ordinary path rules. Preflight/classifier errors or invalid receipts block the aggregate. Required jobs must succeed. Only explicitly excluded dependencies may skip.

Retain five representative full-shadow changes before enabling skips. Cover docs/site/prototype/runtime, mixed changes, tags, dispatches, fork PRs, hashed or renamed Markdown, unusual pathnames, multi-commit pushes and moved merge parents. Test classifier failure, each required job missing/failed/cancelled/skipped and a valid intentional skip. Activate audited docs first, then site/prototype with their workflow, generator and lock dependencies. Retain a force-full control and the always-running aggregate. The October inspection found no main protection or repository rulesets at that time. Inspect actual rules, observe `CI required` alongside existing checks, rehearse rollback and verify migration before retiring any legacy requirement. A merge queue requires tested `merge_group` coverage. [Dated settings inspection](../research/release-readiness/PT1-CI-00/README.md#implementation-follow-up)

<a id="3-reduce-execution-while-preserving-coverage"></a>
<a id="5-implementation-sequence-and-acceptance"></a>

## Implementation contracts

### One inventory, existing runners

**PT1-CI-00 and PT1-CI-02.** Inventory command, arguments, environment, fixtures, platform/backend, owner, assertions, outputs and completion. For each removal, name the defect and the surviving check that catches it. Preserve independent references, negative controls, different user states, real-engine diagnostics, optional-resource checks and separate expected-failure logs. Physical-pending exceptions cover only the named Stik rudder/sideslip and R02 yaw cases. [App runner](../../app/test.sh)

The shared source phase kept 17 original generator commands and removed nine duplicates. Full runs execute six helicopter tests once with all five independent oracle arguments. Standalone source/integration retains the six comparisons. One hosted inventory reconciled 867 unit scripts and 13 support/import invocations. Runtime-case inventory and comparable visual/integration timings remain open. Improve existing tests before adding scheduling infrastructure. Remove redundant setup before reducing case matrices or settling waits. [Source checks](../../tools/ci/check-sources.sh) · [Timing inventory](../research/release-readiness/PT1-CI-00/README.md#unit-invocation-timing-inventory)

Local `quick` runs fixtures. `full` adds the app, visuals, website and prototype. `release` checks installed Windows/Linux ground-native, Linux NK-3 and Windows NK-4 receipts before full checks and export. Each mode reports its omissions. Publication belongs to the hosted tag gate. [Local entry point](../../tools/ci/README.md#local-entrypoint)

### Integration and unit execution

**PT1-CI-04** uses shared source checks and the timing inventory. Source/offline, parse and runtime/CLI/trace/replay phases can run separately. CI schedules combined integration and eight modulo unit shards. Required unit execution plus explicit parsing covers every discovered GDScript. Standalone integration/parse parses all scripts. Receipts reject missing, duplicate, wrong-shard or drifted coverage. Runtime failures propagate under keep-going. The local default runs every phase and unit. [App phases and receipts](../../tools/ci/README.md#app-phases-and-coverage)

For balancing, persist one assignment for execution and fixed-brake history setup. Include new tests with conservative estimates. Reject invalid/empty shards. Compare descending observed cost with stable case-ID ties against modulo. Isolate profiles, imports, native libraries and outputs before adding concurrency. Adopt split scheduling or balancing only with equivalent coverage and measured gains.

### Imports and dependencies

**PT1-CI-05.** Editor caches use audited paths keyed by OS, architecture and pin. Preserve standalone and fresh pre-schema imports. Same-job reuse requires a successful import with matching checkout, engine and inputs. Require matching cold/warm coverage and invalidate reuse for changed pins, locks, sources or native receipts. A cache miss must work correctly. Keep mutable imports, preferences and native build trees private. Adopt reuse only when setup savings exceed transfer and verification costs.

<a id="visual-execution-is-the-main-latency-opportunity"></a>

### Visual partitions

**PT1-CI-03.** Full capture remains required. Manual `visual_shadow` compares seven groups on separate runners with that run’s full capture. The reducer checks source/run/engine/configuration, milestones and output hashes. Missing, duplicate or stale groups fail. Its result is `production_qualified: false`. Two hosted comparisons found image/data differences. Keep private checkouts, profiles and output roots, one renderer per host and paired comparisons together. [Capture contract](../tools/graphics.md#visual-capture-suite)

Before using the aggregate to replace the full job, prove exact-once coverage, reconcile structured metrics, scenario history, mutation outputs and cross-runner llvmpipe effects, and retain failure diagnostics. Preserve historical baseline sizes and frame counts. Check current readability at 1080p first, then higher resolutions, then 720p. Apple Silicon Retina acceptance uses native display pixels. Software-rendered image checks and target-hardware performance require separate evidence. [Display policy](../../AGENTS.md#display-resolution-priorities)

<a id="4-release-improvements"></a>

## Export and tag promotion

**PT1-CI-06.** Preflight checks clean source, pins and tracked, nonempty UID sidecars. Tags require valid grammar, matching version/commit and tracked notes. After Linux/Windows ground-native builds and NK-3 Linux/NK-4 Windows prerequisites, export runs alongside app and visuals. Linux and Windows qualify the actual package executables on their own OS. The universal Mac ZIP uses reference physics. Tag promotion requires `CI required`, `export` and `native-kernel-windows-package` to succeed. Test that a late unit/visual failure blocks promotion after successful export. Keep main verification independent of nearby tags. [Desktop delivery](../DESKTOP-DELIVERY-PLAN.md#current-delivery)

The trusted tag job serializes publication per tag and promotes the same run’s bytes. Inspect final archives/native receipts, reject source/input drift and verify exactly six files against independent commit/tag/run/repository expectations. Publication requires manifest v2 with the Mac receipt bound inside its ZIP. Historical v1 verification covers integrity only. Recheck the remote peeled tag, use `--verify-tag` and verify downloads. Only identical assets, hashes, title/notes and published/prerelease state permit a no-write retry. A moved tag, partial draft, missing/extra/changed file or metadata mismatch stops promotion. Use fresh staging and retain failures. Cross-run reuse stays deferred pending trusted producer/promoter identities, qualifying event/commit/tag, immutable artifact ID/digest, successful checks and retention. Coordinate package changes with DT-LNX-02 and DT-08/08a. [Release contract](../../tools/release/README.md#export-and-transfer-contract)

<a id="6-measurement-stopping-rules-and-rollback"></a>

## Qualification, budgets and rollback

**PT1-CI-07.** Use five comparable baseline/candidate full runs with equivalent cases and verdicts. Record run IDs, elapsed time including queue, critical-path execution, summed job minutes, setup/import, artifact bytes, first failure and cancelled work. Report min/median/max and cold/warm conditions. Billing also depends on runner class, multipliers and retries. Five runs cannot establish a reliable p95. The October observations used different commits. The matched performance campaign remains open. [Timing evidence](../research/release-readiness/PT1-CI-00/README.md#observed-actions-execution-times)

| Provisional objective | Acceptance |
| --- | --- |
| Audited docs only, after activation | Within 5 minutes without Godot/native/export jobs |
| Full suite | At least 30% lower median critical-path time and 20% lower median summed job minutes |
| Eight unit shards | Slowest duration / mean at most 1.25 |

Preserve the full control and unpartitioned local defaults. Roll back any selector/partition that omits a case, skips without justification, changes a verdict, mismatches a manifest or bypasses publication dependencies. Preserve physics goldens, failed attempts and negative controls. Never auto-quarantine or treat a successful retry as a clean result. Adopt optimizations separately and retain the simpler schedule when runner minutes exceed budget. Update operating guides after qualification and the policy’s named input before retiring this plan.

<a id="7-platform-references"></a>

## Platform references

Pin Actions and record the exact `actionlint` version when validating workflow changes. See GitHub’s [required checks](https://docs.github.com/en/enterprise-cloud@latest/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks), [concurrency](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency) and [dependency cache scope](https://docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching).
