# Natural light becomes the default

25 December 2026 · Steps [LGT-26, LGT-27 and LGT-45](../../plans/dynamic-lighting.md#b3--final-look), after the [first results of Phase B](phase-b-2026-12-24.md)

Every renderer now starts with the new daylight, by the owner's decision. `OPENRC_NATURAL_LIGHT=off` brings the old light back for one release. **No pilot has flown with it yet.** [What each part does](../../LIGHTING.md#natural-light)

![Sixteen views of the Stik on the grass: day, overcast noon, golden hour and sunset, each on Standard and High, before and now. Standard's bright green field becomes calm and close to High's. The firm shadow under overcast is gone. The low sun sits in an orange sky instead of a white one](natural-light-default-2026-12-25.jpg)

## What the review pictures showed, and the repairs

| Fault | Where | Repair |
| --- | --- | --- |
| Sunlit grass up to twice as bright as on High, white film burned out | Standard, in the old light too | The sun is added [as one sum with the sky](../../LIGHTING.md#sun-and-sky-on-compatibility) (LGT-27) |
| Far mountains nearly black from sunset to night | High and Mobile, in the old light too | Haze now follows the [stored-light factor](../../LIGHTING.md#night-light-on-high-and-mobile) |
| Low sun lost in a white sky | All | The scattered sky of Photographic daylight, between 24° and 2° |
| First start about 20 s longer | High and Mobile | The known shaders get their text before anything draws them |
| Metal and gloss dark from sunset to −4° | Standard | Reflections no longer follow the raw level of ambient light (LGT-45) |
| Lake not as bright as the sky it mirrors: twice too bright by day on Mobile, too dark by day and white at sunset on Standard | Standard and Mobile, in the old light too | The lake uses its probe only on High and mirrors the drawn sky elsewhere |
| A storm at noon as dark as dusk: grey card 0.034, against 0.050 in the old light | All, in the new light | The darker golden-hour exposure applies only while the sky has a bright band near the sun. Now 0.050 |
| Trees turned cream when seen against a low sun | All, in the old light too | Leaves mirror less of the sun (specular 0.2) |
| Smoke and other particles without cloud shade or the corrected sum | Found in the code review | Particle meshes are covered, and on Standard also shaders with their own `light()` |
| A person at work stood on the contact patch of a small car | All, in the new light | One list of poses decides who is a person |
| Lake lagging behind the shore while the sun sets | Standard and Mobile, found in the code review | Its water now follows the sky in every frame |

`OPENRC_NATURAL_LIGHT=off` keeps the repairs of the lake, reflections, haze at night and leaves. The rest belongs to the new light.

### Sun and sky as one sum

Mean brightness of the same patch in the chase view by day, in linear light, green channel:

| Patch | Standard before the repair | Standard now | High |
| --- | ---: | ---: | ---: |
| White fin | 0.753 | 0.479 | 0.470 |
| Near grass | 0.721 | 0.478 | 0.305 |
| Far grass | 0.402 | 0.313 | 0.253 |

A test scene with lit, shaded and coloured surfaces was compared with the engine's own correct sum. The mean error fell from 13.8 to 3.1 steps of 255; the largest is 13.1. The near grass on Standard is still brighter than on High, because its mowing pattern is multiplied after the tone curve. That is older than this work.

## Levels

[light_by_hour.gd](../../../research/dynamic-lighting/light_by_hour.gd), Classic card:

| Sun | Grey card, before → now | Lit ÷ shaded ground, before → now |
| --- | ---: | ---: |
| 45° | 0.127 → 0.127 | 2.03 → 4.74 |
| 6° | 0.059 → 0.036 | 1.11 → 1.43 |
| 0° | 0.043 → 0.033 | – |
| −4° | 0.031 → 0.029 | – |

From −8° down the levels are those of Phase A.

**Closed decks,** grey card, before → now:

| Sun | Overcast | Building storm | Electrical storm |
| --- | ---: | ---: | ---: |
| 45° | 0.059 → 0.060 | 0.059 → 0.055 | 0.050 → 0.050 |
| 6° | 0.048 → 0.054 | 0.045 → 0.046 | 0.042 → 0.045 |
| 1° | 0.041 → 0.043 | 0.040 → 0.041 | 0.038 → 0.041 |

The brightest band of the sky tells the two cases apart: it is 3 to 10 times as bright as the ground under a low sun, and 0.9 to 1.5 times under Overcast and Electrical storm. On High the field in an electrical storm is still darker than on Standard, because the drawn clouds give 36% less light in this view than the calculation expects.

### Golden hour

The field is darker than the proposed target of 0.08. The old light reached 0.059 with a fill that was too strong. More exposure would bring the grass back but bleaches the sky around the sun and the crosses on the wing. Standard's golden-hour field is about twice as bright as High's.

## Film against a low sun

The question was whether glossy film needs a limit when it mirrors a low sun. It does not get one. From the grazing chase view the wing cross washes out in the old light too. In the air, seen from four sides of the sun, the crosses are clear.

## First start

RTX 3060 Ti, 1080p, empty home directory and driver cache for the cold runs. Natural light against `off`, one run each on the final files; the warm runs are from a few hours earlier:

| | First two frames, cold | From launch to the end of the test, cold | First two frames, warm |
| --- | ---: | ---: | ---: |
| High | 16.4 / 16.8 s | 41.2 / 40.6 s | 0.19 / 0.17 s |
| Standard | 1.3 / 1.2 s | 64.4 / 62.3 s | 0.07 / 0.06 s |
| Mobile | 13.1 / 12.6 s | 35.8 / 32.9 s | not measured |

Yesterday the first two frames took 38.6 s on High and 11.9 s on Standard with the new light, because the graphics driver compiled every changed shader twice. While the brand intro prepares the shaders, its longest frame is 1.1 s on High and 1.6 s on Mobile on a cold start, and 25 ms on Standard or on any later start.

What remains is 1 to 3 s for the whole first start, most of it behind the intro. Four or five shaders of a new flight are not in the known list and still compile twice.

## Cost

GPU time for one frame at 1920×1080 with full detail, `off` → natural light, two runs each ([benchmark_lighting.gd](../../../app/tests/benchmark_lighting.gd)):

| Machine | Renderer | Day | Golden hour | Night |
| --- | --- | ---: | ---: | ---: |
| Intel UHD 630 | Standard | 54.4 → 55.8 ms | 54.2 → 58.3 ms | not measured |
| RTX 3060 Ti | Standard | 2.48 → 2.57 ms | 2.50 → 2.68 ms | 2.73 → 2.87 ms |
| RTX 3060 Ti | High | 3.86 → 3.86 ms | 3.82 → 3.95 ms | 4.11 → 4.22 ms |
| RTX 3060 Ti | Mobile | 1.98 → 2.07 ms | 1.92 → 2.19 ms | 2.18 → 2.43 ms |

On the weakest machine that is 2.5% more by day and 7.6% more at golden hour. The lightweight profile that such a machine gets on its first start draws less than this test. The scattered sky is calculated again only when the sun has moved by 1/512 of its height range, which takes 1.6 ms of processor time.

## Tests

On the final files, except where a line says otherwise:

- **Drawn on the RTX 3060 Ti.** Surface check: 363 of 363 on Standard, High and Mobile. Cloud shade: 224 checks on Standard and High. Sum of sun and sky: 6 of 6. High profile 125, steady glow 139 on Standard and High, cloud variants 18: none failed.
- **Without a screen, Linux.** 208 tests of light, sky, world, smoke, particles and crash effects, with natural light on and again with `off`: all pass in both.
- **Before the last repairs.** 544 tests with natural light on. Two failed on old values and are repaired; four needed more time than the 240 s limit.
- **Exported pack,** before the last repairs. A Linux pack holds the shader list and starts with natural light on Standard and High.
- **Found by a picture of smoke.** The first version of the particle repair wrote to shaders that had already gone with their last material. It now keeps them, and `test_cloud_shade` checks it.

## Not checked

- **No pilot has reviewed the light.** Reading bank and a dark aircraft against the field at golden hour matter most.
- Apple M1 and Windows: both hosts were offline. Mobile was drawn on the RTX, not on Metal.
- A complete export with the release template, and the full test suite.
- Clouds passing over the field in real time, judged by eye.
- Moonlight and lamps with shadows on Compatibility are still added after the tone curve.

## Repeat it

```sh
"$(app/get-godot.sh)" --path app --rendering-method gl_compatibility \
  --script res://tests/capture_lighting.gd -- --out="$PWD/tmp/natural" --subjects=field,review \
  --times=day,overcast_noon,golden_hour,sunset,blue_hour,night
```

Set `OPENRC_NATURAL_LIGHT=off` for the old light. [Surface check, sum of sun and sky, and first start](../../tools/graphics.md#lighting-reference-set)
