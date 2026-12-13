# Render-thread controls and field preparation, 12 December 2026

Godot 4.8-beta2 can start its rendering server on a different thread from the one requested in the project file. On the Linux development VM, `--render-thread separate` left the project setting at 1 while the main thread reported `RenderingServer.is_on_render_thread() == false`. The previous calibration code treated this as Safe. Both calibration and frame-phase instrumentation now read the running server once on the main thread. GOD TEST can select either mode without editing the project or changing native-backend admission inputs. [Multicore plan](../../plans/multicore-performance.md) · [GOD TEST procedure](../../../tools/godtest/PERFORMANCE_TOUR.md)

## Physical GPU check on Primis

CT 405 ran a small 1920×1080 exercise at a 60 FPS cap with the pinned Linux engine, native Wayland, Mesa 25.0.7, OpenGL Compatibility and the Intel UHD 630. Each process loaded the calibration and frame-phase scripts from `39f3b0d32`. The fixture supplied an expected mode independently of the value returned by the engine. Both processes drew 179 frames and exited with code 0.

| Observation | Safe | Separate |
| --- | ---: | ---: |
| Main thread shared the rendering server thread | Yes | No |
| Valid / invalid frame-phase splits | 178 / 0 | 0 / 178 |
| Calibration reads the first timing | Yes | Yes |
| Reads again after 49,999 µs / 50,000 µs | Yes / yes | No / yes |

The experimental warning appeared in Separate. Neither successful engine log contained a script error or object-leak message. The first compositor attempt stopped before Godot started because Xwayland could not open its socket. Native Wayland completed both arms. The owner verified teardown of the compositor and test processes and release of the shared slot. Eight parent-host samples recorded up to 59 °C CPU package temperature and a minimum of 4,191,148 KiB available RAM, just under 4 GiB. The exercise covers mode selection, timing policy and a small scene. Flight pacing, GPU temperature, input latency and physical presentation need their own measurements.

The Linux engine SHA-256 was `34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564`. The Safe and Separate engine logs had SHA-256 `81c94044fe1b683ecc2716861daf79b2f315725a1dc829820352259a21f73ab3` and `05ca8f0c23b89a1ec742926da3ab82fa4874cfafd71fff51cef6b797e1d4f803`, respectively.

## Stock field haze-material search on Megatron

A partial rendered Home → Fly in Separate mode emitted 592 engine warnings from `World.haze_materials` querying shader uniforms. Field instances share shaders. The previous walk repeated negative lookups for every instance and positive lookups for distinct materials using the same shader. The revised walk queries each shader once, returns each matching material in its original order, and discards the lookup table when the walk ends. Subsequent walks see shader edits. [Field walk](../../../app/render/world/world.gd) · [Shader edit regression](../../../app/tests/test_world_flow.gd)

The component comparison used the development VM, the pinned Linux editor, Mesa llvmpipe, Compatibility and Dummy audio. It built the default Club field once from the noon preset with scenery and landscape upgrades enabled and Low scenery quality. In each fresh process, the fixture warmed both routines, then timed ten pairs on that same detached field, alternating which routine ran first. The baseline was the body of `World.haze_materials` at `4e90f07c1`. The candidate is in `a0a1570df`. Every call returned the same five material objects in the same order.

| Engine mode | Baseline median | Candidate median | Pairs faster |
| --- | ---: | ---: | ---: |
| Safe | 13.27 ms | 6.19 ms | 10 / 10 |
| Separate | 25.00 ms | 8.94 ms | 10 / 10 |

The paired traversal times below are in microseconds. Entries at the same position came from the same pair.

| Mode | Baseline | Candidate |
| --- | --- | --- |
| Safe | 20324, 11946, 13298, 16196, 18761, 13518, 13248, 10674, 11600, 10712 | 7654, 8914, 4893, 6734, 7728, 6728, 5647, 5617, 4502, 3761 |
| Separate | 46214, 30624, 45937, 18138, 15292, 15957, 28746, 19876, 30679, 21258 | 13248, 9089, 8799, 7451, 5917, 5090, 11891, 5184, 20236, 9199 |

