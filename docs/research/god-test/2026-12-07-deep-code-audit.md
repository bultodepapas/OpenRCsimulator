# GOD TEST deeper code audit — 7 December 2026

**Audited source:** `1c7bcdd9189acf895a98c269478e1ab80282eddd`; `main` was rechecked before creating the audit branch.\
**Scope:** GOD TEST execution/report admission, debug CLI/bridge/MCP, settings/renderer restart contracts and adjacent audio evidence tools.\
**Change scope:** documentation, structured backlogs and portable research reproducers. No production fix is included.\
**Preceding work:** [15-finding audit](2026-12-06-code-audit.md) · [original retained evidence](2026-12-06-evidence/README.md).\
**Implementation:** [hardening work packages](../../plans/god-test-hardening.md) · [64-scenario expansion](../../plans/god-test-expansion.md).

## Assessment

This pass adds **14 findings, GDT-16–29**: **eight reproduced at Python/CLI/evidence boundaries and six established by source inspection**. Together with the previous audit there are **29 tracked findings**; none is claimed repaired by this documentation branch. Source findings include one limited-entry API retry gap and require their specified checked-engine verification.

The recurring issue is that intent, acknowledgement and evidence can diverge. A launched process is not necessarily handed off safely; an interruption can lose its meaning; an index can claim full coverage without its roster; and a bridge acknowledgement can name a screen that never opened. Strengthening those contracts should precede using the expanded settings/audio/display packs as unattended release gates.

The strongest additional examples are discriminating controls:

- A real campaign loop starts case two after the first readiness wait receives a mocked KeyboardInterrupt.
- A ten-case fleet fixture still reports passed when only one case remains or the same child is repeated ten times.
- A contradictory fixed-wing aircraft receipt is rejected by the tour reducer but accepted standalone.
- Crawl catches one error after 199 warnings, but misses it after 200 warnings without any log eviction.
- A gameplay audio checker accepts Dummy as its reported driver and can accept a waveform above its stated ceiling when its summary peak is stale.

These observations concern software contracts and synthetic retained evidence. They do not establish that an owner’s real campaign exhibited the failures, or that flight physics, actual OS teardown, physical audio or target display behavior is incorrect.

## Method and verification

| Check | Observed result | Scope |
|---|---:|---|
| Existing GOD TEST Python tests | 271 passed | Portable fixtures at the audited source. |
| Existing frame-watch Python tests | 31 passed | Adjacent stream/watch fixtures. |
| Existing audio-capture Python tests | 41 passed | Capture-checker fixtures. |
| Four newly committed reproduction scripts | All controls passed and recorded failures reproduced | Mocked process/bridge and synthetic evidence; no engine launch. |
| Three original reproduction scripts | Reproduced again | Confirms the prior recorded Python defects remain at this source. |
| GDScript settings/bridge paths | Source traced and independently reviewed | Proposed engine/device checks remain pending. |

The **343 existing passing tests** coexist with the new counterexamples because their input and failure boundaries differ. The [verification receipt](2026-12-07-evidence/verification.json) records commands, environment, results and scope. The [evidence guide](2026-12-07-evidence/README.md) explains how to rerun the probes. The lead inspected the emitted JSON against the expected controls and defect observations. Exit zero alone does not establish that every recorded defect reproduced: some original scripts print observations without asserting all of them. These are not repaired-production test passes.

P1 means fix before relying on the affected unattended lifecycle or automated verdict; P2 means a material correctness/integration defect; P3 means a bounded API or status issue. The source identity is the reviewed runtime/tool code; later audit-branch commits only add these documents and research inputs.

## Findings

