# Experimental VR from the pilot station

**X-PERC-9 · highly experimental · no headset verified.** [Desktop export checks](../research/virtual-reality/2026-12-29-export.md) · [Flight, recovery and shutdown](../research/virtual-reality/2026-12-29-recovery.md) · [Simulated motion](../research/virtual-reality/2026-12-29-motion.md) · [Platform comparison](../research/virtual-reality/README.md) · [Tests without a headset](../research/virtual-reality/headset-free.md) · [Camera owner](camera-views.md)

## What is ready for volunteers

**[Portable Hangar 04](https://github.com/bultodepapas/OpenRCsimulator/releases/tag/xr-hangar-04)** includes the game, menus and a launcher. Download one ZIP, about 1.55 GB. Allow 4.5 GB for the ZIP and extracted files. Extract everything into a new writable folder. No previous edition, add-on or administrator privileges are required.

| Download | Start from the extracted folder | Without a headset |
| --- | --- | --- |
| [Windows x64](https://github.com/bultodepapas/OpenRCsimulator/releases/download/xr-hangar-04/OpenRC-VR-Hangar-04-Windows-x64.zip) | Double-click `Start OpenRC VR.cmd` | Press **2** for the included, muted simulator. Right-drag to look around. Use Shift+wheel to lean, the wheel alone to scroll and Home to reset. Press **3** for desktop play and calibration. |
| [Linux x86-64](https://github.com/bultodepapas/OpenRCsimulator/releases/download/xr-hangar-04/OpenRC-VR-Hangar-04-Linux-x86_64.zip) | Open a terminal here and run `sh start-vr.sh` | Choose **2** for desktop play and calibration. |

For a headset, start its PC OpenXR software and choose **1**. Use a Vulkan-capable PC. Start seated and keep the game focused. Calibrate a transmitter on the desktop first or try the keyboard and mouse. See `Quick Start.txt` in the extracted folder. The Windows simulator runs only for that session and leaves the system runtime unchanged.

**First launch can take a while.** Wait for Home. Use the arrow keys and Enter to navigate. To exit, select **Quit** on Home. With **Fly** focused, press **Down**, **Right** and **Enter**. If the headset session ends unexpectedly, check the desktop for pending decisions. Use the desktop launcher option if an XR component is missing.

Choose a model, landscape and conditions from Home. Try an Extra 300S at Club field or a speedboat on Club lake. Press **Ctrl+G** to aim with your head, click with the mouse and scroll with its wheel. **Ctrl+End** recalls the screen. **Ctrl+Page Down** and **Ctrl+Page Up** resize it. **F12** switches between the screen and a fixed stereo station during play. Keep the screen for dashboards, settings, FPV, chase and photographic sites. Model and field restrictions still apply. External applications and OS dialogs may require the desktop.

The [test record](../research/virtual-reality/2027-01-01-hangar.md#hangar-04) separates package checks, simulated stereo and physical trials. Leave the optional hand controller map disabled for normal tests. It has a known shutdown error. For [controller experiments](../../tools/vr/hangar/README-Hangar.txt), use a separate copy and work inside its `OpenRC` folder.

Start with a stationary check. Use the [independent audit and volunteer card](../research/virtual-reality/2027-01-01-independent-audit.md#volunteer-card) to report the first failed step, even if you never reach Fly. These unsigned builds are for PC testing. The new Windows launcher has only had static checks.

### How new desktop versions reach VR

**X-PERC-9.5 · One game.** The [release workflow](../../.github/workflows/ci.yml) builds experimental Windows and Linux companions from the same desktop ZIPs. A version such as `vX.Y.Z` gets a separate `xr-vX.Y.Z` prerelease after both package checks and desktop publication succeed. Download the corresponding new VR ZIP into a fresh folder. The original Hangar 04 downloads stay on their original game. No installed copy updates itself.

| Change in the normal game | Expected in the corresponding PC VR package |
| --- | --- |
| New aircraft, cars, other vehicles, landscapes, liveries and sounds | Same files and Home catalogue, including preview status and model/field restrictions |
| Physics, input, activities, menus and saving | Same executable and native receipts. Calibration and preferences stay in the VR profile. |
| Materials, shaders and graphics options | Shared resources. Visible effects depend on Mobile Vulkan, stereo compatibility and quality settings. |
| Headset pose, tracking loss, virtual screen, controllers and fixed station | VR-specific code. Check these paths separately, including any new type of camera or activity. |

[Qualification and recovery](../../tools/vr/README.md#automatic-desktop-companions) cover the exact package and update boundaries. Use the screen for a view without a proven fixed stereo station. A successful packaging check gives no evidence of physical tracking, visual comfort or frame rate. Keep the current download link above until a real tag completes the new workflow.

### Original pilot station trial

Use a separate, unmodified Pilot 01 folder only to reproduce the original pilot card.

**[Download XR pilot 01](https://github.com/bultodepapas/OpenRCsimulator/releases/tag/xr-pilot-01)** for Windows x64 or Linux x86-64. Read the [trial instructions](#try-the-pilot-station) first. The [pilot 01 results](../research/virtual-reality/2026-12-31-pilot.md) cover two simulated runtimes and five Windows headset profiles. Each new ZIP needs its own checks. No physical headset, radio, comfort rating or performance target has passed 9.3.

**9.3a · Original Pilot distribution.** For this historical trial, ship a separate unsigned desktop debug ZIP only after checking the clean game identity, matching bridge, packaged replay, two-eye images, focus recovery and cold launch for that platform. Include notices, instructions, a pilot card and a SHA-256 checksum. Label every download **Highly experimental. Headset behavior is unverified.** The scripts are readable. Pilot 01 offers the Windows simulator separately. Hangar 04 bundles it for first-time players and activates it only on request. Use a dedicated GitHub prerelease outside the desktop update channel. Leave the stable installer, update feed and website unchanged.

**9.3b · Next decision.** Collect a stationary check and a cold repeat before asking a volunteer to fly. Start with one row below. Each headset, connection, runtime and controls combination needs its own report. A headset profile in a simulator is still a simulator.

| Volunteers to recruit | First question | After a safe stationary check |
| --- | --- | --- |
| Windows 11 x64, Quest 3, wired Meta Horizon Link, Meta PC OpenXR | Is the panel readable and is the calibrated PC transmitter selected? | Try headset removal and deliberate recovery while paused |
| Windows x64, Quest 2 or 3S, same wired setup | Do both eyes show the model at the same scale? | Compare 100 m bank recognition against desktop |
| Windows x64, Index on SteamVR or another PC OpenXR headset | Do tracking and window focus return after the overlay? | Repeat after closing the game with the same controller and settings |
| PC-connected PICO 4 or PS VR2 with a working PC OpenXR runtime | Is the entire menu visible and centered in both eyes? | Look away, pause, turn again, press End and check the station stays still |
| Linux x86-64, Monado or SteamVR with a physical device | Does the game start in Stage or Local and exit cleanly? | Record the distribution, driver, desktop session and chosen runtime |
| Wireless PC streaming, after a wired baseline when available | Can the pilot recover from a stream interruption? | Separate transport delay and synthesized frames from app timing |

These are trial requests. They imply no device support. Standalone Quest, Android XR and visionOS require distinct packages and input checks under [9.5](#95--expand-only-after-the-pilot-view-works).

**9.4c · Visibility.** At 100 m [simulated unaided views](../research/virtual-reality/2026-12-29-interactive.md#matched-desktop-and-stereo-roll-at-100-m) showed only 9–11 pixels across the aircraft. Keep 4× MSAA and the spotting inset off by default. The [clearance test](../research/virtual-reality/2026-12-29-interactive.md#automatic-clearance-on-a-close-pass) found no detected overlap in 68 views on one earlier build. Compare distraction, direction, bank and time to reacquire with and without the inset. Keep the [blinded exercise](../../tools/vr/README.md#practise-upright-and-inverted-recognition) separate from physical pilot ratings.

## Try the pilot station

Use a new folder for each ZIP. Keep the executable and matching library together. The VR edition has a separate profile. Setup runs without XR. Close it before flying.

| Edition | Configure controls | Start a logged trial | Settings |
| --- | --- | --- | --- |
| [Windows x64](../../tools/vr/pilot/README.txt) | `VR Setup.cmd` | `Experimental VR.cmd` | `%APPDATA%\OpenRC Simulator VR` |
| [Linux x86-64](../../tools/vr/pilot/README-Linux.txt) | `./openrc-vr.sh setup` | `./openrc-vr.sh` | `$XDG_DATA_HOME/OpenRC Simulator VR` or `~/.local/share/OpenRC Simulator VR` |

For a physical headset, start the PC OpenXR runtime first. Without a headset on Windows, use the matching [simulator add-on](../../tools/vr/pilot/SIMULATOR.txt) and **Simulated VR.cmd**. Right-drag to look, scroll to lean and press Home to reset the simulated head. You can [switch between five simulated profiles](#switch-simulated-headsets-on-windows). Mark these reports as simulated.

For a Linux source run, start the [desktop OpenXR runtime or simulator](../research/virtual-reality/headset-free.md#2-establish-the-rendered-path-once) first. Use a private, imported checkout and the [pinned Godot executable](../../app/get-godot.sh). From the repository root on a [graphics host](../tools/test-hosts.md), run

```sh
OPENRC_TELEMETRY_DISABLE=1 "$(app/get-godot.sh)" --path app \
  --xr-mode on --rendering-method mobile --rendering-driver vulkan -- --vr-pilot
```

1. For keyboard flight, disconnect all flight devices. For radio flight, connect only the intended transmitter and calibrate it under **Radio & controls** (**Controls** on compact layouts) in the same edition. The controller service selects a connected device again at startup. Check its name on the panel before starting. The headset controls the view only.
2. Face forward with the OpenRC window focused. Wait for tracking. **Start flight** holds the stock Ugly Stik at tick zero on the Club Field runway until you explicitly select it with controls ready. The weather is calm. Use Up and Down to move, Enter to select, or verified radio menu bindings. With a keyboard, W adds throttle, Down pulls back and Right banks right.
3. Press Esc to pause. The panel stays where it opened. Press **End** while paused to bring it back into view without moving the station or selecting anything. Choose **Spotting inset** to toggle a fixed screen below and to the right. It hides near the aircraft in either eye. **Recenter** places the current head at the pilot eye in Stage space. In Local, use the runtime's recenter action. **Restart flight** returns to the runway and waits for Resume. A crash requires a restart.
4. After losing focus or tracking, restore both, provide fresh control input and resume deliberately. If the radio disconnects, reconnect it, choose **Reconnect controller**, lower throttle, center the sticks and choose **Resume**. An unknown or ambiguous device requires desktop setup. Choose **Quit** to exit.

If startup prints `VR_PILOT refused`, check the reported problem. For recovery, use the setup command above or relaunch the source project without XR options. The pilot route uses Low scene detail and fallback daylight. It leaves the system runtime and saved desktop settings alone. See the [rendered checks](../research/virtual-reality/2026-12-29-pilot.md#rendered-checks), [flight probe](../../tools/vr/README.md) and [headless tests](../research/virtual-reality/2026-12-29-pilot.md#repeat-the-headless-checks).

### Report a first trial

If the game stops before takeoff, a short [GitHub report](https://github.com/bultodepapas/OpenRCsimulator/issues) is useful. Search for the same symptom first. Use one report per setup and include the following details.

- Give the pilot release, operating system, GPU and driver. State whether you used a physical headset or a simulated profile. Name the model, connection, active PC runtime and controls.
- Identify the launcher and the last step that worked. Describe what you saw in each eye and in the desktop window. If an error appeared, quote just the relevant message after removing personal details.
- Say whether it happened again after quitting and reopening. Skip the repeat if the first attempt was uncomfortable.

Keep raw logs, paths, names and device IDs private. For a longer trial, fill in a copy of `PILOT-CARD.md` from the ZIP for each launch. Mark skipped steps and unknown readings. [The optional local tool](../../tools/vr/README.md#prepare-a-private-headset-trial) can fill in observations from a single trial log.

For a second launch, use the [updated offline tool](../../tools/vr/README.md#compare-two-pilot-launches) to compare the two logs. It also works with pilot 01. Check for a changed runtime, play area or eye size before attributing differences to the headset. Report a change in connection or controller separately.

### Switch simulated headsets on Windows

Extract the pilot 01 simulator add-on into the Windows game folder. Run `Simulated VR.cmd` once as a standard user, then quit all VR sessions. The launcher creates the Quest 3 settings only if the file is missing. No system runtime activation or Python installation is needed.

1. Paste `%APPDATA%\OpenRC Simulator VR\simulator` into File Explorer. Back up `settings.json` outside that folder.
2. Replace the full contents of `settings.json` with one line from the table. Save it as plain text with the original filename, including the `.json` extension.
3. Run `Simulated VR.cmd` again. Check whether the whole menu fits in both eyes. Start a flight, pause with Esc, right-drag to look away and press End. The menu should return without moving the pilot station.
4. Quit before switching again or restoring the backup. Include the profile name and the first problem in each simulated report.

| Simulated profile | Complete settings for the pilot 01 add-on |
| --- | --- |
| Quest 2 | `{"headset_profile":"quest2","ipd_mm":64,"render_width":640,"render_height":704}` |
| Quest 3 | `{"headset_profile":"quest3","ipd_mm":64,"render_width":640,"render_height":704}` |
| Valve Index | `{"headset_profile":"index","ipd_mm":63,"render_width":640,"render_height":704}` |
| PICO 4 | `{"headset_profile":"pico4","ipd_mm":64,"render_width":640,"render_height":704}` |
| PS VR2 | `{"headset_profile":"psvr2","ipd_mm":64,"render_width":640,"render_height":704}` |

These settings reproduce the [simulated optics checks](../research/virtual-reality/2026-12-31-pilot.md) at 640 × 704 per eye. They cannot establish lens clarity, device compatibility, latency or comfort.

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

**Without hardware, stop the compatibility claim at “simulator verified”.** Continue package development, regression tests and volunteer distribution under 9.3a. Reserve 9.3 acceptance for physical evidence. Keep this in an isolated experiment. The [original perception study](../research/roadmap-investigations/10-audio-perception-presentation.md#proposed-roadmap-steps) ties X-PERC-9 to the X-PERC-3 moving-clip comparison. Retain that comparison and [desktop acceptance](../MOONSHOT.md) before promotion. This proposal leaves [release priorities](../../ROADMAP.md) unchanged.

## 9.0 — Remove setup uncertainty first

**0a · Freeze the comparison.** Use the [pinned engine](../../app/get-godot.sh) and one source snapshot. Select the stock `jensen-das-ugly-stik-60`, `club_field`, runway start, daylight, calm weather, default paint and 1× scale. Record a short takeoff, crossing and turn using the [flight recorder](../FLIGHT-LOGGING.md). Confirm exact numerical replay on the same build and backend. Keep a normal 1920×1080 desktop run as the visual control.

**0b · Prove the tools.** Reserve a [Windows GPU host](../tools/test-hosts.md) and follow the [runtime preflight](../research/virtual-reality/headset-free.md#2-establish-the-rendered-path-once). Start with Meta XR Simulator's Quest 3 profile and a process-local runtime selection. Run Khronos `hello_xr`, then a minimal Godot scene. If one fails, isolate loader, Vulkan and session issues there. Linux Monado can unblock development while Windows remains unverified. Use the shared queue, isolated scratch and disabled telemetry.

**0c · Keep the editions independent.** The [VR exporter](../../tools/vr/windows_edition.py) derives a temporary preset from the corresponding Windows or Linux desktop preset in a private project copy. Only the VR edition enables OpenXR at startup. Its [build identity](../../app/app_state/build_info.gd) carries `openrc_vr_experimental` alongside the shared source version. The setup menu uses OpenGL with XR off. It skips desktop updates and renderer restarts. The standard desktop export keeps its usual startup and rejects the pilot route.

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

Use the [Windows](../../tools/vr/README.md#build-the-windows-pilot-zip) or [Linux](../../tools/vr/README.md#build-the-linux-pilot-zip) procedure for 9.3a. A tester can fill out the [pilot card](../../tools/vr/README.md#prepare-a-private-headset-trial) by hand or start with the observations from one numbered log. Keep simulator rehearsals separate from physical runs.

**3a · Distribute a test build.** Label it **Highly experimental · headset behavior unverified**. Include the VR executable, setup and logging shortcuts, and recovery instructions. Keep simulator mode optional and local to its process. Record a clean build identity. Use Windows 11 x64, Quest 3 over wired Meta Horizon Link, Meta PC as the active OpenXR runtime and a calibrated PC transmitter first. If another device is available sooner, record that exact combination and leave the intended target open. No headset purchase is needed for 9.0–9.2.

**3b · Fly a short card with a pilot.** Start stationary. Check scale against measured station and runway references, audio direction, both eyes, near geometry and transmitter reach. Pause and recenter without removing the headset. Stop if the pilot reports discomfort. Then take off, fly a crossing in each direction, bank against sky and ground, pass overhead if comfortable, look away and reacquire, approach, land, restart and quit. Try headset removal, runtime overlay, radio disconnect and deliberate recovery while safely paused. Record each failure and whether the pilot would fly again.

**3c · Decide what can be claimed.** Repeat on a cold launch. Record the exact setup from the [platform comparison](../research/virtual-reality/README.md#routes-in-increasing-implementation-effort), control profile, field, actual eye sizes, headset refresh, app and compositor timing, lost frames and pilot feedback. Compare direction and bank recognition, missed targets and time to reacquire at 50/100/200 m against the desktop X-PERC-3 baseline. Keep measured distances separate from the stock field's estimates.

A passing trial requires a complete flight and recovery without involuntary camera motion, unexpected control input, double images or an inaccessible menu. Require readable attitude at 100 m, acceptable pacing at the selected refresh and the owner's evaluation. Record failures at other ranges explicitly. If any check fails, retain the experimental label and repeat the affected card after 9.4. List a combination as supported only after this physical trial passes. Keep experimental downloads clearly separate. Broader release still follows the normal desktop and package checks.

## 9.4 — Improve what failed

**Available in source after pilot 01.** The [optional in-game recorder](../../tools/vr/README.md#collect-optional-application-timing) measures one uninterrupted window per resume. Leave it off for ordinary flights. For each performance trial, mark cold or warm, record whether the spotting inset was active and match each window with the runtime's own counters. A short segment ending in a pause, focus loss or sample limit cannot stand in for a 60-second run. Cached GPU readings remain unverified.

**Next test.** The [Stage and Local trials](../research/virtual-reality/2027-01-01-timing.md) matched flight and replay but showed long application intervals on Monado Remote. Repeat with a warm cache, no eye readback and one observer. Measure recorder overhead with paired on and off runs before attributing the waits to a runtime, device or renderer. Keep the 60-second performance gate open.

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

**5b · Test the full roster from Home.** [XR Hangar](../../app/app_state/vr_hangar.gd) runs the existing shell in a 1920 × 1080 viewport. It forwards input through that shell and keeps the session, model, landscape and admission rules there. The tracked camera can present the same world from a fixed station without attaching the pilot to a moving model. Opening a menu returns to the virtual screen. Keep the [original pilot trial](#try-the-pilot-station) independent.

The [Hangar 03 audit](../research/virtual-reality/2027-01-01-independent-audit.md) sets the order for the next trials. Compare the [Hangar 04 evidence](../research/virtual-reality/2027-01-01-hangar.md#hangar-04) against each finding before closing it.

1. Repeat on Windows as a standard user and on Linux. Check visible button targets after resizing, cold relaunch, tracking interruption, a dirty editor, an active recording and a guarded exit. Fly an Ugly Stik circuit from Home and return. Check actual control inputs and accepted state.
2. Repeat the [five control journeys](../research/virtual-reality/2027-01-01-independent-audit.md#player-journey-and-control-test) with viewport-aware radio navigation, status cues, a stable station heading and tracked audio. Verify a second launch in one session and replay the same commands on the desktop.
3. Qualify each physical headset, runtime and input combination separately. Keep standalone work under 5c.

Verify Home, menus, nested popups, each vehicle family and focus recovery in both eyes. Compare mouse, head pointer, keyboard, radio and [both controller hands](../../app/app_state/vr_hangar_actions.tres) separately. Require a clean exit with the optional profiles before enabling them by default. Recheck the pinned engine's interaction profile cleanup on upgrade. Check the shore position and audio direction, first-load stalls, legibility, motion comfort and frame pacing. Test the [existing FPV mount](universal-fpv.md) on the screen first. Immersive onboard cameras, stereo [photographic sites](photorealistic-flying-sites.md), a virtual transmitter and mixed reality need separate trials.

**5c · Evaluate native headset packages.** Consider standalone Quest first, then Steam Frame ARM64, PICO or Android XR with a tester. Evaluate native Apple Vision Pro independently through [Godot's visionOS path](../research/virtual-reality/README.md#two-ports-worth-understanding-before-estimating). For each port, prove a signed or developer-installed minimal scene, viable real controls, correct backend, exact replay within that build and sustained on-device performance before porting menus or promising distribution. Stop a port if the pilot cannot use a suitable controller or the field is unreadable at sustainable settings.
