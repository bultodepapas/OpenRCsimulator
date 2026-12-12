# Workshop qualification cards

[Delivery plan](workshop-experience.md) · [Measured baseline and reproducer](../research/aircraft-editor/AE-00-R2/README.md) · [Current test commands](../TOOLS.md#aircraft-workshop)

These are proposed release checks. Each card names a starting fixture and the extra assertion needed. Green existing suites do not automatically satisfy a card. Keep a failing input and the smallest successful counterexample. Run deliberately damaged files only in disposable copies.

## Correctness cards

Use the [checked runner](../tools/shared.md#one-godot-script) or configured pool. Names below refer to files under [app/tests](../../app/tests/). Use a fresh profile, then repeat with a migrated profile and a paused flight where supported. For a trial, compare draft, history, page, selection, camera, scroll, focus, previous simulation tick, recorder and world state before and after.

### F1 · Painted draft across restart

Start with `test_workshop_recovery_ui.gd`, `test_workshop_drafts.gd`, `test_moonrunner_overlay.gd` and `test_workshop_lighting_drafts.gd`. Use every selectable stock entry, all technical Stik records and an immutable legacy X8 record.

1. Change one registered region to `#327DE8FF`, apply a valid lighting edit, then type invalid raw text in a different field. Wait past the 750 ms debounce. Record the digest. Repeat with an explicit flush at shutdown.
2. Reopen in another process. Distinguish “record exists”, “compatible”, “restored” and “flight qualified”. Restore into a new unsaved build. Compare exact raw text, accepted inputs, profile and pins. Pending invalid input must still block Save and Test fly. Cancel that field, then freeze.
3. Repeat with backup recovery, conflicting writers, wrong model or slot hash, missing overlay, extra overlay, unknown version and a reused ID with changed bytes. Refuse incompatible inputs, retain readable records and never silently substitute a family. An old digest cannot delete a newer one.

**Palette preflight.** Reopen MoonRunner with no smoke endpoints, then exercise the same empty page on Twin Porter and Extra 300 EP. Require zero engine errors and no item selection against an empty selector. On Jensen save a non-first outlet at a higher step than the first outlet supports. Restore the exact slot, index and pending raw color. Delete the slot or shrink its palette in a disposable fixture and require refusal with the current draft unchanged. Confirm the guard works in both preflight and live UI.

**Separate structural validity from availability.** Start with the [two-process fixture](../research/aircraft-editor/AE-00-R3/README.md). Add a readable future profile as primary with an older valid backup, then stale pins, missing overlay and changed bytes under the same ID. Expect an unavailable current record, no silent backup substitution and no mutation. Contrast a genuinely truncated primary with a known good backup. Verify the legacy empty profile exception. Open from a different family, restore, edit, let the real timer fire, restart a third time and compare the new candidate compiler against its own source. A timer signal alone does not prove a durable save.

**Receipt.** Compare canonical inputs, revision and hash records. Exclude raw model bytes from routine CI output. Repeat a valid run after restoring the source.

### F2 · From a show preset to flight

Extend `test_workshop_smoke_preview.gd`, `test_workshop_integration.gd` and `test_workshop_trial.gd`. On Jensen and Electric 6S choose Twin Ribbons. Record two show slots, successful freeze, verified preview resource, visible emission during Play, named readback, matching frozen presentation identity and successful airborne Test fly. In the original editor toggle the pump, restart, return, then undo. Repeat without smoke entries, with entries disabled and with the global smoke switch off as three separate cases.

In a separate run exercise the real Home selection, then reopen the saved build through Library. Reload clears history. Make a fresh change before testing Undo on this route. Capture requested, frozen, installed and returned IDs. Wait for positive lifecycle conditions with bounded deadlines and logs, never just a non-null node or a fixed number of frames. Require a successful installed session and advancing accepted ticks, then pause and return through the UI. Assert that selecting a different model or forcing a startup refusal trips the corresponding check.

MoonRunner must reject a fabricated emitter. A tampered overlay must prevent a false visual success. Source exhaust must respect the running source and any authored pump gate. Compare same-tape physical states under paint, lighting, smoke and mechanical audio toggles. Compare the physical subset separately from presentation metadata.

### F3 · Blimp persistence and sharing

Extend `test_airship_workshop.gd` and `test_airship_workshop_flow.gd` using isolated roots **with recovery enabled**. Save a painted 60% blimp with a 3 m envelope. Exercise autosave before first publication, after saving and renaming, and after loading from disk. Repeat in a separate original-size measured-mass case. Require the right family evaluator, typed dependency manifest with an empty `files` map and correct skin and slot pins. Recover to a new build and compare input and resolved hashes. Verify existing library bytes never change.

Use `test_workshop_bundle.gd`, `test_workshop_store_interruptions.gd`, `test_workshop_staging.gd` and `test_workshop_name_integrity.gd` to cover 96/97-character boundaries, duplicate keys, truncation, oversized files, interrupted writes, locks, backup and stale revisions. Until portable blimp support is admitted, show a clear disabled action and keep the fixed-wing reader strict. Test empty, unavailable and recovered libraries plus Delete and Undo delete for the exact trash generation. A normal suite pass cannot certify power-loss recovery.

**Downgrade test.** On disposable profiles run the previous binary, the new reader/writer, the previous binary again and finally the new reader. Seed old airplane primary and backup, create the new blimp draft, and clone this profile independently for Discard, Save, Restore, Later, concurrent replacement and each interrupted-write stage. Record SHA-256 of both locations and lock ownership at each step. An old-reader action may change only its reviewed legacy records. A new reader must still recover the exact blimp. Test two drafts at once, an unsupported primary with a readable backup and a backup replaced while review is open. Refuse destructive actions on unseen bytes. Switching off the writer must leave all prior bytes accessible.

### F4 · Trial context, permission and rollback

Extend `test_workshop_starts.gd` and `test_workshop_integration.gd`. Check Home, paused flight, direct launch with a different installed landscape, nonzero wind, alternate light and non-default battery. Compare the displayed summary with the actual field, model, weather, control conditioning and starting energy. For the blimp compare its own start and wind. For the gearless wing require a visible explanation. Keep a forced invalid request at the host boundary to verify defense in depth.

**Ancestry boundary.** Save Jensen without individual overrides, then set elevator to 1.10. Inspect the emitted payload, accepted recipe and compiler. Preserve rejection of an inconsistent pin. Now test the proposed explicit detached retry and a valid A=1.05 to B=1.10 control. Include a stale source, a size evaluator transition and Apply measured masses. Compare original bytes, revision, display state and ancestor fields. A detached trial has no saved ancestry and its display state must be `unsaved`. An explicitly edited same-version descendant may retain its ancestor while displaying Modified. Reject a silent compiler substitution. Also open a direct `--aircraft-variant` launch and verify the editor-selected candidate wins or the route states its limitation. A manual `--approach` flight is a separate start mode.

Cover every catalog airplane at its default plus the existing nine Jensen scale cases. Distinguish assessed, available and actually committed, including technical half-power. Inject unavailable field, failed equilibrium, stale dependencies and candidate startup rejection. The previous session must resume unchanged when requested. Restart uses the frozen input. Pause → Return restores the same editor. Verify trial exclusion from ordinary pilot stats.

### F5 · Explain the change

Extend `test_workshop_mass_ui.gd`, `test_workshop_mass_recipe.gd`, `test_workshop_profile_transfer.gd` and `test_workshop_presets.gd`. Verify grams, fractional kilograms and signed deltas, including the 0.001 kg formatter sentinel. Compare actual blimp summary vs rendered rows at two scales. A zero baseline must show an absolute delta without a fabricated percentage. Match applicable metrics to compiler output, units and provenance. Require a specific transfer reason for each skipped setting and a visible old and new value for each applied setting. Change the target while the confirmation is open and require re-review.

Transfer a non-default blimp lighting and audio profile to a customized P-51. Verify the old target dictionary, the full replacement, requested-but-unfitted zones and explicitly untouched values. Modify the source revision, destination, dependency or profile while reviewing. Require re-review and verify a single Undo restores the exact original. If nothing maps, leave history unchanged.

### F6 · Nested navigation and raw input

Use `test_ui_quit.gd`, `test_workshop_document_flow.gd`, `test_creator_trial.gd` and `test_creator_published_trial.gd`. Run Creator dirty with stock clean, then both dirty. Count independent prompts and use the existing exit generation. Attempt window Quit from Creator, choose Leave in that dialog, then cancel the underlying stock or trace prompt. Repeat with a failed save, a child popup, a second window-close request, a stale dialog callback, a detached editor in trial and final statistics refusal. Compare recovery bytes before and after. Already committed explicit saves remain committed. Check each history, pending text, focus and live context. Verify ordinary close, accepted quit and explicit saves separately. A published record may remain readable while launch stays refused. Test the specific importer, donor and family instead of inheriting a stock pass.

### F7 · Interaction and layout

Begin with `test_workshop_ui.gd`, `test_workshop_preview_focus.gd` and the [existing input scenarios](../../tools/debug/scenarios/). At 150% text select MoonRunner and request Runway from compact View. A refusal must remain visible and actionable with sound muted. After the selector is fixed, exercise a legitimately selectable configuration that fails final qualification. A no-op click is a failure. Verify tab, directional navigation, confirm, cancel, popup precedence, Back, hotplug and focus restoration. A transmitter moving a live surface must never adjust an unfocused slider.

**Raw input precedence before P2.** Enter unfinished elevator text, drag the global control and try Save in the same frame. Preserve the raw text and last accepted setup, block the conflicting gesture, and focus the field. With valid pending text, require an explicit resolution before a global reset. With no pending text the existing master reset still clears accepted overrides and Undo restores them. Repeat with focus loss, a tab change, autosave, immediate trial, Undo and close. Check keyboard and real radio input independently.

Capture all six pages, Library, Save, dirty guard, profile-copy review, recovery conflict and trial refusal. Start at 1920×1080, then larger displays and 1280×720. Include native Retina drawable and internal 3D resolution separately. Cover English and Spanish at 100/150/200%, German and Japanese at tight widths, reduced motion and opaque panels. Verify actual tab order, clipping and legibility as well as geometry. The example assumes an existing output directory on a Linux host with a display. Complete import and any required local admission first.

```sh
"$(app/get-godot.sh)" --path app --script "$PWD/research/aircraft-editor/capture_workshop.gd" -- \
  --1080p --language=es --text-scale=1.5 --page=appearance --scale=1 \
  --aircraft=jensen-das-ugly-stik-60 --marking=RC-27 --out="$PWD/.tools/workshop-es.png"
```

### F8 · Timing and preset integrity

Extend `test_workshop_smoke_controls.gd`, `test_smoke_schedule_steady.gd` and `test_workshop_smoke_preview.gd`. Sample each side's **effective color**, independently of slot ordering, at ticks 0, 119, 120, 239 and 240. Repeat across reset, re-arm, interruption and save/reload at 30/60/144 render FPS. Test 0→2, 2→1, 4→5 and 5→4 palette edits, max eight colors, step and smooth modes. An intentional preset replacement can set a new period. A color addition within a running palette must preserve the existing one. A stored steady two-color design must stay steady.

Use three oracles. First, compare the effective per-role scheduler output at each tick, including the latest earlier event when no event occurs on that tick. Reverse slot order and test the arm edge. Second, check the actual presentation samples at each frame cadence. Third, inspect retained rendered births for age, position and original color on each renderer. A missed event in the second layer cannot be excused by a correct schedule. With Jensen v4 allow four show entries and one disabled source, reject the fifth enabled outlet, and retain the legacy v1 limit. Inject a backwards step, a 25-tick jump and an interruption over 100 ms. Record `discontinuity_reset` even if `ok` is true. A reset cannot qualify a successful smoke seek.

## Performance cards

Follow the [global protocol](global-performance-visual-quality.md) and [Workshop visual envelope](aircraft-editor.md#58-performance-and-evidence-gates). Run on idle devices with the actual shipped backend and renderer recorded. Use Windows RTX 3090 Forward+, Linux Intel UHD 630 on its supported path and M1 8 GB Mobile/Metal as separate target lanes. Check Compatibility fallback separately. Record actual driver and device, source vs package, quality, frame cap, VSync, cache state, drawable and internal pixels. No hardware numbers are inferred from headless work.

| ID | Controlled workload | Main metric and negative control |
| --- | --- | --- |
| P1 | Fresh Home → Workshop → Library. Repeat with 0, 50, 250 valid records plus corrupt and missing favorites. Type, erase and filter a 12-character query | Cold and warm request→usable p50/p95, longest stall, bytes read and validation count. Reopen after an external edit. Counts and revision must match |
| P2 | Drag 120 valid factor changes over two seconds, then 600 over two seconds at 30/60/144 Hz, type a final exact value and switch immediately to Compare or Save. Repeat with invalid text, lost focus and Undo | Input→correct summary p95, main-thread compile time, allocations and visible result age. Exactly one undo for a changed gesture, zero for a no-op. No stale launch |
| P3 | Measure idle, orbit, reveal after same-size Creator, compact Edit, hidden tab and fresh display resize. Exercise Home and held flight independently | Actual child passes, CPU/GPU ms, wake latency and energy where available. Zero idle preview redraws after settling. Visible playback is the positive control |
| P4 | Empty, one emitter, Jensen three shows plus source, and Jensen four shows with disabled source. Change audio, paint, seed and lights with pristine and played smoke. Exercise reset and reveal | GPU allocations, overdraw, p95/p99, particle budget, birth-color samples and teardown. Check longest life and a disabled-effects control |
| P5 | Cold Corsair → lightweight model → Corsair, then 20 rapid saved selections and close mid-request. Scan v1, replace with v2 externally and reselect the same UUID before the first callback. Change a dependency or bytes under the same revision, then delete. Reject mixed-generation labels and pixels | First correct thumbnail and model, stale publications, job count, cache bytes, peak and retained RAM/VRAM. No late updates after close |
| P6 | From Home and a retained Pause, trial a cold and warm Jensen, a 6S smoke refusal or corrected launch, a gearless runway refusal, a scaled runway refusal, a forced late failure and a canceled attempt | Entry → visible acknowledgment, acknowledgment → assessment result, detach → first controllable frame or fully restored rejection. Count trim jobs, cache hits, accepted ticks and disposed candidates |

Follow [menu qualification](menu-performance.md#51--measure-each-patch-against-its-parent) and the [VQ baseline](global-performance-visual-quality.md#baseline-protocol). Alternate A/B and B/A for at least five fresh-process pairs and five warm comparisons. For steady runs use 10 s warmup and 60 s sampling per arm. For transition p95 collect at least 30 matched observations per declared condition and extend when unstable. Preserve per-pair observations and report cold and warm separately. Repeat the integrated candidate against the original baseline. Keep refused and excluded runs with reasons.

**Decision rule.** Predeclare a positive cost such as time to usable Library. For each matched pair calculate `100 × (base − candidate) / base`. Report median, range, absolute p50/p95, maximum and counts above 33/50/100 ms. At zero baseline use absolute cost only. Require median improvement ≥5%, a consistent direction beyond measured A/A noise and no reproducible tail, wake, memory or first-use regression. Overlapping variation is inconclusive. Do not pool frames as independent runs. For a specified hitch or leak, show the failing sequence first and repeat it after repair. Keep input latency and frame time separate.

**Proposed interaction targets for initial 60 Hz trials.** Acknowledge an edit, pending launch or cancellation on the next presentable frame. Aim for ≤50 ms external input to visible feedback p95 and zero unexplained UI gaps over 100 ms on the warm editing route. Time the final correct model and session separately. Validate these targets with users and freeze an absolute per-host target before accepting a speed patch. An internal signal is insufficient. Use input and presentation timestamps, GPU traces for actual passes and observer-off runs for cost. Repeat capped and uncapped. A child texture marker alone cannot prove zero GPU work.

Preserve the 60 Hz flight gates of p95 ≤18 ms, p99 ≤25 ms and active sim/wall 0.99–1.01. Keep Gate P at 500 µs/tick and all new visual work together within +0.5 ms frame p95. Require at least 20 warm Home/Fly/Workshop/reset cycles without unexplained growth. Keep the 50-cycle and 30-minute desktop soak separate. Preserve float64, fixed 240 Hz, qualified native parity, checkpoint rollback and accepted-tick ordering. No new per-effect performance allowance.

### Native execution and launch

| Path | Evidence required |
| --- | --- |
| Fixed-wing start assessment | [Qualification](../../app/workshop/start_qualification.gd) must preserve frozen input and retained state. Record reference setup, field, wind, settle diagnostics, elapsed time and requested versus committed start. Check the overrun after reset |
| Actual candidate | Record [FlightSession.stage_backend_status()](../../app/sim/flight_session.gd) with requested backend, identity and fallback reason after activation. Log accepted tick range, delta of [stage calls and context calls](../../app/sim/native_stage.gd) and [kernel tick calls, answers and faults](../../research/native-kernel/src/nk_kernel.cpp). Distinguish stage work, eligible ticks and integrated answers. Early refusals can precede a counter increment |
| Other routes | Compiled Creator uses its own reference contract. [Automatic macOS admission](../../app/sim/native_macos_domain.gd) excludes frozen Workshop aircraft. [Airship](../../app/sim/airship/session.gd) owns a different update. Record actual eligibility, including fallback and skip. Require explicit route evidence for a native claim |

Use `test_native_session.gd`, `test_native_tick_driver.gd`, `test_native_replay.gd` and `test_native_method_stats.gd` on a qualified installation. Compare admitted native with forced reference. Then hold the stage fixed and switch `sim.native_tick_enabled` off/on. Compare state, loads, faults, events, checkpoint and rollback exactly on the accepted tape. Collect opt-in method timing separately and disable it for speed claims. An empty integration answer can still exercise the selected native stage. Retain the [build, oracle and installation gates](../../research/native-kernel/README.md#verification-and-local-installation) on any kernel or mirrored-source change.

Use `test_launch_trim_async.gd`, `test_main_startup_overlap.gd`, `test_main_startup_cleanup.gd` and `test_ground_start_environment.gd` as boundary fixtures. Add a Workshop host case. Cancel before detach, fail after detach, complete the canceled job after a second launch, then remove the owner. Require drained handles, no stale presentation, no double restore and no delayed activity start. Existing Home coverage alone cannot qualify this route.

## Creative and pilot cards

| ID | Player task | Evidence and decision |
| --- | --- | --- |
| C1 | **Core**. Select Wing by list with keyboard, mouse and controller. Audition an opaque color on a scaled Jensen. Cancel, reapply and undo | Keep scale, pose, lighting, camera and untouched channels fixed. Verify canonical sRGB, all authored targets and an unchanged second instance. **Extension**. Enable geometry selection only after occlusion, joint motion, shared tips, rotated and alternate LOD tests |
| C2 | **Core**. Apply one mapped scheme on Jensen. Try Twin Porter and MoonRunner, including zero mappings | Preview skipped regions. A no-op creates no history. Preserve original artwork and Home state. **Extension**. An alternate GLB requires topology, binding, missing-file, legacy and packaged checks |
| C3 | Request all zones on P-51, Turbo Lumber and blimp. Inspect one isolated lighting cue and play the continuous sequence | Compare requested, fitted, visible and quality-limited states. Verify anchors through articulation, underside, LOD and crash. Match flight inputs and ticks. No live writes. Check reduced flash |
| C4 | **Core**. Start smoke. Hide, reveal, cancel, mute, change model and return to Pause | Check clock phase, emitter lifetime, pump gate, budget and teardown. **Extension**. Servo audition must stop on exit and send no actuator commands. Require F8 history equivalence before offering smoke seeking |
| C5 | Pin A and change only B’s paint. Repeat with two explicit elevator settings. Return after a pass | Cosmetic control preserves physical identity. A changed recipe receives a new one. Run F4. Reject 65 segments in the bounded evaluator. Reject controlled claims on incomplete logs, different conditioning, incompatible starts, wind or solver identity |
| C6 | Complete six matched poses per finish, skip, then retry with the finish order reversed | Use the same seed and pose set. Record misses, timeout, interrupted trials, valid responses and median latency among correct answers only. Display “No correct responses” for an empty sample. Compare a steady reference. Stop on discomfort |
| C7 | Open from each supported Home family. Try one unsupported action, cancel and resume | Explicit destination, correct family, input, paint and pause eligibility. Check installed builds with actual controllers. Preserve import, numerical and package gates independently. No automatic jump into another activity |

**C6 qualification matrix.** A player session is a short game. QA separately covers sky, trees and cloud × 20/50/100 m × day/dusk/night. This gives 27 scene conditions and 54 finish/condition cells before repetition. Fix FOV and record projected size, camera, exposure, aids, first visible frame and order. Counterbalance left/right and A/B. Inspect each cell for navigation clarity, contrast and misleading lighting. This matrix covers the Jensen activity. The separate [VQ readability gate](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c) also requires two contrasting aircraft, the farther accepted range, randomized moving views, landing cues and pilot review. No personal score qualifies a finish.

**Two human checks.** Keep [AE-09f](aircraft-editor.md#597-interface-delivery-and-verification) intact. Include at least three first-time users, physical and appearance/smoke tasks, ≥90% unassisted task completion across recorded attempts, zero critical loss or incorrect launch and owner review. Record denominator, help and failures. Independently observe five newcomers and five experienced RC pilots attempting the new repaint → orientation → save → fly → return flow with an invalid edit. Aim for four of five complete unaided journeys in **each** group, zero lost work and zero misleading physics claims. Ask what changed handling. Record voluntary retries and time to first visible edit and first trial. These small formative samples cannot establish general success rates.

## Evidence to attach to a change

Record commit and clean/dirty inputs, case ID, build kind, tool and engine versions, source/slot/compiler hashes, exact actions, start and environment, expected vs observed results, failures, runner verdicts and known limits. For rendered work add paired captures, run distributions, backend actually executing and displays. For player work keep consented observations anonymous. Link to the smallest reproducible evidence and record the rollback trigger. Do not publish personal skins, private controller identifiers or raw profiles.
