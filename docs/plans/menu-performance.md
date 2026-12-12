# Menu and paused-flight performance

Reduce CPU and GPU work while the player is reading a menu. Keep the selected aircraft and livery visible on Home, preserve the pilot's camera in Pause, and respect the current display policy. The first input after idle must get prompt feedback, and Continue must resume from the same accepted flight state. On the same machine, capture settled Home, then fly the Ugly Stik and press Escape. Home shows a fixed-clock scene with no flight session. Pause holds a live session whose controls, warnings and recovery still matter. [Product shell](../MENU-PLAN.md) · [Track owners](../TRACKS.md) · [Project priorities](../../ROADMAP.md)

UI owns menu visibility and focus. VQ-07h I2 owns Home resolution, UI-FS owns statistics, and UI-34c / DT-11a own the handoff to flight. Rendering and audio own viewport and listener lifetime. AppRoot checks the active screen, controller and outstanding holds before asking the session to resume.

The implementation covers Home resolution recovery, Workshop redraw after Creator, Hangar selection and statistics, collapsed Settings details, covered Pause controls, and launch preparation. Settled Home has an opt-in 30 FPS experiment. The retained-image prototype failed the aircraft-switch test, and deferring Statistics history shifted the wait to first expansion. The dated record gives the measurements and remaining qualification. [Implementation and results](../research/menu-investigations/2026-12-12-menu-performance/README.md)

## What to take from the external branch

