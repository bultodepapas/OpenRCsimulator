# Ray-tracing fixtures (VQ-RT)

GPU fixtures for the [optional ray-tracing plan](../../../docs/plans/optional-ray-tracing.md). They run on a real Vulkan device with ray-query support. A headless run has no RenderingDevice and reports one failed case.

## Guarded runner

[`run_gpu_fixture.sh`](run_gpu_fixture.sh) launches one short fixture on a shared Linux NVIDIA host (step VQ-RT-F1).

```sh
research/performance/raytracing/run_gpu_fixture.sh "$(app/get-godot.sh)" \
  research/performance/raytracing/f2_known_answer f2_fixture.gd <new-output-dir>
```

- It refuses to start while another engine process runs, above the start temperature, or below the free-VRAM and free-RAM minimums.
- It starts its own headless Weston with Xwayland and removes it on exit.
- It stops only its own engine process at the thermal limit or the timeout.
- It writes `engine.log`, `result.json`, GPU process lists before and after, and `receipt.json`.
- Extra arguments after the output directory go to the engine, for example `--gpu-validation`.

Limits and timeouts are environment variables listed at the top of the script. On an enrolled host, obtain admission through the [test queue](../../../tools/testqueue/README.md) first.

## F2: known-answer ray queries

[`f2_known_answer/`](f2_known_answer/) is a standalone project, separate from the application. [`f2_fixture.gd`](f2_known_answer/f2_fixture.gd) builds analytic triangles into BLAS and TLAS, traces them with `rayQueryEXT` in a compute shader and in a fragment shader, and compares each ray with a float64 CPU oracle.

- Rays within a small margin of a triangle edge or a ray limit are counted as boundary rays and not compared.
- Cases cover indexed and non-indexed geometry, a padded stride, instance transforms including mirrored scale, instance flags, masks, ray limits, several instances, a two-geometry BLAS, empty scenes and a TLAS rebuilt on consecutive frames.
- Negative cases call `blas_create` only. An invalid input that the engine accepts is recorded and never built.
- Engine errors that a case expects are bracketed by `EXPECT-ERROR-BEGIN` and `EXPECT-ERROR-END` in the log.
- The last log line is `F2-RESULT <n> passed, <m> failed`. The exit code is zero only when nothing failed.

Results are recorded under [`docs/research/ray-tracing/`](../../../docs/research/ray-tracing/).
