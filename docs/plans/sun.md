# Sun: disc, glare and afterimage

SUN owns the solar appearance and the shared eye/lens glare overlay. The implementation is present; **SUN-08 owner flight acceptance, target-device cost and the SUN-D1 eyewear preference remain open**. The [roadmap](../../ROADMAP.md) sets project priority. [Moon](moon.md) owns the night source; [time of day](../TIME-OF-DAY-PLAN.md) owns the separate clock and route gates.

## 1. Goal

Show the glare of a solar crossing in the pilot view and lens optics in camera views. A lingering afterimage is optional. These are research-informed display approximations, not physiological or display calibration. HDR bloom and eye injury are outside this task. Renderer selection belongs to [Visual Quality](../VISUAL-QUALITY-PLAN.md).

The [optics module](../../app/render/sun/sun_optics.gd) owns the equations and constants. [SUN-00](../research/sun/SUN-00/README.md) retains the calculations, primary-source trail and rejected alternatives. LU shares the [overlay controller](../../app/render/landscape_upgrade/sun_glare.gd) and [shader](../../app/render/landscape_upgrade/sun_glare.gdshader); FW shares [sky rendering](../../app/render/sky.gdshader) and [Atmosphere](../../app/render/atmosphere.gd); CAM owns the [camera optics metadata](../../app/render/camera/camera_rig.gd).

## 2. Model (what is implemented)

| Part | Current contract |
| --- | --- |
| Solar disc and aureole | Mean-preserving quadratic limb darkening near 550 nm and refraction flattening. The KS91 aerosol excess is flat inside 1°, zero beyond 45°, compressed below 0.4 of the disc’s mean and faded over the last 2° above the horizon. These changes affect the background pass; the radiance cubemap retains its original solar disc. |
| Eye veil | CIE 146:2002 inputs age 40/pigment 0.5. The excess over the value at 45°, evaluated inside that angle, uses `r = Ψ·S/(1 + S_b·g)`: live illuminance/background ratio `S` includes source visibility, clouds and strength; background `S_b` includes clouds only. Alpha is `q/(1+q)`, with `q = 0.75·r`. The model’s `1/(1+r)` contrast target is distinct from a universally exact framebuffer result. |
| Source visibility | The [CPU sky mirror](../../app/render/sun/sky_mirror.gd) reads classic/layered clouds and caches unchanged inputs. Nine depth samples cover on-screen opaque occlusion, including the aircraft. Dose and off-screen glare use the eye’s static [field skyline](../../app/render/sun/skyline.gd), rebuilt after movement beyond 2 m; lenses and a pending/missing skyline use a 3° prior. The geometric horizon always applies. |
| Afterimage | Off by default. A direct glance exposes up to eight cells on a fixed display projection. Each radius is about 2.5% of the viewport height. Zoom affects incoming light only. The accepted shader clock drives `dD/dt = e·(1−D)/0.05 − D/1.5`. Pause holds the dose. A backward jump or a jump over five seconds clears it. The [canvas pass](../../app/render/sun/sun_afterimage.gdshader) blends soft Gaussian masks with a combined opacity limit of 0.38 and a slight cool tint after exposure. It reads the finished screen and draws once under the HUD over the cells’ combined bounds. The [rendered comparison](../../app/tests/check_glare_coverage.gd) checks clipping, overlap and agreement with a full-screen draw. |
| Colour and optics | The solar veil target is raised per channel to at least 1.1× the surrounding sky; sky pixels inside the source disc exclude the veil. Eye optics add a ciliary corona. Lens optics use 0.2× eye veil, a six-blade starburst and five ghosts, without new bleaching. Pilot and explicit fixed-look overrides use eye optics; other rig views, including fly-by and admitted FPV, use lens optics. |
| Moon handoff | One source at a time: the controller selects [moon glare](../../app/render/world/moon_glare.gd) when the sky’s solar disc is off. SUN-07 is implemented under FW-MOON-08c; it is not a simultaneous second solar overlay. |

The controller reads current sky/exposure after world and camera updates. It does not drive sky evolution; its only sky write enables the shared disc cloud occlusion. Per-frame sky/radiance permission belongs to the [moon flow contract](moon.md), including the explicit High realtime exception.

## 3. Steps and evidence

