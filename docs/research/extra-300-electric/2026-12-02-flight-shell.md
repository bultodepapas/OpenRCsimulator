# Extra 300 EP flight shell — AS-VF-OPT-02

The Extra 300 EP has 293 mesh instances and 313 surfaces. A render measurement of the isolated aircraft showed that its cost is CPU work per instance and draw call, not triangles: at 1920×1080 on the host below it added 0.45 to 1.07 ms per frame while GPU time rose by at most 0.16 ms. At 150 m, where the aircraft is about six pixels wide, it still issued 215 draw calls.

When a flight loads, the simulator now batches the rigid, opaque parts of the airframe by material and by moving part. While the aircraft is small in every view, the renderer draws those batches in place of the separate meshes. Close views, inspection, the Workshop and the wreck use the separate meshes as before. The GLB, textures, model manifest, saved Workshop variants and physics inputs are unchanged.

## What changed

| Part | Behavior |
| --- | --- |
| [Flight shell](../../../app/render/aircraft_flight_shell.gd) | Builds each batch from the imported mesh LOD whose error is at most 2 mm. The switch happens where Godot's own LOD selection accepts that error, using the camera distance, field of view, viewport height, render scale and the tier's LOD factor, with hysteresis. A second viewer such as the magnifier inset is included, so a magnified aircraft keeps its separate meshes. |
| Shadow passes | One shadow-only silhouette per moving part replaces the batched casters. In a prepared flight the 103 enclosed parts stop casting; the opaque covering around them casts the same silhouette. Inspection and Workshop views keep every shadow, and exposed wreck structure casts again. |
| Aircraft detail tiers | **Full** keeps every material in the batches. **Balanced** also does, and from a view error of 10 mm draws untextured parts from vertex-coloured batches. **Low** does that from 4 mm. Those batches keep geometry and colour and group gloss into a few classes. Each tier switches to batches where its own LOD factor allows. |
| Ownership | The batches are rendering-server instances, not nodes. The separate meshes keep their node visibility, layers, materials and names, so the wreck copy, shadow mask, paint and tree walkers see the aircraft they saw before. |

The propeller assembly, the four covering meshes with morph targets, glass, mirrored parts and groups that would save fewer than two draws keep their own meshes: 251 of 293 meshes are batched. The shell retires itself for that aircraft, returning to the separate meshes, when another system hides, frees, moves out or repaints a batched part. Aircraft with wing folds, auxiliary mechanisms or retractable gear are not batched.

`OPENRC_AIRCRAFT_FLIGHT_SHELL=off` or `--aircraft-flight-shell=off` disables the shell for a comparison. It does not change saved settings.

## Measured result

Native Windows, Ryzen 9 5900X, GeForce RTX 3090 (driver 32.0.16.2140, OpenGL 3.3 `621.40`), official Godot `4.8-beta2` / `cafc17a192acf67903910a68aeb3c076c0907a4b`, Compatibility renderer, 1920×1080 window, vsync off. The working tree was `main` at `0ff97cdaf` plus this change.

**Isolated aircraft.** The [detail benchmark](../../../research/extra-300-electric/bench_detail.gd) shows the aircraft over a ground plane with one shadowed sun, turns it every frame and reports the median of 240 frames. The same scene without the aircraft takes 0.37 ms. Each cell is draw calls, including shadow passes, and frame time. [Separate meshes](2026-12-02-detail-separate.json) · [Flight shell](2026-12-02-detail-flight-shell.json)

| Tier, distance | Before | After | Frame time |
| --- | ---: | ---: | ---: |
| Balanced, 1.2 m | 643 / 1.12 ms | 533 / 1.09 ms | −3% |
| Balanced, 8 m | 1,257 / 1.43 ms | 291 / 0.78 ms | −46% |
| Balanced, 25 m | 635 / 1.04 ms | 184 / 0.66 ms | −36% |
| Balanced, 60 m | 425 / 0.93 ms | 134 / 0.63 ms | −32% |
| Balanced, 150 m | 215 / 0.82 ms | 84 / 0.60 ms | −27% |
| Low, 8 m | 845 / 1.15 ms | 234 / 0.69 ms | −40% |
| Low, 25 m | 635 / 1.04 ms | 184 / 0.67 ms | −36% |
| Full, 8 m | 1,257 / 1.44 ms | 291 / 0.78 ms | −46% |
| Full, 25 m | 944 / 1.27 ms | 241 / 0.74 ms | −41% |
| Full, 150 m | 318 / 0.94 ms | 141 / 0.68 ms | −28% |

