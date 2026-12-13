# Club balloon model comparison

On 13 December 2026 both player models were rendered with Godot 4.8-beta2 at 1920 × 1080 on Windows with an RTX 3090, Forward+, Vulkan, 4× MSAA and native resolution. The left image shows Lightweight. The right shows Detailed 3D with the same Boyacá skin palette, camera, lighting, basket swing and burner state.

![Close views of the lightweight and detailed balloons](close-pair.jpg)

| Camera distance | Lightweight triangles | Detailed triangles | Lightweight GPU ms | Detailed GPU ms |
| --- | ---: | ---: | ---: | ---: |
| 580 m | 540 | 1,524 | 0.089–0.090 | 0.090 |
| 32 m | 540 | 15,900 | 0.110–0.120 | 0.137–0.151 |

Each number is the median time for the whole isolated viewport in one of two 90-frame passes per model and distance. Each pass had 30 warmup frames. The order was lightweight, detailed, detailed, lightweight. Both used one draw. A complete Club flight and other GPUs have separate performance costs. [Per-pass measurements](rtx3090.json)

The [asset generator](../../../../tools/scenery/balloon/bake.py) bakes the geometry and six cloth colours for each representation. Lightweight loads only the original far mesh. Detailed has three meshes with 1,524, 5,504 and 15,900 triangles. Projected size determines which mesh the renderer submits.

The [comparison fixture](../../../../research/scenery/balloon/compare_models.gd) captures both distances. On a standalone host with Vulkan, run the following command from the repository root with a fresh output directory. Shared hosts use the [admitted renderer route](../../../../tools/testqueue/README.md).

```sh
"$(app/get-godot.sh)" --path app --rendering-method forward_plus --resolution 1920x1080 \
  --script "$PWD/research/scenery/balloon/compare_models.gd" -- --out="$PWD/tmp/balloon-comparison"
```
