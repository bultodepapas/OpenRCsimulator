# VQ-RTL-V2 · Frozen viewport cost

13 December 2026 · [Plan](../../../plans/ray-traced-realism.md) · [Run](../../../../research/performance/raytracing/realism/README.md#paired-gpu-cost) · [Paired measurements](pairs.json)

Uranio ran the R0b mirror with two diffuse casters on the RTX 3060 Ti at 1920×1080, 4× MSAA, Forward+ Vulkan. The same editor through 0018 with the covering and M3b trials ran both arms. The control used the existing packed reflection and ambient visibility. Flags 1736 added hit lighting, diffuse replacement and spatial filtering. Both used four sun rays, four ambient rays, one reflection ray and a frozen sample frame. No flight or simulation ran.

The two 180-frame pilots each spanned 2.983 s. The measured series capped submissions at 60 Hz, with VSync disabled, over 11 s warm-up and 3,660 tagged draws spanning 60.98 s per arm. Each timestamp pair belongs to the root viewport and the same completed RenderingDevice record as its unique tag. The reader checks positive, ordered times and monotonically increasing readback frames. The Vulkan backend reads the query pool on frame slot reuse. The script cannot independently inspect the driver's availability bits. The render interval excludes work outside the viewport and presentation.

| Round | Order | Control p95 ms | Trial p95 ms | Paired median ms | Paired p95 ms |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | Control first | 5.492 | 5.518 | −0.011 | 0.970 |
| 2 | Trial first | 5.490 | 5.527 | −0.007 | 1.062 |
| 3 | Control first | 5.492 | 5.457 | −0.014 | 0.976 |

The near-zero median is below the shared-host resolution. Pairing by draw ordinal does not synchronize device clock changes across launches. The distribution tails are much wider than the median differences. This measurement cannot settle the High budget, which requires total added time over Off, memory, a representative world and live pacing.
