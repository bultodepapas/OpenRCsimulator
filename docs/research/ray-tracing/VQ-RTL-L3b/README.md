# VQ-RTL-L3b · Reflection cone limits

[Plan](../../../plans/ray-traced-realism.md#4a-supply-the-right-data-at-the-right-time) · [Results](gloss.json) · [Capture](../../../../app/tests/capture_rt_gloss.gd)

Keep 0.25. At 0.30 even four rays leave visible mottling inside the MT8 wheel. The current bronze material uses a 0.58 multiplier and a brushed-metal roughness texture. A uniform 0.28 test would miss that variation. Chrome, spokes, rim and background share this crop.

On Windows RTX 3090, run the complete experimental editor on an imported app with High, both research startup settings, Vulkan Forward+, 1920×1080, dummy audio and `--script res://tests/capture_rt_gloss.gd -- --out=<fresh directory>/probe.json`. Repeat with `--audit` after the separator. The fixture fixes the sun at 25°, uses the lit-hit path (200), 4× MSAA and one sun sample. It compares the existing cone at 1, 2 and 4 specular rays. No new GGX weight was applied.

For each 640×640 region subtract the 0.25 image at the same ray count and seed. At each pixel take the largest channel range of this signed difference over patterns 0, 7 and 19. The table shows p99 in 8-bit display units. It diagnoses sensitivity to sampling. The windows include adjacent parts and cannot establish material accuracy.

| View | 0.30 at 1 / 2 / 4 rays | 0.40 at 1 / 2 / 4 rays |
| --- | --- | --- |
| MT8 wheel | 17 / 11 / 7 | 51 / 32 / 22 |
| Extra 300S canopy | 0 / 0 / 0 | 3 / 2 / 1 |
| Ugly Stik film | 0 / 0 / 0 | 0 / 0 / 0 |

Each arm replaced the visual and controller 20 times in one viewport. All 102 corresponding PNGs and scene counts matched. Every return to 0.25 reproduced the opening image of that vehicle. All 21 audited claims saw a fresh native generation and released it. These warm transitions exercise rendered ownership. They exclude Home navigation, live physics, pacing and motion quality.
