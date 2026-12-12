# A distant passenger jet over the Club field

**SC-JET · Proposed C++ scenery feature · Opt-in prototype**

[Scenery](../SCENERY-PLAN.md) · [Companion balloon plan](ambient-balloon.md) · [Measurements, commands and sources](../research/scenery-investigations/SC-JET-00/README.md) · [Offline visual study](../../research/scenery/airliner/Airliner-Study.html)

Imagine looking up after a low pass. A bright speck is moving above the hills. A thin white line begins a short distance behind it, breaks in a patch of dry air and resumes. The older line spreads and drifts while the jet continues straight. Through a narrow lens you can make out swept wings and a dark tail. On another flight you see only the aircraft.

**Start with one daylight twinjet, one straight route at a time, and at most two draws in the main view.** Preserve real angular scale. The RC aircraft remains the visual priority. No labels, audio, flashing beacon, control target, collision, aerodynamic wake, scoring, traffic network or simulated passenger aircraft. Run independently of SC-BAL. Both features can share field lifecycle, visibility policy and measurement tools.

For a quick review download the HTML study and open it locally. Select **Distant**, **Broken trail** and **12 m/s south**. Scrub from 0 to +60 seconds, then switch directions. Compare **High** with **Fixed field**. The inspection lens can follow the jet or the ice emitted at +132 s. The game camera never follows it.

## 1. Lock the view before building the asset

The [camera spec](../../app/spec.gd) and [pilot projection](../../app/render/pilot_camera.gd) set a 21 km far plane, 50° vertical field and a 6° auto-zoom floor. Use an original generic twinjet with a white body, darker undersides, swept wings and a colored fin. Reference dimensions are 37.57 × 34.1 m, true airspeed 231.5 m/s. For the Club study choose 10,668 m above local datum. Revisit the altitude for elevated fields before enabling them.

| Eastbound in still air, eye 1.7 m, centered at closest approach | Elevation | Slant distance | Length × projected span at 50° | At 6° |
| --- | ---: | ---: | ---: | ---: |
| High, 9 km north | 49.84° | 13.96 km | 3.12 × 2.16 px | 27.74 × 19.24 px |
| Distant, 24 km north | 23.96° | 26.26 km | 1.66 × 0.61 px | 14.74 × 5.43 px |

These 1080p projections explain why the trail carries the motion at normal zoom. The fixed [pilot_north](../../app/scenery/postcards.gd) view has a different pitch. At cruise height, the **minimum forward depth anywhere in its frame is 21,893 m**. Every jet center that could enter that view would be clipped. Slant range alone cannot decide clipping.

Use a camera-relative spatial proxy. For each real point subtract the final eye in double precision, then multiply the relative vector by `k = min(1, 18000 / length(r))`. Preserve the true range, sight line and physical width for shading. Apply one common factor to the whole jet including its size. Build the ribbon edges at their true widths before compressing each vertex. Reject invalid or degenerate vectors. Clip segments crossing the near plane and keep visible sections when the source is behind the eye. Keep the pilot far plane unchanged.

- Recompute conservative bounds for the **drawn** proxy, including any shader expansion. A mesh left at its true center could be culled before the shader runs. Cull the jet and trail independently. Use a single-camera layer.
- Preserve perspective interpolation along the strip. Pass `(k * age, k)` as smooth varyings and divide in the fragment stage. Apply the same rule to other physical attributes. A deliberately extreme two-vertex test exaggerates the error to 13.5 s. The adjacent-station test in the lab measures the much smaller error at the 18 km transition.
- Keep depth testing and disable depth writes. The 18 km proxy sits inside the [19 km star shell](../../app/render/world/stars.gd), but can appear in front of terrain between its proxy and true depth. Verify ridge silhouettes against a reference depth capture. Exclude unverified fields, cameras and affected sight lines. Do not solve this by drawing over terrain.

## 2. Give every flight its own timetable

Use the [C++ lab](../../research/scenery/airliner/AirlinerLab.cpp) as an executable reference. Derive an independent scenery key from the stored flight seed and a version tag. Key each choice by slot and purpose with unsigned 64-bit arithmetic. Never consume the vehicle, weather, birds or balloon random streams. Camera movement and frame count have no influence on the route.

| Parameter | Initial policy |
| --- | --- |
| Closest approach | `c = 600*j + 120 + floor(121*U)` seconds, integer slot `j >= 0`, uniform `U` in [0,1). Centers are 8–12 minutes apart |
| Presence | Local time `t = clock - c`. Body opacity `B(t) = 1 - smoothstep(150,180,abs(t))`. Reserve [−180,+270) s including old ice. At least 30 s between reservations |
| Route | Uniform azimuth over 360°. Draw the sign of the offset independently. Select 22–29 km lateral distance 70% of the time and 5–13 km otherwise |
| Condensation | 40% clear, 20% short, 25% broken, 15% continuous. These are proposed artistic weights for testing |
| Start and seek | A flight may open with a crossing already in progress. Examine only the current 600 s bucket and the next. The previous one ends by its own second 510. Reconstruct the trail directly at the requested time |

