# VQ-RTL-V1c / P2 · Frozen radiance

13 December 2026 · [Plan](../../../plans/ray-traced-realism.md) · [Reproduce](../../../../research/performance/raytracing/realism/README.md#frozen-radiance) · [Cycles](cycles.json) · [Windows](film.json)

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

The central mirror patch covered exactly 75% black in each batch. Changing the camera, sky or porch discarded earlier samples. Pose, tick, material, world and weather revisions tested the reset contract using supplied keys. An independent restart reproduced the first batch. This is an offline fixture with analytic primary visibility. Replay integration, automatic scene revision tracking and general material support remain open. These measurements do not qualify flight lighting or temporal filtering.
