# Integrated graphics on Intel and AMD, 16 December 2026

**VQ-07d · Engineering research.** Keep the 30 FPS target and 75% ceiling for eligible lightweight Compatibility installations. Spend the next engineering effort on the first transition between scaled and full-size rendering. Check the actual renderer and adapter on AMD before extending recommendations. The [implementation and experiments](#implementation-and-experiments) keep the defaults and move the first scaled draw under the loading cover for eligible 100% launches. The [flight plan](../../../plans/dynamic-resolution.md) and [automatic graphics policy](../../../plans/automatic-graphics.md) own product behavior.

## What the Primis traces show

I reprocessed the 12 launches from the [upper-scale experiment](dynamic-resolution-audit-2026-12-16.md#upper-scale-experiment-on-primis). Five requests crossing 100% were followed by intervals between **246 and 9,300 ms**. Six requests within the scaled range were followed by **17.6 to 24.1 ms** intervals. The largest scaled-only interval overlapping the next 400 ms was 36.7 ms. The long intervals affected both directions. A request to *lower* the quality could interrupt flight for longer than the recovery it was meant to deliver.

| Source digest prefix | Vehicle and target | Requested change | First complete interval after request, ms | Run data verdict |
| --- | --- | --- | ---: | --- |
| `7e91d95e3a47` | Avanti 60 | 100 → 85% | 9300.49 | Ineligible |
| `bb393d9b824c` | Blimp 30 | 100 → 92% | 1985.08 | Ineligible |
| `bb393d9b824c` | Avanti 60 | 100 → 85% | 1217.39 | Ineligible |
| `fbad548772d0` | Avanti 30 | 92 → 100% | 246.39 | Ineligible |
| `fbad548772d0` | Avanti 60 | 92 → 85 → 75 → 67% | 24.09 / 21.58 / 20.19 | Ineligible |
| `f716c1c4b01e` | Avanti 30 | 92 → 100% | 324.82 | Valid |
| `f716c1c4b01e` | Avanti 60 | 92 → 85 → 75 → 67% | 22.45 / 22.42 / 17.59 | Ineligible |

**How to reproduce the reduction.** Use the same four snapshots, each with the blimp at 30 and Avanti at 30 and 60, 1920×1080 output, Compatibility, no limiter or VSync. Verify each raw stream SHA-256 against its retained receipt. Five launches had no qualifying request. From the motion phases of `runtime.json`, take each `dynamic_resolution[].status.observed_usec` for `testing_lower_scale` or `testing_higher_scale`. In the corresponding `frametimes.json.frames.jsonl`, take the first motion interval whose start (`end_usec - wall_usec`) is at or after that timestamp. Divide `wall_usec` by 1,000. For the secondary worst case, include every complete motion interval overlapping the 400 ms after the request, even if it ends later. Exclude entry and confirmation events from this event table. Keep them in whole-run reporting.

**Limits.** These are callback intervals on a virtual display. The timestamp marks a controller observation. It does not measure GPU execution or prove when an allocation finished. The six smaller changes came from just two jet launches. Cache state, controller version, scene, order and time since entry differ. Only one of the seven launches in the table passed the data gate. The contrast motivates a controlled test. It cannot establish a typical stall duration or a causal speedup.

The [six-vehicle comparison](dynamic-resolution-audit-2026-12-16.md#six-vehicle-compatibility-comparison-on-primis) also explains why lowering the floor has low priority. At 75% the blimp and jet delivered 42.03 and 56.33 FPS in motion with the 30 FPS controller. Both cars rejected 67% after insufficient benefit. Their measured physics times alone exceeded a 33.33 ms frame budget. Keep the cars as controls for unnecessary image degradation and investigate their CPU work separately. Preserve the 240 Hz simulation clock.

## What changes at 100%

The [pinned Godot 4.8 beta 2](https://godotengine.org/article/dev-snapshot-godot-4-8-beta-2/) has two relevant mechanisms. A capture can distinguish them.

1. **Buffers can change on every step.** A changed [viewport scale](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_viewport.cpp#L1002-L1013) reconfigures 3D buffers. Compatibility [frees existing resources](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/storage/render_scene_buffers_gles3.cpp#L594-L599), including intermediate, MSAA, back and glow buffers when present. It [disables scaling at equal extents](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/storage/render_scene_buffers_gles3.cpp#L115-L155) and [creates internal color and depth textures on demand](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/storage/render_scene_buffers_gles3.cpp#L172-L236). Drawing in a separate viewport cannot guarantee the flight viewport retains those attachments.
2. **Crossing 100% can change shaders.** Scaling [moves tone mapping into post-processing](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/rasterizer_scene_gles3.cpp#L2203-L2234). At native size, glow, SSAO, color adjustments or a qualifying canvas background can already require that path. Record the actual flag. When it changes, the [scene](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/rasterizer_scene_gles3.cpp#L2617-L2625) and [sky](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/rasterizer_scene_gles3.cpp#L825-L841) select different `APPLY_TONEMAPPING` specializations. A [missing specialization](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/shader_gles3.h#L174-L196) can invoke [GL compilation and linking](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/shader_gles3.cpp#L295-L412). This could explain why the first crossing is unusually expensive. No GL call trace yet attributes the pauses to compilation.

OpenRC has [earlier first-use evidence on this GPU](../../god-test/2026-11-22-linux-uhd630-comparison.md#first-use-freezes-cause-and-gfx-igpu-02). The [preparation notice](../../../../app/render/graphics_preparation.gd) tracks cache identity and explains loading. Its marker cannot prove all flight shader variants are ready. The [crash-effects warmup](../../../../app/render/crash/shader_warmup.gd) already draws selected effects. [Godot's compilation guide](https://docs.godotengine.org/en/4.8/tutorials/performance/pipeline_compilations.html) describes why Compatibility needs actual visible draws for warmup. A [Godot forum report](https://forum.godotengine.org/t/stuttering-when-material-is-first-used-despite-preload/139752) illustrates first-use stutter after resource preload. Treat reports like this as leads only.

## A working diagnostic on the UHD 630

A new isolated rendered check ran the [existing scale probe](../../../../research/performance/flight_resolution_audit.gd) through the [checked runner](../../../tools/shared.md#one-godot-script) on [Primis](../../../tools/primis-testlab.md). It used Godot `4.8.beta2.official.cafc17a19`, Linux, Intel UHD Graphics 630 (CFL GT2), OpenGL 4.6 Core, Mesa `25.0.7-2+deb13u1` and a private Weston Wayland surface at 1920×1080. The checked process completed. The probe reported cadence available, completed GPU feedback unavailable, target 30 and ceiling 75. The low-range pixel check saw **1440×810 → 1286×723 → 1440×810** and rejected the deliberately incorrect 1441×811 grid. The upper-scale check saw **1920×1080 → 1766×993 → 1920×1080**.

The check used an isolated minimal project with the probe and its dependencies. After headless import, use a private profile, a writable capture directory and the pinned engine in the admitted Wayland session. Set the variable on the checked render process only.

```sh
INTEL_MEASURE="frame,start=10,count=12,file=$capture/gpu.csv" \
  python3 tools/godot/run_checked.py --timeout 160 --require-text "UHD Graphics 630" \
  --require-text "DRS audit complete" --require-text "rendered fast" -- \
  "$engine" --path app --audio-driver Dummy --rendering-method gl_compatibility \
  --rendering-driver opengl3 --display-driver wayland --resolution 1920x1080 \
  --script "$PWD/research/performance/flight_resolution_audit.gd"
```

[Mesa's Intel measurement facility](https://docs.mesa3d.org/envvars.html#envvar-INTEL_MEASURE) produced **11 data rows**, frame IDs 10 through 20, all with positive `time_us`. Validate row count, IDs and alignment before pairing with any application timestamps. The first `idle_us` was implausibly large. Skip that initial idle delta. The CSV SHA-256 starts with `af7debe55695cdb2` and the probe source with `b90c84ecd895c673`. These rows establish that capture works. They cover a small synthetic scene with injected timing and readbacks, with no demonstrated alignment to a transition. Weston warned that its FIFO pacing protocol was unavailable. No physical panel, production flight timing or AMD measurement was involved.

For diagnosis, start with frame boundaries, then try `rt` for render-target changes and a short `draw` capture only around the suspect pass. Mesa flushes work to obtain timestamps. Always repeat without instrumentation. These CSV rows lack the configuration and completion identity required by the [flight timing contract](../../../plans/dynamic-resolution.md#feedback-and-transition-contracts). Keep the controller on its existing feedback source.

## Hardware and renderer decisions

The [GPU rows](../../../../app/data/gpu/capability.json), [name lookup](../../../../app/render/gpu_capability.gd) and [policy](../../../../app/render/auto_graphics_policy.gd) describe eligibility. The following is a source review of the working tree at base `c84f04152` including pending graphics changes. The policy and cadence controller SHA-256 prefixes were `a8905fcdf53fa36d` and `c36ad60e4f71b88d`. Only Primis was exercised here. Manual controls require a working Compatibility viewport, an admitted hardware identity, Native bilinear reconstruction and suitable pacing. Fresh profiles and Restore have narrower automatic criteria. Preserve saved overrides.

| Reported device | Expected behavior on stock Compatibility | First useful check |
| --- | --- | --- |
| Intel UHD 630 | Lightweight. Eligible for 30 FPS with 75% ceiling. The [cadence controller](../../../../app/render/flight_compatibility_resolution.gd) can test 67% and restore detail. | Trace the 100% boundary separately with the optional higher ceiling. |
| Intel Iris Xe | The matching integrated row falls inside the lightweight tier. | Log the raw adapter. The generic Iris rule can cover several chips. Check actual API features independently. |
| AMD Radeon Vega numbered iGPU, 610M, 660M | Named rows fall inside the lightweight tier. Vega and 610M throughput estimates are extrapolations. | Prioritize a real 610M or Vega, then a 660M. Test memory configuration, power mode and sustained performance. |
| AMD Radeon 780M | Identified hardware can use the manual controls. Its current score exceeds the lightweight threshold. | Compare the renderer selected by Automatic against Compatibility with matching quality. |
| AMD RX 550 and RX 6400 | Identified discrete cards support manual Compatibility controls. Both exceed the lightweight discrete cutoff. | Use the RX 550 as an older low-end control. Record dedicated memory pressure separately. |
| Generic Radeon, Mesa Renoir, Rembrandt, Phoenix or Raphael/Mendocino | A family-only or unknown result blocks Compatibility adaptation. Software devices are also excluded. | Collect the exact OpenGL and Vulkan strings, driver, PCI identity where available and lookup receipt before adding a specific match. |

The separate experimental completed-frame route can recommend an 85% ceiling. On the stock lightweight Compatibility route the ceiling remains 75%. A manual 100% ceiling can add 92% when pacing allows. With VSync disabled and sufficient headroom the controller starts at 92%. Neither 30 nor 60 is a guaranteed delivery rate or a frame limiter.

The [previous UHD 630 ladder](../../god-test/2026-12-04-automatic-defaults-uhd630-rtx3060ti.md) measured roughly +7.1 ms going from 75% to 100%, +3.6 ms for 2× MSAA and +5.5 / +17 ms for Mobile / Forward+ at 75%. Each of several smaller daylight settings cost under 1 ms at that study's precision. This makes switching renderer solely to unlock an upscaler a poor first bet on this GPU. Those differences belong to the earlier shared-host scene.

## Technologies worth testing

| Technique and source | Applicability and decision |
| --- | --- |
| Intel [Gen9 graphics guide](https://cdrdv2-public.intel.com/671201/graphics-api-performance-guide-2-5.pdf) and [dynamic-resolution sample](https://github.com/GameTechDev/DynamicResolutionRendering/blob/master/Dynamic%20Resolution%20Rendering%20Update/DynamicResolutionRendering.cpp#L657-L667) | Inspect render-target switches, unnecessary clears and synchronous readbacks. Intel's D3D11 sample reserves targets and changes the active viewport. If repeated allocations dominate, prototype reuse inside the renderer. Cost the retained memory, partial clears, depth, edge sampling and UV transforms. A 1920×1080 pair at four bytes each for color and depth alone occupies about 15.8 MiB before overhead. |
| AMD [Ryzen integrated graphics guide](https://gpuopen.com/learn/ryzen-performance/) | Budget shared memory and sustained power. Check which shadow, volumetric and AO passes actually run before reducing quality. Low already disables MSAA and uses projected shadows. Verify attachment formats in the capture before estimating savings from a narrower buffer. A 32-bit to 32-bit change saves no nominal bytes. |
| AMD [Contrast Adaptive Sharpening](https://gpuopen.com/fidelityfx-cas/) and [Codemasters' F1 2019 integration](https://gpuopen.com/learn/integrating-fidelityfx-ego-engine/) | Best candidate for a later clarity comparison. CAS can scale and sharpen together. The EGO implementation uses compute and linear input before UI. [Godot's GLES discussion](https://github.com/godotengine/godot-proposals/issues/1519) explains the porting cost. Investigate replacing the existing final scale pass, preserving the correct color conversion and native HUD. Start with identical 75% inputs. |
| AMD [FSR 1](https://gpuopen.com/manuals/fidelityfx_sdk/techniques/super-resolution-spatial/) and [OpenGL ES example](https://github.com/elecro/FSR-GLES-Demo/blob/master/src/main.cpp#L14-L60) | FSR 1 expects well-antialiased, tone-mapped, perceptual input. The sample dispatches compute for EASU reconstruction and RCAS sharpening. Low has MSAA off. [Godot's built-in FSR modes](https://docs.godotengine.org/en/4.8/tutorials/3d/resolution_scaling.html) require Forward+. [Godot developers](https://github.com/godotengine/godot/issues/70142) discuss how extra passes can consume savings near native resolution. Benchmark the complete pipeline. |
| [Intel XeSS SR](https://github.com/intel/xess/blob/main/doc/xess_sr_developer_guide_english.md#requirements), [AMD FSR 2](https://gpuopen.com/fidelityfx-superresolution-2/) and [newer AMD ML upscaling](https://gpuopen.com/learn/amd-fsr-sdk-2-4-rx-6000-ryzen-apus/) | Intel lists Windows x64 and Iris Xe or later for its Intel DX12/Vulkan paths. Primis runs UHD 630 under Linux OpenGL. Temporal reconstruction needs motion, depth and history handling, including cuts and changes of scale. AMD lists specific newer APUs for ML upscaling. Verify each SKU. Keep these experiments separate from [OpenRC's fixed reconstruction options](../../../../app/render/reconstruction.gd). |
| Intel [CMAA2](https://www.intel.com/content/www/us/en/developer/articles/technical/conservative-morphological-anti-aliasing-20.html) and [Xe-LP variable-rate shading](https://www.intel.com/content/www/us/en/developer/articles/guide/lp-api-developer-optimization-guide.html) | CMAA2 is a compute antialiasing reference. Hardware VRS requires a suitable newer GPU and API. Both carry substantial integration risk for this OpenGL path. Coarse shading over a distant aircraft risks losing the pilot's main cue. |
| [Radeon Boost](https://www.amd.com/en/products/software/adrenalin/radeon-boost.html), [Radeon Super Resolution](https://www.amd.com/en/resources/support-articles/faqs/DH3-040.html) and Valve [gamescope](https://github.com/ValveSoftware/gamescope) | Windows driver features depend on supported hardware, titles or display modes. Linux gamescope offers a whole-output FSR comparison. Keep driver scaling disabled in the baseline. Scaling the presented image can soften menus and HUD, and the game may still be presenting at 1080p while its 3D scene is smaller. |

### What to measure beyond resolution

- **Shader coverage.** The [Android port of The Witness, slide 11](https://developer.download.nvidia.com/assets/gameworks/downloads/regular/GDC17/thewitness-android-post-mortem-GDC17-FINAL.pdf#page=11) narrowed warmup to used permutations. Inventory actual variants for sky, field, aircraft and transparencies. The community [Shader Stutter Tracker](https://github.com/RobolabGs2/shader-stutter-tracker) is an optional diagnostic. Review its cache deletion and screenshot defaults in a disposable profile before use. Check dynamic scene coverage.
- **Driver waits.** [Galactic Civilizations III](https://www.intel.com/content/www/us/en/developer/articles/case-study/removing-cpu-gpu-sync-stalls-in-galactic-civilizations-3.html) stalled during repeated dynamic buffer updates. Correlate CPU waits with GPU work and the first dependent draw. Do not add `glFinish` or a per-frame screenshot to the controller.
- **Overdraw and draw grouping.** [Factorio removed expired smoke draws](https://www.factorio.com/blog/post/fff-281) and [found hardware-dependent results from alpha discard](https://www.factorio.com/blog/post/fff-264). Count invisible effects and screen coverage first. [Godot culls a MultiMesh as a unit](https://docs.godotengine.org/en/4.8/classes/class_multimesh.html). OpenRC [already partitions trees](../../../../app/render/field_tree_detail.gd). Compare visible cells, submitted instances and CPU submission time before merging them. Preserve obstacle silhouettes.
- **Sampler quality.** The pinned [GLES3 configuration](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/storage/render_scene_buffers_gles3.cpp#L115-L129) leaves viewport mip bias commented out. [Issue 114985](https://github.com/godotengine/godot/issues/114985) records the limitation. Verify effective material samplers before offering a sharpening control.

### Tool choices

For Linux Intel and AMD, enumerate counters with [Mesa's Gallium HUD](https://docs.mesa3d.org/envvars.html#envvar-GALLIUM_HUD) set to `help` and inspect support for `GALLIUM_HUD_DUMP_DIR`. Use [RenderDoc](https://github.com/baldurk/renderdoc/blob/v1.x/README.md#api-support) for attachments and pass state after checking capture on the selected display backend. [Intel GPA](https://www.intel.com/content/www/us/en/developer/tools/graphics-performance-analyzers/overview.html) has reached its final release. On AMD, [Radeon GPU Profiler](https://gpuopen.com/manuals/rgp_manual/) lists DX12 and Vulkan on supported RDNA hardware. For OpenGL, [Radeon GPU Analyzer](https://gpuopen.com/rga/) can inspect shaders offline, with a legacy-driver requirement for Vega. Static instruction counts cannot establish end-to-end frame cost.

## Experiment design and remaining controls

1. **Isolate the transition. High return, small diagnostic change.** Freeze one representative rendered camera and workload in a dedicated test. Compare 100 ↔ 92%, 99 ↔ 91%, 92 ↔ 85% and unchanged-scale controls. The 99% case is a laboratory control to keep the scaled path active. Verify actual pixel dimensions and post-processing flags. Use the same flight viewport, one scale writer and both directions. Repeat each sequence at least three times with order reversed across runs. Separate the first draw, same-process repeats and restarts with warm caches. Isolate Godot and [Mesa cache directories](https://docs.mesa3d.org/envvars.html#envvar-MESA_SHADER_CACHE_DIR) independently. Never clear player caches.
2. **Follow the measured cause.** Align the request, subsequent draw and CPU timeline with shader compile, link, binary restore, texture creation, framebuffer attachment and waits. If new variants dominate, draw only the missing variants behind loading and measure time to pilot control. If allocation dominates repeat runs, compare Intel-style reuse against the stock path under a memory budget. If neither dominates, inspect scene loading, readbacks, compositor pacing and CPU scheduling. Keep 92% fixed as a diagnostic control. Avoid a permanent 99% workaround or forcing an extra effect to change shader selection.
3. **Measure portable gains. High return, moderate device effort.** On the UHD 630 and a named AMD APU, record exact driver, RAM channels and speed, power profile, thermal state, renderer, output and backend. Compare fixed 100/92/85/75/67% against adaptive 30 and 60 on matched commands and views. Use the blimp, jet and Ugly Stik first, then the Extra, Corsair and one car control. Alternate order. At 75% each axis, 56.25% of full-size scene pixels remain before rounding. At 67% the fraction is 44.89%. Measure the actual gain after full-output work. If timings stay flat, profile CPU, geometry and fixed-cost passes.
4. **Test image quality only after timing is stable.** Compare bilinear and a candidate filter at equal actual inputs, then equal total frame cost. Use lossless crops and motion on a physical 1080p display with VSync. Inspect distant wings, orientation, wires, runway markings, propellers, trees, text, halos, shimmer and camera cuts. Repeat above 1080p before 720p. Keep 2D at output size. Reject any reduction that hides necessary pilot cues.

**Decision rule.** For every candidate report loading time, entry interval, full-flight and motion-only p50/p95/p99, worst pause, time over the 33.33 or 16.67 ms target, transitions, reversals and peak memory. Keep failed runs visible. Require repeatable improvement beyond run-to-run variation on uninstrumented runs, valid flight and timing receipts, stable simulation and physical readability before widening defaults. A stable final five seconds cannot qualify a flight that froze at entry.

## Implementation and experiments

**VQ-07d follow-up.** [AppRoot](../../../../app/app_root.gd) prepares a real scene draw at the next smaller size during eligible covered launches at a 100% ceiling. The [Compatibility controller](../../../../app/render/flight_compatibility_resolution.gd) owns the temporary write. An unpaced 92% flight keeps the same attachments into play. Paced entries restore and draw at 100% while still covered. This moves setup into the cost of launching. A first draw cannot prepare objects that appear only later. The 75% automatic path already uses scaled rendering and skips the extra draw.

A long first contiguous interval on a live native transition now defers optional repeat attempts for one 60 s evidence lifetime. The [transition rules](../../../plans/dynamic-resolution.md#feedback-and-transition-contracts) still allow reductions, rollbacks and recovery below 100%. The controller uses no GPU readbacks. Stock Godot still reconfigures buffers on a real change of size.

### Flight comparison

Primis, Intel UHD 630, Godot 4.8 beta 2, Mesa 25.0.7, private Weston/Xwayland, no physical panel. Use the [GOD TEST launcher](../../../../tools/godtest/README.md) with the [upper-scale workload](dynamic-resolution-audit-2026-12-16.md#upper-scale-experiment-on-primis), Automatic graphics, Low scene detail, Classic sky, 1920×1080 borderless Compatibility/OpenGL, rendered-frame intervals and no capture. The jet and Ugly Stik use two consecutive smoke recoveries with native physics. The 5 m blimp uses eight seconds of cruise with the GDScript reference. Uncapped, VSync disabled and a 100% ceiling unless noted.

Each result uses the whole loading phase, the first callback tagged to motion including the entry boundary, then all intervals wholly inside motion. The p95 is nearest rank. Data verdicts cover cadence evidence. A valid short run is still a single screen. Source SHA-256 prefixes were `4e7cf41a6c0ab6` for the baseline, `9576a668c209a2` for the initial covered draw and `47c426e07f2b33` for the final candidate. Final controller SHA-256 starts with `491d937319ed9bcf`.

| Build, vehicle and target | Load s | Entry ms | Motion FPS | p95 ms | Worst ms | Data | Raw stream SHA-256 prefix |
| --- | ---: | ---: | ---: | ---: | ---: | --- | --- |
| Base Avanti 30 | 31.86 | 6330.54 | 26.31 | 27.70 | 5167.29 | Ineligible | `a9b70cf41b9c` |
| Base Avanti 60 | 11.23 | 1068.80 | 53.96 | 21.63 | 832.35 | Ineligible | `498f01c4fcd2` |
| Initial Avanti 30 | 10.38 | 11.09 | 37.72 | 27.76 | 783.89 | Ineligible | `1a85eb21d5c6` |
| Initial Avanti 60 | 9.48 | 10.55 | 54.47 | 21.65 | 701.87 | Ineligible | `1ccaa6418a1c` |
| Initial blimp 30 | 5.87 | 43.48 | 31.58 | 33.72 | 95.74 | Valid | `399455332414` |
| Final Avanti 30 | 9.50 | 10.09 | 39.73 | 27.41 | 662.43 | Valid | `951b0d5bb2e4` |
| Final Avanti 60 | 9.41 | 10.40 | 54.76 | 21.62 | 675.97 | Ineligible | `8bef7a72a4b5` |
| Final blimp 30, VSync and cap 30 | 5.60 | 41.75 | 26.79 | 37.18 | 759.77 | Valid | `2ad0e2f74fbb` |
| Final Ugly Stik 30, 75% ceiling | 9.34 | 11.16 | 60.81 | 18.38 | 939.36 | Ineligible | `25c60eeb55e3` |

The first baseline launch had unusually slow startup and loading. The runs share a host, differ in cache state and occurred in build order. Use the entry intervals as evidence of where work occurred. These samples cannot establish a causal FPS improvement. Both baselines and both initial jet runs lacked reliable cadence coverage. Keep those failures visible.

**Final Avanti.** The loading receipts recorded the same current camera across the requested 92% draw, waiting 783.38 ms at 30 and 823.66 ms at 60. This measures a draw boundary. The earlier grid probe independently checked pixel dimensions on a test surface. At 30, the controller requested 100% after 7.08 s and confirmed it after 11.06 s. The first complete interval following that request was still **242.56 ms**. The status recorded the new retry delay. At 60, the controller kept 85%, 75% and 67% in sequence. The first window discarded two intervals totaling 289.33 ms and failed the coverage gate. The mean including entry was 54.78 FPS. Neither run establishes smooth 60 FPS flight.

**Other vehicles.** With VSync enabled and a 30 FPS cap, the blimp began at 100%, kept 85% and traveled 17.02 m with minimum clearance 5.29 m. The first complete interval after the downstep was 57.44 ms. The worst interval preceded it. A valid trace does not mean the target held. The activity driver omits the covered draw receipt, so this run verifies the active ladder and cannot independently time the covered restoration. The Ugly Stik stayed at 75%, skipped preparation and had three unreliable windows. All nine launches completed without focus loss or engine errors. Each reported three scenery texture UID fallbacks. Two of the four final runs passed the data gate. Do not generalize from the virtual compositor to a physical display.

### Reusing a target

The [buffer experiment](../../../../research/performance/igpu_buffers.gd) uses one synthetic spatial quad. Run it once with `-- --stock` and once without user arguments. Stock first use at 100% took 199.23 ms including initial scene setup, then 28.01 ms on the first 92% draw. Subsequent 100 ↔ 92% changes took 1.52–3.09 ms. Alternating 99 ↔ 91% and 92 ↔ 85% stayed within 2.88–3.54 ms after setup. Repeating 92% took 3.16–3.46 ms. These wall intervals do not identify driver calls. Resizing the simple scene alone did not reproduce multi-second pauses.

The second mode compares actual SubViewport resizing with a persistent 1920×1080 allocation, centered active rectangle and clamped sampling. Both paths use the same presentation shader. The grid shader checks raster dimensions and the output check samples the center and four corners. Eight cycles of 100 → 85 → 75 → 85% deliberately stress changes every frame. Each block contains 32 measured draws after eight warm draws. Readbacks occur outside timing.

| Block order | Median ms | p95 ms |
| --- | ---: | ---: |
| Resize | 2.458 | 3.012 |
| Retain | 2.574 | 3.153 |
| Retain | 2.625 | 3.242 |
| Resize | 2.424 | 3.231 |

Retaining the larger allocation did not lower median time. Keep this prototype outside production. It models a full-screen surface with a full-target clear and cannot establish how a native renderer would handle depth, post effects or partial clears. The first stock test leaked an unused viewport at exit. Creating it only for the second mode fixed the checked run. The numbers above use the clean repeat.

### CAS at 75%

The [CAS experiment](../../../../research/performance/igpu_cas.gd) adapts [AMD's scaling filter](https://github.com/GPUOpen-Effects/FidelityFX-CAS/blob/master/ffx-cas/ffx_cas.h) to a fragment shader with 12 samples, green-channel weights and exact arithmetic. The file retains the MIT notice. The same synthetic 1440×810 linear SDR chart feeds both paths. Both convert to sRGB and draw the one-pixel white HUD line afterward at 1920×1080. The green-channel edge checks matched the expected 201 for bilinear and 206 for CAS. The line stayed one pixel wide.

| Bilinear crop | CAS crop |
| --- | --- |
| ![Bilinear aircraft silhouettes and diagonal](igpu-bilinear-75.png) | ![CAS aircraft silhouettes and diagonal](igpu-cas-75.png) |

Each block uses eight warm draws and 32 measured intervals. Mean wall times were 1.828, 4.169, 4.255 and 1.742 ms in bilinear, CAS, CAS, bilinear order. **CAS added 2.43 ms** on average in this chart. Edges look stronger and the diagonal has visible steps. This custom bilinear control includes color conversion. It cannot price an integrated flight pass. Keep CAS out of Automatic pending a cheaper implementation and physical readability tests.

Reproduce both probes through the [checked runner](../../../tools/shared.md#one-godot-script) in an imported minimal 1920×1080 project, using the pinned editor, private Xwayland and `--rendering-method gl_compatibility --rendering-driver opengl3 --display-driver x11 --resolution 1920x1080`. Pass an absolute script path. Require the adapter line and the relevant completion marker (`Stock audit complete`, `Buffer audit complete` or `CAS audit complete`). Set `OPENRC_CAS_OUT` to an empty private directory to regenerate the two crops. The scripts disable VSync. Buffer and CAS source hash prefixes were `fdd4408f4d6e063d` and `ee9f13fd9cfff525`.

### AMD coverage

The [28 synthetic checks](../../../../app/tests/test_amd_dynamic_resolution.gd) passed for the named Vega 8, 610M and 660M profiles, 780M manual selection, and conservative fallback for unknown or ambiguous Radeon identities. They exercise lookup, recommendations, reconstruction and controller activation on a headless viewport. The available hosts did not expose these AMD GPUs. No AMD driver string, performance, thermal or visibility claim follows. Run the same fixed and adaptive flights on physical AMD devices before changing detection or defaults.

### Verification scope

The checked runner passed the [127 cadence checks](../../../../app/tests/test_flight_compatibility_resolution.gd), [activity routing including simulated focus loss during preparation](../../../../app/tests/test_activity_dynamic_resolution.gd), [flight policy](../../../../app/tests/test_flight_resolution_policy.gd), [38 timing lease checks](../../../../app/tests/test_render_timing_lease.gd), [215 GPU checks](../../../../app/tests/test_gpu_capability.gd), [293 display preference checks](../../../../app/tests/test_display_preferences.gd), [48 cancellation and handoff checks](../../../../app/tests/test_flight_loading_cancel_wait.gd) and [73 loading checks](../../../../app/tests/test_flight_loading.gd) in addition to the AMD cases. The focused tests cover ownership, paced restoration, expiry of the native retry delay and rollback after an expensive change. They cannot prove presentation smoothness on hardware. The staged jet results above retain the remaining stalls and ineligible runs.
