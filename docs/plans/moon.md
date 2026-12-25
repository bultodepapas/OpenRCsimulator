# Moon rendering and night acceptance

Field World nights draw a real Moon with phases, moonlight, glare and eclipses. **Open:** night looks, corona and halo, one night route for all time settings, saved lunar state, extra menu controls, target cost and pilot review. An astronomical time-of-day (TOD) flight still shows a moonless sky.

Field World owns FW-MOON (M-D1). M-D2 (render path) and M-D9 (ephemeris) are settled. The other M-D choices are working defaults until the owner reviews them. [Field World](../FIELD-WORLD-PLAN.md) · [Dynamic lighting](dynamic-lighting.md) · [Roadmap](../../ROADMAP.md)

## 1. Where the Moon appears

| Route | Behavior |
| --- | --- |
| Home and direct Field World time | A preset, or `--time=HH:MM --date=YYYY-MM-DD`, builds the lunar sky. Direct time is frozen by default, also for `--time_of_day=moonrise`. Home's Evening and Moonrise run at 20×. Day keeps its fixed calibrated sun |
| Conditions and pause | Both use the same controls. An astronomical snapshot overrides Field World, even if its editor shows a lunar summary. **View at night** requests a TOD night where the time is editable. A held Field World clock still allows Moon edits. [Sky controls](sky-clouds-weather.md) |
| Other flights | Natural Random uses a TOD snapshot. A helicopter can inherit a Field World night; its pause menu has no sky editor |

## 2. Lunar state

[Lunar](../../app/render/world/lunar.gd) computes position, size, phase, orientation, libration, airmass and eclipses in float64 from date, time, UTC offset and place. Rise and set use the refracted upper edge, and some days have neither. Schlyter's method met the eclipse timing need, so M-D9 kept it. [Fixtures](../../app/tests/fixtures/moon_reference_v1.json)

## 3. Flight time and saved state

- The sky follows the simulation clock, sampled every 30 sky seconds and interpolated. Pause holds it. Shaders never read `TIME`. [World](../../app/render/world/world.gd) · [Rendering rules](../../app/render/AGENTS.md)
- Moon settings are not part of weather identity, aircraft state or traces. Compare Day pixels across Moon-only changes on one pipeline. SUN-D2 changed the solar part of that baseline separately.
- Home remembers Moon choices. Technical checkpoints refuse Field World time, even a frozen night. Natural Random and paused edits use the Field World moon; only a legacy lighting config has none. Saved lunar state is open under FW-MOON-09/12 and TOD-09c2. [Checkpoints](../../app/main.gd) · [TOD context](../../app/render/time_of_day_lighting.gd)

## 4. Architecture

### Render-path choice

The sky shader draws the disc and its glow before the clouds, and leaves both out of reflections. A mesh would need its own cloud cover (FW-MOON-01, M-D2). Per-frame sky writes are allowed only when sky radiance is unused or High's 256-pixel realtime filter is active. High trades reflection quality for smooth motion. Lake reflections update more slowly. [Sky shader](../../app/render/sky.gdshader) · [High continuity and cost](../research/visual-quality-implementation/VQ-07/sky-continuity-2026-10-21/README.md)

### Disc, field lighting and eclipses

- **Disc.** McEwen lunar-Lambert shading, normalized to the Krisciunas–Schaefer (KS91) phase law. Earthshine follows Earth's phase. Low Moons redden and flatten. Night mapping (peak 0.7, gamma 0.55) keeps edge and earthshine detail; Day uses physical contrast. [Disc shader](../../app/render/world/moon_disc.gdshaderinc) · [Photometry](../research/field-world/FW-MOON-03/README.md)
- **Field light.** One directional light follows the brighter source. Shadows fade as its share falls, and ambient light dominates at the change. A second light across five ground shaders gained little. Moonlight keeps the cool `#b4c8ff` tint. [Sky state](../../app/render/world/sky_state.gd) · [Handover study](../research/field-world/FW-MOON-06/README.md)
- **Eclipses.** The penumbra uses the visible part of the Sun. The umbra uses Ugolnikov's measurements from one eclipse. Field light, sky, glow and eye adaptation dim together. [Model](../research/field-world/FW-MOON-10/README.md)

