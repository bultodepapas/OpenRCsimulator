# Apple RT verification and release checklist

[Work order](README.md) · [Renderer contracts](renderer.md) · [Source evidence](../../research/ray-tracing/2026-12-12-apple-metal.md)

No row is qualified yet. Use this checklist to prove three separate things in order. The device returns the correct intersection, the game consumes the right visibility, and the pilot gains a usable result at an acceptable cost. A successful command or a pretty still proves none of the other rows.

## Reproduction order

1. Record the OpenRC commit and dirty files, Godot commit, source archive and exact ordered patch hashes, Xcode and SDK, deployment target, command backend, shader/compiler identity, native extension and package hashes. Follow [engine intake](../../../tools/graphics/metalfx/README.md) for distinct editor and release template directories. Run the [source-only patch experiment](../../research/ray-tracing/2026-12-12-apple-metal.md#patch-composition-experiment) before spending a build.
2. With the official pinned ZIP and full repository available, run the existing portable controls from the root. Record every skip, including missing compiler and archive. Use the current SDK for the native runs.

```sh
python3 -B -m unittest discover -s tools/graphics/metalfx -p test_engine.py
OPENRC_METALFX_SOURCE_ARCHIVE="$GODOT_ZIP" \
  python3 -B -m unittest discover -s tools/graphics/metalfx -p 'test_engine*_patch.py'
```

3. Use the [Mac host guide](../../tools/macos-m1.md), [test admission](../../../tools/testqueue/README.md) and [checked runner](../../tools/shared.md#one-godot-script). Keep profiles and outputs isolated. On a shared host preserve the session, report a timeout and follow its recovery procedure. Never start another overlapping capture. Existing [Vulkan fixtures](../../../research/performance/raytracing/README.md) are desktop controls.
4. Reproduce the [Apple fixtures](../../../research/engine-upgrade/metalfx/README.md) on their corresponding historical stack. The [query runner](../../../tools/graphics/metalfx/test_engine_query_patch.py) and [denoised runner](../../../tools/graphics/metalfx/test_engine_denoised_patch.py) use isolated Mobile/Metal projects. Run the new main-device tests separately in Forward+/Metal. Prove actual backend and binding selection with a GPU capture. The diagnostic scene flag is incompatible with sustained accounting.
5. Extend the existing [settings](../../../app/tests/test_rt_settings.gd), [UI](../../../app/tests/test_rt_settings_ui.gd), [capability](../../../app/tests/test_rt_capabilities.gd), [admission](../../../app/tests/test_rt_admission.gd), [scene](../../../app/tests/test_rt_engine_scene.gd) and [static](../../../app/tests/test_rt_static.gd) tests. Preserve integrated-adapter refusal under the **Vulkan** policy. Parse shared scripts on the unpatched engine before the first rendered run.

## Device and build controls

Run a sequence of fresh processes at identical effective settings. Repeat the useful differences as interleaved pairs. If the scene, camera, backend, scale or AA differs, label that comparison as a configuration change.

| ID | Launch | What it isolates |
| --- | --- | --- |
| A | Stock Mobile/Metal, then official Forward+/Metal | Default route and renderer-switch cost, measured separately |
| B | Bare source pin, Forward+/Metal | Custom build and toolchain differences against official High |
| C | Patched binary with feature startup Off | Cost and pixels of carrying patches against B |
| D | Same binary, tracked allocation selected, no scene registration | Allocator and synchronization tax against C |
| E | Armed, marker and self-test complete, no eligible aircraft | Idle cost against D and any unexpected pipeline variant |
| F | Full scene and visibility diagnostic with raster still displayed | AS, uploads, trace and extra texture costs without takeover |
| G | Same scene, lighting consumes the candidate | Complete benefit and overhead against C, including backup |
| H | Same process after deactivation and retirement | Persistent cost of tracked startup, leaked resources or stale commands |

Use native arm64 M1 Air 8 GiB as the constrained Off/refusal and optional API-only control. Add an M2 where available, an Apple9-capable Mac for G and another family or memory size before generalizing. Test the actual newer Mac available to the team and record its family and memory. Add Intel/Compatibility and missing-symbol controls. Keep Windows RTX 3090 and Linux RTX 3060 Ti F2/E4 comparisons isolated, including startup Off pixels and missing-API refusal. The GPU model is a label, never a sole admission condition.

## Known answers and fault injection

Start from [self_test.gd](../../../app/render/ray_tracing/self_test.gd) and the [F2 evidence](../../research/ray-tracing/VQ-RT-F2/README.md). Re-express the tests in the Metal adapter. Share the expected results and give each backend its own binding and flag adapter.

| Case | Input and expected result |
| --- | --- |
| K1 | Two triangles covering a unit half-extent XY square at z = 0. Origin (0.25, 0.10, 10), direction (0, 0, −1). Return instance 1 and distance 10. At x = 1.5 miss. With maximum distance 5 miss. Keep exact diagonal tie cases separate. |
| K2 | Apply the scale, rotation and translation of instance 2. (5.5, 0.3, 10) hits at 9. (5.5, 0.8, 10) misses. Reverse scale and rotation in a disposable control, keeping translation (4, 0, 1). S·R gives an x half-extent of 0.5 instead of 2. The first ray must now miss. |
| K3 | Instance 3 at x = −4, z = 2 with mask 0x02. Ray mask 0x01 misses, 0x03 hits at 8. Make the ray two-sided, reverse triangle winding explicitly and test both directions. Reject unsupported flags before submission. |
| K4 | Exercise zero count, oversized ID, nonzero SBT, bad stride, truncated buffers, NaN and overflow, empty TLAS, unbuilt child, attempted rebuild and stale uniform. No unsafe dispatch or reuse of the old result. |
| K5 | Run the same set in direct and argument bindings. Swap pipelines with different layouts, disable a binding, force invalid allocation and delay the prior completion across a world replacement. Poison a reused valid slot and skip dispatch. No stale slot or outcome becomes current. |
| K6 | Test empty submit, cancelled load, release during build, missed completion registration, command error, device reset and renderer shutdown. Release only proven completed work. Never publish a failed frame as successfully presented. |
| K7 | Force a denied marker write, malformed policy, stale verdict, unfinished previous run, ABI mismatch, unsupported driver and an unqualified memory configuration. No trial startup on a failed prerequisite. Preserve the request and ordinary launch. |

Use a float64 CPU oracle over independently enumerated rendered triangles. Freeze a scale-aware distance tolerance before capture, for example max(0.00001 m, 0.00001 × expected distance) for these small fixtures. Exact hit, miss, mask and instance ID are mandatory away from declared ties. Archive any excluded boundary map. Report excluded counts and thin geometry separately. A test that also passes its deliberate wrong-transform or stale-generation control is invalid.

## Image and flight gates

Capture linear buffers before tone mapping and lossless matched final frames. Store a raster control, raw mask, validity, owner, light ID, sample count, receiver discontinuity view, reference and absolute error. Show the moving sequence at normal speed and slowed down. Use the same exposure and compare the rest of the image outside the footprint. Measure adoption as eligible, accepted and fallback receiver counts with reasons. An all-raster run cannot pass a positive case.

| ID | Workload | Required evidence |
| --- | --- | --- |
| I1 | Stik over marked runway, slope, shelter and self-shadow at 2, 30, 100 m. Add an off-camera caster. | Hard visibility matches the independent reference away from boundaries. No unwanted change in sky, emission, ambient, cloud transmission or unrelated lamps. |
| I2 | Fast low pass, bank, all hinges, flare, gear compression, taxi, damage and restart. P-51 gear up/down as second model. | Same drawn pose and frame. No stale shadow even above one shadow width per frame. Show explicit fallback on uncovered geometry and its return to service. |
| I3 | Noon, haze, low Sun, grazing light, moon transition, no celestial light, native fade, Projected and Off. | Exactly one direct contribution. Verify shadow strength once, independent Vertical aid, no extra darkness, missing cue or illuminated gap. |
| I4 | 1×/2×/4× MSAA wing and wire against sky and ground. Cross two blockers with complementary solar coverage. | No averaged-depth phantom receiver. No leaking soft light from independent scalar minima. Measure edge fallback area and flicker. |
| I5 | Club and Green scenery, lake reflection, magnifier, smoke, canopy, glow, field switches, Workshop, pause, resize and sleep/wake. | Unsupported views stay raster. No cross-view mask, ghost, leaked presenter or retained old-world ownership. |
| I6 | Overcast ambient, night landing lights and two adjacent lamps 2 cm apart, then lost and reacquired light grant. | Distinct emitter identities, no light leak through the airframe, unchanged energy in the untraced lamp. Gate these rows only for their separate feature. |
| I7 | Matched quiet and moving high-contrast scenes with no denoiser, MetalFX denoised, converged reference and ordinary scaler. | Per-input debug views, guide consistency, disocclusion, scale, history reset, cold/warm presentation and transparent overlays. Required only for 13d. |

For soft shadows follow the [parent image gates](../optional-ray-tracing.md#5-budgets-and-gates). Compare 16 samples with at least 256 reference directions, verify convergence with more directions and independent seeds. Require mean absolute visibility error ≤0.02 and p95 ≤0.10 in each predeclared region, including thin parts. Check umbra luminance within 5% of the matched native control in native range and compare a relit reference. Declare a separate near-black rule before measurement. Establish 4- and 8-ray limits in S2 before offering those modes. A failed thin crop cannot disappear into a full-frame mean.

Perform a blinded A/B flight review of ordinary approaches and distant orientation over sky, clouds and trees. Ask the pilot to identify the flare, ground separation and any temporal instability. A pass requires visible improvement in a predeclared defect region and pilot acceptance, with usable coverage in that region. If a full pilot-visible workload shows no gain, stop that tier.

## Performance and resource gates

Apply the [Apple campaign](../apple-silicon-performance.md#campaign-protocol-and-acceptance-budgets) and [shared RT protocol](../optional-ray-tracing.md#7-verification). The PC cost figures are comparisons only.

- **Resolution.** At 2× Retina target actual native panel pixels for full-screen output and reconstructed 3D. On the M1 Air panel that is 2560×1600. Track logical points, window, drawable, actual internal, trace, reconstructed and physical output separately. At 1× or on Intel start at 1920×1080, higher resolutions next, 720p last. Log refresh, mirroring and scaling. A window size cannot establish presentation.
- **Screen.** Measure the same accepted flight and input tape after 30 s warm-up for 120 s per process. At least five independent pairs, alternating order AB/BA. Run A/A and observer controls, record all attempts and include cold launch and first-use stalls separately. Do not claim a sub-0.2 ms improvement from early comparisons.
- **Qualify.** Eleven alternating Off/On independent process pairs on the exported package for S6. Baseline and finalist each need three independent 30-minute active-flight soaks after warm-up. Compare early and final five minutes. Separate AC and battery. Run five cold and five warm loads, 20 ownership transitions and the [50-cycle package gate](../../DESKTOP-DELIVERY-PLAN.md#accepted-step-register).
- **Timing.** At the declared 60 Hz target require process-loop p95 ≤18 ms, p99 ≤25 ms and active simulation/wall 0.99–1.01. Report actual displayed cadence, repeated frames, hitch bursts, >50 ms events, input latency and thermal state. Pair by matching pose/tick, camera and workload. Report per-run distributions and uncertainty across runs. Use p95 of matched differences for added cost. Subtracting two p95s does not give that value.
- **Proposed X4.0 screening limits.** Use the parent ≤0.25 ms added CPU p95 for the first tier and patched-Off tolerance max(0.10 ms, 1% of control p95), with zero RT work and reproducible deterministic Off image equality. For the initial Apple experiment propose a full-effect GPU p95 increment ≤min(1.0 ms, measured available 60 Hz GPU headroom). Define headroom as max(0, 16.67 ms − baseline GPU p95 − measured timing uncertainty). If timing attribution is missing, leave cost unqualified. Include allocator changes, raster backup, extra depth stores, binding and reconstruction effects. Freeze or revise these **proposals before** the first candidate measurements.
- **Memory.** Begin with a proposed incremental peak cap of 64 MiB for the single-aircraft shadow trial, limited further by measured stable headroom. Include AS, scratch, expansions, maps, validity, uploads, pipeline allocations and overlap with retiring generations. The denoiser needs a separately approved budget. Unknown headroom, increased sustained swap, pressure, unbounded retained growth or exhausted reservations stop admission. Do not add RSS and GPU allocations as disjoint totals on unified memory.
- **Measurement sources.** Use Xcode frame captures and Metal API/Shader Validation for correctness. In separate runs compare validation on and off. Attribute upload, AS build, pass, encoder gaps, stores and submission with the GPU timeline and available counters. Label whole-command-buffer elapsed time separately from isolated trace cost. Use uninstrumented release runs for pacing. Preserve an explicit “unavailable” for unsupported counters.

## Receipt and rollback

For each comparison store one immutable manifest and bounded per-frame data under the project's [evidence rules](../../DOCUMENTATION.md#evidence-and-link-checks).

| Record | Minimum useful data |
| --- | --- |
| Identity | Commit, tree state, installed resources, engine/editor/template and shader hashes, CPU/GPU, registry ID scope, family, memory, OS build, SDK, power, display geometry, actual renderer, physics backend and executed native counters |
| Request | Mode and quality, policy and provider ABI, self-test key and result, attempt marker state, tested label, effective samples, synchronization and binding |
| Frame | Flight step, render serial, viewport and scene generations, pose, camera, light, caster counts by reason, total/accepted receivers, fallback reason, samples and actual rays |
| Resources | BLAS hits, rebuilds, TLAS updates, active/in-flight/retiring bytes, peak scratch, pressure, GPU scopes, completion serial and errors |
| Outcome | Source of timing, paired counts, exclusions, observed consumption, presented evidence, changed pixels, pilot verdict and separate software, replay, speed and release decisions |

Before release require matching [flight-log replay](../../FLIGHT-LOGGING.md) under the same executed backend, source and input tape. A graphics test that falls back to reference physics must be recaptured for a native claim. Preserve existing recovery, package signing, notarization and distribution gates. A locally signed editor alone cannot qualify the public export.

**Stop and recover.** Disable the affected provider, invalidate its epoch, preserve the complete raster route, quarantine unfinished resources and suppress the next trial after a failure. Test a missing library, incompatible template, interrupted restart and downgrade with saved RT On. Stock must open without a retry loop or rewritten preferences. Keep historical receipts. After two materially different failed attempts at a gate record the counterexample and leave that capability blocked, as required by [VQ-RT](../optional-ray-tracing.md#9-risks-and-stop-rules).
