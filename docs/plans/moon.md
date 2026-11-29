# Moon rendering and night acceptance

Home’s **Night, full moon** draws the Moon in the pilot’s view. An explicit astronomical time-of-day (TOD) snapshot still shows a moonless sky. Field World owns FW-MOON (M-D1), with TOD, UI and Visual Quality/Landscape responsible for their interfaces. The render path (M-D2) and ephemeris (M-D9) are settled. The other M-D choices are working defaults pending owner review. [Field World](../FIELD-WORLD-PLAN.md) · [Time of day](../TIME-OF-DAY-PLAN.md) · [Roadmap](../../ROADMAP.md)

## 1. Where the Moon appears

| Route | Current behavior |
| --- | --- |
| Home and direct Field World time | A preset or `--time=HH:MM --date=YYYY-MM-DD` builds the lunar sky. Direct field time defaults to frozen, including `--time_of_day=moonrise`. Home’s Evening and Moonrise choices advance at 20×. Day keeps its calibrated fixed sun. |
| Conditions and pause | **Conditions → Time of day** and **Pause → Time & sky** share the controls. An astronomical snapshot overrides Field World even when its editor shows a lunar summary. **View at night** requests the TOD Night draft where the time is editable. A paused Field World flight can change Moon settings while its clock is held and that action is disabled. [Sky controls](sky-clouds-weather.md) |
| Other flights | Natural Random generates a TOD snapshot. Helicopter can inherit a Field World night through the shared world builder. Its pause menu has no sky editor. |

## 2. Lunar state

`Lunar` derives apparent position, angular size, phase, limb angle, parallactic angle, libration, IAU orientation, airmass and eclipse geometry in float64 from local date/time, UTC offset and observer position. Rise/set use the refracted upper limb. A local day can lack an event. Schlyter met the eclipse timing requirement, so M-D9 retained it. The tested errors are in §7. [Lunar implementation](../../app/render/world/lunar.gd) · [Astronomical fixtures](../../app/tests/fixtures/moon_reference_v1.json)

## 3. Flight time and saved state

Flight supplies the accepted 240 Hz simulation clock. Field World samples every 30 sky seconds (1.5 simulated seconds at 20×) and interpolates between samples. Pause holds the sky still. Shaders never read `TIME`. Lunar settings stay outside physical weather identity, aircraft state and flight traces. Compare calibrated Day pixels across Moon-only changes on the same render pipeline. SUN-D2 separately changed the solar region of that baseline. [World](../../app/render/world/world.gd) · [Rendering rules](../../app/render/AGENTS.md)

Home preferences and retained scenes carry Moon choices. Paired technical checkpoint save/restore rejects Field World time, even a frozen Night preset. The TOD visual context reports `moon = "not-modelled"`. Durable lunar restore remains open under FW-MOON-09/12 and TOD-09c2. [Flight checkpoints](../../app/main.gd) · [TOD context](../../app/render/time_of_day_lighting.gd)

## 4. Architecture

### Render-path choice

The sky shader draws disc and aureole before clouds, excluding both from `AT_CUBEMAP_PASS`. A mesh would duplicate cloud occlusion (FW-MOON-01, M-D2). Per-frame writes require unused sky radiance or High’s explicitly configured 256-pixel realtime sky filter. High trades reflection-filter quality for smooth Moon and star motion. Twilight and low light also interpolate sky, haze, ambient and direct light. Lake reflections keep the slower step cadence. [Sky shader](../../app/render/sky.gdshader) · [High sky continuity and measured cost](../research/visual-quality-implementation/VQ-07/sky-continuity-2026-10-21/README.md)

### Disc, field lighting and eclipses

