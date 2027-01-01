# How dynamic lighting works

This guide explains the light the game draws today: where it comes from, what units it uses, how exposure works and how to add a lamp without breaking the picture. Start here before you change a light, a sky or a tone curve.

- **What to improve next:** [dynamic lighting plan](plans/dynamic-lighting.md) (steps `LGT-…`). Read its [table of known gaps](plans/dynamic-lighting.md#where-we-stand) before you tune a scene, so that you do not tune around a fault
- **Measurements behind both pages:** [lighting audit](research/dynamic-lighting/audit-2026-12-22.md) and [light at every hour and sky](research/dynamic-lighting/review-2026-12-23.md)

Light is presentation only. It reads accepted simulation state, never writes it, and never changes how a vehicle moves.

## Choose the light

**On Home.** After dark the workbench has its own overhead lamp in every renderer, so the chosen airplane can be seen. Higher light levels add a lantern and a cross-light. The parked airplane shows its position lights with the landing beam off. Turning the field lights off turns the bench lamps off too.

**In the game.** Home stores the time of day. **Pause → Time of day & sky** edits it in flight where the route allows it. The sky card (clear, overcast, storm…) is a separate choice and does not change the wind. **Random sky at startup** is on by default, so any of the nine cards can meet any hour. Check a lighting change under a heavy card too.

| Choice | What happens |
| --- | --- |
| Day | A fixed sun at 45° elevation, with the original calibrated look |
| Dawn, Golden hour, Sunset, Blue hour, Northern winter noon | A held sun for a stated date and place |
| Evening, time passing (Home default) | Starts with the sun at 6° and runs 20 times faster than the flight clock |
| Dawn, time passing | The same speed, from the dark: sun 8° below the horizon. Sunrise after 2.4 minutes, sun at 5° after 4 |
| Moonrise, time passing | The same speed, on a full-moon date |
| Night, full moon · Night, no moon | A held night |

**From the command line.** Direct launches ignore the saved Home choice. Command-line and environment values win over it.

```sh
"$(app/get-godot.sh)" --path app -- --quick-flight --time_of_day=night
"$(app/get-godot.sh)" --path app -- --quick-flight --time=18:30 --date=2026-06-21 --lat=40 --lon=-3.7 --utc_offset=2
```

[Time names](../app/render/world/conditions.gd) · [Sky cards](plans/sky-clouds-weather.md#what-the-player-can-change) · [Moon options](plans/moon.md#5-options-and-menu)

<a id="three-routes-build-the-light"></a>

## Two routes build the light

| | Fixed Day | Field World sky |
| --- | --- | --- |
| Used by | Home → Day, launches with no time | Every other time: Home choices, `--time_of_day`, `--time`, and snapshots |
| Sun | Fixed: azimuth 225°, elevation 45° | From date, time and place |
| Moon | None | Real phases, moonlight, eclipses |
| Sky colour | Calibrated constants | [Sky table](../app/data/sky/sky_table.json) by sun elevation, anchored to the Day look at 45° |
| Exposure | Constant 0.6 | [Adapts](#exposure-and-tone-curve) from 0.6 to about 600,000 |
| Tone curve | ACES | ACES by day, AgX at low sun and night |

A **snapshot** is a held hour that Natural Random, a paused time edit, `--time-of-day` or a lighting config chooses. [time_of_day_lighting.gd](../app/render/time_of_day_lighting.gd) keeps its clock, checks and saved format, and takes every light value from the Field World sky. A legacy config without a clock keeps the Day light. A paused edit goes through `World.refresh_presentation()`, so stars, lamps and exposure change with the sky.

Every airplane, helicopter, multirotor, airship and truck session builds its outdoor world through [world.gd](../app/render/world/world.gd), so a change there reaches them all.

**From the sky to the screen:**

1. [conditions.gd](../app/render/world/conditions.gd) turns a choice into a date, time and place.
2. [sky_state.gd](../app/render/world/sky_state.gd) computes sky, sun, moon, ambient light and exposure on the CPU. With the sun between −14° and 12°, a [palette](../app/render/landscape_upgrade/twilight_palette.gd) cools the colour of the fill and keeps its brightness.
3. [atmosphere.gd](../app/render/atmosphere.gd) applies the sky card and writes the result to the sky shader, the one directional light and the environment. Under a card, haze and glow both dim, and a closed deck hides most of the sunset glow. `card_light()` gives the exposure the same dimmed values that are drawn.
4. [world.gd](../app/render/world/world.gd) adapts exposure to the current view and publishes it to shaders as `world_exposure`.
5. Each lamp owner sets its own lights. See [local lights](#local-lights).

<a id="natural-light-not-the-default-yet"></a>

## Natural light

The default daylight since [LGT-26](plans/dynamic-lighting.md#b3--final-look), on every renderer. `OPENRC_NATURAL_LIGHT=off` starts the game with the light before it, for one release: for comparison, and in case a graphics driver has trouble. The switch is read once at startup. It does not bring back faults that the old light also had: the [sum of sun and sky](#sun-and-sky-on-compatibility) is part of the new light, but the repaired lake, reflections, night haze and leaf highlights stay with both.

| Subject | How it works |
| --- | --- |
| Light from the sky | Calculated from the sky that is drawn: zenith, haze, glow and cloud decks. Stock Forward+ and Mobile sample it by direction with average sunlit ground below. Compatibility uses a flat estimate. A [patched renderer](../app/render/world/sky_light.gd) defaults to flat fill and can opt into directional fill on Forward+ with `OPENRC_RT_DIRECTIONAL_FILL=1` |
| Sun | By day, sunlit ground is about four times as bright as its shadow |
| Sky at low sun | A [scattered sky](../app/render/weather/daylight_column.gd): orange around a visible disc, blue away from it. Full with the sun between 6° and 10°. Above, the calibrated Day sky takes over by 24°; below, the twilight table by 2°. The High setting [Photographic daylight](VISUAL-QUALITY-PLAN.md#photographic-daylight) keeps it all day |
| Clouds | Closed decks take away the sun and its shadow. Fixed Day adapts its exposure to a heavy card. Single clouds shade [everything in their way](#cloud-shade-on-every-surface), and a solid cloud takes 90% of the sun |
| Contact | A soft patch estimates missing sky light on every renderer. Its strength follows the overall sun and sky. [Local cloud response](plans/dynamic-lighting.md#cloud-shade-on-vehicles-lgt-24) remains open |
| Shade | Pit shelters shade their own floor, and a tree has [one shadow, not two](#shadows-clouds-and-air) |
| Thin parts | A low sun shines [through film and leaves](#light-through-film-and-leaves) |
| Reflections | Bare metal and gloss mirror the sky, and the sunlit field below the horizon, at every clock time on every renderer |

[sky_light.gd](../app/render/world/sky_light.gd) holds the sky's light, [contact_patch.gd](../app/render/contact_patch.gd) the contact. Results and pictures: [how it was built](research/dynamic-lighting/phase-b-2026-12-24.md) · [how it became the default](research/dynamic-lighting/natural-light-default-2026-12-25.md) · [film, leaves and shade](research/dynamic-lighting/phase-d-2026-12-25.md)

### Sun and sky on Compatibility

The engine draws a sun that casts shadows in a second pass and adds it to the picture after the tone curve ([Godot #90259](https://github.com/godotengine/godot/issues/90259)). Half a white plus half a white then make much more than white: sunlit grass came out up to twice as bright as on High, and white film burned out.

[sun_blend.gdshaderinc](../app/render/world/sun_blend.gdshaderinc) gives the sun only what is missing between the surface in sky light and the correct sum. [cloud_shade.gd](../app/render/world/cloud_shade.gd) sends its values before each draw. Every lit surface gets it with the cloud shade, and so does a shader with its own `light()`, such as smoke. **Only a `light()` that leaves early with `return`, or that already reads the clouds, must end with `OPENRC_SUN_BLEND` itself.** [test_sun_blend.gd](../app/tests/test_sun_blend.gd) compares the result with the engine's own correct sum, which it draws without shadows.

### Cloud shade on every surface

One cloud edge crosses grass, trees, roofs, people and wing together. Only the sun or moon is shaded; lamps, sky fill, reflections and glow stay.

Godot has no input for this, so [cloud_shade_shaders.gd](../app/render/world/cloud_shade_shaders.gd) adds a `light()` with the cloud lookup to the renderer's own copy of each lit shader. Materials and shader files stay as they are. [cloud_shade.gd](../app/render/world/cloud_shade.gd) finds new objects and particle meshes when they enter the scene, and takes the values from the ground material just before each draw.

- **Supported per-pixel materials receive shade automatically.** The added `light()` repeats the engine's surface model: Lambert or Burley diffuse, highlights, backlight and clear coat.
- **Left alone:** unshaded shaders, shaders with a `light()` of their own, and materials with rim, anisotropy, subsurface light, toon or per-vertex shading. Give a shader with its own `light()` the [ground's lookup](../app/render/cloud_sunlight.gdshaderinc).
- **The first start does not wait for it.** Shaders in a [known list](../app/data/gpu/cloud_shade_shaders.json) get their longer text during the brand intro, before anything has drawn them ([cloud_shade_primer.gd](../app/render/world/cloud_shade_primer.gd)). A shader that is not in the list still works, but the graphics driver compiles it twice. After adding many shaders, [record the list again](tools/graphics.md#lighting-reference-set).
- **After an engine update, or after adding a lit shader,** run the [surface check](tools/graphics.md#lighting-reference-set). It draws every lit shader with the engine's model and with ours, and fails if they differ.
- **Cache changes.** The [receiver](../app/render/world/cloud_shade.gdshaderinc) projects its world position along the light to the selected deck. It uses the same analytic density as the ground while the tile is missing, belongs to another seed or is enabled only for the sky. A valid tile replaces the noise lookup. An empty layer casts nothing.
- **Cloud shadows Off** stops the lookup on ground and supported objects. Sky appearance and the overall light of a closed deck remain.

### Light through film and leaves

A covered wing glows with the sun behind it, and its ribs stay dark. A leaf lets green light through. Both work on every renderer and with every shadow setting, and use the same added `light()` as the cloud shade. Film answers to sunlight only, leaves to lamps too.

[thin_covers.json](../app/data/lighting/thin_covers.json) lists what the sun shines through, and [thin_covers.gd](../app/render/world/thin_covers.gd) gives the values to each material that enters the scene. To add an entry:

| List | Finds a material by | You give |
| --- | --- | --- |
| `covers` | Its name | `through`: share of the light that leaves the shaded side, before the film's own colour. `depth`: thickness of the part, so that its sunlit skin does not shade the other one. `structure`: a script whose `mask()` draws the open bays in white, in the layout of the covering ([example](../app/aircraft/ugly_stik_film_light.gd)) |
| `leaves` | Its picture, or the model file that holds it | `through_per_reflected`: light let through for each part returned, in red, green and blue. `highlight`: share of the shine that is left, because a card draws a whole twig as one flat mirror |

Then [record the known shader list again](tools/graphics.md#lighting-reference-set), because a covering gets a longer shader. Only the Stik's wing has a cover today. The Mega Stick, the blimp and the Twin Porter are candidates; the Mega Stick has a shader of its own for its windows.

## Units

**One scene unit is 100,000 lux.** The value is stored as `conversion` in [lights.json](../app/data/fields/lights.json). It gives three rules:

| Quantity | Meaning of 1.0 in a shader or a light |
| --- | --- |
| Illuminance (light arriving at a surface) | 100,000 lx |
| Luminance (light leaving a surface or the sky) | 31,831 cd/m² |
| Energy of a spot or omni light with attenuation 2 | 100,000 cd |

So a 700 cd landing light has energy 0.007. Godot's own physical light units stay off.

Every lamp follows it, through one [table](#lamp-table).

## Exposure and tone curve

**Exposure (Field World sky only).** The game calculates the light on level ground, then looks up how bright a grey card should be in that light (`METER_TABLE` in [sky_state.gd](../app/render/world/sky_state.gd)). The card gets darker with the light, so night stays darker than day. A low sun lights a band of the sky far brighter than the ground; then the field is held darker, to keep the sunset (`METER_TABLE_NATURAL`). A closed deck has no such band, so a storm at noon stays readable. The same amount of light can come from dusk or from floods, and a floodlit field should look brighter, so lamp light has its own row set (`METER_LAMP_TABLE`), mixed in by its share. High clouds that the sun still reaches count as part of that band. A second rule keeps the brightest band of the sky below 2.1 on screen (`METER_SKY_MAX_NATURAL`). It is a guard: no stock card reaches it today. The view adapts to brighter light at 2.0 per second and to darker light at 0.35 per second.

- It **sees** the sky, the sun or moon on the ground, how much the selected sky card dims them, and the runway floods on the aircraft and on the ground in the picture.
- It **does not see** lamps on aircraft or vehicles, shelter and clubhouse lamps, the race ground, the campfire, crash fire, strobes, lightning or the moving shade of single clouds. Most of these would make the whole picture jump. [Reasons and measurements](research/dynamic-lighting/exposure-2026-12-23.md#the-rule)

Pass the camera to `World.adapt()` in a new view. Without it, only the light at the target counts.

Exposure is calculated, not measured from the image. Godot's automatic exposure works only on Forward+ and averages the whole screen, so it is not used.

**Tone curve (Field World sky).** ACES until the sun is 6° below the horizon, AgX after it, for held and flowing time. A dawn that starts with the sun above −14° has ACES from its start, because the curve does not change in flight. ACES was chosen in a daylight readability sweep; AgX keeps detail in the dark and rolls off bright lamps. [Decision](decisions/graphics-policy.md#ray-traced-realism-adds-light)

**Glow** is off in every activity.

### Night vision

By moonlight and starlight eyes see hardly any colour. [night_eyes.gd](../app/render/world/night_eyes.gd) fades it on High and Mobile: each pixel's value on screen divided by the exposure is its real brightness, and that gives the share of colour that is left. Grey stays as bright as it was.

- **Lamps keep their colour.** A pixel counts as lit by a lamp when it is bright on screen or has very little blue. Strong paint passes by the same rule, so a red wing stays red.
- **Cost.** It is a table of 33 × 33 × 33 colours that the tone mapping pass looks up, so there is no extra pass. A worker thread makes a new table when the exposure has moved by a quarter of a stop. Only a new world, a jump in time or a new choice waits for its table, about 12 ms. By day it is off.
- **Not on Compatibility,** where the lookup would need another pass and new versions of every shader.
- **Settings → Graphics → Night vision:** Off, Faint, Normal.

### Night light on High and Mobile

Forward+ and Mobile store light in a 16-bit image first and apply exposure later. A full-moon sky is only a few steps above zero in that image, so it broke into bands. [stored_light.gd](../app/render/world/stored_light.gd) fixes this: at low light it stores everything brighter by a power of two, up to 16,384 (4,096 on Mobile, whose shader uses 16-bit floats), and divides exposure by the same number. Day is stored as before. Compatibility applies exposure first and never needs it.

The picture stays the same only if **every** light uses the factor:

| Light | Who applies it |
| --- | --- |
| Lamps, sun, moon, and the `EMISSION` of shaded materials | The engine, through the world's camera attributes |
| Sky, fill colour, haze and exposure | `stored_light.gd`, sent straight to the renderer. The `Environment` keeps its true values, so read those |
| Unshaded shaders | `encode_for_engine()` in [engine_srgb.gdshaderinc](../app/render/world/engine_srgb.gdshaderinc) |
| Shaded shaders that glow | `encode_lit_for_engine()` in the same file. Using the other one applies the factor twice |
| Shaded shaders that read the scene image | Multiply the sample by `EXPOSURE` |
| Shaders that write haze to `FOG` | `haze_fog()` in [dark_haze.gdshaderinc](../app/render/world/dark_haze.gdshaderinc). The engine does not scale a custom `FOG` |

Mobile also keeps the sky's light map in 10 bits, which is too coarse at night. There the fill fades to the flat ambient colour, which holds the same light without its direction.

After adding a shader that makes its own light, run the [stored-light check](tools/graphics.md#lighting-reference-set). On the patched Forward+ engine, [Full in Home](research/ray-tracing/2026-12-27-audit.md#night-on-the-workbench) can borrow the factor while the workbench controller owns the view. Reflected lamp visibility uses the scaled threshold and sends scene units to the engine. Retiring the controller restores unit gain, including when Settings leaves the same environment on screen. Other patched routes, including flight, still use unit gain and can show night banding.

## Ambient light and reflections

| Renderer | Fill | Reflections |
| --- | --- | --- |
| Compatibility | The sky's light as one flat colour. Its sky map has too few steps for more | The sky, at every hour |
| Mobile | By direction, from the sky's map. At night it fades to the flat colour | The sky, at every hour |
| Forward+ (High) | By direction, from the sky's map. Ambient occlusion in corners | The sky, at every hour |

Compatibility needs two corrections for its reflections. It applies exposure to the sky map twice, which [stored_light.gd](../app/render/world/stored_light.gd) undoes. It also dims reflections by the raw level of ambient light, which is near zero after sunset, so lit surfaces turn that off (`specular_occlusion_disabled`).

**The club lake** mirrors its surroundings through a reflection probe on High only. Compatibility applies exposure to a probe twice, and Mobile applies the night factor twice. There the lake mirrors the sky, without the bank and trees ([lake_reflection.gd](../app/render/lake/lake_reflection.gd)).

Everything else mirrors the sky and, below the horizon, the average colour of the sunlit field. A probe over the runway was [tried and removed](research/dynamic-lighting/phase-d-2026-12-25.md#a-reflection-of-the-runway): in flight it changed nothing.

## Shadows, clouds and air

- **Sun and moon shadows.** One directional light follows whichever is brighter. Moon shadows fade as the moon's share of the light falls. Sun shadows stay full until the disc sets. A closed cloud deck takes both away. [Shadow settings and work](plans/shadows.md)
- **Shadows drawn on the ground** (projected, baked and the pilot's cue) use the true direction of the sun but keep it at 12° or higher, because a flat patch cannot stretch without end. Real shadow maps use the true height. The baked shadows of scenery follow a flowing sun: their strength changes at once, their shape two ground cells at each sky step.
- **One direct shadow per caster.** In Automatic with natural light, participating imported trees and the two nearest pit shelters transition from native maps to distant baked shade over the last 20% of the effective range (240–300 m at 300 m). Projected can show the baked shade throughout. Native and Off hide managed projection planes. [Scenery fade](../app/scenery/scenery.gd) · [Field policy](../app/render/shadow_field_policy.gd) · [Separate field treelines](plans/tree-forest-quality.md#which-trees-the-player-sees)
- **Vehicle projection.** The [planar cue](../app/render/projected_shadow.gd) intersects the local support plane. Its 5 cm draw offset prevents depth fighting and stays out of the horizontal ray calculation. A flat receiver can still disagree with a slope. [Handoff and checks](plans/shadows.md#s11d--restore-direct-lighting-and-realistic-edges)
- **Cloud shade** moves across terrain, water, plants, buildings, people and vehicles together. [How](#cloud-shade-on-every-surface). [Cloud motion](plans/sky-clouds-weather.md#cloud-transport-and-restore)
- **Haze, mist and the last light** have [their own part](#air-and-distance).
- **Storm tower.** The [distant storm](../app/render/weather/storm_bank.gd) has a side in the sun and a side in the shade, by day and by moon. Its foot loses the sun before its top, and its thin edge glows with the sun behind it. The rain curtain follows.
- **Lightning** is one shadowless directional light, tied to the storm's own schedule. Reduced and Off flash settings are always respected. [Storms](plans/sky-clouds-weather.md#distant-and-electrical-storms)
- **Sun and moon glare** is an overlay on the camera, not a light. [Sun](plans/sun.md) · [Moon](plans/moon.md)

## Air and distance

Part of [natural light](#natural-light). With `OPENRC_NATURAL_LIGHT=off` haze has one colour again and the rest is gone. [Results and pictures](research/dynamic-lighting/phase-c-2026-12-25.md)

**One law for haze.** Everything far away fades into the light of the air behind it, which is the same function that draws the sky near the horizon. Air takes blue light faster than red, so ridges separate by colour. [air.gd](../app/render/world/air.gd) turns the visibility of the sky card into the three rates; green keeps the old one, so nothing becomes visible or hidden by this.

| Your shader | What it does |
| --- | --- |
| Lit, without haze of its own | Nothing. [cloud_shade_shaders.gd](../app/render/world/cloud_shade_shaders.gd) adds the haze together with the cloud shade |
| Writes its own haze, like terrain, ridges and water | Includes [air.gdshaderinc](../app/render/world/air.gdshaderinc) and ends `fragment()` with `OPENRC_AIR(light, through)` |
| The same, and it writes `EMISSION` | Defines `OPENRC_AIR_GLOWS` before the include, or its glow is lost |
| Unshaded, such as the sky, the storm or the lamps | Calls the functions of [air_light.gdshaderinc](../app/render/world/air_light.gdshaderinc), or stays as it is |

`OPENRC_AIR` also keeps dark haze at full precision on Compatibility, whose own fog loses a colour channel below 0.000061 ([dark_haze.gdshaderinc](../app/render/world/dark_haze.gdshaderinc)).

**Morning mist** is a layer 12 m thick in the same law. It follows the visible solar disc between clock steps, even when the moon owns the main light. It is thickest at sunrise and gone with the sun at 16°. It is thin for the first 400 m, and an aircraft at 100 m always keeps 90% of its contrast. **Settings → Graphics → Morning mist** has Off, Faint and Normal.

**The last light** ([twilight.gd](../app/render/world/twilight.gd)). A high point sees the sun longer: 1.2° below the horizon at 1,500 m, 3° at 9,000 m. That gives three things from one rule:

- Clouds take the sunlight of their own height, so cirrus stays pink after low clouds have gone grey. The fill on the field follows them.
- Summits keep a red light after the field is in the shade. It is four times too strong on purpose, because the painted mountains are too dark.
- Opposite the sunset, the Earth's shadow rises under a pink band.

A closed cloud deck hides all three.

## Local lights

A visible lamp has two parts: a **lens or halo** drawn by a shader, which lights nothing, and a **real light**, which does.

| Lights | Code |
| --- | --- |
| Aircraft navigation, strobe, landing, tape | [aircraft_lights.gd](../app/render/world/aircraft_lights.gd) · [lighting_vfx.gd](../app/render/lighting/lighting_vfx.gd) |
| Truck and car lamps | [ground_effects.gd](../app/vehicles/ground/ground_effects.gd) · [monster_car_2_lights.gd](../app/vehicles/ground/monster_car_2_lights.gd) |
| Helicopter and race course | [heli_night_lights.gd](../app/render/rotor/heli_night_lights.gd) · [race_course_visual.gd](../app/vehicles/multirotor/race_course_visual.gd) |
| Field floods, runway, clubhouse | [airfield_lighting.gd](../app/render/landscape_upgrade/airfield_lighting.gd) · [runway_lamps.gd](../app/render/landscape_upgrade/runway_lamps.gd) · [club_fixtures.gd](../app/render/landscape_upgrade/club_fixtures.gd) |
| Drone race ground: baked mast light, gate light computed from the LED frames, one real lamp for the nearest vehicle | [race_venue_view.gd](../app/render/race_venue/race_venue_view.gd) · [light.gdshaderinc](../app/render/race_venue/light.gdshaderinc) |
| Lanterns of [toy parachutes](TOY-PARACHUTES.md) within 6 m of the ground, Forward+ only: 4 in Automatic, then 0, 2, 4, 8 and 12 by Scene lights level. The same lamps flash with the toys' beacons | [toy_parachute_light.gd](../app/render/toy_parachute_light.gd) |
| Campfire, crash fire, lightning | [campfire.gd](../app/render/world/campfire.gd) · [effects.gd](../app/render/crash/effects.gd) · [lightning.gd](../app/render/weather/lightning.gd) |

**How many are drawn.** **Settings → Graphics → Scene lights** sets the level. The [policy](../app/render/lighting/scene_light_policy.gd) holds a limit per renderer. From level 1 to 5 the [selector](../app/render/lighting/scene_light_selector.gd) ranks field lamps, aircraft spill has a [budget of its own](../app/render/lighting/lighting_scene_budget.gd), and other lamps only take up slots. With the default **Automatic** the selector and the count do not run, so field lamps keep their original set. Aircraft spill is still ranked by priority and distance, and limited to 0, 2 or 4 lights by aircraft lighting quality. [Levels and open work](plans/local-lights.md)

**Lamps per mesh.** Mobile lights one mesh with at most 8 spots and 8 omnis, Compatibility with 16 of each. The engine counts every lamp whose bounding box touches the mesh's box and drops the weakest without a warning. A large mesh under many lamps therefore loses light. [ground_tiles.gd](../app/render/ground_tiles.gd) cuts the Club turf for this reason, except on High. [Evidence](research/dynamic-lighting/phase-1-2026-12-23.md#lamps-that-never-reached-the-ground-lgt-12)

<a id="when-lamps-are-lit"></a>

**When lamps are lit.** In Auto, lamps do what a photocell does: they follow the **natural light on level ground**, in lx, under the selected sky card. [dusk.gd](../app/render/lighting/dusk.gd) gives the one answer for every lamp, `Dusk.share(group, sun height)`, from 0 to 1. The levels are the `groups` in [lamps.json](../app/data/lighting/lamps.json):

| Group | On below | In a clear evening | Electrical Storm by day |
| --- | --- | --- | --- |
| `vehicle`: airplane, helicopter, airship and toys | 17,400 lx, at once | Sun at 6° | On |
| `building`: clubhouse, shelters, pilot lantern, lamps of the race ground | Fade from 20,000 to 14,000 lx | Sun from 7° to 5° | On |
| `field`: runway stakes, floods, windsock, REIL, beacon, campfire, distant homes | Fade from 3,000 to 400 lx | Sun from 0.6° to −2.5° | Off |

- The pilot's light switch and the choice in Conditions always win. The clock of the day has no part in it.
- No lamp, flash or passing cloud counts in this light, so lamps cannot switch themselves off, and a replay repeats them. Moonlight stays out too: at 0.3 lx every lamp is on.
- Fixed Day counts as a sun at 45°: dark lamps under every card except Electrical Storm.
- `OPENRC_NATURAL_LIGHT=off` keeps the same timetable, although its light has other lx values.
- **Not a switch:** the LEDs of race gates are always on, and get stronger on screen as exposure rises. The pools of light on the race ground show from exposure 2.2, when the daylight no longer hides them. Truck beams and neon stay on until the driver turns them off.

**Everything that glows.** Night exposure is thousands of times higher than Day, so a fixed glow burns white. Choose one meaning for each glow:

| Meaning | In a shader | In a material |
| --- | --- | --- |
| A lamp, a screen or luminous paint: same brightness on screen at every hour | `steady_glow()`, or `steady_unshaded()` for an unshaded shader | `Exposure.lens_energy()` each frame, or `Exposure.hold_glow()` once |
| A lift that only keeps paint or glass readable by day: leaves with the daylight | `daylight_lift()` | `Exposure.hold_glow(material, true)` |

The shader functions are in [steady_glow.gdshaderinc](../app/render/world/steady_glow.gdshaderinc), the others in [exposure.gd](../app/render/world/exposure.gd). By day they change nothing. `AircraftLights.prepare_emission()` holds the glowing materials of an imported aircraft, airship or helicopter, so a new livery needs no code. A material with its own driver sets the meta `driven_emission`. [test_steady_glow.gd](../app/tests/test_steady_glow.gd) fails for a shader with a fixed glow.

### Lamp table

[lamps.json](../app/data/lighting/lamps.json) describes each kind of lamp once. [lamp_table.gd](../app/render/lighting/lamp_table.gd) turns it into light.

| Field | Meaning |
| --- | --- |
| `intensity` | Peak intensity in candela, with kind and source. `intensity_from: "caller"` means that the [field data](../app/data/fields/lights.json) holds it |
| `pool_distance` | Metres from the lamp to the surface that shows its pool of light |
| `unlimited_reason` | Used in place of `pool_distance` for a lamp with no display limit |
| `falloff` | Left out for inverse square. Any other value needs a `falloff_reason` |

**Display limit.** At night exposure multiplies light by tens of thousands, so a lamp near the ground would turn it white. `Lamp.energy(exposure, gain)` bends the light so that a pool is never brighter on screen than ground in direct noon sun. A dim lamp keeps its real light, and the brighter of two pools always stays brighter. Runway floods keep their own limits, because exposure already follows them. [Lenses and halos](plans/local-lights.md#lens-and-halo-limits-to-replace) still have separate limits. Two lights stay outside the table: lightning, and a faint sky-coloured fill on trucks at night (`NightSkyFill`).

### Add or change a lamp

1. Add it to the [lamp table](#lamp-table). Call `apply_falloff()` on the light once and set `light_energy` from `energy()`. A test fails for a lamp that skips the table.
2. Set the lens with `Exposure.lens_energy(day_level)`. Drive the lens and the light from the same state, on the simulation clock.
3. Compare energies as a ratio, not with `is_equal_approx()`: night lamps are smaller than its fixed tolerance.
4. Check it at Day, Golden hour, Night full moon and Night no moon with the [reference set](tools/graphics.md#lighting-reference-set). A value tuned at Day can be 100,000 times too bright at night.
5. Take the moment it comes on from its [group](#local-lights), never from the sun's height or the clock. Register it with the selector, and make it cost nothing when it is off.
6. Test the light on a surface, not only the lens. [Receiver tests](plans/local-lights.md#acceptance)

## What each renderer can draw

| | Compatibility (Standard) | Mobile (Apple Standard) | Forward+ (High) |
| --- | --- | --- | --- |
| Lights per mesh | 16 omni + 16 spot | 8 omni + 8 spot. At night this [drops the threshold stakes' pools](research/dynamic-lighting/exposure-2026-12-23.md#stake-pools-that-mobile-drops) beside an aircraft | 512 clustered elements in view |
| Fill by direction | No, one flat colour | Yes | Yes |
| Lake mirrors the bank and trees | No | No | Yes |
| Ambient occlusion | Off | Not available in the engine | On, with multiple bounces |
| Soft sun shadow edges (PCSS) | No | No | On |
| Screen-space bounce light | No | No | Option |
| Contact shadows in screen space | No | Not available in the engine | No: they draw [stripes on grass](research/dynamic-lighting/phase-d-2026-12-25.md#contact-shadows-of-the-engine) |
| Volumetric light shafts | No | No | Trial, `OPENRC_RT_SHAFTS=on` |

[Renderer selection](VISUAL-QUALITY-PLAN.md) · [Optional ray tracing](plans/optional-ray-tracing.md)

## Clock, pause and saved flights

- The sky follows the simulation clock. Pause holds it. Shaders never read `TIME`.
- Sky time is not part of the weather identity or the aircraft state.
- A paired flight-and-sky checkpoint works for a fixed-time snapshot. Every Field World time refuses it, even a held one. [Open steps](plans/dynamic-lighting.md#time-of-day-steps)

## Rules that keep the picture correct

- Compute light in linear colour. Convert to sRGB only for a property that expects it.
- Give smoke, dust and shadow decals a lit material or pure black. An unshaded grey turns white at night, and so does a fixed `EMISSION`, also in a paint. [Choose a meaning for each glow](#local-lights).
- Never multiply a surface colour or a lamp by exposure to "fix" a dark view. Change the light or the exposure rule.
- Compare images at one tick, camera, exposure and tone curve, with one change at a time.
- Judge at 1920×1080 from the pilot camera first. Orientation of a small aircraft matters more than any effect.
- Give a costly effect a switch, and prove it costs nothing when off.

## Who owns what

| Subject | Page |
| --- | --- |
| Lighting plan, units, exposure, ambient, time of day | [Dynamic lighting plan](plans/dynamic-lighting.md) |
| Aircraft lamp controls and authoring | [Aircraft lighting](AIRCRAFT-LIGHTING.md) |
| Fitting, leakage and pilot tests at night | [Night flight](plans/night-flight-lighting.md) |
| Real lights in the normal renderer, and how many | [Local lights](plans/local-lights.md) |
| Sun disc and glare · Moon | [Sun](plans/sun.md) · [Moon](plans/moon.md) |
| Shadows | [Game shadows](plans/shadows.md) · [C++ lab](plans/native-shadows/README.md) |
| Clouds and storms | [Sky, clouds and storms](plans/sky-clouds-weather.md) |
| Balloons, airliners and meteors at night | [Light in the night sky](plans/ambient-night-lighting.md) |
| Ray-traced light | [Player modes, lighting contributions and experiments](plans/optional-ray-tracing.md) |
| Known traps | [Models and rendering learnings](learnings/models-and-rendering.md) |