| ID | Priority | Finding | Evidence |
|---|---|---|---|
| GDT-16 | P1 | Receipt publication can leave a spawned process without cleanup | reproduced |
| GDT-17 | P1 | Ctrl-C during readiness can start the next campaign case | reproduced |
| GDT-18 | P1 | Ordinary suite reports accept missing or duplicated planned cases | reproduced |
| GDT-19 | P1 | Snapshot reuse does not validate the receipt’s own map digests | reproduced |
| GDT-20 | P2 | Standalone fixed-wing reports accept contradictory aircraft identity | reproduced |
| GDT-21 | P2 | Opening Pause can be mistaken for opening the requested screen | static |
| GDT-22 | P2 | Player-equivalent choice commands bypass disabled UI controls and items | static |
| GDT-23 | P1 | Log sampling can turn retained engine errors into successful checks | reproduced |
| GDT-24 | P2 | Explicit graphics restart drops non-renderer launch constraints | static |
| GDT-25 | P2 | A failed persistent renderer choice still schedules a restart | static |
| GDT-26 | P3 | A same-store GPU recommendation retry can report OK without persistence | static |
| GDT-27 | P2 | Gameplay audio validation accepts contradictory native-driver and peak evidence | reproduced |
| GDT-28 | P2 | The audio fleet analyze-only command still launches the engine | reproduced |
| GDT-29 | P3 | A successful shared preference save can leave another save error stale | static |

### GDT-16 — Receipt publication can leave a spawned process without cleanup

**Priority:** P1 · **Evidence:** reproduced · **Status:** open.

**Trigger:** A receipt/private-session write fails after Popen but before the launcher returns ownership, or an interruption occurs during that publication.

**Observed/source-established behavior:** The successful control reaches owned stop. Injecting ENOSPC at each of five launch/session writes, and KeyboardInterrupt at the first launch receipt, leaves the fake child alive with no kill_group or runner stop call. The execution receipt contains an empty shutdown object; an initial receipt failure also leaves no durable launch receipt.

**Cause:** debugctl writes launch/session files outside the readiness cleanup guard, including writes after readiness. runner sets launched only after a successful launcher return, so its finalizer cannot close the ownership gap.

**Impact:** A real corresponding publication failure can strand a simulator process, consume resources and make the next run unsafe to admit. The reproduction establishes missing cleanup calls, not an actual leaked OS process.

**Repair:** Establish a guard immediately after spawn and retain it through every receipt write and ownership handoff. On all exits, clean up through the retained handle or explicitly preserve uncertain ownership. Report attempted and verified cleanup separately.

**Acceptance:** Inject errors and interruption at all publication boundaries. Require no live child after failed handoff, retained accurate failure/cleanup evidence where writable, and normal successful ownership transfer. Qualify process-group behavior on each supported OS.

**Source:** [tools/debug/debugctl.py](../../../tools/debug/debugctl.py) (reviewed lines 441–475) · [tools/godtest/runner.py](../../../tools/godtest/runner.py) (reviewed lines 639–653,770–776).

**Probe output:** [runner-results.json → launch_receipt_cleanup](2026-12-07-evidence/runner-results.json).

**Limit:** Real process creation and killing were mocked. This is separate from GDT-05: failure occurs before ownership handoff, rather than while publishing final results.

### GDT-17 — Ctrl-C during readiness can start the next campaign case

**Priority:** P1 · **Evidence:** reproduced · **Status:** open.

**Trigger:** KeyboardInterrupt occurs while waiting for the first case’s bridge readiness in a multi-case campaign.

**Observed/source-established behavior:** The two-case control exits 0 after two starts. With the first wait interrupted, the launcher invokes the mocked kill for that child, but case two still starts; suite.complete becomes true and the CLI exits 1 instead of terminating with cancellation.

**Cause:** debugctl catches KeyboardInterrupt together with ordinary readiness failures and returns status 2. runner turns that into RuntimeError, so the public campaign loop never reaches its KeyboardInterrupt cancellation branch.

**Impact:** The user’s stop request can be treated as a recoverable case failure while more work starts. This undermines bounded unattended execution and explicit cancellation.

**Repair:** After owned cleanup, preserve cancellation identity through launcher, runner and suite. Re-raise interruption or return a distinct structured cancellation outcome that the CLI must honor.

**Acceptance:** Interrupt early readiness through the actual suite entry point. Require zero later starts, an incomplete/cancelled ledger, retained first-attempt cleanup and exit 130. Keep ordinary launch-failure continuation and normal success as separate controls.

**Source:** [tools/debug/debugctl.py](../../../tools/debug/debugctl.py) (reviewed lines 461–468) · [tools/godtest/runner.py](../../../tools/godtest/runner.py) (reviewed lines 647–653,711–733) · [tools/godtest/godtest.py](../../../tools/godtest/godtest.py) (reviewed lines 576–615).

**Probe output:** [cancellation-results.json](2026-12-07-evidence/cancellation-results.json).