### Assets

The CGI Moon Kit 4720 supplies the 2048×1024 LROC color map, copied unchanged, and LOLA heights for the 1k normal map. Its color is made for appearance. Credit **NASA's Scientific Visualization Studio** without implying endorsement. M-D6 keeps 4k textures for a telescope camera. Verify with `moon_texture.py --check`. [Provenance and hashes](../../assets/sky/moon/PROVENANCE.json) · [Notice](../../app/assets/sky/moon/LICENSE.md) · [Tool](../../tools/world/README.md#moon-textures-fw-moon-04)

### In the atmosphere

The glow around the Moon follows sky brightness, haze and eclipse. FW-MOON-08b kept the global star calibration, because extra loss near the Moon is at most 0.12 magnitude; revisit it if a night look changes that calibration. When the solar disc is off, the shared glare overlay uses the Moon and causes no afterimage. [Analysis](../research/field-world/FW-MOON-08/README.md) · [Glare source](../../app/render/world/moon_glare.gd) · [Sun optics](sun.md)

## 5. Options and menu

Settings are stored as `openrc-moon-config v1` under `[moon] config`. The command line wins over environment, then saved preferences, then defaults. Direct launches skip preferences. A bad override warns and keeps the earlier value. [Configuration](../../app/environment/moon_config.gd) · [Preferences](../../app/app_state/preferences.gd)

| Option / environment | Values |
| --- | --- |
| `--moon` / `OPENRC_MOON` | `real` (default), `off` or `phase:<name>`. Off removes disc, moonlight and lunar sky. A phase finds the closest match within ±15 days; its default is `full` |
| Phase names | `new`, `waxing_crescent`, `first_quarter`, `waxing_gibbous`, `full`, `waning_gibbous`, `last_quarter`, `waning_crescent` |
| `--moon-size` / `OPENRC_MOON_SIZE` | `real` (default) or `large`, twice the diameter (M-D5) |
| `--moonlight` / `OPENRC_MOONLIGHT` | `real` (default) or `bright`, three times the light (M-D5) |
| `--moon-halo` / `OPENRC_MOON_HALO` | `auto` (default) or `off`, for glow and glare |
| `--night-look` / `OPENRC_NIGHT_LOOK` | `eye` (default), `cinematic` or `camera`. **Stored only: rendering ignores it, so all look the same** |

The menu edits mode, phase, size and moonlight in English and Spanish, and shows phase, lit fraction, rise, set and visibility. Halo and night look have no menu control. [Time controls](../../app/ui/time_of_day_controls.gd) · [UI checks](../research/field-world/FW-MOON-12-13/README.md)

## 6. Night presets

The [solver](../../app/render/world/conditions.gd) searches up to 400 days for a Moon at least 97% lit within ±100° of north, the default field's view. Other runways need their own heading. At 40° N, 3.7° W, UTC+2:

- **Moonrise, time passing** starts at 19:30 on 26 September 2026. At 20:20 the Moon is at azimuth 89°, elevation 5°.
- **Night, full moon** is 22:00 on 27 September: azimuth 92°, elevation 19°, 98% lit.
- **Night, no moon** uses a new-moon date. The older view is 30 June 2026 at 01:15.

