# Predictive Home loading on Apple M1

[Implementation plan](../../../plans/instant-home-vehicle-switching.md) · [Earlier scheduling measurements](../2026-12-13-home-switch-m1/README.md) · [Reproduction](../../../../research/performance/README.md#home-vehicle-and-paint-switching)

## Measurement boundary

Ángela ran the official Godot 4.8-beta2 editor (`cafc17a19`), Apple M1, Mobile/Metal, MetalFX, Dummy audio, standard graphics and medium detail. The reported window and viewport were 2880×1800 with a 0.666667 3D scale. The launcher requested 60 FPS. The probe reported `Engine.max_fps = 0`. The built-in Retina panel is 2560×1600. The test did not independently measure drawable pixels, internal render dimensions or panel latency.

The control used `02908a385` and the candidate used `00aadea4f`. Five alternating pairs used fresh processes and private settings with warm OS and import caches. Both arms used the candidate probe, staged Home, the same [ten real control inputs](schedule.jsonl), a 400 ms focus dwell, factory favorites, daytime Club field and `scene_trim` with its 350 ms delay. The dwell precedes dispatch. The timer ends at the first engine draw with the selected root, paint, camera and shadow owner. First Home runs from adding AppRoot through the first uncovered draw. It excludes engine launch and the branded intro. The timed trials exclude image readback. [Samples and stage intervals](timed-samples.csv)

## Results

The ten input waits together fell from **10.90 to 8.50 seconds** at the median, a 22% reduction. First Home rose from 6.42 to 7.17 seconds. The median of the per-run sums including first Home fell from 17.46 to 15.68 seconds. These sums exclude navigation and dwell time.

| Selection | Control draw (ms) | Candidate draw (ms) | Control feedback (ms) | Candidate feedback (ms) |
| --- | ---: | ---: | ---: | ---: |
| Electric Stik | 2,021 | 55 | 41 | 55 |
| Extra 300S | 362 | 75 | 61 | 75 |
| Electric Extra | 1,793 | 1,779 | 24 | 67 |
| Previous, Extra 300S | 23 | 31 | 23 | 31 |
| Vantage Jet | 847 | 840 | 142 | 140 |
| Jet, Elan 35 | 796 | 789 | 28 | 27 |
| F4U Corsair | 2,840 | 2,846 | 82 | 40 |
| Corsair, Three Tone | 1,697 | 1,688 | 31 | 31 |
| Bisonte MT8 | 406 | 325 | 45 | 24 |
| MT8, Azul Glaciar | 98 | 97 | 29 | 28 |

All 100 inputs drew the requested vehicle and appearance. All five candidate starts retained the two next models. Additional covered work took 717–798 ms. Across 50 selections per arm, model hits rose from 5 to 15. The first control selection spent a median 1,462 ms between submitting and receiving its resource while flight preparation had priority. Both prepared models avoided that wait and the foreground build. The MT8 promoted its predicted resource. The first three arrow inputs took longer to show selection feedback even though the first two models appeared sooner.

The mixed-route nearest-rank p95 was 2,839 ms before and 2,846 ms after. The largest gap between draws rose from 879 to 901 ms. This misses the [first-visit and cadence targets](../../../plans/instant-home-vehicle-switching.md). The third arrow spent a median 860 ms from geometry to commit. The first Corsair spent 2,290 ms waiting for its scene. Elan 35 spent 701 ms between build and pose. The three first paint changes show little difference. Stage intervals include scheduling and frame waits.

The largest sampled sum of retained and pending prediction estimates was 182,085,052 bytes, below the 192 MiB cap. The largest sampled Godot static memory values were 626,488,729 and 607,788,154 bytes respectively. Reported video memory reached 1,653,047,296 bytes in both arms. These samples at matching draws cannot establish transient peaks, total resident memory or long-session stability.

## Full stock tour

One additional run per arm covered the same 15 vehicles and all 68 stock appearances with 200 ms dwell. Both displayed all 67 inputs after setup. This is a single ordering with first-use effects. [Control](control-roster.csv) · [Candidate](candidate-roster.csv)

| Route | Control median (ms) | Candidate median (ms) | Control total (s) | Candidate total (s) |
| --- | ---: | ---: | ---: | ---: |
| 14 vehicle rows | 622 | 610 | 13.37 | 12.72 |
| 53 paint cards | 406 | 357 | 35.88 | 35.46 |
| All changes | 451 | 419 | 49.25 | 48.17 |

Comparing each card to itself, the median saving was only 3 ms. Of 53 cards, 21 took longer. The largest observed reduction was 131 ms on the Turbo Lumber JR Servos card. The biggest regression was 102 ms on Electric Stik Honeybee. Paint p95 moved from 1,791 to 1,797 ms. The data does not establish a general speedup for skins.

## Rapid navigation

With a full three-model cache, letting every ready request build during a burst could evict the starting model before the final input. At `00aadea4f` the final arrow of two 30-step forward repeats took 796 and 791 ms, and a reverse run ended in 828 ms. A separate forward run reported a null material in the renderer. The older control also had one failed run that exceeded the probe's one-second audio cleanup allowance. Those runs are excluded from successful timings.

The follow-up (`43b069134`) keeps selection and resource submission immediate. For a different model miss within 140 ms of the previous miss, Home holds an early construction callback until 140 ms after the latest miss. Subsequent inputs can cancel it. Retained models, isolated misses and successive paints on the same vehicle bypass this delay.

Three 30-input forward runs at 50 ms requested spacing and three reverse runs at 100 ms ended on the intended Ugly Stik. Each showed six cached selections, superseded 24 and started zero intermediate builds. The last selection took 24–25 ms forward and 23–24 ms reverse. The largest gaps still reached 230 ms and 403 ms, so the actual input spacing was uneven. None of the six runs repeated the engine error. This does not isolate its cause.

A five-step forward burst stopped on a cold Mustang. It built the final selection and displayed it in 738 ms. The regular ten-input schedule repeated after the change took 8.52 seconds of total switch time. The first two steps took 56 and 74 ms.

## Correctness checks

- A separate run used the first four navigation inputs from the schedule with no favorites and `--switch-session-paint-seed=42`. Both arms chose Neon Ronin, Blackbird, factory, RadioLink and factory in that order. The two prepared steps took 69 and 75 ms against 2,066 and 375 ms.
- The image pass verified 11 pairs of first and settled captures. A six-pixel grid sampled the projected model rectangle's interior to the right of the gallery. At the initial position and all four arrow stops, settled samples matched exactly. Elsewhere at most 0.02% differed by more than eight levels in any 8-bit channel. Factory and alternate images differed at 95.28%, 92.58% and 57.81% of samples for the jet, Corsair and MT8. A first engine draw can still differ from its settled image.
- A separate immediate Home → Fly → Home smoke test used the synchronous Home probe and Dummy audio. Each arm released its playbacks and drained preparation. Flight first draw took 6.40 and 5.56 seconds respectively. Return took 897 and 878 ms. Both used the GDScript reference backend because weather did not match a screened preset. This single cycle does not qualify native flight performance.
- The focused integration run passed 20 scripts covering stock paint, selection, favorites, preview requests, geometry, cache lifetime, startup, cancellation, rebuilds, shadow and quit. On repeat, the rapid-input broker passed 43 checks, flight preparation 20, preview requests 65 and the Home cache 144. Some headless runs reported four objects at exit. A verbose control run also reported four, comprising MP3 and WAV streams and their playbacks. Both arms emitted a focus warning in the favorites fixture.
- Ten Python tests for the schedule and report passed. The loading probe checks passed for arguments, handoff, drainage and evidence handling. Its automatic Home/Fly run skipped because that helper could not establish a private profile on macOS. The separate rendered smoke test used an isolated profile for each arm.

## Stock and exported data

The [cook](../../../../tools/home_preview/README.md) built all 68 stock appearances. It emitted 17 distinct geometry records for 63 appearances. Five used the live fallback. The compact catalog holds eight records (8,378,392 bytes before the index) for 47 appearances. Eleven have timing and memory estimates for detached startup builds. Only compatible, verified appearances may use a record. The player still builds and validates the model. Mutable checkouts skip imported mesh readback during normal browsing because a surface proof can stall the active renderer.

The rendered checkout matched all 47 candidates in reverse construction order (340 checks). The provisional macOS PCK matched 29, so the final export included six records (3,754,714 bytes) plus the index. The other 18 had different imported meshes in the package. They kept the live path. The pinned editor loaded this final PCK separately, verified all 29 advertised appearances and checked fallbacks and resource prices (268 checks). The export test also confirmed the Home-only scene and the portable mesh used by flight.

A second macOS export used a temporary main scene to run both fixtures inside the official Godot 4.8-beta2 arm64 release template. It matched 29/29 advertised appearances, with 269 checks and zero failures including the optional native texture suite. This exercised the exported data and renderer in a test harness. It did not qualify a signed distribution or time player startup.

A separate opt-in experiment converted 28 embedded textures for one GLB on this device. A fresh process verified the serialized graph and texture mip bytes. The compressed scene adds 64,912,021 bytes alongside the portable asset. The tool measured one isolated load of 858 ms for the portable scene and 308 ms for its native variant. In a separate disposable import-cache substitution using the uncompressed variant the first Three Tone try-on took 1,982 and 1,784 ms with portable data, and 1,293 and 1,114 ms with the native data across the respective samples. These are exploratory measurements. The optional scene is external to the checkout and absent from the default timed trials.
