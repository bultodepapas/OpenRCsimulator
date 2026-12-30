# Game shadows and ShadowCore

<a id="shadows-current-behavior-and-qualification"></a>

**VQ-04b-S00–S12.** This page covers the shadows a player sees in the simulator. The [standalone C++ lab](native-shadows/README.md) is a separate program with its own gates. No menu choice starts it. [Engine ray tracing](optional-ray-tracing.md) also has its own plan.

**Status.** Automatic is the default. ShadowCore is an experimental choice in Graphics settings. It covers Home, Club and fixed-wing flight. No vehicle family has passed the full comparison, so the default stays.

**Next.** Explain the first slow Mustang frames ([S11a](#s11a--explain-the-first-slow-frames)) and give the other vehicles depth shadows ([S11b](#s11b--give-every-activity-a-vehicle-and-a-field)). The two can run in parallel.

[Behavior](#what-the-game-does-today) · [Open work](#delivery-order) · [Coverage matrix](#coverage-matrix) · [How to qualify a win](#qualification-protocol) · [Ownership and limits](#rendering-ownership-and-limits) · [Steps](#remaining-work-and-dependencies)

## What the game does today

| Technique | Behavior |
| --- | --- |
| Automatic (default) | Godot directional maps near the camera. The fixed-wing Sun cue takes over across their fade band. Selected field casters use projections. Other vehicle cues switch off while native maps are enabled. |
| Native | Godot directional maps only. Managed projections and cues stop. Where maps are unavailable it falls back to Projected and gives the reason. "Native" here does not mean C++. |
| Projected | Planar ground silhouettes. No self-shadow and no shadow on roofs. |
| ShadowCore | Light-space depth maps rendered by Godot. An optional C++ extension fits the maps. Without it a GDScript sphere fit is used. Godot directional maps are off. |
| Off | Stops all managed direct shadows. AO, lighting and cloud shade are independent. |

The [fixed-wing handoff](../../app/render/shadow.gd) uses camera depth and the range of the casting light. The [shared vehicle cue](../../app/render/vehicle_shadow_cue.gd) instead requires projections enabled and native maps disabled. A [soft contact patch](../LIGHTING.md#natural-light) can remain with direct shadows Off. When ray tracing owns the aircraft shadow, [flight](../../app/main.gd) hides the aircraft's projected Sun cue.

| Area | ShadowCore today | Missing |
| --- | --- | --- |
| Home and Club | The model, bench, tools and nearby scenery share one receiver pass. Field, wind and detail maps are separate. | Check the background during orbit and model swaps, the first frame after returning, unsupported layouts and retained worlds. |
| Fixed-wing flight | Articulated depth for the player aircraft plus the Club map. | Early Mustang spikes. Moving wheel contact, rudder shadow on the elevator, low sun and three-way occlusion through landing. |
| Car, drone, blimp, helicopter | Planar cue only. `VehicleShadowCue` creates its carrier with `allow_depth=false`, and only fixed-wing flight and Home bind the Club field. | Both vehicle depth and field depth ([S11b](#s11b--give-every-activity-a-vehicle-and-a-field)). |
| Lighting | The [screen pass](../../app/render/shadow_core_receiver.gdshader) applies the strongest occlusion once to the finished color, so it also darkens indirect light. | Darken only the blocked direct source ([S11d](#s11d--restore-direct-lighting-and-realistic-edges)). |
| Packages | The extension is built by hand into a git-ignored folder. Release packages do not include it. | Package, load and rollback checks ([S11f](#s11f--qualify-and-ship-by-configuration)). |

The [22-run motion screen](../research/god-test/2026-12-16-shadowcore.md) found a near tie in average FPS on the Windows Mustang with worse p95 and p99. The Porter improved on all three. Only Nitro used native physics. The [held Stik comparison](../research/native-shadows-2026-12-16/README.md#club-in-game-comparison) showed a lighting change outside the aircraft shadow. These are leads, not verdicts.

<a id="6-more-useful-settings"></a>
<a id="7-candidate-quality-tiers-and-budgets"></a>

### Current player controls

Open **Settings → Graphics → Details** in Home or Pause. Changes preview live. Restore shadow defaults resets only the six fields below. Restore graphics defaults uses the [GPU recommendation](automatic-graphics.md).

| Control | Choices |
| --- | --- |
| Quality | Current, Low, Medium, High, Ultra. Current follows the graphics profile. |
| Technique | Automatic, Native, Projected, ShadowCore, Off. |
| Aircraft cue | Auto, Sun, Vertical, Off. Vertical is a pilot aid and is independent of cloud. Native and Off suppress it. Fixed-wing flight also has a local choice (V, or `--shadow`). |
| Distance | Auto, or 100, 300 and 600 m for Near, Field and Far. An activity can cap it. |
| Softness | Auto keeps the light's own angle. Hard sets it to zero. Soft uses PCF, or solar PCSS in the High profile. ShadowCore filters on its own. |
| Cloud shadows | Off removes local shade from ground, grass, water and [lit receivers](../LIGHTING.md#cloud-shade-on-every-surface). Sky tiles can still be in use. Weather and the overall light of the sky card stay. |

[ShadowSettings](../../app/render/shadow_settings.gd) owns normalization, fallback reasons and the global atlas:

- Low and Medium use 2048² and 4096², 16-bit, two cascades. High and Ultra use 4096² and 8192², 32-bit, four cascades. Current on the High profile uses 8192², four cascades and the profile's 0.53° sun.
- [High](../../app/render/shadow_settings.gd) puts its four cascades at 2, 10, 36 and 100% of the range from 200 m up.
- While directional maps are off the atlas parks at 256² and 16-bit. The requested size returns before a light casts again.
- Depth alone is `size² × bytes per depth`. An 8192² atlas is nominally 128 or 256 MiB. This and `applied_global()` describe requested allocation, not measured VRAM.
- `light_receipts()` reports each registered light's state, veto and distance cap. Headless configuration is not rendered evidence. One process-wide owner changes the atlas, so retained previews cannot overwrite flight.

### Flat ground and grazing views

The [field builder](../../app/render/field.gd) lets the flat near disc and its lighting tiles receive shadows without casting onto themselves. The raised horizon sectors still cast. The [100 m comparison](../research/dynamic-lighting/field-review-2026-12-29.md#flat-ground-shadows) isolates curved shadow bands in the scenery-off view. A lake already disabled those casters on the stock field.

For the next moving comparison, hold the surface, sun and lens fixed and include a raised caster. Inspect the ground away from the caster and the moving shadow beneath it. Repeat with a low sun and a local lamp. Keep the lake setting in the receipt. A zero shadow-draw counter on Compatibility was inconclusive even with a visible test shadow.

### ShadowCore in Club

Current uses High on the active Forward+ High profile and Medium otherwise. Sizes are pixels per side. They describe enabled work, not a frame rate.

| Quality | Player | Club | Each wind cue | Each airborne companion | Near grass | Auto distance | Auto filter |
| --- | ---: | ---: | ---: | ---: | --- | ---: | --- |
| Low | 512 | 1024 | 192 | Off | Off | 100 m | Hard |
| Medium | 768 | 1536 | 256 | 256 | Off | 300 m | Soft |
| High | 1024 | 2048 | 384 | 384 | 1024 within 10 m | 300 m | Soft |
| Ultra | 1536 | 3072 | 512 | 512 | 1536 within 15 m | 600 m | Soft |

- **Visibility.** The [visibility test](../../app/render/shadow_core.gd) sweeps each articulated box along the light and keeps it if the shadow can enter the range and all six view planes. An offscreen wing can still shade the runway. The player is checked again after a late camera cut. A [lake reflector](../../app/render/lake/lake_planar_reflection.gd) turns this culling off, because the main view alone cannot rule a shadow out. Shade fades over the last 15% of the range.
- **Reuse.** Changing strength, range or filter keeps valid maps. Changing pose, parts, light direction or size can redraw them. The screen pass stops when nothing can contribute.
- **Home.** The [model](../../app/ui/home_scene.gd) and [workbench](../../app/ui/home_workbench.gd) each use the Player size. In the Club landscape, Home also binds the field map. Other landscapes keep their own background shadows.
- **Club field.** The [field map](../../app/render/shadow_core_field.gd) covers 124 × 88 m around the pilot line and car park: stations, barrier, shelters, buildings, parked aircraft, equipment, people, cars, trees, shrubs, poles, marker posts and the campfire base. Light fit, visibility and damage invalidate it. Incompatible layouts keep the older field projections.
- **Wind.** [Flag and windsock maps](../../app/render/shadow_core_wind.gd) follow the visible cloth and release their target when they cannot reach the view.
- **Details.** [Companions and near grass](../../app/render/shadow_core_detail.gd) have separate targets: up to three airborne Stiks, and imported near grass snapped to 2 m. Runway meadow, distant props, wrecks and Workshop previews have no depth pass. Plants and people use static poses.
- **Bias and filter.** Hard compares once. Soft blends four comparisons. Fixed bias per layer lives in the [receiver shader](../../app/render/shadow_core_receiver.gdshader), from 1.5 mm on the bench to 65 mm on the field.

**Build the fitter.** With the [pinned kernel bindings](../../research/native-kernel/README.md) built, run `python3 native/tools/build_shadow_core.py` from the root (`--bindings <godot-cpp>` for another location). It writes `app/native/shadow_core/`. The menu then shows **C++** instead of **GDScript**.

**Rendered checks.** Use the [checked runner](../tools/shared.md#one-godot-script) with a real renderer at 1920×1080. Omit `--require-native` to allow the portable fit. Each `_without` image removes one layer from the same camera.

- `--script res://tests/test_home_showcase.gd -- --out=<existing-directory> --require-native` ([source](../../app/tests/test_home_showcase.gd)): menu, orbit, pits, deck and bench.
- `--script res://tests/check_shadow_core_club.gd -- --require-native [--out=<existing-directory>] [--companions=1]` ([source](../../app/tests/check_shadow_core_club.gd)): static caster groups, shelter break and repair, live settings, wind, and the first frame after a camera cut. Companions need a [qualified checkout](../AI-FLIGHT-COMPANIONS.md#current-admission).

## Delivery order

Run **S11a and S11b in parallel** and build the Stik checks of S11c beside them. Apply S11c to each family as it gains coverage. Settle lighting (S11d) before accepting optimizations (S11e). S11f closes each configuration on its own.

A failed case blocks only its own claim. Save the first failing tick, view, expected and actual result, and input hashes.

### S11a · Explain the first slow frames

**PT, VQ, NK · S00, S03, S11.** Use verified native physics and record the backend and fitter. Repeat `mustang-pass` and `porter-pass` on Windows from one frozen import, with Automatic twice as the A/A control and both pair orders.

1. Report the whole `recover` phase, the [first eight seconds](../research/god-test/2026-12-16-shadowcore.md#where-the-mustang-slowed-down) and the rest separately. Compare cold launches with warm transitions. Then repeat on Metal and a weaker GPU.
2. Line up the first late frame with pipeline compilation, uploads, fits, dirty maps, draws, camera changes, waits and 240 Hz catch-up, using [frame attribution](stutter-diagnostics.md#7-attribution-and-comparison). Check observer cost.
3. Isolate one variable per diagnostic run: hold the pose, suppress one layer, or force a redraw. Keep these runs out of the verdict.

**Exit.** Removing the cause fixes the tail on the same route without losing shadows. If the effect is inside run variation, keep the range and a regression case. An unexplained repeatable spike blocks promotion.

### S11b · Give every activity a vehicle and a field

**VQ, vehicle and landscape owners · S01, S04, S06, S07.** The [vehicle cue](../../app/render/vehicle_shadow_cue.gd) refuses depth, and only [flight](../../app/main.gd) and [Home](../../app/ui/home_scene.gd) call [`bind_club_aircraft`](../../app/render/shadow_field_policy.gd). The [field manager](../../app/render/field_projected_shadows.gd) also needs a supported layout, a live carrier and nonzero light. One flag cannot supply both paths.

1. Extend the shared cue and field policy. Attach once when vehicle and field are ready. Rebind when the skin, model, field or world changes. Detach on return, cancellation and teardown. The receiver must live independently of the player cue.
2. Feed the final visible pose and active camera to the projector. Separate the planar terrain fit from depth visibility: a steep bank that fades the planar cue must still allow depth.
3. Start with FPV5 X1 and Nitro. Then blimp, helicopter and Bisonte. Keep each activity's distance policy and terrain owner. Report unsupported layouts and failed fits, and keep the fallback without double shadows.

**Exit.** Extend the [cue](../../app/tests/test_vehicle_shadow_cue.gd) and [ownership](../../app/tests/test_shadow_ownership.gd) tests. In a sunlit Club view require one player depth projector and one Club map, each visibly contributing and separately removable. Cue Off leaves the field. Global Off stops all managed work. Test pause, reset and the first draw after a cut. A detached Home or a loaded library is not coverage.

### S11c · Prove coverage in motion

**VQ, CAM, God Test · S04–S07, S11.** Start with the Stik and the [coverage matrix](#coverage-matrix). God Test refuses a performance verdict on every moving phase today. [GOD-15f](god-test.md#shadow-evaluation--god-15f) needs two checks:

1. **Equivalent motion.** Join each sampled draw to its pose, camera, zoom, light and output size. Match by simulation time and physical events. Freeze tolerances first. Prove that a moved camera, a skipped touchdown and a shifted input tick are rejected.
2. **Equivalent coverage.** Record receiver, expected caster, actual owner and fallback reason, with bounded counts of fit, draw, reuse, cull and release per layer. Keep pixel reads out of the timed pass.

**Exit.** Show vehicle → vehicle, vehicle → world and world → vehicle separately, against independent geometry or rays. Remove the suspected blocker, then restore it. Save full frames, masks, missing and excess pixels, contact gap and the longest missing streak. A valid cull leaves the image unchanged within noise.

### S11d · Restore direct lighting and realistic edges

**VQ, GDU, sky and material owners · S03, S05, S09.** Prototype on one painted wing and one runway patch. Follow the [direct-light contract](native-shadows/lighting.md#one-direct-light-evaluation): apply visibility to the primary light's linear diffuse and specular response before exposure. Leave ambient, bounce, emission, fog, other lights and cloud shade alone. If a renderer cannot separate these terms, label the composite approximation and keep Automatic.

Test hard shadows first. Check light direction, depth precision and thin parts before tuning bias. Compare the fixed biases with a bounded texel- and slope-aware one. Then test whether softness grows with blocker distance while contact stays sharp, against a sampled sun. Four taps do not prove a physical penumbra.

**Exit.** Unblocked patches, emissive markers and sky-lit underwings keep their brightness. Grass away from the model does not change with the technique. Reject leaks, detached wheels, acne, transparent rectangles and double shadows. Repeat at noon, low sun, twilight, moonlit and moonless night, with moving clouds and with no direct beam. Measure the cost of each filter.

**Projected contact.** A vehicle now [projects](../../app/render/projected_shadow.gd) onto the support height first. Raising the draw plane by 5 cm used to shorten the cast by `0.05 / tan(elevation)`, about 24 cm at 12°. [Vehicle masks](../../app/tests/test_projected_shadow.gd) and the [ellipse fallback](../../app/tests/test_pilot_aids.gd) check the ray separately from the lift. This fixes the horizontal error. Parallax from the lifted plane can still show at grazing angles. Check parked, first and last wheel contact, and one wheel raised in a bank. Include a ramp, the Home bench and a helicopter. Compare Automatic, Native and Projected with the vertical aid off. A roof needs a depth receiver.

**Edge model.** The [mask](../../app/render/projected_shadow_mask.gdshader) stores the lowest blocker within ±2 m of the visual root. Its [13-sample receiver](../../app/render/projected_shadow_receiver.gdshader) is tight at contact and reaches full blur by 45 cm of clearance. This is an artistic approximation. Projected vehicle and field cues lose contrast under cloud.

**Cloud shade on stock paint (S09).** Supported paint, buildings and trees sample the same cloud deck as the ground, at the intersection of each point’s ray toward the light ([how](../LIGHTING.md#cloud-shade-on-every-surface)). Two approaches were tried before:

- *A second directional light* separated by render layers changed native shadows even at full transmission (21,150 pixels by more than four levels in a fixed 1080p Forward+ comparison). Keep one light.
- *An opt-in wing film* on the Classic Red Stik: `OPENRC_STIK_CLOUD_FILM=1`, Club, fixed daylight, Fair-Weather Cumulus, Cloud shadows On, Hard softness, ray tracing off. The [film](../../app/render/weather/stik_cloud_film.gd) and [shader](../../app/render/weather/stik_cloud_film.gdshader) apply transmission to direct light only. They approximate stock shading and assume a single sun. Forward+ High with its extended sun keeps the stock material.

Film results on Intel UHD 630 at 1080p: shade changed more pixels than either control in every pilot crop of a 15–28 m pass and rollout. With auto zoom, 46–48 of 48 frames stood out at 50–200 m, but the median stable darkening was one or two pixels. At a fixed 50° view nothing stood out at 200 m. Viewport GPU time was within about 1 ms of stock in short capped clips. **A pilot benefit is unproven.** Keep the film opt-in and do not extend it until blind pilot answers and [sustained measurements](game-feature-plan.md#decision-after-each-change) exist.

[Capture, motion and range recipes](../../tools/shadows/README.md#cloud-shade-on-the-stik-wing) · [Receiver check](../../app/tests/check_sunbreak_receivers.gd) (`--require-wing` checks the wing in that isolated fixture and `--film --require-wing --flight-builder` tests the film) · [Projection check](../../app/tests/check_sunbreak_projection.gd) · [Paused flight check](../../app/tests/test_stik_cloud_film.gd)

### S11e · Spend work where it changes the image

**VQ, CAM, PT · S03, S06, S10.** Use the S11a profile and S11c controls. Optimize one measured cost at a time. Repeat after the lighting change.

1. **Visibility.** Start with the existing swept bounds. Add receiver bounds, filter support, reflections and magnification. Keep uncertain cases. Never cull only on caster distance or on whether the caster is on screen.
2. **Importance.** Rank optional detail by projected shadow area in output pixels, contrast and update cost. Protect wheel contact, moving controls and near obstacles even when thin. Use separate enter and leave thresholds. Detail must return on the first visible draw after a cut.
3. **Reuse and memory.** Track geometry, light, pose, visibility, fit and size changes independently. Try tighter dirty regions only if redraws dominate. Bound pixels and bytes per tier. No scene walks, mesh rebuilds or GPU readback in the frame loop.
4. **Execution.** Test conservative screen bounds if receiver shading dominates. Measure one [coarse C++ operation](#native-helpers-and-conditional-geometry-work) with its transfer cost if CPU fitting or collection dominates. Reject lower update rates that lose moving detail.

**Exit.** Compare with an unculled or forced-refresh reference on a close pass, a distant view, a sudden cut, low sun and the worst crowd. Report saved work beside image error and frame tails. A setting that omits visible detail is a labeled trade-off.

### S11f · Qualify and ship by configuration

**VQ, UI, DT, QA · S02, S10–S12.** Apply the [protocol](#qualification-protocol) per renderer, tier, display and vehicle. Test Windows, Linux and macOS packages: extension load, portable fit, missing or incompatible library, denied resources and recovery to Automatic. Keep saved overrides and the current package until rollback is verified.

**Exit.** Publish a table of supported configurations with routes, evidence, limits and rollback, each marked experimental, qualified alternative or recommended. A recommendation needs functional, visual, performance, package and pilot evidence. Changing Automatic needs its own [graphics decision](../decisions/graphics-policy.md#one-owner-and-one-strength-for-direct-shadows).

## Coverage matrix

Test on the real Club first. Take the roster from the current [catalog](../../tools/godtest/catalog.py). Record tested, missing, unsupported and fallback cases per model, skin, activity, camera and tier. One tested example does not qualify every variant.

| Route | Required observations |
| --- | --- |
| Home → flight → Home | Model on the bench, tools, shelf, deck, pits, clubhouse and parking. Orbit, swap sizes, change settings, launch, pause, return, repeat. |
| Ugly Stik reference | Taxi, lift, circuit, low approach, wheel contact and stop in both directions. Move only the rudder and check the elevator. Follow every tire and strut. Crash, detach, repair, relaunch. |
| Other fixed-wing | Mustang and Twin Porter recovery and a real landing. Extra roll, Corsair folds and retracts, Avanti fast pass, an electric installation. Thin parts, gear doors, several engines, custom finishes and Workshop previews. |
| Drone and helicopter | Hover, bank, fast FPV approach, chase and outside views. Body, arms, hubs, parked blades, spin-to-blur, both rotors and skids. The offscreen shadow in FPV. |
| Nitro and Bisonte | Runway and track, chase and onboard. Steering, suspension, ramp, jump, touchdown and braking. Tires, body, underside, course and fences. Record simulation pace. |
| Blimp | Cruise, turn, low pass, skin swap and recovery. Envelope → gondola, fins, shafts, propellers and the ground footprint. |
| Club and other worlds | Buildings, shelters, parked aircraft, people, fences, poles, flag, windsock, trees, near grass and companions. Wind, damage, roofs, slopes, shoreline, lake reflection and a landscape switch. |

Use pilot view with and without autozoom, FPV, chase, orbit, overhead and secondary views. Include sudden cuts and continuous approaches. A hidden caster can matter, and a visible object may have no shadow in view.

<a id="10-acceptance-matrix"></a>
<a id="11-verification-tools-and-first-implementation-packet"></a>

## Qualification protocol

### Compare the right things

| Control | Question | Rule |
| --- | --- | --- |
| Automatic vs ShadowCore | Is switching worthwhile? | Keep the usual mixed policy and full workload. Report differences in coverage and lighting. |
| Native vs ShadowCore | Does it beat Godot's maps? | Confirm a casting light and its actual range, filter, atlas and casters. A fallback to Projected voids the comparison. |
| Off, Projected, single layers removed | Where does the work go? | Diagnostic only. Cheaper missing shadows earn no credit. |

Use [God Test shadow pairs](../../tools/godtest/README.md#compare-in-game-shadows) and the [cost matrix](../../tools/shadows/README.md#shadow-cost-matrix). Verify the effective policy, active light, fitter, installed layers and physics backend. A phase-end count proves installation only.

Require identical source and import hashes, and the same machine and boot (`host_check=matched` or independent proof). The [comparator](../../tools/godtest/analysis.py) can accept a transition when host identity is unavailable. Treat that as exploratory. A loading result does not qualify motion.

### Freeze the run

- Follow [VQ-01c/d](global-performance-visual-quality.md#baseline-protocol): one idle host, and frozen engine, source, assets, driver, power, physics, inputs, field, weather, camera, AA and exposure. Include a second vehicle and clear and cloudy skies.
- Use 1920×1080 first on Windows and Linux, then higher, with 720p last. Include a discrete GPU and an integrated one such as Primis, and Forward+, Mobile and Compatibility where supported. On Apple Silicon use full-screen native output. Record window, drawable, internal and reconstructed sizes.
- Measure A/A variation and observer cost first. Use at least three alternating pairs with 10 s warmup and 60 s measured. Loading needs five cold and five warm runs. [Apple](apple-silicon-performance.md#campaign-protocol-and-acceptance-budgets) needs five pairs, 30 s and 120 s, plus sustained runs. Respect [companion limits](../AI-FLIGHT-COMPANIONS.md#current-admission).
- Report preparation, first controlled seconds and steady motion separately: p50/p95/p99, 1% low, worst bursts, sim/wall, CPU and GPU time, draws, layer updates and memory. Do not add overlapping GPU timers. Capture images outside timed runs.

### Accept or reject

1. **Correctness.** Simulation state, 240 Hz stepping, contacts, weather and replay identity do not change. Occluders, receivers and motion match the declared scope at 30/60/120/144 Hz where supported. Freeze a close wheel or skid fixture before adopting the proposed gap of at most 2 output pixels at 1080p.
2. **Realism and readability.** Check the [lit-patch energy oracle](../../tools/graphics/README.md), markings, orientation and touchdown judgment. Use randomized normal-speed clips and pilot review at 20/50/100 m and farther. [Per-frame differences](../research/shadows-2026-10-31.md#i15--image-differences-versus-temporal-shadow-stability) alone cannot score stability. A realism claim names a visual defect improved against an independent reference.
3. **Performance.** Apply the [whole-profile gates](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c). At 60 Hz: process-loop p95 ≤18 ms, p99 ≤25 ms, active sim/wall 0.99–1.01. Explain recurring intervals above 50 ms. The +0.5 ms p95 allowance covers all added graphics together.
4. **Advantage.** Name the baseline, scope, regression limits and main metric before running. Require at least 5% on the affected complete workload beyond A/A and observer variation, or removal of a named reproducible hitch or memory defect. Reject material regressions in p95, p99, loading, memory or any required view. A tie can qualify an alternative. Recommend ShadowCore over both routes only after it beats each and shows a visual benefit.
5. **Release.** Recheck settings, package and rollback. Cover 20 warm Home/Fly/Workshop/reset transitions, retained worlds, damage, field swaps, shutdown and long sessions. Apply the [desktop release gates](../DESKTOP-DELIVERY-PLAN.md#accepted-step-register).

[Graphics tools](../tools/graphics.md) · [Debug bridge](../../tools/debug/README.md). The legacy `vq04a_verify.py` needs its documented pre-feature baseline.

<a id="3-ownership-and-architecture"></a>
<a id="4-coverage-every-relevant-shadow-family"></a>

## Rendering ownership and limits

One caster, receiver and light combination has [one direct-shadow owner](../decisions/graphics-policy.md#one-owner-and-one-strength-for-direct-shadows).

**Fixed-wing cue.** In Automatic, a casting world light owns the nearby aircraft shadow. The [Sun cue](../../app/render/shadow.gd) enters across Godot's fade band with `smoothstep(fade_start × range, range, view_depth)` and owns the ground beyond it. Its light direction never drops below 12° elevation, like every shadow drawn on the ground, so it can separate from the native shadow at low sun. The azimuth is the true one.

**Other vehicles.** The [vehicle cue](../../app/render/vehicle_shadow_cue.gd) works only when projection is enabled and native maps are off, including under ShadowCore. A dirty mask outside the view waits for the next visible pose.

**[Wreck planes](../../app/render/crash/wreck.gd)** stand in for direct shadow, scaled by celestial strength and each fragment's handoff. Zero strength hides them. Moonlight can be nonzero. Strength follows the [sky table's disc-beam rule](../../app/render/world/sky_state.gd). Do not multiply by sun energy again.

**Geometry.** [ProjectedShadow](../../app/render/projected_shadow.gd) collects geometry at bind time and follows `*_hinge` and tagged articulated parts, including folds and retracts. Untagged motion and parts hidden at bind can be missing. Slow or stopped blades cast. Blurred blades, hubs and blur copies do not. Masks respect cast-shadow Off and blended canopies. Textured alpha is solid in the mask, while native field casters keep their real coverage. The [Corsair proxy](../../app/render/aircraft_shadow_proxy.gd) applies only to its exact stock context.

**Cooked casters.** The stock Jensen Ugly Stik and ION R5 use smaller [cooked meshes](../../app/render/cooked_shadow_caster.gd) when each part's triangle hash matches. Other parts use full geometry. `OPENRC_AIRCRAFT_SHADOW_PROXY=cooked|full` forces a route. [Cook recipe](../../tools/shadows/README.md#offline-vehicle-caster-cook)

**Receivers.** `Shadow.receiving_ground()` reads terrain along the light and fades the planar cue as height deviation grows from 0.15 to 0.6 m. It does not fit a tilted plane or find a nearer roof. Missing terrain gives a flat fallback.

**Field.** [Field projection](../../app/render/field_projected_shadows.gd) keeps at most 16 maps and 8,388,608 pixels within 100 m. Only explicit Native lets the [field policy](../../app/render/shadow_field_policy.gd) add nearby population batches and selected scenery. The two pit shelters nearest the pilot cast wherever the sun has native maps, in Automatic too, because they have no projected cue. Exclusions report a reason. Trees and grass keep their own casters. With [natural light](../LIGHTING.md#shadows-clouds-and-air), the painted shadow of a tree or of such a shelter shows only beyond the maps.

**Clouds.** Ground, near grass, water, countryside and ridges share [one transmission function](../../app/render/cloud_sunlight.gdshaderinc). Only the lowest eligible deck casts. The [four-tile cache](../../app/render/cloud_shadow_map.gd) falls back to the analytic path when a tile is pending or failed.

**Lamps.** With native maps on, some night lights already cast: the Club [work lights and flag beacon](../../app/render/landscape_upgrade/club_fixtures.gd) at high quality and scenery, and the granted High [aircraft spill lights](../../app/render/lighting/lighting_vfx.gd). Landing, flood, runway, campfire and workshop lights do not.

**Bounded work.** A mask is reused while projected corners move less than half the blur, capped at 4 cm or one coarser texel. Hidden field projectors shrink to 2×2. Disabling the aircraft cue still collects geometry at bind time, because later collection could see changed Timber geometry.

<a id="next-shadow-and-light-work-evaluated-2026-11-18"></a>
<a id="9-implementation-sequence"></a>

## Remaining work and dependencies

UI owns settings, VQ the shared renderer, vehicle and landscape owners the geometry, FW/TOD/SUN accepted lighting, CAM views, GDU and DT platform boundaries, and PT measurement.

| Step | In place | Remaining |
| --- | --- | --- |
| S00 | Source inventory and fixture baselines | Renew the light, caster, receiver and cost inventory on the candidate. |
| S01 | Global resolver and aircraft handoff | Check ownership across retained previews, re-entry, light veto and fallback. |
| S02 | Six settings, reset, persistence, live preview | Malformed files, repeated Keep/Revert, exported relaunch, direct launch, focus, translations and large text. |
| S03 | Atlas, range and filter choices | Vary one setting at fixed AA and exposure. Check split blends and camera changes. |
| S04 | Tagged articulation, stopped blades, limited proxies | Resolve hidden-at-bind and untagged parts without per-frame rebuilds. Run the vehicle matrix. |
| S05 | Celestial strength, separate Vertical aid | Contact and penumbra. Budget Standard AO separately and keep High's ambient treatment. |
| S06 | Bounded field casters, shelters, cutout people | Vegetation, texture alpha, mips, wind, shadow LOD and bounds with asset owners. |
| S07 | Terrain sampling and planar fade | Prefer depth receivers. Declare limits where only a ground approximation exists. |
| S08 | Work lights, flag beacon and High aircraft spill lights cast | Landing and flood shadows stay rejected. Reopen for one useful [night light](night-flight-lighting.md), and price atlas and rebuilds before comparing one, two or four lights. |
| S09 | Shared celestial clock, limited cloud receivers, wing film trial | Moving shade, acceleration, moon handover, pause and reset. Keep physical wind. |
| S10 | Bounded caches and allocation tiers | Qualify presets. Add controls only for a real effect with a safe rebuild. |
| S11 | Fixtures and exploratory motion | S11a–f, with a real landing, low sun and night beyond the [standard tour](../../tools/godtest/PERFORMANCE_TOUR.md). |
| S12 | Player and tool guidance | Publish scope, evidence, rejected options and restore steps with each change. |

<a id="2-pre-implementation-inventory"></a>
<a id="5-techniques-and-decisions"></a>
<a id="8-reuse-free-tools-and-existing-work"></a>

## Evidence and retained decisions

| Evidence | Scope |
| --- | --- |
| [Moving God Test runs](../research/god-test/2026-12-16-shadowcore.md), [held Club study](../research/native-shadows-2026-12-16/README.md#club-in-game-comparison) | ShadowCore against Automatic. Keep the lab's [Uranio GPU study](../research/native-shadows-2026-12-16/README.md#gpu-time-on-uranio) out of game FPS claims. |
| [S01–S03 settings](../research/visual-quality-implementation/VQ-04b/S01-S03-2026-10-31/README.md), [S06 shelters](../research/visual-quality-implementation/VQ-04b/S06-shelters-2026-10-31/README.md) | First controls, ownership and caster slices. Later repairs replace their coverage descriptions. |
| [November 18 closure](../research/visual-quality-implementation/VQ-04b/shadow-audit-closure-2026-11-18/README.md) | RTX 3090 and [M1](../research/visual-quality-implementation/VQ-04b/shadow-audit-closure-2026-11-18/README.md#apple-m1-angel-19201080) cost fixtures with the aircraft rotating in place. Not landing, whole-flight or Retina evidence. |
| [NK-8a](../research/native-kernel/NK-8a/README.md), [NK-8b](../research/native-kernel/NK-8b/README.md) | Native part walk and terrain samples. [Extra macOS batch parity](../research/god-test/2026-11-28-m1-native-tour.md#native-kernel-on-macos-arm64) is open. |
| [Cooked casters](../research/visual-quality-implementation/VQ-04b/cooked-vehicle-casters.md) | Identities, rendered comparison and package checks. |
| [October 31 research](../research/shadows-2026-10-31.md), [original design](https://github.com/bultodepapas/OpenRCsimulator/blob/4780b560261364f28ac81c7f3c172f4eb4693bde/docs/plans/shadows.md#5-techniques-and-decisions) | Leads, alternatives and [licensed sources](../research/shadows-2026-10-31.md#external-sources-and-applicability). Recheck them against the current engine pin. |

The [SA-01–26 audit](https://github.com/bultodepapas/OpenRCsimulator/blob/f5d3c92059a1de0d5741619e9964449c1cb5f037/docs/research/shadow-audit-2026-11-17/findings.md) is not one closed gate:

| Findings | State |
| --- | --- |
| SA-01/24 | Projected limits and filter labels are stated. The structural limits remain. |
| SA-02/06/09/20/21 | Handoff, bounded cue direction, shared strength and wreck policy are in place. |
| SA-03/05/19 | Articulation and material eligibility are in place. Untagged parts and textured alpha remain. |
| SA-04/08 | Terrain-relative cues are in place. Nearer receivers and planar fit remain limited. |
| SA-07 | A geometric reuse bound replaced the angle threshold. Motion quality needs qualification. |
| SA-10/15/16 | Tile recovery, cloud switch and water receiver are in place. Other receivers are open. |
| SA-11/12/22/23 | Target release, collection budgets and atlas parking are in place. Disabled collection cost was measured, not removed. |
| SA-13/14 | Submitted globals and per-light state are separate. |
| SA-17 | Landing and flood shadows rejected. Other night lights are described under Lamps above. |
| SA-18 | Alpha-tested people and native field materials are in place. Wider animated and LOD coverage is open. |
| SA-25/26 | Cost fixtures exist. Moving flight, integrated Windows GPU and native Retina are open. |

**Rejected, with reasons.** Landing-light shadows darkened their own beam and bias did not repair it. Field-flood shadows added draws without a useful local result. Mask simplification and mask MSAA did not repay their cost on the tested Compatibility and M1 paths. A lower update rate is still only a motion-quality experiment. [Negative controls](../research/visual-quality-implementation/VQ-04b/shadow-audit-closure-2026-11-18/README.md#follow-up-experiments-same-day)

High's screen-space contact shadows are removed after [wall banding in GDU-11g](../research/engine-upgrade/GDU-11/implementation.md#gdu-11g--high-contact-shadow-experiment) and [stripes on grass in beta2](../research/dynamic-lighting/phase-d-2026-12-25.md#contact-shadows-of-the-engine). TAA was not an established repair.

<a id="13-targeted-c-efficiency-work"></a>

## Native helpers and conditional geometry work

**In place.** NK-8a batches part pose and visibility walks through the native kernel. NK-8b serves prepared terrain to the fixed-wing render sampler. Both keep the GDScript reference as fallback and change no simulation state.

**Proposed only.** [C01–C06](../research/shadows-2026-10-31.md#third-round-six-c-efficiency-investigations) cover geometry preparation, scheduling, import and packaging. Attribute the cost of traversal, packing, bounds, allocation, upload and GPU work before choosing a port. A first-load saving is not an FPS gain.

- **Geometry helper.** One coarse call takes immutable faces and cutoffs and returns owned faces, counts and bounds. Keep triangle order, the float64 cutoff (equality is rejected), nonfinite behavior and ordered bounds expansion. A blur port keeps accumulation order, float32 stores and mip bytes. Compare exact outputs and full binding cost over at least three alternating release pairs.
- **C03 workers** need an attributed construction hitch. Snapshot on the owner thread, bound jobs and bytes, install only for the matching world generation and clean up on reset. Never borrow scene nodes or block the frame.
- **C04 MultiMesh** needs current preparation cost and draw counts. **C05** first inspects imported shadow meshes. `ArrayMesh.shadow_mesh` needs matching positions and LODs, so a simplified silhouette needs its own caster.
- **C06** keeps its own API, precision, compiler, hash and package evidence outside the physics ABI. Keep a working reference path and refuse a missing or incompatible library. A loader fallback cannot recover a native crash.

<a id="12-deferred-research-and-completion-rule"></a>

**Deferred.** New AO ports, custom shadow algorithms, private renderers, colored transmission and volumetric self-shadowing need a demonstrated gap, maintained licensed source and their own package gates. Done means a useful, readable, measured scope with truthful settings and a working fallback.
