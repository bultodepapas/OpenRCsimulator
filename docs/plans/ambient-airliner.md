# A distant passenger jet over the Club field

**SC-JET · Revision 3 · Proposed C++ scenery feature · Opt-in prototype**

[Scenery](../SCENERY-PLAN.md) · [Companion balloon plan](ambient-balloon.md) · [Measurements, commands and sources](../research/scenery-investigations/SC-JET-00/README.md) · [Offline visual study](../../research/scenery/airliner/Airliner-Study.html) · [Night lighting](ambient-night-lighting.md#n3--a-cruise-pass-after-sunset)

Imagine looking up after a low pass. A bright speck is moving above the hills. A thin white line begins a short distance behind it, breaks in a patch of dry air and resumes. The older line spreads and drifts while the jet continues straight. Through a narrow lens you can make out swept wings and a dark tail. On another flight you see only the aircraft.

**Start with one daylight twinjet, one straight route at a time, and at most two draws in the main view.** Preserve real angular scale. The RC aircraft remains the visual priority. Keep the first daylight slice unlit. Add lamps in 2c after coverage and occlusion pass. No labels, audio, control target, collision, aerodynamic wake, scoring, traffic network or simulated passenger aircraft. Run independently of SC-BAL. Use the [shared host sequence](../SCENERY-PLAN.md#native-sky-passes) and [adversarial review](../research/scenery-investigations/SC-SKY-00/README.md). First draw the body in clear daylight. Add ice after the subpixel and terrain tests pass.

For a quick review download the HTML study and open it locally. Select **Distant**, **Broken trail** and **12 m/s south**. Scrub from 0 to +60 seconds, then switch directions. Compare **High** with **Fixed field**. The inspection lens can follow the jet or the ice emitted at +132 s. The game camera never follows it.

## 1. Lock the view before building the asset

The [camera spec](../../app/spec.gd) and [pilot projection](../../app/render/pilot_camera.gd) set a 21 km far plane, 50° vertical field and a 6° auto-zoom floor. The [pilot rig](../../app/render/camera/camera_rig.gd) also permits manual 1°–120° settings. Include both extremes in the [night sweep](../research/scenery-investigations/SC-SKY-NIGHT/README.md#reproduce-the-math). Use an original generic twinjet with a white body, darker undersides, swept wings and a colored fin. Reference dimensions are 37.57 × 34.1 m, true airspeed 231.5 m/s. For the Club study choose 10,668 m above local datum. Revisit the altitude for elevated fields before enabling them.

| Eastbound in still air, eye 1.7 m, centered at closest approach | Elevation | Slant distance | Length × projected span at 50° | At 6° |
| --- | ---: | ---: | ---: | ---: |
| High, 9 km north | 49.84° | 13.96 km | 3.12 × 2.16 px | 27.74 × 19.24 px |
| Distant, 24 km north | 23.96° | 26.26 km | 1.66 × 0.61 px | 14.74 × 5.43 px |

These 1080p projections explain why the trail carries the motion at normal zoom. The fixed [pilot_north](../../app/scenery/postcards.gd) view has a different pitch. At cruise height, the **minimum forward depth anywhere in its frame is 21,893 m**. Every jet center that could enter that view would be clipped. Slant range alone cannot decide clipping.

**Keep the original lens.** The original 18 km radial proxy preserved screen positions but made a long ribbon's interpolated depth differ from its intended proxy depth by up to 2,339.785 m. Test a forward-depth cap for daylight.

1. Subtract the final eye in double precision. Build the physical body quad and ribbon edges. Near-clip each convex shape in view space. Reject invalid or degenerate results. Retain visible ice even when the aircraft is behind the eye.
2. Use positive forward depth `z`. Split a polygon straddling `D = 20,500 m` at that plane in original coordinates. Leave the near part unchanged. Scale far vertices by `k = D/z` along their original rays. Use one scale from center depth for a view-parallel body billboard. Keep a 500 m guard inside the stock far plane. Reject unqualified cameras.
3. Interpolate `(k * age, k)` as smooth varyings and divide after interpolation, with `k = 1` in the near part. Carry other physical attributes the same way. Use true range for shading. Where padding moves vertices, recover age and lateral position from the original plane and camera ray. Bound grazing-angle denominators. Share the split edge and expand only exterior edges.
4. Retain depth testing and disable depth writes. The cap preserves depth in front of it. Competing geometry beyond it can still appear in the wrong order. Reject unverified sight lines. Compare against ridge references and check [stars](../../app/render/world/stars.gd) and transparent sorting before twilight. Cull the body and trail separately using their padded proxy bounds.

The [edge tests](../research/scenery-investigations/SC-SKY-00/README.md) cover double-precision interpolation. Actual hardware depth, clipping and expanded raster geometry still require captures.

## 2. Give every flight its own timetable

Use the [C++ lab](../../research/scenery/airliner/AirlinerLab.cpp) as an executable reference. For the first fixture inject a fixed 64-bit test key. In a live flight use a persisted, independently generated scenery key with a version tag. Avoid a dependency on scenario seed availability. Key each choice by slot and purpose with unsigned 64-bit arithmetic. Never consume the vehicle, weather, birds or balloon random streams. Camera movement and frame count have no influence on the route.

| Parameter | Initial policy |
| --- | --- |
| Closest approach | `c = 600*j + 120 + floor(121*U)` seconds, integer slot `j >= 0`, uniform `U` in [0,1). Centers are 8–12 minutes apart |
| Presence | Local time `t = clock - c`. Body opacity `B(t) = 1 - smoothstep(150,180,abs(t))`. Reserve [−180,+270) s including old ice. At least 30 s between reservations |
| Route | Uniform azimuth over 360°. Draw the sign of the offset independently. Select 22–29 km lateral distance 70% of the time and 5–13 km otherwise |
| Condensation | 40% clear, 20% short, 25% broken, 15% continuous. These are proposed artistic weights for testing |
| Start and seek | A flight may open with a crossing already in progress. Examine only the current 600 s bucket and the next. The previous one ends by its own second 510. Reconstruct the trail directly at the requested time |

The [separate flyby](ambient-flyby.md#s2--schedule-a-genuinely-rare-encounter) may borrow the traffic body slot only in a verified gap, after the last possible ice. It never changes passenger timing or adds sound to a regular crossing.

A reservation does not guarantee a sighting. A player looking away can miss it. Avoid aiming at the pilot, circling, reversing at a boundary or rerolling to get into frame. If playtests feel empty, measure visible seconds and adjust the route distribution before adding aircraft.

### Upper wind and track

Use [validated sky settings](../../app/environment/sky_appearance_config.gd) from [Atmosphere.appearance_config](../../app/render/atmosphere.gd) and the sign convention of [CloudTransport](../../app/render/weather/cloud_transport.gd). In `aloft` mode, convert the meteorological direction from degrees to radians, then `W = -speed * (cos(from), sin(from), 0)`. Require finite horizontal wind up to 50 m/s. In `still`, `legacy` and `follow_wind`, start with zero upper wind. The [RC wind field](../../app/physics/wind_spatial_config.gd) caps its domain at 1,000 m AGL. Ground humidity and cloud cover cannot establish cruise condensation conditions.

Freeze upper wind and the independent traffic key at flight start. Appearance edits refresh masks and lighting immediately, even on pause. New wind applies next flight. The [sky checkpoint](../../app/app_state/sky_checkpoint.gd) stores current settings and post-edit records. The original traffic inputs cannot be inferred reliably. Suppress traffic on restored flights and replays without verified context. Keep the aircraft checkpoint, ORFL and checksums unchanged.

For exact visual seek require a separate versioned, integrity-checked context with the original wind, traffic key, algorithm and profile versions, flight identity, clock origin and tick rate. Bind only to the matching checkpoint. Test still air → 12 m/s south → a second edit at the same tick → save → restore. Require the same descriptor and parcel for the same build. Reusing the edited wind can move a 60-second parcel by 720 m for a fixed emission point. A bad context must never block the flight.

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

**Coverage for both draws.** A 0.61 px span centered at y = 540 misses rows 539.5 and 540.5. A 7 m fresh trail spans only 0.31 px. For a one-pixel square filter, expand the support along each unit screen edge normal `n` by `0.5 × (abs(n.x) + abs(n.y))` px plus a measured raster guard. Include ends and culling bounds. Match other filters to their support. Preserve the true silhouette and integrate coverage once. A uniform half pixel misses diagonal overlaps. Validate subpixel pans, roll and integrated luminance against a supersampled reference with AA off before testing reconstruction.

**Ice.** Hold the transverse axis `normalize(cross(X−eye,air))` constant across ages per frame. In constant wind with linear width, both outer edges are straight. Start with four real corners and two triangles on one side of the depth cap. Use fixed-capacity scratch and one preallocated triangle list for clipped cases. A single near clip can grow the convex quad to five vertices. Splitting at the cap adds two shared intersections, requiring up to five triangles in total. Reserve six with inactive triangles collapsed. Let hardware clip the side planes. Fade degenerate projections. Keep 48 stations as a comparison for future curved winds. No particle pool or recurring mesh creation.

1. For life `L` of 0, 12 or 90 s compute `lo=max(34.1/231.5,t−180)` and `hi=min(L,t+180)`. Skip if `lo >= hi`. At age `a` use emission time `s=t−a`. A broken pass has gap center `g` uniform in [−30,+30] s and wetness `smoothstep(6,10,abs(s-g))`. Skip if the entire surviving source interval `[t−hi,t−lo]` lies inside `[g−6,g+6]`. Other wet passes use 1. Body visibility never determines whether old ice survives.
2. Multiply `B(s) * wetness * smoothstep(34.1/231.5,0.85,a) * (1-smoothstep(0.55*L,L,a))`. Evaluate in fragments. Even 48 equal segments over 90 s could miss the onset with vertex-only alpha. Old ice survives both a dry interval and aircraft exit.
3. Start with width `7 + 0.58*a` metres. Reduce peak opacity by `sqrt(7/width)` before the single coverage integration. Let high ice retain the last warm sunlight as the field darkens. Use the parcel altitude and direction in N3d. Allow faint grey scatter under a bright Moon. Fade out under a dark sky without discarding the parcels. The 90 s ceiling limits visual clutter. Real trails can persist much longer.

**Clouds.** Use an unshaded alpha-blended spatial material, one calibrated range extinction term and engine fog disabled on that material. Disable shadows and GI. Avoid an animated sky uniform and its radiance updates. [Stars](../../app/render/world/stars.gdshader) provide a masking precedent, though additive blending would wash out the fuselage.

Match the [sky shader](../../app/render/sky.gdshader) on the actual sight line. Multiply by foreground transmittance, the product of `1-alpha` over intervening decks. Cover the classic analytic and [cached field](../../app/render/cloud_shadow_map.gd), thin cirrus and up to eight [resolved layers](../../app/render/weather/sky_appearance.gd). Use matching seeds, offsets, horizon fades and shape rules. Exclude decks above the jet. Share existing uniforms and textures where possible. Evaluate only on covered fragments. Suppress the feature under unsupported cloud stacks or [storm banks](../../app/render/weather/storm_bank.gd) until occlusion and cost pass. A single layered deck tops out at 0.98 alpha and still transmits 2%. Test an explicit artistic cutoff `T * smoothstep(0.025,0.08,T)` on combined transmittance `T`. Compare against the sky before admitting it. Begin with clear sky only.

## 4. Integrate without changing flight physics

| Proposed owner | Contract |
| --- | --- |
| `research/native-kernel/src/nk_sky_traffic.hpp` | Pure C++ descriptor, schedule, trajectory, projection, bounds and quality selection. Cache descriptors. No work in vehicle substeps |
| `nk_ambient_binding.cpp` in the same directory | Reuse the [single verified host](../SCENERY-PLAN.md#native-boundary). Validate the traffic schema and its body and ice capacities at bind. Include its typed core in native package verification |
| `app/scenery/sky_traffic/` | A consumer of the shared scene adapter caches two instances, materials and uniforms. Pass a fixed-size validated stamp, camera and view packet across the binding. No flight decisions, scene searches or per-frame mesh creation |
| `app/tests/test_native_sky_traffic.gd` | Assert the actual native class, camera, timing, visibility, draws, teardown and feature-off invariants in the loaded build |

Use the [balloon generation rules](ambient-balloon.md) for reset, scene replacement and paused restore. Ignore late serials without touching a newer frame. If the expected current packet has invalid arrays or nonfinite inputs, hide both jet and trail. Derive local seconds from accepted integer ticks at the configured rate, with the host's interpolation fraction only for presentation. Feed [explicit capture](../../app/main.gd) the requested fixture instant after its own pose and world update. Supply the matching accepted tick and fraction. Never infer it from measured frame time. Require a positive silhouette in the capture and a second one in live flight. Never integrate render delta or use the [wrapped shader clock](../../app/render/shader_clock.gd) as the schedule.

Advance an appearance revision when [World.update](../../app/render/world/world.gd) reports cloud motion and on every successful `_refresh_sky`, lighting commit, restore and Workshop return. The eager refresh can consume a change before the next frame. Force upload on attachment and re-entry. Keep the revision dirty while culled. Acknowledge only after applying the whole material state, independent of star availability. Avoid duplicating the cloud snapshot per frame. Submit the final view **after** camera pose and crash-focus adjustments. While idle, keep only an integer deadline check with explicit seek/reset invalidation.

Place `AmbientSky/SkyTraffic` outside the field subtree. Follow [N5](ambient-night-lighting.md#n5--prove-isolation-in-raster-and-ray-tracing) for the lake and both caster owners. Reserve an audited scenery bit, remove the default instance bit and explicitly exclude it on every [planar reflection](../../app/render/lake/lake_planar_reflection.gd) mask refresh. Check the [probe](../../app/render/lake/lake_terrain.gd) and [aircraft magnifier](../../app/render/camera/magnifier.gd) remain isolated. Suppress in menus, non-Club fields, unverified cameras and baseline captures. No additional viewport or sky pass.

## 5. Delivery and exit criteria

SC-SKY-01 and the session assertions in 2b are prerequisites to the first live 1a image. Repeat 2b with each new path. The body and trail have separate visibility and cost requests in the [shared allocator](../SCENERY-PLAN.md#draw-allocation). If their common descriptor or packet fails, discard both.

**1b exit test.** Force a southbound pass with offset 5 km in still air. Look north from h 1.7 m at local t = 0.75 s with a 1 m near plane, wide vertical FOV and a 20,500 m forward cap. The body is behind the eye. The old edge at age 90 s reaches 20,661.375 m forward. Keep the interior ice even though the last endpoint fades to zero. Clip both edges at near and cap, emit shared seam vertices and check projected area, reconstructed age and physical ray depth before and after capping. Rotate the view for unequal edge depths, include a grazing side plane, and compare the externally padded strip to a supersampled mask without padding the internal seam. Keep the old 18 km radial-proxy failure as a negative control. A correct one-dimensional split alone cannot qualify the mesh.

| Phase | Work and proof required before advancing |
| --- | --- |
| 0 · Offline, supplied | Reproduce the [numerical study](../research/scenery-investigations/SC-JET-00/README.md). Review the actual pixel sizes, route balance and old-ice behavior |
| 1a · Clear sky | Force one eastbound pass, compare with the 24 km fixture, then add seeded timing. Capture 1080p, 4K and 720p at 50° and 6°. Target under 0.25 px geometric center error versus the double reference before AA. Verify ridge occlusion and smooth pans |
| 1b · Trail | Exercise all profiles, both directions and ±50 m/s wind. Test a visible trail with the body offscreen, a crossing behind the camera, source gaps and end-on projection. Compare the clipped quad, 48 segments and dense reference under zoom. Require correct depth and no seam pinholes |
| 2a · Atmosphere | Compare no-cloud, broken, opaque, high custom deck, sunset, cached versus analytic and paused edits. Require zero traffic contribution when T ≤ 0.025. Hold the camera still during the paused edit. Record temporal shimmer, ghosting and MSAA or reconstruction differences |
| 2b · Session | Compare 30/60/144 Hz, pause, seek across 600 and 1,024 s, replay, restore, interrupted reset and field teardown. Match descriptors when context exists and suppress otherwise. Require unchanged physics, controls, logs and other scenery seeds with traffic toggled |
| 2c · Night | Prove green and red reversal, aft white, double-pulse energy, reduced flashes, the 19 km star order and independent high ice lighting. Use one body draw and at most one ice draw. Verify at 1°, 6°, 50° and 120° before N5 |
| 3 · Cost and release | Run off, jet only, jet with trail, balloon only and both together. Have pilots identify RC bank and heading against the brightest crossing. Reduce contrast or disable the feature if readability suffers |

**Proposed incremental ceilings**, pending device evidence. Zero extra draws when idle or culled. One for the body and one for visible ice. Target ≤0.02 ms CPU and ≤0.05 ms GPU at p95 on active frames, ≤0.5 MiB resident incremental resources after warm-up and zero recurring heap allocations. Include binding copies, cloud shading and overdraw. Check counters and capture draws. Time below timer resolution stays unproven.

Run paired identical-seed captures in both orders on Windows RTX 3090, Apple Silicon M1 and a Linux integrated GPU, including native display resolution. Repeat at least five pairs after warm-up. Record frame p50/p95/p99, maximum, first shader use, slot transitions and worst frames separately. Archive build, renderer, hardware, resolution, scene, seed and camera. Follow [graphics policy](../decisions/graphics-policy.md) and [scene detail](../../app/render/scene_detail.gd). Target Forward+ and Mobile. Keep Compatibility off. If over budget drop the ice first, then disable the effect. Keep an independent kill switch. No default enablement until these checks pass.
