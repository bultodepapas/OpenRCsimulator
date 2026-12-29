# Testing OpenRC VR without a headset

Research, 2026-12-29. This protocol defines checks for the [VR plan](../../plans/virtual-reality.md). See the [initial results](2026-12-29-pilot.md), [moving OpenXR flight](2026-12-29-motion.md) and [window interruption and exit](2026-12-29-recovery.md) for actual coverage and outstanding checks.
The engine baseline is [Godot 4.8 beta 2](../../../app/get-godot.sh), revision `cafc17a19`.

**Start with ordinary automated tests and one real OpenXR runtime driving a simulated headset.**
Use the [managed Windows check](../../../tools/vr/README.md#managed-windows-simulator) for a reproducible desktop Vulkan run.
Use Meta XR Simulator separately to check the vendor runtime. Both leave the Link transport, SteamVR, Android and actual headset untested.
Keep Linux Monado available if the Windows integration is blocked. There is no need to write a runtime.

## 1. Check the pilot view and session rules on every change

Use the [checked runner](../../tools/shared.md#one-godot-script) with XR off. Feed poses and session events
to the proposed presentation code. Run each case as a short deterministic sequence.

| Stimulus | Assertion |
| --- | --- |
| Head stationary, aircraft crosses the runway and passes behind | Pilot anchor and horizon stay fixed. No automatic pan, zoom or switch to chase. |
| Turn 90°, lean 0.20 m to the right, return | Apply head motion once, at metre scale. The camera returns to baseline. |
| Recenter twice while slightly tilted, then look straight up | In Stage, preserve tilt and defer a yaw reset when the [horizontal heading is undefined](https://github.com/godotengine/godot/blob/cafc17a19/servers/xr/xr_server.cpp#L199-L232). In Local, verify the runtime reset without a second app reset. Neither path adds eye height twice. |
| Visible without focus, lost tracking, radio disconnect, then recovery | Flight pauses. Reject stale commands and require deliberate safe resumption. Keep Quit available. Require focus and tracking before restart or recenter. |
| Same raw input sequence and solver, two different head paths | Compare accepted inputs and states through the same end tick. Check fresh radio input separately. [Numerical replay](../../FLIGHT-LOGGING.md) bypasses input shaping and drawing. |

These tests prove behavior for supplied inputs. A software camera, two rendered desktop cameras and a
headless Godot test all bypass at least part of OpenXR. The [4.8 interface list](https://docs.godotengine.org/en/4.8/classes/class_xrinterface.html)
and [pinned desktop build](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/SCsub#L70-L88)
show a loader and platform interfaces. I found no built-in OpenXR simulation mode in this path.
[Native mobile VR](https://github.com/godotengine/godot/blob/cafc17a19/modules/mobile_vr/doc_classes/MobileVRInterface.xml#L3-L12)
is a separate phone implementation.

## 2. Establish the rendered path once

1. For the Meta run, reserve a [Windows graphics session](../../tools/test-hosts.md), use [isolated scratch](../../TOOLS.md#scratch-and-caches) and
   keep product telemetry disabled. Record the exact [Windows simulator build](https://developers.meta.com/vr/downloads/package/meta-xr-simulator-windows/)
   and open its desktop frontend. Start with the default Quest 3 profile, no room simulation or controllers.
   [Meta documents](https://developers.meta.com/vr/documentation/native/xrsim-intro/) Vulkan, keyboard and
   mouse tracking, and recorded input replay. It excludes OpenGL and contains no Android OS image.
2. Run ordinary, non-elevated child processes. Set `XR_RUNTIME_JSON` only for those processes to the
   absolute path of the installed `meta_openxr_simulator.json`. Verify which runtime actually started.
   The [loader specification](https://registry.khronos.org/OpenXR/specs/1.1/loader.html) and the pinned
   [manifest lookup](https://github.com/godotengine/godot/blob/cafc17a19/thirdparty/openxr/src/loader/manifest_file.cpp#L651-L675)
   support an override. [Elevated Windows processes ignore it](https://github.com/godotengine/godot/blob/cafc17a19/thirdparty/openxr/src/common/platform_utils.hpp#L310-L328).
   Avoid the [global activation toggle](https://developers.meta.com/vr/documentation/native/xrsim-getting-started/)
   on shared hosts. A different runtime invalidates this check.
3. Isolate loader and driver faults with [Khronos hello_xr](https://github.com/KhronosGroup/OpenXR-SDK-Source/blob/6afb1ee7/src/tests/hello_xr/main.cpp#L73-L109)
   using `-g Vulkan2 -vc Stereo -s Local`. Repeat with `-s Stage` where available. Require visible, responsive geometry. The [pinned driver](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/extensions/platform/openxr_vulkan_extension.cpp#L41-L45)
   requires `XR_KHR_vulkan_enable2`, listed for both Windows Meta XR Simulator and Linux Monado in the
   [Khronos inventory](https://github.khronos.org/OpenXR-Inventory/runtime_extension_support.html). Verify the installed build.
4. Use the same environment for a minimal [Godot XR scene](https://docs.godotengine.org/en/4.8/tutorials/xr/setting_up_xr.html)
   and then the proposed OpenRC flight. Pass engine options `--xr-mode on --rendering-method mobile --rendering-driver vulkan`
   before the application argument separator. The [source project](../../../app/project.godot) defaults to
   Compatibility on x64. The pinned flag overrides [OpenXR startup](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/openxr_api.cpp#L305-L317)
   and [XR shaders](https://github.com/godotengine/godot/blob/cafc17a19/servers/rendering/renderer_compositor.cpp#L51-L61).
   Use a scratch copy because a tools build can [save an absent action map](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/openxr_interface.cpp#L280-L296).
5. Repeat in isolation with a missing manifest, then start normally without XR. Require a clear failure
   with no live flight on the first launch and unchanged desktop behavior on the second.
   [Godot can continue after failed initialization](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/register_types.cpp#L247-L275).
   The [startup alert defaults to on](https://github.com/godotengine/godot/blob/cafc17a19/main/main.cpp#L2894-L2899) and can block before any application script. For unattended negative tests set `xr/openxr/startup_alert=false` in the isolated test project before launch, bound the wait and check the application diagnostic. Check the default dialog manually on a private desktop. A successful process exit alone cannot pass the rendered check.

## 3. Require evidence from both eyes

- Record app revision, engine, GPU, driver, actual renderer, [runtime name and version](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/openxr_api.cpp#L710-L715),
  device profile, eye target size, configured eye spacing and [session states](https://docs.godotengine.org/en/4.8/classes/class_openxrinterface.html).
  Require initialized OpenXR, the active XR viewport, stereo configuration and focused session.
  A visible session can still lack input focus. Log desktop window focus separately.
  The Windows [cold check](../../../tools/vr/windows_cold.py) uses the simulator's
  [session-focus command](https://github.com/elliotttate/OpenXR-Simulator/blob/v1.7.1/src/mcp_integration.h#L487-L502)
  to exercise the XR transition while the desktop stays focused. Confirm a frozen tick until a new Resume.
- Check [actual play area](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/openxr_interface.cpp#L783-L801).
  Stage can [fall back to Local](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/openxr_api.cpp#L1090-L1094).
  Apply the [Stage recenter rule](https://docs.godotengine.org/en/4.8/tutorials/xr/openxr_settings.html) only in Stage. In Local, test a persisted offset and runtime recenter. Record any space exercised only by test doubles.
  Inspect tracking confidence on the head tracker's default pose. [Last pose can persist](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/openxr_interface.cpp#L1249-L1286).
  Test lean explicitly because [orientation alone can give high confidence](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/openxr_api.cpp#L3426-L3463).
  Check the [VIEW location flags](https://registry.khronos.org/OpenXR/specs/1.1/man/html/xrLocateSpace.html) independently.
  Run the [Linux position-loss test](../../../tools/vr/README.md#simulate-position-loss-with-rotation-intact) and a clean control.
  A run reporting `tracking=engine_only` cannot qualify this case. See the [observed holds](2026-12-29-tracking.md).
- Query [camera offsets and projections](https://github.com/godotengine/godot/blob/cafc17a19/doc/classes/XRInterface.xml#L20-L35)
  for `head`. Require two finite projections and offsets separated by the configured eye spacing at unit scale.
  The [view count can default to two](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/openxr_interface.cpp#L1076-L1098)
  and the [desktop mirror selects layer zero](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/openxr_interface.cpp#L1316-L1321).
- Freeze the aircraft with tracking active. Inspect the same frame's [two color array slices](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/openxr_api.cpp#L1350-L1356),
  for example in [RenderDoc](https://github.com/baldurk/renderdoc/blob/v1.x/docs/window/texture_viewer.rst).
  Use a near marker against a distant runway feature. Check the direction of the relative horizontal shift
  against each eye's projection. Reject blank, duplicated or swapped eyes. Repeat after a lean.
- Confirm the simulator receives the changing scene. If ambiguous, inspect a short [API dump](https://github.com/KhronosGroup/OpenXR-SDK-Source/blob/main/src/api_layers/README_api_dump.md)
  for a two-view projection layer in rendered frames. The dump records call inputs only.
  [Zero-layer submissions are valid](https://github.com/godotengine/godot/blob/cafc17a19/modules/openxr/openxr_api.cpp#L3025-L3042)
  during skipped frames. If either eye or runtime output remains unobserved, report partial coverage.

## 4. Automate only the repeatable parts

Keep the desktop checks in normal CI. Once the rendered flight works, pair a short Meta VRS head motion
recording with the proposed test's tick-indexed raw inputs. Keep the game window focused during playback.
Giving the simulator window keyboard control may trigger the game's existing focus pause. Test that separately,
including explicit recovery. Compare discrete checkpoints and images at specified
poses. The two recordings have separate clocks. Reuse the [host queue](../../../tools/testqueue/README.md)
and fail on a startup timeout, script errors or missing evidence. Mark unavailable graphics sessions blocked.

For an independent Linux check, [Monado's QWERTY driver](https://monado.freedesktop.org/developing-with-monado.html)
uses `QWERTY_ENABLE=1` and `XRT_DEBUG_GUI=1` on a private service. [Force windowed XCB](https://monado.freedesktop.org/getting-started.html)
on X11 with `XRT_COMPOSITOR_FORCE_XCB=1` and point only the client at Monado's manifest.
[Meta's Linux Godot launcher](https://github.com/meta-quest/agentic-tools/blob/29b60ed8/skills/hz-godot-vr-on-xr-simulator/scripts/run_on_xrsim.sh#L296-L356)
also demonstrates separating headless import from a rendered X11 launch and waiting for explicit readiness.

None of these checks establishes physical tracking, motion-to-photon latency, sustained headset frame pacing,
radio ergonomics, model visibility through the lenses or comfort. Keep those checks open for a pilot.
