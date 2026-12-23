# Sun: disc, glare and afterimage

The sun disc, glare and optional afterimage are implemented. **Open:** SUN-08 pilot acceptance and target-device cost, and SUN-D1 eyewear. The [roadmap](../../ROADMAP.md) sets priority. [Moon](moon.md) owns the night source, the [dynamic lighting plan](dynamic-lighting.md) owns sunlight, sunset and twilight, and the [lighting guide](../LIGHTING.md#clock-pause-and-saved-flights) describes the clock.

## 1. Goal

Show glare when a model crosses the sun: eye glare in pilot views, lens artifacts in camera views. These are display approximations based on research, not a calibrated model of a pilot's eye. HDR bloom and eye injury are out of scope.

The [optics module](../../app/render/sun/sun_optics.gd) owns equations and constants. [SUN-00](../research/sun/SUN-00/README.md) keeps calculations, sources and rejected alternatives. Shared code: [overlay controller](../../app/render/landscape_upgrade/sun_glare.gd) · [overlay shader](../../app/render/landscape_upgrade/sun_glare.gdshader) · [sky](../../app/render/sky.gdshader) · [atmosphere](../../app/render/atmosphere.gd) · [camera optics](../../app/render/camera/camera_rig.gd).

## 2. Model (what is implemented)

| Part | Rule |
| --- | --- |
| Disc and aureole | Limb darkening keeps the mean brightness. Refraction flattens a low sun. The aerosol glow is flat inside 1°, ends at 45° and fades over the last 2° above the horizon. It affects the visible sky, not reflections |
| Eye veil | CIE 146:2002, age 40, pigment 0.5. `r = Ψ·S/(1 + S_b·g)`, `q = 0.75·r`, opacity `q/(1+q)`. `S` includes source visibility, clouds and strength; `S_b` includes clouds only |
| Source visibility | A [CPU copy of the sky](../../app/render/sun/sky_mirror.gd) reads clouds. Nine depth samples detect on-screen blockers, including the aircraft. Off-screen glare and dose use a fixed [field skyline](../../app/render/sun/skyline.gd), rebuilt after 2 m of movement. Lenses, or a skyline not yet ready, use a 3° prior |
| Afterimage | Off by default. A direct glance marks up to eight cells, each about 2.5% of view height. `dD/dt = e·(1−D)/0.05 − D/1.5` on the simulation clock. Pause holds it; a jump backward or over five seconds clears it. Combined opacity is at most 0.38. [Canvas pass](../../app/render/sun/sun_afterimage.gdshader) |
| Color and optics | The veil never darkens the sky and skips the source disc. Eye view adds a corona. Lens view uses 0.2× veil, a six-blade starburst and five ghosts, with no new bleaching. Pilot views use the eye; other views, including fly-by and FPV, use the lens |
| Moon handoff | One source at a time. [Moon glare](../../app/render/world/moon_glare.gd) takes over when the solar disc is off (SUN-07 / FW-MOON-08c) |

The overlay reads the sky after world and camera updates. Its only write to the sky enables disc cloud cover. The [moon plan](moon.md#render-path-choice) owns the rule for per-frame sky updates.

## 3. Steps and evidence

| Step | State |
| --- | --- |
| SUN-08 | **Open.** Fly crossings by day, golden hour and sunset with the owner. Judge how long the model is lost, recovery, blur, veil, lens artifacts and eyewear. Measure whole-flight cost on target hardware with the afterimage off and on. [Protocol](global-performance-visual-quality.md#baseline-protocol) |
| SUN-00 | Research. [Record](../research/sun/SUN-00/README.md) |
| SUN-01, SUN-02, SUN-03, SUN-04, SUN-05 | Disc, veil, afterimage, camera optics and tests. [Results](../research/sun/SUN-01-05/README.md) |
| SUN-02b, SUN-05b, SUN-06, SUN-09 | Color, flight integration, launch-option eyewear and skyline. [Results](../research/sun/SUN-02b-06-09/README.md). The skyline's worst-frame read cost is unfinished |
| SUN-07 | Night-source glare. [Results](../research/field-world/FW-MOON-08/README.md) |

The main captures used software rendering at 720p on Godot 4.7.2. One alignment check passed on an RTX 3090 (0.71 px against a 2 px limit). [Later glare timings](global-performance-visual-quality.md#november-28-presentation-and-ground-profile) cover components only. None of this closes SUN-08.

Tests: [optics](../../app/tests/test_sun_optics.gd) · [flight](../../app/tests/test_sun_flight.gd) · [skyline](../../app/tests/test_sun_skyline.gd) · [overlay coverage](../../app/tests/check_glare_coverage.gd). [Captures](../../tools/landscape/README.md)

## 4. Controls

**Settings → Camera → Sun afterimage** controls the afterimage in pilot views. It is saved as `[camera] sun_afterimage`. Off costs no canvas layer. Disc, veil and lens flares are separate.

Command-line values win over environment values ([options](../../app/render/landscape_upgrade/options.gd)):

- `--sun-glare=0..2|off` / `OPENRC_SUN_GLARE`, default 1. Scales veil and afterimage. Off keeps the disc and its glow.
- `--pilot-eyewear=none|cap|sunglasses|cap+sunglasses` / `OPENRC_PILOT_EYEWEAR`, default none, eye views only. A cap shades light above about 25° from the gaze. Sunglasses pass 25% of the dose and do not change the veil ratio.
- `--landscape-upgrade=off` / `OPENRC_LANDSCAPE_UPGRADE=off` removes the overlay with the wider landscape work. Do not use it to measure glare cost.

## 5. Limits

- Dose does not see the aircraft or other moving blockers.
- The skyline treats gaps in tree crowns as fully open or closed and omits the terrain sheet.
- Nine depth samples can step as a small object crosses, and they miss transparent canopies.
- A ninth cell waits until one fades. Pupil motion, the long faint tail and positive afterimages are absent.
- The 0.75 display factor can over-veil a forced dark exposure.

## 6. Decisions and conditional work

- **SUN-D1 · open.** Choose the default eyewear and whether Settings offers it, with the UI owner and a pilot. Keep none until SUN-08 shows the effect on readability.
- **SUN-D2 · adopted.** [Solar appearance](../decisions/presentation.md#solar-glare-and-day-calibration). It changed the Day image on purpose. The moon-only Day comparison still holds.
- A pole-mounted shade, silhouette cues and a Home sun-position cue stay unscheduled until a pilot shows the need.
