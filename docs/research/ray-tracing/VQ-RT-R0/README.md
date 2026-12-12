# VQ-RT-R0: ray-traced specular occlusion — 12 December 2026

[Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Lane patches](../../../../tools/graphics/raytracing/README.md#patches) · [O1 ambient occlusion](../VQ-RT-O1/README.md) · [Probe](../../../../research/performance/raytracing/r0_specular_probe.gd)

**Result:** a seventh engine patch lets the caster scene block the sky's reflection on glossy surfaces. A glossy floor and a glossy sphere beside the Ugly Stik stop reflecting sky where the aircraft is in the way. It works on the first build. The blocked area is black, because the term only removes light: on a mirror-like surface that reads as a black silhouette, not as a reflection of the aircraft. The game requests it behind `--rt_specular`; on the real aircraft one ray gives a clean result.

![A glossy floor and sphere without and with the term](plain-vs-specular.jpg)

| Identity | Value |
| --- | --- |
| Patch | [`0007-openrc-rt-specular-occlusion.patch`](../../../../tools/graphics/raytracing/patches/0007-openrc-rt-specular-occlusion.patch) on 0001–0006: 10 files, 152 lines, 108 of them shader; SHA-256 `30aac573…`; compiled on the first attempt |
| Device | NVIDIA GeForce RTX 3060 Ti, driver 620.70.10, Forward+ on Vulkan, 1920×1080 |
| Probe | Ugly Stik over a glossy dark panel beside a glossy sphere under a bright uniform sky; each of two views captured plain, with the specular term, with the ambient term, and with both |

## What the patch adds

- `RenderingServer.openrc_rt_set_specular(samples, range_m, max_roughness, strength)`; zero samples disables it. The parameter block grows to 464 bytes.
- For fragments below the roughness limit and near a caster: one to four rays along the direction the sky lookup uses, spread in a cone that widens with roughness. A hit in the near half of the range blocks fully and fades out toward the range.
- The result joins the engine's specular occlusion by minimum and scales only indirect specular light from sky and probes. Direct light, ambient diffuse, emission, fog and screen-space reflections are untouched, and the clearcoat lobe is not included.
- The effect fades in below the roughness limit, so there is no line across a surface.

## Checks

| Check | Result |
| --- | --- |
| Reflection of the wing on the floor, linear luminance | 0.047 plain, 0.000 with the term |
| Sphere facing the aircraft | 0.500 plain, 0.255 with the term |
| Controls: floor away from the aircraft, rough ground | Unchanged: 0.071 and 0.131 in every capture |
| Ambient term alone | Changes none of the four regions; ambient and specular together equal specular alone, so nothing darkens twice |
| Validation layers on the probe | No message |
| Known-answer fixture and feature-off game capture on this build | 90 of 90; SHA-256 `7f0cec87…`, identical to the official engine |

## Findings

1. The term does what it was specified to do, and the composition with the ambient term is exact in the probe.
2. **A black silhouette is the wrong picture on a mirror.** The blocked reflection should show the blocking object's colour. On the aircraft's film and metal, with roughness 0.2 to 0.3 and small blocked areas, plain darkening may be enough; on a flat mirror-like surface it is not. The next version needs a colour for the hit: a flat colour per caster lit by sun and sky is the smallest step, before the material table of M1.
3. Hits are taken as the closest hit, not the first, because the fade needs the distance.

## In the game

Club field by day, stock Ugly Stik in the close-up view, engine-owned caster scene, requested with `--rt_specular`:

![The aircraft with the sun's shadow only, with one specular ray, and with two rays plus ambient occlusion](in-game-stik.jpg)

- With one ray the white fin darkens where the tailplane and fuselage block the sky, the tailplane root darkens beside the fin, and the fuselage side darkens under the wing. 8,784 pixels change, all on the aircraft, by 0.19 on average. On these materials the black hit reads as a dark reflection, not as a hole.
- With two rays the fin shows grain. There is no filter, so one ray is the usable setting for now.
- The ground and the rest of the frame are unchanged.

## Hit colour (patch 0010)

Built on 2026-12-12 on top of patches 0001 to 0009. Each caster carries one colour, set by the application and stored in its TLAS instance index. A reflection ray that hits a caster returns that colour lit by the sky and a fixed share of the sun, with no shadow ray. Left: occlusion only. Middle: hit colour with casters left uncoloured. Right: a red and a white caster:

![Occlusion only, grey hits and coloured hits on a glossy floor](hit-colour.jpg)

| Region of the floor that mirrors the red box, linear RGB | Value |
| --- | --- |
| Term off | 0.141, 0.157, 0.206 |
| Occlusion only | 0, 0, 0 |
| Hit colour, caster uncoloured | 0.056, 0.062, 0.080 |
| Hit colour, red caster | 0.097, 0.001, 0.001 |

- The floor beside and between the boxes is unchanged in all four captures. No validation message.
- The application sets the colours when it marks a caster: the Stik's 86 parts get the film's red or the wood's tan from four textures, averaged once, in 28 ms at load. Headless figure.
- The earlier probe now reads 0.016 instead of 0 for the wing's reflection, because hits are grey unless a colour is set.
- In the game, on the Stik with its own colours ([capture](in-game-hit-colour.jpg)): 6,689 pixels change against occlusion only, all on the aircraft, brighter by 0.05 on average. The blocked reflections take the film's red and the wood's tan instead of black.
- The hit has no shading of its own: a face in shadow reflects as bright as a lit one, and the underside of an object reflects with sky light only.

## Open

- A mirror-like surface in the game (wet runway, lake) has not been tried.
- Cost. Every glossy pixel near a caster traces.
- A decision on strength and roughness limit, then a setting.
- Acne at grazing angles on curved film is unexamined.
