# Ray-tracing fixtures (VQ-RT)

GPU fixtures for the [optional ray-tracing plan](../../../docs/plans/optional-ray-tracing.md). They run on a real Vulkan device with ray-query support. A headless run has no RenderingDevice and reports one failed case.

For VQ-RTL analytic lighting controls, memory estimates and offline matched GPU duration analysis, use the [realism checks](realism/README.md).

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

The runner never ends an engine that outlives its timeout: it leaves the process and its display running, writes `timeout_left_running` with both process IDs to the receipt and exits 6. It also refuses to start while any engine process, official or lane, is alive. This follows the [test host crashes of 2026-12-12](../../../docs/research/ray-tracing/2026-12-12-test-host-crashes.md). `RT_ON_TIMEOUT=kill` restores the old ending for a private machine.

## F2: known-answer ray queries

[`f2_known_answer/`](f2_known_answer/) is a standalone project, separate from the application. [`f2_fixture.gd`](f2_known_answer/f2_fixture.gd) builds analytic triangles into BLAS and TLAS, traces them with `rayQueryEXT` in a compute shader and in a fragment shader, and compares each ray with a float64 CPU oracle.

- Rays within a small margin of a triangle edge or a ray limit are counted as boundary rays and not compared.
- Cases cover indexed and non-indexed geometry, a padded stride, instance transforms including mirrored scale, instance flags, masks, ray limits, several instances, a two-geometry BLAS, empty scenes and a TLAS rebuilt on consecutive frames.
- V1e checks the fragment miss distance and custom index, and independently checks committed geometry ID, primitive ID, barycentrics and the interpolated UV on both charts of the two-geometry BLAS. The [Windows record and mutation recipe](../../../docs/research/ray-tracing/VQ-RTL-V1e/README.md) identify the measured scope.
- Negative cases call `blas_create` only. An invalid input that the engine accepts is recorded and never built.
- Engine errors that a case expects are bracketed by `EXPECT-ERROR-BEGIN` and `EXPECT-ERROR-END` in the log.
- The last log line is `F2-RESULT <n> passed, <m> failed`. The exit code is zero only when nothing failed.

Results are recorded under [`docs/research/ray-tracing/`](../../../docs/research/ray-tracing/).

## F6: feasibility ledger

Both scripts run with the application as project.

- [`f6_fleet_geometry.gd`](f6_fleet_geometry.gd) is headless. It reports the caster streams of stock aircraft: caster count, triangles, bytes and CPU collection time.
- [`f6_gpu_ledger.gd`](f6_gpu_ledger.gd) needs the GPU. It runs the runtime self-test, builds one aircraft's caster scene through the application's registry, rebuilds the TLAS every frame while the aircraft and its control surfaces move, and times several trace configurations with RenderingDevice timestamps. It writes `ledger.json` and visibility images. Arguments after `--`: `--aircraft=<id>`, `--height=<m>`, `--frames=<n>`.

```sh
RT_RESOLUTION=1920x1080 RT_USER_ARGS="--aircraft=jensen-das-ugly-stik-60 --height=10" \
  research/performance/raytracing/run_gpu_fixture.sh "$(app/get-godot.sh)" app \
  "$PWD/research/performance/raytracing/f6_gpu_ledger.gd" <new-output-dir>
```

## S1: composite probe

[`s1_composite_probe.gd`](s1_composite_probe.gd) renders a small Forward+ scene and captures the same view without an aircraft shadow, with the shadow map, with the ray-traced composite, with both and as raw visibility. It calibrates the composite from the shadow-map capture and reports mask overlap and umbra darkness in `probe.json`. Arguments after `--`: `--aircraft=<id>`, `--height=<m>`, `--msaa=<0..3>`.

## Engine-lane and fork probes

These run with the application as project on an engine other than the official pin. Each file's header gives its arguments.

- [`n1_light_probe.gd`](n1_light_probe.gd): ray-traced shadows of a positional lamp and a landing light on the lane engine. [N1 record](../../../docs/research/ray-tracing/VQ-RT-N1/README.md).
- [`r0b_hit_color_probe.gd`](r0b_hit_color_probe.gd) measures two packed caster colours in a glossy floor. Add `--blocker-reference --sun=1` to shadow the red face at a fixed ray sample index and compare its direct and reflected colours. Use `--range=0.05` separately as a negative control. Failed image checks exit nonzero.
- [`o1_ambient_probe.gd`](o1_ambient_probe.gd): ray-traced ambient occlusion under a uniform sky on the lane engine. [O1 record](../../../docs/research/ray-tracing/VQ-RT-O1/README.md).
- [`m1_foliage_probe.gd`](m1_foliage_probe.gd): partially covering casters of lane patch 0015 (VQ-RT-M1 stage 1), seen from above with the casters hidden from the camera. Shadow darkness of quads with coverage 0.5, 0.25, a MultiMesh at 0.5 and alpha-scissor quads (unmarked, coverage 1, coverage 0.5) against an opaque quad; bit-identical shadow regions 30 frames apart under a point sun; a removed mark equal to opaque; ambient and specular rays skipping foliage by default and meeting it when `openrc_rt_set_coverage_rays(15)` is set. Since lane patch 0017 it also checks foliage receivers on a second row seen at 0.5 m: a coverage-marked card and a coverage-marked MultiMesh under a leaf card are not darkened at `openrc_rt_set_coverage_self_shadow(0)` (the default), about a quarter and a half of an opaque caster's darkness at 0.5 and 1, while a coverage-marked card under an opaque slab, an opaque box and the floor under leaf cards keep their shadows at every strength, and a listed lamp follows the same rule. Last line `M1-RESULT`.
- [`n3_emission_probe.gd`](n3_emission_probe.gd): sixteen traced lights and emissive casters of lane patch 0016 (VQ-RT-N2, engine side), at night with one constant frame index. A 4 × 4 grid of coloured omni and spot lamps, each over its own cube, with 0, 8, 12 and 16 lamps listed: a listed lamp's cell is in shadow, an unlisted one is not, and `lights_matched` follows. A glossy metal floor and ball reflect a blue and a red emissive box and a green emissive MultiMesh: dark without the emission mark, the emitter's colour with it. A cleared emission gives a byte-identical capture; emission on casters leaves sun, lamp and ambient results byte-identical; an emission-only caster is still reflected but casts no lamp or sun shadow and no ambient occlusion. One mesh with an opaque trunk surface and a `discard`-shader card surface, at coverage 0.5, shadows like an opaque quad on the trunk and about half on the card. Last line `N3-RESULT`.
- [`n2_rgb_variant.gd`](n2_rgb_variant.gd): headless fixture writer for VQ-RT-N2. Writes a data-only aircraft variant bundle whose only change is a lighting preset (default Neon RGB on the Ugly Stik), so a capture can fly the RGB LED rig: `--script …/n2_rgb_variant.gd -- --out=<abs path>`, then `--aircraft-variant=<path>` on the capture. Write the bundle on the host that will load it. [Picture](../../../docs/research/ray-tracing/VQ-RT-N1/README.md#rgb-strips-vq-rt-n2-12-december).
- [`p1_pathtrace_probe.gd`](p1_pathtrace_probe.gd): rasterized against path-traced captures on the NVIDIA fork. It sets the fork's `Environment` members by name, so it parses on any engine and reports when they are missing. [P1 record](../../../docs/research/ray-tracing/VQ-RT-P1/README.md).
