# Club balloon model comparison

The left image shows Lightweight. The right shows Detailed 3D with the same Boyacá palette, camera, lighting, basket swing and burner state. Both were captured at 1920 × 1080 on an Intel UHD 630. The [Club field capture](club-1080.jpg) shows the detailed model from pilot height in an Ugly Stik flight with Calm weather and Low scenery detail on Linux OpenGL Compatibility.

![Close views of the lightweight and detailed balloons](close-pair.jpg)

## Isolated GPU timings, 13 December 2026

The comparison used Godot 4.8-beta2, 1920 × 1080 output and internal resolution, 4× MSAA, uncapped rendering and VSync off.

| GPU and renderer | Camera distance | Lightweight GPU ms | Detailed 3D GPU ms |
| --- | ---: | ---: | ---: |
| Intel UHD 630, Linux OpenGL Compatibility | 580 m | 4.310–4.353 | 4.305–4.315 |
| Intel UHD 630, Linux OpenGL Compatibility | 32 m | 5.151–5.382 | 5.558–5.613 |
| RTX 3090, Windows Vulkan Forward+ | 580 m | 0.089 | 0.090 |
| RTX 3090, Windows Vulkan Forward+ | 32 m | 0.120–0.121 | 0.151 |

Each number is the median time for the whole isolated viewport in one of two 90-frame passes per model and distance. Each pass had 30 warmup frames. The order was lightweight, detailed, detailed, lightweight. Both used one draw. A complete Club flight and other GPUs have separate performance costs. [Intel per-pass measurements](uhd630.json) · [RTX per-pass measurements](rtx3090.json) · [Measured input hashes](inputs.json)

The [asset generator](../../../../tools/scenery/balloon/bake.py) bakes the geometry and six cloth colours for each representation. Lightweight loads only the original 540-triangle far mesh. Detailed has three meshes with 1,524, 5,328 and 13,924 triangles. Projected size determines which mesh the renderer submits. The close envelope encloses 2,199.74 m³ with its volume centroid 8.756 m above the mouth.

The [comparison fixture](../../../../research/scenery/balloon/compare_models.gd) captures both distances. On a standalone host with Vulkan, run the following command from the repository root with a fresh output directory. Select `gl_compatibility` to repeat the Intel route. Shared hosts use their [admitted renderer routes](../../../../tools/testqueue/README.md). The measurement hosts imported an isolated copy of the same presenter and assets with the comparison script installed as `app/tests/compare_models.gd`.

```sh
"$(app/get-godot.sh)" --path app --rendering-method forward_plus --resolution 1920x1080 \
  --script "$PWD/research/scenery/balloon/compare_models.gd" -- --out="$PWD/tmp/balloon-comparison"
```
