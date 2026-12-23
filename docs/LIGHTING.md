# How dynamic lighting works

This guide explains the light the game draws today: where it comes from, what units it uses, how exposure works and how to add a lamp without breaking the picture. Start here before you change a light, a sky or a tone curve.

- **What to improve next:** [dynamic lighting plan](plans/dynamic-lighting.md) (steps `LGT-…`)
- **Measurements behind both pages:** [lighting audit](research/dynamic-lighting/audit-2026-12-22.md) and [Phase 0 results](research/dynamic-lighting/phase-0-2026-12-22.md), 22 December 2026

Light is presentation only. It reads accepted simulation state, never writes it, and never changes how a vehicle moves.

## Choose the light

**In the game.** Home stores the time of day. **Pause → Time of day & sky** edits it in flight where the route allows it. The sky card (clear, overcast, storm…) is a separate choice and does not change the wind.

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
| Exposure | Constant 0.6 | [Adapts](#exposure-and-tone-curve) from 0.6 to about 90,000 | Constant 0.6 at every hour |
| Tone curve | ACES | ACES by day, AgX at low sun and night | ACES at every hour |
| Field lamps and campfire | As authored | As authored | Multiplied by 1,000 before their display limits. Set when the flight is built; a paused edit [does not update it](plans/dynamic-lighting.md#phase-1--one-scale-and-one-exposure) (LGT-14) |
| Aircraft landing light | As authored | As authored | As authored, so it is close to invisible |

Every airplane, helicopter, multirotor, airship and truck session builds its outdoor world through [world.gd](../app/render/world/world.gd), so a change there reaches them all.

**From the sky to the screen:**

1. [conditions.gd](../app/render/world/conditions.gd) turns a choice into a date, time and place.
2. [sky_state.gd](../app/render/world/sky_state.gd) computes sky, sun, moon, ambient light and exposure on the CPU. [time_of_day_lighting.gd](../app/render/time_of_day_lighting.gd) does this for snapshots.
3. [atmosphere.gd](../app/render/atmosphere.gd) writes the result to the sky shader, the one directional light and the environment.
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

This is a convention, not a guarantee. Airplane landing lights, field floods, truck lamps and crash fire follow it. Runway lamps and fireflies use candela values but fade with distance more slowly than real light. Helicopter lamps are limited by exposure. Shelter lamps and the campfire do not follow it. The [audit](research/dynamic-lighting/audit-2026-12-22.md#3-local-lights) lists every value as it was before [Phase 0](research/dynamic-lighting/phase-0-2026-12-22.md).

## Exposure and tone curve

**Exposure (Field World only).** The game computes how bright the current sky and ground should be, then sets `gain = (reference / current)^0.84`, limited to 1–150,000. Because the power is below 1, night stays darker than day. The view adapts to brighter light at 2.0 per second and to darker light at 0.35 per second.

- It **sees** the sky, the sun or moon on the ground, and the field floods near the view target.
- It **does not see** lamps on aircraft or vehicles, the campfire, crash fire, lightning, the selected sky card or cloud shade.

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

- **Sun and moon shadows.** One directional light follows whichever is brighter. Moon shadows fade as the moon's share of the light falls. Sun shadows stay full until the disc sets. Neither reads cloud cover, so an overcast sky still casts a firm shadow. [Shadow settings and work](plans/shadows.md)
- **Cloud shade** moves across terrain, grass, haze and water. Aircraft, vehicles, buildings, trees and people do not receive it, except in a Stik wing trial. [Cloud motion](plans/sky-clouds-weather.md#cloud-transport-and-restore)
- **Haze** has one base colour, matched to the horizon. The terrain, grass, ridge and water shaders warm it toward the sun. It does not change colour with distance or thin out with height.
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
| Campfire, crash fire, lightning | [campfire.gd](../app/render/world/campfire.gd) · [effects.gd](../app/render/crash/effects.gd) · [lightning.gd](../app/render/weather/lightning.gd) |

**How many are drawn.** **Settings → Graphics → Scene lights** sets the level. The [policy](../app/render/lighting/scene_light_policy.gd) holds a limit per renderer and the [selector](../app/render/lighting/scene_light_selector.gd) ranks field and aircraft lamps; other lamps only take up slots. Engine limits still apply: Mobile and Compatibility draw at most eight spots and eight omnis on one mesh. [Levels and open work](plans/local-lights.md)

**Lenses and flames.** A lit lens or a flame is brighter than any screen can show. [Exposure.lens_energy()](../app/render/world/exposure.gd) keeps it at its Day brightness on screen at every hour. Trucks and crash fire use it.

**Display limits.** At night one unit of light is multiplied by tens of thousands. Lamps that are not in real candela yet cap their energy at `limit / exposure` so they do not turn white. Each owner has its own limit. Truck beams have none and need none.

### Add or change a lamp

1. Write the intensity in candela with its source, and divide by 100,000. Use attenuation 2 (inverse square). Never scale the beam with exposure.
2. Set the lens with `Exposure.lens_energy(day_level)`. Drive the lens and the light from the same state, on the simulation clock.
3. Compare energies as a ratio, not with `is_equal_approx()`: night lamps are smaller than its fixed tolerance.
4. Check it at Day, Golden hour, Night full moon and Night no moon with the [reference set](tools/graphics.md#lighting-reference-set). A value tuned at Day can be 100,000 times too bright at night.
5. Register it with the selector, and make it cost nothing when it is off.
6. Test the light on a surface, not only the lens. [Receiver tests](plans/local-lights.md#acceptance)

## What each renderer can draw

| | Compatibility (Standard) | Mobile (Apple Standard) | Forward+ (High) |
| --- | --- | --- | --- |
| Lights per mesh | 8 omni + 8 spot | 8 omni + 8 spot | 512 clustered elements in view |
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
- Give smoke, dust and shadow decals a lit material or pure black. An unshaded grey turns white at night.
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
