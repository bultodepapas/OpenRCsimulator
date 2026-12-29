# Club boat native evaluation and course checks

[Controls and implementation limits](../../docs/plans/rc-speedboat.md) · [Reference studies](../../docs/research/rc-speedboat/README.md) · [Blender generator](../../tools/boat/README.md)

The [single translation unit](boat.cpp) implements column loads, the planar bank slide and the accepted stern observation for the wake. It uses the existing OpenRC godot-cpp dependency. The reference owns the water plane, motor, rudder, contact detection, impulse and validation. The [impact law](../../app/physics/boat/impact.gd) also provides the fallback slide. Godot handles scene objects and drawing. This is a development extension. Keep generated host binaries out of Git.

## Build and select

On an admitted build host with the [ground extension dependencies](../rc-monster-truck/native/README.md) already built, run the following from the root. Use Python 3 and a C++17 compiler. Supply `--bindings PATH` to select another matching prepared godot-cpp checkout with generated headers and a release archive.

```sh
python3 research/rc-speedboat/build.py
```

The [builder](build.py) places a library, descriptor, dependency notice and source hashes under `app/native/boat/`. Rebuild after changing the model, impact law, data, C++ or builder. The [session](../../app/sim/boat/session.gd) checks local files before selecting the extension. A missing or mismatched receipt, an export or `OPENRC_BOAT_REFERENCE=1` selects the reference. Inspect `session.sim.model.identity.hull` for the active path. Set `OPENRC_BOAT_EFFECTS=0` to omit wake and spray generation. On macOS, if the compiler cannot locate `cstddef`, set `SDKROOT="$(xcrun --show-sdk-path)"` and `CPLUS_INCLUDE_PATH="$SDKROOT/usr/include/c++/v1"` in the build shell and export both. Verify the installed backend on each host. Do not use this receipt for release qualification.

## Exercise

Use the [checked runner](../../docs/tools/shared.md#one-godot-script) for [dynamics](../../app/tests/test_boat_dynamics.gd) and [activity](../../app/tests/test_boat_activity.gd). Check the printed backend because two reference copies can also agree. The [scripted oval](oval.gd) follows a tangent and lateral error at 88% transmitter input. It measures simulated time from the flying start to the third finish. It cannot establish frame rate or pilot acceptance.

```sh
python3 tools/godot/run_checked.py --timeout 90 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --script "$PWD/research/rc-speedboat/oval.gd"
python3 tools/godot/run_checked.py --timeout 90 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --script "$PWD/research/rc-speedboat/oval.gd" -- --waves
```

For Manta, pass `-- --electric` or `-- --nitro` to the oval or capture script. Combine either with `--waves`. The oval driver also accepts `--endurance` for 30 laps. Allow a longer timeout for this run. Supply choices follow the order in Home.

| Oval arguments after `--` | Starting supply | Expected result |
| --- | --- | --- |
| `--electric --endurance` | 5,000 mAh | Finish |
| `--electric --endurance --supply=1` | 3,500 mAh | Finish |
| `--nitro --endurance` | 300 mL | Finish |
| `--nitro --endurance --supply=1` | 150 mL | Finish |
| `--nitro --endurance --supply=2 --expect-empty` | 75 mL | Run dry after at least one lap, disarm and leave the leaderboard unchanged |

Check [the drives](../../app/tests/test_manta_drive.gd) for electrical balance, clutch work and time-step refinement. Check [the activity](../../app/tests/test_manta_activity.gd) for replay, retrieval, backend agreement, loss of power, the outboard and bow contacts. [Home](../../app/tests/test_boat_home.gd) checks the bench, energy selection and the return path.

## Open-water handling

Run [handling.gd](handling.gd) with the two checked commands above by replacing `oval.gd` with `handling.gd`. Repeat with `OPENRC_BOAT_REFERENCE=1` and confirm the hull in each `HANDLING` line. Compare runs by water condition, test and time. See the [audit](../../docs/research/rc-speedboat/audit.md#open-water-control-review-and-manta-720-study) for the initial conditions and interpretation.

- `TRACE` prints a JSON array every 12 ticks. Fields are case, seconds relative to the manoeuvre, north and east in metres, speed in m/s, heading change from east, pitch and roll in degrees, throttle, helm, normalised servo and accumulated horizontal travel in metres since entry.
- `CARD` prints JSON at two and three seconds. A time or distance of −1 means the threshold was never reached during that interval. The reversal clock starts at the direction change.
- `keys*` uses the activity's keyboard rates. `quick_return` doubles only the key release rate. `trim` commands 2% right throughout. `balanced` cancels shaft reaction and angular momentum inside the driver. These last three are diagnostic runs. They do not change player settings.

For the static Manta study, run `python3 research/rc-speedboat/manta_float.py /path/to/Manta720.glb` with NumPy and SciPy on the [unaltered boat export](../../tools/boat/README.md#manta-720-design-study). CSV heights are relative to the water, positive upwards. Shaft depth is positive downwards. A negative bridge gap flags a limitation of the two-float displacement estimate.

## Check water contact

For Sprint the native `wake_sample` and the [reference observer](../../app/vehicles/boat/visual.gd) return north and east at the stern, the horizontal forward components, speed, water down, port and starboard wet fractions and a dimensionless entry cue. Empty means no active source. Keep that order when updating the [wake shader](../../app/vehicles/boat/wake.gdshader). The last three channels travel as MultiMesh colour data. A rendered run of `test_boat_activity.gd` also checks the live buffer across replay and slot reuse. Run the same test on Low for the smaller pool.

Manta shares the native hull integrator but uses its own stern offsets in the reference observer. The wake stores the steering angle at emission in the colour alpha channel. Each sponson can lose contact independently.

In the [dynamics test](../../app/tests/test_boat_dynamics.gd), a 2 rad/s pitch adds 0.092 m/s of forward velocity at the shaft. Reducing CG speed by that amount must restore thrust and rudder force. A second test adds the wave particle velocity to a tilted hull and checks that relative inflow is unchanged. See the [water studies](../../docs/research/rc-speedboat/water.md) for scope.

## Rendered inspection

Use [God Test](../../tools/godtest/README.md#sprint-460) for timed runs and the [capture script](capture.gd) for inspection. Both use the [same oval steering law](../performance/godtest/activity_pilot.gd). On an admitted graphics host, use a private imported project with the adjacent research directory. On macOS follow [profile isolation](../../docs/tools/macos-m1.md). Set `OPENRC_BOAT_CAPTURE` to an absolute directory that does not exist yet. Run this example from the source root on a desktop GPU, adding the appropriate renderer and driver for that host.

```sh
OPENRC_BOAT_CAPTURE="$PWD/tmp/oval-images" python3 tools/godot/run_checked.py --timeout 180 -- \
  "$(app/get-godot.sh)" --path app --resolution 1920x1080 --audio-driver Dummy \
  --script "$PWD/research/rc-speedboat/capture.gd" -- --waves
```

Omit `--waves` for calm water. Check all nine JPEGs at rest and at 2 and 5 simulated seconds. Look at the keel waterline, spray origin, wake curvature, visibility of the active gate and onboard camera clipping. The script advances accepted ticks between stills and pauses for readback. Its elapsed time cannot be used to compute FPS.
