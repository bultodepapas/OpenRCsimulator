# VQ-RTL-S3 · Daylight column

Set `OPENRC_RT_SKY=column` on High Forward+ for a fixed daylight view. The
[Uranio comparisons](column.json) use the same Club scene, Stik and Vulkan
validation as S2. These are scripted stills with no physics steps. Use the
arguments under each view. Leave the variable unset for base, set it to
`sky-field` for field and use column for col3. Suffix b repeats a launch.

The [column](../../../../app/render/weather/daylight_column.gd) integrates
24 spherical shells from sea level. It tabulates solar transmittance, two
isotropic scattering orders and three angular terms in 48 sky directions.
The sun, ambient estimate and reflected hit lighting share the result.
The 0–8 km horizontal table supplies a 1 km haze colour. The renderer
still applies scalar extinction along each path.

At 08:00 the first fit (col) scaled to the old zenith and added a second
halo. Near-white pixels in the specified sky crop rose from 36,712 to
330,803. Scaling to the transmitted beam and retaining one halo (col3)
gave 2,587. The repeat matched the whole PNG. Noon and the lake view
also changed. At 21:00 all three images matched. All 16 runs passed
Vulkan validation.

Keep the gradient as default. The count measures clipping risk. Altitude, weather, refresh cost in flight and a calibrated field photograph remain open.

## Dawn and dusk

[Uranio results](handoff.json) · [Replay](../../../../research/performance/raytracing/realism/README.md#daylight-transition)

The old trial swapped lighting models in one update. At equal interpolated elevations, the direction of travel could select different models. The revised column uses the active sun’s interpolated elevation. It fades the beam tint, haze, sky, halo, lower hemisphere and ambient source between 2° and 6°. The disc remains visible against the sky. Only its contribution to the lighting cubemap fades out. The shadow compositor reads the displayed ambient estimate after the world restores its stepped state. The sky material updates one texture in place.

The RTX 3060 Ti rendered 29 elevations per arm at 1080p, 4× MSAA with Khronos synchronization validation. The metric is the largest consecutive frame mean between 1.99° and 2.10°, using the maximum absolute RGB difference per pixel in 8-bit display codes. The angle steps are unequal and identical between arms.

| Direction | Original frame | Revised frame | Original chrome | Revised chrome |
| --- | ---: | ---: | ---: | ---: |
| Rising | 72.005 | 0.838 | 108.363 | 0.835 |
| Setting | 73.215 | 0.838 | 112.266 | 0.835 |

Across all 14 paired elevations the worst per-channel difference between directions fell from 220 to 2. Two pairs matched byte for byte. The red direct-to-ambient ratio at 2.05° matched in both directions at 3.0075. The original ratios were 3.0068 and 2.3466. The default sky reproduced all 29 original PNGs. The trial used one table texture against 18. The 29 CPU update samples peaked at 2,287 µs and include environment and light updates.

This fixture uses settled sky reflections, three spheres and the compositor’s input calculation. It excludes the shadow dispatch and flight. It establishes continuity at the tested transition, with small residual differences on reversal. It cannot qualify absolute brightness, twilight pacing or GPU cost.
