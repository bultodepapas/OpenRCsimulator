# VQ-RTL-M1/A3 · Stik covering and tone curves

[Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Capture script](../../../../app/tests/capture_rt_film.gd) · [Windows results](film.json)

After import, run the official 4.8-beta2 editor with `--path app --resolution 1920x1080 --rendering-method forward_plus --rendering-driver vulkan --script res://tests/capture_rt_film.gd -- --out=<fresh>/film.json`. The RTX 3090 produced 54 settled frames with 4× MSAA. The day captures lock exposure at 0.6. The sky model otherwise gave 0.637 at 25° elevation. The test uses the clear analytic sky and a stationary aircraft without a field.

## Film

The fixture overrides 19 surfaces sharing the stock covering. Specular stays at 0.5, with the same atlas and normal map at 0.125 strength. The masked trial uses normal-map slope to vary roughness from 0.16 to 0.22. At each distance the restored 0.20 frame matched the control PNG exactly.

| Distance | 0.12 | 0.16 | 0.20 | 0.22 | Mask |
| --- | ---: | ---: | ---: | ---: | ---: |
| 20 m | 381 | 611 | 804 | 1057 | 784 |
| 50 m | 47 | 79 | 111 | 119 | 108 |
| 100 m | 25 | 31 | 38 | 39 | 37 |

Counts use all three RGB8 channels above 250 in the recorded wing rectangle. Smoother film narrows the highlight at this angle. The masked count stays close to the original even though the pixel distribution changes. One glint direction cannot establish a preferred finish.

## Tone curve

A fixed underside view tests the stock curve against AgX white 6, 10 and 16, contrast 1.0 and 1.25, with glow off. A separate Mix trial uses 0.03 and 0.08. The capture checks the environment properties. The stock mapper stayed ACES at −0.9° and −1.0° and switched to AgX at −1.1°.

At 25° the measured wing contrast was 0.365 for ACES, 0.292 for AgX at contrast 1.0 and 0.332 at 1.25. The three white settings gave the same local result. The diagnostic uses the difference between adjacent sky and wing mean display luma divided by sky luma, with RGB weights 0.2126, 0.7152 and 0.0722. Regions were located on a preliminary control. These exploratory results favour keeping the current day curve. PBR Neutral requires a separate implementation on this engine. The calibrated field photograph, flight readability, transition in motion and owner review remain open.