- McEwen lunar-Lambert surface shading, normalized to the Krisciunas–Schaefer (KS91) disc-integrated phase law, preserves crescent brightness. Earthshine follows Earth’s phase and distance. The sky table’s direct beam reddens a low Moon, differential refraction flattens it and topocentric distance sets its size. Explicit texture mip levels avoid seams and shimmer. The extra night display mapping (peak 0.7, gamma 0.55) preserves limb and bluish earthshine detail. Day uses physical contrast. [Disc shader](../../app/render/world/moon_disc.gdshaderinc) · [Photometry](../research/field-world/FW-MOON-03/README.md)
- One directional light follows the brighter source in fixed and flowing Field World scenes. Shadows fade as the direct share falls. At handover ambient dominates, so a second engine light across five ground shaders offered little gain. The sky keeps both horizon lobes and weights cloud shading by source. The beam attenuates with elevation, sky profile and eclipse. Field moonlight retains the cool `#b4c8ff` tint. [Sky state](../../app/render/world/sky_state.gd) · [Handover investigation](../research/field-world/FW-MOON-06/README.md)
- Penumbral pixels use the visible fraction of the Sun. The umbra uses Ugolnikov’s 677/503 nm measurements from one eclipse’s atmosphere. Disc-averaged transmission dims field light, sky and aureole, and changes eye adaptation. [Eclipse model and captures](../research/field-world/FW-MOON-10/README.md)

### Assets

