# Graphics moonshot · One world across the simulator

**Proposal under [T8](../MOONSHOT.md#t8--readability-before-additional-effects).** Owners: VQ with Landscape, Scenery, Field World, aircraft, camera and desktop. The [roadmap](../../ROADMAP.md#graphics-landscape-and-readability) sets priority. This plan orders experiments. It changes no defaults, release gates or ownership.

**Judge the whole frame first.** From Home to a truck under the bridge or an aircraft above the valley, the same daylight should explain the highlights, the shadow colour and the fading ridges. Keep one Ugly Stik circuit at Club as the flight reference. Require a second site, a second vehicle family and the normal player camera before promoting a shared change.

Background: [daylight study](../research/moonshot/daylight-2026-12-21.md) · [frame review](../research/moonshot/flight-image-2026-12-21.md) · [field and foliage](../research/moonshot/field-rendering-2026-12-21.md) · [renderer policy](../VISUAL-QUALITY-PLAN.md) · [VQ-07 experiments](advanced-graphics.md) · [feature comparison](game-feature-plan.md)

## Game-wide delivery order

| Phase | In the code today | Open |
| --- | --- | --- |
| 1. Daylight and image quality ([dynamic lighting plan](dynamic-lighting.md), Phases A to C) | [Natural light](../LIGHTING.md#natural-light) on every renderer. [Photographic daylight](../VISUAL-QUALITY-PLAN.md#photographic-daylight) on High extends the scattered sky to the whole day: Off (default), On, On + bounce ([profile](../../app/render/high_graphics_profile.gd)) | A visible gain at normal screen size with bounce off and on, a separate Workshop check, and night, weather and readability preserved |
| 2. Terrain and vegetation from wheel height to altitude | [Ultra ground detail](grass-quality.md#ground-detail) as an option; Full is the default | Compare Ultra with Full on the strip, the dirt circuit, in FPV and above the valley. Extend mowing and regional colour without changing the contact map |
| 3. Moving light and contact | [One cloud edge](../LIGHTING.md#cloud-shade-on-every-surface) across field, trees, buildings and vehicles; soft contact under vehicles | Follow one sunbreak across sky, land, structures and vehicles, including a helicopter approach and a truck leaving cover |
| 4. Materials and interaction | [Sun through film and leaves](../LIGHTING.md#light-through-film-and-leaves); rotor and propeller wash on Ultra | The same film, paint, glass, metal, water and rubber in every view; then dust, wakes and vegetation driven by accepted motion |

## What the pilot should see

| Moment | Art direction | Failure visible at flying speed |
| --- | --- | --- |
| Home to runway | A broad highlight travels across taut red film. Rubber stays dull and the hub catches a point of light. | Different paint between views, a white canopy, or highlights that turn with the plane |
| Throttle up and rotate | Mown turf opens onto a worn edge, then taller cover. Each contact shadow releases as its wheel lifts. | Hovering stance, duplicate silhouette, repeating stamp or a sudden flat green floor |
| Bank past the hedge | Ash and birches mark opposite ends. Near crowns separate from the ridge. Wing markings survive the roll. | Flickering crowns, a trailing wingtip or a backlight that hides the model |
| Return through broken cloud | The lit part of the wing changes at the same cloud edge that crosses the strip, allowing for height and sun direction. | A sunlit plane in shade, a darkened lamp or different drift after pause |
| Flare at low sun | Stripes and wheel separation give height cues. The model stays identifiable after crossing the Sun. | Exposure pumping, lagging shadow or a long frame at the first close pass |

## Return on effort

The [Club frame review](../research/dynamic-lighting/field-review-2026-12-29.md) puts the ground and the skyline first. In the matched touchdown pair, changing RT altered the fence and aircraft shadows while the open grass and sky samples barely changed. A pilot sees them across a whole approach. The texture resolves blades by the wheels, then the strip becomes a bright band. Repeated crowns stand above a light gap. A detailed aircraft against those two planes still looks pasted in. Above them, thin cloud streaks give little sense of cloud height. Changing the colour of the entire frame would also change the aircraft, sky and distance cues that already work.

Rank by time in view, value for judging height and attitude, hardware reach and reuse. A reproducible loss of orientation, contact or pacing overrides this order. Days are **planning estimates** to the first decision on one route, excluding photography, fleet rollout and hardware qualification.

| Rank | First investment | Days | What would change the decision |
| ---: | --- | ---: | --- |
| 1 | [Strip, verge and path](ground-surface-realism.md#build-the-first-comparison) · L9b/L9e / L11a | 4–8 | Check the filtered cut and [revised clumps](grass-quality.md#meadow-lighting) in a grazing pan and climb. Test ground contact at actual meadow roots. Compare a de-lit sample at equal texel density only where the photo layer still contributes. |
| 2 | [Woodland floor and skyline](tree-forest-quality.md#outstanding-decisions-and-acceptance) · L6c / L8a / LU-28 | 3–6 | Low plants break up the bright line from the runway. Shade matters on approach. Compare the cropped Club trial in a bank and against the sun. Require readable aircraft, clean ground contact and measured cost before changing Full. |
| 3 | [Ground contact](shadows.md#s11d--restore-direct-lighting-and-realistic-edges) · VQ-04b-S11 / LGT-43 | 3–6 | Match the last wheel down and first wheel clear at 45° and 12° sun, under a passing cloud and in overcast. Reject a sliding patch, duplicate shadow or darkening of the sky-lit belly. |
| 4 | [Cloud depth and distance](dynamic-lighting.md#phase-f--spectacle) · LGT-24/33/62 / FW-81 | 5–10 | Put the same bank against cloud, haze and ridge. Separate cloud colour from shape and motion. Check the lit edge against sun direction and the shadow below it. Lose the treatment if it hides the wing. |
| 5 | Film, paint and glints · VQ-01d / VQ-02 / CAM-22 | 2–5 | Compare Stik film and P-51 paint in a roll. At 100 m a [2 cm feature can span 0.39 px](../research/moonshot/flight-image-2026-12-21.md#how-much-of-a-paint-scheme-can-survive). Inspect mip coverage and the moving highlight before adding artwork. |
| 6 | Local reflections, indirect light and traversable clouds · VQ-RTL / FW-85 | 20+ | Reopen only against a named residual defect in motion. The [runway probe](../research/dynamic-lighting/phase-d-2026-12-25.md#a-reflection-of-the-runway) made no visible difference in flight. The lake is a separate case. |

**First five days.** Freeze the route and reference board, compare the two surface treatments and spend the remaining time on a blind replay of the strongest one. Keep the current settings until the [acceptance checks](#how-a-candidate-wins) pass. Night lamp work keeps its own [delivery order](dynamic-lighting.md#order-of-delivery).

## First comparisons on the official engine

1. **Freeze the reference.** Use VQ-07a/b/c and [VQ-01c/d](global-performance-visual-quality.md#baseline-protocol). Start at 1920×1080, Forward+ High, native scale, 4× MSAA, natural light, Full ground, normal scenery, Automatic shadows, RT off and Photographic daylight Off. Match model, input tape, ticks, eye, FOV, exposure, sky seed, sun and cache state. Record the actual renderer, lighting flags and backend.
2. **Change one surface at a time.** Start with `runway_verge`, `worn_path` and `runway_aerial`. Keep the 100 × 12 m runway, contact map, plant exclusions and mesh counts. Repeat in reverse light and on a continuous approach. Isolate woodland cover separately with the same planted trees.
3. **Separate the daylight choices.** With `OPENRC_RT_SKY` unset, launch High with `OPENRC_DAYLIGHT=off`, `on` and `bounce` in turn. Off → On changes several things including the sky and highlights. On → bounce adds screen-space indirect light. Check the [resolved environment](../../app/render/atmosphere.gd) after start, a paused edit and resume. Check a sheltered wall, the belly, a moving glint and an empty patch of sky. Reject exposure pumping, a second disc, green spill, offscreen popping or a refresh hitch.
4. **Keep the renderer comparison honest.** Natural light selects its own [sky fill](../../app/render/world/sky_light.gd). The old `color-haze` / `color-field` pair cannot isolate the ground contribution on that path. A [patched Forward+ trial](optional-ray-tracing.md#start-here) needs its own control with `OPENRC_RT_DIRECTIONAL_FILL` recorded. Compare the same tick with RT fixed before attributing a difference to fill.
5. **Check motion and transfer.** Cross the winning surface and light in four combinations. Repeat on a second heading and [Green Paradise](../LANDSCAPES.md). For sparkle remove only the fine normal. For lost markings compare the last usable mip with the artwork. For trails compare native MSAA and the running provider, including a hard cut.

For reference photos, use a maintained RC strip under clear and broken skies with a wheel of known size, grey and white cards, lit and shaded turf, and covering from above and below. Record lens, height, heading, sun, exposure, white balance and rights. Without matched photos, report preference and visible defects only.

## The stretch goal · fly through a sunbreak

[LGT-24](dynamic-lighting.md#b2--light-through-clouds) already shades ordinary lit materials. The remaining decision concerns continuity from sky to moving receivers, and direct light under [ShadowCore](shadows.md#s11d--restore-direct-lighting-and-realistic-edges). Start with the [stock surface check](../../app/tests/check_cloud_shade.gd) and [projection check](../../app/tests/check_sunbreak_projection.gd). The [film trial](../../app/render/weather/stik_cloud_film.gd) is a historical control limited to the Classic Red wing and ailerons. Use the [motion](../../tools/shadows/README.md#pilot-motion-and-viewport-samples) and [range](../../tools/shadows/README.md#bank-direction-at-50-100-and-200-m) reviews with stock paint. Human scores and sustained live timing are open.

- **Matched cloud point.** For cloud shade at height difference `h` and solar elevation `e` over level ground, the matching ground point lies `h / tan(e)` away, opposite the Sun: 17.3 m at 10 m and 30°. Compare **transmission** at both points, not brightness. A deliberately offset lookup must fail the test.
- **Transport (FW-81 / M5-W-AUD-05).** Compare explicit wind aloft, Still and [Follow wind](sky-clouds-weather.md#cloud-transport-and-restore), and reverse the bearing.
- **Sky agreement (FW / VQ-07f).** Compare cloud coordinates from the full eye ray with the shade, including a moved chase camera. The ground uses only the lowest eligible deck, so do not claim agreement for two decks from one receiver.
- **Light model.** Apply transmission once, to direct diffuse and specular, before exposure. Preserve sky fill, lamps and emission. If the renderer cannot isolate that light, keep the current receivers and cost a native alternative separately.
- **Extend only a winner.** Repeat with Broken Cloud, a low camera and chase, then the truck and a second aircraft. Pause, reverse the wind, restore, reset and force a cache miss. Reject persistent mismatch, visible stepping or repeatable orientation loss.

## From one circuit to the rest of the game

1. **Prove the place.** Compare original and winner in a continuous takeoff, roll, approach and landing. Repeat at another hour, heading and aircraft. Remove each addition once and cut any that reviewers cannot detect.
2. **Test the shared renderer.** Hold back a [Green Paradise](../../app/landscapes/green_paradise/) circuit from tuning. Keep mowing, planting and colour with each landscape. If Club needs a global tint to convince, the transfer failed.
3. **Scale by what the player can see.** Keep large patterns and broad light first, and spend detail at wheel and bench distance. Expand [skin tiers](vehicle-skin-quality.md) one material family at a time.

| Subject | Investment decision |
| --- | --- |
| Vehicle art | Keep film, bare metal, foam and glass distinct under the [skin contract](vehicle-skin-quality.md). Remove baked highlights only where proven. No fleet-wide texture increase. |
| Scenery and motion | Keep the runway, wires and approach gaps clear. Reduce repetition and sparkle before adding species. Never infer physical gusts from visual motion. |
| Shadows and camera | Keep Automatic. Finish the Mustang spike diagnosis and missing family coverage in [shadows](shadows.md). No compulsory blur, bloom or exposure changes. |
| Water, weather and night | Settle first-frame against settled water before paying for planar or traced reflections. Qualify [storms](sky-clouds-weather.md) and [night lights](night-flight-lighting.md) in motion. |
| Engine and hardware | Stay on the [pinned engine](../../app/get-godot.sh). Run the [RT programme](optional-ray-tracing.md#start-here) separately; its frozen GPU results do not set a shipping budget. |

## How a candidate wins

- **Perception.** Randomise A/B order and include unchanged A/A clips. Use the Stik and a contrasting P-51 at close range and 20/50/100/200 m, against ground, crowns, horizon, sky and cloud. Ask for bank, upright/inverted or uncertain before asking which looks real. Record errors, response time, longest loss, touchdown judgement and [owner scores](camera-views.md#7-budgets-and-acceptance). Repeat live with a transmitter. Keep the [hedge gate](tree-forest-quality.md#outstanding-decisions-and-acceptance): all 24 blinded 100 m cases answered and at least 22 correct. A repeatable cue loss vetoes promotion. A tie keeps the simpler rendering.
- **Performance.** Follow the [paired protocol](global-performance-visual-quality.md#baseline-protocol) and [stricter grass cases](grass-quality.md): at least three alternating pairs (five for trees and combined grass), 10 s warmup and 60 s measured per arm. Target process p95 ≤18 ms, p99 ≤25 ms and sim/wall 0.99–1.01. Investigate recurring intervals over 50 ms. The first +0.5 ms frame-p95 allowance covers all added work together. Report CPU/GPU tails, draws, memory, loading and first use, and keep a failure visible even if average FPS improves.
- **Reach.** Qualify Windows/Linux Forward+ first, then [Mobile/Metal on Apple Silicon](apple-silicon-performance.md) at native Retina pixels. Keep Compatibility on UHD 630 as a correctness, recovery and pacing control. Never infer Mobile support from High. Disabled additions must cost nothing.
- **Integration.** Recheck Home → Fly → Pause → Home, Home → Workshop → Home, profile changes, failed setup and 20 warm cycles, with the [full coverage matrix](advanced-graphics.md#numerical-and-human-acceptance). Render only detached observations with the [accepted clock](../../app/render/AGENTS.md). No physics retuning or new flight goldens.
- **Decision.** Keep inputs, synchronised clips, first failing frame, blind scores, paired costs and total effort in the owning track. Restore losing options and remove abandoned trial work. Defaults still require [Automatic](automatic-graphics.md), pilot, lifecycle, device, CI and package gates.
