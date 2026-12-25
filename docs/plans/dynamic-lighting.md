# Dynamic lighting plan

**Goal.** One believable light explains the whole picture: the warm side of the wing, the colour of its shadow, the haze on the ridge and the pool under a lamp. It holds at every hour, under every sky and at every site, and it always leaves a small aircraft easy to read.

Step prefix: **LGT**. Owner: Field World with Visual Quality. The [roadmap](../../ROADMAP.md#graphics-landscape-and-readability) sets project priority.

- **How it works today:** [lighting guide](../LIGHTING.md)
- **Evidence:** [audit](../research/dynamic-lighting/audit-2026-12-22.md) · [repairs](../research/dynamic-lighting/phase-0-2026-12-22.md) · [lamp scale](../research/dynamic-lighting/phase-1-2026-12-23.md) · [exposure](../research/dynamic-lighting/exposure-2026-12-23.md) · [every hour and sky, before Phase A](../research/dynamic-lighting/review-2026-12-23.md) · [Phase A](../research/dynamic-lighting/phase-a-2026-12-23.md) · [Phase B](../research/dynamic-lighting/phase-b-2026-12-24.md) · [the new default](../research/dynamic-lighting/natural-light-default-2026-12-25.md) · [Phase C](../research/dynamic-lighting/phase-c-2026-12-25.md) · [Phase D](../research/dynamic-lighting/phase-d-2026-12-25.md)

**Status.** The [foundation](#foundation--delivered) and [Phases A to D](#phases-at-a-glance) are in the game. Natural light is the default on every renderer since 25 December 2026, by the owner's decision. `OPENRC_NATURAL_LIGHT=off` brings the old light back for one release. Phases E and F are open. **No pilot has reviewed the new light.** Values marked *proposed* are starting points to test.

**Next:** a pilot's view of bank, dark aircraft, mist, the glowing wing and [night vision](#c3--night-eyes), then [Phase E](#phase-e--night-and-lamps).

## Where we stand

| Subject | Works today | Missing or wrong |
| --- | --- | --- |
| Sun, moon, stars | Real positions for a date and place, phases, eclipses, glare that hides a model crossing the sun. The same in every session with a clock time | – |
| Exposure | Follows the light on the ground, the sky card and the floods in view. Ignores flashes. The ground only gets darker as the sun goes down. Fixed Day adapts to a heavy card | The shade of single clouds is not metered |
| Daylight | Total light is close to published values. Sun and sky are in proportion, and the fill has direction on High and Mobile | On Standard the fill is one flat colour |
| Weather | Nine sky cards dim sun, fill, sky and the sunset glow. Closed decks take the sun shadow away. One cloud edge shades field, trees, buildings and aircraft | Sky cards switch in one frame (LGT-67) |
| Twilight | Smooth and blue from sunset to night. Clouds, summits and the Earth's shadow show the last sun by height | [Two differences](../research/dynamic-lighting/phase-c-2026-12-25.md#not-checked) from the measurements of 1952 |
| Air | One law for every surface: distance turns blue, and the haze has the colour of the sky behind it. Mist in the morning | – |
| Night eyes | Colours fade under moon and stars on High and Mobile, and lamps keep theirs | Standard shows full colour at night |
| Contact | Sun shadows and a soft patch under vehicles on every renderer. Pit shelters shade their floor, and a tree has one shadow. Ambient occlusion on High | Cars, drones and helicopters still use a drawn shadow in ShadowCore ([S11b](shadows.md#delivery-order)) |
| Surfaces | A low sun shines through the Stik's wing and through leaves. Highlights of a distant aircraft are calm | Film on other covered models. Thin trims of parked cars sparkle at a low sun |
| Lamps | One table in candela and one limit for pools of light | Lenses, halos, switching hours and light budgets still differ by family (Phase E) |

### By hour and sky

This table shows where to look first. An [automatic check](../../app/tests/test_exposure_meter.gd) covers every card at every sun height. *Good* means looked at on an RTX 3060 Ti on High and Standard, with the named card or else Classic. It does not mean approved by a pilot. *Works* means covered by the check.

| Sky | Day | Golden hour | Sunset, blue hour | Late twilight | Full moon | No moon |
| --- | --- | --- | --- | --- | --- | --- |
| Open: Classic, Clear, Cirrus, Fair cumulus, Distant storm | Good | Good, dark field | Good | Good | Works | Works |
| Heavy: Broken, Overcast, Building and Electrical storm | Good | Good (Overcast) | Good (Overcast, Electrical storm) | Works | Works | Works |

### By place

| Place | Light today | Missing |
| --- | --- | --- |
| Club field | Everything in this plan, all lamps and the campfire | – |
| Green Paradise | Sun, sky, cloud shade and haze | No field lamps, so night has only the vehicle's own (LGT-59) |
| Kyoto (experimental) | Sun and sky over photographs with sunlight already in them | Lanterns do not glow; no cloud shade (LGT-59) |
| Phoenix imports | A photograph as sky and distance. It darkens and takes colour with the horizon of the chosen hour | The sun, clouds and shadows in the photograph never move. No stars. Morning mist can touch a low, distant aircraft but not the photograph |

## Working decisions

The owner can change them; note the reason here.

| | Decision | Why |
| --- | --- | --- |
| D1 | Keep one unit = 100,000 lx. Leave Godot's physical units off | The data already uses it. Godot's version forces depth of field and brings precision problems |
| D2 | Calculate exposure on the CPU | It works on every renderer, gives the same result for a replay, and can ignore flashes |
| D3 | Every default effect must look right with 4× MSAA and no temporal filter | Temporal blending can smear a small, fast aircraft |
| D4 | Fix the light in the normal renderer first. Ray tracing builds on the same values | More rays cannot repair a wrong light level |
| D5 | Compatibility gets corrected data, not new effects | It is the legacy base. LGT-27 corrects how it adds sun and sky |
| D6 | Natural light is the default (owner, 2026-12-25). Keep the old Day behind `OPENRC_NATURAL_LIGHT=off` for one release, then remove it | Day was chosen in a measured sweep. The switch allows a comparison if a pilot finds the new light harder to read |
| D7 | ACES until the sun is 6° below the horizon, AgX after it | [Compared on the new light](../research/dynamic-lighting/phase-b-2026-12-24.md#tone-curve-and-golden-hour): AgX greys the day, ACES loses the night sky |
| D8 | Per-frame work goes in native C++; data files hold the values | Project rule |
| D9 | Every sky card must look right at every hour | The default start draws a random card |

## Phases at a glance

| Phase | What the player gains | Subphases | Needs | Size¹ |
| --- | --- | --- | --- | --- |
| [Foundation](#foundation--delivered) **(delivered)** | Night driving, readable dusk, smooth night skies | – | – | – |
| [A · Right at every hour](#phase-a--right-at-every-hour) **(delivered)** | No sky or hour looks broken | – | – | – |
| [B · Believable daylight](#phase-b--believable-daylight) **(delivered, pilot review open)** | Deep shadows, shaped aircraft, real overcast | B1 sky light · B2 clouds · B3 final look | – | Medium |
| [C · Air and golden hours](#phase-c--air-and-golden-hours) **(delivered, pilot review open)** | Blue distance, sunsets and dawns worth a flight | C1 distance · C2 low sun · C3 night eyes | B1 | Large |
| [D · Contact and surfaces](#phase-d--contact-and-surfaces) **(delivered, pilot review open)** | Vehicles sit on the ground; paint and film react to light | D1 shadows · D2 highlights and film | B1 | Medium |
| [E · Night and lamps](#phase-e--night-and-lamps) | Lamps light the world around them, everywhere | E1 one look · E2 one budget · E3 real spill · E4 every vehicle and place | – | Large |
| [F · Spectacle](#phase-f--spectacle) | Sunbreaks, storm light, wet runways, HDR | – | B, C, E | Large |

¹ Small: a few files, one owner. Medium: several owners. Large: a new subsystem. Planning estimates.

**Order.** A, then B, then C. D and E can run beside B and C. Effects (F) come after the light is right. Phases A and B mostly change data and arithmetic, so they improve **every** renderer at almost no GPU cost.

**Step IDs are fixed names.** Code and records cite them, so they do not change when a step moves. Their digits do not give the phase. Records from December name earlier phases by number.

<a id="phase-0--repair-and-measure"></a>
<a id="phase-1--one-scale-and-one-exposure"></a>

## Foundation · Delivered

| Step | In the game | Left open |
| --- | --- | --- |
| **LGT-01** · Reference set | [capture_lighting.gd](../../app/tests/capture_lighting.gd) draws field, crash and trucks at twelve times, with grey-card readings. [How to run it](../tools/graphics.md#lighting-reference-set) | – |
| **LGT-02, 03, 05** · Trucks, crash fire, glow | Beams in candela, lenses and flames that keep their brightness on screen, no glow pass | Trucks still carry one hidden fill lamp, `NightSkyFill` (LGT-12) |
| **LGT-04** · Smooth night | High and Mobile store night light brighter and divide exposure by the same factor. [How](../LIGHTING.md#night-light-on-high-and-mobile) | The ray-tracing engine build, with [ray-traced realism](ray-traced-realism.md) |
| **LGT-06** · Cost baseline | [benchmark_lighting.gd](../../app/tests/benchmark_lighting.gd), measured on an RTX 3060 Ti, an [M1](../research/dynamic-lighting/phase-d-2026-12-25.md#cost) and, for Standard, a [UHD 630](../research/dynamic-lighting/natural-light-default-2026-12-25.md#cost) | At golden hour natural light costs 4 ms on the UHD 630 and 1.9 ms on the M1 |
| **LGT-11** · Lamp data | [lamps.json](../../app/data/lighting/lamps.json) holds every lamp with value, unit, kind and source. A test fails for a lamp without an entry | – |
| **LGT-12**, first half | One limit for pools of light. The turf is cut into pieces so that lamps reach it | Second half in [E1](#e1--one-look-for-every-lamp) |
| **LGT-13** · Exposure | [Follows the ground in view](../LIGHTING.md#exposure-and-tone-curve). No pumping past the sun, over floods or in a flash | A pilot's review. Cloud shade (LGT-24) and the race ground's masts are not metered |

### Target brightness

Linear value of an 18% grey card on level ground, after exposure and before the tone curve, Classic sky. [light_by_hour.gd](../../research/dynamic-lighting/light_by_hour.gd) prints the current values from the game's own code.

| Time | Target | Now |
| --- | ---: | ---: |
| Day, sun 45° | 0.12–0.14 | 0.127 |
| Golden hour, 6° | 0.08 or more | 0.036 |
| Sunset, 0° | 0.05 or more | 0.033 |
| Blue hour, −4° | 0.025 or more | 0.029 |
| Late twilight, −8° to −13° | Never below the moonless night | 0.018–0.004 |
| Full moon | 0.015–0.025 | 0.016 |
| No moon, floods off | 0.003–0.005 | 0.003 |

Golden hour and sunset stay below target on purpose. The new light has less fill at low sun, and enough exposure to replace it [bleached the sky and the wing crosses](../research/dynamic-lighting/natural-light-default-2026-12-25.md#golden-hour). The field is lit by a sun near the horizon, so a dark field under a bright sky is also what a photograph shows.

<a id="a1--check-first"></a>
<a id="a2--sunset-and-twilight"></a>
<a id="a3--one-route"></a>
<a id="a4--stale-light"></a>

## Phase A · Right at every hour

Delivered. [Results, pictures and what was not checked](../research/dynamic-lighting/phase-a-2026-12-23.md)

| Step | In the game | Left open |
| --- | --- | --- |
| **LGT-07** · Every hour, every sky | [test_exposure_meter.gd](../../app/tests/test_exposure_meter.gd) checks nine cards, sun from 60° to −18°, with and without a moon. It names the card and hour that fail | – |
| **LGT-15** · Weather dims the glow | A card and its cloud deck dim the sunset glow in sky and haze. The exposure meter reads the same values that are drawn | – |
| **LGT-31** · Honest twilight | The [sky table](../../tools/world/sky_table.py) uses 15 wavelengths and a glow fitted to measurements from 1952. [twilight_check.py](../../tools/world/twilight_check.py) compares it with published light in every test run | – |
| **LGT-18** · Haze that survives the dark | Six haze shaders mix dark haze at full precision on Standard. [How](../LIGHTING.md#air-and-distance) | – (ordinary materials followed with LGT-32) |
| **LGT-14** · One route | Natural Random, paused time edits and **View at night** use the Field World sky, exposure, moon and lamps. Their clock, checks and saved format did not change | Saving a resolved moon: [FW-MOON-09](moon.md#open-work-and-owner-decisions) |
| **LGT-16** · Light that stays up to date | The lake has cloud shade from the first frame. Baked scenery shadows follow a flowing sun. One rule holds for low sun: [shadows drawn on the ground keep the sun at 12° or higher](../LIGHTING.md#shadows-clouds-and-air) | – |
| **LGT-17** · Nothing glows by accident | Paints, imported glowing materials, lenses, the circuit tunnel and the Phoenix photograph follow exposure or the light of the hour. [test_steady_glow.gd](../../app/tests/test_steady_glow.gd) fails for a shader with a fixed glow | A pilot's view of the glowing paints at night |

<a id="phase-2--believable-daylight"></a>

## Phase B · Believable daylight

In the game: LGT-21 to LGT-27, LGT-43 and LGT-45. [How it was built](../research/dynamic-lighting/phase-b-2026-12-24.md) · [How it became the default](../research/dynamic-lighting/natural-light-default-2026-12-25.md) · [What each part does](../LIGHTING.md#natural-light)

**Exit.** At noon the lit and shaded sides of a white wing differ clearly and both keep detail. Overcast looks overcast. The pilot reads bank at least as well as before. *The last point is open.*

| Sky, sun at 45° | Lit ÷ shaded ground, before | Target (*proposed*) |
| --- | ---: | ---: |
| Classic · Clear · Fair cumulus | 2.0 · 2.6 · 2.6 | 4–5 |
| Broken | 3.1 | 4–5 in a gap, 1.1 in cloud shade |
| Overcast | 2.1 | 1.1 or less |
| Building Storm · Electrical Storm | 3.9 · 2.9 | 1.1 or less |

### B1 · Light from the sky

**Do LGT-22 before LGT-21, and never without the light returned by the ground.** Pure sky light turned the underside almost black in an [earlier test](../research/moonshot/flight-image-2026-12-21.md).

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-22** · Fill with direction | Built. High and Mobile read the light of the drawn sky by direction, with the sunlit field below. Compatibility keeps the same amount as a flat colour, because it [multiplies sky light by exposure twice](../../app/render/world/sky_state.gd). The meter uses the same fill | Met: three different values up, sideways and down. A belly gets 70% of the shaded top by day and 18% under overcast, where 25% was proposed. Grass returns no more than that |
| **LGT-21** · Sun and sky in proportion | Built. The sun is 1.56 times stronger, so the total at noon stays about the same. Golden hour got a slightly darker field to keep the sky | Day 4.1, overcast 1.06. Open: dark aircraft in shade, judged by a pilot. |

### B2 · Light through clouds

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-23** · Clouds that block the sun | Built. Closed decks take away sun and moon and their shadows, once. Fixed Day adapts its exposure to a heavy card | Met: no firm shadow under Overcast, Building or Electrical storm, on High and Standard. |
| **LGT-43** · Soft contact on every renderer | Built: [contact_patch.gd](../../app/render/contact_patch.gd). Ten level plates stand for a vehicle; people, cars and parked aircraft share one mesh | The Stik passes: 22–24% darker below the wing under overcast, faint beside a sun shadow, gone in flight. The MT8 truck looks right too. People, parked aircraft and a helicopter were looked at for LGT-26; under the open frame of the helicopter it is very faint. Open: a parked car |
| **LGT-24** · Cloud shade on everything | Built: [cloud_shade.gd](../../app/render/world/cloud_shade.gd) shades every lit surface, vehicles included. [How](../LIGHTING.md#cloud-shade-on-every-surface) | Met: one edge crosses strip, tree, building and wing, and lamps and sky fill do not dim. Open: exposure does not follow the shade of single clouds |

#### Cloud shade on vehicles (LGT-24)

Vehicles use Godot's standard material, which cannot receive our cloud map. [S09](shadows.md#s11d--restore-direct-lighting-and-realistic-edges) already rejected a second sun. Dimming the one sun at the followed vehicle would make distant objects pulse, and an engine change would have to be maintained on three renderers. The route built adds the lookup to the renderer's copy of each shader, standard materials included. It is correct at every point and needs no engine build.

**The first start stays almost as short as before.** Changed shaders used to compile twice, which added about 20 s to the first flight after an install. Now the known shaders get their new text during the brand intro, before anything has drawn them. [How](../LIGHTING.md#cloud-shade-on-every-surface) · [Times](../research/dynamic-lighting/natural-light-default-2026-12-25.md#first-start)

### B3 · Final look

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-25** · Tone curve | Built: two curves with one rule (D7) | Met: the reason for two is [recorded](../decisions/graphics-policy.md#ray-traced-realism-adds-light) |
| **LGT-26** · Make it the default | Delivered. The low-sun sky of Photographic daylight is part of the standard look on every renderer. The first start is 1 to 3 s longer, mostly behind the brand intro. Glossy film needs no extra limit: the cross washes out from the grazing chase view in the old light too, and reads clearly from the four sides tried in the air | Looked at on Standard, Mobile and High at the Club field, on Standard and High at Green Paradise, and on an [M1](../research/dynamic-lighting/phase-d-2026-12-25.md#tests). **Open: a pilot's review in flight, and removal of the old light after one release** |
| **LGT-27** · One sum of sun and sky | Delivered. Compatibility adds a shadowed sun after the tone curve, so sunlit grass was up to twice as bright as on High. Every surface now gets [the correct sum](../LIGHTING.md#sun-and-sky-on-compatibility) | Met: mean error 3 of 255 steps against the engine's own correct sum, 14 without. Lamps with shadows add the same way and are not corrected. Neither is moonlight, which is drawn with AgX |

<a id="phase-3--air-and-sky"></a>

## Phase C · Air and golden hours

Delivered. [Results, pictures and what was not checked](../research/dynamic-lighting/phase-c-2026-12-25.md) · [How each part works](../LIGHTING.md#air-and-distance)

**Exit.** Distance reads by colour as well as brightness. The hour around sunrise and sunset is the best-looking part of the game. *A pilot has not confirmed it yet.*

### C1 · Distance

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-32** · Colour with distance | Built: [air.gd](../../app/render/world/air.gd). One function for sky, terrain, ridges, water, plants, buildings, people and vehicles | Met on the three renderers: ridges separate by hue, and [test_air.gd](../../app/tests/test_air.gd) compares painted cards at four distances with the law |
| **LGT-33** · Height and morning haze | Built: a 12 m layer by hour and sky card, with a strength in Settings | Met: trees rise from it at dawn. At 100 m an aircraft keeps at least 90% of its contrast in every tested haze |

### C2 · Low sun

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-34** · Twilight show | Built: [twilight.gd](../../app/render/world/twilight.gd). Clouds and summits take the sunlight of their height, and the Earth's shadow rises opposite the sunset | Met, except light on cloud undersides through gaps, which belongs to [LGT-62](#phase-f--spectacle). [test_twilight.gd](../../app/tests/test_twilight.gd) follows every flowing time and finds no jump |
| **LGT-36** · A sunrise to fly in | Built: Home → **Dawn, time passing**. It starts with the sun 8° below the horizon and reaches sunrise in 2.4 minutes | Met: no jump in light, exposure or curve |
| **LGT-37** · Low sun on smoke and storm clouds | Built for the storm tower. Smoke got its light from behind with [SM-30](../SMOKE-PLAN.md), so it needed no change | Met: smoke glows with the sun behind it, and the tower has a lit and a shaded side |

### C3 · Night eyes

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-35** · Night vision | Built: [night_eyes.gd](../../app/render/world/night_eyes.gd), High and Mobile, on by default, with a strength in Settings. Fine detail stays, because a pilot has to read a distant aircraft. This is the Eye look of [FW-MOON-07](moon.md#open-work-and-owner-decisions) | Lamp colours stay correct: met. **Open: a blinded comparison by the pilot** |

## Phase D · Contact and surfaces

Delivered. [Results, pictures and what was not checked](../research/dynamic-lighting/phase-d-2026-12-25.md)

**Exit.** Wheels touch the ground in every weather, and paint, film and glass react as the aircraft rolls. *A pilot has not confirmed it yet.*

### D1 · Shadows

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-41** · Sun shadows | Built: the two pit shelters nearest the pilot cast with Automatic too, and imported trees no longer have a second, painted shadow | Met at the Club on the three renderers and on Metal. **Open, with [game shadows](shadows.md#delivery-order):** S11a and S11b for other vehicles, then S11d, so shadows darken only direct light |
| **LGT-42** · Contact shadows on High | Decided: [removed](../research/dynamic-lighting/phase-d-2026-12-25.md#contact-shadows-of-the-engine). Godot's version draws stripes on grass | Met. Look again only after an engine update |

### D2 · Highlights and film

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-44** · Calm highlights | Decided: [no change](../research/dynamic-lighting/phase-d-2026-12-25.md#calmer-highlights). At 50 and 100 m an aircraft flickers only 2 to 12% more than a perfect picture. Neither Godot's limiter nor our own version lowers it | Met without new code. Open: trims and bolts thinner than a pixel on parked cars and fences, which need simpler geometry at a distance |
| **LGT-45** · Reflections at every hour | Delivered for the sky, on every renderer. Compatibility dimmed reflections by the raw level of ambient light; lit surfaces turn that off there. High keeps it, where it follows the occlusion of corners. The runway trial is [removed](../research/dynamic-lighting/phase-d-2026-12-25.md#a-reflection-of-the-runway): it changed nothing in flight | Met |
| **LGT-46** · Light through film and leaves | Built: [thin_covers.gd](../../app/render/world/thin_covers.gd) with a [list of thin parts](../LIGHTING.md#light-through-film-and-leaves). The Stik's wing shows its ribs, and four kinds of broadleaf plant use measured leaf colours | Met: visible with the sun behind the model, and sheeting, tail and fuselage stay dark. Open: the Mega Stick, the blimp and the Twin Porter |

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
| **LGT-52** · One allocator | Merge the two budget systems in [app/render/lighting/](../../app/render/lighting/) into one list that ranks every lamp. Today one ranks field lamps, the other ranks aircraft spill, the rest are only [counted](../../app/render/lighting/scene_light_occupancy.gd), and with the default Automatic only the aircraft ranking runs. Correct the limit for Compatibility: the project sets 16 lamps per mesh, but code and data still plan for 8 and drop truck tail pools. Eleven files in that folder are [pinned by hash](../../app/data/aircraft_customization.json), so refresh the pins in the same change | One list, one priority order, no lamp counted twice. Landing light, head and brake lamps always win |

### E3 · Light that lands on things

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-53** · Lamps that light their surroundings | Finish the open rows in [local lights](local-lights.md#open-work): strobes on the ground, helicopter tail, beacon and blade lamps, airship, hangar, parked aircraft, and the tunnel lamps of the RC circuit | Receiver tests pass on Compatibility, Mobile and Forward+ |
| **LGT-54** · A few real shadows at night | Shelter lamps and the flag beacon already cast at High and Ultra shadow quality, on High and Mobile. Aircraft spill casts there too, when aircraft lighting quality is High. Add people, and grant one shared budget to the most important nearby lamps, redrawn only when something moves. Landing-light shadows on Standard were rejected for cost | A person and a wing cast a shadow from the shelter lamp. At most 0.5 ms p95 |
| **LGT-55** · Beams in the air | Simple light cones for landing lights, headlights and the beacon, stronger in haze (LGT-33). No volumetric fog | The approach beam is visible from the side in haze and absent in clear air |
| **LGT-57** · Soft smoke and flame edges | Smoke and flame sprites end in a [hard straight line](../research/dynamic-lighting/phase-0-2026-12-22.md#new-findings) where they meet the ground. Try Godot's proximity fade and measure it on each renderer | No straight edge at a night crash or behind a truck. Cost recorded |

### E4 · Every vehicle and place

| Step | Work | Done when |
| --- | --- | --- |
| **LGT-59** · Night for everyone | **Vehicles:** orientation lamps for multirotors, which have only status LEDs; a light key for the airship pilot. **Places:** runway and pilot-station lamps for Green Paradise; glowing lanterns in Kyoto. **Sessions:** a real lamp on every stake, REIL, the beacon and fireflies appear only in airplane flights. Other sessions have stake markers, painted pools and one real light at the nearest stake. Decide what belongs in each | Each vehicle family can be flown at night at the Club field and Green Paradise, and the pilot can tell which way it points |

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
| TOD-07 | Owner review of selectable time, night readability and an exported build | Now possible |
| TOD-09c2 | Run a flowing sky through Home, pause, restart and saved checkpoints: exact fractional time, edits, midnight and year change. The Evening flow (FW-61) does not prove this | Stays TOD |
| TOD-09d | Choose further time speeds. 30× is a candidate | Stays TOD, with LGT-36 |
| TOD-10, 11, 12 | Night and glare review for Natural Random and paused edits, which now use the Field World sky and moon | – |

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
