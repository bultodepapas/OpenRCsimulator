# ShadowCore development and qualification plan

<a id="shadows-current-behavior-and-qualification"></a>

**VQ-04b-S00–S12 · Simulator rendering · 16 December 2026**

Make ShadowCore a better choice for flying and driving in the simulator. The pilot should see where the wheels touch, which surface blocks the sun and how far the model is from the ground. Spend work on visible shadows, including those cast from outside the frame. Prove the improvement on the same vehicle, route, camera and display.

**Automatic remains the default.** ShadowCore is an experimental technique in [Graphics](#current-player-controls). Its optional C++ extension fits a light-space map. Godot still renders depth and applies shadows. The menu’s **Native** selects Godot directional maps. Native physics, the [NK-8 helpers](#native-helpers-and-conditional-geometry-work), [engine ray tracing](optional-ray-tracing.md) and the [standalone viewer](native-shadows/README.md) have separate admission rules. No menu choice launches the viewer.

[Delivery order](#delivery-order) · [Coverage matrix](#coverage-matrix) · [How to qualify a win](#qualification-protocol) · [Current implementation](#shadowcore-in-club) · [Remaining work by step](#remaining-work-and-dependencies) · [Roadmap](../../ROADMAP.md#graphics-landscape-and-readability)

## What works and what blocks promotion

| Area | In the game today | Missing proof or behavior |
| --- | --- | --- |
| Home and Club | The selected model, bench, tools and nearby scenery can share one receiver. The field has independent static, wind and optional detail maps. | Verify the background during orbit and model swaps, including the first frame after returning from an activity. Exercise unsupported layouts and retained worlds. |
| Fixed-wing flight | The Sun cue can use articulated depth. The Mustang and Twin Porter reported a C++ vehicle fit and a Club map during recovery. | Resolve the early Mustang frame-time spikes. Prove moving wheel contact, rudder shadow on the elevator, low sun and three-way occlusion through landing. |
| Other activities | Drone, car and blimp tests reported zero vehicle depth projectors and zero Club base maps at phase end. Helicopters share the planar cue and were absent from this screen. | Connect both vehicle and field ownership. Demonstrate the resulting pixels for each family before crediting a speedup. |
| Lighting | The shared screen pass takes the strongest occlusion once. It darkens the composite, including indirect light. | Attenuate only the blocked direct source. Preserve sky fill, lamps, emission and the brightness of unblocked surfaces. |
| Measurement and delivery | [God Test](../../tools/godtest/README.md#compare-in-game-shadows) can set all six options, pair techniques and record effective policy and installed maps. The portable fit works without the optional extension. | Prove coverage throughout motion, compare against both Automatic and Native, and qualify packages, displays and pilot readability. |

The [22-run screen](../research/god-test/2026-12-16-shadowcore.md) found a near tie in average FPS on the Windows Mustang while p95 and p99 worsened. The Porter improved on all three measures. Only Nitro used native physics. The [earlier held Stik](../research/native-shadows-2026-12-16/README.md#club-in-game-comparison) also exposed a lighting change outside the aircraft shadow. These are leads for investigation. No family has passed the full comparison.

## Delivery order

Start **S11a and S11b in parallel**. Build the Stik checks in S11c alongside them. Apply S11c to each family as it gains coverage. Verify lighting in S11d before accepting the optimizations in S11e. S11f closes each supported configuration separately.

Keep the Stik as the reference and exercise a second installation at each shared boundary. A failed case blocks its own claim. Save the first failing tick, view, expected result, actual result, input hashes and next discriminating check. Continue independent work on other free [hosts](../tools/test-hosts.md).

### S11a · Explain the first slow frames

**PT, VQ and NK · S00, S03, S11.** Rebuild and verify eligible native physics, recording the executed backend and the separate shadow fitter. Keep the reference run as a diagnostic control. Repeat `mustang-pass` and `porter-pass` on Windows from one frozen import. Repeat Automatic twice as an A/A control in separate runs. Use shadow pairs for Automatic → ShadowCore and the reverse order. Hold the FOV and weather fixed.

1. Keep the whole `recover` phase. Also report [the first eight seconds](../research/god-test/2026-12-16-shadowcore.md#where-the-mustang-slowed-down) and the remainder separately. Compare cold launches with warm transitions. Repeat on Metal and a weaker GPU after reproducing the workload.
2. Align the first late frame and the preceding frames with pipeline compilation, uploads, allocations, fits, dirty maps, draws, camera changes, render waits and 240 Hz catch-up. Use [frame attribution](stutter-diagnostics.md#7-attribution-and-comparison). Check observer overhead. Attribute GPU cost only where counters are available.
3. Isolate one variable per diagnostic run. Hold the caster pose, suppress one layer, then restore it. Compare a reused map against a forced redraw. Keep these controls outside the performance verdict.

**Exit.** Reproduce a cost and show that removing its cause fixes the affected tail on the same route without losing shadows. If the effect falls inside measured run variation, retain the range and a regression case. An unexplained repeatable spike blocks promotion. Preserve cold and warm results separately.

### S11b · Give every activity a vehicle and a field

**VQ, vehicle and landscape owners · S01, S04, S06, S07.** [VehicleShadowCue](../../app/render/vehicle_shadow_cue.gd) creates its carrier with `allow_depth=false`. Only [fixed-wing flight](../../app/main.gd) and [Home](../../app/ui/home_scene.gd) currently call [`bind_club_aircraft`](../../app/render/shadow_field_policy.gd). The [field manager](../../app/render/field_projected_shadows.gd) also requires a supported layout, a live carrier and nonzero light. Changing one flag cannot supply both paths.

1. Extend the shared cue and field policy. Attach once when both visual and field are ready, in staged and immediate loads. Keep the receiver alive independently of the player cue. Rebind on skin, model, field or world replacement. Detach the old owner on return, cancellation and teardown.
2. Feed the final visible pose, parts and active camera to the existing projector. Separate the planar terrain fit and blur from depth visibility. A steep bank that fades the planar fallback must still allow a valid depth shadow. Keep the airframe and field fits independent.
3. Start with FPV5 X1 and Nitro to cross two families. Then exercise the blimp, helicopter and Bisonte. Preserve each activity's distance policy and terrain owner. Verify Sun, Vertical, cue Off, technique Off, restored Automatic and missing-extension behavior. Report an unsupported layout or failed fit and retain the applicable fallback without double shadows.

**Exit.** Extend [cue tests](../../app/tests/test_vehicle_shadow_cue.gd) and [ownership tests](../../app/tests/test_shadow_ownership.gd). In a supported sunlit Club view, require one player depth projector and one Club base map with visible contributions from each. Disable each separately. Cue Off must leave the field intact. Global Off must stop managed direct shadow work. Test replacement during pause, reset and the first draw after a camera cut. Never count a detached Home or a loaded library as coverage.

### S11c · Prove coverage in motion

**VQ, CAM and God Test · S04–S07, S11.** Begin with the Stik and use the [coverage matrix](#coverage-matrix). God Test currently refuses a performance verdict on every moving phase. Give [GOD-15f](god-test-maneuvers.md#shadow-evaluation--god-15f) two separate checks.

1. **Equivalent motion.** Record accepted commands and ticks. Join each sampled draw to its interpolated pose, camera transform, projection, zoom, light and output dimensions. Freeze tolerances for pose, projected size, event alignment and sampling gaps before comparing. Match by simulation time and physical events across different render rates. Admit only verified phases in the comparator. Perturb a camera, skip a touchdown and shift an input tick to prove rejection. Keep historical runs without this evidence exploratory.
2. **Equivalent coverage.** Record receiver, expected caster, actual owner and fallback reason. Add bounded counts of fit, draw, reuse, cull and release by layer, including the reason for invalidation. Distinguish valid offscreen skips from missing visible work. Keep pixel reads and diagnostic overlays out of the timed pass.

**Exit.** Show vehicle → vehicle, vehicle → world and world → vehicle separately. Hold exposure and lighting fixed. Remove only the suspected blocker, then restore it. Compare with independent geometry or ray checks. Save full frames and synchronized masks, missing and excess pixels, contact gap, longest missing streak and the first bad frame. A removed blocker must fail the corresponding check. A valid cull must leave the visible result unchanged within the measured noise floor.

### S11d · Restore direct lighting and realistic edges

**Phase 3 implementation.** [High](../../app/render/shadow_settings.gd) places its four native cascades at 2%, 10%, 36% and 100% of ranges from 200 m up. At Club this gives 6, 30, 108 and 300 m. Short courses and two-split profiles retain their layout. The [projected mask](../../app/render/projected_shadow_mask.gdshader) stores the lowest blocker along each ray within a ±2 m band around the visual root. Its [13-sample receiver](../../app/render/projected_shadow_receiver.gdshader) tightens near contact and reaches full blur by 45 cm of clearance. This is an artistic approximation. Projected vehicle and field cues lose contrast under cloud, using a single analytic vehicle sample or a per-pixel field lookup. Vertical assistance stays independent.

**Stock material limit.** A second directional light isolated by render layers changed native shadows even at full transmission. In a fixed Ugly Stik comparison on Windows Forward+ at 1920×1080 (Godot 4.8-beta2, RTX 3090), 21,150 pixels changed by more than four levels in at least one 8-bit RGB channel. Keep the single light. For general coverage of unmodified paint and buildings, evaluate a renderer hook before direct diffuse and specular accumulation. Budget one deck projection and a cached density lookup per eligible lit fragment, an analytic fallback and no extra shadow atlas. Exclude existing shader receivers to avoid double shading. This would require maintaining and distributing engine changes across renderers. GPU cost remains unmeasured.

**Painted wing reference · S09.** Run the [receiver check](../../app/tests/check_sunbreak_receivers.gd) with the [checked runner](../tools/shared.md#one-godot-script) on a rendered display. Pass `-- --out=<new-absolute-directory>` to save the 320 × 180 crops. It positions a triangle on the Classic Red Stik wing 10 m above the strip, 17.32 m toward a 30° sun. It renders the film, runway and a separate blade clump one at a time, sampling Fair-Weather Cumulus at 766, 767.5 and 769 seconds. The clump uses the same location for comparison only. The real runway excludes tall grass.

For each crop, compare spatial shade at full light with a single sun scaled by analytic transmission at the selected point and spatial shade disabled. This reference isolates a small patch. Applying its scaled sun to the live scene would dim other objects and shade the field twice. The check allows one 8-bit level of mean absolute error in the most sun-responsive channel of each eligible pixel. It requires an incorrect vertical lookup to exceed that tolerance and the lamp plus ambient image to stay unchanged with the sun off. Use `OPENRC_CLOUD_SHADOW_MAP=0` to repeat without filtered tiles.

The stock diagnostic can pass while reporting a fully unshaded wing. Add `-- --require-wing` to reproduce that failure. Use `-- --film --require-wing --flight-builder` to test the [candidate](../../app/render/weather/stik_cloud_film.gd) through the [flight builder](../../app/render/airplane.gd). Omit `--flight-builder` to use the [stock model](../../app/aircraft/ugly_stik_model.gd) directly. Check the [synthetic projection](../../app/tests/check_sunbreak_projection.gd) separately for cached and analytic motion.

**Opt-in film · S09.** Launch with `OPENRC_STIK_CLOUD_FILM=1`. Use Club, the default Classic Red Ugly Stik, fixed daylight, Fair-Weather Cumulus, Cloud shadows On, Hard shadow softness and ray tracing off. Forward+ High with its usual extended sun keeps the original material. Other sky presets, flowing world time, custom paints and previews stay outside this trial. The [paused flight check](../../app/tests/test_stik_cloud_film.gd) covers both wings, ailerons, fallback, settings, visual restore and physical checkpoint bytes.

The [film shader](../../app/render/weather/stik_cloud_film.gdshader) reuses the atlas, normal map and cloud field. It applies transmission to direct diffuse and specular light. A direction match assumes a single solar source. Coincident lights cannot be separated. The direct response approximates stock shading, particularly Forward+ specular energy compensation. Compare lamp and ambient fill and a second light rotated 0.5° in azimuth with the sun off. Switching materials may change any channel by at most one level. Moving clouds must keep each fill control byte-identical. Check a native blocker, specular on and off, and dim aligned and grazing views with unclipped peaks and at most four levels of error per channel in the central crop.

**Native Club flight · S09.** The [off/on/off comparison](../../tools/shadows/README.md#cloud-shade-on-the-stik-wing) used Linux, Intel UHD 630, Godot 4.8 beta 2 and 1920×1080 Vulkan Forward+ High with 4× MSAA, Hard shadows and RC track off. Each launch produced 38 images and matching input, state and auxiliary traces over a 3,120-tick low pass and a separate 3,840-tick landing. First runway contact was at tick 2,004.

At tick 2,840 of the pass (−12.94° bank), 51,879 stable pixels darkened in the inspection view and 42 in the pilot view. At tick 3,120 of rollout the counts were 21,444 and 147. At first contact no stable pixel in the central inspection region darkened beyond the threshold. The counts describe the sampled images and include scenery.

**Pilot motion · S09.** The [30 Hz review](../../tools/shadows/README.md#pilot-motion-and-viewport-samples) samples the same pass and rollout at about 15–28 m. Check bank direction before revealing the material, then inspect highlights, shadow transitions and contrast with the untreated tail and fuselage. The rollout begins after touchdown.

All four visual launches matched over 180 sampled poses. In every 480 × 480 crop, enabling cloud shade changed more pixels above the four-level threshold than either repeating stock or changing the unshaded material alone. The median counts for shade were 27 in the pass and 109 during rollout. The central region includes scenery. Five rollout frames each contained one brightening pixel well above the aircraft. The change is measurable, but a benefit to pilots remains unproven.

On the same Intel configuration, three separate launches without image readbacks measured viewport GPU time with the original, experimental and original materials in order. The pass medians were 86.52, 86.48 and 86.41 ms. Rollout medians were 103.02, 104.07 and 103.68 ms. Peak renderer-reported video memory was about 1.56 GB in each launch. A 5 fps cap, cooling pauses and short capture windows leave live cost unresolved. Keep the film opt-in pending pilot scores at longer distances and [sustained measurements](game-feature-plan.md#decision-after-each-change).

**Distant banks · S09.** The [range review](../../tools/shadows/README.md#bank-direction-at-50-100-and-200-m) repeats 12 clips across four launches on the same 1080p Intel configuration. With the original seed 1253, analytic transmission at the wing vertex exceeded 99% throughout the 100 and 200 m clips. Seed 1254 gave 86.32% in all 288 samples per launch. Changing the deck preserved all 12 native flight traces and camera poses. Each final bank was about 14° at the intended range within 0.05 m.

| Target range at freeze | Projected span with auto zoom | Fixed 50° span | Frames above controls with auto zoom | Fixed 50° frames above controls |
| --- | --- | --- | --- | --- |
| 50 m | 23.6–27.9 px | 23.6–27.9 px | 48/48 | 48/48 |
| 100 m | 20.1–23.8 px | 11.8–14.0 px | 47/48 | 16/48 |
| 200 m | 20.1–23.8 px | 5.9–7.0 px | 46/48 | 0/48 |

Each count pools 24 frames per bank direction. In the center 64 × 64 pixels neither repeating stock nor changing the material alone produced a difference above four RGB levels. Median stable darkening with auto zoom covered just two pixels at 50 and 100 m and one at 200 m. Both modes reached 50° at the near range. The distant auto-zoom crops lose ground context. These sky-backed clips cannot establish a pilot benefit. Keep the material opt-in and avoid extending coverage pending blind responses and live measurements.

**VQ, GDU and sky/material owners · S03, S05, S09.** Prototype on one painted wing and one runway patch before extending to scenery. Follow the [direct-light contract](native-shadows/lighting.md#one-direct-light-evaluation). Apply visibility to the selected primary light's linear diffuse and specular response before exposure. Hold ambient, bounce, emission, fog, other lights and spatial cloud shade separate. Preserve one owner per light and receiver. If a renderer cannot separate these terms, label the current composite approximation and retain Automatic.

Test hard shadows first. Validate the light direction, depth precision and thin geometry before tuning bias. Compare the current fixed biases with a bounded texel- and slope-aware candidate. Then test whether softness grows plausibly with blocker separation while contact stays sharp. Compare against a sampled sun reference. Four depth taps alone do not establish a physical penumbra.

**Exit.** Preserve unblocked patches, emissive markers and sky-lit underwings. Check the grass away from the model when switching techniques. Reject light leaks, disconnected wheels, acne, transparent rectangles and false double shadows. Repeat at noon, low sun, twilight, moonlit and moonless night, with moving clouds and with zero direct beam. Require both the [visual checks](#qualification-protocol) and a measured budget for each filter.

### S11e · Spend work where it changes the image

**VQ, CAM and PT · S03, S06, S10.** Use the S11a profile and S11c controls. Begin with work that has no visible contribution. Optimize one measured cost at a time and repeat after the lighting change.

1. **Visibility.** Start with the [existing swept bounds](../../app/render/shadow_core.gd). Intersect the possible shadow along the light with receiver bounds, camera range and every contributing view. Include filter support, articulated motion, reflections and magnification. Keep uncertain cases. Never cull solely on caster distance or whether the caster is onscreen.
2. **Importance.** Estimate the largest projected shadow footprint across views in output pixels. Use actual projection matrices for perspective, zoom and orthographic views. Rank optional detail by visible area, contrast and measured update cost. Protect wheel contact, moving controls, pilot orientation and nearby obstacles even when thin. Test separate enter/leave thresholds to prevent popping. A cut or rapid approach must restore detail on the first visible draw.
3. **Reuse and memory.** Track changes to geometry, light, pose, deformation, visibility, fit and resolution independently. Keep receiver-only changes cheap. Compare tighter dirty regions or static cells against the existing shared field map only if redraws dominate. Bound target pixels, allocations and retained bytes per tier. Avoid scene walks, mesh rebuilds and GPU readback in the frame loop.
4. **Execution.** If receiver shading dominates, test conservative screen bounds and skip empty layers. If CPU fitting or collection dominates, measure one [coarse C++ operation](#native-helpers-and-conditional-geometry-work) including transfer costs. Preserve the reference path. Reject cadence reductions that lose moving detail.

**Exit.** Compare against the same unculled or forced-refresh reference across a close pass, distant view, sudden cut, low sun and worst visible crowd. Report saved draws, pixels, CPU/GPU time and memory alongside image error and whole-frame tails. Keep only wins that survive the combined preset. A lower setting that omits visible detail is a separately labeled trade-off.

### S11f · Qualify and ship by configuration

**VQ, UI, DT and QA · S02, S10–S12.** Apply the [qualification protocol](#qualification-protocol) per renderer, tier, display and vehicle scope. Exercise supported Windows, Linux and macOS packages with the intended architecture and pinned engine. Verify the extension build and load, portable fit, missing or incompatible library, denied resources and recovery to Automatic. Preserve saved overrides and the current package until rollback is verified.

**Exit.** Publish a supported configuration table with actual routes, image and timing evidence, limitations and rollback. Mark each row experimental, qualified alternative or recommended. Require functional, visual, performance, package and pilot evidence for a recommendation. A change to Automatic needs its own [graphics decision](../decisions/graphics-policy.md#one-owner-and-one-strength-for-direct-shadows). The standalone viewer retains its [own gates](native-shadows/work-packages.md).

## Coverage matrix

Test on the real Club first. Build the full roster from the current [catalog](../../tools/godtest/catalog.py) and selectable installations. Record tested, missing, unsupported and fallback cases per model, skin, activity, camera and quality tier. Recheck a shared change across families. A tested example cannot qualify every variant.

| Route | Required observations |
| --- | --- |
| Home → flight → Home | Selected aircraft on the bench, tools, shelf, deck and background pits, clubhouse and parking. Orbit, swap sizes, change settings, launch, pause, return and repeat. Isolate the model, bench and background separately. |
| Ugly Stik reference | Taxi, lift, circuit, real low approach, wheel contact and stop in both directions. Move only the rudder and check the elevator. Follow every tire and strut through contact and separation. Crash, detach, pause, repair and relaunch. |
| Other fixed-wing | Mustang and Twin Porter recovery plus a real landing. Extra roll and full deflection, Corsair folds and retracts, Avanti fast pass and an electric installation. Include thin parts, gear doors, multiple engines, custom finishes and scaled Workshop previews. |
| Drone and helicopter | Hover, bank, rapid FPV approach, chase and external inspection. Verify body, arms, rotor hubs, parked blades, spin-to-blur transitions, main and tail rotors and landing skids. Check both the offscreen vehicle shadow in FPV and self-shadow externally. |
| Nitro and Bisonte | Runway and track, chase and onboard views where available, steering, suspension, ramp, jump, touchdown and braking. Check tires, body, underside, course and nearby fences. Record actual simulation pace. |
| Blimp | Cruise, turn, low pass, skin swap and recovery. Check envelope → gondola, fins, shafts, moving propellers, large bounds and ground footprint. |
| Club and other worlds | Buildings, shelters, parked aircraft, vehicles, people, fences, poles, flag, windsock, trees, near grass and companions. Include wind, damage, repair, roofs, slopes, shoreline, lake reflection and a switch to another landscape. Identify unsupported receivers and preserve fallback. |

Use pilot view with and without autozoom, FPV, chase, orbit, actual overhead/orthographic and secondary views where supported. Include abrupt cuts and continuous approaches. A hidden caster can still matter on a visible receiver. A visible object may have no shadow in view.

<a id="10-acceptance-matrix"></a>
<a id="11-verification-tools-and-first-implementation-packet"></a>

## Qualification protocol

### Compare the right things

| Control | Question | Required interpretation |
| --- | --- | --- |
| Automatic vs ShadowCore | Is switching worthwhile for the player? | Preserve the usual mixed policy, settings and complete workload. Report any difference in coverage, lighting or effective quality. |
| Native vs ShadowCore | Does ShadowCore beat Godot directional shadows? | Confirm a casting directional light and actual range, filters, atlas and caster set. Match the required visible result. A fallback to Projected invalidates this comparison. |
| Off, Projected and individual layer removals | Where does the work go and what disappears? | Keep cloud shade independent. Use Off to estimate incremental cost. Isolate the player, field, wind, bench, grass and traffic in diagnostic passes. Cheaper missing shadows earn no performance credit. |

Use [God Test shadow pairs](../../tools/godtest/README.md#compare-in-game-shadows) and the [shadow cost matrix](../../tools/shadows/README.md#shadow-cost-matrix). Verify requested, persisted and effective policy, active light, fitter, installed layers and the actual physics backend. A phase-end count measures installation only.

Require identical source and import hashes and `host_check=matched` or independent proof of the same machine and boot. Reject different hosts or boots. The [comparator](../../tools/godtest/analysis.py) can accept a transition with unavailable host identity. Keep that result exploratory without independent proof. A valid loading comparison does not qualify motion. Keep `eligible=false` on adaptive paths until accepted poses, camera, timing and coverage match. Use a fixed tape or a separately verified equivalent route for the verdict.

### Freeze the run

- Follow [VQ-01c/d](global-performance-visual-quality.md#baseline-protocol). Use one idle host per benchmark. Freeze engine, source, imported assets, extension, driver, power, audio, observers, supported production physics, accepted inputs, field, time, weather, camera, AA, exposure and reconstruction. Recheck a second installation and both clear and cloud-bearing skies. Keep headless, source, package and physical display evidence distinct.
- Screen Windows and Linux at 1920×1080 first, then higher resolutions and 720p last. Include a discrete GPU and an integrated device such as Primis. Exercise Forward+, Mobile and Compatibility on supported routes. On Apple Silicon Retina require full-screen native output and native-size 3D after MetalFX where available. Record window, viewport, drawable, internal and reconstructed dimensions independently.
- Measure A/A variation and observer cost first. Use at least three alternating pairs, 10 s warmup and 60 s measured per arm. Separate uncapped throughput from intended cap/VSync. Loading needs five cold and five warm observations per variant. Follow the stricter [Apple protocol](apple-silicon-performance.md#campaign-protocol-and-acceptance-budgets) with at least five pairs, 30 s warmup, 120 s measured and separate sustained runs. Respect [companion limits](../AI-FLIGHT-COMPANIONS.md#current-admission).
- Keep cold preparation, reflection and bake costs, first controlled seconds and steady motion separate. Report per-run p50/p95/p99, 1% low, worst bursts, time over budget, sim/wall, CPU and GPU timing, draws, primitives, layer updates, peak and retained memory. Keep overlapping root and offscreen timers separate. Label unavailable counters. Capture images and traces outside timed runs.

### Accept or reject

1. **Correctness.** No change to accepted simulation state, 240 Hz stepping, physical contacts, weather or replay identity. Require matching visible occluders, receivers and motion across the declared scope. Include 30/60/120/144 Hz where supported. Reject new leaks, double edges, bands, floating contacts, stale frames or foliage rectangles. Freeze a close wheel/skid fixture before adopting the proposed ≤2 output pixel gap at 1080p.
2. **Realism and readability.** Check the [lit-patch energy oracle](../../tools/graphics/README.md), markings, orientation against sky, terrain and trees, and touchdown judgments. Use randomized normal-speed clips and pilot review at 20/50/100 m and the farther accepted range. Establish A/A noise, align motion and disocclusions and include deliberate flicker. [Per-frame differences](../research/shadows-2026-10-31.md#i15--image-differences-versus-temporal-shadow-stability) alone cannot score temporal stability. A realism claim needs a named visual defect improved against an independent reference.
3. **Performance.** Apply the [whole-profile gates](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c). At 60 Hz target process-loop p95 ≤18 ms, p99 ≤25 ms and active sim/wall 0.99–1.01. Explain recurring intervals above 50 ms. The +0.5 ms p95 allowance covers all added graphics together. The historical ≤2 ms GPU-p95 idea is only a hypothesis.
4. **Advantage.** Before running, name the baseline, scope, regression limits and primary metric for the measured bottleneck. Require at least 5% improvement in the affected complete workload beyond A/A and observer variation, or remove a named reproducible hitch or memory defect. A reduction in whole-frame GPU time or peak memory can count as an efficiency gain even on a CPU-limited route. Report paired differences, spread and the worst case. Reject material regressions in p95, p99, loading, memory or any required view. A tie may qualify an alternative. Recommend ShadowCore over both routes only after beating each on the declared metric or defect and demonstrating a visual benefit.
5. **Release.** Recheck the full profile, settings, package and rollback. Cover 20 warm Home/Fly/Workshop/reset transitions, retained-world reattachment, damage, field swaps, shutdown and long-session stability. Apply [desktop release gates](../DESKTOP-DELIVERY-PLAN.md#accepted-step-register) separately. Record failures beside passes. Unsupported routes keep their known fallback.

Use the [checked runner](../tools/shared.md#one-godot-script) for affected settings, ownership, field, wind, projected geometry, blur, wreck, landscape, native helper and vehicle checks. Renew rendered proof when a dependency changes. The legacy `vq04a_verify.py` needs its documented pre-feature baseline. [Graphics tools](../tools/graphics.md) · [Debug bridge](../../tools/debug/README.md)

<a id="6-more-useful-settings"></a>
<a id="7-candidate-quality-tiers-and-budgets"></a>

## Current player controls

In Home or Pause, open **Settings → Graphics → Details**. Select **ShadowCore** and set the aircraft cue to Automatic or Sun. Preview live, then keep or revert without restarting. Select Automatic to restore the usual mix. **Restore shadow defaults** resets only the six fields below. Restore graphics defaults uses the [GPU recommendation](automatic-graphics.md). [Settings](../../app/ui/settings_screen.gd) · [Persistence](../../app/app_state/display_preferences.gd)

| Control | Implemented choices and boundary |
| --- | --- |
| Quality | Current follows the active graphics profile. Low, Medium, High and Ultra select explicit allocations. [ShadowCore budgets](#shadowcore-in-club) are independent of the directional atlas. |
| Technique | Auto mixes directional maps with selected projections. Native suppresses managed projections and cues. Unsupported Native falls back to Projected with a reason. Projected supplies ground cues without aircraft self-shadow or roof reception. ShadowCore replaces selected projections with depth. Off stops all managed direct shadows. AO, lighting and cloud shade remain independent. |
| Aircraft cue | Auto, Sun, Vertical or Off. Vertical is a pilot aid. The global technique can suppress it. Fixed-wing flight also has a local choice. |
| Distance | Auto retains the native light range or uses the ShadowCore tier. Near, Field and Far request 100, 300 and 600 m respectively. Check activity caps in the light receipts. |
| Softness | Auto preserves the registered native light angle. Hard zeros it to disable PCSS. Soft selects PCF or the High profile's solar PCSS. ShadowCore filters independently. Projected blur is unchanged. |
| Cloud shadows | Off releases the spatial shade tiles for registered ground, near grass and lake water. Clouds remain visible and weather is unchanged. |

[ShadowSettings](../../app/render/shadow_settings.gd) owns normalization, capability reasons and global directional allocation. Low/Medium use 2048²/4096², 16-bit, two cascades. High/Ultra use 4096²/8192², 32-bit, four cascades. Current High retains 8192²/four cascades and the profile's 0.53° solar softness. Native-disabled routes park the global atlas at 256²/16-bit and restore the requested allocation before lights cast again. Four cascades share one atlas. Depth alone is `size² × bytes-per-depth`. An 8192² atlas is nominally 128/256 MiB for 16/32-bit, before other buffers. This arithmetic and `applied_global()` describe requested/submitted allocation, not measured VRAM.

`light_receipts()` records registered lights' state, source veto and activity distance cap. Headless configuration is not a rendered receipt. Only the process-wide owner commits atlas/filter changes. Worlds register their light and consume policy revisions. Keep retained previews and detached/re-entered worlds from overwriting flight's allocation. [High profile](../../app/render/high_graphics_profile.gd)

## ShadowCore in Club

**Current** uses High on the active Forward+ High graphics profile and Medium otherwise. The following are [quality budgets](../../app/render/shadow_settings.gd), in pixels per side. They describe work enabled, without a frame-rate guarantee.

| Quality | Player | Club | Each wind cue | Per airborne companion | Near grass | Auto distance | Auto filter |
| --- | ---: | ---: | ---: | ---: | --- | ---: | --- |
| Low | 512 | 1024 | 192 | Off | Off | 100 m | Hard |
| Medium | 768 | 1536 | 256 | 256 | Off | 300 m | Soft |
| High | 1024 | 2048 | 384 | 384 | 1024 within 10 m | 300 m | Soft |
| Ultra | 1536 | 3072 | 512 | 512 | 1536 within 15 m | 600 m | Soft |

- **Distance and visibility.** Shade fades over the last 15% of the selected camera range. The [visibility test](../../app/render/shadow_core.gd) sweeps each articulated box along the light ray. It keeps the travel interval shared by the camera range and all six view planes. An offscreen wing can still shade the runway, a roof or a lower surface. The flight player gets a second check after a late camera cut. With a [planar lake reflector](../../app/render/lake/lake_planar_reflection.gd) installed, the main view alone cannot rule out a shadow.
- **Reuse.** Changing intensity, range or filtering preserves valid depth maps. A change in pose, visible parts, light direction or map resolution can require a new draw. The shared screen pass stops when neither the aircraft, the field nor any detail layer can contribute. Moving between the aircraft and field receivers reuses the current grass map.
- **Home.** The [selected model](../../app/ui/home_scene.gd) and [workbench](../../app/ui/home_workbench.gd) each use the Player resolution and share one screen pass. The table map borrows the complete opaque mesh, including the hand tools, shelf and field kit. Its 1.5 mm depth bias preserves small details. The wide Club map retains 65 mm. In Club, Home also binds the flight field policy to the scenery behind the model. The three maps share a receiver and use the strongest shadow at a pixel. The camera orbit reuses valid maps. Changing models can resize or release the bench while the Club remains. Vertical keeps its planar silhouette on the deck. Disabling the aircraft cue leaves the other layers active. Other landscapes keep their existing background shadows.
- **Club.** The [field pass](../../app/render/shadow_core_field.gd) covers the pilot stations, flightline barrier, shelters, buildings, parked aircraft, pit equipment, people, cars, trees and shrubs in a 124 × 88 m area around the pilot line and car park. Meshes and instance buffers are shared. Changes to the light fit, visibility and damage invalidate the cache. The light poles, floodlight housings, runway marker posts and solid campfire base share that cache. The combined crossarm and marker mesh can extend the light fit to the runway edge. On a dirty draw, each fixture group waits for a potentially visible shadow. A camera cut can add a missing group without evicting the others. Incompatible shared population layouts retain the previous field projections.
- **Wind.** [Independent depth maps](../../app/render/shadow_core_wind.gd) follow the Club flag and windsock. The flag uses the visible cloth grid and folds. The windsock uses the same sleeve deformation, basket rotation and mast as the visible model. Its previous planar projector yields while ShadowCore owns it. Each map reuses a held pose and releases its target outside the possible shadow view. The cloth can be offscreen while its shadow is visible.
- **Details.** [Companions and grass](../../app/render/shadow_core_detail.gd) have separate targets. Up to three admitted airborne Stiks use their visible models. Imported near-grass batches use a camera-local map snapped to 2 m increments within reach of the pilot area. Turning toward the sky or flying out of reach releases the large grass target. The runway meadow, distant terrain props, wrecks and Workshop previews have no new depth pass. Vegetation and people use static poses, including with experimental grass wind.
- **Composition.** The [projector](../../app/render/projected_shadow.gd) follows the articulated player model. Vertical retains the planar aid and Off hides the aircraft cue. Set the global technique to Off to stop all ShadowCore maps. The [screen pass](../../app/render/shadow_core_receiver.gdshader) takes the strongest occlusion on opaque receivers. Soft blends four depth comparisons. Hard uses one. Both darken composite colour including indirect light. Godot directional maps are disabled.
- **Fitter.** The menu shows **C++** for [one shared cascade fit](../../native/apps/shadow_core/extension.cpp) per map or **GDScript** for the conservative sphere when the optional library is absent. The GPU passes are shared. Check moving contact, low sun, wind deformation and frame times before changing defaults.

For a source checkout with the [pinned kernel bindings](../../research/native-kernel/README.md) already built, run `python3 native/tools/build_shadow_core.py` from the root. Supply `--bindings <godot-cpp>` for a custom build location. The [installer](../../native/tools/build_shadow_core.py) writes a host-specific extension under `app/native/shadow_core/`. Release packages do not yet include it.

For the [Home showcase check](../../app/tests/test_home_showcase.gd), use the [checked runner](../tools/shared.md#one-godot-script) on a real renderer with `--resolution 1920x1080 --script res://tests/test_home_showcase.gd -- --out=<existing-directory> --require-native`. Compare `automatic` to `menu` for the complete technique change. Each `_without` control holds the camera and removes one layer. The opening menu, orbit, pits, clubhouse and parking views isolate the static Club map. The deck isolates the aircraft. Tools, shelf and ground isolate the bench. Omit `--require-native` to allow the portable fit.

Run [the rendered Club check](../../app/tests/check_shadow_core_club.gd) with the [checked runner](../tools/shared.md#one-godot-script), a real renderer, `--resolution 1920x1080 --script res://tests/check_shadow_core_club.gd -- --require-native` and optionally `--out=<existing-directory>`. Add `--companions=1` after `--` on a [qualified checkout](../AI-FLIGHT-COMPANIONS.md#current-admission) to check an offscreen aircraft casting into view. The check saves High, compares six Club views, isolates fourteen static caster groups (including the shed and pavilion roofs and the cells containing their walls), breaks and repairs a shelter, exercises live settings and resumes flight. After flight it holds the simulation and applies two seconds of crosswind to the visual cues. Compare `flag` and `sock` with their `_without` controls. The `_overview` views include both object and shadow. Held Stik poses test the first rendered frame after a cut from distant FPV to nearby FPV and chase. The companion case also checks a traffic-only view and an empty view. Compare each view against `_automatic` for the default technique or `_without` to isolate the Club receiver. Omit `--require-native` in a checkout without the extension to exercise the portable fit.

<a id="3-ownership-and-architecture"></a>
<a id="4-coverage-every-relevant-shadow-family"></a>

## Rendering ownership and limits

**Fixed-wing cue.** [Shadow](../../app/render/shadow.gd) combines an isolated mesh mask with a planar receiver. In Auto, a casting world light owns the aircraft shadow nearby. The Sun cue enters across the native fade band at its footprint, using the complement `smoothstep(fade_start × range, range, view_depth)`. Beyond it, the cue owns the ground shadow. [Flight](../../app/main.gd) resolves the current camera and magnifier ownership before applying the cue. It can skip terrain sampling under native coverage only when the entire possible footprint depth range stays inside the near region. Vertical is exempt as an aid, but Native and Off still suppress the projected route. The cue's light direction is bounded to at least 12° elevation, so it can separate from the native shadow within the low-sun handoff band. It cannot supply self-occlusion.

**Other vehicles.** The [vehicle cue](../../app/render/vehicle_shadow_cue.gd) covers helicopter, truck, quad and blimp only when projection is enabled and native maps are disabled, including under ShadowCore. After the camera moves, the [projector](../../app/render/projected_shadow.gd) checks the entire terrain-relative receiver including the blur border. A dirty mask outside the view waits until the next visible pose. Static field projectors and the fixed-wing planar aid keep their existing update rules. [Vehicle checks](../../app/tests/test_vehicle_shadow_cue.gd) cover a moving truck and quad, camera cuts and a secondary view.

**[Wreck planes](../../app/render/crash/wreck.gd)** are direct-shadow stand-ins, scaled by celestial strength and each fragment's current handoff at its flat receiver. Sleeping fragments follow the camera during pause. Zero celestial strength suppresses them. Flowing moonlit time can have nonzero strength. Fixed and flowing sunlight use the [sky table's disc-beam rule](../../app/render/world/sky_state.gd), not sun energy multiplied a second time. Ambient contact darkening belongs to AO.

**Geometry and coverage.** [ProjectedShadow](../../app/render/projected_shadow.gd) collects bind-time geometry and follows `*_hinge` or explicitly tagged articulated parts. Known folds, mechanisms and gear retraction are tagged before binding. Untagged procedural motion and geometry hidden at bind can remain absent. Wheel spin is not a new silhouette simulation. Tagged rotor blades follow their actual angle and blur visibility. Stopped or slow blades can cast. Blurred blades stay hidden. Hubs, blur copies and untagged rotor geometry stay excluded. The [blimp test](../../app/tests/test_airship_presentation.gd) checks the four rotating shafts with each skin.

Aircraft masks respect native caster eligibility per surface, including cast-shadow Off and blended canopies. Uniform scissor/hash coverage is approximated. Textured alpha is still solid in this mask. Native field casters retain their actual material coverage and vertex deformation. The [Corsair imported-LOD proxy](../../app/render/aircraft_shadow_proxy.gd) is narrowly admitted by stock context, asset/manifest, livery, engine and Compatibility identity. Full collection remains its fallback.

**Automatic stock vehicle casters.** The C++ cooker produces position-only indexed meshes for the stock Jensen Ugly Stik and ION R5. At bind time the renderer matches the filtered triangle stream of each rigid part, including its local placement, before uploading it. A match supplies the smaller mesh and its original bounds. An unmatched part uses its full geometry. Live hinge poses, rotor visibility and redraw decisions use the same inputs in both paths. Set `OPENRC_AIRCRAFT_SHADOW_PROXY=cooked` or `full` at launch to compare them. Automatic selection uses the cooked casters for both eligible stock models. [Runtime selector](../../app/render/cooked_shadow_caster.gd) · [Cook and reproduction](../../tools/shadows/README.md#offline-vehicle-caster-cook)

**Receivers.** `Shadow.receiving_ground()` reads the session terrain along the light, refines height and fades a planar cue as sampled height deviation grows from 0.15 to 0.6 m. It does not fit a tilted receiving plane or query a nearer roof/object. Missing terrain queries keep the historical flat fallback. This approximation is not a general terrain/obstacle shadow solution. [Flight integration](../../app/main.gd)

**Field and cloud paths.** [Field projection](../../app/render/field_projected_shadows.gd) keeps at most 16 maps and 8,388,608 target pixels, with a 100 m scenery selection radius and bounded target sizes. It stops collecting when the minimum remaining target cannot fit. Only explicit Native lets the [field policy](../../app/render/shadow_field_policy.gd) add eligible in-range population batches, selected scenery and at most two shelters. Auto preserves projected field coverage for sources without native casters. Exclusions report material/range/budget reasons. Trees and grass keep their own visible/caster owners. A global technique does not make every plant cast.

[Atmosphere](../../app/render/atmosphere.gd) shares [one directional transmission function](../../app/render/cloud_sunlight.gdshaderinc) across ground, near grass, [water](../../app/render/lake/water.gdshader), countryside surfaces and distant ridges. Only the lowest eligible deck casts. Stock vehicle, building and tree materials retain their original lighting. The [four-tile cache](../../app/render/cloud_shadow_map.gd) reclaims unreferenced entries and retries refused consumers. Failed or pending tiles keep the analytic path. Weather and cloud transport retain their accepted clock and identity.

**Bounded work.** The mask cache bounds projected corner displacement by half the blur, capped at 4 cm, or one coarser mask texel. Pose/visibility/scale changes still participate. Hidden field projectors release the full target to the engine's 2×2 minimum and rebuild it on reveal. Aircraft cues retain their small target. Disabling the aircraft cue defers renderer nodes, but still captures bind-time geometry. Collecting later could observe mutated Timber geometry. Keep this CPU/memory cost distinct from disabled GPU work.

<a id="next-shadow-and-light-work-evaluated-2026-11-18"></a>
<a id="9-implementation-sequence"></a>

## Remaining work and dependencies

The [delivery order](#delivery-order) coordinates these standing contracts. Close a step only for its verified scope. UI owns settings, VQ owns the common renderer, vehicle and landscape owners supply geometry, FW/TOD/SUN supply accepted lighting, CAM owns views, GDU and DT own platform boundaries, and PT owns measurements.

| Step | Implemented or decided | Remaining work |
| --- | --- | --- |
| S00 | Source inventory and fixture baselines | Renew the light, caster, receiver, policy and cold/active cost inventory on the candidate. |
| S01 | Global resolver and aircraft handoff | Verify ownership across retained previews, re-entry, light veto and fallback. |
| S02 | Six settings, reset, persistence and live preview | Exercise malformed files, repeated Keep/Revert, exported relaunch, direct launch, focus, translations and large text. Protect unrelated settings. |
| S03 | Atlas, range and filter choices | Vary one allocation, cascade, range, bias or filter at fixed AA and exposure. Check split blends and camera changes. |
| S04 | Tagged articulation, stopped blades and limited proxies | Resolve hidden-at-bind and untagged detail without rebuilding geometry per frame. Run the vehicle matrix. |
| S05 | Celestial strength and separate Vertical aid | Verify contact and penumbra. Budget Standard AO separately and preserve High's ambient treatment. |
| S06 | Bounded field casters, shelters and cutout people | Verify vegetation, people, texture alpha, mips, wind, shadow LOD and bounds with asset owners. |
| S07 | Terrain sampling and planar fade | Prefer valid depth receivers. Declare limits and fallback where only a ground approximation exists. |
| S08 | Local shadows rejected for current lamps | Reopen for one useful [night light](night-flight-lighting.md). Price selection, atlas and rebuilds before comparing one, two or four lights. The decorative aircraft allocator cannot budget the whole field. |
| S09 | Shared celestial clock and limited cloud receivers | Verify moving shade, acceleration, moon handover, pause and reset. Preserve physical wind. |
| S10 | Bounded caches and allocation tiers | Qualify presets. Require a real effect, capability label and safe rebuild before adding controls or a custom classification. |
| S11 | Fixtures and exploratory motion | Complete S11a–f. Add actual landing, low sun and night beyond the [standard tour](../../tools/godtest/PERFORMANCE_TOUR.md). |
| S12 | Player and tool guidance | Publish scope, evidence, rejected options and restoration steps alongside each accepted change. |

<a id="2-pre-implementation-inventory"></a>
<a id="5-techniques-and-decisions"></a>
<a id="8-reuse-free-tools-and-existing-work"></a>

## Evidence and retained decisions

Start with the [moving God Test runs](../research/god-test/2026-12-16-shadowcore.md) and the separate [held Club experiment](../research/native-shadows-2026-12-16/README.md#club-in-game-comparison). Keep the standalone [Uranio GPU study](../research/native-shadows-2026-12-16/README.md#gpu-time-on-uranio) outside game FPS comparisons.

The [October 31 source/research ledger](../research/shadows-2026-10-31.md) records the 4.8-beta1 planning snapshot, including uncommitted inputs. It supplies research leads, not the current pin. The [original expanded design](https://github.com/bultodepapas/OpenRCsimulator/blob/4780b560261364f28ac81c7f3c172f4eb4693bde/docs/plans/shadows.md#5-techniques-and-decisions) retains detailed experiments and alternative controls. Recheck engine applicability before adopting one.

| Evidence | Scope and consequence |
| --- | --- |
| [S01–S03 settings](../research/visual-quality-implementation/VQ-04b/S01-S03-2026-10-31/README.md) and [S06 shelters](../research/visual-quality-implementation/VQ-04b/S06-shelters-2026-10-31/README.md) | Initial controls, ownership and bounded caster slices. Later audit repairs supersede their earlier combined-coverage and opaque-only descriptions. |
| [November 18 closure](../research/visual-quality-implementation/VQ-04b/shadow-audit-closure-2026-11-18/README.md) | RTX 3090 Windows, Compatibility and Forward+, 1080p/1440p/4K cost fixtures. The aircraft rotates in place. The pavilion is static. Three repeats at 1080p, two at larger sizes, short windows after warmup. These are not takeoff/landing or whole-flight tail measurements. |
| [ANGEL M1 screen](../research/visual-quality-implementation/VQ-04b/shadow-audit-closure-2026-11-18/README.md#apple-m1-angel-19201080) | Separate 1080p Mobile/Metal and Forward+/Metal fixtures. Overlapping per-viewport GPU timers cannot be added. The verdict uses per-run median wall time. It does not qualify native Retina output, physical presentation or pilot readability. |
| [NK-8a part walk](../research/native-kernel/NK-8a/README.md) and [NK-8b terrain samples](../research/native-kernel/NK-8b/README.md) | Implemented native presentation helpers with Windows equality/component evidence. These differ from the proposed geometry-preparation port below. The [November 28 M1 tour](../research/god-test/2026-11-28-m1-native-tour.md#native-kernel-on-macos-arm64) explicitly leaves additional batch parity open where direct probes skip. |
| [Cooked Stik and ION R5 casters](../research/visual-quality-implementation/VQ-04b/cooked-vehicle-casters.md) | Per-carrier geometry, cooked resource identities, rendered comparison procedure and packaging checks. |

The [SA-01–26 audit](https://github.com/bultodepapas/OpenRCsimulator/blob/f5d3c92059a1de0d5741619e9964449c1cb5f037/docs/research/shadow-audit-2026-11-17/findings.md) is not one blanket completed gate. The table tracks each finding.

| Findings | Implemented response or retained limitation |
| --- | --- |
| SA-01/24 | Truthful Projected self-shadow/receiver limitation and resolved filter labels. Structural limitations remain. |
| SA-02/06/09/20/21 | Aircraft handoff, bounded cue direction, shared strength and wreck-light policy. Retain Vertical as an aid and moonlight behavior. |
| SA-03/05/19 | Articulation and material/rotor eligibility. Untagged/hidden geometry and textured-alpha mask limitations remain. |
| SA-04/08 | Terrain-relative aircraft/vehicle cues. Nearer receivers and planar fit remain limited. |
| SA-07 | Geometric mask reuse bound replaces the old angle-only threshold. Motion quality still needs qualification. |
| SA-10/15/16 | Tile recovery, independent cloud switch and water receiver. Remaining receiver families are open. |
| SA-11/12/22/23 | Hidden target release, collection budgets, atlas parking and bind-time geometry retention. Disabled collection was measured, not removed. |
| SA-13/14 | Submitted globals and actual per-light state are reported separately. |
| SA-17 | Landing-light and field-flood shadow experiments rejected. A useful localized night-light case remains conditional. |
| SA-18 | Alpha-tested people and admitted non-blending native field materials are implemented. Wider animated/LOD coverage remains open. |
| SA-25/26 | Cost producer and device-scoped fixtures exist. Moving-flight, integrated Windows GPU and native Retina gates remain open. |

**Rejected options and reopening conditions.** Landing-light shadows broadly darkened their own airframe-occluded beam. Changing bias did not repair it. Field-flood shadows added draws without a useful localized result. Reopen S08 only for a demonstrated hangar/pit/night case. Mask simplification and MSAA changes did not justify their cost on the tested Compatibility/M1 paths. The initial vertex-bound interpretation was not confirmed by the later experiments. A cadence limit remains a motion-quality experiment. [Closure and negative controls](../research/visual-quality-implementation/VQ-04b/shadow-audit-closure-2026-11-18/README.md#follow-up-experiments-same-day)

High's screen-space contact configuration remains default-off after [GDU-11g wall banding](../research/engine-upgrade/GDU-11/implementation.md#gdu-11g--high-contact-shadow-experiment). TAA was not an established repair. Keep AO, contact rays, exposure, native maps and cue opacity independently reviewable. A light recipient mask is not an arbitrary caster/receiver matrix. The [ownership decision](../decisions/graphics-policy.md#one-owner-and-one-strength-for-direct-shadows) rejects doubled full-strength routes.

<a id="13-targeted-c-efficiency-work"></a>

## Native helpers and conditional geometry work

**Implemented.** NK-8a batches part pose/visibility walks through the existing native kernel, retaining `_part_pose`/`_part_visible` as the GDScript reference and fallback. It rebinds on part revision and retains rest/gone-node semantics. NK-8b serves matching prepared terrain to the fixed-wing render sampler, with reference fallback for unsupported inputs. Neither changes simulation ownership. The evidence above owns their measured component gains and platform limits.

**Still proposed.** The [C01–C06 investigations](../research/shadows-2026-10-31.md#third-round-six-c-efficiency-investigations) concern geometry preparation, scheduling, import and packaging. `Projected.collect()` already uses native packed transforms/appends and ordered accepted-triangle runs. The separate fallback `Shadow.silhouette()` caches its blurred image bytes. Attribute current traversal, packing, cutoff/bounds, allocations, mesh upload and GPU work before selecting another port. A first-load saving is not an FPS gain.

A geometry helper would take immutable transformed faces and cutoff parameters in one coarse call and return independently owned faces/counts/bounds. Preserve triangle order, float64 scalar cutoff (triangles at equality are rejected), nonfinite behavior, rendering-vector precision and ordered bounds expansion, including appended population vertices. Existing owners select sources and install results. Compare exact outputs and full binding/loading cost, including boundary overhead. Any blur port must preserve accumulation order, float32 stores and image/mip bytes. Use at least three alternating release-build process pairs. Hold shaders and quality fixed for a CPU-only comparison.

Retain a working reference path and missing/incompatible-library refusal. C06's proposed geometry helper has its own API/precision/compiler/hash/package evidence and stays outside the physical evaluator ABI. Existing kernel helpers do not qualify a new RenderingServer ABI or every OS. A custom engine or renderer needs matching editor/export builds and an upgrade owner. A loader fallback cannot recover an arbitrary native crash.

Only an attributed construction hitch justifies C03 workers. Snapshot on the owner thread, bound jobs/bytes, compute on CPU data, install only for the matching world/source generation, and reap tasks on reset/teardown. Never borrow scene nodes or immediately block the frame waiting for the job. C04 MultiMesh work needs current instance-preparation cost plus draw-count evidence. C05 first inspects imported shadow meshes. `ArrayMesh.shadow_mesh` needs matching positions/LODs, so a silhouette simplification requires a separate qualified caster. Alpha, deformation and asset provenance must survive regeneration.

<a id="12-deferred-research-and-completion-rule"></a>

The [research ledger](../research/shadows-2026-10-31.md#external-sources-and-applicability) retains RenderDoc/FLIP, XeGTAO/CACAO, meshoptimizer, vendor profilers and official/far-shadow examples with applicability and licenses. Reuse current engine/import/tool paths first. New AO ports, custom shadow algorithms, private renderers, ray tracing, colored transmission and volumetric self-shadowing require a demonstrated gap, maintained source/license evidence and their own renderer/package gates. Completion means a useful, readable, measured scope with truthful settings and a usable fallback.
