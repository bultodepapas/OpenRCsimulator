# VQ-RTL-S1 · A shadow with a clear centre ray

13 December 2026 · [Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Reproduction](../../../../research/performance/raytracing/realism/README.md#solar-disc) · [Measurements](disc.json)

Windows RTX 3090, 621.40, Vulkan Forward+ at 1920×1080 and 4× MSAA, 0018 plus the research chain through S1. The shader outputs directional attenuation. The measurement converts display RGB8 back to linear over the central 8×200 pixels. Quantization and the finite region limit accuracy.

The reference strip blocks 24.5235% of the projected sun. An independent polar quadrature gave 75.4791% and 75.4654% visibility at 65,536 and 131,072 samples. The closed form gives 75.4765%. Both the strip and the camera scale with distance. The five normalized images therefore exercise the same footprint at different distances.

| At 100 m | Mean visibility | Standard deviation |
| --- | ---: | ---: |
| Four rays at fixed ring radii | 0.7339 | 0.1933 |
| Four rays with radial stratification | 0.7540 | 0.1891 |
| Four stratified rays with spatial filtering | 0.7526 | 0.0935 |
| 32 stratified rays with spatial filtering | 0.7579 | 0.0171 |

Two distinct strips at 30 and 100 m gave 0.5054 against the analytic 0.5095. The spatial path uses the nearest accepted blocker among all sampled directions. Neighbours exchange a symmetric fraction of the visibility difference. This avoids bias from renormalizing over a different number of neighbours at the shadow edge. Disabling the filter restored the raw PNG exactly. Removing the second blocker restored the filtered PNG exactly.

This test moves a blocker between settled states. It cannot establish thin-part retention during flight, performance, or visibility at glancing incidence. The additional nearest-hit traversal is optional. Keep the binary fast path for the ordinary shadow.

## Moving strip

The [motion series](motion.json) uses the Windows N1 editor with the same GPU and settings. A 50 mm strip at 2 m height moves at 30 m/s across the receiver. A fixed camera projects 240 pixels per metre. The test jumps by 8, 4 or 2 ticks of the 240 Hz clock, corresponding to 30, 60 or 120 Hz. Each jump is at least five strip widths. Read the very first draw at each pose.

All 42 samples passed. The largest absolute centroid offset was 0.047 px raw and 0.048 px filtered. Integrated width stayed within 0.058 px of 12 px. No vacated region retained any measurable darkness. Within each mode, the complete centre images matched across the three histories. Readbacks stall the renderer. This checks pose alignment and residuals on a planar receiver, without measuring achievable frame rates, aircraft motion or flight pacing.
