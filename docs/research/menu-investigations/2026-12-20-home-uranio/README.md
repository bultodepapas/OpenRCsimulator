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
