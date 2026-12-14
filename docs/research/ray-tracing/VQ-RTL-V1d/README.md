# VQ-RTL-V1d · Pilot pass

[Five passes](passes.json) at 1920×1080 with 4× MSAA, 50° fixed camera
and `OPENRC_CLUB_PITS_SEED=VQ-RTL`. Run
[capture_rt_pass.gd](../../../../app/tests/capture_rt_pass.gd) with
`--script`, the recorded arguments after the separator and a fresh
`--out=<directory>/result.json`. Set `OPENRC_RT_PASS` to the recorded
path. Full requires the research surface table. Run
[pass_compare.py](../../../../research/performance/raytracing/realism/pass_compare.py)
with the output directories in order.

The Stik crosses six metres at 30 m/s. Steps represent 30, 60 and 120 Hz
plus a three-metre jump at 10 Hz. The bank varies from −48° to +48°,
against the trees. For each rate the first pose warms up for eight draws.
Compare 48 samples including four starting poses against 25 independently
held positions. Motion is scripted. World time and propeller angle stay fixed.

The pilot crop spans (512,400) through (1408,864) exclusive. For Full,
a post-opaque compute pass queries the current TLAS generation. A 512×128
grid of vertical rays covers 12×3 m, starting 1.25 m above the pass and
ending 1.25 m below. Each word is zero for a miss or one plus the instance
ordinal. Compare the raw grid and PNG separately. The report hashes their
ordered sequences of hexadecimal SHA-256 digests.

- Uranio, noon, level and banking. All 96 pilot crops and hit grids matched
  the held poses byte for byte under Vulkan validation.
- Windows, 16:00, level. All 73 official Off crops matched patched Off.
  Combined changed the image. All 48 comparisons within each run matched,
  including all Full hit grids. Each process printed eight
  OpVectorExtractDynamic notices.

These samples bound visible residuals to the measured crop at display
precision. They do not measure pacing, HDR differences, the raw sun signal,
takeoff, camera switching, world replacement or physics replay.

## Accepted inputs

[Matched tape](physics.json) · [Probe](../../../../research/performance/raytracing/realism/v1_flight_probe.gd)

Uranio ran a two-second airborne Stik flight under synchronization validation, using the same Linux lane editor for Off and Full. Off recorded the post-conditioning input tape. Full admitted that log through the exact replay checks and consumed its inputs at 240 Hz. All 481 samples including tick zero matched byte for byte under the flight log reader's comparison of state, loads, inputs, continuous and discrete values, air, mass and applicable flap data. The two complete output logs include distinct run metadata. The five sampled camera transforms matched and all five rendered images changed.

Use an imported app with the research switches enabled. Set `OPENRC_CLUB_PITS_SEED=VQ-RTL`. Run the probe with 1920×1080 Forward+ Vulkan, dummy audio and the following user arguments. Give each arm a new directory.

```text
--capture --t=0 --aircraft=jensen-das-ugly-stik-60 --physics-backend=gdscript_reference --weather=calm --engine_shadows --time-of-day=12:00 --rt_quality=high --rt=off --out=<control>/result.json
```

Set `OPENRC_RT_TAPE=<control>/flight.orfl` and replace Off with `--rt=full --rt_realism=combined --rt_samples=4 --rt_ambient=3` for the second arm. Launch with the same engine and solver sources. The capture controls step order and draws every four accepted ticks. It does not exercise native physics, input conditioning, real-time pacing or pilot acceptance.

## Continuous frames and camera cut

[Two 121-frame runs](sequence.json) crossed from pilot to chase at tick 240. Uranio matched 481 flight-log samples from Off under Full, all 121 binary camera transforms, fields of view and sampled states, including the first chase draw. The renderer reported 4 sun, 3 ambient and 1 specular sample and 166 lit instances throughout Full. Both runs completed under Vulkan validation. This is a 60 Hz output schedule with readback, not a live pacing measurement. These runs used reference physics.

