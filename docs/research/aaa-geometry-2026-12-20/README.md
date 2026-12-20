# Dense geometry in AAA games and OpenRC

20 December 2026 · VQ-04a-F1 field shadows and L15b-R2 vegetation · [35 sources](#sources-and-transfer-to-openrc) · [Uranio experiment](#uranio-experiment)

The most useful rule for OpenRC is to **test a cheap representation before touching expensive geometry**. In the club field, three shadow cells visited eight population batches each. Testing placement ownership first reduced 24 face requests to eight. Keeping the static positions on the CPU removed three immediate mesh readbacks. In a separate change, using Godot's native box transform cut the time for a pass over 902 vegetation bounds by about 81%. Both changes affect preparation. Neither establishes an FPS gain.

## How a large scene fits into a frame

1. **Prepare several representations.** An aircraft needs paint, normals and UVs in the color pass. A solid shadow needs positions and articulation. A visibility query can often use a box. [Activision's geometry pipeline](https://research.activision.com/publications/2021/09/geometry-rendering-pipeline-architecture) merges inputs into intermediate data for different passes. OpenRC already has [cooked moving casters](../../../tools/shadows/README.md#offline-vehicle-caster-cook) and [flight shells](../../../app/render/aircraft_flight_shell.gd). Keep control surfaces and gear separate and keep glass out of solid silhouettes.
2. **Reject whole groups.** Streaming selects what must be resident. Frustum culling tests what can enter a view. Occlusion culling tests whether nearer opaque surfaces cover it. [Killzone 3](https://www.guerrilla-games.com/read/practical-occlusion-culling-in-killzone-3) used conservative software depth. [Nanite](https://advances.realtimerendering.com/s2021/Karis_Nanite_SIGGRAPH_Advances_2021_final.pdf) bounds triangle clusters. Test the pavilion as an occluder before trying the open runway, where little blocks the horizon. A camera-hidden object can still cast a visible shadow, appear in the magnifier or be a collision hazard.
3. **Batch with a spatial limit.** [Ubisoft](https://advances.realtimerendering.com/s2015/index.html) combines material batching with finer cluster culling. [Godot MultiMesh](https://docs.godotengine.org/en/stable/classes/class_multimesh.html) shares submission overhead but culls the whole group. OpenRC already uses [treeline sectors](../../../app/render/treeline.gd), [detail cells](../../../app/render/field_tree_detail.gd) and [meadow strips](../../../app/scenery/runway_meadow.gd). The size of the best batch depends on where the camera goes.
4. **Spend triangles where they affect the image.** [Fortnite](https://www.unrealengine.com/tech-blog/bringing-nanite-to-fortnite-battle-royale-in-chapter-4?lang=en-US) sometimes used more opaque leaf triangles to save work on transparent portions of cards. [Horizon Forbidden West](https://www.guerrilla-games.com/read/adventures-with-deferred-texturing-in-horizon-forbidden-west) selected visible samples before expensive foliage shading. Test overdraw, material cost and the shadow pass separately. Triangle count cannot price these effects.
5. **Bound work across frames.** [Cold War](https://research.activision.com/publications/2021/10/shadows-of-cold-war--a-scalable-approach-to-shadowing) budgets shadow resolution. [Epic's pipeline-state precaching](https://www.unrealengine.com/tech-blog/game-engines-and-shader-stuttering-unreal-engines-solution-to-the-problem) addresses first-use compilation. In OpenRC, [the earlier startup measurements](../menu-investigations/2026-12-20-home-uranio/README.md#first-home) show why geometry preparation and an empty driver cache need separate tests. Warming everything can move a stall to startup.

## Three useful calculations

- **Transformed box.** Let the local box have endpoints `lo, hi`, basis `M` and translation `t`. The minimum on axis `i` is `t[i] + sum_j min(M[i,j] * lo[j], M[i,j] * hi[j])`. Use max for the upper endpoint. Each input axis contributes independently, even for a negative scale. [Godot's pinned C++ implementation](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/math/transform_3d.h#L188-L211) implements this as `transform * box`. OpenRC expands the local box for wind first. Float32 summation order can change low bits.
- **Conservative frustum test.** For a plane with inside defined by `dot(n,p) + d >= 0`, a box with center `c` and half-extents `e` lies entirely outside if `dot(n,c) + d + dot(abs(n),e) < 0`. This follows by choosing the furthest corner along the normal. Keep boundary cases. Let Godot perform this per view using correct batch bounds. A second script pass would duplicate work.
- **Screen error.** A transverse error `s` at forward depth `z` projects to approximately `s * H / (2 * z * tan(vertical_fov / 2))` pixels for viewport height `H`. At 1080 pixels and 100 m a 5 cm error spans 0.58 px at 50° but 3.09 px at 10°. Use the largest relevant projection, including zoom and secondary views. For a large box use a conservative near depth and keep full detail when it crosses the near plane. [Godot mesh LOD](https://docs.godotengine.org/en/stable/tutorials/3d/mesh_lod.html) already provides screen-dependent selection.

## Applied changes

- [Field shadow assembly](../../../app/render/field_projected_shadows.gd) keeps the existing pilot range, cell owner, visibility and target budget. It obtains faces on the first qualifying placement and reuses them by mesh identity only within one build. The original CPU positions feed population appends. Empty cells skip a second failed collection. Counts, cutoff, triangle order and the full-scan bounds contract are covered by the [population regression](../../../app/tests/test_field_population_collection.gd).
- [Imported vegetation](../../../app/scenery/imported_vegetation.gd) replaces eight script-level corner transforms and an allocated array with the native interval calculation. [Tests](../../../app/tests/test_imported_tree_rendering.gd) compare against independently transformed corners and exercise wind expansion, grouping, damage and recovery. This reuses the engine's C++ implementation without adding another binary interface.
- **Kept existing tree grouping.** The 128 m and 256 m splits helped long sightlines but changed five of ten images and increased work at the pits. The 64 m split increased both total draws and primitives. No density, LOD threshold, collision, paint or simulation settings were changed.

## Uranio experiment

Linux CT 603, Ryzen 5 5500, RTX 3060 Ti, Godot 4.8 beta 2, Forward+ Vulkan, Weston virtual 1920×1080 output, High scene detail, 1.0 render scale and sun shadows enabled. The GPU reported 0–2% utilization and 1 MiB in use at the start of the paired Vulkan batches. The source was `e4aa84974` with only the two runtime paths above changed for the candidate. Concurrent paint and aircraft edits were excluded. Verify the candidate with `sha256sum app/render/field_projected_shadows.gd app/scenery/imported_vegetation.gd | sha256sum` giving `249d58cbd4711a90b9bef25c62560b10962e2ce51c9c604d84ff2582cccf61fb`.

[CPU samples](geometry.csv) use a baseline, two candidate runs and a final baseline. Per process, discard two warm-ups and take the median of ten samples. Shadow preparation repeats collection of the three admitted cells with ownership already determined. Vegetation samples each repeat 20 passes over 902 actual placement records. Divide by 20 for the table. These are warm operations in an already constructed world. They exclude full startup, GPU completion and flight.

| Work, ms | Baseline 1 | Candidate 1 | Candidate 2 | Baseline 2 |
| --- | ---: | ---: | ---: | ---: |
| Three shadow cells | 22.283 | 20.657 | 20.837 | 22.582 |
| One vegetation bounds pass | 0.770 | 0.150 | 0.150 | 0.780 |

The three returned meshes held 8,270, 45,086 and 62,169 triangles, including 76,451 population triangles in total. Position-stream and serialized bounds hashes matched for all cells. Across [ten fixed views](views.csv) at each of four tree settings the two runtime versions matched all 40 image hashes and submission counts. Comparing different **settings** on the same code gave different results.

| Imported tree cells | Vegetation batches | Draws summed over views | Primitives summed over views | Images different from 0 m |
| --- | ---: | ---: | ---: | ---: |
| 0 m, default | 15 | 405 | 1,004,183 | 0 |
| 64 m | 23 | 461 | 1,014,115 | 7 |
| 128 m | 20 | 405 | 930,726 | 5 |
| 256 m | 20 | 405 | 930,726 | 5 |

Vegetation counts subtract a second draw with the imported vegetation group hidden from the complete world. The group includes other imported plants. Only tree cell size changed. These are Godot counters across ten equally weighted views, not unique triangles or GPU time. At 128 m the complete pilot-east view fell from 289,949 to 252,932 primitives. The pits rose from 660,321 to 694,594. The aggregate hides both outcomes. A changed hash alone says nothing about which image looks better.

A separate 1080p Compatibility check used Mesa llvmpipe. All ten default-grouping images and cell meshes matched between revisions. Software rendering gives no target performance evidence. Four scripts parsed, and 13 focused test scripts passed, including the 122,643 wind checks, startup cancellation, field ownership, tree damage and meadow placement. The headless shadow ownership test reported the [previously observed shutdown warning](../menu-investigations/2026-12-20-home-uranio/README.md#first-home) for two objects. None of the rendered comparisons reported it. No exported player, moving camera, physical presentation, native flight backend or full CI suite was exercised.

## Reproduction

Use a disposable imported checkout with the aircraft authoring files, as in the [earlier Uranio setup](../menu-investigations/2026-12-20-home-uranio/README.md#scope-and-reproduction). Follow the [host rules](../../tools/test-hosts.md). The [diagnostic patch](diagnostic.patch) narrows the historical [postcard attribution tool](../../../tools/scenery/attribute_views.gd) to the imported vegetation group and adds pixel hashes and two CPU loops. Its output is for this comparison only. Keep the production tool unchanged.

1. In the disposable baseline, apply the patch with `git apply --unidiff-zero diagnostic.patch` using the saved patch path. For the candidate, take the two changed runtime files above and pass a final `streams` argument to the diagnostic's `collect_cell_shape` call. This gives each collection pass its own dictionary. Leave the baseline call as written. No CPU timing depends on hash calculation.
2. Use a fresh output path and data profile for each run, a warm shared Vulkan driver cache, the same compositor and the same pinned Godot executable. Set `out` to an unused absolute directory, `engine` to the pinned binary, and `size` to one of 0, 64, 128 or 256. Add the `--cells` flag only for size 0.

```bash
export OPENRC_CLUB_PITS_SEED=aaa OPENRC_SCENERY_BIRDS=off
export XDG_DATA_HOME="$out.profile" OPENRC_TREE_CELL_SIZE_M="$size"
views=pilot_north,pilot_south,pilot_east,pilot_west,car_park,postcard_meadow,postcard_pits,postcard_club,postcard_farm,aerial_overview
args=()
if [ "$size" = 0 ]; then args+=(--cells); fi
python3 tools/godot/run_checked.py --timeout 200 -- "$engine" --path app --audio-driver Dummy \
  --resolution 1920x1080 --display-driver wayland --rendering-method forward_plus \
  --rendering-driver vulkan --script "$PWD/tools/scenery/attribute_views.gd" -- \
  --out="$out" --views="$views" "${args[@]}"
```

3. Verify the checked report, adapter, pixel dimensions and complete/repeat submission counters. Compare `attribution.json` entries by view and cell size. The cell array records total triangles, population triangles, placement count, position hash and bounds hash. The diagnostic's extra vegetation loop repeats the same bounds operation for all recorded imported placements, including records that may use static bounds in ordinary construction. Do not multiply its time by the flight frame rate.

## What to try next

| Observation | Smallest useful experiment | Reject if |
| --- | --- | --- |
| A large vegetation batch survives a narrow view | Partition only widely separated instances of that asset. Replay a pilot pan, a low FPV pass and a ground approach with identical weather. | Draw overhead erases GPU savings, crowns change abruptly, or wind and damage leave stale bounds. |
| A dense cell remains expensive after coarse rejection | Measure CPU time in the height filter and ordered bounds scan. Trial a native bulk filter only with identical bytes and a verified fallback. | Float rounding changes the accepted triangle sequence or a new transfer costs more than the scan. |
| A vehicle or paint stalls on first draw | Log pipeline creations, texture uploads and first draw independently. Exercise one selected material behind the existing loading surface and price the added startup cost. | It delays first interaction, resource cancellation, or flight readiness. |
| The camera looks through a dense building cluster | Try static occluders inside a few permanent opaque walls. Compare [Godot occlusion](https://docs.godotengine.org/en/stable/tutorials/3d/occlusion_culling.html) enabled and disabled. | An opening, destroyed wall, zoom view or low pass hides visible geometry, or CPU culling costs more than the draws saved. |

## Sources and transfer to OpenRC

The first 24 entries are studio presentations, production accounts and engine research. The rest are papers and open implementations. The last column combines the documented technique with its implication for OpenRC. No third-party assets or code were imported.

| # | Source | Technique and practical lesson |
| ---: | --- | --- |
| 1 | [Activision · Geometry pipeline](https://research.activision.com/publications/2021/09/geometry-rendering-pipeline-architecture) | Merge terrain, dense models and procedural input into pass-ready formats. Keep the CPU position stream while building a shadow. |
| 2 | [Infinite Warfare · Cluster culling](https://research.activision.com/publications/archives/improved-culling-for-tiled-and-clustered-rendering-in-call-of-dutyinfinite-warfare) | Depth bins and conservative proxies narrow the set of volumetric influences. Apply the ordering principle to placement tests before reading triangles. |
| 3 | [Black Ops Cold War · Scalable shadows](https://research.activision.com/publications/2021/10/shadows-of-cold-war--a-scalable-approach-to-shadowing) | Allocate resolution under a fixed shadow budget. Keep OpenRC’s map count and pixel limits ahead of mesh work. |
| 4 | [Black Ops Cold War · Terrain](https://research.activision.com/publications/2021/09/boots-on-the-ground--the-terrain-of-call-of-duty) | Virtual texturing supports layered biomes within a memory budget. Measure texture misses before considering a new terrain system. |
| 5 | [Infinite Warfare · Renderer](https://research.activision.com/publications/archives/rendering-of-call-of-dutyinfinite-warfare) | Forward+ interacts with particles, volumetrics and shadows. Profile subsystem costs independently. |
| 6 | [Modern Warfare · Software variable rate shading](https://research.activision.com/publications/2020-09/software-based-variable-rate-shading-in-call-of-duty--modern-war) | Vary shading rate with image frequency. Protect small aircraft silhouettes and runway lines in any future test. |
| 7 | [Modern Warfare · Precomputed lighting](https://research.activision.com/publications/2020-09/precomputed-lighting-advances-in-call-of-duty--modern-warfare) | Compact baked lighting reduces work for static models. Dynamic time of day limits how much can be baked here. |
| 8 | [Modern Warfare · Ray-traced shadows](https://research.activision.com/publications/2020-10/raytraced-shadows-in-call-of-duty--modern-warfare) | Ray-traced area lights require noise management. Price denoising together with visibility. |
| 9 | [Warzone · Caldera release](https://research.activision.com/publications/2024/07/Caldera-Advances-in-Real-Time-Rendering) | Pair a real map with movement samples when designing benchmarks. Our fixed views are a first step toward a moving-camera suite. |
| 10 | [Ubisoft · Assassin’s Creed Unity and GPU-driven rendering](https://www.advances.realtimerendering.com/s2015/aaltonenhaar_siggraph2015_combined_final_footer_220dpi.pdf) | Batch by material, then cull smaller clusters. Splitting every tree species on a fixed grid can undo batching. |
| 11 | [Trials Rising · GPU-driven rendering](https://media.gdcvault.com/gdc2019/presentations/Drazhevskyi_Oleksandr_GPU_Driven_Rendering.pdf) | Instance tests precede cluster tests and index construction. Build compact candidate lists before expanding geometry. |
| 12 | [Horizon Zero Dawn · Decima visibility](https://www.guerrilla-games.com/read/decima-engine-visibility-in-horizon-zero-dawn) | Query a large potential set efficiently. Separate finding plausible candidates from determining the final draw. |
| 13 | [Horizon Zero Dawn · GPU placement](https://www.guerrilla-games.com/read/gpu-based-procedural-placement-in-horizon-zero-dawn) | Generate local detail around the player. Keep OpenRC’s collision and wind inputs independent of visual density. |
| 14 | [Horizon Forbidden West · Deferred texturing](https://www.guerrilla-games.com/read/adventures-with-deferred-texturing-in-horizon-forbidden-west) | A visibility prepass selects samples for compute shading of foliage. Measure alpha overdraw before substituting more polygons. |
| 15 | [Killzone 3 · Practical occlusion](https://www.guerrilla-games.com/read/practical-occlusion-culling-in-killzone-3) | Rasterize conservative depth early to reject occluded geometry. Buildings are better candidates than thin fences. |
| 16 | [Killzone 2 · Rendering technology](https://www.guerrilla-games.com/read/the-rendering-technology-of-killzone-2) | Consider shadow and lighting costs alongside anti-aliasing. Test the actual mask and resolution. |
| 17 | [Battlefield and Splinter Cell · Dynamic visibility](https://blog.selfshadow.com/publications/practical-visibility/) | Low-polygon occluders and hierarchical depth have different failure modes. Destruction must invalidate occluders. |
| 18 | [The Witcher 3 · Umbra and REDengine](https://media.gdcvault.com/GDC2014/Presentations/Bushnaief_Jasin_Solving_Visibility_In.pdf) | Plan streaming together with visibility. A hidden object may still be needed for an imminent camera cut. |
| 19 | [Destiny · Renderer](https://advances.realtimerendering.com/destiny/gdc_2015/Tatarchuk_GDC_2015__Destiny_Renderer_web.pdf) | Schedule static visibility ahead of dynamic visibility. Moving parts still need the accepted current pose. |
| 20 | [Battlefield 3 · Rendering](https://advances.realtimerendering.com/s2011/White%2C%20BarreBrisebois-%20Rendering%20in%20BF3%20%28Siggraph%202011%20Advances%20in%20Real-Time%20Rendering%20Course%29.pdf) | Early depth rejection avoids wasted fragment work. A reduction in triangle count alone cannot predict shading cost. |
| 21 | [Fortnite · Nanite foliage](https://www.unrealengine.com/tech-blog/bringing-nanite-to-fortnite-battle-royale-in-chapter-4?lang=en-US) | Opaque leaf geometry sometimes beat sparse alpha masks. Check crown density as detail falls. |
| 22 | [Fortnite · Virtual shadows](https://www.unrealengine.com/tech-blog/virtual-shadow-maps-in-fortnite-battle-royale-chapter-4) | Tree motion and a moving sun invalidate cached shadow pages. Restrict reuse to a lifetime with known inputs. |
| 23 | [Epic · Nanite internals](https://advances.realtimerendering.com/s2021/Karis_Nanite_SIGGRAPH_Advances_2021_final.pdf) | Bound clusters of triangles and select detail hierarchically. Avoid per-triangle visibility loops in game scripts. |
| 24 | [Epic · PSO precaching](https://www.unrealengine.com/tech-blog/game-engines-and-shader-stuttering-unreal-engines-solution-to-the-problem) | Prepare likely pipeline states and track misses. Treat the first-ever driver-cache cost separately from geometry. |
| 25 | [Greene, Kass and Miller · Hierarchical Z](https://www.cs.princeton.edu/courses/archive/spr01/cs598b/papers/greene93.pdf) | Compare conservative depth ranges against a depth pyramid. Keep uncertain intersections. |
| 26 | [Garland and Heckbert · Quadric error](https://www.cs.cmu.edu/afs/cs.cmu.edu/user/garland/www/Papers/quadrics.pdf) | Rank edge contractions with accumulated plane error. Protect thin wings, pivots, paint seams and silhouettes in offline LODs. |
| 27 | [Olsson et al. · Clustered shading](https://diglib.eg.org/items/6342d4d6-5220-4376-a5c6-a153058f4a3c) | Assign lights to 3D clusters of samples. Screen tiles alone may span large depth jumps. |
| 28 | [Burns and Hunt · Visibility buffer](https://www.jcgt.org/published/0002/02/04/) | Store primitive and instance identity to delay expensive material evaluation. This requires renderer integration. |
| 29 | [Han and Sander · Triangle reordering](https://www.jcgt.org/published/0006/03/03/) | Optimize for vertex reuse and overdraw together. Preserve per-prop damage mappings during any reordering. |
| 30 | [JCGT · Meshlet generation](https://jcgt.org/published/0012/02/01/) | Measure clustering strategies against culling efficiency. A fixed triangle count per cluster is only one variable. |
| 31 | [meshoptimizer](https://github.com/zeux/meshoptimizer) | Offline vertex remapping, cache ordering, shadow indexing and meshlets. Keep full vertex attributes for color passes. |
| 32 | [AMD · GeometryFX](https://github.com/GPUOpen-Effects/GeometryFX) | Reject clusters first, then test triangles against facing, frustum and sample coverage. A tiny triangle can still hit a sample. |
| 33 | [NVIDIA · Meshlet CAD sample](https://github.com/nvpro-samples/gl_vk_meshlet_cadscene) | Task-stage rejection and compaction have overhead. Small draws can benefit more from batching. |
| 34 | [Intel · Masked Occlusion Culling](https://github.com/GameTechDev/MaskedOcclusionCulling) | A CPU rasterizer can answer visibility queries without a GPU round trip. Evaluate only where there is enough opaque cover. |
| 35 | [Khronos · Vulkan mesh shader culling](https://github.com/KhronosGroup/Vulkan-Samples/blob/main/samples/extensions/mesh_shader_culling/README.adoc) | Reject work before launching a mesh shader when possible. A late discard has already paid much of the cost. |