The elapsed time covers one traversal. The measurements used a shared VM and a software renderer. They do not establish a change in flight FPS or Home → Fly wall time. A packaged comparison should retain other identified waits, including mesh-array readbacks during aircraft and skyline preparation.

## GOD TEST integration

Separate mode exposed synchronous viewport CPU/GPU getters in the GOD TEST driver and the debug bridge. Both explicit trial arms now suppress viewport timing and first-flight automatic calibration. The driver omits the unavailable timing channels. Memory, draw progress, external hardware samplers and the frame watcher's wall intervals remain available. The reducer checks the requested mode, the actual mode and zero viewport polls.

On Megatron, the same frozen application completed `run smoke --phase loading --headless` with explicit Safe and Separate. Both reported the native fixed-wing stage, the requested effective mode, zero viewport polls, valid data and normal process exit. Neither raw frame stream contained any of the four excluded timing columns. The source digest was `ca76a6577c4faf28882415a65dbb5a892fc30955a31c37728cfd8e064e82e637`. The native binary SHA-256 was `d2f5a8d03d7d612cfa3713900cd5c1b7eb158d637ad97c7fbb36faa1d2b1d693`.

Three local software-rendered attempts were ineligible. The original instrumented Separate run exited with code 137 before producing a runtime report. A Safe startup ran with an unrelated cloud-shadow script compile error in its frozen inputs. A Separate startup lost its driver heartbeat on the shared VM. These attempts supply diagnostic evidence only. Safe remains the production default.

A separate flight pilot on Uranio did not reach launch. Another graphics batch started during the guard check. The guard stopped its own test process and released the reservation. No flight, FPS or native-backend result was obtained there. A full-flight comparison still needs a free hardware window, matching source and clean shutdown.

## Scenery clearance on Windows

The Windows workstation ran the checked headless scenery loader test with Godot `4.8.beta2.official.cafc17a19` on an isolated snapshot of `4e90f07c1` with the revised loader, its test and the checked runner. All 67 assertions passed, including the generated stock layout, positive and negative pilot origins, and placements 1 mm either side of the clearance threshold at a distant fractional origin. The runner supplied its own Python interpreter to the generator. The previous run passed the other 66 assertions but resolved `python3` to the Windows Store alias. [Loader regression and generator check](../../../app/tests/test_scenery_loader.gd)

Test queue job `T-bf6724fa61d94365834d155f08b17d2f` completed with confirmed teardown. The check exited 0 with zero engine warnings or errors. Asset import reported eight nonfatal OBJ warnings. The scoped source SHA-256 was `22e09c9146bea4415c0281c1cd9f772d0a1461bc57fea37a0ccd691df41b6890` and the check log SHA-256 was `6c97696ef23bcd6a47e5a0120d95c1ed96bf149353a90e3a5ec83644c1590846`. This run establishes loader behavior on Windows. Flight pacing on the RTX 3090 remains unmeasured on this candidate.

## First-use Ugly Stik covering

On Megatron, the first call to `Finish.normal_map()` took 143.662 ms in Safe and 178.692 ms in Separate. Loading the precomputed image took 8.510 ms and 4.606 ms respectively. These four samples time texture preparation up to the return of the cached ImageTexture. A subsequent readback in each process returned the same SHA-256 over RGB8 base pixels and ten mip levels, `9fb83848cee8a877ac9a71afacfa887658d126c7a9ca89b7e7f7a9dc5be16b22`.

The table records the first complete `ugly_stik_model.gd` `build()` call in milliseconds. For each pair, each arm ran in its own process with an independent user directory and the same previously imported resources. A/A lists times in execution order. A/B lists original then baked. Execution order alternated AB, BA, AB, BA, AB within each mode, and the order of the A/A and A/B experiments also alternated. The harness required `model.controls.ok` before freeing the root. Readback, teardown and engine startup were outside the timed interval.

