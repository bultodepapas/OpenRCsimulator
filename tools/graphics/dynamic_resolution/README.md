# Experimental flight dynamic resolution

This guide owns the experimental completed-GPU-frame engine and its probes.
Stock Compatibility has a separate eligible cadence-based controller; use the
[flight contract](../../../docs/plans/dynamic-resolution.md) for that route,
Settings behavior and remaining qualification. These probes do not certify it.

Apply [the completed-frame patch](completed_viewport_gpu.patch) to a fresh Godot
source tree at `cafc17a192acf67903910a68aeb3c076c0907a4b`. Verify the source
archive using the checksum in the [engine intake guide](../metalfx/README.md).
Build a separate editor on the target OS using the project's pinned SCons.
On Windows use `platform=windows arch=x86_64 target=editor`. On Apple Silicon
use `platform=macos arch=arm64 target=editor`. Build a matching custom export
template before testing a package. Keep Godot's license and third-party notices.
Use the [native kernel qualification procedure](../../../research/native-kernel/README.md#normal-flight-backend-selection)
with the experimental binary before collecting flight performance. Check which
physics backend the application actually selected.

The patch publishes a completed viewport draw with the configuration generation,
internal and target texture sizes, recording time and GPU duration. The duration
covers the viewport draw up to its render target. Screen presentation and other
viewports have their own costs. The patch exposes Vulkan and Metal 3 timestamps
only when the device supplies the required counters. This GPU-completion route
keeps fixed resolution on OpenGL Compatibility and legacy Metal. The macOS test requires the Metal 3 driver,
counter support and a verified GPU receipt for the actual driver.
The Linux completed-frame candidate uses Mobile/Vulkan. Keep Compatibility's
fixed/cadence comparisons separate; the completed-frame source is unavailable there.

Start the patched editor binary in game mode with a fresh test profile. Settings
→ Display shows the default chosen from the actual renderer and detected GPU.
To configure a manual run, select Native reconstruction, a ceiling above 75%
and a Dynamic resolution target. Keep the settings and start a flight. The
75% minimum is an experiment threshold. Measure pilot readability before
qualifying a floor for a device and display.

The reconstruction diagnostic reports the controller's state, reason, target
and configured scalar. A completed frame in a new generation confirms a step.
Check the recorded backend and pixel extents while testing. Follow the
[platform matrix](../../../docs/plans/dynamic-resolution.md#native-platform-trials)
for native, best fixed and adaptive runs, including pause, fullscreen, focus
loss, Keep/Revert and a switch back to Off.

Before running the flight, run the [rendered producer probe](../../../app/tests/probe_completed_gpu_frame.gd)
with the patched editor, a visible 1920×1080 window or the native Retina target,
and the experiment flag. It validates fresh completed frames across a full-size
draw, an 85% draw and restoration. Use the checked runner on an admitted target.

## Windows RTX 3090 experiment

For an experimental binary on the enrolled Windows host, [windows_probe.py](windows_probe.py)
uses the documented manual desktop reservation and tracks the owned process tree.
It records the experimental binary, patch and probe source hashes, logs and
teardown in the selected output directory. Run with a fresh output path. The
probe executes in a visible window.

The Windows lab build used the patched source and SCons 4.10.1 with
`platform=windows use_mingw=yes target=template_debug arch=x86_64 d3d12=no
opengl3=yes vulkan=yes accesskit=no optimize=none debug_symbols=no
disable_path_overrides=no`.
Use its `.console.exe` wrapper with the adjacent game executable for the probe.

1. Run the producer probe at 1080p and then 4K. Require a new completed
   generation for each actual size and restoration.
2. Use `--stress --fps 120 --fixed 100` to set the workload at 1080p, 1440p and
   4K. Keep the same shader iteration count when measuring the pixel-cost
   difference across those outputs. Select a separate iteration count at a
   given output if needed to put the fixed GPU time just above 8.33 ms.
3. With resolution, workload and target held constant, compare `--fixed 100`,
   `--fixed 85` and `--fixed 0` (adaptive). Record median and tail frame times,
   late callbacks, time at each observed 3D size and the first frames after
   each transition. The high-load and light phases default to 18 s and 16 s.
   Use `--heavy-seconds 40 --recovery-seconds 26` to screen for scale changes
   during a longer constant workload and to allow two recovery steps. Repeat
   decisive cases in reverse order. Reject a case when another task uses the
   host or the probe window loses focus.
4. Use 60 FPS as a control on a workload with spare capacity. The fixed ceiling
   should hold. A useful 120 FPS result reduces missed frames during the
   heavy phase and returns to the ceiling during recovery. Compare the motion
   and legibility in the real flight before recommending a floor.

The stress probe measures a shader workload and shows the actual 3D size and
GPU time in its window. Use the same engine and flight configuration for each
flight comparison. Check the selected physics backend when collecting flight
evidence.

In each phase of [the stress probe](../../../app/tests/probe_flight_resolution_stress.gd),
`longest_late_run` counts consecutive callback intervals above 105% of budget.
`excess_ms` sums positive overruns above 100% and `worst_ms` includes stalls.
`feedback_age_ms` covers unique completions from recording to observation.
Read `transitions` as decision snapshots and actual size changes. Repeated
holding decisions do not imply a resize.

`pressure_crossings_s` records the first time the probe sees 250 or 500 ms
of consecutive high GPU load paired with submission intervals. Time starts
at the phase boundary. Gaps break the streak and a request or generation
change ends the comparison. These diagnostic thresholds never change scale
and ignore the controller's dwell. An absent key means no crossing was seen.
Compare actual late callbacks with fixed controls before testing faster
switching. These counts do not measure displayed frames.
