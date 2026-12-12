# Wingtip sparks · source review and experiments

**FW-RGB-19A · 12 December 2026** · [Implementation plan](../../../plans/wingtip-sparks.md) · [Test cards](../../../plans/wingtip-sparks/qualification.md)

The practical starting point is the existing Festival program. A new UI that merely changes `GOLD` would still give the pilot one cloud of dots at the last displayed pose. The design separates emission timing, movement, color, surface response and observation so each has a control.

**[Second review](second-pass.md)** adds visual comparisons, a native timing experiment, a two-cycle Workshop packet generator and the integration review through `1a9c2ea`. The evidence counts below cover the initial pass only.

## Research map

| Questions | Evidence | Decision after review |
| --- | --- | --- |
| V01–V16 · 3 rounds | [RC photographs, airshows, long and short exposures, materials and water](visual.md) | Compare the wing line against small RC models. Use full-scale photos for fan shape. Give Gold and Silver different decay and width. |
| O01–O20 · 4 rounds | [Games, libraries, scripts, shaders and capture tools](opensource.md) | Keep one bounded batch per tip, sample at birth, distinguish detached motion from a ribbon. Test competing submission paths. |
| R01–R30 · 5 rounds | [Developer reports, Godot 4.8 and pinned renderer code, lighting and profiling](render.md) | Transform endpoints in the drawing view, use one coverage factor, qualify receiver light and reflection independently. |
| X01–X04 · integration checks below | Primary references for the RC sequence and numeric prototype | Separate shutter from lifetime and ensure deterministic sample access. |

The 70 numbered questions include one shared Reddit report examined in O06 and R01. Count it once as evidence. The chapters link to 75 distinct external URLs including supporting links. The links include primary material, developer reports and cross-checks of the same phenomena. Forum posts motivate reproductions. Upstream projects remain external. No photograph, third-party shader, licensed example asset or external runtime is included.

### Integration checks

