# Release metadata, Linux ABI inventory and Mac reference identity

DT-LNX-02c/03a. `app/export.sh` invokes these tools after the existing native/package checks. They use Python 3.11+, Git, ZIP and GNU `readelf` (binutils); no Python packages are required. Use an isolated Linux checkout. See [release preparation](../../docs/TOOLS.md#release-sequence).

## Readable licensing notices

New desktop exports include a `legal/` directory in all three ZIPs: the standard
MIT text, [licensing scope](../../LICENSING.md), [identity policy](../../TRADEMARKS.md),
[asset register](../../ASSET-LICENSES.md), a reading guide, collected application
notices and a bounded digest manifest. The collector includes tracked notice
filenames and text in license directories. Its one reviewed legacy-encoding
conversion is disclosed; source hashes retain the original byte identity.

Commit or stage the four root documents and `tools/release/legal_notices.py`
before export capture. The tool never stages files. This prevents an untracked
root notice from being mislabeled as part of a clean tag; the existing commit
and tracked-diff identity covers these inputs without changing historical
manifest v1/v2 schemas. Tagged releases still require a clean reviewed commit.

`app/export.sh` stages the bundle before making the Linux and Windows ZIPs and
passes it to the Mac packager's `--legal-notices` option. Both `package-zip` and
`package-native-zip` support that option. Notices are siblings of the signed
`.app`; its contents, attributes and receipt remain unchanged. Finalization
requires identical expected notice bytes in all three new archives and rejects
missing, changed, duplicate or unsafe notice members and extraction aliases.
Historical archives without this directory retain their earlier verification
route; present notice bundles are always validated.

The exporter owns normal staging. To inspect a captured candidate separately:

```sh
python3 tools/release/legal_notices.py --root /path/to/reviewed-checkout \
  --inputs /path/to/export/.release-inputs.json --output /path/to/fresh-scratch/legal
python3 -m unittest discover -s tools/release -p 'test_legal_notices.py'
```

Readable notices and consistent hashes do not establish grant authority or close
the pending SBOM/license audit. Resolve actual asset and distribution permissions
using the [permission record](../../docs/ASSET-PERMISSION.md); the collector is
neither a new asset license nor an automatic clearance gate.

## Export and transfer contract

The desktop downloads include [experimental Club for up to four pilots](../../services/multiplayer/README.md#experimental-desktop-packages). Local exporters need the [locked QUIC build tools](../../services/multiplayer/README.md#build-with-private-trust) in addition to the normal native packages. CI stages the Windows and Mac clients in the respective native jobs and checks the commit and hashes at export. Keep the optional directory with the executable, including the release notices under `experimental-club/quiche/` or in `quiche-notices.zip` on Windows. Check the final ABI inventory for the Club relay, codec and QUIC library. Confirm that the ZIP contains no pilot invitation, key, log or recording. Release notes should identify the experimental Home option and Linux hosting requirement and link the [player instructions](../../services/multiplayer/PLAY.md).

Each successful Linux export produces exactly six transfer files at its output root.

- The existing Linux x86_64, Windows x86_64 and macOS universal ZIP filenames.
- `linux-abi.json`: static inspection of every ELF in the final Linux ZIP.
- `release-manifest.json`: versioned source, build/input, artifact and incomplete-qualification metadata.
- `SHA256SUMS`: five hashes, covering the three ZIPs and both JSON files; it never hashes itself.

`manifest.py capture` runs after import and before the first export. Its private `.release-inputs.json` records the source identity, tracked diff and untracked project content identity, actual editor and templates, native receipt hashes, tool scripts, toolchain locks, packer and readelf executable hashes. It requires one correctly named and platformed preset per desktop target. Linux and Windows custom release templates are rejected until their actual inputs can be recorded; their receipts must describe the official templates actually selected. The macOS preset may select the official `macos.zip` or a project-local custom template with its receipt. Ambiguous presets, unsupported custom paths and incomplete custom receipts fail closed. `finalize` rejects source/input drift, binds the Linux executable and two required native libraries to the package/build receipts, writes new metadata exclusively, and verifies the resulting set. Source commit date is the timestamp; the tool does not claim a reproducible build timestamp or source archive identity. Private input paths and staging directories are excluded from published assets.

Worktree hashing streams the binary Git diff with the same digest convention,
rather than retaining the complete patch in RAM. Stderr is drained concurrently
and retained up to 64 KiB for failures. Untracked app paths are still collected
and sorted in memory; this does not bound Git's own memory or execution time.

CI transfers those six files together. The [Windows Setup](#windows-setup) travels separately. Its verifier takes independent commit, tag, Actions run and repository expectations before publication. Preflight requires an annotated tag, checks the outer tag name and follows up to five annotated objects to the expected commit. A tag push event's `after` must match the tag object or the peeled commit. If it names only the commit, preflight warns that annotation identity is protected from preflight onward. Export checks that selected object, and publication fetches the remote tag and checks its object and chain again before using `gh release create --verify-tag`. Only an annotated version-tag push in the intended repository can publish; manual tag and branch dispatches are read-only qualification rehearsals. CI non-tag candidate versions use the commit, so unrelated exact tags cannot change them; local exports retain `git describe`. Protection against tag changes during publication still requires repository tag protection/immutability policy.

After reserving an output directory, a failed export retains the latest engine log as `export-failure.log` and a pathname-only source inventory as `export-source-status.txt` there. Diagnostic collection is best effort and does not change the failure result. CI retains these two files separately for seven days; they are not release assets. Keep generated `.uid` sidecars tracked with application scripts and shaders so a fresh import does not change the selected source identity; the early CI preflight checks their presence.

Import, each desktop export and each package-resource smoke use the [checked Godot runner](../godot/README.md). Cold import allows 1800 seconds, each export 600 seconds and each smoke 60 seconds. Engine/script/shader errors fail even when the process exits zero, while warnings remain recorded and allowed. The field and rotorcraft probes must print their complete successful terminal markers, and the host-native probe must emit exactly one successful JSON report. Empty output cannot qualify a package smoke. Each invocation retains a bounded engine log and checked report under `tmp/nk3-export-*/checks`, already collected by the CI native-export diagnostic artifact. The runner's 8 MiB per-invocation log cap fails closed on overflow. These checks supplement the existing archive, identity, ABI and exported-flight gates; Linux-hosted pack inspection does not execute the Windows or macOS application on those operating systems.

The workflow invokes `tools/release/publish.py` for this same-run handoff. It also checks the checkout/origin and tagged notes. If the release exists, it verifies published/draft and prerelease state, title/notes, the exact selected assets and their downloaded bytes; an identical retry is a no-op. Incomplete drafts or different files/metadata fail without overwriting assets. Newly created downloads are verified too. All credentials remain in the environment. Publication tests use disposable Git remotes and mocked GitHub calls; a passing fixture is not a real package/publication rehearsal.

The [PC VR companion jobs](../vr/README.md#automatic-desktop-companions) consume the same Windows and Linux ZIPs. Rehearse on a branch with `vr_trial`. On a release tag, check `vr-build`, both `vr-smoke` results and `vr-publish` separately. VR assets belong to their own experimental prerelease and stay outside this desktop inventory.

To inspect a downloaded set, put all six or seven files into an otherwise empty directory:

```sh
python3 tools/release/manifest.py verify --directory /path/to/downloaded-release \
  --expected-tag vX.Y.Z --expected-commit FULL_REVIEWED_COMMIT
```

Use `--expected-run-id` and `--expected-repository` when independently known. For a local exporter output with its three working directories and private input snapshot, add `--allow-staging`. The default rejects extra files/directories, symlinks, missing or changed bytes, duplicate JSON keys, unexpected schema fields, incorrect platform/architecture filenames and noncanonical checksum inventory. Existing metadata is never overwritten.

New exports write `openrc-release-manifest-v2`; the Linux inventory remains `openrc-linux-abi-v1`. Their executable validators are `manifest.validate_metadata` and `elf_audit.validate_report`. Generic verification still accepts historical manifest v1 sets for integrity checks, without a Mac reference-identity claim. Publication and retry verification require the format selected in the tagged source. Unknown versions fail. The release schema fixes the three existing ZIP targets; new formats/architectures require an explicit schema/consumer change.

## Windows Setup

**DT-INS-04/11…15.** The reviewed [selection](../installer/windows/enabled.txt) is `yes`. The next annotated tag requires **seven** public files. They are the three original ZIPs, `openrc-simulator-<tag>-windows-x86_64-setup.exe`, the ABI report, a v3 release manifest and `SHA256SUMS` covering all six other files. A missing or failed Setup blocks publication. Only a reviewed change to `no` before tagging selects the original six-file v2 delivery. Never append an installer to an existing release.

1. Start the release notes with the two Windows choices. Link to the exact Setup and portable ZIP on GitHub, explain the unsigned status and link to [the player instructions](../../docs/FIRST-LAUNCH.md#windows-setup-or-portable-zip). On a ZIP-only release explain how to use a separate folder.
2. Rehearse with a branch dispatch of [CI](../../.github/workflows/ci.yml). The Windows job extracts the checked archive, qualifies portable flight and [compares every file](../installer/windows/payload.py) before compiling. [build.py](../installer/windows/build.py) verifies the [Inno Setup 7 x64 download](https://jrsoftware.org/inno-setup/downloads) against the [lock](../installer/windows/compiler.json). For a compiler change check the upstream release digest, signature, license and lifecycle first. Regenerate the installer and shortcut icon from the site mark with `python3 tools/installer/windows/icon.py` using CairoSVG and Pillow. The game executable and receipts stay byte-identical.
3. The [hosted smoke](../installer/windows/smoke.py) refuses an occupied destination, installs silently, verifies the exact tree, repairs a missing native DLL and checks registration, a shortcut and retained files. The installed copy repeats all five native modes and default-route checks with isolated data before silent removal. Review `nk4-package-diagnostics`. A branch build has a private CI version. Only tag builds transfer the tested EXE and private `setup.json` in `windows-setup-<attempt>`. Keep the producing attempt when retrying publication.
4. [windows_release.py](windows_release.py) records the Windows job's attempt and a digest of the installer record. Staging verifies the export and that separate handoff, then links payloads into a fresh directory on the same volume and writes the selected metadata. The publisher checks the selection and compiler from the tagged commit, the producer digest and the downloaded bytes. The Mac reference and all three ZIP names stay unchanged. itch.io continues to receive ZIPs.
5. After [independent download verification](#finish-the-delivery), follow [website promotion](../../site/README.md#windows-downloads). Keep `?download=windows` for the ZIP. Add `?download=windows-setup&release=<tag>` to README only for a verified combined release. Record [real desktop acceptance](../../docs/plans/desktop-installers.md#windows-qualification) separately.

Run `python3 -m unittest discover -s tools/installer/windows` and the [release tests](#focused-checks) for changes to this path. For a failed install keep the Setup log and rerun the same verified installer with the game closed. The installer uses exit code 10 if activation or cleanup failed after registration. Do not delete a previous tree or clear pending state by hand.

## Patient release automation

The repository skill is [openrc-release](../../.agents/skills/openrc-release/SKILL.md).
Use it for preparation, publication or resumption. The
[release sequence](../../docs/TOOLS.md#release-sequence) owns the gates;
`watch.py` observes an existing tag CI run and performs no GitHub writes.
Python 3.11+ and an authenticated `gh` CLI are sufficient. Its offline tests
need neither GitHub access nor Godot.
When changing this automation, consult the
[20 dated investigations](../../docs/research/release-readiness/PT1-CI-00/release-automation-research-2026-11-14.md)
for evidence, limits and deferred optimization experiments; ordinary releases do
not need to load that research.

### Select and freeze

Inspect local changes and remote main before choosing a candidate. Compare with
the latest **published** release and all existing tags: failed tags are retained,
so a new release needs a suitable unused version. A resumed release keeps its
explicitly pinned candidate and tag. Keep unrelated edits and successful evidence. Record a small
checkpoint in a fresh ignored `tmp/` directory: base/candidate commit, version,
tag, required checks and evidence paths, CI run ID, download directory and the
first unmet gate. Never record tokens, environment dumps or private credentials.
Include the observed run attempt, nonsecret monitor owner/session handle, launch
time, last observation and retained-output location. A checkpoint is a recovery
hint, not proof of current GitHub or process state. Reconnect to the original
owner before replacing a monitor; a stale/reused PID is insufficient ownership.
If ownership is unknown, report it instead of killing or duplicating a process.
Record an artifact's producing attempt separately when known: failed-job reruns
can legitimately retain earlier successful outputs.

Reuse evidence only after comparing the check's actual command, source/dirty
state, data, tool/engine configuration and host scope. Keep its original identity;
a cache hit or matching path alone does not establish a valid result.

A numeric version bump changes D11g's qualified project inventory. Reconstruct
the qualified baseline and candidate, compare the complete inventory and retained
numerical/provenance fields, then renew both guards and exercise positive and
disposable source/version negative controls. The
[D11g contract](../../docs/research/aero-consistency/D11g/README.md#r02-provenance-qualification-for-v4)
owns that review; matching rounded values alone do not justify new hashes.
Exports [qualify companion inputs](../companions/README.md#automatic-qualification)
before capturing release metadata. The worktree digest includes the generated
binding when present. The empty-project pack smoke checks all three packages
for the expected binding bytes or their expected absence. Do not rerun or re-record unrelated
flight goldens for release metadata.

Use sequential checked imports on isolated projects. Reusing an imported-resource
cache can avoid expensive unchanged asset work; it does not replace the next
project's checked import or source-drift check. Select local checks by actual
dependencies. A local quick pass is partial; the final tag workflow still supplies
its required full tests, native checks, captures, export and publication gates.

### Check generated consumers

Resolve these dependencies before freezing the candidate. Regenerate through the
owning tool, inspect the complete output diff and run its checks; a stored source
hash can be stale even when the calculated values or geometry are unchanged.

| Changed input | Consumer and procedure |
| --- | --- |
| Aircraft GLB or `.import` settings | Check the owning aircraft generator and livery sources, then [follow the model hashes](#aircraft-model-hashes). A geometry check alone misses changed import settings. |
| Project version | [D11g renewal](../../docs/research/aero-consistency/D11g/README.md#r02-provenance-qualification-for-v4). Compare the complete baseline/candidate inventory and numerical/provenance fields before updating both guards. Keep aircraft bytes and goldens unchanged for metadata-only renewal; exercise separate source/version negative controls. |
| Companion solver or guarded behavior source | [Automatic companion qualification](../companions/README.md#automatic-qualification). Review changed flights and direct companion integration edits before renewing tracked pins. |
| Supplemental aircraft notices or the project's Twin Porter provenance notice | [Notice-only skin-kit refresh](../skins/README.md#generate), `build_guide.py --refresh-notices --output-dir <fresh-external-scratch>`. Review every other member's bytes and attributes, retain original third-party licences, then run `test_skin_kits.py`. A notice change does not require rebuilding Blender models. |
| Economics source dossiers | `python3 research/crash-economics/build_catalog.py`, its `--check`, `build_runtime.py --check` and the owning tests. Inspect amounts as well as source hashes. |
| Woodland-edge source files | `python3 tools/trees/place_woodland_edges.py --out <fresh-scratch-file>` for comparison, then the owning generator/checks. Verify positions/envelopes and tree keepouts before concluding that a diff is provenance-only. |

For a release-wide generated-source sweep on Linux/WSL, use the existing phase:

```sh
OPENRC_TEST_PART=integration-source OPENRC_KEEP_GOING=1 bash app/test.sh
```

Match the **generator environment** in `.github/workflows/ci.yml` first, including
`research/skywalker-x8/X8-06/requirements.txt` and
`research/extra-300-electric/requirements.txt`. Its pinned Pillow/zlib versions
can differ from the visual-authoring environment. A missing local Python module
is a setup failure, not evidence that the selected source failed. Reuse a valid
sweep for unchanged inputs; the exact-tag required CI remains separate.

### Aircraft model hashes

Run these checks in dependency order from the repository root. For a stale
output, inspect the cause, run its generator without `--check` and check again
before proceeding. Review the diff for unexpected changes to other families.

```sh
python3 research/aircraft-standardization/build_models.py --check
python3 research/aircraft-editor/build_descriptors.py --check
python3 research/aircraft-standardization/build_customization.py --check
```

Search for the old manifest digest in runtime code and tests. For example, with
`BASE` set to the commit before the import change, use Bash on Linux or WSL.

```sh
model=app/data/aircraft_models/f4u-corsair-250.json
set -o pipefail
old=$(git show "${BASE:?set BASE}:$model" | sha256sum | cut -d' ' -f1) &&
  git grep -n -F "$old" -- app
```

For each match, establish what the pin qualifies before changing it. For the
Corsair, compare transforms, surface arrays and LODs on the pinned engine.
Exercise `test_aircraft_shadow_proxy.gd` and `test_fpv_stock_mounts.gd` with
the new import through the [checked runner](../../docs/tools/shared.md#one-godot-script).
Keep frozen production and research records bound to their original sources.
Repeat the generated checks if a consumer changes another tracked input.

### Package size and storage

When content grows, estimate the margin for **each** platform from the last
published release. This read-only query also gives the previous download size.

```sh
gh release view --repo bultodepapas/OpenRCsimulator --json tagName,assets \
  --jq '.tagName, (.assets[] | select(.name | endswith(".zip") or endswith("-setup.exe")) | [.name, .size, (2147483648 - .size)] | @tsv), ([(.assets[].size)] | add)'
```

The download columns give the filename, bytes and distance to
[GitHub's exclusive 2 GiB limit](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases#storage-and-bandwidth-quotas).
The last line totals all release assets. Compare compressed changes in imported
resources, including repeated liveries. Raw source size and the combined CI
artifact size can both mislead. The [latest inventory](../../docs/research/desktop-delivery-investigations/DT-INS-00/README.md#follow-up-23-december-2026) names the largest remaining groups. If growth threatens the smallest margin, use
available candidate ZIP sizes or measure a representative isolated import
before tagging. Measure the final ZIPs and Setup separately. [Tagged exports](../../app/export.sh)
reject files at or above the limit before publication.

For a failed upload, check for a matching draft or published release and inspect
the producing attempt's package sizes before retrying. Preserve signed bundles
and manifest identities. For download verification, sum the actual asset
sizes and choose scratch space with room for the files and verification work.

### Stage durations

Plan for hours of unattended CI, not a sequence of quick model checks. The
[historical timing receipt](../../docs/research/release-readiness/PT1-CI-00/release-automation-research-2026-11-14.md#7-critical-path-optimization)
records completed v0.2.7 run `43328373987`; current workflow limits and conditions
remain authoritative.

| Stage | Timing evidence and interpretation |
| --- | --- |
| Units and source/runtime integration | Eight unit shards run independently: 23.25–45.47 minutes in v0.5.3 attempt 1. Full integration took 56.97 minutes in v0.2.7 and 92.40 in v0.5.3 attempt 2. The first v0.5.3 attempt stopped during setup and does not measure integration. |
| Native qualification | v0.5.3 attempt 1 kernel jobs: Linux 28.88 minutes, Windows 28.57; the separate Mac **source correctness** job took 70.15 minutes. Work overlaps other jobs; a native request or a reference fallback is not native coverage. |
| Visual captures | Completed measurements: 128.80 minutes in v0.2.7 and 191.20 in v0.5.3 attempt 1. The workflow's older 1h45m–2h48m comment is not an upper bound; its configured limit is 240 minutes. One `app/capture.sh` step can remain active for hours without a new step event. |
| Desktop exports | 26.72 minutes in v0.2.7; 29.70 in v0.5.3 attempt 1, after native dependencies. The latter Windows package qualification took another 14.20 minutes. |
| Publication | 4.43 minutes in v0.2.7; 6.85 in v0.5.3 attempt 2, after the required gates and export/package checks. |
| Download verification and website | Read actual published ZIP sizes and available scratch space. Fresh transfer and hashing, eleven locales and public deployment checks remain after CI. |

These are observations, not an ETA or an acceptance threshold. The historical
first executed job to last completion was 139.30 minutes while summed concurrent
job durations were 499.48 minutes; neither includes a promise about today's queue,
runner, cache or network. Do not add parallel durations. The observer status file
records available job start/completion times and elapsed seconds from the same
API snapshots; missing or invalid optional timing is omitted. Latest job records
can be reused from an earlier attempt, so record artifact-producing and observed
gate attempts separately when known. Record a new run's measured timings only
after observing them, with its source/ref/run identity.

The [v0.5.3 attempt 1 receipt](../../docs/research/release-readiness/PT1-CI-00/2026-12-11-v053-attempt1-timings.json)
pins source `b1f094e3f178b3c0cea25d086ace691f3a0e11cb`, tag and run `48850050435`.
That attempt's executed-job window was 198.18 minutes. Its integration setup failed
with a package-repository HTTP403; the aggregate failed and publication skipped.
Successful captures and exports therefore did not establish release completion.

The unchanged-source [attempt 2 follow-up](../../docs/research/release-readiness/PT1-CI-00/2026-12-11-v053-attempt2-timings.json)
completed integration in 92.40 minutes, the aggregate in 3.03 and publication in
6.85. Other successful jobs and exports were reused from attempt 1. Independent
download and website verification remained after CI.

### Observe one exact run

After the reviewed annotated tag and commit are pushed atomically, resolve its
tag-push run once. A simultaneous `main` run can have the same commit; its success
does not qualify publication. Pin the full commit, tag, run ID and repository:

```sh
python3 tools/release/watch.py --repository bultodepapas/OpenRCsimulator \
  --run-id RUN_ID --expected-commit FULL_REVIEWED_COMMIT --expected-tag vX.Y.Z \
  --wait-terminal --status-file tmp/RELEASE/watch-01.json
```

Create the ignored release directory first and retain the native process handle.
`--once` inspects without sleeping. A new observer after confirmed termination
uses the same frozen identity and a **fresh** status path; it does not trigger
another workflow. Polling sleeps start at 60 seconds and back off to 300 seconds
while job/run state is unchanged. The default observer deadline is six hours.
Output contains job/run transitions, active-step changes, failures and the
terminal verdict. Step progress uses the already fetched response and does not
reset backoff or add API calls. Failures identify
the job/step and a command to obtain its log. An alert arrives on the next poll,
not as an instantaneous push notification. API errors have bounded retries;
timeout, identity mismatch and unavailable state never become successful results.
The CLI's `--help` owns interval, deadline and exit-code details.
HTTP-aware retries honor valid `Retry-After` and exhausted-quota reset times,
using the later applicable wait; identified secondary limits without a usable
wait receive at least 60 seconds. Retry waits grow within the existing finite
budget and monotonic deadline. Ordinary HTTP authorization failures stop without a
retry loop. Raw response bodies, headers and `gh` stderr are never printed.
Alerts distinguish a `publication gate` from an `other job`; the latter can still
be a required upstream dependency, so it is not automatically informational.

`--wait-terminal` keeps the observer alive after a blocked publication gate until
the workflow ends, while retaining a nonzero verdict. This is useful before a
reviewed infrastructure retry: GitHub rejects a job rerun while its workflow is
still active. The default without this option retains fast exit on a blocked
gate; that exit does not establish terminal workflow status. `--once` with
`--wait-terminal` returns pending while the run is active, including blocked gates.

The optional `--status-file` exclusively reserves a fresh path and atomically
replaces its own JSON snapshots. It stores expected identity, observed attempt,
available job attempts, active-step/timing summaries and the observer exit result.
It contains no credentials or raw logs. It is a recovery hint, not an authenticated receipt,
proof of a live owner, instant notification or verification of release bytes.
`publication_gates_succeeded: false` means success is not established; inspect
the observer exit code and observed run state to distinguish pending from failure.
After a crash or I/O error it can be absent, stale or incomplete; compare the
native handle/output and current GitHub state before recovery. A PID alone does
not prove ownership. Writing it neither saves CI progress nor resumes a workflow.

The deadline bounds scheduled waits and individual requests; OS process creation
can delay timeout handling. Raw `gh` stdout/stderr capture is not byte-capped.
Interrupting observation does not cancel CI, and no descendant-process cleanup
guarantee is made. Do not describe these waits as a strict memory/process-tree bound.

For an AI client, launch once asynchronously and do independent work between
actual events. The Python watcher performs polling/sleeping without model calls;
the client still needs its own supported wait or completion mechanism. An async
process, `notify` call or local JSON file does not by itself establish unattended
model wake-up. Keep the active client's required user-communication cadence with
concise useful updates; empty output provides no new CI conclusion.

For the currently supported Codex process-session route, consume incremental
output by waiting on the existing handle. This combines sleep and read in one
call instead of alternating `clock.sleep`, empty reads and separate job queries:

```javascript
// @exec: {"yield_time_ms": 55000, "max_output_tokens": 2500}
const result = await tools.write_stdin({
  session_id: OWNED_SESSION_ID, chars: "", yield_time_ms: 50000, max_output_tokens: 2000
});
text(result);
```

Adapt to the actual tool schema and wait limits; this example stays below a
60-second blocking limit. The outer wait avoids a default 30-second exec yield.
If exec returns a running **cell** ID, `functions.wait` takes that cell ID;
`write_stdin` takes the **process session** ID. Collect the final exit status.
Output arriving early is not guaranteed to wake the tool immediately. This is a
bounded fallback, not a promise of zero model turns or measured token savings.
When the client provides verified background-completion events, prefer those.
Outside an agent client the same CLI runs unattended in an ordinary terminal or
job runner until its final verdict.

Keep only one reader/owner and sufficient output capacity for alerts. When piping
to `tee` in Bash, use `set -o pipefail` so the watcher failure is retained. A quiet
poll is not a reason to reread logs, fetch every job in a second loop, speculate
about a hang or rerun unchanged checks. Retain a named failing log locally and
read its failed step or bounded tail first; a running job's logs may be unavailable
until completion. If the user requests other work while waiting, preserve the
candidate and monitor rather than recreating either.

On failure, inspect the first actionable gate. A deterministic failure requires
a reviewed fix and a new candidate identity; preserve failed tags and evidence.
Retry only an identified transient infrastructure failure, with a stated finite
retry budget and unchanged inputs. The monitor never reruns jobs, cancels another
session, changes a tag, publishes assets or chooses a fallback workflow. Exhausted
retries, a cancelled workflow or missing evidence require an explicit status
report, not an invented pass.
After ambiguous create/upload failure, inspect the same tag's actual draft or
published release before retrying. Preserve incomplete drafts and evidence;
automatic overwriting is not recovery. The publisher serializes its running
same-tag job, but GitHub's default concurrency queue can replace an older pending
attempt. Rechecking the tag object and peeled commit detects observed movement; it cannot
prevent movement between checks. Tag rules and future release immutability are
separate repository policies, not assumptions or automatically enabled settings.

### Finish the delivery

A successful monitor means the pinned run is terminal and its `CI required`,
`Release builds (Windows, Linux, macOS)` and `GitHub release (v* tags)` jobs all
succeeded. The required aggregate and the Windows NK-4 package qualification also
block publication. Report the overall workflow conclusion separately: other
informational jobs can fail without blocking those gates. Their alerts remain visible. A skipped,
missing or ambiguous publication gate cannot establish success. GitHub's run
API exposes the ref name, not an independently authenticated ref type; use the
tag's peeled commit and the actual publication jobs as additional evidence.
Confirm the actual release is published with the expected title/notes and the [selected assets](#windows-setup), download
them into a fresh directory and run `manifest.py verify` with independent
commit/tag/run/repository expectations. The existing same-run publisher remains
responsible for idempotent publication; never replace different existing assets.

```sh
gh release download vX.Y.Z --repo bultodepapas/OpenRCsimulator --dir tmp/NEW_DOWNLOAD_DIRECTORY
python3 tools/release/manifest.py verify --directory tmp/NEW_DOWNLOAD_DIRECTORY \
  --expected-tag vX.Y.Z --expected-commit FULL_REVIEWED_COMMIT \
  --expected-run-id RUN_ID --expected-repository bultodepapas/OpenRCsimulator \
  --expected-format openrc-release-manifest-v3
```

Use `openrc-release-manifest-v2` only for a reviewed ZIP-only tag.
For large Windows downloads, follow the
[temporary-storage guidance](../ci/README.md#local-entrypoint).

Only after download verification, update README and the localized website links
and release copy together. Use the existing locale generator/tests, review
English/Spanish at 1920×1080 and publish through
[the website publisher](../../site/README.md#preview-and-maintain). Verify public
deployment bytes and links. On resumption, continue from the first unmet gate;
do not repeat a completed download, import, test or publication unless its inputs
changed, it failed or its evidence is inconclusive.

Report the actual state: prepared, tag pushed, CI passed, published, downloaded
and verified, website updated. Keep automated software/integrity proof separate
from native-device, GPU, pilot and physical qualification.

### itch.io delivery

After GitHub publication, CI calls [itch.io publish](../../.github/workflows/itch.yml)
with the repository secret `BUTLER_API_KEY`. It checks all three ZIPs against
`SHA256SUMS` and sends the latest stable release to
`bultodepapas/openrc-simulator` on `windows-64`, `linux-64` and `osx-universal`.
Check each build in the itch.io dashboard after processing. A failure can leave
some channels updated. Retry the same release from Actions → itch.io publish
on main with `hidden` unchecked. GitHub publication remains intact.

For a rehearsal, leave `hidden` checked. This uses separate `-test` channels.
Butler applies `--hidden` only when creating a channel. Keep those channels
hidden in the dashboard. Rotate the key in itch.io settings and replace the
Actions secret and any local `.env` copy together.

## Mac disk image candidate

Select `macos_dmg` on a manual CI run to include the Mac ZIP smoke and build a test image. The hosted job keeps `macos-dmg-candidate-<run>-<attempt>` for three days. The image, its own `SHA256SUMS` and `installers.json` stay outside the public release. Never publish this artifact as a qualified build.

On a Mac with Xcode command line tools and Python 3.12 in a clean virtual environment, use the same run’s Mac ZIP, manifest and sums in `$DIST`. Supply the full commit, run ID and repository independently of those files. Use a new output directory.

```sh
python3 -m pip install --only-binary=:all: --require-hashes -r tools/release/requirements-dmg.txt
python3 -m tools.release.macos_dmg --distribution "$DIST" --out "$OUT" \
  --expected-commit "$COMMIT" --expected-run-id "$RUN_ID" --expected-repository "$REPOSITORY"
```

The builder uses the smoke runner’s validated extractor, then dmgbuild uses ditto and hdiutil for the Finder layout. Check the local assessment in the report. A valid ad-hoc signature can still produce a Gatekeeper rejection. For [DT-INS-25](../../docs/plans/desktop-installers.md#build-and-qualification-order) use a real browser download with quarantine intact. Record the outer Actions archive separately if used. Repeat on the exact standalone image before making a public download claim.

## Mac reference bundle identity (DT-MAC-02h)

`macos_reference_receipt.py` provides a separate, reference-only identity for a
Mac `.app` with one executable and one separate Godot PCK. Capture its private
build-input snapshot before export, then create the receipt beside the final
`.app` **after** signing/notarization/stapling:

```sh
python3 tools/release/macos_reference_receipt.py capture --editor /path/to/Godot \
  --template /path/to/macos-template.zip --output /new/path/mac-inputs.json
python3 tools/release/macos_reference_receipt.py finalize \
  --inputs /path/to/mac-inputs.json /path/to/OpenRC.app
python3 tools/release/macos_reference_receipt.py verify \
  /path/to/OpenRC.app/Contents/MacOS/OpenRC
```

`capture` checks the current Git source and selected inputs. `finalize` refuses
source drift, missing/changed PCK, unsafe bundle entries and unsupported Mach-O
architecture, then writes a new external receipt without changing signed bytes.
The receipt binds every regular bundle file and the declared source/probe inputs;
it proves artifact consistency, not signing trust or source-to-binary
reproducibility.

`app/export.sh` now invokes `package-zip` on the staged Godot Mac archive. It copies
that archive to a new output and adds one sibling
`OpenRC Simulator.app.openrc-reference-receipt`, leaving the signed app files
unchanged. Finalization compares bundle content, architectures, creator and
permission attributes against the staged archive. It does not independently
compare timestamps or ZIP extra fields. Manifest v2 binds the receipt, private
input-snapshot and probe hashes; transfer verification checks the archived bundle
and these public digests. The private input snapshot is not published. The
receipt travels inside the Mac ZIP, so it needs no separate public file.

Keep the matching receipt beside the `.app` when extracting or moving it.
Downloaded/quarantined launch needs native testing: macOS path translocation may
prevent access to sibling files ([Apple distribution guidance](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution)).
Moving both files before launch is the intended installation route, not a verified
quarantine workaround. A missing receipt cannot establish exact package replay.

ZIP verification streams member contents without extracting another app, but
member-count and expanded-size limits apply after Python parses the central
directory. Source fixtures and an M1 development export passed ZIP preservation,
strict signature verification, the packaged session probe and exact flight replay.
The complete release pipeline and downloaded/quarantined launch remain open in the
[Apple Silicon plan](../../docs/plans/apple-silicon-performance.md#dt-mac-02h--reference-release-identity-independent-of-nk-3).

## Experimental native Mac bundle identity (DT-MAC-04n3)

The native experiment retains the reference receipt above and adds a separate
`.openrc-native-receipt`. Its `macos-arm64-native-bundle-v1` identity binds that
reference receipt, the embedded `package-macos.json`, the descriptor at
`Contents/Resources/openrc_native_kernel_macos.gdextension` and the signed ARM64
dylib at `Contents/Frameworks/libopenrc_native_kernel.dylib`. The descriptor uses
`../Frameworks/libopenrc_native_kernel.dylib`. A reference flight still uses
`macos-reference-bundle-v1`. The fixed packaged diagnostics are session cost,
native stage, lifecycle and replay; helicopter diagnostics are outside this scope.

On the frozen Mac source and verified installation, `package.py prepare-macos`
revalidates the exact oracle reports cited by its installed receipt. Export with
`OPENRC_EXPERIMENTAL_NATIVE_MACOS_PACKAGE=1`, then use `package.py stage-macos`
before signing the outer app. Preserve the qualified dylib bytes. Capture source
inputs before export; finish signing/notarization/stapling before writing either
external receipt. The [native guide](../../research/native-kernel/README.md#experimental-macos-arm64)
owns build and admission prerequisites.

`macos_reference_receipt.py finalize-native` / `verify-native` operate on a final
extracted bundle. `package-native-zip` / `verify-native-zip` handle the separately
versioned ZIP containing both sibling receipts. They refuse altered artifacts,
unsafe paths and incorrect slices. Runtime independently checks the actual
PCK-embedded manifest and diagnostics before loading the dylib. Missing or
changed evidence cannot establish exact native replay.

For a Developer ID candidate, separately audit the final ARM64 host and dylib
before trusting a same-team loading claim:

```sh
python3 tools/release/macos_reference_receipt.py verify-native-signing \
  "/path/to/OpenRC Simulator.app/Contents/MacOS/OpenRC Simulator" \
  --team-id "$TEAM_ID" --dylib-certificate-sha1 "$CERT_SHA1"
```

This macOS-only audit requires actual Developer ID Application signatures, the
same Team ID, the pinned dylib certificate and Hardened Runtime. It rejects
library-validation disabling and either `get-task-allow` entitlement. The receipt
readers remain integrity checks. The signing audit does not check secure
timestamps, notarization or quarantine, and never substitutes for executing the
exact signed package. The builder separately requires a secure timestamp for its
Developer ID dylib; the app's timestamp and distribution gates remain required.

This is an experimental artifact contract. The existing reference ZIP verifier
and public ZIP inventory retain their original scope. Ad-hoc signing
and portable fixtures do not establish Developer ID, notarization, quarantine,
Intel/Rosetta, display or performance qualification.

## Static Linux inspection

```sh
python3 tools/release/elf_audit.py /path/to/linux-release.zip --output tmp/new-linux-abi.json
```

The scanner reads every ZIP member, identifies ELF magic regardless of filename, extracts only ELF candidates into a temporary directory, and invokes GNU readelf. It records interpreter, architecture, `DT_NEEDED`, RPATH/RUNPATH, required GLIBC/GLIBCXX/CXXABI versions and numeric maxima, GNU stack permissions and GNU property notes. Version definitions are excluded from required-version maxima. It refuses unsafe/duplicate archive paths, links/special files, wrong architecture, malformed or incompletely decoded ELF, changed archives and empty inventories. Limits are 4 GiB per member and 8 GiB total expanded data. `--architecture arm64` selects static ARM64 inspection; ARM64 application qualification remains open.

This is a measured metadata inventory, not a distro compatibility certification or automatic dependency installer. No payload is executed and `ldd` is not used. Dynamic loading, graphics/audio/input drivers, complete CPU instruction requirements, native desktop tests, SBOM/license closure and publisher attestation remain explicit pending gates. Schema validation and consistent hashes do not authenticate a publisher or independently rederive ABI facts. No signed provenance, build-image digest, source archive, download URL or support claim is invented.

GNU readelf 2.42 cannot decode the pinned editor's newer FDO dlopen notes and returns nonzero for that case. Core ELF inspection stays strict; narrowly recognized note output is recorded as `notes_status: fdo_dlopen_unsupported`. Other note scans record `readelf_ok`, which means the command succeeded, not that every vendor note was decoded. Corrupt/incompletely accounted note output still fails. The report never treats this workaround as complete dlopen dependency discovery.

## Focused checks

```sh
python3 -m unittest discover -s tools/release -p 'test_*.py'
python3 app/tests/test_export_identity.py
python3 app/tests/test_ci_partitions.py
```

`research/test-tools.sh` includes the release-tool suite. Linux tests use compiled C/C++ fixtures and host ELF files. The packaging-tail test exercises the actual ZIP, readelf, manifest and transfer-verification commands with disposable receipts; it does not run Godot. [Dated evidence](../../docs/research/desktop-delivery-investigations/DT-LNX-02/manifest-abi.md) records the exact tested source and limits.
