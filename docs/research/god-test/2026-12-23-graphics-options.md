# What each graphics option costs on three GPUs

23 December 2026, source `56dcd5cd4`. One option was changed at a time from the settings Automatic chooses, on an RTX 3060 Ti, a UHD 630 and an M1. The aim was to improve the [automatic defaults](../../plans/automatic-graphics.md). The [four-host tour](2026-12-23-four-host-tours.md) measured the same build.

**Result.** The sky costs the weak GPUs more than any graphics option. The player's sky is [random at every start](../../../app/app_state/preferences.gd), and storm skies add 10–11 ms per frame on the M1 and the UHD 630. Lower settings do not win that time back. A shader change did: a prototype took the M1 from 37 to 60 FPS in flight under `prestorm`, with an image that looks the same. The finished version now ships, together with two changes to the automatic settings, which were otherwise close to right.

## Method

Each run starts the app, flies the stock Ugly Stik from Home, pauses at the same simulation ticks and measures three still views for 4 s each:

- **runway:** pilot view on the ground
- **air:** pilot view of the airborne aircraft, mostly sky
- **chase:** chase camera, mostly ground

VSync and the frame limit are off, the sky is `classic` and parked aircraft are hidden. The run fails if a setting or the sky did not apply. Primis skips the runway view because it overheats. The circuit in the performance tour is mostly sky, and the ground views cost over twice as much GPU time on the RTX 3060 Ti, so defaults should be judged by runway and chase.

Reference runs repeated through each series agreed within 0.05 ms on Uranio, 0.15 ms on Primis and 0.3 ms on Ángela (mean GPU time). Treat smaller differences as zero. The first use of a shadow quality compiles shaders: loading took 12–16 s once instead of 5.5 s.

## Sky

GPU ms per view. Layers come from the [presets](../../../app/data/sky/weather_presets.json).

| Sky | Cloud layers | RTX 3060 Ti (runway / air / chase) | M1 (runway / air / chase) | UHD 630 (air / chase) |
| --- | --- | ---: | ---: | ---: |
| `classic` | 1, cooked | 3.9 / 1.3 / 3.9 | 15.5 / 11.3 / 16.5 | 9.5 / 19.2 |
| `clear` | 0 | 3.8 / 1.1 / 3.8 | 13.2 / 8.3 / 14.9 | 8.0 / 18.4 |
| `cirrus` | 1 | not run | 14.6 / 10.9 / 15.6 | 11.0 / 19.2 |
| `fair_cumulus` | 1 | not run | 16.0 / 12.7 / 16.5 | 12.6 / 19.8 |
| `broken` | 2 | 4.1 / 1.6 / 4.0 | 18.8 / 18.7 / 18.3 | 19.4 / 21.3 |
| `distant_storm` | 2 | not run | 16.6 / 14.2 / 16.8 | 13.9 / 20.0 |
| `overcast` | 2 | 4.1 / 1.7 / 3.9 | 19.2 / 20.2 / 18.2 | 22.2 / 21.7 |
| `prestorm` | 3 | 4.4 / 2.2 / 4.3 | 22.7 / 26.7 / 24.5 | 28.5 / 23.1 |
| `electrical_storm` | 3 | 4.5 / 2.4 / 4.4 | 24.0 / 25.0 / 27.0 | 26.2 / 23.7 |

[`sky.gdshader`](../../../app/render/sky.gdshader) computes the shape of every cloud layer from five octaves of noise at every sky pixel. In the measured build only `classic` read its shape from a cooked texture. The layered skies already loaded the same kind of texture for each layer, but used it only for part of the relief shading. Under `prestorm` on the M1, Low scene detail and no MSAA moved the air view from 26.7 ms to 26.4 and 25.3 ms.

## RTX 3060 Ti, 1080p

Automatic chose Forward+, Extreme scene detail, 4× MSAA and High shadows. Reference: 244 / 544 / 247 FPS for runway / air / chase, at 3.94 / 1.30 / 3.88 GPU ms.