Use the accepted-input recipe above with `--view=pilot --alt=12`, `OPENRC_RT_SEQUENCE=1` and `OPENRC_RT_CUT=chase` for both runs. Use `--rt=full --rt_realism=balanced` for the second. The probe advances the rig by four accepted ticks per draw. The optional cut selects a different pilot, chase or orbit view at one second. Each file is named by tick. Verify each PNG against the report before encoding frames in numeric order. The frame digest hashes the concatenation of the lowercase PNG hashes without separators. Keep the uncompressed inputs for image metrics and score camera cuts separately from continuous motion.

## Runway and held frames

[Windows takeoff](takeoff.json) used the same full-throttle, hands-off trim as the [roll check](../../../../app/tests/test_takeoff_roll.gd). Use the accepted-input command with `--start=runway --view=chase --time-of-day=08:00` instead of noon. Leave sequence and cut unset. Set up [flight albedo layers](../../../../research/performance/raytracing/realism/README.md#flight-albedo-layers) in both processes. Select `--rt=full --rt_realism=balanced --rt_baked=bc7` only for the replay. The probe holds ticks 240 and 960 for eight extra draws.

Both arms first cleared all three wheel contacts at tick 687 (2.8625 s). The RTX 3090 rendered 241 poses per arm and the reference solver matched all 961 recorded samples. All nine sampled transforms and fields of view matched. Full kept 34 baked and 155 lit instances. Windows printed eight `OpVectorExtractDynamic` diagnostics per arm.

Simulation state stayed fixed through both holds. The images did not repeat exactly. At tick 240, four pixels changed by more than three 8-bit levels in each arm around the aircraft. Three locations coincided. At tick 960 the peak difference was one level in both arms. Do not use the first draw as a repeatability reference. This test freezes a controlled draw loop and does not exercise the pause menu or live pacing.

[Native takeoff on Uranio](native-takeoff.json) used the [qualified Linux editor](../VQ-RTL-H3/README.md#native-chase-replay), 08:00, native physics and combined High at 16/4/1 without baked layers. Off recorded 961 states. Full matched all of them, including the first airborne tick 687. All nine saved camera transforms, fields of view and state byte strings matched. Each Full capture reported 168 lit instances. Both 1080p runs completed with Khronos synchronization validation.

On the eighth held draw at tick 240, four pixels changed by more than three levels in each arm. Off peaked at 71 and Full at 74. At tick 960 both peaked at one level. Treat the first moving frame and a settled capture as separate references.

## Moving image quality

[Reports](motion-quality.json) · [Run the comparison](../../../../research/performance/raytracing/realism/README.md#sequence-quality)

Uranio replayed the same Off log with combined High, balanced and [rotated balanced](../VQ-RTL-L6a/README.md#three-ray-azimuths). The RTX 3060 Ti used the same Vulkan editor at 1080p, native scale and 4× MSAA. Each replay matched 481 reference-physics samples. Repeating the three arms with the extra reporting fields reproduced all 363 PNG hashes, poses and lighting counts. The source digest covers the staged Godot scripts, shaders, scenes, text resources and configuration. It excludes imported caches and binary assets. The launch switch records the request. The shader is identified by the pinned series and editor hash.

| Centre 640×360 at 60 pixels per degree | Original JOD | Rotated JOD | Worst tick in both |
| --- | ---: | ---: | ---: |
| Pilot, ticks 0–236 | 9.941 | 9.971 | 236 |
| Chase, ticks 240–480 | 9.081 | 9.318 | 480 |

ColorVideoVDP 0.5.7 used display RGB at 60 fps, 100 cd/m² white, 0.1 cd/m² black and no reflected light. Higher is closer to High. The metric starts fresh at the camera cut. At tick 236 the distant aircraft spans very few pixels. At 480 the gear and wing edges remain distinct against a grainy field. A small stationary overlay in the upper left lies outside the scoring crop.

Full-frame checks use the largest absolute 8-bit channel difference per pixel. At tick 240 the mean dropped from 1.812 to 1.759 levels, but 34 pixels exceeded 32 levels against 23 previously. The lower centre around the plane had five such pixels in either arm. The upper left including the lake had 19 against 12. The two windows were chosen during review. Keep the rotation experimental. These clips show relative sampling error over two seconds, with no independent photometric target or pilot acceptance.