A reservation does not guarantee a sighting. A player looking away can miss it. Avoid aiming at the pilot, circling, reversing at a boundary or rerolling to get into frame. If playtests feel empty, measure visible seconds and adjust the route distribution before adding aircraft.

### Upper wind and track

Use [validated sky settings](../../app/environment/sky_appearance_config.gd) from [Atmosphere.appearance_config](../../app/render/atmosphere.gd) and the sign convention of [CloudTransport](../../app/render/weather/cloud_transport.gd). In `aloft` mode, convert the meteorological direction from degrees to radians, then `W = -speed * (cos(from), sin(from), 0)`. Require finite horizontal wind up to 50 m/s. In `still`, `legacy` and `follow_wind`, start with zero upper wind. The [RC wind field](../../app/physics/wind_spatial_config.gd) caps its domain at 1,000 m AGL. Ground humidity and cloud cover cannot establish cruise condensation conditions.

Freeze the approved upper wind and traffic seed for the flight generation. Store them with the visual replay inputs. Sky appearance edits refresh masks and lighting immediately, including on pause. Apply edited upper wind at the next flight generation so a seek always reconstructs the same trail. If the original inputs are unavailable on restore, hide traffic for that restore.

In local north, east, up metres, use a ground course `u` and perpendicular `q`. Convert once to NED at the host boundary and from NED to render axes `(E,-D,-N)`.

```cpp
// Proposed double-precision core, with unit u and signed offset b.
const Vec3 q{u.e, -u.n, 0.0};
const double cross = dot(W, q);
const Vec3 ground = u * (dot(W, u) + std::sqrt(tas*tas - cross*cross));
const Vec3 air = ground - W;
const Vec3 X = q*b + up*height + ground*t;
const Vec3 Q = X - air*age;  // same as X(t - age) + W*age
```

Point the nose along `air`. In steady wind the trail stays straight while each parcel drifts. A 12 m/s wind blowing south moves 60-second-old ice 720 m south. Never add another wind offset to `Q`.

## 3. Sell the distance on a small budget

**Aircraft.** Use one filtered, view-dependent silhouette on a tight quad. Bake a small original atlas of underside, side and oblique aspects. Blend adjacent views in the same shader. At subpixel thickness, integrate a soft directional mark over the pixel footprint and attenuate by coverage. Blend into the detailed silhouette between 3 and 6 projected pixels, considering both span and length. Use the actual internal resolution, FOV and aspect. No minimum giant sprite, airline logos or additional light draws.

**Ice.** One preallocated strip with 49 paired stations, 98 vertices and 96 triangles. Reconstruct age and position in the vertex shader from a static mesh and compact pass constants. Use a stable camera-facing width axis, fall back to a projected wing axis near end-on views, and attenuate near-degenerate projections. A fresh 7 m trail projects to just 0.31 px in the distant fixture. Its triangles can miss every pixel center. After projection expand each edge by the half-pixel filter radius, preserving true width separately. In fragments integrate the feathered profile over the pixel footprint once. Test a slow subpixel pan with AA off. A second core may appear inside the same strip under zoom if captures resolve it. No particle pool or per-frame vertex uploads.

1. Skip the trail draw when clear or fully expired. Otherwise use life `L` of 12 or 90 s. For age `a`, evaluate source time `s = t - a`. A broken pass has gap center `g` uniform in [−30,+30] s and wetness `smoothstep(6,10,abs(s-g))`. Other wet passes use 1.
2. Multiply `B(s) * wetness * smoothstep(34.1/231.5,0.85,a) * (1-smoothstep(0.55*L,L,a))`. Evaluate in fragments. A 90 s strip spaces stations about 1.87 s apart, easily missing the onset. Old ice survives both a dry interval and aircraft exit.
3. Start with width `7 + 0.58*a` metres. Reduce peak opacity by `sqrt(7/width)` before the single coverage integration. Use pale daylight, warm low sun and a gradual dusk fade. The 90 s ceiling limits visual clutter. Real trails can persist much longer.

**Clouds.** Use an unshaded alpha-blended spatial material, one calibrated range extinction term and engine fog disabled on that material. Disable shadows and GI. Avoid an animated sky uniform and its radiance updates. [Stars](../../app/render/world/stars.gdshader) provide a masking precedent, though additive blending would wash out the fuselage.

Match the [sky shader](../../app/render/sky.gdshader) on the actual sight line. Multiply by foreground transmittance, the product of `1-alpha` over intervening decks. Cover the classic analytic and [cached field](../../app/render/cloud_shadow_map.gd), thin cirrus and up to eight [resolved layers](../../app/render/weather/sky_appearance.gd). Use matching seeds, offsets, horizon fades and shape rules. Exclude decks above the jet. Share existing uniforms and textures where possible. Evaluate only on covered fragments. Suppress the feature under unsupported cloud stacks or [storm banks](../../app/render/weather/storm_bank.gd) until occlusion and cost pass. Begin with clear sky only.

