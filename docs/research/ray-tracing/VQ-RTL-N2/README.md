# VQ-RTL-N2 · Clustered night lights

13 December 2026 · [Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Fixture](../../../../research/performance/raytracing/realism/README.md#clustered-night-lights) · [Windows measurements](overlap.json)

The RTX 3090 ran the experimental Vulkan editor at 1920×1080, 4× MSAA. Profiling the central 192² window first found all 16 overlapping lights and none of the 16 spread lights. One protected green light stayed in the cluster. The full run passed 24 checks across 46 readbacks, including co-located emitters, a dim blue lamp and an independently verified blocked bright lamp.

For 16 candidates the linear red channel gave the following spatial moments before tone mapping.

| Samples | Mean | Variance |
| --- | ---: | ---: |
| All | 0.86652 | 0.00488 |
| 1 | 0.86868 | 0.15093 |
| 2 | 0.86719 | 0.07762 |
| 4 | 0.86685 | 0.01143 |

The variance includes the spatial gradient. All four populations (7, 8, 13, 16) returned to their exact control means. The protected green mean stayed at 0.04501. Keep exhaustive evaluation for flight. A stable pixel phase can produce visible patterns as cluster order changes. This linear fixture establishes neither a performance win nor suitability for nonlinear custom light functions.
