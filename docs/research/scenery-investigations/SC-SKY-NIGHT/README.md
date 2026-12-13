# Night sky study · Light, depth and scale

[Developer plan](../../../plans/ambient-night-lighting.md) · [Scenery](../../../SCENERY-PLAN.md#native-sky-passes) · [Interactive study](../../../../research/scenery/Night-Study.html) · [C++ checks](../../../../research/scenery/NightLab.cpp)

**12 December 2026 · Source baseline [a0a1570](https://github.com/bultodepapas/OpenRCsimulator/commit/a0a1570df3654716be0153ca3ecf131cb04469f8).** Three kinds of evidence appear here. The field captures record existing rendering. The photographs guide art direction. The offline checks measure scalar math. An in-engine capture of the proposed passes is still required.

## Start with the field

![Current station and barrier under the existing night paths](../../night-flight-lighting/night-review-2026-12-11.jpg)

Repeat the [field audit](../../night-flight-lighting/night-light-audit-2026-12-11.md) with the same pilot, lamp, barrier and exposure. One recorded selection filled all eight traced light slots. The open spaces between the slats must survive. Compare the new subject against the sky above the station, then mask the subject and compare the unchanged foreground.

| Local light noise | Window spill |
| --- | --- |
| ![Untraced station, traced grain and patched result](../../night-flight-lighting/lamp-grain-2026-12-12.jpg) | ![Existing window lighting comparison](../../night-flight-lighting/window-spill-2026-12-11.jpg) |
| The existing floor probe reported 0.082 → 0.014 with [patch 0009](../../../../tools/graphics/raytracing/README.md#patches). Keep engine versions separate. | Keep this porch as a control. An overhead burner or airliner must never add a local pool of light here. |

## Photographic references

Select a photograph for the source file, metadata and license. Images link to full-frame Wikimedia Commons previews or originals, with display width limited here. They require a network connection. No photograph is packaged as game art. Use original meshes, patterns and materials. Exposure, processing and lens vary between photographs, so use relative shapes and contrast within each view. Avoid deriving absolute brightness, flight rules or pulse duration from them.

### A · Light inside fabric

Start with the same three grounded balloons at Lift Off Levin. Only the airborne example below guides the appearance of a group in flight.

| Open the original and credits | What to compare in OpenRC |
| --- | --- |
| [<img src="https://upload.wikimedia.org/wikipedia/commons/thumb/6/61/Hot_air_balloons_glowing_in_the_evening_at_Lift_Off_Levin_night_glow.jpg/960px-Hot_air_balloons_glowing_in_the_evening_at_Lift_Off_Levin_night_glow.jpg" width="320" alt="Levin at blue hour">](https://commons.wikimedia.org/wiki/File%3AHot_air_balloons_glowing_in_the_evening_at_Lift_Off_Levin_night_glow.jpg) | **[Levin at blue hour](https://commons.wikimedia.org/wiki/File%3AHot_air_balloons_glowing_in_the_evening_at_Lift_Off_Levin_night_glow.jpg)** · Pseudopanax · Public domain<br><br>1/26 s. Save a clean frame of the sky between the mouth and basket. Keep the visible side of the envelope darker than the illuminated lower gores. |
| [<img src="https://upload.wikimedia.org/wikipedia/commons/a/a5/Hot_air_balloons_glowing_at_night_at_Lift_Off_Levin_night_glow.jpg" width="320" alt="The same three balloons at night">](https://commons.wikimedia.org/wiki/File%3AHot_air_balloons_glowing_at_night_at_Lift_Off_Levin_night_glow.jpg) | **[The same three balloons at night](https://commons.wikimedia.org/wiki/File%3AHot_air_balloons_glowing_at_night_at_Lift_Off_Levin_night_glow.jpg)** · Pseudopanax · Public domain<br><br>1/30 s. Compare the cloth against the first photograph. Hold the skin assignment fixed. Leave dark load tapes and color variation in the fired state. |
| [<img src="https://upload.wikimedia.org/wikipedia/commons/7/73/Albuquerque_Balloon_Fiesta_Dawn_Patrol.jpg" width="320" alt="Albuquerque Dawn Patrol">](https://commons.wikimedia.org/wiki/File:Albuquerque_Balloon_Fiesta_Dawn_Patrol.jpg) | **[Albuquerque Dawn Patrol](https://commons.wikimedia.org/wiki/File:Albuquerque_Balloon_Fiesta_Dawn_Patrol.jpg)** · Chyeburashka · [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/)<br><br>Aerial silhouettes and lit envelopes share the frame. In a handoff, let each balloon follow its own heat demand. A dark incoming balloon is valid. |
| [<img src="https://thumb.wikimedia.org/wikipedia/commons/thumb/3/31/View_inside_a_hot_air_balloon_envelope_with_burner_flame_in_the_Yarra_Valley.jpg/960px-View_inside_a_hot_air_balloon_envelope_with_burner_flame_in_the_Yarra_Valley.jpg" width="320" alt="Inside a Yarra Valley envelope">](https://commons.wikimedia.org/wiki/File%3AView_inside_a_hot_air_balloon_envelope_with_burner_flame_in_the_Yarra_Valley.jpg) | **[Inside a Yarra Valley envelope](https://commons.wikimedia.org/wiki/File%3AView_inside_a_hot_air_balloon_envelope_with_burner_flame_in_the_Yarra_Valley.jpg)** · KeepActive Australia · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)<br><br>Follow the radial seams and how the flame occupies only part of the throat. Paint a transmission mask in fabric coordinates and break it at the load tapes. |
| [<img src="https://thumb.wikimedia.org/wikipedia/commons/thumb/c/c4/Flames_from_burner_in_hot_air_balloon.JPG/960px-Flames_from_burner_in_hot_air_balloon.JPG" width="320" alt="Burner flame from below">](https://commons.wikimedia.org/wiki/File:Flames_from_burner_in_hot_air_balloon.JPG) | **[Burner flame from below](https://commons.wikimedia.org/wiki/File:Flames_from_burner_in_hot_air_balloon.JPG)** · Sunridin · [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)<br><br>Check the gap between the hardware and skirt in the Close mesh. Keep a small intense core and a wider warm region. Check from underneath at maximum basket swing. |

### B · The sky still catches the Sun

| Open the original and credits | What to compare in OpenRC |
| --- | --- |
| [<img src="https://thumb.wikimedia.org/wikipedia/commons/thumb/a/a3/Contrails_generated_by_Boeing_777-300ER.jpg/960px-Contrails_generated_by_Boeing_777-300ER.jpg" width="320" alt="777-300ER at altitude">](https://commons.wikimedia.org/wiki/File:Contrails_generated_by_Boeing_777-300ER.jpg) | **[777-300ER at altitude](https://commons.wikimedia.org/wiki/File:Contrails_generated_by_Boeing_777-300ER.jpg)** · VAS AVIATION SPOTTER · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)<br><br>1/500 s. At high magnification separate the swept wings from the origin of the two trails. At ordinary scale combine both wakes into one filtered strip. A slight gap ahead of the ice helps. |
| [<img src="https://thumb.wikimedia.org/wikipedia/commons/thumb/1/18/131127A-320-Airliner-ContrailsAtSunset.jpg/960px-131127A-320-Airliner-ContrailsAtSunset.jpg" width="320" alt="A320 at sunset">](https://commons.wikimedia.org/wiki/File%3A131127A-320-Airliner-ContrailsAtSunset.jpg) | **[A320 at sunset](https://commons.wikimedia.org/wiki/File%3A131127A-320-Airliner-ContrailsAtSunset.jpg)** · EditorASC · [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/)<br><br>1/180 s. Check the brighter old wake relative to the tiny body. A fading source can leave ice visible after the aircraft exits. |
| [<img src="https://thumb.wikimedia.org/wikipedia/commons/thumb/5/55/Sunset_contrail_%2845528231262%29.jpg/500px-Sunset_contrail_%2845528231262%29.jpg" width="320" alt="Sunset contrail">](https://commons.wikimedia.org/wiki/File:Sunset_contrail_%2845528231262%29.jpg) | **[Sunset contrail](https://commons.wikimedia.org/wiki/File:Sunset_contrail_%2845528231262%29.jpg)** · Mike McBey · [CC BY 2.0](https://creativecommons.org/licenses/by/2.0/)<br><br>1/350 s. Try a salmon tint while the ground is already cool. Test a long trail across the solar terminator with the camera locked. |
| [<img src="https://thumb.wikimedia.org/wikipedia/commons/thumb/3/30/Train%C3%A9e_d%27avion_s%27%C3%A9largissant_devant_la_lune_contrail_and_moon_in_the_night.jpg/500px-Train%C3%A9e_d%27avion_s%27%C3%A9largissant_devant_la_lune_contrail_and_moon_in_the_night.jpg" width="320" alt="Widening ice crossing the Moon">](https://commons.wikimedia.org/wiki/File:Train%C3%A9e_d%27avion_s%27%C3%A9largissant_devant_la_lune_contrail_and_moon_in_the_night.jpg) | **[Widening ice crossing the Moon](https://commons.wikimedia.org/wiki/File:Train%C3%A9e_d%27avion_s%27%C3%A9largissant_devant_la_lune_contrail_and_moon_in_the_night.jpg)** · Lamiot · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)<br><br>1/30 s. Let pale grey scatter become a darker veil against a bright disc. Keep a spread-out remnant, with no persistent white emitter. |
| [<img src="https://upload.wikimedia.org/wikipedia/commons/thumb/6/65/Aircraft_lights_with_long_exposure.JPG/960px-Aircraft_lights_with_long_exposure.JPG" width="320" alt="Aircraft lights on a long exposure">](https://commons.wikimedia.org/wiki/File%3AAircraft_lights_with_long_exposure.JPG) | **[Aircraft lights on a long exposure](https://commons.wikimedia.org/wiki/File%3AAircraft_lights_with_long_exposure.JPG)** · Kprateek88 · [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/)<br><br>Read the separated pulse marks as samples in time. This is an approach example. Omit approach lights in the cruise model and avoid painting a dotted line. |
| [<img src="https://thumb.wikimedia.org/wikipedia/commons/thumb/b/bf/An_aircraft_in_the_night_sky.jpg/960px-An_aircraft_in_the_night_sky.jpg" width="320" alt="Aircraft in the night sky">](https://commons.wikimedia.org/wiki/File%3AAn_aircraft_in_the_night_sky.jpg) | **[Aircraft in the night sky](https://commons.wikimedia.org/wiki/File%3AAn_aircraft_in_the_night_sky.jpg)** · Talesofaviewfinder · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)<br><br>8 seconds. The bright line accumulates motion. Freeze a simulation frame after the flash and check for a ghost of the previous position. |

The [FAA overview](https://www.faa.gov/contrails) explains ice formation and persistence. [NASA’s crescent Moon pass](https://science.nasa.gov/image-article/apod-2007-june-5-jet-approaching-a-crescent-moon/) offers a separate scale and overlap check. Compare the [AOPA orientation guide](https://www.aopa.org/news-and-media/all-news/2020/january/flight-training-magazine/what-am-i-nav-lights) with the near wing in each direction. Flash timing here follows the simulator’s existing convention.

<details>
<summary>Study C · Reveal the internal design references</summary>

### A classic saucer

These are two real, stationary structures. They supply shape and lighting references for a fictional object. Keep the underside readable when only a few windows are resolved.

| Open the original and credits | What to compare in OpenRC |
| --- | --- |
| [<img src="https://upload.wikimedia.org/wikipedia/commons/thumb/6/6e/Moonbeam_UFO.JPG/960px-Moonbeam_UFO.JPG" width="320" alt="Moonbeam roadside sculpture, Ontario">](https://commons.wikimedia.org/wiki/File:Moonbeam_UFO.JPG) | **[Moonbeam roadside sculpture, Ontario](https://commons.wikimedia.org/wiki/File:Moonbeam_UFO.JPG)** · P199 · Public domain<br><br>Use the shallow dome, broad lens and turned edge as silhouette references. Build an original profile with a shadowed underside. |
| [<img src="https://thumb.wikimedia.org/wikipedia/commons/thumb/5/5f/UFO_Nov%C3%BD_most.jpg/960px-UFO_Nov%C3%BD_most.jpg" width="320" alt="Nový Most tower restaurant, Bratislava">](https://commons.wikimedia.org/wiki/File%3AUFO_Nov%C3%BD_most.jpg) | **[Nový Most tower restaurant, Bratislava](https://commons.wikimedia.org/wiki/File%3AUFO_Nov%C3%BD_most.jpg)** · HellSpawn754 · [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/)<br><br>Read the band of cool light against a dark body. Recess the apertures, keep a dark gap between them and let perspective compress their spacing toward the ends. |

</details>

## Reproduce the math

Run `bash research/scenery/verify.sh` from the repository root on Linux with GCC and Python 3. For the small study alone use the following commands.

```sh
g++ -std=c++17 -ffp-contract=off -O2 -Wall -Wextra -Werror -pedantic research/scenery/NightLab.cpp -o /tmp/openrc-night
/tmp/openrc-night
```

For a centered eastbound crossing, 1,080 internal pixels vertically, eye at 1.7 m and 231.5 m/s lateral speed, the [lab](../../../../research/scenery/NightLab.cpp) projects length, foreshortened span and motion at 60 Hz.

| Vertical FOV | 9 km north, px | px/frame | 24 km north, px | px/frame |
| ---: | ---: | ---: | ---: | ---: |
| 1° | 166.577 × 115.553 | 17.107 | 88.517 × 32.629 | 9.090 |
| 6° | 27.738 × 19.242 | 2.849 | 14.740 × 5.433 | 1.514 |
| 50° | 3.117 × 2.163 | 0.320 | 1.657 × 0.611 | 0.170 |
| 120° | 0.839 × 0.582 | 0.086 | 0.446 × 0.164 | 0.046 |

The same pass spans a fraction of a pixel in the widest view and moves several body widths per second in the narrowest. Sweep focus and camera roll. A static zoomed crop cannot qualify this path.

| Offline experiment | Observed or asserted | Open question |
| --- | --- | --- |
| Solar horizon | 0.329° at 105 m, 3.313° at 10,668 m. At a field elevation of −2° only the higher fixture receives direct sun in this approximation | Compare rendered twilight, atmospheric extinction and visual continuity with the existing sky |
| Burner | Heat mask reaches half at +6 ticks, full at +12, half again at +996, zero at +1,032 | Check color and falloff on the actual 36 px envelope during a handoff |
| Flash duty | Four offsets per rate at 30, 60, 144 and 240 Hz each integrate to 120 ms white and 80 ms red per second in accepted time | Moving pixel footprint, time compression, temporal reconstruction and perception still need video |
| Exposure and direction | Five exposure values, invalid exposure, cloud cutoff, side change on reversal, pause and seek checks | Confirm the actual lamp projection and compositing in both backends |
| Repeated apertures | A 16-cycle cosine at 16 fixed centers goes completely dark at half phase. A single travelling maximum averages 0.5 over 16 equally weighted lamps at 1,024 phases | A visible arc has unequal projected areas. Test energy against a filtered visible reference, including occlusion |

## Shooting star

[Plan and acceptance checks](../../../plans/ambient-night-lighting.md#a-shooting-star-on-a-clear-night) · [Interactive study D](../../../../research/scenery/Night-Study.html#meteor) · [Native math fixture](../../../../research/scenery/NightLab.cpp)

On 12 December 2026 the [world controller](https://github.com/bultodepapas/OpenRCsimulator/blob/8d7c35722be6c2b07b354e7183da87e0f81d1f0b/app/render/world/world.gd) could build the catalogue for flowing time even during the day. The [star shader](../../../../app/render/world/stars.gdshader) evaluates clouds per star. Use the field’s solar elevation to gate an event and sample the mask along the moving streak.

The [NASA observing guide](https://science.nasa.gov/solar-system/meteors-meteorites/how-to-photograph-a-meteor-shower/) gives several meteors per hour as ordinary context. The [International Meteor Organization](https://www.imo.net/observations/methods/visual-observation/major/observation/) describes judging brightness against nearby stars and a brief wake. Its [visual observing notes](https://www.imo.net/resources/calendar/meteor-shower-calendar-archive/english2012/) give a useful angular-speed range. These guide appearance. The proposed 8–22 minute schedule, angles and brightness curve are art choices. The player sees only the fraction inside the view and clear of clouds.

The C++ fixture projects a centered arc onto a 1,080 px high frame at 50° vertical FOV. The full 12° track spans 243.429 px, while the central 2.5° wake spans 50.537 px. The full track never appears at once. The fixture checks independent station brightness, darkness, wake extinction, reduced flashes and a common half-second sample at 30/60/144/240 Hz across a 1,024 s boundary. It does not exercise engine scheduling or GPU visibility.

For the illustration, choose **D · Shooting star** and play from the start. At 1.35 s the point begins, at 1.70 s the taper is clear, at 1.95 s the head is gone, and at 2.075 s only the original sky remains. The illustration forces this one event for review. Its daylight and dusk controls stay empty. The 1,920 × 1,080 offline Canvas check compared pre-event, peak and post-event pixels across all four sky presets. Only the moonlit and midnight views changed at peak. The full optimized and sanitizer run passed with the meteor checks.

## Findings from the independent review

The following issues were reproduced in the candidate studies. They concern proposed behavior. The reviewer used a fresh context and inspected the C++ and illustration independently.

| Counterexample | Change and verification |
| --- | --- |
| A double subtraction of 1.1 − 1.0 exceeds 0.1 in binary64. The first 100 ms interval could drop a flash entirely | Compare local tick endpoints. The exact 24-tick window starting at 240 returns 0.6 duty. Test four 10 Hz origins and discard the 25-tick gap |
| The first cloud test let 0.026 through directly just above the cutoff | The C++ function now checks the combined smooth transition at 0.026, 0.05 and 0.08. The first gives about 0.00002547 |
| Recomputing a route from the current sky erased a visible pass at 5 s for key 8172, ordinal 4 | The admission function now returns an immutable route for the caller to retain. The sampler takes a tick and the bound route. The regression demonstrates the failure if a caller rebinds |
| Turning on stars shifted the horizon by about 15 px in a 940 × 465 comparison | Reset the landscape and grass random streams independently. Align illustrated ignition with the 12-tick rise |
| A global mean can hide strong modulation on just the visible arc | Test 256 phases of eight projected openings. At 2.78 px minor diameter the filtered arc is steady. The study also reduces the unresolved jet footprint |

**Local run, 12 December 2026.** The complete Bash runner passed on Linux with GCC 14.2.0, including optimized and ASan/UBSan output comparisons. Leak detection was off. A separate Node Canvas check exercised the HTML at 940 × 465 and 352 × 380, all three subjects, all four skies, view changes, deterministic seeking, heading, pulse edges, steady mode and playback. Full browser layout, the game, device frame times and RT admission remain untested here.

**Limit of the interactive study.** Download the HTML and open locally. The field setting illustrates angular scale. Inspect and Basket enlarge details. The canvas uses scripted motion, illustrative materials and an artistic exposure curve. Use native fixtures for decisions about trajectory, timing and performance. Capture the rendered scene for color, anti-aliasing, RT and visibility decisions.