The 1.2 m rows use the separate meshes; their gain comes from the enclosed parts leaving the shadow passes. Rendered primitives rise at distance (Balanced, 25 m: 82,447 to 124,081) because a batch holds one LOD. GPU time showed no consistent change.

**Flight.** The scripted Extra flight on the default field (`--scripted --aircraft=extra-300-electric --frametimes=…`, pilot view with auto-zoom, 20 s sample, two runs each, engine shadows off as in every scripted route):

| | Shell off | Shell on |
| --- | ---: | ---: |
| Draw calls per frame, median | 261 | 130 |
| Frame time, median | 1.79 and 1.80 ms | 1.53 and 1.53 ms |
| Frame time, 99th percentile | 2.11 and 2.13 ms | 1.83 and 1.83 ms |

**Cost.** Batching takes 158 ms once while the flight loads; building the aircraft itself takes about 880 ms. Menus and previews do not batch. Mesh buffer memory rises from 72.4 MB to 75.4 MB; texture memory stays at 61.4 MB.

**Appearance.** The [image check](../../../research/extra-300-electric/check_flight_shell.gd) renders the same view as separate meshes and as batches. At 3, 8 and 25 m with every material, and at 12, 25 and 60 m with vertex-coloured batches, at most 0.039% of colour channels differed and the mean channel difference was at most 0.011 of 255. [Report](2026-12-02-flight-shell-images.json)

These figures describe this host, renderer and window size. No low-end GPU, Forward+, Mobile, macOS or Linux measurement was made, and the interactive route with engine shadows was measured only in the isolated scene.

## Verification

The checked runner reported zero engine or script errors for these headless checks on the final source:

| Check | Result |
| --- | --- |
| [Flight shell](../../../app/tests/test_aircraft_flight_shell.gd): unchanged node state, rigid carriers under full controls, gear and rotor, switch hysteresis, three tiers, inset viewer, wreck copy, hide, tree exit and re-entry, repaint, retirement | 50 checks, 0 failed |
| [Aircraft detail](../../../app/tests/test_aircraft_detail.gd), including shadows kept for inspection and restored on exposed ribs | 32 checks, 0 failed |
| Extra premium crash sections, linkage, visual details, propeller handedness | 319, 1,628, 240 and 144 checks, 0 failures |
| Camera magnifier, propeller blur, aircraft shadow proxy, projected shadow, shadow collection | 28, 178, 444, 81 and 77 checks, 0 failures |
| Crash wreck and sections, custom skin, vehicle paint, aircraft customization, model manifests | 434, 37, 47, 2,079, 260 and 113 checks, 0 failures |

Home presentation, Workshop preview and thumbnails, wreck shadow cache, shadow ownership, deferred and flight-cue shadows, control presentation, FPV mounts, engine smoke and detail settings also passed. In 3 of 14 runs the Home presentation check ended with an exit warning for four leaked menu-audio stream objects; it reported 0 failures each time and the objects are not rendering resources. The native wreck-cluster, native shadow-part and native Extra flight checks skipped because the scratch checkout had no installed native library. `app/test.sh`, CI, other operating systems and a piloted interactive flight were not run.

An independent review of the first candidate found that originals kept on the magnifier layer were still drawn by the main camera. The shell now treats the inset as a second viewer and overrides only server visibility. The review's other points led to the immediate hide with the aircraft, the periodic material check, the restriction of the shadow change to prepared flights, and the exclusion of rigs with folds or mechanisms.

## Limits

- The switch follows the main viewport's camera and cameras in the group `openrc_aircraft_close_view`. Another viewport that frames the aircraft large must add its camera to that group.
- Vertex-coloured batches copy material colour and gloss when the flight loads. A later edit to those material properties is not followed; replacing a material retires the shell within 120 frames.
- The batch reader decodes the pinned engine's imported LOD index buffers. Recheck it with the image check after an engine upgrade.
- No C++ was added. Merging, indexing and transforms use Godot's native `SurfaceTool` and packed-array operations; the host had no C++ toolchain to build or verify a kernel change.

## Reproduce

Import the project, then run both tools rendered through the [checked runner](../../tools/shared.md#one-godot-script):

```sh
python tools/godot/run_checked.py --timeout 240 --require-text '0 failures' -- /path/to/pinned-godot \
  --path app --audio-driver Dummy --rendering-method gl_compatibility --resolution 1920x1080 --disable-vsync \
  --script "$PWD/research/extra-300-electric/bench_detail.gd" -- --out=/scratch/shell.json
```

Add `--shell=0` after the last `--` for the separate-mesh baseline. Replace the script with `check_flight_shell.gd` and pass `--out=/scratch/new-directory` for the image check.
