# Run a simulated OpenXR flight

Use this [X-PERC-9](../../docs/plans/virtual-reality.md) probe with a desktop OpenXR simulator, an isolated profile and **no radio selected**. It starts the real app on the runway, presses Start, records a [keyboard flight](../../app/tests/test_vr_flight.gd), pauses, restarts and requests a normal exit. It has no camera substitute. Use the [automated Linux check](#automate-the-poses-on-linux) or the [Windows launcher](#windows-pilot-launcher) for platform-specific setup.

## Automatic desktop companions

X-PERC-9.5 uses the [same executable](../../docs/decisions/delivery.md#qualify-exported-artifacts-separately-from-their-source-tree) for desktop and PC VR. Work on vehicles, fields, menus and common rendering in the ordinary game. The [Hangar](../../app/app_state/vr_hangar.gd) hosts the existing Home scene and applies headset input and presentation. Keep the [launcher settings](portable/override.cfg) and the [bridge](../../app/app_state/vr_exit.gd) specific to VR. No second export preset, catalogue or game branch is needed for a release.

**Rehearsal.** Dispatch [CI](../../.github/workflows/ci.yml) on the candidate branch with `vr_trial` enabled. This runs the desktop release checks and adds three read-only stages. Download the `vr-companions-<attempt>` artifact within seven days. A manual dispatch never publishes. For a quick local check, run the following from the repository root on Linux with Python 3 and Info-ZIP.

```sh
python3 -B -m unittest tools.vr.test_desktop_kit tools.vr.test_vr_publish tools.vr.test_portable_kit
```

1. The Linux ground vehicle and Windows kernel jobs [build the tracking helper](ci_bridge.py) from the same source revision using their pinned godot-cpp archives and verified SDK headers. The [export plugin](../../app/addons/build_info/export_plugin.gd) embeds the optional descriptor and digest. The normal ZIP has no XR helper library, startup override or VR shortcuts.
2. [Packaging](desktop_kit.py) verifies the same-run release manifest, checks the embedded commit, version, bridge pin and native receipt, and preserves every file under `OpenRC/` except the legal bundle at the root. It adds `VR-BUILD.json`, the guide, profile override and launchers. Windows also gets the hash-checked upstream simulator DLL, manifest and license. The launcher selects that runtime only in simulator mode. Every inherited file is rehashed after packaging.
3. Both OS runners verify the ZIP against the producing job's checksums, extract it, check the launcher and run the actual game headless with `--xr-mode off -- --vr-check` and `OPENRC_VR_HANGAR=1`. This checks the embedded scene, isolated profile, native package identity and bridge loading. The [six Home journeys](../../app/tests/test_vr_hangar.gd) run separately in the app suite. Repeat [rendered checks](#check-the-hangar-in-both-eyes) and [volunteer trials](../../docs/plans/virtual-reality.md#what-is-ready-for-volunteers) for tracking, inputs and comfort. Keep the legacy checker on its documented Pilot executable.

**Publication.** An official annotated `v*` push runs the same steps automatically. Once the desktop publisher and both VR checks succeed, the [VR publisher](publish.py) compares the original ZIP hashes with the published GitHub assets, then checks the draft's commit, notes and all three asset digests before making `xr-vX.Y.Z` a prerelease. Preview suffixes are preserved. The normal desktop release, installer and itch.io jobs do not wait for the VR package or publisher. There is no automatic replacement of an installed game.

**Recovery.** Inspect the first failed job. Check `vr_pin` and the bridge artifacts before retrying packaging. A missing pin in the exported executable requires a new export with the verified bridge. Never patch a published executable. Retry a transient publisher failure against the same tested pair. An identical completed release is verified without edits. An incomplete upload, different target or differing assets require inspection before any manual change. Keep the last usable VR release linked until both new downloads have been tried.

## Package the portable Hangar

Players need only [one ZIP for their platform](../../docs/plans/virtual-reality.md#what-is-ready-for-volunteers). The following steps reproduce **Hangar 04** with the historical Pilot 01 game. Use the automatic desktop companions for new versions.

Use a POSIX host with Python 3, Info-ZIP's `zipnote` and room for a staging copy and rewrite. Put the two game ZIPs and Windows simulator ZIP from [Pilot 01](https://github.com/bultodepapas/OpenRCsimulator/releases/tag/xr-pilot-01) in `tmp/vr-input` under their published names. Each platform reads its own game and builds the Hangar overlay from [the current checkout](hangar_kit.py). Use the exact release tag to reproduce an overlay. Only Windows reads the simulator. Create an empty output directory on a filesystem with hard links.

```sh
mkdir -p tmp/vr-output
python3 -B -m unittest tools.vr.test_portable_kit
python3 -B -m tools.vr.portable_kit windows --inputs tmp/vr-input --output-dir tmp/vr-output
python3 -B -m tools.vr.portable_kit linux --inputs tmp/vr-input --output-dir tmp/vr-output
(cd tmp/vr-output && sha256sum *.zip > SHA256SUMS.txt)
```

The [packager](portable_kit.py) works offline. It checks the pinned SHA-256 values, moves the game under `OpenRC/`, keeps the legal notices at the root and adds one launcher and a short guide. It verifies every file before creating the output path and refuses to replace an existing ZIP. Keep the Windows simulator local to the launched process. Publish as a separate experimental prerelease outside desktop updates.

Extract into a fresh folder. From there run `"Start OpenRC VR.cmd" check` in Windows Command Prompt or `sh start-vr.sh check` in a Linux terminal. These check the layout without launching. Test a second copy with a missing XR helper. The desktop option should still launch. With redirected streams on Linux, specify `desktop` or `headset` explicitly. Then try the interactive menu, desktop setup and the headset route separately. Record [which paths ran](../../docs/research/virtual-reality/2027-01-01-hangar.md#hangar-04) and distinguish simulated poses from physical devices.

## XR Hangar menu add-on

For overlay development only, extract the add-on beside the matching Pilot 01 executable. See [the Hangar guide](hangar/README-Hangar.txt) for controls. The [screen and station](../../app/app_state/vr_hangar.gd) share the Home application and its accepted game world. The default configuration keeps the Pilot action map. The optional `controllers/override.cfg` selects the two-hand map at engine startup for every shortcut in that copy. Keep an unmodified Pilot 01 installation for comparisons.

From an imported checkout, run the focused [menu journey](../../app/tests/test_vr_hangar.gd) through the checked runner. Use a private profile with the lake and scenery enabled. The test injects a simulated headset pose and controller values. It checks menu dispatch, launch, tick progress and holds. The Ugly Stik runway route injects keyboard events and requires accepted throttle, pitch and roll, an airborne crossing and a fixed station. Append `-- jensen-das-ugly-stik-60` to select just that model. The headless run cannot check OpenXR bindings or rendered images.

```sh
OPENRC_TELEMETRY_DISABLE=1 python3 -B tools/godot/run_checked.py --timeout 180 \
  --require-text 'VR_HANGAR checks passed' -- "$(app/get-godot.sh)" --headless \
  --path app --audio-driver Dummy --script res://tests/test_vr_hangar.gd
python3 -B -m unittest tools.vr.test_hangar_kit tools.vr.test_pilot_launchers
python3 -B -m tools.vr.hangar_kit tmp/OpenRC-XR-Hangar-04.zip
```

The [packager](hangar_kit.py) writes a new ZIP and prints its SHA-256. It bundles only the new scripts, scene, bindings, configuration, shortcuts and instructions. Check the ZIP next to the original executable with `VR Hangar.cmd check` or `./openrc-vr-hangar.sh check`. These commands check the files without launching. Run a headset trial before claiming rendered or controller support. Record each new result against the [Hangar baseline](../../docs/research/virtual-reality/2027-01-01-hangar.md).

### Check the Hangar in both eyes

Use the [Linux host and Monado prerequisites](#automate-the-poses-on-linux) and Pillow. Place the unmodified XR Pilot 01 Linux executable and its matching exit helper on the same filesystem as the checkout's `tmp/`. Use a private, admitted GPU session without input devices.

```sh
XR_RUNTIME_JSON=/absolute/path/to/openxr_monado.json \
python3 -B tools/vr/check_hangar.py --package /absolute/path/to/openrc-simulator-vr.x86_64
python3 -B -m unittest tools.vr.test_check_hangar
```

The [checker](check_hangar.py) hard-links the trusted binary and helper into a new private folder, builds and extracts the current add-on, then substitutes a [test entry scene](probe_hangar.gd) in that folder only. It uses the normal Hangar scene, private Monado Remote transport, isolated profile, Dummy audio and the checked runner. It enables scenery for the lake, disables optional ambience and requests low detail. No changes go into the executable.

Inspect `result.json`, the run report, both PNGs per stop and the runtime logs. Expect a single process, a focused stereo session, a held tick on Pause and `VR_HANGAR exit running=false`. Check the four panel edges against each eye's projection, including the 80% size. Inspect the device popup, aircraft and shore view manually. Late frames are possible during shader compilation and readback. This check measures neither frame pacing nor legibility through headset optics.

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

For independent tracking checks and a clean application-initiated exit, build the [native OpenXR bridge](session_exit.cpp) in this checkout. The [build script](build_exit.sh) reuses the Linux x86-64 archive from the [pinned godot-cpp build](../../research/rc-monster-truck/native/README.md#pinned-build-tools). It needs OpenXR headers from `libopenxr-dev`. Set `OPENXR_INCLUDE_DIR` to the directory containing `openxr/` for an unpacked SDK. The outputs in `app/native/vr_exit/` are ignored local development files. Only the VR pilot loads the bridge, when attaching to a live runtime. A manual run without a current bridge logs `tracking=engine_only`. It can miss position loss while rotation stays tracked.

```sh
bash tools/vr/build_exit.sh
export XR_RUNTIME_JSON=/absolute/path/to/openxr_monado.json
python3 tools/vr/check_monado.py --godot "$(app/get-godot.sh)" \
  --digest "${digest:?}" --backend "${backend:?}"
```

Use `--wrapper /absolute/path/to/libsocket_wrapper.so` for a nonstandard location. The `digest` and `backend` variables must match both [paired headless flights](#verify-headset-motion-and-flight-timing). The checker requires a fully tracked location at tick zero (`flags=15`), both eyes at rest and during the lean, a successful exit request, a STOPPING event, an inactive session and 1,201 exact replay rows.

Compare `vr-<pid>-<view>.png` with `lean-<pid>-<view>.png` for each eye. A 20 cm right lean should shift the near panel to the left against the distant field before recenter. Check that the panel still has the expected left-to-right disparity. The Linux source check enables `OPENRC_VR_CAPTURE_LEAN=1` for the second pair. Inspect runtime warnings separately.

### Match a separate VR edition

On Linux, use the trusted Windows VR executable and a private, imported copy of its source. Include the repository's top-level `assets/aircraft/` authoring files. Use the same backend in both runs. Keep the private copy outside Git, with its own writable project and preset files and no `override.cfg` or `project.binary`. Skip the manual startup override above.

```sh
python3 -m tools.vr.flight_match --godot "$(app/get-godot.sh)" \
  --pack "/path/to/OpenRC Simulator VR.exe" --source "/path/to/private/source"
```

The [checker](flight_match.py) uses the pinned Linux editor's [`--main-pack` and `--script` options](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html) to read the embedded game data. The [external test](check_edition_pack.gd) checks the VR settings, launch modes and profile before flying the paired takeoff. The checker repeats the pair with the [VR preset](windows_edition.py) in the private copy, [records the VR leg](record_edition.gd), restores the desktop files and verifies exact source replay. Keep the printed backend, digest and evidence directory. Check the build inventory separately. Equal flight data alone cannot identify a build.

For a VR debug build that retains the solver scripts, append `--replay-pack`. This starts the packed game through its own headless reader and compares all 1,201 rows with the source replay. The older `21e06d534f60` build supports the default check only.

To repeat the executable step on a Windows test host, record on Windows with the same solver and backend. Use fresh output paths. A [Linux recording diverged at tick 2](../../docs/research/virtual-reality/2026-12-29-interactive.md#executable-replay) even though the solver hashes agreed. From the folder containing the trusted executable, run

```powershell
$env:OPENRC_TELEMETRY_DISABLE = '1'
& '.\OpenRC Simulator VR.exe' --headless --audio-driver Dummy --xr-mode off -- `
  --quick-flight --flight-log-cli --log=D:\OpenRC\scratch\trial\flight.orfl `
  --csv=D:\OpenRC\scratch\trial\flight.csv --report=D:\OpenRC\scratch\trial\replay.json --replay
```

Require `FLIGHT_LOG_CLI_HOST verdict=pass`, exact mode, unchanged solver and backend, and a matching recording digest. The [managed Windows job](#managed-windows-simulator) also compares the CSV bytes. This step runs the recorded inputs through the packaged solver without starting OpenXR. Use a separate cold launch to check the headset path.

### Render the Windows game data on Linux

Use a trusted VR debug executable with the embedded replay reader. Set up [Monado and the Linux exit helper](#automate-the-poses-on-linux) on a private graphics host. The [external probe](probe_edition_pack.gd) uses the tests and Linux helper from this checkout. The game loads its own field, shaders, scripts and project settings from the pack. This check needs no project import, source overlay or Windows runtime.

```sh
python3 tools/vr/check_monado.py --godot "$(app/get-godot.sh)" \
  --pack "/path/to/OpenRC Simulator VR.exe" --expect-space stage --backend gdscript_reference
```

Match the `pack` entry in `inputs.json` with the trusted executable hash. The checker also records the external probe and Linux helper hashes. The checker first runs desktop and simulated VR takeoffs in the Linux editor. Supply `--digest` to require an existing Linux baseline too. It compares the rendered flight with the paired result, then calls the embedded reader with XR off to replay the new recording. [Measure both saved pairs](#measure-a-saved-stereo-pair) with `--lean` in the printed evidence folder. Use the [Windows cold check](#check-an-existing-windows-pilot-build) for direct launch on Windows.

To check the source independently or test an older edition without the embedded reader, use the private imported copy and the Linux backend and digest from [the source comparison](#match-a-separate-vr-edition).

```sh
python3 tools/vr/check_monado.py --edition --godot "$(app/get-godot.sh)" \
  --expect-space stage --backend "${backend:?}" --digest "${digest:?}"
```

### Measure the aircraft at 50, 100 and 200 m

Append `--visibility` to the [Linux pack command](#render-the-windows-game-data-on-linux). Use the stock Ugly Stik and the default pilot station. The [probe](probe_edition_pack.gd) hides the menu at paused tick zero and places eight additional stock visuals relative to the initial head pose. It uses the [synthetic visibility method](../../research/performance/visibility_capture.gd) and the production render transforms. Two rows at 10° and 1° elevation show level crossings to the left and right and approaches banked 30° each way. Each distance is the straight line from head centre to the model's centre of gravity. The probe removes the visuals and restores the menu before the normal motion, flight and replay checks.

Run the [offline checker](check_visibility.py) with Pillow from the repository root. Keep the session log and profile together.

```sh
python3 -m tools.vr.check_visibility /path/to/vr-check-XXXXXXXX
```

The checker verifies the menu and lean captures, then projects the eight centres into both eyes at each distance. Each of the 48 measurements gives a bounding box width and height and a count of pixels that differ from the empty field by at least 8 levels in any 8-bit RGB channel. The threshold applies to the [pre-distortion preview](../../app/tests/vr_eye_capture.gd). The second empty view must agree with the first below that threshold in every measurement window. The box must contain the projected centre within two pixels. Inspect any missing, displaced or clipped mask, repeated image or changing background before comparing results.

Use this check to compare rendered size under identical conditions. A visible pixel difference cannot establish that a pilot can recognise direction or bank. Keep the [moving and physical pilot tests](../../docs/plans/virtual-reality.md#93--first-real-pilot-trial) separate.

### Compare a moving aircraft with desktop auto-zoom

Append `--moving` to the [Linux pack command](#render-the-windows-game-data-on-linux) in a fresh run. Choose either this option or `--visibility`. Keep the checked flight, replay and profile together. From the repository root, use Python with Pillow to [verify the captures](check_moving.py) and write a new local report directory.

```sh
python3 -m tools.vr.check_moving /path/to/vr-check-XXXXXXXX --report /path/to/new-comparison
```

Open `index.html` in that directory. Play, pause, step or scrub through a two-second loop. **Hide moving aircraft** shows the field with just the parked aircraft. Keep all PNG files with the page. The CSV contains the per-frame measurements and the JSON includes the crop hashes. Omit `--report` to print a summary only.

The [probe](probe_edition_pack.gd) samples the [CAM-22 roll](../../app/tests/capture_stik_visibility.gd) at 30 Hz for 60 poses. One stock Ugly Stik crosses a 100 m arc from 3° to 15° right of the head at 2.3° elevation. The desktop [pilot rig](../../app/render/camera/camera_rig.gd) tracks its centre with constant auto-zoom in a 1920 × 1080 viewport. Both headset views stay fixed. The cameras share one paused field and colour conversion. The probe takes each reading at the same model transform, checks the flight checkpoint, then runs the normal takeoff and replay. Allow extra time for readback.

Each crop preserves 320 × 192 source pixels. The checker measures the [same difference threshold](#measure-the-aircraft-at-50-100-and-200-m) in a 64 × 64 window around each projected centre. Desktop gets a fresh background at every angle. The fixed stereo views get controls before and after the roll. A missing or displaced target, unstable stereo background or repeated target frame stops the comparison. The reported pixel counts describe a synthetic inspection sequence. Human recognition and headset timing need independent trials.

### Compare factory paint with Honeybee

Use `--moving --compare-honeybee` with the [Linux pack command](#render-the-windows-game-data-on-linux). Run the [same offline checker](#compare-a-moving-aircraft-with-desktop-auto-zoom) with `--report` after the flight. Open `index.html` to compare the two finishes at each pose. **4× centred detail** follows the projected centre in the report only. Turn it off to inspect the actual motion in each crop.

The [probe](probe_edition_pack.gd) builds two inspection models through the normal aircraft builder. It checks their paint IDs and shared manifest, records the skin quality tier and alternates them at each transform. Both use the same desktop and stereo controls. The [Honeybee finish](../skins/recipes.md#ugly-stik-honeybee-us-v22) changes the covering and material properties. The comparison tests that entire finish. It leaves the parked aircraft, player settings and normal VR launch alone.

The JSON and CSV give 360 measurements across both paints, three views and 60 poses. The checker rejects missing or repeated images and changes outside the measurement window. The report counts pixels with an absolute difference of at least 8 levels in any RGB channel and repeats the count at the [stricter 64-level threshold](../../research/performance/README.md#1080p-stik-roll). Read the paired totals per view. A change in pixel counts alone cannot justify a new default paint.

### Check the VR spotting inset

In the current VR edition, choose **Spotting inset** from the VR start or pause panel and press Enter. Select **Start flight** or **Resume**. The screen sits below and to the right of the initial forward direction. It stays at the pilot station while the head moves. Pause to turn it off. The choice lasts only for this flight session. The screen hides automatically if the aircraft approaches it in either eye and returns after both eyes clear it. The older `713cfb3c4b15` screen stays visible throughout flight and may block the aircraft. The `03f8cf75ff3d` build predates this menu option.

Run [test_vr_session.gd](../../app/tests/test_vr_session.gd) for the actual focus chain and [test_vr_spotter.gd](../../app/tests/test_vr_spotter.gd) for the matched 1,200-tick flight with the inset open. Both are [checked scripts](../../docs/tools/shared.md#one-godot-script). For rendered evidence, add `--spotter` to the [Linux pack command](#render-the-windows-game-data-on-linux) and include [vr_spotter.gd](../../app/render/camera/vr_spotter.gd) and [magnifier.gd](../../app/render/camera/magnifier.gd) in the test checkout. The external probe loads these two files alongside the pinned game data. This permits a controlled comparison before a new executable is built.

```sh
python3 -m tools.vr.check_spotter /path/to/vr-check-XXXXXXXX --report /path/to/new-spotter-report
```

Open `orientation.html` first. The 24 randomised questions mix six bank angles, two eyes and two views. Select **Upright**, **Inverted** or **Unsure**. The results separate the field from the inset and offer a CSV download. Each 128 × 128 crop keeps the original pixels. The centred crops remove the need to locate the aircraft or switch views.

Open `index.html` for all eight angles, including the two vertical poses excluded from scoring. Toggle the inset to compare the same pose. Each eye links to its full capture. The checker compares the aircraft with an empty field and the inset with an empty screen. It requires a larger image in each inset and checks the original aircraft region with the [same pixel threshold](#measure-wing-and-tail-silhouettes). A human still needs to judge recognition and comfort.

#### Check a turn and a close pass

The [original screen can hide the aircraft](../../docs/research/virtual-reality/2026-12-29-interactive.md#turn-and-close-pass-with-the-packaged-inset). The [current inset](../../app/render/camera/vr_spotter.gd) checks the aircraft bounds from both eyes. It hides at a 15 mm margin around the physical screen and returns only after both eyes clear a 60 mm margin. These are experimental settings. The camera and station stay fixed.

For a build **with the inset included**, use `--spotter-pass` instead of `--spotter` in the [Linux pack command](#render-the-windows-game-data-on-linux). It uses the packed start menu and display code. The head stays still while the probe moves a stock visual model through 13 poses on a banked turn and 21 along a close pass. Each path runs with the inset off and on. The simulation stays at tick zero. After the captures the probe checks the inset during the live 1,200-tick flight and at pause.

```sh
python3 -m tools.vr.check_spotter_pass /path/to/vr-check-XXXXXXXX > pass.json
```

Only pass `--legacy` for historical captures that lack all visibility markers. For each eye, `covered_px` counts the detected aircraft pixels that would fall behind an always-visible screen. `blocked_px` counts those actually obstructed with the recorded `shown` state. The checker requires zero obstruction, a visible screen throughout the turn and one continuous hidden interval inside the close pass. While hidden, draw calls must match the off control, and both the aircraft region and the former screen region must match within the eight-level image threshold. The [headless test](../../app/tests/test_vr_spotter.gd) also alternates positions near both edges to detect repeated switching.

Read `first_overlap`, `last_overlap` and `first_clear` as zero-based sample indices within the close pass, separately for each eye. The checker projects the actual screen corners over the unaided aircraft mask. It allows two pixels at the screen edge when checking for unexpected changes. The pass is a visibility stress test at 8 m forward depth, 1.45 m below the eye. It establishes no safe flying distance or pilot response time. Compare draw calls and primitives before capture. Use an [exclusive benchmark turn](../../docs/tools/test-hosts.md#benchmark-turns) for frame timing.

#### Measure spotting inset frame intervals

Use an [exclusive host](../../docs/tools/test-hosts.md#benchmark-turns) with the packed VR game. On Linux, replace `--spotter-pass` with `--time-spotter` and include [spotter_timing.py](spotter_timing.py) in the test checkout. Read `timing.json` in the new run directory. On Windows use the [managed simulator](#managed-windows-simulator).

The editor holds the head still with the simulation paused. Six blocks run in order from off to visible to hidden, then back in reverse. The off and visible blocks use the same aircraft pose. The hidden blocks put the aircraft across the screen. Each block discards 30 frames and records 90 intervals between consecutive post-draw callbacks without capturing images.

The summary reports the median and 95th percentile in microseconds across 180 intervals per state, plus draw calls and primitives from each block. The engine log retains the individual intervals. They include simulator pacing and CPU work. They cannot isolate GPU cost or establish headset refresh or comfort.

### Measure wing and tail silhouettes

Append `--moving --silhouette` to the [Linux pack command](#render-the-windows-game-data-on-linux). Leave the factory paint and original anti-aliasing active. After the run, use the [moving checker](#compare-a-moving-aircraft-with-desktop-auto-zoom) with `--report`. Open `index.html` and switch between the intact aircraft, **Without wings** and **Without tail surfaces**. The maps show the same pose at 5× magnification. The 4× inspection button only affects the source images.

At each pose the [external probe](probe_edition_pack.gd) draws three copies in turn, using the same model manifest and transform. One copy hides both wing frames, including ailerons. Another hides the horizontal stabiliser, elevator hinge, fin, ventral fin and rudder hinge. The fuselage and tail skid remain. The parked aircraft and the flight state stay untouched.

The [checker](check_moving.py) uses the same difference threshold of 8 levels in any 8-bit RGB channel for three comparisons within a 64 × 64 window. For each part, `changed_px` counts differences between the intact and omitted views. Of those pixels, `silhouette_px` counts only those where the intact image differs from the background and the omitted image matches it below the threshold. This excludes changes that reveal another aircraft surface. A zero is a valid observation at a particular angle. The checker rejects a group that never changes the image anywhere in a camera’s roll. The camera summaries give the minimum, median and maximum silhouette counts and the number of poses with zero or one pixel.

To isolate multisample anti-aliasing, repeat the silhouette run with the same pack and add `--msaa 2`, `--msaa 4` or `--msaa 8`. Use a different report directory. The override applies to both cameras during inspection. The [capture helper](../../app/tests/vr_eye_capture.gd) checks the colour buffer sample count on every readback, including the initial menu and the lean after restoration. Compare the same frames, cameras and backgrounds. A difference in image coverage alone says nothing about frame pacing or pilot recognition.

Pass both raw capture directories to the checker to count poses with more, equal or fewer silhouette pixels for each part and camera. It verifies both runs and requires matching input hashes, XR diagnostics, model manifest and camera logs. The paired counts are also saved in `measurements.json`. Keep the `default/` subdirectory with the report. Use **View 4× MSAA** to inspect the original images and **View MSAA trial** to return. The viewer remembers the pose, hidden parts and magnification.

```sh
python3 -m tools.vr.check_moving /path/to/msaa-run --baseline /path/to/default-run --report /path/to/new-msaa-comparison
```

#### Compare the same roll on Windows

Use the [development cross-export](#check-an-existing-windows-pilot-build) with both `"compare_replay": true` and `"compare_msaa": true` in the development record. Include the external GDScript files listed in [windows_silhouette.py](windows_silhouette.py) at their repository paths. The editor loads the pinned pack and exit DLL. It captures the default 4× run and an 8× trial in separate profiles during one exclusive Windows job. The OpenXR Simulator uses its Quest 3 profile at 1,344 × 1,512 pixels per eye. Each crop follows the optical centre of its own eye. The two runs must match each other on Windows. Compare other runtimes separately.

Require `evidence.silhouette` in the passing verdict and confirmed cleanup. To inspect the result offline, preserve the two capture directories with their original names, profiles, logs and `inputs.json` files. From the collected `vr-cold` directory, use `roll-8x` as the MSAA run and `roll-default` as the baseline in the command above. The short cold launch remains a separate check at 640 × 704 per eye.

#### Practise upright and inverted recognition

Start with a freshly generated silhouette report. Open one of these pages directly before studying the full roll. Keep browser zoom and window size fixed.

- **Moving clips** (`motion.html`). Select **Play clip** and watch the centre for a third of a second. After the image clears, judge the **last pose**. Each camera contributes six consecutive ten-frame segments of the roll. The 128 × 128 window stays fixed around the fifth frame’s projected centre, preserving movement within each clip. The page asks for a retry if playback skips a pose or the page loses focus before the answer.
- **Stills** (`orientation.html`). Select **Show aircraft**. The centred image stays visible while you answer. Each camera contributes the same six poses, at level and inverted flight and 6° to either side.

Choose **Upright**, **Inverted** or **Unsure**. Both pages shuffle 18 questions and hide camera labels and answers until the end. Select **Review your answers** to check individual poses. Use **Save answers and times** before leaving to keep a local CSV. Nothing is uploaded.

The CSV records the image used for scoring and the time from showing the answer buttons to the response. For clips it also records the first image, elapsed playback time and interruptions. Keep retries separate when comparing results. Each source pixel uses one CSS pixel. Desktop zoom and repeated scenery can give clues. Use these exercises for screen practice only. Browser timing cannot establish headset pacing or pilot reaction time.

### Measure a saved stereo pair

Use Python with Pillow for the [offline checker](check_stereo.py) and the managed Windows worker. Keep the source probe's log and `profile` together. The Linux example requires the second pair during the lean. The Windows example checks the initial pair.

```sh
python3 tools/vr/check_stereo.py /path/to/vr-check-1234 --lean
python3 tools/vr/check_stereo.py /path/to/vr-simulator
python3 tools/vr/check_stereo.py /path/to/vr-cold/cold --cold
```

Each result lists the two panel edges in pixels for the left eye, then the right eye. The checker splits the image at the projected panel centre for each eye. In a strongly asymmetric view both edges can lie on the same side of the texture midpoint. It [locates the edges independently](../../docs/research/virtual-reality/2026-12-29-tracking.md#stereo-during-a-20-cm-lean) and requires less than two pixels of error against each eye's own projection and offset. It assumes the stock 1.38 m wide panel at 1.65 m, facing forward. Inspect the background, text and compositor separately.

For a Windows debug export use `--cold` on the attempt's `cold/` directory. Keep `checks/` and the original `OpenRC Simulator VR/simulator/screenshot*` files together. The checker measures the forward panel before and after Recenter, then checks that the turn produced a later frame in the same session with two distinct, nonblank eyes and a change in each eye. The flight check separately verifies the direction of the head movement. Offline analysis also accepts older recordings under `simulator/` with only one forward view.

Managed Windows trials measure the images after shutdown. The source check records `stereo.vr`. The export check matches the three ordered frame numbers and bitmap hashes to the live capture records and saves `export.stereo` with `arrival`, `pilot` and `both_eyes_changed`. A missing or incorrect image fails the trial. The [pilot packager](pilot_kit.py) requires both sets of measurements from the same full simulator job.

### Check standing and seated reference spaces

Use the same private source checkout for both runs. Under `[xr]` in its scratch `app/override.cfg`, keep `openxr/startup_alert=false`. Choose the [reference space setting](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/openxr_api.cpp#L3351-L3365) before launching each process. Append the matching option to the checker command above.

| Setting | Checker option | Expected result |
| --- | --- | --- |
| `openxr/reference_space=1` | `--expect-space stage` | Stage, reported play area 4. Recenter from the lean and again on return. |
| `openxr/reference_space=0` | `--expect-space local` | Local, reported play area 2. The application leaves recentering to the runtime. |

The option checks the reported space and cannot force a runtime to support it. In both modes the source probe must observe lean, turn and return. Compare the accepted flight digest with the paired runs on the same backend. Require 1,200 actual native ticks when using `--backend native`.

### Simulate position loss with rotation intact

Repeat the same source check with the [test layer](test_position_layer.cpp). Use the OpenXR SDK headers including `openxr_loader_negotiation.h`. Inside the admitted scratch checkout, run

```sh
mkdir -p tmp
g++ -std=c++17 -O2 -Wall -Wextra -fPIC -shared -fvisibility=hidden -Wl,-z,defs \
  -I"${OPENXR_INCLUDE_DIR:-/usr/include}" tools/vr/test_position_layer.cpp -o tmp/position-test.so
python3 tools/vr/check_monado.py --godot "$(app/get-godot.sh)" \
  --digest "${digest:?}" --backend "${backend:?}" --position-layer "$PWD/tmp/position-test.so"
```

The checker enables an [explicit API layer](https://registry.khronos.org/OpenXR/specs/1.1/loader.html) only for the probe. Keep it out of packages. After restart and focus recovery, the probe makes position inferred (`I`, flags 7), then unavailable (`L`, flags 5), with a return to 15 between trials. Both cases must keep Godot's tracking confidence high, freeze the entire flight checkpoint, block an early Resume and stay paused on recovery. Require a later tick only after explicit Resume. Run once without the layer as a control. See the [recorded trials](../../docs/research/virtual-reality/2026-12-29-tracking.md).

For a pacing investigation only, set `U_PACING_APP_LOG=debug` in the test shell. A separate run with `U_PACING_APP_USE_MIN_FRAME_PERIOD=1` asks this Monado version to use its minimum period. Record this override, cache state and the actual timing. Leave it unset for ordinary tests.

## Private desktop exports

Use an isolated import and the stock x86-64 **debug** templates from the [pinned archive](../../app/get-templates.sh). Keep telemetry disabled. These unsigned builds can fall back to reference physics. Check `VR_PILOT diagnostics` for the actual backend, renderer, runtime, `template` and `debug` flags. A cold launch starts the exported executable in a fresh profile without an editor, project path or test script.

For Linux, build [the exit helper](build_exit.sh) before exporting. Set `OPENRC_VR_PACKAGE_EXIT=1` only on the debug export process. For example, inside an admitted Linux build with the [build identity](../../app/addons/build_info/export_plugin.gd) supplied, set an absolute path to a new output folder and run

```sh
mkdir -p "$out"
OPENRC_TELEMETRY_DISABLE=1 OPENRC_VR_PACKAGE_EXIT=1 OPENRC_BUILD_DIRTY=1 \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --export-debug Linux "$out/openrc-simulator.x86_64"
```

Keep the executable and its matching library together. The [export plugin](../../app/addons/build_info/export_plugin.gd) puts the descriptor, license and library digest in the pack. It leaves the extension off the automatic load list. The [pilot](../../app/app_state/vr_exit.gd) checks the library beside the executable when it attaches to OpenXR. A missing or different file leaves tracking and teardown to Godot. Require `location tick=0 flags=15` at startup and `request_exit result=0` followed by `exit stopping_seen=true running=false` on exit. This option has no effect on release presets.

Launch the Linux package with the same private runtime as the source test, using `--xr-mode on --rendering-method mobile --rendering-driver vulkan -- --vr-pilot`. For a desktop recovery check, clear the per-process runtime override and start the same executable with no arguments.

To repeat the cold check with the [Linux simulator setup](#automate-the-poses-on-linux), give the checker the extracted executable and expected backend. It starts a fresh profile, private Xvfb display and Monado instance. It checks the window owner before sending any key, waits for delivered frames, and tests Start, Pause at a nonzero tick, Restart and Quit.

```sh
python3 tools/vr/check_monado.py --package "$out/openrc-simulator.x86_64" --backend gdscript_reference
```

This menu check uses the reduced scene. Keep the source test for matched input, motion, eye readback, focus recovery and exact replay.

## Build the Linux pilot ZIP

Use a [free Linux x86-64 GPU host](../../docs/tools/test-hosts.md) with the [private Monado setup](#automate-the-poses-on-linux), Pillow and the [pinned editor](../../app/get-godot.sh). Keep the source, temporary user profile and output isolated from personal data. From a clean checkout, run `python3 -B -m tools.vr.pilot_source --linux --stage /absolute/new/source /absolute/new/identity`. This receipt binds the Linux bridge builder. The Windows receipt is different.

Use fresh directories outside the repository. The optional `--stage` reads the tracked `app/`, `assets/aircraft/` and `tools/` trees directly from the frozen commit and checks the receipt. This avoids the line ending conversions applied by `git archive` and some checkouts. The staging directory has no Git metadata, imports, overrides or native outputs. Supply the [bridge build inputs](build_exit.sh) and the three [dependency notices](#build-the-windows-pilot-zip). Place the verified stock `linux_debug.x86_64` template in `$XDG_DATA_HOME/godot/export_templates/4.8.beta2/` in the scratch profile. Set `XR_RUNTIME_JSON` to the private Monado manifest. From that staging root run

```sh
OPENRC_TELEMETRY_DISABLE=1 python3 -B -m tools.vr.linux_pilot \
  --godot "$OPENRC_GODOT" --identity /absolute/new/identity \
  --notices /absolute/notices /absolute/new/OpenRC-VR-linux-x86_64.zip
```

Use `--wrapper PATH` for an unpacked libsocket_wrapper. Keep the printed logs, binary hashes and ZIP hash. The [builder](linux_pilot.py) checks the sources around import and export, the packaged bridge, the paired flight, exact replay through both the editor-loaded pack and the Linux executable, stereo geometry before and after a lean, window recovery and a cold launch. The cold check uses `--package PATH --edition` with no XR, renderer or flight overrides. It presses End to retrieve the menu, starts, pauses, restarts and quits. The plain `--package` check remains for older desktop debug exports that require explicit XR flags.

From an extracted ZIP, use the [Linux guide](pilot/README-Linux.txt). Check executable permissions, then run `./openrc-vr.sh check`. Setup uses the separate VR profile. A logged flight keeps the user's runtime selection and writes a new private trial folder. The pilot card reports the build commit and platform when available. It includes [runtime-reported headset refresh](https://docs.godotengine.org/en/4.8/classes/class_openxrinterface.html#class-openxrinterface-property-display-refresh-rate) at readiness only. Unknown refresh stays unknown. This cannot measure compositor misses.

## Managed Windows simulator

On DEVIL use the exclusive [queue](../testqueue/README.md#parallel-and-exclusive-admission) and the [fixed Windows flight](windows_simulator.py). It uses the open source [OpenXR Simulator 1.7.1](https://github.com/elliotttate/OpenXR-Simulator/releases/tag/v1.7.1). Treat this as a separate runtime from Meta XR Simulator. The editor test drives the [six poses](#verify-headset-motion-and-flight-timing) through the simulator's private `head_pose_command.json` with its Quest 3 profile, 64 mm eye separation and reduced render targets. It never activates a system runtime.

Check that the queue worker's Python can run `python -c "from PIL import Image, ImageChops"` before reserving the desktop. The worker reads the following inputs from `D:\OpenRC\tools\vr`. Use the [configured bulk drive](../../docs/TOOLS.md#scratch-and-caches) for the queue attempt. Keep the staging directory separate from the project.

| Input | Source |
| --- | --- |
| `OpenXR-Simulator-v1.7.1-windows.zip` | Use the [published SHA-256](https://github.com/elliotttate/OpenXR-Simulator/releases/expanded_assets/v1.7.1). The attempt extracts the runtime DLL, manifest and license only. |
| `exit\openxr\openxr.h` and `exit\openxr\openxr_platform_defines.h` | [Khronos OpenXR SDK 1.1.53](https://github.com/KhronosGroup/OpenXR-SDK/tree/release-1.1.53/include/openxr). Keep the license. The [Windows helper build](windows_exit.py) checks both headers and reuses the installed MinGW and godot-cpp archive under `D:\OpenRC\nk-toolchain`. |
| `templates\windows_debug_x86_64.exe` and `templates\windows_debug_x86_64_console.exe` | Extract both from the verified Godot archive. The [debug exporter](windows_export.py) verifies both hashes before using a private template folder. |

From the staged checkout, run the following in a fresh PowerShell session. Use the installed Python 3 path if `python` resolves to the Store alias.

```powershell
$env:OPENRC_TEST_PART = 'vr-simulator'
python tools/testqueue/entry.py suite
```

The queue owns the rendered session. An elevated worker launches OpenXR children with the [standard user helper](../graphics/raytracing/standard_editor.py). Look under the attempt's `vr-simulator` directory for the checked logs, eye PNGs, recording, replay and cold launch report. The source check requires matching 1,200-tick desktop, simulated and rendered flights, a turn away and reacquisition, both eyes, restart, 1,201 exact replay rows on the same backend and clean shutdown. The full job then runs the same recording through the Windows executable. Check `export-replay/` alongside `replay/`. A different recording hash, solver, backend or CSV blocks the cold launch and the pilot ZIP.

For a source change on a machine with limited space, set `OPENRC_TEST_PART` to `vr-source` instead. This uses the same flight and exact replay, writes to `vr-source/` and stops before export. It needs no export templates. Retain the source manifest and both eye PNGs. Run [the stereo check](check_stereo.py) on that directory.

If startup stalls, inspect the worker's tick-zero message and `motion.log` for the source run or `cold/bridge.jsonl` for the export. With `session=5 window=false`, OpenXR has focus but the game window does not. The [simulator can activate its preview](https://github.com/elliotttate/OpenXR-Simulator/blob/v1.7.1/src/runtime.cpp#L5662-L5688). For this hold alone, the [managed check](windows_focus.py) can make one [Windows foreground request](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setforegroundwindow) at startup. It checks the private bridge owner and requires the foreground preview and visible game window to belong to that same process. A request can fail. The probe still waits for real focus and readiness before sending a pose or menu input.

If the hold remains, select the OpenRC game window on the admitted desktop. After timeout, keep the failed receipt and start a new managed attempt. The automated handoff is absent from the pilot launchers and never runs during flight.

The [cold check](windows_cold.py) starts the VR executable with a fresh profile, dummy audio and a 1920×1080 window. It supplies no renderer, XR or flight flags. The exported defaults must select the pilot station. A private, authenticated loopback bridge sends mouse and keyboard events only to the game. At tick zero it measures the panel 1.65 m ahead of the pilot, selects Recenter with Down and Enter, then moves back to Start with Up. An initial error above 2 cm fails the check even if Recenter restores the panel. Inspect `cold/OpenRC Simulator VR/simulator/screenshot.{arrival,pilot,turn}.bmp` for the first placement, recovery and turn. These submitted images complement the source probe's eye readbacks.

After at least 24 ticks of flight, the cold test requests [visible without XR focus](https://registry.khronos.org/OpenXR/specs/1.1/man/html/XrSessionState.html) with the desktop still focused. The tick must stay fixed through a premature Enter and focus recovery. A fresh Enter must advance the flight before a final pause and Quit. The Linux test separately exercises window focus and position loss.

### Check an existing Windows pilot build

Use `vr-cold` for a private debug export built on another host. It checks the exact executable and companion files with a fresh profile. By default it skips the 1,200-tick comparison and replay. Use the [full simulator job](#managed-windows-simulator) for independent source import, export and managed ZIP packaging.

1. Verify the private archive against its independently recorded SHA-256. Use the original trusted [source receipt](pilot_source.py). Check that `BUILD.json` matches the receipt's commit and `inputs_sha256` (called `game_inputs_sha256` in the archive).
2. In the private staging checkout, put the trusted receipt at `tools/vr/pilot-source.json`. Save just the `OpenRC Simulator VR.exe`, `openrc_vr_exit.dll` and `LICENSE.godot-cpp.md` entries from the `sha256` object of `BUILD.json` as a JSON object in `tools/vr/pilot-binaries.json`. Include both files in the queue snapshot. Keep the original receipt separate.
3. Put only those three files in `D:\OpenRC\tools\vr\kits\<exe-sha256>\`, using the lowercase executable digest as the folder name. Keep them unchanged until the queue finishes. No links, launcher, override or profile belongs there. Use the same pinned simulator archive as the full job.
4. In a fresh Windows shell in the staging checkout, run the following.

```powershell
$env:OPENRC_TEST_PART = 'vr-cold'
python tools/testqueue/entry.py suite
```

The [validator](windows_candidate.py) checks the hashes, x64 binaries, embedded game identity, DLL pin and license before and after the trial. Look for `partition=vr-cold` in the verdict and `vr-cold/cold/` in the attempt. Require a complete pass, confirmed cleanup and the three stereo captures. Keep this result separate from physical headset testing.

#### Simulate several headset profiles

For the public pilot 01 add-on, follow [Switch simulated headsets on Windows](../../docs/plans/virtual-reality.md#switch-simulated-headsets-on-windows). The managed test below also checks the actual projections and eye separation reported by the runtime.

To repeat the cold test with additional simulated optics, add `tools/vr/pilot-profiles.json` to the private `vr-cold` snapshot. Use the following JSON array or a nonempty subset without duplicates.

```json
["quest2", "index", "pico4", "psvr2"]
```

The default Quest 3 run always comes first. Each additional run uses the same executable, a fresh profile and the same 640 × 704 pixels per eye. Inspect `evidence.profiles` for measured horizontal angles and eye separation. The test checks both projections against the [simulator's profile table](https://github.com/elliotttate/OpenXR-Simulator/blob/v1.7.1/src/ui_enhancements.h#L245-L265), so a fallback to its default optics fails. This tests the panel, motion and focus paths under different projections. It cannot establish runtime, transport or hardware compatibility.

For a **development cross-export**, use the same three independently verified pins and kit layout. Replace the clean pilot receipt with the exact source inventory `tools/vr/edition.json` and a `tools/vr/vr-development.json` record. Set `format` to `openrc-vr-development-v1`, `snapshot_sha256` to the lowercase SHA-256 of the inventory bytes, and `sha256` to the same three entries as `pilot-binaries.json`. The executable must identify itself as a dirty VR build. The validator rejects mixed receipts. The verdict records `development` and cannot authorize pilot packaging.

For a private build that retains the raw solver scripts, optionally add `"compare_replay": true` to the development record. Stage [record_edition.gd](record_edition.gd) and [test_vr_flight.gd](../../app/tests/test_vr_flight.gd) at their repository paths. The Windows editor loads the executable's embedded data with `--main-pack`, checks matching desktop and simulated VR takeoffs and records one flight. The editor and executable must replay all 1,201 rows with the same solver and identical CSV bytes before the cold launch. Check `evidence.replay`, `vr-cold/editor-replay/` and `vr-cold/export-replay/`. Both readers use the same embedded game data, so the independent source check still applies.

For a development build with the spotting inset, add `"check_spotter": true` alongside `"compare_replay": true`. The [cold test](windows_cold.py) uses keyboard navigation to enable the inset before starting. It checks the display and viewport through focus loss and resume, then disables the inset while paused. Inspect `screenshot.spotter.bmp` with the other submitted projections. Omit the flag for older builds.

For [frame timing](#measure-spotting-inset-frame-intervals), add `"time_spotter": true` with `"compare_replay": true` and omit `compare_msaa`. Include the five files listed in `SCRIPTS` in [windows_silhouette.py](windows_silhouette.py) at their original paths. Use an exclusive Windows job. Read `evidence.spotter_timing.modes` in the verdict and inspect `vr-cold/spotter-timing/` for the inputs and raw intervals. The ordinary cold launch runs separately afterward.

### Local Windows demo

For a private trial on DEVIL, place [windows_demo.cmd](windows_demo.cmd) beside the Windows-built `OpenRC Simulator VR.exe` and its matching `openrc_vr_exit.dll`. Keep the simulator manifest and DLL from the verified archive in `D:\OpenRC\tools\vr\OpenXR-Simulator-v1.7.1-windows`. Leave the system runtime alone.

Use `windows_demo.cmd check` for a read-only file check. Double-click the command file as a standard user to run the local simulator with reduced scenery and muted audio. Leave the game window focused. Use the keyboard to fly or first configure a transmitter with `windows_demo.cmd desktop`. Setup and simulation use the same calibration in `%APPDATA%\OpenRC Simulator VR`.

| Control | Action |
| --- | --- |
| Right-drag | Turn and tilt the simulated head, including while paused |
| Wheel up / down | Lean right / left in 10 cm steps, up to 30 cm each way |
| Home | Return the simulated head to its original physical pose |
| Up / Down and Enter | Navigate the panel and select an action |
| W, Down and Right in flight | Add throttle, pull back and bank right |
| Esc | Pause or resume when ready |
| End while paused | Bring the panel back into view without moving the pilot station |

**Home and Recenter do different things.** Home moves the simulated head. Recenter sets the pilot station relative to the current head pose. To restore the original alignment after recentering from a turn, press Home, pause and select Recenter again.

The [demo input](../../app/app_state/vr_demo_look.gd) runs only for an opted-in Windows debug build or VR companion using the named simulator and its private data folder. The simulator receives [absolute pose commands](https://github.com/elliotttate/OpenXR-Simulator/blob/v1.7.1/src/mcp_integration.h#L516-L545). Keep its own keyboard polling off so flight keys cannot move the headset. There is no global mouse hook or camera override.

### Prepare a private headset trial

**Highly experimental. Headset behavior is unverified.** Extract the [pilot ZIP](#build-the-windows-pilot-zip) into an empty writable folder. Keep the game, matching DLL, notices and launchers together. Read the [pilot guide](pilot/README.txt) first. Run as a standard user and close one session before starting another. The VR edition uses `%APPDATA%\OpenRC Simulator VR` for settings and calibration. Numbered logs go in `pilot-profile` beside the executable. The launchers disable product telemetry.

| Launch | Purpose |
| --- | --- |
| `VR Setup.cmd` | Set up the transmitter, check controls or recover from a failed trial. No headset required. |
| `Simulated VR.cmd` | Optional. Extract the [simulator add-on](pilot/SIMULATOR.txt) into the same folder first. Use the [mouse controls](#local-windows-demo) without changing the system runtime. |
| `Experimental VR.cmd` | Try the active 64-bit PC OpenXR runtime with regular audio. Simulator overrides are cleared. Exit if uncomfortable. |

The executable also starts the headset flight directly without a numbered log. Add `check` after any command file name in Command Prompt to check for its files without opening the game. Keep the original command filenames. The developer demo still accepts `windows_demo.cmd desktop` and `windows_demo.cmd headset` and uses the single log `pilot-profile\pilot.log`.

For each physical trial, make a fresh copy of `PILOT-CARD.md` or use the optional [offline pilot card writer](pilot_trial.py). The experimental launcher uses the first unused numbered log. From the game folder, choose the matching number and run

```bat
python pilot_trial.py pilot-profile\pilot-1.log --out trial-1.md
```

Use a new output filename for the cold repeat. The writer refuses to overwrite an existing card. With a source checkout, pass the single-session Godot log to `python3 tools/vr/pilot_trial.py`. Exact replay can rotate the original log. Choose the launch containing the `VR_PILOT` markers. The writer includes selected diagnostic fields and event counts. Keep the raw logs private. Fill in the [pilot observations and timing](../../docs/plans/virtual-reality.md#93--first-real-pilot-trial) separately. A simulator card cannot qualify a headset.

#### Compare two pilot launches

The [current card writer](pilot_trial.py) also reads XR pilot 01 logs. Download the script separately if your copy lacks `--repeat`. Run it locally with Python 3.9 or later. Use two different files, each containing one launch. The first can be a working session and the repeat can be an unsuccessful launch.

```sh
python3 pilot_trial.py first.log --repeat repeat.log --out comparison.md
```

On Windows use `python` instead of `python3`. The report shows runtime, view size, reference space, renderer, focus recovery and exit results side by side. It identifies known startup failures without copying arbitrary error text. An unknown field cannot establish a match. Keep separate pilot cards to record headset model, transport, controls and comfort. Review the Markdown before sharing it. Keep the input logs private.

#### Collect optional application timing

This feature requires a build containing [the in-game recorder](../../app/app_state/vr_flight_timing.gd). **XR pilot 01 does not contain it.** Set `OPENRC_VR_TIMING=1` only for the game process. In a future kit containing the recorder, use one of these commands from the extracted folder.

```sh
OPENRC_VR_TIMING=1 ./openrc-vr.sh
```

On Windows open a fresh Command Prompt in the game folder and close it after the test.

```bat
set "OPENRC_VR_TIMING=1"
"Experimental VR.cmd"
```

Start or resume flight. Pause or quit to write the summary to the trial log. Every resume starts a separate window at the first process boundary. A focus or tracking interruption ends it. The recorder stops sampling after 60 seconds or 16,384 intervals, whichever comes first. It defers percentile sorting until the flight is paused or closing. A crash or forced process termination can leave no summary.

Use the card writer to read the `VR_PILOT timing` lines. Check the start tick before comparing native answers with accepted ticks. The first process boundary can occur after several simulation steps. A flight paused before that boundary has no segment. Each distribution reports nearest-rank percentiles and its own sample count. Process intervals include waits. Engine phases can overlap. Viewport CPU covers only part of the frame. Positive cached GPU readings lack a completed-frame identifier. Obtain actual delivery and missed or synthesized frames from the runtime separately.

To check the recorder in a source build, add `--pilot-timing` to the [scripted Monado check](#automate-the-poses-on-linux). The checker isolates the switch from inherited VR options and checks the first segment against the pause at tick 1,200. The scripted run includes stereo readbacks and a second observer. Use it for functional verification only.

### Build the Windows pilot ZIP

The [VR preset](windows_edition.py) exists only while exporting a private project copy. The tool requires a scratch directory without Git metadata, `override.cfg` or `project.binary`. It preserves the desktop asset filters and restores both original configuration files even if Godot fails. The VR executable uses [OpenXR by default](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/openxr_api.cpp#L305-L317), Stage space and Mobile Vulkan. Its [custom user directory](https://github.com/godotengine/godot/blob/cafc17a19/core/os/os.cpp#L336-L352) keeps calibration separate. It ignores desktop renderer overrides and the normal update feed. The VR ZIP needs no desktop installation.

The experimental debug preset uses Godot's [text script export mode](https://github.com/godotengine/godot/blob/cafc17a19/editor/export/editor_export_preset.h) so the [flight logger](../../app/sim/flight_log.gd) can hash the original solver files. This includes readable game scripts in the embedded pack. The test scripts stay outside it. Exact replay checks the solver and recording. The build receipt and executable hash identify the tested artifact separately.

Keep both `xr/openxr/enabled` and [`xr/shaders/enabled`](https://docs.godotengine.org/en/stable/tutorials/xr/setting_up_xr.html) on in the staged project. A source run with `--xr-mode on` can hide a missing shader setting. A direct launch can then report tracking and correct panel coordinates while both eyes are blank. Test the executable without XR flags and check the submitted pixels.

Stage the aircraft authoring inputs alongside `app/`. The export validator reads [model bindings](../../assets/aircraft/model-bindings.json) and the linked geometry files. An import alone can succeed with those inputs missing. Discard any executable from a failed export.

1. From the root of a **clean Git checkout**, use Python 3.10 or newer to run `python -B -m tools.vr.pilot_source PATH_TO_NEW_DIRECTORY`. Keep the [receipt and notices](pilot_source.py) together outside the staged project. They identify the source commit, every file under `app/`, the bridge source and its Windows build script. The receipt is a consistency check. Keep the original on the build host. Use `--stage PATH_TO_NEW_SOURCE` to prepare the exact inputs without checkout conversions. Transfer the staged trees into an empty private checkout for the queue.
2. In a private Windows staging checkout of that revision, copy just `pilot-source.json` to `tools/vr/pilot-source.json`. Use a fresh project with no imports or installed native binaries. Run the [managed simulator job](#managed-windows-simulator) and keep its ticket. The job checks the game files before import and again before export. It permits the new import cache, missing UID sidecars generated by Godot and the bridge outputs. The simulator override stays out of the export. Without a receipt, ordinary simulator jobs still produce unversioned dirty debug builds.
3. Prepare a separate notices directory with [Godot's license](https://github.com/godotengine/godot/blob/cafc17a19/LICENSE.txt) and [copyright file](https://github.com/godotengine/godot/blob/cafc17a19/COPYRIGHT.txt) under their original names. Save the [OpenXR SDK license](https://github.com/KhronosGroup/OpenXR-SDK/blob/release-1.1.53/LICENSE) as `LICENSE.OpenXR-SDK`. Preserve original bytes. See [Godot's distribution guidance](https://docs.godotengine.org/en/stable/about/complying_with_licenses.html).
4. After a successful job, run the [packager](pilot_kit.py) on the same Windows worker before its artifacts expire. Use a fresh ZIP path on the bulk volume. In PowerShell, set `$ticket`, `$identity` and `$notices` to the ticket ID, trusted output directory from step 1 and dependency directory from step 3.

```powershell
python -B -m tools.vr.pilot_kit $ticket $identity $notices .\OpenRC-VR-pilot-win64.zip --simulator .\OpenRC-VR-simulator-addon-win64.zip
```

Omit `--simulator` to produce just the pilot ZIP. The packager checks the queue verdict and the game's embedded build identity and DLL pin. It compares the compressed contents to the tested binaries and copies the source notices using the [existing bundle helper](../release/legal_notices.py). The add-on contains the runtime DLL, manifest, license and local instructions. It excludes global activation tools. Follow the [experimental distribution checks](../../docs/plans/virtual-reality.md#what-is-ready-for-volunteers) before sharing a pilot build. Use `BUILD.json` for the game commit and file hashes. The ZIPs omit logs and user profiles.

## Windows pilot launcher

**Highly experimental. Headset behavior is unverified.** Use [windows.ps1](windows.ps1) from a standard, non-elevated Windows x64 PowerShell session. This manual launcher defaults to Desktop, which opens setup for the VR executable. For source runs it opens the ordinary game. Without `-Launch` it only checks paths and binary headers. On a shared host follow [session admission](../../docs/tools/test-hosts.md#parallel-work-and-turns) before any launch. The launcher cannot reserve a desktop.

1. Use a private export of OpenRC Simulator VR, or an [imported checkout](../../docs/TOOLS.md#developer-setup). Keep the package together. Replace the example paths below. Pick a new scratch directory for each test sequence. The launcher redirects the child's profile and temporary files there and disables product telemetry.
2. Start Meta XR Simulator with the Quest 3 profile and follow the [runtime checks](../../docs/research/virtual-reality/headset-free.md#2-establish-the-rendered-path-once). Use the absolute path of its installed manifest. Leave global activation alone.

```powershell
$trial = @{ Exe = 'D:\OpenRC\scratch\pilot\OpenRC Simulator VR.exe'; Scratch = 'D:\OpenRC\scratch\pilot-check-01' }
# For source, use this assignment instead after the pinned editor import.
# $trial = @{ Exe = $GodotWindows; Project = '.\app'; Scratch = 'D:\OpenRC\scratch\pilot-check-01' }
$meta = 'D:\OpenRC\tools\Meta XR Simulator\meta_openxr_simulator.json'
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
    Scratch = 'D:\OpenRC\scratch\pilot-check-02'
    Checked = $true
    Digest = $digest
    Backend = $backend
}
.\tools\vr\windows.ps1 @check
.\tools\vr\windows.ps1 @check -Launch
```

Pass `-Python` with a full path if the shell resolves a Windows Store alias. The checker uses the reduced scene, Dummy output and both eye captures. Leave `OPENRC_VR_MOTION` and `OPENRC_VR_FOCUS` unset for a stationary first run. Set them to `1` only when providing the corresponding movements and focus changes. Read `checks\vr-*\engine.log` and `report.json` under the scratch folder. The launcher rejects a different backend, tick count or digest, runtime errors and a failed shutdown request. An unavailable exit helper still needs separate shutdown review. Inspect the eyes and [replay the recording](../../docs/FLIGHT-LOGGING.md#export-inspect-and-replay) at the paths in the log.
