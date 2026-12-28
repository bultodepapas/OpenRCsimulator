# Sprint 460 native evaluation and course checks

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

## Check water contact

The native `wake_sample` and the [reference observer](../../app/vehicles/boat/visual.gd) return north and east at the stern, the horizontal forward components, speed, water down, port and starboard wet fractions and a dimensionless entry cue. Empty means no active source. Keep that order when updating the [wake shader](../../app/vehicles/boat/wake.gdshader). The last three channels travel as MultiMesh colour data. A rendered run of `test_boat_activity.gd` also checks the live buffer across replay and slot reuse. Run the same test on Low for the smaller pool.

In the [dynamics test](../../app/tests/test_boat_dynamics.gd), a 2 rad/s pitch adds 0.092 m/s of forward velocity at the shaft. Reducing CG speed by that amount must restore thrust and rudder force. A second test adds the wave particle velocity to a tilted hull and checks that relative inflow is unchanged. See the [water studies](../../docs/research/rc-speedboat/water.md) for scope.

## Rendered inspection

Use [God Test](../../tools/godtest/README.md#sprint-460) for timed runs and the [capture script](capture.gd) for inspection. Both use the [same oval steering law](../performance/godtest/activity_pilot.gd). On an admitted graphics host, use a private imported project with the adjacent research directory. On macOS follow [profile isolation](../../docs/tools/macos-m1.md). Set `OPENRC_BOAT_CAPTURE` to an absolute directory that does not exist yet. Run this example from the source root on a desktop GPU, adding the appropriate renderer and driver for that host.

```sh
OPENRC_BOAT_CAPTURE="$PWD/tmp/oval-images" python3 tools/godot/run_checked.py --timeout 180 -- \
  "$(app/get-godot.sh)" --path app --resolution 1920x1080 --audio-driver Dummy \
  --script "$PWD/research/rc-speedboat/capture.gd" -- --waves
```

Omit `--waves` for calm water. Check all nine JPEGs at rest and at 2 and 5 simulated seconds. Look at the keel waterline, spray origin, wake curvature, visibility of the active gate and onboard camera clipping. The script advances accepted ticks between stills and pauses for readback. Its elapsed time cannot be used to compute FPS.
