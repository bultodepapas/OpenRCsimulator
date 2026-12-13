# VQ-RTL-L6a · Diffuse sample sharing

[Plan](../../../plans/ray-traced-realism.md) · [Run](../../../../research/performance/raytracing/realism/README.md#diffuse-strata) · [Windows measurements](strata.json)

The RTX 3090 passed 16 checks on Vulkan Forward+ at 1920×1080. The two linear windows under the panels matched the full estimate for near hits. With partial coverage the largest deviation was 2.39% of the uniform sky. A repeat, withdrawal, one-ray fallback, disabled MSAA and 8× MSAA each reproduced their reference PNG exactly.

The split costs visible noise. In the vertical card region, green channel standard deviation rose from 6.44 to 24.13 RGB8 levels at four requested samples. Sixteen requested samples split over the quad brought it to 6.42. With partial blockers the four-sample split rose from 9.46 to 19.82. This excludes the four-sample trial from default use. The card does not measure temporal stability in flight.

This experiment shares an integral inside a fragment quad, without history or an intermediate buffer. It does not implement half-resolution guide images, à-trous filtering or specular reconstruction.

## Viewport interval

[Uranio](pairs.json) used the [V2 method](../VQ-RTL-V2/README.md), with a matte dielectric replacing the metal floor in both arms. Its editor adds L6a to the [H3 Club build](../VQ-RTL-H3/README.md#scalar-response). A 180-frame pilot took 2.983 s. Each arm submitted 3,660 tagged draws over 60.98 s after 11 s warm-up. Flags 1736 and 4196040 select four requested diffuse samples with full and reduced tracing respectively.

| Round | First | Full p95 ms | Split p95 ms | Paired median ms | Paired p95 ms |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | Full | 5.554 | 5.485 | −0.126 | 0.837 |
| 2 | Split | 5.528 | 5.487 | −0.115 | 0.848 |
| 3 | Full | 5.530 | 5.486 | −0.118 | 0.832 |

Median differences favoured splitting. The paired tails stayed positive on this shared device. Neither the quality result nor this viewport-only timing supports lowering the default sample rate. No simulation ran.
