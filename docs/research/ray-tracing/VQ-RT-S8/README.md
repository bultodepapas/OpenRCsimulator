# VQ-RT-S8: ray tracing across the day — 13 December 2026

[Plan](../../../plans/optional-ray-tracing.md#63-engine-lane-and-integrated-shadows) · [S7, the Full mode](../VQ-RT-S7/README.md)

**Question (owner, 13 December 2026):** how does the ray-traced lighting behave at sunrise, in the morning, at golden hour and at sunset, and how can it be used better at those hours?

**Result:** Full is better than the official engine at every hour from sunrise to sunset: it is active through the whole day and suspended at blue hour, when the sun casts no native shadow. The largest gains are in the morning and afternoon (roof shade on porches and shelters, people and benches grounded), and at sunset, where the official engine's shadow maps end at 300 m and leave lit ground that the long traced shadows cover. At golden hour every ground shadow is faint in both engines. The cause is not the trace but the ground's flat Lambert response to a 6° sun, which the grass plan owns; see [the proposal](#proposal-for-the-grass-plan-grazing-sun-canopy-response).

## Runs

Windows, RTX 3090, driver 621.40, 1920×1080, 4× MSAA. Official Godot `4.8.beta2` `cafc17a19` against the lane with patches 0001–0011 and 0013–0018, default route (Full High). Time of day from the field world's presets: `sunrise` 1°, `morning` 25°, `noon`, `afternoon` 35°, `golden_hour` 6°, `sunset` 0.5° sun elevation.

| Run | Content | Steps |
| --- | --- | --- |
| 16 | Six hours × four views (close-up, clubhouse, shelter from 30 m, grove from 40 m), official against Full; golden-hour flight cost | 56, all passed |
| 17 | Vegetation reach 300 m against 700 m at four hours, plus a pilot view and a chase view; golden-hour cost of both reaches | 46, all passed |

## What the trace does at each hour

![Official engine left, Full right: sunrise, morning and golden hour at the clubhouse, sunset over the grove](day-cycle-official-vs-full-2026-12-13.jpg)

Rows: sunrise and golden hour brightened 1.6× and 1.4× for print; the sunset row 1.6×.

| Hour | Pixels changed (clubhouse view) | What changes |
| --- | ---: | --- |
| Sunrise, 1° | 2.3 % | Little: the low pink light skims every surface and the shadows run away from the camera |
| Morning, 25° | 7.3 % | The porch roof shades the porch, the clubhouse wall and the pavilion floor; benches and people cast shadows |
| Noon | 5.4 % | As in the S7 review |
| Afternoon, 35° | 6.1 % | As in the morning, mirrored |
| Golden hour, 6° | 4.7 % | The veranda posts stripe the wall; ground shadows are faint (below) |
| Sunset, 0.5° | 2.9 % | Over the grove the official engine lights the ground orange beyond its 300 m shadow-map range; the traced shadows of the hedge and trees cover it |

The aircraft close-up changes 1 to 5 % at every hour: crisp gear and self-shadow; at golden hour and sunset the aircraft's own ground shadow is faint in both engines.

## Vegetation reach at low sun

The default vegetation reach is 300 m, so the grove 300 to 600 m from the pilot casts no traced shadow. At low sun its shadows would be the longest in the scene, so run 17 compared 700 m:

| Hour | Pixels changed by more than 8 levels, 700 m against 300 m |
| --- | ---: |
| Sunrise | 0.00 % |
| Morning | 0.60 % |
| Afternoon | 0.47 % |
| Golden hour | 0.00 % (42,360 pixels change by more than 3 levels: long, faint bands behind the grove) |

| Golden-hour flight, frame p50 | ms | Over Off |
| --- | ---: | ---: |
| Lane, `--rt=off` | 1.59 | |
| Full High, 300 m | 2.07 | +0.48 |
| Full High, 700 m | 2.49 | +0.90 |

**Decision:** keep 300 m at every hour. At low sun the far trees' shadows are there but too faint to see, and they would nearly double the cost. Full costs more at golden hour than at noon (+0.48 against +0.34 ms) because the sun rays run nearly level across the field and enter more casters' bounds.

## Proposal for the grass plan: grazing-sun canopy response

The ground shader lights grass as a flat Lambert surface: the sun's direct term is `max(dot(N, L), 0) / π`, which at 6° is 10 % of the overhead value. Ambient sky light dominates, and every shadow on grass, traced or from the shadow map, loses its contrast at golden hour and sunrise. Real grass is a canopy of near-vertical blades whose sides take a grazing sun almost head-on, which is why long evening shadows read so clearly on a field. A canopy term that adds the blades' share at low sun and fades out above about 25° would leave the calibrated daytime unchanged and make low-sun shadows visible in both renderers. The [grass plan](../../../plans/grass-quality.md#conditional-research-queue) requires a matte-first comparison before any change to the grass-lighting model, so this is recorded there as a conditional step, not implemented here.

## Sky occlusion reach

At low sun and under overcast the sky light carries the scene, and the traced ambient rays looked only 1.5 m for an occluder. A porch or shelter roof 2.5 to 3 m up therefore did not block the sky, and the floor under it was nearly as bright as the open lawn.

| Run | Content | Steps |
| --- | --- | --- |
| 18 | Clubhouse, shelter and close-up at golden hour, noon and overcast; reach 1.5, 3 and 5 m against the official engine | 34 of 49; stopped by the runner's VRAM guard when another program took the GPU |
| 19 | The rest: overcast shelter and the golden-hour cost of each reach | 17, all passed |
| 20 | The new default without arguments | 5 of 21; stopped by the same guard (Blender rendering on the desktop, GPU at 98 %); the cost rows were not run |

![Clubhouse porch at noon and at golden hour: 1.5 m left, 5 m right](sky-occlusion-reach-2026-12-13.jpg)

| View | Pixels changed against 1.5 m: 3 m | 5 m |
| --- | ---: | ---: |
| Clubhouse, noon | 0.59 % | 5.50 % |
| Clubhouse, golden hour | 0.23 % | 4.35 % |
| Clubhouse, overcast | 0.05 % | 1.96 % |
| Shelter, golden hour / noon / overcast | 0.06 / 0.12 / — % | 1.05 / 1.33 / 1.00 % |
| Aircraft close-up, every sky | 0.00 % | 0.00–0.02 % |

| Golden-hour flight (run 19), frame p50 | ms | Over Off |
| --- | ---: | ---: |
| Lane, `--rt=off` | 1.61 | |
| Full High, 1.5 m | 2.05 | +0.45 |
| Full High, 3 m | 2.10 | +0.50 |
| Full High, 5 m | 2.18 | +0.57 |

The p95 rises more (2.68 to 3.25 ms at 5 m), but one of the two 5 m rounds had a p95 of 3.99 against 2.51 in the other, so it is not resolved.

**Decision:** the reach is part of the Full profile: High 5 m, Medium 3 m, Low 1.5 m (`FULL_PROFILE.ambient_range_m` in [`settings.gd`](../../../../app/render/ray_tracing/settings.gd); `--rt_ambient_range=<m>` overrides it). At 5 m the porch and the shelter floor read as covered space in every light, and the aircraft does not change. Even 5 m under-darkens: with the linear falloff a roof 2.7 m up weighs 0.46 per hit, where a real porch sees about half the sky. Run 20 confirmed that the default request applies 5 m (`engine_status.ambient_range` 5.0).

## Canopy response adopted (2026-12-13)

The owner reported that the main flightline barrier cast no shadow with ray tracing. The barrier is traced: it is admitted as a shared static caster, the engine confirms its surfaces, and its projected cue is hidden. By day its traced shadow shows (run 37 on Uranio). At golden hour (sun 6° up) the ray-traced frame showed nothing to the eye. The `--rt=off` frame drew the cue's long rail shadows at its fixed 40 % darkening. A contrast stretch of the traced frame found the same bands, but barely, for the flat-Lambert cause [above](#proposal-for-the-grass-plan-grazing-sun-canopy-response).

The proposal is now implemented at the owner's request: [`grass_canopy.gdshaderinc`](../../../../app/render/grass_canopy.gdshaderinc) raises a lawn's direct-sun factor to at least `0.5 × grass_canopy` (default 0.9, so 0.45). That floor fades to zero as the sun reaches the horizon. It is used by `ground.gdshader` (lawn only; the soil of the RC dirt track stays Lambert) and `near_grass.gdshader`, for directional lights only. Above about 27° of sun elevation nothing changes.

Matte-first comparison, RTX 3090, ray-tracing lane, 1920×1080. Runs 39 (canopy) and 40 (previous shaders) used the same views and instants, each with ray tracing on and off. Run 38 compared golden hour, day and night against run 37.

| View | Ground level, before → after | Note |
|---|---|---|
| Day (sun 45°) | mean pixel difference 0.2 | unchanged |
| Night, floods only | 52.4 → 52.3 (red) | unchanged; the floods' traced barrier shadow is unaffected |
| Dawn, sun at the horizon | unchanged, both renderers | the floor has faded out |
| Sunset | +9 % (Full), +10 % (off) | slightly warmer lawn |
| Golden hour, looking into the sun | +19 % (Full), +26 % (off) | the barrier's traced shadows stream toward the camera across the lit grass |
| Golden hour, barrier from the pilot | +25 % (off) | the traced rail and post shadows read clearly |

![Golden hour: the barrier from the pilot with ray tracing, before (no visible shadow) and after; below, looking into the sun before and after](barrier-low-sun-canopy-2026-12-13.jpg)

Checks: both shaders load; `test_field_surfaces` 29, `test_ground_terrain` 21, `test_time_of_day_render` 239, `test_time_of_day_render_update` 94, `test_rt_engine_scene` 275, `test_frame_samples` 182, `test_lake_world` and `test_visual_evidence` 97 pass. The floor value is an estimate (Ross-Nilson G = 0.5 for a spherical leaf distribution, scaled by 0.9). Not checked: back-lit translucency, a real lawn's measured low-sun reflectance, and the owner's look in flight.

## Findings for other plans

- **Grass at low sun:** [proposal above](#proposal-for-the-grass-plan-grazing-sun-canopy-response), [adopted on 2026-12-13](#canopy-response-adopted-2026-12-13) and recorded in the [grass plan](../../../plans/grass-quality.md#conditional-research-queue).
- **Overcast still casts a firm sun shadow** in both renderers: recorded in the [sky plan](../../../plans/sky-clouds-weather.md#remaining-work-and-acceptance).

## Not shown

- The new 5 m default's flight cost on a free GPU (run 19 measured the same setting through the argument), and the Full levels on the RTX 3060 Ti.
- Moving Evening (golden hour at ×20) and the moonrise preset.
