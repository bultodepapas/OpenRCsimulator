# Dynamic lighting plan

**Goal.** One believable light explains the whole picture: the warm side of the wing, the colour of its shadow, the haze on the ridge and the pool under a lamp. It holds at every hour, under every sky and at every site, and it always leaves a small aircraft easy to read.

Step prefix: **LGT**. Owner: Field World with Visual Quality. The [roadmap](../../ROADMAP.md#graphics-landscape-and-readability) sets project priority.

- **How it works today:** [lighting guide](../LIGHTING.md)
- **Evidence:** [audit](../research/dynamic-lighting/audit-2026-12-22.md) · [repairs](../research/dynamic-lighting/phase-0-2026-12-22.md) · [lamp scale](../research/dynamic-lighting/phase-1-2026-12-23.md) · [exposure](../research/dynamic-lighting/exposure-2026-12-23.md) · [every hour and sky](../research/dynamic-lighting/review-2026-12-23.md)

**Status.** The [foundation](#foundation--delivered) is in the game: one lamp scale, exposure that follows the ground, and smooth nights. Phases A to F are open. No pilot has reviewed the new light. Values marked *proposed* are starting points to test.

**Next: [Phase A](#phase-a--right-at-every-hour).** The first flight of a new player uses Evening with a random sky, so the player soon meets a sunset under heavy cloud. That is one of the scenes that looks wrong today.

## Where we stand

| Subject | Works today | Missing or wrong |
| --- | --- | --- |
| Sun, moon, stars | Real positions for a date and place, phases, eclipses, glare that hides a model crossing the sun | Natural Random and paused time edits have no moon (LGT-14) |
| Exposure | Follows the light on the ground, the sky card and the floods in view. Ignores flashes | Late twilight comes out darker than a moonless night (LGT-31). Fixed Day does not adapt to a storm (LGT-23) |
| Daylight | Total light is close to published values | Fill is too strong and has no direction, so shadows are pale and bellies are flat (LGT-21, LGT-22) |
| Weather | Nine sky cards dim sun, fill and sky. Clouds move and shade the ground | Clouds do not soften shadows (LGT-23). The sunset glow ignores the card (LGT-15). Vehicles, trees and buildings receive no cloud shade (LGT-24) |
| Twilight | Smooth change from sun to moon | Light is 3 to 10 times too strong, then turns magenta and red (LGT-31) |
| Air | One haze colour that matches the horizon, warmer toward the sun | On Standard it breaks into red bands in late twilight and goes black at night (LGT-18). No change of colour with distance, no height, no morning haze (LGT-32, LGT-33) |
| Contact | Sun shadows on every renderer. Ambient occlusion on High | Nothing holds a vehicle to the ground once the sun shadow is gone (LGT-43) |
| Lamps | One table in candela and one limit for pools of light | Lenses, halos, switching hours and light budgets still differ by family (Phase E) |

### By hour and sky

This table shows where to look first. Levels were [calculated for every hour and card](../research/dynamic-lighting/review-2026-12-23.md), and the main cases were drawn. *Flat* means that light and shade differ too little. On Standard, distant land also turns black at every night hour (LGT-18).

| Sky | Day | Golden hour | Sunset, blue hour | Sun −8° to −13° | Full moon | No moon |
| --- | --- | --- | --- | --- | --- | --- |
| Open: Classic, Clear, Cirrus, Fair cumulus, Distant storm | Flat | Flat | Good colour; the horizon is close to white | **Wrong:** dark field, red fill and red bands | Works | Works |
| Heavy: Broken, Overcast, Building and Electrical storm | **Wrong:** firm sun shadow | **Wrong:** firm shadow, glow through the deck | **Wrong:** white horizon, black field | **Wrong** | Firm moon shadow | Works |
| Any sky in Natural Random or after a paused time edit | As above, constant exposure | Too dark | **Wrong:** almost black | **Wrong** | **Wrong:** no moon | **Wrong:** lamps 1,000 times too weak or too strong |

### By place

| Place | Light today | Missing |
| --- | --- | --- |
| Club field | Everything in this plan, all lamps and the campfire | RC circuit tunnel glows with a fixed level (LGT-17) |
| Green Paradise | Sun, sky and haze | No field lamps, so night has only the vehicle's own (LGT-59) |
| Kyoto (experimental) | Sun and sky over photographs with sunlight already in them | Lanterns do not glow; no cloud shade (LGT-59) |
| Phoenix imports | A fixed photograph as sky and distance | The photograph ignores the hour and burns white at night (LGT-17) |

## Working decisions

The owner can change them; note the reason here.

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
| D9 | Every sky card must look right at every hour | The default start draws a random card |

## Phases at a glance

| Phase | What the player gains | Subphases | Needs | Size¹ |
| --- | --- | --- | --- | --- |
| [Foundation](#foundation--delivered) **(delivered)** | Night driving, readable dusk, smooth night skies | – | – | – |
| [A · Right at every hour](#phase-a--right-at-every-hour) | No sky or hour looks broken | A1 check · A2 sunset and twilight · A3 one route · A4 stale light | – | Medium |
| [B · Believable daylight](#phase-b--believable-daylight) | Deep shadows, shaped aircraft, real overcast | B1 sky light · B2 clouds · B3 final look | A1, A2 | Medium |
| [C · Air and golden hours](#phase-c--air-and-golden-hours) | Blue distance, sunsets and dawns worth a flight | C1 distance · C2 low sun · C3 night eyes | A2, B1 | Large |
| [D · Contact and surfaces](#phase-d--contact-and-surfaces) | Vehicles sit on the ground; paint and film react to light | D1 shadows · D2 highlights and film | B1 | Medium |
| [E · Night and lamps](#phase-e--night-and-lamps) | Lamps light the world around them, everywhere | E1 one look · E2 one budget · E3 real spill · E4 every vehicle and place | A3 for the snapshot route | Large |
| [F · Spectacle](#phase-f--spectacle) | Sunbreaks, storm light, wet runways, HDR | – | B, C, E | Large |

¹ Small: a few files, one owner. Medium: several owners. Large: a new subsystem. Planning estimates.

**Order.** A, then B, then C. D and E can run beside B and C. Effects (F) come after the light is right. Phases A and B mostly change data and arithmetic, so they improve **every** renderer at almost no GPU cost.

**Step IDs are fixed names.** Code and records cite them, so they do not change when a step moves. Their digits do not give the phase. Records from December name earlier phases by number.

<a id="phase-0--repair-and-measure"></a>
<a id="phase-1--one-scale-and-one-exposure"></a>

## Foundation · Delivered

| Step | In the game | Left open |
| --- | --- | --- |
| **LGT-01** · Reference set | [capture_lighting.gd](../../app/tests/capture_lighting.gd) draws field, crash and trucks at eight times, with grey-card readings. [How to run it](../tools/graphics.md#lighting-reference-set) | Heavy cloud at sunset, dawn and late twilight are not in the set (LGT-07) |
| **LGT-02, 03, 05** · Trucks, crash fire, glow | Beams in candela, lenses and flames that keep their brightness on screen, no glow pass | Trucks still carry one hidden fill lamp, `NightSkyFill` (LGT-12) |
| **LGT-04** · Smooth night | High and Mobile store night light brighter and divide exposure by the same factor. [How](../LIGHTING.md#night-light-on-high-and-mobile) | The ray-tracing engine build, with [ray-traced realism](ray-traced-realism.md) |
| **LGT-06** · Cost baseline | [benchmark_lighting.gd](../../app/tests/benchmark_lighting.gd), measured on an RTX 3060 Ti | UHD 630 and M1 |
| **LGT-11** · Lamp data | [lamps.json](../../app/data/lighting/lamps.json) holds every lamp with value, unit, kind and source. A test fails for a lamp without an entry | – |
| **LGT-12**, first half | One limit for pools of light. The turf is cut into pieces so that lamps reach it | Second half in [E1](#e1--one-look-for-every-lamp) |
| **LGT-13** · Exposure | [Follows the ground in view](../LIGHTING.md#exposure-and-tone-curve). No pumping past the sun, over floods or in a flash | A pilot's review. Cloud shade (LGT-24) and the race ground's masts are not metered |

### Target brightness

Linear value of an 18% grey card on level ground, after exposure and before the tone curve, Classic sky. [light_by_hour.gd](../../research/dynamic-lighting/light_by_hour.gd) prints the current values from the game's own code.

| Time | Target | Now |
| --- | ---: | ---: |
| Day, sun 45° | 0.12–0.14 | 0.127 |
| Golden hour, 5° | 0.08 or more | 0.062 |
| Sunset, 0° | 0.05 or more | 0.037 |
| Blue hour, −4° | 0.025 or more | 0.024 |
| Late twilight, −8° to −13° | Never below the moonless night | **0.001–0.003** |
| Full moon | 0.015–0.025 | 0.016 |
| No moon, floods off | 0.003–0.005 | 0.003 |

Golden hour and sunset stay below target on purpose: more exposure [bleached the sky](../research/dynamic-lighting/exposure-2026-12-23.md#against-the-targets). Try again after LGT-21 lowers the sky's share of the light.

## Phase A · Right at every hour

**Exit.** An automatic check passes for every sky card at every sun height, and no scene in the extended reference set has a white horizon under a full deck, a red field, banded haze or a lamp that ignores the hour.

### A1 · Check first

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-07** · Every hour, every sky | Extend [test_exposure_meter.gd](../../app/tests/test_exposure_meter.gd) to nine cards, sun from 60° to −18°, with and without a moon. Today it checks that *exposure* only rises, not that the *ground* looks right, and only for Classic. Check that the grey card never falls below its moonless-night value, that the drawn sky stays under the limit the meter assumes, and that the fill colour is never redder than it is blue below −4°. Add Dawn, late twilight (−10°), and Overcast and Electrical Storm at sunset to the LGT-01 set | The test names the card and hour that fail. It fails today for LGT-15 and LGT-31 and passes after them |

### A2 · Sunset and twilight

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-15** · Weather dims the glow | The meter assumes that a card dims the whole sky. The sunward glow is drawn at full strength (`_visual_lobe_linear()` in [atmosphere.gd](../../app/render/atmosphere.gd)), so it burns out: 2 times over the limit under Overcast and 5.6 times under Electrical Storm. Scale the glow by the card and by cloud cover in the sky and in the haze shaders. Under a full deck, take the pink off the cloud base as well | Drawn and metered sky agree within 5% for all nine cards. An overcast sunset is grey and dim, with a readable field |
| **LGT-31** · Honest twilight | Repair the cause, the offline [sky table](../../tools/world/sky_table.py), at no runtime cost. **Colour:** it samples 680, 550 and 440 nm and uses them as red, green and blue. That turns the fill magenta at −8° and red at −10°. [Fifteen wavelengths](../../research/dynamic-lighting/twilight_spectrum.py) keep it blue to −8° and remove most of the red below. **Level:** compare sunset and −6° with published light. **Glow:** below −4° the sunward horizon is 26 to 900 times brighter than the fill, and the sky limit then darkens the field. Check that ratio against a measured twilight sky before changing it. Then remove the hand-set [twilight palette](../../app/render/landscape_upgrade/twilight_palette.gd) if it is no longer needed | Light at sunset and −6° within a factor of two of published values. Zenith stays blue at sunset. LGT-07 passes for late twilight. Noon and night do not change |
| **LGT-18** · Haze that survives the dark | On Standard the engine packs `FOG` into 16-bit floats before exposure. Below 0.000061 a colour channel becomes zero, so in late twilight the mountain turns [red with a straight edge](../research/dynamic-lighting/review-2026-12-23.md#haze-that-breaks-into-bands), and at night distant land fades to black. Mix the haze inside our six haze shaders at full precision on that renderer. Then measure what remains on ordinary materials, which use the engine's own fog | No band or straight edge on ridge and ground from −4° to −18°. At full moon a far wall reads within 20% of High |

### A3 · One route

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-14** · Snapshots use the Field World sky | Natural Random, paused time edits and **View at night** use a second calculation with constant exposure. Send them through [sky_state.gd](../../app/render/world/sky_state.gd). Keep their clock, checks and saved format. This removes five faults at once: no moon; landing lights close to invisible; field lamps multiplied by 1,000, but not updated after a paused edit; real runway lamps that miss the gain and still [hide the painted pools](../../app/render/landscape_upgrade/runway_lamps.gd); and daytime fill at night under every card except Classic | Natural Random at night has a moon, working lamps and a dark storm. Old configurations load. This is the lighting part of [FW-MOON-09](moon.md#open-work-and-owner-decisions) |

### A4 · Stale light

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-16** · Light that stays up to date | **Lake:** the [water material](../../app/render/lake/water_material.gd) receives no cloud shade until the player edits the sky. **Evening flow:** baked ground shadows of scenery keep the direction and strength of the first minute, because time flow never calls `commit_lighting` in [field.gd](../../app/render/field.gd). Update them in steps, or fade them out where real shadow maps cover them. **Low sun:** projected shadows hold the sun at 12° or higher, so below that they point away from the lit side; choose one rule with [shadows](shadows.md) | One cloud edge crosses shore and lake together. After an Evening flow the scenery shadows match a held Sunset |
| **LGT-17** · Nothing glows by accident | Fixed glow turns white at night exposure. Found in the [circuit tunnel](../../app/vehicles/ground/track_tunnel.gdshader), the [Phoenix panorama](../../app/landscapes/phoenix_flight.gdshader), the HX-700 status lens and 16 paint shaders for the Ion R5, the airship, Mega Stick and Turbo Lumber. Give each a level on screen through [exposure.gd](../../app/render/world/exposure.gd). Add a test that fails for `EMISSION` or an unshaded colour without an exposure term | The test passes with a short list of reasons. Each paint is drawn at Day and No moon |

<a id="phase-2--believable-daylight"></a>

## Phase B · Believable daylight

**Exit.** At noon the lit and shaded sides of a white wing differ clearly and both keep detail. Overcast looks overcast. The pilot reads bank at least as well as today.

| Sky, sun at 45° | Lit ÷ shaded ground, now | Target (*proposed*) |
| --- | ---: | ---: |
| Classic · Clear · Fair cumulus | 2.0 · 2.6 · 2.6 | 4–5 |
| Broken | 3.1 | 4–5 in a gap, 1.1 in cloud shade |
| Overcast | 2.1 | 1.1 or less |
| Building Storm · Electrical Storm | 3.9 · 2.9 | 1.1 or less |

### B1 · Light from the sky

**Do LGT-22 before LGT-21, and never without the light returned by the ground.** Pure sky light turned the underside almost black in an [earlier test](../research/moonshot/flight-image-2026-12-21.md).

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-22** · Fill with direction | Replace the flat colour with the light of the drawn sky, which is also [40% weaker](../research/dynamic-lighting/audit-2026-12-22.md#2-light-from-the-sky): blue from above, haze from the side, light returned by the ground below. The sky shader already has a ground half for [Photographic daylight](../VISUAL-QUALITY-PLAN.md#photographic-daylight). Extend it to every card and Field World time on High, then to Mobile once a test shows that Mobile does not apply exposure twice. The return follows sun, cloud shade and field colour. **Compatibility keeps the flat colour:** it [multiplies sky light by exposure twice](../../app/render/world/sky_state.gd). Give the meter the same fill that is drawn | On High and Mobile, cards facing up, sideways and down give three different, correct values. A down-facing card under the wing keeps at least 25% of the up-facing shaded card (*proposed*) |
| **LGT-21** · Sun and sky in proportion | Correct what LGT-22 leaves. Raise the sun so the total on the ground stays the same. Photographic daylight already adds up to 36% sun that the meter does not see; settle both together | Ratios within 20% of the table above. Dark aircraft keep detail in shade. Golden hour and sunset are tried again against the [targets](#target-brightness) |

### B2 · Light through clouds

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-23** · Clouds that block the sun | Drive direct light and shadow strength, for sun and moon, from cloud cover and thickness. This replaces the card's own sun factor (`sun_intensity`). Ground that already receives cloud shade must not be dimmed twice. Give fixed Day the exposure rule of Field World time, so a daytime storm looks heavy, not just dark. Ship together with LGT-43, or vehicles will seem to float | Direct share under 10% below a full deck, and no firm shadow. Closes the defect in [sky and clouds](sky-clouds-weather.md#remaining-work-and-acceptance) |
| **LGT-43** · Soft contact on every renderer | A cheap soft patch of missing sky light under vehicles, people and parked aircraft. This changes the [decision](../decisions/graphics-policy.md) that leaves contact to ambient occlusion, which only High has | Under overcast, a car, a Stik and a person look grounded. It fades with height and never doubles a sun shadow |
| **LGT-24** · Cloud shade on everything | See [three routes](#cloud-shade-on-vehicles-lgt-24). Terrain, grass, haze and lake have it. Add race ground, lake bank, buildings and trees first, vehicles second | One cloud edge crosses strip, tree, building and wing at matching times. Lamps and sky fill do not dim. Exposure then follows the shade without pumping |

#### Cloud shade on vehicles (LGT-24)

Vehicles use Godot's standard material, which cannot receive our cloud map. [S09](shadows.md#s11d--restore-direct-lighting-and-realistic-edges) already rejected a second sun.

1. **Our own shaders** (buildings, trees, props): add the existing cloud lookup. Low risk. Start here.
2. **Shade the sun at the followed vehicle.** Dim the one sun by the shade at the vehicle, which [atmosphere.gd](../../app/render/atmosphere.gd) can already calculate, and correct ground shaders by the inverse, with a floor so that full shade does not divide by zero. No extra GPU cost. Every standard material would follow the vehicle's shade, so check the pilot view for pulsing trees, people and parked aircraft. Leave out the Stik wing trial, which already shades itself.
3. **An engine change** that applies the map before lighting. Correct everywhere, but it must be maintained on every renderer.

Try 2 as an experiment with a clear stop: if any distant object pulses, choose 3.

### B3 · Final look

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-25** · One tone curve | Compare AgX with raised contrast, ACES and Khronos Neutral on the new light, not the old one. Remove the difference between Golden hour (ACES) and Evening (AgX), which start with the same sun | One curve for all hours, or a recorded reason for two |
| **LGT-26** · Make it the default | Merge the winning parts of Photographic daylight into the standard look on each renderer. Keep one switch back to the old Day for a release | Owner and pilot review passed on Standard, Mobile and High, at the Club field and Green Paradise |

<a id="phase-3--air-and-sky"></a>

## Phase C · Air and golden hours

**Exit.** Distance reads by colour as well as brightness. The hour around sunrise and sunset is the best-looking part of the game.

### C1 · Distance

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-32** · Colour with distance | Add colour by distance: blue light scattered in, red light surviving longest. Use one function for terrain, grass, [ridge](../../app/render/landscape_upgrade/ridge_haze.gdshader), water, trees, aircraft and fog. Today the terrain shaders warm toward the sun and the engine fog on trees and vehicles does not, so a seam appears at dusk. | Three ridges separate by hue in the pilot view. No line where terrain meets sky, or where a tree meets terrain |
| **LGT-33** · Height and morning haze | Thin low haze that depends on time of day and weather card, with a strength option. It never hides an aircraft at normal flying distance | A dawn view shows trees rising from haze. A Stik at 100 m keeps at least 90% of its contrast |

### C2 · Low sun

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-34** · Twilight show | Pink light on the ridge after the field falls into shade, the dark band opposite the sunset, cloud undersides lit from below through gaps | Visible in a one-minute sunset flow. No jump when the main light changes to the Moon |
| **LGT-36** · A sunrise to fly in | Only Evening and Moonrise pass in real time; Dawn is held. Add a flowing Dawn that starts before first light, with morning haze (LGT-33) and field lamps that fade out. Start with the tone curve that suits the end of the flow | The player can take off in the dark and land in sunlight, without a jump in light, exposure or curve |
| **LGT-37** · Low sun on smoke and storm clouds | Airplane smoke is dark against a sunset, while crash and wheel dust already let light through. The storm bank has no lit and shaded side. Give both a sun direction | Smoke glows with the sun behind it. The storm tower has a warm side at sunset |

### C3 · Night eyes

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-35** · Night vision | Lose colour and fine detail in moonlight, but not near lamps. This is [FW-MOON-07](moon.md#open-work-and-owner-decisions) | Lamp colours stay correct. A blinded comparison prefers it |

## Phase D · Contact and surfaces

**Exit.** Wheels touch the ground in every weather, and paint, film and glass react as the aircraft rolls.

### D1 · Shadows

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-41** · Sun shadows | Owned by [game shadows](shadows.md#delivery-order). The order there stands: S11a and S11b, then S11d, so shadows darken only direct light | Its own exits |
| **LGT-42** · Contact shadows on High | Decide the [existing trial](advanced-graphics.md#1-what-exists-today) using Godot's built-in version. Keep length under 3, where the engine has a known fault | Kept or removed, with cost and wheel close-ups. Off costs nothing |

### D2 · Highlights and film

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-44** · Calm highlights | Reduce sparkle on thin, shiny parts by raising roughness where detail is smaller than a pixel. Try Godot's roughness limiter before [custom work](https://www.jcgt.org/published/0010/02/02/paper-lowres.pdf) | Less flicker at 50 and 100 m with 4× MSAA. The highlight still moves across the wing |
| **LGT-45** · Reflections at every hour | Turn sky reflections back on for Mobile at Field World times: the reason they are off is a Compatibility fault. Confirm first that Mobile does not share it. Then decide the [runway trial](../VISUAL-QUALITY-PLAN.md#runway-reflections) | Metal and glass keep reflections at dusk on Mobile. Cost recorded |
| **LGT-46** · Light through film and leaves | Let a low sun glow through covered wings and leaves, using thickness data from the [skin contract](vehicle-skin-quality.md) | Visible from the pilot view with the sun behind the model. Opaque paint does not glow |

<a id="phase-5--night-and-lamps"></a>

## Phase E · Night and lamps

**Exit.** A pilot flies and lands at night by lamp light, and every visible lamp affects something near it. Details and tests live in [local lights](local-lights.md) and [night flight](night-flight-lighting.md). **Gate FW-N** stays the final test: pilots read the aircraft through a whole dusk or night flight.

### E1 · One look for every lamp

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-12**, second half | One rule for lenses and halos: more than 20 separate [limits](local-lights.md#lens-and-halo-limits-to-replace) remain. Remove the trucks' hidden `NightSkyFill`, which exposure has made unnecessary. On Mobile, light the turf with fewer aircraft spots, so that a parked aircraft no longer [hides the threshold stakes](../research/dynamic-lighting/exposure-2026-12-23.md#stake-pools-that-mobile-drops) | One function serves every lamp that needs a limit. Changing exposure tenfold keeps the order of brightness between lamps |
| **LGT-56** · Halo and glare | Derive halo size from candela and distance, not from a fixed size | Equal lamps look equal at equal distance. An unpowered lamp has no halo |
| **LGT-58** · When a lamp is lit | One dusk rule. Today aircraft lamps switch at once below 6° or at 17:30, even in full sun; field and helicopter lamps fade from 3° to −4°; race lamps wait for a given exposure; truck beams and neon are always on. Use one fade driven by the light on the ground, so a dark storm also turns lamps on. Pilot switches always win. Apply Reduced flashes to the regional beacon and the race bar | One Evening flight shows every family come on in a sensible order. The same happens under Electrical Storm by day |

### E2 · One budget

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-51** · Cost per lamp | [Measure](local-lights.md#measure-cost-against-light-count) time against lamp count and type | A cost table per renderer replaces the provisional limits |
| **LGT-52** · One allocator | Merge the two budget systems in [app/render/lighting/](../../app/render/lighting/) into one list that ranks every lamp. Today one ranks field lamps, the other ranks aircraft spill, the rest are only [counted](../../app/render/lighting/scene_light_occupancy.gd), and with the default Automatic neither the ranking nor the count runs. Correct the limit for Compatibility: the project sets 16 lamps per mesh, but code and data still plan for 8 and drop truck tail pools. Eleven files in that folder are [pinned by hash](../../app/data/aircraft_customization.json), so refresh the pins in the same change | One list, one priority order, no lamp counted twice. Landing light, head and brake lamps always win |

### E3 · Light that lands on things

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-53** · Lamps that light their surroundings | Finish the open rows in [local lights](local-lights.md#open-work): strobes on the ground, helicopter tail, beacon and blade lamps, airship, hangar, parked aircraft, and the tunnel lamps of the RC circuit | Receiver tests pass on Compatibility, Mobile and Forward+ |
| **LGT-54** · A few real shadows at night | High and Ultra already draw shadows for shelter lamps, the flag beacon and aircraft spill. Add people, and grant one shared budget to the most important nearby lamps, redrawn only when something moves. Landing-light shadows on Standard were rejected for cost | A person and a wing cast a shadow from the shelter lamp. At most 0.5 ms p95 |
| **LGT-55** · Beams in the air | Simple light cones for landing lights, headlights and the beacon, stronger in haze (LGT-33). No volumetric fog | The approach beam is visible from the side in haze and absent in clear air |
| **LGT-57** · Soft smoke and flame edges | Smoke and flame sprites end in a [hard straight line](../research/dynamic-lighting/phase-0-2026-12-22.md#new-findings) where they meet the ground. Try Godot's proximity fade and measure it on each renderer | No straight edge at a night crash or behind a truck. Cost recorded |

### E4 · Every vehicle and place

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-59** · Night for everyone | **Vehicles:** orientation lamps for multirotors, which have only status LEDs; a light key for the airship pilot. **Places:** runway and pilot-station lamps for Green Paradise; glowing lanterns in Kyoto. **Sessions:** runway stakes, beacon and fireflies appear only in airplane flights; decide which belong in the others | Each vehicle family can be flown at night at the Club field and Green Paradise, and the pilot can tell which way it points |

## Phase F · Spectacle

Start a row only when its needs are met and there is measured time left in the frame. Each is optional and free when off.

| Step | Work | Notes |
| --- | --- | --- |
| **LGT-61** · Fly through a sunbreak | Sun shafts and a moving light edge across sky, field and wing | Needs LGT-24. The [earlier fog trial](ray-traced-realism.md) lowered Stik contrast at 20 and 50 m, so keep shafts away from the flying area. The [moonshot's stretch goal](graphics-moonshot.md#the-stretch-goal--fly-through-a-sunbreak) |
| **LGT-62** · Better lit clouds | Bright rims, darker cores and coloured undersides | Storm skies already cost [10 ms on an M1 or UHD 630](../research/god-test/2026-12-23-graphics-options.md), so this must be paid for by the [cloud texture work](graphics-performance-1080p.md). Volume clouds stay with [FW-85](sky-clouds-weather.md#remaining-work-and-acceptance) |
| **LGT-63** · Storm light | Lightning that lights cloud, ground and aircraft from the bolt's side, at stable exposure | Always respect Reduced and Off. With FW-84b/c |
| **LGT-64** · Wet ground | Darker, shinier runway and paint after rain, with lamp reflections at night | Appearance only. Grip belongs to physics |
| **LGT-67** · Weather in motion | A sky that builds from fair cumulus to storm, or clears after rain, over minutes. Cards switch in one frame today. Blend cover, light, haze and glow on the simulation clock | Needs LGT-15 and LGT-23. Owner of the cards: [sky and clouds](sky-clouds-weather.md). It never changes wind |
| **LGT-65** · HDR displays | Real highlights on HDR screens (Windows, macOS, Wayland) | Needs LGT-25: Godot keeps ACES in standard range |
| **LGT-66** · Ray tracing on top | The same sun, fill and lamp values, traced | Owned by [ray-traced realism](ray-traced-realism.md) |

## Time-of-day steps

These steps keep their IDs from the former time-of-day plan. Clock, controls and saving are in the [guide](../LIGHTING.md#clock-pause-and-saved-flights). Delivered: TOD-02 to TOD-06, 08a/b and 09a/b/c1 ([evidence](../research/README.md#time-of-day)).

| Step | Remaining work | Now part of |
| --- | --- | --- |
| TOD-01 | Compare sky update modes on UHD 630 and M1 | LGT-06 |
| TOD-03b | Calibrate daylight, twilight and night curves on a reference display | LGT-31, LGT-21 |
| TOD-07 | Owner review of selectable time, night readability and an exported build | Exit of Phase A |
| TOD-09c2 | Run a flowing sky through Home, pause, restart and saved checkpoints: exact fractional time, edits, midnight and year change. The Evening flow (FW-61) does not prove this | Stays TOD, after LGT-14 |
| TOD-09d | Choose further time speeds. 30× is a candidate | Stays TOD, with LGT-36 |
| TOD-10, 11, 12 | Moon, night and glare on the snapshot route | LGT-14 |

Keep sky time outside the physical weather identity and aircraft state. Compare captures at equal simulation ticks.

## How each step is accepted

1. **One change at a time.** Same tick, camera, seed, exposure rule and tone curve. Save before and after from the LGT-01 set.
2. **Every hour and sky.** LGT-07 passes for all nine cards. Published light levels are ranges: use them to catch errors of a factor of three.
3. **Readability.** The Ugly Stik at 20, 50 and 100 m, level, banked and inverted, against sky, trees and ground. A step that makes bank harder to read fails, however good it looks. Add a dark aircraft, a truck and a helicopter before a shared change ships.
4. **Motion.** One normal pilot circuit and one accelerated sunset. Reject pumping, shimmer, steps and pops.
5. **Every route.** Fixed Day, Field World time and snapshot; Compatibility, Mobile and Forward+; the Club field and one other site. A skipped case is untested, not passed.
6. **Independence.** The flight record is identical with the feature on and off.
7. **Cost.** 95th percentile at 1920×1080, *proposed*. Check higher resolutions and Retina native pixels next, 720p last.

| Work | GPU | CPU, main thread |
| --- | ---: | ---: |
| Phases A and B on any renderer | 0.1 ms in total | 0.1 ms in total |
| One new effect on High | 0.5 ms | 0.1 ms |
| All new lighting on High | 1.5 ms | 0.25 ms |
| Any effect switched off | None measurable | None measurable |

The [frame target](graphics-performance-1080p.md) is 8.33 ms. Local lamps also have [their own limits](local-lights.md#acceptance).

## Risks

| Risk | Response |
| --- | --- |
| More contrast hides a dark aircraft | LGT-22 before LGT-21; readability check; keep the old Day until it passes |
| A new sky table moves every hour at once | Compare tables with LGT-07 before drawing. Anchor at 45° as today, so Day does not move |
| Calibrated evidence and tests depend on the current Day | Keep the old Day as a named control. Do not edit old records |
| Sky changes break the [rainbow](solar-rainbows.md), glare or ray-traced light | They read the same sun and sky values. Run their checks after LGT-15, LGT-22 and LGT-31 |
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
| [Hillaire's sky](https://blog.selfshadow.com/publications/s2020-shading-course/hillaire/s2020_pbs_hillaire_slides.pdf) | Small sky tables: 0.31 ms on a GTX 1080, also run on a phone. Build them in flight only if weather must change them | LGT-31, LGT-32 |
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
| Permanent bloom | It softens a small aircraft and hides wrong lamp values. An option at most |

## Other plans this one touches

| Plan | Relation |
| --- | --- |
| [Graphics moonshot](graphics-moonshot.md) | Its first phase, daylight and image quality, uses Phases A and B here |
| [Field World](../FIELD-WORLD-PLAN.md#remaining-work) | FW-25, 26, 30, 36 and 61 stay there. FW-30 uses LGT-06 and LGT-51; FW-26 is LGT-35 |
| [Sun](sun.md) · [Moon](moon.md) | Discs, glare, lunar state and presets stay there |
| [Sky and clouds](sky-clouds-weather.md) | Cards, motion and storms stay there. Light through clouds is LGT-15, LGT-23 and LGT-24 |
| [Shadows](shadows.md) | Techniques, coverage and quality levels stay there |
| [Local lights](local-lights.md) · [Night flight](night-flight-lighting.md) | Lamp installation, receivers, budgets and pilot tests stay there. Scale, exposure and switching hours are here |
| [Ray-traced realism](ray-traced-realism.md) | Its daylight trials (VQ-RTL-A) use the balance from Phase B. Its atmosphere trial (S3) can inform LGT-32 |
| [1080p performance](graphics-performance-1080p.md) | Owns the cost of clouds and the frame target |
