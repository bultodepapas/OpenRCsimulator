# VQ-RTL-V2 · Frozen viewport cost

13 December 2026 · [Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Run](../../../../research/performance/raytracing/realism/README.md#paired-gpu-cost) · [Paired measurements](pairs.json)

Uranio ran the R0b mirror with two diffuse casters on the RTX 3060 Ti at 1920×1080, 4× MSAA, Forward+ Vulkan. The same editor through 0018 with the covering and M3b trials ran both arms. The control used the existing packed reflection and ambient visibility. Flags 1736 added hit lighting, diffuse replacement and spatial filtering. Both used four sun rays, four ambient rays, one reflection ray and a frozen sample frame. No flight or simulation ran.

The two 180-frame pilots each spanned 2.983 s. The measured series capped submissions at 60 Hz, with VSync disabled, over 11 s warm-up and 3,660 tagged draws spanning 60.98 s per arm. Each timestamp pair belongs to the root viewport and the same completed RenderingDevice record as its unique tag. The reader checks positive, ordered times and monotonically increasing readback frames. The Vulkan backend reads the query pool on frame slot reuse. The script cannot independently inspect the driver's availability bits. The render interval excludes work outside the viewport and presentation.

| Round | Order | Control p95 ms | Trial p95 ms | Paired median ms | Paired p95 ms |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | Control first | 5.492 | 5.518 | −0.011 | 0.970 |
| 2 | Trial first | 5.490 | 5.527 | −0.007 | 1.062 |
| 3 | Control first | 5.492 | 5.457 | −0.014 | 0.976 |

The near-zero median is below the shared-host resolution. Pairing by draw ordinal does not synchronize device clock changes across launches. The distribution tails are much wider than the median differences. This measurement cannot settle the High budget, which requires total added time over Off, memory, a representative world and live pacing.

## Club and lake

Three alternating pairs per series, 3,660 draws per launch after 11 s warm-up, 60.98 s per sample tape. VSync off, cap 60, single viewport, 4× MSAA, scale 1. The control is lane Off. The trial uses the installed Full controller, 100 m specular reach, 166 lit and 38 textured instances among 564. The Club camera sees a level Ugly Stik at 14 m at noon. Windows sees the aircraft reflected in the lake at 08:00. Both freeze the scripted scene at 1.5 s.

| Device and view | Sun / ambient / reflection | Paired GPU p95 ms, rounds 1–3 | Sampled board peak MiB, Off → Full |
| --- | --- | --- | --- |
| [3060 Ti Club 1080p](club.json) | 16 / 4 / 1 | 4.129, 4.201, 4.173 | 1937 → 1985 |
| [3060 Ti Club 1080p](reduced.json) | 4 / 1 / 1 | 1.155, 1.161, 1.261 | 1937 → 1985 |
| [3090 lake 1440p](lake.json) | 4 / 1 / 1 | 2.533, 2.537, 2.523 | 4717–4718 → 4765–4829 |

Reject the first configuration for the 2.5 ms target. The reduced trials fit their viewport limits. Godot estimated an extra 119,763,520 bytes in each case. The board samples cover all processes at 500 ms intervals including startup. Neither source captures a guaranteed allocation peak. Two Linux exits warned about four leaked objects each (Club Full and reduced series Off, round 3). Investigate teardown before qualification. The Linux lane lacks the later Windows light source extensions. These are distinct workloads. Live native flight, CPU and pacing, transitions and 5090 costs remain open.

[Motion check](motion.json) on Uranio used the same validation setup as [V1d](../VQ-RTL-V1d/README.md). Across four runs the 192 first draws all matched the corresponding held images and hit masks. Both sample counts produced identical ordered hit masks per path. The reduced trial visibly increases grain across the field and aircraft. Keep it diagnostic. The crops below show the same bank at −1.5 m, 16/4/1 above and 4/1/1 below.

![Banked Stik and grass at both ray counts](bank.png)

## Three ambient rays

[Club at noon](ambient3.json) on Uranio with 4/3/1 took 2.081, 2.088 and 2.068 ms over Off at paired p95. Same 1080p protocol and memory readings as 4/1/1. This editor includes the P2 sequence change. Sampling stayed frozen at frame zero. One timing exit warned about four objects. A separate verbose motion exit identified MP3 and WAV streams and their playbacks. The timing log lacks their identities.

[Level and banked passes](ambient3-motion.json) repeated all 192 first draws against their held images and masks under validation. At 25 held positions per path, the 16/4/1 controls from the two builds matched exactly, as did hit masks at all three rates. Mean per-image RGB RMSE over the 896×464 crop in 8-bit display units against 16/4/1 fell from 4.761 to 2.344 level and 5.407 to 2.642 banked when switching from one to three ambient rays. The MAE fields use the largest absolute channel difference per pixel. These measure agreement with the more expensive profile. Independent image quality, moving native flight and full frame pacing still need verification. Keep this choice opt-in.

## Display comparison

[LDR-FLIP maps summarized over 25 poses per path](flip.json) · [Reader](../../../../research/performance/raytracing/realism/README.md#display-flip)

Use the same frozen captures as above. Assume 60 pixels per degree. Compute FLIP over each full crop before selecting a 192×144 window centred on the projected aircraft or the bottom 96 rows. The window includes background. Each cell lists mean / pooled pixel p95 against the matching 16/4/1 control. Both builds produced identical control pixels.

| Path and region | 4/1/1 | 4/3/1 |
| --- | ---: | ---: |
| Level crop | 0.0553 / 0.1352 | 0.0348 / 0.0854 |
| Level aircraft window | 0.0300 / 0.0869 | 0.0182 / 0.0485 |
| Level foreground | 0.0876 / 0.1518 | 0.0557 / 0.0966 |
| Bank crop | 0.0714 / 0.1449 | 0.0447 / 0.0912 |
| Bank aircraft window | 0.0711 / 0.1531 | 0.0415 / 0.0893 |
| Bank foreground | 0.0870 / 0.1507 | 0.0552 / 0.0957 |

All six regions move closer to High. These windows and viewing assumptions were chosen after the first captures. This exploratory comparison cannot qualify a preset against an independent reference or measure temporal quality.

## Maximum at the lake

[Timed launches](maximum-lake.json) · [Maximum switch](../VQ-RTL-D7/README.md)

The RTX 3090 repeated the 08:00 lake tape at 2560×1440 with 4× MSAA, using the full research editor through L6a azimuths. Set `OPENRC_RT_MAXIMUM=1` in both processes. Use Off with High and Full with Maximum in alternating pairs. Inspect the results with `viewport_cost.py --lake`. Each launch retained 3,660 tagged draws over 60.98 s after 11 s of warmup. The renderer reported 16/4/1 rays, 166 lit instances and 38 textured instances in Full. Off reported no TLAS or surface table. All six launches emitted eight `OpVectorExtractDynamic` diagnostics each.

| Round | First arm | Paired GPU p95 increase |
| --- | --- | ---: |
| 1 | Off | 7.300 ms |
| 2 | Maximum | 7.620 ms |
| 3 | Off | 7.433 ms |

The observed engine memory increase was 119,763,520 bytes. Board peaks ranged from 4,717 to 4,718 MiB in Off and 4,765 to 4,766 MiB in Maximum. **Reject Maximum at 1440p on this configuration.** The viewport alone exceeds the 4 ms allowance for added GPU work in all rounds. The 60 fps cap and warm 1080p pacing do not establish headroom here. Keep the saved quality choice and existing fallback policy intact.

## Balanced at the lake

[Timed launches](balanced-lake.json) · [Three-ray pattern](../VQ-RTL-L6a/README.md#three-ray-azimuths)

The same Windows editor and 1440p lake tape used `OPENRC_RT_QUAD_AZIMUTH=1` with High and explicit 4/3/1 counts in Full balanced. Use `viewport_cost.py --lake --reduced --ambient 3`. Each of six processes recorded 3,660 draws over 60.98 s after 11 s warmup. The 166 lit and 38 textured instances in Full were stable. All processes emitted eight `OpVectorExtractDynamic` notices. The second balanced exit reported four unidentified leaked objects.

| Round | First arm | Paired GPU p95 increase |
| --- | --- | ---: |
| 1 | Off | 5.400 ms |
| 2 | Balanced | 4.537 ms |
| 3 | Off | 4.554 ms |

The allocation increase stayed at 119,763,520 bytes. Board peaks were 2,900 MiB Off and 2,902–2,913 MiB balanced. Board occupancy differed between series. **Reject this 1440p preset.** Every pair exceeded 4 ms inside the viewport alone. These measurements omit live simulation and presentation.

## Two ambient rays at the lake

[Timing and residency](two-lake.json) · [Reproduce](../../../../research/performance/raytracing/realism/README.md#paired-gpu-cost)

Windows RTX 3090. Repeat the balanced 1440p test with `--rt_ambient=2` on both arms. The engine reported 4/2/1, 166 lit and 38 textured instances with no pending builds. The azimuth switch only rotates a three-ray sequence. The same editor, camera, seed and six 3,660-draw tapes gave these GPU intervals after 11 s of warmup.

| Round | First arm | Off p95 ms | Trial p95 ms | Paired increase p95 ms |
| --- | --- | ---: | ---: | ---: |
| 1 | Off | 5.785 | 11.905 | 6.182 |
| 2 | Trial | 6.921 | 11.559 | 5.884 |
| 3 | Off | 5.758 | 11.013 | 5.285 |

All six exits emitted the eight existing vector notices. The engine peak increased by 119,763,520 bytes. Initial board occupancy moved from 1,038 to 1,310 MiB and the Off median shifted between series. The observed cost fails the 4 ms gate even in the last pair, whose Off p95 was 5.758 ms. These trials do not isolate a cost difference between the two- and three-ray patterns. Keep the override experimental.

## Lake sampling quality

[Images by hash and display scores](lake-sampling.json)

Windows RTX 3090, same editor and 08:00 lake view at 2560×1440. Run the Club app directly with the recorded arguments, `OPENRC_CLUB_PITS_SEED=VQ-RTL` and `OPENRC_RT_QUAD_AZIMUTH=1`. The two-ray and 16/4/1 repeats matched byte for byte. The 4× MSAA captures shared camera, pose, illumination, exposure and 166 lit instances. All six runs emitted eight vector notices each.

Compute LDR-FLIP 1.7 on the entire image at an assumed 60 pixels per degree against the 16/4/1 still. Then select the central 360×240 window and the bottom 720 rows. Entries are mean / p95.

| Sun / ambient / reflection | Full frame | Centre | Lower half |
| --- | ---: | ---: | ---: |
| 4 / 1 / 1 | 0.02264 / 0.04646 | 0.02092 / 0.04013 | 0.02686 / 0.05257 |
| 4 / 2 / 1 | 0.02067 / 0.04529 | 0.01986 / 0.03825 | 0.02554 / 0.05155 |
| 4 / 3 / 1 | 0.01676 / 0.03698 | 0.01434 / 0.02793 | 0.02109 / 0.04197 |

Three ambient rays gave the closest match across the measured windows. These scores compare sampling within the same renderer. The higher count is not an independent lighting reference. The [timing result](#balanced-at-the-lake) rules out recommending this profile at 1440p.

## Real-time chase

[Six reports](live.json) · [Flight procedure](../../../../research/performance/raytracing/realism/README.md#live-flight)

The Windows RTX 3090 flew the Ugly Stik under trim for 60 measured seconds per run. The reference solver advanced at 240 Hz with external pilot input disabled. The window was 1920×1080 on a 30 Hz display with a 60 fps cap. The recorder observed rendering progress. These are process intervals. Display timing and GPU completion are outside this measurement.

| Launch order | Warmup requested (s) | Frames | p95 / p99 (ms) | Longest (ms) | Over 25 ms | Sim / wall |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Maximum, VSync | 10 | 1755 | 34.211 / 38.215 | 849.069 | 1742 | 0.972583 |
| Maximum, VSync off | 30 | 3601 | 17.035 / 17.244 | 19.022 | 0 | 0.999970 |
| Off | 30 | 3562 | 17.065 / 17.355 | 489.497 | 8 | 0.992309 |
| Rotated balanced | 30 | 3547 | 17.214 / 17.848 | 935.883 | 1 | 0.985369 |
| Rotated balanced, repeat | 30 | 3601 | 17.016 / 17.211 | 19.023 | 0 | 1.000038 |
| Off, repeat | 30 | 3601 | 17.017 / 17.240 | 18.481 | 0 | 0.999972 |

Only the first launch used VSync. The second also changed warmup and cache state. The last four used the newer editor with the azimuth switch. All launches emitted eight Windows shader diagnostics for `OpVectorExtractDynamic`. Full ended each flight with lit instances and the expected ray counts. Sim / wall uses differences between the first and last sampled frame ends.

The first Off run entered its measurement window at tick 35 after a 38 s warmup. Its worst frame coincided with a 475 ms setup reading. The first rotated run started near tick 7107 and stalled near tick 20966. The adjacent render CPU sample reached 921 ms. The largest nearby GPU reading was 14.4 ms. Monitor freshness is unverified. The counters cannot isolate compilation, waiting or a particular renderer pass.

The repeat pair reversed the order, held the 18/25 ms pacing limits and showed a 114 MiB engine video memory increase. The first rotated flight missed the simulation ratio floor. Keep first-use stalls open. These launches cover different tick spans. Use the fixed tape for paired viewport costs. Native physics, main-thread attribution and presentation at 60 Hz still need separate evidence.

## Native Linux chase

[Four flights](live-native.json) · [Run and analyze](../../../../research/performance/raytracing/realism/README.md#live-flight) · [Native editor](../VQ-RTL-H3/README.md#native-flight-editor)

The Stik flew at noon on Uranio with the same source project as the native replay, RTX 3060 Ti, Forward+ Vulkan at 1920×1080 and 4× MSAA. Each arm used the normal clock with no external input, a 60 fps cap, VSync off and at least 30 s warmup followed by 60 s of frame recording. Both rotated 4/3/1 runs ended active with 166 lit instances. Each process emitted eight `OpVectorExtractDynamic` diagnostics.

| Arm in launch order | Frames | p95 / p99 ms | Maximum ms | Sim / wall | Main CPU ms/frame |
| --- | ---: | ---: | ---: | ---: | ---: |
| Off | 3552 | 16.828 / 17.056 | 400.517 | 0.988513 | 4.311 |
| Balanced | 3601 | 16.926 / 17.147 | 19.782 | 0.999966 | 6.505 |
| Balanced repeat | 3601 | 16.815 / 17.075 | 17.586 | 0.999968 | 4.389 |
| Off repeat | 3601 | 16.804 / 17.034 | 17.290 | 0.999971 | 3.855 |

The first Off measurement began at tick 35 after 59.48 s warmup. It included 400.5 and 393.4 ms stalls and missed the simulation ratio. Its comparison with the first balanced run covers different portions of the flight. Both repeat flights met the pacing limits. Their main-thread increase of **0.534 ms per frame exceeds the 0.25 ms allowance**. Peak engine video allocation grew by 113.5 MiB on repeat. Keep this configuration experimental.

CPU time comes from Linux main-thread scheduler counters at the ends of the first and last sampled frames. It includes engine, script and simulation work. The remaining time includes frame limiting and descheduling. Renderer monitors have unverified freshness. Use the tagged tape for GPU cost. This live comparison cannot isolate individual passes or qualify presentation.

## Home transitions

[21 cycles](lifecycle.json) through Home on Uranio used the [native lifecycle probe](../../../../research/performance/raytracing/realism/README.md#native-lifecycle), keyboard airborne Stik and rotated 4/3/1 at 1080p 4×. The first cycle was a fresh process with populated caches. Times start at Fly or End Flight.

| Sample | Flight ready | First post-draw | Settled | Home draw |
| --- | ---: | ---: | ---: | ---: |
| First, ms | 6179.623 | 6198.452 | 7240.038 | 1002.142 |
| Next 20 p95, ms | 2823.823 | 2840.569 | 3867.687 | 975.211 |

All 21 flights owned their aircraft with 166 lit instances. After four Home draws each old flight was gone, RT disabled, and instance, table byte, pending build and orphan counts zero. Home video memory increased 16 KiB between the first and last returns and static memory grew 1.69 MiB. These are sampled engine counters. They cannot exclude retained allocations or establish peak VRAM. The optional ambient sky route was refused on each flight.

An earlier pilot exceeded the 60 s return deadline and leaked resources during abort. A single stack sample found GPU compiler workers busy during the wait. The cause remains unresolved. Failure cleanup now allows a staged Home builder up to five additional seconds to finish outside the measurement. A forced zero deadline still failed and exited 1 with no pending Home, settings or audio and no leak diagnostic. Keep the original timeout and first-use gate.
