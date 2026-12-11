# OpenRC Simulator — GOD TEST Senior Developer Audit

**Audit date:** 6 December 2026 (America/Bogota)\
**Repository:** [bultodepapas/OpenRCsimulator](https://github.com/bultodepapas/OpenRCsimulator)\
**Audited revision:** [`1c7bcdd9189acf895a98c269478e1ab80282eddd`](https://github.com/bultodepapas/OpenRCsimulator/commit/1c7bcdd9189acf895a98c269478e1ab80282eddd), the `main` head resolved at the start of this audit.\
**Scope:** GOD TEST’s Python CLI, planning, collection and finalization, frozen inputs, reports, comparison, recovery, relevant Godot driver/pilot code, documentation and portable tests.\
**Deliverable:** Audit, reproducible evidence, acceptance criteria and improvement plan. No production source changes, commits, pull requests or remote test jobs were made.

## 1. Assessment

GOD TEST already has a useful foundation for developers and AI agents. It supports repeatable scenarios, multiple vehicle families, isolated profiles, frozen inputs, phase-level observations, retained attempts and readable reports. The highest-value next step is to make evidence validation and recovery consistent across its entry points.

The principal problem is uneven enforcement. The performance tour has stronger source, host, observer, ownership and layout checks than ordinary run reports, generic suite recovery and a standalone frame diagnostic. A caller can therefore receive different levels of assurance from commands that appear to belong to the same testing system. This is particularly consequential for agents that use structured verdicts to decide whether to retry, compare or continue development. [Current workflow][readme] · [Ordinary and tour recovery][cli] · [Tour report][tour]

This audit records **15 prioritized findings: four P1, ten P2 and one P3**. Thirteen have reproduced Python/CLI, synthetic-artifact or injected-failure evidence. Two concern Godot runtime behavior established by source inspection and still need focused engine tests. The reproductions do not establish that these failures occurred in an owner’s real campaign.

The strongest examples are concrete:

- Two standalone reports missing source/engine verification evidence still produce an eligible startup comparison.
- A phase-index sequence that the reducer itself calls regressing still receives valid/complete phase evidence.
- Event bounds and frame intervals spanning six seconds can produce a passing 0.033-second startup target when the summary duration is inconsistent.
- Ordinary suite recovery can reach the retry call despite an unverified prior shutdown; it can also select a display wrapper as the engine.
- Exceptions in final cleanup or hashing can prevent publication of the execution receipt needed to explain or recover the attempt.

These are reasons to strengthen the existing implementation before depending on unattended recovery or automatic comparison decisions. They are not evidence of an incorrect flight-physics solver, a hardware performance regression or a security incident.

## 2. Method and evidence

The source checkout was pinned and clean. Python tests and offline probes ran under **Python 3.12.16 on Linux**. The repository’s documented Godot pin is **4.8-beta2**; this audit did not run that engine. [Engine pin][engine]

| Verification | Observed result | What it establishes |
| --- | --- | --- |
| `python3 -m unittest discover -s tools/godtest -p 'test_*.py'` | **271 tests passed**, 8.055 seconds in this environment | Existing portable GOD TEST fixture tests pass at the audited revision. |
| `python3 -m unittest discover -s tools/debug -p 'test_frame_watch.py'` | **31 tests passed**, 1.916 seconds | Adjacent frame-watch fixture tests pass. |
| Report probes with independently altered temporary artifacts | Reproduced six report/diagnostic defects | Behavior of the real reducers and public report/diagnostic commands on the specified inputs. |
| Runner probes with successful control and injected dependency failures | Reproduced execution-receipt loss and snapshot-membership gap | Runner control flow and filesystem validation behavior. No engine process was created. |
| CLI/recovery probes | Reproduced five workflow findings, including two distinct resume cases | Real planning/reducer behavior; actual retry launch and its new result were mocked. |
| Driver and pilot inspection | Two source-level findings | Precise code arguments; live Godot validation remains outstanding. |
| Final source check | Same pinned HEAD; clean tracked worktree | The audit did not modify the simulator. |

Passing 302 existing tests does not contradict these findings: the additional probes exercise inputs and failure boundaries that those tests do not currently establish. Test durations above describe this audit environment and are not simulator performance measurements.

The evidence bundle contains three portable reproduction scripts, their JSON outputs, both unit-test logs, a structured backlog and instructions. Scripts use temporary fixtures and do not launch Godot, access a GPU or submit a remote job. The report probe uses the repository’s test fixture helper, so reproduce it against the specified revision. The scripts report the observed baseline defects; they are not a production patch or a ready-made replacement for the owning test suites.

### Severity and evidence labels

- **P1 — High:** Incorrect assurance or recovery admission that should be fixed before relying on unattended operation or automatic comparisons.
- **P2 — Medium:** Incorrect behavior, loss of evidence, incomplete recovery or misleading diagnostics that materially cost developer time.
- **P3 — Low:** An interface ambiguity that can cause the wrong intent to be expressed or require avoidable investigation.
- **Reproduced:** Observed with the stated offline method. This does not imply an actual flight or hardware reproduction.
- **Static:** Established by current source and its contract; a targeted Godot check is still needed.

## 3. Existing strengths to retain

The tool already provides scenario discovery and family filtering, JSON manifests, dry-run expansion, functional headless modes, selected phases, scenario campaigns, repeat counts and snapshot reuse. Its brief reports expose execution, data, coverage, flight outcome and backend observations. These features should be refined rather than recreated under another CLI. [Commands and reports][readme]

The runner verifies copied file bytes, isolates profiles, retains input identity and inspects engine diagnostics beyond the operating-system exit code. The main frame reducer checks stream receipts, hashes, sequence, metric shape, trailer and contiguous clocks. Missing requested phase samples already remain unavailable rather than turning into zero-millisecond successes. These are useful design decisions. [Runner][runner] · [Main reducer][analysis]

The performance tour adds stronger ownership, host/boot, engine and observer checks and a planned case layout. It also distinguishes a performance screen from hardware qualification. The documentation explicitly says that the current comparator is exploratory and that repeated paired statistics and whole adaptive-flight equivalence are unfinished. The planned scenic/crash R2 route is also explicitly unimplemented. Those declared limits are not counted as newly discovered bugs here. [Tour guide][tour-guide] · [Tour recovery][cli] · [Plan][plan]

## 4. Findings

### GDT-01 — P1 — Missing identity evidence can still permit a comparison

**Evidence: reproduced; standalone reports and `compare`.**

`analysis.report` rejects a truthy `source_changed` and an explicitly false `engine_command_verified`; absence satisfies neither condition. The comparator checks whether the two `engine_files` values differ, so two missing values compare equal. [Source: analysis.py, identity checks and comparator][identity-code]

The probe creates two distinct, initially valid fixture runs, then removes `source_changed`, `engine_command_verified`, `engine_files` and `engine_files_changed` from both execution records. Both reports still return `data=valid` and `performance=single_run_screen`. Their startup comparison returns `eligible=true` with no reasons.

**Impact:** The comparison does not positively establish the engine identity or the clean input state it needs. The existing exploratory label correctly limits statistical claims, but it does not supply missing provenance.

**Repair:** Require explicit clean identity evidence for eligible performance/comparison results. Validate a nonempty engine identity with the expected hash shape. If legacy artifacts remain readable, label the unsupported assurance explicitly; preserve useful raw data while making affected comparisons ineligible.

**Acceptance:** Missing, malformed, changed and contradictory receipts must each produce a stable reason code and an ineligible comparison. Two absent identities must never satisfy a matching-identity requirement. Preserve a valid control case.

**Probe:** `reproduce_evidence_gaps.py`, result `identity`.

### GDT-02 — P1 — Invalid phase chronology can remain eligible

**Evidence: reproduced; standalone phase screens and comparisons.**

The main reducer catches the pace accumulator’s phase-order exception, stores it inside integrity details, and continues collecting frame distributions. It also does not require every stream phase index to have a matching runtime phase record. [Source: analysis.py, stream reduction][phase-code]

The probe supplies a correctly hashed, contiguous stream with indices `0,0,1,1,0,0`, while the runtime records only phase 0. The stream includes two 50 ms intervals assigned to unknown phase 1. The result says `data=valid`, `coverage=complete`, and `performance=single_run_screen`; integrity simultaneously says `pace phase index regressed`. The reported phase-0 p95 is 10 ms and a startup comparison is eligible. Event duration was adjusted consistently in the integrated probe so this is separate from GDT-03.

**Impact:** Retaining useful raw timings is reasonable; presenting inconsistent phase evidence as an eligible phase result is not. An agent inspecting only the primary verdict misses the contradiction.

**Repair:** Validate chronological phase membership independently of optional simulation-pace channels. Reconcile raw indices with recorded phases and make affected screens/comparisons ineligible. Keep the data available for diagnosis, with its limitation visible.

**Acceptance:** Test unknown indices, phase re-entry, repeated indices across chunks, and valid repeated phase *names* with distinct occurrence indices. Do not invalidate ordinary interval-boundary crossings merely because a frame starts in one phase and ends in another.

**Probe:** `reproduce_evidence_gaps.py`, result `phase_order`.

### GDT-03 — P1 — An inconsistent duration can pass a startup target

**Evidence: reproduced.**

The reducer checks that `wall_seconds` is a finite nonnegative number, then uses it directly for startup/loading target decisions. It does not reconcile it with the event timestamps. The driver explicitly derives that field from `end_usec - start_usec`. [Reducer duration/target logic][duration-code] · [Producer formula][duration-producer]

The probe has 100 contiguous 60 ms intervals and event bounds spanning **6.0 seconds**. With a consistent `wall_seconds=6.0`, the five-second startup target fails. Changing only that summary field to `0.033` leaves data valid and makes the startup target pass at **33 ms**.

**Impact:** A summary/producer mismatch can change a target verdict even when the underlying evidence contradicts it. This is a software contract failure, not a measured six-second startup in the real simulator.

**Repair:** Derive the scored event duration from validated timestamp bounds or reconcile the redundant field within a documented precision tolerance. Preserve the existing distinction between event-bounded duration and the sum of intervals assigned at interval end.

**Acceptance:** A six-second event must not pass the five-second target through a contradictory summary. Test reversed bounds, missing timestamps, nonfinite values and legitimate phase-crossing intervals.

**Probe:** `reproduce_evidence_gaps.py`, result `duration`.

### GDT-04 — P1 — Ordinary resume lacks the tour’s ownership and identity admission

**Evidence: reproduced with a real prior reducer and a mocked retry; source tracing.**

Generic `resume_suite` retries an unsuccessful case without calling the tour’s `_verified_retry_identity`. It does not positively bind the original shutdown, launch PID, host/boot, engine hashes and observer identity before reaching `run`. [Ordinary recovery][resume-code] · [Stronger tour admission][retry-code]

In the probe, the real prior report is ineligible because `shutdown.stopped=false`. Nevertheless the ordinary recovery path calls the mocked retry. No live duplicate process was created in this audit, and the probe does not claim one; it establishes the missing prior-attempt admission check.

There is a related concrete engine-selection bug. Ordinary resume uses `execution.command[0]` as the engine. For rendered Linux sessions without a display, the debug launcher prepends `xvfb-run`, making that wrapper the first argument. A separate stopped, rendered fixture reaches the retry call with the wrapper selected as `godot`, rather than the recorded engine executable. [Wrapper construction][wrapper]

**Repair:** Extract a shared recovery validator with the correct policy for each run type. Verify stopped ownership and compatible source/engine/observer evidence, preserving managed-host supervisor rules. Identify the engine from verified `engine_files` and its position in the command, not an assumed first argument. Do not require an irrelevant performance-only observer for a functional run.

**Acceptance:** No retry call when prior ownership is unknown or conflicting, shutdown is unverified, or the original engine changed. Correct selection with Xvfb and Windows console wrappers. Explicit retention of prior attempts and actionable refusal reasons.

**Probe:** `reproduce_workflow_contracts.py`, results `resume` and `wrapped_engine_resume`.

### GDT-05 — P2 — Finalization errors can suppress the execution receipt

**Evidence: reproduced by dependency fault injection, with a successful control.**

Resource and GPU cleanup errors are caught, but `bridge.stop`, final `source_identity()` and `check_frozen()` calls can throw before the final `execution.json` write. [Source: runner.py, finalization][cleanup]

The control writes the receipt. Three separate injections—session-metadata I/O failure during stop, disappearance of a current-checkout file during final hashing, and an unreadable frozen artifact—each retain `runtime.json` but produce no execution receipt.

**Impact:** The evidence needed to explain shutdown and admit recovery is lost. A stop exception leaves ownership unknown; the later hashing failures occur after stop was attempted. Neither result proves an orphaned process. Ordinary bridge connection errors already have handling inside `debugctl.stop`; the injected stop case concerns an error outside that normal return path.

**Repair:** Finalize independent steps through guarded stages, retain the original error plus cleanup errors, and attempt atomic receipt publication even when a prior stage failed. Use explicit unknown states. An evidence write cannot be guaranteed when the destination itself is unwritable. Never broaden process cleanup beyond proven ownership.

**Acceptance:** Inject each failure independently and verify that an available destination receives a diagnostic execution receipt, shutdown state is accurate, and unsafe recovery remains refused. Include cancellation during finalization.

**Probe:** `reproduce_runner_boundaries.py`, result `finalization`.

### GDT-06 — P2 — Total phase counts can conceal a missing cycle

**Evidence: reproduced; standalone reporting and comparison.**

Rendering validation counts phase names across the entire run. It checks that each recorded cycle is within range but does not require the expected occurrences in each cycle. The generic report adds presence checks, not a complete cycle layout. [Rendering coverage][render-counts] · [Generic coverage][coverage]

A two-cycle fixture requesting selection supplies two complete selection records, both in cycle 0, with no cycle-1 record. It reports valid data, complete coverage and an eligible selection comparison.

**Repair:** Compare the full expected per-cycle occurrence sequence with observed records. Give intentional global phases such as startup an explicit rule, and represent repeated maneuvers as distinct occurrences. Reuse the tour’s stronger layout concepts without hard-coding every workload to the tour roster.

**Acceptance:** Missing, duplicated or misplaced cycles cannot pass. Valid repeat occurrences remain supported. Include both headless and rendered receipts and preserve setup phases separately.

**Probe:** `reproduce_evidence_gaps.py`, result `cycles`.

### GDT-07 — P2 — Interrupted ordinary campaigns lose convenient recovery

**Evidence: reproduced partial-suite refusal and source inspection.**

The main command pre-populates case slots only for the performance tour. Other suites append results after a case finishes. Generic resume then rejects a mismatch between planned and recorded case counts with an instruction to start again. Explicit campaigns also use a full-roster validator before reporting or resuming. [Suite construction][suite-build] · [Resume and campaign reporting][resume-code]

**Impact:** Interruption between cases leaves completed work on disk but blocks the normal resume flow. A partial explicit campaign can also fail suite-level reporting before showing the completed children. This is avoidable repeated work and manual artifact navigation.

**Repair:** Use durable planned slots for every suite. Record pending, preparing, running, finalizing and terminal states, with append-only attempts. Permit read-only reporting of partial rosters while clearly marking them incomplete. Resume only after shared recovery admission has established the state of the interrupted owner.

**Acceptance:** Interrupt before launch, during a case, after report creation and between cases. Every planned slot remains visible; completed valid cases are reused; unknown owners are refused; pending cases start once after reconciliation.

**Probe:** `reproduce_workflow_contracts.py`, result `incomplete_quick_suite`; campaign report refusal is established by `verify_campaign_roster` and its caller.

### GDT-08 — P2 — Frozen validation does not detect added runtime inputs

**Evidence: reproduced filesystem-validator behavior; runtime effect not executed.**

`check_frozen` checks only files already named in the receipt. Adding a new `app/override.cfg` leaves it returning an empty change list, whereas changing a known project file is detected by the control. [Snapshot validator][snapshot]

An override file can affect Godot project settings. The fresh checked-import path and macOS launch isolation explicitly refuse such files, but the direct prepared-cache/reused-snapshot path on Linux/Windows does not apply that same rejection. [Checked import][import-guard] · [macOS guard][mac-guard] · [Godot override documentation][godot-overrides]

**Impact and limit:** This is a membership blind spot in the frozen-input guarantee. The probe did not run an altered setting or establish a changed performance result. Some effects would be caught by later profile, renderer or runtime checks; not every added file affects execution.

**Repair:** Verify the set of runtime-relevant inputs as well as their hashes. Refuse unexpected override/configuration inputs before launch and during revalidation. Distinguish legitimate generated files and recorded import outputs from unexpected source files; blindly rejecting every generated file would create false failures.

**Acceptance:** Added configuration, script and dynamically loaded input fixtures are detected as appropriate; legitimate declared imports still pass. Apply the same policy during reuse and offline revalidation.

**Probe:** `reproduce_runner_boundaries.py`, result `snapshot_membership`.

### GDT-09 — P2 — A public diagnostic summarizes an interrupted stream without warning

**Evidence: reproduced through the public Python diagnostic CLI.**

`frame_phases.py` reads chunk rows directly and produces summaries without first validating the stream header/trailer, sequencing, receipt or hash. The performance guide documents this as a standalone command. [Diagnostic reader and CLI][frame-phases] · [Tour guide][tour-guide]

Starting with a valid stream, the probe deletes its trailer. The main report correctly marks it ineligible. The separate phase diagnostic exits zero, labels two rows valid and returns ordinary timing summaries and `largest_excess=render`, with no incomplete-evidence warning.

**Impact:** A human or agent can receive ordinary-looking attribution from evidence another command has rejected. Here `valid` refers to phase rows, but the command does not expose the missing stream-level assurance.

**Repair:** Share the stream validator. If interrupted-prefix analysis is useful, expose it as an explicit mode with complete/unverified status, observed range and stable limitations. Raw partial timing can remain useful without being presented with the same assurance as a complete capture.

**Acceptance:** Truncated trailer, changed hash, reordered chunks and short metric arrays produce a controlled refusal or a clearly labeled partial result. Healthy streams keep their current values.

**Probe:** `reproduce_evidence_gaps.py`, result `phase_diagnostic`.

### GDT-10 — P2 — Corrupt phase records can leave a stale valid report

**Evidence: reproduced through `godtest.py report`.**

The reducer notices a non-object phase record but only breaks its validation loop; later logic dereferences the same invalid entry. [Malformed-record handling][malformed]

The probe first generates a valid report, changes `runtime.phases` to `[null]`, then invokes the public report command. It exits 1 with an unhandled `AttributeError`. The previous JSON and HTML remain byte-for-byte unchanged and still say `data=valid`. This is not a silent successful command: the failure is visible in the terminal, while the older report remains easy to mistake for the latest evaluation.

**Repair:** Validate shapes before downstream access, retain malformed records as diagnostic evidence, and produce a safe ineligible result when possible. Tie report identity to input digests and publish its related files consistently. If regeneration fails, make the old result’s freshness explicit rather than presenting it as current.

**Acceptance:** Regenerate after malformed phases, wrong numeric types, missing artifacts and truncated JSON, both with and without an existing report. No traceback should be needed to interpret a routine corrupt-artifact failure; no old result should appear to certify the changed input.

**Probe:** `reproduce_evidence_gaps.py`, result `stale_report`.

### GDT-11 — P2 — Accepted ordered phases are not always executed in that order

**Evidence: planner acceptance reproduced; execution behavior is static.**

The manifest contract specifies ordered phases. A custom `recover → settings → recover → home → shutdown` list is accepted. The driver skips `settings` and `environment` during its phase loop, then runs them in fixed later positions. Both recovery maneuvers therefore precede settings. It also records a Home phase before the environment transition even when the declared route puts environment before Home. [Manifest contract][manifest-contract] · [Driver route][driver-route]

**Impact:** An accepted workload can mean something different from the user’s sequence. Name-presence coverage does not establish that the intended transition order happened. This matters for reproducing state-dependent faults.

**Repair:** Either implement ordered transitions through a small explicit state machine, or reject unsupported ordering/repetition during planning. Required setup transitions should be represented separately so their presence cannot satisfy a different requested occurrence.

**Acceptance:** Focused Godot tests for settings between repeated recoveries, environment/Home ordering, and repeated transition phases. Compare requested and observed occurrences per cycle. No live execution of this defect was performed in the audit.

### GDT-12 — P2 — Landing contact observations include unsupported wheels

**Evidence: static.**

The landing pilot counts positive gear compressions. Once *any* wheel is supported, it computes minimum runway margin and maximum contact sink from **all** landing-gear contacts, including wheels whose compression is zero or negative. The compression API documents gear-data ordering and nonpositive compression in the air. The README promises supported-wheel runway margin. [Pilot contact logic][pilot-contact] · [Compression contract][compression] · [Measurement description][readme]

**Impact:** A raised wheel outside the runway can produce an off-runway-contact observation even when the supported wheel is inside. The raised wheel’s rotational velocity can also inflate maximum contact sink. This is a telemetry attribution defect; the audit did not demonstrate a changed flight trajectory.

**Repair:** Update contact observations only for the corresponding positive-compression entries, with explicit handling of a shape mismatch. Preserve the separate datum-sink observation and its meaning.

**Acceptance:** One supported wheel inside the runway and one airborne wheel outside with a larger downward velocity must not produce the outside-contact warning or the airborne wheel’s sink value. Then support the outside wheel and confirm both observations appear. Run this as a focused Godot pilot test.

### GDT-13 — P2 — Dry-run accepts an impossible renderer/driver pair

**Evidence: reproduced without launching.**

`performance-tour --rendering-method gl_compatibility --rendering-driver vulkan --dry-run` exits zero and returns `managed_admission.status=fits_queue_limit`. Applying `runner.rendering_options` to its first case then raises `Compatibility requires the OpenGL driver`. Catalog validation checks enum membership but leaves this cross-field constraint until execution. [Catalog validation][catalog-validation] · [Runtime rendering validation][render-options]

**Impact:** The plan is not executable even though its output contains a positive queue-budget status. A managed submission can advance toward preparation before encountering a host-independent rejection. The budget status itself is correctly about budget; it should not be the only positive signal an agent can see.

**Repair:** Validate host-independent cross-option rules during planning. Make host-dependent checks explicit as verified, deferred or rejected, using the selected worker’s capabilities. Separate plan validity, admission feasibility and budget fit in output.

**Acceptance:** Impossible pairs are rejected before output creation, freezing or job submission. Platform-specific unknowns remain visibly deferred until resolved against the target host.

**Probe:** `reproduce_workflow_contracts.py`, result `invalid_renderer_dry_run`.

### GDT-14 — P2 — Matrix labels can contradict effective settings

**Evidence: reproduced.**

`matrix --time night --dry-run` emits a case named `matrix-day-calm-clear-medium` whose actual `time` is `night`. The matrix builds the effective scenario with overrides, then derives its ID from the original loop variables. Weather, sky and detail overrides have the same structural problem. [Source: catalog.matrix][matrix]

**Impact:** Filenames and case labels misrepresent the experiment. Overrides can also reduce the intended diversity while retaining labels that imply broader coverage.

**Repair:** Derive display labels from resolved settings, or retain separate immutable template identity and explicit effective labels. Detect duplicate effective configurations and explain whether they are intentional repeats.

**Acceptance:** Every displayed matrix label matches effective conditions. Overriding dimensions never silently claims unexecuted conditions or pairwise coverage. The current matrix is already documented as a fixed risk-based screen, not exhaustive pairwise testing.

**Probe:** `reproduce_workflow_contracts.py`, result `matrix_override`.

### GDT-15 — P3 — A required positional scenario is silently ignored with a manifest

**Evidence: reproduced.**

The parser requires a positional scenario for `run`, but the `--manifest` branch loads the manifest without using that scenario. Thus `run smoke --manifest car.json --dry-run`, with a valid `nitro-drive` manifest, schedules the nitro car rather than smoke. [Parser and manifest branch][manifest-cli]

**Impact:** The command expresses two apparent workload identities without making precedence clear. This can cause an agent or developer to run the wrong intended task while receiving a perfectly valid plan for another task.

**Repair:** Make manifest-driven and named-scenario input forms explicit, or reject contradictory identities with a clear diagnostic. Preserve documented CLI override precedence and show where each resolved value came from.

**Acceptance:** No required dummy scenario is silently ignored. Both invocation forms have unambiguous help and plan output, with tests for conflicts and intentional overrides.

**Probe:** `reproduce_workflow_contracts.py`, result `manifest_precedence`.

## 5. Architecture direction

The repair should consolidate contracts, not add another runner. Three shared models would address most of the observed fragmentation:

1. **Resolved plan:** stable scenario and occurrence IDs; ordered per-cycle phases; requested and effective settings; validation results; target-host constraints; timeout/budget information; observer policy; reproducibility identity.
2. **Attempt ledger:** every planned case slot and every attempt, including pending work, refusal, interruption, failed cleanup, reused results and the evidence/owner needed for recovery. Selection of a successful retry never erases failed observations.
3. **Validated evidence:** one representation of artifact identity, shapes, completeness, clock/phase consistency, provenance and available metrics. CLI reporting, HTML, comparisons and diagnostics consume this result with explicit policies.

Functional checking and target-hardware performance need different requirements. Sharing the model must not force full GPU monitoring into a headless smoke check. The common layer should explain which requirements apply and which claims the evidence supports.

Keep verdicts separate: execution completion, data validity, planned coverage, vehicle outcome, absolute timing targets, comparison/regression decision and hardware qualification. A missing requirement becomes an explicit unavailable/ineligible/inconclusive state. Preserve the current distinction between an exploratory comparison and a statistical conclusion.

Recovery also needs two separate decisions: whether a previous process is known to be stopped, and whether a new attempt will remain comparable. A changed boot can be compatible with knowing a process is gone while making a strict same-session comparison unsuitable; the policy should express both facts rather than broadening teardown or silently claiming equivalence.

Avoid a wholesale rewrite. Extract shared validation and ledger functions behind current commands, migrate one entry point at a time, and retain existing artifact readers where their limitations can be honestly labeled. The tour’s stricter implementation is a useful starting point, but it needs generalization for non-tour observer and workload policies.

## 6. Improvements that would save developer and agent work

The following are proposals, not claims that these commands already exist. Existing discovery, dry-run, brief reporting, snapshots, tour recovery and the test queue remain the underlying workflows.

### 6.1 A preflight command with exact next actions

Add an inexpensive `doctor`/preflight view that reports the engine pin and file availability, import readiness, native installation status, output capacity, sampler prerequisites, renderer/driver compatibility and target-host admission state. Use the existing helpers rather than reimplementing their logic. Distinguish checks that were performed locally from those deferred to a worker.

The useful output is: **what is ready, what prevents this plan from running, and the smallest supported action to fix it**. It should not download an engine, rebuild a kernel or reserve a GPU merely to answer a readiness question. This avoids discovering an inexpensive configuration error after snapshot preparation.

### 6.2 A stable machine interface across the entire lifecycle

JSON manifests and reports already exist, but an agent also needs a stable submission/result/error contract. Add a machine-output mode with one documented envelope on stdout, progress on stderr or a versioned JSONL event stream, stable reason codes, run/attempt IDs, evidence links and explicit retryability. Human messages remain concise and readable.

An illustrative proposed result could contain:

```json
{
  "schema_version": "proposed-v2",
  "run_id": "retained-run-id",
  "execution": "finished",
  "data": "ineligible",
  "coverage": "partial",
  "comparison": "inconclusive",
  "reason_codes": ["PHASE_TIMELINE_INVALID"],
  "recovery": {"owner_stopped": true, "automatic_retry_allowed": false}
}
```

This is a proposal, not the current schema. Automatic retry should be a documented policy, not an agent’s guess from a traceback or a substring. Do not change the existing meaning of exit codes without a version/compatibility plan.

Expose the same core through the existing OpenRC/testqueue integration when remote execution is appropriate. A second independent scheduler or MCP server would create another owner and another recovery path to audit.

### 6.3 Recovery that preserves useful work

Make every suite resumable from a durable full roster, subject to proven ownership and compatible inputs. Show completed, failed, pending, refused and unknown attempts before starting anything. Add a read-only recovery preview explaining which results will be reused, which cases will be retried, and which ownership questions block progress.

This is likely one of the largest practical savings: users avoid repeating successful cases, while agents avoid duplicate submissions after a disconnect. Build on the queue’s existing request handles and reconciliation rules. Preserve prior attempts and make selection explicit in the final report.

### 6.4 Failure explanation that points to evidence

Extend the current brief report with the first decisive failure, a stable reason, its relevant phase/case, supporting artifact locations, whether recovery is admitted, and one or two supported next commands. A missing native receipt, malformed stream, missed pilot gate and renderer mismatch need different next actions.

Keep observed evidence separate from possible causes. A long render interval should lead to a render-focused investigation with its scope, not an unsupported declaration that a particular GPU feature caused it. The existing frame-watch and graphics tools can supply the deeper views.

### 6.5 Portable reproduction bundles

Offer a pack/inspect workflow for a selected run or suite: requested/resolved manifest, source/engine/observer identities, original attempts, logs, validated metrics, compact explanation and a replay/reproduction recipe. Give artifacts relative logical paths plus preserved original locations, with a content manifest and verification on unpack.

Reuse the repository’s existing diagnostic bundle and retention conventions. Frozen source/import trees can be large, so make inclusion policy explicit: a lightweight diagnostic pack is not an executable reproduction pack. Report which referenced inputs remain external. This removes manual log stitching while preserving honest reproducibility limits.

### 6.6 Intent-based presets with visible measurement cost

Provide a small number of goal-oriented entry points over existing options:

| Intent | Existing foundation | Proposed simplification |
| --- | --- | --- |
| Check whether common workflows still function | `quick --headless`, scenarios, campaigns | One functional preset with a clear coverage statement. |
| Reproduce a specific transition or failure | `run`, selected/isolated phases, debug bridge | Guided selection of a compatible scenario and phase, with a small diagnostic preset. |
| Measure a candidate change | `performance-tour`, resources, watcher, comparison | An explicit measurement plan with host, resolution, repeat and observer policy. |

Retain exact manifests for advanced users. Show which observers are enabled and why. Keep screenshot/video capture outside timed measurements unless a separate contract intentionally measures that cost; the existing workflow already takes this distinction seriously.

### 6.7 A constrained scenario builder

Make the catalog describe capabilities and allowed combinations in a versioned machine-readable form. An interactive shell flow, editor integration or thin UI can then offer valid vehicle/start/phase/weather choices, show unavailable options with a reason, and export the same manifest used by the CLI.

Prioritize supported ordered steps and explicit setup dependencies. GDT-11 should be fixed before advertising arbitrary composition. Avoid turning manifests into an unrestricted scripting language: a modest typed vocabulary with reproducible semantics will be easier for agents to plan and for developers to maintain.

### 6.8 A smarter experiment matrix

Allow users to choose dimensions, constraints, representative coverage and a case budget. Show the resolved combinations, duplicates and excluded combinations with reasons. A pairwise option can be useful when explicitly selected and correctly implemented; the current fixed risk screen should keep its existing name and limited coverage claim.

An adaptive planner can propose extra cases based on a failure, but it must preserve the original planned experiment and identify the added diagnostic cases. This prevents a changing campaign from appearing to be one fixed benchmark.

### 6.9 Repeated comparisons and change-aware checking

For performance work, add paired/repeated comparison with a declared ordering policy, warmup definition, observer configuration, practical effect threshold and an inconclusive outcome when evidence is insufficient. Report distributions and variability along with the effect. The existing guide already identifies repeated paired statistics as unfinished; do not convert the current single-pair screen into an automatic regression gate by merely changing its label.

For ordinary development, a change-aware planner can suggest the smallest affected checks from explicit ownership/dependency rules. Show its coverage basis and route unknown changes to a broader appropriate set. This should reduce unnecessary work without silently claiming that unselected tests are covered. Required project and CI gates remain in force.

### 6.10 Reports that answer the next question quickly

Improve the existing HTML report with a planned-versus-observed phase/cycle view, filters for failed/incomplete cases, an attempt history, input/reducer identity, and synchronized evidence links. Make stale or partial artifacts visually obvious. The first view should answer: **what happened, can this evidence support the intended decision, and what should I inspect next?**

A large dashboard is lower priority than reliable structured results. A thin interface over the same core avoids duplicating validation and keeps the CLI useful on developer machines and remote workers.

## 7. Recommended delivery sequence

| Stage | Scope | Exit condition |
| --- | --- | --- |
| 1. Trustworthy evidence | GDT-01, 02, 03, 06, 09, 10 | Shared validators prevent the reproduced contradictory results; diagnostic prefix analysis is explicitly labeled; corrupt inputs cannot leave an apparently current valid report. |
| 2. Recoverable execution | GDT-04, 05, 07, 08 | Every attempt is retained; cleanup failure produces an accurate receipt when storage permits; retries require ownership/identity admission; ordinary interrupted suites preserve reusable work. |
| 3. Honest planning and runtime semantics | GDT-11 through 15 | Accepted plans have consistent identities/options and implemented order; focused Godot tests establish contact telemetry and phase-transition behavior. |
| 4. Developer/agent efficiency | Preflight, stable machine envelope, recovery preview, failure explanation, portable pack | A developer or agent can discover, plan, run, inspect and recover without manually stitching files or interpreting terminal prose. |
| 5. Better experiment design | Constrained builder, explicit matrix coverage, repeated comparisons, change-aware selection | New claims have their own acceptance evidence; actual target hardware validates measurement workflows. |

Ship these as small reviewable changes. Avoid combining validator changes, CLI redesign, scenario semantics and statistical qualification in one large patch. The structured backlog in the evidence bundle identifies a focused acceptance test for each finding.

## 8. Verification strategy for repairs

Use the existing portable suites as regression coverage, then add focused tests derived from these counterexamples. Favor failures at the actual public boundaries: report command, diagnostic command, dry-run plan, resume admission and runner finalization. Do not only test a new helper in isolation if a caller can still bypass it.

For phase evidence, test order, membership, cycle/occurrence count and event duration separately. Preserve the documented interval-end assignment and optional-channel semantics. In particular, lack of simulation-pace channels need not invalidate unrelated raw timings; a contradictory phase identity should invalidate claims that depend on that identity.

For recovery, use a state table covering interruption before/after each durable write and owner transition. Assert both what is retained and what is *not* launched. Include a valid wrapped-engine control. Ordinary functional scenarios should not inherit performance-tour-only prerequisites accidentally.

For the two runtime findings, use the checked pinned-engine runner and the smallest relevant Godot tests. A parser check does not establish navigation order or wheel-contact attribution. After shared orchestration/renderer boundaries change, follow the repository’s applicable Windows, macOS and Linux validation gates. Native backend selection, rendered observations and hardware performance remain separate claims.

For future automated regression decisions, use real supported hardware and the intended display contract: general 1920×1080 first, with the existing Apple Silicon Retina policy where applicable. Keep 240 Hz simulation behavior and float64 physics intact. No optimization or numerical-policy change is required to fix the audit’s Python evidence defects. [Repository contract][agents]

## 9. Limits and decisions

This was a focused source/portable-behavior audit, not a complete live product certification. It did not run Godot, test a radio/controller, measure GPU/CPU/RAM behavior during a real flight, exercise a real enrolled worker, perform target-platform cleanup, or qualify a native backend. It did not establish defect frequency in existing retained campaigns.

The review kept documented policy differences out of the defect count where the contract was not strong enough. For example, headless functional checks intentionally do not establish native rendered performance; the `require_native` naming could be made clearer through an explicit policy model, but the documented headless route should remain available. Likewise, incomplete event/trajectory artifact assurance is a reason to make per-artifact availability explicit before broadening the meaning of `data=valid`.

The recommended product direction is a simple surface over a consistent core: fast discovery, an honest resolved plan, one owned attempt lifecycle, a durable recovery ledger and evidence-backed results. More scenarios and richer UI will become more useful once these foundations agree across all commands.

## Source references

All repository links below are pinned to the audited revision. Runtime effects attributed to the two static findings still require the focused checks described above. External Godot documentation is used only to establish the role of `override.cfg`; the actual snapshot-validation behavior was reproduced from the pinned source.

[readme]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/README.md
[cli]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/godtest.py
[tour]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/tour_report.py
[tour-guide]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/PERFORMANCE_TOUR.md
[plan]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/plans/god-test.md
[engine]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/get-godot.sh#L4-L5
[agents]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/AGENTS.md
[runner]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/runner.py
[analysis]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/analysis.py
[identity-code]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/analysis.py#L594-L600
[phase-code]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/analysis.py#L160-L181
[duration-code]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/analysis.py#L758-L765
[duration-producer]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/godtest_driver.gd#L1294-L1298
[resume-code]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/godtest.py#L297-L343
[retry-code]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/godtest.py#L139-L203
[wrapper]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/debug/debugctl.py#L411-L422
[cleanup]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/runner.py#L770-L816
[render-counts]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/render_evidence.py#L207-L235
[coverage]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/analysis.py#L681-L689
[suite-build]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/godtest.py#L562-L595
[snapshot]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/runner.py#L395-L411
[import-guard]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/runner.py#L247-L259
[mac-guard]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/isolation.py#L30-L48
[godot-overrides]: https://docs.godotengine.org/en/4.6/classes/class_projectsettings.html
[frame-phases]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/frame_phases.py
[malformed]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/analysis.py#L603-L612
[manifest-contract]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/docs/plans/god-test.md#L705-L710
[driver-route]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/debug/godtest_driver.gd#L230-L280
[pilot-contact]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/research/performance/godtest/pilot.gd#L237-L258
[compression]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/app/sim/flight_session.gd#L3897-L3902
[catalog-validation]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/catalog.py#L111-L119
[render-options]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/runner.py#L504-L521
[matrix]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/catalog.py#L219-L226
[manifest-cli]: https://github.com/bultodepapas/OpenRCsimulator/blob/1c7bcdd9189acf895a98c269478e1ab80282eddd/tools/godtest/godtest.py#L355-L366
