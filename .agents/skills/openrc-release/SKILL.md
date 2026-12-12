---
name: openrc-release
description: Prepare, resume, monitor and publish an OpenRC Simulator release through exact-tag CI, verified downloads and the localized website.
---

# Release OpenRC Simulator

A request to make a release authorizes the normal commit/tag/publication sequence.
Preparation or inspection alone does not. Preserve existing user authorization
across retries; do not ask again for permission already given for this task.
Asset-specific limits remain as recorded. Commands run at the repository root; use
`python` on native Windows and `python3` on Linux/WSL.

## Resume before rediscovering

Read the retained local checkpoint, observer status and owned process output
first. Keep its repository, full commit, tag, run ID, observed attempt, producing
attempt when known, process handle and first unmet gate. Current `HEAD` may have
advanced while the frozen tag is building. Reconnect to the existing owner;
a PID or bridge port alone is not ownership. Resume the first unmet gate instead
of recreating commits, tags, successful checks or identical assets.

For a new candidate, inspect branch/dirty files, remote main, published releases
and all tags. Preserve unrelated work and stage only the selected paths. Choose
an unused version on the intended published version line; failed tags and earlier
numbering mistakes do not automatically define that line. Keep failed tags.

## Prepare and freeze

Read [Release sequence](../../../docs/TOOLS.md#release-sequence) and the manual's
[Select and freeze](../../../tools/release/README.md#select-and-freeze). Load only
these additional branches when triggered:

| Change | Owning procedure |
| --- | --- |
| Numeric version | D11g [qualification contract](../../../docs/research/aero-consistency/D11g/README.md#r02-provenance-qualification-for-v4): compare the complete qualified inventory and numerical/provenance fields, renew both guards, exercise positive and disposable source/version negative controls. Reuse a qualified baseline only after a complete unchanged-input comparison. |
| Physics/sim/failures, or guarded companion behavior sources | [Companion tools](../../../tools/companions/README.md): solver rebind or behavior/profile renewal as applicable. Preserve matching-backend replay and goldens. |
| Notices or other source-bound generated files | [Generated consumers](../../../tools/release/README.md#check-generated-consumers): use owning generators and the CI phase's pinned dependencies. |
| Local export/native artifact | Native/package procedures linked by the release sequence. |
| Release automation itself | [Automation research](../../../docs/research/release-readiness/PT1-CI-00/release-automation-research-2026-11-14.md), relevant question only. Ordinary releases need not load it. |

Write truthful English notes. Complete focused checks and affected consumers,
then the required full CI/native/export gates on the stable candidate. A local
quick pass or older/main run cannot qualify the tag. Use a clean isolated
checkout for preflight when unrelated working-tree edits must be preserved.
Review the staged paths, commit, create the annotated tag and push commit/tag
atomically. Resolve its **tag-push** run by exact commit and tag once.

## Let the script wait

Use the [one-monitor procedure and client recipe](../../../tools/release/README.md#observe-one-exact-run):

```sh
python3 tools/release/watch.py --repository bultodepapas/OpenRCsimulator \
  --run-id RUN_ID --expected-commit FULL_REVIEWED_COMMIT --expected-tag vX.Y.Z \
  --wait-terminal --status-file tmp/RELEASE/watch-01.json
```

Create the ignored release directory first; the status path must be fresh. Launch
once asynchronously and retain the native handle, bounded output and exit code.
The script performs GitHub polling, real sleeps and backoff without model calls.
Its local JSON records the last observed phase/timings; it is a resume hint, not
proof of publication or ownership.

Use native completion notifications where actually supported. Otherwise await
the **same process** with the client's supported pending-call facility and wait
limits. The manual supplies the tested Codex recipe. Keep required user updates
concise and tied to useful milestones; avoid separate sleep/read loops, repeated
job-list queries, unchanged-log reads and speculative analysis of silence.
Background execution alone does not establish automatic model wake-up.

Consult [stage durations](../../../tools/release/README.md#stage-durations) before
calling a long phase stalled. Historical timings are not ETAs; jobs overlap.
While CI runs, do useful independent work. For a bounded uncertainty, use a
Terra/max researcher or Good Enemy through the [subagent guide](../../../docs/SUBAGENTS.md#model-routing-and-runtime-support),
with minimal inputs and no second CI observer. Keep new work separate from the
frozen release. Wait for required helper results before claiming review complete.

## Recover from an actionable failure

Inspect the named failed step once, retain the log and classify its root cause.
Deterministic source, configuration or publication failures need a reviewed
repair and a new candidate identity. Evidenced transient infrastructure failures
can use a bounded retry with unchanged inputs, even when an aggregate gate fails
as a consequence. GitHub may reject a job retry while its run is active:
wait for terminal status; a rejected submission is not a started retry.
The watcher never reruns/cancels jobs, moves tags, publishes or weakens gates.
A monitor exit, API outage or timeout does not establish that CI ended. Confirm
observer termination before replacing it; a new attempt needs a fresh observer
status path. Informational failures remain visible without becoming invented gates.

## Finish the requested delivery

Require a terminal pinned run and successful `CI required`,
`Release builds (Windows, Linux, macOS)` and `GitHub release (v* tags)` jobs.
Report overall workflow conclusion separately. Follow [Finish the delivery](../../../tools/release/README.md#finish-the-delivery):
confirm actual published tag/title/notes and exactly six assets, download fresh,
verify independent commit/tag/run/repository expectations and explicitly require
manifest v2. Only then update README and website from the actual asset URLs and
sizes; regenerate/test all locales, review Spanish/English at 1920×1080, publish
with `site/publish.py` and verify public links and bytes. The
[website procedure](../../../site/README.md#preview-and-maintain) owns those steps.

Continue through publication and verification when requested. Distinguish
prepared, tag pushed, CI passed, published and download verified; report any
unresolved gate explicitly. Finish with the release link, platforms, verification
outcome and material limits. Software checks do not establish physical or
hardware acceptance.