**Limit:** The public campaign loop and launcher control flow ran; Popen, readiness, stop and final child reduction were mocked. No real signal or process was used.

### GDT-18 — Ordinary suite reports accept missing or duplicated planned cases

**Priority:** P1 · **Evidence:** reproduced · **Status:** open.

**Trigger:** A non-campaign, non-tour suite index says complete=true while its case list omits planned slots or repeats a child path.

**Observed/source-established behavior:** A valid ten-case fleet startup fixture passes. Reducing its index to one case still returns report=passed, collection_complete=True and exit 0. Replacing all ten entries with the same child also passes.

**Cause:** The report command applies roster validation to campaign, while ordinary suite types trust complete and reduce whatever entries remain. planned_cases does not supply a universal coverage gate.

**Impact:** A fleet or standard-suite success can conceal most of the requested coverage or count the same evidence repeatedly.

**Repair:** Apply a shared planned-slot/evidence validator to every suite before a complete pass: count, order, manifest match, distinct attempt paths and expected repeated scenario occurrences.

**Acceptance:** Retain the complete ten-case control; reject missing, extra, duplicated, reordered and mismatched entries. Repeated scenario names are valid only when backed by their distinct planned attempts.

**Source:** [tools/godtest/godtest.py](../../../tools/godtest/godtest.py) (reviewed lines 462–475) · [tools/godtest/catalog.py](../../../tools/godtest/catalog.py) (reviewed lines fleet and matrix planners).

**Probe output:** [runner-results.json → ordinary_suite_roster](2026-12-07-evidence/runner-results.json).

**Limit:** Saved artifacts are synthetic. This is distinct from GDT-07’s interrupted-suite recovery refusal: this index falsely claims completion and receives a passed report.

### GDT-19 — Snapshot reuse does not validate the receipt’s own map digests

**Priority:** P1 · **Evidence:** reproduced · **Status:** open.

**Trigger:** A source receipt loses an originally listed file but retains its old source_digest, and that omitted file’s bytes change.

**Observed/source-established behavior:** The intact receipt detects the changed file. Removing its map entry while keeping the stale digest makes check_frozen return no changes. The real runner reaches a mocked launch reading the modified file and records source_changed=false. The tour reducer later rejects the digest mismatch.

**Cause:** The reuse check iterates only supplied map entries and does not verify source_digest/imported_digest or map structure before launch; the stricter digest check exists only in a later tour path.

**Impact:** A damaged or incompletely written receipt can allow a workload to launch with inputs that have not actually passed the declared frozen-input check.

**Repair:** Validate receipt format, both map digests, required structure and disjoint source/import path ownership before any reuse. Share that admission across ordinary runs, suites and tours.

**Acceptance:** Omit a source or imported entry with a stale digest, corrupt a hash and overlap the maps: every case must refuse before launch. A valid receipt must remain usable. Keep full directory-membership checks as the separate GDT-08 repair.

**Source:** [tools/godtest/runner.py](../../../tools/godtest/runner.py) (reviewed lines 395–411,595–610) · [tools/godtest/tour_report.py](../../../tools/godtest/tour_report.py) (reviewed lines 96–115).

**Probe output:** [runner-results.json → snapshot_receipt_integrity](2026-12-07-evidence/runner-results.json).

**Limit:** This concerns accidental receipt inconsistency. An unsigned editable receipt cannot protect against an actor coherently rewriting both content and hashes. No engine executed the changed bytes.

### GDT-20 — Standalone fixed-wing reports accept contradictory aircraft identity

**Priority:** P2 · **Evidence:** reproduced · **Status:** open.

**Trigger:** A full fixed-wing run’s retained selection and loaded-flight identity explicitly name a different aircraft from its manifest.

**Observed/source-established behavior:** A valid monitored tour child reports valid/complete and CLI exit 0. After changing only the two aircraft identity receipts, the standalone child still reports valid/complete, no issues and exit 0. The tour parent correctly rejects the same child and names both mismatches.

**Cause:** Standalone reduction checks activity and rotor identity but lacks the equivalent fixed-wing identity gate already implemented by the tour reducer.

**Impact:** Ordinary reports and campaigns can attribute completed evidence to the wrong requested aircraft despite an explicit contradiction in the retained evidence.

