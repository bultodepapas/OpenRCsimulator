# What the existing RT experiments establish

**11 December 2026 · VQ-04b-S11 and VQ-RT-F0–S3** · [Native integration](../../plans/native-shadows/ray-tracing.md) · [Device decisions](../../plans/native-shadows/gpu-routing.md) · [Earlier intake audit](internal.md#registry-and-composite-follow-up)

This follow-up recalculates statistics from ten existing JSON reports and adds independent C++ controls. No new GPU run. The branch is based on an earlier application snapshot, so application links below pin [main at 54cab7a](https://github.com/bultodepapas/OpenRCsimulator/tree/54cab7a4a09c31fd324dba1319e0da0c432448b9). The [current RT plan](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/plans/optional-ray-tracing.md) is the reference for the existing engine work.

## Which sources should drive work

Compared with that main revision, [ray-tracing](https://github.com/bultodepapas/OpenRCsimulator/tree/47468d9cca1ea22b49569f99aea8a2fb66e00bd6) was 4 commits ahead and 666 behind, [NVIDIA](https://github.com/bultodepapas/OpenRCsimulator/tree/78a55683ee61aa0494601773cfaab3bfac2175d6) 5 ahead and 46 behind, and [low-end](https://github.com/bultodepapas/OpenRCsimulator/tree/468553361df1371217c695c644b7f2800a6ee42f) 1 ahead and 46 behind. Retain their hypotheses. Implement against a freshly checked main and preserve existing evidence under its own revision. No branch was merged.

| Existing work | Reusable input | Remaining gap for native C++ |
| --- | --- | --- |
| [Status F0–S1](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/plans/optional-ray-tracing.md#L210-L222) | GPU probe behavior, real asset fixtures, resolved settings vocabulary | F0 baseline still open. Engine self-test, settings integration, renderer coverage and product release are separate gates. |
| [Settings](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/render/ray_tracing/settings.gd#L6-L79) and [tests](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/tests/test_rt_settings.gd#L52-L80) | Off by default. Recognizes `aircraft_shadows` and 4/8/16 by quality. | Delivered list is empty. A request yielding `effect_unavailable` is expected. A test-supplied list cannot enable the product. |
| [Capabilities](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/render/ray_tracing/capabilities.gd#L98-L147), [device facts](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/render/ray_tracing/capabilities.gd#L270-L304) and [policy](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/data/gpu/ray_tracing_policy.json) | Reasons, denial examples, provisional minimums, self-test and crash-latch concepts | Zero reported memory skips the size test. Unknown driver can remain untested. A name match and comparable version do not enforce exact OS, driver or test scope. The policy entry says extension probe only. |
| [Scene registry](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/render/ray_tracing/scene_registry.gd#L52-L126) and [flight shell](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/render/aircraft_flight_shell.gd#L245-L283) | Separate rigid carriers and per-frame instance transforms | A missing parent can yield rest pose. A server-only shadow batch may survive a [node-level toggle](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/research/performance/raytracing/s1_composite_probe.gd#L204-L210). Census actual eligible draw ranges, rejected parts and effective material masks, including the shell. |
| [Projected selection](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/render/projected_shadow.gd#L82-L101) and [query flags](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/render/ray_tracing/shadow_composite.gd#L51-L55) | Existing filtered geometry as a comparison | Forced opaque traversal cannot recover holes in merged textured cutouts. Keep a cutout panel and an opaque panel on one carrier as a negative case. |
| [A2 design](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/plans/optional-ray-tracing.md#L135-L139) versus [actual callback](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/render/ray_tracing/shadow_composite.gd#L155-L158) | Reconstruct the same plane, box, slab and camera | The implementation runs **after** transparent drawing and [scales RGB](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/render/ray_tracing/shadow_composite.gd#L119-L125). Its [frame counter](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/render/ray_tracing/shadow_composite.gd#L202-L268) can increment after every view skipped. Demand actual GPU output per admitted view. |
| [Apple Metal fixture](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/plans/apple-metalfx.md#L60-L68) and [scene diagnostic](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/plans/apple-metalfx.md#L530-L547) | Existing M1 hit/readback and moved-instance tests | A historically correct hit may be stale for the current presentation. Match device, scene, materials, pose and liveness. No implication of sustained native RT. |

## Five F6 ledgers

The [F6 investigation](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/research/ray-tracing/VQ-RT-F6/README.md#L5-L13) used a shared RTX 3060 Ti, Linux, Forward+ Vulkan and a particular application snapshot. These are **old single-aircraft engine measurements**. The two timing columns give **trace only**, bounds enabled, 16 samples, median / p95 milliseconds. The stressed view is a synthetic sheet with rays through the aircraft. Memory is the engine counter change at binding. It excludes later work and cannot establish a peak.

| File and height | Triangles | Bind incl. flush ms | Δ MiB | 1080p ground | 1080p through aircraft |
| --- | ---: | ---: | ---: | ---: | ---: |
| [Stik 2 m](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/research/ray-tracing/VQ-RT-F6/ledger-stik-h2.json) | 165,768 | 100.00 | 25.84 | 0.047 / 0.049 | 1.921 / 1.930 |
| [Stik 10 m](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/research/ray-tracing/VQ-RT-F6/ledger-stik-h10.json) | 165,768 | 99.94 | 25.84 | 0.050 / 0.056 | 1.922 / 2.192 |
| [Stik 100 m](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/research/ray-tracing/VQ-RT-F6/ledger-stik-h100.json) | 165,768 | 100.50 | 25.84 | 0.049 / 0.053 | 1.921 / 1.930 |
| [P-51 30 m](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/research/ray-tracing/VQ-RT-F6/ledger-p51-h30.json) | 52,862 | 33.21 | 8.33 | 0.060 / 0.066 | 3.785 / 4.014 |
| [Extra 10 m](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/research/ray-tracing/VQ-RT-F6/ledger-extra-h10.json) | 1,091,517 | 737.12 | 169.89 | 0.065 / 0.071 | 1.133 / 1.135 |

Three implications for the native trial follow.

1. **Admission is per installation.** Extra's charge alone exceeds a provisional 32 MiB increment. The [registry](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/render/ray_tracing/scene_registry.gd#L13-L19) now refuses over 400,000 triangles per aircraft. Stik leaves only about 6.16 MiB before the same nominal ceiling. [Memory collection](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/research/performance/raytracing/f6_gpu_ledger.gd#L250-L282) precedes image and shader work. Do not transfer those limits to ordinary raster. Measure actual peak including scratch, overlap, retirement and fallback.
2. **The view changes cost.** The P-51 bounded trace median is roughly 63× larger in the stressed configuration. These views are different workloads. Compare each to its own complete raster control, including magnifier and mirror timing. Neither a trace median nor a sum of separate p95s measures the incremental p95 of a complete effect.
3. **The ledger contains 2,080 of 2,100 expected GPU timing triplets.** Each run contains 14 configurations × 30 scheduled frames. Four per run have 29 samples each. They are precisely the [image and coverage readbacks](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/research/performance/raytracing/f6_gpu_ledger.gd#L364-L378). The [collector](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/research/performance/raytracing/f6_gpu_ledger.gd#L381-L404) polls the latest completed timestamps and deduplicates a frame ID. This is a correlation. The saved aggregates cannot determine which frames were missed or prove the cause. CPU sample counts include other work across warmup and drain. Record every submission and result, separate image capture, check completeness and rerun missing pairs.

**Correction to the earlier interpretation.** The [100 m images](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/research/ray-tracing/VQ-RT-F6/ledger-stik-h100.json#L331-L342) have 11,120 versus 27,376 partial texels. The [configurations](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/research/performance/raytracing/f6_gpu_ledger.gd#L129-L145) compare three probes with bounds, with **no unconditional 64-ray window**. The [animated pose](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/research/performance/raytracing/f6_gpu_ledger.gd#L204-L237) and [sample sequence](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/research/performance/raytracing/f6_gpu_ledger.gd#L328-L336) use the running index. The two counts describe different captures. They cannot establish a paired error percentage. Keep three-probe agreement ineligible because a small blocker can miss all three directions. Re-run unconditional, bounded and three-probe variants at identical poses, ray IDs and seeds before quantifying loss.

## Five S1 captures

The [comparison](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/research/performance/raytracing/s1_composite_probe.gd#L257-L290) skips unshadowed luminance ≤0.02, uses 0.92 for the mask threshold and averages ratios only where **both** are below 0.75. Here `r` is the average ratio to unshadowed light on that common subset. Relative change is `100 (r_trace/r_map − 1)`. Positive means the traced umbra was lighter there.

| Capture | Mask IoU | Map r | Composite r | Relative change |
| --- | ---: | ---: | ---: | ---: |
| [Stik 6 m 4×](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/research/ray-tracing/VQ-RT-S1/probe-stik-h6.json) | 0.772 | 0.3424 | 0.3724 | +8.77% |
| [Stik 6 m no MSAA](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/research/ray-tracing/VQ-RT-S1/probe-stik-h6-msaa0.json) | 0.770 | 0.3416 | 0.3721 | +8.93% |
| [P-51 6 m 4×](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/research/ray-tracing/VQ-RT-S1/probe-p51-h6.json) | 0.917 | 0.2884 | 0.3197 | +10.86% |
| [Stik 20 m 4×](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/research/ray-tracing/VQ-RT-S1/probe-stik-h20.json) | 0.510 | 0.4628 | 0.5894 | +27.35% |
| [Stik self-shadow](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/research/ray-tracing/VQ-RT-S1/probe-stik-self.json) | 0.792 | 0.2785 | 0.3334 | +19.71% |

All five exceed 5% on this **relative proxy**. The [calibration](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/research/performance/raytracing/s1_composite_probe.gd#L226-L246) comes from the map image. Shared umbra excludes missing silhouettes, and the comparator itself is questionable aloft. This does not measure an integrated native accuracy gate. Freeze separate objective tests for visibility, lit-patch energy, false lit/blocked pixels, emission through transparency and temporal stability. Score the doubled-shadow image as a deliberate failure.

### Recalculate on a checkout with the pinned commit

The following is an optional offline read of historical data, independent of the renderer. It requires the object in the local Git history. It never checks out another branch.

```bash
python3 - <<'PY'
import json, subprocess
rev = "54cab7a4a09c31fd324dba1319e0da0c432448b9"
def read(stage, name):
    path = f"docs/research/ray-tracing/VQ-RT-{stage}/{name}.json"
    return json.loads(subprocess.check_output(["git","show",f"{rev}:{path}"]))
total = planned = 0
for name in ("stik-h2","stik-h10","stik-h100","p51-h30","extra-h10"):
    run = read("F6", "ledger-"+name)
    c = run["configs"]
    n = run["frames_per_config"]
    planned += n * len(c)
    for k, v in c.items():
        count = v["trace_gpu_ms"]["n"]
        assert count == v["tlas_gpu_ms"]["n"]
        total += count
        if count != n:
            print(name, k, count, n)
    print(name, run["bind"]["engine_memory_delta_bytes"]/2**20,
          *(c[k]["trace_gpu_ms"] for k in ("screen_16_bounded","through_aircraft_16_bounded")))
print(total, planned)
assert (total, planned) == (2080, 2100)
for name in ("stik-h6","stik-h6-msaa0","p51-h6","stik-h20","stik-self"):
    c = read("S1", "probe-"+name)["comparison"]
    print(name, c["iou"], 100*(c["traced_umbra_ratio"]/c["native_umbra_ratio"]-1))
PY
```

## New CPU checks

[hybrid.cpp](../../../research/native-shadows/hybrid.cpp) tests the proposed resolver model, per-direction distance fade, a hidden blocker, integer memory boundaries and a thin strip. [Build instructions and results](../../../research/native-shadows/README.md) describe its scope. The [integration plan](../../plans/native-shadows/ray-tracing.md#two-cases-that-break-shortcuts) derives the cases. No GPU or driver capability follows from those results.
