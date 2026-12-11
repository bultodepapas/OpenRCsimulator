# VQ-RT-F3, F5 and F6: self-test, caster scene and feasibility ledger — 11 December 2026

[Plan](../../../plans/optional-ray-tracing.md#61-foundation) · [F1 and F2 record](../VQ-RT-F2/README.md) · [Fixtures](../../../../research/performance/raytracing/README.md)

**Result:** real aircraft trace correctly through the application's own registry on the official engine. Tier 1 fits its GPU and CPU budgets with a wide margin on the RTX 3060 Ti, provided the early-out is a geometric bounds test. The three-probe early-out of the first design is wrong in wide penumbras and is withdrawn. One aircraft, the Extra 300 electric, breaks the memory budget. Timings come from a GPU shared with another workload and are indicative.

| Identity | Value |
| --- | --- |
| Engine and device | Godot `4.8.beta2.official.cafc17a19`; NVIDIA GeForce RTX 3060 Ti, driver 620.70.10; Forward+ on Vulkan; 1920×1080 window |
| Application source | Aircraft and presentation code from snapshot `d75432669` on the test host, plus the ray-tracing modules of this step |
| Modules under test | [`scene_geometry.gd`](../../../../app/render/ray_tracing/scene_geometry.gd), [`device.gd`](../../../../app/render/ray_tracing/device.gd), [`scene_registry.gd`](../../../../app/render/ray_tracing/scene_registry.gd), [`self_test.gd`](../../../../app/render/ray_tracing/self_test.gd) |
| Fixtures | [`f6_gpu_ledger.gd`](../../../../research/performance/raytracing/f6_gpu_ledger.gd) on the GPU; [`f6_fleet_geometry.gd`](../../../../research/performance/raytracing/f6_fleet_geometry.gd) headless |
| Kept here | Five ledgers, one receipt and five lossless images. Each GPU run took about 20 s; GPU temperature stayed at 39–40 °C. |

## F3: runtime self-test

- The self-test ran before every ledger and passed each time: ten rays with fixed expected results through four instances of one quad, covering a rotated and non-uniformly scaled instance, a masked-out instance, a flipped instance under both culling modes and a ray limit.
- It takes 73–127 ms on first use, almost all of it shader and pipeline compilation.
- The pure admission policy and the settings resolver have headless tests: `test_rt_capabilities.gd` 105 checks, `test_rt_settings.gd` 56 checks.
- Not done: the refusal check on a host without ray tracing and under Compatibility, and wiring the self-test result into admission.

## F5: caster scene

- The aircraft's ray-traced caster set is taken from the projected cue's bind-time shape, so both always agree on what casts: one static stream in the model frame and one stream per articulated part. `test_rt_scene_geometry.gd` has 33 checks, including a model with a hinge, a blended canopy and a non-casting marker.
- Geometry is validated on the CPU before upload: finite and bounded positions, index range, triangle-list counts and a checked span.
- Each rigid part is one BLAS built once. Per frame, the registry reads the transforms on the main thread and rebuilds the TLAS on the render thread.
- Not done: the census against the casters the raster renderer draws for each shadow technique, the flight shell producer, static field objects, the ownership mechanism test and the late-moving-node test.

Caster sets of stock aircraft, measured headless:

| Aircraft | Casters | Triangles | Stream bytes | CPU collect + intake |
| --- | ---: | ---: | ---: | ---: |
| Ugly Stik 60 | 7 | 165,768 | 6.0 MB | 0.12 s + 0.12 s |
| Extra 300 electric | 6 | 1,091,517 | 39.3 MB | 0.73 s + 0.83 s |
| P-51D Mustang 120 | 15 | 52,862 | 1.9 MB | 0.03 s + 0.04 s |
| Turbo Lumber Evolution | 8 | 47,031 | 1.7 MB | 0.03 s + 0.04 s |
| F4U Corsair 250 | 34 | 337,664 | 12.2 MB | 0.24 s + 0.27 s |
| Guaro3d Twin Porter | 7 | 147,490 | 5.3 MB | 0.09 s + 0.11 s |

CPU times are from the development VM, not the test host. The streams are triangle soup, 36 bytes per triangle.

## F6: ledger

The aircraft flies a slow pass with roll and moving control surfaces, so every frame has new instance transforms. The sun is 65° above the horizon with a 0.53° disc. GPU times are medians of 30 frames from RenderingDevice timestamps, in milliseconds.

| Measure | Ugly Stik | P-51D | Extra 300 electric |
| --- | ---: | ---: | ---: |
| Build all BLAS, upload included | 100 | 33 | 737 |
| Engine GPU memory added | 25.8 MiB | 8.3 MiB | 169.9 MiB |
| TLAS rebuild per frame, GPU | 0.058 | 0.064 | 0.056 |
| Transform snapshot + commit per frame, CPU p95 | 0.04 + 0.04 | 0.11 + 0.06 | 0.05 + 0.03 |
| 1080p ground receivers, 1 ray per pixel | 0.19 | 0.19 | 0.19 |
| 1080p, 16 samples, every pixel | 3.03 | 3.03 | 3.03 |
| 1080p, 16 samples, three-probe early-out | 0.58 | 0.58 | 0.58 |
| 1080p, 16 samples, bounds early-out | 0.05 | 0.06 | 0.06 |
| 1080p, 64 samples, bounds early-out | 0.10 | 0.12 | 0.16 |
| Worst case: every 1080p ray crosses the aircraft, 16 samples | 3.28 | 3.89 | 3.15 |
| Same, bounds early-out | 1.92 | 3.78 | 1.13 |
| 512² ground window, 64 samples, bounds early-out | 0.39 | 0.98 | 0.29 |

Stik heights of 2 m, 10 m and 100 m give the same screen costs. In the 512² window at 6 m width, penumbra texels grow from 1,132 at 2 m to 4,538 at 10 m and 27,376 at 100 m, where no umbra remains. This matches the computed penumbra width of 0.93% of the height.

| Image | Shows |
| --- | --- |
| [`stik-2m-window-64-bounded.png`](stik-2m-window-64-bounded.png) | Sharp shadow just above the ground |
| [`stik-10m-window-64-bounded.png`](stik-10m-window-64-bounded.png) | 9 cm penumbra |
| [`stik-100m-window-64-bounded.png`](stik-100m-window-64-bounded.png) | All penumbra, smooth |
| [`stik-100m-window-64-probes-defect.png`](stik-100m-window-64-probes-defect.png) | The same view with the three-probe early-out: white speckle through the penumbra |
| [`stik-through-aircraft-16.png`](stik-through-aircraft-16.png) | 1080p sheet of receivers 3 m behind the aircraft: gear, propeller and control surfaces resolved |

## Findings

1. **The three-probe early-out is wrong.** When the aircraft covers a small part of the solar disc, three agreeing probes often all miss it and the texel is returned fully lit. At 100 m it classified 11,120 texels as penumbra where the full evaluation finds 27,376. The visible result is speckle. An independent review had predicted this failure mode.
2. **A bounds test replaces it and is far cheaper.** The cone from a receiver to the solar disc either can or cannot reach the caster's bounding sphere. Outside, the pixel is lit without tracing. Inside, every sample is traced. This is exact, has no noise of its own, and brings the 1080p cost to 0.05–0.16 ms because few pixels lie in the shadow's footprint.
3. **The worst case is a close view where the footprint fills the screen:** 1.1–3.8 ms for 16 samples. A real close view covers part of the screen, so the cost scales with that part. Per-part bounds, fewer samples at close range or a cap on the traced area are the available remedies; none is chosen yet.
4. **Tier 1 budgets against these measurements.** GPU limit 0.7 ms: 0.06 ms for the TLAS plus 0.05–0.16 ms of tracing in ordinary views. CPU limit 0.25 ms: about 0.1 ms in GDScript, so no native code is needed for the per-frame path. Memory limit 32 MiB: the Stik and the P-51 fit; the Extra 300 electric needs 170 MiB.
5. **The Extra 300 electric needs a lighter caster.** Its 1.09 million casting triangles also take 0.7 s to build and 1.5 s to collect and validate on the CPU. Options are the existing cooked-caster representation, the flight shell's silhouette, or refusing the aircraft. Until one is chosen, the registry must refuse casters above a triangle limit.
6. **Collection and validation cost CPU time at load:** 0.2 s for the Stik. It belongs on the loading path, not in a frame.

## What this does not show

- No image from the game, no composite and no lighting integration. The receivers are an analytic ground plane.
- No comparison with a reference tracer beyond the consistency of sample counts.
- No frame pacing, no whole-flight cost and no dedicated-host timing.
- No static world casters, no second aircraft, no other GPU or driver.
