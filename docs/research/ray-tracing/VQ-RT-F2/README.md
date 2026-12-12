# VQ-RT-F1 and VQ-RT-F2: guarded GPU session and known-answer ray queries — 11 December 2026

[Plan](../../../plans/optional-ray-tracing.md#61-foundation) · [Fixture and runner](../../../../research/performance/raytracing/README.md) · [Plan inputs](../2026-12-11-plan-inputs.md)

**Result:** the official pinned engine traces ray queries correctly on real hardware, in a compute shader and in a fragment shader, with no engine patch. All five assumptions the plan left open are answered. Evidence level: GPU-completed and correct against a CPU oracle for analytic geometry. Nothing here measures performance or qualifies a product feature.

| Identity | Value |
| --- | --- |
| Engine | Godot `4.8.beta2.official.cafc17a19`, Linux editor binary, SHA-256 `34d0599a…b9c564` |
| Device | NVIDIA GeForce RTX 3060 Ti, driver 620.70.10, Vulkan 1.4.357, Forward+ on Vulkan |
| Host | Shared Linux test container; headless Weston with Xwayland; GPU shared with another workload |
| Fixture | [`f2_fixture.gd`](../../../../research/performance/raytracing/f2_known_answer/f2_fixture.gd) run by [`run_gpu_fixture.sh`](../../../../research/performance/raytracing/run_gpu_fixture.sh) |
| Runs | Plain run and a run with `--gpu-validation` (Khronos validation layers 1.4.309). Each took 3–4 s; GPU temperature stayed at 45–47 °C. |
| Kept here | [`result-validation.json`](result-validation.json), [`receipt-validation.json`](receipt-validation.json), [`receipt.json`](receipt.json). Engine logs are not committed; SHA-256 of the validation log: `c784b6b5…b676ecb2`. |

## F1: guarded session

- The runner refused to start twice while another session's campaign used the GPU, and ran once the GPU was idle.
- It owns a private headless display, stops only its own engine process at 80 °C or on timeout, and writes a receipt with engine hash, driver, temperatures and exit state.
- Two defects were found and fixed on first use: the admission check matched its own command line, and one driver reports fractional temperatures.
- The validation layers were installed in the test container (`vulkan-validationlayers` 1.4.309).

## F2: assumptions

| # | Assumption | Result |
| --- | --- | --- |
| 1 | `SUPPORTS_RAY_QUERY` returns true on the pinned binary | **True.** `SUPPORTS_RAYTRACING_PIPELINE` and `SUPPORTS_BUFFER_DEVICE_ADDRESS` are true as well. |
| 2 | `rayQueryEXT` compiles and validates in RD shaders | **True** for a compute shader and for a fragment shader in an RD draw list, compiled from GLSL `#version 460` through `shader_compile_spirv_from_source`. The fragment compile prints one informational line, `OpTypeRayQueryKHR is not supported yet.`, and works. |
| 3 | A TLAS built through a minimal pipeline and hit-SBT range can be traced by ray queries | **True.** One shader with ray-generation, miss and closest-hit stages, one hit group and a one-entry SBT range is enough; every instance can share the range. `tlas_build` with a zero range is rejected with `ERR_INVALID_PARAMETER`, as the source review predicted. |
| 4 | Spatial `.gdshader` code cannot issue ray queries | Not testable by this fixture. Unchanged: inferred. |
| 5 | AMD and Intel drivers | Not tested. No hardware. |

## F2: cases

90 checks passed and none failed in both runs. Each traced case compares 882 rays (or 4,096 pixels) with a float64 oracle; rays within 10⁻³ of an edge or a ray limit are skipped and counted.

| Group | Covered |
| --- | --- |
| Geometry | Non-indexed triangle; quad with uint16 and with uint32 indices; 16-byte stride with a first-vertex offset; a BLAS with two geometries |
| Instance transforms | Translation, rotation, non-uniform scale, mirrored scale; each with no flag, flip-facing and cull-disable; each with no culling, back-face culling and front-face culling (36 traced cases) |
| Masks and limits | Instance mask against two ray masks; `t_max` before the surface; `t_min` beyond it |
| Scenes | Four instances of two BLAS with nearest-hit identity; an empty TLAS; a placeholder instance without BLAS |
| Fragment stage | 64×64 target, one query per pixel, hit distance and instance id |
| Lifetime | One TLAS rebuilt on five consecutive frames with a moving instance, traced each frame; 49 owned objects freed without a device error |

## Findings that change the implementation

1. **Facing convention.** A triangle is a ray-query front face when its vertices appear counter-clockwise from the ray origin in the right-handed object space. A mirrored instance transform does not change it; the flip flag inverts it. Godot's raster front face is clockwise, so a raster-front triangle is a ray-query back face unless the instance is flipped. Shadow rays should disable culling per instance, or flip instances, and must not assume the raster convention. The first fixture run failed 47 checks on exactly this point and nothing else.
2. **`blas_create` accepts invalid input.** It accepted a 32-bit wrapped span (offset `0xfffffff4`, three vertices, stride 12, 64-byte buffer), a zero vertex count, a stride smaller than a vertex and a vertex buffer created without device-address usage. The last one is the only validation-layer message of the run (`VUID-VkBufferDeviceAddressInfo-buffer-02601`), raised inside `blas_create`. The fixture never built these. The application must validate geometry itself before creation; [`scene_geometry.gd`](../../../../app/render/ray_tracing/scene_geometry.gd) does.
3. **`blas_create` does reject** a vertex count or offset beyond the buffer, an index count that is not a multiple of three or lies beyond the index buffer, and an index value beyond the vertex count. The last check was observed on the editor binary only; an export template was not tested.
4. **Empty scenes are legal.** `tlas_build` with no instances and with a placeholder instance both succeed and every ray misses.
5. **Per-frame TLAS rebuild works** on the main RenderingDevice with instances supplied from script. The CPU side of the call took 2–9 µs for two instances; this is not a GPU build time.
6. **Calls must run on the render thread.** `tlas_build` carries the engine's render-thread guard; the fixture issues everything through `RenderingServer.call_on_render_thread`.
7. **Validation is otherwise clean**: no synchronization, layout or lifetime message for build, trace, rebuild or free.

## Consequences for the plan

- Seams A1 and A2 can run on the official engine. The engine lane is needed only for seam B and for removing the pipeline workaround.
- The RD repairs the lane should carry, as upstream reports first: 64-bit span checks and usage checks in `blas_create`, rejection of zero counts and undersized strides, and a ray-query-only TLAS without a hit-SBT range.
- Admission keeps `SUPPORTS_RAYTRACING_PIPELINE` as a requirement while the workaround is in use.

## Limits

- One GPU, one driver, one operating system, analytic geometry of at most four instances.
- A shared host: nothing here is a timing.
- Editor binary, not an export template.
