# Dynamic resolution audit · 16 December 2026

VQ-07d / PT / UI · OpenRC Simulator main `a10ef84bb2bf40d9c6a7e4c9c28642ef433925ad` · [Implementation and improvement plan](../../../plans/dynamic-resolution.md)

The audit through [Final assessment](#final-assessment) describes the pre-change build. The [implementation follow-up](#implementation-follow-up) records the first correction. The [low-end revision](#low-end-revision-on-primis) evaluates the stock option. The [game implementation review](#lessons-from-game-implementations) covers the subsequent retry and GPU changes. See the [six-vehicle screen](#six-vehicle-compatibility-comparison-on-primis) for the 75% comparison and the [upper-scale experiment](#upper-scale-experiment-on-primis) for a 100% ceiling.

**Verdict.** The stock app can lower and restore 3D resolution on selected Compatibility devices. We verified both changes on an Intel UHD 630. On that same GPU, switching to stock Mobile/Vulkan eliminated adaptation. Stock Mobile/Metal on the M1 also used fixed resolution. The experimental engine supplied completed Vulkan frames on the Intel GPU. **No configuration in this audit passed a complete adaptive flight, readability and package comparison.**

Keep the current scope experimental. Fix the cadence controller's recovery decisions before expanding automatic enrollment. For a pilot who values consistent aircraft edges, compare with the highest fixed scale that meets the target in the demanding part of the flight. The [December flight evidence](#what-real-flights-establish) makes the UHD 630 the first candidate for that comparison.

## How to tell what is running

1. Start from Home. In Settings → Display, check the renderer, reconstruction, 3D render scale, frame limit, VSync and Dynamic resolution (experimental). For an eligible Intel Compatibility path, select Native, 75%, 30 FPS and Keep. The target requests adaptation. The frame limiter is a separate control. Off keeps the saved scale.
2. Start an Ugly Stik flight and allow loading and passive calibration to finish. [AppRoot](../../../../app/app_root.gd) checks the saved target and chooses the completed GPU source first, then Compatibility. Its `_tick_flight_dynamic_resolution` also covers helicopters and prepared car, airship and drone sessions. A direct launch can bypass this Home flow. Home has its [own budget](../../../../app/render/home_render_budget.gd).
3. For a developer check, inspect [Reconstruction.describe](../../../../app/render/reconstruction.gd) on the root window after an active controller tick. In AppRoot the expression is `Reconstruction.describe(get_viewport())`. The player menu does not expose this full diagnostic. Check the resolved provider, target, configured scale and `dynamic_resolution` state and reason. Cadence publishes `source=rendered_frame_interval`. A lower trial can be reversed. On the GPU route, wait for a newer generation and matching input/output before counting a change. A missing status can mean inactive, Off or unsupported. Opening Settings can itself suspend observation.
4. Pause, resume and switch Off. Check the saved ceiling and owner. The controller changes the main viewport's internal 3D scale. The output canvas and 240 Hz simulation contract stay independent. A distant aircraft can lose visible detail even when text stays sharp. This audit did not test simulation replay or HUD clarity.

[Settings](../../../../app/ui/settings_screen.gd) offers Off, 30, 60, 90 and 120 FPS. Both controllers require an effective Native bilinear policy and at least two distinct usable sizes. A positive cap below target or known VSync refresh below target after rounding up blocks startup. Settings checks source, provider and nominal floor before runtime checks the actual ladder and limits. A saved target alone cannot diagnose the outcome.

### Device and renderer matrix

| Device and path | Availability and selection | Strongest evidence |
| --- | --- | --- |
| PRIMIS, Intel UHD 630, Debian 13, Mesa 25.0.7, stock OpenGL 4.6 Compatibility | Cadence available, GPU source absent. Automatic policy returned 30 FPS, Native ceiling 75%. | New 1080p rendered downstep and upstep with injected intervals, plus a separate live CPU-delay control. Virtual Weston output. |
| Same machine, stock Mobile/Vulkan 1.4.305 | Neither source available. Automatic returned fixed 75%. | New 1080p fixed-scale shader check. Changing graphics API alone can remove the option. |
| Same machine, patched Mobile/Vulkan | Completed source available. Manual scale changes produced fresh matching generations. | New producer check. Earlier [synthetic adaptive test](dynamic-resolution-primis-2026-11-22.md) exercised GPU pressure and recovery. |
| Ángel, Apple M1 Air, macOS 27.2.1, stock Mobile/Metal 4.0 | Neither source available. Auto resolved Native at 1920×1080 and MetalFX Spatial Quality at 2560×1600. Saved Native ceiling defaults to 100%. | New policy and fixed Native raster checks on AC. No proof of MetalFX execution, drawable extent or physical presentation. |
| Ángela, M1, patched Mobile/Metal 3 | Completed source demonstrated with Native. Automatic can prefer fixed MetalFX Spatial on Retina. | [November native-panel shader study](dynamic-resolution-angela-2026-11-22.md). Different Mac, driver path and engine. |
| DEVIL, Windows RTX 3090 | Stock RTX 3090 fails the lightweight gate. Patched Forward+/Vulkan supplied GPU samples. | [Synthetic 4K pass](dynamic-resolution-rtx3090-2026-11-22.md), [failed flight integration](dynamic-resolution-flight-experiments-2026-11-22.md#windows-flight-integration-screen). No fresh Windows flight here. |
| RTX 3060 Ti, other powerful GPUs, unidentified adapters and software rendering | Stock Compatibility excludes these examples. Stock Forward+ and Mobile lack the experimental methods. | Policy inspection. No blanket finding about custom drivers or unknown packages. |

The [capability table](../../../../app/data/gpu/capability.json) has **61 of 317 rows** passing the Compatibility hardware rule when treated as matched rows. [Lookup](../../../../app/render/gpu_capability.gd) normalizes the actual adapter name and applies the correction factor. [Policy](../../../../app/render/auto_graphics_policy.gd) excludes unmatched, family-only and software rows. It accepts corrected relative throughput below 0.04, or below 0.10 for non-Apple integrated rows. Examples include UHD 620/630/770, Iris Xe, Radeon Vega 8, Steam Deck and GT 710. A row can cover several products. The count says nothing about driver support, installation share or tested machines.

The GPU route checks three methods on the running RenderingServer and viewport capability. A command-line flag or GPU brand cannot add them. Manual eligibility differs from [first-run selection](../../../plans/automatic-graphics.md). When supported, an integrated GPU or an identified low-end discrete/laptop GPU can receive a 30 FPS target with an 85% ceiling. A fixed upscaler owns its input size. FSR, DLSS and MetalFX modes currently exclude live scale changes.

## New experiments

The [audit probe](../../../../research/performance/flight_resolution_audit.gd) loads production policies without launching a vehicle. It uses a full-screen 3D quad with linear UVs. At the center, the reciprocal UV derivative estimates pixels per axis. Two shader channels compare the rounded dimensions with the expected grid. We read back the output after five draws. A deliberately wrong expectation of one extra pixel on each axis produced black. Matching dimensions produced yellow. This independently checks raster density at one point. It cannot establish the allocation size, presentation timing or effective resolution in a complex flight.

| Rendered test | Recorded observations | Interpretation |
| --- | --- | --- |
| PRIMIS, stock Compatibility | At 1920×1080 output, rejected 1441×811, matched 1440×810 → 1286×723 → 1440×810. Manual 100% matched 1920×1080. | Real draw counter, injected clock. 180 calls at 40 ms, 140 at 32 ms and 550 at 20 ms led to `testing_lower_scale`, `trial_kept` and `testing_higher_scale`. The higher trial was observed before settlement. |
| PRIMIS, stock Mobile | Same negative control. Matched 1440×810 and 1920×1080 manually. | Fixed scaling works without either feedback source. |
| PRIMIS, experimental Mobile | Frame IDs 2, 4, 6. Generations 3, 4, 5. Input 1920×1080 → 1632×918 → 1920×1080. Output constant 1920×1080. GPU durations 2722.917, 3095.249 and 3194.666 µs. | [Producer probe](../../../../app/tests/probe_completed_gpu_frame.gd) on Xwayland. Three startup frames confirm identity only. They cannot measure speedup. |
| Ángel, stock Mobile | Requested 2560×1600 window, rejected 1921×1201, matched 1920×1200 and 2560×1600 manually. One fullscreen launch captured 1920×1080 during startup, another earlier run saw 2880×1800. | The system identified a 2560×1600 built-in panel. Godot reported a 2880×1800 screen. A fullscreen request does not establish settled output. The probe queried Auto, then explicitly used Native for the grid test. |

At 1080p the stock Intel step saves **236,622 of 1,166,400 internal pixels per frame** (20.3%). It also reduces a 30-output-pixel feature from roughly 22.5 to 20.1 internal pixels across. These are geometric estimates. Draw submission, shadows, simulation, other viewports and output-resolution work can limit the benefit. A 20.3% pixel reduction does not predict a 20.3% frame-time reduction.

### Recovery can move in the wrong direction

[Cadence sampling and decisions](../../../../app/render/flight_compatibility_resolution.gd) use p75 of accepted intervals. At 30 FPS the budget is 33.33 ms. Two windows above 35 ms permit a downstep. The next trial needs at least 5% improvement. Three windows below 26.67 ms and 12 s dwell permit recovery. Each window needs 60 accepted intervals and 2 s of accepted time. The first two controls start after a successful 75% → 67% trial. The other two start at the 75% ceiling.

| Input | Actual controller response | Risk |
| --- | --- | --- |
| Repeat 20, 20, 20, 200 ms | Tried 75% at interval 474. Intervals over 133.33 ms vanish from the decision sample. | The cycle averages 65 ms per frame, about **15.4 FPS**. Accepted p75 is 20 ms. The controller infers headroom during serious stutter. Even including all samples in p75 alone would miss this exact 25% tail. |
| 1,000 intervals at 33,333 µs | Held 67% throughout roughly 33 s. | A 30 FPS limiter or evenly paced target can conceal spare capacity. The same issue applies to a 60 FPS target at a steady 60 Hz. This fixture proves the decision rule. Physical VSync behavior needs its own test. |
| 300 contiguous 200 ms intervals at 30 FPS target | Still at 75% with reason `warming` after 60 simulated seconds at 5 FPS. | Every interval exceeds the cutoff. A sustained overload cannot fill a single window. Cadence alone cannot identify the cause. |
| Real clock, real draws, 46 ms of deliberate CPU sleep removed at the lower request | On PRIMIS, requested 67% at 8.687 s, kept it at 12.671 s, tried 75% at 20.733 s. | The geometry and shader stayed constant. Removing the CPU delay coincided with rendering fewer pixels. A before/after gain alone cannot attribute the gain to scale. The clock readings are specific to this control. |

A rejected downstep restores the preceding rung and parks until reset. That rung can lie below the saved ceiling. Two adjacent levels can also fall in the same refresh interval even when a third would help. Test this hypothesis on a physical display before changing the retry limit.

### Completed GPU feedback can arrive too late

The [GPU policy](../../../../app/render/flight_resolution_policy.gd) checks identities and pairs GPU duration with the interval between recordings. A high sample needs over 90% of the budget and at least 75% of the interval. A low sample needs under 75% of the budget and an interval at most 110% of budget. With 120 samples, 13 high pairs suffice for a high window and 108 low pairs for a low window. Long CPU intervals can suppress a reduction. Missing sequence numbers clear accumulated evidence.

For perfectly contiguous, zero-age synthetic samples with GPU duration 96% of each interval, the first **request** arrived as follows. Elapsed time starts at controller creation. Confirmation adds further delay.

| Target | Interval | Sample | First request |
| ---: | ---: | ---: | ---: |
| 60 FPS | 16,667 µs | 363 | 6.050121 s |
| 30 FPS | 33,333 µs | 240 | 7.999920 s |
| 30 FPS | 50,000 µs | 240 | 12.000000 s |

The two-window requirement interacts with the 120-sample minimum, 2 s span and 5 s dwell. Decisions occur at window boundaries. A controller already running before a burst has different latency. The [Ángela pulse study](dynamic-resolution-flight-experiments-2026-11-22.md#e2-pulse-screen-on-angela) confirmed a reduction 3.92 s into a 5 s pulse and restored full resolution 10.93 s into the light gap. Most of the visual penalty fell in the easy section.

The [engine patch](../../../../tools/graphics/dynamic_resolution/completed_viewport_gpu.patch) timestamps recording. The 100 ms age limit includes time before the app sees the result. An invalid or stale report can retire the controller. A change must return a fresh matching extent in a newer generation within 1 s. [FlightDynamicResolution](../../../../app/render/flight_dynamic_resolution.gd) saves the first confirmed frame for a generation. Its timestamp cannot serve as a continuous freshness signal. Record latest accepted age separately.

## What real flights establish

The [4 December UHD 630 study](../../god-test/2026-12-04-automatic-defaults-uhd630-rtx3060ti.md#uhd-630) adds evidence beyond the November startup and pause test. On a different shared Linux host at 1080p, native Ugly Stik orbits recorded 35.2–36.5 FPS with adaptation settling at 67%, against 31.6–33.2 FPS at fixed 75%. The host had concurrent GPU work and up to 15% variation between tours. The measurements predate the merged aircraft lighting. They warrant a repeat with fixed 67%, a common tape and transition tails. They cannot establish superiority to the best readable fixed scale.

The [November cross-device comparison](dynamic-resolution-flight-experiments-2026-11-22.md) showed fewer late callbacks than fixed 100% under heavy synthetic load on all three GPUs. Fixed 85% had zero late callbacks in the matched heavy rows. In the Windows flight, the private executable missed native admission and used reference physics. Removing passive calibration as a confounder still left stale feedback after 102 ms. The first Windows task is to qualify a matching engine and native kernel and trace sample age.

## External engineering review

**32 investigations for VQ-07d, reviewed 16 December 2026.** Each starts with an engineering question and ends with a test or a reason to defer a change. The sources cover eight academic papers, implementation examples, API contracts, vendor guidance and experimental design. The 44 external links include code from 13 GitHub repositories. Some questions share a dataset or engine. Only the [OpenRC experiments](#new-experiments) and linked host records describe measured simulator behavior.

The review addresses five decisions in the [improvement sequence](../../../plans/dynamic-resolution.md#improvement-sequence). First determine what the pilot must see. Then compare controllers on valid observations, verify when images reach the display, measure resize cost and keep each reconstruction provider within its contract. GitHub links identify the code revision examined. Vendor API availability still needs verification on the installed engine and export.

### Pilot perception and experimental design

| Question | Evidence and limits | OpenRC action |
| --- | --- | --- |
| **01. Should a higher frame rate always win?** | [Debattista et al., Computer Graphics Forum](https://wrap.warwick.ac.uk/id/eprint/92908/) compared spatial and temporal quality in three experiments with 26, 24 and 25 participants. Lower-resolution 60 FPS often beat higher-resolution 30 FPS, but the preferred allocation changed with the budget. | Run a separate blinded preference comparison for frame rate versus resolution. Hold the target fixed when evaluating the controller itself. Avoid a universal FPS crossover. |
| **02. Does predictable motion change the tradeoff?** | [Denes et al., ACM TOG 2020, experiments 4–5](https://www.gdenes.com/media/publications/sg20_paper.pdf) modeled velocity, predictability and display limits. Their adaptive refresh and resolution method did not establish a significant advantage in the first-person 60 Hz comparison. | Separate a predictable bank, abrupt camera turn and distant crossing. Record screen-space speed and viewing distance. Their variable-refresh result cannot establish a floor on a fixed-refresh panel. |
| **03. Where does detail disappear first?** | [Jindal et al., ACM TOG 2021](https://www.repository.cam.ac.uk/items/8001a1ac-fbd7-4568-b7bc-e1491f9f82e9) used texture, motion, luminance and effective resolution for local shading and refresh decisions. The [validation](https://www.cst.cam.ac.uk/~rkm38/pdfs/jindal2021_ALSaRR.pdf) involved 12 participants. Local shading differs from resizing the whole view. | Score wings, tail, propeller and landing lights against sky, trees and runway separately. A global image score can conceal failure on a small aircraft. Defer variable-rate shading. |
| **04. Can mean FPS describe a flight?** | [Liu et al., CHI 2023](https://web.cs.wpi.edu/~claypool/papers/frame-variation-chi-23/) induced frame variation in three games with 33 people. The low frame-rate floor predicted experience better than the average in that sample. | Retain the complete interval series and frame-time spread. Define any derived FPS floor by its exact estimator. Never average instantaneous reciprocals to estimate delivered FPS. |
| **05. Does that floor generalize?** | [Xu and Claypool, MMSys 2024, sections 4–5](https://web.cs.wpi.edu/~claypool/papers/frame-variation-mmsys-24/paper.pdf) combined four studies, including the preceding one. The floor lost predictive strength across games. Interruption magnitude mattered. | Publish the longest over-budget run, largest interval and cumulative excess time alongside p95/p99. Keep missed-frame counts for engineering diagnosis. Avoid a single comfort score. |
| **06. How should transition quality be rated?** | [Tokey et al., PACMCGIT 2026](https://scholars.duke.edu/publication/1823820) separated graphics quality from 0, 225 and 675 ms spikes for 21 participants. Spikes affected aiming and smoothness. The study cannot set a millisecond threshold for RC flight. | Ask separately about smoothness and orientation clarity. Record wrong bank calls and response time to a known reversal. Examine spikes at that event, even when the whole run looks good. |
| **07. Can an offline metric locate temporal artifacts?** | [ColorVideoVDP display model](https://github.com/gfxdisp/ColorVideoVDP/blob/3f52acc22a458f6ffe914914b3de6dd06e6d9799/README.md?plain=1#L144-L156) and [difference maps](https://github.com/gfxdisp/ColorVideoVDP/blob/3f52acc22a458f6ffe914914b3de6dd06e6d9799/README.md?plain=1#L246-L256) support comparing a sequence against a reference under stated viewing conditions. They require compatible inputs and do not measure pilot control. | As an optional offline check, align equal-cadence frames by tick, fix tone mapping and display geometry, then inspect heatmaps over the aircraft. Keep real pacing in a separate test. Skip the metric on mismatched sequences. |
| **08. How do we separate mode from run order?** | [NIST randomized block designs](https://www.itl.nist.gov/div898/handbook/pri/section3/pri332.htm) compare treatments within groups that share nuisance factors. A block cannot repair a changed route or an uncontrolled device switch. | Group runs by physical device, display path, workload and comparable thermal state. Balance order within each group. Use complete paired runs as the comparison unit. Keep the stricter Apple protocol. |

### Controller comparisons

| Question | Evidence and limits | OpenRC action |
| --- | --- | --- |
| **09. What does a simple FPS controller miss?** | [FiveNineGames Godot scaler](https://github.com/FiveNineGames/godot-resolution-scaler/blob/f1795a0ae5c4088c95a0c98c40685b494b409734/addons/resolution_scaler/resolution_scaler.gd#L13-L52) ignores startup frames, then multiplies the linear scale by measured FPS divided by target FPS. It cannot identify the limiting stage. | Use as an offline baseline. At 45 versus 60 FPS it suggests 75% from full size. An ideal pixel-only workload needs about 86.6% per axis (`√(45 / 60)`). A CPU-bound flight may need no reduction at all. |
| **10. Can a short robust window replace long delays?** | [NVIDIA Q2RTX, drs_process](https://github.com/NVIDIA/Q2RTX/blob/f2526e9a165949f66e91e82f0d63aa7bb2567b4d/src/refresh/vkpt/main.c#L3394-L3477) excludes non-world work, sorts five valid GPU times and averages the middle three, with distinct thresholds for raising and lowering scale. A trimmed estimator suppresses isolated extremes. | Replay that filter as a candidate signal on contiguous GPU completions. Test one spike, two spikes and sustained load. Always score untrimmed stalls independently. |
| **11. How do we avoid overshoot after reaching a limit?** | [Filament, FView::updateScale](https://github.com/google/filament/blob/470a58acdf9a93f097221a52161245ad2e239593/filament/src/details/View.cpp#L325-L419) uses filtered frame time, headroom and a relative pixel-area command. It inhibits integral action when constrained. The renderer and its controller gains differ from Godot. | Compare an area-based predictor offline. Clamp to readable levels. Freeze accumulation during pending requests or saturation. After long pressure at the floor, check for delayed recovery and repeated reversals. |
| **12. When should we respond faster?** | [Unreal Engine dynamic resolution](https://dev.epicgames.com/documentation/en-us/unreal-engine/dynamic-resolution-in-unreal-engine) separates history length, minimum change period and a rapid response to consecutive GPU overruns. That response clears old cost history. | Compare consecutive pressure against the existing windows. Distinguish clearing cost observations from resetting temporal image history. Charge the cost of every resize to the candidate. |
| **13. Is a linear cost model necessary?** | [Becher et al., Journal of Visualization 2023, equations 7–8](https://link.springer.com/article/10.1007/s12650-023-00925-3) learn a time ratio across level changes and predict the adjacent level. Their reconstruction concerns orthographic 2D data. | Compare an adjacent-level ratio with the two-point area model using held-out flight phases. Learn only from comparable confirmed levels. Exclude resize frames from training and keep them in scoring. |
| **14. When is an old estimate misleading?** | [Fuller, DRS implementation practice](https://martinfullerblog.wordpress.com/2023/10/11/dynamic-resolution-scaling-drs-implementation-best-practice/) and [PC follow-up](https://martinfullerblog.wordpress.com/2025/01/06/dynamic-resolution-scaling-on-pc/) describe changing bottlenecks, external GPU work and stale scale histories. These are practitioner proposals. | Expire confidence after a camera cut, settings change, power change or large prediction error. Test a sky-to-tree-line switch and a return to the original view. Keep the conservative controller when confidence is low. |
| **15. Can a 30 FPS target look uneven on 60 Hz?** | [Android Frame Pacing](https://developer.android.com/games/sdk/frame-pacing) explains buffer queues and repeated display refreshes. Desktop compositors have different implementations. | In a verified fixed 60 Hz mode, compare two refreshes per image against alternating one and three. Both average 30 FPS. Record duration variation and latency. Keep VRR and uncapped rows separate. |
| **16. Can an accurate sample still be unusable?** | [Unity FrameTimingManager](https://docs.unity3d.com/6000.0/Documentation/Manual/frame-timing-manager.html) documents a four-frame reporting delay and possible missing results. That latency belongs to Unity. | Inject 0, 1, 2 and 4 frames of delivery delay. Four frames at 30 FPS represent about 133 ms, beyond OpenRC's 100 ms limit. Verify safe retirement and restoration instead of relaxing freshness by analogy. |

### Timing and presentation

| Question | Evidence and limits | OpenRC action |
| --- | --- | --- |
| **17. Can Vulkan return feedback without blocking the CPU?** | The [Khronos timestamp sample](https://docs.vulkan.org/samples/latest/samples/api/timestamp_queries/README.html) distinguishes waiting for results from polling availability. Counter ticks require the device period. A query duration covers its marked interval. | In the [experimental patch](../../../../tools/graphics/dynamic_resolution/completed_viewport_gpu.patch), count batches cleared on non-success. Compare per-query availability only if those losses matter. Reject incomplete pairs and never reuse an earlier value under a new frame ID. |
| **18. Could desktop GL provide a stronger signal?** | [ARB_timer_query](https://github.com/KhronosGroup/OpenGL-Registry/blob/6af574a14089ccfee87efe230ebcdd8742859813/extensions/ARB/ARB_timer_query.txt#L243-L270) exposes result availability. Retrieving unfinished results can stall. A timer alone supplies neither OpenRC's viewport identity nor a presentation timestamp. | Defer a native GL experiment until cadence failures are quantified. Check support, context ownership and nonblocking delayed reads. Require matching frame, configuration and extents plus the observer cost gate. Preserve the stock path. |
| **19. How can Windows distinguish GPU work and display time?** | [PresentMon console metrics](https://github.com/GameTechDev/PresentMon/blob/02aa0982242107ff8241bf05e814ffea397663be/README-ConsoleApplication.md?plain=1#L95-L116) separate GPU activity, present calls and displayed duration. A frame that never reaches display can have unavailable duration. | On DEVIL isolate the process and swap chain, match trace windows and inspect missing and undisplayed frames explicitly. Never convert missing display duration to zero or assume every callback was displayed. |
| **20. Can Metal verify presentation independently?** | Apple documents [drawable presentation time](https://developer.apple.com/documentation/metal/mtldrawable/presentedtime) in host time and a [presented handler](https://developer.apple.com/documentation/metal/mtldrawable/addpresentedhandler%28_%3A%29). GPU command completion and display are separate observations. | In a diagnostic build associate drawable ID, drawable pixels and presented time with the render submission. Reconcile clocks and missing callbacks. Keep panel mode, window, output, drawable and internal grid distinct on Retina. |
| **21. What can Wayland establish?** | The [presentation-time protocol](https://github.com/wayland-mirror/wayland-protocols/blob/18c75ca1ac8eb1aaa5f9ef0bb0ceaf01bf4fec95/stable/presentation-time/presentation-time.xml#L90-L128) identifies a clock and defines [presented and discarded events](https://github.com/wayland-mirror/wayland-protocols/blob/18c75ca1ac8eb1aaa5f9ef0bb0ceaf01bf4fec95/stable/presentation-time/presentation-time.xml#L223-L295) for surface updates. Support and timing quality are compositor dependent. | Probe protocol support on the actual surface. Record flags, clock and discarded updates. A Weston virtual result remains compositor evidence. Do not attribute Wayland events to an Xwayland client without a verified mapping. |

### Resize cost and energy

| Question | Evidence and limits | OpenRC action |
| --- | --- | --- |
| **22. Does Compatibility simply change a viewport rectangle?** | The [pinned Godot setter](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_viewport.cpp#L1097-L1110) skips unchanged values. [GLES3 configuration](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/storage/render_scene_buffers_gles3.cpp#L124-L171) frees render-buffer data and disables scaling when internal and target sizes coincide. | Compare 75% → 67% with 100% → 85% and both reversals. Include an unchanged write as a control. Crossing 100% can change the path. Record first-use and warm costs separately. |
| **23. Where might a Vulkan or Metal transition stall?** | [Godot RenderingDevice buffers](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/storage_rd/render_scene_buffers_rd.cpp#L127-L210) clear named resources and reconfigure associated buffers. Source inspection cannot quantify driver allocation or synchronization. | Trace request, render-thread configuration, first matching draw, GPU completion and presentation when available. Attribute spikes by stage. Compare one transition with repeated cycles and retained memory after returning Home. |
| **24. Would retaining full-size targets help?** | [Unity dynamic resolution](https://docs.unity3d.com/6000.0/Documentation/Manual/DynamicResolution-introduction.html) describes using part of a full allocation. [Intel's Xe-LP guide](https://www.intel.com/content/www/us/en/developer/articles/guide/lp-api-developer-optimization-guide.html) discusses a D3D12 alternative with extra storage. Neither design establishes Godot memory savings. | Only prototype reuse after measuring resize stalls. Poison unused borders in an isolated test to expose stale samples. Reject a scheme that increases memory pressure or corrupts post-processing, screenshots or history. |
| **25. Do all engines compute the same pixel grid?** | [Godot's bilinear path](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_viewport.cpp#L237-L251) converts positive scaled dimensions to integers by truncation. [Unity's handler](https://github.com/Unity-Technologies/Graphics/blob/09e812d2cbd497aa507fe67c07319cd9e384388c/Packages/com.unity.render-pipelines.core/Runtime/Common/DynamicResolutionHandler.cs#L565-L577) rounds up and applies even-size adjustment on its software path. The [Godot guide](https://docs.godotengine.org/en/stable/tutorials/3d/resolution_scaling.html) defines the scale per axis. | Test 1365×767, 1366×768 and 1920×1080. Check both axes after engine rounding. Preserve the GPU controller's floor correction and deduplicate actual extents. Do not import another engine's rounding rule. |
| **26. Does rendering fewer pixels save energy?** | [He, Liu and Zhou, MobiCom 2015](https://people.csail.mit.edu/songtao/p27-heA.pdf) measured whole-system energy per frame across phone workloads. The size of the saving depended on workload. Those devices and scale changes differ from an M1 or desktop GPU. | Measure joules per active simulation second and per delivered real frame at a matched cap when instrumentation supports it. Report power domain, thermal state, duration and missing samples. Separate a faster uncapped run from an efficiency claim. |

### Reconstruction provider requirements

These are future integration checks. Native bilinear remains the only current controller path. The [AMD plan](../../../plans/amd-fsr-completion.md), [MetalFX plan](../../../plans/apple-metalfx.md) and [reconstruction owner](../../../../app/render/reconstruction.gd) retain their own admission decisions.

| Question | Evidence and limits | OpenRC action |
| --- | --- | --- |
| **27. Can FSR2 accept a changing input?** | [AMD's FSR2 API](https://github.com/GPUOpen-Effects/FidelityFX-FSR2/blob/1680d1edd5c034f88ebbbb793d8b88f8842cf804/src/ffx-fsr2-api/ffx_fsr2.h#L89-L138) distinguishes dynamic-resolution setup, maximum render size, per-dispatch render size, jitter and reset. A header cannot establish the flags used by an OpenRC build. | Verify creation flags and dispatch extents on the exact engine. Test down/up with motion, a camera cut and a resize beyond the original maximum. Require explicit recovery when a context must be rebuilt. |
| **28. Can MetalFX use variable content inside a texture?** | Apple separates [temporal input-content configuration](https://developer.apple.com/documentation/metalfx/mtlfxtemporalscalerdescriptor/isinputcontentpropertiesenabled) and [per-frame content dimensions](https://developer.apple.com/documentation/metalfx/mtlfxtemporalscalerbase). This contract concerns temporal scaling. | Verify allowed ranges, texture allocation, active input and executed output in native receipts. Leave fixed Spatial Quality intact. Reject a claim based only on selecting a mode in Settings. |
| **29. Can DLSS use the stock ladder?** | [Streamline DLSS Super Resolution](https://github.com/NVIDIA-RTX/Streamline/blob/625db07d4bca5abc67d781c42af7e7fb0761f1b6/docs/ProgrammingGuideDLSS.md?plain=1#L112-L157) exposes supported minimum and maximum source dimensions when applicable and requires extents for tagged resources during dynamic operation. | Intersect the provider range with readable levels and the saved ceiling. Check each resource tag against its actual region. With fewer than two usable levels, keep a fixed mode. |
| **30. Can generated FPS feed the controller?** | [Streamline DLSS Frame Generation](https://github.com/NVIDIA-RTX/Streamline/blob/625db07d4bca5abc67d781c42af7e7fb0761f1b6/docs/ProgrammingGuideDLSS_G.md?plain=1#L708-L731) supports changing motion-vector and depth extents under a separate option while the final color region stays fixed. This is a different contract from Super Resolution. | Keep generated images out of real-frame feedback and flight comparisons. Prove real, generated and displayed counts separately. Leave interpolation off for the initial experiment. |
| **31. Why might foliage shimmer at a new level?** | [Intel XeSS-SR guidance](https://github.com/intel/xess/blob/de0fb9c1c510661c571164e1418ceca8101dab69/doc/xess_sr_developer_guide_english.md?plain=1#L493-L512) ties mip bias to the input size. [Godot's viewport code](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_viewport.cpp#L278-L308) already derives a bias from scale. Its application varies with the backend. | Inspect effective sampler state before adding any correction. Track runway markings, tree edges and wing textures across levels. This is a sampling diagnostic, with no XeSS support claim. |
| **32. What breaks on pause or resize?** | [Intel's rendering sample](https://github.com/GameTechDev/DynamicResolutionRendering/blob/8b07f4e86478b2338ecb08df96accc221c815b32/Dynamic%20Resolution%20Rendering%20Update/DynamicResolutionRendering.cpp#L1094-L1117) handles paused jittered buffers specially to avoid flicker. Its [resize path](https://github.com/GameTechDev/DynamicResolutionRendering/blob/8b07f4e86478b2338ecb08df96accc221c815b32/Dynamic%20Resolution%20Rendering%20Update/DynamicResolutionRendering.cpp#L645-L688) also changes state. It is an older Direct3D example. | Freeze a bank, pause for several display frames, resize, resume and cut the camera. Inspect stale history, flicker and first valid motion vectors. Preserve pause semantics and keep the simulation clock independent. |

## Worked checks for the proposed policy

These calculations apply investigations 04–05 and 09–14 to OpenRC. They are analytical checks. The [rendered observations](#new-experiments) have a separate scope.

### Recovery under uneven cadence

At a target of 30 FPS, let `B = 1000 / 30` ms. For contiguous active draw intervals in milliseconds, compute `rate = 1000 × count / sum(dt)` and `excess = sum(max(0, dt − B)) / sum(dt)` before filtering. Fast intervals cannot cancel a stall in the second metric. The rejected share uses elapsed time, with the [current cadence cutoff](../../../../app/render/flight_compatibility_resolution.gd) of 133.33 ms.

| Repeating intervals (ms) | Draws/s | Accepted p75 | Time rejected | Excess share |
| --- | ---: | ---: | ---: | ---: |
| 20, 20, 20, 20 | 50.00 | 20 ms | 0% | 0% |
| 20, 20, 20, 120 | 22.22 | 20 ms | 0% | 48.15% |
| 20, 20, 20, 200 | 15.38 | 20 ms | 76.92% | 64.10% |
| 200 only | 5.00 | Unavailable | 100% | 83.33% |

For the 120 ms case, 15 cycles fill 60 accepted samples in 2.7 s. The nearest-rank p75 is sample 45, the last 20 ms interval in sorted order. Even a zero allowance for discarded time misses this case. Block recovery when raw delivery is poor. A large excess alone cannot identify GPU pressure. A test must also show that recovery resumes after a single interruption.

### Prediction from fixed sizes

The [RTX 3090 fixed 4K shader runs](dynamic-resolution-rtx3090-2026-11-22.md#pixel-load) used 384 iterations at a 120 FPS target. For pixel area normalized to full output, the median GPU times give `b = (7.79 − 5.57) / (1 − 0.85²) = 8.00 ms` and `a = 7.79 − b = −0.21 ms`. The line reproduces both measurements exactly but implies negative work at zero pixels. Reject extrapolation to 75% from this pair. No negative cost was measured.

The observed adjacent ratio `5.57 / 7.79 ≈ 0.715` is a candidate only for this 100% → 85% transition and workload. Check it against independent repeats and the last measured time at 85%. The full-size GPU median already fits 8.33 ms while 686 of 2,079 callbacks exceeded 105% of budget. Neither a fitted median nor one viewport's GPU time decides flight pacing.

## Reproduction and limits

The checked runs used official Godot `4.8.beta2.official.cafc17a19` unless marked patched. Linux x86-64 executable SHA-256 starts with `34d0599a1f17acc7`, macOS arm64 with `2051c48febe532a5`. The [November PRIMIS experimental binary](dynamic-resolution-primis-2026-11-22.md#test-inputs) matched its recorded full digest. The rendered diagnostic SHA-256 starts with `72b338f41a44f8e8`. The retained script (`dc972e51c314d1f5`) adds the Linux headless 5 FPS case and clarifies a comment. Its rendered logic is unchanged. Remote projects contained the unchanged scripts, recursive preloads and GPU table in a minimal Godot 4.8 project (config_version 5) with HiDPI enabled, a 1920×1080 viewport and isolated profile. No aircraft, imported field or native kernel was needed. The checked batch coordinator configuration was absent on DEVIL. We checked host admission separately, used standalone checked runs and held the PRIMIS pool lock during rendering.

Use the [checked runner](../../../tools/shared.md#one-godot-script) on an admitted host with an imported project. Run from the repository root. The first command exercises synthetic decisions. The second needs an eligible rendered Linux session. The optional delay deliberately stalls this disposable process.

```sh
probe="$PWD/research/performance/flight_resolution_audit.gd"
python3 tools/godot/run_checked.py --timeout 60 --require-text "DRS audit complete" -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --script "$probe"
python3 tools/godot/run_checked.py --timeout 90 --require-text "DRS audit complete" -- \
  "$(app/get-godot.sh)" --path app --audio-driver Dummy --display-driver wayland \
  --rendering-method gl_compatibility --rendering-driver opengl3 --resolution 1920x1080 \
  --script "$probe" -- --delay-control
```

For the stock Vulkan control use `mobile` and `vulkan` without the delay argument. For M1 use the macOS editor, `mobile`, `metal`, no Wayland flag and `--resolution 2560x1600`. Check the actual image size. For patched Vulkan use the [producer procedure](../../../../tools/graphics/dynamic_resolution/README.md) with X11 on a fresh Weston instance. A first attempt that reused Weston after a Wayland run lost X11 when the compositor crashed. That attempt failed. The separate clean run passed. Stock Wayland warned about missing FIFO and window protocols. The experimental build reported dummy physics servers.

The checked runner verifies diagnostics and completion. The probe fails on raster mismatches and prints policy observations for comparison. Read the state lines even on success. The synthetic recovery counterexample is intentionally observable. Checked headless tests passed for cadence (17 checks) and GPU policy on Ángel, plus activity routing, display preferences (274), GPU capability (202) and reconstruction (133, High inactive) on Linux. The activity fixture warned about a signage texture UID and used its path. No full CI, pilot evaluation, energy benchmark or new native flight was performed.

## Final assessment

The current separation of screen output, simulation and 3D scale is sound. The most consequential weakness is how the app infers available rendering time. Fix false recovery and instrument the trial before accelerating it. Compare the result against fixed 67% as well as 75% on Intel. On capable patched devices, shorten reaction time only if the new policy saves more late frames than its transitions cost. The [implementation sequence and rejection criteria](../../../plans/dynamic-resolution.md#improvement-sequence) define how to decide.

## Implementation follow-up

The [revised flight contracts](../../../plans/dynamic-resolution.md#feedback-and-transition-contracts) apply the recovery, ownership and timing findings. The implementation retains the existing eligible devices, Native bilinear provider and conservative GPU dwell. The following screens exercise behavior. None qualifies a package, a physical display, orientation readability or an energy saving.

### Recovery and ownership checks

On Ángela (M1, stock arm64 editor, headless), 19 of the first 54 cadence assertions failed on the old implementation. The final [cadence suite](../../../../app/tests/test_flight_compatibility_resolution.gd) passed 67 checks. Both 120 and 200 ms tails among 20 ms draws blocked false recovery at 14, 15 and 16 late draws per 60. Clean intervals still recovered. At 5 FPS the controller reported insufficient coverage. At caps of 30 and 60 FPS, the matching target allowed a trial only with recent evidence that the higher level had met it. The unpaced 30 FPS diagnostic stayed at 67% without such headroom.

The timing lease passed 31 checks and the GPU policy reported zero failures. Linux headless checks passed for Settings, language, display preferences (274), reconstruction (133) and activity routing across all five families. The activity fixture used a signage texture path after a UID warning. The GOD TEST platform, rendering evidence, tour report and graphics evidence suites passed 64 tests. The final reducer also checked mean, rate and change direction on 60 usable observations in the two adaptive runs. It still rejected both runs as a whole. These checks do not exercise the M1 display or an exported application.

The [rendered diagnostic](#reproduction-and-limits) on stock UHD 630 Wayland repeated the injected 1440×810 → 1286×723 → 1440×810 sequence at 1920×1080. The shader rejected the deliberately incorrect 1441×811 grid. In the real-clock delay control, a downstep at 8.695 s coincided with removing the CPU delay. The controller kept the reduction at 12.694 s and tried recovery at 20.708 s. This demonstrates why a local timing gain cannot prove that reducing pixel count caused it.

### Native Ugly Stik flights

PRIMIS ran the official Linux editor, Mesa 25.0.7 UHD 630 Compatibility/OpenGL, 1920×1080 borderless under virtual Weston/Xwayland. The runtime reported the native kernel (SHA-256 prefix `87325f511b8c1ac9`). Both flights used Club Field, calm daylight, pilot camera, seed 20261110 and the technical startup route. The closed-loop pilot completed the circuit and returned Home. Reproduce each run with a fresh output directory on an admitted host.

```sh
tools/godtest/godtest run runway-menus --phase runway_circuit \
  --graphics automatic --scene-detail low --resolution 1920x1080 --window-mode borderless \
  --rendering-method gl_compatibility --rendering-driver opengl3 \
  --dynamic-resolution-source rendered_frame_interval --dynamic-resolution-fps 60 \
  --render-scale 75 --vsync-mode disabled --max-fps 0
```

The target controls adaptation. Neither run limited frame rate. Times below cover the circuit only and include transition frames.

| Target and source digest prefix | Callbacks / wall time | Sim/wall | p95 / p99 / maximum (ms) | Observed outcome |
| --- | --- | --- | --- | --- |
| 30 FPS · earlier candidate `29e93e87f0c4c4ba` | 3,958 / 67.45 s | 0.9973 | 21.2 / 23.2 / 169.7 | Held 75%. The first recovery window had p75 9.71 ms but excluded 4.85 s from the estimator. The controller rejected it. |
| 60 FPS · revised candidate `7f8c6429690a65ed` | 3,998 / 67.26 s | 0.9992 | 20.9 / 23.0 / 107.8 | Tried 67% at 30.63 s. Restored 75% at 34.62 s and parked. The closing viewport was bilinear at 75%. |

At 60 FPS the trial moved p75 from 19.404 to 19.181 ms and raw mean from 18.787 to 18.637 ms. Neither improvement reached 5%. The rollback followed the rule. The viewport setting alone cannot verify raster size.

**Both adaptive runs failed qualification.** The controller flagged insufficient coverage in recovery and in the circuit. Required hardware monitoring was incomplete. The first run also failed frozen-source verification with added Godot import and editor metadata. The second had stable source and engine receipts, zero engine errors and three scenery texture UID fallbacks. The recovery phases ran at sim/wall 0.7165 and 0.9552 respectively. Even the second circuit missed the 18 ms p95 gate. Different source and import states prevent a speed comparison between these two targets.

### What the fixed flights revealed

The next two flights reused the verified 60 FPS snapshot. Set `--dynamic-resolution-fps 0` and use `--render-scale 75`, then `67` with the same command. Both fixed runs returned valid data and completed with native physics, but the GPU monitor reported no identified devices for utilization sampling in all four flights. GOD TEST returned exit 1 for each. No run qualifies performance. The engine independently identified the UHD 630.

The frame streams passed integrity checks. For each callback assigned to the circuit at interval end, count a miss above 17,500 µs, count consecutive misses and sum positive overruns above 1/60 s. Keep the entire circuit, including the transition and the parked interval. These are callback deadlines on a virtual output.

| Mode | Late callbacks | Longest late sequence | Total excess | p95 / p99 / worst (ms) | Sim/wall |
| --- | --- | --- | --- | --- | --- |
| Adaptive, 60 FPS | 1,122 / 3,998 (28.1%) | 271 | 3,223 ms | 20.87 / 23.02 / 107.75 | 0.9992 |
| Fixed 75% | 1,151 / 3,977 (28.9%) | 420 | 3,516 ms | 21.11 / 23.23 / 108.88 | 0.9992 |
| Fixed 67% | 538 / 4,371 (12.3%) | 232 | 1,538 ms | 19.21 / 20.94 / 111.20 | 0.9992 |

**The local comparison can miss a useful reduction.** At fixed 75%, mean callback time rose from 18.76 to 20.49 ms between the reference and trial portions of the circuit. At fixed 67% it rose from 17.15 to 18.48 ms. The adaptive trial averaged 18.64 ms in the latter portion. It looked almost unchanged against its own earlier 18.78 ms, yet took about 9% less time than the corresponding 75% control. To reproduce, use the two decision timestamps relative to circuit start and subtract each window's elapsed time. Select callback ends in (28.614553, 30.624769] and (32.608773, 34.621529] seconds from each stream.

These windows align elapsed time only. The pilot can vary its path. Repeat on identical recorded commands before attributing a difference to pixels. Include a rising-load case where screen cost grows through a trial, a falling CPU-load case and an unchanged CPU-bound control. Test a second observation before parking when the first is inconclusive. Reject it if extra low-resolution time costs readability without reducing misses. Fixed 67% merits a pilot comparison, but its worst interval was longer and even its p95 missed the gate.

### Patched Vulkan load controls

On the same virtual output the [experimental Vulkan producer](dynamic-resolution-primis-2026-11-22.md#test-inputs) ran the [stress probe](../../../../app/tests/probe_flight_resolution_stress.gd) (SHA-256 prefix `b7ba6e2d6e4da400`) under Mobile/X11. Each run used a fresh compositor, VSync off, process cap 240, `--experimental-dynamic-resolution --probe-target=60 --probe-load=56` and `--probe-fixed=100`, `0`, then `85`. This shader test uses dummy physics. The 3 s warmup already applies the heavy load. Recordings below cover the next 18 s. Late means a callback interval above 17.5 ms.

| Mode | Late / all callbacks | Longest late sequence | Total excess over 16.67 ms | p95 / worst interval | p95 feedback age |
| --- | --- | --- | --- | --- | --- |
| Fixed 100% | 877 / 877 | 877 | 3,389 ms | 21.07 / 22.06 ms | 41.78 ms |
| Adaptive | 102 / 1,291 | 102 | 407 ms | 20.57 / 21.35 ms | 40.92 ms |
| Fixed 85% | 0 / 1,182 | 0 | 0 ms | 15.73 / 16.39 ms | 31.06 ms |

Adaptive pressure crossed 250 and 500 ms at 0.312 and 0.562 s. The first request came at 2.086 s. Matching completions confirmed 1920×1080 → 1632×918 at 2.123 s → 1440×810 at 8.198 s. During the 16 s light phase, 1632×918 returned at 0.254 s and full size at 10.298 s. The probe saw four missed completion IDs in each adaptive phase and no loss of focus. A preliminary adaptive run on an earlier probe revision saw only one downstep, confirmed at 4.45 s, and 218 late callbacks in the heavy phase.

**Keep 85% as the shader control.** All 102 late intervals in the final adaptive heavy phase formed a single early burst. The subsequent downstep still occurred because 24/132 and 26/131 pairs met the GPU pressure test. In a future controlled trial, count budget misses after the first confirmed reduction before allowing another. Compare with fixed 85% and repeat the order in reverse. The earlier pressure crossings ignore dwell, so they cannot establish how many misses faster actuation would save. One virtual-output run per mode cannot justify changing the live GPU policy.

## Low-end revision on Primis

### Why compare closer intervals

The [first fixed pair](#what-the-fixed-flights-revealed) shows a moving workload. To choose a candidate before the live test, slide the analysis start by 0, 1/20, …, 19/20 of a window. Within each fixed 75% trace, find two consecutive windows with p75 and mean above 17.5 ms and no interval over 100 ms. Compare the second with the corresponding subsequent segment of the fixed 67% run after a settling delay. Require a 5% gain in both statistics. This is an offline sensitivity check using different flights. The 20 offsets reuse the same frames and cannot support a statistical confidence interval.

| Window / delay | Mean request position in circuit | Offsets with sufficient gain |
| --- | --- | --- |
| 2 s / 2 s | 32.1 s | 0 of 20 |
| 2 s / 0.5 s | 32.1 s | 0 of 20 |
| 1 s / 2 s | 30.0 s | 13 of 20 |
| 1 s / 0.5 s | 30.0 s | 20 of 20 |

The shorter candidate retained at least 30 draws per window, two pressure windows and the longer recovery test. The [current rules](../../../plans/dynamic-resolution.md#feedback-and-transition-contracts) require a slow mean as well as a slow p75. The table uses those same pressure conditions for all rows. It isolates timing choices and does not reconstruct every earlier controller decision.

### Checks before the flight screen

The checked Primis run passed 78 cadence and 31 timing-lease assertions, with zero GPU policy failures. Stock Compatibility on the UHD 630 reported a 30 FPS recommendation, Native reconstruction and a 75% ceiling. The 1080p shader verified 1440×810 → 1286×723 → 1440×810 and rejected a deliberately incorrect grid. In the [CPU-delay control](../../../../research/performance/flight_resolution_audit.gd), the request occurred at 5.330 s. Removing a 46 ms delay at that moment produced an exceptional gain with ample headroom. The controller restored 75% at 6.827 s. The earlier diagnostic first requested recovery at 20.708 s. Moderate changes in CPU load can still look like gains from fewer pixels. The virtual Wayland compositor warned that FIFO pacing was unavailable.

Linux Settings, language and activity checks passed. The language test needed a longer timeout. The GOD TEST platform, rendering, tour and graphics checks passed 64 tests. The regular label and the interruption hint are available in all eight translation catalogs. Only the custom completed-frame engine keeps the experimental label. No change was made to physics, target choices, automatic device enrollment or reconstruction providers.

### Revised native flight comparison

Use the [same GOD TEST command](#native-ugly-stik-flights) with the target and ceiling in the table. Keep the clear sky, pilot view, disabled VSync, uncapped process and native kernel. The source snapshot was `26ab45bf446a9d4649185de827d7c3545ee6677b02a419e48ff19459d6aee5a3`. Its controller SHA-256 starts with `bb6bdebc2e0b922a` and the import digest with `832e175e26c1f563`. The isolated input used the earlier `6c0c8b230` flight baseline with this revision's controller, settings, translations, checks and cadence reducer. Unrelated concurrent changes to other GOD TEST and UI functions were excluded.

The first invocation spent 52.8 s in startup. Its recovery phase ran at sim/wall 0.727 with a 4.26 s maximum interval. Retain those stalls in the full flight report. The table isolates the circuit only, using [the same callback definitions](#what-the-fixed-flights-revealed). Late counts below use a common 60 FPS reference. The frame hashes are SHA-256 prefixes from the validated streams.

| Target / ceiling in run order | Callbacks above 17.5 ms | Longest late sequence | Excess (ms) | p95 / p99 / worst (ms) | Sim/wall | Frame hash |
| --- | --- | --- | --- | --- | --- | --- |
| 60 / 75% cold | 808 / 4,096 (19.73%) | 221 | 2,332 | 19.61 / 21.08 / 171.13 | 0.9975 | `1dceb0b5c10fc8f4` |
| Off / 75% | 1,158 / 3,994 (28.99%) | 547 | 3,440 | 20.98 / 22.97 / 104.40 | 0.9992 | `6a454db7dfb5a93c` |
| 60 / 75% warm | 683 / 4,160 (16.42%) | 180 | 1,828 | 19.33 / 20.81 / 107.64 | 0.9992 | `6a73be5445e466b6` |
| Off / 67% | 564 / 4,380 (12.88%) | 185 | 1,543 | 18.98 / 20.77 / 106.13 | 0.9993 | `504a4f0e08e69745` |
| 30 / 75% | 1,114 / 4,022 (27.70%) | 425 | 3,270 | 20.94 / 22.80 / 112.13 | 0.9991 | `680eda2b33716231` |

**The recommended 30 FPS target held 75%.** At its own 35 ms late threshold only 2 of 4,022 callbacks were late (0.05%), with no consecutive misses and 81.58 ms cumulative excess above the 33.33 ms budget. All circuit windows passed the cadence check. A recovery window before the circuit lacked sufficient coverage, so the complete adaptive run remained ineligible. The target did not cap the process at 30 FPS.

**Two 60 FPS runs retained the reduction.** The cold run requested 67% at 30.320 s and accepted it at 31.815 s. The warm run requested it at 29.753 s and accepted it at 31.242 s. Its trial moved the raw mean from 18.82 to 17.01 ms and p75 from 19.30 to 17.34 ms. Both circuits closed at 67% without another change. The maximum callback interval among the first ten ending at or after the request was 19.74 ms cold and 18.05 ms warm. The worst stalls in both circuits occurred before the request.

Fixed 67% produced the fewest late callbacks. The adaptive controller kept the higher setting through roughly the first 30 s of each 67 s circuit. Relative to fixed 75%, the warm adaptive pass had 12.57 percentage points fewer late callbacks and about 47% less accumulated excess time, with a slightly longer single worst interval. Even fixed 67% missed the 18 ms p95 gate. This is a small closed-loop comparison with one fixed run per scale. A pilot must still check the trade between orientation cues and smoothness.

**Evidence limits.** The cold and warm 60 FPS circuits had two and one unreliable windows respectively. Each occurred before the reduction. Recovery also had insufficient coverage. The strict reducer therefore rejected both adaptive results. The two fixed controls returned valid data. The hardware monitor could not identify a device for GPU utilization. In the cold circuit a cached GPU duration reached approximately 1.84 × 10¹³ ms at 28.208 s while the callback took 18.04 ms. It carried [positive, unverified status](../../../../app/render/frame_diagnostics.gd). The stock controller never consumed this value. Treat neither these polls nor callback counts as proof of physical presentation or energy efficiency.

All five flights completed with stable source, engine and native backend identities. Each had zero engine errors, three scenery texture UID fallbacks and GOD TEST exit 1. The two fixed controls were unqualified and the three adaptive runs lacked full evidence. Preserve these outcomes when comparing a future build. The next useful test is a repeated, matched 67% versus adaptive bank over trees on a physical display. Keep the existing device list and optional fixed fallback until that comparison establishes a readable floor.

## Lessons from game implementations

Three investigations followed production talks, source code and developer support reports. The right question for OpenRC is when a second reduction justifies losing more aircraft detail. The [decision rules](../../../plans/dynamic-resolution.md#feedback-and-transition-contracts) are specific to our measured signals. None of these sources establishes a safe aircraft visibility floor.

### Shipped renderers

| Evidence | Implication for OpenRC |
| --- | --- |
| [DICE and Microsoft, Battlefield 1, slides 139–141](https://media.gdcvault.com/gdc2017/Presentations/Wihlidal_4kCheckerboardIn.pdf#page=139) report that suppressing recovery under a stationary camera hurt quality. Small resolution changes interacted with checkerboard sampling. | Preserve a route back to a sharper image after an unsuccessful reduction. Bilinear filtering lacks that temporal reconstruction benefit. Keep discrete sizes and dwell. |
| [Activision, Call of Duty, slides 52–55 and 81–84](https://media.gdcvault.com/gdc2019/presentations/Hogge_Akimitsu_Controller_to_display.pdf#page=52) describe scene GPU timing, final-resolution UI and the effect of CPU submission stalls on measured GPU time. | Keep the HUD at output resolution. Require paired observations on the patched route and a measured before/after gain on stock. |
| [The Coalition, Gears 5 and Gears Tactics](https://devblogs.microsoft.com/directx/gears-vrs-tier2/) describe near-budget feedback, temporal upscaling and interaction with variable-rate shading. The next frame already reflects savings from other techniques. | Preserve an initial reserve. Reassess pressure at the confirmed size before another reduction. A one-frame reaction would overinterpret the stock signal. |
| [Respawn, Titanfall 2 on Xbox One X](https://news.xbox.com/en-us/2017/10/30/inside-xbox-one-x-enhanced-titanfall-2/) describes dynamic input with fixed 4K output. [Turn 10, Forza Motorsport](https://support.forza.net/hc/en-us/articles/21424732796563-Forza-Motorsport-Xbox-Series-X-S-Render-Modes) lists distinct 30 and 60 FPS modes. | Record actual input and output separately and qualify each target. Neither account gives enough detail to infer thresholds, a controller or a low-end floor. |

### Source trails

- **Woof!** The Doom source port [tracks achieved intervals and work separately](https://github.com/fabiangreffrath/woof/blob/99307a5396bc3df75646055df2d4e57ce918bcb6/src/i_drs.c#L196-L301). Following the [resolution reset](https://github.com/fabiangreffrath/woof/blob/99307a5396bc3df75646055df2d4e57ce918bcb6/src/i_video.c#L1394-L1470) explains why an increase waits twice as long as a decrease. Keep asymmetric verification and clear history across resizes. Preallocating textures at all sizes would need a separate memory comparison on shared-memory GPUs.
- **openQ4.** This community Quake 4 engine replacement [checks retired frames against scale, generation and age](https://github.com/themuffinator/openQ4/blob/846507f844ec6df2b13b8b62cc8a5c8091fc2e57/src/renderer/TemporalPresentationCore.h#L238-L339). Its [developer notes](https://github.com/themuffinator/openQ4/blob/846507f844ec6df2b13b8b62cc8a5c8091fc2e57/docs/dev/temporal-presentation.md#dynamic-resolution) describe a preview. OpenRC starts the new overrun count only with pairs from the confirmed generation. A pending request cannot spend the same pressure twice.
- **Community Android port of DOOM (2016).** The author [records a regression from always restoring full size at an unreachable target](https://github.com/Desm0nt/doom-port/blob/9412b03a67f02f892df6ce652ece7facb5efe818/dm/host/hle_doom_drs.c#L435-L450). Their [pixel-area model](https://github.com/Desm0nt/doom-port/blob/9412b03a67f02f892df6ce652ece7facb5efe818/dm/host/hle_doom_drs.c#L312-L397) uses GPU busy time and expires stale fits. Preserve an earlier useful level even if a further reduction fails. A CPU delay invalidates an area prediction fitted to draw intervals. This is evidence from a port maintainer, separate from the original game's implementation.

### Failure reports and guides

- [Digital Extremes' Warframe workshop](https://forums.warframe.com/topic/1040892-max-framerate/) describes unnecessary blur caused by inaccurate timings in some window modes. [Epic support](https://forums.unrealengine.com/t/is-there-any-way-to-get-gpu-time-without-vsync-idle-stall-time-in-ue4-27/2591486) explains how Present idle can enter a D3D12 timing. Test CPU delays, focus and pacing changes. Keep the target and cap independent, a distinction also requested in [player feedback](https://forums.warframe.com/topic/1313356-add-a-separate-frame-rate-target-for-dynamic-resolution-scaling-and-a-slider-for-it-and-the-fps-cap/). Player reports inform controls only.
- [Epic's dynamic resolution guide](https://dev.epicgames.com/documentation/en-us/unreal-engine/dynamic-resolution-in-unreal-engine) describes consecutive pressure and intentional headroom. A reserve has a visible cost when repeatedly spent. Compare the intermediate level with a fixed control and test a stronger workload separately.
- Horizon Zero Dawn's [initial PC update](https://store.steampowered.com/news/posts/?appids=1151640&enddate=1597831527&feed=steam_community_announcements) and [1.04 patch record](https://steamdb.info/patchnotes/5491901/) report streaming and lighting issues with Adaptive Performance. Include scenery transitions, ground shadows and sky-to-tree passes in the next visual comparison.
- [Netmarble, Game of Thrones: Kingsroad](https://developer.android.com/stories/games/netmarble-got-adpf) used thermal feedback during extended mobile play. [Google's adaptive performance guidance](https://developer.android.com/games/optimize/adpf/best-practices-adpf) warns that quality changes can affect essential content. Check warm runs and pilot recognition of bank angle. Desktop thresholds still need desktop measurements.

### Primis comparison after the game review

The [Vulkan shader protocol](#patched-vulkan-load-controls) ran on Primis CT 405, Intel UHD Graphics 630, under a fresh 1920×1080 virtual Weston compositor and Xwayland per run. These are isolated renderer tests with dummy physics. The probe hash stayed at `b7ba6e2d6e4da400`. Policy SHA-256 prefixes were `4ebf9d5ffb0968a5` for A (source at `9405e69db`) and `80f90207fec2a4b0` for B (revised). All timings below start after the three-second loaded warmup. The target was 60 FPS.

**Find a discriminating workload first.** At 56 iterations A and both B passes held 85% after one reduction. Their late callbacks were 219/1,125, 218/1,131 and 219/1,125 respectively. The earlier two-step result at 56 did not repeat. At 68 iterations B confirmed 85% at 2.96 s and 75% at 9.36 s. The first three full windows at 85% had 111, 90 and 111 overrun pairs out of 120 each. There were 366 late callbacks out of 1,094. The light phase recovered 85% at 9.47 s. Its 16 s duration could not verify the next 10 s dwell.

**Compare reserve against actual overruns.** The next series used `--probe-load=59`, A then B, a fixed 85% control, then B and A. Callback counts vary with uncapped workload throughput up to the 240 FPS process limit. Excess sums all positive time above 16.67 ms. Late counts use the stricter 17.5 ms threshold.

| Order | Late / total | Longest late sequence | Excess | p95 | Confirmed 3D sizes during the 18 s load |
| --- | --- | --- | --- | --- | --- |
| A1 | 107 / 1,261 | 107 | 479 ms | 21.16 ms | 100% → 85% at 2.28 s → 75% at 8.35 s |
| B1 | 106 / 1,113 | 105 | 483 ms | 21.25 ms | 100% → 85% at 2.25 s |
| Fixed 85% | 0 / 1,147 | 0 | 1 ms | 16.24 ms | 85% throughout |
| B2 | 106 / 1,108 | 106 | 485 ms | 21.22 ms | 100% → 85% at 2.27 s |
| A2 | 106 / 1,261 | 104 | 471 ms | 21.19 ms | 100% → 85% at 2.22 s → 75% at 8.30 s |

A spent 9.67 and 9.72 s at 1440×810. B held 1632×918 over the corresponding interval, **28.4% more internal pixels per frame**, avoiding one downstep and one subsequent recovery transition. B1 counted 51/129 and 61/128 high-pressure pairs in its first two complete 85% windows. Only zero and one respectively met the new overrun rule. B2 counted 65/127 and 38/130 with zero overruns in both. All four adaptive runs returned to 100% within 10.46 s of light load. Each adaptive heavy phase lost two completion IDs per change. None lost focus.

**The benefit here is detail.** B delivered fewer callbacks, and its late share rose from 8.49% to 9.52% and from 8.41% to 9.57%. Absolute late counts changed by −1 and 0. Accumulated excess rose by 3.3 and 13.5 ms. The fixed control avoided the initial burst entirely. Two pairs and a single fixed run cannot establish a performance win or a noise bound. The next comparison should prioritize the time spent waiting for the first decision. Keep resize cost and false positives in the score.

**Attribution limit.** A submission every 18 ms paired with 15.8 ms of viewport GPU work qualifies at 60 FPS. CPU work can still impose that interval. A 22 ms submission with the same GPU time fails the paired guard. The [policy test](../../../../app/tests/test_flight_resolution_policy.gd) exercises both cases. Test a GPU-only threshold against independent CPU delays and non-viewport GPU work before tightening the rule again. None of these intervals measures physical presentation.

### Stock retry and evidence checks

The official Godot 4.8 beta 2 build (`cafc17a19`) on the same Intel device selected Compatibility, Native, a 75% ceiling and 30 FPS. The [audit script](../../../../research/performance/flight_resolution_audit.gd) used Wayland at 1920×1080. Weston lacked the FIFO protocol and warned about frame pacing. The actual clock and the injected test clock serve different purposes.

- With real draws and injected intervals, the shader readback confirmed 1440×810 → 1286×723 → 1440×810. A deliberately wrong 1441×811 expectation failed to match as intended. With equal 40 ms intervals before and after a reduction, the controller restored 75%. After a view switch the next reduction began **25.52 simulated seconds** after rejection. The new 32 ms intervals earned 67%. The shader confirmed the lower grid and 75% restoration on stop. Output remained 1920×1080.
- With real elapsed time, the probe removed its 46 ms CPU delay as soon as the lower trial began at 5.333 s. The controller reported `workload_relief` at 6.835 s and restored 75%. This confirms one large change in CPU cost can be detected. Smaller changes remain ambiguous.
- Before the fixes, the added scenarios produced 12 failing cadence assertions (including dependent timeouts) and one GPU failure. The final checked run passed [95 cadence checks](../../../../app/tests/test_flight_compatibility_resolution.gd), the completed-frame policy suite and 31 timing-lease checks. Coverage includes one retry after clean headroom during continuous pilot tracking, ground-camera cuts, repeated zoom, missing draws, timeouts, partial recovery and a competing viewport owner. The [16 Python evidence tests](../../../../tools/godtest/test_rendering_evidence.py) include a rejected second reduction and later recovery. False gain claims, wrong rollback origins and incomplete evidence still fail validation.

These checks exercised the candidate at `002a6d8eb` in isolated projects. The earlier aircraft circuits predate this revision. This series did not measure a pilot, physical display, packaged build, sustained power or a new complete flight. Retain the current hardware list and the fixed fallback.

## Six-vehicle Compatibility comparison on Primis

This short [GOD TEST](../../../../tools/godtest/PERFORMANCE_TOUR.md#dynamic-resolution-flight-comparisons) comparison asks whether the default 30 FPS controller helps on the UHD 630 relative to the **same 75% ceiling held fixed**. Neither mode caps the frame rate. Automatic graphics recommended 30 FPS and 75% on the actual adapter. The run profiles explicitly selected each treatment and left saved player settings alone.

**Reproduction.** Primis CT 405, Linux x86-64, Mesa Intel UHD Graphics 630 (CFL GT2), Godot 4.8 beta 2 official, Compatibility/OpenGL, virtual Weston/Xwayland at 1920×1080. The source combines `793876eb7` with the activity admission changes in `2b9146e51` and installed Linux runtime extensions. GOD TEST recorded source digest `a38841b5e4faabb56f64e9e63fd11a499746460c94000a041025e7bb564ab151` and engine SHA-256 `34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564`.

Run each case once per mode. Use the [activity scenarios](../../../../tools/godtest/README.md) with six seconds of motion for each car and eight seconds for the blimp. Use the stock track for the Bisonte, runway for the Nitro and airborne start for the blimp. Keep their chase cameras. For each aircraft, use a `smoke` manifest with the aircraft ID, airborne start, pilot view and the continuous phase list `startup, selection, loading, recover, recover, home, shutdown`. The pilot flies two successive stabilization segments. Keep Club Field, daytime, calm wind and seed 20261110. The common arguments are below. Change the target to 0 for the fixed control.

```sh
--graphics automatic --scene-detail low --sky classic --resolution 1920x1080 \
  --window-mode borderless --rendering-method gl_compatibility --rendering-driver opengl3 \
  --dynamic-resolution-source rendered_frame_interval --dynamic-resolution-fps 30 \
  --render-scale 75 --vsync-mode disabled --max-fps 0
```

Alternate the order by vehicle, starting with adaptive on Bisonte, blimp and Corsair. Each launch has an isolated profile. A preliminary Bisonte run omitted the separate ground extension. It used reference physics and failed cadence coverage. Exclude it from both columns. The comparison uses the corrected frozen project for both treatments.

**Reading the measurements.** Each cell lists **fixed → adaptive**. Count complete callback intervals wholly inside the motion segment, combining both consecutive recoveries for aircraft. FPS is the interval count divided by their total seconds. The full segment includes entry stalls. The second view starts two seconds after motion begins to separate initial settling. The p95, late counts and median physics callback bracket use this second view. Late means over 35 ms. The last column retains the worst interval from the full segment. Physics includes scene scripts and instrumentation. No physical monitor was connected.

| Vehicle | Full motion FPS | After 2 s FPS | p95 ms | Late / total | Physics ms | Worst ms |
| --- | --- | --- | --- | --- | --- | --- |
| MT8 Bisonte | 17.20 → 16.70 | 19.14 → 19.00 | 54.65 → 56.12 | 100/100 → 104/104 | 46.42 → 46.48 | 837.56 → 985.96 |
| Nitro Monster Car 2 | 9.84 → 14.69 | 16.02 → 16.21 | 67.94 → 65.45 | 135/135 → 117/117 | 51.93 → 51.35 | 5396.40 → 927.86 |
| 5 m blimp | 42.04 → 42.03 | 42.56 → 42.43 | 25.22 → 25.43 | 0/273 → 0/272 | 5.97 → 5.93 | 27.60 → 29.17 |
| Extra 300 Electric | 68.77 → 70.02 | 69.43 → 70.90 | 17.69 → 17.73 | 5/1526 → 3/1528 | 2.90 → 2.84 | 664.23 → 688.63 |
| F4U Corsair | 56.05 → 53.87 | 56.36 → 56.84 | 19.55 → 19.31 | 3/1303 → 4/1380 | 3.32 → 3.29 | 689.90 → 902.33 |
| Avanti S jet | 56.07 → 56.33 | 56.05 → 56.28 | 19.27 → 19.38 | 2/1168 → 2/1166 | 3.26 → 3.30 | 684.47 → 680.10 |

**Cars.** Both cars tried 67% and restored 75%. The Bisonte's raw mean and p75 improved by 2.9% and 4.0% during the lower trial. Both fell short of the required 5%. On the Nitro they worsened by 0.5% and 0.7%. Both cars spent more than the entire 33.33 ms budget in the median physics bracket alone. The initial 5.40 s Nitro stall with fixed resolution dominates its full-run average. Its adaptive counterpart also stalled before the scale change. Profile the [ground tick and entry stall](../../god-test/2026-12-03-three-host-frame-times.md) separately before lowering the graphics floor. The Bisonte covered 14.21 m and braked to 0.268 m/s in both runs. The Nitro covered 6.74 m and braked to 0.285 m/s in both.

**Airship.** Both passes covered 17.02 m and kept at least 5.29 m ground clearance. The airship used its GDScript reference implementation. It maintained the 75% ceiling with no interval above 35 ms wholly inside the cruise.

**Fixed wing.** All three aircraft used native physics and stayed at 75%. The adaptive Extra and Corsair had one and three unreliable windows respectively during initial stabilization. GOD TEST correctly excluded both full runs. Their numbers above are diagnostic only. Each second stabilization phase had five reliable adaptive windows, no interval over 35 ms and about five seconds of coverage. Fixed → adaptive FPS in those phases was 58.81 → 58.56 for the Extra, 54.71 → 55.12 for the Corsair and 55.22 → 54.98 for the Avanti. This separate check does not change the full-run verdicts.

**Decision.** Keep the 30 FPS recommendation for recognized low-end Compatibility devices and retain saved overrides. The two cars avoided a sustained loss of detail when reducing resolution helped too little. The other vehicles had sufficient headroom at the ceiling. None of these six cases demonstrated a sustained adaptive FPS gain. The next priority is the car physics workload and the large entry stalls. The controller cannot recover time spent on those costs by drawing fewer pixels.

All 12 cases completed without engine errors or loss of focus. Ten had valid data for a single-run screen. The paired manifests and effective graphics preferences matched after removing the target. The source, engine, backend and scenery identities matched within each pair. These short closed-loop passes do not establish statistical significance, native display pacing or aircraft readability.

## Upper-scale experiment on Primis

**VQ-07d, 2026-12-16.** Can an explicit 100% ceiling buy detail in light scenes while keeping a useful reduction under pressure? Repeat the previous 8 s blimp cruise and two consecutive Avanti S recovery phases with `--render-scale 100`. Use a 30 FPS target on both, then 60 on the jet. Keep the same 1920×1080 virtual Weston/Xwayland output, Compatibility/OpenGL, Native bilinear reconstruction, low detail, Classic sky, disabled VSync and no frame cap. Physics remained native for the jet and GDScript reference for the airship. Each launch used a private profile. These are short, ordered runs with different cache histories.

**What failed.** In the original controller (source digest prefix `7e91d95e3a47`), the blimp held 100% at 29.22 FPS. The jet's 60 FPS attempt recorded a 9.30 s interval on its first 100% → 85% request and timed out. The 30 FPS jet run also lacked reliable initial coverage. A second candidate (`bb393d9b824c`) tried 92% for smaller misses above 102% of budget. The blimp hit a 1.99 s interval at that transition and restored 100%. The 60 FPS jet hit 1.22 s on its first 85% trial. Both comparisons were ineligible. The 30 FPS jet stayed at 100% and passed at 39.69 FPS. The smaller downstep did not solve the stall. The traces establish its timing, not a specific driver or shader cause.

**Start scaled.** With the limiter open, try 92% at entry, then verify each increase. The first version (`fbad548772d0`) held 92% on the blimp at 32.63 FPS in motion. Its entry interval was 1.13 s. The jet reached 100% at the lower target and stepped down through 85%, 75% and 67% at the higher target. Both jet runs were ineligible. Their first scaled draws took 1.36 s and 0.93 s, leaving too little of the initial 2 s for the scene to settle. The final version starts that clock on the first new draw and keeps the existing coverage deadline, acceptance rules and raw frame stream.

**Final candidate.** Source digest prefix `f716c1c4b01e5ce3`, controller SHA-256 prefix `c36ad60e4f71b88d`. The first timing column includes every interval tagged to motion, including the interval that crosses into the first pilot phase. The next column counts only intervals fully inside motion, following the six-vehicle comparison above. The p95 uses that second population. The final column includes the crossing interval. No frame cap, VSync or physical display was active.

| Vehicle and target | 3D scale | FPS including entry | In-motion FPS | In-motion p95 ms | Worst ms | GOD TEST |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| Blimp, 30 | 92% | 28.83 | 32.64 | 32.74 | 1144.47 | Valid |
| Avanti, 30 | 92 → 100% | 38.38 | 39.57 | 27.55 | 733.88 | Valid |
| Avanti, 60 | 92 → 85 → 75 → 67% | 50.55 | 53.32 | 21.79 | 1285.34 | Ineligible |

The blimp again covered 17.02 m with at least 5.29 m ground clearance. Only one of 274 in-motion intervals exceeded 35 ms, versus 69 of 246 at the original 100% setting. Its entry cost erased that gain over the short run. On the jet at 30 FPS the controller requested 100% after 7.04 s and confirmed it after 11.06 s. The request coincided with a 324.82 ms frame. The last recovery phase held 100% at 38.38 FPS. The previous 75% screen delivered 42.03 FPS on the blimp and 56.33 FPS on the jet in motion. Raising the ceiling spends spare time on detail and can increase latency.

**60 FPS diagnostic.** Three discarded intervals consumed 603.35 ms of the first 1620.34 ms window. GOD TEST correctly rejected the run. The controller later kept each reduction. Raw mean / p75 improved by 8.5% / 6.4%, 13.5% / 12.2% and 11.7% / 12.0% respectively in the local trial windows. The final five-second phase delivered 61.55 FPS at 67%, with p95 17.40 ms. This short phase cannot qualify the complete flight. All twelve launches finished without engine errors or lost focus. The final raw stream SHA-256 prefixes in table order are `06d63a861cc86cc9`, `d9c8b097ec7b93da` and `5451fbf1f5ba98de`.

**Decision.** Keep the automatic 30 FPS / 75% recommendation. Offer the finer ladder through the existing 100% ceiling on eligible Compatibility devices. The controller can stay at 92% when the measured margin is too small to test full size, even if 100% might be affordable. See the [transition rules](../../../plans/dynamic-resolution.md#feedback-and-transition-contracts) for cap and VSync behavior. Before widening the default, isolate first-use costs, compare cold and warm transitions and inspect small aircraft on a physical display with VSync. No physical presentation or readability conclusion follows from these virtual runs.

**Independent checks.** On the UHD 630 the [shader probe](../../../../research/performance/flight_resolution_audit.gd) verified 1920×1080 → 1766×993 → 1920×1080 with real draws and injected intervals. This checks pixel dimensions independently of GOD TEST's scale receipts. The optional real-time CPU delay control initially kept 67% after removing the delay when run after the VSync change. Running that control first, as in the original probe, restored 75% at 6.81 s with `workload_relief`. Both orders passed the upper grid checks. The delay control remains timing-sensitive. The checked run passed 112 controller checks, 31 timing-lease checks and the GPU policy test. The focused Python suite passed 89 tests. Rechecking the twelve archived traces with the working-tree reducer preserved all cadence verdicts.