| ID | Implementation and remaining proof |
| --- | --- |
| SUN-00 | Research/audit retained in [SUN-00](../research/sun/SUN-00/README.md). |
| SUN-01 / SUN-02 / SUN-03 / SUN-04 / SUN-05 | Disc/aureole, eye veil, afterimage, camera optics and regression fixtures are implemented. [October results](../research/sun/SUN-01-05/README.md) own the measured contrasts and dated suite counts. |
| SUN-02b / SUN-05b | Non-darkening colour, disc exclusion and real-flight-scene integration checks are implemented. [Follow-up evidence](../research/sun/SUN-02b-06-09/README.md) covers layering, pause, camera changes, restart, strength and eyewear. |
| SUN-06 | CLI/environment eyewear is implemented; the product preference/default remains SUN-D1. |
| SUN-07 | Shared night-source glare is implemented. [FW-MOON-08 evidence](../research/field-world/FW-MOON-08/README.md). |
| SUN-09 | Incremental static skyline is implemented. The follow-up record separates OpenGL MultiMesh checks from the reduced headless roster and records the unfinished worst-frame array-read cost. |
| SUN-08 | **Open.** Fly Day, golden hour and sunset crossings with the owner. Judge lost-model duration, streak/recovery, blur, veil, lens artifacts and eyewear. Measure complete-flight cost on target hardware with the optional effect off and on. Use the [current display/measurement protocol](global-performance-visual-quality.md#baseline-protocol). |

The main October glare/afterimage captures used **Godot 4.7.2 Compatibility, Linux Xvfb/llvmpipe, 1280×720**. A separate compact-disc alignment fixture passed on native Windows/RTX 3090 and Linux CI at 0.71 px against its 2 px limit; a deliberate displacement failed. That fixture disables clouds/aureole/glare and does not qualify their appearance or cost. Its historical exports also remain build-specific. Later [F5b glare and twilight results](global-performance-visual-quality.md#november-28-presentation-and-ground-profile) measure components, not SUN-08 acceptance.

Focused checks are [optics](../../app/tests/test_sun_optics.gd), [flight integration](../../app/tests/test_sun_flight.gd) and [skyline](../../app/tests/test_sun_skyline.gd). Use the [checked test runner](../../tools/godot/README.md). The [landscape capture guide](../../tools/landscape/README.md) owns cases, commands and the contrast reducer; a capture harness is not a flown performance workload.

## 4. Controls

**Settings → Camera → Sun afterimage** enables the effect for pilot views. New and existing profiles default to off. The [camera preference](../../app/render/camera/camera_settings.gd) is saved as `[camera] sun_afterimage` in the display profile. Switching it off clears the history and skips the canvas layer and its warmup. The solar disc, live veil and camera flares are independent.

[Options](../../app/render/landscape_upgrade/options.gd) gives explicit CLI values precedence over environment values:

- `--sun-glare=0..2|off` / `OPENRC_SUN_GLARE`, default 1. Strength scales the veil and, when enabled, afterimage dose and masking. Masking strength saturates at 1. Off disables both passes and preserves the sky disc and aureole.
- `--pilot-eyewear=none|cap|sunglasses|cap+sunglasses` / `OPENRC_PILOT_EYEWEAR`, default none, applies only to eye optics. A cap shades veil and dose above roughly 25° relative to the gaze. Sunglasses pass 25% of dose without changing the veil ratio.
- `--landscape-upgrade=off` / `OPENRC_LANDSCAPE_UPGRADE=off` skips overlay attachment with the broader landscape integration. It is not a glare-only cost comparison.

## 5. Limits

Dose does not see the aircraft or other moving occluders. The static skyline treats crown gaps as blocked/open, omits the terrain sheet and can have an expensive merged-array read despite its 600-sample work batches. Until a rebuilt skyline is ready, the prior applies. On-screen depth excludes transparent canopies, and nine samples can step during small-object transits.

A sweep longer than eight visible cells stops adding cells until one fades. The faint long afterimage tail, pupil motion and positive afterimage are absent. The 0.75 display mapping can over-veil a forced dark exposure; sky-table and KS91 estimates carry the uncertainty recorded in SUN-00. None of these approximations is a measured pilot response.

## 6. Decisions and conditional work

**SUN-D1 remains open:** choose default eyewear and whether Settings offers it with the UI owner and pilot. Keep none until that decision; SUN-08 must establish the resulting readability.

**SUN-D2 is the implemented [solar appearance decision](../decisions/presentation.md#solar-glare-and-day-calibration).** Its intentional Day change does not invalidate the moon-only Day parity contract or establish owner flight acceptance.

SUN-00’s pole-mounted shade, silhouette-cue treatment and Home sun-position cue remain unscheduled ideas. Reopen one for a demonstrated pilot need after the current crossing and cost gates; cap/sunglasses and moon glare from that historical ideas list are already implemented.