**Repair:** Share family- and phase-aware identity validation across standalone, generic-suite and tour reports. Reject contradictory required selected/loaded/model receipts.

**Acceptance:** Use a full flight control, then independently alter or remove each required identity field. Keep startup-only and legitimate pre-flight records admissible without demanding an aircraft that has not yet loaded.

**Source:** [tools/godtest/analysis.py](../../../tools/godtest/analysis.py) (reviewed lines 690–710) · [tools/godtest/tour_report.py](../../../tools/godtest/tour_report.py) (reviewed lines 405–409) · [app/debug/godtest_driver.gd](../../../app/debug/godtest_driver.gd) (reviewed lines 492–498).

**Probe output:** [runner-results.json → fixed_wing_identity](2026-12-07-evidence/runner-results.json).

**Limit:** The producer already checks aircraft during loading. This demonstrates a reducer inconsistency on contradictory saved evidence, not an observed live wrong-aircraft flight.

### GDT-21 — Opening Pause can be mistaken for opening the requested screen

**Priority:** P2 · **Evidence:** static · **Status:** open.

**Trigger:** An agent requests open screen=weather during an unpaused flight with no menu open.

**Observed/source-established behavior:** The bridge snapshots the stack, inserts Pause, calls the Home-only Weather opener, and accepts any stack change as success. Weather refuses outside Home, yet the returned opened field names weather while the actual screens contain Pause.

**Cause:** The postcondition compares the entire pre-action stack instead of verifying the requested surface. Automatic navigation is counted as fulfillment of the final action.

**Impact:** MCP can acknowledge an unavailable screen, crawl can count the wrong route as visited, and the flight can remain paused after an apparent successful action.

**Repair:** Verify the requested screen/window identity after the opener settles. Return the actual partial side effect and recovery state, or safely undo only the automatic pause under an explicit contract.

**Acceptance:** Test flight→Home-only Weather, applicable rotor restrictions, delayed openers and a valid flight→Settings control. Check the actual screen, pause state, MCP acknowledgement and crawl coverage.

**Source:** [app/debug/debug_bridge.gd](../../../app/debug/debug_bridge.gd) (reviewed lines 1571–1596) · [app/app_root.gd](../../../app/app_root.gd) (reviewed lines 4772–4775) · [tools/debug/debugctl.py](../../../tools/debug/debugctl.py) (reviewed lines 1024–1047) · [tools/debug/mcp_server.py](../../../tools/debug/mcp_server.py) (reviewed lines 369–370).

**Limit:** Source trace only. A focused checked Godot bridge/UI test remains required; no screen was opened in this audit.

### GDT-22 — Player-equivalent choice commands bypass disabled UI controls and items

**Priority:** P2 · **Evidence:** static · **Status:** open.

**Trigger:** choose/select targets a disabled OptionButton or disabled item; a related path targets a noneditable Range.

**Observed/source-established behavior:** Option selection unconditionally emits item_selected after programmatic select. Settings’ choice callback then assigns item metadata to its draft and previews it. Borderless Window Resolution is a concrete whole-control case; capability-disabled reconstruction/DRS/Reflex entries are item cases. The slider path similarly omits editable admission.

**Cause:** The option/list/tab/popup selection path does not check disabled/selectable state, although toggle and text paths have their own guards. look lists item labels without their individual availability.

**Impact:** An agent workflow advertised as following the player UI can dispatch a choice the player cannot make and receive success. Capability-based scenario planning becomes unreliable.

**Repair:** Check control and item availability before any write or signal, and expose availability reasons per item in discovery. Keep any raw low-level override explicit and separate from player-equivalent actions.

**Acceptance:** Disabled-control and disabled-item tests must observe zero emitted selection signals, unchanged draft and no preview. Cover read-only sliders and other supported widget types; an enabled control must change exactly once.

**Source:** [app/debug/debug_bridge.gd](../../../app/debug/debug_bridge.gd) (reviewed lines 769–813,3116–3119,3187–3218) · [app/ui/settings_screen.gd](../../../app/ui/settings_screen.gd) (reviewed lines 829–840,951–958,967–1012,1503–1506,1579–1679).

**Limit:** Source trace proves the unguarded signal/draft path. Visible selection, saved-file changes and actual unsupported GPU behavior were not executed and are not asserted.

