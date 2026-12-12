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

**Receipt.** Compare canonical inputs, revision and hash records. Exclude raw model bytes from routine CI output. Repeat a valid run after restoring the source.

### F2 · From a show preset to flight

Extend `test_workshop_smoke_preview.gd`, `test_workshop_integration.gd` and `test_workshop_trial.gd`. On Jensen and Electric 6S choose Twin Ribbons. Record two show slots, successful freeze, verified preview resource, visible emission during Play, named readback, matching frozen presentation identity and successful airborne Test fly. Toggle the pump, restart, return, then undo. Repeat without smoke entries, with entries disabled and with the global smoke switch off as three separate cases.

MoonRunner must reject a fabricated emitter. A tampered overlay must prevent a false visual success. Source exhaust must respect the running source and any authored pump gate. Compare same-tape physical states under paint, lighting, smoke and mechanical audio toggles. Compare the physical subset separately from presentation metadata.

### F3 · Blimp persistence and sharing

Extend `test_airship_workshop.gd` and `test_airship_workshop_flow.gd` using isolated roots **with recovery enabled**. Save a painted 60% blimp with a 3 m envelope. Exercise autosave before first publication, after saving and renaming, and after loading from disk. Repeat in a separate original-size measured-mass case. Require the right family evaluator, valid empty dependency set and correct skin and slot pins. Recover to a new build and compare input and resolved hashes. Verify existing library bytes never change.

Use `test_workshop_bundle.gd`, `test_workshop_store_interruptions.gd`, `test_workshop_staging.gd` and `test_workshop_name_integrity.gd` to cover 96/97-character boundaries, duplicate keys, truncation, oversized files, interrupted writes, locks, backup and stale revisions. Until portable blimp support is admitted, show a clear disabled action and keep the fixed-wing reader strict. Test empty, unavailable and recovered libraries plus Delete and Undo delete for the exact trash generation. A normal suite pass cannot certify power-loss recovery.

### F4 · Trial context, permission and rollback

Extend `test_workshop_starts.gd` and `test_workshop_integration.gd`. Check Home, paused flight, direct launch with a different installed landscape, nonzero wind, alternate light and non-default battery. Compare the displayed summary with the actual field, model, weather, control conditioning and starting energy. For the blimp compare its own start and wind. For the gearless wing require a visible explanation. Keep a forced invalid request at the host boundary to verify defense in depth.

Cover every catalog airplane at its default plus the existing nine Jensen scale cases. Distinguish assessed, available and actually committed, including technical half-power. Inject unavailable field, failed equilibrium, stale dependencies and candidate startup rejection. The previous session must resume unchanged when requested. Restart uses the frozen input. Pause → Return restores the same editor. Verify trial exclusion from ordinary pilot stats.

### F5 · Explain the change

Extend `test_workshop_mass_ui.gd`, `test_workshop_mass_recipe.gd`, `test_workshop_profile_transfer.gd` and `test_workshop_presets.gd`. Verify grams, fractional kilograms and signed deltas, including the 0.001 kg formatter sentinel. Compare actual blimp summary vs rendered rows at two scales. A zero baseline must show an absolute delta without a fabricated percentage. Match applicable metrics to compiler output, units and provenance. Require a specific transfer reason for each skipped setting and a visible old and new value for each applied setting. Change the target while the confirmation is open and require re-review.

### F6 · Nested navigation and raw input

Use `test_ui_quit.gd`, `test_workshop_document_flow.gd`, `test_creator_trial.gd` and `test_creator_published_trial.gd`. Start with two dirty contexts. Attempt window Quit from Creator, choose Leave in that dialog, then cancel the underlying stock or trace prompt. Repeat with a failed save and with an active child popup. Check each history, pending text, focus and live context. Verify ordinary close, accepted quit and explicit saves separately. A published record may remain readable while launch stays refused. Test the specific importer, donor and family instead of inheriting a stock pass.

