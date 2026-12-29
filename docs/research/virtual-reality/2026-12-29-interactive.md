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

For the [first real trial](../../plans/virtual-reality.md#93--first-real-pilot-trial), prepare a clean build and a [separate pilot card](../../../tools/vr/README.md#prepare-a-private-headset-trial) for each launch. Start with a wired Quest 3, Meta PC runtime and calibrated transmitter if available. Measure attitude recognition, pacing and comfort there. No headset or platform has passed that trial.