### GDT-23 — Log sampling can turn retained engine errors into successful checks

**Priority:** P1 · **Evidence:** reproduced · **Status:** open.

**Trigger:** An error occurs after 200 warnings during crawl, or between the per-action log snapshot and next cursor read in run --fail-on-error.

**Observed/source-established behavior:** With 199 warnings then one error, crawl exits 1. With 200 warnings then one error, it exits 0 and reports zero errors; the simulated log retains that error with dropped=0. A second control catches an error during an action, while the same retained asynchronous error between checks is skipped and the script exits 0.

**Cause:** crawl requests one oldest-first page with the bridge’s default 200-record limit. run --fail-on-error re-baselines its cursor for each action instead of preserving an unbroken script interval.

**Impact:** A noisy or asynchronous failure can evade an automated regression verdict. smoke inherits the crawl boundary, and agents may continue after an actual logged error.

**Repair:** Maintain a continuous bounded log interval and a fixed end cursor; page through all required records or use verified error counters independently of sampled warnings. Detect evidence eviction as incomplete.

**Acceptance:** Cover 199/200/201 warnings before an error, multiple pages, asynchronous errors between commands, clean noisy controls and ring eviction. Script-level failure detection must not depend on attributing every error to a particular action.

**Source:** [tools/debug/debugctl.py](../../../tools/debug/debugctl.py) (reviewed lines 999–1016,1097–1115,1392–1394) · [app/debug/debug_bridge.gd](../../../app/debug/debug_bridge.gd) (reviewed lines 681–688) · [app/debug/debug_log.gd](../../../app/debug/debug_log.gd) (reviewed lines 71–84).

**Probe output:** [agent-results.json → crawl_* and run_*](2026-12-07-evidence/agent-results.json).

**Limit:** Production Python clients ran against a simulated bridge matching the documented filtering/order/limit behavior. No live engine log or socket was used.

### GDT-24 — Explicit graphics restart drops non-renderer launch constraints

**Priority:** P2 · **Evidence:** static · **Status:** open.

**Trigger:** A Home Settings graphics-mode restart occurs after launching with options such as Dummy audio, an explicit display driver/resolution or the admitted dynamic-resolution experiment flag.

**Observed/source-established behavior:** The replacement argument vector contains only an optional editor project path and the new rendering method. It does not retain those existing launch constraints. The separate automatic renderer restart already takes the original engine and user arguments.

**Cause:** HighGraphics.restart_arguments builds a fresh minimal argv; the explicit Settings restart uses it without carrying a reviewed set of continuing launch arguments.

**Impact:** The new process can lose the declared audio/display/experiment contract. An automation owner cannot treat the old process’s configuration or PID as the child’s verified state.

**Repair:** Define and preserve an allowlist of appropriate engine settings and Home-safe user flags while replacing conflicting renderer arguments. Capture the new process identity and effective settings after restart.

**Acceptance:** Check split/equals renderer flags, spaced paths, Dummy audio, explicit display driver/resolution and the Home-safe experiment flag. Then qualify actual parent/child ownership, profile and teardown on required platforms. Continue excluding technical direct-flight routes deliberately.

**Source:** [app/app_root.gd](../../../app/app_root.gd) (reviewed lines 2213–2240,657–662) · [app/render/high_graphics_profile.gd](../../../app/render/high_graphics_profile.gd) (reviewed lines 82–89) · [app/app_state/renderer_preference.gd](../../../app/app_state/renderer_preference.gd) (reviewed lines 174–191,231–237) · [tools/debug/debugctl.py](../../../tools/debug/debugctl.py) (reviewed lines 406–425).

**Limit:** Static argv loss is established. A native child selecting another driver, producing sound, or failing display initialization was not observed. Current GOD TEST does not execute this Settings restart.

### GDT-25 — A failed persistent renderer choice still schedules a restart

**Priority:** P2 · **Evidence:** static · **Status:** open.

**Trigger:** On a supported Windows/Linux non-ARM exported build using the production profile, saving or verifying renderer.cfg fails during an explicit Settings mode change.

**Observed/source-established behavior:** save_choice returns false, but AppRoot still sets the graphics profile environment, schedules a restart with the one-launch renderer argument and quits. The false result only suppresses forgetting a renderer failure guard.

