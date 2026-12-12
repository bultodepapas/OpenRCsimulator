# VQ-RT-S5: static world casters, first result — 11 December 2026

[Plan](../../../plans/optional-ray-tracing.md#63-engine-lane-and-integrated-shadows) · [E3 sun seam and paired runs](../VQ-RT-E3/README.md#paired-runs) · [O1 ambient occlusion](../VQ-RT-O1/README.md)

**Result:** static opaque objects of the flying field join the ray-traced scene beside the aircraft, behind the developer argument `--rt_world=on`. On the Club field the flightline barrier gains a sharp ground shadow and shadows between its rails, for 0.17 ms per frame in flight. The pavilion and the shelters are traced only under the Native shadow technique, which was not captured. Not delivered: the mode stays gated.

![The flightline barrier without and with the traced static world](barrier-cue-vs-traced.jpg)

Left: the capture route with the world untraced. The barrier's projected cue does not draw in that route, so the barrier has no shadow there; in a normal flight the cue would. Right: the traced static world.

| Identity | Value |
| --- | --- |
| Engine | Lane build with patches 0001–0004, startup setting on |
| Device | NVIDIA GeForce RTX 3060 Ti, driver 620.70.10, Forward+ on Vulkan, 1920×1080, 4× MSAA |
| Code | `app/render/ray_tracing/static_casters.gd`, with the registry, controller and the two field shadow modules; working tree of 2026-12-11 before the review fixes below |

## How it works

- At flight load the controller collects the field's static meshes once and merges them in world space into chunks, each one BLAS built once. Nothing walks the scene per frame.
- Admitted: opaque meshes that already cast a shadow. Refused: MultiMesh batches (people, vehicles), animated nodes (windsock), blended or alpha-tested surfaces, shaders that move vertices, hidden nodes, and anything with a visibility range or an overlay material.
- Two classes, because under the Automatic technique field objects get a projected cue instead of a shadow map:
  - **Shared:** objects whose projected cue the traced shadow replaces completely. They are traced, and the cue is hidden while they are owned.
  - **Exclusive:** objects whose cue also draws people, or that have no cue. They are traced only while the Native technique is applied.
- Ownership follows the aircraft's rule: an object leaves the shadow maps only while tracing is confirmed, and returns on yield, suspension, failure or retirement. The field's shadow policy hands the objects back before it changes its own settings.
- The engine's early-out takes four bounding spheres. The aircraft keeps the first; the static chunks are merged into at most three.

## Club field census

| | Objects | Triangles |
| --- | ---: | ---: |
| Shared: pilot station, flightline barrier, one scenery cell | 3 | 52,514 |
| Exclusive: pavilion cell, a second cell, two pit shelters | 4 | 44,092 |
| Refused | 70 | — |

Refused: 58 with shadow casting off, 8 MultiMesh batches, 3 windsock parts, 1 blended surface. Collection took 93 ms on the test host, once.

Sphere radii under Automatic: 2.7 m, 24.0 m and 1.0 m. The 24 m sphere is the barrier, one long chunk 4.5 m in front of the pilot.

## Checks

- Game capture with `--rt=aircraft_shadows --rt_world=on`: controller active, 3 objects owned, 3 cues hidden, no error.
- A view of the pavilion is pixel-identical with the world on and off under Automatic, as designed: the pavilion is exclusive.
- Flight cost, three interleaved rounds: frame p50 3.20 ms with the static world against 3.03 ms with the aircraft alone; 3.25 ms with four ambient rays as well. [Table](../VQ-RT-E3/README.md#paired-runs).
- Headless: `test_rt_static` 129 checks after the review fixes, with the shadow-ownership and projected-shadow regressions unchanged.

## Independent review

A Good Enemy helper read the first version. Its required fixes were made the same day and pass headless. One capture with the fixed code on the GPU: controller active, 3 objects owned, 3 cues hidden, nothing dropped, no error.

| Finding | Action |
| --- | --- |
| An object hidden, moved or freed after loading kept its traced shadow and lost its own. | The whole static world is dropped for the rest of the flight on any such change, and everything is restored. |
| Freed field nodes in typed lists could raise errors on flight exit. | Untyped lists with validity checks. |
| Spheres that do not fit were dropped silently, leaving objects with no shadow. | The static world is refused unless every chunk is inside a sphere. |
| Two sequences gave a double shadow for longer than the hand-over. | The controller follows what the field policy has applied, not what was requested. |
| The triangle cap dropped objects by distance from the world origin. | Distance from the pilot, and a 120 m reach. |
| Large merged spheres make much of the near ground trace. | Sphere choice now minimises total area. The barrier's sphere is unchanged. |

## Open

- A capture under the Native technique with the pavilion.
- At night the barrier and the pilot station already shadow the field floods and the pilot-station lamp: [night captures](../../night-flight-lighting/night-light-audit-2026-12-11.md#first-captures-same-day). The traced lamp light shows grain on the station's thin rails beside the lamp; an angular limit on the lamp disc did not remove it.
- The barrier's 24 m sphere: split the chunk or use per-part spheres, then measure again.
- The whole field returns to the shadow maps whenever the aircraft is hidden.
- People, parked vehicles and parked aircraft are MultiMesh batches and stay untraced.
- Lamps and ambient occlusion from the static world are untested. Memory is unmeasured.
- Low sun, other fields, magnifier and lake views.
