# Blind Club approach review

This exercise asks a pilot to identify the runway end, aircraft heading and first visible landing-light footprint from a fixed pilot station. Collect responses before consulting the scoring key. The renderer produces the clips. A pilot must supply the recognition judgments.

## Capture and playback

The capture fixture builds the complete default Club and checks for both shelters’ four work lights and the imported hedge. It attaches the fitted lighting installation to the Ugly Stik, selects ALL, and follows the aircraft from the field’s pilot station at its standard field of view. The offline camera points at the aircraft center. Ground and sky illumination, exposure, the local aircraft lights and the field allocator use their ordinary rendering owners. [Capture fixture](../../../../research/performance/scene_lighting_approach.gd)

The aircraft follows a prescribed, wings-level 4° descent along the centerline at 12 m/s. It starts 40 m short of the threshold and finishes 8 m inside it. Each clip has 97 frames, sampled from 0 through 4 s at 24 Hz. Field lighting starts on, switches off on frame 32 and returns on frame 64. The first and final conditions are matched across the original allocator and Managed levels 1 and 5. The capture samples blue hour and dark night at both runway ends. Aircraft lighting quality is High. Clouds and the field consume the prescribed presentation clock. Node-driven animation is frozen. The first series uses a single view and ordinary flashes. The second repeats the same matrix with reduced flashes and the flight camera’s actual magnifier enabled together. It checks that the magnifier camera is current in the aircraft’s world and reads its own viewport. Neither series runs flight dynamics.

Use the supplied review page to watch the numbered clips at the same display brightness, room light and viewing distance. Record end and heading, time of the first confident orientation call, time of the first visible illuminated patch on the ground, and any lost cue. Enter “unseen” for a cue that never resolves. Record the display, playback format, number of viewings and any slowdown. The paper score uses video timestamps. This exercise cannot measure live controller response or establish sustained renderer frame times.

For reproduction, use the recorded source commit, engine and script hashes in the capture receipt. Import the complete project and its authored aircraft geometry. Run one fresh process per arm from an admitted rendering session with the environment below. Use a new output directory for each arm.

```sh
PILOT_OUTPUT=/absolute/new-directory PILOT_END=west PILOT_HOUR=blue_hour \
OPENRC_SCENERY_QUALITY=high OPENRC_SCENERY_AUDIO=off OPENRC_SCENERY_BIRDS=off \
OPENRC_LANDSCAPE_UPGRADE=1 \
"$GODOT" --path app --audio-driver Dummy --rendering-method mobile --rendering-driver metal \
  --windowed --resolution 2560x1600 --script "$PWD/research/performance/scene_lighting_approach.gd" \
  -- --managed-scene-lights --scene-lights=1
```

Set `PILOT_END` to `west` or `east`, and `PILOT_HOUR` to `blue_hour` or `night_dark`. For the second series, set `PILOT_AIDS=reduced_inset` in the same command. Launch each case in a new process to reset the exposure and the view history. For the original allocator, omit the two user arguments after `--`. For Managed Maximum, replace `1` with `5`. The checked runner requires the `PILOT_CAPTURE_OK` marker and a clean exit.

The lossless RGB review movies use H.264 RGB at CRF 0. Encoding and decoding must preserve the SHA-256 digest of the ordered RGB24 frame bytes. The alternate browser movies use H.264 4:2:0 at CRF 12. Mark this alternate in the response sheet if used. Three lossless stills per clip support displays unable to play either stream. Still-only responses can establish identification at the sampled stations and cannot establish a timed recognition result.
