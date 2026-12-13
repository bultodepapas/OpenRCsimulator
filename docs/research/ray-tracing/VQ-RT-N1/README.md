# VQ-RT-N1: ray-traced shadows for positional lights — 11 December 2026

[Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [E3 sun seam](../VQ-RT-E3/README.md) · [Lane tooling](../../../../tools/graphics/raytracing/README.md)

**Result:** a second engine patch lets chosen omni and spot lights trace their own visibility in the Forward+ light loop. In a night test scene a field lamp now makes the aircraft cast a sharp shadow, and a landing light carried inside the airframe keeps its full beam instead of being swallowed by its own aircraft. The game's landing light and field floods are wired to it behind a developer argument and work in one night capture.

![Without and with ray-traced light shadows](night-lights-plain-vs-traced.jpg)

| Identity | Value |
| --- | --- |
| Patch | [`0002-openrc-rt-light-visibility.patch`](../../../../tools/graphics/raytracing/patches/0002-openrc-rt-light-visibility.patch) on top of 0001, 11 files, SHA-256 `9439df9f…`; compiled on the first attempt, incremental build 4 min 18 s |
| Device | NVIDIA GeForce RTX 3060 Ti, driver 620.70.10, Forward+ on Vulkan, 1920×1080, 4× MSAA |
| Probe | [`n1_light_probe.gd`](../../../../research/performance/raytracing/n1_light_probe.gd): Ugly Stik at 0.9 m, an `OmniLight3D` lamp on a 4 m pole, a `SpotLight3D` landing light on the aircraft, both without shadow maps as in the game, four samples per light |
| Validation | Run with `--gpu-validation`: no validation message |

## What the patch adds

- `RenderingServer.openrc_rt_set_lights(lights, samples)`: up to eight world-space light positions, each with a distance the ray stops short of the light.
- A positional light is traced when its position lies within 2 cm of a listed one. No change to light data or light storage.
- The ray runs from the receiver toward the light and stops short by the given distance, so the lamp's own housing cannot shadow it. Further samples jitter the target on a small disc.
- The same early-out by caster bounding spheres as the sun. The traced term joins the light's existing shadow term, with or without a shadow map.

## Findings

1. **The stop distance decides whether a lamp inside the airframe works.** With the landing light 12 cm inside its stop distance but deeper inside the fuselage, the beam came out speckled and mostly dark: [capture](landing-light-inside-airframe-defect.jpg). With a stop distance of 45 cm, enough to leave the fuselage, the beam is intact. The game must give each aircraft light a stop distance that reaches the outside of the airframe around it.
2. **This is the case shadow maps failed.** The [shadow plan](../../../plans/shadows.md#evidence-and-retained-decisions) records that landing-light shadow maps "broadly darkened their own airframe-occluded beam" and that bias did not repair it.
3. The lamp's shadow of the aircraft is sharp and correctly placed from three views. Soft edges would need a larger jitter disc than the 5 cm cap.

## In the game

Later the same day the flight controller was extended to collect the game's own lights: [`light_selection.gd`](../../../../app/render/ray_tracing/light_selection.gd) and [`controller.gd`](../../../../app/render/ray_tracing/controller.gd), still behind the developer argument `--rt=aircraft_shadows`, with `--rt_lights=off` for comparison.

![Club field at night without and with ray-traced light shadows](in-game-night.jpg)

- Night capture on the Club field with airfield lighting on, the Ugly Stik on the runway, chase view, patched engine with patches 0001–0004. The controller listed seven lights: the aircraft's landing light with a computed stop distance of 0.37 m, and six field floods 43–55 m away at 0.20 m, four samples each.
- The landing light's beam is intact. A field flood now throws the aircraft's long shadow across the grass, lower left in the right-hand image.
- The sun was not casting, so the controller reported `native_shadows_inactive`, kept the aircraft in the shadow maps and traced the lamps only, with a sun direction that matches no light.
- No validation message, with synchronization validation enabled.
- Lights are chosen in the order landing lights, LED spill lights, field lights within 60 m, nearest first, eight at most. The candidate list is rescanned every 120 frames; only the candidates are read each frame.
- Headless tests: `test_rt_lights.gd`, 77 checks.

## RGB strips (VQ-RT-N2, 12 December)

![Neon RGB kit at dark night: normal renderer left, traced right](rgb-strip-shadows-2026-12-12.jpg)

The Ugly Stik with the Neon RGB lighting kit on the runway at dark night, RTX 3060 Ti, 1920×1080; official engine left, lane with patches 0001 to 0017 right (`--rt=aircraft_shadows --rt_scene=engine --rt_world=on --rt_specular=1`). The crop is brightened for reading.

- The strips' light on the grass is the same in both. Traced, the gear legs, wheels, fuselage and tail block it and leave their shadows on the ground and on the fin; in the normal renderer it passes through them.
- The controller listed the landing light and both wing strip lights by role (`landing`, `strip`), with stops of 0.37 m and 0.02 m, beside four field floods: 7 lights of 16, all matched by the engine.
- With specular rays the five strips, three navigation lamps, two strobes and the landing lamp are emission-only casters (11 marked, 9 emitting, none dropped). In this view the reflections change 14 pixels: the red port lamp on the wingtip. No strip reflection is visible from here.
- The kit comes from a fixture bundle written by [`n2_rgb_variant.gd`](../../../../research/performance/raytracing/n2_rgb_variant.gd) and loaded with `--aircraft-variant=`; nothing in the game changed for it.

## Not done

- LED spill lights: seen on 12 December, section above. The rig lit two strip lights there (`strip_left`, `strip_right`); the top and belly strips and the navigation lamps had no light of their own to trace.
- No cost measurement. A light inside the aircraft's bounding sphere makes every fragment it lights trace.
- Receivers are a flat ground with a standard material. Aircraft surfaces lit by their own LEDs, the game's ground and grass shaders, and transparent surfaces are unchecked.
- No motion, and one aircraft.
