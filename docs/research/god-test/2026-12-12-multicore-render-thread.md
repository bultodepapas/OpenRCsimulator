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