### F7 · Interaction and layout

Begin with `test_workshop_ui.gd`, `test_workshop_preview_focus.gd` and the [existing input scenarios](../../tools/debug/scenarios/). At 150% text select MoonRunner and request Runway from compact View. A refusal must remain visible and actionable with sound muted. After the selector is fixed, exercise a legitimately selectable configuration that fails final qualification. A no-op click is a failure. Verify tab, directional navigation, confirm, cancel, popup precedence, Back, hotplug and focus restoration. A transmitter moving a live surface must never adjust an unfocused slider.

Capture all six pages, Library, Save, dirty guard, profile-copy review, recovery conflict and trial refusal. Start at 1920×1080, then larger displays and 1280×720. Include native Retina drawable and internal 3D resolution separately. Cover English and Spanish at 100/150/200%, German and Japanese at tight widths, reduced motion and opaque panels. Verify actual tab order, clipping and legibility as well as geometry. The example assumes an existing output directory on a Linux host with a display. Complete import and any required local admission first.

```sh
"$(app/get-godot.sh)" --path app --script "$PWD/research/aircraft-editor/capture_workshop.gd" -- \
  --1080p --language=es --text-scale=1.5 --page=appearance --scale=1 \
  --aircraft=jensen-das-ugly-stik-60 --marking=RC-27 --out="$PWD/.tools/workshop-es.png"
```

### F8 · Timing and preset integrity

Extend `test_workshop_smoke_controls.gd`, `test_smoke_schedule_steady.gd` and `test_workshop_smoke_preview.gd`. Sample each side's **effective color**, independently of slot ordering, at ticks 0, 119, 120, 239 and 240. Repeat across reset, re-arm, interruption and save/reload at 30/60/144 render FPS. Test 0→2, 2→1, 4→5 and 5→4 palette edits, max eight colors, step and smooth modes. An intentional preset replacement can set a new period. A color addition within a running palette must preserve the existing one. A stored steady two-color design must stay steady.

## Performance cards

