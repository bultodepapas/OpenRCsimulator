# VQ-RTL-V1e · Surface identity and reflected shadow control

13 December 2026. Windows RTX 3090, NVIDIA 621.40, Vulkan Forward+, 1920×1080 window. These standalone editor runs cover analytic geometry and an isolated reflection. The [realism plan](../../../plans/optional-ray-tracing.md#64-later-tiers) tracks flight images, reference radiance and GPU duration separately.

## Surface identity

The [F2 fixture](../../../../research/performance/raytracing/f2_known_answer/f2_fixture.gd) uses the same 882 rays and two triangles as its historical multi-geometry case. Both primitives have index zero. They occupy different depths and have distinct UV charts. A float64 CPU intersection supplies the expected barycentrics. Independent affine maps of the world-space hit position give the expected UV. Only non-boundary hits enter the comparison. On the 64×64 fragment target, misses must return exactly −1 for both distance and custom index.

| Windows executable and input | Historical checks | New checks | Exit |
| --- | ---: | ---: | ---: |
| Official 4.8 beta 2 | 90/90 | 2/2 | 0 |
| RT lane | 90/90 | 2/2 | 0 |
| Same RT lane with swapped UV charts | 90/90 | 1/2 | 1 |

The lane and chart mutation were repeated on the executable used for the reflection captures after the workstation lane build changed. Both lane binaries produced the same verdicts. The run record identifies each by SHA-256.

All positive runs resolved 45 interior hits on the near triangle and 180 on the far triangle, with 15 boundary rays excluded and zero invalid lookups. All 3,002 non-boundary fragment misses returned both sentinels. The mutation failed on all 225 UVs and preserved the miss check. This fixture reads synthetic per-geometry attributes. Engine-owned material storage, overridable materials and TLAS rebuilds with a matching table belong to H0/H1.

## Reflected shadow

The [hit-colour fixture](../../../../research/performance/raytracing/r0b_hit_color_probe.gd) views a red and a white box in a glossy metal floor. The optional blocker lies between the red box and the sun. Its face shadow is visible to the pilot camera. The specular receiver also sees that face in the mirror direction. Compare the same 17×17 pixel regions with a fixed ray sample index. Read the PNGs through the sRGB transfer function after the linear tonemapper. These measurements describe display output.

With the sample frame fixed at zero, adding the blocker increased the traced instance count from two to three. Mean red-face luminance fell from 0.18368 to 0.09926 (46%). All 289 colour samples on that face changed. All 289 red-reflection pixels stayed byte-identical, as did the white reference regions. The red reflection remained (0.1259, 0.0015, 0.0012) in decoded RGB. Its floor region also stayed stable with RT specular disabled. The 5 cm range control failed six target checks and retained both floor controls.

[Unblocked capture](hit_color.png) · [Same view with the blocker](blocked_hit_color.png) · [Executable hashes, fixture hashes, sampled regions, outputs and process exits](windows-rtx3090.json)

L1 now has a specific target. The current packed colour reproduces the material tint but omits the shadow at the secondary hit. Keep this measured mode selectable when implementing shaded hits. Use the same receiver and camera for the candidate, and compare its raw direct-light term before filtering and tone mapping. These PNGs alone cannot set an absolute radiance target.

## Reproduce

Use the admitted GPU session and a fresh output directory for each arm. For F2, use the standalone project with the [guarded launch procedure](../../../../research/performance/raytracing/README.md#guarded-runner). Run the unmodified fixture on both executables. In a disposable copy only, replace `3 * h.geom` with `3 * (1 - h.geom)` in the shader and repeat on the same RT lane executable. Require the UV case alone to fail. Check both engine logs for diagnostics outside F2's labelled negative tests.

For the reflection, copy the F2 project settings and the hit-colour script into a fresh directory. Add `openrc/ray_tracing/scene_queries=true` under `[rendering]`. Launch the lane at 1920×1080 using Vulkan Forward+, Dummy audio and `--script res://r0b_hit_color_probe.gd`. Pass an absolute `--out=<directory>` after the engine's `--` separator. Run the default control, then `--blocker-reference --sun=1`. In a third arm set only `--range=0.05`. Those rays fall short of both boxes and the colour assertions must fail. Check the process exit, report, captured regions and images for each arm.

## Linux RTX 3060 Ti

On Uranio the 1920×1080 unblocked and blocked PNGs matched the two retained Windows files byte for byte. The official Linux editor and the historical 0018 Linux lane each passed 91/91 checks in the F2 `--surface-validation` profile. The swapped charts again failed on all 225 interior hits. This profile covers valid geometry, empty TLAS, rebuilds and teardown and skips the historical invalid-input controls. The Windows results above use the full profile.

The [Linux run record](linux-rtx3060ti.json) identifies the executables, scripts, process exits and PNGs. All five arms were repeated with the Khronos validation layer explicitly enabled. The Vulkan loader confirmed device-layer insertion in each Godot log. The verdicts and the two retained blocker PNGs repeated with zero VUIDs or synchronization hazards reported. GPU duration, a converged radiance reference and pilot acceptance remain separate measurements.

## Invalid geometry

The [full F2 control](geometry.json) on Uranio passed 92 assertions while Vulkan reported VUID 02601 on a buffer without device address usage. Four deliberately invalid descriptors still returned handles. The [geometry validation patch](../../../../research/performance/raytracing/realism/v1-geometry-validation.patch) checks both buffer usage flags, counts, stride, index alignment and 64-bit byte ranges before requesting addresses. It permits a final vertex without trailing padding.

On the same 0018 research lane with the patch, add `--strict-geometry` to F2 with synchronization validation enabled. The editor passed 105 assertions, rejected every negative control and emitted zero validation errors. Expected Godot input errors must stay inside labelled cases. Index values remain a diagnostic where CPU-side maxima are available. These checks do not inspect GPU-only index contents.
