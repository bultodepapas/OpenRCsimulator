# Menu and paused-flight performance

Reduce CPU and GPU work while the player reads a menu. Keep the selected aircraft and paint visible on Home, keep the pilot's camera in Pause, answer the first input after idle promptly, and resume from the same accepted flight state.

**Status.** The CPU repairs below are in the app. A 30 FPS settled-Home cap is an opt-in experiment. Reusing a finished Home image failed its aircraft-switch test. Real-display, Metal and real-input qualification is open. [Measurements and reproduction](../research/menu-investigations/2026-12-12-menu-performance/README.md)

UI owns menu visibility and focus, VQ-07h I2 Home resolution, UI-FS statistics, and UI-34c / DT-11a the [handoff to flight](home-to-flight-loading.md). Rendering and audio own viewport and listener lifetime. AppRoot checks the active screen, controller and holds before the session resumes.

## Implemented

| Area | Behavior | Owner |
| --- | --- | --- |
| Home resolution | Recovers its last proven step after Help, focus loss or an outside change to the player's scale | [Budget](../../app/render/home_render_budget.gd) · [test](../../app/tests/test_home_render_budget.gd) |
| Workshop | Still preview draws once per request. Orbit redraws on demand, and playback stays live | [Preview](../../app/ui/workshop_preview.gd) · [test](../../app/tests/test_workshop_preview.gd) |
| Hangar, Statistics, Settings | Rows are reused, Home uses lifetime summaries, and collapsed details build no reports | [Home](../../app/ui/home.gd) · [Statistics](../../app/ui/statistics_screen.gd) · [Settings](../../app/ui/settings_screen.gd) |
| Pause | Covered status controls do not refresh, and stick data is built only when `needs_radio_controls()` asks for it | [Pause](../../app/ui/pause_menu.gd) · [frame producer](../../app/main.gd) |
| Held Stik | Unchanged linkage and placement are reused until a servo, throttle, pose or scale change. Median process CPU fell 5.24% in Pause and 6.53% in Help over Pause on URANIO at 1920×1080. Root GPU time changed by less than 0.4% | [Record](../research/menu-investigations/2026-12-12-menu-performance/README.md#paused-stik-presentation-on-native-physics) |
| Launch preparation | Snapshots are built on read. Focus loss or minimize stops new speculation while running workers drain | [Owner](../../app/ui/home_flight_preparation.gd) · [test](../../app/tests/test_home_flight_preparation.gd) |

`OPENRC_MENU_IDLE_CAP=1` lowers settled Home to 30 FPS after 3 s without input. The [constants](../../app/render/home_render_budget.gd) are `IDLE_FPS` and `IDLE_DELAY_USEC`. It cut root GPU time by about 25%, CPU by 15.9% and power by 5.93 W, but p95 input dispatch was later. It stays off by default until physical scanout and high-refresh tests pass.

## Open work

Pick one named cost, one workload and one main metric per patch. If a route is already cheap when idle, keep its baseline and move on.

1. **Qualify what is implemented.** Test 60 Hz and high-refresh scanout, Retina/Metal, minimize/restore, audible output, radio input and the exported flight with native physics. Repeat the held-aircraft case on other families. Track resident memory on long sessions, because the Stik candidate grew more across returns.
2. **Magnifier in Pause.** An enabled [inset](../../app/render/camera/magnifier.gd) stays on `UPDATE_ALWAYS`. Draw it once when paused and restart on resume. Invalidate on camera, actor, lens, effects, quality, drawable or display change, and keep actor tags and camera links live. [Test](../../app/tests/test_camera_magnifier.gd)
3. **Paused audio.** Measure [snapshot production](../../app/audio/flight_audio.gd) after fades settle. Keep listener and bus changes, menu cues, Settings audition and pop-free resume.
4. **Paused world.** Split `World.update`, pose/camera and lighting before reusing any output. **Time of day & sky** edits, the live overlay preview and resize must appear on their first visible frame. Discard paused samples before the first active frame. [Sky test](../../app/tests/test_ui_time_of_day_pause.gd)
5. **Statistics history.** Deferring it moved the wait to the first expansion. If retrieval still dominates, keep one validated snapshot with stable record IDs and refresh writer status separately.
6. **Launch intervals.** Split the longest one first: worker wait against validation in Checking flight, and field, lake, track and collision in Preparing contacts. Then separate the scenery audio join and the first draw. [Loading timings](home-to-flight-loading.md)
7. **Native setup, only if it dominates.** Count refresh requests, refusals, real C++ `prepare_stage` calls and installs separately. Batch only inside the first valid, detached stock fixed-wing `set_field` at tick zero. Lake, track and weather keep separate installs, and every reference and fallback path stays. Compare refusals, checkpoint continuation, exact replay and rollback. [Kernel guide](../../research/native-kernel/README.md)

Launch cases to keep testing: Fly during Workshop or Natural Random entry, a selection change during a Drive or FPV handoff, and a completed trim that still has an owner. Exactly one flight must start, with the latest accepted vehicle and paint. [Cancel during wait](../../app/tests/test_flight_loading_cancel_wait.gd)

### 3.2 · Retain one validated Home frame

The first prototype showed the Stik after the player selected the Corsair. It may return only if traces show that repeated 3D draws matter and the idle cap is not enough.

A new attempt needs a generation covering selection, pose, paint, camera, field, lighting, scenery completion, render policy and target size. Draw live until everything settles, then confirm that generation and target still match before showing the image. A post-draw callback alone cannot identify the target, and a sampled texture shares storage with its viewport. Late birds and assets can change pixels at a fixed shader clock. Fall back to live drawing on resize, device loss or uncertain ownership. Rebind resolution ownership, color/HDR and the 3D listener to the real target.

Require zero Home 3D submissions over a settled 30 s window. Compare equal-pixel day and night crops, and check audible lake panning, fast A → B → A selection, restore, display rollback, Fly and return.

## Rules for every change

- Keep controller polling and release masking, warnings, aggregates, recording and save/retry active while UI work is skipped.
- Refresh visible controls before restoring focus. No callback may act after close.
- A menu-only round trip keeps the tick and accepted physics bytes. Resume is explicit and the next 240 Hz step is valid.
- Keep crash, camera and adaptation motion live when it is intentional.
- Preserve the 15 s display watchdog and Keep/Revert under a cover.
- Restore the latest player cap, including unlimited, and exclude capped intervals from resolution adaptation.
- Verify quad arming, garage restart and blimp paint under their own owners before sharing an optimization with them. [Vehicle boundaries](one-engine.md)

## Phase 5 · Qualification and rollback

**Measure.** Alternate A/B and B/A for at least five fresh-process pairs and five warm repetitions, with at least 20 transitions for cadence and memory growth. Require a gain beyond paired variation and at least 5% on the affected complete workload, or removal of a named reproducible hitch or memory defect. A correctness repair can pass on its behavioral test alone. Report first-input p95 and the worst delay beside idle savings. A repeatable wake regression fails the change. [Performance acceptance](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c)

**Conditions.** Use a private profile, a visible window and real audio at 1920×1080 first, then higher resolutions, then 720p. Use native pixels on Retina. Record revision, engine, actual renderer and physics backend, driver, power mode, refresh, caps, settings, aircraft, field and pixel sizes. Judge busy milliseconds per wall second, not frame rate. The Home/Fly probe emits Fly itself, so use external input and presentation timestamps for player latency. [Probe limits](../../research/performance/README.md#homefly-loading-and-lake-geometry) · [Observers](../../research/performance/menu_idle/README.md) · [Apple contract](apple-silicon-performance.md)

**Targets.** Home usable within 5 s process-cold and 3 s warm, first loading feedback within 100 ms, interactive Fly within 2 s, and loading-frame p95 at most 33 ms. Explain each main-thread slice above 100 ms.

**Journeys.** Exported Home → Fly → Pause → Continue → Home with keyboard, gamepad and radio; English and Spanish; reduced motion; the Stik and a heavy imported aircraft; Club and Green; day and night. Include held keys, unplug/reconnect, focus loss, restart rejection and an extra hold. [Full acceptance](home-to-flight-loading.md#acceptance-and-stop-conditions)

Qualify only the measured route and hardware, remove an experiment that fails, and keep the live rendering path as the fallback.

## Sources

The external audit is at `513eb661a`, on branch `origin/audit/menu-performance-2026-12-10`. Its final review wins where earlier proposals disagree. [Findings](https://github.com/bultodepapas/OpenRCsimulator/blob/513eb661a19aa33517ae61711496cdbbe97073df/docs/research/menu-investigations/2026-12-10-menu-performance.md) · [Follow-up studies](https://github.com/bultodepapas/OpenRCsimulator/blob/513eb661a19aa33517ae61711496cdbbe97073df/docs/research/menu-investigations/2026-12-10-menu-source-studies.md) · [Final review](https://github.com/bultodepapas/OpenRCsimulator/blob/513eb661a19aa33517ae61711496cdbbe97073df/docs/research/menu-investigations/2026-12-10-external-review.md) · [Test recipes](https://github.com/bultodepapas/OpenRCsimulator/blob/513eb661a19aa33517ae61711496cdbbe97073df/docs/plans/menu-performance-tests.md) · [Route interleavings](https://github.com/bultodepapas/OpenRCsimulator/blob/513eb661a19aa33517ae61711496cdbbe97073df/docs/plans/menu-route-regressions.md) · [Native loading](https://github.com/bultodepapas/OpenRCsimulator/blob/513eb661a19aa33517ae61711496cdbbe97073df/docs/plans/menu-native-loading.md) · [Resolution probe](https://github.com/bultodepapas/OpenRCsimulator/blob/513eb661a19aa33517ae61711496cdbbe97073df/research/performance/menu_resolution_probe.gd)
