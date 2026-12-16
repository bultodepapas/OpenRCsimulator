# Stik circuit and shadow cost on 16 December 2026

**VQ-04b-S00/S04/S05/S11 · 0.2, 3.1, 3.2a, 6.2** · [Current plan](../../plans/native-shadows/README.md#next-work) · [Per-run measurements](runs.csv) · [Pose tape](../../../research/native-shadows/stik-circuit-2026-12-16.txt.gz)

In an isolated aircraft view on Uranio, enabling hard C++ shadows added **0.583 ms** of GPU time per image. Godot High Auto added **0.466 ms**. The difference of 0.117 ms is about 25% of the Auto increment. The two paths produced different images. This comparison cannot predict a change in simulator FPS or establish equal quality.

## GPU time on Uranio

Linux, RTX 3060 Ti, Vulkan, 1920×1080 offscreen. Each row compares against its own Off. The first two columns are medians of four run medians. Subtract Off within each block before taking the median of the four changes. All times are milliseconds. A/A is the second Off minus the first in a separate control.

| Path | Off | On | Added | Four changes in order | A/A |
| --- | ---: | ---: | ---: | --- | ---: |
| Godot High Auto, PCSS | 0.4790 | 0.9450 | 0.4655 | 0.459, 0.463, 0.469, 0.468 | −0.001 |
| Standalone C++, hard | 0.6264 | 1.2090 | 0.5826 | 0.5823, 0.5825, 0.5828, 0.5830 | +0.0002 |
| Godot High, hard | 0.4790 | 0.6675 | 0.1885 | 0.189, 0.187, 0.190, 0.188 | −0.001 |

- **Workload.** Repeat tape indices `round(i × 4034 / 23)` for i = 0…23 in order. Warm 2,400 images and measure 4,032 per process. Match the final 176,364 aircraft triangles, five sidedness batches, flat ground, 4.8 m orthographic tracking view, 45° sun and disabled MSAA. Exclude the surrounding field, distant projection, live physics, display and image readback. Materials and shading differ.
- **Settings.** Godot 4.8 beta 2 Forward+ used the [application settings](../../../app/render/shadow_settings.gd) and [High sun](../../../app/render/high_graphics_profile.gd) in a separate viewport. Auto used a 4096² atlas, four cascades, 300 m range and 0.53° sun. Hard kept the atlas and disabled soft filtering. The C++ [flight draw](../../../native/README.md#stik-self-shadow) used a 1024² D32 map spanning 2 m around the plane, including self-shadow.
- **Timers.** Godot reported viewport GPU time, which can lag the submitted pose. A temporary Vulkan probe placed top and bottom timestamps around the C++ command buffer and read the result after completion. Shader code stayed fixed. These intervals and submission rates differ. Neither timer isolates a depth pass.
- **Order and correction.** Discarded two attempts with competing jobs. The 24-run `mixed` series started with two Off runs per renderer, then four blocks in Godot/C++, C++/Godot, C++/Godot, Godot/C++ order. Reverse each renderer's mode order on even blocks. Godot Auto added 0.4675 ms with position and index data only. Captures showed flat lighting. Repeat all 14 Godot runs with area-weighted vertex normals on the same triangles. The table uses that separate `normals` series and the original C++ runs. C++ derives geometric normals in the shader.
- **Clock sensitivity.** C++ Off sampled as low as 1125 MHz against about 1935 MHz with shadows. Its apparent negative p95 change is inconclusive. Precomputing CPU positions while retaining the uploads and draws kept observed clocks at 1905–1920 MHz. Four `precomputed` pairs gave +0.598 ms for both median and p95. The difference needs pass-level measurements before assigning a cause.

## Captures and missing evidence

Project-generated lossless captures of the stock Stik at tape index 0, recorded separately after timing. Inspect the footprint to the left and the wing joints on the right. Automatic filtering produced diffuse, grainy coverage. Godot Hard showed stepped edges. C++ preserved a sharper outline and showed dark marks on the airframe. No material or realism verdict follows from this view.

[Godot Auto](godot-auto.png) · [C++ Hard](cpp-hard.png) · [Godot Hard](godot-hard.png)

**Keep the five failures.** The original checked views on Uranio and Ángela used indices 0, 768, 891, 1629, 1953, 2017 and 4034. Both passed the endpoints. Each interior index, checked after index 0, failed with `no observable nose strut`. The [checker](../../../native/render/device/stik_check.cpp) counted zero first hits for role 5 in its CPU reference. A 0/0 count leaves coverage unknown. Distinguish physical occlusion from a thin part missed by the sampling grid before blaming GPU depth. Separate checked and direct images matched on each host at 0, 2555, 2862, 3168, 3475, 3884 and 4034. These additional angles cannot clear the original failures.

The lab checks aggregate aircraft self-shadow. These views do not identify the exact blocker on an elevator. Use the [part-specific controls](../../plans/native-shadows/stik.md#tail-and-strut-checks) before claiming that transfer.

## Serialized viewer response

The four machines replayed the same C++ tape. Each interval starts before writing one pose and ends at its rendered acknowledgement. It includes process communication, geometry preparation, rendering and waits. Only Uranio had the separate Godot GPU experiment above.

| Host and output | Off ms | Hard ms | Paired change ms | A/A ms |
| --- | ---: | ---: | ---: | ---: |
| Windows · RTX 3090 · 1920×1080 | 5.4522 | 6.0937 | +0.6446 | −0.0413 |
| Uranio · RTX 3060 Ti · 1920×1080 | 2.0311 | 2.7934 | +0.7623 | +0.0038 |
| Uranio repeat | 2.0335 | 2.7965 | +0.7635 | −0.0059 |
| Primis · UHD 630 · 1920×1080 | 6.3586 | 8.9474 | +2.5915 | −0.0022 |
| Ángela · M1 · 2560×1600 | 5.3227 | 9.2414 | +3.9196 | −1.0792 |

Ángela used Metal and more pixels. Its fourth change reached +6.278 ms. Retain the variation and the different output size. These short serialized runs provide no sustained thermal, input latency, presentation or Retina qualification.

## Replay inputs

The rendered GOD TEST `runway-menus` flight on Uranio used the stock Jensen Das Ugly Stik 60, Club, day, calm, clear, seed 20261110 and native physics. Flight and data coverage completed. Partial GPU utilization monitoring left performance unqualified. Use the recorded motion only. The simulator snapshot was `685723aa3` and the [viewer source](https://github.com/bultodepapas/OpenRCsimulator/tree/a23be13aef42e4167535193341c10e91b577b7ef/native) was `a23be13ae`.

The compressed text contains 4,035 pose payloads from ticks 4588–20724 sampled every fourth tick. The source had 16,137 consecutive states and 662 matching trajectory positions. Propeller phase integrates recorded RPM from zero. Uncompressed SHA-256 is `8d2981f6c56c8344315698ddf4c1fd710592651f7d4c6b88d81552370be817aa`. The Stik asset SHA-256 is `a41e47290dbeadd42ccc05076b319d99295ede4cbfa2dd03dfba7ad8c48a8a73`.

To reproduce one checked angle, [build the viewer](../../../native/README.md#build-and-run) and use the [host rules](../../tools/test-hosts.md). From the repository root, put the built executable on PATH. Change 768 to another original index to check that pose. The example should fail the strut check on the recorded configuration.

```bash
gzip -dc research/native-shadows/stik-circuit-2026-12-16.txt.gz |
  awk -v i=768 'NR==1 {print "STIKA1 0 1 1 1 0 initialize", $0}
    NR==i+1 {print "STIKA1", i, 1, 1, 4*i+1, 4*i, "step", $0}' |
  shadow_lab native/assets/stik.asset flight
```

For response timing, alternate A/A, A/B, B/A, A/B, B/A in fresh processes. A uses `flight-off --color-only` and B uses `flight --color-only`. Warm the first 600 poses, send a reset and replay the full tape unpaced. Advance input IDs by one and ticks by four per pose within each run. Reset at input 600, run 2, branch 1, operation 2398, tick 0. Require all 4,635 receipts, six eye draws, zero or five caster draws and zero readback bytes per submission. The CSV retains run medians and nearest-rank tails. The temporary GPU probes are outside the viewer. A fresh comparison needs the [pair and display protocol](../../plans/native-shadows/qualification.md#comparison-design).

## Club in-game comparison

[ShadowCore](../../plans/shadows.md#shadowcore-in-club) uses a C++ fit and two Godot GPU passes. These [four-block samples](held-club.csv) measure the simulator, separately from the standalone viewer above. Compare techniques within each row. Output dimensions, renderer and presentation can change frame intervals.

| Device and output | Automatic | ShadowCore | Change |
| --- | ---: | ---: | ---: |
| Ángela · M1 Metal Mobile · 2560×1600 | 23.82 ms | 26.41 ms | +10.9% |
| Ángela · previous stock build with native physics · 2560×1600 | 23.60 ms | 26.28 ms | +11.4% |
| DEVIL · RTX 3090 OpenGL Compatibility · 1920×1080 | 1.18 ms | 1.09 ms | −7.7% |

**Method.** Pinned Godot 4.8 beta 2, source `19a6452b2`, [Club runway check](../../../app/tests/check_shadow_core_club.gd) with Home's cruise trim. Hold the Ugly Stik at startup with the fixed close camera. Before the Automatic capture, run Automatic, ShadowCore, ShadowCore, Automatic. Each block requests 84 shadow updates at the same pose. Discard 24 warmup frames. Record elapsed wall time from before each `_update_aircraft_shadow` to `RenderingServer.frame_post_draw` and read GPU viewport timers. Pool 120 measured samples per technique for the median wall interval above. Capture outside the timed blocks. An inactive map can retain its last GPU reading and gets no timing credit.

**Ángela.** The first paired run used reference physics because the native build predates changes to lake contact. The stock control applied the same shadow changes to the Mac's compatible fixture (`f9e4753a`) and confirmed native physics. In both runs the active depth map took about 1 ms and the main viewport added about 1.6 ms. Treat those as profiling leads. Automatic returned pixel-exactly in each control.

**DEVIL.** The installed physics library predates the aircraft catalog in this checkout. Reference physics was active and the shadow fitter was C++. The first five retained intervals of the first ShadowCore block took 9.54–10.14 ms. The mean rose from 1.36 to 1.49 ms despite the lower median. The last Automatic block had a 1.10 ms median. This run establishes no consistent speed advantage.

**Visual result.** Both hosts showed the aircraft shadow on the runway and on red paint, with lit controls. ShadowCore produced a harder outline. On DEVIL the grass also changed away from the aircraft, even with only the depth receiver hidden. [Compatibility lighting](../../../app/render/atmosphere.gd) changes its compensation when the directional maps switch off. Restoring Automatic differed by at most one 8-bit step per channel. Check lighting parity and transition cost before comparing visual quality. These samples measure a held camera and a refreshed map, with no flight FPS or input latency measurement.
