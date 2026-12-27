# VQ-RTL-V1c / P2 · Frozen radiance

13 December 2026 · [Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Reproduce](../../../../research/performance/raytracing/realism/README.md#frozen-radiance) · [Cycles](cycles.json) · [Windows](film.json)

The camera at 4 m looks straight down on ten 0.64 m cards, with a horizontal span of 6.4 m and a uniform unit sky. A porch shades the 18% grey and white cards. Three coloured diffuse cards follow, then a mirror under a 40 mm strip, three white single-scatter GGX conductors at roughness 0.10, 0.25 and 0.40, and an unlit stripe emitting (2, 0.5, 0.125). All blockers absorb light and are invisible to primary rays. No fog, solar light or display transform. Units are metres and linear Rec.709.

Blender 5.2.2 CPU Cycles rendered the central 16 rows of the 1920×1080 frame as 32-bit EXR without denoising or adaptive sampling. The independent Vulkan shader on the Windows RTX 3090 integrated 32 samples per dispatch against the engine TLAS. The 256-sample EXR reopened in Blender with all pixels finite, range 0–2. Its 30 patch means agreed with the GPU readback to within 5×10⁻¹⁶. The same batches in strip mode matched exactly.

Each patch averages 16×8 pixels. The table covers all 90 channel means. Pilot and final use separate seeds. The final comparison averages two 256-sample batches per renderer.

| Comparison | RMSE | Maximum absolute |
| --- | ---: | ---: |
| Cycles 64 vs 256 | 0.000399 | 0.001068 |
| Cycles 256 vs 256 | 0.000288 | 0.000952 |
| P2 32 vs 256 | 0.003192 | 0.013275 |
| P2 256 vs 256 | 0.001590 | 0.004298 |
| P2 vs Cycles | 0.001136 | 0.004105 |

The central mirror patch covered exactly 75% black in each batch. Changing the camera, sky or porch discarded earlier samples. Pose, tick, material, world and weather revisions tested the reset contract using supplied keys. An independent restart reproduced the first batch. This is an offline fixture with analytic primary visibility. Full scene revision tracking and general material support remain open. These measurements do not qualify flight lighting or temporal filtering.

## Recorded poses

[Uranio results](poses.json) · [Input tape](../../../../research/aircraft-editor/AE-01-R1/baseline.orfl) · [Procedure](../../../../research/performance/raytracing/realism/README.md#recorded-poses)

The complete Stik tape contains 261 states at 240 Hz. Load the recorded pose and servo positions into the current aircraft and pilot camera, set a fixed propeller phase and use the seeded noon Club. The original log used 4.8 beta 1. This is pose playback under changed solver identity. No physics steps, original weather reconstruction or exact replay claim.

The 3060 Ti rendered two 32-pattern batches per pose at 1920×1080 with 4× MSAA. The compositor averages resolved linear colour in float32 after transparency, before tone mapping. A first experiment changed only 50–68 pixels per pair because diffuse directions ignored the pattern. The revised shader keeps pattern zero fixed and varies azimuth and area within each ring for subsequent draws.

| Tick | Pixels differing between batches | RGB RMSE | Maximum channel difference |
| --- | ---: | ---: | ---: |
| 0 | 291702 | 0.000128 | 0.01566 |
| 120 | 327044 | 0.000120 | 0.01273 |
| 260 | 421846 | 0.000192 | 0.01314 |

Blender read all eight linear EXRs with finite colour. Seeking back to tick 120 reproduced both files byte for byte. Khronos synchronization validation reported no hazards. The probe clears on every batch and rejects drift in camera, lighting snapshot, time, exposure, RT counts, watched aircraft meshes, materials and transforms. Static scenery is a fixed input. These numbers measure repeatability and sampling variation. The independent Cycles comparison above covers the cards only.