This plan compares `origin/audit/menu-performance-2026-12-10` at `513eb661a` with local `main` at `15490249f`. The audit started from `330d3a681`. Its six commits contain 21 source findings, 20 follow-up studies, a critical review and diagnostic tools. Use its final review when an earlier proposal disagrees. [Source findings](https://github.com/bultodepapas/OpenRCsimulator/blob/513eb661a19aa33517ae61711496cdbbe97073df/docs/research/menu-investigations/2026-12-10-menu-performance.md) · [Follow-up studies](https://github.com/bultodepapas/OpenRCsimulator/blob/513eb661a19aa33517ae61711496cdbbe97073df/docs/research/menu-investigations/2026-12-10-menu-source-studies.md) · [Final external review](https://github.com/bultodepapas/OpenRCsimulator/blob/513eb661a19aa33517ae61711496cdbbe97073df/docs/research/menu-investigations/2026-12-10-external-review.md)

| Branch finding | Observation at the planning baseline and implementation decision |
| --- | --- |
| A preview can stay soft after Help or a focus change. | Reproduce this first. Home's budget clears the trial flag on uncover and checks for an external scale writer only after its own first write. The branch's expanded fixture found 37 deviations on the original controller under Godot 4.7.2. Reproduce on the project pin, 4.8-beta2, before applying a repair. [Budget](../../app/render/home_render_budget.gd) · [Stock fixture](../../app/tests/test_home_render_budget.gd) |
| Home copies flight histories and Settings builds reports on Sound. | Main already uses lifetime summaries for Home, checks report-label visibility in Settings, and defers history sorting in Statistics. Keep those tests. Remaining questions include the active vehicle on a locale change, full history retrieval on opening Statistics, and the cost of expanded diagnostics when only the graphics summary is visible. [Home cards](../../app/ui/home.gd) · [Statistics](../../app/ui/statistics_screen.gd) · [Settings](../../app/ui/settings_screen.gd) |
| Pause still pays for hidden instruments. | Optional fixed-wing widgets already build on demand, and the helicopter already skips hidden HUD formatting. The helicopter's headless improvement did not improve its measured rendered Pause FPS. Measure producer calls and whole-menu cost before extending that pattern. [Overlay manager](../../app/render/overlays/overlay_manager.gd) · [Helicopter comparison](../research/optimization-roi-review-2026-12-04.md) |
| Late cancellation can build an unwanted helicopter. | Main rechecks cancellation after the preparation wait and has a targeted regression. Keep this as a control when changing job lifetime. The competing Fly button, selection during Drive/FPV handoff, and completed-but-owned trim still need separate cases. [Cancel-during-wait test](../../app/tests/test_flight_loading_cancel_wait.gd) · [Branch interleavings](https://github.com/bultodepapas/OpenRCsimulator/blob/513eb661a19aa33517ae61711496cdbbe97073df/docs/plans/menu-route-regressions.md) |

## Phase 0 · Establish where the time and energy go

### 0.1 · Capture four player journeys

Use the ordinary no-argument startup with a private profile, real audio and a visible window. Start at 1920×1080 on a desktop GPU and integrated graphics. Record revision, build, engine, actual renderer, driver, power mode, refresh, VSync/FPS cap, settings, aircraft, field, and output, drawable and internal 3D pixels. For Apple Silicon with a 2× display use its native Retina target. Record the actual backend during flight. Run each row with the same camera and settings on both sides. [Performance tools](../tools/README.md#rendering-and-performance) · [Apple display contract](apple-silicon-performance.md)

| Capture | What to do | What decides the next change |
| --- | --- | --- |
| Home, then Help over Home | After preview, scenery and preparation settle, record 30 s hands-off, then 30 s of keyboard/controller navigation. Change aircraft and livery, lose focus, minimize, restore and activate a control. | Separate root UI draws from world submissions. Compare settled CPU/GPU busy milliseconds per wall second, optional watts, first input to visible feedback, and selection to correct preview. |
| Workshop | Compare still preview, orbit and smoke playback. Open Create aircraft and return at the same window size without moving the camera. Repeat in compact layout. | Count actual child-viewport passes, pending builds and time to first correct image. Continuous playback is the positive control. |
| Pause and nested screens | Fly, press Escape, dwell 30 s, open Help, Settings → Sound and Flight overlays, then return. Repeat with focus loss and controller disconnect. | Compare with the flight just before Pause. Record accepted tick before/after each hold, input readiness, CPU per producer, main and magnifier GPU passes, audio activity and first visible response on return. |
| Fly, Cancel and return | Compare immediate Fly with 5 s settled dwell. Keep process-first and warm cycles separate. Exercise Cancel during preparation and Fly again from the restored Home. | Measure dispatch, first visible feedback, readiness, first uncovered frame, first accepted command and return separately. Count worker starts, adoption, joins and peak memory. |

### 0.2 · Measure idle work and wake latency

Start with the existing Home/Fly probe in production-like `scene_trim` mode with the 350 ms delay. It starts inside AppRoot and emits Fly programmatically. Use external input and presentation timestamps for player latency. Use a GPU trace for 3D pass counts and observer-off repeats for timings. Record p50, p95, maximum and gaps over 33/50/100 ms, plus RAM/VRAM and node counts. A lower frame rate can mean either saved work or a slower menu. Busy time and first-response latency distinguish those cases. [Loading probe and timing boundaries](../../research/performance/README.md#homefly-loading-and-lake-geometry) · [Branch test recipes](https://github.com/bultodepapas/OpenRCsimulator/blob/513eb661a19aa33517ae61711496cdbbe97073df/docs/plans/menu-performance-tests.md)

**Exit.** Pick one named cost, one workload and one primary metric per patch. Start phases 1 and 2 independently once their baselines exist. Phase 3 needs evidence of repeated 3D submissions. Phase 4 needs a measured transition stall. If idle cost is already low on a route, retain its baseline and move to the route with the measured problem.

## Phase 1 · Protect preview quality and remove hidden UI work

### 1.1 · Protect Home resolution across interruptions

Extract the branch-only probe to scratch with `git show 513eb661a:research/performance/menu_resolution_probe.gd`. Run it against the current project using the checked runner and strict `--verify` mode. It drives four uninterrupted controls, 32 interrupted trials and six external-writer cases. Interrupt the first and second reductions during settling and sampling. After reveal require the last proven step, a fresh measurement window and a subsequent beneficial step when the fixture supplies a gain. Replace the player's scale or reconstruction policy before Home's first write, while covered and after adaptation has stopped. Require the latest player value on exit.

If reproduced, repair rollback and policy rebasing together. Add both matrices to the stock fixture. Require zero deviations and zero fixture errors on the candidate. A disposable control that stops adapting on uncover must fail. Then test real Help, Alt-Tab, resize, Keep/Revert and Fly with native bilinear and FSR 1. Temporal modes keep their own policy. [Pinned branch probe](https://github.com/bultodepapas/OpenRCsimulator/blob/513eb661a19aa33517ae61711496cdbbe97073df/research/performance/menu_resolution_probe.gd) · [Flight resolution ownership](dynamic-resolution.md)

### 1.2 · Redraw the Workshop preview on demand

The still preview already requests `UPDATE_ONCE`. Check the same-size Creator return on the real route. If passes continue after settling, coalesce one deferred redraw on reveal and recheck visibility, object lifetime and playback before applying it. If compact editing builds a hidden model, coalesce edits to the latest draft. Preserve the current lighting report used by the visible issue and recovery controls, and prepare the model before reveal, Save or Test fly whenever validation needs it. Require zero steady still-preview passes, correct first reveal, live orbit/playback and no callback acting after close. [Preview owner](../../app/ui/workshop_preview.gd) · [Workshop issues and lighting recovery](../../app/ui/workshop.gd) · [Workshop fixture](../../app/tests/test_workshop_preview.gd)

### 1.3 · Reduce Hangar and statistics work

Sample a Hangar selection and search on the stock roster before repeating with 300 and 1,000 synthetic entries. Count formatted rows and layout passes. On a confirmed hot path, update the old/new selections and cache normalized search fields by roster and locale. Rebuild on language, roster or livery change. Verify accents, empty results, focus and a refused selection. For statistics, compare visible totals with the service at 0, 100 and 1,000 records, including airplane → car → Spanish, deletion, unavailable storage and return. If retrieval still dominates, keep one validated snapshot, stable record IDs, off-page expansion and separate writer-status refresh. For Settings, preserve the 15 s display watchdog, capability updates and Keep/Revert under a cover. [Home summary regression](../../app/tests/test_ui_home_statistics_summary.gd) · [Statistics opening regression](../../app/tests/test_statistics_screen_open.gd) · [Settings regression](../../app/tests/test_settings_ui.gd)

## Phase 2 · Reduce work behind a held flight

### 2.1 · Stop producing hidden UI data

Use the screen stack's named `menu` hold, top screen and actual widget visibility. On the audited main revision, fixed-wing `Main._process` builds stick data before checking transmitter visibility. Where the transmitter faceplate's `needs_radio_controls()` guard is present, test that existing caller guard. Require zero hidden stick snapshots and fresh input on reveal.

Measure hidden flight-log formatting separately from the covered Pause status widgets that refresh every 0.1 s. Gate each on visibility. Refresh visible controls on reveal before restoring focus. Keep controller polling and release masking, warning transitions, aggregates, recording and save/retry active. For opt-in telemetry, profile repeated owner discovery separately and invalidate cached ownership on replacement or consent change. [Frame producer](../../app/main.gd) · [Pause status](../../app/ui/pause_menu.gd) · [Screen stack](../../app/ui/screen_stack.gd) · [Telemetry fixture](../../app/tests/test_telemetry_app.gd)

### 2.2 · Measure the magnifier and paused audio

Begin with the pilot magnifier if the GPU trace shows repeated inset draws. Its visibility path reassigns `UPDATE_ALWAYS`. Give that owner responsibility for one final valid draw and for restarting continuous updates on resume. Invalidate on camera, actor, lens, VFX, quality, drawable or display change. Keep actor tagging and camera links live. For audio, measure paused snapshot production after fades settle. Preserve listener/bus changes, menu cues, Settings audition and pop-free resume. Count actual inset passes across repeated paused updates and actor replacement. Require silence where flight audio is muted and exactly one audible menu cue per activation. [Magnifier](../../app/render/camera/magnifier.gd) · [Inset regression](../../app/tests/test_camera_magnifier.gd) · [Flight audio](../../app/audio/flight_audio.gd) · [Paused sky edits](../../app/tests/test_ui_time_of_day_pause.gd)

### 2.3 · Update the paused world when it changes

If the root flight view still dominates, trace `World.update`, pose/camera and lighting separately. Some already discard repeated inputs. For a costly producer, reuse its last output only after the camera and effects settle. At the same accepted tick, change Time & sky, open the live Flight overlays preview, and resize. Each must draw the changed result on its first visible frame. Keep intentional crash, camera and adaptation motion live. On Continue, discard any paused sample before the first active frame. [World update](../../app/render/world/world.gd) · [Paused flight presentation](../../app/main.gd)

The Stik now reuses its unchanged linkage solution and aircraft placement during a menu hold. A servo, throttle, pose or scale change updates the affected geometry. On URANIO at 1920×1080 with native fixed-wing physics, five fresh-process pairs reduced median process CPU by 5.24% in Pause and 6.53% in Help over Pause. Changes in root GPU time were below 0.4%. Shorter warm visits saved less CPU. Track process memory on longer sessions because the candidate gained more resident memory across repeated returns. The Retina/Metal run and verification of GPU savings remain open. [Held-flight measurements and reproduction](../research/menu-investigations/2026-12-12-menu-performance/README.md#paused-stik-presentation-on-native-physics)

### 2.4 · Verify input and resume by vehicle

Exercise Escape → Settings → Back → Continue with held keys, a radio unplug/reconnect, an extra hold, restart rejection and focus loss/regain. Check tick and accepted physics bytes at entry and before Continue for an ordinary menu-only round trip. Require explicit resume, fresh instruments on first reveal and a valid next 240 Hz step. Fixed-wing and helicopter retain readiness sampling without integrating commands. Faults, crashes, calibration and loading each have their own presentation and recovery. The quad, truck garage and blimp own separate menu routes. Verify quad arming, garage restart and blimp paint under their own owners before extending a shared optimization to them. [Pause regression](../../app/tests/test_ui_pause.gd) · [Controller recovery](../../app/tests/test_controller_pause_recovery.gd) · [Vehicle lifecycle boundaries](one-engine.md)

## Phase 3 · Reuse an unchanged Home view when the GPU trace warrants it

### 3.1 · Compare a frame cap with retained rendering

First trial a temporary cap on settled Home. Respect a lower saved cap and restore the latest setting, including unlimited, on input, display preview or exit. Exclude capped/retained intervals from resolution adaptation and wake immediately for interaction. Measure first-input latency. Compare a second arm that retains the final 3D image on the GPU while the native-resolution UI continues to draw. Keep capture, loading acknowledgements, graphics trials and unqualified temporal providers on the existing live route. [Home scene](../../app/ui/home_scene.gd) · [AppRoot display and route ownership](../../app/app_root.gd)

### 3.2 · Retain one validated Home frame

If the second arm is justified, render the existing Home world and camera into one `SubViewport` and present its texture under the controls. Track a generation for selection, pose, livery, camera, field, lighting, scenery completion, render policy and target size. Draw live until dependencies settle, request the final draw and confirm that generation and target still match before exposing it. A global post-draw callback alone cannot identify the target. A sampled texture shares its storage with the viewport, so keep unvalidated replacements away from the displayed target. Fall back to live drawing on uncertain ownership, device loss or resize. Rebind resolution ownership, color/HDR and the audible 3D listener to the actual target. Late bird settlement and asset completion can change pixels at a fixed shader clock. [Scenery settlement](../../app/scenery/birds/birds_runtime.gd) · [Viewport color](../../app/render/viewport_color.gd) · [Rendering clock](../../app/render/AGENTS.md)

**Exit.** Judge the cap by CPU/GPU busy time per wall second and first-input latency. For the retained-image arm, also require zero further Home **3D** submissions over the settled 30 s window with responsive UI. Compare equal-pixel day/night crops of decals, propeller, landing gear contact, shadows and sky. Check audible lake panning in range, fast A → B → A selection, minimize/restore, resize, display rollback, Fly and return. Reject a variant that delays first input, shows a stale or blank frame, increases memory across returns or shifts a stall to first flight. Keep only the least complex arm that meets the measured need.

## Phase 4 · Preserve responsive launch and return

### 4.1 · Preserve job ownership and route selection

Profile preparation snapshots and cache-stat copies after Home has settled. Produce diagnostics on change or explicit read if copying is material. Suspend new speculative starts on focus loss or minimize while draining existing workers. Preserve the two-resource broker, exact trim adoption and the latest selection. A completed solve can still have an owner. Keep polling until adoption, abandonment, cancellation, re-entry and shutdown all have reliable wake paths. Block a worker during Workshop or Natural Random entry and press the visible Fly button. After Back require a working retry and exactly one flight. Attempt a selection change during Drive/FPV handoff. If the edit is blocked, launch the approved vehicle and paint. If the new selection is accepted, cancel the obsolete launch and retain the new selection on Home. [Preparation owner](../../app/ui/home_flight_preparation.gd) · [Preparation tests](../../app/tests/test_home_flight_preparation.gd) · [Launch transaction](home-to-flight-loading.md)

### 4.2 · Follow the longest measured interval

Split Checking flight into worker wait and synchronous validation. Split Preparing contacts into field, lake, track and collision installation. If early Fly stalls on Home removal, time the scenery audio join in the actual handoff. If it stalls on first draw, attribute pipelines, AA and resource acquisition on the active renderer. Keep scene-tree mutation on the main thread, use owned detached data for worker jobs, and record cleanup on Cancel, Quit and failed starts. [Loading timings and existing stage probes](loading-screen-responsiveness.md) · [Godot runtime boundaries](../STACK.md#godot-runtime-boundaries)

### 4.3 · Test a bounded C++ change if native setup dominates

Count refresh requests, admission refusals, actual C++ `prepare_stage` calls and successful installations separately. Field setters can observe different hull and registry states. Automatic macOS admission can refuse before entering C++.

If repeated equivalent successful calls dominate, trial batching only inside the first valid, detached stock fixed-wing `set_field` at tick zero on an admitted route. Lake, track and weather keep their separate installs. Preserve the existing paths for automatic macOS screening, public setters, replacements, imported overrides, replay, refusals and fallback. Keep mutable native state session-owned. Compare first install, replacement, refusal, fallback reasons, callback ownership, checkpoint continuation, exact replay and rollback against the reference. Rebuild binaries and matching receipts for mirrored-input edits. Use Godot's visibility and viewport APIs for menu scheduling. Adopt the C++ change only if it preserves those outcomes and improves the complete launch. [Branch native investigation](https://github.com/bultodepapas/OpenRCsimulator/blob/513eb661a19aa33517ae61711496cdbbe97073df/docs/plans/menu-native-loading.md) · [Native verification and platform scope](../../research/native-kernel/README.md)

## Phase 5 · Qualification and rollback

### 5.1 · Measure each patch against its parent

Alternate A/B and B/A for at least five fresh-process pairs and five warm repetitions. For cadence and growth, include at least 20 transitions. Repeat the integrated candidate against the original baseline. Keep rejected runs with their reasons. Require a gain beyond paired variation and at least 5% on the affected complete workload, or removal of a named reproducible hitch or memory defect. A correctness repair can pass its behavioral test on its own. Report first-input p95 and worst delay next to idle savings. A repeatable wake regression fails the candidate. [Performance acceptance](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c)

### 5.2 · Verify the player journey

Use the configured pool for applicable headless behavior tests and an admitted real GPU for passes, color and timing. Test the exported Home → Fly → Pause → Continue → Home path with real input and audio. Cover keyboard, gamepad and radio, EN/ES, reduced motion, Stik and a heavy imported aircraft, Club/Green, day/night and the relevant reconstruction modes. After 1080p cover higher desktop resolutions, then 720p, with the Retina exception in phase 0. Carry forward the loading targets of usable Home ≤5 s process-cold / ≤3 s warm, first loading feedback ≤100 ms, interactive Fly ≤2 s and loading-frame p95 ≤33 ms. Explain each main-thread slice above 100 ms. [Verification scope](../tools/shared.md#verification-scope) · [Home/Fly acceptance and soak scope](home-to-flight-loading.md#acceptance-and-stop-conditions)

### 5.3 · Decide per route

Record baseline and candidate revisions, actual backend and display configuration, primary metric and paired values, worst hitch, images, memory trend, regressions and revert point. Remove an experiment that fails its gate. Qualify only the measured route and hardware. Leave the existing live rendering path available until the candidate passes recovery, first-use and package checks.