## 4. Integrate without changing flight physics

| Proposed owner | Contract |
| --- | --- |
| `research/native-kernel/src/nk_sky_traffic.hpp` | Pure C++ descriptor, schedule, trajectory, projection, bounds and quality selection. Cache descriptors. No work in vehicle substeps |
| `nk_sky_traffic_binding.cpp` in the same directory | Register `OpenRCNativeSkyTraffic : RefCounted` in the existing [extension profile](../../research/native-kernel/toolchain-lock.json). Expose bind, evaluate and invalidate. Rebuild and validate each native package |
| `app/scenery/sky_traffic/` | Small scene-thread bridge caches two instances, materials and uniforms. Pass a fixed-size validated stamp, camera and view packet across the binding. No flight decisions, scene searches or per-frame mesh creation |
| `app/tests/test_native_sky_traffic.gd` | Assert the actual native class, camera, timing, visibility, draws, teardown and feature-off invariants in the loaded build |

Use the [balloon generation rules](ambient-balloon.md) for reset, scene replacement and paused restore. Reject stale serials, invalid arrays and nonfinite inputs. Hide both instances on failure. Derive local seconds from accepted integer ticks at the configured rate, with the host's interpolation fraction only for presentation. Scripted frame captures use the same fixed visual clock as [main](../../app/main.gd). Never integrate render delta or use the [wrapped shader clock](../../app/render/shader_clock.gd) as the schedule.

Consume the change result from [World.update](../../app/render/world/world.gd) independently of star availability. Refresh resolved cloud inputs on change and rebind. Avoid duplicating the cloud snapshot per frame. Submit the final view **after** camera pose and crash-focus adjustments. While idle, keep only an integer deadline check with explicit seek/reset invalidation.

Reserve an audited scenery bit, remove the default instance bit and explicitly exclude it on every [planar reflection](../../app/render/lake/lake_planar_reflection.gd) mask refresh. Check the [probe](../../app/render/lake/lake_terrain.gd) and [aircraft magnifier](../../app/render/camera/magnifier.gd) remain isolated. Suppress in menus, non-Club fields, unverified cameras and baseline captures. No additional viewport or sky pass.

## 5. Delivery and exit criteria

| Phase | Work and proof required before advancing |
| --- | --- |
| 0 · Offline, supplied | Reproduce the [numerical study](../research/scenery-investigations/SC-JET-00/README.md). Review the actual pixel sizes, route balance and old-ice behavior |
| 1a · Clear sky | Force one eastbound pass, compare with the 24 km fixture, then add seeded timing. Capture 720p, 1080p and 4K at 50° and 6°. Target under 0.25 px geometric center error versus the double reference before AA. Verify ridge occlusion and smooth pans |
| 1b · Trail | Exercise all profiles, both directions and ±50 m/s wind. Test a visible trail with the body offscreen, a crossing behind the camera, source gaps and end-on projection. Compare 48 segments with a dense reference under zoom |
| 2a · Atmosphere | Compare no-cloud, broken, opaque, high custom deck, sunset, cached versus analytic and paused edits. Require zero visible traffic through opaque cover. Record temporal shimmer, ghosting and MSAA or reconstruction differences |
| 2b · Session | Compare 30/60/144 Hz, pause, seek across 600 and 1,024 s, replay, restore, interrupted reset and field teardown. Require matching descriptors and unchanged physics state, controls, logs and other scenery seeds with traffic toggled |
| 3 · Cost and release | Run off, jet only, jet with trail, balloon only and both together. Have pilots identify RC bank and heading against the brightest crossing. Reduce contrast or disable the feature if readability suffers |

**Proposed incremental ceilings**, pending device evidence. Zero extra draws when idle or culled. One for the body and one for visible ice. Target ≤0.02 ms CPU and ≤0.05 ms GPU at p95 on active frames, ≤0.5 MiB resident incremental resources after warm-up and zero recurring heap allocations. Include binding copies, cloud shading and overdraw. Check counters and capture draws. Time below timer resolution stays unproven.

Run paired identical-seed captures in both orders on Windows RTX 3090, Apple Silicon M1 and a Linux integrated GPU, including native display resolution. Repeat at least five pairs after warm-up. Record frame p50/p95/p99, maximum, first shader use, slot transitions and worst frames separately. Archive build, renderer, hardware, resolution, scene, seed and camera. Follow [graphics policy](../decisions/graphics-policy.md) and [scene detail](../../app/render/scene_detail.gd). Target Forward+ and Mobile. Keep Compatibility off. If over budget, try 24 segments, then aircraft only, then off. Keep an independent kill switch. No default enablement until these checks pass.