| Change | Mean GPU ms |
| --- | ---: |
| Scene detail High / Medium / Low | −0.35 / −0.50 / −0.60 |
| MSAA off / 2× / 8× | −0.51 / −0.23 / +0.50 |
| Shadows Low / Medium / Ultra / Ultra with Far | −0.27 / −0.21 / +0.54 / +0.55 |
| Ground detail Ultra | +0.11 |
| Photographic daylight, with bounce | +0.63 |
| High aircraft lighting, Many birds, Full aircraft, daylight On, RC circuit off | within 0.02 |
| Maximum: 8× MSAA, Ultra/Far shadows, High lighting, Many birds | 189 / 474 / 180 FPS |
| Maximum under `prestorm` | 173 / 330 / 169 FPS |

High lighting with Many birds also stayed within noise at night and at sunset. Night cost 0.3 ms and sunset 0.6 ms more than day. The maximum bundle looks nearly the same as the default in the runway and chase stills.

At **1440p** the reference gave 170 / 403 / 169 FPS and the maximum bundle 130 / 323 / 121, or 118 / 210 / 113 under `prestorm`. 8× MSAA alone cost 0.7 ms.

At **4K** the reference gave 96 / 214 / 94 FPS, the maximum bundle 73 / 166 / 68, 2× MSAA 102 / 229 / 102 and FSR 2 Quality 121 / 184 / 127. FSR 2 needed 6.7 GiB of process memory instead of 3.5 GiB, and its first launch took 47 s.

