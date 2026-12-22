# Dynamic lighting plan

**Goal.** One believable light explains the whole picture: the warm side of the wing, the colour of its shadow, the haze on the ridge and the pool under a lamp. It should impress at first sight, hold up in motion, and always leave a small aircraft easy to read.

Step prefix: **LGT**. Owner: Field World with Visual Quality. The [roadmap](../../ROADMAP.md#graphics-landscape-and-readability) sets project priority.

- **How it works today:** [lighting guide](../LIGHTING.md)
- **Evidence and sources:** [audit, 22 December 2026](../research/dynamic-lighting/audit-2026-12-22.md)

**Status.** Nothing in this plan is implemented yet. Targets and limits marked *proposed* are starting points to test, not results.

**Next:** [LGT-01](#phase-0--repair-and-measure), then LGT-02 and LGT-04.

## What we have and what is missing

**Strong today:** real sun, moon, stars and eclipses; calibrated night levels; nine skies with moving clouds; eye glare that hides a model crossing the sun; working lamps on aircraft, runway and clubhouse; soft sun shadows and optional ray tracing on High.

**What holds the picture back**, in order of visible effect:

| Gap | What the player sees | Fixed by |
| --- | --- | --- |
| Truck lamps ignore exposure | At night the truck and the ground turn [solid white and black](../research/dynamic-lighting/audit-2026-12-22.md#trucks-at-night) | LGT-02 |
| Night light is too faint for the image buffer on High | [Coloured bands](../research/dynamic-lighting/audit-2026-12-22.md#night-sky-bands-on-high) across the night sky on the best renderer | LGT-04 |
| Fill light is too strong and comes from everywhere | Pale shadows and a flat underside in daylight at Field World times | LGT-21, LGT-22 |
| Exposure follows the bright horizon | At blue hour the field is [darker than at night](../research/dynamic-lighting/audit-2026-12-22.md#five-times-of-day) | LGT-13 |
| Clouds do not block the sun properly | Hard shadows under an overcast sky; a bright aircraft inside a cloud's shade | LGT-23, LGT-24 |
| Haze does not change colour with distance | Ridges fade to grey by day, and far hills glow orange at dusk | LGT-32 |
| Lamps use different scales | Each new lamp needs tuning by eye at every hour | LGT-11, LGT-12 |

## Working decisions

These follow from the audit. The owner can change them; note the reason here.

| | Decision | Why |
| --- | --- | --- |
| D1 | Keep one unit = 100,000 lx. Leave Godot's physical units off | The data already uses it. Godot's version forces depth of field and brings precision problems |
| D2 | Calculate exposure on the CPU | It works on every renderer, gives the same result for a replay, and can ignore flashes |
| D3 | Every default effect must look right with 4× MSAA and no temporal filter | Temporal blending can smear a small, fast aircraft |
| D4 | Fix the light in the normal renderer first. Ray tracing builds on the same values | More rays cannot repair a wrong light level |
| D5 | Compatibility gets corrected data, not new effects | It is the legacy base |
| D6 | Keep the current Day as a control until the new daylight passes the [readability test](#how-each-step-is-accepted) | Day was chosen in a measured sweep |
| D7 | Aim for one AgX tone curve all day, with ACES as control | Existing [policy](../decisions/graphics-policy.md#ray-traced-realism-adds-light) |
| D8 | Per-frame work goes in native C++; data files hold the values | Project rule |

## Phases at a glance

| Phase | What the player gains | Needs | Size¹ |
| --- | --- | --- | --- |
| [0 · Repair and measure](#phase-0--repair-and-measure) | Night driving works; night skies are smooth | – | Small |
| [1 · One scale, one exposure](#phase-1--one-scale-and-one-exposure) | Dusk becomes flyable; lamps agree with each other | 0 | Medium |
| [2 · Believable daylight](#phase-2--believable-daylight) | Deep shadows, shaped aircraft, real overcast | 1 | Medium |
| [3 · Air and sky](#phase-3--air-and-sky) | Blue distance, warm sunsets, morning haze | 2 | Large |
| [4 · Contact, shadows and surfaces](#phase-4--contact-shadows-and-surfaces) | Vehicles sit on the ground; paint and film react to light | 2; can overlap 3 | Medium |
| [5 · Night and lamps](#phase-5--night-and-lamps) | Lamps light the world around them; beams in the air | 1 | Medium |
| [6 · Spectacle](#phase-6--spectacle) | Sunbreaks, storm light, wet runways, HDR displays | 3, 4, 5 | Large |

¹ Small: a few files, one owner. Medium: several owners. Large: a new subsystem. These are planning estimates.

Phases 0 to 2 mostly change numbers and data, so they improve **every** renderer at almost no GPU cost. That is why they come first. Effects come after the light is right.

## Phase 0 · Repair and measure

**Exit.** No supported night scene clips to white, High night skies are smooth, and one command shows whether a change helped.

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-01** · Reference set | Extend [capture_daylight.gd](../../app/tests/capture_daylight.gd) into one repeatable set: Day, Golden hour, Sunset, Blue hour, Full moon, No moon, Overcast noon and Electrical Storm at night. Three views: pilot, low chase, and a card under the wing. Add grey (18%), white and black cards. Save linear light before the tone curve and the final image | Two runs match. A deliberately doubled sun is caught. Card readings agree with the [calculated table](../research/dynamic-lighting/audit-2026-12-22.md#2-light-from-the-sky) within 10% |
| **LGT-02** · Truck lamps | Give [MT8](../../app/vehicles/ground/ground_effects.gd) and [Monster Car 2](../../app/vehicles/ground/monster_car_2_lights.gd) lamps candela values and inverse-square falloff. Remove the hidden night fill, or reduce it to a faint cue. Scale lens emission the same way. Start near 100 cd for a headlight, labelled as an estimate: that gives 100 lx at one metre. With the field floods off, exposure climbs much higher, so that case also needs LGT-13 | Both trucks keep paint colour and tyre detail at Day, Blue hour, Full moon and No moon. With floods on, under 1% of the frame is near white. Lamp output still does not depend on exposure ([current test](../../app/tests/test_rcv38_lights.gd)) |
| **LGT-03** · Crash fire | Same treatment for [fire and flash](../../app/render/crash/effects.gd). Check the flash with reduced flashes on | A night crash shows flame colour and lit wreckage, not a white disc |
| **LGT-04** · Smooth night on High | At night, light values are close to the smallest number a 16-bit image can hold. Store the scene brighter and divide exposure by the same factor. See [two ways](#how-to-store-night-light-lgt-04) | The night sky on High has at least 80% as many distinct colours as Standard in the same view (October capture: 348 against 2,224). The day image does not change. A moonless sky is not pure black. Mobile, which also stores light before exposure, is checked too: it has not been measured |
| **LGT-05** · One glow rule | Monster Car 2 turns glow on for itself. Remove it, or make glow one shared option for all vehicles | The same lamp looks the same in every activity |
| **LGT-06** · Cost baseline | Measure GPU time of shadows, sky, local lights and occlusion at 1080p on RTX 3060 Ti, UHD 630 and M1, at Day and Full moon | A table in the research record that later steps compare against |

### How to store night light (LGT-04)

At full moon the sky is only about five storable steps above zero, so gradients break into bands. With no moon it falls below the first step. Standard is safe because it applies exposure before storing.

| Option | For | Against |
| --- | --- | --- |
| **A.** Multiply sun, sky, fill, haze and lamps by a common factor in our own code, and divide `tonemap_exposure` by it. Change the factor only in large steps, such as 1, 64 and 4,096 | No engine change. Same image by design | Every light owner and glowing material must use the factor. Miss one and it is wrong by 64 times |
| **B.** Set the engine's exposure factor through `RenderingServer.camera_attributes_set_exposure` | The engine source applies it to all lights, even with physical units off | Not confirmed for sky, fill colour, haze and emission. Test first |

Try B in a small scene at Day and Full moon. Use A if any term is not covered. Sky reflections must be refreshed when the factor changes, so change it when nobody is looking at a gradient, or hide it in the same frame.

## Phase 1 · One scale and one exposure

**Exit.** A lamp is described once, in candela, and looks right at every hour. The pilot can see the ground from dawn to the end of dusk.

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-11** · Lamp data | Put lamp intensities in one data file with value, unit, kind and source. Move one family at a time: aircraft spill, helicopter lamps, runway lamps, pilot-station and veranda lamps, campfire, shelter lights, race lamps, lightning. Use falloff 2 unless a reason is written down | Every real light has an entry. A test fails for a light without one. The [audit table](../research/dynamic-lighting/audit-2026-12-22.md#3-local-lights) shows "Yes" on every row |
| **LGT-12** · One display limit | Replace the 20 or more separate limits with one shared rule: one value for lenses, one for pools of light. Lamps with a real candela value need no limit on the light they cast; trucks already follow that rule. An exception needs a written reason. Remove a limit when LGT-13 makes it unnecessary | One function serves every lamp that still needs a limit. Changing exposure tenfold keeps the order of brightness between lamps |
| **LGT-13** · Exposure that follows the pilot | Add the sky card, cloud shade, and lamps near the view target to the [calculation](../../app/render/world/world.gd). Weigh the ground more and the horizon band less at twilight. Replace the single power curve with a small table of light level against [target brightness](#target-brightness). Never react to lightning, strobes or a flash | Grey card meets the targets. No visible pumping in a loop past the sun, a pass over the floods or a storm. Two replays give the same exposure |
| **LGT-14** · One route | Send time-of-day snapshots through the same sky calculation as Field World. Remove the 1,000× lamp gain and the fixed night exposure. Until then, repair a small fault: a paused time edit in [main.gd](../../app/main.gd) (`_commit_lighting`) does not update the gain, so lamps stay almost invisible after Day → night. Keep the snapshot's clock, checks and saved configuration | Natural Random at night has a moon and working landing lights. Old configurations still load. This covers the lighting part of [FW-MOON-09](moon.md#open-work-and-owner-decisions); saving the Moon stays there |

### Target brightness

Linear value of a grey card after exposure, before the tone curve. "Now" is calculated for the Classic sky.

| Time | Now | Proposed |
| --- | ---: | ---: |
| Day, sun 45° | 0.127 | 0.12–0.14 |
| Sun 5° (near Golden hour) | 0.039 | 0.08 or more |
| Sunset, 0° | 0.018 | 0.05 or more |
| Blue hour, −4° | 0.007 | 0.025 or more |
| Full moon | 0.017 | 0.015–0.025 |
| No moon, floods off | 0.0005 | 0.003–0.005 |

Night must still feel like night. If a target makes dusk look like day, lower it and record why.

## Phase 2 · Believable daylight

**Exit.** At noon the lit and shaded sides of a white wing differ clearly, both keep detail, and the pilot reads bank at least as well as today.

**Do LGT-22 before LGT-21, and never without the light returned by the ground.** Pure sky light turned the underside almost black in an [earlier test](../research/moonshot/flight-image-2026-12-21.md).

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-22** · Fill light with direction | Replace the flat colour with the light of the drawn sky, which is also [40% weaker](../research/dynamic-lighting/audit-2026-12-22.md#2-light-from-the-sky): blue from above, haze from the side, light returned from the ground below. The sky shader already has a ground half for [Photographic daylight](../VISUAL-QUALITY-PLAN.md#photographic-daylight); extend it to every sky card and Field World time on High, then to Mobile once a test shows that Mobile does not apply exposure twice. The ground's return follows sun, cloud shade and field colour. **Compatibility keeps the flat colour at every Field World time:** it [multiplies sky light by exposure twice](../../app/render/world/sky_state.gd), which would wash out surfaces from dusk on | On High and Mobile, cards facing up, sideways and down give three different, correct values. A down-facing card under the wing keeps at least 25% of the up-facing shaded card (*proposed*) |
| **LGT-21** · Sun and sky in proportion | Correct what LGT-22 leaves. Raise the sun so the total on the ground stays the same. Aim for sunlit ground 4 to 5 times brighter than shade under a clear sky (today 2.0 to 2.9) | Card ratios within 20% of target. Shadow detail survives on dark aircraft. Pilot contrast is not worse |
| **LGT-23** · Clouds that block the sun | Drive direct light and shadow strength from cloud cover and thickness. Under full cover the direct share falls below 10%. This replaces the sky card's own sun factor (`sun_intensity`). Ground that already receives cloud shade must not be dimmed twice. Exposure adapts through LGT-13, so storms look heavy, not just dark. Ship together with LGT-43, or vehicles will seem to float | Overcast shows no firm shadow. Building Storm no longer has the hardest shadows. Closes the known defect in [sky and clouds](sky-clouds-weather.md#remaining-work-and-acceptance) |
| **LGT-24** · Cloud shade on everything | See [three routes](#cloud-shade-on-vehicles-lgt-24). Buildings and trees first, vehicles second | One cloud edge crosses strip, tree, building and wing at matching times. Lamps and sky fill do not dim |
| **LGT-25** · One tone curve | Compare AgX with raised contrast, ACES and Khronos Neutral on the new light, not the old one. Remove the difference between Golden hour and Evening | One curve for all hours, or a recorded reason for two |
| **LGT-26** · Make it the default | Merge the winning parts of Photographic daylight into the standard look on each renderer. Keep one switch back to the old Day for a release | Owner and pilot review passed on Standard, Mobile and High |

### Cloud shade on vehicles (LGT-24)

Vehicles use Godot's standard material, which cannot receive our cloud map. [S09](shadows.md#s11d--restore-direct-lighting-and-realistic-edges) already rejected a second sun.

1. **Our own shaders** (buildings, trees, props): add the existing cloud lookup. Low risk. Start here.
2. **Shade the sun at the followed vehicle.** Dim the one sun by the shade at the vehicle, which [atmosphere.gd](../../app/render/atmosphere.gd) can already calculate, and correct ground shaders by the inverse. No extra GPU cost. Every standard material, near or far, would follow the vehicle's shade, so check the pilot view for pulsing trees, people and parked aircraft. The inverse needs a floor, because full shade would divide by zero. Leave out the Stik wing trial, which already shades itself.
3. **An engine change** that applies the map before lighting. Correct everywhere, but it must be maintained on every renderer.

Try 2 as an experiment with a clear stop: if any distant object pulses, choose 3.

## Phase 3 · Air and sky

**Exit.** Distance reads by colour as well as brightness, and the hour before and after sunset is the best-looking part of the game.

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-31** · Honest twilight | Twilight stays too bright even after LGT-22. The offline [sky table](../../tools/world/sky_table.py) already includes ozone and multiple scattering, so check the anchor to the Day colours and the haze amount first. Fixing the table costs nothing at runtime. Build small tables in native C++ during flight only if haze or weather must change them ([method](https://blog.selfshadow.com/publications/s2020-shading-course/hillaire/s2020_pbs_hillaire_slides.pdf)) | Light at sunset and −6° within a factor of two of published values. Zenith stays blue at sunset. Noon and night do not change |
| **LGT-32** · Colour with distance | Add colour by distance: blue light scattered in, red light surviving longest. Extend the warm term toward the sun that the [terrain](../../app/render/ground.gdshader), grass, [ridge](../../app/render/landscape_upgrade/ridge_haze.gdshader) and water shaders already have; do not add a second one. Use one function there and for trees and fog so no seam appears | Three ridges separate by hue in the pilot view. No line where terrain meets sky |
| **LGT-33** · Height and morning haze | Thin low haze that depends on time of day and weather card, with a strength option. It never hides an aircraft at normal flying distance | A dawn view shows trees rising from haze. A Stik at 100 m keeps at least 90% of its contrast |
| **LGT-34** · Twilight show | Pink light on the ridge after the field falls into shade, the dark band opposite the sunset, lit cloud undersides from below | Visible in a one-minute sunset flow. No jump when the main light changes to the Moon |
| **LGT-35** · Night vision | Lose colour and fine detail in moonlight, but not near lamps. This is [FW-MOON-07](moon.md#open-work-and-owner-decisions) | Lamp colours stay correct. A blinded comparison prefers it |

## Phase 4 · Contact, shadows and surfaces

**Exit.** Wheels touch the ground in every weather, and paint, film and glass react as the aircraft rolls.

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-41** · Sun shadows | Owned by [game shadows](shadows.md#delivery-order). The order there stands: S11a and S11b, then S11d, so shadows darken only direct light | Its own exits |
| **LGT-42** · Contact shadows on High | Decide the [existing trial](advanced-graphics.md#1-what-exists-today) using Godot's built-in version. Keep length under 3, where the engine has a known fault, and confirm that Off costs nothing | Kept or removed, with cost and wheel close-ups |
| **LGT-43** · Soft contact on every renderer | A cheap soft patch of missing sky light under vehicles, people and parked aircraft. Needed as soon as overcast removes the sun shadow | Under overcast, a car, a Stik and a person look grounded. It fades with height and never doubles a sun shadow |
| **LGT-44** · Calm highlights | Reduce sparkle on thin, shiny parts by raising roughness where detail is smaller than a pixel. Try Godot's roughness limiter before [custom work](https://www.jcgt.org/published/0010/02/02/paper-lowres.pdf) | Less flicker at 50 and 100 m with 4× MSAA. The highlight still moves across the wing |
| **LGT-45** · Reflections at every hour | Turn sky reflections back on for Mobile at Field World times: the reason they are off is a Compatibility fault. Confirm first that Mobile does not share it. Then decide the [runway trial](../VISUAL-QUALITY-PLAN.md#runway-reflections) | Metal and glass keep reflections at dusk on Mobile. Cost recorded |
| **LGT-46** · Light through film and leaves | Let a low sun glow through covered wings and leaves, using thickness data from the [skin contract](vehicle-skin-quality.md) | Visible from the pilot view with the sun behind the model. Opaque paint does not glow |

## Phase 5 · Night and lamps

**Exit.** A pilot flies and lands at night by lamp light, and every visible lamp affects something near it. The work and its tests live in [local lights](local-lights.md) and [night flight](night-flight-lighting.md); this table sets the order.

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-51** · Cost per lamp | [Measure](local-lights.md#measure-cost-against-light-count) time against lamp count and type | A cost table per renderer replaces the provisional limits |
| **LGT-52** · One allocator | Merge the two budget systems in [app/render/lighting/](../../app/render/lighting/) into one list, then rank the lamps that neither one ranks: trucks, helicopter, race course, campfire, runway lamps, fireflies and crash fire. Today the field allocator only [counts them as occupied slots](../../app/render/lighting/scene_light_occupancy.gd). Three of these files are [pinned by hash](../../app/data/aircraft_customization.json), so refresh the pins in the same change | One list, one priority order, no lamp counted twice |
| **LGT-53** · Lamps that light their surroundings | Finish the open rows in [local lights](local-lights.md#open-work): strobes on the ground, helicopter, hangar, parked aircraft | Receiver tests pass on Compatibility, Mobile and Forward+ |
| **LGT-54** · A few real shadows at night | High only: one shadow for the most important nearby lamp, stored and redrawn only when something moves. Landing-light shadows on Standard were already rejected for cost | A person and a wing cast a shadow from the shelter lamp. At most 0.5 ms p95 |
| **LGT-55** · Beams in the air | Simple light cones for landing lights, headlights and the beacon, stronger in haze (LGT-33). No volumetric fog | The approach beam is visible from the side in haze and absent in clear air |
| **LGT-56** · Halo and glare | Derive halo size from candela and distance, not from a fixed size | Equal lamps look equal at equal distance. An unpowered lamp has no halo |

**Gate FW-N** stays the final test: pilots read the aircraft through a whole dusk or night flight.

## Phase 6 · Spectacle

Start a row only when its phase needs are met and there is measured time left in the frame. Each is optional and off at no cost.

| Step | Work | Notes |
| --- | --- | --- |
| **LGT-61** · Fly through a sunbreak | Sun shafts and a moving light edge across sky, field and wing | Needs LGT-24. The [earlier fog trial](ray-traced-realism.md) lowered Stik contrast at 20 and 50 m, so keep shafts away from the flying area. The [moonshot's stretch goal](graphics-moonshot.md#the-stretch-goal--fly-through-a-sunbreak) |
| **LGT-62** · Better lit clouds | Bright rims, darker cores and coloured undersides, drawn at half resolution on Forward+ and Mobile | Flyable volume clouds stay with [FW-85](sky-clouds-weather.md#remaining-work-and-acceptance). They usually rely on temporal filtering (D3) |
| **LGT-63** · Storm light | Lightning that lights cloud, ground and aircraft from the bolt's side, at stable exposure | Always respect Reduced and Off |
| **LGT-64** · Wet ground | Darker, shinier runway and paint after rain, with lamp reflections at night | Appearance only. Grip belongs to physics |
| **LGT-65** · HDR displays | Real highlights on HDR screens (Windows, macOS, Wayland) | Needs LGT-25: Godot keeps ACES in standard range |
| **LGT-66** · Ray tracing on top | The same sun, fill and lamp values, traced | Owned by [ray-traced realism](ray-traced-realism.md) |

## Time-of-day steps

These steps came from the former time-of-day plan and keep their IDs. Clock, controls and saving are described in the [guide](../LIGHTING.md#clock-pause-and-saved-flights). Delivered: TOD-02 to TOD-06, 08a/b and 09a/b/c1 ([evidence and step reports](../research/README.md#time-of-day)).

| Step | Remaining work | Now part of |
| --- | --- | --- |
| TOD-01 | Compare sky update modes and measure their GPU cost | LGT-06 |
| TOD-03b | Calibrate daylight, twilight and night curves on a reference display | LGT-13, LGT-31 |
| TOD-07 | Owner review of selectable time, night readability and an exported build | Exit of Phase 1 |
| TOD-09c2 | Run a flowing sky through Home, pause, restart and saved checkpoints: exact fractional time, edits, midnight and year change. The Evening flow (FW-61) does not prove this | Stays TOD, after LGT-14 |
| TOD-09d | Choose further time speeds. 30× is a candidate | Stays TOD |
| TOD-10, 11, 12 | Moon, night and glare on the snapshot route | LGT-14 |

Keep sky time outside the physical weather identity and aircraft state. Compare captures at equal simulation ticks.

## How each step is accepted

1. **One change at a time.** Same tick, camera, seed, exposure rule and tone curve. Save before and after from the LGT-01 set.
2. **Physical check.** Card values in linear light, against the target. Published light levels are ranges: use them to catch errors of a factor of three.
3. **Readability.** The Ugly Stik at 20, 50 and 100 m, level, banked and inverted, against sky, trees and ground. A step that makes bank harder to read fails, however good it looks. Add a dark aircraft, a truck and a helicopter before a shared change ships.
4. **Motion.** One normal pilot circuit and one accelerated sunset. Reject pumping, shimmer, steps and pops.
5. **Every route.** Fixed Day, Field World time and snapshot; Compatibility, Mobile and Forward+. A skipped case is untested, not passed.
6. **Independence.** The flight record is identical with the feature on and off.
7. **Cost.** See below.

**Cost limits (*proposed*, 95th percentile at 1920×1080).** Check higher resolutions and Retina native pixels next, 720p last.

| Work | GPU | CPU, main thread |
| --- | ---: | ---: |
| Phases 0–2 on any renderer | 0.1 ms in total | 0.1 ms in total |
| One new effect on High | 0.5 ms | 0.1 ms |
| All new lighting on High | 1.5 ms | 0.25 ms |
| Any effect switched off | None measurable | None measurable |

The [frame target](graphics-performance-1080p.md) is 8.33 ms. Local lamps also have [their own limits](local-lights.md#acceptance).

## Risks

| Risk | Response |
| --- | --- |
| More contrast hides a dark aircraft | LGT-22 before LGT-21; readability check; keep the old Day until it passes |
| Changing the scale moves every tuned lamp | One family at a time, with before and after images |
| Calibrated evidence and tests depend on the current Day | Keep the old Day as a named control. Do not edit old records |
| Several plans change the same light | This plan owns sun, sky, fill, exposure and scale. Ray-tracing rows [1.1 and 1.3](ray-tracing-execution.md#1--give-the-field-and-aircraft-believable-daylight) use its results |
| An engine change is hard to maintain | Choose it last, and only for a gap shown in the pilot view |

## What we borrow from other productions

Costs are from other hardware and scenes. They rank ideas; they do not predict our frame time. Sources marked "search only" in the [audit](../research/dynamic-lighting/audit-2026-12-22.md#8-public-sources) need confirming before use.

| Production or source | Idea | Used in |
| --- | --- | --- |
| [Filament](https://google.github.io/filament/main/filament.html) | Real light units, and exposure applied before the image is stored | LGT-04, LGT-11, LGT-21 |
| [X-Plane 12](https://developer.x-plane.com/2021/11/photometric-lighting-what-is-it-and-why-do-we-need-it/) | A flight simulator that moved every lamp to one real scale | LGT-11, LGT-12 |
| [Ghost of Tsushima](https://advances.realtimerendering.com/s2021/jpatry_advances2021/index.html) | Exposure set by the light level instead of the image, and ground bounce that follows cloud shade | LGT-13, LGT-22 |
| [Unreal auto exposure](https://dev.epicgames.com/documentation/en-us/unreal-engine/auto-exposure-in-unreal-engine) | A correction curve by light level, so night stays night | LGT-13 |
| [Hillaire's sky](https://blog.selfshadow.com/publications/s2020-shading-course/hillaire/s2020_pbs_hillaire_slides.pdf) | Small sky tables: 0.31 ms on a GTX 1080, also run on a phone | LGT-31, LGT-32 |
| [Unreal capsule shadows](https://dev.epicgames.com/documentation/unreal-engine/capsule-shadows-overview-in-unreal-engine) | Soft contact from simple shapes, without shadow maps | LGT-43 |
| [Tokuyoshi and Kaplanyan](https://www.jcgt.org/published/0010/02/02/paper-lowres.pdf) | Stable small highlights without temporal filtering | LGT-44 |
| [Lagarde on wet surfaces](https://seblagarde.wordpress.com/2013/03/19/water-drop-3a-physically-based-wet-surfaces/) | Wet materials get darker and smoother | LGT-64 |
| [Guerrilla's Nubis](https://www.guerrilla-games.com/read/nubis-evolved) | Cloud edges and cores lit by depth toward the sun | LGT-62 |

## Not planned

| Idea | Why not |
| --- | --- |
| Godot automatic exposure | Forward+ only. It averages the whole screen, so the sky would drive the aircraft's brightness |
| SDFGI, VoxelGI, baked lightmaps | Built for enclosed or static scenes. This is a large open field with a moving sun |
| Volumetric fog as the default haze | Forward+ only, and it leaves trails. LGT-33 and LGT-55 cover the need |
| Many-light methods from recent engines | Need ray tracing or temporal filtering |
| Permanent bloom | It softens a small aircraft and hides wrong lamp values. An option at most (LGT-05) |

## Other plans this one touches

| Plan | Relation |
| --- | --- |
| [Graphics moonshot](graphics-moonshot.md) | Its first phase, daylight and image quality, uses Phase 2 here |
| [Field World](../FIELD-WORLD-PLAN.md#remaining-work) | FW-25, 26, 30, 36 and 61 stay there. FW-30 uses LGT-06 and LGT-51 |
| [Sun](sun.md) · [Moon](moon.md) | Discs, glare, lunar state and presets stay there |
| [Sky and clouds](sky-clouds-weather.md) | Cards, motion and storms stay there. Light through clouds is LGT-23 and LGT-24 |
| [Shadows](shadows.md) | Techniques, coverage and quality levels stay there |
| [Local lights](local-lights.md) · [Night flight](night-flight-lighting.md) | Lamp installation, receivers, budgets and pilot tests stay there. Scale and exposure are here |
