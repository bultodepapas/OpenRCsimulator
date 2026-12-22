# AMD FSR completion plan

Owner: VQ, under [VQ-07d/h](advanced-graphics.md), with UI, CAM, SM/FW/LU and DT/GDU owners. **Integration is partial; rendered validation and qualification are open.** This plan owns the remaining AMD FSR work. Renderer-wide gates stay in the parent. Evidence: [dated audit and implementation record](../research/advanced-graphics-2026-10-21/amd-fsr-2026-10-28.md).

**Outcome.** Finish the FSR2 and FSR3 integration, adopt the latest verified AMD upscaler on supported devices, and add frame generation as a separately qualified presentation feature. Reuse Godot and AMD code. Never infer support from an AMD GPU name. "Ready" means usable settings, a verified active implementation, correct motion, failure recovery, reproducible packages and named-hardware evidence. An SDK dispatch or a menu entry is not enough.

## What exists

| Component | Current state | Plan |
| --- | --- | --- |
| FSR1 spatial | Not a player option. [Home's budget](../../app/render/home_render_budget.gd) can use Godot's FSR1 mode. | Add a clearly labelled spatial option only if it helps weak hardware |
| Stock FSR2 2.2 | [Native, 85%, Quality, Balanced and Performance](../../app/render/reconstruction.gd) on High, with sharpness 0.9 by default. Stock engines cannot confirm a history reset. | Qualify motion, lifecycle and packages |
| SDK FSR2 2.3.4 | Part of SDK 2.4 only | Do not relabel the stock effect |
| FSR3 analytical upscaler | The same five choices, shown only when the engine offers the provider. The [existing build](../../tools/graphics/native/build.py) uses 3.1.4. The [SDK 2.4 candidate](../../tools/graphics/native/build_sdk24.py) reports 3.1.6 but keeps storage-format warnings. | Clear validation findings, then qualify 3.1.6 |
| FSR4 ML upscaler | Candidate selector only | Qualify 4.1.2 on eligible Radeon or APU hardware |
| Frame generation, analytical and ML | Absent | Engine presentation work for 3.1.6 / 4.0.2 with swapchain 3.1.7 / 4.0.0 |
| Ray Regeneration 1.2.1 | Absent | Conditional DX12 and ray-tracing research |
| Radiance Caching 0.9.0 | Absent; AMD preview | Research only |

AFMF is a driver feature, not part of this work. Dynamic resolution and Anti-Lag 2 are separate. Start with **Windows, Forward+ and Vulkan**; SDK 2.4 supports Vulkan for upscaling and frame generation. The [pinned official engine](../../app/get-godot.sh) stays as the cross-platform and recovery path. The custom engine is the NVIDIA fork `135dff3887a3d2ccf45cafbd9bdffa7b718e1e76`; the [build guide](../../tools/graphics/native/README.md#amd-sdk-24-candidate) describes the candidate, which is not a product package.

| Boundary | Source and owner | Change needed |
| --- | --- | --- |
| Reconstruction | [reconstruction.gd](../../app/render/reconstruction.gd), VQ | Provider capabilities, SDK version, effective identity, bounded fallback |
| Persistence and UI | [display_preferences.gd](../../app/app_state/display_preferences.gd), [settings_screen.gd](../../app/ui/settings_screen.gd), UI/VQ | Readable old requests, separate frame-generation choice, translated labels, Keep/Revert on failure |
| Startup and routes | [app_root.gd](../../app/app_root.gd), [main.gd](../../app/main.gd) | Failure guard, history events, every vehicle route |
| Native adapter | [engine.patch](../../tools/graphics/native/engine.patch), [fsr3.cpp](../../tools/graphics/native/fsr3.cpp), [fsr3_prepare.glsl](../../tools/graphics/native/fsr3_prepare.glsl), VQ | SDK API, resource transitions, reset, motion and reactivity; later swapchain hooks |
| Build and package | [build_sdk24.py](../../tools/graphics/native/build_sdk24.py), [product_sdk24.py](../../tools/graphics/native/product_sdk24.py), DT/GDU | Exact hashes, signed runtime, notices, matching editor and templates |
| Evidence | [frame_diagnostics.gd](../../app/render/frame_diagnostics.gd), [graphics tools](../../tools/graphics/README.md), VQ/PT | Actual sizes, provider and version, real/generated/presented rates, reset receipts |

Simulation state, tick and input ownership, aircraft generators and goldens stay unchanged. A generated frame never advances the 240 Hz kernel, flight recorder, input sampler or audio clock.

## Contracts to implement

- **Capabilities and names.** Query the device, renderer, API, runtime and effect. Record the SDK version apart from the provider version and its origin. Analytical 3.1.6 on NVIDIA is not FSR4. Keep `fsr2_*`, `fsr3_*` and sharpening preferences readable.
- **Version policy.** The candidate's `OPENRC_FSR_IMPLEMENTATION` selects `analytical` (default, 3.1.6), `ml` (4.1.2) or `auto`, and the created context must report the selected ID. Pinning the SDK does not pin a driver-selected effect; accepting one needs an explicit policy and new evidence.
- **SDK migration.** Stage the signed `amd_fidelityfx_loader_vk.dll` and `amd_fidelityfx_upscaler_vk.dll` with matching headers. Keep the SDK 1.1.4 build apart. The adapter requests automatic exposure; do not pass Godot's luminance texture as exposure.
- **AA and scale.** Temporal modes own AA; spatial modes keep suitable AA. Restore saved MSAA and scale 1 on fallback. Use SDK quality queries for new providers and record rounded input sizes: 2/3 is not 0.67. No default Ultra Performance. HUD and menus stay native, and lake and preview viewports stay independent.
- **History.** The engine patch passes viewport reset generations and confirms only after a successful dispatch. Reset on camera, FOV or projection cuts, scene or aircraft replacement, restore or seek, provider or size change, and invalid history. Continuous motion is not a cut. Declare a policy for pause, minimize and long gaps. `reset_physics_interpolation()` alone does not reset the upscaler. Do not reset every frame.
- **Inputs and transparency.** Verify linear HDR and pre-exposure, reversed depth, motion sign, units and jitter, formats, and frame time against the new headers. Keep Vulkan layouts and dependencies. Inspect reactive masks for canopy, propeller, smoke, water, clouds and lightning. Shader motion follows `sim_clock`; never swap in `TIME`.
- **Failure.** Keep the saved request, show a useful reason, and use the Native fallback with restored AA. Latch failures; no endless retries. Destroy only after the GPU finishes. Test missing or wrong DLL, unsupported device, allocation failure, resize, minimize, device loss and shutdown.
- **Frame generation.** Off by default, independent of upscaling, one owner at a time. Reuse AMD's swapchain and integrate device, queue, present, pacing and shutdown in the engine. Use one ID per real frame, increasing by exactly one; a gap invalidates history. Decide how the HUD-free image and the UI combine, then test text, cursor, overlays and pause. The Vulkan driver requests at most one queue per family, so audit queues and lock order first. Frame generation must be able to turn off while the upscaler keeps running. Native + frame generation must request depth, motion and MSAA resolves explicitly. The work crosses Godot's renderer, viewport, compositor and Vulkan driver; a callback inside `FSR3Effect::upscale()` cannot own it.

## Work and status

Order: `00 → 01`; `00 → 02`; `01 + 02 → 03 → 04 → 05`; `03 + correct motion → 06 → 07`; every included feature → `08`. `09` is independent research. Missing Radeon hardware blocks the ML qualification in 04 and 07, not the analytical work, UI or failure tests.

| ID | Work | Status and proof still needed |
| --- | --- | --- |
| VQ-07d-FSR-00 | Freeze app, package, evidence identities and host inventory | Pending: source, engine, runtime and driver receipts at actual 1080p |
| VQ-07d-FSR-01 | SDK 2.4.0 intake in an isolated cache | Partial: intake verified; the analytical sample ran on RTX 3090 with Vulkan validation errors. Needs a clean sample |
| VQ-07d-FSR-02 | FSR2/3 history and render-input contracts | Partial: reset wiring, headless checks and a two-viewport FSR2 render pass. FSR3 reached its counters but failed validation. Needs post-cut motion, previous transforms, lifecycle and fallback |
| VQ-07d-FSR-03 | Move the upscaler adapter to SDK 2.4, analytical 3.1.6 first | Partial: isolated builds, staged runtime, receipts and an editor smoke across five modes. Storage-format warnings remain. Needs paired controls and clean recovery |
| VQ-07d-FSR-04 | ML 4.1.2 with exact provider reporting | Partial: an unsupported request fell back to Native. Needs real ML output on Radeon |
| VQ-07d-FSR-05 | Settings and FSR1 | Pending: persistence, Keep/Revert/timeout/restart/failure, translated text at 100/200%, every launch path |
| VQ-07h-FSR-06 | Analytical frame generation with Vulkan swapchain and UI composition | Pending: extra presents, real-frame counters, correct HUD, resize, minimize, VSync, cap and shutdown |
| VQ-07h-FSR-07 | ML frame generation on Windows 11 and RX 9000 class | Pending: effective identities, call order, pacing and latency |
| VQ-07h-FSR-08 | 1080p qualification, then 1440p/4K, finally 720p, with exports | Pending: the matrix below |
| VQ-07h-FSR-09 | DX12 and ray-tracing inputs for Ray Regeneration; preview Radiance Caching | Pending: written feasibility and an explicit support or defer result |

Resolve the validation findings before promotion or frame generation. Do not combine this work with an engine rebase, a Streamline upgrade, a new default profile or a ray-tracing migration. Keep the old SDK build until the new analytical path and its fallback pass.

## Qualification matrix and acceptance

| Target | Evidence |
| --- | --- |
| Windows / Vulkan / RTX 3090 | Native, stock FSR2, old and new analytical FSR; analytical frame generation if admitted; DLSS and Reflex regression. No FSR4 claim |
| Windows / Vulkan / RX 6000 and RX 7000 | ML 4.1.2 against analytical and native; per-family timing, memory, fallback and driver version |
| Windows 11 / Vulkan / RX 9000 | ML upscaler plus ML frame generation, fallback, real and displayed rates, latency |
| Supported Ryzen APU | The actual device, memory bandwidth, power, heat and sustained 1080p |
| Intel and other tiers | Analytical support, missing-ML behaviour, low-tier cost |
| Linux and macOS stock packages | Native and FSR2 still work, and other choices show a safe unavailable state |
| Windows / DX12, later | A new engine baseline and export before any claim |

Reuse the [VQ numerical and human gates](advanced-graphics.md#numerical-and-human-acceptance) and the [performance collectors](../../research/performance/README.md).

- Output is **actual 1920×1080**. An internal 1280×720 reconstructed to 1080p counts; a 1920×1061 drawable does not.
- Same aircraft, world, tape, camera and device. Within-build comparisons use one binary. At least 10 s warmup + 60 s, three alternating pairs, with cold activation separate.
- 60 Hz gates: p95 ≤18 ms, p99 ≤25 ms, sim/wall 0.99–1.01. Generated FPS cannot close them.
- Randomized moving clips and pilot review at close range, 20/50/100 m and beyond, over both landscapes, day to storm, propellers, smoke, foliage and water.
- Do not promote a mode because GPU time falls while whole-frame time rises.
- Frame generation reports rendered, generated, displayed and dropped frames separately. SDK 2.4's special PresentMon data is DX12 only. Record input-to-photon with its method and uncertainty.
- Exercise cuts, reset, restore, pause, Home/Fly/Workshop, every vehicle route, display changes and failed setup. VQ keeps 20-cycle growth checks; DT keeps 50 cycles and the 30-minute soak.
- Run the reconstruction, preferences, settings, restart and native build tests, and extend `fsr3-smoke.txt` for new providers.

Each finished row links source, engine, SDK and DLL hashes, provider versions, OS, GPU and driver, settings and sizes, results and limits. Package branding is a DT decision: the `windows-nvidia` name does not mean AMD settings are qualified there.
