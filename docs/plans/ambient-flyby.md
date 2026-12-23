# Blackbird crossing above the Club

**SC-FLYBY** · Owner: [Scenery and field life](../SCENERY-PLAN.md) · [Delivery order](../SCENERY-PLAN.md#delivery-order)

A black research aircraft can cross the Club once in a rare flight, followed by a delayed double thump. The visual pass, its lottery and its pressure cue are implemented in normal flights. Traffic gaps, the pilot readability review, recorded audio checks and per-device sign-off are still open.

It is a surprise. Keep it out of menus, the handbook, achievements and notifications. Nothing points the camera at it, and a player may miss it.

## What exists

| Item | Current behavior |
| --- | --- |
| Chance | One roll per launch at 1%, on a private random generator. No saved timer |
| Eligibility | Interactive or quick flight, stock Club, native airplane backend, still air, no wind aloft, Classic or Clear sky, sun above 3°, pilot view, with or without the RC car circuit. Captures, traces, scripted flights, approach practice and Workshop trials are excluded |
| Weather note | The default Normal weather has gusts. Choose Calm to be eligible |
| Time | Closest point 14–44 s after launch on the accepted clock. The visible segment lasts 3.2 s |
| Safety | The RC aircraft must have spent five continuous seconds above 10 m and inside the flat 800 m Club disk. A crash, reset, restore, moved listener or manual stepping discards the pass |
| Routes | Four profiles at any heading: level north, level south, climb and descent. 410 m/s, offset 250–370 m, midpoint 90–155 m high, bank up to 21° |
| Model | [17,224 triangles](../../app/data/scenery/blackbird/detailed.glb) in one opaque draw at every scenery tier. Limit: 20,000 triangles |
| Sound | One pressure cue at the listener's computed arrival time, on the Environment bus. It also plays for a pass outside the view |

Code: [ambient_sky.gd](../../app/scenery/ambient_sky.gd) (lottery and lifecycle) · [ambient_passes.hpp](../../research/native-kernel/src/ambient_passes.hpp) (routes and arrival) · [blackbird_witness.gd](../../app/scenery/ambient/blackbird_witness.gd) (corridor and listener) · [passes.gd](../../app/scenery/ambient/passes.gd) (mesh and voice)

### See it on demand

```sh
"$(app/get-godot.sh)" --path app --resolution 1920x1080 res://main.tscn -- \
  --aircraft=jensen-das-ugly-stik-60 --physics-backend=native --start=runway \
  --weather=calm --sky=clear --time_of_day=noon --ambient-study=blackbird \
  --view=pilot --look_az=0 --look_el=1.203 --look_alt=1.7
```

The study puts the midpoint at 12 s and prints the seed. `--ambient-seed=N` repeats it. Seed 1 is the reference route, 380 m north at 115 m. Seeds below 1,073,741,824 stay level. 1073741869 climbs, 2147483769 descends and 3221225481 passes behind the pilot.

The [flight check](../../app/tests/check_blackbird_flight.gd) accepts `--ambient-seed=N`, `--random-route`, `--track-stik`, `--miss-crossing` and `--automatic`. Run it with `--fixed-fps 30`.

Rebuild the model with Blender 5.2.2: `blender -b --factory-startup --python-exit-code 1 -P tools/scenery/blackbird/build.py`.

## Open work

| Step | Remaining |
| --- | --- |
| S0 · Shot | Pilot trial: recognize the aircraft at normal speed, then compare wing-low calls and reacquisition time for the Stik with and without the pass |
| S1 · Silhouette | Check 720p, 4K and Retina, 1°–120° lenses, 4∶3 to 32∶9, wing and ridge occlusion, and ghosting under temporal reconstruction |
| S2 · Schedule | Fit the [airliner timetable](ambient-airliner.md#2-give-every-flight-its-own-timetable) and other short events when they reach normal flights |
| S3 · Sound | Listen on laptop speakers and headphones with a running glow engine and a quiet glider. Record a real onset and output latency |
| S4 · Cost | In-flight CPU, GPU and memory targets on each device; ray-traced lanes |
| S5 · Sign-off | Windows RTX 3090, Apple Silicon at native pixels and Linux integrated graphics, each reviewed separately |

Gusts, moving listeners, night passes and other fields each need their own evidence.

## S1 · Visual rules

- Use the real [SR-71 proportions](https://www.nasa.gov/wp-content/uploads/2021/09/495839main_FS-030_SR-71.pdf#page=4): 32.73 m long, 16.94 m span. Mesh and paint are original artwork, with no insignia.
- No afterburner, trail, shock cone, flash, camera shake or sound before arrival.
- The whole segment and its 19 m hull must clear the obstacle survey and stay over the flat field disk.
- Reject a visible spawn, a near pass that feels like a tunnel, or an overlap that hides the RC aircraft.

## S2 · Schedule a genuinely rare encounter

A missed pass never repeats in the same launch. The pilot's gaze never selects the route. The balloon keeps its own clock, seed and draw; the visitor uses one spare draw.

When the airliner timetable reaches normal flights, share its body slot and request no ice. For passenger centers `A` and `B`, choose one whole second in this interval. It leaves 12 s of ownership and 2 s of guard on each side.

```text
lo = max(A + 270 + 14, ceil(current_traffic_time + 14))
hi = B − 180 − 14
```

The tightest gap (240 and 720 s) leaves 524–526. Never infer a gap from a culled aircraft. Never delay or erase ordinary traffic. If the [N4 night event](ambient-night-lighting.md) wins a conflict, drop the visitor and its sound. An unknown draw allowance blocks an automatic pass.

## S3 · Let the pressure wave arrive

For a straight line in still air, `d` is the listener's perpendicular distance, `v` the speed, `c` the local sound speed and `k = sqrt((v/c)² − 1)`.

```text
emission relative to listener passage = −d / (v × k)
arrival relative to listener passage  =  d × k / v
```

- Require `v > c > 0`. Clamp the emission time to the segment ends, then add travel time. The delay is about 0.44–0.66 s on level routes at 288.15 K. Never program a fixed gap or use `d/c` from the closest point.
- The [engine sound solver](../../app/audio/soundscape_model.gd) assumes subsonic motion. Leave it alone.
- Require 60 continuous accepted ticks with a fixed listener. A camera cut, moved listener or gap over 12 ticks cancels the cue.
- Deliver once, on the first interval that contains the deadline. Pausing during playback stops the clip for good.
- Use the Environment bus and its current gain. Never fall back to Master or change its limiter. Fail silent.

## S4 · Keep the cost bounded

Outside the 3.2 s window the study skips camera, listener and native presentation work. Compatibility prepares the mesh during loading; this cut the first appearance from 651 to 33 ms on one test host. [First-draw evidence](../research/scenery-investigations/SC-FLYBY-00/uranio-entry.md#first-draw-preparation) · [Mesh comparison](../research/scenery-investigations/SC-FLYBY-00/primis-mesh.md) · [Low-tier targets](../research/scenery-investigations/SC-FLYBY-00/primis-low.md)

Proposed limits at 1080p: no idle draw, one when visible, ≤0.02 ms CPU p95, ≤0.05 ms GPU p95 and ≤0.5 MiB of combined new memory. Report the mixer separately. No shadow, reflection, magnifier, GI or ray-tracing contribution. [N5](ambient-night-lighting.md#n5--prove-isolation-in-raster-and-ray-tracing)

## S5 · Order of delivery and sign-off

1. Pilot review of the visual pass (S0, S1).
2. Schedule tests with the tightest airliner gaps, zero spare draws and a simultaneous short event (S2).
3. Audio: one onset, none early, none after a menu, and unchanged RC cues. Record the dry voice, the bus and the post-limiter peak with the [audio tools](../../tools/audio/README.md) (S3).
4. Combined runs at 30, 60 and 144 Hz with identical flight rows on and off (S4).
5. Per-device approval. A failed route withdraws its pass and cue. Audio failure stays silent.

## Evidence

[C++ checks, sources and original S0 geometry](../research/scenery-investigations/SC-FLYBY-00/README.md) · [Model views](../research/scenery-investigations/SC-FLYBY-00/blackbird-models.jpg) · [Storyboard with sound](../../research/scenery/flyby/Blackbird.mp4) · [Interactive study](../../research/scenery/flyby/Flyby-Study.html) · [NASA flight photograph](https://www.nasa.gov/image-article/sr-71-blackbird-13/) · [USAF museum](https://www.nationalmuseum.af.mil/Visit/Museum-Exhibits/Fact-Sheets/Display/Article/198054/lockheed-sr-71a/)

The storyboard, movie and study show the first S0 route (1,000 m north, 340 m high, 544 m/s), not the shipped one.
