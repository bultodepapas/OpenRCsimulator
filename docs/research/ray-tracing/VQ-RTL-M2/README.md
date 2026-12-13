# VQ-RTL-M2 and M4 · Low sun and material response

[Windows measurements](windows.json) use an RTX 3090 at 1920×1080 and
4× MSAA. Run the scripts with `-- --out=<fresh directory>/result.json`.
The experiments are off by default.

## Grass

[The ground test](../../../../app/tests/capture_rt_canopy.gd) uses the
real ground shader, two camera directions and an invisible fence. Pass
`--queries` after the separator for the custom Vulkan lane. Omit it for the
official OpenGL compatibility shadow map. Each path has its own control.
Compare the same 80×80 patches after decoding display RGB to linear values.

`OPENRC_RT_GRASS=canopy` mixes in a 30% vertical blade contribution with
uniform azimuth at low solar elevations. In Vulkan the lit patch gained
38.7–38.8% at 6° and 20.8–21.1% at 12°. On both paths the shadow patch
retained its mean. The dirt, 65° and −4° controls and all 18 restored
crops matched exactly. Creating a second sky before the first draw caused
two OpenGL shutdown leaks in the early fixture. Removing the unused
initialisation cleared both diagnostics.

These are relative display measurements. The projected blade model needs a
matched field photograph, blade lean, wind and motion review before adoption.

## Foliage and glass

[The material test](../../../../app/tests/capture_rt_materials.gd) isolates
each asset at 25° on official Vulkan Forward+. It changes one roughness
value, then restores it. All three restored images matched exactly. The
driver printed eight OpVectorExtractDynamic notices.

| Developer switch | Surface | Control → trial | Changed pixels | Peak code difference |
| --- | --- | ---: | ---: | ---: |
| `OPENRC_RT_LEAVES=fagus` | Fagus cutout | 0.85 → 0.72 | 155,991 | 61 |
| `OPENRC_RT_LEAVES=treeline` | Masked foliage | 1 → 0.72 | 58,303 | 17 |
| `OPENRC_RT_GLASS=smooth` | Pavilion panes | 0.16 → 0.08 | 278,705 | 46 |

These trials confirm visible response. They do not establish a more accurate
finish or the quality of a moving secondary reflection.
