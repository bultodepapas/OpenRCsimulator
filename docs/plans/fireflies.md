# Fireflies at the Club

**SC-FIREFLY · Implementation plan · 12 December 2026**

[Field owner](../SCENERY-PLAN.md#native-sky-passes) · [Photographs, biology and test results](../research/scenery-investigations/SC-FIREFLY-00/README.md) · [C++ lab](../../research/scenery/fireflies/FireflyLab.cpp) · [Interactive preview](../../research/scenery/fireflies/Fireflies.html)

A light climbs a handspan above the dark grass, soft yellow with a green edge. It goes out before the insect finishes its turn. Two seconds after the first light began, a dimmer one answers from a stem. On a low pass by the lake you catch two more in the reeds. The next time you look, the bank is quiet.

**Build one exchange first.** Prove it at human scale in a grassy pocket. Then let sparse independent flights fill the eligible margins. Keep the runway, pilot bays and air above the strip clear. Use the existing flight presentation host and one depth-tested batch. Native C++ owns timing, motion, culling and integrated light. Godot owns the final camera, GPU resource and draw. The branch contains a plan and offline studies. All runtime work below is proposed.

**Review in 18 seconds.** Download the HTML, open it locally, select **One exchange** and watch slightly left of center. Replay at **¼ speed**. Compare **Meadow** with **Without fireflies**. Both the glowing core and the halo are enlarged for small displays. The illustrated shoreline is a close view, independent of the Club pilot camera.

## SC-FIREFLY-RT runtime population

**Implemented 2026-12-13 at the owner's request** ([record](../research/scenery-investigations/SC-FIREFLY-RT/README.md)). A native, deterministic population replaces the four-pocket study for ordinary flights:
- Few and sporadic insects over the field's real habitat (meadow, tree crowns, reeds), near and far, at dusk and in a thin night tail.
- The nearest flashes lend real lights that the ray-tracing lane traces.
- The same C++ model serves the official engine (native kernel) and the ray-tracing lane (engine module, lane patch 0020).
- `--fireflies=off` disables it.

The F0–F4 gates below still apply to it before promotion: pilot identification and landing-light controls, cost and reproducibility, owner flight review. The original four-pocket study remains behind `--ambient-study=fireflies`.

## F0 · Establish the look and protect the pilot

| Step | Deliverable | Pass condition |
| --- | --- | --- |
| F0a · Art | Use the [short exposure and timed observation](../research/scenery-investigations/SC-FIREFLY-00/README.md#visual-references) for color and behavior. Freeze sunset sky, time, wind, camera, exposure, quality, lens and output scale | A short yellow-green point emerges from a dark body. Wings, grass and foliage retain their ordinary light. No painted streak, bright lawn or line of equally spaced lights |
| F0b · Views | Record a close grass view at 3–8 m, pilot turned toward each flank, pilot looking along final, then low FPV beside the reeds. Save two more shots with the wing between the eye and the light and with a moving stalk in front | Establish unobstructed and occluded ground truth in the actual Club. Include an aircraft-free control and matched control with OgleStick or Avanti |
| F0c · Flight | Fix camera aim, actual FOV and aircraft size. Blindly compare wing-low identification, reacquisition and runway alignment with the effect absent and present | Stop if the pilot repeatedly mistakes an insect for a wingtip, loses the model or sees a distracting flash on final. Move or omit the pocket before changing the aircraft |

**F0d · Landing-light control.** Extend the [paired approach capture](../../app/tests/test_landing_approach_lighting.gd) in a dedicated test case. Keep its existing blue-hour and night, automatic and off, and fitted-light controls. Cross landing lights off/on with insects off/on at the same displayed tick. Hold the eye fixed for the optical comparison, then repeat under adaptation. Require identical landing-beam energy, unchanged aircraft-light allocation and zero insect energy over the protected runway and aircraft masks. Include a forced active patch in the harness so a fully dark result cannot pass the positive control.

## F1 · Survey the habitat

**Recheck the current Club layout before F1a.** The [Club hedge](club-field-hedgerow/README.md) and its [generated clumps and twigs](../../app/scenery/club_hedge.gd) change shelter and lines of sight. Treat old coordinates as candidates. Overlay each swept path and its partner against the final hedge, nettle patches, trees, mown margins and lamp footprints at each approved density. Inspect both sides of foliage at dusk. Reject light through an opaque stem, a perch floating over a culled plant or a signal visible from the strip through a missing hedge LOD. Do not create collision geometry for insects.

**F1a · Author candidate pockets.** Use the [coordinate screen](../research/scenery-investigations/SC-FIREFLY-00/README.md#candidate-pockets) in metres north/east. Begin with the two grassy flanks, then qualify the two forward margins, then the lake. Store source field ID, layout revision, horizontal disc, usable vegetation height, support polygon, blocked directions and stable ID per pocket. Make these optional scenery records. A replacement or imported field needs its own validated placements.

**F1b · Check the entire swept footprint.** At field build, reuse the [field pipeline](../../app/render/field.gd), [rough-ground tests](../../app/render/near_grass.gd), [meadow placement](../../app/scenery/runway_meadow.gd) and final exclusions. Consume the final union of extra, track and field-light exclusions passed to scenery attachment. Check [pit shelter verges](../../app/scenery/pit_shelter_verge.gd) and the rebuilt clubhouse explicitly. Exclude their footprints even if a grass clump survives on a planted border. Expand hazards by body excursion and clearance. Reject the runway, rotor pad, people, work bays, aircraft staging, pit road, access paths, RC track, mowing, structures, trunks, hearth and equipment. Use the actual vegetation retained at the active quality. Empty or stripped scenery should not produce glowing points in bare space. Validate terrain height at the footprint, including relief and slopes, using [GroundTerrain](../../app/physics/ground_terrain.gd). Cache support samples. No frame-time terrain raycasts.

**F1c · Reeds require a separate check.** The [ordinary exclusion builder](../../app/scenery/imported_near_grass.gd) masks the entire bank. Preserve that rule for grass. After [the lake attaches](../../app/render/lake/lake_world.gd), build a separate candidate list for its [reed groups](../../app/render/lake/lake_plants.gd). Retain every non-lake exclusion. For radius R inclusive of excursion, require the [bank region](../../app/physics/lake_surface.gd), signed shore distance < −(R + 0.4 m) and signed outer-bank distance > R + 0.4 m. Reject water, lilies, bare banks and disabled or mismatched lakes. Convert (north, east, down) to (east, −down, −north) using [Frames](../../app/render/frames.gd) once.

**F1d · Keep the display in shade.** Evaluate [field floodlights](../../app/render/world/field_lights.gd) at torso and perch heights on the center and boundary. The helper covers floods only. Check [club work lights](../../app/render/landscape_upgrade/club_fixtures.gd), [veranda and marker lights](../../app/render/landscape_upgrade/airfield_lighting.gd), hearth and pilot lamp separately. Read effective activation, including the night profile, automatic fading and disabled field lighting. Use the [world lighting decision](../../app/render/world/world.gd) as the reference. An unpowered lamp still has a physical exclusion but adds no light. Distinguish a glowing window mesh from actual veranda spill. Cache eligibility per fixture revision. Stage a hard lit/shade pair first. Later measure a smooth response to ambient light. Do not read the framebuffer or let aircraft strobes reset the population.

**Exit.** Save a top-down overlay of allowed footprints, exclusions, active fixture cones and all camera frusta. At least one passing close shot and one passing pilot pan are required. A straight-ahead pilot may see nothing. Preserve that natural gap instead of pushing lights into the approach.

## F2 · Native timing and movement

**F2a · One native presentation call.** Reuse the [scenery host](../SCENERY-PLAN.md#native-sky-passes) and [night presentation contract](ambient-night-lighting.md#n1--feed-one-native-presentation-sample). Place one optional firefly batch in a sibling of the static field subtree. Bind only after a successful flight start. Acquire the primary eye after the [final camera adjustment](../../app/main.gd). Consume detached values and publish a fixed-capacity packet on the scene thread. No per-insect node, timer, thread, collision shape, audio event or flight-state addition.

| Input | Requirement |
| --- | --- |
| Session | Accepted 240 Hz tick and presentation fraction, previous displayed time, session and transition generations, monotonically increasing view serial. Include field, sky, lighting policy and settings revisions |
| Sky and local weather | Solar elevation for the displayed frame, dusk direction if available, rain at this patch, accepted near-ground wind, shade, valid support and light exclusions |
| Primary view | Eye and basis, frustum, projection, near/far, internal pixel dimensions, final output dimensions, aircraft silhouette bound, exposure and display route |
| Output | Header echoes the exact expected stamp. Up to 24 mobile signal slots and 3 replies. Each has stable ID, local center, previous valid center, intensity, tint and physical diameter. Clear stale entries on count changes |

A late packet cannot overwrite a newer one. A malformed current packet hides the batch. Never write to the vehicle kernel, replay format, weather RNG or physics clock. If the presentation host is absent, add just the shared binding from the scenery plan before this step.

**F2b · Dusk and weather.** For fixed lighting, obtain the unclamped apparent disc elevation when available. In flowing time capture the displayed solar state before [world.gd](../../app/render/world/world.gd) restores the stepped values. Follow the choice in [Atmosphere](../../app/render/atmosphere.gd). A lamp enabled for testing or the Moon taking over as directional light cannot trigger daytime insects. In flowing time admit the evening crossing only. In a fixed twilight scene with unknown time direction, allow the frozen dusk look and let accepted flight time drive the signals. Refresh on paused sky edits. Never tie flashing to an accelerated astronomical clock.

Proposed starting envelope, with cubic smoothstep S, elevation h in degrees, wind magnitude w in m/s and local rain q in mm/h.

```text
dusk = S(-12, -7, h) * (1 - S(-3, 1, h))
weather = (1 - S(1, 4, w)) * (1 - S(0, 1.5, q))
weight = dusk * weather * shade * quality * distance_fade
```

These are adjustable art values. Validate locally before locking them. Use the existing [local rate mapping](../../app/render/lens/rain_model.gd) only where it represents the patch. A distant shower can leave the field dry. Disable during lightning hazards in an electrical scenario. Smooth ordinary shade and wind changes on accepted time. Invalid mandatory inputs, a missing field, a policy change or reduced flashes take effect immediately. Do not infer habitat from camera exposure.

**F2c · Flash schedule.** Key each insect from a stable scenery seed, pocket ID, insect ID, event index and separate random channel. Mix fields in order. Changing camera, population LOD or GPU route preserves every surviving insect's schedule. Use signed floor division for nearby events. The reference uses periods of 1320–1608 ticks, onset jitter ±30 ticks and widths 105–137 ticks. Evaluate neighboring events by index, including the prior one when a response straddles a boundary. Independent phases create bursts and silent intervals naturally. Do not force a minimum visible count.

**F2d · An occasional answer.** Assign at most one eligible perched partner to a selected flyer in each of three pockets. A reference event has a one-in-three chance to trigger its own partner after 480 ticks, with an 84-tick, lower-energy signal. The perched position belongs on a plausible stem. Require local activity at both event times, suitable range and a clear line between partners. An offscreen exchange can continue. A missed biological opportunity never replays when the camera returns. If history is unavailable on restore, suppress the unresolved reply. The lab tests pairing and time only. Store a bounded per-partner record keyed by pocket, event, generation, call tick, answer deadline and expiry. Capture eligibility at the call, recheck the response at its own deadline, then discard the record after 84 ticks. A single final sample after a 12-tick frame can miss either decision. Retire stale entries on field replacement.

**F2e · Motion.** Begin with the [bounded procedural path](../../research/scenery/fireflies/FireflyLab.cpp). A low search sweeps sideways, dips before the pulse, climbs about 0.37 m while lit and settles in the dark. Keep canopy and ground clearance. Choose varied headings. A curved rise will look different from different viewing directions. Avoid an identical screen-space J on every flash. The lab bounds horizontal excursion by 0.66 m and flying height by 0.415–0.895 m over flat ground. Add initial center offset and excursion together before accepting a pocket. A one-metre bank disc leaves 0.34 m for anchor offset.

For production use bounded, slowly varying headings from adjacent seeded waypoints with smooth tangents. Keep the curve inside the vetted footprint by bounding control points or proving extrema. Limit response to a light breeze to a small fraction of wind speed. Reuse time-stamped wind and interpolate the bounded drift. Do not snap a flying insect to the latest gust or let it drift onto the strip. Check calm, crosswind, gust reversal, slope, pause, seek and recovery.

**F2f · Integrate short flashes.** In normalized pulse time use a cubic rise to 35% and a cubic decay through the remaining 65%. The integral of the unit pulse is 0.5. Compute mean emitted light over the displayed exposure from the difference of its cumulative integrals, as in `area` and `duty`. Accumulate in double precision using time relative to the event. Never use a shared beacon phase or [wrapped shader time](../../app/render/shader_clock.gd) for these aperiodic events. Preserve a held display interval on pause, recomputing only changed view data. For a repeated tick with a changed presentation fraction integrate the true fractional interval. For a cut, seek or gap beyond 12 ticks discard the old history and evaluate a fresh short interval at the destination. Avoid a backlog of flashes. For the initial test use a one-tick trailing sample ending at the destination where history exists. Otherwise suppress that interval. Use a positive control at tick 108 with span 12 alongside an empty span-13 result and visibility zero. Compare integrated energy per identity, including the replies, across 24, 30, 50, 60, 90, 120, 144, 165 and 240 Hz. A held edit reuses the exposure. Reduced flashes removes all emission immediately.

## F3 · Render light at insect scale

**F3a · One draw where admitted.** Adapt [regional batch construction](../../app/render/landscape_upgrade/regional_lighting.gd) and [view-space quad math](../../app/render/landscape_upgrade/regional_beacon.gdshader). Keep a single preallocated MultiMesh of unit quads with transforms, linear color and custom gain. Filter pocket bounds on CPU, then compact lit slots into a stable order and set the visible count. Expand bounds for motion, halo and near-plane clipping. No draw when empty. Hide stale rows after a short packet. Keep the field fixtures' materials intact.

**F3b · Optical size.** Use the [existing physical light sprite](../../app/render/world/light_sprite.gdshader) as the reference for projected area, exposure cap and [color encoding](../../app/render/world/engine_srgb.gdshaderinc). Start with a 3 mm effective luminous diameter for the test, a normalized core about 1.5–2 internal pixels when unresolved, a soft falloff and a weak halo. The diameter is a calibration assumption. Use the current projection. For a perspective camera:

```text
pixels_per_metre = abs(Pyy) * internal_height / (2 * positive_view_depth)
p = diameter_m * pixels_per_metre
s = max(p, filtered_core_width_px)
gain = integrated_signal * weight * (p/s)^2
```

Normalize the combined kernel, starting with 90% of integrated energy in the core. Spend the other 10% on the feathered edge. Adjust against a supersampled point and check that the halo steals no extra energy. Apply view-path haze once. Cap only excessive scene-linear brightness against the current exposure. Use the engine conversion once. No artificial white center during adaptation, permanent bloom, point lights, decals or ground pools. Try warm yellow-green with a subtly greener reply. Compare against both red and green RC navigation lamps. A spectral peak alone cannot specify the display RGB.

**F3c · Distance.** Start with a soft 45–70 m fade from the actual rendering eye. Allow flux to fall below visibility sooner. Test zoom against a reference before choosing the final range. Reduce near-eye contribution between 1.5 and 0.5 m to prevent a flash filling FPV. In an optional later close study, add a tiny dark body and ventral lantern only when the silhouette resolves and the same budget holds. A visible belly should be brighter than a view directly down onto the wing cases.

**F3d · Motion and depth.** Use additive unshaded coverage, ordinary depth test, no depth write, no forward bias. For rapid projected movement compare a midpoint with a bounded short analytic sweep in the same quad. Preserve integrated light. Reject long trails and reset history on cuts. Never sweep through an occluder. Inspect alpha-tested grass, transparencies, canopy, props, [lake water](../../app/render/lake/water.gdshader) and a moving wing. Reduce or suppress unresolved contacts if the core remains visible through foreground grass. Keep persistent identity for motion tracking when compacting, or disable history for the batch if the route cannot support it.

**F3e · Pass isolation.** Audit [lake probe layer changes](../../app/render/lake/lake_reflection.gd), [planar masks](../../app/render/lake/lake_planar_reflection.gd) and [RT static collection](../../app/render/ray_tracing/static_casters.gd). Explicitly exclude the batch from reflected views, menus, previews, secondary magnifiers, GI, projector sources, shadow maps and RT structures. Verify actual draw and candidate lists in raster and available RT modes. No added RT rays. Lighting in cached water stays stable. A true reflected image needs a separate future view-direction and budget study.

## F4 · Performance and acceptance

| Step | Proposed gate |
| --- | --- |
| F4a · Cost | One primary draw, 27 quads maximum, zero recurring allocation, zero simulation callbacks, no new viewport or post-process. First target ≤0.05 ms incremental CPU and ≤0.10 ms incremental GPU p95 at 1080p. These are unmeasured limits |
| F4b · Shared budget | Respect [N6d](ambient-night-lighting.md#n6--promotion-and-rollback) and [scene totals](../../tools/scenery/scene_budget.json). Request the last available slot in the [single decision](../SCENERY-PLAN.md#draw-allocation). The effective allowance can be zero. Count simultaneous spray and sky subjects. A higher-priority claim wins. Stop new admissions before a known overlap, withhold the entire batch if necessary. Never evict aircraft lights |
| F4c · Quality | Start with High only. Try eight persistent IDs on Medium after verification. Keep Low, stripped packages, missing habitat, bright day, full night and [reduced flashes](../../app/render/lighting/lighting_policy.gd) empty. With a closed gate, retain only cheap eligibility checks. Release owned resources when disabled |
| F4d · Reproducibility | Replay the same route at 24/30/60/90/120/144/165 Hz, 12-tick catch-up, single-step, pause, 1024 s wrap, view changes, field restart, seek and a failed transition. Verify per-ID times and unchanged flight checksums. A frame with a new camera may change projection alone |
| F4e · Image | Against a converged supersampled control, target ≤10% integrated pulse error for isolated uncapped emitters and ≤0.25 px centroid error at a fixed pose. Check pre-history zero in shadowed exclusions, off and occluded cases. Inspect temporal trails, upscaling, zoom, bloom off/on, fog, auto exposure, cut and pause |
| F4f · Hardware | Capture alternating baseline/candidate and baseline/baseline pairs, at least five of each. Use [the shared night campaign](ambient-night-lighting.md#n6--promotion-and-rollback) for combined qualification. Include M1 8 GB, Intel integrated graphics, Windows RTX 3090 and Linux on supported renderers, plus 720p and native high DPI. Record cold/warm, p50/p95/p99, CPU/GPU, maximum spikes and frame IDs. Noise larger than the budget is inconclusive |

## F5 · Delivery order

1. **Art and survey.** Reproduce [SC-FIREFLY-00](../research/scenery-investigations/SC-FIREFLY-00/README.md), record controls, pick one validated patch and obtain a readable isolated pair.
2. **Native prototype.** Add accepted-clock evaluation, sky and weather inputs, in-engine coverage tests, one batch and immediate policy suppression behind a developer gate.
3. **Field review.** Expand to the margins, then qualify the lake separately. Inspect low flight, pilot tracking, ordinary no-show cases and the busiest seed in motion.
4. **Promote per route.** Attach measured evidence and owner flight review to Gate SC. Roll back by hiding the batch, clearing its packet and releasing its resources. Keep all shared sky and flight consumers intact.