| Pair | Safe A/A | Safe A/B | Separate A/A | Separate A/B |
| --- | --- | --- | --- | --- |
| 1 | 1884.43 / 1827.22 | 1916.30 / 1660.38 | 1694.47 / 1528.90 | 1482.19 / 1255.97 |
| 2 | 1750.89 / 1735.26 | 1831.61 / 1639.80 | 1696.31 / 1902.82 | 2037.75 / 1497.99 |
| 3 | 1806.62 / 1678.99 | 1851.04 / 1638.34 | 1889.35 / 1701.90 | 1979.28 / 1692.26 |
| 4 | 1879.38 / 1773.41 | 1675.62 / 1625.87 | 2176.66 / 2091.45 | 1825.58 / 1433.62 |
| 5 | 1911.85 / 2094.37 | 1867.64 / 1739.91 | 1320.78 / 1393.77 | 1520.84 / 1238.51 |

Safe's A/B medians were 1851.04 and 1639.80 ms. The median of the five within-pair savings was 10.47% against 5.64% median absolute A/A variation. Separate's medians were 1825.58 and 1433.62 ms, with 18.56% median paired savings against 9.77% A/A variation. Percentages use the first control time in A/A and the original time in A/B as denominator. Every candidate build beat its own paired original. In Safe the difference between the paired saving and measured A/A variation was 4.83 percentage points. The production decision used the plan’s named first-use hitch criterion. A complete packaged transition still needs measurement.

Inputs were the stock builder at `4aea8e32d`, official Godot `4.8.beta2.official.cafc17a19`, Linux x86-64 Xvfb/OpenGL Compatibility using llvmpipe, and the same asset caches. The candidate replaced only first-use generation with the 147,025-byte compressed Image (SHA-256 `c793b3784e875fef2ad708234dd6e417d7d3f25a3f73389d266c7cc0aabbb7c6`) and retained the original recipe. This workload measures model construction with warm filesystem caches. Packaged Home-to-Fly latency and flight frame pacing require separate runs. [Generator, asset and model identities](../../../assets/aircraft/ugly-stik-60/README.md#generated-covering-normals-dt-11a)

Two successive rebuilds of the checked-in resource produced exactly the same compressed file. The Linux checked runner passed the film and propeller pixel checks, all 29 electric-overlay checks, 350 package-proof checks, the Workshop descriptor suite, the stock FPV clearance suite and 110 custom-paint checks across both Stiks. The existing kit archives retain their original template identities. The runtime verifies their exact reviewed pair with the new model and adapter identities. The saved Workshop variant contract continues to require its original model hash.

The Linux preset also produced a PCK with the native manifest prepared against the candidate. The checked export reported one metadata warning and zero errors (log SHA-256 `21112c150b94d441fdb56b7c558ecb29ebdd9fbb823e432adfe94dd7afcdc2f5`). The pinned editor opened that PCK from an empty project and passed the pixel, mip and material check with zero warnings or errors (log SHA-256 `bcb05f7a10016ecaf07cec14c8cef125609108ff0b8ac0212aae591ec5f5584e`). All 12 stock and 13 electric dependency proofs matched their manifests. The pack contained the matching Workshop and customization records for both models. This tests package contents and resource loading. The standalone Linux executable and its frame times have separate gates.

On Windows the queue ran the same finish helper, recipe inputs and asset in an isolated headless fixture using the same official engine build. Every RGB8 and mip byte matched the Linux digest. Import and check both exited successfully with zero warnings or errors. The source snapshot was `c2d85a731e2096f68d888f3732d3fabc3f778734eee25ce85d0f59908e7d27b9`, job `T-7898c76dbe3448bbaac0ee630dbe1a81`, attempt `A-e3cf9635eb844bf183819f6bb25ebb06`. The retained engine log SHA-256 is `e65812b19836e8fc41f4f554baf73262794ac6eac72e21ca81db16712eba9143`. The queue confirmed teardown. Windows frame timing was outside this check.