Follow the [global protocol](global-performance-visual-quality.md) and [Workshop visual envelope](aircraft-editor.md#58-performance-and-evidence-gates). Run on idle devices with the actual shipped backend and renderer recorded. Use Windows RTX 3090 Forward+, Linux Intel UHD 630 on its supported path and M1 8 GB Mobile/Metal as separate target lanes. Check Compatibility fallback separately. Record actual driver and device, source vs package, quality, frame cap, VSync, cache state, drawable and internal pixels. No hardware numbers are inferred from headless work.

| ID | Controlled workload | Main metric and negative control |
| --- | --- | --- |
| P1 | Fresh Home → Workshop → Library. Repeat with 0, 50, 250 valid records plus corrupt and missing favorites. Type, erase and filter a 12-character query | Cold and warm request→usable p50/p95, longest stall, bytes read and validation count. Reopen after an external edit. Counts and revision must match |
| P2 | Drag 120 valid factor changes over two seconds, type a final exact value and switch immediately to Compare or Save. Repeat with invalid text, lost focus and Undo | Input→correct summary p95, main-thread compile time, allocations and visible result age. At most one accepted undo per drag. No stale launch |
| P3 | Measure idle, orbit, reveal after same-size Creator, compact Edit, hidden tab and fresh display resize. Exercise Home and held flight independently | Actual child passes, CPU/GPU ms, wake latency and energy where available. Zero idle preview redraws after settling. Visible playback is the positive control |
| P4 | Empty, one emitter and Jensen three-show plus one-source. Change audio, paint, seed and lights with pristine and played smoke. Exercise reset and reveal | GPU allocations, overdraw, p95/p99, particle budget, birth-color samples and teardown. Check longest life and a disabled-effects control |
| P5 | Cold Corsair → lightweight model → Corsair, then 20 rapid saved selections and close mid-request. Repeat for a deleted selection | First correct thumbnail and model, stale publications, job count, cache bytes, peak and retained RAM/VRAM. No late updates after close |

Use alternating baseline and candidate runs. For steady work require at least three pairs with 10 s warmup and 60 s sampling per arm. For transitions use at least 30 matched observations for a first p95 estimate, list slow outliers and report cold separately. Increase the sample if the result overlaps variation. Run capped and uncapped separately. Record work per event and end-to-end response, including any cost deferred to first interaction.

Preserve the 60 Hz flight gates of p95 ≤18 ms, p99 ≤25 ms and active sim/wall 0.99–1.01. Keep Gate P at 500 µs/tick and all new visual work together within +0.5 ms frame p95. Require at least 20 warm Home/Fly/Workshop/reset cycles without unexplained growth. Keep the 50-cycle and 30-minute desktop soak separate. Preserve float64, fixed 240 Hz, qualified native parity, checkpoint rollback and accepted-tick ordering. No new per-effect performance allowance.

## Creative and pilot cards

| ID | Player task | Evidence and decision |
| --- | --- | --- |
| C1 | Pick a wing by mouse, then by controller. Edit a named color, cancel, reapply and undo | The same authored surfaces highlight in each mode. No neighboring material or second instance changes. Saved canonical sRGB matches input. Check lossless same-renderer crops against a neutral reference |
| C2 | Apply a scheme on Jensen, Twin Porter and MoonRunner. Try a missing inscription and an unavailable skin | Predict skipped regions before Apply. Preserve original art, home selection, material response, geometry and legacy bytes. Test an actual alternate GLB separately |
| C3 | Select all zones on P-51, Turbo Lumber and blimp. Play and scrub cues, change mode and toggle reduced flash | Compare requested, reported and visible fittings. Verify stable anchors through articulations, both wings, underside, landing, LOD and crash. Compare matching ticks with flight and ensure no live-clock writes |
| C4 | Start smoke and servo audition. Hide, reveal, cancel, mute, switch model and return to Pause | No leaked sound, ghost plume, additional scene lights beyond the allocator or actuator commands. Validate phase, source control, exposure and disabled allocations |
| C5 | Pin A, modify only B's allowed elevator travel, fly, mark a pass, return and replay | Same physical state for a cosmetic-only control. A changed recipe receives a new identity. Mismatched wind, controller or tape disables a controlled claim |
| C6 | Play Which way up? with aids fixed and randomized poses. Include sky, trees and cloud backgrounds at 20/50/100 m, day/dusk/night | Capture exact FOV, projected size, correct/total, median correct-response time and preference. Counterbalance order, include a steady reference and retain misses. Rework any scheme that obscures navigation or induces discomfort |
| C7 | Open from each Home family, pause where supported, try one unsupported action, cancel and resume | Correct destination, explicit limits, same selected family, input profile and saved paint. Test installed desktop builds with actual gamepad/radio. Keep imported numerical and package gates independent |

**Proposed formative milestone.** Observe five newcomers and five experienced RC pilots individually. Ask each to repaint, check orientation, save a copy, test, return and recover from one invalid edit without coaching. Record time to first visible edit and first trial, wrong turns, help required and whether they voluntarily try a second build. Ask which changes affected flight physics. Aim for at least four of five unaided completions in each group, zero lost drafts and zero false physical claims in the UI. Investigate every misunderstanding and repeat with fresh participants after material fixes. These are product targets for a small study, with no claim of statistical generality.

## Evidence to attach to a change

Record commit and clean/dirty inputs, case ID, build kind, tool and engine versions, source/slot/compiler hashes, exact actions, start and environment, expected vs observed results, failures, runner verdicts and known limits. For rendered work add paired captures, run distributions, backend actually executing and displays. For player work keep consented observations anonymous. Link to the smallest reproducible evidence and record the rollback trigger. Do not publish personal skins, private controller identifiers or raw profiles.