[Criteria and captures](../research/field-world/FW-MOON-11/README.md) · [Former preset](../research/field-world/FW-MOON-03b/README.md#verification)

## 7. Steps

### Open work and owner decisions

| Step and owner | What closes it |
| --- | --- |
| FW-MOON-07 · Field World, owner (M-D4), as [LGT-35](dynamic-lighting.md#c3--night-eyes) | Eye is built and on by default on High and Mobile ([how](../LIGHTING.md#night-vision)); lamp, campfire and navigation colours stay. Open: a blinded comparison of Eye with the cool tint (Settings → Night vision: Off), and whether to add Camera (warm moonlight, blue sky). Without a preference for Eye, Off becomes the default |
| FW-MOON-08 · Field World, Landscape | Thin-cloud transmission `exp(−τ)`, a corona sized by droplets, and an ice halo only in cirrostratus with a red inner edge at 21.8° ± 0.3°. Compare nine skies, twilight earthshine, banding and the low lake reflection. Storm-bank light belongs to FW-84 |
| FW-MOON-09 / FW-MOON-12 · Natural Random and saved nights (M-D7) | The sky, moon and lamps of these sessions are delivered ([LGT-14](dynamic-lighting.md#a3--one-route)). Test Home, pause, **View at night** with a moonless choice, Natural Random and helicopter. Save and restore the resolved Moon and edits |
| FW-MOON-11 · Field World, owner (M-D3) | Review the presets with new FW-23/FW-84 night captures. Decide whether to offer the eclipse of 18 October 2032, 19:00 UT: Moon 17° high, 45 minutes of totality in view. The 31 December 2028 Moon rises in civil twilight. [Survey](../research/field-world/FW-MOON-10/README.md#3-at-the-reference-field-the-eclipse-event) |
| FW-MOON-13 · UI, TOD (M-D8) | Preview with the real disc shader. Jumps to moonrise, highest and moonset within ±2 min, disabled with a reason when absent. Halo and night-look controls. Phase in Home's label. **Tonight** reads the system clock once and stores a date. Check both languages, keyboard and gamepad |
| FW-MOON-14 · Visual Quality, pilot, owner | Moon cost ≤0.15 ms p95 at 1920×1080 within the shared +0.5 ms budget, then higher resolutions, 720p last, and native pixels on Retina. Fly FW-36 blinded at dusk, moonlight and dark night with the light kit on and off, for Gate FW-N. [Field acceptance](../FIELD-WORLD-PLAN.md#acceptance-and-research) · [Apple](apple-silicon-performance.md#display-graphics-and-physics-routes) |

### Recorded checks

Records from 19 October 2026 cover their fixtures and mostly software-rendered views.

| Step | Result |
| --- | --- |
| FW-MOON-00 / FW-MOON-02 | Worst errors: 4.0′ in position, 1.23 min in rise and set, 0.090° in libration, 3.75 min at greatest eclipse. [Audit](../research/field-world/FW-MOON-00/README.md) · [Comparison](../research/field-world/FW-MOON-02/README.md) · [Fixture tool](../../tools/world/moon_fixtures.py) |
| FW-MOON-01 / FW-MOON-03b | Smooth motion at 6° zoom: at most 0.21 px per frame, down from 14.1 px jumps. GDU-05c confirmed the path on an RTX 3090. [Spike](../research/field-world/FW-MOON-01/README.md) · [Motion](../research/field-world/FW-MOON-03b/README.md) · [Hardware](../research/engine-upgrade/GDU-03/rendering/moon/README.md) |
| FW-MOON-03 / FW-MOON-04 / FW-MOON-05 | Disc brightness within 1% of KS91. Rotation within ±0.5° of eight NASA views. [Disc](../research/field-world/FW-MOON-03/README.md) · [Assets](../research/field-world/FW-MOON-04/README.md) · [Overlays](../research/field-world/FW-MOON-05/README.md) |
| FW-MOON-06 (06a–d) | Smooth twilight and shadow handover; largest west-sky frame change fell from 5.05% to 0.07%. [Series](../research/field-world/FW-MOON-06/README.md) |
| FW-MOON-08a–c / SUN-07 | Glow ratio 1.01 of prediction. A Stik near the Moon kept contrast close to the model. [Evidence](../research/field-world/FW-MOON-08/README.md) |
| FW-MOON-10 | Totality within 2.9 min. The shallow January 2028 partial phase is 8.9 min short. Modeled mid-totality in May 2022 is −1.67 magnitude against −0.8 ± 0.3 observed. [Contacts](../research/field-world/FW-MOON-10/README.md) |
| FW-MOON-11 / FW-MOON-12 / FW-MOON-13 | Presets, preferences and the present controls. [Presets](../research/field-world/FW-MOON-11/README.md) · [Preferences and UI](../research/field-world/FW-MOON-12-13/README.md) |

GPL material is used as a research reference only. [Sources, licenses and hashes](../research/field-world/FW-MOON-00/sources.json)