| ID | Question and source | Consequence |
| --- | --- | --- |
| X01 | How long is the exposure behind the RC helix? [Eric Pipenger's Model Aviation photo of Jase Dussia](https://library.modelaviation.com/article/viewfinder-12) records an Extra 300 LED flight at 2.5 s, f/4 and ISO 100. | A camera integrated about 600 simulation ticks. Treat the ribbon in that still as a trace of the roll. A 2.5-second luminous strand in every live frame would misrepresent it. |
| X02 | Are smoke and lights both useful references for this pilot? [EAA's AirVenture interview](https://inspire.eaa.org/2021/07/29/3d-rc-flyer-aces-night-performance/) describes night performances with both and varying routines. | Use a paired controlled pass with existing stock smoke and another with none. This reference cannot specify a spark geometry or measurements. |
| X03 | How can one tip keep the same variation when the other is culled? [Salmon and colleagues, Random123](https://random123.com/) describe indexed counter-based samples. | Use stable keys, without consuming a mutable stream. This motivates the lookup strategy. The probe uses its own fixture and imports no library. |
| X04 | How can motion remain independent of rendered frame count? [University of Maryland, Physics 410 notes, linear drag](https://physics.umd.edu/courses/Phys410/Anlage_Fall14/Phys%20410%20F14%20Lecture%202%20Summary.pdf#page=2) integrate acceleration under gravity and linear damping. | Evaluate analytically in a translating constant-wind frame. Verify against an independent integrator. Coefficients remain artistic choices without measured calibration. |

## Repository baseline

Started from [8d7c357](https://github.com/bultodepapas/OpenRCsimulator/commit/8d7c35722be6c2b07b354e7183da87e0f81d1f0b). Refreshed to [2de1aef](https://github.com/bultodepapas/OpenRCsimulator/commit/2de1aefe540f34bc204805b5e0d4dd53d00c2de1) after 11 additional commits. The refreshed [local light plan](../../../plans/raster-local-lighting.md), [M1 raster report](../../god-test/2026-12-12-angela-metal-raster.md) and [companion measurements](../../ai-companions/AFC-00-R1/2026-12-12/README.md) refine receiver, overdraw and workload checks. The core lighting directory, main flight adapter and Workshop code examined below did not change in that range. The [engine](../../../../app/get-godot.sh) pins `4.8.beta2.official.cafc17a19`.

The initial inventory returned 79 branch names. Compared the other 77 development/release heads against that initial main, excluding `main` and `gh-pages`. Screened changed filenames and read the relevant plans and code listed below. GitHub comparisons for the collision audit and atomic-skills research reached 300 files. This review covers branch differences and selected content. It does not cover every commit. No dedicated wingtip spark upgrade plan surfaced. Existing material covers the original show system and adjacent work.

| Branch snapshot | What to reuse or avoid |
| --- | --- |
| [Physical LEDs · 6135e59](https://github.com/bultodepapas/OpenRCsimulator/tree/6135e5963d0b5668582bf99a1e5c452d54b12357) | The branch was already behind main with no unique commits. Work against current FW-RGB-17, kit fitting and the December receiver tests. |
| [Aircraft lighting integration · 0a8a40d](https://github.com/bultodepapas/OpenRCsimulator/tree/0a8a40deb4767f167fc9cc89698fc7225f0f6ff5) | Its one unique commit touched audio, Home and truck-native files. No unique wingtip implementation in that diff. |
| [Graphics audit · eabf3f1](https://github.com/bultodepapas/OpenRCsimulator/blob/eabf3f1109f5e069c99ceb066809cc29fa0bf3f2/app/render/lighting/lighting_vfx.gd) | An earlier VFX/LOD variant still uses a 32-slot pool, 20/32 event sizes and a cooldown. Keep main's updated lighting grant order. |
| [Workshop experience · f47d376](https://github.com/bultodepapas/OpenRCsimulator/blob/f47d37682935f5b0e5d9956fbad7ee94ddb3335e/docs/plans/workshop-experience.md) and [C3 qualification](https://github.com/bultodepapas/OpenRCsimulator/blob/f47d37682935f5b0e5d9956fbad7ee94ddb3335e/docs/plans/workshop-qualification.md) | Reuse its light inspection, state separation, one-cue preview, timings and no-live-write checks. Keep the current panel and saved-build contract even if the redesign lands later. |
| [Workshop attachments · 6ee8857](https://github.com/bultodepapas/OpenRCsimulator/blob/6ee8857cec7ebb4cba8c8604d8b7158bca9578b5/docs/plans/workshop-aircraft-attachments.md) | Reuse lifecycle, rights and cleanup requirements if a visible optional accessory is proposed. Avoid a second hardware registry for a virtual socket. |
| [Native shadows · f02f460](https://github.com/bultodepapas/OpenRCsimulator/blob/f02f460405fe15f9937946e03d9c721b59b72db0/docs/plans/native-shadows/lighting.md) | Use its distinction between light grants, shadow-face cost and traced selection. Its older tape-first grant description predates fitted aperture priority. |
| [Ambient night · cbe5fcd](https://github.com/bultodepapas/OpenRCsimulator/blob/cbe5fcdc2fc03f6497f78ac595ad24e7bf333c77/docs/plans/ambient-night-lighting.md) | Reuse exposure and projected support controls. Keep the player aircraft distinct from distant ambient objects and their clocks. |
| [Ray tracing · 47468d9](https://github.com/bultodepapas/OpenRCsimulator/blob/47468d9cca1ea22b49569f99aea8a2fb66e00bd6/docs/plans/optional-ray-tracing.md) and [current RT plan](../../../plans/optional-ray-tracing.md) | Preserve separate viewport admission and current main's light-role checks. A traced shadow is insufficient evidence for a lake reflection. |
| [Jet afterburner · 324416e](https://github.com/bultodepapas/OpenRCsimulator/blob/324416ebbdba0e0246324a951a4331d135054c73/docs/plans/jet-afterburner.md) | Reuse the one-state/multiple-view principle. Its orientation and propulsion coupling do not fit a wingtip effect. |

## Findings from the source

These are code observations or predicted failures. Use [the qualification matrix](../../../plans/wingtip-sparks/qualification.md) to reproduce them. No claim below relies on having flown the candidate.

| Path and location at the reviewed commit | Finding | Consequence |
| --- | --- | --- |
| [Preset, lines 251–262 and 341–348](../../../../app/render/lighting/lighting_profile.gd) | Festival enables two optional spark rows with intensity 0.5 and life 96. Only the third of four 960-tick cues targets them. The loop lasts 16 s. | Look at 8 and 24 s with no maneuver. A short six-second take can entirely miss the target event. |
| [Effect configuration, 99–145](../../../../app/render/lighting/lighting_vfx.gd) and [support, 480–498](../../../../app/render/lighting/aircraft_lighting_rig_3d.gd) | Installation `none` suppresses effect entries. Support checks for a matching lamp and usable parent. A factory lamp can be present with the retrofit removed. | Report both kit policy and real fit. A present lamp alone cannot establish an active effect. |
| [Trigger, 216–273 and 889–926](../../../../app/render/lighting/lighting_vfx.gd) | Spark and Burst share the same trigger. Cue change supplies the burst flag and a rising maneuver supplies false. Counts start at 32 and 20 respectively, before density. A successful event replaces the whole array. | Give motion choices actual semantics and protect living fragments. Test overlapping cues, skipped starts and one disabled side. |
| [Reset, 283–298 and seeding, 901–910](../../../../app/render/lighting/lighting_vfx.gd) | Reset clears the global serial, leaving the per-pool event count. With one successful event the serial is 1. A second first event on the same pool after reset can use 2. Skipping left also changes the right's serial. | Freeze the legacy comparison. New profiles derive each sample from stable identifiers. Reproduce both cases before changing any legacy behavior. |
| [Birth and movement, 911–975](../../../../app/render/lighting/lighting_vfx.gd) | The current anchor position is used even for an earlier cue start. All particles use one gold color, randomized root-axis velocity, one lifetime and a world-down term. There is no inherited tip velocity or wind. A basis is chosen before the draw. | Compare actual birth position with the moving socket at the scheduled tick. Compute projection in each view. Keep world-space release. |
| [Material and grant order, 444–495, 638–688 and 1499–1536](../../../../app/render/lighting/lighting_vfx.gd) | The additive radial quad shares the [lamp shader](../../../../app/render/lighting/rgb_lamp.gdshader). Individual writes require nonzero capacity. At first grant the update may already have tried to write. A regrant is intentionally hidden until the next advance. | Measure first visible tick separately. Preserve the existing [regrant test](../../../../app/tests/test_lighting_scene_integration.gd). Do not infer rendered pixels from a grant. |
| [Preview, 437–444 and 1363–1514](../../../../app/ui/workshop_preview.gd) | Motion selection belongs to smoke-only controls. The pass ends movement at tick 1,440. The lighting adapter supplies exposure and permission, without a maneuver sample. Passive redraws can consume a cue at zero. | Give effects a local audition clock and explicit playback edge. No fake smoke or eight-second wait. |
| [Flight, 1662–1681 and 4550–4593](../../../../app/main.gd) | Frozen lighting can use the accepted endpoint. The resumed fractional display clock may be earlier. Both lighting consumers reset on any time reversal. Profile smoke already distinguishes this case from accepted rewind. | Add the high-water guard and epoch handling before both reset sites. Test pause at a cue boundary. |
| [Timing, 218–221, 675 and 1151–1165](../../../../tools/trailer/capture_flight.gd) and [frame-rate fixture](../../../../app/tests/test_lighting_frame_rates.gd) | Timing currently needs an approved preset. Custom file timing is rejected. Existing frame-rate comparisons explicitly suppress VFX. | Add frozen v3 timing fixture identities and an effects-enabled test. A passing LED comparison alone gives no frame-cadence guarantee for sparks. |

## Read the existing light measurements correctly

The [December 12 receiver record](../raster-receivers-2026-12-12.json) is from `4aea8e32d`, Intel UHD 630, Forward+, 1920×1080, RT off. The blue strip gave the following changes. The repository measured existing **tape**. The proposed spark light remains untested.

| Existing control | Exposed blue | Blocked blue | Interpretation |
| --- | ---: | ---: | --- |
| Low | 0 | 0 | No light contribution |
| Standard without shadow | 0.09769 | 0.09769 | The divider did not occlude this contribution |
| High with native shadow | 0.09769 | 0 | This fixture met the blocked-receiver criterion |
| Unshadowed comparison | 0.09769 | 0.09769 | Negative control |

The [test](../../../../app/tests/test_lighting_spill_receivers.gd) requires the 5% rejection on the supported shadowed High path. A passing Standard test therefore does not show that light is blocked. This is why the proposal qualifies direct illumination separately. Current fitted allocation favors the tip apertures, then the tape, then tail and residual wash. A strobe has its own grant. The older [night audit](../night-light-audit-2026-12-11.md) explains the history. Its pre-implementation inventory does not describe every newer light.

## Reproduce the numerical check

Run from the repository root on a C++17 host. This writes only a temporary executable.

```sh
c++ -std=c++17 -O2 -Wall -Wextra -Werror -pedantic research/wingtip-sparks/probe.cpp -o /tmp/openrc-wingtip-probe
/tmp/openrc-wingtip-probe
```

The [standalone probe](../../../../research/wingtip-sparks/probe.cpp) uses a known synthetic moving tip, 10 packets, an exact integer key check, two densities and a skipped visibility interval. It also sweeps 469 possible maximum lifetimes for a single run, then compares the constant-wind expression to a 20,000-step midpoint integrator across 35 inputs. The key vector uses nine 64-bit words in little-endian byte order with values `1,731,1,0,2,0,0,0,0`. Its expected result is `43d8f0234e9e29d6`.

On Linux with GCC 14.2 the optimized check passed 20 schedule cases across 30, 60, 120, 144 and 240 fps. Peak single-run occupancy was 32. Maximum position difference against the numerical comparison was approximately `1.24 × 10⁻⁸ m`. A tip traveling at a constant 25 m/s moves **0.521 m in five ticks**. This illustrates the possible placement error from a stale origin on a synthetic path. Measure actual error in the simulator separately. Address and undefined-behavior sanitizer checks passed with leak detection disabled because the host did not support LeakSanitizer.

**Why the roll matters.** A second synthetic case rolls a 1 m radial offset at two turns per second, crossing the angular wrap. Across 101 interpolation points per interval, linear interpolation of the two tip positions misses the true arc by up to 21.85, 5.48, 1.37, 0.95 and 0.34 mm respectively at 30, 60, 120, 144 and 240 fps. The maximum agrees with the circle sagitta. Shortest-angle interpolation followed by applying the radial offset agrees within 10⁻¹² m for this constant-axis case. A real aircraft needs a 3D orientation and valid observations of moving hosts. This check explains why the implementation should interpolate the aircraft frame before evaluating its socket.

The probe does not load Godot, test fitted geometry, validate production randomness, exhaustively check overlapping runs, exercise actual input sampling or measure CPU/GPU throughput. No image-quality, pilot-readability or hardware acceptance is implied.
