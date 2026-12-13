# VQ-RT-M1: vegetation and people in the traced scene — 12 December 2026

[Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Patches 0015 to 0017](../../../../tools/graphics/raytracing/README.md#patches) · [Foliage probe](../../../../research/performance/raytracing/README.md)

**Result:** on the engine lane the Club field's trees and hedge cast a sun shadow on the ground for the first time, and the three field workers without a projected shadow cast one too. Leaf cards are traced without reading their textures: each triangle blocks light in a fixed pattern of cells whose covered share is the measured share of opaque texels of its leaf texture.

| Identity | Value |
| --- | --- |
| Host | Linux, NVIDIA GeForce RTX 3060 Ti, driver 620.70.10; Forward+ on Vulkan; 1920×1080; 4× MSAA |
| Engine | Godot `4.8.beta2` `cafc17a19` with lane patches 0001 to 0011 and 0013 to 0016; patch 0017 where stated |
| Game | Working tree of 2026-12-12 with the M1a and M1b application code; `--rt=aircraft_shadows --rt_scene=engine --rt_world=on --rt_ambient=4 --rt_specular=1`, default High detail. The pictures were taken with the full 700 m vegetation reach, before the default became 300 m |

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
- With trees in view a frame took 9 to 21 ms with patch 0016 and 4 to 5 ms with patch 0017.

## Cost and the default reach

Scripted flight, 1920×1080, lane with patches 0001 to 0017, `--rt=aircraft_shadows --rt_scene=engine --rt_world=on`; the mean of three interleaved rounds after a warm-up round, frame time in ms. The host shares its GPU, so differences under 0.1 ms are not resolved.

| Traced | p50 | p95 | Over the row above, p50 / p95 |
| --- | ---: | ---: | ---: |
| Nothing (setting off) | 2.64 | 3.18 | |
| Aircraft and world, no vegetation | 3.05 | 3.55 | +0.41 / +0.37 |
| The same with the hedge (the default) | 3.29 | 4.16 | +0.24 / +0.60 |
| The same with the front trees to 700 m | 3.60 | 4.67 | +0.31 / +0.51 |

- A first series gave the same totals: 3.05 without vegetation, 3.60 with all of it, and 3.71 (p95 4.89) with ambient and specular rays added.
- With the hedge left out, tree batches cost nothing measurable within 150 m and +0.08 ms within 300 m; the 3D front trees stand 300 to 600 m from the pilot and carry the rest.
- **Decision:** tree batches are traced within 300 m by default and the hedge keeps the full reach. The front trees' ground shadows are too far from the pilot to read and would take the rest of the 1.5 ms budget of tiers 1 and 2. `--rt_vegetation=<metres>` (to 700) brings them back for a measurement, and a later quality level can offer them on a faster card.
- On Club at High detail the default traced the 10 hedge meshes in these runs (570 TLAS instances in all). The 14 in-field trees within 300 m (5 batches, 28 instances, 0.1 million triangles) are admitted too, and are traced only while their projected contact hulls are not drawn; here the hulls were drawn. The full reach traced 16 front-tree surfaces more (828 TLAS instances, 266 of them partially covering).
- Open: the hedge costs more than its ten meshes suggest. Each mesh spans a long run of the perimeter, so most sun rays over the field enter its bounds. Tighter pieces or a solid far level would cut that; not tried.

## Not shown

- The same views and the cost on the Windows RTX 3090: running.
- The people view shows no difference from the vegetation switch, as expected; a close view of the three workers' shadows is owed.
- Wind: the traced leaves stand still while the drawn ones move. Only the highest level of detail is traced.
- The official engine's capture of the hedge view shows the lake black; the lane's shows it correctly. This is the capture taking its frame before the lake's reflection has rendered, seen before and not part of this step.
