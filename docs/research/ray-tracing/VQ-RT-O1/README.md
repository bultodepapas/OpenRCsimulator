# VQ-RT-O1: ray-traced ambient occlusion — 11 December 2026

[Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [E3 sun seam](../VQ-RT-E3/README.md) · [N1 night lights](../VQ-RT-N1/README.md) · [Lane tooling](../../../../tools/graphics/raytracing/README.md)

**Result:** a fourth engine patch lets the casters in the TLAS occlude ambient light. Under a uniform overcast sky with no sun, the aircraft no longer floats: a soft contact shadow sits under the fuselage, wing and wheels. This is a probe in a test scene; the game does not request the term yet.

![Without and with ray-traced ambient occlusion](overcast-plain-vs-traced.jpg)

| Identity | Value |
| --- | --- |
| Patch | [`0004-openrc-rt-ambient-visibility.patch`](../../../../tools/graphics/raytracing/patches/0004-openrc-rt-ambient-visibility.patch) on top of 0001–0003, SHA-256 `01eaec12…`; compiled on the first attempt |
| Device | NVIDIA GeForce RTX 3060 Ti, driver 620.70.10, Forward+ on Vulkan, 1920×1080, 4× MSAA |
| Probe | [`o1_ambient_probe.gd`](../../../../research/performance/raytracing/o1_ambient_probe.gd): Ugly Stik standing on its wheels, uniform ambient light, no directional light, screen-space occlusion off; 16 samples, range 1.5 m, strength 1 |
| Validation | Run with `--gpu-validation` and synchronization validation: no message |

## What the patch adds

- `RenderingServer.openrc_rt_set_ambient(samples, range_m, strength)`; zero samples disables it.
- Per fragment near a caster: cosine-weighted rays over the hemisphere around the geometric normal, up to the range. A hit counts less the farther it is, so distant occluders fade out.
- The result joins the engine's screen-space occlusion by minimum and scales exactly what that scales: ambient diffuse light, indirect specular through specular occlusion, and direct light only through the material's or the environment's light-affect value. It works with screen-space occlusion off.
- The early-out skips every fragment farther than the range from all caster bounding spheres.

## Findings

1. The contact shadow is visible from all three views and follows the aircraft's outline: darker under the fuselage and wing roots, fading by the tail.
2. No grain is visible at 16 samples in these captures. There is no filter, so fewer samples or a close view may show it.
3. Vertex-lit materials and materials with shadows disabled also receive the term, as they do with screen-space occlusion.

## In the game

The controller requests the term with the developer argument `--rt_ambient=<samples>`. On the Club field in full sunlight it is hardly visible, with or without the sun's shadow: [capture](in-game-sunny.jpg). That is expected, because the term scales ambient light and the sun dominates there. No overcast, dusk or night capture of the game has been taken, so the tier's actual case is unchecked in the game.

## Not done

- No cost measurement.
- Only the aircraft is in the TLAS, so only the aircraft occludes. Buildings, people and vegetation need the static world casters first.
- Not compared against the engine's screen-space occlusion, and not combined with it.
- No setting, and no decision on sample count or range.
- One aircraft, parked. No flight, no motion.
