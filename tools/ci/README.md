# Local checks and CI orchestration

PT1-CI. Work directly on the current checkout; these tools create no working-repository branches, PRs or commits. Tests create disposable Git fixtures only. Commands below use Linux or WSL, preferably a checkout on the Linux filesystem. [Developer setup](../../docs/TOOLS.md#developer-setup) owns the pinned engine and dependencies.

## Local entrypoint

```sh
bash tools/ci/check-local.sh quick
bash tools/ci/check-local.sh full
bash tools/ci/check-local.sh release
```

`quick` runs orchestration, partition and export fixtures; it launches no simulator or publication. `full` adds schema/offline/resource checks, complete app and visual suites, website checks and the frozen prototype. It checks the pinned Python requirements and Node major first; install those in an isolated environment, along with the existing prototype browser prerequisites. `release` first validates installed Windows/Linux ground-native, Linux NK-3 and Windows NK-4 receipts, runs the full local checks and invokes the existing exporter. Missing or mismatched native inputs fail before the expensive suite. The command prints which platform/hosted gates it did not run. None of these modes publishes.

Full/release allocate fresh diagnostic directories under `tmp/local-checks.*`. Schema, app and visual checks use a fresh Godot data/config/cache profile there; inherited unit-shard settings cannot narrow the full app run. Export-template and prototype-browser downloads retain the caller's cache locations. On WSL, check free space on the Windows volume backing the virtual disk as well as Linux `df`; the latter can overstate available physical storage. Use a Linux filesystem or a Windows-drive mount with POSIX metadata support for package fixtures and staging: the default DrvFS mode can retain `0777` after `chmod 0755` and fail the archive permission gate. When downloading large Actions artifacts with Windows `gh`, set process-local `TEMP` and `TMP` to an existing directory on the intended storage volume before starting the command; `--dir` controls extracted output but not the temporary archive. The [export contract](../release/README.md) owns package identity and staging. Local success does not replace native-build qualification, the hosted event/artifact checks or desktop/device acceptance.

## Current CI behavior

[The single workflow](../../.github/workflows/ci.yml) runs on direct `main` pushes, version tags, PRs and manual dispatch. No PR is required to use it. Only superseded runs of the same PR are cancelled; main/tag/manual executions are retained. A central preflight checks clean source, tag/version/notes, existing pins and tracked, nonempty `.uid` sidecars for application GDScripts and shaders before expensive jobs. Generate sidecars with the pinned editor and commit them with their source; missing sidecars can make import invalidate a previously clean export identity. This follows [Godot's UID version-control contract](https://godotengine.org/article/uid-changes-coming-to-godot-4-4/). The prototype stays in the same workflow, avoiding a cross-workflow dependency.

CI selection runs [automatic companion qualification](../companions/README.md#automatic-qualification) once before dependent jobs. Unchanged inputs need no editor. Eligible changes require checked Godot runs and solver changes also require paired replays. The job summary lists the result and the companion artifact keeps evidence for seven days. Each application, visual and export checkout verifies the result against its own sources. Local `full` and `release` run qualification after import. The simulator-free `quick` check runs `python3 tools/ci/source_guards.py --enforce` against the installed inputs and reports any stale binding. D11g can accept current-law provenance, so its full owner check remains authoritative. Linux CI and queue fixtures run independently with verbose test IDs and Python fault traces. Both must succeed.

Every non-cancelled `scope` run and the local preflight enforce the [fixed-wing fleet baseline](../../docs/AIRCRAFT_CONTRACT.md#fixed-wing-fleet-baseline) with `python3 research/fixed-wing-unification/fleet_ledger.py --check`. The ledger fixture tests also run in the integration job.

When production is selected, `scope` also runs the existing `research/crash-economics/build_catalog.py --check`, `build_runtime.py --check` and `tools/trees/place_woodland_edges.py --check` before resource import. All three report failures even when a companion pin is stale. The selection receipt remains available when selection succeeded. Integration still checks the generated data and exercises runtime consumers.

[The selector](policy.py) records a v3 receipt, reports changed paths and distinguishes suggested domains from required jobs. Production and the prototype remain in shadow mode. A domain in `QUALIFIED_BASES` needs a reviewed, passing full base matching the event comparison exactly. No domains are enabled yet. The ten named guides in `SAFE_DOCS` are candidates only. Missing history, deletions, mode changes and manual or tag runs force full scope. Unknown paths keep all three domains. A changed REVOC logo also selects the pinned Avanti texture check.

Specialist jobs now run as required dependencies on matching changes and forced full runs. They cover the Linux kernel sanitizer, GOD TEST, Windows queue, MetalFX source, telemetry contracts, shadow CPU tests and paint generation. Keep both Windows tooling invocations while their installed dependencies differ. A packaging, engine or platform-admission PR also rehearses export and Windows launch. Only the official repository's annotated version-tag push can publish. See [release identity](../release/README.md#export-and-transfer-contract).

The fixture summary samples the last 100 main pushes and checks up to five successful runs for full production evidence. It reports a newer failure separately. History is informational. Unavailable history cannot authorize a skip. Direct main pushes keep independent results.

The scope job runs `check_docs.py` against the selected Git revisions. It checks new local links and anchors in these guides, including previously valid links that a changed target breaks. Existing unrelated link debt and links from guides outside the allowlist are not covered. External URLs are not fetched. A blanket `docs/plans/` exemption is unsafe: the fuel-system document builder consumes `docs/plans/fuel-mass-balance.md`.

The `CI required` job independently recomputes the selection from the event and Git history, verifies every selected job result, then reconciles exactly eight unit and one parse receipt against the checkout. It checks PR merge parents and fetches a missing comparison base only from the event's validated SHA. A receipt cannot choose its own comparison history. Failed, cancelled, missing or unexpectedly skipped jobs/receipts fail. Publication additionally requires export success. This job is not automatically a branch-protection setting: main had no branch protection or repository rulesets when inspected on 2026-12-16. This implementation changes neither. Release files are transferred and published by the [verified same-run helper](../release/README.md).

The UID preflight checks tracked presence and nonempty regular files. It does not validate UID contents or uniqueness; fresh import and source-drift validation remain required.

[Ubuntu package setup](ubuntu-apt.sh) uses the runner’s Ubuntu source list for both index updates and installation. Playwright invokes APT itself. On its disposable GitHub runner only, the helper configures APT to use Ubuntu sources before installing Chromium. Linux dependency-install steps have 15-minute deadlines and bounded APT transport timeouts/retries. These cover setup separately from the longer app suites; a stalled package mirror cannot consume an app job's entire six-hour allowance. Test failures are not retried.

### Installed RC native checks

RCV-33 also requires 960 native mud transport steps with reference agreement on each installed host. The gate runs `test_rcv_surface_transport.gd` with `-- --require-native` and checks its call count. A fallback-only run fails this gate.

The Linux and Windows RC build jobs qualify the evaluator and publish same-run artifacts. The required `native-rc-runtime` matrix then installs that matching pair without rebuilding and checks native body integration, the nitro midpoint, session guards and the 180-tick reference/native trajectory on each host. It requires a separate pass marker for the Névé 360. A legacy library that accelerates the trucks but falls back to GDScript for tracks fails this gate even if Godot exits successfully. Checked import, engine identity, logs and JUnit remain available in `rc-native-production-linux` and `rc-native-production-windows` for seven days. Export runs in parallel; publication still waits for the aggregate, including both matrix legs.

The Windows builder and runtime checks use `app/get-godot.sh`, so editor version and archive/executable pins have one owner. Runtime cache paths match the corresponding producer's paths as well as its OS/architecture/key; GitHub's [cache version also includes paths](https://docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching#matching-a-cache-key).

To run the installed-native checks locally after `research/rc-monster-truck/native/build.py --install-only` has accepted both platform receipts:

```sh
python3 tools/ci/check_rcv_native.py --godot "$(app/get-godot.sh)" --out-dir tmp/rcv-native-checks
```

Use a fresh output directory for every attempt. This proves the tested production integration on the executing host, not native hardware, controller or whole-package acceptance. Ordinary app shards keep their reference-only behavior when native libraries are absent.

## App phases and coverage

The [shared app-suite guide](../../docs/tools/shared.md#full-app-suite) owns commands. Full/integration source checks call `check-sources.sh` once; its generator roster includes checks previously repeated in the same CI integration job. The same gate also runs the independent Extra/Corsair moment-reference and installed-section invariants. Independent oracle calls and real-engine diagnostic checks are distinct and remain required.

Six helicopter reference tests now execute once in a full run: inflow, dynamic inflow, main rotor, tail rotor, airframe and aerodynamic stage. The unit runner supplies the five independent JSON oracles, retaining both ordinary assertions and reference comparisons in the same invocation. Their Python reference tests and generator freshness checks remain in the source phase. Standalone `integration`/`integration-source` retain the six runtime comparisons; only `all` and CI integration paired with all required unit shards omit those repeated calls.

For local diagnosis, `OPENRC_TEST_PART` additionally accepts `integration-source`, `integration-parse` and `integration-runtime`. They are partial checks. `integration` still runs all three; the unset default also runs every unit. CI retains the existing integration job and eight modulo unit shards until split-run evidence is available. Every standalone phase still imports its own checkout safely.

A failed integration gate no longer hides the rest of the job. Gates are isolated sections ([shared guide](../../docs/tools/shared.md#full-app-suite)); the app job sets `OPENRC_KEEP_GOING=1`, so `test.sh` runs every remaining gate and phase, lists each failed gate and still exits nonzero. A failed parse section writes no receipt. After a successful dependency install and import, the job's independent integration steps also run even when an earlier check step failed. `test_phases.py` covers keep-going, the default fail-fast stop and the parse-receipt case.

A full local run obtains unit-script parse/compilation coverage from each required `--script` execution, so it omits their duplicate standalone `--check-only` invocations. All other discovered GDScript files still receive explicit parse checks. CI opts into the same complement with `OPENRC_PARSE_WITH_UNITS=1` only in its integration job; its aggregate also requires all eight unit shards. Ordinary standalone `integration` and `integration-parse` commands retain full parsing. The flag is invalid in other modes, and the local full wrapper clears inherited partition settings.

`phase_roster.py` emits uniquely named v2 `roster-*.json` only after the entire selected parse/unit list succeeds and its source/runner bytes still match. It records `full`, `excluding-units` or `units` coverage explicitly, binding the complete phase roster, checked runner, pinned-editor getter and fixed-brake wrapper when applicable. CI independently recomputes the exact parse complement and eight disjoint unit partitions; their union must cover every discovered GDScript. Missing units cannot be excused by the reduced parse receipt. Repeated local runs retain prior receipts. These receipts prove discovered-script execution, not all transitive runtime inputs or individual assertion counts. Heterogeneous runtime checks still rely on the shell exit and existing checked-runner contracts; complete runtime-case inventory remains pending.

Visual group diagnostics, experimental receipts/reduction and `timings.tsv` are documented in [graphics tools](../../docs/tools/graphics.md#visual-capture-suite). CI prints available phase timings to the job log and step summary after the capture command, including on failure, so inspecting durations does not require downloading the complete image artifact. An absent report is identified explicitly. Opt-in `--run-id` receipts let `capture_groups.py` verify seven matching groups and their outputs; the result explicitly remains unqualified for production. CI continues to run the full capture command (bounded at 240 minutes) until rendered equivalence and complete coverage are established. Only manual dispatch with `visual_shadow: true` starts the non-blocking `visual-groups` matrix and `visual-shadow` comparison against the same run's full capture; the default is false while hosted equivalence remains unqualified. `CI required` and publication never depend on them; see [graphics tools](../../docs/tools/graphics.md#visual-capture-suite) for the comparison contract.

### Manual diagnostics and scheduling

Manual dispatch always runs full qualification with read-only permissions. Each additional option defaults to false.

| Input | Extra evidence |
| --- | --- |
| `unit_diagnostics` | Collect up to three failures per unit shard. A failure always prevents a success receipt. |
| `visual_shadow` | Compare seven isolated groups on two runners with the unchanged full capture. |
| `transfer_trial` | Store the six files at compression level 0 instead of 6. Send a second artifact containing the same Windows ZIP, v2 manifest and checksums to NK-4. Compare upload, download, retry and storage costs with a normal run at the same commit. |
| `macos_dmg` | Run the Mac smoke and produce a [Finder candidate](../release/README.md#mac-disk-image-candidate) for manual testing. No release upload. |
| `macos_smoke` | Verify the exact ARM64 Mac package, run a short headless Ugly Stik trace and check its reference backend. Review the report separately. The CLI bypasses player preferences. Home, pause, resume, saved settings, rendering, Gatekeeper and device acceptance still need desktop checks. |

`case_log.py` reconciles hosted Linux shell sections, expected CLI failures and unit script IDs with the source independently of JUnit. The case logs in the diagnostic artifacts record exit codes and timestamps. JUnit records reported physics backend identities when the flight prints them. A request alone cannot establish native coverage. Section counts cannot establish assertion counts. Use the native and package receipts for backend evidence.

Run the offline simulation from the repository root. It models eight shards using historical checked invocation durations, adds fixed-brake support to its owner and lists every unseen script assigned the median cost. Its queue simulation preserves one active push and the latest pending tip, holding observed durations fixed. Outputs are estimates only. CI still uses modulo scheduling and retains every main push.

```sh
python3 tools/ci/schedule_model.py \
  docs/research/release-readiness/PT1-CI-00/unit-timings-41200545486.json \
  docs/research/release-readiness/PT1-CI-00/ci-audit-2026-12-16.csv
```

### Compact capture diagnostics

Every full visual run also attempts a separate `capture-diagnostics` artifact, including failures. Open `index.html` locally for [paired review](../../docs/tools/graphics.md#visual-capture-suite). The helper prioritizes failed checked reports/logs, timings, paired images/sidecars and lighting metrics before other reports/logs and JSON/TSV. It excludes the same mutation/history/cache trees as the shadow inventory and caps payload at 64 MiB and each file at 4 MiB; `diagnostics-index.json` lists included hashes and size omissions. This is a best-effort review aid, never a complete receipt or qualification result. Preparation/upload are optional; the full raw capture upload below remains required. Hosted transfer/extraction and reconstruction still require a real artifact round trip.

### Capture artifact reconstruction

After a successful full capture, `capture_project_evidence.py` compares the two unfiltered ground-shader mutation projects. If every upload-eligible relative path, size, SHA-256 and mode agrees, `captures-app` stores `l9c/unfiltered-stripe-app` once and supplies `capture-project-copy.json` plus a standalone `restore-capture-project.py`. Restore the second independent project after extracting the artifact:

```sh
python3 /path/to/extracted-captures/restore-capture-project.py restore
```

The helper verifies the complete retained file set, creates fresh copies and publishes `l9c/stripes/raw-app` only after reconstruction matches. It refuses an existing destination, changed source bytes or inconsistent metadata. A failed copy leaves no partial destination and can be retried. POSIX modes are restored where supported; Windows verifies paths and bytes without requiring Unix permission semantics. The helper does not rerun a capture or establish rendering qualification.

For another Godot import or render, use a disposable copy of the matching source checkout and recorded mutation. The existing upload excludes hidden files, including source `.gdignore` controls: importing an extracted project without those controls can discover additional assets. Reconstruction preserves the archived file set; the source checkout supplies the complete import inputs.

Original projects remain unchanged on the CI runner. All renders, distinct shader mutations, comparisons, negative controls and logs still execute and remain in the artifact. Dotfiles/import caches and empty directories follow the existing artifact action's exclusions. Missing, different or unsupported project trees keep the full original upload. A failed/cancelled capture also keeps that path. Only this optional storage preparation tolerates failure; its raw step `outcome` and completed evidence output control the two mutually exclusive uploads. Test failures and upload failures remain failures. The source trees must be quiescent after the successful capture; this is not an atomic filesystem snapshot.

This removes duplicate artifact content when equivalence is observed, with no render/import scheduling change. Hosted compressed-size, upload-time and workflow-time savings require a completed hosted run; source-tree reconstruction alone does not establish post-import equality or a measured speedup.

## Verification and remaining rollout

```sh
python3 -m unittest discover -s tools/ci -p 'test_*.py'
python3 app/tests/test_ci_partitions.py
python3 app/tests/test_export_identity.py
python3 -m unittest discover -s tools/release -p 'test_*.py'
```

Fixtures use disposable repositories, fake engines/checkers and mocked GitHub operations to test omission, failure propagation, input drift and release retries. They do not export or publish the simulator. The [implementation evidence](../../docs/research/release-readiness/PT1-CI-00/README.md#implementation-follow-up) lists actual results and limits, including the separately verified hosted candidate export and six-file transfer. Current performance, rendered group equivalence, safe-scope activation and full release qualification remain in the [execution plan](../../docs/plans/release-ci-efficiency.md).
