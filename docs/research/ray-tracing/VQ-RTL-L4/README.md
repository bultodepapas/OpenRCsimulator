# VQ-RTL-L4 · Off-screen aircraft on the lake

13 December 2026 · [Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Reproduction](../../../../research/performance/raytracing/realism/README.md#lake-reflections)

The camera and Ugly Stik are both 4 m above the mean water level, 9 m apart. The camera faces the mirrored aircraft centre, 41.6° below horizontal with a 50° vertical field of view. Only the reflection is in frame. These are unscaled OpenRC PNG crops from (780, 420), 360×240 pixels.

| Probe | Active planar | One traced ray |
| --- | --- | --- |
| ![Probe](probe-air.png) | ![Planar](plane-air.png) | ![Traced](target-air.png) |
| [Short ray](short-air.png) | [Nearest hit class](class-air.png) | [Banked aircraft](knife-air.png) |

## Club lake

[Uranio receipts](lake.json) cover the 08:00 scripted pose at 1.5 s, 1920×1080, Vulkan Forward+, 4× MSAA, RTX 3060 Ti, 620.70.10. Godot 4.8-beta2 through 0018, A4, copy dependency, L3a and L4, without H2b/H3. Khronos synchronization validation reported no errors.

At 100 m the aircraft changed 4,468 pixels by more than three RGB8 levels versus the 2.5 m control. This set matched the red diagnostic mask exactly, using red more than 70 levels above both other channels. The banked pose produced 4,732 red pixels. The first and last level captures were byte-identical. These are synthetic views. The probe excludes the moving model. Active planar rendered at 960×540. The traced image shows a sharper but dark silhouette and misses the wing markings visible in planar. Keep the existing reflection options.

In the overhead view the lake mostly reflected sky. Switching between 2.5 and 100 m changed only 22 pixels above the same threshold, all near the distant aircraft outside the lake. Combining the lake bit with active planar left the water unchanged. These controls changed regular reflection settings elsewhere in the scene. The matching comparison with regular specular enabled, flags 200 versus 32968, changed 13,983 pixels.

## Aircraft covering

![Textured traced Stik](covering.png)

The [six-arm follow-up](covering.json) adds H2b, H3, S1 and clamp sampling to 0018 on Uranio. With attributes alone the image matched the earlier silhouette byte for byte. Sampling the Stik covering changed 3,728 pixels above the same threshold, all inside the earlier solid mask. The wing markings are now visible. The first eligible texture and the clamped selection happened to give identical images here. All three level images with texture matched exactly. All textured poses reported 34 textured instances, including the bank and the separate underside view. The same synchronization checks passed.

This is a single resident texture. Selection follows publication order within the eligible set and another model could win the slot. This test does not establish independent clamp behaviour at an out-of-bounds UV or full material coverage.

## Isolated receiver

[Windows linear windows](fixture.json) used the RTX 3090 with driver 621.40, 0018 and all research patches through L4 including H2b/H3. Eleven checks passed in 13 captures. The target remained reflected after being hidden from the primary camera. The blocker dimmed it. Shifting the vertices or tilting the normal moved the reflection out of the measured region. Short reach, disabled tracing, other layers and explicit planar radiance returned the expected controls. Engine logs were clean.

Neither experiment measures GPU budget, moving wave stability or shore transitions. The receiver uses the existing layer 2 and custom radiance contract. A valid sky miss assumes reflected geometry is represented. The probe remains available on invalid hits. Unregistered objects can still be mistaken for empty space.

## Combined flight comparison

[Uranio receipts](integrated.json) · [Launch](../../../../research/performance/raytracing/realism/README.md#flight-comparisons)

The Club at 08:00 used the 0018 Linux editor with experiments through solid cutouts on the RTX 3060 Ti. The app uses the earlier L4 capture tree with the updated RT controller, engine scene, flight session, light selection and runway lamps. The final availability check reproduced the earlier named lake view byte for byte. All three combined captures matched the explicit numeric configuration. Nine captures completed under Vulkan synchronization validation without reported hazards.

At 5 m and 20° elevation the combined underside changed 207,673 pixels by more than three 8-bit levels in at least one channel relative to Full. The red film darkened. Only 166 of 564 TLAS instances had full lit records, including one field instance. The remaining hits keep their fallback. At 21:00 direct sun suspended, ten emitters remained lit and 13 of 14 selected lights matched the legacy positional interface. The aircraft was hard to read. This editor lacks native 0019 light IDs and N1 apertures.

These are scripted inspections. They do not qualify a physics flight, night readability, performance or promotion.

## Active planar cost

[Paired measurements](water-cost.json) · [Reproduction](../../../../research/performance/raytracing/realism/README.md#active-planar-timestamps)

Uranio ran the 08:00 level Stik at 1920×1080, 4× MSAA on the RTX 3060 Ti. Both arms kept the same 16/4/1 lighting, 100 m reach, 166 lit and 38 textured instances. The scene, sunlight and wind receipts matched. The wave clock stayed fixed at 1.5 s. The 180-draw sizing tapes spanned 3.266 and 2.983 s. All six measured tapes ran for at least 61.78 s over 3,660 draws after 11 s warmup.

| Round | Planar p95 ms | Traced p95 ms | Paired change p50 ms | Paired change p95 ms |
| --- | ---: | ---: | ---: | ---: |
| 1 | 17.672 | 17.833 | −0.505 | +0.657 |
| 2 | 18.278 | 18.031 | −0.666 | +0.686 |
| 3 | 18.795 | 18.772 | −0.600 | +1.415 |

The planar interval starts with the active 960×540 child and includes the gap before the main viewport. The traced interval covers the main viewport alone. Its planar material was inactive and the static probe remained available. Each paired change subtracts the planar time at the same draw index before computing percentiles. Tracing lowered the median but lost at the paired p95 in all rounds. Keep both fallbacks.

Engine peak video allocation fell by 60.85 MiB. Device samples at 0.5 s peaked at 1,989 MiB for every process. Each log carried eight `OpVectorExtractDynamic` notices. This isolates the viewport change with lighting enabled. Work outside the tagged intervals, total cost over Off, shoreline motion and live switching still need separate evidence.

## Moving target

[Measurements](motion.json) · [Reproduce](../../../../research/performance/raytracing/realism/README.md#moving-lake-target)

On Uranio at 08:00 with 1080p 4× and Vulkan validation, move the off-screen Stik through 13 horizontal positions at scripted wave times 1/60 s apart. The reflected silhouette travelled from x = 342.881 to 921.560 in the crop. Its centre advanced on every step. The matching 2.5 m reach control changed 4,206 to 4,873 pixels relative to 100 m. No change exceeded three code values outside the solid-hit mask. Zero to 68 masked pixels were below the change threshold at each pose.

All 45 first crops matched their third draws exactly. Seeking to the start and midpoint reproduced the PNGs in all arms. Disabling water rays changed 78,741 pixels at 100 m and 79,686 at 2.5 m on the first draw. Restoring rays reproduced the original crop immediately in both arms. No black pixels appeared during the 12 switch draws. The test switches between rays and the static probe, with no planar pass. This checks scripted poses and a fixed camera. It cannot establish shoreline stability or live flight timing.
