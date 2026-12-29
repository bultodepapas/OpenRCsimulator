# Run a simulated OpenXR flight

Use this [X-PERC-9](../../docs/plans/virtual-reality.md) probe with a desktop OpenXR simulator, an isolated profile and **no radio selected**. It starts the real app on the runway, presses Start, records a [keyboard flight](../../app/tests/test_vr_flight.gd), pauses, restarts and requests a normal exit. It has no camera substitute. Use the [automated Linux check](#automate-the-poses-on-linux) or the [Windows launcher](#windows-pilot-launcher) for platform-specific setup.

## Manual flight probe

1. [Choose a free GPU host](../../docs/tools/test-hosts.md) and use a private display and scratch checkout. Keep the original project untouched. Keep the [pilot action map](../../app/openxr_action_map.tres) in the copy. Its single empty action set leaves flight axes with OpenRC. Import the copy once with the [pinned engine](../../app/get-godot.sh).
2. [Preflight the simulator](../../docs/research/virtual-reality/headset-free.md#2-establish-the-rendered-path-once), including Khronos `hello_xr -g Vulkan2 -vc Stereo -s Local`. Use the runtime manifest for these processes only. On Linux, give Weston and Monado a private `XDG_RUNTIME_DIR`, run Weston with `--backend=headless --renderer=gl --shell=kiosk --xwayland --width=1920 --height=1080`, set `DISPLAY` from its Xwayland log and unset `WAYLAND_DISPLAY`. Run `QWERTY_ENABLE=1 XRT_COMPOSITOR_FORCE_XCB=1 monado-service` with an open terminal or pipe for stdin. Keep that service alive through the probe.
3. For an unattended run, set `openxr/startup_alert=false` under `[xr]` in the scratch copy's `app/override.cfg`. A startup dialog can otherwise block the process before the app checks the runtime. Leave the normal project settings intact.
4. Use the [checked runner](../godot/README.md) in the scratch project. This example assumes a standalone Linux graphics session. Use the host's admission procedure on a shared machine. The commands below reduce optional scenery, lighting and audio work for a functional check. Keep those choices with the evidence.

```sh
export OPENRC_TELEMETRY_DISABLE=1 OPENRC_SCENE_DETAIL=low OPENRC_NATURAL_LIGHT=off
export OPENRC_SCENERY=off OPENRC_RUNWAY_MEADOW=off OPENRC_LAKE_LIFE=0
export OPENRC_SCENERY_BIRDS=off OPENRC_SCENERY_AUDIO=off
OPENRC_VR_CAPTURE_EYES=1 XR_RUNTIME_JSON=/absolute/path/to/openxr_monado.json \
python3 tools/godot/run_checked.py --timeout 300 \
  --require-text 'VR_PILOT ready tick=0' --require-text 'VR_PROBE completed' -- \
  "$(app/get-godot.sh)" --path app --audio-driver Dummy --display-driver x11 \
  --resolution 1920x1080 --xr-mode on --rendering-method mobile --rendering-driver vulkan \
  --script res://tests/probe_vr_runtime.gd -- --vr-pilot --quick-flight --start=runway
```

With `OPENRC_VR_CAPTURE_EYES=1`, the [capture helper](../../app/tests/vr_eye_capture.gd) reads both layers of one paused color target. It writes two `user://vr-<pid>-<view>.png` previews with a bounded brightness conversion. Require both `VR_PROBE eye=` lines, inspect the near panel against the distant landscape and compare with the simulator window. The helper rejects blank or identical layers. Inspect disparity direction and readability by eye. Omit this variable for a flight-only test.

During the handoff from startup to flight, OpenXR may report that no viewport has been marked for XR yet. Require `VR_PILOT ready tick=0` and subsequent frame evidence. A timeout or a missing completion marker fails the run. A slow compositor can take minutes for five simulated seconds.

Check `VR_PILOT diagnostics` against the selected runtime, eye targets, eye spacing and play area. The log records the projections, offsets, window focus and XR session state separately. Verify the recording at `VR_PROBE log=` by [exact replay](../../docs/FLIGHT-LOGGING.md). Inspect the [actual eyes and simulator output](../../docs/research/virtual-reality/headset-free.md#3-require-evidence-from-both-eyes) before claiming stereo coverage. The desktop mirror alone shows one eye. Preserve the logs and close only your own simulator and display.

On Monado 25.0.0, check shutdown separately. The pinned engine may call `xrEndSession` before the runtime reaches STOPPING and log `XR_ERROR_SESSION_NOT_STOPPING`, even for a minimal scene. The checked runner does not classify that line as a Godot error. Record the runtime error alongside the runner result and check the [session exit helper](#automate-the-poses-on-linux) when available. A completion marker alone cannot establish clean shutdown.

## Verify headset motion and flight timing

Run the [paired desktop and simulated flight](../../app/tests/test_vr_flight.gd) on the same checkout with the [headless commands](../../docs/research/virtual-reality/2026-12-29-pilot.md#repeat-the-headless-checks). Expect two identical `VR_FLIGHT numeric_sha256` values. Add `--require-text "$digest"` to the checked runner above, setting `digest` to that value. Check that both `VR=… backend=… ticks=1200` lines name the same `backend`, either `gdscript_reference` or `native`. This digest covers the tick, accepted input, state, continuous variables, auxiliary values and modes at all 1,200 ticks. Keep the recording for exact replay.

Set `OPENRC_VR_MOTION=1` for a moving simulator. Use the live Godot log for the following cues. Leave OpenRC in the foreground. Hold each pose until the next cue. These are absolute poses relative to the initial physical pose. Positive yaw turns left.

| `VR_PROBE` cue | Rightward displacement | Yaw |
| --- | ---: | ---: |
| `move=lean` | 20 cm | 0° |
| `move=away` | 20 cm | 130° |
| `move=return` | 0 | 0° |
| `tick=480` | 0 | 95° |
| `tick=720` | 0 | −30° |
| `tick=960` | 0 | −115° |

Each paused pose has a 60 s deadline. The [probe](../../app/tests/probe_vr_runtime.gd) checks the world-fixed menu, focus and held tick. In Stage it recenters from the lean and again on return. During flight, it requires the aircraft to be near the initial sight line, a head turn that puts it behind the pilot and a further turn to bring it near the center again. This geometric check cannot establish readability.

For a separate window test, set `OPENRC_VR_FOCUS=1`. At `request_window_focus=false`, switch to another window. At `request_window_focus=true`, return to OpenRC. The probe starts a second flight after the recorded restart. The focus switch must interrupt that running flight at a nonzero tick. An early Resume must fail, the entire checkpoint must remain frozen through recovery, and explicit Resume must advance the tick. Require `VR_PROBE focus_resumed`. Read the window flag and OpenXR state separately in `VR_PILOT focus`. A [headless session](../../app/tests/test_vr_session.gd) also tests interruption during flight and fresh control input. Increase the runner timeout if driving the simulator manually.

The [flight summary](../../app/tests/vr_flight_observations.gd) after `VR_PROBE flight` reports milliseconds and sample counts for process intervals, render CPU time, setup and cached positive GPU readings. The interval includes waits. The process-to-pre-draw, pre-to-post-draw and post-draw-to-process windows partition ordered samples. The first physics signal to process time overlaps the last window. GPU sample age and compositor outcomes are unknown. The first 6,000 polls are retained. Check `skipped_samples`, `backend_ok`, native ticks and the change in draw pipeline count before interpreting the numbers. These observations cannot qualify headset performance.

## Automate the poses on Linux

For the complete [Linux check](check_monado.py), use a private, imported source checkout on an [admitted GPU host](../../docs/tools/test-hosts.md). Use the same reduced settings, scratch startup configuration and pinned engine as above. The script creates a fresh profile and a private Xvfb display, runs Monado, drives the [six poses](monado_motion.py), switches windows after restart, checks shutdown and runs exact replay. It only switches windows on the Xvfb display it owns. Eye previews and raw logs stay in the printed `tmp/vr-check-*` directory.

This route targets x86-64 [Debian Monado 25.0.0](https://packages.debian.org/source/trixie/monado), its matching OpenXR runtime manifest, Vulkan, Xvfb, xauth and xdotool. The motion driver uses the Remote driver's native packet layout. Remote can open a network listener by default. The checker requires [socket_wrapper](https://manpages.debian.org/trixie/libsocket-wrapper/socket_wrapper.1.en.html) for a private Unix endpoint. It checks the transport before startup and verifies the service's sockets afterwards. Leave the system runtime and user profile unchanged.

For a clean application-initiated exit, build the [small native helper](session_exit.cpp) in this checkout. The [build script](build_exit.sh) reuses the Linux x86-64 archive from the [pinned godot-cpp build](../../research/rc-monster-truck/native/README.md#pinned-build-tools). It needs OpenXR headers from `libopenxr-dev`. Set `OPENXR_INCLUDE_DIR` to the directory containing `openxr/` for an unpacked SDK. The outputs in `app/native/vr_exit/` are ignored local development files. Only the VR quit path loads them. The desktop and ordinary experimental launches work without this helper.

```sh
bash tools/vr/build_exit.sh
export XR_RUNTIME_JSON=/absolute/path/to/openxr_monado.json
python3 tools/vr/check_monado.py --godot "$(app/get-godot.sh)" \
  --digest "${digest:?}" --backend "${backend:?}"
```

Use `--wrapper /absolute/path/to/libsocket_wrapper.so` for a nonstandard location. The `digest` and `backend` variables must match both [paired headless flights](#verify-headset-motion-and-flight-timing). The checker requires both eye markers, a successful exit request, a STOPPING event, an inactive session, and 1,201 exact replay rows. Inspect the two eye images and runtime warnings separately.

For a pacing investigation only, set `U_PACING_APP_LOG=debug` in the test shell. A separate run with `U_PACING_APP_USE_MIN_FRAME_PERIOD=1` asks this Monado version to use its minimum period. Record this override, cache state and the actual timing. Leave it unset for ordinary tests.

## Windows pilot launcher

**Highly experimental. Headset behavior is unverified.** Use [windows.ps1](windows.ps1) from a standard, non-elevated Windows x64 PowerShell session. This manual launcher defaults to Desktop. Without `-Launch` it only checks paths and binary headers. On a shared host follow [session admission](../../docs/tools/test-hosts.md#parallel-work-and-turns) before any launch. The launcher cannot reserve a desktop.

1. Use a private Windows export that includes the pilot route, or an [imported checkout](../../docs/TOOLS.md#developer-setup). Keep the package together. Replace the example paths below. Pick a new scratch directory for each test sequence. The launcher redirects the child's profile and temporary files there and disables product telemetry.
2. Start Meta XR Simulator with the Quest 3 profile and follow the [runtime checks](../../docs/research/virtual-reality/headset-free.md#2-establish-the-rendered-path-once). Use the absolute path of its installed manifest. Leave global activation alone.

```powershell
$trial = @{ Exe = 'F:\pilot\OpenRC Simulator.exe'; Scratch = 'F:\pilot-check-01' }
# For source, use this assignment instead after the pinned editor import.
# $trial = @{ Exe = $GodotWindows; Project = '.\app'; Scratch = 'F:\pilot-check-01' }
$meta = 'F:\Meta XR Simulator\meta_openxr_simulator.json'
.\tools\vr\windows.ps1 @trial -Mode Simulator -Manifest $meta
```

3. Check the reported manifest and DLL. Run Desktop first for a baseline and any transmitter calibration. Quit before starting the next process. Reuse the same scratch path for the [pilot flight and recovery](../../docs/plans/virtual-reality.md#try-the-pilot-station).

```powershell
.\tools\vr\windows.ps1 @trial -Mode Desktop -Launch
.\tools\vr\windows.ps1 @trial -Mode Simulator -Manifest $meta -Launch
```

Simulator sets `XR_RUNTIME_JSON` only for the child. To use the registered 64-bit OpenXR runtime, run `.\tools\vr\windows.ps1 @trial -Mode Active` and repeat with `-Launch` after checking the paths. Active and Desktop clear inherited runtime overrides for the child. Neither changes the registry. Check the actual runtime, eyes and focus in `VR_PILOT diagnostics` and verify flight readiness. Preflight alone cannot establish that the DLL loads or that stereo works.

**Recovery.** If XR fails, dismiss any startup dialog and exit the trial. Repeat the Desktop command. It skips runtime checks and passes no XR options. Keep the trial logs before removing your scratch folder. To check the launcher without a headset, run `.\tools\vr\test_windows.ps1` on Windows x64. It uses mock manifests and reads system binary headers without launching a process.

### Checked Windows simulator flight

Use the pinned Windows `*_console.exe` editor with a private imported source checkout, a new scratch directory and working x64 Python 3. Set `$digest` and `$backend` from both [headless flights](#verify-headset-motion-and-flight-timing) on that build. Use a private desktop where the checked runner admits the XR command. This mode needs the source scripts and cannot run on a packaged export.

```powershell
$check = @{
    Mode = 'Simulator'
    Manifest = $meta
    Exe = $GodotWindows
    Project = '.\app'
    Scratch = 'F:\pilot-check-02'
    Checked = $true
    Digest = $digest
    Backend = $backend
}
.\tools\vr\windows.ps1 @check
.\tools\vr\windows.ps1 @check -Launch
```

Pass `-Python` with a full path if the shell resolves a Windows Store alias. The checker uses the reduced scene, Dummy output and both eye captures. Leave `OPENRC_VR_MOTION` and `OPENRC_VR_FOCUS` unset for a stationary first run. Set them to `1` only when providing the corresponding movements and focus changes. Read `checks\vr-*\engine.log` and `report.json` under the scratch folder. The launcher rejects a different backend, tick count or digest, runtime errors and a failed shutdown request. An unavailable exit helper still needs separate shutdown review. Inspect the eyes and [replay the recording](../../docs/FLIGHT-LOGGING.md#export-inspect-and-replay) at the paths in the log.
