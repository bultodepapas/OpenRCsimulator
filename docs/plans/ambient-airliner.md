# Distant airliner over the Club field

**SC-JET** · Owner: [Scenery and field life](../SCENERY-PLAN.md) · Related: [balloon](ambient-balloon.md) · [night lighting](ambient-night-lighting.md#n3--a-cruise-pass-after-sunset) · [Blackbird](ambient-flyby.md)

A distant twinjet, sometimes with a contrail, can cross the clear sky. The native schedule, body, contrail and lamps are implemented as a **developer study**. No normal flight shows them. Cloud occlusion, moving-camera readability, checkpoint context and device cost must pass before players see the airliner.

It has no label, sound, collision, wake or simulated flight model.

## What exists

The schedule, routes, ice geometry and lamps live in [ambient_passes.hpp](../../research/native-kernel/src/ambient_passes.hpp). The meshes and shaders are in [passes.gd](../../app/scenery/ambient/passes.gd), hosted by [ambient_sky.gd](../../app/scenery/ambient_sky.gd).

| `--ambient-study=` | Result |
| --- | --- |
| `traffic` | The seeded timetable. `--ambient-seed=N` selects it |
| `jet-east`, `jet-west` | One forced pass, 24 km north |
| `ice` | A forced southbound pass, 5 km to the side, for testing old ice behind the camera |
| `combined` | Traffic with the balloon and habitat studies |

The study needs the stock Club scene, the native backend, the **Clear** sky preset and a Mobile or Forward+ renderer. Release templates refuse it. [Launch command and measured pixels](../research/scenery-implementation/SC-SKY-01/README.md)

Current limits:

- Any sky preset other than Clear hides the airliner.
- Traffic stops after a checkpoint restore, because the checkpoint does not store the original wind and schedule.
- Upper wind comes from the sky's *aloft* setting and is frozen at the start. Other cloud-motion modes use zero.

## 1. View and depth contract

- Keep real angular scale. The reference aircraft is 37.57 × 34.1 m at 231.5 m/s and 10,668 m. At 1080p and 50° it is about 3.12 px long at 9 km to the side and 1.66 px at 24 km. The trail carries the motion at normal zoom.
- The [camera far plane](../../app/spec.gd) is 21 km, but some passes lie beyond it. Cap **forward depth** at 20,500 m, along the original view ray. Do not cap radial distance: that bent the ribbon's depth by up to 2,340 m.
- Split a ribbon that crosses the cap in its original coordinates, and scale only the far part. Interpolate `(k × age, k)` and divide afterwards.
- Test depth, never write it. Geometry beyond the cap can sort wrongly, so reject unverified sight lines.
- Cull body and trail separately. Old ice stays visible after the aircraft leaves the frame.
- Integrate subpixel coverage once. No minimum sprite size.

## 2. Give every flight its own timetable

| Item | Rule |
| --- | --- |
| Closest approach | One per 600 s slot, at second 120–240 of the slot. Centers are 8–12 minutes apart |
| Presence | The body is visible for ±180 s and fades over the last 30 s. The slot reserves −180 to +270 s for old ice |
| Offset | 22–29 km for 70% of passes, otherwise 5–13 km, on either side, at any heading |
| Condensation | 40% none, 20% short, 25% broken, 15% continuous. These are artistic weights |
| Randomness | Choices are keyed by seed, slot and purpose. Frame rate, camera and other random streams have no effect |

A pass is never aimed at the pilot, repeated or delayed to get into frame. If playtests feel empty, adjust the offsets before adding aircraft.

The [Blackbird](ambient-flyby.md#s2--schedule-a-genuinely-rare-encounter) may use the traffic body slot only in a verified gap, after the last possible ice.

**Wind.** `W = −speed × (cos from, sin from)` in north and east, up to 50 m/s. The nose points along the air track. Each parcel already drifts with `W`; never add another offset. The ground-level [RC wind field](../../app/physics/wind_spatial_config.gd) and its humidity cannot set cruise conditions.

**Restore.** Exact visual seeking needs a separate, versioned context with the original wind, key, clock origin and flight identity. Until it exists, suppress traffic. A bad context must never block a flight. Leave the aircraft checkpoint and flight logs unchanged.

## 3. Trail and cloud rules

- A trail lives 0, 12 or 90 s. It starts 7 m wide and grows 0.58 m/s. The 90 s limit controls clutter; real trails can last much longer.
- Evaluate the trail's opacity per fragment. A broken trail has one dry gap.
- High ice can keep warm light after the field is dark, and may show faint grey under a bright Moon. It fades out under a dark sky.
- For cloudy skies (step 2a), multiply by the transmittance of every deck below the aircraft and match the [sky shader](../../app/render/sky.gdshader) on the same sight line. Exclude higher decks. Suppress unsupported cloud stacks and [storm banks](../../app/render/weather/storm_bank.gd).
- One dense deck still transmits 2%. Test an artistic cutoff `T × smoothstep(0.025, 0.08, T)`.

## 4. Integration rules

- Follow the shared [native boundary](../SCENERY-PLAN.md#native-boundary), [time and history](../SCENERY-PLAN.md#time-and-history) and [draw allocation](../SCENERY-PLAN.md#draw-allocation).
- Time comes from accepted ticks, never frame time or the wrapped shader clock.
- Body and trail have separate visibility and cost. If their shared packet fails, hide both.
- The primary-view layer must stay out of the lake, probe, magnifier, GI, shadow and ray-tracing passes. [N5](ambient-night-lighting.md#n5--prove-isolation-in-raster-and-ray-tracing)

## 5. Steps and acceptance

The study implements the code for the starred phases. No phase is closed: each still needs the evidence below.

| Phase | Evidence required |
| --- | --- |
| SC-JET 0 · Offline * | Supplied: [numerical study](../research/scenery-investigations/SC-JET-00/README.md) |
| SC-JET-1a · Body * | Under 0.25 px center error against the double-precision reference, at 1080p, 4K and 720p, 50° and 6°. Ridge occlusion and smooth pans with the RC aircraft in view |
| SC-JET-1b · Trail * | All profiles, both directions, ±50 m/s wind, an offscreen body, a crossing behind the camera and end-on views. Correct depth and no seam pinholes. With the `ice` pass at t = 0.75 s, the 90 s edge lies 20,661.375 m ahead and must be clipped at the cap |
| 2a · Atmosphere | Not implemented. No cloud, broken, opaque, high deck, sunset and paused edits. Zero contribution at T ≤ 0.025 |
| 2b · Session | 30/60/144 Hz, pause, seek across 600 and 1,024 s, replay, restore and teardown. Physics, controls, logs and other seeds unchanged |
| 2c · Night * | Lamp sectors, double-pulse energy, reduced flashes, star order and high-ice light at 1°, 6°, 50° and 120° |
| 3 · Cost and release | Off, body, body and trail, balloon, and combined. Pilots identify RC bank and heading against the brightest crossing |

**Proposed limits:** no draw when idle or culled, one for the body and one for ice, ≤0.02 ms CPU and ≤0.05 ms GPU p95 when active, ≤0.5 MiB extra resident memory and no recurring allocation. Measure at least five paired runs on Windows RTX 3090, Apple M1 and Linux integrated graphics. If over budget, drop the ice first, then the feature. Keep Compatibility off.

## Evidence and sources

[Calculations and sources](../research/scenery-investigations/SC-JET-00/README.md) · [Edge tests and joint review](../research/scenery-investigations/SC-SKY-00/README.md) · [Implementation captures](../research/scenery-implementation/SC-SKY-01/README.md#raster-controls) · [Packet test](../../app/tests/test_ambient_passes.gd) · [Offline study](../../research/scenery/airliner/Airliner-Study.html) · [C++ reference](../../research/scenery/airliner/AirlinerLab.cpp) · [Night camera sweep](../research/scenery-investigations/SC-SKY-NIGHT/README.md#reproduce-the-math)
