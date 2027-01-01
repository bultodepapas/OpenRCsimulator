# RCV-33 · Changes after the three audits

1 January 2027 · Working tree following the [engineering](engineering.md), [player](player.md) and [release](release.md) reviews of `1f6383d4c`. The independent reports describe the earlier build. This follow-up records the implementation and its checks.

## Changes in Drive

- **Tracks and HD turf** now receive mud from the amount actually wiped off per swept area. A change of ground material splits the last interval at its midpoint. Opposite stationary spins lay blades in opposite directions. Steering during activation preserves the tire width. The Sendero check measures 48 mm at neutral and lock.
- **History** retains up to 1,024 sections per layer. The moving map keeps more of the path behind the car. The oldest 64 sections progressively fade before individual replacement. The lower road and bridge remain separate. Enabled Drive sessions prepare the main map under the loading cover. The bridge still allocates on demand.
- **Spray** uses accepted 240 Hz wheel positions, velocity in all three axes, signed rim speed and the current gravity. Even a single tick of water can trigger spray and entry sound. A clod crosses the local bank tangent before retirement. Stains still require a plausible ground height and a dry, unambiguous road layer. The finite pool can replace drops during intense bursts.
- **Deposits** soften as a water film develops. Tread washes fastest and sheltered suspension pockets retain mud longest. A bare frame intercepts less spray than a shell. Each Névé belt shares mobile deposits while its two suspension pockets remain independent. Garage experiments refresh mass, gravity and the vehicle datum.
- **Settings and saves** show the active dirt level beside Clean vehicle, with a reason for a reduced level. The [Drive guide](../../../../research/rc-monster-truck/README.md#drive-and-experiment) explains the provisional renderer limits and recovery of older saves. Replacing an incompatible save retains its bytes in a sibling backup. The original setup and build are still required for restore.

## Verification

Pinned Godot 4.8 beta 2 on Linux x86-64. The rendered fixtures used Mesa llvmpipe. These are functional checks with synthetic inputs except where the course is identified.

| Check | Result |
| --- | --- |
| [Drive activity](../../../../app/tests/test_rcv_effects_activity.gd) | 32 checks passed, including a half-gravity experiment and identical vehicle and damage bytes for 360 paired ticks with effects enabled and disabled. |
| [Spray](../../../../app/tests/test_rcv_wheel_spray.gd) and [existing wet effects](../../../../app/tests/test_rcv_wet_effects.gd) | 55 and 95 checks passed. The missed landing at 30 Hz now occurs exactly once at the same location as at 60 and 120 Hz. A lateral throw hits a rising bank within 0.1 mm of the test plane. |
| [Tracks and turf](../../../../app/tests/test_rcv_surface_tracks.gd) | Passed at 256×144 on Compatibility, Mobile and Forward+. Image samples verify the ground, a bent and stained near-grass blade and a clean adjacent blade. Imported clumps and meadow materials share the map. The aircraft-only interactive grass remains separate. |
| [Four rigs](../../../../app/tests/test_rcv_surface_interaction.gd) | Passed headless and at 576×324 on Compatibility. The fixture explicitly requests High to exercise the full coating. Each rig retained visible residue after 0.25 s at 72% immersion. Cleaning recovered the original image. |
| [Club lake](../../../../research/rc-monster-truck/shore_transfer.gd) | Half throttle on the actual shallow-shore route with the reference observer. After 600 ticks the front-left tread held 0.177 of estimated capacity, down from 0.626 at peak. Peak immersion reached 93%. |
| [Mud transport](../../../../app/tests/test_rcv_surface_transport.gd) | A standalone C++ trace, the reference and an isolated Linux GDExtension agreed within 1e-12 over 960 steps with 44 values per step. The [installed check](../../../../tools/ci/check_rcv_native.py) now requires 960 native calls. Its 11 Python orchestration tests passed. |
| [Save and activity audit](../../../../app/tests/test_rcv_activity_audit.gd) and [Névé terrain](../../../../app/tests/test_rcv_neve_terrain.gd) | 54 and 52 checks passed. Save tests cover incompatible bytes, later saves, filename collisions and failed replacement. |

## Physical terrain and remaining gates

The [soil tray](../../../../research/rc-monster-truck/soil/README.md) now accepts up to four separated wheel patches in one transaction. In a prescribed 6 mm intrusion test, the rear left wheel reached an earlier front rut and returned 10.77 N while the corresponding front wheel on the new path returned 15.34 N. Reversing wheel enumeration preserved the tray. A bad fourth input left soil and outputs untouched. C++ and the reference agreed byte for byte on 48 single-patch steps, 20 four-wheel steps and both 2,048-cell trays. The separate frozen-rut Bisonte re-entry check also passed.

**Drive still uses visual ruts.** The bench uses estimated parameters. Moving soil still needs measured tire and soil data, a simultaneous chassis solve, rollback and replay in the kernel, and matching rendered geometry. See [phases 6 and 7](../../../plans/rc-surface-interaction/README.md#phase-6--calibrate-the-physical-soil-in-isolation). Adhesion uses approximate capture regions and water exposure.

The installed Linux receipt describes solver v8 while the source requires v9. Normal app checks used the reference backend. The isolated extension check bypassed installation to exercise the updated code. No packaged native build, full suite, sustained 1080p hardware profile or player acceptance test was completed. The renderer limits are estimates. They do not detect a shader compilation or allocation failure at runtime.