**Cause:** The explicit restart path does not distinguish a supported persistent save failure from an intentional nonpersistent/editor route and has no player-facing retry/error decision at that point.

**Impact:** The immediate restart can appear to apply the mode while a later independent launch uses the prior saved choice. The persistence promise is not verified before leaving the current process.

**Repair:** For supported persistence, either retain the current process with a visible retryable error or explicitly offer a session-only switch. Preserve intentional source/private/unsupported-platform semantics.

**Acceptance:** Inject a failed exported save and failed readback in an owned fixture; verify old accepted data, guard handling and suppressed or explicitly qualified restart. Successful retry must survive both the child restart and a separate ordinary launch.

**Source:** [app/app_root.gd](../../../app/app_root.gd) (reviewed lines 2231–2240) · [app/app_state/renderer_preference.gd](../../../app/app_state/renderer_preference.gd) (reviewed lines 52–66,149–150,195–208) · [app/tests/test_renderer_preference.gd](../../../app/tests/test_renderer_preference.gd) (reviewed lines 185–224).

**Limit:** Source-only exported-build failure path. Expected false results on nonpersistent or unsupported routes are not counted as a defect; actual partial-write consequences remain unmeasured.

### GDT-26 — A same-store GPU recommendation retry can report OK without persistence

**Priority:** P3 · **Evidence:** static · **Status:** open.

**Trigger:** apply_gpu_defaults(false) changes effective recommendations, its save fails, and the caller retries on the same object after clearing the fault.

**Observed/source-established behavior:** The first call updates config before save, intentionally making recommendations effective for this session. The second call sees updated == config and returns OK without another save; an independent reload would still read the previous persisted values.

**Cause:** Effective session state and pending persistence share the same equality/no-op decision; a failed publication has no separate pending flag.

**Impact:** A future retry workflow can mistake a no-op session result for repaired persistence. The current AppRoot calls the method once at startup and warns on failure, which limits the presently exposed impact.

**Repair:** Track pending persistence separately, or verify the persisted baseline before returning a no-op success. Preserve session-only recommendations after the initial failure.

**Acceptance:** Use the same real store instance for failure and retry, then independently reload the file. Test unchanged recommendations with and without pending persistence, and preserve the fresh-store retry control.

**Source:** [app/app_state/display_preferences.gd](../../../app/app_state/display_preferences.gd) (reviewed lines 198–218) · [app/app_root.gd](../../../app/app_root.gd) (reviewed lines 472–485) · [app/tests/test_display_preferences.gd](../../../app/tests/test_display_preferences.gd) (reviewed lines 477–483).

**Limit:** A source-supported API/retry gap, not an executed UI bug. No current Settings retry button for this method was established.

### GDT-27 — Gameplay audio validation accepts contradictory native-driver and peak evidence

**Priority:** P2 · **Evidence:** reproduced · **Status:** open.

**Trigger:** A non-hull gameplay capture report identifies Dummy audio, or its stated peak disagrees with the supplied WAV.

**Observed/source-established behavior:** The valid native-labeled fixture passes. Changing only driver to Dummy also passes. A WAV at approximately -0.343 dBFS passes when its JSON still says -20.767 dBFS; the same waveform fails when its reported peak is corrected. The full-scale rail check alone does not catch this ceiling violation. This exceeds the checker’s -0.9 dBFS threshold for the captured Soundscape PCM; it does not measure the Master limiter or physical output.

**Cause:** General gameplay analysis returns driver metadata without native admission (the hull branch has an explicit check), and scores the JSON peak instead of reconciling it with waveform evidence already loaded. The producer derives its peak and 16-bit WAV from the same captured frames, so they should agree within declared conversion tolerance.

**Impact:** An audio integration can accept missing native-driver qualification or a contradictory signal-level report, undermining the proposed GOD TEST capture pack.

**Repair:** Require explicit supported native-driver evidence for native captures. Derive the relevant WAV metric, validate finite typed summary fields and compare producer metrics with their declared tap/quantization semantics.

**Acceptance:** Keep the valid control; reject Dummy/empty/native-unverified driver identities as appropriate. Reject a contradictory waveform/peak pair and a genuine ceiling crossing, allowing only a documented PCM quantization tolerance.