The GPU stayed at or below 72.4 °C. These were short runs; [sustained heat](2026-12-04-automatic-defaults-uhd630-rtx3060ti.md#rtx-3060-ti) was the December reason not to use the maximum bundle.

## UHD 630, 1080p at 75% scale

Automatic chose the lightweight bundle. The runs held the scale fixed; the shipped default adapts it to hold 30 FPS. Reference: 96 / 49 FPS for air / chase, at 9.4 / 19.6 GPU ms.

| Change | Air / chase FPS |
| --- | ---: |
| Scale 50% / 67% | 135 / 73 · 107 / 55 |
| Scale 85% / 100% | 84 / 42 · 74 / 35 |
| MSAA 2× | 81 / 40 |
| Scene detail Medium | 77 / 47 |
| Ground detail Full | 96 / 40 |
| Native aircraft shadows | 89 / 43 |
| Cloud shadows on | 94 / 46 |
| Full trees, no shadows, runway meadow, Normal birds, lens effects, Standard lighting, clear cockpit glass with rainbow, RC circuit off | within noise |

Under `prestorm`, 75% scale gave 34 / 41 FPS, 67% gave 41 / 48 and 50% gave 62 / 65. The package reached 80–82 °C in some runs. The temperature guard stopped those runs, and they were repeated.

## M1, 2880×1800

Automatic chose Mobile on Metal, Medium scene detail, 4× MSAA, standard shadows, MetalFX Spatial Quality (67% scale) and VSync at 60 Hz. Reference without VSync: 63 / 87 / 60 FPS, at 15.5 / 11.3 / 16.5 GPU ms.

| Change | Runway / air / chase FPS |
| --- | ---: |
| MSAA off / 2× | 69 / 97 / 70 · 67 / 91 / 64 |
| MSAA 8× | same as 4×; the M1 appears to run it as 4× |
| Native resolution, which also lowers Automatic detail to Low | 49 / 136 / 44 |
| MetalFX 85%, which also lowers Automatic detail to Low | 52 / 107 / 47 |
| Scene detail Low / High | 70 / 130 / 63 · 58 / 86 / 60 |
| Shadows Low / High | 65 / 89 / 61 · 51 / 85 / 47 |
| Ground detail Simple | 76 / 87 / 69, but its texture repeats visibly from the air |
| Cloud shadows, meadow, RC circuit, trees, birds | under 0.35 ms each |

Moving flight, one lap around the pilot:

| Setup | Mean FPS (1% low) |
| --- | ---: |
| Reference, three laps | 82–83 (60–62) |
| 2× MSAA | 87 (64) |
| Reference under `prestorm` | 37 (29) |
| 2× MSAA and Simple ground under `prestorm` | 38 (29) |

With VSync on and the classic sky, the default already held 60 FPS. The GPU needed 15.0–15.4 ms of each 16.7 ms frame in the ground views, against 13.7–14.2 ms with 2× MSAA.

## Experiment: read the cloud shape from the cooked texture

Two shader variants ran in private copies on Primis and Ángela. The shipped version is B plus the exceptions described in the next section.

- **A:** each layer's shape comes from its cooked texture. Stretched cirrus layers and the reflection pass stay as they are.
- **B:** A, and the relief shading also reads the texture alone instead of adding two octaves per sample.

FPS per view (M1: runway / air / chase; UHD 630: air / chase):

| GPU | Sky | Current | A | B |
| --- | --- | ---: | ---: | ---: |
| M1 | `prestorm` | 43 / 37 / 40 | 50 / 49 / 44 | 55 / 61 / 46 |
| M1 | `overcast` | 51 / 49 / 55 | 57 / 62 / 58 | 62 / 74 / 60 |
| M1 | `electrical_storm` | 41 / 40 / 36 | 46 / 49 / 39 | 48 / 56 / 40 |
| UHD 630 | `prestorm` | 34 / 41 | 39 / 42 | 50 / 44 |
| UHD 630 | `overcast` | 43 / 44 | 49 / 45 | 60 / 47 |

In moving flight under `prestorm` the M1 went from 37 FPS (1% low 29) to 48 (38) with A and 60 (47) with B, one lap each. On the UHD 630 the air stills under `prestorm` and `overcast` differed from the current shader by at most 13 of 255 levels, with a mean below 0.3, and look the same. On the M1 the mean stayed below 0.5; under `electrical_storm` 0.06% of the pixels differed by more than 12 levels.

## Result: layered clouds

The [shipped shader](../../../app/render/sky.gdshader) follows variant B on every renderer. The cloud shape is still computed per pixel near the sun, in twilight and in the reflection pass, because stars and glare use that same mask. A layer whose texture is not ready is also computed per pixel. `OPENRC_LAYERED_CLOUD_TILES=analytic` restores the old path.

[`check_layered_cloud_tiles.gd`](../../../app/tests/check_layered_cloud_tiles.gd) draws the sky alone at 1920×1080 with both paths. It passed its 29 checks on all three GPUs and on software OpenGL.

| GPU, renderer | `prestorm` sky, computed | From texture |
| --- | ---: | ---: |
| M1, Mobile (Metal) | 18.0 ms | 8.7 ms |
| UHD 630, Compatibility (OpenGL) | 46.5 ms | 31.2 ms |
| RTX 3060 Ti, Forward+ (Vulkan) | 1.5–1.7 ms | 0.9 ms |

- **Image:** in 16 views (four presets; overhead, horizon, moved clouds and a 10° zoom) no pixel differed by more than 6 of 255 levels, and the mean difference stayed below 0.22.
- **Masks:** a deliberately wrong texture changes the clouds but not the sun's disc or a twilight sky. A layer without a texture matches the old path.
- **Defect found:** on the UHD 630 the sun's disc was not protected, because `cos()` of that small angle rounds to 1 there. The classic sky had the same fault since 11 December. Both skies now compare distances, and both checks pass on the UHD 630. The sun veil used the same comparison and got the same repair; that one was not checked on Intel hardware.

@@INGAME@@

## Changes to the automatic defaults

| Order | Proposal | Status |
| ---: | --- | --- |
| 1 | Read layered clouds from their textures on every renderer | Applied |
| 2 | M1 class: start with 2× MSAA instead of 4×. It leaves about 1.2 ms more headroom at 60 Hz in ground views | Applied below `rel` 0.06: base M1 and A18 Pro. Only the M1 was measured, so faster Apple GPUs keep 4× |
| 3 | Desktop cards that pass the Extreme gate: High aircraft lighting and Many birds. No measurable cost on the RTX 3060 Ti by day, at sunset or at night | Applied, including the 0.75–1.50 band, so that a weaker card does not start above a stronger one |
| 4 | Refit the High cost model on ground views. It predicts 1.8 ms for this card at 1080p and 5.2 ms at 4K; runway and chase measured 3.9 and 10 ms | Open, needs the owner's decision |

These are starting values: a setting the player chose is kept. Keep the rest. On the RTX 3060 Ti, 8× MSAA and Ultra/Far shadows cost 1.4 ms for little visible change. On the UHD 630 no single option except the render scale gives useful time back, and its scale already adapts.

## Limits

- One run per option, except the references. The views are paused stills; only the laps move.
- One aircraft at one field, with no parked aircraft. Rain on the lens and long sessions were not measured.
- Uranio and Primis use virtual displays. Only Ángela presented on a real panel.
- The [CSV](2026-12-23-graphics-options.csv) holds every run and view.

