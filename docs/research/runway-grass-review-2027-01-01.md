# Runway grass at RC scale

**1 January 2027 · OpenRC Simulator · L11a-R5**

Three independent reviews of the working tree based on `dea0572e7`. The new effects described below are proposals. This review changes no gameplay, physics or rendering code.

## Recommended next build

**Start with one convincing touchdown.** Film the Ugly Stik dropping onto one main wheel at the boundary between the cut strip and the rough. The nearest blades should part around the tyre. During the bounce the image should show clear air between rubber and grass. A pale clipping can move in the prop wash even when the propeller touches nothing. Then repeat with the Extra, whose tailwheel and prop clearance tell a different story.

Use [the approach photograph on page 23 of RC Soaring Digest, October 2012](https://www.rcsoaringdigest.com/pdfs/RCSD-2012/RCSD-2012-10.pdf#page=23) as a distance check. The aircraft shadow stays legible on a short, slightly mottled surface. A band of taller, paler vegetation marks the far edge. From a pilot’s eye, that change in height and colour deserves priority over individually visible flowers. For a close view, [Maryland Extension’s white clover photographs](https://extension.umd.edu/resource/white-clover-identification-and-management) give a useful reference for clustering. In [Miri Talabac’s close-up](https://extension.umd.edu/sites/extension.umd.edu/files/styles/optimized/public/2026-10/HGIC_White_Clover_Trifolium_repens_MT_1600.jpg?itok=RAmEnwW1), a low mat of rounded leaves fills most of the patch. A few fresh pale heads share it with spent brown ones. Leave generous gaps between flowers.

1. [Art direction and photo references](#art-direction-and-photo-references) covers wider patches, clippings, flowers and apparent relief.
2. [Wheel, airframe and propeller interaction](#wheel-airframe-and-propeller-interaction) separates a passing brush from a loaded wheel or a cutting blade.
3. [Independent game development audit](#independent-game-development-audit) identifies risks and tests to run before increasing coverage.

## Two checks that change the design

### When can a propeller reach the grass?

I ran a small headless check using Godot 4.8 beta 2 `cafc17a19` and the GDScript reference backend. The values are simulated clearances above the flat runway, measured in millimetres. They describe the lowest point of the full disc envelope.

| Aircraft | At rest | Smallest gap in first 2 s | Tick at minimum |
| --- | ---: | ---: | ---: |
| Ugly Stik .60 | 66.2 | 63.6 | 93 |
| Extra 300S .60 | 146.4 | 144.4 | 134 |

The centre strip’s current leaves stay below 50 mm. Both aircraft cleared them in this test. The rough allows lengths up to 96 mm before bending. **A Stik entering a tall patch is a plausible clipping case.** The Extra in the sampled attitudes supplies a useful negative control. Neither a high throttle setting nor a nominal leaf length establishes contact.

To reproduce, use the runway setup and full-throttle inputs in `app/tests/test_prop_strike.gd::_takeoff_clearance`, including the starter on the Extra. Record `-HullContact.prop_disc_depth(session.sim.state, disc).depth` after reset and after each of the next 480 steps at 240 Hz. All five setup and clean-roll checks passed. This short test did not model a landing, run over the verge, render a collision or validate native parity.

### Where does the flat turf assumption fail?

At **north 22 m, east −10 m**, the stock circuit access and the taller grass overlap. A checked call to `Track.sample(Track.load_default().track, 22.0, -10.0)` in `app/physics/ground_vehicle/airfield_track.gd` returned `access`, coverage 0.926 and **32.4 mm of added height**. The grass mask has full weight one metre beyond the strip and anchors roots to zero. That mismatch is large enough to hide a short blade.

Use this location as a regression fixture with the circuit both on and off. Its physical shoulder starts at north 21.0 m. The existing vegetation exclusion starts at 21.48 m. Decide explicitly how to fade the remaining transition. Check visible pixels and wheel placement before adding more relief. This is a confirmed overlap in the input data. A rendered defect at that point still needs a capture.

---

## Art direction and photo references

*Report 1 · Environment art and photographic research · 1 January 2027*

**Make the strip look maintained and alive.** At wheel height, the player should see short green blades, dark gaps between roots and scattered straw. Further out, leaves should lean across one another. A small flower belongs to a patch of broad leaves. A few pale cuttings belong together in the lee of a tuft.

### Photographs inspected

These photographs inform the design. None is proposed as a shipped asset. Use the observations for appearance only. All dimensions below are trial values.

| Reference | What to look for |
| --- | --- |
| [OTOW RC Flyers field](https://www.modelaviation.com/article/otow-rc-flyers-construct-new-site) | The aerial view shows a mown strip within a patchier field. A second photograph shows the club rolling the runway to address depressions. |
| [Chesham Model Flying Club](https://www.chesham-model-flying-club.co.uk/) | Find the photograph of models lined up beside the strip. Subtle mowing stripes meet a taller field edge. Other illustrations on the site include generated imagery. |
| [Model Aviation’s Chipmunk](https://www.modelaviation.com/article/how-do-it-better-landings) | The model’s wheels give scale to mixed green and straw-coloured plants. Compare the different areas of wear in the two photographs. |
| [Close turf](https://www.grassidentification.com/p/S79jV2qfQgY0najxo9yA) | Upright green shoots sit among crossing stems and pale cut material. Only the photo informed this review. The page’s species identification is automated. |
| [Dry lawn](https://www.pexels.com/photo/close-up-of-the-green-and-yellow-grass-11275542/) and [rough grass](https://www.pexels.com/photo/grass-field-in-close-up-photography-8989552/) | Dry material ranges from warm gold to grey. Long blades cross and arch. Reserve the driest treatment for small patches. |
| [Clover at ground level](https://www.pexels.com/photo/flowers-on-grass-17110305/) | Broad leaves form a low group below white and faded flower heads. Try this silhouette in the outer verge. |
| [Clippings](https://www.pexels.com/photo/green-grass-on-meadow-24238832/) and [sparse ground](https://www.pexels.com/photo/close-up-of-the-green-grass-on-the-ground-11255616/) | Cut material gathers in uneven pale mats. Exposed soil reveals fine debris and small surviving shoots. |
| [Uneven lawn, University of California](https://ipm.ucanr.edu/PMG/C/A-TG-CULT-FS.005.html) | The source attributes pale patches to mowing an uneven surface. Their appearance suggests a way to show relief without displacing the ground. |
| [Ballarat club newsletter, June 2015, page 5](https://www.brmfc.org.au/Newsletters/Newsletter%20June%202015.pdf#page=5) | The photo shows a fractured model propeller above grass. The account suspects an earlier strike. It gives no evidence that grazing soft leaves caused the damage. |

### Build on the current scene

`app/render/runway_grass.gd` creates up to five local instanced windows around the aircraft, foreground and wheels. `app/render/runway_grass.gdshader` already varies length, width, lean, green and straw colour, and response to wind and wash. `app/render/runway_grass_pattern.gdshaderinc` shares traits with the close ground treatment in `app/render/ground.gdshader`. At full submission the current layer uses 5,140 tufts and 61,680 source triangles.

The experiment is off by default and requires desktop Forward+, Ultra ground detail and the stock Stik or Extra at Club. It fades between 0.45 and 0.90 m of wheel clearance and disarms at one metre. The independent Meadow option already has clover, flowers and taller grass in `app/scenery/runway_meadow.gd`. Its 0.70 m clear lip and the interactive verge’s 1.58 m reach allow overlap. Inspect both settings separately and together before placing new specimens.

At the far threshold a 20 × 3 mm leaf projects to about **0.47 × 0.07 pixels** in the 1080p, 50° pilot example in `docs/research/interactive-runway-grass-2026-12-31.md`. Individual silhouettes earn their cost in close views. The pilot needs coherent ground colour, a readable edge and filtered motion.

### A palette of small changes

| Layer | Starting art values | How to avoid repetition |
| --- | --- | --- |
| Cut strip | Mostly 12–35 mm upright leaves, 1–3 mm wide | Mix blunt and angled tips with a few pointed survivors. Retain the existing 4 cm clumps and broader 12–19 cm patches. |
| Roots and bare spots | Irregular openings 20–80 mm across, under 2% of the maintained area | Reveal muted grey-brown soil beneath olive growth. Use the same thinning pattern for leaves and ground. Leave a few surviving shoots. |
| Loose material | Near-horizontal fragments 5–25 mm long | Gather small pale tangles in patches. Try the existing turf texture first. Filter detail that becomes smaller than a pixel. |
| Taller shoulder | Arching leaves 30–90 mm long, grading into the existing meadow | Vary the edge with the local growth pattern. Keep the pad, lights, stakes, access path and runway clear. Check each field’s mowing limit. |
| Small flowers | Broad leaves 8–15 mm across and cream heads 6–12 mm wide | Group fresh and spent heads in the outer verge. Start below one head per square metre averaged across that verge. Keep most patches flower-free. |
| Little rises and hollows | Variation in height, colour and filtered surface normals | Put shorter, paler crowns beside darker hollows. Keep roots on the same surface that supports the aircraft. |

Anchor the pattern to field coordinates. Share the broad wear mask while varying individual cuts, leaf angles and accent positions independently. Check that returning to the same spot restores the same grouping.

### A brief propeller effect

Only where a moving blade actually intersects grass above the ground, try **up to eight fragments** in a close view. Start with 3–12 mm pieces dispersing over 0.10–0.25 seconds. These are artistic estimates. Emit once on a new qualifying contact, cap the total alive and prevent repeated bursts while stationary. Freeze on pause. Clear on seek, reset, crash and teardown. Airflow alone can bend leaves. Damage remains a simulation decision.

### Evaluate the result

Start with surface variation and the existing tuft budget. Compare flowers and fragments separately against that baseline. Measure additional geometry, samples and blending. Keep the disabled path free of allocations and extra draws.

At 1920 × 1080, compare both runway ends, pilot, zoom, chase and low side views on both models. Repeat a ground roll, low pass, bounce, climb through the cutoff and camera cut in wind, overcast and low sunlight. Watch for bright dots, swimming texture, repeated holes, abrupt edges and flickering tips. Ask a pilot to locate the moving wash without indicating where to look.

The reviewer inspected source files, used several web and image searches and examined the photographs. No artwork was imported and no new rendering or performance measurements were made for this art proposal.

---

## Wheel, airframe and propeller interaction

*Report 2 · C++ and real-time rendering review · 1 January 2027*

**Keep two different cues for the wheel.** A tip can brush a passing tyre before it bears any weight. A pressed track needs evidence of load. The first cue already exists. The second needs data the current grass presenter does not receive.

### What the renderer knows

The default-off Club experiment is restricted to desktop Forward+, Ultra ground detail and the stock Stik or Extra. `app/main.gd:1392` installs it through `GroundGear`. In `app/render/runway_grass.gd`, `_build()` creates five windows from two shared MultiMesh grids. `present()` selects windows by displayed wheel clearance, camera frustum and projected size.

The displayed pose is interpolated, with the accepted endpoint selected on pause (`app/main.gd:2242`). `GroundGear.present_at()` poses the wheels before calling the grass presenter (`app/render/ground_gear.gd:193–238`). The shader reads each wheel’s position, radius, axle and half-width. Its `brush()` function already tests a blade against an oriented finite tyre and bends overlapping tips. Lifting the wheel leaves no trail. The contact patch in `app/render/contact_patch.gd` supplies an ambient-light cue. It cannot establish contact.

### The first landing prototype

1. **Approach.** Let the existing wind and prop wash bend the canopy. Do not flatten a disc beneath the aircraft simply because it is low. In a banked approach the lower main can touch while the opposite wheel remains clear.
2. **Brush and roll.** Keep roots anchored. Use the actual posed tyre as the boundary and part the intersecting tips along its axle. Check the visible articulated leaf against the single straight segment in `app/render/runway_grass.gdshader::brush`. If curved leaves pass through rubber, test the two rendered sections on the long leaves only. Keep the cheap distance rejection.
3. **Load and bounce.** Preserve immediate brushing even at zero load. Only apply an extra flattened strip where a wheel bears weight. End the stroke on unload, then begin a new one at recontact. A blade still grazing the tyre in the air can bend without painting a track.
4. **Other aircraft parts.** Start with the visible landing gear. A wingtip or belly needs its own posed, validated contact proxy before it can displace a patch. A whole-aircraft box would flatten the space under the wings. Leave airframe damage and collision decisions in the existing simulation.

### A spinning propeller in tall grass

Wash already reaches the leaves through `rotor_outflow`. The wash footprint describes moving air. It cannot locate the cutting edge. Reuse the displayed shaft transform assembled in `app/main.gd:349–362`, validate its axis against `app/physics/hull_contact.gd::prop_disc`, and pass the hub, unit axis, physical radius and accepted rotor speed to the grass material. The running-source gate in `app/render/rotor/propeller_wash.gd:17` needs separate treatment for a coasting propeller.

Reject the entire clipping path when the lowest possible rim clears the tallest eligible tip. Keep the existing one-metre wheel cutoff as the outer limit. Inside that limit, test bent leaf segments against a thin disc in three dimensions. Intersect the axial slab and radial intervals along the same segment, including the parallel case. Only an overlap can justify shortening the exposed portion. Disc thickness and bend strength are artistic controls.

At low speed, use the displayed blade orientation or a swept sector. A full disc assumes enough blade rotation to cover the circle during the sampled interval. Otherwise it invents contact in empty sectors. If orientation is unavailable, skip the cut. Suppress new cuts at zero RPM, on an invalid pose, after a broken-propeller event or during a crash. The existing hard-surface strike remains owned by `app/sim/flight_session.gd::_check_prop_strike`. Cosmetic clipping cannot stop the engine, create a strike, change RPM or apply force.

First test whether a window covers the low rim. Reallocate an existing grid within the five-window budget if needed. Demonstrate temporary deflection first. Persistent mowing and loose fragments need separate lifetime rules.

### A bounded wheel impression

`FlightSession._observe_contact_tick()` publishes support observations only with `cost_observations_enabled`. The wheel support events contain compression and travel. They lack the force and contact position needed for loaded tracks (`app/sim/aircraft_contact_events.gd::support_event`). The native `published_wheel_rows()` is guarded. `stage_wheel_rows()` calls `wheels_evaluate` again. Empty output means unavailable, while `[0]` means beyond reach (`app/sim/flight_session.gd:3836`, `research/native-kernel/src/nk_kernel.cpp:2344–2365`). Never turn audio on to get marks.

If a retained impression improves the moving view, publish an opt-in observation of each accepted endpoint in both backends. Include tick, generation, wheel identity, support point, normal, eligible surface and normal load. Check `app/physics/ground_wheels.gd` against `research/native-kernel/src/nk_wheels.hpp`. Measure the added work. An intermediate integrator stage cannot stand in for an accepted endpoint. Convert north/east/down coordinates once at the render boundary using `app/render/frames.gd`.

Use the trial limits in `docs/plans/grass-quality.md` as **artistic estimates**. Retain up to 109 endpoints per wheel. Join consecutive, valid, loaded samples on eligible turf using half the drawn tyre width as the initial sweep radius. Break on unload, missing data, reversal, surface change or discontinuity. A one-tick bounce must leave a gap. An unload entirely between sampled endpoints cannot be inferred reliably.

Evaluate the strongest nearby impression, then recover toward current wind and wash with a 75 ms half-life and a smooth cutoff by 450 ms. Clip strokes to displayed time so they never lead the wheel. Cull by window before uploading a bounded segment list. Count overflow and drop uncertain joins. Use preallocated C++ storage for per-tick collection and keep orchestration in GDScript. Reuse native MultiMesh for drawing.

### Lifecycle and verification

Use unwrapped accepted ticks to age effects across the 1,024-second shader-clock wrap. A held frame freezes the response. An explicit replay step can still publish a tick. A checkpoint restore pauses without a stepped sample (`app/sim/simulation.gd::step` and `restore_checkpoint`). Clear cosmetic history on restore, seek, reset, crash, field or aircraft replacement and teardown. Sleep or camera loss retires observation work. Resume without connecting across the gap. Reselect windows on camera cuts.

| Test | Required observation |
| --- | --- |
| Stik and Extra, single-wheel landing, slow taxi, bounce and departure | Correct widths, unloaded gaps, no mark ahead of the displayed wheel. |
| Stopped, coasting, above tips, intersecting tips, hard strike | Wash alone never cuts. No effect outside the swept blade volume. |
| Pause, manual replay step, restore, reset and re-entry | Held effects freeze. Discontinuities clear stale strokes. |
| Native and reference, audio off and on, zero or multiple ticks per frame, overflow | No false joins. Same accepted trajectories and checkpoints with the graphics switch off and on. |
| 1080p pilot, wheel and moving approach views | Compare motion at 30, 60 and 120 FPS. Check the first descent, low sun and camera cuts. |

This is a source-based design proposal. The interaction reviewer ran no game sessions or benchmarks.

---

## Independent game development audit

*Report 3 · Adversarial source review · 1 January 2027*

**Keep the feature experimental and off by default.** The bounded MultiMesh design is a reasonable starting point. Before recommending the switch, check that a clean build contains all dependencies, resolve the overlap with the RC circuit, and measure moving scenes on the intended release build.

The audit covered the uncommitted grass implementation, shared ground and gear changes, settings, tests, benchmark and landscape plan. Severity reflects potential impact. The distinction between source evidence and visible impact matters here.

### High priority

**1. A partial delivery can break the shared ground shader.** At review time, `git status` listed `app/render/runway_grass.gd`, `app/render/runway_grass.gdshader`, `app/render/runway_grass_pattern.gdshaderinc`, their UIDs and the grass tests as untracked. The files exist in the working tree. A patch containing only modifications to tracked files would omit them. `app/render/ground.gdshader:26` includes the new pattern on Forward+ even with grass off. The enabled path also loads the presenter at `app/render/ground_gear.gd:61`.

**Check before delivery.** Include the new resources, UIDs and tests with the consuming changes. Verify a clean import and launch the exported game once with the option off and again with it on. Inspect the engine log for shader and resource errors. This finding concerns the contents of a future package. No export failure was observed.

**2. The new verge mask ignores the RC circuit.** The strip and rotor-pad rules in `app/render/runway_grass_pattern.gdshaderinc:4–13` omit the circuit exclusions supplied by `app/render/rc_track_field.gd:84–95,145–148`. The shoulder overlaps the new verge around north 22 m, east −10 m. The raised access is defined in `app/data/ground_vehicle/airfield_track.json:12–20`. The blade shader anchors roots at zero height. Leaves can disappear beneath the raised surface or poke through dirt. The apparent tyre contact can also shift.

**Reproduce and fix.** With both features enabled, move a low camera across the access and repeat with the circuit off. Compare ground colour, blade roots and a posed tyre. Reuse the circuit exclusion and handle the remaining shoulder. If sampling the actual surface is too expensive, mask the affected area conservatively when the circuit is present. Apply the same eligibility rule to future flowers, clippings and wheel marks.

### Medium priority

**3. Filtered wash can stop abruptly at strip edges.** `app/render/ground.gdshader:552–567` adds unresolved prop-wash shading only inside `abs(x) < 50` and `abs(z + 15) < 6`. The added flow can remain nonzero up to that boundary. The current pixel test in `app/tests/test_interactive_runway_grass.gd` establishes a change somewhere in the image. It cannot show whether the wash ends gracefully.

Run a powered, angled taxi across both long edges and a threshold. Compare identical viewpoints and simulation ticks under power and with the motor off. Inspect just the jet footprint against a supersampled reference. Use a transition filtered by the pixel footprint if a sharp line appears.

**4. Distant climbs can change nearby scenery.** `app/render/runway_grass.gd::present` gives the aircraft patch, foreground patch and ground response the same aircraft-clearance fade between 0.45 and 0.90 m. This can make grass beside a stationary pilot disappear as the model climbs across the field. Fix the camera on a verge during rotation, bounce and an aborted landing. If the effect attracts the eye, shift persistent colour and stubble to the ordinary ground or Meadow layer and weaken the temporary foreground contribution. Preserve the one-metre shutdown.

**5. Separate shared gear changes from the grass verdict.** The working tree's `app/main.gd::_attach_ground_gear` and `_render_pose` also change when retractable gear is presented, independently of this switch. The pose-cache test covers selected poses and shadow alignment. Review a live retract cycle, pause/reset, capture and VR separately. No retractable-gear failure was established. Keep this concurrent work independently reviewable.

### Performance and realism

The January desktop evidence in `docs/research/interactive-runway-grass-2026-12-31.md` puts the additional close-view GPU time at roughly **0.60–0.71 ms** on the RTX 3060 Ti. Those are differences between averages of block medians in **paused** views. The landscape plan's **+0.5 ms p95** allowance covers added visual work together. The quantities answer different questions. These observations cannot establish compliance or a violation.

The native run used an older compatible snapshot with an ambient-sky refusal. The other source copy used reference physics. `app/tests/bench_runway_grass.gd` uses short blocks and four departures. For qualification, follow `docs/plans/grass-quality.md` with five alternating baseline/candidate pairs per workload, ten seconds of warmup and sixty seconds measured per arm.

Verify the effective backend, renderer, device, output resolution and internal scale on the current source. Compare unchanged Ultra, candidate off, powered takeoff and landing, and cruise. Report p95, p99, transition hitches, simulation progress and cost by pass. Windows still needs a current measurement. Review motion in close and pilot views before calling the effect convincing.

### Constraints on further work

- **Taller plants and flowers.** The current 96 mm length cap, 100 mm vertical bounding box and 180 mm tyre rejection radius are coupled. Recompute bounds and conservative reach for larger species. Test thin silhouettes, shadows, motion and wind at grazing angles.
- **Relief.** `app/physics/ground_terrain.gd:16–21` already defines estimated soil relief amplitudes of 1 mm on the runway, 4 mm on mown grass and 7 mm in rough. Start with shading and growth variation. Changes to load-bearing geometry require collision and replay work outside this graphics option.
- **Cuts and tracks.** Defer persistent effects until bounded, accepted data can distinguish load, unload, rollback, changes of surface and seeks. Compare the proposed contact contract in `docs/plans/rc-surface-interaction/physics.md` before creating another history. That proposal concerns ground vehicles and does not currently supply an aircraft contact stream.

This reviewer inspected source and existing evidence only. The lead's independent numerical checks appear in the combined report. Packaged behaviour, visual impact in motion and pilot acceptance remain open.
