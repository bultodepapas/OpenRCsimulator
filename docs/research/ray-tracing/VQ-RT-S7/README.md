# VQ-RT-S7: the Full mode, every tier traced, default on the ray-tracing lane — 12 December 2026

[Plan](../../../plans/optional-ray-tracing.md#63-engine-lane-and-integrated-shadows) · [Windows record](../VQ-RT-X1/README.md) · [S2/S3](../VQ-RT-S3/README.md)

**Result:** with every delivered tier traced at once (aircraft, static world, people, vegetation, ambient and specular occlusion, lamps), the lane engine's image is better than the official engine's in every daytime view reviewed, for 0.31 ms per frame at 1080p on an RTX 3090. The owner asked on 12 December 2026 for everything to be enabled by default in ray-tracing mode, as an experimental feature. The game now has a third ray-tracing value, Full, and it is the default request on the lane engine.

## The mode

| Value | Official engine | Lane engine |
| --- | --- | --- |
| `off` | Raster | Raster |
| `aircraft_shadows` | Composite (seam A2) | Integrated aircraft shadow, script-built scene |
| `full` | Composite, with the note that this build has no ray-tracing engine | Engine-built scene with static world, people, vegetation, lamps, ambient and specular rays |

- **Default request:** Off on the official engine, as before. Full on an engine that offers scene queries (`RenderingServer.openrc_rt_is_available`). A fresh profile, a profile without the keys and Restore defaults all follow the engine. A saved choice is kept on both.
- **Startup setting:** `app/project.godot` sets `rendering/openrc/ray_tracing/scene_queries=true`. The official engine ignores it; the lane no longer needs an `override.cfg`. Captures that need the lane without ray tracing write `scene_queries=false` to an override.
- **Quality profile** (`settings.gd` `FULL_PROFILE`):

  | Quality | Sun samples | Ambient rays | Specular rays | Vegetation reach |
  | --- | ---: | ---: | ---: | ---: |
  | Low | 4 | 2 | 1 | 150 m |
  | Medium | 8 | 4 | 1 | 300 m |
  | High | 16 | 4 | 1 | 300 m (700 m until run 12) |

- **Routes:** `--rt=off`, `--rt=aircraft_shadows` (the old developer defaults, so earlier evidence commands keep their meaning), `--rt=full [--rt_quality=…]`, `--rt=settings`. Without `--rt`, a menu flight follows the saved request and a direct launch follows the engine's default request through admission. A direct launch takes no crash latch, so a stopped capture cannot turn the next run into raster. Every `--rt_*` argument overrides one value of the profile.
- **Flight shell:** the Extra 300 electric's batched shell traces its shadow-only silhouettes through the engine scene (patch 0011 ownership); the script scene still refuses it.

## Review A: everything traced against the official engine

Windows, RTX 3090, driver 621.40, 1920×1080, 4× MSAA. Official Godot `4.8.beta2` `cafc17a19` against the lane with patches 0001–0011 and 0013–0017. Game tree of 12 December, 21:50 UTC. Traced side: `--rt=aircraft_shadows --rt_scene=engine --rt_world=on --rt_ambient=4 --rt_specular=1 --rt_vegetation=700`, the High profile before the Full mode existed. 50 steps, 48 passed; the two failures were a wrong aircraft id in the runner.

![Official engine left, everything traced right](official-vs-everything-traced-2026-12-12.jpg)

Rows, top to bottom: the Stik parked; the grove and hedge from 40 m up; the pilot station; the Stik under the overcast sky.

| View | Pixels changed | Judgement |
| --- | ---: | --- |
| Close-up, parked | 2.3 % | Better. Gear legs, wheel and wires cast; the shadow map's dithered self-shadow on the tailplane becomes solid; the fin's dark side reflects the fuselage |
| Pilot view, aircraft at 12 m | 0.9 % | Better. The in-field tree casts a ground shadow; the shadow map draws none at that distance |
| Grove and hedge, 40 m up | 3.7 % | Better. Every 3D tree casts a shadow on the grass; there were none |
| Pilot station | 0.9 % | Better. Every slat of the barrier casts a sharp shadow |
| Low sun, overcast | 4.3 %, 1.2 % | Better. The aircraft stays grounded in both; under overcast the ambient rays darken under the wing |
| Pavilion, car park, chase on the runway | 0.1–0.4 % | Unchanged under `auto`: these casters keep their projected cues (defect D1) |
| Night: clubhouse, pilot station, close-up, blue hour | 0–0.7 % | Pavilion view identical to the official engine (defect D2); landing beam shadowed by the airframe as before |

The lake renders correctly on the lane and black on the official engine in the same captures. That is the official capture taking its frame before the reflection renders, recorded before and not part of this step.

### Defects found and their repair

- **D1, buildings keep flat cues.** Under the default `auto` technique the pavilion, the pit shelters and the cells whose cue also draws people were EXCLUSIVE, traced only under Native. Repaired application-side: `trace_whole_field` in the Full mode traces each such cell together with its people batches and hides the cue only once the engine confirms every caster traced (`test_rt_whole_field` 50, `test_rt_static` 271). GPU capture owed.
- **D2, lamps chosen by distance to the aircraft only.** With the pilot looking at the clubhouse, the veranda lamps, campfire, shelter work lights and flag beacon were not traced. The list now also scores a lamp by its contribution to the camera's view within 120 m, and admits the shelter and beacon fixtures (`test_rt_lights` 146, `test_rt_light_priority` 75). Window spill is a painted mesh, not a light. GPU capture owed.
- **D3, occlusion grain on white surfaces.** The ambient and specular rays leave visible grain on the white fin in the close-up. Repaired by lane patch 0018 (run 13).

## Cost

Scripted flight, uncapped, 15 s with 3 s warm-up, frame p50/p95 in ms. Only the first two interleaved rounds at 1080p are usable: the game copy was replaced during the run, from the third 1080p round on, by the Full-mode tree, which changes what `aircraft_shadows` traces.

| State | p50 | p95 | Over off, p50 |
| --- | ---: | ---: | ---: |
| Off | 1.36 | 1.47 | |
| Everything, vegetation to 300 m | 1.67 | 2.04 | +0.31 |
| Everything, vegetation to 700 m | 1.94 | 2.44 | +0.59 |

The 4K rows of this run are void for the same reason. Run 12 repeats cost by quality on the Full mode.

## Run 12: the default route, the fleet and the repairs

Same host and engines; game tree of 22:39 UTC (`476f4f8ad`), with the Full mode, the shared start routine and the D1 and D2 repairs. The lane ran without an override, so `project.godot`'s startup setting took effect. 63 steps, all passed, no error lines.

| Check | Result |
| --- | --- |
| Lane, no ray-tracing argument | Full, ACTIVE, engine-built scene, 838 TLAS instances, no failed build; status route `default` |
| Lane with `--rt=off`, startup setting on and off | Byte-identical to the official engine without the mode (SHA-256 `75536e10…`) |
| Official engine with `--rt=full` | Falls back to the composite, ACTIVE |
| Fleet on the lane: Extra 300 electric, P-51, Corsair, Avanti, Twin Porter, Turbo Lumber, Moonrunner, Extra 300S | All ACTIVE, 732 to 910 TLAS instances, no failed build. The Extra 300 electric was refused before; its flight shell's 5 silhouettes (31,727 triangles) are now marked |
| Helicopter (X-Cell 60) through the shared routine | ACTIVE, 761 TLAS instances |
| Night views | SUSPENDED as designed (no native sun shadow at night); lamps traced: 12 in the clubhouse view, 7 over the pilot station |

![Buildings: official engine left, Full right](buildings-traced-d1-2026-12-12.jpg)

**D1 on the GPU.** The pavilion, the clubhouse porch and the pit shelter now cast their roofs' shade on the floors, tables and people beneath, and the shelter casts a long shadow band on the grass. Before, their floors stood in full sun under the roof. In these captures the projected cue behind the shelter still showed beside the traced shadow: the cues hide only after the engine confirms every caster of a source, and at one question per frame that took longer than the capture waited. Repaired after the run: for 240 frames after tracing starts or resumes, every source is asked once per frame (up to 16 sources), and captures wait for the hand-over (`cues_settled`). Headless: the hand-over settles within 40 frames (`test_rt_whole_field` 51).

![The clubhouse veranda at night, five times brighter: official engine left, Full right](night-veranda-traced-d2-2026-12-12.jpg)

**D2 on the GPU.** The veranda lamps are traced while the pilot looks at the clubhouse: the posts throw shadow wedges on the wall, the railing stripes the porch floor and the window sills shade the wall below them. The pavilion's tables shadow its work light.

![Extra 300 electric parked: official engine left, Full right](extra-flight-shell-traced-2026-12-12.jpg)

The Extra 300 electric's traced shadow keeps the rudder, the fin outline, the tailplane and the gear legs sharp, where the shadow map's edges are dithered.

### Cost by quality

Scripted flight, uncapped, 15 s with a 3 s warm-up, a discarded warm-up round and two interleaved rounds; frame p50 and p95 in ms.

| State | 1080p p50 | p95 | Over Off | 4K full screen p50 | p95 | Over Off |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Lane, `--rt=off` | 1.39 | 1.54 | | 3.29 | 4.02 | |
| Full, High (vegetation to 700 m) | 2.01 | 2.53 | +0.61 | 4.22 | 5.85 | +0.93 |
| Full, Medium (300 m) | 1.61 | 1.93 | +0.22 | 3.90 | 4.90 | +0.61 |
| Full, Low (150 m) | 1.57 | 1.82 | +0.17 | 3.77 | 4.58 | +0.48 |

**Decision:** High keeps the 300 m vegetation reach of the M1 decision. The front trees 300 to 600 m away cost 0.28 ms at 1080p in run 11 for ground shadows too far from the pilot to read, and the High profile was the only place that brought them back. `--rt_vegetation=700` keeps them available for measurements. All three levels sit inside the plan's 1.5 ms budget for tiers 1 and 2 at 1080p on this card. The reference card for the budgets is the RTX 3060 Ti: M1 measured +0.65 ms there for the aircraft, the static world and the hedge, without ambient and specular rays; the Full levels still need their own series on that card.

## Run 13: patch 0018 and the repairs

Same host; lane with patches 0001–0011, 0013–0018 (`0018` built on the workstation with MinGW), the 0017 build kept beside it; game working tree of 13 December with the High reach at 300 m, the cue burst and `OPENRC_RT_CAPTURE`. 46 steps, all passed, no error lines in any game run.

| Check | Result |
| --- | --- |
| Patch 0018's shader | Compiles; no shader error in any lane run |
| Known-answer fixture on the 0018 build | 90 passed, 0 failed |
| `--rt=off` on the 0018 build | Byte-identical to the official engine (`75536e10…`) |
| Full close-up with sharing off (`--rt_debug_flags=2`) | Byte-identical to the 0017 build (`54188e9c…`): the patch changes nothing when disabled |
| Field cues | All 8 static cues and both people cues handed over before the frame was saved |
| Ground vehicle (MT8), quad, airship through the shared routine | ACTIVE on the lane, captured with `OPENRC_RT_CAPTURE` |

![The fin without and with patch 0018](fin-grain-patch-0018-2026-12-13.jpg)

**D3 repaired.** With the rays shared across each pixel quad the white fin's speckle is mostly gone, at the same ray count, and the fin's reflection on the tailplane is smoother.

![MT8 and the view from the blimp: official engine left, Full right](families-car-blimp-2026-12-13.jpg)

The blimp's view gains the shelter's roof shadow and the fence's shadow; the truck's shadow is crisper and its wheel arches darker. **D4:** the truck's glossy gold hubs were mottled with dark blotches on the traced side; repaired in runs 14 and 15 below.

| State, frame p50 in ms | 1080p | Over Off | 4K full screen | Over Off |
| --- | ---: | ---: | ---: | ---: |
| Lane, `--rt=off` | 1.393 | | 3.326 | |
| Full High (300 m), 0018 | 1.734 | +0.340 | 3.988 | +0.662 |
| The same, sharing off | 1.738 | +0.345 | 3.991 | +0.665 |
| The same on the 0017 build | 1.719 | +0.326 | 3.982 | +0.655 |

Full High now costs about half what it did with the 700 m reach in run 12 (+0.61 ms at 1080p), and patch 0018 costs nothing measurable.

## Runs 14 and 15: the mottled hubs (D4)

Run 14 split the MT8 capture by term (6 steps, all passed): with the specular rays off the hubs are clean; with the ambient rays off they stay mottled; without quad sharing they are noisier still. The hubs are `MT8_Rim_Bronze`, roughness 0.28 and fully metallic, which took about 89 % of the traced specular term under the 0.35 cut-off, with a reflection cone too wide for one ray per pixel.

**Repair:** the controller's `specular_max_roughness` is 0.25, so the term fades out between roughness 0.19 and 0.25. Glass (0.08), chrome (0.10) and the aircraft's glossy film (0.20, about 90 % strength) keep the traced reflection, whose narrow cone few rays estimate well; rougher surfaces keep the engine's own reflection.

![Hubs and fin: official engine, before and after the repair](specular-cutoff-d4-2026-12-13.jpg)

Run 15 (4 steps, all passed). Top row: the MT8's hub on the official engine, in Full before the repair, and after it. Bottom row: the Stik's fin on the official engine, in Full with patch 0018, and after the repair. The hubs are clean gold with a soft ambient darkening, and the fin has no speckle left while its traced shadow and self-shadow stay crisp.

## Not shown yet

- The Full levels on the RTX 3060 Ti reference card: Uranio's GPU was held by another session's lock all night.
- A quad view with the quad in frame (its capture is from the pad camera) and night views of the vehicle families.
- Pilot judgement in a real flight, and the antialiasing matrix.
