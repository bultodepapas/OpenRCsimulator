# SC-HUM-14 · Rebuilt field people

2026-12-23. All 12 people were rebuilt, with most of the work on the three flight-line pilots: they are the only people whose faces a player can read in flight ([camera census](../SC-HUM-00/README.md#camera-census-2026-10-24)). The 13 placements and their collision envelopes are unchanged.

![Before (top) and after (bottom): Low on the left, High on the right](before-after.jpg)

Software-rendered field captures, enlarged. Top: commit 542244afc. Bottom: this step.

## What changed

- **Pilots.** Three different people replace two repeated outfits: a woman in a club cap, a bearded veteran in a field hat, and a man in a polo shirt and cap. They keep the complete MakeHuman body, draped clothes, fitted hands and a detailed transmitter.
- **Everyone else.** The same pipeline gives spectators and workers shaded clothes, better eyes and hair, club caps and hats, at about the previous triangle count.
- **Low.** The same people replace the box figures as static vertex-coloured meshes of 1,060 to 1,440 triangles inside the scenery cells.
- **Shader.** Hats turn with the head; the transmitter and strap stay still. The warm backlight on skin is weaker, because faces turned orange with the sun behind them.
- **Tiers.** Pilots follow Scene detail (Medium mesh, or High for High and Extreme). Pits people still follow Club pit detail.

## Cost

Field views at 960×720, Compatibility, software renderer: people and cars drawn, visible minus hidden. The counts do not depend on the GPU.

| View | Medium before → after | High before → after | Draw calls |
| --- | --- | --- | --- |
| Player looking at the nearest pilot | 12,796 → 20,132 | 17,319 → 45,430 | 2 → 2 |
| Facing the nearest pilot from 5 m | 70,840 → 71,620 | 84,384 → 100,668 | 34 → 34 |
| Facing the east pilot from 5 m | 54,234 → 53,393 | 64,035 → 83,816 | 24 → 24 |
| Texture memory, whole field | 418 → 434 MB | 440 → 471 MB | |

At Low, texture memory is unchanged and the people add no draw calls. The population source allowance rose from 380,000 to 430,000 triangles for the High pilots.

### Frame time on the M1

Ángela (MacBook Air M1, 7-core GPU), 23 December 2026: Mobile on Metal, 2880×1676 window, MetalFX Spatial at 67%, 4× MSAA, VSync off. Mean GPU ms per still view, before → after:

| View | Low | Medium (Automatic on this Mac) | High |
| --- | --- | --- | --- |
| Player looking at the nearest pilot | 15.40 → 15.41 | 16.66 → 16.78 | 17.08 → 17.19 |
| Facing the nearest pilot from 5 m | 15.23 → 15.26 | 15.83 → 15.90 | 16.34 → 16.61 |
| Pits | 13.29 → 13.31 | 14.09 → 14.17 | 14.40 → 14.46 |
| Runway, nobody in view | not run | 15.79 → 15.79 | not run |

The new people cost at most 0.12 ms at Medium and 0.27 ms at High. Earlier M1 work treats differences under [0.3 ms](../../god-test/2026-12-23-graphics-options.md#method) as zero, though repeats here agreed within 0.13 ms, so the High close-up is probably a real cost. Looking at the nearest pilot at Medium already took the whole 16.7 ms budget for 60 FPS before this step, almost all of it scenery: 16.6 ms with the people hidden.

Both builds were commit 542244afc; the second added only this step's runtime files. Medium and High ran twice in alternating order, and Low and the runway view once. Each view was sampled for 2.5 s after a warm-up. The scene was the stock field without an aircraft, interface or automatic exposure, so these figures compare the people and do not predict the game's frame rate.

### Frame time on the UHD 630

Megatrón's benchmark container (Intel UHD 630), 23 December 2026: Compatibility on OpenGL, 1920×1080 at 75% scale, no MSAA, VSync off. Mean GPU ms, before → after, with the 95% interval of the difference in brackets:

| View | Low (Automatic on this GPU) | Medium | High |
| --- | --- | --- | --- |
| Player looking at the nearest pilot | 29.23 → 28.88 [−0.90, +0.15] | 31.86 → 31.92 [−0.83, +0.94] | 32.55 → 33.14 [−0.22, +1.38] |
| Facing the nearest pilot from 5 m | 30.90 → 30.86 [−0.96, +0.79] | 32.02 → 31.53 [−1.33, +0.40] | 33.83 → 34.51 [−0.22, +1.58] |
| Pits | 27.13 → 27.12 [−0.68, +0.68] | 29.01 → 28.63 [−1.09, +0.40] | 31.87 → 32.05 [−0.64, +1.01] |

No difference stands out from the noise. High may cost about 0.6 ms with a pilot in view, but this run cannot confirm it. In the fastest tenth of frames, where other work interferes least, the new people cost at most 0.2 ms at every level.

Frigate's camera detection shares this GPU, so the absolute times are inflated and only the comparison is useful. To share that load equally, one process held both versions of the field and switched between them every nine frames for 28 s per view, dropping the first four frames after each switch. Means exclude the highest and lowest tenth of frames.

## Not checked

Frame time on NVIDIA and AMD hardware, frame time in flight, Forward+ and ray-traced looks, brightness of the darker pilot clothes in the running app on Metal, and the owner's visual review (SC-HUM-09). The transmitter is still the owner's draft, with redistribution terms to confirm (SC-HUM-01).
