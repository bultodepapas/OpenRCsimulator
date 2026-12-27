# VQ-RTL-L6a · Diffuse sample sharing

[Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Run](../../../../research/performance/raytracing/realism/README.md#diffuse-strata) · [Windows measurements](strata.json)

The RTX 3090 passed 16 checks on Vulkan Forward+ at 1920×1080. The two linear windows under the panels matched the full estimate for near hits. With partial coverage the largest deviation was 2.39% of the uniform sky. A repeat, withdrawal, one-ray fallback, disabled MSAA and 8× MSAA each reproduced their reference PNG exactly.

The split costs visible noise. In the vertical card region, green channel standard deviation rose from 6.44 to 24.13 RGB8 levels at four requested samples. Sixteen requested samples split over the quad brought it to 6.42. With partial blockers the four-sample split rose from 9.46 to 19.82. This excludes the four-sample trial from default use. The card does not measure temporal stability in flight.

This experiment shares an integral inside a fragment quad, without history or an intermediate buffer. It does not implement half-resolution guide images, à-trous filtering or specular reconstruction.

## Viewport interval

[Uranio](pairs.json) used the [V2 method](../VQ-RTL-V2/README.md), with a matte dielectric replacing the metal floor in both arms. Its editor adds L6a to the [H3 Club build](../VQ-RTL-H3/README.md#scalar-response). A 180-frame pilot took 2.983 s. Each arm submitted 3,660 tagged draws over 60.98 s after 11 s warm-up. Flags 1736 and 4196040 select four requested diffuse samples with full and reduced tracing respectively.

| Round | First | Full p95 ms | Split p95 ms | Paired median ms | Paired p95 ms |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | Full | 5.554 | 5.485 | −0.126 | 0.837 |
| 2 | Split | 5.528 | 5.487 | −0.115 | 0.848 |
| 3 | Full | 5.530 | 5.486 | −0.118 | 0.832 |

Median differences favoured splitting. The paired tails stayed positive on this shared device. Neither the quality result nor this viewport-only timing supports lowering the default sample rate. No simulation ran.

## Half-resolution spatial reconstruction

[Uranio results](spatial.json) · [Fixture](../../../../research/performance/raytracing/realism/README.md#half-resolution-spatial-filter)

The RTX 3060 Ti rendered two opaque receivers, black overhead blockers and a uniform unit sky with SSAO disabled. The 960×540 grid used 41,472,000 bytes for two guides, raw signals and two à-trous passes. Each measured row covers 1,920 pixels. The central 32 rows include a raised rough surface and a half-pixel wire crossing a reflected sky gap. All 61,440 height and normal checks agreed per capture. The 192 pixels in mixed tiles used individual Vulkan 4× sample locations. All 32 wire pixels preserved half coverage.

Diffuse RMSE in linear radiance relative to 512 inline directions per pixel, with a separate 128-direction sequence for residual disagreement.

| Geometry | Inline 4 | Half 4 | Filtered | 128 vs 512 |
| --- | ---: | ---: | ---: | ---: |
| Near | 0.06090 | 0.06106 | 0.01772 | 0.00898 |
| Partial | 0.14652 | 0.14717 | 0.03459 | 0.01360 |
| Open | 0 | 0 | 0 | 0 |

A full-resolution ray at a detected mirror discontinuity corrected 32 errors in the first near test. A 2.5 mm blocker placed between cells escaped that detector entirely. The thin test counts 32 wrong pixels without the guard and zero with the inline mirror. Keep mirrors inline for unknown content. The restored near strip repeated exactly. No Khronos validation or synchronization errors were reported.

This tests the opaque diagnostic buffer in one fixed orthographic view. It omits material integration, colour composition, transparency and live timing. The inline and filtered arms share intersection code. The higher count is a sampling check only.

## L6b post-opaque motion

[Windows results](history.json) · [Run](../../../../research/performance/raytracing/realism/README.md#static-receiver-history)

The RTX 3090 passed 27 checks over 20 measured frames. The two history buffers use 66,355,200 bytes together. The first MSAA motion sample measured +0.99976 pixels when the camera moved right one pixel. Reprojection used current pixel plus motion. The pan reused 61,191 of 61,440 pixels and reduced diffuse RMSE from 0.03337 to 0.02442 against the 512-direction estimate.

Moving the raised surface in both directions uncovered 2,320 pixels each time. No newly visible, moving or mixed pixel reused history. Moving a secondary blocker reset the full history. A skipped draw reset it too. Restoring the opening state and rendering twice reproduced both full measured strips exactly. The unmodified spatial controls on Uranio repeated after integration.

This experiment uses one orthographic view, unjittered integer translations and a stable receiver material per surface. The fixture injects revision changes for cuts, lighting, exposure, seek, world, size, mode and instance replacement. It does not exercise a real resize or seek. A change in either secondary transform invalidates the whole view. Per-hit motion rejection, real camera jitter and live material identity remain open.

## Three-ray azimuths

[Launch](../../../../research/performance/raytracing/realism/README.md#three-ray-azimuths) · [Display FLIP](azimuth.json) · [Viewport cost](azimuth-cost.json)

On Uranio each pixel keeps all three cosine-weighted radial strata. Ray azimuths are 120° apart. Neighbouring pixels rotate the same pattern by multiples of 90° around a common random offset in each 2×2 block. No cross-pixel fetch, history or extra storage is needed.

At 1080p with 4× MSAA, the original and rotated 4/3/1 passes used the same binary. Each pass has 25 held positions and 48 first draws at speed. The earlier 16/4/1 images supply a sampling target. Mean display FLIP at an assumed 60 pixels per degree fell from 0.03482 to 0.03298 in the level crop and from 0.04470 to 0.04239 in the bank crop. Crop p95 fell from 0.08544 to 0.07873 and 0.09119 to 0.08258 respectively. Mean, p95 and worst position mean all improved in the aircraft and foreground windows too. This exploratory comparison cannot establish independent accuracy or absence of flicker.

The 14 m Club tape alternated Off and rotated 4/3/1 for three pairs of 3,660 draws each. Paired viewport p95 deltas were 2.216, 2.246 and 2.178 ms. Engine peak grew by 114.2 MiB and sampled device peak by 48 MiB. Both remain inside their provisional allowances for this view. The query excludes work outside the viewport and presentation. The Linux build uses the reduced series through 0018. The full Windows and reduced Linux builds each passed 105 strict F2 checks. The Linux run with Khronos validation logged no synchronization hazard or validation error.

## Ground sampling

[Guard trial](field.json) · [Run and compare](../../../../research/performance/raytracing/realism/README.md#field-sampling)

The first trial used the ground-mark receiver layer. In the noon 14 m Club view, 455,886 of the 2,073,600 pixels displayed the solid eligible colour. Four solar samples instead of sixteen changed 122 pixels. Adding the two-direction diffuse reduction changed 434,503 pixels and gave mean display FLIP 0.0682 on eligible interiors against combined High. The 4/3/1 control repeated exactly with the switch on. On the lake, the solar-only trial matched High. The diffuse reduction changed 682,167 pixels by up to four display codes even though no eligible ground was visible in the diagnostic.

The water reads the scene behind it for refraction and the basin shares the mark layer. The [revised patch](../../../../research/performance/raytracing/realism/l6a-field-budget.patch) specializes only the consolidated ground material. It checks the field shader uniforms, receiver layer, roughness, primitive coverage, normal and distance agreement in complete 2×2 quads. It keeps one full-resolution specular sample. Two diffuse directions per pixel cover eight azimuths per quad. The mask identifies final visible interiors. It cannot identify every partly occluded sample.

[Repeating the two views](field-revised.json) with the specialized shader and the full Linux series restored exact agreement with the lake control for both variants. In Club the mask still contained 455,886 eligible pixels. Solar alone changed 132 display pixels, including 122 in that mask. Reducing diffuse as well changed 434,511 pixels, with mean FLIP 0.06820 on eligible interiors. Four excluded pixels moved by one code. These display comparisons detect changes against High. They do not establish a gain against a reference renderer.

[Paired cost](field-budget-cost.json) on the same full-series Linux editor rejects the combined reduction for High. Uranio used the RTX 3060 Ti, 1920×1080, 4× MSAA, the 14 m noon view and `OPENRC_RT_FIELD_BUDGET=both` in both arms. The faster sizing tape covered 2.983 s in 180 draws. All six full tapes covered at least 60.98 s over 3,660 draws after 11 s warmup.

| Round | Off p95 ms | High with ground reduction p95 ms | Paired increase p95 ms |
| --- | ---: | ---: | ---: |
| 1 | 6.378 | 10.070 | 4.234 |
| 2 | 6.375 | 10.117 | 4.280 |
| 3 | 6.376 | 10.097 | 4.259 |

Every round exceeded 2.5 ms. The engine's peak video allocation rose by 114.2 MiB. The half-second device samples peaked at 1,989 MiB in every process. All six emitted eight `OpVectorExtractDynamic` diagnostics. The viewport intervals exclude work outside the measured draws. The Off control establishes the budget failure. Attributing any saving to the shader change would require a separate matched High control.

## Subpixel motion

[Measurements](subpixel.json) · [Reproduce](../../../../research/performance/raytracing/realism/README.md#subpixel-motion)

On Uranio the orthographic camera travelled half a pixel in X and a quarter pixel in Y, then returned. The second pair also moved the raised panel. The nearest policy rejected the fractional coordinates. The trial interpolated four previous diffuse estimates only when every weighted tap passed coverage, height, normal, roughness and signal checks. It capped confidence at eight with the least confident tap limiting the update.

| Draw | Reused / 61,440 | Nearest RMSE | Four-tap RMSE |
| --- | ---: | ---: | ---: |
| diagonal | 61,154 | 0.03409 | 0.02441 |
| reverse | 61,179 | 0.03430 | 0.02261 |
| shift | 56,606 | 0.03497 | 0.02592 |
| restore | 56,606 | 0.03430 | 0.02495 |

The reference used 512 directions. On each panel move 2,320 pixels were uncovered in the measured strip. None reused history. CPU reconstruction checked the expected displacement, contributing samples, confidence and interpolation on the interior. Two forced rejections at a held pose returned identical diffuse values despite a different candidate sequence.

This measures static planar receivers, 4× MSAA and scripted camera travel. It does not independently isolate normal rejection, distinguish coplanar instance IDs or validate projection jitter in flight. Keep the extra spatial passes in the fixture.

All 27 original, 38 fractional nearest and 42 four-tap checks passed under Vulkan validation. Across 220,715 interior samples the largest reconstruction difference was 0.0000012. Forcing a confidence of eight in a disposable shader failed 241 sample checks. The held rejection pair changed 61,312 rotating candidates but zero displayed estimates.
