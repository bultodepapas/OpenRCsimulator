# VQ-RT-M1: vegetation and people in the traced scene — 12 December 2026

[Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Patches 0015 to 0017](../../../../tools/graphics/raytracing/README.md#patches) · [Foliage probe](../../../../research/performance/raytracing/README.md)

**Result:** on the engine lane the Club field's trees and hedge cast a sun shadow on the ground for the first time, and the three field workers without a projected shadow cast one too. Leaf cards are traced without reading their textures: each triangle blocks light in a fixed pattern of cells whose covered share is the measured share of opaque texels of its leaf texture.

| Identity | Value |
| --- | --- |
| Host | Linux, NVIDIA GeForce RTX 3060 Ti, driver 620.70.10; Forward+ on Vulkan; 1920×1080; 4× MSAA |
| Engine | Godot `4.8.beta2` `cafc17a19` with lane patches 0001 to 0011 and 0013 to 0016; patch 0017 where stated |
| Game | Working tree of 2026-12-12 with the M1a and M1b application code; `--rt=aircraft_shadows --rt_scene=engine --rt_world=on --rt_ambient=4 --rt_specular=1`, default High detail |

![Without and with traced vegetation](tree-ground-shadows-2026-12-12.jpg)

Above, everything traced except vegetation (`--rt_vegetation=off`); below, with it. Both from the lane; view from 40 m at 16:00.

- The engine reports 828 TLAS instances and 347 BLAS with vegetation, 560 and 336 without; 26 partially covering instances giving 266 TLAS instances, 3 people batches traced solid, no failed build, no surface skipped.
- Coverage per leaf texture is 0.16 to 0.46, the hedge clumps 0.62; no texture needed the fallback.
- Refused by rule: impostor cards, ground cover, and one maple batch whose farthest tree stands 900 m away.

## Canopies shadowed themselves; patch 0017

![Official engine above, traced with patch 0016 below](canopy-self-shadow-2026-12-12.jpg)

With every leaf card shadowed by the cards around it the canopies turned dark and flat. The normal renderer never shadowed them, and their shaders were authored for that. Patch 0017 makes a foliage surface trace its sun and lamp rays against opaque casters only; everything else still receives leaf shadows. A strength from 0 to 1 brings self-shadowing back if wanted.

![Official, patch 0016 and patch 0017: canopy and the ground under the grove](foliage-receivers-2026-12-12.jpg)

| Mean canopy brightness | Official engine | Lane with 0016 | Lane with 0017 |
| --- | ---: | ---: | ---: |
| Trees view | 0.1601 | 0.1382 | 0.1601 |
| Hedge view | 0.1796 | 0.1672 | 0.1785 |

- The ground shadows stay: in the band under the grove 6,314 pixels are darker than the official capture with patch 0016 and 5,660 with patch 0017.
- The foliage probe passes 61 checks: a leaf card under another leaf card receives 0.000, 0.249 and 0.500 of the opaque shadow at strength 0, 0.5 and 1, and is shadowed by an opaque slab at every strength.
- Cost on this card in the scripted flight: with trees in view a frame took 9 to 21 ms with patch 0016 and 4 to 5 ms with patch 0017; with vegetation off the flight's p50 is 3.1 ms. So traced vegetation costs about 1 to 2 ms on an RTX 3060 Ti while trees fill the view, which is over the first tiers' budget: it needs its own setting and a distance limit before it is offered. These are two pairs of runs, not a measurement series.

## Not shown

- A flight cost series with vegetation, and the same views on the Windows RTX 3090: queued behind other sessions' runs on that machine.
- The people view shows no difference from the vegetation switch, as expected; a close view of the three workers' shadows is owed.
- Wind: the traced leaves stand still while the drawn ones move. Only the highest level of detail is traced.
- The official engine's capture of the hedge view shows the lake black; the lane's shows it correctly. This is the capture taking its frame before the lake's reflection has rendered, seen before and not part of this step.
