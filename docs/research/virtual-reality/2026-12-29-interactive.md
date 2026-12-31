# Native stereo flights and interactive simulator controls

**[X-PERC-9.2](../../plans/virtual-reality.md#92--finish-the-headset-free-mvp) · 29 December 2026 · highly experimental.** These tests extend the [position loss trials](2026-12-29-tracking.md). Both Linux reference spaces completed a native flight and exact replay. The Windows demo lets a keyboard pilot look around without wearing a headset. Physical use remains unverified.

## Linux flight and recovery

Uranio ran Godot 4.8 beta 2 `cafc17a19`, Mobile Vulkan, Monado Remote 25.0.0 and an RTX 3060 Ti. The private desktop was 1920 × 1080 with 1344 × 1512 per eye, reduced scenery, Dummy audio and no radio. The source snapshot included concurrent work based on `57745577d`. Its file manifest had SHA-256 `2231ce5170e90fad034699a2930a975d566d87d00a4ac1e8eca0c6e133405dc8`.

The [native kernel](../../../research/native-kernel/README.md) built with GCC 13.3.0. The 21 production checks matched across 1,727,326 comparisons. The negative control detected 20,185 mismatches. The installed library had SHA-256 `422ef2235fd1df5fc647bd8bc12fece0e79af8d03fd7616a0e291053a5144e98`. This was a private source build. The earlier Linux debug package still uses the reference backend.

Both [headless controls](../../../app/tests/test_vr_flight.gd) and both rendered flights crossed the field at tick 1,075. All 1,200 accepted ticks in each rendered flight used the native backend. Each recording passed [exact replay](../../FLIGHT-LOGGING.md) over 1,201 rows. All four numeric digests matched the earlier Linux reference result, `fe02b6ab0b07bac244e2d043e6d5c3372061f3033fca93d868bc3dbe08daeeca`.

| Observation | Stage | Local |
| --- | --- | --- |
| Godot play area at startup | 4 | 2 |
| Paused motion | Lean, away, return | Lean, away, return |
| Explicit in-game recenters | 2 | 0 |
| Desktop focus loss after restart | Held at 60, resumed to 61 | Held at 60, resumed to 61 |
| Inferred position with rotation tracked | Held at 72, resumed to 73 | Test layer absent |
| Lost position with rotation tracked | Held at 84, resumed to 85 | Test layer absent |
| Exit | STOPPING, session ended | STOPPING, session ended |

All recoveries left the flight paused until explicit Resume. The position tests used the same [test layer](../../../tools/vr/test_position_layer.cpp) as the earlier trial. The [reference space check](../../../tools/vr/check_monado.py) was run again on the saved logs with an explicit expected space. The [reproduction steps](../../../tools/vr/README.md#automate-the-poses-on-linux) use a private project override for Local. Keep the default project settings unchanged.

In both modes the [offline stereo check](../../../tools/vr/README.md#measure-a-saved-stereo-pair) measured 29 and 28 pixels of disparity at the panel's left and right edges at rest, then 28 and 28 pixels after a 20 cm lean. The lean displaced those edges left by 88–89 pixels, close to the 88.9 pixels predicted at 1.65 m. Two distant background regions in each Stage eye had the lowest matching error at zero whole-pixel shift. This measures the rendered panel. Lens distortion, clarity and perceived depth remain untested.

Each launch logged a missing XR viewport before pilot startup, 18 `OpVectorExtractDynamic is not supported yet` messages and an aircraft inertia advisory. Both subsequently produced stereo images and exited with zero checked errors. The probes deliberately wait between steps. Their wall times cannot establish display performance.

## Windows controls

The [demo](../../../tools/vr/README.md#local-windows-demo) sends absolute poses through the simulator's [command file](https://github.com/elliotttate/OpenXR-Simulator/blob/v1.7.1/src/mcp_integration.h#L487-L545). The [input adapter](../../../app/app_state/vr_demo_look.gd) coalesces pending gestures and discards unsent motion on a hold. The [runtime](https://github.com/elliotttate/OpenXR-Simulator/blob/v1.7.1/src/runtime.cpp#L5456-L5467) supplies head motion through OpenXR. The game leaves the XR camera under Godot's control.

The [cold export test](../../../tools/vr/windows_cold.py) checks the camera transform after right-drag, wheel and Home. It requests both eyes of the [runtime projection](https://github.com/elliotttate/OpenXR-Simulator/blob/v1.7.1/src/runtime.cpp#L7818-L7835) before and during the turn. It separately requests [visible without XR focus](https://github.com/elliotttate/OpenXR-Simulator/blob/v1.7.1/src/runtime.cpp#L5019-L5029) in a running flight with the Windows desktop still focused. This isolates the runtime hold from the window switch used in the Linux tests.

### Windows results

DEVIL ran the [managed Windows simulator](../../../tools/vr/README.md#managed-windows-simulator) on an RTX 3090 with Mobile Vulkan, a 1920 × 1080 window and 640 × 704 pixels per eye. The OpenXR Simulator 1.7.1 archive reported runtime version 1.6.0. Its Quest 3 profile used 64 mm eye spacing. The source flight and debug export used GDScript reference physics, reduced scenery, Dummy audio and no radio.

The disposable checkout's Git base was `0a8a40deb`. The selected files were verified against `57745577d` before applying 15 VR files, including five additions. The resulting 17,514-file queue manifest had SHA-256 `c36f6b62acd21e51df7112825bf006d8e877346c575214be357a2e146beadf04`. Use the manifest to identify this private build. It has no clean release identity.

Both Windows launches logged an initial `xrCreateInstance` failure and then created an OpenXR 1.0.63 instance. This matches [Godot's retry with 1.0](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/openxr_api.cpp#L677-L694) and the [simulator's advertised 1.0 API](https://github.com/elliotttate/OpenXR-Simulator/blob/v1.7.1/src/runtime.cpp#L2996). Check for successful initialization and a subsequent focused stereo session before treating that message as recovered. The export also logged the pre-startup viewport message, the same shader and inertia advisories as Linux, and the expected missing native library warning.

| Trial | Observation |
| --- | --- |
| Moving source flight | The aircraft left the view and came back into sight. All 1,200 ticks matched the paired Windows digest `fd0538d50d99f55d11e70f37947af19c5b7757461e1c111e76673a0f6fcc8447`. Exact replay passed over 1,201 rows. |
| Fresh debug export | Started at tick zero. The camera turned, tilted up, leaned right and returned to the starting pose. The flight remained paused through all four operations. |
| Runtime projection | Both projection pairs had 64 mm eye separation. Relative to frame 15, frame 75 reported a 90° right turn, 20° upward tilt and 20 cm lean to the right. The small hints were hard to read at this reduced resolution. |
| XR focus loss | Session 4 with window focus held at tick 107. An early Enter did not advance the flight. Returning to session 5 left it paused at 107. |
| Deliberate recovery | Enter resumed at 107. Escape paused at 139. Quit returned success, observed STOPPING and ended the session. |

The test drove the game through its private debug bridge. The launcher has separate desktop and active-runtime modes. A successful simulator run cannot qualify a pilot's headset or transmitter.

| Windows debug file | SHA-256 |
| --- | --- |
| `OpenRC Simulator.exe` | `bfe2a229c2d93f92cb5eef051d2d2d116a131a9a20ea24c380865fd455ced8a3` |
| `openrc_vr_exit.dll` | `aa03addb3a3f819f14ff6a031cec9b4b40c0b66871cf15f8b9631483de8f511e` |

## Local checks and remaining work

The six VR scripts passed 151 checks, including the [new mouse and keyboard cases](../../../app/tests/test_vr_demo_look.gd). Six affected desktop scripts passed 285 checks covering initial cameras, camera routing, controller recovery, radio menu navigation, accepted audio inputs and renderer recovery. These headless checks used the GDScript reference where a flight was needed. Audio output and physical controls were absent. The 32 Python tests also passed, including rejection of mixed launches, swapped eyes and stale lean images.

## Windows pilot kit

**[X-PERC-9.3a](../../plans/virtual-reality.md#93--first-real-pilot-trial) · The original Windows ZIP failed the first panel check.** The [source receipt](../../../tools/vr/pilot_source.py) identifies the clean game at `3d1453c79bf08bf6c70b09fa8e0f05a01fd489b7`. The 8,969 game and bridge inputs had digest `8201be95020f6a1ebe1bbf23f57a97a2dfa3ca890026b10642c5fa9baf93394d`. The disposable Windows staging checkout added the receipt and three test or export scripts. Both attempts used the same 17,541-file snapshot with digest `8ee4d68809dce1a1498bde67c93c1926fadaad3bf5cc58179a61c6e3816a3829`.

| Check on that revision | Result |
| --- | --- |
| Windows source on DEVIL | Import and all 16 paired flight checks passed twice. Both reference flights matched the earlier Windows digest. The rendered source reached OpenXR session 5 with `window=false` and held at tick zero for 300 seconds in each attempt. Neither reached the first pose, export or cold launch. Both queue verdicts were `INFRA_FAILED` with cleanup confirmed. |
| Linux source on Uranio | Monado Remote in Stage, Mobile Vulkan, 1344 × 1512 per eye, reduced scenery and reference physics. The rendered flight matched both Linux controls over 1,200 ticks and replayed exactly over 1,201 rows. A 20 cm right lean moved the near panel edges 88–89 pixels left. The pilot turned away and reacquired the aircraft. After restart, focus loss held tick 60 through recovery. Explicit resume advanced to 61. Shutdown completed. |
| Linux debug export on Uranio | A fresh profile reached Start in Stage with tracking flags 15. The [cold check](../../../tools/vr/README.md#private-desktop-exports) started flight, paused at 72, restarted paused at zero and quit cleanly. The logs contained the expected reference fallback and the same 18 shader messages as the [earlier Linux export](2026-12-29-export.md#linux-cold-launch). |
| Windows cross-export on Uranio | The project and bridge matched the Windows input inventory before and after import and export. Godot generated 16 missing UID sidecars. The [export check](../../../tools/vr/windows_export.py) verified the embedded build identity, bridge descriptor, DLL digest and license. The simulator override, test probe and release telemetry were absent. |
| Windows game data on Uranio | The [field checker](../../../app/tests/check_field_pack.gd) mounted the Windows executable from an empty project. It validated the Club Field pilot station, 1,680-tree field and all three registered landscapes. This checked the embedded data only. |
| Windows launcher preflight | The three command files passed `check` with placeholder files, without starting a game or creating a profile. A missing simulator DLL failed the add-on check. |

The [managed packager](../../../tools/vr/pilot_kit.py) requires a passing Windows job. The separate private cross-export carries an unverified warning in its filename, guide and `BUILD.json`. The simulator add-on contains the pinned runtime, license, instructions and a process-local launcher. Neither archive contains a player profile or logs.

| Private file | SHA-256 |
| --- | --- |
| `OpenRC-VR-pilot-3d1453c79-win64-UNVERIFIED.zip` | `ac0a00890f0f6368da466a9993698afe6d8f283ecba3c9d48ed39683c6beff91` |
| `OpenRC-VR-simulator-addon-win64.zip` | `8d5004e9e80ec7a1a09ce46be64dee7ac8003e10e3d616e2014c0b5e67a5a527` |
| `OpenRC Simulator.exe` | `676bc4577c8d30aab6222d12e509a98d47539b235010baf01bd921fbdbfb667d` |
| `openrc_vr_exit.dll` | `23be125c72e0869296577d4945239811fedf93278a3095f4a78620e3594ac07b` |
| Linux test executable | `8a90ee5dfe06881c747788367d5d0cc61c964f18e5aefaac50f17e866bcd9733` |

### Windows startup and focus

The two source logs identify the hold but cannot say which window was in front. [OpenXR Simulator 1.7.1](https://github.com/elliotttate/OpenXR-Simulator/blob/v1.7.1/src/runtime.cpp#L5662-L5688) requests foreground focus when it creates the preview. The [managed check](../../../tools/vr/windows_focus.py) now verifies the owner of both windows before asking Windows once to activate OpenRC. The [session regression](../../../app/tests/test_vr_session.gd) held Enter across a window switch with XR focused and all four location flags set. The flight still required fresh input at tick zero. All 70 session checks and 23 [pilot view checks](../../../app/tests/test_vr_pilot_view.gd) passed headlessly. The session used the GDScript reference.

The [separate cold check](../../../tools/vr/README.md#check-an-existing-windows-pilot-build) can test a cross-export on a machine without room for another import and export. It checks the executable, bridge and license before and after the flight. A pass cannot authorize the managed pilot ZIP or establish exact replay.

DEVIL ran the unchanged executable above twice with the simulated Quest 3 profile, 640 × 704 per eye, Stage space, Mobile Vulkan, RTX 3090, reduced scenery, keyboard input and reference physics. Both runs found the simulator preview in front of OpenRC. Windows returned zero for the first focus request and accepted the second. The game reported actual desktop focus about 0.4 seconds later in each run. The logs cannot establish why focus returned on the first run.

| Managed cold check | Observed result |
| --- | --- |
| `T-a74aa155742e4b4bb1072111990665fe` | The original motion, focus and quit checks passed. XR focus loss held tick 39, Resume advanced to 72 and shutdown reached STOPPING. Inspection of frame 16 showed most of the menu above both eyes. The flight result alone missed this defect. |
| `T-cb701c34b9e24a04b87d0c99d58ed958` | **Failed start panel.** Frame 13 and the camera-relative measurement showed an initial 1.70 m error. Down, Enter and Up selected Recenter and returned to Start. Error fell to zero. In frame 56 the measured panel edges were 281 and 523 px on the left, 115 and 357 px on the right. Both views changed on the turn at frame 114. Focus loss held tick 39, explicit resume advanced to 75 and shutdown completed. The failure stood. |

The [camera node](https://github.com/godotengine/godot/blob/cafc17a19/scene/3d/xr/xr_nodes.cpp#L178-L186) can still carry the raw Stage eye height while [the adjusted pose](https://github.com/godotengine/godot/blob/cafc17a19/servers/xr/xr_pose.cpp#L90-L103) already uses the new reference frame. The [pilot view](../../../app/render/camera/vr_pilot_view.gd) now supplies that pose in world coordinates. The [pause panel](../../../app/ui/vr_pause.gd) takes one placement on opening, recovery or recentering and stays fixed while the pilot looks around. The [rendered probe](../../../app/tests/probe_vr_runtime.gd) checks the center before movement and after recentering. The [offline checker](../../../tools/vr/check_stereo.py) measures the actual panel edges separately in both eyes.

Repeat the [full Windows source test](../../../tools/vr/README.md#managed-windows-simulator) on a desktop with room for the private source, imports and export. For the first physical trial, use a [separate pilot card](../../../tools/vr/README.md#prepare-a-private-headset-trial) for each launch. Start with a wired Quest 3, Meta PC runtime and calibrated transmitter if available. Measure attitude recognition, pacing and comfort there. No headset or platform has passed that trial.

### Isolated Windows panel check

On 30 December 2026, managed run `T-03df0e019bdd44ada82b92a267cf9708` passed on DEVIL with the same Windows simulator. A small scene compared the previous and corrected menu placement using the game's XR camera, pause menu and exit helper. At the instant of Stage centering, the camera still reported 1.70 m of eye height. The adjusted pose already read zero. The previous panel settled 1.70 m too high. The corrected panel opened at eye level, 1.65 m forward.

| Pose | Left eye panel edges (px) | Right eye panel edges (px) |
| --- | --- | --- |
| After centering | 281–523 | 115–357 |
| After leaning right 20 cm | 246–488 | 80–322 |

All four edges moved left by 35 px in the 640 × 704 views. They matched the calculated projections within two pixels. Recenter restored the initial relative position and OpenXR reported STOPPING on exit. The check used no aircraft. The [separate VR edition](../../plans/virtual-reality.md#try-the-pilot-station) needed its own Windows flight and cold launch.

### Separate Windows VR export

On 30 December 2026, Uranio cross-exported a private Windows x64 debug build using Godot 4.8-beta2. Snapshot `6bbccc0b2e07` combines baseline `3d1453c79` with ten VR changes under `app/`. The archive contains the source inventory and identifies itself as a development build. It has no clean pilot receipt.

The first export failed because the staging copy lacked aircraft authoring data outside `app/`. After restoring 140 authoring files from the same revision, the checked export passed with zero errors and warnings. The pinned Linux editor loaded the Windows game data and confirmed the VR edition tag, product name, separate user directory, Mobile Vulkan, OpenXR enabled, Stage preference and startup arguments. On Windows, the command file checks and PowerShell preflight passed without starting the executable.

| Private artifact | SHA-256 |
| --- | --- |
| `OpenRC Simulator VR.exe` | `21f760a0c02ae3bd2e90e2a01ff43a834cefa6c758b80628fee57917af98823b` |
| `OpenRC-Simulator-VR-win64-experimental-6bbccc0b2e07.zip` | `eddb8c20bd2478e9a99da051607351690bd67f3e82f8dbc71fd705b31af7ae3d` |
| `OpenRC-Simulator-VR-win64-simulator-addon-6bbccc0b2e07.zip` | `5d9940f14330ff33c7d0d29b068a668309aa77b5a8c47756637730472640296a` |

### Windows direct launch and stereo rendering

**Discard the 6bbccc0b2e07 build.** On DEVIL, [the cold check](../../../tools/vr/README.md#check-an-existing-windows-pilot-build) measured zero start panel error. Simulated tracking responded to a turn and a 20 cm lean, yet frames 22, 67 and 133 were entirely black in both eyes. Godot reported missing shader variants and failed to create rendering pipelines. The check stopped before flight. The queue recorded `INFRA_FAILED` for `T-0e034650b991432eab0deed5249d138d`. The [offline checker](../../../tools/vr/README.md#measure-a-saved-stereo-pair) independently rejected the first eye.

The staged project enabled OpenXR alone. [Godot also requires XR shaders](https://docs.godotengine.org/en/stable/tutorials/xr/setting_up_xr.html). The earlier source launch supplied `--xr-mode on`, which masked the missing project setting. The corrected private preset adds `xr/shaders/enabled=true`. The pinned Godot editor read both settings back from the Windows pack. Snapshot `21e06d534f60` keeps the same 8,967 application files and adds the export tool hashes to the inventory.

**Corrected Windows build · 30 December 2026 UTC.** On DEVIL, `T-8fa515a9712747d8adc06e4057db751b` passed with complete evidence and confirmed cleanup. The Windows x64 debug executable launched directly with a fresh VR profile, no XR or renderer flags, a 1920 × 1080 window, Mobile Vulkan on the RTX 3090, reduced scenery and Dummy audio. OpenXR Simulator 1.7.1 supplied two 640 × 704 views in Stage space. The loader [retried with OpenXR 1.0](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/openxr_api.cpp#L677-L694) and created a 1.0.63 instance. Tracking flags were 15 at tick zero. The checked log recorded zero engine errors and one warning about the missing native physics library. This build used the GDScript reference backend.

| Submitted frame | Observation |
| --- | --- |
| 11 · First menu | Zero measured panel position error. Left eye edges at 281 and 523 px, right at 115 and 357 px. |
| 49 · After Recenter | Same four edge positions. All within two pixels of the respective projections. |
| 98 · Turn, tilt and lean | Both eyes changed. The menu moved out of view and the field remained visible. |

The camera reset at tick zero. After Start, XR focus loss held the flight at tick 52 while the desktop window kept focus. An early Enter and focus recovery left the flight paused. Fresh Enter resumed it. The check paused at tick 91 and quit. OpenXR reported STOPPING and the session ended. A second offline measurement of the saved frames matched the worker. The panel fits both views, though the small text is difficult to read in the reduced captures.

| Corrected private artifact | SHA-256 |
| --- | --- |
| `OpenRC Simulator VR.exe` | `8a530d1f952301303ab36b216896a5a24ffafaaec5b9153fbea46b9ce0cff0b9` |
| `OpenRC-Simulator-VR-win64-experimental-21e06d534f60.zip` | `a26bf7c503adc6620c890df96b584df47a42fc342375dbc22c6991ff5f9309f2` |
| `OpenRC-Simulator-VR-win64-simulator-addon-21e06d534f60.zip` | `ede7d77071c1143a252ccea629b20f435dd2c348b93e823cc4d7be84b9308e97` |

The ZIP metadata records the state at packaging, before the Windows trial. The short run did not exercise a takeoff, the matched 1,200-tick flight or exact replay. Run the [full Windows simulator check](../../../tools/vr/README.md#managed-windows-simulator) on a frozen pilot candidate before qualification. Physical headset, transmitter, audio and performance checks remain open.

### Matched VR edition takeoff

**30 December 2026 UTC · X-PERC-9.3a · snapshot `21e06d534f60`.** The [edition check](../../../tools/vr/README.md#match-a-separate-vr-edition) matched the Windows game data, a private source copy and a rendered Linux flight. All 8,967 application files in the source copy matched the build inventory. The stock Ugly Stik started on the Club Field runway in calm air. All runs used the pinned Godot 4.8 beta 2 editor, keyboard input, reduced scenery, Dummy audio and the GDScript reference backend. The native physics library was absent.

| Run | Evidence |
| --- | --- |
| Windows game data on Linux | The editor read the embedded pack, checked the edition settings, profile and launch modes, then ran the desktop and simulated VR takeoffs with different draw intervals. All 16 checks passed. |
| VR source on Linux, headless | Both takeoffs matched the pack. All 18 checks passed, including recording the VR leg in the separate profile. Exact replay verified ticks 0 through 1,200. |
| VR source on Uranio, rendered | Monado 25.0.0 Remote HMD in Stage space, Mobile Vulkan on the RTX 3060 Ti, 1,344 × 1,512 per eye and 63 mm spacing. The VR project supplied the XR and renderer defaults. The six poses, both recenters, turn away, reacquisition and clean shutdown passed. After restart, window focus loss held tick 60. Focus recovery left the pause in place until deliberate resume advanced to tick 61. |

The rendered flight matched the same 1,200 ticks at 240 Hz. The aircraft passed the pilot station at tick 1,075, 2.18 m above the field datum, and ended at 4.23 m. Both source replays produced byte-identical CSV files with 1,201 rows. The numeric flight SHA-256 was `fe02b6ab0b07bac244e2d043e6d5c3372061f3033fca93d868bc3dbe08daeeca`. The source solver SHA-256 was `025742eed7073dd65f648bff21b2017eb5103b51095404068157cbc53c9f777f`.

The [stereo measurement](../../../tools/vr/README.md#measure-a-saved-stereo-pair) found the panel edges at 379 and 992 px in the left eye and 350 and 964 px in the right. A 20 cm right lean moved them left by 88–89 px, within two pixels of the projections. Monado logged late frames on the shared machine. These are functional checks only.

The standalone Windows executable for `21e06d534f60` has only the short DEVIL trial above. Its pack omits raw solver scripts, so the [flight logger](../../../app/sim/flight_log.gd) reports `unavailable-export` for the source solver identity. Exact replay here applies to the source recordings. Keep the Windows process trial and the physical pilot card open. For the next Windows candidate, use the [managed simulator](../../../tools/vr/README.md#managed-windows-simulator) and require a verifiable solver identity for any claim about replay inside the executable.

### Executable replay

**30 December 2026 UTC · X-PERC-9.3a · snapshot `03f8cf75ff3d`.** A private Windows x64 debug build from `485e5504d` with the [startup change](../../../app/app_root.gd) passed [headless replay](../../../tools/vr/README.md#match-a-separate-vr-edition) on Uranio. The inventory covers 9,029 application inputs and records the export tools separately. The [VR preset](../../../tools/vr/windows_edition.py) embeds readable scripts so the logger can hash the solver. The VR executable accepts the flight log reader in headless mode without injecting the interactive pilot flag. The desktop preset is unchanged.

The test used Godot 4.8 beta 2, Dummy audio, the GDScript reference backend and the same stock Ugly Stik takeoff as above. Each platform recorded its own simulated VR flight. All successful replays covered ticks 0 through 1,200 with a fixed 240 Hz step.

| Test on Uranio | Result |
| --- | --- |
| Linux editor, private source and embedded Windows game data | The desktop and simulated VR flights matched. The embedded reader produced the same 1,201 CSV rows as the source reader. |
| Windows executable under Wine 10, Linux recording | Exact replay rejected a state difference at tick 2 despite an identical solver hash. Keep the platform and recording together. The cause of the numeric difference is unresolved. |
| Windows editor under Wine 10, embedded game data | An external flight script ran the desktop and simulated VR legs. All 18 checks passed. The reader in the pack replayed the Windows recording exactly. |
| Windows executable under Wine 10, Windows recording | The executable started its own reader with XR disabled. Its CSV matched the Windows editor replay byte for byte. |

The Windows takeoff crossed the pilot station at tick 1,075 and ended at 4.23 m above the field datum. Both platforms agreed at this precision. The Linux flight digest was the same as the earlier matched takeoff. The Windows flight digest differed.

The [flight comparison](../../FLIGHT-LOGGING.md#export-inspect-and-replay) also refused to compare the two independently recorded CSVs. The roll command at tick 0 was `0.019402113302601897` on Linux and `0.0194021133026019` under Wine. These are adjacent float64 values. This input difference prevents a matched comparison. It does not explain the tick 2 result above, which used a single recording.

| Private test material | SHA-256 |
| --- | --- |
| Application and tool inventory | `03f8cf75ff3d4ad13a5b0c6ff96ae9066ad76ed3a68bed664c477578d23154f2` |
| Windows executable | `7ac3fa0151c9bf572a3b6d1ee0249dd89274c9124bf8cf95c97936c13322f83c` |
| Solver | `c737637e530c3d3260f0e016b70d25249961fb4292486dedac950703bcb3b9a2` |
| Windows flight data | `fd0538d50d99f55d11e70f37947af19c5b7757461e1c111e76673a0f6fcc8447` |
| Windows recording | `e83d72cd826c3beca7c18c7a86c9414d5e4a56330bdd30572bb5997fbd8076fc` |
| Windows replay CSV | `4099783f25c3f581b513034443d1c956e49a4fd9ca1b26138b34f16125a2efff` |

Both Windows processes used the embedded data under Wine. These headless tests did not exercise display output or physical controls. See the later [Windows replay and cold launch](#windows-replay-and-cold-launch).

### Stereo flight from the embedded pack

**30 December 2026 UTC · X-PERC-9.3a · snapshot `03f8cf75ff3d`.** The [Linux stereo check](../../../tools/vr/README.md#render-the-windows-game-data-on-linux) loaded the exact Windows game data identified above with the pinned Linux editor. The test directory contained the external flight probe, its dependencies and the Linux exit helper. It had no source project. The checker verified the game and helper hashes again after replay.

Monado 25.0.0 Remote used Stage space with a simulated 63 mm eye separation. Mobile Vulkan on the RTX 3060 Ti rendered 1,344 × 1,512 pixels per eye. The [stereo measurement](../../../tools/vr/README.md#measure-a-saved-stereo-pair) located both edges of the 1.38 m wide start panel, 1.65 m ahead of the pilot. Each edge fell within two pixels of the projection.

| Eye | Centered edges (px) | After leaning 20 cm right (px) | Leftward shift (px) |
| --- | --- | --- | --- |
| Left | 379, 992 | 290, 903 | 89, 89 |
| Right | 350, 964 | 262, 875 | 88, 89 |

The six poses, two recenters, turn away and aircraft reacquisition passed. The rendered Ugly Stik crossed the station at tick 1,075. All 1,200 ticks matched the desktop and simulated VR flights on the GDScript reference backend. After restart, window focus loss held tick 60. Restoring focus kept the flight paused until a deliberate resume advanced it to tick 61. The runtime reported STOPPING and ended the session. The embedded reader verified 1,201 samples. Its CSV matched the Linux source replay byte for byte, SHA-256 `baa467d3b8b2bf2bd62b1c5bfad1883f637b9f03b44f8de909955279a26e5b88`.

The first attempt left a baseline log where the pose driver expected a fresh profile. Two subsequent attempts failed during Monado startup. The passing run isolated the baseline profile and read the two initial pose packets to completion before checking their contents. The earlier failures did not record the byte count, so their precise cause remains unresolved.

Monado logged late frames on the shared machine. The eye images precede lens distortion. This test used the Linux helper for tracking and shutdown. It cannot establish Windows DLL behavior, physical radio input, headset comfort or frame pacing.

### Windows staging for the replay candidate

**30 December 2026 UTC · snapshot `03f8cf75ff3d`.** The [cold Windows test](../../../tools/vr/README.md#check-an-existing-windows-pilot-build) could not start on DEVIL. The last transfer began with 3.21 GB free on the bulk volume and stopped with about 824 MB free after writing 1.23 GB of the 2.60 GB executable. The transfer preserved the queue's storage margin. Each partial copy was checked against the original archive and removed.

### Windows replay and cold launch

**31 December 2026 UTC · X-PERC-9.3a · snapshot `03f8cf75ff3d`.** DEVIL passed managed job `T-f6393629a85f471aa449b816ef8cd0d2` with confirmed cleanup. The temporary harness pointed its kit directory at an owner-approved folder on C. The executable, exit DLL and license matched the pins before and after the flight. The folder was removed after evidence collection.

The [development replay option](../../../tools/vr/README.md#check-an-existing-windows-pilot-build) ran the external Ugly Stik flight card with Godot 4.8 beta 2 and the embedded game data. Desktop and simulated VR matched for 1,200 ticks on the GDScript reference backend. The Windows editor and separate executable then replayed the same recording (`31af207d24aca60d525c66c5e00460b81a8bb239abdd4db4f001d48d313bb8cb`). Both CSVs matched all 1,201 rows byte for byte. Their digest, solver and numerical flight digest also matched the [Windows run under Wine](#executable-replay). This does not resolve the cross-platform differences described there.

The cold launch used Mobile Vulkan on an RTX 3090 with 640 × 704 pixels per simulated eye. OpenXR Simulator package 1.7.1 identified its runtime as 1.6.0. The initial instance creation failed before OpenXR 1.0.63 succeeded. An early missing viewport message and 18 `OpVectorExtractDynamic` messages remain in the log.

| Check | Observed result |
| --- | --- |
| Arrival and recenter | Zero measured panel alignment error. Both eyes showed the entire panel at frames 22 and 59. |
| Simulated head | Turn, tilt, lean and reset completed. Both eyes changed in the turn capture at frame 122. |
| Focus | Flight held at tick 41 through recovery and resumed only on command. |
| Exit | Paused at tick 77. The runtime accepted the exit request and reached stopping. |

The cold flight was short and separate from the headless recording. The [full Windows job](../../../tools/vr/README.md#managed-windows-simulator) still needs an independent source import and clean export. This private debug build gives no physical headset, controller, comfort or performance result.

### Aircraft visibility at three distances

**30 December 2026 UTC · X-PERC-9.3c preparation · snapshot `03f8cf75ff3d`.** The [measurement procedure](../../../tools/vr/README.md#measure-the-aircraft-at-50-100-and-200-m) used the same Windows game data in the Linux Godot 4.8 beta 2 editor. Monado 25 simulated a stationary head in Stage space at 1× world scale and 63 mm eye separation. Mobile Vulkan rendered 1,344 × 1,512 pixels per eye on an RTX 3060 Ti at Club Field with Low detail and fallback daylight.

The probe placed eight stock Ugly Stik visuals at each distance while the flight stayed paused at tick zero. It captured left and right crossings and approaches banked 30° each way, at 1° and 10° above the horizontal. The table gives the minimum and maximum across 16 observations per distance. Width and height enclose pixels that changed by at least 8 of 255 levels in any RGB channel in the pre-distortion preview. The two control images for each eye agreed below that threshold in all measurement windows.

| Distance from head centre | Width (px) | Height (px) | Changed pixels per aircraft |
| --- | --- | --- | --- |
| 50 m | 19–22 | 8–13 | 40–86 |
| 100 m | 9–11 | 3–7 | 10–29 |
| 200 m | 1–6 | 1–4 | 2–9 |

At 200 m the two low approaches changed only two pixels each in the left eye. The right eye had five changed pixels for the left bank and four for the right bank. The background varies with bearing. These measurements show how much of the model reached each image. They cannot establish whether a pilot can recognise the bank. Compare moving passes at matched distances with desktop footage, then repeat with a physical headset and radio.

After the probe removed the test models, the flight matched all 1,200 ticks on the GDScript reference backend. Focus recovery and shutdown passed. Exact replay verified 1,201 rows and produced the same CSV as the [previous stereo flight](#stereo-flight-from-the-embedded-pack).

### Matched desktop and stereo roll at 100 m

**30 December 2026 UTC · X-PERC-9.3c preparation · snapshot `03f8cf75ff3d`.** The [moving comparison](../../../tools/vr/README.md#compare-a-moving-aircraft-with-desktop-auto-zoom) used the same pack, Linux editor, RTX 3060 Ti and simulated Stage setup as the [static test](#aircraft-visibility-at-three-distances). One stock Ugly Stik followed a prescribed 100 m arc at 2.3° elevation. The probe sampled one roll in 6° steps. Each of the 60 poses stayed fixed until all three views were captured.

The desktop control used OpenRC’s 1920 × 1080 pilot camera in the same paused world. Constant auto-zoom held the model at the centre with a vertical field of view of 30.65°. The simulated head stayed fixed as the model crossed the two 1,344 × 1,512 eye images. The desktop control shares the VR edition’s Mobile Vulkan renderer and reduced field detail. It isolates camera and projection differences without launching the standard desktop executable.

| View | Width range (px) | Height range (px) | Changed pixels, min / median / max |
| --- | --- | --- | --- |
| Desktop pilot | 25–27 | 9–30 | 101 / 227 / 276 |
| Left eye | 9–11 | 4–13 | 21 / 43 / 60 |
| Right eye | 9–11 | 3–13 | 18 / 43 / 61 |

The moving aircraft changed more pixels in the desktop control than in either eye at every pose. At level wings, 22 pixels changed in each eye. A quarter turn later, the counts were 51 and 50. Across all 180 crops, no pixel outside the 64 × 64 measurement window crossed the difference threshold. The parked aircraft remained on the runway throughout.

The comparison uses pre-distortion previews and synthetic roll poses. The two-second playback rate describes the sampling schedule. It cannot establish headset frame pacing or how well a pilot recognises bank. Keep the blinded orientation trial and physical controls open.

The paused checkpoint matched after the roll. The subsequent flight passed focus recovery and shutdown. All 1,200 GDScript reference ticks matched and the 1,201-row replay CSV matched the earlier Linux flight byte for byte.

### Factory and Honeybee paint at 100 m

**30 December 2026 UTC · X-PERC-9.4c · snapshot `03f8cf75ff3d`.** The [paired paint test](../../../tools/vr/README.md#compare-factory-paint-with-honeybee) repeated the [100 m roll](#matched-desktop-and-stereo-roll-at-100-m) with the same pack and camera settings. The Linux Godot editor used Mobile Vulkan on Uranio’s RTX 3060 Ti. Monado supplied 1,344 × 1,512 pixels per eye. The 1920 × 1080 pilot camera used constant auto-zoom. Both Low-tier models reported the same manifest. Only one inspection model was visible at a time.

Each median counts pixels that differed from the same empty background by at least the stated number of levels in any 8-bit RGB channel. The last column counts poses where Honeybee produced more, the same or fewer such pixels than factory paint. Each row covers 60 matched poses.

| Camera | Threshold | Factory median | Honeybee median | Honeybee more / same / fewer |
| --- | ---: | ---: | ---: | ---: |
| Desktop | 8 | 227 | 233 | 52 / 4 / 4 |
| Desktop | 64 | 89 | 106.5 | 60 / 0 / 0 |
| Left eye | 8 | 43 | 42 | 11 / 34 / 15 |
| Left eye | 64 | 10 | 10 | 21 / 35 / 4 |
| Right eye | 8 | 43 | 42.5 | 10 / 37 / 13 |
| Right eye | 64 | 10 | 10 | 23 / 32 / 5 |

At the stricter threshold, Honeybee improved the desktop count at every pose. The median stayed at 10 in both simulated eyes. Honeybee helped most clearly when the factory aircraft had very little contrast. At level wings the factory count was zero in each eye. Honeybee showed three strong pixels in the left eye and two in the right. At 66° of roll the left eye dropped from 15 to 12 strong pixels and the right from 10 to 9. Compare frames 1 and 12 in the viewer. These differences cannot establish that a pilot can identify the bank. Keep the factory finish as the control for silhouette and anti-aliasing tests.

All 244 factory and background PNGs matched the earlier roll byte for byte. The paired capture added 180 Honeybee crops. The checker found no changes at or above the eight-level threshold outside the measurement windows. The paused checkpoint, focus recovery, shutdown, all 1,200 reference ticks and exact 1,201-row replay passed. The replay CSV matched the previous flight. This run verified game data in the Linux editor with a simulated headset. The Windows executable and physical pilot trial remain open for this candidate.

### Wing and tail silhouettes at 100 m

**30 December 2026 UTC · X-PERC-9.4c · snapshot `03f8cf75ff3d`.** The [silhouette test](../../../tools/vr/README.md#measure-wing-and-tail-silhouettes) repeated the 60 poses with factory paint. Each camera captured the intact Ugly Stik, a copy without the wings and a copy without the tail surfaces. We counted a pixel only if hiding the part exposed the background and changed the pixel by at least eight levels in one RGB channel. The procedure excludes pixels where a different surface remains visible.

The Linux Godot 4.8 beta 2 editor loaded the embedded game data on Uranio’s RTX 3060 Ti with Mobile Vulkan. Monado 25 supplied a stationary head in Stage space and 1,344 × 1,512 pixels per eye. The desktop camera used constant auto-zoom at 1920 × 1080. The default 4× MSAA run reproduced all 244 factory and background images from the [original roll](#matched-desktop-and-stereo-roll-at-100-m) byte for byte and added 360 images with parts hidden.

At 186° of roll (frame 32), the wings changed three pixels per eye. None extended the outline. The aircraft still differed from the background in 22 pixels on the left and 23 on the right. At 90° (frame 16), the wings alone extended the outline by 27 and 29 pixels respectively. The tail contributed at least two pixels in every eye and pose at the default setting.

The paused checkpoint, focus recovery, shutdown and all 1,200 reference ticks passed. The 1,201-row replay CSV matched the previous Linux flight byte for byte. The first 8× attempt reached the 900-second limit during pose 24 while other headless checks were running. We excluded these partial captures from the comparison.

The [orientation exercise](../../../tools/vr/README.md#practise-upright-and-inverted-recognition) uses the six near-level and near-inverted poses from each camera. Offline Chromium displayed all 18 centred crops pixel for pixel. Scripted answers checked scoring and CSV export. No pilot took part. These static images cannot establish recognition in motion, headset clarity or frame pacing.

### Moving orientation practice at 100 m

**31 December 2026 UTC · X-PERC-9.4c · snapshot `03f8cf75ff3d`.** The [moving exercise](../../../tools/vr/README.md#practise-upright-and-inverted-recognition) reused the verified 4× captures. Six ten-frame clips per camera cover the entire roll without looping. The final bank angles were 54°, 114°, 174°, 234°, 294° and 354°. Three finish upright and three inverted. The answer controls appear after the last frame clears.

Offline Chromium showed all 180 intact images in the expected order within their clips. The test forced a skipped frame and a loss of focus. Both required another attempt on the same question. The final run recorded three retries in total and 333–350 ms of browser playback for completed clips. Scripted responses checked all three score summaries, the answer review and the 18 CSV rows. These checks cover the exercise mechanics. A human comparison on the target display and through the headset remains open.

### Windows MSAA comparison at 100 m

**31 December 2026 UTC · X-PERC-9.4c · snapshot `03f8cf75ff3d`.** Keep 4× MSAA. The [paired Windows trial](../../../tools/vr/README.md#compare-the-same-roll-on-windows) did not show a consistent gain in the wing or tail outline at 8×. Neither the game defaults nor the private ZIP changed.

DEVIL completed managed job `T-6c7602210c9740698419ea643196529f` with confirmed cleanup. The Windows Godot 4.8 beta 2 editor loaded the [same pinned executable](#executable-replay) for both runs on an RTX 3090 with Mobile Vulkan. OpenXR Simulator 1.7.1 emulated a stationary Quest 3 profile in Stage space at 1,344 × 1,512 pixels per eye, 64 mm apart. The desktop view used 1920 × 1080 with constant auto-zoom. Both settings used the same 60 poses, stock Ugly Stik, factory finish, cameras and [outline threshold](#wing-and-tail-silhouettes-at-100-m). The asymmetric projections required separate 320 × 192 crops starting at (771, 498) and (445, 498). The Linux results use a different runtime and projections, so the baseline here is the Windows 4× capture.

Each row counts poses where 8× added more, the same or fewer outline pixels than 4×. Medians give the pixel count per pose.

| View | Part | 4× median | 8× median | More | Same | Fewer |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Desktop | Wings | 107 | 99 | 2 | 4 | 54 |
| Desktop | Tail | 32.5 | 32.5 | 26 | 19 | 15 |
| Left eye | Wings | 13 | 13 | 13 | 19 | 28 |
| Left eye | Tail | 4 | 4 | 14 | 20 | 26 |
| Right eye | Wings | 14.5 | 14 | 16 | 20 | 24 |
| Right eye | Tail | 4 | 4 | 12 | 23 | 25 |

At 0° the wings contributed one outline pixel per eye at 4× and none at 8×. The intact aircraft still changed 12 left and 11 right pixels at 8×. At 180° the left wing contribution improved from zero to one pixel, while the right eye stayed at one. At 186° both settings produced two wing outline pixels per eye. Every pose retained at least two tail outline pixels per eye.

The checked runs captured 604 crops apiece. The renderer reported the requested sample count on every target and restored 4× before the lean. Both flights matched the 1,200 reference ticks, reacquired the aircraft and stopped cleanly. The separate editor and executable replay matched all 1,201 rows. The short cold launch also passed. The initial OpenXR retry and 18 shader messages recurred in each rendered roll. Offline Chromium checked the maps, part selections and switching between both reports at the same pose. The measurements describe image coverage. A pilot still needs to judge bank recognition, and the restored flight settings cannot establish the cost of 8×.

### Spotting inset at 100 m

**31 December 2026 UTC · X-PERC-9.4c.** The [spotting screen](../../../app/render/camera/vr_spotter.gd) reuses the desktop magnifier's aircraft layer, lighting and line of sight. One 256 × 256 camera feed appears on a 42 cm square facing the pilot, 58 cm right, 42 cm down and 1.65 m forward from the station. The headset still supplies both eye projections. The screen is absent until manually enabled. Pausing suspends the feed, and switching it off releases the viewport.

The [source flight](../../../app/tests/test_vr_spotter.gd) kept the screen open through simulated head movement and matched the desktop inputs and states at all 1,200 ticks with the GDScript reference backend. The [session test](../../../app/tests/test_vr_session.gd) exercised the start and pause controls, loss of focus and dismissal. These tests ran headlessly.

Separately, [the external probe](../../../tools/vr/README.md#check-the-vr-spotting-inset) loaded the current screen and magnifier scripts alongside the unchanged `03f8cf75ff3d` game data on Uranio. Godot 4.8 beta 2 used Mobile Vulkan on an RTX 3060 Ti with Monado 25 Remote in Stage space, 1,344 × 1,512 pixels per eye. Nine headless checks were running at admission. Use these images for visibility only. The new menu and live flight integration still need a rendered check in a fresh export.

The stock Ugly Stik sat 100 m away at 9° azimuth and 2.3° elevation. Each eye supplied eight poses with the inset off, eight with it on and two empty controls. Within the 64 × 64 field region around the aircraft, toggling the inset changed no pixel by eight or more levels in any RGB channel. The table gives the longer image dimension over the 16 eye and angle combinations.

| Bank angles | Field | Inset |
| --- | ---: | ---: |
| 354°, 0°, 6° | 10–11 px | 101–103 px |
| 174°, 180°, 186° | 10–11 px | 101–103 px |
| 90°, 270° | 12 px | 120–121 px |

Inspection showed the wheels below the fuselage near 0°, above it near 180° and the wings vertical at the quarter turns. The checker verifies size, changes between images and horizontal versus vertical extent. It cannot identify an exact bank from the pixels. The paused checkpoint survived the comparison. After removing the test display, the flight passed motion, focus recovery, shutdown and exact replay of 1,201 rows. The CSV digest was `baa467d3b8b2bf2bd62b1c5bfad1883f637b9f03b44f8de909955279a26e5b88`.

The fixed screen can cover a different part of the field as the aircraft moves. A moving pass, real recognition scores, comfort and frame timing with the inset open remain unverified.

The 8× retry could not start during the 00:58–01:11 UTC availability checks. Uranio was still running 16 Godot processes at the final check. Keep the 4× baseline and repeat the matched comparison on the same GPU when free.

## Windows build with the spotting inset

On 2026-12-31, private development snapshot `713cfb3c4b15` passed the [managed Windows cold test](../../../tools/vr/README.md#check-an-existing-windows-pilot-build) with `check_spotter` and `compare_replay` enabled. The ZIP includes readable scripts. It is a dirty Godot 4.8-beta2 debug export for private practice.

| Item | SHA-256 |
| --- | --- |
| Source inventory | `713cfb3c4b15b2839a8ccb75ce49c19c13c389bb3f96baa2fcfd1f3270002470` |
| Windows x64 ZIP | `0a281be5138dfbe40d4d5f394dead71c30d6d0f7c545db7c2e76ed3baa394d31` |
| Simulator add-on | `7653cb81a8c094c488e1fd000306e2ba253d4368277efe46a2b8be474a345d13` |
| OpenRC Simulator VR.exe | `22657c07c92c7ba253d0c802396e2934958ab9fca549d2119b713d2ffad85e9e` |

The cross-export used the previous VR baseline at `485e5504d` with its startup fix and the new VR changes. The manifest records 9,033 source files. The first export picked up an unrelated preload of `start_error_text.gd` from the active checkout. The checked runner rejected it. Applying only the VR changes to the baseline main script fixed the export. The import reused a private copy of the asset cache. A clean, independent import and full Windows pilot job remain distribution requirements.

On DEVIL, ticket `T-5d9594f0447d49cf86196cf86205a524` ran the actual EXE with OpenXR Simulator, Mobile Vulkan and an RTX 3090 at 640 × 704 per eye. The panel arrived centered and the inset started off. Keyboard navigation switched it on without advancing tick zero. The stereo projection at frame 199 showed the aircraft on the inset in both eyes. Focus loss suspended the feed and held the flight at tick 79. It took an explicit resume to continue. At tick 132 the test paused, disabled the inset and quit cleanly.

The Windows editor and EXE each replayed all 1,201 rows exactly. On Uranio the frozen source and the embedded pack also produced identical replay CSVs. Both platforms used `gdscript_reference`. No native solver, physical controller, headset comfort or headset frame rate was verified by these runs.

## Turn and close pass with the packaged inset

The [pass checker](../../../tools/vr/README.md#check-a-turn-and-a-close-pass) used the same Windows EXE as a game pack in the pinned Linux editor on Uranio. Monado simulated Stage tracking on an RTX 3060 Ti with Mobile Vulkan at 1,344 × 1,512 per eye. The probe used the packed menu and display. Other headless tests were running.

The probe held the simulation at tick zero and moved a visual copy of the stock Ugly Stik. It kept the head fixed and temporarily stopped the flight presentation loop during the sampled poses. It saved 212 eye images, including empty controls at each inset camera position. After the captures it restored normal presentation, checked the simulation checkpoint, turned on the inset through the menu and flew the 1,200-tick keyboard flight. The screen was active during the flight and suspended at pause. The focus recovery, shutdown and exact replay checks passed.

| View | First overlap | Last overlap | First clear | Peak coverage |
| --- | ---: | ---: | ---: | ---: |
| Left eye, close pass | 9 | 17 | 18 | 100% |
| Right eye, close pass | 9 | 16 | 17 | 100% |

The 13 samples through a 60° turn at 30° bank stayed clear in both eyes. The close pass sampled 21 positions from −2 to +6 m laterally, 8 m forward and 1.45 m below the eye. At sample 13, 3.2 m to the right, the projected screen covered all 782 detected aircraft pixels in the left eye and all 786 in the right. The plane remained visible in the inset. The fence already obscured part of the unaided model. Coverage uses pixels that changed by at least 8/255 in one preview channel. The first clear sample measures geometric clearance only. Pilot reacquisition time remains unknown.

Godot reported 222 draw calls with the inset off and 312 with it on at every matched pose. The additional view added 98,670 primitives per sample. These counts describe the reduced test scene. A separate exclusive run without image readback is needed for frame timing.

**Recommendation for `713cfb3c4b15`.** Leave the inset off for low passes. Next, test hiding the screen just before it covers the aircraft in either eye and restoring it after both views clear. Keep the pilot camera and station fixed. Repeat the same pass and check the transition for flicker before asking a pilot to judge it.

## Automatic clearance on a close pass

Private Windows x64 build `1ac190156038` keeps the spotting inset off by default. The [screen](../../../app/render/camera/vr_spotter.gd) uses the stock model's mesh bounds and the two tracked eye positions. A sphere enclosing the model must clear the four-sided screen projection in each eye. The inset hides at a 15 mm margin on the screen and comes back at 60 mm. Hiding stops the extra viewport and releases its aircraft and lighting layers. Neither the camera nor the aircraft moves to make room.

The [headless regression](../../../app/tests/test_vr_spotter.gd) put just one eye at risk on each side, then alternated positions near each edge 24 times. The feed stayed off until the wider margin cleared. It also checked a change of aircraft, an aircraft in front of the screen and an unchanged simulation checkpoint.

The first Monado run stopped at tick 960 because the flight check still required the inset to stay on during takeoff. The updated [probe](../../../tools/vr/probe_edition_pack.gd) requires it to appear in flight, checks the screen and viewport against the guard every 60 ticks and requires both to stop at pause. The separate [image check](../../../tools/vr/check_spotter_pass.py) tests obstruction against the unaided aircraft pixels independently of that guard. Historical captures without visibility markers need explicit legacy mode.

The repeat used the same 13 turn poses and 21 close-pass poses as the original comparison. Monado on Uranio rendered the embedded Windows game data in the Linux editor on an RTX 3060 Ti with Mobile Vulkan at 1,344 × 1,512 per eye. All 68 unaided aircraft pixel counts, screen overlaps and projected centers matched the previous test. The new run saved 186 pass images including the controls. Hidden poses needed no empty-inset images.

| Check | Always visible, `713cfb3c4b15` | Automatic, `1ac190156038` |
| --- | ---: | ---: |
| Turn poses with screen visible | 13 of 13 | 13 of 13 |
| Close-pass samples hidden | None | 7–19 inclusive |
| Peak aircraft coverage by the screen, either eye | 100% | 0% |
| Draw calls at sample 13 | 312 | 222 |

The screen hid two samples before the first overlap. It returned once, at sample 20. While hidden, the two checked image regions matched the unaided control within the 8/255 threshold, with zero extra draw calls or primitives. When visible, the screen added 90 draw calls and 98,670 primitives. A fence still obscured part of the aircraft in the field. No sampled transition flickered. This cannot rule out flicker between samples or under live headset tracking.

The repeat also passed the 1,200-tick flight, focus recovery, restart, shutdown and 1,201-row exact replay with `gdscript_reference`. The screen was hidden at tick 960, visible at ticks 900 and 1,020, and suspended at the final pause. The test covers the stock model and its initial mesh bounds. Recheck other models and changes to moving surfaces before extending this result.

## Windows test for automatic clearance

The private build used the same frozen game data as the Monado test. The `OpenRC Simulator VR.exe` SHA-256 was `9a4ff6e8f5237e303b1be76f1d4c34a4a4be1e41d7cf66ddc1d396fbe7dd2963`. The source inventory SHA-256 was `1ac19015603838d87bc4138c8c7e17f39b2abf40349288ab3131479d8bbe8549`. The script-readable debug build used the reference solver and a private simulator. Keep both archives private.

| Windows x64 file | SHA-256 |
| --- | --- |
| `OpenRC-Simulator-VR-win64-experimental-1ac190156038.zip` | `ba9d3ba0f8a8e99218eb44cbef837244fd10986441a41815e4208c130a211168` |
| `OpenRC-Simulator-VR-win64-simulator-addon-1ac190156038.zip` | `06197dcfae4b62889311885bcd7deb992706b7772e2057da0b01541a6628618f` |

DEVIL used a temporary C: harness with the managed queue’s state-root receipt format. The normal bulk volume lacked room for another copy of the engine. The first attempt replayed exactly but failed the log check. Each reader now has its own profile. The second completed timing but failed the lean check. The simulator left the head command in place under ProgramData. The retry put the simulator command folders in the user’s temporary directory and returned the results to the attempt. These storage changes were confined to the test harness. The game files stayed fixed.

The [exclusive Windows check](../../../tools/vr/README.md#measure-spotting-inset-frame-intervals) passed on attempt `A-30bf4a01517942b8a3c2795fd63913bc` with confirmed worker cleanup. Both readers replayed the same 1,201 rows exactly. The editor loaded the verified executable as a game pack and rendered with Mobile Vulkan on an RTX 3090 at 1,344 × 1,512 per simulated eye. It used a fixed head, a paused model and reduced scenery. Each state includes 180 measured intervals between post-draw callbacks without screenshots. The subsequent 1,200-tick flight matched the paired Windows flight. The separate cold launch of the EXE exercised the inset through the menu, simulated head movement, focus loss and recovery, pause and shutdown.

| Inset | Median interval | 95th percentile | Draw calls | Primitives |
| --- | ---: | ---: | ---: | ---: |
| Off | 11.103 ms | 11.540 ms | 231 | 253,739 |
| Visible | 11.094 ms | 11.518 ms | 321 | 352,409 |
| Automatically hidden | 11.100 ms | 11.478 ms | 231 | 253,739 |

The visible inset added 90 draw calls. The simulator paced all three states near 11.1 ms. Those intervals include CPU work and waiting, so the small differences cannot establish the GPU cost or the percentage of frames delivered on time to a headset. The hidden state used a different aircraft position to exercise the guard. The matched Linux image controls independently showed zero additional draws at the same pose. Other Linux jobs prevented a second exclusive timing comparison on Uranio.

Keep the inset optional. A physical pilot still needs to judge how easily the aircraft can be found again and whether the disappearing screen is distracting. No physical headset, controller or native physics performance was verified here.