**Source:** [tools/audio/check_captures.py](../../../tools/audio/check_captures.py) (reviewed lines 79–160,304–306) · [tools/audio/test_capture_checks.py](../../../tools/audio/test_capture_checks.py) (reviewed lines 83–125) · [tools/audio/gameplay_probe.gd](../../../tools/audio/gameplay_probe.gd) (reviewed lines 136–152,245–255,270–272) · [app/audio/soundscape.gd](../../../app/audio/soundscape.gd) (reviewed lines 242–264).

**Probe output:** [audio-results.json → control, dummy_driver, contradictory_peak, truthful_high_peak_control](2026-12-07-evidence/audio-results.json).

**Limit:** Synthetic stereo PCM and the production Python checker were used. The non-hull producer observes Soundscape upstream of Master, not the final output. No actual native capture, Master limiter behavior, speaker output or source realism was measured.

### GDT-28 — The audio fleet analyze-only command still launches the engine

**Priority:** P2 · **Evidence:** reproduced · **Status:** open.

**Trigger:** Invoke check_fleet_sequence.py --analyze-only to inspect existing evidence without starting Godot.

**Observed/source-established behavior:** Before inspecting captures, main unconditionally calls list_aircraft, which requests a Godot subprocess with --headless, WASAPI and --list. The mocked probe records that invocation even in analyze-only mode.

**Cause:** Offline analysis shares the live catalog discovery path, despite the option’s explicit promise to analyze existing JSON/WAV captures without launching Godot.

**Impact:** An offline/agent workflow unexpectedly needs the engine and live runtime environment and can start work outside its intended analysis-only scope.

**Repair:** Use a validated retained catalog/request roster for offline analysis, or an explicit offline catalog input. Make current live-catalog verification a separate opt-in mode and preserve the distinction between requested subset and active-catalog coverage.

**Acceptance:** With --analyze-only and no engine installed, valid retained fixtures must analyze with zero Popen/subprocess engine calls. Missing roster/source evidence must be explicit, not silently upgraded to full-catalog qualification. Keep live-catalog discovery for actual capture mode.

**Source:** [tools/audio/check_fleet_sequence.py](../../../tools/audio/check_fleet_sequence.py) (reviewed lines 138–150,571–589).

**Probe output:** [audio-results.json → analyze_only_launch](2026-12-07-evidence/audio-results.json).

**Limit:** The engine subprocess was intercepted. Exit 1 in this bounded probe is expected from deliberately missing captures; the finding is the preceding engine invocation, not that missing data should pass.

### GDT-29 — A successful shared preference save can leave another save error stale

**Priority:** P3 · **Evidence:** static · **Status:** open.

**Trigger:** A language save fails, the fault clears, and a subsequent update-preference save succeeds through the same preferences dictionary; the reverse order is also relevant.

**Observed/source-established behavior:** The successful whole-file save includes the earlier changed language, but only the update state is refreshed. Settings can continue showing that language could not be saved and offer Retry even though that value is now persisted.

**Cause:** Language and update writes share a file/dictionary, while their error indicators are reconciled only by their own action paths.

**Impact:** The UI can misreport persistence after recovery and cause unnecessary retries or confusion about which settings survived.

**Repair:** After successful shared-file publication, reconcile affected indicators against the values actually published. Keep independent stores and failures separate; do not fold telemetry into this shared-file assertion.

**Acceptance:** Inject failure then success in both action orders with controlled update-service stubs. Independently reload the file, check both indicators and focus if Retry disappears; a later unrelated failure must not clear an unresolved error.

**Source:** [app/app_root.gd](../../../app/app_root.gd) (reviewed lines 1269–1279,3617–3668) · [app/ui/settings_screen.gd](../../../app/ui/settings_screen.gd) (reviewed lines 1377–1396) · [app/tests/test_ui_settings_integration.gd](../../../app/tests/test_ui_settings_integration.gd) (reviewed lines 373–413).

**Limit:** Source-only recovery/status finding. No external update request, telemetry action, settings save or engine interaction was performed.

## Additional gaps and opportunities

These remain separate from the 14 primary findings because they need a product contract decision, stronger evidence or a narrower implementation boundary.

