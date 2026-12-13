# VQ-RTL-N1 · Lamp shadows

13 December 2026 · [Plan](../../../plans/ray-traced-realism.md) · [Run](../../../../research/performance/raytracing/realism/README.md#lamp-apertures) · [Measurements](windows.json)

Windows RTX 3090, driver 621.40, Forward+ Vulkan, 1920×1080, 4.8-beta2 through 0019 and the experiments through S1 plus N1. The two-source scene used 4× MSAA. All 32 checks passed in 14 images. The red omni and green spot illuminate different receivers. Swapping the ID order and corresponding budgets produced identical pixels. An invalid radius skipped one lamp. Mismatched arrays withdrew both. Swapping only the housing stops swapped the blocked receiver.

## Edge profile

Each lamp is 4 m above the receiver. A thin edge halfway to the source clips a 0.4 m radius disc. The independent reference integrates the area of the unblocked circular segment exactly for a horizontal disc, without origin bias. The shader turns its disc toward the receiver and biases the origin. Measure RGB8 decoded to linear and divided by the clear control across 160 columns and 200 rows. Noise is the RMS residual around each column mean.

| Source | Rays per pixel | 10–90% width (px) | Centre offset (px) | Profile RMSE | Noise |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ideal | | 82.45 | 0 | | |
| Omni | 1 | 85.84 | −2.01 | 0.0106 | 0.1070 |
| Omni | 4 | 83.17 | −0.27 | 0.0048 | 0.0327 |
| Spot | 4 | 81.90 | +0.09 | 0.0049 | 0.0330 |

Alternating discarded columns exercised partially covered quads with a single ray. The shader permutes radial strata per quad so a surviving pixel can sample the whole disc. The spot disc faces the receiver. An oblique view of a flat lens may require an ellipse.

Both production selector runs matched 31, 32 and then zero native IDs. Only the last source lit the test patch. Its inclusion dropped red from 1 to 0 and withdrawal restored 1. This saturated patch tests registration and withdrawal only. The edge fixture rejects saturation. These runs do not measure cluster overlap, per-frame cost, changes across the 12 m threshold or landing-light tracking in flight.

## Club at night

In the [Windows comparison](club.json) on the same RTX 3090, use the lane through secondary coat, the fixed Club seed and the 21:00 scripted Stik pose at 1920×1080 with 4× MSAA. Per-source apertures changed 181 pixels relative to the shared stop-based sampler. In both runs native IDs matched 13 of 14 selected sources, the same count as the legacy Linux comparison. A light outside the rendered view can remain unmatched. Neither result establishes why this one was missing. Both logs printed eight `OpVectorExtractDynamic is not supported yet` diagnostics. The scene remained very dark and stock lighting did not request strip spills. Use the N3 fixture to exercise strips.
