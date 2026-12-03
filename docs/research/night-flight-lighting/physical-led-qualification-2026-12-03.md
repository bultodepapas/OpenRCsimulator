# FW-RGB-17 built-in aircraft lighting, 2026-12-03

The integration combines [PR #35](https://github.com/bultodepapas/OpenRCsimulator/pull/35) with main at `45ed897d5`. The [twenty investigations](physical-led-research-2026-11-30.md) and [implementation sequence](../../plans/night-flight-lighting.md#research-informed-follow-up-work) cover the remaining authoring and acceptance work. The following measurements use the pinned engine `4.8.beta2.official.cafc17a19`.

## Flight inspection

![Afternoon and night views of the same aircraft during a close pass and from the pilot station](flight-comparison-2026-12-03.jpg)

Left to right are afternoon and night. The top row follows the aircraft. The bottom row includes the ground pilot's magnifier. Each original is a 1920×1080 Windows Forward+/Vulkan frame on an RTX 3090. The red-and-white Stik markings are legible in the afternoon. At night the wing cues and tail lamp remain distinct in the close pass. The aircraft occupies only a few pixels in the unaided pilot view. The inset shows more of the airframe. Blind pilot recognition remains an open acceptance test.

Reproduce with the [flight director](../../../tools/trailer/README.md#real-time-lighting-measurements) at 1920×1080, 60 fixed capture frames per second, normal flight, Jensen Ugly Stik .60, Festival, Standard, clear Club field, frozen time of day, no companions. Run each combination of `--shot=lighting-pass` or `lighting-pilot` and `--time_of_day=afternoon` or `night`, with `--time=`, `--time_scale=0`, `--seconds=1` and `--sample-every=15`. Each take ends at tick 247. The composite uses frame 30, tick 131. The world exposure was 0.62101 in the afternoon, 19424.23 at night in the close pass and 35113.47 at night at the pilot station. The normal flight log selected native stage v2, binary SHA-256 `cb9784a69d6694150f69ba4f0faa1d599f442932b97dede8f7ac6ecde154ade5`. The customization registry SHA-256 was `28ee3f7794ac515fc1003b5696001f99ee612cce26ff2d20e5696c0840715300`.

## Geometry and receiver controls

The Windows Mobile/Vulkan director also completed the continuous 12-second night capture, writing all 720 consecutive 1920×1080 images and reaching tick 2887. The checked process exited with zero engine warnings or errors. This reruns the readback and teardown case that had failed on beta1. Frame export time does not measure interactive frame rate.

- The catalog attachment fixture exercised ten fixed-wing families and 100 physical nodes. It counted 71,850 mesh vertices and passed 262 checks. The upper, lower and close studio views covered all ten families. The narrow-ledge and hinged-tip controls catch backing overhang and a run that crosses onto another moving mesh. The fitter tests discrete samples. Gaps between them and disconnected parts of a single mesh need further qualification.
- For an 800 mm straight tape with 33 input stations and 25 packages, PR #35 used 13,644 unindexed vertices. The integrated version used 3,210 vertices and 12,144 indices, with the same two surfaces. A component timing test built and freed 33 strips per version, discarded the first, and measured construction with the engine microsecond clock. Median construction fell from 10.15 to 2.77 ms and the 31st ordered sample from 14.78 to 2.87 ms on the Windows development host. The component timing includes native mesh publication, excludes flight rendering and is sensitive to other host activity.
- The [receiver fixture](../../../app/tests/test_lighting_spill_receivers.gd) uses an opaque 8 mm barrier and two matched blue receiver samples. The table gives representative linear-blue increments above OFF. Disabling shadows keeps the same granted emitter and camera pose. High must preserve exposed illumination within 10% and reduce blocked light to at most 5% on the shadow-capable paths.

| Device and renderer | Fixture pixels | High exposed | High blocked | Shadowless control, blocked |
| --- | ---: | ---: | ---: | ---: |
| RTX 3090, Forward+/Vulkan | 1920×1080 | 0.09769 | 0 | 0.09769 |
| RTX 3090, Mobile/Vulkan | 1920×1080 | 0.09750 | 0 | 0.09750 |
| RTX 3090, Compatibility/OpenGL | 1920×1080 | 0.09742 | 0.09742 | 0.09742 |
| Apple M1, Mobile/Metal | 1920×1080 | 0.09747 | 0 | 0.09747 |
| Apple M1, Mobile/Metal | 2560×1600 | 0.09737 | 0 | 0.09737 |

Forcing native shadows on Compatibility raised exposed blue to 0.16155 on the RTX. The shipping policy keeps its shadowless pass. The [pinned GLES shader](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/shaders/scene.glsl#L3280-L3282) documents the separate additive pass. The M1 control at the panel resolution changed only the scratch fixture sizes and labels. These are offscreen fixture pixels. The Metal drawable and whole-flight frame times require separate measurement.

The legacy wing pixel fixture now compares emission on and off with identical physical hardware. This exposed real upper-side leakage on the Avanti and Turbo Lumber at 600 m. Applying the installed-side gate to lenses and halo made all 123 checks pass on Windows Compatibility, including underside visibility, zoom sizing and foreground occlusion. The Timber paint regression admits the two reviewed historical identities only against the exact current adapter. All 137 Timber checks and 300 crash-integration checks passed.

A later orthographic check moved a grazing-angle strip across the view without changing the incidence angle. Both stock and RGB emitters disappeared on one side when their shaders used perspective rays for this projection. The corrected shaders use parallel view rays for orthographic cameras. All 13 path checks passed on each of Windows Forward+, Mobile and Compatibility. The four perspective flight images above were captured at `ccd2d01b7`.

Apple M1 Mobile/Metal also passed all 13 path checks. On the full stock aircraft suite, 18 Great Planes Extra assertions initially failed. Capturing the same pose twice with zero emission reproduced all 18 failures. Neutralizing only the 17 painted surfaces stabilized the samples. The stock Extra finish now evaluates the derivative-based antialiasing for each material part before choosing a face pattern. The corrected paint retained its stars, bands and UVs. At 4× MSAA all three sampled emission-off pairs matched byte for byte, both above-wing views matched with emission toggled, and the below-wing view gained 41 pixels along the projected strips with zero darkened pixels. The full unmodified stock suite passed all 123 checks on the M1. The stock model, preview and FPV nose records pin the revised finish through the model manifest. Saved Workshop builds with older model pins retain their existing stale-source checks.

The final orthographic correction reproduced all 20 perspective flight samples byte for byte on Windows. A separate High flight with three requested companions stopped at production admission. Main `45ed897d5` already disagreed with the AI profile on three behavior sources and the solver digest. The [companion qualification procedure](../../../tools/companions/README.md) owns renewal. The maximum-roster flight remains open until those sources pass its comparison.