| Area | Source-supported observation | Useful next action |
|---|---|---|
| Shared display-profile writers | Two stale stores can serialize whole drafts and overwrite disjoint changes from another writer. No simultaneous disk writes are needed. | Declare exclusive-writer or conflict/merge semantics before adding concurrent profile reuse; test two real stores in a disposable profile. Existing GOD TEST case isolation must remain mandatory. |
| Display-file durability | DisplayPreferences calls ConfigFile.save directly; the separate main-preferences transaction has stronger project-level handling. | Inject short/failed writes and interruption against a disposable file before claiming a specific corruption or durability failure. |
| Window geometry | Revert restores the geometry captured when Settings opened, including after a later manual window move and an audio-only edit. | Decide whether external manual geometry is part of the Settings transaction; test the selected rule on a real window manager. |
| Temporary camera input | Preference rollback can restore a saved camera choice instead of the pilot’s temporary pre-preview toggle. | Define whether saved-state rollback or transient-state rollback is intended; retain a camera-state checkpoint if required. |
| Log/command schema | The portable agent probe also records zero-cycle soak success and an args.cmd collision overriding sim_command’s intended wire command. | Reject invalid budgets and reserved transport-field collisions in a reviewed typed adapter. These are additional bounded observations, not live product executions. |
| Waiting breakpoints | A wait timeout can leave its underlying pause watch armed. Persistent nonwaiting breakpoints are intentional. | Define cancellation ownership and return a stable watch ID/status; never erase a newer replacement watch. |
| Audio observation | Logical cues, an upstream Soundscape capture and final Master output establish different facts. | Add explicit observation-point identity and a calibrated mute/gain stimulus before whole-game output assertions. |
| Restart ownership | A settings restart changes process identity and may change effective launch configuration. | Make restart an owned multi-process lifecycle with child readiness, driver/profile readback and verified shutdown. |

Relevant owners: [display persistence](../../../app/app_state/display_preferences.gd),
[main preference transaction](../../../app/app_state/preferences_file.gd),
[Settings](../../../app/ui/settings_screen.gd), [camera preferences](../../../app/render/camera/camera_settings.gd),
[debug commands](../../../app/debug/debug_bridge.gd), [client and MCP](../../../tools/debug/debugctl.py),
and [audio tools](../../../tools/audio/README.md). The secondary portable observations are retained in
[agent-results.json](2026-12-07-evidence/agent-results.json) so they can be assessed without inventing a live reproduction.

## Integration decisions

1. **Keep the current benchmark contract intact.** Introduce the functional profile/scenario adapter as a versioned extension; do not silently loosen fresh-profile, source or family admission.
2. **Share evidence validators.** Roster, identity, clocks and snapshot checks should have one owner used by standalone, suite, comparison and recovery paths.
3. **Treat UI completion as an observed postcondition.** A button signal or changed screen stack is not sufficient to say the requested action completed.
4. **Preserve cancellation and process ownership end to end.** Every post-spawn failure needs a controlled handoff or verified teardown, including receipt failures and explicit restart.
5. **Keep platform gates explicit.** Static and Python checks do not close macOS profile isolation, actual process-group cleanup, native audio, rendered layout or physical display qualification.

The [hardening plan](../../plans/god-test-hardening.md) owns implementation packages and acceptance.
The [expansion plan](../../plans/god-test-expansion.md) owns the proposed 64-case functional catalog.
Existing [GOD TEST commands](../../../tools/godtest/README.md) remain the authority for what runs today.

## Review disposition and limitations

Independent runner, agent-interface and settings reviews supplied bounded findings; the lead reran every retained portable probe and inspected the relied-on source paths. Geometry, shared-writer policy, direct-write crash durability, retiring audio gain and MetalFX receipt concerns were not promoted to demonstrated runtime failures. The GPU retry issue is explicitly limited to a same-instance retry API path, not an existing user-facing button.

An independent adversarial review of the integrated audit and plan found no remaining material blocker after corrections to command receipts, temporary-file instructions, audio observation scope and implementation ownership. The final seven-probe rerun matched all 32 recorded observation checks; exact commands, script/output hashes and those checks are retained in the verification receipt.

No production source was patched. No Godot import/run, GPU benchmark, physical controller, native audio playback, remote job or target-machine cleanup was performed. Those checks belong to the relevant repair package. Full repository CI and hardware qualification must not be inferred from the passing portable checks.
