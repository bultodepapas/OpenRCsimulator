# VQ-RT-S2/S3: the ray-traced aircraft shadow on the official engine — 12 December 2026

[Plan](../../../plans/optional-ray-tracing.md#62-shadows-on-the-official-engine) · [S1 probe](../VQ-RT-S1/README.md) · [Windows record](../VQ-RT-X1/README.md) · [Results](windows-rtx3090-results-run6.json)

**Result:** the screen composite (seam A2) gives a visibly better aircraft shadow than the shadow map on the engine players already have, in close views and in flight, for 0.04 ms per frame at 1080p on an RTX 3090. It matches the engine lane's integrated shadow (seam B) in these views and costs the same.

**Decision (delegated by the owner):** seam A2 is offered as an experimental, off-by-default option on the official engine. Delivered on 12 December 2026 after the player route passed on a real GPU; `DELIVERED_MODES` in [`settings.gd`](../../../../app/render/ray_tracing/settings.gd) now lists `aircraft_shadows`, and Settings shows the row. Seam B stays worth its engine lane: only it traces lamps, ambient and specular occlusion and the static world.

| Identity | Value |
| --- | --- |
| Host | Windows, NVIDIA GeForce RTX 3090, driver 621.40; Forward+ on Vulkan; 4× MSAA |
| Engines | Official Godot `4.8.beta2` `cafc17a19`; lane: the same commit with patches 0001 to 0011, 0013, 0014 |
| Run | 67 steps, all passed; every process exited by itself |
| Composite | `--rt=aircraft_shadows` on the official engine: 16 samples unless stated; state ACTIVE in all six views |

## Images

![Shadow edges](official-engine-shadow-edges.jpg)

- Top row, aircraft parked, 1920×1080 crop: shadow map, composite on the official engine, integrated shadow on the lane. The shadow map loses the gear legs and rounds the wheel into a blob; both ray-traced shadows keep them.
- Middle row: the composite with 1 and 4 samples, and its shadow under the tailplane. One sample gives a hard edge without visible grain at this distance.
- Bottom row, chase view in flight, enlarged six times: shadow map, composite, lane. The shadow map's self-shadow on the tailplane is a dither pattern; both ray-traced versions are solid.

![In flight, without and with the composite](official-engine-flight.jpg)

Pixels that differ by more than 0.05 between the official engine without and with the composite: close-up 14,956; chase 589; fly-by 137; pilot view from the runway 27; golden hour close-up 3,088; moonlit night 0, where the mode is suspended because no shadow is drawn.

## Flight cost

Scripted flight, uncapped, one discarded warm-up per state, three interleaved rounds; frame p50 in ms and the difference to the official engine without the mode.

| State | 1920×1080 | 2560×1440 | 3840×2160 full screen |
| --- | ---: | ---: | ---: |
| Official engine, mode off | 1.343 | 1.782 | 3.192 |
| Official engine, composite, 16 samples | +0.041 | +0.089 | +0.184 |
| Official engine, composite, 4 samples | +0.038 | +0.112 | +0.157 |
| Lane, integrated shadow, script-built scene | +0.043 | +0.117 | +0.209 |

- The sample count does not change the cost measurably; the differences between 4 and 16 samples are inside the run-to-run spread.
- p99 rises by 0.1 to 0.2 ms with the composite at every resolution.

## Blockers closed before the option was shown to players

1. **Other views of the aircraft.** While the mode owns the aircraft, the aircraft is out of the shadow maps, so the magnifier inset and the lake's mirrored view show it without a shadow. The mode must yield while the magnifier is open, and the lake case must be judged on a capture.
   - *State, 12 December, headless only:* the flight now yields the mode while the inset is on screen and resumes when it closes (`_hold_ray_tracing_for_magnifier` in [`main.gd`](../../../../app/main.gd)). Yields nest in the [controller](../../../../app/render/ray_tracing/controller.gd), and nothing is traced while one is held, so the main view never shows both shadows. [`test_rt_magnifier_hold.gd`](../../../../app/tests/test_rt_magnifier_hold.gd) covers repeated frames, an inset opened while binding, closing while suspended, and a mode retired or replaced while yielded. Owed: a GPU capture with the inset open; no command-line argument opens the inset, so it needs a saved camera setting and a menu flight.
   - The lake's default reflection probe never draws the flight aircraft. The planar reflection, opt-in at High with `OPENRC_LAKE_REFLECTIONS=planar`, draws the mirrored aircraft; while the mode owns it, that image lacks the aircraft's self-shadow and its shadow on the mirrored ground. Still to be judged on a capture.
2. **The interactive route.** Every result here used the developer argument. The saved setting, its Settings row, admission with the self-test and the crash latch exist and are tested headless, but have not been driven on a real GPU from the menu.
   - *State, 12 December, headless only:* `--rt=settings` makes a capture take the player route: the request saved in `settings.cfg.display`, admission with the self-test record and crash latch, and the admitted sample count. The status line then reports the admission outcome. Tested headless in [`test_rt_admission.gd`](../../../../app/tests/test_rt_admission.gd). Owed: the run on a real GPU. While `DELIVERED_MODES` is empty this route reports `effect_unavailable`, so the check runs on a candidate checkout with the mode delivered.

## The player route on a real GPU

Linux, RTX 3060 Ti, official engine, 1920×1080, candidate copy of the game with the mode delivered; the option saved in an otherwise empty profile; captures with `--rt=settings`. Every run exited by itself.

| Run | Admission | Result |
| --- | --- | --- |
| Option on, first run | Starts; self-test pending, then ran and passed | Composite active, 16 samples; 84 s with the self-test and first shader compile; the self-test record is written |
| Option on, second run | Starts; record reused | Same image, byte for byte, 18 s |
| Option off | Not started, `off_requested` | Image identical to a run without any ray-tracing argument |
| Developer argument | — | Image identical to the option-on runs |
| Option on, chase view in flight; dark night | Starts | Both complete; no crash latch left after any run |

The same on Windows, RTX 3090, with the mode delivered in the game itself ([run 8](windows-rtx3090-results-run8.json), 18 steps, all passed, every process exited by itself):

| Run | Admission | Result |
| --- | --- | --- |
| Option on, first run | Starts; self-test pending, then ran and passed | Composite active, 16 samples, 21 s |
| Option on, twice more | Starts; record reused | Same image, byte for byte, 18 s |
| Option off | Not started, `off_requested` | Image identical to a run without any ray-tracing argument |
| Developer argument | — | Image identical to the option-on runs |
| Option on, chase view in flight | Starts | Composite active |
| Option on, dark night | Starts | Suspended, `native_shadows_inactive`: no sun shadow to trace, so nothing is traced |
| Option on, lane engine | Starts; own self-test passed | Integrated seam active |

Scripted flight with the saved option, three interleaved pairs after a warm-up: p50 1.400 ms off and 1.447 ms on (+0.05 ms); p95 1.575 and 1.631 ms (+0.06 ms).

Owed: a capture with the magnifier inset open; a pilot's judgement.

## Not shown

- One card. The RTX 3060 Ti has only the S1 probe and tracing-alone timings for this seam; no AMD or Intel card.
- No pilot judgement yet; these are captures.
- Antialiasing other than 4× MSAA, and the reconstruction providers.
- Aircraft drawn through the flight shell (the Extra 300 EP) do not start the mode and keep the shadow map.
