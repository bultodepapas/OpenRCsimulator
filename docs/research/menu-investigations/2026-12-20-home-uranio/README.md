# UI-39 · Home selection on Uranio, 2026-12-20

## Scope and reproduction

Source `ac0e4206f6b4fa1f3ec97f155dcc81db6956e52c`, Linux CT 603 on Uranio, Ryzen 5 5500, 12 GiB guest, RTX 3060 Ti 8 GiB, driver 620.70.10. Pinned Godot 4.8 beta 2 editor, Forward+ Vulkan, native Wayland under Weston 14 with a virtual 1920×1080 output. Weston lacked FIFO protocol support. Treat frame gaps as observations on this compositor. The checked runner used the exclusive pool lock. The shared GPU reported 0% utilization and 1 MiB used before the batch. No flight, physics backend, exported player or physical presentation was measured.

Use a disposable copy with the aircraft authoring inputs. The test copy omitted Explore assets and downloadable skin kits but included the kit index. Import the project first. Apply [the diagnostic patch](variants.patch) to the external probe with `git apply --unidiff-zero docs/research/menu-investigations/2026-12-20-home-uranio/variants.patch` on that revision. Run [the switch command](../../../../research/performance/README.md#home-vehicle-and-paint-switching) through the checked runner with a new process and private data directory per schedule. Add `--resolution 1920x1080 --display-driver wayland --rendering-method forward_plus --rendering-driver vulkan` before `--` and `--switch-staged --prefetch=scene_trim` after it. Keep the default 350 ms delay and zero dwell. Shader, driver and filesystem caches were not reset. A discarded setup attempt lacked authoring inputs and the kit index.

- [Planes](planes.jsonl) starts on the Ugly Stik and makes two laps through Vehicles rows.
- [Skins](skins.jsonl) alternates stock, alternate, stock and alternate on five aircraft. Exclude the four row changes from paint statistics.
- [Variants](variants.jsonl) opens the Mega Stick panel and selects five different shapes and the base twice.

The timer starts at keyboard dispatch to a focused button. Opening the page or gallery and moving focus precede it. Feedback requires a matching marked control. Draw requires the selected visible root, generation, skin and camera across engine pre/post-draw. There was no independent pixel inspection. First Home runs from adding AppRoot to the first uncovered draw, excluding engine launch and intro.

## Default behavior

One settled process per schedule, in order variants2, planes2, skins2. Home took 5.55, 7.88 and 6.35 s respectively on club_field. The following are descriptive samples. With five or eleven observations, nearest-rank p95 equals the maximum. A lap starts with the electric Stik and ends on the starting Ugly Stik.

| Input group | n | Median feedback ms | Median draw ms | Worst draw ms | Draws ≤100 ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| Vehicles, lap 1 | 11 | 82.3 | 1479.7 | 4569.6 | 0 |
| Vehicles, lap 2 | 11 | 21.9 | 255.9 | 1263.0 | 1 |
| First alternate paint | 5 | 17.6 | 1478.0 | 1931.8 | 0 |
| Restore stock | 5 | 19.6 | 36.1 | 361.7 | 4 |
| Same alternate again | 5 | 19.4 | 31.6 | 122.9 | 4 |
| New Mega Stick shapes | 5 | 61.3 | 291.7 | 4150.7 | 0 |
| Retained shapes including base | 7 | 22.8 | 22.8 | 23.7 | 7 |

All ten non-base variant draws reported `0 / 17` and no pressed catalog row. Both base returns reported `6 / 17` and a pressed row. These are underlying Home control states while the panel is open. The variant card and model matched.

### Where time went

- **Resource waits.** On lap 1 the Corsair spent 4126 of 4570 ms between resource request and ready, Big Gasser 3233 of 3595 ms. The first low-wing variant spent 3948 ms waiting versus about 76 ms each for the next four. Repeat in rotated order before attributing that outlier to the shape. The wait includes scheduling, dependency loads and any coalescing delay. It does not measure disk time alone.
- **Main-thread builds.** Even on lap 2 the Ugly Stik spent 376 ms in build and 111 ms from geometry to commit. P-51 spent 358 ms building. The second Corsair took just 20 ms to build but waited 1081 ms for resources. The longest observed lap 1 draw gap was 1343 ms on the GP Extra.
- **Paint routes.** Hot Rod and Three Tone waited 1091 and 1232 ms for resources. Silver Ace and Avanti's Verde Neon Carbono repainted in place in 4 and 15 ms but spent 1039 and 1867 ms from repaint commit to draw. Surface pipeline counts rose by 2 and 20 respectively. Pipeline compilation is a hypothesis pending a controlled warm-up comparison. Avanti also spent 265 ms repainting back to stock. The worst paint gap was 1892 ms.

## Capacity experiment

Run order after skins2 was planes3, variants3burst, arrows4burst, rapid4burst and planes4. Only the two runs numbered 3 set `OPENRC_HOME_PREVIEW_MODELS=11`. The default shelf peaked at eight roots. Each table row describes lap 2. Memory is the engine counter at the last draw, excluding unobserved peaks.

| Run | Hits | Median draw ms | Sum of draw latencies ms | Worst gap ms | Static / video MiB |
| --- | ---: | ---: | ---: | ---: | ---: |
| planes2 | 0/11 | 255.9 | 5105 | 397.7 | 593 / 1796 |
| planes3 | 11/11 | 23.9 | 255 | 41.4 | 685 / 1814 |
| planes4 | 0/11 | 272.7 | 4995 | 381.8 | 593 / 1796 |

The extra three roots eliminated cyclic eviction in this workload for about 92 MiB more static and 18 MiB more video memory at the endpoint. This is one intervention between two controls. It does not qualify the memory limit for other devices, longer rosters, pressure or flight.

## Rapid selection

Use `--switch-interval-ms=50` on the burst runs. The [five arrows](arrows.jsonl) actually arrived 61–113 ms apart. The last Mega Stick took 740 ms, including a 501 ms resource wait. The [five variant changes](rapid.jsonl) arrived 91–115 ms apart. The final biplane took 437 ms, including a 141 ms wait consistent with the broker delay. Each superseded four requests. Replaying the full variants schedule at this interval with the override superseded ten selections and ended on the retained base in 17 ms. A burst ending on a hit hides the miss cost.

[Per-input data](samples.csv) includes all 119 inputs from eight completed checked runs. Blank fields denote absent stages or counters. The hit flag tests root membership at dispatch. The maximum gap includes the two following draws on settled samples. Zero for a superseded input can mean no draw observed. Stage deltas are elapsed time within the same generation. The surface delta is the engine counter change from dispatch to draw. Logs also emitted `OpVectorExtractDynamic is not supported yet` diagnostics. No visual or shader equivalence claim follows from probe completion.

See the [follow-up plan](../../../plans/instant-home-vehicle-switching.md#8-shape-variants-and-desktop-latency).

## Repeat visits

UI-39-S12/S13 follow-up on Uranio CT 603 with the engine, renderer and resolution above. In a disposable checkout of `fab32ebc0` with imported assets, take only these runtime and probe paths from `fc003e290` to isolate Home from simultaneous Mega Stick art and catalog changes.

```bash
git restore --source=fc003e290 -- app/app_root.gd app/ui/{home,home_preview_capacity,home_scene,livery_picker,variant_picker,widgets}.gd research/performance/home_switch_probe.gd
sha256sum app/app_root.gd app/ui/{home,home_preview_capacity,home_scene,livery_picker,variant_picker,widgets}.gd | sha256sum
```

The runtime digest was `27f23fc7f682a105a6f41c5d4b201930210d2f8dfed63e3a8dd817346d5cc11f`. Use the [switch command](../../../../research/performance/README.md#home-vehicle-and-paint-switching) directly, skipping the historical probe patch. Use the display flags above, `--switch-staged --prefetch=scene_trim`, the default 350 ms delay, zero dwell, fresh profiles and a shared warm driver cache. The probe pins the first scheduled paint for each vehicle. Two earlier unpinned trials failed to match the FPV quad at step 13 and were excluded.

The [mixed route](mixed.jsonl) adds alternate and factory paints on Big Gasser, P-51 and Corsair to each plane lap. Generate the full roster with `python3 -B research/performance/home_switch.py --suite forward`. Run order was adaptive roster, adaptive mixed, a separate variant diagnostic, then mixed and roster with `OPENRC_HOME_PREVIEW_MODELS=8` on the same build. The virtual window lacked focus. Neither paired route issued speculative requests.

[Per-input results](repeat-visits.csv) measure dispatch to matching draw. Each row below covers lap two of a single run. Memory columns show the highest sampled Godot counters during that lap. They exclude external use and peaks between draws.

| Route | Model limit | Hits | Median draw ms | Worst draw ms | Worst gap ms | Static / video MiB |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Mixed | 8 | 3/17 | 262.5 | 1411.2 | 390.1 | 688 / 1943 |
| Mixed | Adaptive | 17/17 | 21.3 | 34.8 | 46.5 | 776 / 2005 |
| Roster | 8 | 0/17 | 268.7 | 2077.1 | 390.8 | 851 / 2085 |
| Roster | Adaptive | 17/17 | 21.4 | 37.2 | 50.5 | 960 / 2295 |

On mixed lap two, the 11 plane changes went from 262.5 to 22.1 ms median and the three alternate paints from 474.5 to 17.5 ms. The remaining three inputs restored stock. Median feedback stayed near 21 ms overall. Home took 6.33–6.37 s across the four runs. First visits still incurred loads and builds. The adaptive roster's first lap reached 2297 ms and its largest gap was 467 ms. Each adaptive run preceded its control, so these samples cannot isolate order effects.

Home retained 14 models on mixed and 17 on roster. The policy estimates 96 MiB system and 192 MiB video per additional model, reserving half the headroom above each floor. Actual model costs vary. A preliminary run using 192 MiB for both with more temporary data in memory still evicted the full roster in sequence. Godot cannot see other applications' GPU use. The GPU reported 0–1% utilization and 1 MiB used before these batches.

For a separate [variant diagnostic](variants.jsonl), set `app.window_focus_probe = func() -> bool: return true` after instantiation in the external probe and add `--switch-dwell-ms=400`. Nine offers completed and all 12 selections drew correctly. This tests the focused path under simulated window focus. The checked runner also passed a separate integration run on `fc003e290` with the unmodified probe. All 34 mixed inputs, 12 shape selections with 400 ms dwell and six Mega Stick paint changes matched. Start on factory paint. Select `azure_circuit`, then `solar_racer`, then factory. Repeat that sequence once. The mixed second lap retained all 17 selections.

The compositor and shader diagnostics above still apply. No independent pixel inspection, native flight or exported build was exercised.

## First Home

UI-39-S13 compared `b4d6ade2f` with a change to three runtime files. Run `sha256sum app/app_root.gd app/ui/{home_preview_resources,home_scene}.gd | sha256sum` on the candidate to obtain `c324ba4e5241da1f77de9bc23a5814b7d80eaa4d0fe687ba3eb0c61208e53def`.

The procedural Ugly Stik uses the selected scene's loading slot for its engine while Home builds the field. One reference covers the attachment and assembly loads. It takes no slot in the preview cache. On a geometry miss, the first aircraft now uses the same [shadow collector](../../../../app/ui/home_preview_geometry.gd) as interactive selections. Static interior meshes can reuse imported buffers when their transformed boxes fit within measured bounds. Custom builds and `OPENRC_HOME_MERGED_SHADOW=1` retain full collection.

Use the [switch command](../../../../research/performance/README.md#home-vehicle-and-paint-switching) without a probe patch, with the same Uranio display, staged flags and fresh data profiles as [repeat visits](#repeat-visits). Use the first three lines of [mixed](mixed.jsonl) for `short`. For `extra`, set up `extra-300-electric` and select the `big-gasser-123` row. For `corsair`, set up `f4u-corsair-250` and select paint `three_tone`. Start each on stock.

[Process timings](startup.csv) cover adding AppRoot through the first uncovered draw on the club field. They exclude engine startup and the intro. Each warm series alternated baseline and candidate twice after priming the NVIDIA cache, with one extra early Stik baseline. The table reports medians in seconds. Memory columns in the CSV sample Godot counters at the setup draw and exclude intervening peaks.

| Starting aircraft | Baseline | Candidate | Reduction |
| --- | ---: | ---: | ---: |
| Ugly Stik | 6.385 | 5.829 | 8.7% |
| Extra 300 Electric | 6.570 | 6.034 | 8.2% |
| F4U Corsair | 6.019 | 5.908 | 1.8% |

These small samples describe the combined change on this host. They do not isolate the contributions of the loader and collector. The virtual window had no focus and the probe recorded no speculative offers. No flight, export or physical presentation was measured.

Warm Stik setup used about 21 MiB more sampled video memory than the median control. The Extra and Corsair used about 99 and 38 MiB less sampled static memory respectively. The counters include the rest of the scene.

For separate warm captures, set `OPENRC_CLUB_PITS_SEED=ui39-first` and add `--switch-capture`. Compare the two setup PNGs (`000` and `000-settled`) with each baseline for Stik and Extra. Round the projected model rectangle outwards and include another 100 pixels below it. All four pairs had identical RGB values within that area. Full frames differed by up to seven channel levels out of 255. Capture runs are excluded from timings.

For the empty-cache Stik comparison, use the same seed, omit capture and point `XDG_CACHE_HOME` to a different newly created empty directory for every run. Each finished with 45 MiB of cache data. The filesystem cache was uncontrolled. In baseline/candidate then candidate/baseline order, Home was 94 and 69 ms slower with the change. The medians were 24.882 and 24.964 s. There is no demonstrated improvement with an empty driver cache.

All 26 changes across the 17 timed runs drew the selected model or paint. Model identity, bounds and projector presence matched the controls, and shutdown drained preparation and released audio. In separate headless checks, build costs and shadow ownership passed their assertions but intermittently reported two leaked objects at exit. Verbose runs identified an MP3 stream and playback in candidate build costs and baseline shadow ownership. No timed run reported this warning.

## Branded startup

UI-28-R5 / UI-39 measured the animated curtain through handoff on the same Uranio setup. The baseline was `c9c90d201`. The candidate used the startup changes from this follow-up, including only the first three changed hunks in `app/app_root.gd` relative to the baseline. These paths identify the runtime inputs in the isolated checkout before instrumentation.

```sh
sha256sum app/app_root.gd app/render/field.gd app/scenery/{scenery,runway_meadow}.gd \
  app/ui/brand_intro.gd app/ui/shaders/brand_atmosphere.gdshader app/ui/home_preview_stream.gd \
  app/render/landscape_upgrade/airfield_lighting.gd | sha256sum
# e4f973bcb7dbdd6b17ea12850b734e49f5915e86ab0e0e3bb457e5c68234a72b
```

In a disposable imported tree, apply [the trace patch](startup-trace.patch) with `git apply --unidiff-zero`. Launch the normal startup scene with the renderer and display arguments [above](#scope-and-reproduction), Dummy audio, `OPENRC_CLUB_PITS_SEED=start` and an absolute writable JSON path in `STARTOUT`. Each private profile started with preference defaults, day, legacy lighting, stock Ugly Stik, first flight hint seen, updates off and random sky off. The trace forces the window focus probe true so speculative work can run. The timing runs also stamped selected construction steps in AppRoot for attribution. Separate captures read back the branded screen.

Each row of the trace records monotonic microseconds, event, intro clock, target fraction and displayed fraction. Total runs from startup ready to handoff after the fade. Home runs from shell instantiation until the menu is built. Gaps use consecutive `RenderingServer.frame_post_draw` events with nearest-rank p95. The virtual compositor and the probe cannot establish physical presentation latency. The empty-cache trials used distinct fresh `XDG_CACHE_HOME` directories. Filesystem caching was uncontrolled.

| Cache | Run | Total (s) | Home (s) | Draw intervals | Over 100 ms | p95 (ms) | Longest (ms) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Warm | Baseline 1 | 12.970 | 5.758 | 317 | 17 | 113.1 | 1142 |
| Warm | Baseline 2 | 12.846 | 5.720 | 315 | 17 | 114.4 | 1140 |
| Warm | Candidate 1 | 12.566 | 5.362 | 321 | 19 | 107.2 | 675 |
| Warm | Candidate 2 | 12.468 | 5.322 | 321 | 19 | 106.6 | 683 |
| Warm | Baseline 3 | 12.943 | 5.745 | 317 | 17 | 115.5 | 1130 |
| Empty | Baseline 1 | 35.456 | 25.162 | 438 | 26 | 125.9 | 14183 |
| Empty | Candidate | 36.056 | 25.999 | 616 | 20 | 61.3 | 13810 |
| Empty | Baseline 2 | 35.548 | 25.269 | 441 | 25 | 120.6 | 14187 |

The first empty trial preceded development. Warm controls 1 and 2 bracketed an intermediate version that also prefetched the treeline and barrier. That version took 37.542 s with an empty cache and spent 3.706 s getting from landscape start to scenery resolution. The final sequence dropped those early reads and ran empty candidate, warm candidates, empty control, warm control. GPU utilization was 0–3% with 1 MiB in use before the launches.

The largest warm pause shrank by about 40% when the aircraft build and first 3D draw got separate frames. The number of warm gaps above 100 ms increased. All measured draw intervals advanced the intro clock. The first 3D draw still dominated the empty-cache trials. These samples establish neither uninterrupted animation nor a faster first install. The later scene-only offer brought completed background input predictions from two to three in both warm candidate runs. The empty-cache controls reported four completions and the candidate three. These counters include repeated offers and do not measure first-switch latency.

Two ordinary resource reads in flight completed without the two count-zero RefCounted warnings seen on exit with both one and two threaded requests. A separate readback on the intermediate version, with the same presentation code, showed 12,292 pixels changing by at least 12 levels in one RGB channel in the top 350 rows, above the logo and bar, between intro times 6.95 and 8.30 s.
