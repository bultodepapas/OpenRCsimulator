# Apple Metal ray tracing audit and integration experiments

**VQ-RT-X4 · 12 December 2026** · [Implementation sequence](../../plans/apple-metal-rt/README.md) · [Renderer design](../../plans/apple-metal-rt/renderer.md) · [Release checks](../../plans/apple-metal-rt/qualification.md)

**Scope.** Reviewed [OpenRC 1a9c2ea3](https://github.com/bultodepapas/OpenRCsimulator/tree/1a9c2ea3ef9470c8c6e069a1cfc4713e1e917453) and [Godot 4.8-beta2 at cafc17a1](https://github.com/godotengine/godot/tree/cafc17a192acf67903910a68aeb3c076c0907a4b). Line numbers below refer to those revisions, including physical patch lines. Replayed patch application on the affected Godot files and executed portable source controls on Linux. Existing Mac and desktop GPU results belong to the cited historical builds. No new engine build, Metal dispatch, flight capture or performance result is claimed.

**Recommendation.** Reuse the small compute-query backend and the desktop scene semantics. Keep the original raster shadow until a current receiver can use the traced result safely. The larger MetalFX experiment can inform later radiance work. Its diagnostic budgets, single static scene and full-image replacement are unsuitable for ordinary flight.

## What the simulator actually does

| Evidence | Finding | Consequence |
| --- | --- | --- |
| [Parent plan](../../plans/optional-ray-tracing.md) §§2, 6, 10 and [roadmap](../../../ROADMAP.md#graphics-landscape-and-readability) | The starting-point inventory predates the implementation. F2, S1, E3/E4, N1, O1, R0 and X1 have evidence. X4 assigns Apple to DT-MAC-13d with shared settings and registry. | Read executable code and dated step reports first. Preserve the C++ engine-first decision and treat public delivery as open. |
| [Official-engine composite](../../../app/render/ray_tracing/shadow_composite.gd#L157) and [S1](VQ-RT-S1/README.md) | The actual A2 callback runs **post-transparent**, despite the earlier §4.5 scheduling text. Resolved depth supplies a receiver and a lighting estimate scales color. A1 offered little improvement over the existing flat silhouette. | Use A2 for comparisons. Whole-color darkening can attenuate transparent layers, emission and other lights. Test roof, slope and self-shadow first. |
| [Vulkan engine patches](../../../tools/graphics/raytracing/README.md#patches), [E3](VQ-RT-E3/README.md), [E4](VQ-RT-E4/README.md) | 0001 selects Vulkan fragment queries. 0006 and 0008 gather native geometry and batches. 0011 decides caster ownership before shadow culling. 0013 bounds work. 0014 fixes a separate shutdown issue. 0012 is retired. E4 reports a close-up with 86 aircraft marks and 131 BLAS. | Reuse the census, poses, selection and test intent. A per-view compute mask can still fail after culling. Do not inherit early removal of native casters. |
| [Night](VQ-RT-N1/README.md), [ambient](VQ-RT-O1/README.md), [specular](VQ-RT-R0/README.md), [X1](VQ-RT-X1/README.md#flight-cost) | The patched renderer has lamp visibility, ambient occlusion, specular occlusion and approximate caster hit color. X1's +0.177 ms at 1080p and +0.491 ms at 4K are RTX 3090 flight **frame p50 deltas** in their stated trials. | No conversion to Mac timings, isolated GPU durations or sustained p95. Material-aware reflections would require additional hit shading. |
| [Launcher](../../../app/main.gd#L3911-L3958), [settings](../../../app/render/ray_tracing/settings.gd#L7-L42), [UI](../../../app/ui/settings_screen.gd#L1260-L1288) | Saved modes are Off or aircraft shadows. The global delivered list is empty. The developer switch bypasses admission, latch and saved verdict, defaults lamps on and excludes flight shells. The normal path can continue after a failed latch write. | Keep Settings and launch on one provider-scoped delivery list. Require durable protection before a Metal test. Never use the existing bypass as evidence of player admission. |
| [Device](../../../app/render/ray_tracing/device.gd#L47-L74), [controller](../../../app/render/ray_tracing/controller.gd#L457-L489), [policy](../../../app/data/gpu/ray_tracing_policy.json#L43-L50) | Both bindings run the same device self-test. It needs a generic query and a pipeline for a nonzero hit shader binding table (SBT). Policy expects discrete devices and 6000 MiB total VRAM. | A Metal GPU that can execute the query can still fail this test correctly. Create a separate provider test. Preserve all existing Vulkan checks. |
| [Admission](../../../app/render/ray_tracing/admission.gd#L53-L89) and [capabilities](../../../app/render/ray_tracing/capabilities.gd#L204-L212) | Existing verdict key uses adapter name, driver version and build. Only a sole pending self-test can start without a completed verdict. | Add provider, ABI, OS, shader and synchronization identities. Never reuse a successful desktop verdict for Metal. |
| [Fleet ledger](VQ-RT-F6/README.md), [gear](../../../app/aircraft/ugly_stik_gear_flex.gd#L149-L173), [people tests](../../../app/tests/test_rt_static.gd#L1298) | F6's scripted Stik has 165,768 triangles. Gear vertices deform. M1a in the RT plan refers to people batches, with a remaining GPU gate. | A rest mesh can be wrong at touchdown. M1a is unrelated to the Apple M1 chip. Measure actual expanded geometry. |
| [Apple project setting](../../../app/project.godot#L61-L77) and [12 December M1 baseline](../god-test/2026-12-12-angela-standard/README.md) | ARM64 selects Mobile by default. The earlier M1 Air run saw a 2880×1800 window on a 2560×1600 panel. Stik movement measured 34.3 FPS by day and 36.8 at night. Fixed-wing physics fell back to reference after a world fingerprint mismatch. | That workload supplies a compatibility warning. It cannot serve as an identical Forward+/Metal RT control or a native physics result. |

### Other branches checked

- [ray-tracing at 47468d9c](https://github.com/bultodepapas/OpenRCsimulator/tree/47468d9cca1ea22b49569f99aea8a2fb66e00bd6) contributed five documentation changes relative to its merge base. At review it was 840 commits behind the audited main. The implementation lives on main.
- [Native C++ shadow proposal](https://github.com/bultodepapas/OpenRCsimulator/blob/f02f460405fe15f9937946e03d9c721b59b72db0/docs/plans/native-shadows/ray-tracing.md) supplies the shelter, thin-strip and joint-coverage counterexamples. Its standalone renderer is a separate proposed host. Share geometry expectations and test scenes without coupling its device objects to Godot.
- [NVIDIA audit](https://github.com/bultodepapas/OpenRCsimulator/tree/78a55683ee61aa0494601773cfaab3bfac2175d6/docs/research/nvidia-audit-2026-12-06) and [renderer routing](https://github.com/bultodepapas/OpenRCsimulator/tree/5d4cbeadddf65afaecac9d9d605ef85c3523d193) were compared against the base. Keep Windows vendor integration independent. The [P1 result](VQ-RT-P1/README.md) already records why adopting the fork's path tracer wholesale failed.

## Apple work already present

- [0005](../../../tools/graphics/metalfx/patches/0005-metal-triangle-query.patch#L513-L526) checks macOS 12+, process opt-in and device support **before** allocator creation. It selects native hazard tracking. Lines 8–10, 297–305, 549–577 and 631–747 implement a distinct compute-only triangle query with immutable structures, constrained flags and zero hit-table offsets. Lines 93–168 declare indirect BLAS reads and lines 928–945 repair SPIRV-Cross binding handling.
- [0018](../../../tools/graphics/metalfx/patches/0018-metal-rt-scene-inputs.patch#L8-L28) can expand original indexed data and observe a CPU-checked hit. The [diagnostic contract](../../../tools/graphics/metalfx/README.md#renderer-owned-scene-geometry-diagnostic) describes a synchronous observation. Its 64 MiB input budget and 256 MiB AS/scratch charges are cumulative attempts. Repeated allocation can exhaust them even when the live footprint stays small.
- [0021](../../../tools/graphics/metalfx/patches/0021-metal-rt-extension-abi.patch#L1-L38) preserves upstream unsigned signatures while validating full integer inputs. Include extension API and bad-integer tests on both build targets.
- [0027](../../../tools/graphics/metalfx/patches/0027-metalfx-opaque-rt-view.patch#L627) leaves the guide gate false. Lines 733–773 and 2011–2136 restrict scene, camera, motion, material, lights and surface count. Lines 1280–1394 trace primary geometry and a cosine-weighted environment visibility sample with literal albedo. The consumer owns the whole image. Lines 852–903 and 1636–1662 show reset, constant guides and placement after opaque rendering. It cannot become a pre-lighting shadow effect by flipping the gate.
- [Recorded M1 fixtures](../../../research/engine-upgrade/metalfx/README.md#L182-L211) include 39 native query cases, two denoised binding modes and nine scene cases plus a move-during-capture control. A geometrically correct hit can belong to a stale pose. A [private override](../desktop-delivery-investigations/DT-MAC-11a/README.md#L1779-L1791) witnessed GPU completion on flat ground and a pilot head. No moving-aircraft qualification follows.

## Godot source boundaries

All links below point at the actual engine pin. Recheck line numbers after each rebase.

| Source | Consequence for implementation |
| --- | --- |
| [Driver creation](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/metal/rendering_context_driver_metal.cpp#L108-L110) and [RT stubs](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/metal/rendering_device_driver_metal.cpp#L2378-L2434) | The pinned Metal renderer creates the MTL3 driver. Its original BLAS, TLAS and trace calls reject the operation. Generic RenderingDevice symbols cannot enable it. |
| [RD build](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_device.cpp#L516-L614) and [Metal reflection](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/metal/rendering_shader_container_metal.cpp#L324-L389) | Account for the generic SBT check and resolve actual MSL target, resource layout and direct versus argument bindings. |
| [SPIRV-Cross type](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/thirdparty/spirv-cross/spirv_msl.cpp#L16707-L16716), [flags](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/thirdparty/spirv-cross/spirv_msl.cpp#L8030-L8044) and [custom IDs](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/thirdparty/spirv-cross/spirv_msl.cpp#L10364-L10377) | The pin translates explicit queries to `intersection_query`. Verify any-hit termination and user instance IDs. A dedicated MSL intersector is a separate measured optimization. |
| [Directional cull](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_scene_cull.cpp#L3260-L3279) and [desktop exclusion](../../../tools/graphics/raytracing/patches/0011-openrc-rt-engine-shadow-ownership.patch#L518-L543) | The decision to exclude a caster can precede a failed mask. Keep the full fallback. |
| [Depth creation](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/storage_rd/render_scene_buffers_rd.cpp#L825-L844), [prepass](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/forward_clustered/render_forward_clustered.cpp#L2196-L2258) and [opaque setup](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/forward_clustered/render_forward_clustered.cpp#L2275-L2294) | Depth prepass is conditional. The resolved-depth request does not guarantee one ran. Place the proposed pass after verified pre-opaque work and before the lighting uniform set. |
| [Depth resolve](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/shaders/effects/resolve.glsl#L42-L66) | One mode averages depths. At a two-surface boundary the average may be on neither surface. The GI path has different logic. Test the actual path and original samples. |
| [Motion selection](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/forward_clustered/render_forward_clustered.cpp#L1176-L1182) and [motion draw](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/forward_clustered/render_forward_clustered.cpp#L2313-L2342) | Upscaling can draw moving opaque geometry through another color list. Cover both bindings and their shared layout, including pipeline changes. |
| [Fade and packing](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/shaders/forward_clustered/scene_forward_clustered.glsl#L2609-L2645) and [opacity](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/shaders/forward_clustered/scene_forward_clustered.glsl#L2728-L2739) | Select the raw candidate before fade for the admitted receiver. The desktop [join](../../../tools/graphics/raytracing/patches/0001-openrc-rt-sun-visibility.patch#L435-L451) includes a full-strength branch when native opacity is near zero. Exclude that behavior from this Apple trial. |
| [Argument upload](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/metal/rendering_device_driver_metal.cpp#L1506-L1517), [segment end](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/metal/rendering_device_driver_metal.cpp#L2497-L2500) and [copy flush](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/metal/rendering_device_driver_metal.cpp#L2606-L2632) | New private uniform sets can generate a wait in the copy queue. Test the [one-write upload](../../../tools/graphics/metalfx/patches/0027-metalfx-opaque-rt-view.patch#L384-L526) separately from the full RT view and measure actual stalls. |

## Patch composition experiment

Used Git 2.56.1 on Linux. Fetched the 59 pre-existing Godot source files required by the 37 patches at the pin. The complete union also includes 26 created files. Verified all 24 Metal patch SHA-256 values against the [0026 list](../../../tools/graphics/metalfx/test_engine_displaylink_resize_patch.py#L23-L48) and [0027 pin](../../../tools/graphics/metalfx/test_engine_opaque_rt_view_patch.py#L18-L23). Applied each ordered series in an isolated fresh directory with whitespace errors fatal. No manual rejects, three-way resolutions or code compilation were used for this matrix.

| Sequence | Actual source result |
| --- | --- |
| M = MetalFX 0001–0019, 0021, 0024–0027 | All 24 apply. 73 paths touched. |
| V = desktop RT 0001–0011, 0013, 0014 | All 13 apply. 23 paths touched. The two series share 11 paths. |
| M then V | V0001 fails at `render_forward_clustered.cpp:31`. Removing M0027 alone also fails there. |
| V then M | M0004 fails at the same file and line. Reordering the complete stacks is insufficient. |
| M0005 + M0010 + M0021 then V | Text applies. M0010 calls `ensure_command_buffer()` twice. The pin lacks it and this subset omits the [M0007 helper](../../../tools/graphics/metalfx/patches/0007-metalfx-denoised-binding.patch#L14-L30). Reject this tempting shortcut. |
| M0005 + M0010 + M0018 | M0018 fails in multiple files beginning with `rendering_device_driver_metal3.cpp:61`. Extract the useful index checks instead of transplanting the capture. |
| Small = M0005 + only M0007's `metal3_objects.h` hunk + M0010 + M0021 | Applies alone. Small then V and V then Small both apply and yield the same bytes for all 59 resulting files in this reduced comparison. This is a source candidate. Build, ABI, shader and device checks remain open. |

**Reproduce.** From the audited OpenRC root set `GODOT_PIN_ROOT` to the pristine Godot pin directory. The script reads only affected files. Use Python 3.11+ with assertions enabled. Temporary trees are disposable. For an actual build use the fully verified [source intake](../../../tools/graphics/metalfx/README.md), preserving the header extraction as its own reviewed patch with a digest.

```python
from pathlib import Path
import os, re, shutil, subprocess, tempfile

root = Path("tools/graphics")
godot = Path(os.environ["GODOT_PIN_ROOT"]).resolve()
def series(name, numbers):
    result = []
    for number in numbers:
        path, = (root / name / "patches").glob(f"{number:04d}-*.patch")
        result.append(path.resolve())
    return result

m = series("metalfx", [*range(1, 20), 21, 24, 25, 26, 27])
v = series("raytracing", [*range(1, 12), 13, 14])
header = "drivers/metal/metal3_objects.h"
def touched(seq):
    return set().union(*(set(re.findall(r"^diff --git a/(\S+) b/", p.read_text(), re.M)) for p in seq))

paths = touched(m + v)
print(len(touched(m)), len(touched(v)), len(touched(m) & touched(v)))
def trial(label, seq):
    with tempfile.TemporaryDirectory() as temp:
        folder = Path(temp)
        for rel in paths:
            if (godot / rel).is_file():
                (folder / rel).parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(godot / rel, folder / rel)
        for item in seq:
            patch = m[6] if item == "H" else item
            flags = ["--include=" + header] if item == "H" else []
            r = subprocess.run(["git", "apply", "--whitespace=error", *flags, str(patch)],
                               cwd=folder, capture_output=True, text=True)
            if r.returncode:
                print(label, patch.name, r.stderr.splitlines()[0])
                return None
        print(label, "applied", "helper", "ensure_command_buffer(" in (folder / header).read_text())
        return {rel: (folder / rel).read_bytes() for rel in paths if (folder / rel).is_file()}

small = [m[4], "H", m[9], m[19]]
assert trial("M", m) and trial("V", v)
trial("M+V", m + v)
trial("V+M", v + m)
trial("no helper", [m[4], m[9], m[19]] + v)
trial("capture", [m[4], m[9], m[17], m[19]])
assert trial("small", small)
a = trial("small+V", small + v)
b = trial("V+small", v + small)
assert a and a == b
print("equal files", len(a))
```

**Executed source controls.** Python 3.12.16 and g++ 14.2.0, `python3 -B tools/graphics/metalfx/test_engine_opaque_rt_view_patch.py -v`. Five passed, covering gate and shader hashes, startup Off, renderer guard and teardown, primary ranges and command identity, and immutable upload with failed mapping. The sixth, exact full-archive catalog and guard order, skipped because the official ZIP was unavailable. The selective patch experiment does not validate the complete source catalog.

## Quantitative checks before the GPU run

These calculations bound allocation and sampling choices. They are independent of frame-time measurements.

| One set at 1:1 | 1920×1080 | 2560×1600 | 3840×2160 |
| --- | ---: | ---: | ---: |
| Proposed RG16Float mask at 4 bytes per pixel | 7.91 MiB | 15.625 MiB | 31.64 MiB |
| 0027 guide and intermediate textures at 54 bytes per pixel plus 2 bytes for exposure | 106.79 MiB | 210.94 MiB | 427.15 MiB |
| Full-view 16-ray budget before rejection | 33,177,600 | 65,536,000 | 132,710,400 |

[Texture definitions](../../../tools/graphics/metalfx/patches/0027-metalfx-opaque-rt-view.patch#L700-L726) imply 50 bytes per pixel for the full-size array members plus 4 for primary depth. Three 2560×1600 mask sets alone occupy 46.875 MiB before extra tags, alignment, raster fallback, AS, scratch or history. Three full 4K masks exceed the proposed 64 MiB trial cap. Measure actual lifetime overlap. Reduce the admitted rectangle or improve resource reuse under completion proof before changing the budget.

A 20 mm opaque strip centered on a circular Sun of 0.53° diameter at 100 m has projected disc radius `r = 100 tan(0.265°)`. With `u = 0.01 / r`, its blocked fraction is `2 (asin(u) + u sqrt(1-u²)) / π ≈ 0.02753`. The closest raw 16-ray equal-weight fraction is zero. That sample misses the 0.02 absolute-error target. A centered strip crop can expose a problem that an image-wide average hides. Verify actual thin-part crops, compare spatial integration and reject unsupported quality levels. This analytic example alone predicts no whole-image score.

## External engineering research

Reviewed 12 December 2026. These Apple references explain API behavior or provide implementation patterns. The integration choices and budgets are proposals for OpenRC. Verify deployment targets independently of API availability.

### Device and shader choices

| Primary sources | Application to OpenRC |
| --- | --- |
| [Metal feature tables, pp. 2–6](https://developer.apple.com/metal/Metal-Feature-Set-Tables.pdf) · [M3 GPU architecture](https://developer.apple.com/videos/play/tech-talks/111375/) | Apple lists M1 as Apple7, M2 as Apple8 and M3/M4 as Apple9. Compute RT predates the Apple9 fixed-function accelerator. Use the earlier devices for API controls and Apple9-capable hardware for the first performance trial. |
| [Compute support](https://developer.apple.com/documentation/metal/mtldevice/supportsraytracing) · [Render-stage support](https://developer.apple.com/documentation/metal/mtldevice/supportsraytracingfromrender) · [GPU family query](https://developer.apple.com/documentation/metal/mtldevice/supportsfamily%28_%3A%29) | Query the selected device. Compute and render-stage support are different. Keep family checks as an explicit hardware policy. An API-only Mac need not have dedicated intersection hardware. |
| [Metal Shading Language specification, ray tracing types](https://developer.apple.com/metal/Metal-Shading-Language-Specification.pdf) · [WWDC23 guide](https://developer.apple.com/videos/play/wwdc2023/10128/) | Compute intersectors and explicit queries have different language floors. For the existing query path verify MSL 2.4 or later, the selected compiler, SDK and OS. Check the compiler's actual emitted resource bindings. |
| [Hybrid rendering](https://developer.apple.com/videos/play/wwdc2021/10150/) · [Metal RT sample](https://developer.apple.com/documentation/metal/accelerating-ray-tracing-using-metal) · [Compute reflection sample](https://developer.apple.com/documentation/metal/rendering-reflections-in-real-time-using-ray-tracing) | Start from raster depth and a bounded compute pass. Learn AS creation and nearest-hit material lookup in separate fixtures. Preserve the simulator's custom shading and licensing. |
| [Shader performance on Apple GPUs](https://developer.apple.com/videos/play/tech-talks/111373/) · [Ray tracing performance](https://developer.apple.com/videos/play/wwdc2022/10105/) | Apple favors an intersector where possible. Explicit queries can require more scratch and restrict reordering. Benchmark a minimal opaque any-hit MSL variant against the existing translated query at identical coverage and ray counts. Retain one query at a time. |
| [Precompiled library workflow](https://developer.apple.com/documentation/metal/building-a-shader-library-by-precompiling-source-files) · [Mac shader compilation](https://developer.apple.com/videos/play/wwdc2023/10124/) | Only the dedicated MSL candidate needs a separately packaged library. Pin compiler, language mode, deployment target and ABI, hash the output and test a missing or stale library. Measure first flight after a cold cache. |
| [Metal 4 core API](https://developer.apple.com/documentation/metal/understanding-the-metal-4-core-api) · [Hazard tracking](https://developer.apple.com/documentation/metal/mtlhazardtrackingmode) | A hardware-accelerated query does not require a Metal 4 migration. A future MTL4CommandQueue cannot inherit classic hazard tracking. Revalidate barriers and residency as a separate project. |

### Geometry, scheduling and memory

| Primary sources | Application to OpenRC |
| --- | --- |
| [Vertex stride](https://developer.apple.com/documentation/metal/mtlaccelerationstructuretrianglegeometrydescriptor/vertexstride) · [Vertex offset](https://developer.apple.com/documentation/metal/mtlaccelerationstructuretrianglegeometrydescriptor/vertexbufferoffset) | Specify the exact Metal buffer layout. Start with a packed, zero-offset XYZ stream. Verify stride alignment when an existing vertex buffer is reused. |
| [AS build contract](https://developer.apple.com/documentation/metal/mtlaccelerationstructurecommandencoder/build%28accelerationstructure%3Adescriptor%3Ascratchbuffer%3Ascratchbufferoffset%3A%29.md) · [CPU and GPU synchronization](https://developer.apple.com/documentation/metal/synchronizing-cpu-and-gpu-work) | Allocate scratch using queried sizes, cover dependent builds and trace, and recycle data only after final use. Keep GPU work ahead of the CPU without a wait per pose. |
| [Fast build preference](https://developer.apple.com/documentation/metal/mtlaccelerationstructureusage/preferfastbuild) · [Refit usage](https://developer.apple.com/documentation/metal/mtlaccelerationstructureusage/refit) | A build-optimized structure can change traversal cost. Benchmark complete traces and memory before extending the current immutable patch. |
| [Argument-buffer residency](https://developer.apple.com/documentation/metal/tracking-the-resource-residency-of-argument-buffers) · [Resource synchronization](https://developer.apple.com/documentation/metal/resource-synchronization) | Declare all indirectly reached objects and independently describe their hazards. Exercise allocation aliases, binding changes and missing dependencies under validation. |
| [Apple tile-based rendering](https://developer.apple.com/documentation/metal/tailor-your-apps-for-apple-gpus-and-tile-based-deferred-rendering) · [A large Mac game port](https://developer.apple.com/videos/play/wwdc2026/356/) | Price the depth store, resolve and readback to the shader, including full-frame bandwidth and frame pacing. Stress the busiest approach. Do not extrapolate the game's performance or presets. |
| [Recommended working set](https://developer.apple.com/documentation/metal/mtldevice/recommendedmaxworkingsetsize) · [Current allocation](https://developer.apple.com/documentation/metal/mtldevice/currentallocatedsize) | These are a performance guideline and an allocation measure. Neither provides a guarantee of available memory. Compare process pressure, GPU allocation and residency as overlapping views. |

### Reconstruction and validation

| Primary sources | Application to OpenRC |
| --- | --- |
| [MetalFX and Metal 4 games](https://developer.apple.com/videos/play/wwdc2025/211/) · [Denoised scaler inputs](https://developer.apple.com/documentation/metalfx/mtlfxtemporaldenoisedscalerbase.md) · [Descriptor support](https://developer.apple.com/documentation/metalfx/mtlfxtemporaldenoisedscalerdescriptor/supportsdevice%28_%3A%29) | Check support, output usage, actual dispatch and quality separately. Denoising requires noisy radiance. Test unequal scales and authentic motion before labeling an upscale. |
| [WWDC26 neural rendering](https://developer.apple.com/videos/play/wwdc2026/359/) · [Strength-mask API](https://developer.apple.com/documentation/metalfx/mtlfxtemporaldenoisedscalerbase/denoisestrengthmasktexture.md) | The talk describes 1 as maximum denoising. The property text describes 1 as ignored. Disable the optional mask, then compare no mask, 0, 1 and a split mask on known noisy and clean regions. Record SDK, runtime, variance and edge response. A reactive mask has another purpose. |
| [AS inspector](https://developer.apple.com/documentation/xcode/inspecting-acceleration-structures) · [Metal API validation](https://developer.apple.com/documentation/xcode/validating-your-apps-metal-api-usage) · [Shader validation](https://developer.apple.com/documentation/xcode/validating-your-apps-metal-shader-usage) | Inspect BLAS, TLAS, instances, transforms and matching depth. Capture failures with validation on and repeat with it off. Neither validation mode can substitute for an image oracle. |
| [GPU visual timeline](https://developer.apple.com/documentation/xcode/analyzing-apple-gpu-performance-using-a-visual-timeline) · [GPU occupancy](https://developer.apple.com/documentation/xcode/finding-your-metal-apps-gpu-occupancy) | Separate CPU submission delays from GPU work, inspect encoder gaps and confirm whether traversal, memory or occupancy limits the pass. Avoid adding overlapping encoder durations as if they ran serially. |

[Godot's renderer overview](https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html), [compositor guide](https://docs.godotengine.org/en/stable/tutorials/rendering/compositor.html) and [depth reconstruction guide](https://docs.godotengine.org/en/latest/tutorials/shaders/advanced_postprocessing.html) explain the high-level mechanisms. The exact pin above controls actual driver support, depth resolve and ordering.