The CGI Moon Kit 4720 supplies the 2048×1024 LROC colour mosaic, copied byte-for-byte, and LOLA elevation for the 1k normal map. Its colour is optimized for appearance. Credit **NASA’s Scientific Visualization Studio** and avoid implying endorsement under the recorded NASA media terms. The manifest gives source URLs and SHA-256 hashes. `moon_texture.py --check` verifies outputs. M-D6 reserves 4k and a Display selector for a telescope-class camera. [Provenance](../../assets/sky/moon/PROVENANCE.json) · [Distributed notice](../../app/assets/sky/moon/LICENSE.md) · [Generation and verification](../../tools/world/README.md#moon-textures-fw-moon-04)

### In the atmosphere

The KS91 aerosol aureole follows moonlit zenith brightness, visual haze and the eclipsed disc. FW-MOON-08b retained FW-24’s global stellar calibration because the model predicts ≤0.12 magnitude of extra local loss in its valid scotopic range. Revisit if a new night look alters that calibration. With the Sun’s disc off, its single-source overlay can use the drawn Moon. Disc illuminance and the live background set the grey CIE veil. The overlay applies SUN’s occlusion and excludes the visible source disc. The recorded lunar glare test produced no bleaching afterimage. [Atmospheric analysis](../research/field-world/FW-MOON-08/README.md) · [Glare source](../../app/render/world/moon_glare.gd) · [Sun optics](sun.md)

## 5. Options and menu

`openrc-moon-config v1` uses an additive `[moon] config` preference, separate from the sky-appearance digest. CLI `--name=value` takes precedence over environment, then interactive preferences, then defaults. Direct launches skip preferences. Invalid overrides warn and keep the preceding value. A missing or malformed saved section uses defaults. [Configuration](../../app/environment/moon_config.gd) · [Preferences](../../app/app_state/preferences.gd)

| CLI / environment | Choices and effect |
| --- | --- |
| `--moon` / `OPENRC_MOON` | `real` (default), `off` or `phase:<name>`. Off removes disc, moonlight and lunar sky contributions. Phase searches ±15 days at the same local time for the closest lunar age angle. The default phase is `full`. |
| Phase names | `new`, `waxing_crescent`, `first_quarter`, `waxing_gibbous`, `full`, `waning_gibbous`, `last_quarter`, `waning_crescent`. |
| `--moon-size` / `OPENRC_MOON_SIZE` | `real` (default) or `large`, a labelled cinematic 2× diameter (M-D5). |
| `--moonlight` / `OPENRC_MOONLIGHT` | `real` (default) or `bright`, a labelled 3× moonlight assist (M-D5). |
| `--moon-halo` / `OPENRC_MOON_HALO` | `auto` (default) or `off` controls the implemented aureole and glare. |
| `--night-look` / `OPENRC_NIGHT_LOOK` | `eye` (stored default), `cinematic` or `camera`. All currently render the same look. |

The four English/Spanish pickers edit mode, phase, size and moonlight. The summary gives phase, illuminated fraction, rise/set, any moved date and horizon visibility for astronomical drafts. Phase takes focus only in **Choose a phase**. Halo and night look retain their saved values. [Time controls](../../app/ui/time_of_day_controls.gd) · [Configuration and UI checks](../research/field-world/FW-MOON-12-13/README.md)

## 6. Night presets

`moon_view` searches up to 400 days for a ≥97%-lit Moon in the default field’s north-facing ±100° cone. Other runway orientations need a field-specific heading. At 40° N, 3.7° W, UTC+2, **Moonrise, time passing** starts at 19:30 local on 26 September 2026 (Sun +6°). At 20:20 the Moon is at azimuth 89°, elevation 5°. **Night, full moon** resolves at 22:00 on 27 September, azimuth 92°, elevation 19°, 98% lit. **Night, no moon** uses a new-moon date. For the former near-apogee view, specify 30 June 2026 at 01:15 local. [Preset solver](../../app/render/world/conditions.gd) · [Preset criteria and captures](../research/field-world/FW-MOON-11/README.md) · [Former preset](../research/field-world/FW-MOON-03b/README.md#verification)

## 7. Steps

### Recorded checks

The 19 October 2026 records cover the cited fixtures and software-rendered views. GDU-05c separately checked the radiance path on hardware.

| Step | Result and evidence |
| --- | --- |
| FW-MOON-00 / FW-MOON-02 | The initial hourly SVS 2026 audit found a maximum phase error of 0.17 percentage points and a position error of 1.6′ median / 6.7′ maximum. The float64 model passed 1,102/1,102. Worst differences were 4.0′ across 34 Horizons epochs (Madrid, Buenos Aires, Tromsø), 1.23 min across 17 rise/transit/set events, 0.090° SVS libration, and 0.031 magnitude / 3.75 min at greatest eclipse against Espenak. [Audit and sources](../research/field-world/FW-MOON-00/README.md) · [Fixture generator](../../tools/world/moon_fixtures.py) · [Reference comparison](../research/field-world/FW-MOON-02/README.md) |
| FW-MOON-01 / FW-MOON-03b | A cubemap-only amplifier distinguished COLOR/disabled reflections from SKY ambient. The −1.9 ms paired result was within timing noise. At 6° FOV, three 14.1 px jumps became ≤0.21 px/frame with matching endpoints (23/23). GDU-05c reproduced the path on Windows/RTX 3090 at native 1080p, Godot 4.7.2 and 4.8-beta1. [Spike](../research/field-world/FW-MOON-01/README.md) · [Motion](../research/field-world/FW-MOON-03b/README.md) · [Hardware path check](../research/engine-upgrade/GDU-03/rendering/moon/README.md) |
| FW-MOON-03 / FW-MOON-04 / FW-MOON-05 | Disc flux tracked KS91 within 1%. Shadow strength was 1.0 at full Moon, 0.11 at 19% illumination (62/62). Assets passed 21/21. Across eight SVS overlays rotation agreed within ±0.5°, detail correlation was 0.53–0.81 and lit-area overlap 0.79–0.97. Horizon height/width was 0.86. [Disc checks](../research/field-world/FW-MOON-03/README.md) · [Asset receipt](../research/field-world/FW-MOON-04/README.md) · [Overlays](../research/field-world/FW-MOON-05/README.md) |
| FW-MOON-06 (06a–d) | Continuous refraction removed a 0.65° drop. With shadow handover and two sky lobes, the worst sky jump fell from 11.2× to 2.8× its neighbors (33/33 checks, four mutations caught). Disabling interpolation gave a 13.8% zenith jump in the control. In rendered nautical twilight, the largest west-sky frame change fell from 5.05% to 0.07%. [Twilight series](../research/field-world/FW-MOON-06/README.md) |
| FW-MOON-08a–c / SUN-07 | The nine-profile gallery accompanies a measured/predicted aureole brightening ratio of 1.01 (23/23). At 1°/5°/20° from the Night Moon a rendered Stik retained 0.33/0.64/0.95 contrast against predicted 0.29/0.61/0.95 (20/20, nine mutations caught). [Aureole, stars and glare](../research/field-world/FW-MOON-08/README.md) |
| FW-MOON-10 | Totality durations agreed with Espenak within 2.9 min. The shallow 12 January 2028 partial phase was 8.9 min short. At 16 May 2022 mid-totality, modeled V magnitude was −1.67 against observed −0.8 ± 0.3 (27/27, three mutations caught). [Contacts and brightness](../research/field-world/FW-MOON-10/README.md) |
| FW-MOON-11 / FW-MOON-12 / FW-MOON-13 | Presets passed 23/23, configuration/preferences 53/53, implemented controls 13/13. [Preset evidence](../research/field-world/FW-MOON-11/README.md) · [Preference and UI evidence](../research/field-world/FW-MOON-12-13/README.md) |

Primary references include NASA SVS 5587, JPL Horizons DE441, Espenak, KS91, Pallé/Montañés-Rodríguez on earthshine, and Kyba on measured illuminance. GPL materials are research references only. [Sources, licenses and hashes](../research/field-world/FW-MOON-00/sources.json)

### Open work and owner decisions

| Step and owner | What closes it |
| --- | --- |
| FW-MOON-07 · Field World / owner (M-D4) | Implement Eye (Krawczyk dark adaptation applied to moonlit quantities on the CPU), Cinematic (current cool tint) and Camera (warm moonlight, blue sky). Capture all three and verify lamp, campfire and navigation-light colours. Prefer Eye if accepted in a blinded comparison, otherwise Cinematic. |
| FW-MOON-08 · Field World / Landscape | Add thin-cloud transmission exp(−τ), a droplet-size diffraction corona, and a cirrostratus-only ice halo with a red inner edge. Measure halo radius against 21.8° ± 0.3°. Compare nine sky profiles, check twilight earthshine and banding, and inspect the low-angle lake reflection using existing water parameters. Storm-bank directional lighting belongs to FW-84. |
| FW-MOON-09 / FW-MOON-12 · TOD / Field World (M-D7) | Route astronomical nights through Field World under the proposed M-D7 design. Preserve TOD’s clock and checkpoint validation. Test Home, astronomical time, pause, **View at night** with a moonless option, Natural Random and helicopter. Record and restore the resolved Moon/date and edits in visual checkpoints. |
| FW-MOON-11 · Field World / owner (M-D3) | Review the in-view presets with new FW-23/FW-84 night comparisons. Decide whether to expose the 18 October 2032, 19:00 UT capture case as a player preset. The Moon is 17° high with 45 minutes of totality in view. The 31 December 2028 Moon rises in civil twilight. [Field survey and capture](../research/field-world/FW-MOON-10/README.md#3-at-the-reference-field-the-eclipse-event) |
| FW-MOON-13 · UI / TOD (M-D8) | Share the disc shader with the preview. Add Moonrise / Moon high / Moonset jumps (±2 min target against Horizons), disabling absent events with a reason. Add halo/night-look controls and actual phase/illumination to Home’s label and brief. **Tonight** should resolve the system clock once at the configured place and store explicit date/time. Check English/Spanish and keyboard/gamepad navigation. |
| FW-MOON-14 · Visual Quality / pilot / owner | Measure the Moon’s incremental cost on the target GPU against a ≤0.15 ms p95 target at 1920×1080 within the shared +0.5 ms visual budget. Check higher resolutions next, 720p last. On Apple Silicon Retina target native display pixels and record output, drawable and internal 3D/MetalFX pixels separately. Run FW-36 blinded flights at dusk, moonlight and dark night across phases/looks with kit on/off. Record aircraft readability and the owner’s night-display assessment for Gate FW-N. [Field World acceptance](../FIELD-WORLD-PLAN.md#acceptance-and-research) · [Apple display acceptance](apple-silicon-performance.md#display-graphics-and-physics-routes) |
