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

Keep the gradient as default. The count measures clipping risk, not absolute
luminance. Check the 2° handoff in motion, altitude, weather, a calibrated
field photograph and the cost of refreshing the tables before reconsidering
the light units or enabling this in a preset.
