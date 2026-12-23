# How dynamic lighting works

This guide explains the light the game draws today: where it comes from, what units it uses, how exposure works and how to add a lamp without breaking the picture. Start here before you change a light, a sky or a tone curve.

- **What to improve next:** [dynamic lighting plan](plans/dynamic-lighting.md) (steps `LGT-…`). Read its [table of known gaps](plans/dynamic-lighting.md#where-we-stand) before you tune a scene, so that you do not tune around a fault
- **Measurements behind both pages:** [lighting audit](research/dynamic-lighting/audit-2026-12-22.md) and [light at every hour and sky](research/dynamic-lighting/review-2026-12-23.md)

Light is presentation only. It reads accepted simulation state, never writes it, and never changes how a vehicle moves.

## Choose the light

**In the game.** Home stores the time of day. **Pause → Time of day & sky** edits it in flight where the route allows it. The sky card (clear, overcast, storm…) is a separate choice and does not change the wind. **Random sky at startup** is on by default, so any of the nine cards can meet any hour. Check a lighting change under a heavy card too.

| Choice | What happens |
| --- | --- |
| Day | A fixed sun at 45° elevation, with the original calibrated look |
| Dawn, Golden hour, Sunset, Blue hour, Northern winter noon | A held sun for a stated date and place |
| Evening, time passing (Home default) | Starts with the sun at 6° and runs 20 times faster than the flight clock |
| Moonrise, time passing | The same speed, on a full-moon date |
| Night, full moon · Night, no moon | A held night |

**From the command line.** Direct launches ignore the saved Home choice. Command-line and environment values win over it.

```sh
"$(app/get-godot.sh)" --path app -- --quick-flight --time_of_day=night
"$(app/get-godot.sh)" --path app -- --quick-flight --time=18:30 --date=2026-06-21 --lat=40 --lon=-3.7 --utc_offset=2
```

[Time names](../app/render/world/conditions.gd) · [Sky cards](plans/sky-clouds-weather.md#what-the-player-can-change) · [Moon options](plans/moon.md#5-options-and-menu)

## Three routes build the light

The same scene can be lit by three different paths. They do not agree on exposure, moonlight or lamp brightness. Know which one you are looking at before you tune anything.

| | Fixed Day | Field World time | Time-of-day snapshot (TOD) |
| --- | --- | --- | --- |
| Used by | Home → Day, launches with no time | Every other Home time, `--time_of_day`, `--time` | Natural Random, a paused time edit, a lighting config |
| Sun | Fixed: azimuth 225°, elevation 45° | From date, time and place | From date, time and place |
| Moon | None | Real phases, moonlight, eclipses | None; the sky is moonless |
| Sky colour | Calibrated constants | [Sky table](../app/data/sky/sky_table.json) by sun elevation, anchored to the Day look at 45° | Curves with hand-set colours |
| Exposure | Constant 0.6 | [Adapts](#exposure-and-tone-curve) from 0.6 to about 600,000 | Constant 0.6 at every hour |
| Tone curve | ACES | ACES by day, AgX at low sun and night | ACES at every hour |
| Floods, windsock, clubhouse and campfire | As authored | As authored | Multiplied by 1,000 before their display limits. Set when the flight is built; a paused edit does not update it |
| Every other lamp, with landing lights and real runway lamps | As authored | As authored | As authored, so close to invisible |
| Fill light under a card other than Classic | Dimmed by the card | Dimmed by the card | The card's daytime level, also at night |

[LGT-14](plans/dynamic-lighting.md#a3--one-route) replaces the snapshot column. Every airplane, helicopter, multirotor, airship and truck session builds its outdoor world through [world.gd](../app/render/world/world.gd), so a change there reaches them all.

**From the sky to the screen:**

1. [conditions.gd](../app/render/world/conditions.gd) turns a choice into a date, time and place.
2. [sky_state.gd](../app/render/world/sky_state.gd) computes sky, sun, moon, ambient light and exposure on the CPU. With the sun between −10° and 12°, a [hand-set palette](../app/render/landscape_upgrade/twilight_palette.gd) cools the colour of the fill and keeps its brightness. [time_of_day_lighting.gd](../app/render/time_of_day_lighting.gd) does this work for snapshots.
3. [atmosphere.gd](../app/render/atmosphere.gd) applies the sky card and writes the result to the sky shader, the one directional light and the environment. `card_light()` tells the exposure how much the card dims.
4. [world.gd](../app/render/world/world.gd) adapts exposure to the current view and publishes it to shaders as `world_exposure`.
5. Each lamp owner sets its own lights. See [local lights](#local-lights).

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

**Exposure (Field World only).** The game calculates the light on level ground, then looks up how bright a grey card should be in that light (`METER_TABLE` in [sky_state.gd](../app/render/world/sky_state.gd)). The card gets darker with the light, so night stays darker than day. A second rule keeps the brightest band of the sky below 2.6 on screen (`METER_SKY_MAX`); between about 3° and −13° this rule decides. The view adapts to brighter light at 2.0 per second and to darker light at 0.35 per second.

- It **sees** the sky, the sun or moon on the ground, how much the selected sky card dims them, and the runway floods on the aircraft and on the ground in the picture.
- It **does not see** lamps on aircraft or vehicles, shelter and clubhouse lamps, the race ground, the campfire, crash fire, strobes, lightning or the moving shade of single clouds. Most of these would make the whole picture jump. [Reasons and measurements](research/dynamic-lighting/exposure-2026-12-23.md#the-rule)

Pass the camera to `World.adapt()` in a new view. Without it, only the light at the target counts.

Exposure is calculated, not measured from the image. Godot's automatic exposure works only on Forward+ and averages the whole screen, so it is not used.

**Tone curve (Field World).** A held time uses ACES down to a sun elevation of −1° and AgX below it. A flowing time picks one curve at the start and keeps it: AgX if it starts below 10°. So Golden hour uses ACES while Evening, which starts with the same sun, uses AgX. ACES was chosen in a daylight readability sweep; AgX keeps detail in the dark and rolls off bright lamps. [Decision and open test](decisions/graphics-policy.md#ray-traced-realism-adds-light)

**Glow** is off in every activity.

### Night light on High and Mobile

Forward+ and Mobile store light in a 16-bit image first and apply exposure later. A full-moon sky is only a few steps above zero in that image, so it broke into bands. [stored_light.gd](../app/render/world/stored_light.gd) fixes this: at low light it stores everything brighter by a power of two, up to 32,768, and divides exposure by the same number. Day is stored as before. Compatibility applies exposure first and never needs it.

The picture stays the same only if **every** light uses the factor:

| Light | Who applies it |
| --- | --- |
| Lamps, sun, moon, and the `EMISSION` of shaded materials | The engine, through the world's camera attributes |
| Sky, fill colour, haze and exposure | `stored_light.gd`, sent straight to the renderer. The `Environment` keeps its true values, so read those |
| Unshaded shaders | `encode_for_engine()` in [engine_srgb.gdshaderinc](../app/render/world/engine_srgb.gdshaderinc) |
| Shaded shaders that glow | `encode_lit_for_engine()` in the same file. Using the other one applies the factor twice |
| Shaded shaders that read the scene image | Multiply the sample by `EXPOSURE` |

After adding a shader that makes its own light, run the [stored-light check](tools/graphics.md#lighting-reference-set). The ray-tracing engine build does not use the factor yet, so its night skies still show bands.

## Ambient light and reflections

| Renderer | Classic sky, on fixed Day or a snapshot | Field World times, and every other sky card |
| --- | --- | --- |
| Compatibility and Mobile | Light from the sky's own cubemap | One flat colour from every direction. Sky reflections are also off at Field World times |
| Forward+ (High) | Light from the sky's own cubemap | One flat colour; sky reflections stay on |
| High with [Photographic daylight](VISUAL-QUALITY-PLAN.md#photographic-daylight) | 56% sky by direction, 44% fill colour, plus light returned by neutral ground | The same with the sun above 6°, fading out by 2°. Weaker under heavy cloud |

A flat colour lights the belly and the back of an aircraft equally, so shapes lose depth.

Reflections come from the sky only. Trials for the runway and the lake are off by default. [Runway trial](VISUAL-QUALITY-PLAN.md#runway-reflections)

## Shadows, clouds and air

- **Sun and moon shadows.** One directional light follows whichever is brighter. Moon shadows fade as the moon's share of the light falls. Sun shadows stay full until the disc sets. Neither reads cloud cover, so an overcast sky still casts a firm shadow. The projected shadows of scenery are built once and do not follow a flowing time. [Shadow settings and work](plans/shadows.md)
- **Cloud shade** moves across terrain, grass, distant ridges and projected shadows. Lake water joins after the first sky edit. The race ground, lake bank, buildings, trees, people and vehicles do not receive it, except in a Stik wing trial. [Cloud motion](plans/sky-clouds-weather.md#cloud-transport-and-restore)
- **Haze** has one base colour, matched to the horizon. The terrain, grass, ridge and water shaders warm it toward the sun; the engine fog on trees, buildings and vehicles does not. It does not change colour with distance or thin out with height. On Compatibility the engine stores fog in 16 bits and drops a colour channel below 0.000061, so haze breaks into red bands in late twilight and turns black at night ([LGT-18](plans/dynamic-lighting.md#a2--sunset-and-twilight)).
- **Lightning** is one shadowless directional light, tied to the storm's own schedule. Reduced and Off flash settings are always respected. [Storms](plans/sky-clouds-weather.md#distant-and-electrical-storms)
- **Sun and moon glare** is an overlay on the camera, not a light. [Sun](plans/sun.md) · [Moon](plans/moon.md)

## Local lights

A visible lamp has two parts: a **lens or halo** drawn by a shader, which lights nothing, and a **real light**, which does.

| Lights | Code |
| --- | --- |
| Aircraft navigation, strobe, landing, tape | [aircraft_lights.gd](../app/render/world/aircraft_lights.gd) · [lighting_vfx.gd](../app/render/lighting/lighting_vfx.gd) |
| Truck and car lamps | [ground_effects.gd](../app/vehicles/ground/ground_effects.gd) · [monster_car_2_lights.gd](../app/vehicles/ground/monster_car_2_lights.gd) |
| Helicopter and race course | [heli_night_lights.gd](../app/render/rotor/heli_night_lights.gd) · [race_course_visual.gd](../app/vehicles/multirotor/race_course_visual.gd) |
| Field floods, runway, clubhouse | [airfield_lighting.gd](../app/render/landscape_upgrade/airfield_lighting.gd) · [runway_lamps.gd](../app/render/landscape_upgrade/runway_lamps.gd) · [club_fixtures.gd](../app/render/landscape_upgrade/club_fixtures.gd) |
| Drone race ground: baked mast light, gate light computed from the LED frames, one real lamp for the nearest vehicle | [race_venue_view.gd](../app/render/race_venue/race_venue_view.gd) · [light.gdshaderinc](../app/render/race_venue/light.gdshaderinc) |
| Lantern under the lowest [toy parachute](plans/toy-parachute-drop.md), Forward+ with Scene lights at 3 or above, so not with Automatic | [toy_parachute_light.gd](../app/render/toy_parachute_light.gd) |
| Campfire, crash fire, lightning | [campfire.gd](../app/render/world/campfire.gd) · [effects.gd](../app/render/crash/effects.gd) · [lightning.gd](../app/render/weather/lightning.gd) |

**How many are drawn.** **Settings → Graphics → Scene lights** sets the level. The [policy](../app/render/lighting/scene_light_policy.gd) holds a limit per renderer. From level 1 to 5 the [selector](../app/render/lighting/scene_light_selector.gd) ranks field lamps, aircraft spill has a [budget of its own](../app/render/lighting/lighting_scene_budget.gd), and other lamps only take up slots. With the default **Automatic** none of this runs and every family keeps its original lamps. [Levels and open work](plans/local-lights.md)

**Lamps per mesh.** Mobile lights one mesh with at most 8 spots and 8 omnis, Compatibility with 16 of each. The engine counts every lamp whose bounding box touches the mesh's box and drops the weakest without a warning. A large mesh under many lamps therefore loses light. [ground_tiles.gd](../app/render/ground_tiles.gd) cuts the Club turf for this reason, except on High. [Evidence](research/dynamic-lighting/phase-1-2026-12-23.md#lamps-that-never-reached-the-ground-lgt-12)

**When lamps are lit.** Each family has its own rule today ([LGT-58](plans/dynamic-lighting.md#e1--one-look-for-every-lamp)):

| Lamps | On |
| --- | --- |
| Airplane, airship and toy lamps, in Auto | At once with the sun below 6°, and from 17:30 local time even in full sun |
| Helicopter | Fades in from 3° to −4°, or at 17:30 |
| Field floods, clubhouse, campfire | Fade in from 3° to −4°, or as chosen in Conditions |
| Race ground | At once when exposure passes 2.2, so never on the snapshot route |
| Trucks | Beams and neon stay on until the driver turns them off. Daylight hides them |

A dark storm by day turns no lamp on.

**Lenses and flames.** A lit lens or a flame is brighter than any screen can show. [Exposure.lens_energy()](../app/render/world/exposure.gd) keeps it at its Day brightness on screen at every hour. Trucks and crash fire use it.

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
5. Register it with the selector, and make it cost nothing when it is off.
6. Test the light on a surface, not only the lens. [Receiver tests](plans/local-lights.md#acceptance)

## What each renderer can draw

| | Compatibility (Standard) | Mobile (Apple Standard) | Forward+ (High) |
| --- | --- | --- | --- |
| Lights per mesh | 16 omni + 16 spot | 8 omni + 8 spot. At night this [drops the threshold stakes' pools](research/dynamic-lighting/exposure-2026-12-23.md#stake-pools-that-mobile-drops) beside an aircraft | 512 clustered elements in view |
| Sky reflections at Field World times | Off | Off | On |
| Ambient occlusion | Off | Not available in the engine | On, with multiple bounces |
| Soft sun shadow edges (PCSS) | No | No | On |
| Screen-space bounce light | No | No | Option |
| Contact shadows | No | No | Trial, `OPENRC_CONTACT_SHADOWS=on` |
| Volumetric light shafts | No | No | Trial, `OPENRC_RT_SHAFTS=on` |

[Renderer selection](VISUAL-QUALITY-PLAN.md) · [Optional ray tracing](plans/optional-ray-tracing.md)

## Clock, pause and saved flights

- The sky follows the simulation clock. Pause holds it. Shaders never read `TIME`.
- Sky time is not part of the weather identity or the aircraft state.
- A paired flight-and-sky checkpoint works for a fixed-time snapshot. Every Field World time refuses it, even a held one. [Open steps](plans/dynamic-lighting.md#time-of-day-steps)

## Rules that keep the picture correct

- Compute light in linear colour. Convert to sRGB only for a property that expects it.
- Give smoke, dust and shadow decals a lit material or pure black. An unshaded grey turns white at night, and so does a fixed `EMISSION`, also in a paint.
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
| Ray-traced light | [Execution](plans/ray-tracing-execution.md) · [Modes](plans/optional-ray-tracing.md) · [Realism trials](plans/ray-traced-realism.md) |
| Known traps | [Models and rendering learnings](learnings/models-and-rendering.md) |
