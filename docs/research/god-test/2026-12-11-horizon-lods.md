# Distant field terrain at 1920 × 1080, 11 December 2026

The stock 40 km field now uses distance-dependent triangle counts for its 16 far sectors. In a pilot view this removed 33,352 submitted terrain triangles on Low and 31,008 on High. Every vehicle family drawing this field uses the same implementation. Scenarios with a different ground mesh have a different workload. The earlier Intel capture identified distant terrain geometry as a cost even with the lightweight ground shader. [GPU attribution](2026-12-10-uhd630-gpu-attribution.md#ground-follow-up) · [Field renderer](../../../app/render/horizon.gd)

## Matched terrain views

Godot 4.8-beta2 (`cafc17a19`) rendered at 1920 × 1080 and 100% scale, with VSync disabled and `max_fps=0`. The reference built the original sectors. The candidate used the same vertices, normals, grass material and full triangle lists with four additional index buffers per far sector. The near disc retained full detail. Each GPU rendered the pilot, elevated, zoom, ridge and both sides of a sector boundary at the production Low (4 px) and High (1 px) thresholds, with a 21 km far plane. [Checker and camera poses](../../../app/tests/check_horizon_lods.gd) · [Native cooker and reproduction](../../../tools/terrain/README.md#stock-horizon-mesh-lods)

Each pilot timing used four alternating pairs. Each arm warmed for 30 draws and recorded 100 draws. Values below are the median of the four per-arm statistics in milliseconds, reference → default. GPU timing uses Godot’s last-reported root viewport duration, which can repeat or lag a draw. Wall time measures the interval between successive draws. Both physical hosts shared resources with Frigate.

| GPU and renderer | Ground detail | GPU median (ms) | Wall median (ms) | Wall p95 (ms) | Visible primitives |
| --- | --- | ---: | ---: | ---: | ---: |
| Megatron, UHD 630, Mesa 25.0.7, Compatibility/OpenGL | Low | 21.377 → 19.128 | 24.668 → 22.165 | 30.378 → 27.851 | 47,520 → 14,168 |
| Megatron, same renderer | High | 31.555 → 31.088 | 35.861 → 35.591 | 41.570 → 42.994 | 47,520 → 16,512 |
| Uranio, RTX 3060 Ti, Forward+/Vulkan | Low | 0.515 → 0.511 | 0.861 → 0.857 | 0.951 → 0.947 | 47,520 → 14,168 |
| Uranio, same renderer | High | 0.783 → 0.775 | 1.126 → 1.120 | 1.226 → 1.252 | 47,520 → 16,512 |

The largest saving was on Intel Low. Three of its four pairs improved GPU time, with paired savings of −0.302, +3.924, +1.094 and +1.643 ms. On High the Intel median improved slightly while wall p95 increased on both devices. The renderer completed the Intel measurement at or below 72 °C. A longer Intel repeat was deferred when background load left insufficient thermal headroom. Full-flight FPS on Intel remains unmeasured for this change.

| Worst of 12 matched views per device | Pixels within 4/255 in every RGB channel | Mean absolute channel difference | Largest skyline displacement |
| --- | ---: | ---: | ---: |
| UHD 630 | 99.803% | 0.1213/255 | 1 px |
| RTX 3060 Ti | 99.839% | 0.1109/255 | 1 px |

The worst mean difference on each device was in the Low ridge view. The High zoom view matched exactly on both. These stills measure spatial differences. Motion across LOD transitions was not image-scored. The cooker rejects a level if its oriented boundary edges differ from the source. An intersecting lake cut rebuilds its affected sector at full detail. The other sectors retain their levels.

## Uncapped Uranio flight

The production Ugly Stik runway circuit ran on the RTX 3060 Ti with native fixed-wing physics, the classic sky (seed 1253), Medium scene detail (2 px), a 21 km far plane and 1920 × 1080 at 100%. Both runs confirmed VSync disabled and an unlimited frame rate at runtime. The live field exposed 16 far sectors in both arms and confirmed the expected cooked binding. The reference used `OPENRC_HORIZON_LOD=off`. The default ran with that variable absent.

| Runway circuit | Frames | Mean FPS | 1% low FPS | p95 | p99 | Longest frame | Frames over 33 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Original terrain | 17,183 | 255.62 | 125.98 | 5.490 ms | 6.443 ms | 39.188 ms | 3 |
| Cooked terrain | 17,653 | 262.61 | 123.80 | 5.112 ms | 6.282 ms | 38.951 ms | 5 |

Both flights completed their approximately 67.22-second circuit with valid data. Average throughput rose 2.7% and p95 frame time fell 6.9%, while the 1% low fell 1.7%. Each arm had partial GPU-utilization sampling, so God Test marked both performance results unqualified. This single pair on a shared host establishes correct live selection and gives a directional result. It does not establish a repeatable flight FPS gain across devices or modes.

## Production and packaging checks

Both timing runs used the 1,274,968-byte shipped mesh pack (SHA-256 `69ec2464a3850169b1a889e2c21f100e682bae41ccb2aeeaecc071cb9eb3cbc8`). The timed two-device comparison used source baseline `84ffddbe2` plus the candidate loader (`dcdc246d…`). The final loader (`73f60f6c…`) gives every field its own mutable meshes. This fixes ownership across Home and flight and changes setup only. A separate uncapped RTX check on that final loader passed all 12 views and verified a positive triangle reduction at both thresholds. The Intel timing and images cover the earlier loader with the identical mesh pack. Five alternating warmed headless loads on the development machine took a median of 142.46 ms to construct the reference sectors and 3.93 ms to load the cooked sectors. This measures the terrain setup call alone.

The canonical Linux x86-64 editor reproduced the asset byte-for-byte. A scoped release PCK export mounted in a separate empty project loaded the shipped resource and its LODs. The horizon, lake, scene-detail, scenery and field integration checks passed. The scenery warm-build check exceeded its 800 ms limit once under concurrent tests, then passed at 562 and 282 ms in isolation. All 350 God Test tooling tests passed, including the uncapped defaults for new scenarios and compatibility with recorded manifests. [Cooker](../../../tools/terrain/cook_horizon_lods.gd) · [Exported field check](../../../app/tests/check_field_pack.gd) · [Scenario defaults](../../../tools/godtest/catalog.py)
