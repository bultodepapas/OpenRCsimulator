# Experimental VR from the pilot station

**X-PERC-9 · highly experimental · no headset verified.** [Desktop export checks](../research/virtual-reality/2026-12-29-export.md) · [Flight, recovery and shutdown](../research/virtual-reality/2026-12-29-recovery.md) · [Simulated motion](../research/virtual-reality/2026-12-29-motion.md) · [Platform comparison](../research/virtual-reality/README.md) · [Tests without a headset](../research/virtual-reality/headset-free.md) · [Camera owner](camera-views.md)

**X-PERC-9.2 progress.** Windows and Linux completed a [moving simulated flight and exact replay](../research/virtual-reality/2026-12-29-tracking.md). The Windows debug export passed [interactive head movement and XR focus recovery](../research/virtual-reality/2026-12-29-interactive.md#windows-results). Linux passed [native flights in Stage and Local](../research/virtual-reality/2026-12-29-interactive.md#linux-flight-and-recovery), including position loss in Stage while rotation stayed tracked. The next pilot milestone needs a physical headset. Keep comfort, visibility and performance claims open.

**X-PERC-9.3a · Separate Windows edition.** OpenRC Simulator VR has its own Windows x64 executable, ZIP and user folder. It shares the simulation and aircraft with OpenRC Simulator. For private headset-free practice, use [build `1ac190156038`](../research/virtual-reality/2026-12-29-interactive.md#windows-test-for-automatic-clearance) with its matching simulator add-on. This debug build includes readable game scripts. It passed a [cold launch on Windows](../research/virtual-reality/2026-12-29-interactive.md#windows-test-for-automatic-clearance), including stereo rendering, simulated head movement, focus recovery and shutdown.

**Replay verification.** The Windows editor and executable replayed the same 1,201 rows exactly using the embedded game data. For the earlier `03f8cf75ff3d` build, the CSV also matched the [Wine run](../research/virtual-reality/2026-12-29-interactive.md#executable-replay). The [Linux stereo flight](../research/virtual-reality/2026-12-29-interactive.md#stereo-flight-from-the-embedded-pack) passed separately. Before pilot distribution, run the [full Windows job](../../tools/vr/README.md#managed-windows-simulator) against an independently imported, frozen source tree. Require exact replay and repeat the cold flight on that clean build. The physical pilot trial remains open.

**X-PERC-9.3c · Headset-free visibility check.** In the [static stereo comparison](../research/virtual-reality/2026-12-29-interactive.md#aircraft-visibility-at-three-distances), the stock aircraft measured 9–11 pixels wide at 100 m. At 200 m, two low banked views changed only two pixels each in the left eye. The [two-second roll at 100 m](../research/virtual-reality/2026-12-29-interactive.md#matched-desktop-and-stereo-roll-at-100-m) measured 25–27 pixels across with desktop auto-zoom and 9–11 in each simulated eye. Keep the blinded orientation trial, headset comfort and physical controls open.

**X-PERC-9.4c · Aircraft visibility at 100 m.** Keep 4× MSAA as the default. The [matched Windows comparison](../research/virtual-reality/2026-12-29-interactive.md#windows-msaa-comparison-at-100-m) found fewer wing outline pixels at 8× in 52 of 120 eye views, the same number in 39 and more in 29. The [Linux silhouette test](../research/virtual-reality/2026-12-29-interactive.md#wing-and-tail-silhouettes-at-100-m) and [Honeybee comparison](../research/virtual-reality/2026-12-29-interactive.md#factory-and-honeybee-paint-at-100-m) use a different headset simulation.

**Optional spotting inset.** The Windows VR build now offers a fixed screen at the pilot station, off by default. In the [eight-pose simulation](../research/virtual-reality/2026-12-29-interactive.md#spotting-inset-at-100-m) the aircraft measured 101–121 pixels along its longer axis in the inset and 10–12 in the field. Use the [24-question exercise](../../tools/vr/README.md#check-the-vr-spotting-inset) to compare upright and inverted recognition. The [first version](../research/virtual-reality/2026-12-29-interactive.md#turn-and-close-pass-with-the-packaged-inset) covered the whole detected aircraft in both eyes at one point during a low pass.

**X-PERC-9.4c · Automatic clearance.** In the [repeat on build `1ac190156038`](../research/virtual-reality/2026-12-29-interactive.md#automatic-clearance-on-a-close-pass), the screen stayed visible throughout the turn and hid once during the close pass. It blocked zero detected aircraft pixels in all 68 eye views. While hidden it added no draw calls. The [Windows simulator](../research/virtual-reality/2026-12-29-interactive.md#windows-test-for-automatic-clearance) measured about 11.1 ms between frames in all three states. The visible screen added 90 draw calls. Keep it optional and off by default.

**Next for X-PERC-9.4c.** Compare reacquisition and upright versus inverted recognition with the inset off and on. Start with the same aircraft, field and pilot position. Record any distracting transitions and test physical comfort and compositor timing with a headset before making a hardware recommendation.

**Orientation practice.** The [moving exercise](../research/virtual-reality/2026-12-29-interactive.md#moving-orientation-practice-at-100-m) now covers all 60 poses from each camera. Use the [18-question exercise](../../tools/vr/README.md#practise-upright-and-inverted-recognition) before studying the full roll. Camera labels and answers stay hidden until the end. A pilot still needs to judge the views on the intended display and headset.

## Try the pilot station

On Windows x64, extract the [private VR edition](../../tools/vr/README.md#prepare-a-private-headset-trial) into its own folder. Keep the standard game installed separately. Open **VR Setup.cmd** for controller calibration without a headset. The VR edition keeps its own settings under `%APPDATA%\OpenRC Simulator VR`.

- **Without a headset**, extract the matching simulator add-on beside the VR executable. Open **Simulated VR.cmd**. Select the OpenRC game window if startup waits for focus. Right-drag to look, scroll to lean and press Home to reset the simulated head.
- **With a configured headset**, use **Experimental VR.cmd** to save a numbered log. **OpenRC Simulator VR.exe** starts the same headset flight directly.

**Earlier 3d1453c79 kit only.** If the Start panel is cut off, press Down once and Enter to select Recenter. Press Up once and confirm **Start flight** is visible and selected. Keep that ZIP separate. Its launchers and profile differ from the new edition.

**Build `1ac190156038`.** The earlier `03f8cf75ff3d` ZIP has no inset. On the VR start or pause panel select **Spotting inset** with Enter, then choose **Start flight** or **Resume**. Look below and to the right of the initial forward direction. The screen stays at the station when you turn your head. When the aircraft approaches the screen in either eye, the inset disappears. It returns after both eyes clear it. Pause to switch it off. On the previous build `713cfb3c4b15`, leave the inset off for low passes.

For a Linux source run, start the [desktop OpenXR runtime or simulator](../research/virtual-reality/headset-free.md#2-establish-the-rendered-path-once) first. Use a private, imported checkout and the [pinned Godot executable](../../app/get-godot.sh). From the repository root on a [graphics host](../tools/test-hosts.md), run

```sh
OPENRC_TELEMETRY_DISABLE=1 "$(app/get-godot.sh)" --path app \
  --xr-mode on --rendering-method mobile --rendering-driver vulkan -- --vr-pilot
```

1. For keyboard flight, disconnect all flight devices. For radio flight, connect only the intended transmitter and calibrate it under Controls in the same edition. The controller service selects a connected device again at startup. Check its name on the panel before starting. The headset controls the view only.
2. Face forward with the OpenRC window focused. Wait for tracking. **Start flight** holds the stock Ugly Stik at tick zero on the Club Field runway until you explicitly select it with controls ready. The weather is calm. Use Up and Down to move, Enter to select, or verified radio menu bindings. With a keyboard, W adds throttle, Down pulls back and Right banks right.
3. Press Esc to pause. The panel stays where it opened. **Recenter** places the current head at the pilot eye in Stage space. In Local, use the runtime's recenter action. **Restart flight** returns to the runway and waits for Resume. A crash requires a restart.
4. After losing focus or tracking, restore both, provide fresh control input and resume deliberately. If the radio disconnects, reconnect it, choose **Reconnect controller**, lower throttle, center the sticks and choose **Resume**. An unknown or ambiguous device requires desktop setup. Choose **Quit** to exit.

If startup prints `VR_PILOT refused`, check the reported problem. For recovery, open **VR Setup.cmd** on Windows or relaunch the source project without XR options. The pilot route uses Low scene detail and fallback daylight. It leaves the system runtime and saved desktop settings alone. See the [rendered checks](../research/virtual-reality/2026-12-29-pilot.md#rendered-checks), [flight probe](../../tools/vr/README.md) and [headless tests](../research/virtual-reality/2026-12-29-pilot.md#repeat-the-headless-checks).

## Goal and platform order

**First milestone.** Launch an opt-in Windows flight. From the pilot station at the 3D Club Field, find the Ugly Stik on the runway, take off using the existing controls, follow it by moving your head, pause, restart and quit. Use a simulated headset until a tester can repeat the flight on hardware.

**First target.** Windows 11 x64 with OpenXR. Use the [private simulator](../../tools/vr/README.md#managed-windows-simulator) for automation and Meta XR Simulator for the vendor check. For a physical trial, connect a Quest 3 by cable and keep the transmitter on the PC. Expand to other Windows headsets, then Linux. Standalone Quest and native Vision Pro each need a new package and an input trial. See the [ranked routes and audience data](../research/virtual-reality/README.md#who-can-we-reach).

**The main question is whether a pilot can tell which way the airplane is banking.** At 100 m the full wingspan subtends about 0.87°. Desktop auto-zoom helps the pilot see it. In VR the headset owns the projection. Prove the flight works at true scale before adding visual aids.

## Delivery order

| Step | Deliverable | Evidence required to move on |
| --- | --- | --- |
| X-PERC-9.0 | Reproducible baseline and working simulator | Ordinary desktop flight and an independent stereo sample both work on the chosen host |
| X-PERC-9.1 | A working pilot view | A simulated head can turn and lean in the real field while the aircraft moves independently |
| X-PERC-9.2 | **Headset-free MVP** | A repeatable flight, both eyes verified, input and pause recovery checked, unchanged desktop controls and physics |
| X-PERC-9.3 | Experimental pilot build | Cold launch and flight on one named headset, with a physical radio and an owner evaluation |
| X-PERC-9.4 | Readability, comfort and performance improvements | Matched trials identify a gain without breaking flight or making the aircraft harder to see |
| X-PERC-9.5 | Additional devices and optional experiences | Qualify each combination and feature separately |

**Without hardware, finish 9.2 and stop at “simulator verified” if it passes.** A volunteer can use an explicitly unverified test package to collect 9.3 evidence. Keep this in an isolated experiment. The [original perception study](../research/roadmap-investigations/10-audio-perception-presentation.md#proposed-roadmap-steps) ties X-PERC-9 to the X-PERC-3 moving-clip comparison. Retain that comparison and [desktop acceptance](../MOONSHOT.md) before promotion. This proposal leaves [release priorities](../../ROADMAP.md) unchanged.

## 9.0 — Remove setup uncertainty first

**0a · Freeze the comparison.** Use the [pinned engine](../../app/get-godot.sh) and one source snapshot. Select the stock `jensen-das-ugly-stik-60`, `club_field`, runway start, daylight, calm weather, default paint and 1× scale. Record a short takeoff, crossing and turn using the [flight recorder](../FLIGHT-LOGGING.md). Confirm exact numerical replay on the same build and backend. Keep a normal 1920×1080 desktop run as the visual control.

**0b · Prove the tools.** Reserve a [Windows GPU host](../tools/test-hosts.md) and follow the [runtime preflight](../research/virtual-reality/headset-free.md#2-establish-the-rendered-path-once). Start with Meta XR Simulator's Quest 3 profile and a process-local runtime selection. Run Khronos `hello_xr`, then a minimal Godot scene. If one fails, isolate loader, Vulkan and session issues there. Linux Monado can unblock development while Windows remains unverified. Use the shared queue, isolated scratch and disabled telemetry.

**0c · Keep the editions independent.** The [Windows VR export](../../tools/vr/windows_edition.py) derives a temporary preset from the desktop preset in a private project copy. Only the VR edition enables OpenXR at startup. Its [build identity](../../app/app_state/build_info.gd) carries `openrc_vr_experimental` alongside the shared source version. The setup menu uses OpenGL with XR off. It skips desktop updates and renderer restarts. The standard Windows export keeps its usual startup and rejects the pilot route.

Follow the [pinned startup behavior](../research/virtual-reality/README.md#what-the-engine-actually-does). Keep XR off by default in the source project. The [flight coordinator](../../app/app_state/vr_pilot.gd) checks the fixed Quick Flight options, OpenXR and renderer before loading the aircraft. On failure, log the reason and exit. Leave the system runtime and [desktop renderer preference](../../app/app_state/renderer_preference.gd) alone.

## 9.1 — Show one real field

**1a · Set the station once.** Use [the loaded pilot data](../../app/data/field_loader.gd) and [existing coordinate conversion](../../app/render/frames.gd). One world unit is one metre. Create an `XROrigin3D` at the reference eye with one current [XRCamera3D](https://docs.godotengine.org/en/4.8/classes/class_xrcamera3d.html) child. Enable XR on the flight viewport. Let Godot supply eye separation, asymmetric projections and pose updates even on pause. Keep the camera processing in `PROCESS_MODE_ALWAYS`.

- Set the origin to `(east, eye_height − down, −north)` and world scale to 1. The default is `(0, 1.7, 0)`. Use the horizontal direction to the **accepted runway start** for the initial yaw. [A centre-facing view can miss the model by 72°](../research/virtual-reality/README.md#two-calculations-that-change-the-first-flight). Store this bearing. Never chase the moving aircraft.
- Check the [actual play area](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/openxr_interface.cpp#L783-L801). In **Stage**, wait for valid tracking, then call `XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, false)` once. This maps the head to the reference eye without adding standing height twice. Repeat only on a recenter request with a valid horizontal heading. Preserve subsequent lean and tilt.
- [Stage may be unavailable](https://registry.khronos.org/OpenXR/specs/1.1/man/html/XR_REFERENCE_SPACE_TYPE_STAGE.html). Support **Local** (`XR_PLAY_AREA_SITTING`) from the start. Keep the origin at the same eye and bearing. [Let the runtime recenter](https://docs.godotengine.org/en/4.8/tutorials/xr/openxr_settings.html#local). If an old offset persists, show the headset's recenter instructions before Start. On `pose_recentered` recheck alignment without calling `center_on_hmd`. Hold and report any other space.
- Start at a proposed 0.1 m near plane and retain the existing 21 km far plane for the first comparison. Inspect the pilot barrier, signs, terrain and distant depth in both eyes while leaning. Adjust clipping from evidence.

**1b · Give the headset sole camera control.** In [Main](../../app/main.gd) select the camera at creation, before the first draw. Keep the existing aircraft pose, interpolation, world and shadow updates. Bypass [desktop rig](../../app/render/camera/camera_rig.gd) writes in `_render_pose`, the later crash director aim, view hotkeys, zoom, look overrides, camera shake and magnifier. Keep the crash event and restart rules. Check every consumer of `_camera` and `_rig` during startup and reset. The XR camera must never inherit a desktop `look_at` or a smoothed head pose.

**1c · Render the smallest useful scene.** Use Mobile/Vulkan, one XR viewport, ordinary raster lighting and the runtime's recommended eye targets. Keep the built-in mirror. Disable [lens effects](../../app/render/lens/lens_stack.gd), screen-space glare, extra views, ray tracing, reconstruction and unverified depth-reading smoke on this route. Bypass [monitor-based resolution control](../../app/render/flight_resolution_policy.gd), menu idle caps and desktop FPS limits for XR. Record effective settings. Show the parked model first, then use keyboard controls to taxi past the pilot. Verify [both rendered eyes](../research/virtual-reality/headset-free.md#3-require-evidence-from-both-eyes) before building menus.

## 9.2 — Finish the headset-free MVP

**2a · Keep the radio.** Configure the device on desktop before launch. Ordinary direct Quick Flight skips controller service initialization. Follow the manual approach route in [app_root.gd](../../app/app_root.gd) to initialize controllers, attach the selected [profile](controller-support.md) and wait for readiness. Keep the startup hold in place before attachment. Prevent the deferred `_finish_controller_launch` from auto-resuming the session. On explicit Start, release the XR hold and use the shell's normal readiness and resume checks.

Preserve per-tick sampling, polarity, calibration, arming and loss handling. Keep keyboard input for repeatable testing and a selected gamepad as an alternative. A headset controller must never take over the flight axes. Keep separate controls for simulator head motion.

**2b · Make the flight recoverable.** Reuse existing Pause actions and readiness checks. Show a small world-space status panel with the hold reason, Resume, Recenter, Restart and Quit, reachable by keyboard or mapped menu actions. Place it in front of the pilot when opened, then keep it still in the world. Use 3D text or the existing controls on a [SubViewport quad](https://docs.godotengine.org/en/4.8/tutorials/xr/openxr_composition_layers.html). Hide ordinary [2D HUD](../../app/render/hud.gd) elements in the headset. Keep setup and calibration on desktop.

| Event | Required result |
| --- | --- |
| Starting, missing head pose or visible without XR focus | Apply a startup hold in Main before the first physics callback. Keep tick zero until the view is ready, the session is focused and controls are ready. Require an explicit start. |
| Pause, desktop focus loss, XR focus loss, reported tracking loss or controller disconnect | Use [session holds](../../app/sim/flight_session.gd) and existing focus recovery. Clear stale input. Keep tracking and the panel live when rendering is possible. Record desktop and XR focus separately. |
| Focus, tracking or radio returns | Release only the recovered cause. Preserve the menu and other holds. Require fresh readiness and an explicit Continue through the shell. A held switch cannot resume flight. |
| Crash or restart | Preserve the pilot's horizon. A reset restores the model at its start with controls checked again. Recenter only on request. |
| Runtime stopping, loss pending or failed initialization | Hold flight, stop accepting commands and close the experimental session cleanly. Provide a desktop reason and normal relaunch path. |

[Simulation](../../app/sim/simulation.gd) pauses on application focus loss and the shell ignores unfocused radio menu events. Keep these protections. Test switching to the simulator window, returning, rearming and continuing. For a moving flight, replay recorded head motion with OpenRC in the foreground. If a runtime prevents focus recovery, record the combination as blocked.

Inspect [OpenXR session state](https://docs.godotengine.org/en/4.8/classes/class_openxrinterface.html) at entry and on transitions. Require a finite, high-confidence pose. [Rotation alone can retain high confidence](../research/virtual-reality/headset-free.md#3-require-evidence-from-both-eyes). With the [desktop bridge](../../tools/vr/session_exit.cpp), also require valid and tracked orientation and position. If either degrades, hold the flight before its next step. The [Monado trials](../research/virtual-reality/2026-12-29-tracking.md) cover inferred and unavailable position. A launch reporting `tracking=engine_only` lacks this independent check. Verify each physical runtime separately.

**2c · Match sound and flight.** Make [listener position](../../app/audio/flight_audio.gd) and [listener orientation](../../app/audio/field_audio_scene.gd) follow the same tracked camera. Check for an overriding listener. Turn away from a stationary source and verify the listener basis and channel direction. Keep the [one-engine contract](one-engine.md#decision), float64 state, fixed 240 Hz ticks and interpolation unchanged. Head movement only affects presentation. Explicit pause and control commands still pass through the session.

**2d · Add a repeatable rendered test.** Existing [exact replay](../FLIGHT-LOGGING.md#export-inspect-and-replay) checks the solver. It cannot drive the view. In a test-only session with no radio selected, feed a short sequence of raw keyboard axes indexed by simulation tick through `FlightSession.read_raw`, as in [existing tests](../../app/tests/test_native_stats_sample.gd). Use the ordinary 240 Hz input processing and record accepted commands. First verify that this sequence actually takes off and crosses the field. Do not feed already shaped log commands back through the keyboard or use the physics-free `--scripted` circle.

**2e · Verify the MVP.** Follow the [test protocol](../research/virtual-reality/headset-free.md). Use the [automated Linux flight](../../tools/vr/README.md#automate-the-poses-on-linux), [managed Windows simulator and cold export](../../tools/vr/README.md#managed-windows-simulator) or [manual Windows simulator launch](../../tools/vr/README.md#checked-windows-simulator-flight). Require all of the following.

- Add deterministic pose and lifecycle cases beside [initial camera](../../app/tests/test_initial_flight_camera.gd), [camera routing](../../app/tests/test_camera_route.gd) and [controller recovery](../../app/tests/test_controller_pause_recovery.gd). Include a nonzero station with elevation, a 20 cm lean, repeated recenter, overhead look, radio removal during pause and a second flight. Run via the [checked runner](../tools/shared.md#one-godot-script).
- Run that input sequence with desktop and XR presentation on the same build, solver, seed and tick count. Compare accepted commands and state digests at matched ticks including the end. Vary only head motion and draw cadence. Test pauses separately for zero tick advance. Check fresh radio input independently, using the existing simulated controller fixtures if needed.
- Exercise a simulated start, takeoff, crossing, look away, reacquisition, pause, restart and exit. Save a short local report with the [two-eye checks](../research/virtual-reality/headset-free.md#3-require-evidence-from-both-eyes), focus transitions, actual backend and any errors. Report blocked checks separately. Recheck a cold Windows export.
- Relaunch normally with no runtime present. Check Home, a Stik flight and a second fixed-wing aircraft, desktop camera modes, [radio navigation](../../app/tests/test_radio_menu_journey.gd), [audio](../../app/tests/test_flight_audio_accepted.gd) and [renderer recovery](../../app/tests/test_renderer_guard.gd). Require unchanged settings, no XR startup or extra viewport, and no new recurring work when disabled.

## 9.3 — First real pilot trial

Use the [private Windows build procedure](../../tools/vr/README.md#build-the-windows-pilot-zip) for 9.3a. A tester can fill out the [pilot card](../../tools/vr/README.md#prepare-a-private-headset-trial) by hand or start with the observations from one numbered log. Keep simulator rehearsals separate from physical runs.

**3a · Distribute a test build.** Label it **Highly experimental · headset behavior unverified**. Include the VR executable, setup and logging shortcuts, and recovery instructions. Offer the simulator as a separate add-on. Record a clean build identity. Use Windows 11 x64, Quest 3 over wired Meta Horizon Link, Meta PC as the active OpenXR runtime and a calibrated PC transmitter first. If another device is available sooner, record that exact combination and leave the intended target open. No headset purchase is needed for 9.0–9.2.

**3b · Fly a short card with a pilot.** Start stationary. Check scale against measured station and runway references, audio direction, both eyes, near geometry and transmitter reach. Pause and recenter without removing the headset. Stop if the pilot reports discomfort. Then take off, fly a crossing in each direction, bank against sky and ground, pass overhead if comfortable, look away and reacquire, approach, land, restart and quit. Try headset removal, runtime overlay, radio disconnect and deliberate recovery while safely paused. Record each failure and whether the pilot would fly again.

**3c · Decide what can be claimed.** Repeat on a cold launch. Record the exact setup from the [platform comparison](../research/virtual-reality/README.md#routes-in-increasing-implementation-effort), control profile, field, actual eye sizes, headset refresh, app and compositor timing, lost frames and pilot feedback. Compare direction and bank recognition, missed targets and time to reacquire at 50/100/200 m against the desktop X-PERC-3 baseline. Keep measured distances separate from the stock field's estimates.

A passing trial requires a complete flight and recovery without involuntary camera motion, unexpected control input, double images or an inaccessible menu. Require readable attitude at 100 m, acceptable pacing at the selected refresh and the owner's evaluation. Record failures at other ranges explicitly. If any check fails, retain the experimental label and repeat the affected card after 9.4. Publish only tested combinations with their limits. Broader release still follows the normal desktop and package checks.

## 9.4 — Improve what failed

**4a · Measure before tuning.** Extend the input sequence from step 2d to a turn and low pass. Run cold and warm with matched settings, backend and simulated head path. On a real headset, give the pilot the same viewing instructions and record deviations. Reserve the machine for three 60-second warm runs. Record CPU and GPU frame times (median, p95, p99), first-use stalls, missed submissions, dropped and synthesized frames, and the longest run of misses. Pair [frame diagnostics](../../app/render/frame_diagnostics.gd) with the runtime's counters, such as the [Link performance HUD](https://developers.meta.com/vr/documentation/native/pc/dg-hud/). Treat missing or stale timings as unknown. Record actual native versus accepted ticks. A mirrored window's FPS cannot qualify a headset.

| Actual refresh | Time for a complete stereo frame |
| ---: | ---: |
| 72 Hz | 13.89 ms |
| 80 Hz | 12.50 ms |
| 90 Hz | 11.11 ms |
| 120 Hz | 8.33 ms |

These are `1000 / Hz` intervals. The runtime needs part of each interval. For the pilot build, aim to meet at least 99% of app submissions on time in each warm run at the selected refresh. Avoid sustained half-rate synthesis and investigate every visible hitch. Check compositor misses separately. Stop performance claims if those counters are unavailable. A fast simulator run cannot pass this gate.

**4b · Fix one cost at a time.** If CPU-bound, profile submissions, scenery updates and allocations. Reuse existing batching, visibility and detail controls. If GPU-bound, compare shadows, vegetation, reflections and transparency first. Then measure MSAA and eye resolution with the plane crossing the periphery. Try supported foveation last. If only Link stutters, isolate encoding and transport before reducing scene quality. Retain changes only when repeated measurements improve and the same pilot card still passes. Never reduce simulation rate.

**4c · Improve visibility and usability.** First compare high-contrast finishes, silhouette detail and aliasing. Next try an optional direction cue or a manually opened spotting inset. Keep the unaided mode and measure differences in recognition. Improve text and focus feedback before moving additional menus into VR. Test composition layers only if the simple panel falls short. Retest one feature at a time for stereo, comfort, time and zero cost when off.

## 9.5 — Expand only after the pilot view works

**5a · Reuse the PC build.** Collect Quest 2 and 3S reports, then an independent SteamVR test on Index or streamed Steam Frame. Add other PC headsets as testers appear. Try Linux x86-64 on a named runtime next. Use the [ranked platform routes](../research/virtual-reality/README.md#routes-in-increasing-implementation-effort) for the support table. Re-run the same cold launch, flight, recovery and timing card for every entry.

**5b · Add RC features separately.** First try a second airplane and 3D field, optional instructor mirror and a replay from the pilot station. Later try a virtual FPV monitor fed by the [existing mount](universal-fpv.md). An immersive onboard or chase view needs a separate comfort trial. Keep [photographic sites](photorealistic-flying-sites.md) out until translation and stereo agree. Hand menus, a virtual transmitter and mixed-reality tabletop flying each need a specific pilot request and a device to test.

**5c · Evaluate native headset packages.** Consider standalone Quest first, then Steam Frame ARM64, PICO or Android XR with a tester. Evaluate native Apple Vision Pro independently through [Godot's visionOS path](../research/virtual-reality/README.md#two-ports-worth-understanding-before-estimating). For each port, prove a signed or developer-installed minimal scene, viable real controls, correct backend, exact replay within that build and sustained on-device performance before porting menus or promising distribution. Stop a port if the pilot cannot use a suitable controller or the field is unreadable at sustainable settings.
