# MetalFX Frame Interpolation readiness experiments

**DT-MAC-12a–c · 12 December 2026 · Source review and portable tests**

[Implementation plan](../../plans/apple-frame-generation.md) · [Baseline and Apple sources](metalfx-frame-generation-2026-12-12.md) · [Run the probes](../../../research/engine-upgrade/metalfx/README.md#frame-interpolation-readiness)

## Decision

The first Mac experiment should answer whether the installed controller can keep composition active for ten seconds over a simple moving opaque box. A positive result permits investigating delivered pairs. A failure here eliminates flight content as a necessary cause. The earlier [M1 witness](DT-MAC-11a/README.md#L845-L851) established actual SDK output in a bounded scene. Its [30 FPS setup](../../../research/engine-upgrade/metalfx/composition_probe.gd#L207-L210) and [direct producer and composition requests](../../../research/engine-upgrade/metalfx/composition_probe.gd#L241-L261) leave the controller interaction open.

## Scope and reproducibility

- OpenRC [6f4f0398](https://github.com/bultodepapas/OpenRCsimulator/tree/6f4f03981aff28ad521b68f50d4ae9862be352ff) supplies all application inputs and patch bytes. The engine review used Godot [4.8 beta 2 at cafc17a1](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/os/os.cpp) with patches 0001–0019, 0021 and 0024–0026 applied to the relevant source files. This was a source inspection. No patched editor was built here.
- Linux x86-64, Godot 4.7.2 stable official ed1daf0bf, isolated minimal imported project with the original tests and transitive OpenRC script dependencies. The [checked runner](../../../tools/godot/run_checked.py) reported 517 policy checks, 89 adapter checks, 24 readiness checks and 13 smoke report controls with zero failures. Both new scripts parsed. Attempting the native diagnostic headlessly exited 1 with `requires_windowed_macos_forward_plus_metal` as intended.
- The C++ runs used GCC 14.2.0 with C++17, assertions, warnings as errors and either optimization or undefined-behavior sanitizer. Outputs matched byte for byte. The scripts reconstruct two headers from the patch files in a temporary directory and reject unknown hashes. No editor, Metal device or simulated display is required to compile them.
- These results characterize specific code and injected inputs. They give no measured native prevalence, GPU time, visual quality, package viability or pilot latency. The new portable cases deliberately recognize several undesirable behaviors. Keep those controls pinned when adding passing successor tests.

## Activation and suspension

[frame_readiness.gd](../../../research/engine-upgrade/metalfx/frame_readiness.gd) exercises the actual application policy and controller with the existing fake backend, a synthetic clock, synchronous polls and injected status replies. Each run has 240 polls 100 ms apart. Each active real observer receives six ideal completions per poll at 60 FPS or three at 30. A reply describes the presenter immediately before or after a modeled transition. The active-owner predicate comes from the controller. This tests the decision at `_poll` and callback delivery. It bypasses the scheduling of `_process`, GPU execution and the render thread.

| Injection | Producer starts | Generation resets | Polls with composition enabled | Longest consecutive run |
| --- | ---: | ---: | ---: | ---: |
| Stable owner | 1 | 0 | 206 | 206 |
| Generation changes with producer, or with either toggle | 6 | 12 | 0 | 0 |
| Generation changes only with composition, before / after reply snapshots | 6 | 12 | 6 / 0 | 1 / 0 |
| One external change at poll 120 | 2 | 1 | 171 | 87 / 86 |
| Cold 30 FPS | 0 | 0 | 0 | 0 |
| Pause at poll 120 with continuing real completions | 2 | 0 | 172 | 86 |
| One additional pending encode with matched completion | 1 | 0 | 206 | 206 |
| Scaler completion ahead of observed real by one ID for one poll | 2 | 0 | 154 | 86 |

**Why the generation injection deserves a Mac test**

1. Switching [the producer](../../../tools/graphics/metalfx/patches/0004-metalfx-frame-inputs.patch#L921-L925) clears frame resources, including [composition](../../../tools/graphics/metalfx/patches/0009-metalfx-frame-composition.patch#L350-L355). Switching [composition itself](../../../tools/graphics/metalfx/patches/0009-metalfx-frame-composition.patch#L907-L912) also clears it.
2. The adapter [cancels the shared presentation source](../../../tools/graphics/metalfx/patches/0011-metalfx-presentation-adapter.patch#L163-L169). The [viewport blit](../../../tools/graphics/metalfx/patches/0011-metalfx-presentation-adapter.patch#L530-L543) can mint a new one even while only real images are being presented through the display link.
3. A source mismatch can [retire the old generation and consume a transition blit](../../../tools/graphics/metalfx/patches/0008-metal-paired-presentation.patch#L1038-L1051). [Retirement](../../../tools/graphics/metalfx/patches/0008-metal-paired-presentation.patch#L392-L399) advances the requested generation.
4. A [changed generation](../../../app/render/frame_generation.gd#L260-L271) outside the special history-sync path triggers [discontinuity handling](../../../app/render/frame_generation.gd#L196-L217), dropping composition, producer, GPU observation and accumulated progress. This can repeat after readmission. Actual event ordering, source attachment and cancellation frequency need a native trace. A new real owner must still force retirement.

**Pause and asynchronous proof.** The [pause signal](../../../app/render/frame_generation.gd#L145-L158) invalidates current history immediately. With a bound simulation paused at tick zero, the experiment first observed re-entry at poll 154, 3.4 s after pause, in both orderings. This requires continuing real completions. Test a held veto, then resume and require a clean warmup. In the last row above the mismatched receipt produced `temporal_gpu_unavailable`. Keep rejecting unmatched work. Measure out-of-order completions and the age of the newest common proven ID before deciding whether repeated observer resets are needed.

**Native decision.** Run [controller_smoke.gd](../../../research/engine-upgrade/metalfx/README.md#installed-controller-on-mac) with the patched editor. Archive the complete `FG_SAMPLE` log, `FG_SMOKE` and rendering configuration. A pass means controller continuity over the sampled tail. A zero `tail_generated_delta` still requires investigation. A positive delta needs independent ordering, epoch and image proof. Inspect source transitions in a render-thread trace even if a 10 Hz poll missed the change.

## Sustained cadence and recovery

[The stream workload](../../../research/engine-upgrade/metalfx/cadence_stream.cpp) uses one persistent scheduler per scenario. A real-only image primes it. Every later source receives a synthetic warm SDK proof unless specified. Real source times and display callbacks advance independently. Source stamps are integer microseconds obtained by flooring an accumulated count of thirds of a microsecond. Frame deltas use the engine's float conversion. The first job is ready 1 ms before callback zero, with a 2 ms modeled conversion. The target is callback time +3 ms and the decision deadline is +2 ms. Choices commit immediately. Each successful pair must have an adjacent matching endpoint. Source IDs, proof success, missing IDs and totals are asserted.

[The runner](../../../research/engine-upgrade/metalfx/cadence_stream.py) changes just the interval bounds in a second temporary copy from `[2P, 2.1P]` to `[2P − 1 µs, 2.1P + 1 µs]`. Each variant exercises 234,000 source intervals across twelve scenarios. The table counts **complete scheduler pairs**. The first priming real is excluded. None of these counts is a delivered FPS result.

| Source → display or fault | Intervals | Current | ±1 µs | Interpretation |
| --- | ---: | ---: | ---: | --- |
| Rational 60 → 120 | 18,000 | 12,000 | 18,000 | 16,666 / 16,667 µs stepping straddles the lower limit |
| Constant 16,666 µs → 120 | 18,000 | 0 | 18,000 | Narrow correction repairs this short stream |
| Same, longer | 36,000 | 0 | 35,998 | Longest corrected streak 20,499. Relative phase moves |
| 60,000/1,001 → 120,000/1,001 | 18,000 | 6,000 | 18,000 | Matched fractional refresh needs its own time base |
| 60 → 120,000/1,001 | 18,000 | 0 | 0 | Small persistent mismatch rejected |
| 60 → 144 | 18,000 | 0 | 0 | Incompatible cadence rejected |
| Rational 60, odd stamps +80 µs | 18,000 | 9,000 | 9,000 | Alternating interval error survives the correction |
| 17 ms → 120 | 18,000 | 17,280 | 17,280 | Even within the bounds a slot may go unused |
| 17 ms, busy at endpoint | 18,000 | 0 | 0 | One orphan and one omitted real, epoch 1 blocked |
| 17 ms, missing drawable at endpoint | 18,000 | 0 | 0 | Same loss with a different target sampling history |
| Busy, fresh epoch at source index 61 | 18,000 | 17,219 | 17,219 | Priming a new proof chain restores pairing |
| 17 ms, incomplete first SDK proof | 18,000 | 17,279 | 17,279 | Fallback without a broken pair |

The [Godot cap](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/os/os.cpp#L722-L737) includes integer `1000000 / max_fps`. At 60 this yields 16,666 µs, a modeled lead of 40 µs per second against exact 60, or one 120 Hz slot in about 208.3 s. Wakeup, target clamping, VSync, GPU work and actual callback jitter change this. Capture all of them. The integer case demonstrates a risk if this increment dominates.

For the endpoint fault we skip callback index 3 either before or after sampling the predicted target, representing no drawable or an outstanding submission. This omits a scheduling opportunity. It does not model the full native submission state. With no reset, 17,999 real-only decisions follow the priming image and one real ID is missing. In the recovery run `blocked_source_epoch` still reads 1 while epoch 2 delivers pairs. Treat it as a scoped identity. Neither a nonzero field by itself nor resetting it to zero is a recovery protocol. In the real app the controller may request a reset sooner. Measure that interval separately.

## Camera and sampling

[The camera probe](../../../research/engine-upgrade/metalfx/frame_readiness.gd) uses OpenRC's [pilot projection law](../../../app/render/pilot_camera.gd), a 1.5 m span and distance `100 + 20i/60` metres for `i = 0…599`. It constructs a perspective projection at each step with near 0.1 and far 21,000. All 600 FOV values differed from their preceding sample or began the series. The [timeline](../../../tools/graphics/metalfx/patches/0004-metalfx-frame-inputs.patch#L269-L287) also compares aspect exactly. Godot [stores](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/math/projection.cpp#L364-L387) `q / aspect` and `q` and [recovers aspect](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/math/projection.cpp#L970-L975) by division. Floating-point rounding varies as the zoom changes.

| Fixed extent | Consecutive equal-aspect groups | Samples at streak ≥5 if only aspect mattered |
| --- | ---: | ---: |
| 2560×1600 | 110 | 409 / 600 |
| 1280×720 | 216 | 178 / 600 |
| 1024×1024 | 1 | 596 / 600 |

These numbers describe this build's precision. They predict neither a native reset rate nor actual eligibility. The actual renderer derives vertical degrees from its projection and has additional guards. Log the raw float bits, viewport intent and discontinuity reason on the patched build.

Apple describes [jitter offset](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatorbase/jitteroffsetx.md) in pixels and [motion scale](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatorbase/motionvectorscalex.md) for displacement toward the previous frame. Godot [centers Halton samples](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_scene_cull.cpp#L54-L63), [divides by viewport extent](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_scene_cull.cpp#L2717-L2731) and applies `0.5 × (1, −1)` on the [Temporal](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/forward_clustered/render_forward_clustered.cpp#L2623-L2633) and [interpolation](../../../tools/graphics/metalfx/patches/0004-metalfx-frame-inputs.patch#L394-L402) routes. At a 1280×720 jitter extent phase zero yields approximately (−0.000390625, +0.000694444) there. The corresponding pixel magnitudes would be 0.5 on each axis. Trace through the final setter and independently measure residual jitter in the already reconstructed color before changing either path. This is a units question, with no device error established here.

The [dynamic shader](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/shaders/forward_clustered/scene_forward_clustered.glsl#L3199-L3205) subtracts each frame's jitter before differencing UV. The [previous camera](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_scene_cull.cpp#L3727-L3737) advances per rendered view. A skipped encode can therefore leave image and motion histories out of step. Reject that pair and test clean recovery. The [implementation plan](../../plans/apple-frame-generation.md#phase-3--keep-the-aircraft-readable-during-zoom) defines the analytic and independent image controls.
