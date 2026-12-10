# Visual quality and renderer selection

**Develop new visuals on Forward+ and Mobile. Keep Compatibility working for the players, recovery paths and image tests that use it.** OpenRC runs one Godot application. Its C++ flight evaluator can run with any of those renderers.

[Player controls and recovery](FIRST-LAUNCH.md#choosing-a-graphics-mode) · [Automatic settings and thresholds](plans/automatic-graphics.md) · [Graphics tools](tools/graphics.md) · [Project priorities](../ROADMAP.md)

## Current implementation

### Which path runs on each machine?

Use this table for a normal Home launch of an official desktop export with fresh preferences. Check the actual adapter after each restart. The [public downloads](https://bultodepapas.github.io/OpenRCsimulator/en.html#download) are versioned snapshots. The [v0.5.0 release notes](releases/v0.5.0.md#downloads) identify the included evaluators.

| Host and active adapter | Starting recommendation | Flight physics in the public package |
| --- | --- | --- |
| Windows x86_64, eligible dedicated desktop or laptop GPU | High → Forward+. Check the actual driver. Use Vulkan as the first comparison and D3D12 as a separate case. | Verified C++ for admitted aircraft configurations |
| Linux x86_64, eligible desktop discrete GPU | High → Forward+ on Vulkan. Check which GPU the desktop and the game actually use. | Same admission rule, Linux binary |
| Other Windows or Linux x86_64 cases | Standard → Compatibility on OpenGL. Includes weak, integrated, software, unidentified and family-only matches, plus Linux laptop rows and the Steam Deck adapter in the policy tests. | A lower graphics profile leaves C++ eligibility intact |
| macOS, Apple Silicon process | Standard → Mobile, normally on Metal. Keep High as a manual comparison. | GDScript reference in the universal ZIP |
| macOS, Intel or Rosetta process | Standard → Compatibility on OpenGL. Test recovery here too. | GDScript reference in the universal ZIP |

“Mobile” is a Godot desktop-capable renderer. The [project](../app/project.godot) selects it by the **arm64** tag. Review that override before adding Windows or Linux ARM packages. Neither is a published desktop target today. A verified ARM64 development build can run selected stock flights with C++ under the [Mac admission rules](STACK.md#native-backend-policy).

Automatic checks the GPU model, estimated VRAM and predicted cost at the planned output size, with a 1080p minimum. The [selection rules](plans/automatic-graphics.md#first-launch-policy) explain the budget and conservative fallback. At 1080p, the [policy tests](../app/tests/test_renderer_preference.gd) expect High on an RTX 3090 under both Windows and Linux. An RTX 4060 Laptop can qualify on Windows and stays Standard on Linux. An RTX 3060 can qualify at 1080p and miss at 4K. A 4K monitor can still open a 1080p window.

### Read the settings independently

| Question | Where to look |
| --- | --- |
| Who computes the flight? | Check [backend identity](STACK.md#native-backend-policy) and calls for that vehicle. The scene consumes detached simulation state at a separate render cadence. |
| What did the player request? | In official Windows/Linux exports, [renderer preference](../app/app_state/renderer_preference.gd) records Automatic, Standard or High. Scene detail High or Extreme controls geometry and population independently. |
| What draws the image? | Log the actual [Godot method and driver](https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html). Forward+ and Mobile use RenderingDevice. Compatibility uses OpenGL. A driver fallback can change the result. |
| Which effects are active? | [High](../app/render/high_graphics_profile.gd) requires a rendered Forward+ session with an empty or `high` profile request. A research launch can deliberately use Forward+ with Standard effects. |
| What does Native mean in Graphics? | [Native reconstruction](../app/render/reconstruction.gd) uses bilinear scaling at the chosen 3D scale, which can be below 100%. Native shadows use shadow maps. Neither setting selects C++ or a graphics API. |
| Which scaler should run? | Start with Auto. On supported Metal it tries Spatial Quality, then 85%, with at least 1,000 input rows. Otherwise it selects Native. [MetalFX Temporal](../app/render/metalfx_policy.gd) needs a gated Forward+ trial. FSR2 requires active High. [Windows vendor builds](../tools/graphics/native/README.md) have separate requirements. |

### Trace a launch

1. Godot chooses the renderer before scripts run. Templates can read `user://renderer.cfg`. Editor-binary runs use project settings or explicit flags. Direct routes such as `--quick-flight` can inherit the engine choice and skip the normal [Home checks](../app/app_root.gd).
2. Home checks the [guard](../app/app_state/renderer_guard.gd). On supported persistent Windows/Linux exports, Automatic evaluates the detected GPU and output. A successful save can trigger a restart. A reversed trial, a failed guarded start or engine fallback can block High for that build. A comparable flight measurement can veto Automatic High separately.
3. Check the active profile in the Graphics summary. In the [debug report](../app/render/auto_graphics_report.gd) from the `graphics_auto` command, compare `inputs.rendering_method` and `inputs.rendering_driver` with `decisions.renderer` and `applied.saved_renderer_mode.mode`. Record the GPU, active profile, scale and physics backend. A recommendation alone cannot identify the running session.

For startup evidence, use the export without overrides. [The Python launcher](../tools/graphics/README.md#launcher) forces OpenGL for Standard even on Apple Silicon. [GOD TEST](../tools/godtest/runner.py) resolves an explicit method/driver pair of `auto/auto` to Mobile/Metal on Darwin, including Intel, and Forward+/Vulkan elsewhere. Neither preset reproduces player Automatic.

## What to keep and what to retire

| Scope | Engineering work |
| --- | --- |
| Forward+ and Mobile | Share scene assets, shader inputs and visual tests. Gate expensive effects by capability. Keep [Mobile HDR and linear readback](../app/render/viewport_color.gd) until night gradients and capture colours pass a replacement test. |
| Compatibility, supported legacy | Fix crashes, stalls, pacing and unreadable images. Stop new OpenGL-only effects and separate look tuning. Preserve [adaptive scale](../app/render/flight_dynamic_resolution.gd), [sky lifetime](../app/render/world/sky_retirement.gd), [qualified shadow proxies](../app/render/aircraft_shadow_proxy.gd) and [shader preparation](../app/render/graphics_preparation.gd). |
| Native and reference physics | Prefer verified C++ for eligible flights. Keep GDScript for the specification, parity checks, unsupported configurations and exact replay of reference flights. [Mac cleanup limits](STACK.md#native-backend-policy) |
| Frozen prototype | Leave [three.js Stage 0](STACK.md#repository-layout) as historical evidence. The website viewer has no role in desktop renderer selection. |
| Cleanup candidates | Consolidate duplicate [High](../app/render/high_graphics_profile.gd) and [shadow](../app/render/shadow_settings.gd) predicates through a dependency-free helper after testing override, fallback and headless cases. Migrate readers before retiring the [`high-experimental` frame report label](../app/main.gd). Preserve historical evidence. |

### Conditions for removing Compatibility

The [existing decision](decisions/graphics-policy.md#compatibility-is-a-frozen-legacy-renderer) requires all four conditions. Keep GL available while any remain open.

1. Qualify Mobile on affected weak GPUs and approve its Windows appearance.
2. Prove startup and failure recovery on each target without relying on GL.
3. Migrate and validate the required [image checks](../app/capture.sh). The current [Vulkan CI job](../.github/workflows/ci.yml) is a manual, core-only software run.
4. Obtain an explicit support decision on GL-only hardware and Intel Macs.

## Why the platform defaults differ

- On the [Linux UHD 630](research/god-test/2026-12-04-automatic-defaults-uhd630-rtx3060ti.md#uhd-630), Mobile added about 5.5 ms per frame and Forward+ added 17 ms over GL at 1080p output and 75% scale. Reducing scale to 67% saved 2.4–3.1 ms. This was a shared GPU with virtual output.
- The [M1 Air](research/desktop-delivery-investigations/DT-MAC-03b/README.md) reached 78.1 FPS on Standard/Mobile and 57.3 on High/Forward+ in the L09 flight. Both the renderer and profile changed. This cooled external 1080p comparison used reference physics. The [Retina native tour](research/god-test/2026-11-28-m1-native-tour.md) used a different workload and drawable.
- [Windows RTX 3090](research/visual-quality-implementation/VQ-07/rtx3090-matrix-2026-11-17/README.md) at 1080p recorded static p95 frame intervals of 5.33 ms on High/Vulkan and 7.70 ms on GL. Repeat with active flight before drawing conclusions about stutter.

## Shared visual contracts

World animation uses the accepted simulation clock, wrapped on the CPU before publishing the shader uniform `sim_clock`. Aircraft RGB lights take a per-instance phase from the flight clock or the Workshop's isolated preview clock. Keep presentation downstream of committed state. [Rendering rules](../app/render/AGENTS.md) · [Shader clock](../app/render/shader_clock.gd)

Projected aircraft and field silhouettes provide contact cues. Native shadows have a bounded caster set and separate controls. Propeller blur follows live rotor speed and the model's blade geometry. Field and lake lighting belong to the landscape and time-of-day tracks. [Shadow implementation](research/visual-quality-implementation/VQ-04b/S01-S03-2026-10-31/README.md) · [Propeller evidence](research/visual-quality-implementation/VQ-05/README.md) · [Landscape integration](LANDSCAPE-PLAN.md#landscape-integration)

## Open work

**Start with recovery.** Before extending Automatic to more GPUs, protect manual High restarts and give players a way back to Automatic in Settings. Then reconcile predicted and active modes, test the Linux display server through restarts and compare one candidate at a time on the affected hardware. [Export checks in order](plans/automatic-graphics.md#export-checks-before-expanding-automatic) · [Diagnostic cases](plans/automatic-graphics.md#cases-where-the-report-can-mislead)

| Track | What to qualify |
| --- | --- |
| VQ-01c / DT | Capture cold Home, first Fly, return Home, second Fly and sustained active flight on the named production path. Attribute frame tails, loading and observer overhead. Component and source-build gains carry their original scope. [Loading and pacing studies](research/visual-quality-implementation/VQ-01c/README.md) |
| VQ-01d / VQ-02 / CAM / L6c | Compare moving aircraft against ground, trees and sky at matched pose, FOV, exposure and projected size. Review identification and orientation at 20/50/100 m plus close views. Isolate one material, marking or optional camera aid and obtain the pilot's score. [Motion reference](research/visual-quality-implementation/VQ-01d/README.md) · [Import inventory](research/visual-quality-implementation/VQ-02a/README.md) · [Camera work](plans/camera-views.md) |
| VQ-04b | Compare projected and native shadows on the actual renderer. Inspect aircraft contact, colour, moving casters, night lighting and cost before changing defaults. [Shadow test matrix](plans/shadows.md) |
| VQ-06 / VQ-07h | Exercise saved overrides, repeated apply/revert, invalid settings, restart recovery and first-flight calibration on matched devices. Verify effect and renderer actually selected. Qualify any proposed weak-GPU move to Mobile on that hardware. [Automatic graphics](plans/automatic-graphics.md) · [Low-end GPU](plans/low-end-gpu-performance.md) |
| VQ-07 / reconstruction | Compare Forward+ and Mobile appearance and cost on supported targets. For upscaling, log the executing provider, quality, actual input/output extents, history reset/fallback and temporal artifacts. Check a downloaded package using the same workload. [Advanced graphics](plans/advanced-graphics.md) · [Dynamic resolution](plans/dynamic-resolution.md) · [AMD FSR](plans/amd-fsr-completion.md) · [Apple MetalFX](plans/apple-metalfx.md) |

## Evidence and acceptance

Use 1920×1080 first, then higher resolutions, then 1280×720. For Apple Silicon with a Retina display, target its native pixels and record output, drawable and internal 3D dimensions. Match source, engine, actual physics backend, driver, settings, camera, inputs, thermal/power state and observers across paired runs. Record frame percentiles, simulation/wall pace, load times and failed or excluded runs. [Display policy](../AGENTS.md#display-resolution-priorities) · [Performance protocol](plans/global-performance-visual-quality.md#baseline-protocol)

A headless check can establish settings or resource behavior. Native captures establish appearance for the recorded source/device and view. Timings require matched active workloads. An exported resource pack establishes resource availability, while sustained gameplay, device recovery and pilot readability require separate runs. The [dated studies](research/visual-quality-implementation/) retain the original source, device and resolution for each result.
