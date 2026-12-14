# VQ-RTL-L7 · A second diffuse hit

[Uranio results](uranio.json) cover a matte horizontal receiver, a ceiling
at 1 m with reflectance 0.7, a unit sky and a black panel below the receiver.
Moving the panel between ±1.25 m changes only the light reaching the ceiling.
The floor receives light but does not occlude it in this experiment.

The diagnostic replaces the diffuse signal. One cosine ray starts at each
pixel in a complete 2×2 tile. The tile shares four strata. A hit multiplies
reflectance by L5 directional irradiance divided by π, sampled 12.5 cm
below the ceiling. The 17×4×17 volume uses 64 directions per probe and
moment weights. Invalid probes fall back to the unobstructed hemisphere.
Both the result and black-hit control use identical L6 distance weights,
two spatial passes and the same upsampling.

At 1920×1080 with 4× MSAA, compare the centre 32 rows against 512 primary
directions and the analytic projected solid angle of the rectangle at each
ceiling hit. Primary intersections share the scene. Secondary visibility
is independent. The 128 vs 512 direction discrepancy was about 0.005 RMS.

| Blocker | Filtered black-hit RMS error | Filtered L7 RMS error | Left minus right | Reference |
| --- | ---: | ---: | ---: | ---: |
| East | 0.2250 | 0.0168 | 0.0787 | 0.0771 |
| West | 0.2251 | 0.0135 | −0.0800 | −0.0746 |

The restored strip matched exactly. Requesting a different epoch removed
the panel response on both sides. This tests rejection after a full refill.
[L5b](../VQ-RTL-L5a/README.md#snapped-cascades) covers scrolling. L5a,
L6a and L6b passed 57 regression checks with Vulkan validation. The
[fixture](../../../../research/performance/raytracing/realism/l7_bounce_probe.gd)
does not establish mixed-edge quality, arbitrary normals, general materials,
flight cost or benefit on the ordinary Club circuit. Keep it outside presets.

## Moving receivers

The [Stik trial](../VQ-RTL-L5a/README.md#stik-replay) samples the preceding volume generation for the extra bounce. At noon it improved on black and open hits below the aircraft. Ground priority increased coverage with little additional accuracy. Runway references diverged. Keep L7 outside flight. This short chase tests individual receivers, with no screen reconstruction or full circuit.
